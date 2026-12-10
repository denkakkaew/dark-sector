extends Control
## Storyboard screen 2: who is about to defend Earth.
##
## The first of the three subsystems that outlive a level. All it has to do is
## put a name in `GameState`, which the briefing greets and the board ranks.
##
## It carries its own on-screen keyboard. Godot's `virtual_keyboard` is an
## Android/iOS feature — on the Windows touchscreen this is built for, tapping a
## `LineEdit` brings up nothing at all, so without these keys the kiosk cannot be
## signed into. The hardware keyboard keeps working alongside them for dev.
##
## Three pages (tracker tickets 4–6), switched from a control row under the keys:
##   Thai     — the standard Kedmanee (เกษมณี, TIS 820-2538) layout, both layers,
##              every key where a Thai typist's fingers expect it. Shift is
##              one-shot (the next key only); a double tap locks it.
##   English  — QWERTY; shift gives capitals, same rules.
##   Numbers  — 0–9 and - . _ for names like "Team-3".
## Every key types at the caret, not at the end, and ◄ ► move it; switching page
## or language never touches the text or the caret. The field keeps focus the
## whole time — no key ever takes it — so a hardware keyboard, a tap inside the
## field and the on-screen keys can all be used in the same sitting.
##
## Deleting (ticket 7): ⌫ ends the last letter row, as in the sign-in reference,
## two keys wide with an icon and a word; CLEAR sits in the control row and needs
## two taps — the first only arms it (red, "ยืนยัน?"), so a stray finger can
## never wipe a name. Both go dim while there is nothing to delete.

enum Mode { THAI, ENGLISH, NUMBERS }
enum Shift { OFF, ONCE, LOCKED }

## Kedmanee, row by row in QWERTY order (` 1 2 … = / q … \ / a … ' / z … /), each
## row a string of single characters: base layer, then shift layer. Exact, digits
## and punctuation included, so it can be checked against any Thai keyboard —
## tests/sign_in_keyboard_test.gd holds an independent copy of the standard.
const KEDMANEE := {
	"base": [
		"_ๅ/-ภถุึคตจขช",
		"ๆไำพะัีรนยบลฃ",
		"ฟหกดเ้่าสวง",
		"ผปแอิืทมใฝ",
	],
	"shift": [
		"%+๑๒๓๔ู฿๕๖๗๘๙",
		"๐\"ฎฑธํ๊ณฯญฐ,ฅ",
		"ฤฆฏโฌ็๋ษศซ.",
		"()ฉฮฺ์?ฒฬฦ",
	],
}

## The same 94 characters in the order Thai children learn them: all 44
## consonants (ก ไก่, ข ไข่, …) on the base layer, the vowels, tone marks, Thai
## digits and punctuation behind shift. Like every layout, its last row leaves
## room for the two-key ⌫ that ends it.
##
## NOTE: Kedmanee is a *touch-typing* layout — its order is by letter frequency,
## not by the ก ข ค alphabet a child recites. If kiosk observation shows kids
## hunting for letters, point THAI below at this one; nothing else changes.
const ALPHABETICAL := {
	"base": [
		"กขฃคฅฆงจฉชซ",
		"ฌญฎฏฐฑฒณดตถ",
		"ทธนบปผฝพฟภม",
		"ยรลวศษสหฬอฮ",
	],
	"shift": [
		"ะัาำิีึืฺุูเแ",
		"โใไๅๆ่้๊๋็์ํฯ",
		"ฤฦ๐๑๒๓๔๕๖๗๘๙_",
		"/-%+฿\",.()?",
	],
}

## The Thai layout the keyboard shows. The one-word swap described above.
const THAI := KEDMANEE

const ENGLISH := {
	"base": ["qwertyuiop", "asdfghjkl", "zxcvbnm"],
	"shift": ["QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"],
}

## A phone-style pad, with the three symbols a name or team tag might carry.
const NUMBERS := {
	"base": ["123-", "456.", "789_", "0"],
}
## Pad keys are wider: four of them fill a row's worth of a letter page.
const NUMBER_KEY_SCALE: float = 1.8

## 13 keys and the gaps between them fit the 972px between the layout margins.
const KEY_SIZE := Vector2(66, 54)
## The control row is a little taller than a letter row, as in the reference.
## Every key style pads the same, but ⇪ comes from a fallback font with a taller
## line; this clears it, so locking shift never nudges the screen above it.
const CONTROL_HEIGHT: float = 58.0
const KEY_GAP: int = 6
## The widest a row can be, in keys: the 13 of Kedmanee's top row.
const ROW_UNITS: float = 13.0
## ⌫ ends the last row of every page and is two keys wide — the biggest target
## on the keyboard, because it is the one a child hits most.
const BACKSPACE_WIDTH: float = 2.0
## How long an armed CLEAR waits for the second tap that confirms it.
const CLEAR_CONFIRM_SECONDS: float = 3.0
## Two taps on shift closer together than this lock it.
const DOUBLE_TAP_SECONDS: float = 0.4

const SHIFT_LABEL := "⇧"
const SHIFT_LOCKED_LABEL := "⇪"
## ⌫ and CLEAR carry an icon and a word. The icons are SVG, not font glyphs:
## they draw the same on the kiosk and in the web build, where the symbol
## fallback font does not exist.
const BACKSPACE_LABEL := "ลบ"
const BACKSPACE_ICON := preload("res://assets/ui/icons/backspace.svg")
const CLEAR_ICON := preload("res://assets/ui/icons/trash.svg")
const CLEAR_CONFIRM_LABEL := "ยืนยัน?"
## The icons' drawn width, so a 64px SVG sits beside the word at key-label size.
const ICON_WIDTH: int = 26
const LEFT := "◄"
const RIGHT := "►"
const SPACE_LABEL := "เว้นวรรค"
const CLEAR_LABEL := "ล้าง"
const NUMBERS_LABEL := "123"
const THAI_LABEL := "ไทย"
const ENGLISH_LABEL := "EN"
## On the number page, the key back to letters names the language it returns to.
const BACK_TO_THAI_LABEL := "กขค"
const BACK_TO_ENGLISH_LABEL := "ABC"

@onready var _name_field: LineEdit = $Layout/Column/Frame/Inset/Box/FieldBox/NameField
@onready var _play_button: Button = $Layout/Column/PlayButton
@onready var _keys: VBoxContainer = $Layout/Column/Frame/Inset/Box/Keyboard/Keys
@onready var _controls: HBoxContainer = $Layout/Column/Frame/Inset/Box/Keyboard/Controls
@onready var _back_button: Button = $BackButton
@onready var _prompt: Label = $Layout/Column/Frame/Inset/Box/Prompt

var mode: Mode = Mode.THAI
var shift: Shift = Shift.OFF
## The letters page the number page returns to.
var _last_letters: Mode = Mode.THAI
var _shift_tapped_at: float = -10.0
## Mode and row lengths of the keys on screen: when the next layer has the same
## shape, the keys are relabelled in place instead of rebuilt.
var _built_shape: String = ""

var _shift_key: Button
var _numbers_key: Button
var _thai_key: Button
var _english_key: Button
var _clear_key: Button
## Rebuilt with the rows it ends, so this always points at the one on screen.
var _backspace_key: Button
## When CLEAR was armed by its first tap, in seconds; negative while unarmed.
var _clear_armed_at: float = -1.0

var _leaving: bool = false

## A refused name (ticket 51): the prompt asks for another one, neutrally, for
## REFUSED_SECONDS or until the name is edited. Nothing about it is stored.
const REFUSED_TEXT := "ชื่อนี้ใช้ไม่ได้ ลองตั้งชื่ออื่นนะ"
const REFUSED_COLOR := Color(1.0, 0.78, 0.35)
const REFUSED_SECONDS := 4.0
var _prompt_text: String = ""
var _prompt_color: Color
var _refused_left: float = 0.0
## Where PLAY goes with an accepted name. A test swaps it to stay on screen.
var launch_target: Callable = SceneRouter.start_campaign


func _ready() -> void:
	_name_field.max_length = Leaderboard.NAME_LIMIT
	# No case-folding here: Thai has no upper and lower case, and the English
	# page's shift key is how a player chooses capitals.
	_name_field.text = GameState.player_name
	_name_field.caret_column = _name_field.text.length()
	_name_field.text_changed.connect(_on_name_changed)
	_name_field.text_submitted.connect(func(_t: String) -> void: _play())
	_name_field.grab_focus()

	_build_controls()
	_show_layer()
	# A gamepad has no letters (ticket 62): while one is in use the on-screen
	# keys take focus and A presses the one under it. Keys and touch type into
	# the field, which keeps focus.
	Controls.mode_changed.connect(_on_controls_mode)
	_apply_key_focus()
	_play_button.pressed.connect(_play)
	_back_button.pressed.connect(_on_back_pressed)
	_refresh_editing()


# --- Public: the keyboard's actions, also used by tests and tools/ShootScreen ---

func set_mode(new_mode: Mode) -> void:
	_disarm_clear()
	if new_mode != Mode.NUMBERS:
		_last_letters = new_mode
	mode = new_mode
	# A shift carried from one language into another would type a surprise.
	shift = Shift.OFF
	_show_layer()


func press_shift() -> void:
	if mode == Mode.NUMBERS:
		return
	_disarm_clear()
	var now := _now()
	match shift:
		Shift.OFF:
			shift = Shift.ONCE
			_shift_tapped_at = now
		Shift.ONCE:
			shift = Shift.LOCKED if now - _shift_tapped_at <= DOUBLE_TAP_SECONDS else Shift.OFF
		Shift.LOCKED:
			shift = Shift.OFF
	_show_layer()


## Types one character at the caret, as a character key does.
func type_key(character: String) -> void:
	_disarm_clear()
	_insert(character)
	# One-shot shift is spent by a character, and only by a character: moving the
	# caret or deleting does not use it up.
	if shift == Shift.ONCE:
		shift = Shift.OFF
		_show_layer()


func type_space() -> void:
	_disarm_clear()
	var text := _name_field.text
	var caret := _name_field.caret_column
	# Never a leading space or two in a row: the board would show them as a gap
	# that looks like a missing letter.
	if caret == 0 or text[caret - 1] == " " or (caret < text.length() and text[caret] == " "):
		return
	_insert(" ")


func backspace() -> void:
	_disarm_clear()
	var caret := _name_field.caret_column
	if caret == 0:
		return
	# One code point, as a Thai keyboard deletes: a tone mark goes before its letter.
	var text := _name_field.text
	_set_text(text.substr(0, caret - 1) + text.substr(caret), caret - 1)


## Empties the field at once. The CLEAR key does not call this directly — it
## goes through press_clear() and its confirming second tap.
func clear() -> void:
	_disarm_clear()
	_set_text("", 0)


## What the CLEAR key does: the first tap arms it (red, "ยืนยัน?"), a second tap
## within CLEAR_CONFIRM_SECONDS clears. Anything else pressed in between, or the
## time running out, disarms it — so a finger that brushes it never costs a name.
func press_clear() -> void:
	if _name_field.text.is_empty():
		return
	var now := _now()
	if clear_armed() and now - _clear_armed_at <= CLEAR_CONFIRM_SECONDS:
		clear()
		return
	_clear_armed_at = now
	_refresh_editing()
	get_tree().create_timer(CLEAR_CONFIRM_SECONDS).timeout.connect(
		func() -> void:
			# Only the timer of the arming still in force may disarm it.
			if _clear_armed_at == now:
				_disarm_clear())


func clear_armed() -> bool:
	return _clear_armed_at >= 0.0


## Moves the caret one whole character — a letter with its vowel and tone marks —
## so it can never stop between ก and the ่ written over it.
func move_caret(step: int) -> void:
	_disarm_clear()
	var caret := _name_field.caret_column
	var stops := _caret_stops(_name_field.text)
	if step < 0:
		for i in range(stops.size() - 1, -1, -1):
			if stops[i] < caret:
				_name_field.caret_column = stops[i]
				return
	else:
		for stop in stops:
			if stop > caret:
				_name_field.caret_column = stop
				return


## The rows the keys show right now.
func current_rows() -> Array:
	var layout: Dictionary = _layout()
	if shift != Shift.OFF and layout.has("shift"):
		return layout["shift"]
	return layout["base"]


# --- Building ---

func _layout() -> Dictionary:
	match mode:
		Mode.ENGLISH:
			return ENGLISH
		Mode.NUMBERS:
			return NUMBERS
	return THAI


func _build_controls() -> void:
	_shift_key = _make_control("ShiftKey", SHIFT_LABEL, 1.3, press_shift, &"KeyToggle")
	# The arrow glyphs are drawn small for their size; this is the key a child
	# has to notice is lit.
	_shift_key.add_theme_font_size_override("font_size", 28)
	_numbers_key = _make_control("NumbersKey", NUMBERS_LABEL, 1.3, _on_numbers_pressed, &"KeyAccent")
	_thai_key = _make_control("ThaiKey", THAI_LABEL, 1.1, set_mode.bind(Mode.THAI), &"KeyToggle")
	_english_key = _make_control("EnglishKey", ENGLISH_LABEL, 1.1, set_mode.bind(Mode.ENGLISH), &"KeyToggle")
	_make_control("SpaceKey", SPACE_LABEL, 3.0, type_space, &"KeyAccent")
	_make_control("LeftKey", LEFT, 1.0, move_caret.bind(-1), &"KeyCap")
	_make_control("RightKey", RIGHT, 1.0, move_caret.bind(1), &"KeyCap")
	# Wide enough for "ยืนยัน?" beside the icon too, so arming it never resizes
	# the key and shifts the row.
	_clear_key = _make_control("ClearKey", CLEAR_LABEL, 2.0, press_clear, &"KeyClear")
	_give_icon(_clear_key, CLEAR_ICON)


## `style` is one of the menu theme's key looks, after the sign-in reference:
## KeyAccent (bright blue: space, 123), KeyClear (purple), KeyCap (navy, like the
## letters) or KeyToggle — bright blue, gold while on, so shift and the active
## language are obvious at a glance.
func _make_control(node_name: String, label: String, width_scale: float,
		action: Callable, style: StringName) -> Button:
	var key := _new_key(label, width_scale)
	key.name = node_name
	key.custom_minimum_size.y = CONTROL_HEIGHT
	key.add_theme_font_size_override("font_size", 22)
	key.theme_type_variation = style
	key.toggle_mode = style == &"KeyToggle"
	key.pressed.connect(func() -> void:
		Audio.play("ui_key", -6.0, 0.05)
		action.call()
		# A toggle flips itself on press; put it back to what the state says.
		_refresh_controls())
	_controls.add_child(key)
	return key


func _new_key(label: String, width_scale: float) -> Button:
	var key := Button.new()
	key.text = label
	# The navy key from the sign-in reference; control keys pick another look.
	key.theme_type_variation = &"KeyCap"
	key.custom_minimum_size = Vector2(
		KEY_SIZE.x * width_scale + KEY_GAP * (width_scale - 1.0), KEY_SIZE.y)
	# Never take focus: the field has to keep the caret so a hardware keyboard
	# and the on-screen one can be used in the same sitting. The one exception
	# is a gamepad, which can only type by moving focus over the keys
	# (`_apply_key_focus`).
	key.focus_mode = _key_focus_mode()
	# Out of the automatic button click and onto a quieter, shorter one. A name
	# is thirty taps; at the volume of a menu button that is a drum solo.
	key.add_to_group(Audio.NO_CLICK_GROUP)
	return key


## Puts the current layer on the keys: relabelled in place when the shape is the
## same (shift on Kedmanee or English), rebuilt when it is not.
func _show_layer() -> void:
	var rows := current_rows()
	var shape := "%d:" % mode
	for row in rows:
		shape += "%d," % (row as String).length()
	if shape == _built_shape:
		for r in rows.size():
			var row_node := _keys.get_child(r)
			var row: String = rows[r]
			for k in row.length():
				(row_node.get_child(k) as Button).text = row[k]
	else:
		_rebuild_keys(rows)
		_built_shape = shape
	_refresh_controls()


func _rebuild_keys(rows: Array) -> void:
	for old in _keys.get_children():
		_keys.remove_child(old)
		old.queue_free()
	var scale := NUMBER_KEY_SCALE if mode == Mode.NUMBERS else 1.0
	for row in rows:
		var row_node := HBoxContainer.new()
		row_node.alignment = BoxContainer.ALIGNMENT_CENTER
		row_node.add_theme_constant_override("separation", KEY_GAP)
		_keys.add_child(row_node)
		for character in (row as String):
			var key := _new_key(character, scale)
			# A lone Thai vowel or tone mark draws on a dotted circle (◌ั, ◌์) —
			# HarfBuzz inserts it and the font carries U+25CC — so a key is never
			# a floating accent with nothing under it. That needs the room 24px
			# leaves it.
			key.add_theme_font_size_override("font_size", 24)
			# Reads the key's label when pressed, so a relabelled key types its
			# new character without being reconnected.
			key.pressed.connect(func() -> void:
				Audio.play("ui_key", -6.0, 0.05)
				type_key(key.text))
			row_node.add_child(key)
	# ⌫ ends the last row, where the reference puts it. It is not a character key:
	# the relabelling in _show_layer() walks only the row's characters, so this
	# one is never relabelled.
	_backspace_key = _new_key(BACKSPACE_LABEL, BACKSPACE_WIDTH)
	_backspace_key.name = "BackspaceKey"
	_backspace_key.add_theme_font_size_override("font_size", 22)
	_give_icon(_backspace_key, BACKSPACE_ICON)
	_backspace_key.pressed.connect(func() -> void:
		Audio.play("ui_key", -6.0, 0.05)
		backspace())
	_keys.get_child(_keys.get_child_count() - 1).add_child(_backspace_key)


func _key_focus_mode() -> Control.FocusMode:
	return Control.FOCUS_ALL if Controls.mode == Controls.Mode.PAD else Control.FOCUS_NONE


## Every on-screen key focusable for a pad, none otherwise. A pad picked up
## while the field (or nothing) has focus starts on the first letter.
func _apply_key_focus() -> void:
	var focus := _key_focus_mode()
	for key in all_keys():
		key.focus_mode = focus
	if focus == Control.FOCUS_ALL:
		var focused := get_viewport().gui_get_focus_owner()
		if focused == null or focused == _name_field:
			first_key().grab_focus()
	else:
		var focused := get_viewport().gui_get_focus_owner()
		if focused == null or (focused is Button and all_keys().has(focused)):
			_name_field.grab_focus()


func _on_controls_mode(_mode: int) -> void:
	_apply_key_focus()


## Every key of the on-screen keyboard: the letter rows, ⌫ and the control row.
func all_keys() -> Array[Button]:
	var keys: Array[Button] = []
	for row in _keys.get_children():
		for key in row.get_children():
			if key is Button and not key.is_queued_for_deletion():
				keys.append(key)
	for key in _controls.get_children():
		if key is Button:
			keys.append(key)
	return keys


## The top row's first letter.
func first_key() -> Button:
	for row in _keys.get_children():
		if row.is_queued_for_deletion():
			continue
		for key in row.get_children():
			if key is Button:
				return key
	return null


func _give_icon(key: Button, icon: Texture2D) -> void:
	key.icon = icon
	key.add_theme_constant_override("icon_max_width", ICON_WIDTH)
	key.add_theme_constant_override("h_separation", 8)


func _refresh_controls() -> void:
	var letters := mode != Mode.NUMBERS
	_shift_key.disabled = not letters
	_shift_key.set_pressed_no_signal(shift != Shift.OFF)
	_shift_key.text = SHIFT_LOCKED_LABEL if shift == Shift.LOCKED else SHIFT_LABEL
	if letters:
		_numbers_key.text = NUMBERS_LABEL
	else:
		_numbers_key.text = BACK_TO_THAI_LABEL if _last_letters == Mode.THAI else BACK_TO_ENGLISH_LABEL
	# On the number page the language it will return to stays lit.
	_thai_key.set_pressed_no_signal(_last_letters == Mode.THAI)
	_english_key.set_pressed_no_signal(_last_letters == Mode.ENGLISH)
	_refresh_editing()


func _on_numbers_pressed() -> void:
	set_mode(_last_letters if mode == Mode.NUMBERS else Mode.NUMBERS)


# --- Editing ---

func _insert(characters: String) -> void:
	var text := _name_field.text
	if text.length() + characters.length() > Leaderboard.NAME_LIMIT:
		return
	var caret := _name_field.caret_column
	_set_text(text.substr(0, caret) + characters + text.substr(caret), caret + characters.length())


func _set_text(text: String, caret: int) -> void:
	_name_field.text = text
	_name_field.caret_column = caret
	_refresh_editing()


func _disarm_clear() -> void:
	if clear_armed():
		_clear_armed_at = -1.0
		_refresh_editing()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Every caret position that is not inside a cluster: 0, then the end of each
## grapheme (a base letter and the marks stacked on it).
func _caret_stops(text: String) -> PackedInt32Array:
	var stops := PackedInt32Array([0])
	var breaks := TextServerManager.get_primary_interface().string_get_character_breaks(text)
	for b in breaks:
		if b > stops[stops.size() - 1]:
			stops.append(b)
	if stops[stops.size() - 1] != text.length():
		stops.append(text.length())
	return stops


## Typing on a hardware keyboard: the field changed under an armed CLEAR.
func _on_name_changed(_text: String) -> void:
	_clear_armed_at = -1.0
	_refresh_editing()


## Everything that depends on what is in the field.
##
## PLAY stays disabled on an empty name rather than substituting a default one.
## An unnamed row on a shared board belongs to nobody, and the whole point of
## this screen is that the score has an owner. ⌫ and CLEAR go dim with nothing
## to delete, and CLEAR shows whether it is armed.
func _refresh_editing() -> void:
	if is_name_refused():
		_restore_prompt()
	var empty := _name_field.text.is_empty()
	_play_button.disabled = _name_field.text.strip_edges().is_empty()
	if empty:
		_clear_armed_at = -1.0
	if _backspace_key:
		_backspace_key.disabled = empty
	if _clear_key:
		_clear_key.disabled = empty
		var armed := clear_armed()
		_clear_key.theme_type_variation = &"KeyDanger" if armed else &"KeyClear"
		_clear_key.text = CLEAR_CONFIRM_LABEL if armed else CLEAR_LABEL


func _play() -> void:
	var name := _name_field.text.strip_edges()
	if name.is_empty() or _leaving:
		return
	if not NameFilter.is_allowed(name):
		_refuse_name()
		return
	_leaving = true
	GameState.player_name = name
	launch_target.call()


## The name is kept in the field so it can be edited; the prompt says, kindly,
## to choose another. Never the reason, never logged.
func _refuse_name() -> void:
	if _prompt_text.is_empty():
		_prompt_text = _prompt.text
		_prompt_color = _prompt.get_theme_color("font_color")
	_prompt.text = REFUSED_TEXT
	_prompt.add_theme_color_override("font_color", REFUSED_COLOR)
	_refused_left = REFUSED_SECONDS


func _process(delta: float) -> void:
	if _refused_left > 0.0:
		_refused_left -= delta
		if _refused_left <= 0.0:
			_restore_prompt()


func is_name_refused() -> bool:
	return _refused_left > 0.0


func _restore_prompt() -> void:
	_refused_left = 0.0
	if not _prompt_text.is_empty():
		_prompt.text = _prompt_text
		_prompt.add_theme_color_override("font_color", _prompt_color)


func _on_back_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	SceneRouter.show_title()
