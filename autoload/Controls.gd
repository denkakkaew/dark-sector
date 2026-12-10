extends Node
## Keyboard and gamepad as a fallback to touch (ticket 62).
##
## Touch is how the kiosk is played; this is what keeps it playable when the
## panel's touch layer fails, or on a kiosk built with a stick and buttons.
##
## **Actions.** Every game action and its default keys and buttons are in
## `ACTIONS`, written in the same words staff use to change them. The actions
## are made here at start, not in project.godot, so the table is the one place
## a binding lives. Menus use Godot's own `ui_*` actions (arrows and Tab, Enter
## and Space, Esc; D-pad, left stick, A and B), which `OVERRIDABLE_UI` lets
## staff rebind as well.
##
## **Staff overrides,** `user://controls.cfg`, read once at start:
##     [bindings]
##     fire="Space, Enter, pad:a, pad:rt"
##     [aim]
##     speed=700
##     deadzone=0.25
## A binding is a comma-separated list of tokens: a key name as Godot spells it
## ("Space", "Left", "A", "1", "Escape"), matched by its *position* on the
## keyboard so a Thai layout doesn't move it; `pad:a|b|x|y|lb|rb|back|start|ls|
## rs|up|down|left|right` for a gamepad button; `pad:lx-|lx+|ly-|ly+|rx-|rx+|
## ry-|ry+|lt|rt` for a stick direction or a trigger. A line that doesn't parse
## is a push_warning and that action keeps its defaults, never a stop — the
## same rule as game.cfg.
##
## **Input mode.** `mode` follows the last real input: a touch or a mouse
## click is TOUCH, a key KEYS, a gamepad PAD. Screens call `offer_focus()` with
## their main button instead of grabbing focus: in a debug build, or once
## someone uses keys or a pad, the button takes focus and shows its ring; on a
## touch kiosk nothing does. Switching to keys or a pad with nothing focused
## focuses the last control offered (and that first press only shows it);
## switching back to touch drops a button's focus, so no ring is left behind.

signal mode_changed(mode: Mode)

enum Mode { TOUCH, KEYS, PAD }

const FILE_PATH := "user://controls.cfg"

## Game actions and their defaults, in controls.cfg's own words.
const ACTIONS := {
	"aim_left": "Left, A, pad:lx-, pad:left",
	"aim_right": "Right, D, pad:lx+, pad:right",
	"aim_up": "Up, W, pad:ly-, pad:up",
	"aim_down": "Down, S, pad:ly+, pad:down",
	"fire": "Space, pad:a, pad:rt",
	"item_shield": "1, pad:x",
	"item_boost": "2, pad:y",
	"item_nuke": "3, pad:rb",
	"pause": "Escape, P, pad:start",
	"mute": "M, pad:back",
}
## Godot's menu actions, which keep the engine's defaults unless staff rebind them.
const OVERRIDABLE_UI: PackedStringArray = [
	"ui_up", "ui_down", "ui_left", "ui_right", "ui_accept", "ui_cancel",
]

## Added to Godot's own menu actions, which carry the D-pad and the stick but
## no gamepad button to choose or go back with.
const UI_EXTRA := {"ui_accept": "pad:a", "ui_cancel": "pad:b"}

const PAD_BUTTONS := {
	"a": JOY_BUTTON_A, "b": JOY_BUTTON_B, "x": JOY_BUTTON_X, "y": JOY_BUTTON_Y,
	"back": JOY_BUTTON_BACK, "start": JOY_BUTTON_START,
	"lb": JOY_BUTTON_LEFT_SHOULDER, "rb": JOY_BUTTON_RIGHT_SHOULDER,
	"ls": JOY_BUTTON_LEFT_STICK, "rs": JOY_BUTTON_RIGHT_STICK,
	"up": JOY_BUTTON_DPAD_UP, "down": JOY_BUTTON_DPAD_DOWN,
	"left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT,
}
const PAD_AXES := {
	"lx": JOY_AXIS_LEFT_X, "ly": JOY_AXIS_LEFT_Y,
	"rx": JOY_AXIS_RIGHT_X, "ry": JOY_AXIS_RIGHT_Y,
	"lt": JOY_AXIS_TRIGGER_LEFT, "rt": JOY_AXIS_TRIGGER_RIGHT,
}

## The `[aim]` numbers: default, min, max.
const AIM := {
	"speed": [700.0, 100.0, 3000.0],
	"deadzone": [0.25, 0.05, 0.9],
}

var mode: Mode = Mode.TOUCH
## Where the overrides are read from; a test points it elsewhere.
var file_path: String = FILE_PATH
## A test swaps it to run the release behaviour in a debug build.
var is_debug: Callable = func() -> bool: return OS.is_debug_build()
## Each action's events as bound now, in token form (for the manual and tests).
var bindings: Dictionary = {}
var _aim: Dictionary = {}
## Godot's own events for the menu actions, kept from the first load.
var _engine_ui: Dictionary = {}
## The control a screen offered last; taken when keys or a pad wake the menus.
var _preferred: Control = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_bindings()
	# A method, disconnected on the way out: a lambda left on the Input
	# singleton crashes the engine at shutdown.
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.disconnect(_on_joy_connection_changed)


## For the log staff send in: which pad, and when it came or went.
func _on_joy_connection_changed(device: int, connected: bool) -> void:
	print("Controls: gamepad %d %s (%s)" % [
		device, "connected" if connected else "disconnected", Input.get_joy_name(device)])


# ---- Bindings ---------------------------------------------------------------

## The defaults, then controls.cfg over them. Safe to call again (tests do).
func load_bindings() -> void:
	_aim = {}
	for key in AIM:
		_aim[key] = AIM[key][0]
	var overrides := {}
	if FileAccess.file_exists(file_path):
		var file := ConfigFile.new()
		var err := file.load(file_path)
		if err != OK:
			push_warning("Controls: %s won't parse (error %d); using the defaults" % [file_path, err])
		else:
			overrides = _read_overrides(file)
	bindings = {}
	for action in ACTIONS:
		var tokens: String = overrides.get(action, ACTIONS[action])
		_bind(action, tokens)
	if _engine_ui.is_empty():
		for action in OVERRIDABLE_UI:
			_engine_ui[action] = InputMap.action_get_events(action)
	for action in OVERRIDABLE_UI:
		if overrides.has(action):
			_bind(action, overrides[action])
			continue
		# The engine's own events, so a reload drops an override it no longer has.
		InputMap.action_erase_events(action)
		for event in _engine_ui[action]:
			InputMap.action_add_event(action, event)
		if UI_EXTRA.has(action):
			_add_extra(action, UI_EXTRA[action])


func _read_overrides(file: ConfigFile) -> Dictionary:
	var overrides := {}
	if file.has_section("bindings"):
		for action in file.get_section_keys("bindings"):
			var value = file.get_value("bindings", action)
			if not (ACTIONS.has(action) or action in OVERRIDABLE_UI):
				push_warning("Controls: unknown action '%s' in %s, ignored" % [action, file_path])
			elif typeof(value) != TYPE_STRING:
				push_warning("Controls: %s must be text in quotes, ignored" % action)
			elif parse_tokens(value).is_empty():
				push_warning("Controls: '%s' for %s doesn't parse; keeping its defaults" % [value, action])
			else:
				overrides[action] = value
	if file.has_section("aim"):
		for key in file.get_section_keys("aim"):
			var value = file.get_value("aim", key)
			if not AIM.has(key):
				push_warning("Controls: unknown [aim] key '%s', ignored" % key)
			elif typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
				push_warning("Controls: [aim] %s must be a number, ignored" % key)
			else:
				var spec: Array = AIM[key]
				var clamped := clampf(float(value), spec[1], spec[2])
				if clamped != float(value):
					push_warning("Controls: [aim] %s=%s out of range, clamped to %s" % [key, value, clamped])
				_aim[key] = clamped
	return overrides


## The events a binding stands for; empty if any token is unknown.
func parse_tokens(text: String) -> Array[InputEvent]:
	var events: Array[InputEvent] = []
	for raw in text.split(",", false):
		var token := raw.strip_edges()
		if token.is_empty():
			continue
		var event := _parse_token(token)
		if event == null:
			return [] as Array[InputEvent]
		events.append(event)
	return events


func _parse_token(token: String) -> InputEvent:
	var lower := token.to_lower()
	if lower.begins_with("pad:"):
		var part := lower.substr(4)
		if PAD_BUTTONS.has(part):
			var button := InputEventJoypadButton.new()
			button.button_index = PAD_BUTTONS[part]
			return button
		var direction := 1.0
		if part.ends_with("-") or part.ends_with("+"):
			direction = -1.0 if part.ends_with("-") else 1.0
			part = part.left(-1)
		if PAD_AXES.has(part):
			var motion := InputEventJoypadMotion.new()
			motion.axis = PAD_AXES[part]
			motion.axis_value = direction
			return motion
		return null
	var keycode := OS.find_keycode_from_string(token)
	if keycode == KEY_NONE:
		return null
	var key := InputEventKey.new()
	# By position, so the kiosk's Thai layout doesn't move WASD.
	key.physical_keycode = keycode
	return key


func _bind(action: String, tokens: String) -> void:
	var events := parse_tokens(tokens)
	if events.is_empty():
		push_warning("Controls: '%s' for %s doesn't parse" % [tokens, action])
		return
	if InputMap.has_action(action):
		InputMap.action_erase_events(action)
	else:
		InputMap.add_action(action)
	InputMap.action_set_deadzone(action, deadzone())
	for event in events:
		InputMap.action_add_event(action, event)
	bindings[action] = tokens


## One more event on an engine action, once, however often bindings load.
func _add_extra(action: String, tokens: String) -> void:
	for event in parse_tokens(tokens):
		var already := false
		for existing in InputMap.action_get_events(action):
			if existing.is_match(event):
				already = true
		if not already:
			InputMap.action_add_event(action, event)


## How fast keys or a full stick move the crosshair, in canvas pixels a second.
func aim_speed() -> float:
	return _aim["speed"]


## How far a stick must move before it counts, 0..1.
func deadzone() -> float:
	return _aim["deadzone"]


# ---- Input mode and focus ----------------------------------------------------

func _input(event: InputEvent) -> void:
	var new_mode := mode_of(event)
	if new_mode < 0 or new_mode == mode:
		return
	if set_mode(new_mode):
		# That press only woke the menus and showed where focus is.
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	# A key typed into the sign-in field never gets here, so M still types an M.
	if event.is_action_pressed("mute"):
		Audio.toggle_muted()
		get_viewport().set_input_as_handled()


## Which mode an event means, or -1 for one that says nothing (mouse motion,
## a release, a stick resting inside the deadzone).
func mode_of(event: InputEvent) -> int:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		return Mode.TOUCH
	if event is InputEventMouseButton and event.pressed and event.device != InputEvent.DEVICE_ID_EMULATION:
		return Mode.TOUCH
	if event is InputEventKey and event.pressed and not event.echo:
		return Mode.KEYS
	if event is InputEventJoypadButton and event.pressed:
		return Mode.PAD
	if event is InputEventJoypadMotion and absf(event.axis_value) > deadzone():
		return Mode.PAD
	return -1


## Switch mode. True if that put focus on the offered control.
func set_mode(new_mode: Mode) -> bool:
	if new_mode == mode:
		return false
	mode = new_mode
	mode_changed.emit(mode)
	var viewport := get_viewport()
	var focused := viewport.gui_get_focus_owner()
	if mode == Mode.TOUCH:
		# A ring on a button means nothing to a finger. A text field keeps focus:
		# the sign-in field needs it for its caret and for hardware typing.
		if focused is BaseButton:
			focused.release_focus()
		return false
	if focused == null and _usable(_preferred):
		_preferred.grab_focus()
		return true
	return false


## A screen's main control. It takes focus now in a debug build or while keys
## or a pad are in use, and is remembered for the moment they are picked up.
func offer_focus(control: Control) -> void:
	_preferred = control
	if _usable(control) and (is_debug.call() or mode != Mode.TOUCH):
		control.grab_focus()


func uses_focus() -> bool:
	return mode != Mode.TOUCH


## Untyped: the control offered last may have been freed with its screen.
func _usable(control) -> bool:
	return is_instance_valid(control) and control is Control and control.is_inside_tree() \
		and control.is_visible_in_tree() and control.focus_mode != Control.FOCUS_NONE
