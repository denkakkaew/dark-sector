# gdUnit4 test suite: the sound files themselves meet tickets 19 and 20.
#
# It reads every .wav under assets/audio/ (16-bit PCM, mono or stereo) and
# measures it, so it holds every file — the generated recordings prepared by
# tools/prepare_audio.py, the synthesised placeholders and anything dropped in
# later — to the same bar: no clipping, the takes of one alien sound as loud as
# each other and not harsh, music beds long and looping without a click at
# their loop point. A file in a format it can't read is skipped with a warning
# rather than failed: Godot may well play it, and an ear has to judge it.
extends GdUnitTestSuite

const SFX_DIR := "res://assets/audio/sfx/"
const MUSIC_DIR := "res://assets/audio/music/"
## -1 dBFS, with a hair for 16-bit rounding.
const PEAK_CEILING := 0.8913 * 1.002
const FAMILIES: PackedStringArray = ["alien_explode", "carrier_explode", "armour_hit"]
## How far apart (dB) the takes of one sound may be in loudness.
const FAMILY_SPREAD_DB := 1.5
## Top-end share (see `_top_end`) above which an alien sound reads as harsh.
## A 3 kHz tone at 22 kHz is about 0.83; the generated explosions measure ~0.13.
const HARSH := 0.45
const MIN_LOOP_SECONDS := 20.0


## A 16-bit PCM WAV: {"samples": mono mix, "rate", "loop": [start, end] or []},
## or null if it isn't one.
static func read_wav(path: String) -> Variant:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 44 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF":
		return null
	var at := 12
	var channels := 0
	var bits := 0
	var rate := 0
	var loop: Array = []
	var samples := PackedFloat32Array()
	while at + 8 <= bytes.size():
		var id := bytes.slice(at, at + 4).get_string_from_ascii()
		var size := bytes.decode_u32(at + 4)
		var body := at + 8
		if id == "fmt ":
			if bytes.decode_u16(body) != 1:
				return null
			channels = bytes.decode_u16(body + 2)
			rate = bytes.decode_u32(body + 4)
			bits = bytes.decode_u16(body + 14)
		elif id == "smpl" and bytes.decode_u32(body + 28) > 0:
			loop = [bytes.decode_u32(body + 36 + 8), bytes.decode_u32(body + 36 + 12)]
		elif id == "data":
			if bits != 16 or channels < 1:
				return null
			var frames := size / (2 * channels)
			samples.resize(frames)
			var scale := 1.0 / (32768.0 * channels)
			for i in frames:
				var total := 0
				for c in channels:
					total += bytes.decode_s16(body + (i * channels + c) * 2)
				samples[i] = total * scale
		at = body + size + (size % 2)
	if samples.is_empty():
		return null
	return {"samples": samples, "rate": rate, "loop": loop}


static func _peak(x: PackedFloat32Array) -> float:
	var top := 0.0
	for s in x:
		top = maxf(top, absf(s))
	return top


## The loudest 0.4 s of RMS, in dB.
static func _loudness(x: PackedFloat32Array, rate: int) -> float:
	var n := x.size()
	var size := mini(n, int(0.4 * rate))
	var hop := maxi(1, size / 4)
	var sums := PackedFloat64Array()
	sums.resize(n + 1)
	sums[0] = 0.0
	for i in n:
		sums[i + 1] = sums[i] + x[i] * x[i]
	var best := 0.0
	var start := 0
	while start + size <= n:
		best = maxf(best, (sums[start + size] - sums[start]) / size)
		start += hop
	return 10.0 * log(best + 1e-12) / log(10.0)


## RMS in dB over [from, to).
static func _rms_db(x: PackedFloat32Array, from: int, to: int) -> float:
	var total := 0.0
	for i in range(from, to):
		total += x[i] * x[i]
	return 10.0 * log(total / maxi(1, to - from) + 1e-12) / log(10.0)


## RMS of the sample-to-sample difference over the RMS, over [from, to): how
## much energy sits up top (low rumble ~0, a 1 kHz tone at 44 kHz ~0.14,
## white noise ~1.41).
static func _top_end(x: PackedFloat32Array, from: int, to: int) -> float:
	var energy := 0.0
	var steps := 0.0
	for i in range(maxi(from, 1), to):
		energy += x[i] * x[i]
		steps += (x[i] - x[i - 1]) * (x[i] - x[i - 1])
	return sqrt(steps / (energy + 1e-12))


func _all_wavs(dir: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".wav"):
			out.append(dir + file)
	return out


func _measure(path: String) -> Variant:
	var wav: Variant = read_wav(path)
	if wav == null:
		push_warning("audio_levels_test: can't read %s as 16-bit PCM; skipped" % path)
	return wav


func test_no_sound_file_clips() -> void:
	for path in _all_wavs(SFX_DIR) + _all_wavs(MUSIC_DIR):
		var wav: Variant = _measure(path)
		if wav == null:
			continue
		var peak := _peak(wav["samples"])
		assert_float(peak) \
			.override_failure_message("%s peaks at %.1f dBFS, above -1" % [path, linear_to_db(peak)]) \
			.is_less_equal(PEAK_CEILING)


func test_each_alien_sounds_takes_are_equally_loud_and_not_harsh() -> void:
	for family in FAMILIES:
		var loudest := -200.0
		var quietest := 200.0
		for path in Audio.variants_of(family):
			var wav: Variant = _measure(path)
			if wav == null:
				continue
			var x: PackedFloat32Array = wav["samples"]
			var loudness := _loudness(x, wav["rate"])
			loudest = maxf(loudest, loudness)
			quietest = minf(quietest, loudness)
			assert_float(_top_end(x, 0, x.size())) \
				.override_failure_message("%s is harsh at the top" % path) \
				.is_less_equal(HARSH)
		assert_float(loudest - quietest) \
			.override_failure_message("%s's takes differ by %.1f dB" % [family, loudest - quietest]) \
			.is_less_equal(FAMILY_SPREAD_DB)


func test_every_music_bed_loops_long_and_without_a_click() -> void:
	for path in _all_wavs(MUSIC_DIR):
		var wav: Variant = _measure(path)
		if wav == null:
			continue
		var x: PackedFloat32Array = wav["samples"]
		var rate: int = wav["rate"]
		# Loop points from the file when it has them (an intro that plays once),
		# else the whole file.
		var start: int = wav["loop"][0] if not wav["loop"].is_empty() else 0
		var end: int = mini(wav["loop"][1], x.size()) if not wav["loop"].is_empty() else x.size()
		assert_float((end - start) / float(rate)) \
			.override_failure_message("%s loops after only %.1f s" % [path, (end - start) / float(rate)]) \
			.is_greater_equal(MIN_LOOP_SECONDS)
		# The jump from the loop's last sample back to its first must be no
		# bigger than an ordinary step in the music around it.
		var steps := PackedFloat32Array()
		for i in range(maxi(1, end - rate * 5), end):
			steps.append(absf(x[i] - x[i - 1]))
		steps.sort()
		var ordinary := steps[int(steps.size() * 0.99)]
		assert_float(absf(x[start] - x[end - 1])) \
			.override_failure_message("%s clicks at its loop point" % path) \
			.is_less_equal(ordinary)


func test_the_game_loads_each_bed_with_its_loop_points() -> void:
	# The intro must play once and the loop start where the file says: the
	# importer has to have read the smpl chunk, and Audio mustn't override it.
	for path in _all_wavs(MUSIC_DIR):
		var wav: Variant = _measure(path)
		if wav == null or wav["loop"].is_empty():
			continue
		var stream := load(path) as AudioStreamWAV
		assert_object(stream).is_not_null()
		Audio._loop_forever(stream)
		assert_int(stream.loop_mode).is_equal(AudioStreamWAV.LOOP_FORWARD)
		assert_int(stream.loop_begin).is_equal(wav["loop"][0])


func test_the_reading_bed_is_the_gentlest() -> void:
	var learn: Variant = _measure(MUSIC_DIR + "learn.wav")
	var battle: Variant = _measure(MUSIC_DIR + "battle.wav")
	if learn == null or battle == null:
		return
	var a: PackedFloat32Array = learn["samples"]
	var b: PackedFloat32Array = battle["samples"]
	var seconds := 20 * int(learn["rate"])
	assert_float(_rms_db(a, a.size() / 2 - seconds / 2, a.size() / 2 + seconds / 2)) \
		.is_less(_rms_db(b, b.size() / 2 - seconds / 2, b.size() / 2 + seconds / 2))
	assert_float(_top_end(a, a.size() / 2 - seconds / 2, a.size() / 2 + seconds / 2)) \
		.is_less(_top_end(b, b.size() / 2 - seconds / 2, b.size() / 2 + seconds / 2))
