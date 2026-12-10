"""Generate Dark Sector's placeholder sound set.

**Not every file under `assets/audio/` comes from here any more.** The music
beds (`music/menu`, `learn`, `battle`) and the explosions (`sfx/alien_explode_*`,
`sfx/carrier_explode_*`) are generated *recordings*, made with a music and an
effects generator and prepared for the game by `tools/prepare_audio.py`, which
keeps their originals in the gitignored `temp/audio_sources/`. This script
never writes those names. What it still makes are the effects below, and the
armour-hit takes (`sfx/armour_hit_1..4`, tracker ticket 20).

The files it writes are stand-ins:
synthesised from sine, square and noise with the Python standard library and
nothing else, deliberately crude, and meant to be replaced one at a time by real
recordings or a sound designer's set. The point of having them is that the game
can be *tuned* with sound in it — when a laser fires, how loud an explosion is
against the music, whether the quiz chime lands before the countdown — none of
which can be judged against silence, and none of which has to be redone when the
real files arrive.

Replacing one is a matter of dropping a `.wav` with the same name into the same
folder. `autoload/Audio.gd` looks sounds up by name and has no idea where they
came from, so nothing in the game needs editing. Any sample rate or bit depth
Godot's WAV importer accepts will do; these are 22.05 kHz 16-bit mono because
that is plenty for placeholders and keeps the repository small.

Run it from the repo root:

    python tools/gen_placeholder_audio.py

It is seeded, so re-running produces byte-identical files and does not churn the
repository. After running, let Godot re-import (`godot --headless --path . --import`).
"""

import math
import os
import random
import struct
import wave

SAMPLE_RATE = 44100 // 2
REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SFX_DIR = os.path.join(REPO, "assets", "audio", "sfx")
MUSIC_DIR = os.path.join(REPO, "assets", "audio", "music")

# Seeded so the noise beds come out the same on every run — an unseeded
# generator would rewrite every explosion in the repo each time this is touched.
SEED = 20260804
RNG = random.Random(SEED)

# -1 dBFS: no file this writes comes closer to full scale.
PEAK_CEILING = 10.0 ** (-1.0 / 20.0) * 0.995


def use_rng(name):
    """Give a sound its own seeded generator, so its noise never depends on
    which sounds were made before it (or whether they still are)."""
    global RNG
    RNG = random.Random("%d:%s" % (SEED, name))


# --------------------------------------------------------------------------
# Primitives
# --------------------------------------------------------------------------


def _shape(name, phase):
    if name == "sine":
        return math.sin(phase)
    if name == "square":
        return 1.0 if math.sin(phase) >= 0.0 else -1.0
    if name == "saw":
        return 2.0 * ((phase / math.tau) % 1.0) - 1.0
    if name == "triangle":
        return 2.0 * abs(2.0 * ((phase / math.tau) % 1.0) - 1.0) - 1.0
    raise ValueError(name)


def osc(duration, f0, f1=None, shape="sine"):
    """One oscillator, optionally gliding exponentially from f0 to f1.

    The glide is exponential rather than linear because pitch is heard
    logarithmically: a linear sweep from 900 Hz to 90 Hz spends most of its
    length in the top octave and arrives at the bottom as a click.
    """
    count = max(1, int(duration * SAMPLE_RATE))
    f1 = f0 if f1 is None else f1
    ratio = f1 / f0
    out = [0.0] * count
    phase = 0.0
    for i in range(count):
        freq = f0 * (ratio ** (i / count))
        phase += math.tau * freq / SAMPLE_RATE
        out[i] = _shape(shape, phase)
    return out


def noise(duration):
    count = max(1, int(duration * SAMPLE_RATE))
    return [RNG.uniform(-1.0, 1.0) for _ in range(count)]


def envelope(buf, attack=0.004, release=None, power=2.5):
    """Fade in fast, fade out on a curve. Applied in place, returns the buffer.

    `power` above 1 makes the tail fall away quickly and then linger, which is
    what makes a burst read as an impact rather than as a note being let go.
    """
    count = len(buf)
    attack_samples = max(1, int(attack * SAMPLE_RATE))
    release_samples = count if release is None else max(1, int(release * SAMPLE_RATE))
    start = count - release_samples
    for i in range(count):
        gain = 1.0
        if i < attack_samples:
            gain = i / attack_samples
        if i >= start:
            gain *= (1.0 - (i - start) / release_samples) ** power
        buf[i] *= gain
    return buf


def lowpass(buf, cutoff):
    """One-pole lowpass. Crude, and that is the whole idea — it is what turns
    white noise into something with a body rather than a hiss."""
    alpha = 1.0 - math.exp(-math.tau * cutoff / SAMPLE_RATE)
    out = [0.0] * len(buf)
    value = 0.0
    for i, sample in enumerate(buf):
        value += alpha * (sample - value)
        out[i] = value
    return out


def sweep_lowpass(buf, start_hz, end_hz):
    """Lowpass whose cutoff falls across the buffer — an explosion losing its
    top end as it disperses, which is most of what makes one sound big."""
    out = [0.0] * len(buf)
    value = 0.0
    count = max(1, len(buf))
    ratio = end_hz / start_hz
    for i, sample in enumerate(buf):
        cutoff = start_hz * (ratio ** (i / count))
        alpha = 1.0 - math.exp(-math.tau * cutoff / SAMPLE_RATE)
        value += alpha * (sample - value)
        out[i] = value
    return out


def soften(buf, cutoff):
    """Two one-pole lowpasses in a row (12 dB/octave): what actually takes the
    fizz off noise on a small kiosk speaker."""
    return lowpass(lowpass(buf, cutoff), cutoff)


def mix(*buffers):
    length = max(len(b) for b in buffers)
    out = [0.0] * length
    for buf in buffers:
        for i, sample in enumerate(buf):
            out[i] += sample
    return out


def place(canvas, buf, at_seconds, gain=1.0):
    """Add `buf` into `canvas` at a time offset, clipped to the canvas."""
    start = int(at_seconds * SAMPLE_RATE)
    for i, sample in enumerate(buf):
        index = start + i
        if 0 <= index < len(canvas):
            canvas[index] += sample * gain
    return canvas


def gain(buf, amount):
    return [sample * amount for sample in buf]


def normalize(buf, peak=0.86):
    loudest = max((abs(s) for s in buf), default=0.0)
    if loudest < 1e-9:
        return buf
    scale = peak / loudest
    return [sample * scale for sample in buf]


def write(directory, name, buf, peak=0.86):
    """16-bit mono. Peak-normalised to `peak`, or written as it is when `peak`
    is None (a buffer already mastered)."""
    os.makedirs(directory, exist_ok=True)
    path = os.path.join(directory, name + ".wav")
    samples = buf if peak is None else normalize(buf, peak)
    frames = bytearray()
    for sample in samples:
        clamped = max(-1.0, min(1.0, sample))
        frames += struct.pack("<h", int(clamped * 32767))
    with wave.open(path, "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(SAMPLE_RATE)
        handle.writeframes(bytes(frames))
    print("%-28s %5.2fs" % (os.path.relpath(path, REPO), len(samples) / SAMPLE_RATE))


def note_hz(semitones_from_a4):
    return 440.0 * (2.0 ** (semitones_from_a4 / 12.0))


# Semitone offsets from A4, so the music below reads as notes rather than as
# frequencies. C4 is three semitones below A4's octave.
NOTES = {
    "C3": -21, "D3": -19, "E3": -17, "F3": -16, "G3": -14, "A3": -12, "B3": -10,
    "C4": -9, "D4": -7, "E4": -5, "F4": -4, "G4": -2, "A4": 0, "B4": 2,
    "C5": 3, "D5": 5, "E5": 7, "F5": 8, "G5": 10, "A5": 12, "C6": 15,
}


def tone(name, duration, shape="sine", detune=0.0):
    freq = note_hz(NOTES[name]) * (2.0 ** (detune / 1200.0))
    return envelope(osc(duration, freq, shape=shape), attack=0.01, power=2.0)


# --------------------------------------------------------------------------
# Sound effects
# --------------------------------------------------------------------------


def sfx_laser():
    """The turret's shot. Fires up to five times a second, so it is short, and
    its pitch falls fast — a flat blip at that rate turns into a machine noise."""
    body = osc(0.16, 1500.0, 260.0, "square")
    air = gain(lowpass(noise(0.16), 3000.0), 0.35)
    return envelope(mix(gain(body, 0.7), air), attack=0.002, power=3.0)


ARMOUR_HIT_TAKES = [
    # ring base (Hz), how far it bends down, seconds
    {"base": 900.0, "bend": 0.87, "seconds": 0.18},
    {"base": 820.0, "bend": 0.9, "seconds": 0.21},
    {"base": 980.0, "bend": 0.85, "seconds": 0.17},
    {"base": 860.0, "bend": 0.88, "seconds": 0.2},
]
# Loudness (dB, the loudest 0.4 s of RMS) the takes are matched at: the level
# the single armour_hit had, so the battle's mix does not move.
ARMOUR_HIT_LOUDNESS = -18.0


def armour_hit(take):
    """A hit the carrier walked away from. Metallic and unsatisfying on purpose:
    it has to read as 'that landed, keep shooting', not as a kill. Sine partials
    at inharmonic ratios make the metal — the old triangle waves' stacked
    harmonics were the shrill part — and the tick is softened noise. Four takes,
    so repeated hits on one carrier don't sound like one sample (ticket 20)."""
    knobs = ARMOUR_HIT_TAKES[take]
    seconds, base, bend = knobs["seconds"], knobs["base"], knobs["bend"]
    ring = mix(
        gain(osc(seconds, base, base * bend, "sine"), 0.6),
        gain(osc(seconds, base * 1.52, base * 1.52 * bend, "sine"), 0.32),
        gain(osc(seconds, base * 2.31, base * 2.31 * bend, "sine"), 0.14),
    )
    tick = gain(envelope(soften(noise(0.04), 3500.0), attack=0.0005, power=3.0), 0.45)
    return envelope(mix(ring, tick), attack=0.001, power=3.0)


def loudness_db(buf, window=0.4):
    """The loudest `window` of RMS, in dB."""
    size = min(len(buf), max(1, int(window * SAMPLE_RATE)))
    sums = [0.0]
    for sample in buf:
        sums.append(sums[-1] + sample * sample)
    hop = max(1, size // 4)
    best = max((sums[i + size] - sums[i]) / size for i in range(0, len(buf) - size + 1, hop))
    return 10.0 * math.log10(best + 1e-12)


def master_family(bufs, target_db):
    """Every take at the same loudness, as near `target_db` as the take with the
    least headroom allows under the -1 dBFS ceiling."""
    reachable = target_db
    for buf in bufs:
        scale = 10.0 ** ((target_db - loudness_db(buf)) / 20.0)
        peak = max(abs(s) for s in buf) * scale
        if peak > PEAK_CEILING:
            reachable = min(reachable, target_db + 20.0 * math.log10(PEAK_CEILING / peak))
    return [gain(buf, 10.0 ** ((reachable - loudness_db(buf)) / 20.0)) for buf in bufs]


def sfx_leak():
    """An alien got through. The only sound in the game that is meant to feel
    bad — a falling two-tone alarm, which is the shape of every 'you lost
    something' cue a child has already learned from other games."""
    first = envelope(osc(0.22, 520.0, 500.0, "square"), attack=0.004, power=2.0)
    second = envelope(osc(0.34, 390.0, 300.0, "square"), attack=0.004, power=2.0)
    canvas = [0.0] * int(0.62 * SAMPLE_RATE)
    place(canvas, first, 0.0, 0.55)
    place(canvas, second, 0.2, 0.6)
    return canvas


def sfx_quiz_correct():
    """A rising major arpeggio — the reward for the educational layer, and the
    one sound that should make a kid want to hear it again."""
    canvas = [0.0] * int(0.95 * SAMPLE_RATE)
    for index, name in enumerate(["C5", "E5", "G5", "C6"]):
        place(canvas, tone(name, 0.5, "triangle"), index * 0.09, 0.5)
    return canvas


def sfx_quiz_wrong():
    """Soft, low and short. The storyboard is firm that a wrong answer is not a
    punishment, so this is a shrug rather than a buzzer — no dissonance, no
    rasp, nothing a child would hear as being told off."""
    canvas = [0.0] * int(0.6 * SAMPLE_RATE)
    place(canvas, tone("G4", 0.3, "sine"), 0.0, 0.55)
    place(canvas, tone("E4", 0.42, "sine"), 0.13, 0.5)
    return canvas


def sfx_ui_click():
    return envelope(osc(0.06, 880.0, 620.0, "triangle"), attack=0.001, power=3.0)


def sfx_ui_key():
    """The on-screen keyboard, tapped dozens of times per name. Quieter and
    shorter than a button, or signing in becomes a drum solo."""
    return envelope(osc(0.035, 1500.0, 1200.0, "sine"), attack=0.001, power=3.0)


def sfx_countdown():
    return envelope(osc(0.12, 780.0, 780.0, "sine"), attack=0.004, power=2.5)


def sfx_launch():
    return envelope(osc(0.4, 420.0, 1240.0, "triangle"), attack=0.01, power=1.6)


def sfx_scene_cleared():
    canvas = [0.0] * int(1.5 * SAMPLE_RATE)
    for index, name in enumerate(["C5", "E5", "G5"]):
        place(canvas, tone(name, 0.7, "triangle"), index * 0.13, 0.45)
    place(canvas, tone("C6", 0.9, "triangle"), 0.42, 0.5)
    place(canvas, tone("G5", 0.9, "sine"), 0.42, 0.3)
    return canvas


def sfx_victory():
    """Scene 4 cleared: 'Yay!! We protected Earth!'. The longest cue in the set,
    because it plays under the one screen nobody is in a hurry to leave."""
    canvas = [0.0] * int(2.6 * SAMPLE_RATE)
    fanfare = ["C5", "E5", "G5", "C6", "G5", "C6"]
    for index, name in enumerate(fanfare):
        place(canvas, tone(name, 0.55, "triangle"), index * 0.16, 0.4)
    for index, name in enumerate(["C4", "G4", "C5"]):
        place(canvas, tone(name, 1.6, "sine"), 0.96, 0.22 - index * 0.04)
    place(canvas, tone("C6", 1.4, "triangle"), 1.1, 0.42)
    place(canvas, tone("E5", 1.4, "sine"), 1.1, 0.24)
    return canvas


def sfx_game_over():
    """Falling, but resolved rather than sour: the run ended and the score still
    goes on the board, so this should not sound like a mistake was made."""
    canvas = [0.0] * int(1.8 * SAMPLE_RATE)
    for index, name in enumerate(["G4", "E4", "C4"]):
        place(canvas, tone(name, 0.9, "triangle"), index * 0.24, 0.45)
    place(canvas, tone("C3", 1.3, "sine"), 0.48, 0.35)
    return canvas


# --------------------------------------------------------------------------

def sfx_shield_up():
    """SHIELD going up (ticket 25): a bright sweep upward with a shimmer, the
    sound of something closing over the base."""
    sweep = envelope(osc(0.45, 380.0, 920.0, "sine"), attack=0.02, power=1.6)
    shimmer = envelope(osc(0.45, 760.0, 1840.0, "sine"), attack=0.04, power=2.0)
    return mix(gain(sweep, 0.7), gain(shimmer, 0.25))


def sfx_boost_up():
    """BOOST (ticket 26): two quick rising blips, a gear change."""
    canvas = [0.0] * int(0.32 * SAMPLE_RATE)
    place(canvas, envelope(osc(0.12, 520.0, 780.0, "triangle"), attack=0.003, power=2.2), 0.0, 0.6)
    place(canvas, envelope(osc(0.16, 780.0, 1170.0, "triangle"), attack=0.003, power=2.2), 0.12, 0.6)
    return canvas


def sfx_nuke():
    """NUKE (ticket 27): the biggest sound in the game, a deep boom that rolls
    off — softened noise over a falling sine, nothing shrill."""
    low = osc(1.3, 95.0, 28.0, "sine")
    rumble = soften(sweep_lowpass(noise(1.3), 2600.0, 120.0), 3000.0)
    return envelope(mix(gain(low, 0.9), gain(rumble, 1.0)), attack=0.004, power=1.6)


def sfx_combo():
    """A combo milestone (ticket 28): a quick bright three-note chime upward."""
    canvas = [0.0] * int(0.5 * SAMPLE_RATE)
    for index, name in enumerate(["E5", "G5", "C6"]):
        place(canvas, tone(name, 0.3, "sine"), index * 0.06, 0.45)
    return canvas


SFX = {
    "shield_up": sfx_shield_up,
    "boost_up": sfx_boost_up,
    "nuke": sfx_nuke,
    "combo": sfx_combo,
    "laser": sfx_laser,
    "leak": sfx_leak,
    "quiz_correct": sfx_quiz_correct,
    "quiz_wrong": sfx_quiz_wrong,
    "ui_click": sfx_ui_click,
    "ui_key": sfx_ui_key,
    "countdown": sfx_countdown,
    "launch": sfx_launch,
    "scene_cleared": sfx_scene_cleared,
    "victory": sfx_victory,
    "game_over": sfx_game_over,
}


def main():
    for name, build in sorted(SFX.items()):
        use_rng(name)
        write(SFX_DIR, name, build())
    # The armour hit is a set of takes, matched on loudness and written as they
    # are (write() would peak-normalise each one on its own and undo that).
    takes = []
    for take in range(len(ARMOUR_HIT_TAKES)):
        use_rng("armour_hit_%d" % (take + 1))
        takes.append(armour_hit(take))
    for take, buf in enumerate(master_family(takes, ARMOUR_HIT_LOUDNESS), start=1):
        write(SFX_DIR, "armour_hit_%d" % take, buf, peak=None)
    # The single file the takes replace, so it can't shadow them.
    for stale in ("armour_hit.wav", "armour_hit.wav.import"):
        if os.path.exists(os.path.join(SFX_DIR, stale)):
            os.remove(os.path.join(SFX_DIR, stale))


if __name__ == "__main__":
    main()
