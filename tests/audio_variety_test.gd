# gdUnit4 test suite for alien sound variety and the mix's safety net
# (tracker tickets 19 and 20).
#
# The failure this guards is the one the ticket was written about: every alien
# dying to the same sample, over and over, until the battle sounds like a fault
# — and a wave dying together stacking into distortion. Both are invisible in a
# headless run unless something checks them.
extends GdUnitTestSuite

## The alien sounds that come as sets of takes, and how many each needs at least.
const FAMILIES := {
	"alien_explode": 3,
	"carrier_explode": 3,
	"armour_hit": 3,
}
## Played this quiet, the tests make no audible noise on a dev machine.
const SILENT := -80.0


func after_test() -> void:
	for player in Audio._voices:
		player.stop()
	Audio.seed_sounds(randi())


func test_each_alien_sound_has_several_takes() -> void:
	for sound in FAMILIES:
		assert_int(Audio.variants_of(sound).size()) \
			.override_failure_message("'%s' needs at least %d takes" % [sound, FAMILIES[sound]]) \
			.is_greater_equal(FAMILIES[sound])


func test_a_take_never_plays_twice_running_and_every_take_gets_used() -> void:
	Audio.seed_sounds(7)
	for sound in FAMILIES:
		var used := {}
		var last := ""
		for n in 50:
			Audio.play(sound, SILENT)
			var take := Audio.last_take(sound)
			assert_str(take).is_not_equal(last)
			last = take
			used[take] = true
		assert_int(used.size()).is_equal(Audio.variants_of(sound).size())


func test_a_seeded_run_picks_the_same_takes() -> void:
	var runs: Array = []
	for attempt in 2:
		Audio.seed_sounds(42)
		Audio._last_take.clear()
		var picks: PackedStringArray = []
		for n in 12:
			Audio.play("alien_explode", SILENT)
			picks.append(Audio.last_take("alien_explode"))
		runs.append(picks)
	assert_array(runs[0]).is_equal(runs[1])


func test_a_sound_without_takes_plays_its_single_file() -> void:
	assert_array(Array(Audio.variants_of("laser"))).is_equal([Audio.SFX_PATH % "laser"])
	Audio.play("laser", SILENT)
	assert_str(Audio.last_take("laser")).is_equal(Audio.SFX_PATH % "laser")


func test_one_sound_never_stacks_past_the_cap() -> void:
	for n in Audio.MAX_SAME * 3:
		Audio.play("alien_explode", SILENT)
	# Exactly the cap: the extra plays restarted the oldest copies instead.
	assert_int(Audio.playing_count("alien_explode")).is_equal(Audio.MAX_SAME)
	# And it leaves the other voices for everything else.
	Audio.play("laser", SILENT)
	assert_int(Audio.playing_count("laser")).is_equal(1)


func test_the_armour_rings_higher_as_it_weakens() -> void:
	var carrier: Node3D = auto_free(load("res://scenes/OreCarrier.tscn").instantiate())
	add_child(carrier)
	var pitches: Array[float] = []
	for hits in [1, 2]:
		carrier._hits_taken = hits
		carrier._show_armour_damage()
		pitches.append(_latest_pitch("armour_hit"))
	assert_float(pitches[1]).is_greater(pitches[0])


func _latest_pitch(sound: String) -> float:
	var latest := -1
	for i in Audio._voices.size():
		if Audio._voice_sounds[i] == sound and (latest < 0 or Audio._voice_started[i] > Audio._voice_started[latest]):
			latest = i
	return Audio._voices[latest].pitch_scale


func test_nothing_leaves_the_kiosk_above_minus_one_dbfs() -> void:
	var master := AudioServer.get_bus_index("Master")
	var limiter: AudioEffectHardLimiter = null
	for i in AudioServer.get_bus_effect_count(master):
		if AudioServer.get_bus_effect(master, i) is AudioEffectHardLimiter:
			limiter = AudioServer.get_bus_effect(master, i)
	assert_object(limiter).override_failure_message("Master has no hard limiter").is_not_null()
	assert_float(limiter.ceiling_db).is_less_equal(-0.5)


func test_the_music_ducks_under_the_effects() -> void:
	var music := AudioServer.get_bus_index("Music")
	var ducking: AudioEffectCompressor = null
	for i in AudioServer.get_bus_effect_count(music):
		if AudioServer.get_bus_effect(music, i) is AudioEffectCompressor:
			ducking = AudioServer.get_bus_effect(music, i)
	assert_object(ducking).override_failure_message("Music has no ducking compressor").is_not_null()
	assert_str(String(ducking.sidechain)).is_equal("SFX")
	# What plays is file level + bus. tools/prepare_audio.py levels the beds
	# at least 5 dB quieter than the effects (MUSIC_TARGETS against
	# SFX_DEFAULT_TARGET), so the Music bus may sit up to 4 dB above SFX and
	# the bed still stays under them.
	assert_float(AudioServer.get_bus_volume_db(music)) \
		.is_less(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX")) + 4.0)
