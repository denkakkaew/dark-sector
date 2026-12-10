"""Turn generated or recorded sound files into the game's sound set.

    python tools/prepare_audio.py <source folder>

The source folder holds `music/` and/or `sfx/` with 16-bit PCM WAVs, as a music
or sound-effect generator hands them back. Each is prepared for the kiosk and
written into `assets/audio/` under the name `autoload/Audio.gd` plays it by. The
source files are never modified. Needs numpy (`pip install numpy`).

Sound effects (tracker ticket 20)
    A set of takes, `alien_explode.wav`, `alien_explode_v2.wav`, `_v3`... (or
    `_2`, `_3`), becomes `alien_explode_1.wav` ... `_N.wav`, which the game picks
    from at random, never the same take twice running. Each take:
      - has its dead tail trimmed (below -60 dB of its peak) with a short fade;
      - is loudness-matched with the rest of its set (the loudest 0.4 s of RMS),
        at the level the mix was tuned for (`SFX_TARGETS`), and held under
        -1 dBFS, so no take clips and no take is louder than its siblings.
    A single file with no `_v2` becomes a single `name.wav`.

Music (tracker ticket 19)
    A generated song has an intro and fades out at the end; looped whole, it
    dips into silence every couple of minutes. So the intro plays once and the
    body loops: the loop start sits just after the intro and the loop end just
    before the fade, written into the WAV's `smpl` chunk, which Godot's importer
    reads ("Detect From WAV", the import default), and the file is cut there.
      - Rhythmic music: the two points are matched beat-for-beat (onset pattern,
        then waveform, to the sample) and joined with a short equal-power
        crossfade. The match strength is printed; it must reach MIN_MATCH.
      - Music with no beat to match (ambient pads): a long crossfade instead.
    Each bed is levelled to `MUSIC_TARGETS` (RMS of the loop) under -1 dBFS.

It prints what it did. Nobody has to like the result because a script says so:
listen to it on the kiosk speakers.
"""

import os
import struct
import sys

import numpy as np

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SFX_OUT = os.path.join(REPO, "assets", "audio", "sfx")
MUSIC_OUT = os.path.join(REPO, "assets", "audio", "music")

PEAK_CEILING = 10.0 ** (-1.0 / 20.0) * 0.995  # -1 dBFS
# Loudness of an effect (loudest 0.4 s of RMS, dB): the levels the game's mix
# was tuned around, so a new set does not shift the balance between sounds.
SFX_TARGETS = {"alien_explode": -15.5, "carrier_explode": -13.5, "armour_hit": -18.0}
SFX_DEFAULT_TARGET = -14.0
TAIL_FLOOR_DB = -60.0
TAIL_FADE = 0.02
# Music, RMS of the loop (dB). Quiet on purpose: a bed under every effect, and
# `learn` (under reading) the quietest.
MUSIC_TARGETS = {"learn": -22.0, "menu": -20.0, "battle": -19.0}
MUSIC_DEFAULT_TARGET = -20.0
MIN_MATCH = 0.6           # waveform correlation a beat splice must reach
BEAT_FADE = 0.12          # seconds, the splice crossfade
AMBIENT_FADE = 4.0        # seconds, the crossfade when there is no beat


# --------------------------------------------------------------------------
# WAV in and out
# --------------------------------------------------------------------------


def read_wav(path):
    data = open(path, "rb").read()
    if data[:4] != b"RIFF" or data[8:12] != b"WAVE":
        raise ValueError("%s is not a WAV file" % path)
    at, fmt, pcm = 12, None, None
    while at + 8 <= len(data):
        chunk, size = data[at:at + 4], struct.unpack("<I", data[at + 4:at + 8])[0]
        if chunk == b"fmt ":
            fmt = struct.unpack("<HHIIHH", data[at + 8:at + 24])
        elif chunk == b"data":
            pcm = data[at + 8:at + 8 + size]
        at += 8 + size + (size % 2)
    if fmt is None or pcm is None or fmt[0] != 1 or fmt[5] != 16:
        raise ValueError("%s is not 16-bit PCM" % path)
    channels, rate = fmt[1], fmt[2]
    samples = np.frombuffer(pcm, dtype="<i2").astype(np.float64) / 32768.0
    return samples.reshape(-1, channels), rate


def write_wav(path, x, rate, loop=None):
    """16-bit PCM, plus a `smpl` chunk when `loop` = (start, end) is given.
    Only the audio goes out: a generator's metadata chunks are not copied."""
    pcm = np.clip(np.round(x * 32767.0), -32768, 32767).astype("<i2").tobytes()
    channels = x.shape[1]
    chunks = struct.pack("<4sIHHIIHH", b"fmt ", 16, 1, channels, rate,
                         rate * channels * 2, channels * 2, 16)
    chunks += struct.pack("<4sI", b"data", len(pcm)) + pcm
    if loop is not None:
        start, end = loop
        period = int(round(1e9 / rate))
        smpl = struct.pack("<9I", 0, 0, period, 60, 0, 0, 0, 1, 0)
        smpl += struct.pack("<6I", 0, 0, int(start), int(end), 0, 0)
        chunks += struct.pack("<4sI", b"smpl", len(smpl)) + smpl
    with open(path, "wb") as handle:
        handle.write(struct.pack("<4sI4s", b"RIFF", 4 + len(chunks), b"WAVE") + chunks)


# --------------------------------------------------------------------------
# Measures
# --------------------------------------------------------------------------


def db(value):
    return 20.0 * np.log10(max(value, 1e-12))


def loudness(x, rate, window=0.4):
    """The loudest `window` of RMS (both channels together), in dB."""
    power = np.mean(x ** 2, axis=1)
    size = min(len(power), int(window * rate))
    sums = np.concatenate([[0.0], np.cumsum(power)])
    hop = max(1, size // 4)
    best = max((sums[i + size] - sums[i]) / size for i in range(0, len(power) - size + 1, hop))
    return 10.0 * np.log10(best + 1e-12)


def rms_db(x):
    return 10.0 * np.log10(np.mean(x ** 2) + 1e-12)


# --------------------------------------------------------------------------
# Sound effects
# --------------------------------------------------------------------------


def take_sets(folder):
    """{name: [paths in take order]} from `name.wav`, `name_v2.wav`, `name_2.wav`..."""
    sets = {}
    for file in sorted(os.listdir(folder)):
        if not file.lower().endswith(".wav"):
            continue
        stem = file[:-4]
        number = 1
        for marker in ("_v", "_"):
            head, _, tail = stem.rpartition(marker)
            if head and tail.isdigit():
                stem, number = head, int(tail)
                break
        sets.setdefault(stem, []).append((number, os.path.join(folder, file)))
    return {name: [path for _, path in sorted(takes)] for name, takes in sets.items()}


def trim_tail(x, rate):
    level = np.max(np.abs(x), axis=1)
    alive = np.nonzero(level > np.max(level) * 10.0 ** (TAIL_FLOOR_DB / 20.0))[0]
    end = min(len(x), int(alive[-1]) + 1 + int(TAIL_FADE * rate))
    x = x[:end].copy()
    fade = min(len(x), int(TAIL_FADE * rate))
    x[-fade:] *= np.linspace(1.0, 0.0, fade)[:, None]
    return x


def prepare_sfx(folder):
    for name, paths in sorted(take_sets(folder).items()):
        takes = []
        for path in paths:
            x, rate = read_wav(path)
            takes.append((trim_tail(x, rate), rate))
        target = SFX_TARGETS.get(name, SFX_DEFAULT_TARGET)
        # The whole set at one loudness: as close to the target as the take with
        # the least headroom allows, so none clips and none stands out.
        reachable = target
        for x, rate in takes:
            gain = 10.0 ** ((target - loudness(x, rate)) / 20.0)
            peak = np.max(np.abs(x)) * gain
            if peak > PEAK_CEILING:
                reachable = min(reachable, target + db(PEAK_CEILING / peak))
        numbered = len(takes) > 1
        for old in (name + ".wav", name + ".wav.import"):
            if numbered and os.path.exists(os.path.join(SFX_OUT, old)):
                os.remove(os.path.join(SFX_OUT, old))
        for index, (x, rate) in enumerate(takes, start=1):
            x = x * 10.0 ** ((reachable - loudness(x, rate)) / 20.0)
            out = "%s_%d.wav" % (name, index) if numbered else name + ".wav"
            write_wav(os.path.join(SFX_OUT, out), x, rate)
            print("  sfx/%-24s %5.2fs  loud %6.1f dB  peak %5.1f dBFS  %d ch %d Hz" % (
                out, len(x) / rate, loudness(x, rate), db(np.max(np.abs(x))), x.shape[1], rate))


# --------------------------------------------------------------------------
# Music
# --------------------------------------------------------------------------


def _envelope(mono, hop):
    count = len(mono) // hop
    return np.sqrt(np.mean(mono[:count * hop].reshape(count, hop) ** 2, axis=1))


def find_loop(x, rate):
    """(start, end, match, kind): the loop region in samples, how well the two
    ends match, and whether it is a beat splice or an ambient crossfade."""
    mono = x.mean(axis=1)
    seconds = 20.0 * np.log10(_envelope(mono, rate) + 1e-9)
    typical = np.median(seconds)
    intro_end = int(np.argmax(seconds > typical - 4.0))
    fade_start = len(seconds) - int(np.argmax(seconds[::-1] > typical - 4.0))

    hop = rate // 100
    env = _envelope(mono, hop)
    onsets = np.maximum(np.diff(env), 0.0)
    onsets = (onsets - onsets.mean()) / (onsets.std() + 1e-9)
    window = 400  # 4 s of onsets
    best = (-1.0, 0, 0)
    b_lo = max((fade_start - 40) * 100, (intro_end + 30) * 100)
    b_hi = (fade_start - 2) * 100
    for a in range((intro_end + 1) * 100, (intro_end + 9) * 100, 5):
        pattern = onsets[a:a + window]
        if len(pattern) < window or b_hi <= b_lo:
            break
        scores = np.correlate(onsets[b_lo:b_hi + window], pattern, mode="valid") / window
        i = int(np.argmax(scores))
        if scores[i] > best[0]:
            best = (float(scores[i]), a, b_lo + i)
    _, a, b = best
    start, end = a * hop, b * hop
    # To the sample: slide the end against the start's waveform (+-15 ms).
    span, reach = int(0.5 * rate), int(0.015 * rate)
    ref = mono[start:start + span]
    match, shift = -1.0, 0
    for d in range(-reach, reach + 1):
        seg = mono[end + d:end + d + span]
        c = float(np.dot(seg, ref) / (np.linalg.norm(seg) * np.linalg.norm(ref) + 1e-12))
        if c > match:
            match, shift = c, d
    end += shift
    if match >= MIN_MATCH:
        return start, end, match, "beat"
    # No beat to match: a long crossfade between a point after the intro and one
    # before the fade.
    start = int(max(intro_end + 1.0, AMBIENT_FADE + 0.5) * rate)
    end = int((fade_start - 1.0) * rate)
    return start, end, match, "ambient"


def prepare_music(folder):
    for file in sorted(os.listdir(folder)):
        if not file.lower().endswith(".wav"):
            continue
        name = file[:-4]
        x, rate = read_wav(os.path.join(folder, file))
        start, end, match, kind = find_loop(x, rate)
        fade = int((BEAT_FADE if kind == "beat" else AMBIENT_FADE) * rate)
        out = x[:end].copy()
        # Equal-power crossfade: the run-up to the loop end turns into the run-up
        # to the loop start, so playback wrapping from `end` to `start` carries
        # straight on.
        t = np.linspace(0.0, 1.0, fade)[:, None]
        out[end - fade:end] = x[end - fade:end] * np.cos(t * np.pi / 2) + x[start - fade:start] * np.sin(t * np.pi / 2)
        target = MUSIC_TARGETS.get(name, MUSIC_DEFAULT_TARGET)
        gain = 10.0 ** ((target - rms_db(out[start:end])) / 20.0)
        gain = min(gain, PEAK_CEILING / np.max(np.abs(out)))
        out *= gain
        write_wav(os.path.join(MUSIC_OUT, name + ".wav"), out, rate, loop=(start, end))
        print("  music/%-10s intro %5.1fs, loop %5.1f-%5.1fs (%5.1fs), %s splice, match %.2f, rms %.1f dB, peak %.1f dBFS" % (
            name + ".wav", start / rate, start / rate, end / rate, (end - start) / rate, kind, match,
            rms_db(out[start:end]), db(np.max(np.abs(out)))))


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    source = os.path.abspath(sys.argv[1])
    if os.path.isdir(os.path.join(source, "sfx")):
        print("Sound effects:")
        prepare_sfx(os.path.join(source, "sfx"))
    if os.path.isdir(os.path.join(source, "music")):
        print("Music:")
        prepare_music(os.path.join(source, "music"))
    print("Now let Godot re-import (godot --headless --path . --import).")


if __name__ == "__main__":
    main()
