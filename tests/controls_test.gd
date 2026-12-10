# gdUnit4 tests for keyboard and gamepad as a fallback to touch (ticket 62).
#
# What has to hold: every action has a binding, staff can rebind any of them in
# user://controls.cfg without a bad line stopping anything, keys and a pad aim,
# fire, use the items and pause in the battle, and move through every menu,
# the sign-in keyboard included; and going back to touch leaves no focus ring
# behind. A pad is simulated with Input's own events; the kiosk checklist in
# KIOSK_SETUP.md covers a real one.
extends GdUnitTestSuite

const TEST_CFG := "user://test_controls.cfg"

var _is_debug: Callable


func before_test() -> void:
	_is_debug = Controls.is_debug
	Controls.set_mode(Controls.Mode.TOUCH)


func after_test() -> void:
	for action in ["aim_left", "aim_right", "aim_up", "aim_down", "fire", "item_nuke"]:
		Input.action_release(action)
	Controls.is_debug = _is_debug
	Controls.file_path = Controls.FILE_PATH
	if FileAccess.file_exists(TEST_CFG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))
	Controls.load_bindings()
	Controls.set_mode(Controls.Mode.TOUCH)
	Config.reset_to_defaults()
	get_tree().paused = false


func after() -> void:
	GameState.reset_campaign()


func _in_tree(path: String) -> Node:
	var node: Node = auto_free(load(path).instantiate())
	add_child(node)
	return node


func _game() -> Node3D:
	GameState.scene_index = 1
	GameState.set_energy(1.0)
	var game: Node3D = _in_tree("res://scenes/Game.tscn")
	game.set("_to_spawn", 0)
	return game


static func _key(code: Key, pressed: bool = true) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	return event


static func _pad(button: JoyButton, pressed: bool = true) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	return event


static func _stick(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	return event


func _write_cfg(text: String) -> void:
	var file := FileAccess.open(TEST_CFG, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	Controls.file_path = TEST_CFG
	Controls.load_bindings()


# ---- Bindings ----------------------------------------------------------------

func test_every_action_has_its_defaults_bound() -> void:
	for action in Controls.ACTIONS:
		assert_bool(InputMap.has_action(action)).override_failure_message("no action %s" % action).is_true()
		assert_int(Controls.parse_tokens(Controls.ACTIONS[action]).size()).is_greater(0)
		assert_int(InputMap.action_get_events(action).size()).is_equal(
			Controls.parse_tokens(Controls.ACTIONS[action]).size())
	# The menus answer a pad's A and B, which Godot leaves out.
	assert_bool(InputMap.event_is_action(_pad(JOY_BUTTON_A), "ui_accept")).is_true()
	assert_bool(InputMap.event_is_action(_pad(JOY_BUTTON_B), "ui_cancel")).is_true()
	# Keys by position: WASD stays WASD on the kiosk's Thai layout.
	assert_bool(InputMap.event_is_action(_key(KEY_A), "aim_left")).is_true()


func test_tokens_cover_keys_pad_buttons_sticks_and_triggers() -> void:
	var events := Controls.parse_tokens("Space, Enter, pad:a, pad:lx-, pad:rt, pad:up")
	assert_int(events.size()).is_equal(6)
	assert_int((events[0] as InputEventKey).physical_keycode).is_equal(KEY_SPACE)
	assert_int((events[1] as InputEventKey).physical_keycode).is_equal(KEY_ENTER)
	assert_int((events[2] as InputEventJoypadButton).button_index).is_equal(JOY_BUTTON_A)
	assert_int((events[3] as InputEventJoypadMotion).axis).is_equal(JOY_AXIS_LEFT_X)
	assert_float((events[3] as InputEventJoypadMotion).axis_value).is_equal(-1.0)
	assert_int((events[4] as InputEventJoypadMotion).axis).is_equal(JOY_AXIS_TRIGGER_RIGHT)
	assert_int((events[5] as InputEventJoypadButton).button_index).is_equal(JOY_BUTTON_DPAD_UP)
	assert_array(Controls.parse_tokens("Space, pad:zz")).is_empty()
	assert_array(Controls.parse_tokens("NotAKey")).is_empty()


func test_staff_rebind_an_action_in_controls_cfg() -> void:
	_write_cfg('[bindings]\nfire="Enter, pad:b"\n[aim]\nspeed=1200\n')
	assert_bool(InputMap.event_is_action(_key(KEY_ENTER), "fire")).is_true()
	assert_bool(InputMap.event_is_action(_key(KEY_SPACE), "fire")).is_false()
	assert_bool(InputMap.event_is_action(_pad(JOY_BUTTON_B), "fire")).is_true()
	assert_float(Controls.aim_speed()).is_equal(1200.0)
	# The others keep their defaults.
	assert_bool(InputMap.event_is_action(_key(KEY_M), "mute")).is_true()


func test_a_bad_line_warns_and_keeps_that_actions_defaults() -> void:
	_write_cfg('[bindings]\nfire="Space, pad:nope"\nmystery="Space"\npause=5\n[aim]\nspeed=99999\ndeadzone="big"\n')
	assert_bool(InputMap.event_is_action(_key(KEY_SPACE), "fire")).is_true()
	assert_bool(InputMap.event_is_action(_pad(JOY_BUTTON_A), "fire")).is_true()
	assert_bool(InputMap.event_is_action(_key(KEY_ESCAPE), "pause")).is_true()
	assert_bool(InputMap.has_action("mystery")).is_false()
	assert_float(Controls.aim_speed()).is_equal(3000.0)  # clamped
	assert_float(Controls.deadzone()).is_equal(0.25)
	# A file that won't parse at all is the defaults.
	_write_cfg("[bindings\nfire=")
	assert_bool(InputMap.event_is_action(_key(KEY_SPACE), "fire")).is_true()


func test_a_menu_rebinding_is_dropped_again_when_it_leaves_the_file() -> void:
	_write_cfg('[bindings]\nui_accept="F"\n')
	assert_bool(InputMap.event_is_action(_key(KEY_F), "ui_accept")).is_true()
	_write_cfg("")
	assert_bool(InputMap.event_is_action(_key(KEY_F), "ui_accept")).is_false()
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	assert_bool(InputMap.event_is_action(enter, "ui_accept")).is_true()
	assert_bool(InputMap.event_is_action(_pad(JOY_BUTTON_A), "ui_accept")).is_true()


# ---- Mode and focus ------------------------------------------------------------

func test_the_mode_follows_the_last_device_used() -> void:
	assert_int(Controls.mode_of(_key(KEY_SPACE))).is_equal(Controls.Mode.KEYS)
	assert_int(Controls.mode_of(_key(KEY_SPACE, false))).is_equal(-1)
	assert_int(Controls.mode_of(_pad(JOY_BUTTON_A))).is_equal(Controls.Mode.PAD)
	assert_int(Controls.mode_of(_stick(JOY_AXIS_LEFT_X, 0.9))).is_equal(Controls.Mode.PAD)
	assert_int(Controls.mode_of(_stick(JOY_AXIS_LEFT_X, 0.1))).is_equal(-1)  # resting stick
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	assert_int(Controls.mode_of(touch)).is_equal(Controls.Mode.TOUCH)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	assert_int(Controls.mode_of(click)).is_equal(Controls.Mode.TOUCH)
	click.device = InputEvent.DEVICE_ID_EMULATION  # Godot's copy of a touch
	assert_int(Controls.mode_of(click)).is_equal(-1)


func test_a_release_kiosk_shows_no_focus_until_keys_or_a_pad_are_used() -> void:
	Controls.is_debug = func() -> bool: return false
	var button: Button = auto_free(Button.new())
	add_child(button)
	Controls.offer_focus(button)
	assert_bool(button.has_focus()).is_false()
	# The first key wakes the menus on the offered button (and does only that).
	assert_bool(Controls.set_mode(Controls.Mode.KEYS)).is_true()
	assert_bool(button.has_focus()).is_true()
	# Back to touch: the ring goes.
	Controls.set_mode(Controls.Mode.TOUCH)
	assert_bool(button.has_focus()).is_false()
	# While keys are in use, a new screen's button takes focus at once.
	Controls.set_mode(Controls.Mode.PAD)
	var other: Button = auto_free(Button.new())
	add_child(other)
	Controls.offer_focus(other)
	assert_bool(other.has_focus()).is_true()


func test_going_back_to_touch_keeps_a_text_fields_focus() -> void:
	var field: LineEdit = auto_free(LineEdit.new())
	add_child(field)
	Controls.set_mode(Controls.Mode.KEYS)
	field.grab_focus()
	Controls.set_mode(Controls.Mode.TOUCH)
	assert_bool(field.has_focus()).is_true()


func test_keys_reach_every_button_on_the_title() -> void:
	Controls.is_debug = func() -> bool: return false
	var title := _in_tree("res://scenes/Title.tscn")
	assert_object(get_viewport().gui_get_focus_owner()).is_null()
	Controls.set_mode(Controls.Mode.KEYS)
	var start: Control = title.get_node("Layout/Column/Menu/StartButton")
	assert_bool(start.has_focus()).is_true()
	var seen := {}
	var at: Control = start
	for i in 20:
		seen[title.get_path_to(at)] = true
		at = at.find_next_valid_focus()
		if at == start:
			break
	for path in ["Layout/Column/Menu/StartButton", "Layout/Column/Menu/SignInButton",
			"Layout/Column/Menu/SettingsButton", "Tiles/LearnButton", "Tiles/RankButton", "MuteButton"]:
		assert_bool(seen.has(NodePath(path))).override_failure_message("Tab never reaches %s" % path).is_true()


func test_escape_closes_the_settings_pop_up() -> void:
	var title := _in_tree("res://scenes/Title.tscn")
	var settings: Control = title.get_node("SettingsPanel")
	settings.open()
	var esc := InputEventAction.new()
	esc.action = &"ui_cancel"
	esc.pressed = true
	settings._unhandled_input(esc)
	assert_bool(settings.visible).is_false()


# ---- The battle ------------------------------------------------------------------

func test_keys_and_a_stick_steer_the_crosshair_within_the_screen() -> void:
	var game := _game()
	var start: Vector2 = game.aim_point()
	Input.action_press("aim_right")
	game.steer_aim(0.5)
	assert_float(game.aim_point().x).is_equal_approx(start.x + Controls.aim_speed() * 0.5, 0.5)
	Input.action_release("aim_right")
	# A stick part-way over moves part-speed.
	Input.action_press("aim_up", 0.5)
	var before: Vector2 = game.aim_point()
	game.steer_aim(0.2)
	assert_float(before.y - game.aim_point().y).is_less(Controls.aim_speed() * 0.2 * 0.9)
	assert_float(before.y - game.aim_point().y).is_greater(0.0)
	Input.action_release("aim_up")
	# Never off the canvas.
	Input.action_press("aim_left")
	game.steer_aim(30.0)
	assert_float(game.aim_point().x).is_equal(0.0)


func test_fire_shows_the_crosshair_and_fires() -> void:
	var game := _game()
	assert_bool(game.is_firing()).is_false()
	Input.action_press("fire")
	assert_bool(game.is_firing()).is_true()
	Controls.set_mode(Controls.Mode.PAD)
	game._process(0.016)
	assert_bool((game.get_node("UI/Reticle") as CanvasItem).visible).is_true()


func test_items_and_pause_answer_their_keys() -> void:
	var game := _game()
	var hud: Control = game.get_node("UI/HUD")
	var shields: int = GameState.items["shield"]
	hud._unhandled_input(_key(KEY_1))
	assert_int(GameState.items["shield"]).is_equal(shields - 1)
	# NUKE is a hold, by key as by finger: letting go early cancels it.
	var nuke: ItemButton = hud.item_button("nuke")
	hud._unhandled_input(_key(KEY_3))
	assert_bool(nuke.is_holding()).is_true()
	hud._unhandled_input(_key(KEY_3, false))
	assert_bool(nuke.is_holding()).is_false()
	assert_int(GameState.items["nuke"]).is_equal(Config.get_int("items", "nuke_charges"))
	# Held through: it goes off.
	hud._unhandled_input(_key(KEY_3))
	nuke._process(Config.get_float("items", "nuke_hold_seconds") + 0.1)
	assert_int(GameState.items["nuke"]).is_equal(Config.get_int("items", "nuke_charges") - 1)
	# Start pauses and resumes; B resumes too.
	hud._unhandled_input(_pad(JOY_BUTTON_START))
	assert_bool(hud.is_paused()).is_true()
	hud._unhandled_input(_pad(JOY_BUTTON_B))
	assert_bool(hud.is_paused()).is_false()


func test_items_ignore_their_keys_while_paused() -> void:
	var game := _game()
	var hud: Control = game.get_node("UI/HUD")
	hud.press_pause()
	var shields: int = GameState.items["shield"]
	hud._unhandled_input(_key(KEY_1))
	assert_int(GameState.items["shield"]).is_equal(shields)
	hud.press_resume()


# ---- The sign-in keyboard ---------------------------------------------------------

func test_a_pad_types_a_name_on_the_on_screen_keyboard() -> void:
	var sign_in := _in_tree("res://scenes/SignIn.tscn")
	var field: LineEdit = sign_in.get("_name_field")
	field.text = ""
	field.caret_column = 0
	for key in sign_in.all_keys():
		assert_int(key.focus_mode).is_equal(Control.FOCUS_NONE)
	Controls.set_mode(Controls.Mode.PAD)
	var first: Button = sign_in.first_key()
	assert_bool(first.has_focus()).is_true()
	for key in sign_in.all_keys():
		assert_int(key.focus_mode).is_equal(Control.FOCUS_ALL)
	first.pressed.emit()  # A on the focused key
	assert_str(field.text).is_equal(first.text)
	# Back to touch: the keys stop taking focus and the field has it again.
	Controls.set_mode(Controls.Mode.TOUCH)
	for key in sign_in.all_keys():
		assert_int(key.focus_mode).is_equal(Control.FOCUS_NONE)
	assert_bool(field.has_focus()).is_true()


# ---- Idle ---------------------------------------------------------------------------

func test_a_drifting_stick_does_not_hold_off_the_idle_reset() -> void:
	assert_bool(IdleWatch.is_noise(_stick(JOY_AXIS_LEFT_X, 0.08))).is_true()
	assert_bool(IdleWatch.is_noise(_stick(JOY_AXIS_LEFT_X, 0.8))).is_false()
	assert_bool(IdleWatch.is_noise(_pad(JOY_BUTTON_A))).is_false()
	assert_bool(IdleWatch.is_noise(_key(KEY_SPACE))).is_false()
