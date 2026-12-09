# gdUnit4 test suite for the sign-in screen's on-screen keyboard.
#
# Tracker tickets 4–6: a Thai keyboard with a real Shift checked against the
# standard layout, a TH/EN switch that never loses what was typed, and a number
# page. A child at the kiosk has no other way to type: a missing letter, a shift
# that silently stays on, or a switch that resets the caret is a name they
# cannot enter — and on screen every one of those looks like a working keyboard.
#
# Tickets 7 and 8: ⌫ and CLEAR as big, labelled, distinguishable keys, CLEAR
# behind a confirming second tap, and the reference's frame and astronaut — which
# must decorate the keyboard without ever covering a key.
extends GdUnitTestSuite

const SIGN_IN := "res://scenes/SignIn.tscn"
const FRAME := "Layout/Column/Frame"
const KEYBOARD := FRAME + "/Inset/Box/Keyboard"
const SignInScript := preload("res://scripts/SignIn.gd")

## TIS 820-2538 (Kedmanee), written out independently of SignIn.gd: the QWERTY
## key, then [unshifted, shifted]. The keyboard is checked against this, key by
## key, so a typo in the layout shows up as a named key in the wrong place.
const STANDARD := {
	"`": ["_", "%"], "1": ["ๅ", "+"], "2": ["/", "๑"], "3": ["-", "๒"],
	"4": ["ภ", "๓"], "5": ["ถ", "๔"], "6": ["ุ", "ู"], "7": ["ึ", "฿"],
	"8": ["ค", "๕"], "9": ["ต", "๖"], "0": ["จ", "๗"], "-": ["ข", "๘"], "=": ["ช", "๙"],
	"q": ["ๆ", "๐"], "w": ["ไ", "\""], "e": ["ำ", "ฎ"], "r": ["พ", "ฑ"],
	"t": ["ะ", "ธ"], "y": ["ั", "ํ"], "u": ["ี", "๊"], "i": ["ร", "ณ"],
	"o": ["น", "ฯ"], "p": ["ย", "ญ"], "[": ["บ", "ฐ"], "]": ["ล", ","], "\\": ["ฃ", "ฅ"],
	"a": ["ฟ", "ฤ"], "s": ["ห", "ฆ"], "d": ["ก", "ฏ"], "f": ["ด", "โ"],
	"g": ["เ", "ฌ"], "h": ["้", "็"], "j": ["่", "๋"], "k": ["า", "ษ"],
	"l": ["ส", "ศ"], ";": ["ว", "ซ"], "'": ["ง", "."],
	"z": ["ผ", "("], "x": ["ป", ")"], "c": ["แ", "ฉ"], "v": ["อ", "ฮ"],
	"b": ["ิ", "ฺ"], "n": ["ื", "์"], "m": ["ท", "?"], ",": ["ม", "ฒ"],
	".": ["ใ", "ฬ"], "/": ["ฝ", "ฦ"],
}
const QWERTY_ROWS := ["`1234567890-=", "qwertyuiop[]\\", "asdfghjkl;'", "zxcvbnm,./"]

## The room between the layout's 90px margins on the 1152-wide canvas.
const COLUMN_WIDTH: float = 972.0
const MIN_TOUCH_HEIGHT: float = 44.0

var _screen: Control


func before_test() -> void:
	GameState.player_name = ""
	_screen = auto_free(load(SIGN_IN).instantiate())
	add_child(_screen)


func _field() -> LineEdit:
	return _screen.get_node(FRAME + "/Inset/Box/FieldBox/NameField")


func _control(node_name: String) -> Button:
	return _screen.get_node(KEYBOARD + "/Controls/" + node_name)


## ⌫, which ends the last row of keys and is rebuilt with it.
func _backspace() -> Button:
	return _screen.find_child("BackspaceKey", true, false)


## Presses the on-screen key showing `label`, through its real signal.
func _tap(label: String) -> void:
	for row in _screen.get_node(KEYBOARD + "/Keys").get_children():
		for key in row.get_children():
			if (key as Button).text == label:
				(key as Button).pressed.emit()
				return
	fail("no key labelled %s on the %s page" % [label, _screen.mode])


func _key_labels() -> String:
	var labels := ""
	for row in _screen.get_node(KEYBOARD + "/Keys").get_children():
		for key in row.get_children():
			if key.name != "BackspaceKey":
				labels += (key as Button).text
	return labels


func _all(layer: Array) -> String:
	var joined := ""
	for row in layer:
		joined += row
	return joined


# --- The layouts ---

func test_kedmanee_matches_the_thai_standard_key_for_key() -> void:
	var layout: Dictionary = SignInScript.KEDMANEE
	assert_int(layout["base"].size()).is_equal(QWERTY_ROWS.size())
	for r in QWERTY_ROWS.size():
		var qwerty: String = QWERTY_ROWS[r]
		var base: String = layout["base"][r]
		var shifted: String = layout["shift"][r]
		assert_int(base.length()).override_failure_message(
			"Kedmanee row %d has %d keys; the standard has %d" % [r + 1, base.length(), qwerty.length()]
		).is_equal(qwerty.length())
		assert_int(shifted.length()).is_equal(qwerty.length())
		for k in qwerty.length():
			var want: Array = STANDARD[qwerty[k]]
			assert_str(base[k]).override_failure_message(
				"the %s key types %s; Kedmanee puts %s there" % [qwerty[k], base[k], want[0]]
			).is_equal(want[0])
			assert_str(shifted[k]).override_failure_message(
				"shift+%s types %s; Kedmanee puts %s there" % [qwerty[k], shifted[k], want[1]]
			).is_equal(want[1])


func test_the_keyboard_shows_kedmanee_unless_swapped_on_purpose() -> void:
	assert_bool(SignInScript.THAI == SignInScript.KEDMANEE or SignInScript.THAI == SignInScript.ALPHABETICAL).is_true()


func test_every_thai_letter_and_mark_can_be_typed() -> void:
	var thai: Dictionary = load("res://tests/thai_localisation_test.gd").get_script_constant_map()
	var reachable := _all(SignInScript.THAI["base"]) + _all(SignInScript.THAI["shift"])
	# The obsolete three too: they are on the standard layout, so they are here.
	for c in thai["CONSONANTS"] + "ฃฅฦ":
		assert_bool(reachable.contains(c)).override_failure_message(
			"no key, shifted or not, types the consonant %s" % c
		).is_true()
	for c in thai["MARKS"]:
		assert_bool(reachable.contains(c)).override_failure_message(
			"no key, shifted or not, types the mark %s" % c
		).is_true()


func test_english_has_every_letter_in_both_cases_and_numbers_every_digit() -> void:
	var english := _all(SignInScript.ENGLISH["base"]) + _all(SignInScript.ENGLISH["shift"])
	for c in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ":
		assert_bool(english.contains(c)).override_failure_message("English has no %s" % c).is_true()
	var numbers := _all(SignInScript.NUMBERS["base"])
	for c in "0123456789-._":
		assert_bool(numbers.contains(c)).override_failure_message("the number page has no %s" % c).is_true()


func test_no_character_has_two_keys() -> void:
	# A duplicate is invisible on screen and always means something else is missing.
	for layout in [SignInScript.KEDMANEE, SignInScript.ALPHABETICAL, SignInScript.ENGLISH]:
		var seen := ""
		for c in _all(layout["base"]) + _all(layout["shift"]):
			assert_bool(seen.contains(c)).override_failure_message("two keys for %s" % c).is_false()
			seen += c


func test_the_alphabetical_layout_is_a_drop_in_for_the_kedmanee_one() -> void:
	# ALPHABETICAL exists so the kiosk can be switched to the ก ข ค order a child
	# recites, as one word. That is only true if it carries the same characters
	# and fits the same screen.
	var kedmanee := _all(SignInScript.KEDMANEE["base"]) + _all(SignInScript.KEDMANEE["shift"])
	var alphabetical := _all(SignInScript.ALPHABETICAL["base"]) + _all(SignInScript.ALPHABETICAL["shift"])
	assert_int(alphabetical.length()).is_equal(kedmanee.length())
	for c in kedmanee:
		assert_bool(alphabetical.contains(c)).override_failure_message(
			"ALPHABETICAL is missing %s, which Kedmanee has" % c
		).is_true()
	for layer in [SignInScript.ALPHABETICAL["base"], SignInScript.ALPHABETICAL["shift"]]:
		for row in layer:
			assert_int((row as String).length()).is_less_equal(13)


func test_every_key_and_control_has_a_glyph() -> void:
	var font: Font = load(ProjectSettings.get_setting("gui/theme/custom_font"))
	var labels := ""
	for layout in [SignInScript.KEDMANEE, SignInScript.ALPHABETICAL, SignInScript.ENGLISH, SignInScript.NUMBERS]:
		for layer in layout.values():
			labels += _all(layer)
	for label in [SignInScript.SHIFT_LABEL, SignInScript.SHIFT_LOCKED_LABEL,
			SignInScript.BACKSPACE_LABEL, SignInScript.LEFT, SignInScript.RIGHT,
			SignInScript.SPACE_LABEL, SignInScript.CLEAR_LABEL, SignInScript.CLEAR_CONFIRM_LABEL,
			SignInScript.THAI_LABEL,
			SignInScript.BACK_TO_THAI_LABEL]:
		labels += label
	for i in labels.length():
		var code := labels.unicode_at(i)
		var drawn := font.has_char(code)
		for fallback in font.fallbacks:
			drawn = drawn or fallback.has_char(code)
		assert_bool(drawn).override_failure_message(
			"no font in the UI font's chain draws '%s' (U+%04X)" % [labels[i], code]
		).is_true()


# --- Shift ---

func test_one_shot_shift_types_one_shifted_character_then_turns_itself_off() -> void:
	_control("ShiftKey").pressed.emit()
	assert_int(_screen.shift).is_equal(SignInScript.Shift.ONCE)
	assert_bool(_control("ShiftKey").button_pressed).is_true()
	_tap("ฮ")                      # shift+v
	assert_str(_field().text).is_equal("ฮ")
	assert_int(_screen.shift).is_equal(SignInScript.Shift.OFF)
	assert_bool(_control("ShiftKey").button_pressed).is_false()
	_tap("อ")                      # v again, unshifted now
	assert_str(_field().text).is_equal("ฮอ")


func test_shift_changes_the_labels_and_what_the_keys_type() -> void:
	assert_bool(_key_labels().contains("ภ")).is_true()
	_control("ShiftKey").pressed.emit()
	var labels := _key_labels()
	assert_bool(labels.contains("๓")).is_true()
	assert_bool(labels.contains("ภ")).is_false()
	assert_str(labels).is_equal(_all(SignInScript.THAI["shift"]))


func test_a_double_tap_locks_shift_until_it_is_tapped_again() -> void:
	_control("ShiftKey").pressed.emit()
	_control("ShiftKey").pressed.emit()   # same frame: well inside the double tap
	assert_int(_screen.shift).is_equal(SignInScript.Shift.LOCKED)
	assert_str(_control("ShiftKey").text).is_equal(SignInScript.SHIFT_LOCKED_LABEL)
	_tap("ณ")
	_tap("ฐ")
	assert_str(_field().text).is_equal("ณฐ")
	assert_int(_screen.shift).is_equal(SignInScript.Shift.LOCKED)
	_control("ShiftKey").pressed.emit()
	assert_int(_screen.shift).is_equal(SignInScript.Shift.OFF)
	assert_bool(_control("ShiftKey").button_pressed).is_false()


func test_a_slow_second_tap_turns_shift_off_rather_than_locking() -> void:
	_screen.press_shift()
	_screen._shift_tapped_at -= 1.0     # as if the second tap came a second later
	_screen.press_shift()
	assert_int(_screen.shift).is_equal(SignInScript.Shift.OFF)


func test_editing_keys_do_not_use_up_a_one_shot_shift() -> void:
	_field().text = "กข"
	_field().caret_column = 2
	_screen.press_shift()
	_control("LeftKey").pressed.emit()
	_backspace().pressed.emit()
	assert_int(_screen.shift).is_equal(SignInScript.Shift.ONCE)


func test_english_shift_gives_capitals() -> void:
	_control("EnglishKey").pressed.emit()
	_tap("m")
	_control("ShiftKey").pressed.emit()
	_tap("A")
	_tap("x")
	assert_str(_field().text).is_equal("mAx")


# --- Switching ---

func test_switching_language_and_page_keeps_the_text_the_caret_and_the_focus() -> void:
	_tap("ม")
	_tap("า")
	_tap("ย")
	_control("LeftKey").pressed.emit()           # caret between า and ย
	var caret := _field().caret_column
	for key in ["EnglishKey", "NumbersKey", "NumbersKey", "ThaiKey"]:
		_control(key).pressed.emit()
		assert_str(_field().text).is_equal("มาย")
		assert_int(_field().caret_column).is_equal(caret)
		assert_bool(_field().has_focus()).override_failure_message(
			"pressing %s took focus from the name field" % key
		).is_true()


func test_the_language_switch_shows_which_language_is_active() -> void:
	assert_bool(_control("ThaiKey").button_pressed).is_true()
	assert_bool(_control("EnglishKey").button_pressed).is_false()
	_control("EnglishKey").pressed.emit()
	assert_bool(_control("ThaiKey").button_pressed).is_false()
	assert_bool(_control("EnglishKey").button_pressed).is_true()
	assert_bool(_key_labels().contains("q")).is_true()


func test_the_number_page_returns_to_the_language_it_came_from() -> void:
	_control("EnglishKey").pressed.emit()
	_control("NumbersKey").pressed.emit()
	assert_int(_screen.mode).is_equal(SignInScript.Mode.NUMBERS)
	assert_str(_control("NumbersKey").text).is_equal(SignInScript.BACK_TO_ENGLISH_LABEL)
	assert_bool(_control("ShiftKey").disabled).is_true()
	_tap("3")
	_control("NumbersKey").pressed.emit()
	assert_int(_screen.mode).is_equal(SignInScript.Mode.ENGLISH)
	assert_str(_field().text).is_equal("3")


func test_changing_language_resets_shift() -> void:
	_screen.press_shift()
	_control("EnglishKey").pressed.emit()
	assert_int(_screen.shift).is_equal(SignInScript.Shift.OFF)


# --- Editing at the caret ---

func test_typing_and_backspace_work_at_the_caret() -> void:
	_field().text = "มย"
	_field().caret_column = 1
	_tap("า")
	assert_str(_field().text).is_equal("มาย")
	assert_int(_field().caret_column).is_equal(2)
	_backspace().pressed.emit()
	assert_str(_field().text).is_equal("มย")
	assert_int(_field().caret_column).is_equal(1)


func test_the_arrows_step_over_a_letter_and_its_marks_as_one() -> void:
	_field().text = "ก่า"             # ก with a tone mark, then า
	_field().caret_column = 3
	_control("LeftKey").pressed.emit()
	assert_int(_field().caret_column).is_equal(2)
	_control("LeftKey").pressed.emit()
	assert_int(_field().caret_column).override_failure_message(
		"the caret stopped between ก and its tone mark"
	).is_equal(0)
	_control("RightKey").pressed.emit()
	assert_int(_field().caret_column).is_equal(2)


func test_space_never_leads_or_doubles_and_clear_empties() -> void:
	_control("SpaceKey").pressed.emit()
	assert_str(_field().text).is_equal("")
	_tap("ก")
	_control("SpaceKey").pressed.emit()
	_control("SpaceKey").pressed.emit()
	assert_str(_field().text).is_equal("ก ")
	_control("ClearKey").pressed.emit()
	_control("ClearKey").pressed.emit()        # CLEAR takes a confirming second tap
	assert_str(_field().text).is_equal("")
	assert_int(_field().caret_column).is_equal(0)


func test_the_name_stops_at_the_board_limit() -> void:
	for i in Leaderboard.NAME_LIMIT + 3:
		_tap("ก")
	assert_int(_field().text.length()).is_equal(Leaderboard.NAME_LIMIT)


func test_play_follows_whether_there_is_a_name() -> void:
	var play: Button = _screen.get_node("Layout/Column/PlayButton")
	assert_bool(play.disabled).is_true()
	_tap("ก")
	assert_bool(play.disabled).is_false()
	_control("ClearKey").pressed.emit()
	_control("ClearKey").pressed.emit()
	assert_bool(play.disabled).is_true()


# --- Fit ---

func test_keys_are_touch_sized_and_every_page_fits_the_column() -> void:
	for mode in [SignInScript.Mode.THAI, SignInScript.Mode.ENGLISH, SignInScript.Mode.NUMBERS]:
		_screen.set_mode(mode)
		for row in _screen.get_node(KEYBOARD + "/Keys").get_children():
			assert_float((row as Control).get_combined_minimum_size().x).override_failure_message(
				"a row on page %d is wider than the %dpx column" % [mode, COLUMN_WIDTH]
			).is_less_equal(COLUMN_WIDTH)
			for key in row.get_children():
				assert_float((key as Control).get_combined_minimum_size().y).is_greater_equal(MIN_TOUCH_HEIGHT)
		var controls: Control = _screen.get_node(KEYBOARD + "/Controls")
		assert_float(controls.get_combined_minimum_size().x).is_less_equal(COLUMN_WIDTH)


func test_the_keyboard_is_the_same_height_on_every_page_and_shift() -> void:
	# Different heights would move the name field and PLAY every time a child
	# touched shift or the language switch.
	var keyboard: Control = _screen.get_node(KEYBOARD)
	await get_tree().process_frame
	var expected := keyboard.get_combined_minimum_size().y
	var states := [
		func() -> void: _screen.press_shift(),
		func() -> void: _screen.press_shift(),          # locked
		func() -> void: _screen.set_mode(SignInScript.Mode.ENGLISH),
		func() -> void: _screen.press_shift(),
		func() -> void: _screen.set_mode(SignInScript.Mode.NUMBERS),
	]
	for change: Callable in states:
		change.call()
		await get_tree().process_frame
		assert_float(keyboard.get_combined_minimum_size().y).override_failure_message(
			"the keyboard is %.0fpx tall in mode %d shift %d, %.0fpx on the Thai page"
			% [keyboard.get_combined_minimum_size().y, _screen.mode, _screen.shift, expected]
		).is_equal_approx(expected, 0.5)


func test_the_keyboard_wears_the_sign_in_reference_look() -> void:
	# planning/2. Sign-In screen.png: navy keys, bright blue shift/space/123, a
	# purple CLEAR, all inside a framed panel. Each look is a menu-theme variation,
	# so a key left on Godot's default grey would mean a variation name typo.
	var frame: PanelContainer = _screen.get_node(FRAME)
	assert_str(String(frame.theme_type_variation)).is_equal("SignInFrame")
	assert_object(frame.get_theme_stylebox("panel", "SignInFrame")).is_not_null()
	for row in _screen.get_node(KEYBOARD + "/Keys").get_children():
		for key in row.get_children():
			assert_str(String((key as Button).theme_type_variation)).is_equal("KeyCap")
	var looks := {"ShiftKey": "KeyToggle", "ThaiKey": "KeyToggle", "EnglishKey": "KeyToggle",
		"NumbersKey": "KeyAccent", "SpaceKey": "KeyAccent", "ClearKey": "KeyClear",
		"LeftKey": "KeyCap", "RightKey": "KeyCap"}
	for key_name in looks:
		assert_str(String(_control(key_name).theme_type_variation)).override_failure_message(
			"%s wears %s, not %s" % [key_name, _control(key_name).theme_type_variation, looks[key_name]]
		).is_equal(looks[key_name])
		assert_bool(frame.theme.has_stylebox("normal", looks[key_name])).override_failure_message(
			"the menu theme has no %s look" % looks[key_name]
		).is_true()


func test_the_frame_keeps_one_size_on_every_page() -> void:
	var frame: Control = _screen.get_node(FRAME)
	await get_tree().process_frame
	var expected := frame.get_combined_minimum_size()
	for mode in [SignInScript.Mode.ENGLISH, SignInScript.Mode.NUMBERS, SignInScript.Mode.THAI]:
		_screen.set_mode(mode)
		await get_tree().process_frame
		assert_vector(frame.get_combined_minimum_size()).is_equal_approx(expected, Vector2(0.5, 0.5))


# --- ⌫ and CLEAR (ticket 7) ---

func test_backspace_ends_the_last_row_on_every_page_two_keys_wide() -> void:
	for mode in [SignInScript.Mode.THAI, SignInScript.Mode.ENGLISH, SignInScript.Mode.NUMBERS]:
		_screen.set_mode(mode)
		for shift_taps in [0, 1]:
			if shift_taps:
				_screen.press_shift()
			var rows := _screen.get_node(KEYBOARD + "/Keys").get_children()
			var last_row: Node = rows[rows.size() - 1]
			var last_key: Button = last_row.get_child(last_row.get_child_count() - 1)
			assert_str(String(last_key.name)).override_failure_message(
				"the last row on page %d does not end in ⌫" % mode).is_equal("BackspaceKey")
			assert_int(_screen.find_children("BackspaceKey", "", true, false).size()).is_equal(1)
			assert_float(last_key.custom_minimum_size.x).is_greater(SignInScript.KEY_SIZE.x * 1.9)
			assert_str(last_key.text).is_equal(SignInScript.BACKSPACE_LABEL)
			assert_object(last_key.icon).is_not_null()


func test_every_layouts_last_row_leaves_backspace_its_two_keys() -> void:
	# ALPHABETICAL included: it is the one-word swap, so it has to fit too.
	for layout in [SignInScript.KEDMANEE, SignInScript.ALPHABETICAL, SignInScript.ENGLISH]:
		for layer in layout.values():
			var last: String = layer[layer.size() - 1]
			assert_float(last.length() + SignInScript.BACKSPACE_WIDTH).override_failure_message(
				"the last row '%s' plus ⌫ is wider than %d keys" % [last, SignInScript.ROW_UNITS]
			).is_less_equal(SignInScript.ROW_UNITS)
	var pad: Array = SignInScript.NUMBERS["base"]
	var last_pad: String = pad[pad.size() - 1]
	assert_float(last_pad.length() * SignInScript.NUMBER_KEY_SCALE + SignInScript.BACKSPACE_WIDTH) \
		.is_less_equal(SignInScript.ROW_UNITS)


func test_backspace_and_clear_are_labelled_iconed_and_look_different() -> void:
	var clear := _control("ClearKey")
	assert_str(clear.text).is_equal(SignInScript.CLEAR_LABEL)
	assert_object(clear.icon).is_not_null()
	assert_object(_backspace().icon).is_not_null()
	assert_object(clear.icon).is_not_same(_backspace().icon)
	assert_str(String(clear.theme_type_variation)).is_not_equal(String(_backspace().theme_type_variation))
	# Both are at least as big as a letter key.
	for key: Button in [clear, _backspace()]:
		assert_float(key.custom_minimum_size.x).is_greater_equal(SignInScript.KEY_SIZE.x * 1.9)
		assert_float(key.get_combined_minimum_size().y).is_greater_equal(SignInScript.KEY_SIZE.y)


func test_the_icons_are_svg_assets_that_load() -> void:
	for path in ["res://assets/ui/icons/backspace.svg", "res://assets/ui/icons/trash.svg",
			"res://assets/ui/icons/star_stud.svg"]:
		assert_object(load(path) as Texture2D).override_failure_message("%s does not load" % path).is_not_null()


func test_backspace_and_clear_are_dim_with_nothing_to_delete() -> void:
	assert_bool(_backspace().disabled).is_true()
	assert_bool(_control("ClearKey").disabled).is_true()
	_tap("ก")
	assert_bool(_backspace().disabled).is_false()
	assert_bool(_control("ClearKey").disabled).is_false()
	_backspace().pressed.emit()
	assert_bool(_backspace().disabled).is_true()
	# Still dim after the rows are rebuilt for another page.
	_screen.set_mode(SignInScript.Mode.ENGLISH)
	assert_bool(_backspace().disabled).is_true()


func test_one_tap_on_clear_only_arms_it() -> void:
	_tap("ก")
	_tap("ข")
	_control("ClearKey").pressed.emit()
	assert_str(_field().text).override_failure_message("one tap on CLEAR wiped the name").is_equal("กข")
	assert_bool(_screen.clear_armed()).is_true()
	assert_str(String(_control("ClearKey").theme_type_variation)).is_equal("KeyDanger")
	assert_str(_control("ClearKey").text).is_equal(SignInScript.CLEAR_CONFIRM_LABEL)
	_control("ClearKey").pressed.emit()
	assert_str(_field().text).is_equal("")
	assert_bool(_screen.clear_armed()).is_false()
	assert_str(String(_control("ClearKey").theme_type_variation)).is_equal("KeyClear")
	assert_str(_control("ClearKey").text).is_equal(SignInScript.CLEAR_LABEL)


func test_a_late_second_tap_arms_clear_again_instead_of_clearing() -> void:
	_tap("ก")
	_screen.press_clear()
	_screen._clear_armed_at -= SignInScript.CLEAR_CONFIRM_SECONDS + 1.0
	_screen.press_clear()
	assert_str(_field().text).is_equal("ก")
	assert_bool(_screen.clear_armed()).is_true()


func test_clear_disarms_when_its_time_runs_out() -> void:
	_tap("ก")
	_screen.press_clear()
	await get_tree().create_timer(SignInScript.CLEAR_CONFIRM_SECONDS + 0.3).timeout
	assert_bool(_screen.clear_armed()).is_false()
	assert_str(_control("ClearKey").text).is_equal(SignInScript.CLEAR_LABEL)


func test_any_other_key_disarms_clear() -> void:
	var others := {
		"a letter": func() -> void: _tap("ข"),
		"⌫": func() -> void: _backspace().pressed.emit(),
		"◄": func() -> void: _control("LeftKey").pressed.emit(),
		"space": func() -> void: _control("SpaceKey").pressed.emit(),
		"shift": func() -> void: _control("ShiftKey").pressed.emit(),
		"a page change": func() -> void: _control("NumbersKey").pressed.emit(),
		"hardware typing": func() -> void: _field().text_changed.emit(_field().text),
	}
	for what: String in others:
		_screen.set_mode(SignInScript.Mode.THAI)
		_field().text = "กข"
		_field().caret_column = 2
		_screen._refresh_editing()
		_screen.press_clear()
		(others[what] as Callable).call()
		assert_bool(_screen.clear_armed()).override_failure_message(
			"CLEAR stayed armed after %s" % what).is_false()
		_screen.press_clear()
		assert_str(_field().text).override_failure_message(
			"after %s, one more tap on CLEAR wiped the name" % what).is_not_empty()
		_screen._clear_armed_at = -1.0


func test_arming_clear_moves_nothing() -> void:
	var keyboard: Control = _screen.get_node(KEYBOARD)
	_tap("ก")
	await get_tree().process_frame
	var size := keyboard.get_combined_minimum_size()
	var clear_width := _control("ClearKey").get_combined_minimum_size().x
	_screen.press_clear()
	await get_tree().process_frame
	assert_vector(keyboard.get_combined_minimum_size()).is_equal_approx(size, Vector2(0.5, 0.5))
	assert_float(_control("ClearKey").get_combined_minimum_size().x).is_equal_approx(clear_width, 0.5)


# --- The frame and the astronaut (ticket 8) ---

func test_the_field_and_keys_share_one_frame_with_play_below() -> void:
	# planning/2. Sign-In screen.png: prompt, name field and keyboard in one framed
	# panel; PLAY under it, outside the frame.
	var frame: Control = _screen.get_node(FRAME)
	var play: Control = _screen.get_node("Layout/Column/PlayButton")
	assert_bool(frame.is_ancestor_of(_field())).is_true()
	assert_bool(frame.is_ancestor_of(_screen.get_node(KEYBOARD))).is_true()
	assert_bool(frame.is_ancestor_of(play)).is_false()
	_screen.size = Vector2(1152, 648)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_float(play.get_global_rect().position.y).override_failure_message(
		"PLAY is not below the frame").is_greater_equal(frame.get_global_rect().end.y)
	assert_float(play.get_global_rect().end.y).override_failure_message(
		"PLAY runs off the bottom of the 648px screen").is_less_equal(648.0)
	assert_float(_field().get_global_rect().end.y).is_less_equal(
		(_screen.get_node(KEYBOARD) as Control).get_global_rect().position.y)


func test_the_frame_is_two_toned_and_studded() -> void:
	var inset: PanelContainer = _screen.get_node(FRAME + "/Inset")
	assert_str(String(inset.theme_type_variation)).is_equal("SignInInset")
	var theme: Theme = _screen.get_node(FRAME).theme
	assert_str(String(theme.get_type_variation_base(&"SignInInset"))).is_equal("PanelContainer")
	var studs := _screen.get_node(FRAME + "/Studs")
	assert_int(studs.get_child_count()).is_equal(4)
	assert_int((studs as Control).mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)
	for stud in studs.get_children():
		assert_int((stud as Control).mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)


## Every key on screen, letters, ⌫ and controls.
func _keys_on_screen() -> Array[Control]:
	var keys: Array[Control] = []
	for row in _screen.get_node(KEYBOARD + "/Keys").get_children():
		for key in row.get_children():
			keys.append(key)
	for key in _screen.get_node(KEYBOARD + "/Controls").get_children():
		keys.append(key)
	# Not keys, but just as much a thing a child has to see and touch.
	keys.append(_field())
	keys.append(_screen.get_node("Layout/Column/PlayButton"))
	return keys


func test_the_decorations_never_cover_a_key() -> void:
	# The astronaut, the alien and the studs overlap the frame; they must never
	# overlap a key, on any page or shift layer, or "beside the keys" has become
	# "on the keys".
	_screen.size = Vector2(1152, 648)
	var decorations: Array[Control] = [_screen.get_node("Astronaut"), _screen.get_node("Alien")]
	for stud in _screen.get_node(FRAME + "/Studs").get_children():
		decorations.append(stud)
	var states := [
		func() -> void: pass,
		func() -> void: _screen.press_shift(),
		func() -> void: _screen.set_mode(SignInScript.Mode.ENGLISH),
		func() -> void: _screen.press_shift(),
		func() -> void: _screen.set_mode(SignInScript.Mode.NUMBERS),
	]
	for change: Callable in states:
		change.call()
		await get_tree().process_frame
		await get_tree().process_frame
		for decoration in decorations:
			var area := decoration.get_global_rect()
			assert_bool(Rect2(Vector2.ZERO, _screen.size).encloses(area)).override_failure_message(
				"%s is off screen at %s" % [decoration.name, area]).is_true()
			for key in _keys_on_screen():
				assert_bool(area.intersects(key.get_global_rect())).override_failure_message(
					"%s covers %s '%s' (mode %d, shift %d)"
					% [decoration.name, key.name, key.get("text"), _screen.mode, _screen.shift]
				).is_false()


## The two characters either side of the keys, and the title scene each one is.
const CHARACTERS := {
	"Astronaut": "res://scenes/TitleAstronaut.tscn",
	"Alien": "res://scenes/TitleAlien.tscn",
}


func test_the_characters_never_take_a_touch() -> void:
	for name: String in CHARACTERS:
		var character := _screen.get_node(name) as Control
		var controls: Array[Node] = [character]
		controls.append_array(character.find_children("*", "Control", true, false))
		for control: Control in controls:
			assert_int(control.mouse_filter).override_failure_message(
				"%s's %s catches touches meant for the keys" % [name, control.name]
			).is_equal(Control.MOUSE_FILTER_IGNORE)


func test_the_characters_wave_and_float_as_on_the_title() -> void:
	# The title's 3D characters, not still pictures.
	for name: String in CHARACTERS:
		var character := _screen.get_node(name)
		assert_bool(character.visible).is_true()
		assert_str(character.scene_file_path).is_equal(CHARACTERS[name])
		var player: AnimationPlayer = character.player
		assert_bool(player.is_playing()).is_true()
		assert_str(String(player.current_animation)).is_equal("wave")
		var before: Transform3D = character.pivot.transform
		character._float(1.5)
		assert_bool(character.pivot.transform.is_equal_approx(before)).override_failure_message(
			"the %s stands still" % name).is_false()


func test_the_characters_stand_in_opposite_corners() -> void:
	_screen.size = Vector2(1152, 648)
	await get_tree().process_frame
	var middle := _screen.size.x / 2.0
	assert_float((_screen.get_node("Astronaut") as Control).get_global_rect().end.x).is_less(middle)
	assert_float((_screen.get_node("Alien") as Control).get_global_rect().position.x).is_greater(middle)
