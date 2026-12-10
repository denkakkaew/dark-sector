extends Node
## Every sound the game makes.
##
## An autoload for the same reason the router is one: sound outlives the screen
## that triggers it. An explosion started by an alien that is about to
## `queue_free()` itself has to keep playing after that node is gone, and the
## music bed has to survive the scene change from the quiz into the battle
## without a gap.
##
## Callers name a sound and nothing else — `Audio.play("laser")`. Where the file
## lives, which bus it goes to, how many can overlap and whether it exists at all
## are this file's problem. That indirection is what makes the placeholder set in
## `assets/audio/` replaceable a file at a time: drop in a new `laser.wav` and no
## script changes.
##
## **Where the sounds come from.** The music beds and the alien explosions are
## generated recordings, prepared by `tools/prepare_audio.py` (levelled, looped,
## split into takes); the rest are placeholders synthesised by
## `tools/gen_placeholder_audio.py`, there so the game can be tuned with sound in
## it rather than against silence.
##
## **Takes (ticket 20).** A sound can be a numbered set — `alien_explode_1.wav`
## … `_4.wav` — instead of one file. `play()` then picks a take at random, never
## the one it played last time, so a wave of explosions sounds like a fleet and
## not one sample on repeat. Takes are found by filename, so they are added or
## removed without touching code; a name with no numbered takes plays its single
## `name.wav` as before.
##
## **Overlap.** No more than `MAX_SAME` copies of one sound play at once: another
## restarts the oldest of them rather than stacking. The Master bus carries a
## hard limiter and the Music bus ducks under the effects
## (`default_bus_layout.tres`). Godot's web export plays samples without bus
## effects, so those two apply to the Windows kiosk build.

## Mute-all turned on or off (ticket 60): every MUTE control follows it.
signal muted_changed(muted: bool)

const SFX_PATH := "res://assets/audio/sfx/%s.wav"
const MUSIC_PATH := "res://assets/audio/music/%s.wav"

## Simultaneous sound effects. Scene 4 sends 26 aliens in, several can die in the
## same second, and each death is an explosion over a laser that is still
## ringing — so this is sized for a bad moment, not an average one.
const VOICES: int = 16
const MUSIC_FADE: float = 0.9
## The highest-numbered take `variants_of()` looks for (`name_1` … `name_8`).
const MAX_VARIANTS: int = 8
## Copies of one sound allowed to play at once (ticket 20).
const MAX_SAME: int = 4

## Buttons in this group are skipped by the automatic click below, because they
## have a sound of their own. The members are the sign-in keyboard's keys.
const NO_CLICK_GROUP := "silent_button"

## The buses the settings panel's sliders drive. Master is left to the room —
## it is what the mute switch and the staff turn down.
const SETTABLE_BUSES: PackedStringArray = ["Music", "SFX"]

var _voices: Array[AudioStreamPlayer] = []
var _next_voice: int = 0
## What each voice is playing (by sound name) and when it started, in plays,
## so the overlap cap can find the oldest copy of a sound.
var _voice_sounds: PackedStringArray = []
var _voice_started: PackedInt64Array = []
var _plays: int = 0
## Each name's takes, as paths, found once. Empty when the sound has no file.
var _variants: Dictionary = {}
## The take each name played last, so the next pick can avoid it.
var _last_take: Dictionary = {}
## The one random source for every pick and pitch jitter, so a test can seed it.
var _rng := RandomNumberGenerator.new()
var _music_players: Array[AudioStreamPlayer] = []
var _active_music: int = 0
var _current_bed: String = ""
var _music_tween: Tween
## Sounds already loaded, by name. Also caches the misses as `null`, so a missing
## file warns once instead of once per laser shot.
var _cache: Dictionary = {}
## The mix each bus was tuned to (`default_bus_layout.tres`), read once at
## startup. The settings panel's sliders are fractions *of this*, so the tuned
## balance between music and effects survives anyone dragging them.
var _default_db: Dictionary = {}
## Where each settings slider sits, 0–1. 1.0 is the venue level.
var _fractions: Dictionary = {}
## The staff's venue level for each bus (Config `kiosk`, ticket 56): the ceiling
## the visitors' sliders turn down from.
const VENUE_KEYS := {"Music": "music_level", "SFX": "effects_level"}


func _init() -> void:
	_rng.randomize()


func _ready() -> void:
	# Sound has to keep working while the tree is paused: the game-over card
	# pauses everything and is exactly where the game-over sting plays.
	process_mode = Node.PROCESS_MODE_ALWAYS

	for bus in SETTABLE_BUSES:
		var index := AudioServer.get_bus_index(bus)
		if index >= 0:
			_default_db[bus] = AudioServer.get_bus_volume_db(index)
			_fractions[bus] = 1.0
			_apply_bus(bus)
	Config.changed.connect(_on_config_changed)

	for i in VOICES:
		var player := AudioStreamPlayer.new()
		player.bus = "SFX"
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		_voices.append(player)
		_voice_sounds.append("")
		_voice_started.append(0)

	# Two music players rather than one, so a bed can fade out underneath the
	# next one fading in. Cutting from menu to battle on a single player is a
	# hole in the sound at the exact moment the game is trying to feel urgent.
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.bus = "Music"
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		_music_players.append(player)

	get_tree().node_added.connect(_on_node_added)
	# The boot scene is already in the tree by the time an autoload is ready, so
	# the opening bed is chosen from it rather than waiting for a transition that
	# will not come until the player presses START.
	call_deferred("_start_boot_music")


func _exit_tree() -> void:
	# Hygiene, not a fix. Quitting with the bed still playing makes Godot report
	# one leaked AudioStreamWAV at exit: the AudioServer holds the playback and
	# only lets go of it a few frames after the player stops, which is later than
	# any shutdown hook runs. Stopping the music a second *before* quitting
	# clears it, so it is a teardown-ordering artefact and not a real leak.
	#
	# Worth knowing when reading a headless run: one resource still in use at
	# exit is expected — two would be new.
	stop_music()
	for player in _voices:
		player.stop()
		player.stream = null
	for player in _music_players:
		player.stream = null
	_cache.clear()


## Play a one-shot effect.
##
## `pitch_jitter` spreads repeated plays of the same file around their own pitch.
## Without it the laser — five shots a second, all identical — stops sounding
## like a gun and starts sounding like a fault.
##
## `pitch` sets the pitch outright, before the jitter: an event that should
## *sound* different each time it happens (the ore carrier's armour ringing
## higher as it weakens) passes it, where `pitch_jitter` only keeps repeats from
## sounding identical.
func play(sound: String, volume_db: float = 0.0, pitch_jitter: float = 0.0, pitch: float = 1.0) -> void:
	var takes := variants_of(sound)
	if takes.is_empty():
		# Warns once and caches the miss, as any missing file does.
		_load(SFX_PATH % sound, sound)
		return
	var stream := _load(_pick_take(sound, takes), "")
	if stream == null:
		return
	var index := _voice_for(sound)
	var player := _voices[index]
	player.stop()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch if pitch_jitter <= 0.0 else pitch * _rng.randf_range(
		1.0 - pitch_jitter, 1.0 + pitch_jitter
	)
	_voice_sounds[index] = sound
	_plays += 1
	_voice_started[index] = _plays
	player.play()


## The takes a sound has, as file paths: `name_1.wav` … `name_N.wav` when it has
## numbered takes, else its single `name.wav`, else nothing. Found once.
func variants_of(sound: String) -> PackedStringArray:
	if _variants.has(sound):
		return _variants[sound]
	var takes: PackedStringArray = []
	for take in range(1, MAX_VARIANTS + 1):
		var path := SFX_PATH % ("%s_%d" % [sound, take])
		if ResourceLoader.exists(path):
			takes.append(path)
	if takes.is_empty() and ResourceLoader.exists(SFX_PATH % sound):
		takes.append(SFX_PATH % sound)
	_variants[sound] = takes
	return takes


## Whether `play(sound)` would make a sound.
func has_sound(sound: String) -> bool:
	return not variants_of(sound).is_empty()


## The take `play(sound)` used last, as a path; "" before the first play.
func last_take(sound: String) -> String:
	return _last_take.get(sound, "")


## How many copies of a sound are playing right now.
func playing_count(sound: String) -> int:
	var count := 0
	for i in _voices.size():
		if _voices[i].playing and _voice_sounds[i] == sound:
			count += 1
	return count


## Fix the random source, so a test hears the same picks every run.
func seed_sounds(seed_value: int) -> void:
	_rng.seed = seed_value


## A take at random, never the one this sound played last time.
func _pick_take(sound: String, takes: PackedStringArray) -> String:
	var pick := takes[0]
	if takes.size() > 1:
		var last: String = _last_take.get(sound, "")
		var choices: PackedStringArray = []
		for take in takes:
			if take != last:
				choices.append(take)
		pick = choices[_rng.randi_range(0, choices.size() - 1)]
	_last_take[sound] = pick
	return pick


## The voice a new copy of `sound` goes to. Under the cap, any free voice (or
## the oldest of all); at the cap, the oldest copy of this same sound restarts,
## so one sound can never crowd the others out or stack into distortion.
func _voice_for(sound: String) -> int:
	var copies := 0
	var oldest := -1
	for i in _voices.size():
		if _voices[i].playing and _voice_sounds[i] == sound:
			copies += 1
			if oldest < 0 or _voice_started[i] < _voice_started[oldest]:
				oldest = i
	if copies >= MAX_SAME:
		return oldest
	return _free_voice()


## Switch the music bed, cross-fading from whatever is playing.
##
## Asking for the bed that is already playing does nothing — that is what lets
## the router call this on every single transition without briefing → quiz →
## battle restarting the same loop three times.
func play_music(bed: String) -> void:
	if bed == _current_bed:
		return
	var stream := _load(MUSIC_PATH % bed, "music/" + bed)
	if stream == null:
		return
	_loop_forever(stream)

	var outgoing := _music_players[_active_music]
	_active_music = 1 - _active_music
	var incoming := _music_players[_active_music]
	_current_bed = bed

	incoming.stream = stream
	incoming.volume_db = -40.0
	incoming.play()

	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = create_tween().set_parallel(true)
	_music_tween.tween_property(incoming, "volume_db", 0.0, MUSIC_FADE)
	if outgoing.playing:
		_music_tween.tween_property(outgoing, "volume_db", -40.0, MUSIC_FADE)
		_music_tween.chain().tween_callback(outgoing.stop)


func stop_music() -> void:
	_current_bed = ""
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	for player in _music_players:
		player.stop()


## Which bed belongs to a screen. One function so the router and the boot path
## can't disagree about it.
##
## Three beds (ticket 19): `battle` under the shooting; `learn`, the calmest,
## under the screens a child reads on (the briefing's fact, the quiz, the space
## facts); `menu` everywhere else (the attract screen, sign-in, results). The
## briefing and the quiz share `learn`, so it plays on unbroken between them.
func bed_for_scene(scene_path: String) -> String:
	if scene_path == SceneRouter.GAME:
		return "battle"
	if scene_path in [SceneRouter.BRIEFING, SceneRouter.QUIZ, SceneRouter.SPACE_FACTS]:
		return "learn"
	return "menu"


func set_bus_volume(bus_name: String, volume_db: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index >= 0:
		AudioServer.set_bus_volume_db(index, volume_db)


## Set a bus from the visitor's settings slider. `fraction` is of the venue
## level staff set (`venue_level()`), which is itself a fraction of the tuned
## mix in `default_bus_layout.tres`: 1.0 is the venue level, lower turns it
## down, 0 silences it. There is deliberately no way *above* it — a child at a
## kiosk in a shared hall does not get to make it louder.
func set_volume_fraction(bus_name: String, fraction: float) -> void:
	if AudioServer.get_bus_index(bus_name) < 0 or not _default_db.has(bus_name):
		return
	_fractions[bus_name] = clampf(fraction, 0.0, 1.0)
	_apply_bus(bus_name)


## The staff's level for a bus, 0–1 of the tuned mix; 1.0 for a bus staff
## don't set.
func venue_level(bus_name: String) -> float:
	if not VENUE_KEYS.has(bus_name):
		return 1.0
	return clampf(Config.get_float("kiosk", VENUE_KEYS[bus_name]), 0.0, 1.0)


## The bus's level as a fraction of the tuned mix: venue × visitor.
func effective_fraction(bus_name: String) -> float:
	return venue_level(bus_name) * volume_fraction(bus_name)


func _apply_bus(bus_name: String) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0 or not _default_db.has(bus_name):
		return
	var level := effective_fraction(bus_name)
	# linear_to_db(0) is -inf; muting the bus says the same thing without it.
	AudioServer.set_bus_mute(index, level <= 0.0)
	if level > 0.0:
		AudioServer.set_bus_volume_db(index, _default_db[bus_name] + linear_to_db(level))


func _on_config_changed(section: String, key: String) -> void:
	if section != "kiosk":
		return
	for bus in VENUE_KEYS:
		if VENUE_KEYS[bus] == key:
			_apply_bus(bus)


func volume_fraction(bus_name: String) -> float:
	return _fractions.get(bus_name, 1.0)


## Everything off, from the settings panel. On Master, so it silences music and
## effects together without touching where either slider sits.
func set_muted(muted: bool) -> void:
	var bus := AudioServer.get_bus_index("Master")
	if AudioServer.is_bus_mute(bus) == muted:
		return
	AudioServer.set_bus_mute(bus, muted)
	muted_changed.emit(muted)


func toggle_muted() -> void:
	set_muted(not is_muted())


func is_muted() -> bool:
	return AudioServer.is_bus_mute(AudioServer.get_bus_index("Master"))


## Back to the venue level, sound on. `IdleWatch` calls this on its reset, so
## the next child does not walk up to a kiosk the last one left silent.
func reset_to_defaults() -> void:
	for bus in _default_db:
		set_volume_fraction(bus, 1.0)
	set_muted(false)


func _start_boot_music() -> void:
	var current := get_tree().current_scene
	if current != null:
		play_music(bed_for_scene(current.scene_file_path))


## Round-robin, preferring a player that has finished.
##
## When every voice is busy the oldest is stolen rather than the sound being
## dropped. On a screen full of explosions a missing explosion is more obvious
## than a truncated one.
func _free_voice() -> int:
	for i in _voices.size():
		var index := (_next_voice + i) % _voices.size()
		if not _voices[index].playing:
			_next_voice = (index + 1) % _voices.size()
			return index
	var stolen := _next_voice
	_next_voice = (_next_voice + 1) % _voices.size()
	return stolen


func _load(path: String, key: String) -> AudioStream:
	if key.is_empty():
		key = path
	if _cache.has(key):
		return _cache[key]
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
	if stream == null:
		# Deliberately a warning and not an error, and cached so it is printed
		# once. A sound file that hasn't been dropped in yet must never be the
		# reason a child's game stops — the game plays fine silent.
		push_warning("Audio: no sound at %s — playing nothing for '%s'." % [path, key])
	_cache[key] = stream
	return stream


## Make an imported WAV loop, in code rather than through import settings.
##
## A file that carries its own loop points (a `smpl` chunk, which
## `tools/prepare_audio.py` writes: the intro plays once, then the body loops
## from a beat-matched point) is imported looping already and left alone.
## Anything else loops whole, set here rather than through the `.import` file,
## which is easy to lose in a reimport, so a dropped-in file just works.
func _loop_forever(stream: AudioStream) -> void:
	var wav := stream as AudioStreamWAV
	if wav == null:
		# .ogg and .mp3 carry their own loop flag, which the importer honours.
		return
	if wav.loop_mode == AudioStreamWAV.LOOP_FORWARD:
		return
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = int(wav.get_length() * wav.mix_rate)


## Give every button in the game its click, wherever it is built.
##
## The alternative was a line in each of the seven screens plus the two sign-in
## key builders, and a click missing from whichever one gets added next. Buttons
## opt out by joining `silent_button`; nothing else about them changes, and the
## sound is attached rather than the press being intercepted, so a button whose
## handler frees its own screen still makes its noise.
func _on_node_added(node: Node) -> void:
	var button := node as BaseButton
	if button == null or button.is_in_group(NO_CLICK_GROUP):
		return
	button.pressed.connect(_on_any_button_pressed)


func _on_any_button_pressed() -> void:
	play("ui_click")
