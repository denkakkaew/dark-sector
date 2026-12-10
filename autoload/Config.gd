extends Node
## The kiosk's tunable settings, in one place (tracker ticket 18).
##
## Every setting is declared in `DEFAULTS` below: its default, the range it may
## take and what it does. That table is the documentation. Screens read a value
## through `get_float()` / `get_int()` and never keep their own copy, so changing
## a default here changes the game everywhere.
##
## Staff can override any of them without a rebuild by writing `OVERRIDE_PATH`,
## an ordinary ConfigFile:
##
##     [timing]
##     quiz_min_read_seconds=5.0
##
## On Windows `user://` is `%APPDATA%\Godot\app_userdata\Dark Sector\`. The file
## is read once, at startup. The staff calibration screen writes its `display`
## section back with `save_section()`; ConfigFile rewrites the whole file when
## it does, so hand-written comments in it are lost, though every other
## section's values are kept. A value out of range is clamped, and an unknown key
## or a value of the wrong type is ignored, each with a `push_warning`: like a
## missing sound, a bad setting must never stop the kiosk.
##
## Loaded first of the autoloads, so any of the others may read it. Anything
## that must follow a value live (the display grade) listens to `changed`.

## A value really changed, by `set_value()`, a file or `reset_to_defaults()`.
signal changed(section: String, key: String)

const OVERRIDE_PATH := "user://game.cfg"

## section -> key -> {default, min, max, doc}. A key whose `off` is true also
## accepts 0, meaning "never", below its `min`. `applies` says when a change
## takes effect, for the staff screen (ticket 56): missing means at once (the
## next time the game reads it), "next_game" from the next battle (it is read
## as a scene starts), "next_save" at the board's next save. None needs a
## restart. A key whose `toggle` is true is 0 = off, 1 = on.
const DEFAULTS := {
	"timing": {
		"briefing_min_read_seconds": {
			"default": 3.0, "min": 0.0, "max": 30.0,
			"doc": "Seconds the briefing is up before LET'S GO can be tapped.",
		},
		"briefing_auto_advance_seconds": {
			"default": 0.0, "min": 10.0, "max": 600.0, "off": true,
			"doc": "Seconds after LET'S GO unlocks before the countdown starts by itself. 0 = never.",
		},
		"briefing_countdown_seconds": {
			"default": 5, "min": 0, "max": 10,
			"doc": "The countdown from LET'S GO into the quiz. 0 goes straight in.",
		},
		"quiz_min_read_seconds": {
			"default": 3.0, "min": 0.0, "max": 30.0,
			"doc": "Seconds the answer review is up before NEXT can be tapped.",
		},
		"quiz_auto_advance_seconds": {
			"default": 0.0, "min": 10.0, "max": 600.0, "off": true,
			"doc": "Seconds after NEXT unlocks before the review moves on by itself. 0 = never.",
		},
		"quiz_countdown_seconds": {
			"default": 3, "min": 0, "max": 5,
			"doc": "The countdown from NEXT into the battle. 0 goes straight in.",
		},
		"staff_hold_seconds": {
			"default": 5.0, "min": 3.0, "max": 15.0,
			"doc": "Seconds staff hold the title's version stamp to open the display calibration screen.",
		},
		# The unattended-kiosk reset (ticket 50).
		"idle_seconds": {
			"default": 90.0, "min": 30.0, "max": 300.0,
			"doc": "Seconds with no touch before the kiosk goes back to the title, clearing the visitor's name and choices. On the title it quietly resets the settings and the name instead.",
		},
		"idle_warning_seconds": {
			"default": 12.0, "min": 5.0, "max": 30.0,
			"doc": "How long the 'still there?' countdown shows before that reset, counted inside idle_seconds.",
		},
	},
	# Venue readability (ticket 13): a grade over the whole picture plus the
	# targeted fixes. Tuned on site from the calibration screen, never by a
	# visitor: the idle reset leaves this section alone.
	"display": {
		"brightness": {
			"default": 1.0, "min": 0.7, "max": 1.5,
			"doc": "Multiplies the whole picture. 1 = unchanged; above 1 fights glare, at the cost of clipping highlights.",
		},
		"contrast": {
			"default": 1.12, "min": 0.7, "max": 1.5,
			"doc": "Spreads tones away from mid-grey. 1 = unchanged.",
		},
		"saturation": {
			"default": 1.2, "min": 0.5, "max": 1.5,
			"doc": "Colour strength. 1 = unchanged; glare washes colour out, so a little above 1 helps.",
		},
		"shadow_lift": {
			"default": 0.85, "min": 0.5, "max": 1.0,
			"doc": "Gamma on the dark tones. 1 = unchanged; lower lifts shadows so dark scenery and ships stay visible under reflections.",
		},
		"alien_rim": {
			"default": 0.8, "min": 0.0, "max": 1.0,
			"doc": "Strength of the rim round each alien ship in battle. 0 = no rim.",
		},
		"hud_backing": {
			"default": 0.7, "min": 0.0, "max": 0.9,
			"doc": "Opacity of the dark strip behind the battle's top bar (energy, scene, timer, score). 0 = none.",
		},
		"alien_glow": {
			"default": 0.0, "min": 0.0, "max": 1.0,
			"doc": "How much each alien ship lights itself in its own colours, so it never goes dark against a dark sky. 0 = lit by the scene only, as the models were exported (the default; 0.25 suits a bright hall).",
		},
	},
	# The fleet (ticket 21). A balance setting, not a display one: bigger ships
	# are easier to hit, so it is the config file's, not the calibration screen's.
	"aliens": {
		"scale": {
			"default": 1.0, "min": 1.0, "max": 2.0,
			"doc": "How much bigger than its model every alien ship flies (hit box, explosion and clearance follow). 1 = the models' own size (the default; 1.6 makes them easy to spot on a big screen).",
		},
		"hitbox_scale": {
			"default": 1.25, "min": 1.0, "max": 1.6,
			"doc": "How much bigger than the ship a laser can hit (ticket 39), for little fingers. 1 = exactly the ship. Only the hit box grows: the ship's look and spacing do not.",
		},
		"aim_assist_degrees": {
			"default": 8.0, "min": 0.0, "max": 35.0,
			"doc": "A shot this close (in degrees) to a ship, seen from the player's eye, snaps onto it; further off, it flies where the finger is. 0 = no help.",
		},
	},
	# The battle's pace (tickets 40-42): one set of settings for all four scenes,
	# as multipliers on each scene's own table, so the designed rise in difficulty
	# from ISS to Earth is kept. Read at the start of each scene, so a change
	# takes effect from the next one.
	"waves": {
		"waves_per_scene": {
			"applies": "next_game", "default": 1, "min": 1, "max": 5,
			"doc": "How many waves each scene's aliens come in, with a short break and a banner between them. 1 = one continuous stream.",
		},
		"wave_break_seconds": {
			"applies": "next_game", "default": 2.0, "min": 1.0, "max": 5.0,
			"doc": "The breather between waves.",
		},
		"alien_count": {
			"applies": "next_game", "default": 1.0, "min": 0.5, "max": 1.5,
			"doc": "Multiplies how many aliens each scene sends (ISS 12, Moon 16, Mars 20, Earth 26 at 1).",
		},
		"spawn_interval": {
			"applies": "next_game", "default": 1.0, "min": 0.5, "max": 1.5,
			"doc": "Multiplies the time between one alien and the next. Below 1 = they come faster.",
		},
		"alien_speed": {
			"applies": "next_game", "default": 1.0, "min": 0.5, "max": 1.5,
			"doc": "Multiplies how fast the aliens fly.",
		},
		"time_limit_seconds": {
			"applies": "next_game", "default": 60.0, "min": 20.0, "max": 120.0,
			"doc": "The longest a scene's battle can last; it ends (as held) when the time is up.",
		},
	},
	# The visitors' EASY / MEDIUM / HARD (ticket 42): EASY slows the aliens and
	# spaces them out, HARD speeds both up; MEDIUM is the tuned game.
	"difficulty": {
		"easy_scale": {
			"applies": "next_game", "default": 0.8, "min": 0.5, "max": 1.0,
			"doc": "EASY: alien speed times this, and the time between aliens divided by it.",
		},
		"hard_scale": {
			"applies": "next_game", "default": 1.2, "min": 1.0, "max": 1.5,
			"doc": "HARD: alien speed times this, and the time between aliens divided by it.",
		},
	},
	# The ranking board's storage (ticket 48). Measured on the development PC:
	# about 208 bytes a row; saving a run takes ~48 ms at 1,000 rows, ~77 ms at
	# 2,000 and ~340 ms at 10,000, which is where the ceiling comes from.
	"leaderboard": {
		"max_entries": {
			"applies": "next_save", "default": 1000, "min": 20, "max": 2000,
			"doc": "Most scores kept on the board, best first. A run below the lowest of a full board is not stored; lowering this drops the lowest at the next save (the copy before is kept as .bak).",
		},
	},
	# Non-audio feedback (ticket 34): what a child sees when the hall is too loud
	# to hear the game.
	"feedback": {
		"shake": {
			"default": 1.0, "min": 0.0, "max": 1.0,
			"doc": "Strength of the camera shake on kills, big kills and leaks (ticket 34). 1 = the tuned, restrained shake; 0 = none, for reduced motion.",
		},
		"popup_scale": {
			"default": 1.4, "min": 0.8, "max": 2.0,
			"doc": "Size of the score numbers that pop where a ship is shot down (and the red energy loss), so they read without sound. 1 = 30 px.",
		},
		"popup_seconds": {
			"default": 1.1, "min": 0.5, "max": 2.0,
			"doc": "How long a score number stays up as it rises and fades.",
		},
	},
	# The battle's items (tickets 25-27, 43-44): fixed charges each scene, not
	# carried over. SHIELD and BOOST work on a tap; NUKE needs a hold.
	"items": {
		"shield_charges": {
			"applies": "next_game", "default": 2, "min": 0, "max": 5,
			"doc": "SHIELD uses each scene. While it is up, aliens that get through cost no energy.",
		},
		"boost_charges": {
			"applies": "next_game", "default": 2, "min": 0, "max": 5,
			"doc": "BOOST uses each scene. While it runs, the turret fires faster.",
		},
		"nuke_charges": {
			"applies": "next_game", "default": 1, "min": 0, "max": 5,
			"doc": "NUKE uses each scene. It destroys every alien in the air, scored as normal kills.",
		},
		"shield_seconds": {
			"default": 6.0, "min": 2.0, "max": 20.0,
			"doc": "How long one SHIELD lasts.",
		},
		"boost_seconds": {
			"default": 6.0, "min": 2.0, "max": 20.0,
			"doc": "How long one BOOST lasts.",
		},
		"boost_fire_rate": {
			"default": 2.0, "min": 1.2, "max": 4.0,
			"doc": "How many times faster the turret fires during a BOOST.",
		},
		"nuke_hold_seconds": {
			"default": 1.0, "min": 0.5, "max": 3.0,
			"doc": "How long NUKE must be held down to go off, so an accidental touch never fires it.",
		},
	},
	# The combo (ticket 28): kills in quick succession, worth a bonus at milestones.
	"combo": {
		"window_seconds": {
			"default": 2.0, "min": 0.5, "max": 5.0,
			"doc": "A kill within this many seconds of the last one adds to the combo; a longer gap (or an alien getting through) resets it.",
		},
		"milestone_every": {
			"default": 5, "min": 2, "max": 20,
			"doc": "Every this-many in a row is a milestone: a bonus and a big 'great!' pop.",
		},
		"bonus_per_step": {
			"default": 50, "min": 0, "max": 500,
			"doc": "Milestone bonus per combo step: at x10 with 50, the bonus is +500. 0 = combo shown but worth no points.",
		},
	},
	# The kiosk itself (tickets 55, 56): the venue's sound level and the
	# lockdown switches, on the staff screen's system tab. The levels are a
	# ceiling for the visitors' Settings sliders, which turn down from here; the
	# idle reset puts visitors back to this level, never above it. The tuned mix
	# sits just under Master's limiter, so a hall that needs it louder turns up
	# the speakers, not these.
	"kiosk": {
		"music_level": {
			"default": 1.0, "min": 0.0, "max": 1.0,
			"doc": "Music level for this venue, as a fraction of the tuned mix. 1 = the mix as tuned; 0 = no music. Visitors can only turn it down from here.",
		},
		"effects_level": {
			"default": 1.0, "min": 0.0, "max": 1.0,
			"doc": "Sound-effects level for this venue, as a fraction of the tuned mix. 1 = the mix as tuned; 0 = no effects. Visitors can only turn it down from here.",
		},
		"hide_cursor": {
			"default": 1, "min": 0, "max": 1, "toggle": true,
			"doc": "1 hides the mouse pointer (touch and a mouse still work). Release builds only, so development keeps its cursor.",
		},
		"keep_fullscreen": {
			"default": 1, "min": 0, "max": 1, "toggle": true,
			"doc": "1 puts the game back to full screen whenever it is shown in a window or brought back from minimised. Release builds only.",
		},
	},
	"testing": {
		"quiz_seed": {
			"default": 0, "min": 1, "max": 2147483647, "off": true,
			"doc": "Seed for the quiz draw, so a dev session replays the same questions. Debug builds only; 0 = random.",
		},
		"show_hitboxes": {
			"default": 0, "min": 0, "max": 1,
			"doc": "1 draws every alien's hit box as a wireframe (ticket 39). Debug builds only; F3 toggles it there too.",
		},
	},
}

## The live values, section -> key -> value.
var _values := {}


func _ready() -> void:
	reset_to_defaults()
	if FileAccess.file_exists(OVERRIDE_PATH):
		load_from(OVERRIDE_PATH)


## Every setting back to its default.
func reset_to_defaults() -> void:
	var before := _values
	_values = {}
	for section in DEFAULTS:
		_values[section] = {}
		for key in DEFAULTS[section]:
			_values[section][key] = DEFAULTS[section][key]["default"]
			if before.has(section) and before[section].get(key) != _values[section][key]:
				changed.emit(section, key)


## A setting's default, as `DEFAULTS` declares it.
func default_of(section: String, key: String) -> Variant:
	if not DEFAULTS.has(section) or not DEFAULTS[section].has(key):
		push_error("Config: no setting [%s] %s" % [section, key])
		return 0
	return DEFAULTS[section][key]["default"]


## Write one section's current values into the ConfigFile at `path`, keeping
## the file's other sections. Returns false (with a warning) when it can't be
## written; the values stay live either way.
func save_section(section: String, path: String = OVERRIDE_PATH) -> bool:
	if not _values.has(section):
		push_error("Config: no section [%s] to save" % section)
		return false
	var file := ConfigFile.new()
	if FileAccess.file_exists(path):
		var read_error := file.load(path)
		if read_error != OK:
			# Kept, not dropped: staff may have hand-written settings in it.
			var kept := "%s.corrupt-%s" % [path, Time.get_datetime_string_from_system().replace(":", "")]
			DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(kept))
			push_warning("Config: could not read %s (error %d); kept it as %s and writing it fresh" % [path, read_error, kept])
			file = ConfigFile.new()
	for key in _values[section]:
		file.set_value(section, key, _values[section][key])
	# Through SafeFile, so a failed save leaves the old file whole.
	if SafeFile.write_text(path, file.encode_to_text()) != OK:
		push_warning("Config: could not write %s (%s); settings not saved" % [path, SafeFile.last_error])
		return false
	return true


## Read overrides from a ConfigFile on top of the current values. Returns false
## when the file can't be read at all.
func load_from(path: String) -> bool:
	var file := ConfigFile.new()
	var error := file.load(path)
	if error != OK:
		push_warning("Config: could not read %s (error %d); keeping the defaults" % [path, error])
		return false
	for section in file.get_sections():
		for key in file.get_section_keys(section):
			set_value(section, key, file.get_value(section, key))
	return true


## Set one value, checked against `DEFAULTS`. Returns false when it was ignored.
func set_value(section: String, key: String, value: Variant) -> bool:
	if not DEFAULTS.has(section) or not DEFAULTS[section].has(key):
		push_warning("Config: unknown setting [%s] %s; ignored" % [section, key])
		return false
	var spec: Dictionary = DEFAULTS[section][key]
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		push_warning("Config: [%s] %s must be a number, not %s; ignored" % [section, key, value])
		return false
	var number := float(value)
	if spec.get("off", false) and number == 0.0:
		_store(section, key, _typed(spec, 0.0))
		return true
	var clamped := clampf(number, float(spec["min"]), float(spec["max"]))
	if clamped != number:
		push_warning("Config: [%s] %s = %s is outside %s-%s; using %s" % [
			section, key, value, spec["min"], spec["max"], clamped
		])
	_store(section, key, _typed(spec, clamped))
	return true


func _store(section: String, key: String, value: Variant) -> void:
	if _values[section][key] == value:
		return
	_values[section][key] = value
	changed.emit(section, key)


func get_float(section: String, key: String) -> float:
	return float(_lookup(section, key))


func get_int(section: String, key: String) -> int:
	return int(_lookup(section, key))


func _lookup(section: String, key: String) -> Variant:
	if not _values.has(section) or not _values[section].has(key):
		# A typo in a caller, not in a staff file, so loud.
		push_error("Config: no setting [%s] %s" % [section, key])
		return 0
	return _values[section][key]


## Integer settings stay integers, so a countdown never shows "3.0".
func _typed(spec: Dictionary, number: float) -> Variant:
	return roundi(number) if typeof(spec["default"]) == TYPE_INT else number
