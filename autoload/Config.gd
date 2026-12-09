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
## is read once, at startup. A value out of range is clamped, and an unknown key
## or a value of the wrong type is ignored, each with a `push_warning`: like a
## missing sound, a bad setting must never stop the kiosk.
##
## Loaded first of the autoloads, so any of the others may read it.

const OVERRIDE_PATH := "user://game.cfg"

## section -> key -> {default, min, max, doc}. A key whose `off` is true also
## accepts 0, meaning "never", below its `min`.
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
	},
	"testing": {
		"quiz_seed": {
			"default": 0, "min": 1, "max": 2147483647, "off": true,
			"doc": "Seed for the quiz draw, so a dev session replays the same questions. Debug builds only; 0 = random.",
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
	_values = {}
	for section in DEFAULTS:
		_values[section] = {}
		for key in DEFAULTS[section]:
			_values[section][key] = DEFAULTS[section][key]["default"]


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
		_values[section][key] = _typed(spec, 0.0)
		return true
	var clamped := clampf(number, float(spec["min"]), float(spec["max"]))
	if clamped != number:
		push_warning("Config: [%s] %s = %s is outside %s-%s; using %s" % [
			section, key, value, spec["min"], spec["max"], clamped
		])
	_values[section][key] = _typed(spec, clamped)
	return true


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
