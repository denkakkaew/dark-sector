extends Control
## Staff screen: tune the venue readability settings at the kiosk (ticket 13).
##
## One slider per staff setting in `game.cfg`, one tab per section (`SECTIONS`):
## the display (ticket 13), the alien size (ticket 21), the timings (ticket 18)
## and the rest. A slider sets the value live, so the `Display` grade, the HUD strip and the
## alien rim and glow follow as it moves, and the test pattern on the left (a
## grey ramp, Thai text at three sizes, a photo with a ship, the energy meter,
## the pills) shows the result under the venue's real lights; the size and the
## timings take effect on the next battle or screen. SAVE writes every
## section into `game.cfg`;
## leaving any other way (BACK, or the idle reset taking an abandoned screen
## back to the title) puts back what was there when the screen opened, so
## half-tuned values never outlive the visit that made them.
##
## Reached only by holding the title's version stamp (Title.gd). No PIN, by the
## client's choice. The first piece of the staff settings ticket 56 asks for.
##
## The data tab ("ข้อมูล", tickets 47-49) is the leaderboard's storage:
## the cap on rows, what is stored and when it was last saved, free disk space,
## the backups, any storage problem in red, and "back up now" and "restore the
## latest backup" (two taps). A problem here is what the title's ⚠ points at.
##
## The system tab ("ระบบ", tickets 55-58) holds the venue's music and effects
## levels, the pointer and full-screen switches, the version, and "ปิดเกม":
## two taps close the game for maintenance and tell the kiosk launcher not to
## start it again (`Kiosk.staff_exit()`).

## Every staff setting, by tab, in the order the sliders show them: all of
## game.cfg except `testing`, a developer's seed that only debug builds read.
## A key added to Config.DEFAULTS shows here once it is listed below.
const SECTIONS := {
	"display": ["brightness", "contrast", "saturation", "shadow_lift", "alien_rim", "alien_glow", "hud_backing"],
	"aliens": ["scale", "hitbox_scale", "aim_assist_degrees"],
	"items": [
		"shield_charges", "boost_charges", "nuke_charges",
		"shield_seconds", "boost_seconds", "boost_fire_rate", "nuke_hold_seconds",
	],
	"combo": ["window_seconds", "milestone_every", "bonus_per_step"],
	"waves": ["waves_per_scene", "wave_break_seconds", "alien_count", "spawn_interval", "alien_speed", "time_limit_seconds"],
	"difficulty": ["easy_scale", "hard_scale"],
	"feedback": ["shake", "popup_scale", "popup_seconds"],
	"timing": [
		"briefing_min_read_seconds", "briefing_countdown_seconds", "briefing_auto_advance_seconds",
		"quiz_min_read_seconds", "quiz_countdown_seconds", "quiz_auto_advance_seconds",
		"staff_hold_seconds", "idle_seconds", "idle_warning_seconds",
	],
	"leaderboard": ["max_entries"],
	"kiosk": ["music_level", "effects_level", "hide_cursor", "keep_fullscreen"],
}
## The tabs' Thai names, in order.
const TABS := {
	"display": "การแสดงผล", "aliens": "ยานต่างดาว", "items": "ไอเทม",
	"combo": "คอมโบ", "waves": "คลื่น", "difficulty": "ความยาก",
	"feedback": "เอฟเฟกต์", "timing": "เวลา", "leaderboard": "ข้อมูล",
	"kiosk": "ระบบ",
}
## The display keys (the first tab), as the screen began with them.
const KEYS: Array[String] = ["brightness", "contrast", "saturation", "shadow_lift", "alien_rim", "alien_glow", "hud_backing"]
const NAMES := {
	"brightness": "ความสว่าง",
	"contrast": "ความต่างของสี",
	"saturation": "ความสดของสี",
	"shadow_lift": "ยกเงามืด",
	"alien_rim": "ขอบเรืองแสงยาน",
	"alien_glow": "ยานเรืองแสงในตัว",
	"hud_backing": "แถบเข้มหลังแถบบน",
	"scale": "ขนาดยานต่างดาว",
	"hitbox_scale": "พื้นที่ยิงโดน (เท่า)",
	"aim_assist_degrees": "ช่วยเล็ง (องศา)",
	"briefing_min_read_seconds": "บรีฟ: อ่านอย่างน้อย",
	"briefing_countdown_seconds": "บรีฟ: นับถอยหลัง",
	"briefing_auto_advance_seconds": "บรีฟ: ไปต่อเอง",
	"quiz_min_read_seconds": "คำถาม: อ่านอย่างน้อย",
	"quiz_countdown_seconds": "คำถาม: นับถอยหลัง",
	"quiz_auto_advance_seconds": "คำถาม: ไปต่อเอง",
	"staff_hold_seconds": "กดค้างเปิดหน้านี้",
	"idle_seconds": "ไม่มีคนแตะ กลับหน้าแรก",
	"idle_warning_seconds": "เตือนก่อนกลับ",
	"shield_charges": "โล่ ต่อด่าน",
	"boost_charges": "ยิงรัว ต่อด่าน",
	"nuke_charges": "ระเบิดใหญ่ ต่อด่าน",
	"shield_seconds": "โล่อยู่นาน",
	"boost_seconds": "ยิงรัวนาน",
	"boost_fire_rate": "ยิงรัวเร็วขึ้น (เท่า)",
	"nuke_hold_seconds": "กดค้างระเบิดใหญ่",
	"window_seconds": "คอมโบต้องยิงภายใน",
	"milestone_every": "โบนัสทุก ๆ",
	"bonus_per_step": "โบนัสต่อคอมโบ",
	"waves_per_scene": "จำนวนคลื่นต่อด่าน",
	"wave_break_seconds": "พักระหว่างคลื่น",
	"alien_count": "จำนวนยาน (เท่า)",
	"spawn_interval": "ระยะห่างยาน (เท่า)",
	"alien_speed": "ความเร็วยาน (เท่า)",
	"time_limit_seconds": "เวลาต่อด่าน",
	"easy_scale": "ง่าย: ความเร็ว (เท่า)",
	"hard_scale": "ยาก: ความเร็ว (เท่า)",
	"shake": "จอสั่น",
	"popup_scale": "ขนาดตัวเลขคะแนน",
	"popup_seconds": "ตัวเลขคะแนนอยู่นาน",
	"max_entries": "เก็บคะแนนสูงสุด (แถว)",
	"music_level": "เสียงเพลงของงาน",
	"effects_level": "เสียงเอฟเฟกต์ของงาน",
	"hide_cursor": "ซ่อนลูกศรเมาส์",
	"keep_fullscreen": "เต็มจอเสมอ",
}
## A hint under a name, where the direction isn't obvious.
const HINTS := {
	"shadow_lift": "น้อย = เงาสว่างขึ้น",
	"scale": "ใหญ่ = ยิงง่ายขึ้น",
	"shake": "0 = ไม่สั่น",
	"aim_assist_degrees": "0 = ไม่ช่วย",
	"music_level": "ผู้เล่นลดได้ เพิ่มไม่ได้",
	"effects_level": "ผู้เล่นลดได้ เพิ่มไม่ได้",
}
## When a change takes effect, for a key whose Config row says (ticket 56).
## A key without `applies` takes effect at once; nothing needs a restart.
const APPLIES_TEXT := {
	"next_game": "มีผลเกมถัดไป",
	"next_save": "มีผลเมื่อบันทึกคะแนนครั้งถัดไป",
}
const ON_TEXT := "เปิด"
## Seconds an armed CLOSE GAME waits for its second tap.
const CLOSE_CONFIRM_SECONDS := 4.0
const CLOSE_TEXT := "ปิดเกม"
const OFF_TEXT := "ปิด"
## Steps in the grey ramp (0 = black, last = white).
const RAMP_STEPS := 11
const SAVED_TEXT := "บันทึกแล้ว ✔ ค่านี้จะใช้ทุกครั้งที่เปิดเกม"
const FAILED_TEXT := "บันทึกไม่สำเร็จ: เขียนไฟล์ไม่ได้ ค่าจะกลับเป็นเดิมเมื่อออกจากหน้านี้"
const UNSAVED_TEXT := "ยังไม่ได้บันทึก"
## Seconds an armed RESTORE waits for its second tap.
const RESTORE_CONFIRM_SECONDS := 4.0
const PROBLEM_COLOR := Color(1.0, 0.45, 0.4)

## Where SAVE writes; a test points it at a temporary file.
var save_path: String = Config.OVERRIDE_PATH
## Where BACK goes; a test swaps it so nothing changes scene.
var exit_target: Callable = SceneRouter.show_title
## Where "manage board" goes (ticket 52); a test swaps it too.
var manage_target: Callable = SceneRouter.show_leaderboard_admin
## What "close game" calls (ticket 58); returns false if it couldn't. A test
## swaps it, so the test run never quits.
var close_target: Callable = Kiosk.staff_exit

## The values to put back on leaving without saving.
var _snapshot := {}
var _sliders := {}
var _value_labels := {}
var _leaving := false
## The tab showing.
## Tabs with more settings than this lay their rows out tighter.
const COMPACT_AFTER := 8
var section := "display"
var _tab_buttons := {}
## The data tab's status lines and buttons, built once, shown on that tab only.
var _data_box: VBoxContainer
var _data_lines: Label
var _data_problem: Label
var _data_result: Label
var _backup_button: Button
var _restore_button: Button
var _acknowledge_button: Button
var _manage_button: Button
## Seconds left for RESTORE's second tap, or 0 while it isn't armed.
var _restore_armed: float = 0.0
## The system tab's lines and CLOSE GAME (ticket 58), shown on that tab only.
var _system_box: VBoxContainer
var _system_lines: Label
var _system_result: Label
var _recovery_ack_button: Button
var _close_button: Button
var _close_armed: float = 0.0

@onready var _ramp: HBoxContainer = $Pattern/Box/Ramp
@onready var _tabs: HFlowContainer = $Controls/Box/Tabs
@onready var _grid: GridContainer = $Controls/Box/Grid
@onready var _readout: Label = $Controls/Box/Readout
@onready var _path: Label = $Path
@onready var _status: Label = $Status
@onready var _save_button: Button = $Buttons/SaveButton
@onready var _defaults_button: Button = $Buttons/DefaultsButton
@onready var _back_button: Button = $Buttons/BackButton


func _ready() -> void:
	# Back from the board admin screen: open on the tab it was reached from.
	if SECTIONS.has(SceneRouter.calibration_tab):
		section = SceneRouter.calibration_tab
	SceneRouter.calibration_tab = ""
	_snapshot = current_values()
	_build_ramp()
	_build_tabs()
	_build_data_box()
	_build_system_box()
	_build_rows()
	$Pattern/Box/Samples/Hud/EnergyMeter.show_energy(70, 100, false)
	_save_button.pressed.connect(save)
	_defaults_button.pressed.connect(use_defaults)
	_back_button.pressed.connect(go_back)
	Config.changed.connect(_on_config_changed)
	Leaderboard.storage_changed.connect(_refresh_data)
	_path.text = ProjectSettings.globalize_path(save_path)
	_refresh()


func _exit_tree() -> void:
	restore()


func _process(delta: float) -> void:
	if _restore_armed > 0.0:
		_restore_armed -= delta
		if _restore_armed <= 0.0:
			_disarm_restore()
	if _close_armed > 0.0:
		_close_armed -= delta
		if _close_armed <= 0.0:
			_disarm_close()


## Every setting as it is now, "section/key" -> value.
func current_values() -> Dictionary:
	var values := {}
	for name in SECTIONS:
		for key in SECTIONS[name]:
			values[name + "/" + key] = Config.get_float(name, key)
	return values


## One setting on the tab showing, as its slider moving would set it.
func set_setting(key: String, value: float) -> void:
	var spec: Dictionary = Config.DEFAULTS[section][key]
	if spec.get("off", false) and value < float(spec["min"]):
		# The notch left of the range: "never".
		value = 0.0
	# Two decimals, through text: a slider's float steps land on values like
	# 1.2999999999999998, which is what game.cfg would otherwise say.
	Config.set_value(section, key, float("%.2f" % value))
	_status.text = UNSAVED_TEXT


## Write every section to `save_path`. What was saved is what leaving keeps.
func save() -> bool:
	var ok := true
	for name in SECTIONS:
		ok = Config.save_section(name, save_path) and ok
	if ok:
		_snapshot = current_values()
	_status.text = SAVED_TEXT if ok else FAILED_TEXT
	return ok


## The tab showing back to the shipped values (not saved until SAVE).
func use_defaults() -> void:
	for key in SECTIONS[section]:
		Config.set_value(section, key, Config.default_of(section, key))
	_status.text = UNSAVED_TEXT


## Put back every value from when the screen opened (or was last saved).
func restore() -> void:
	for path in _snapshot:
		var parts: PackedStringArray = path.split("/")
		Config.set_value(parts[0], parts[1], _snapshot[path])


## Show one tab's sliders.
func show_section(name: String) -> void:
	section = name
	for tab in _tab_buttons:
		(_tab_buttons[tab] as Button).set_pressed_no_signal(tab == name)
	_build_rows()
	_refresh()


func go_back() -> void:
	if _leaving:
		return
	_leaving = true
	restore()
	exit_target.call()


func _build_ramp() -> void:
	for step in RAMP_STEPS:
		var level := float(step) / float(RAMP_STEPS - 1)
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 2)
		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(40, 46)
		swatch.color = Color(level, level, level)
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(swatch)
		var number := Label.new()
		number.text = str(step)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		number.add_theme_font_size_override("font_size", 14)
		cell.add_child(number)
		_ramp.add_child(cell)


func _build_tabs() -> void:
	var group := ButtonGroup.new()
	for name in SECTIONS:
		var tab := Button.new()
		tab.name = name
		tab.text = TABS[name]
		tab.toggle_mode = true
		tab.button_group = group
		tab.focus_mode = Control.FOCUS_NONE
		tab.theme_type_variation = &"ChoicePill"
		tab.custom_minimum_size = Vector2(88, 34)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_theme_font_size_override("font_size", 14)
		tab.set_pressed_no_signal(name == section)
		tab.pressed.connect(show_section.bind(name))
		_tabs.add_child(tab)
		_tab_buttons[name] = tab
		# The pill's own padding is for big menu buttons; nine tabs fit two rows
		# only with less at the sides, and the nine-setting timing tab clears the
		# buttons only with less above and below.
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			var style: StyleBox = tab.get_theme_stylebox(state).duplicate()
			style.content_margin_left = 6.0
			style.content_margin_right = 6.0
			style.content_margin_top = 2.0
			style.content_margin_bottom = 2.0
			tab.add_theme_stylebox_override(state, style)


## The slider's notch for a setting: whole numbers step by one; a short range
## (a ratio) by a hundredth; seconds by half a second; long spans by five.
static func _step_for(spec: Dictionary) -> float:
	if typeof(spec["default"]) == TYPE_INT:
		return 1.0
	var span := float(spec["max"]) - float(spec["min"])
	if span <= 2.0:
		return 0.01
	if span <= 30.0:
		return 0.5
	return 5.0


func _value_text(key: String, value: float) -> String:
	var spec: Dictionary = Config.DEFAULTS[section][key]
	if spec.get("off", false) and value == 0.0:
		return OFF_TEXT
	if spec.get("toggle", false):
		return ON_TEXT if roundi(value) == 1 else OFF_TEXT
	if key.ends_with("_level"):
		return "%d%%" % roundi(value * 100.0)
	if key.ends_with("_seconds"):
		return ("%d วิ" % roundi(value)) if typeof(spec["default"]) == TYPE_INT or value >= 10.0 else ("%.1f วิ" % value)
	if typeof(spec["default"]) == TYPE_INT:
		return "%d" % roundi(value)
	return "%.2f" % value


func _build_rows() -> void:
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_sliders.clear()
	_value_labels.clear()
	# A tab with more rows than COMPACT_AFTER sets them a little tighter, so
	# the longest (timing, nine settings) still clears the buttons.
	var compact: bool = SECTIONS[section].size() > COMPACT_AFTER
	for key in SECTIONS[section]:
		var spec: Dictionary = Config.DEFAULTS[section][key]
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", -4 if compact else -2)
		words.custom_minimum_size = Vector2(190, 0)
		var name_label := Label.new()
		name_label.text = NAMES[key]
		name_label.add_theme_font_size_override("font_size", 15 if compact else 17)
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.add_child(name_label)
		var key_label := Label.new()
		key_label.text = key_line(section, key)
		key_label.add_theme_font_size_override("font_size", 11 if compact else 12)
		key_label.add_theme_color_override("font_color", Color(0.7, 0.76, 0.88))
		# The long timing keys would widen the column past the panel.
		key_label.clip_text = true
		key_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		key_label.custom_minimum_size = Vector2(190, 0)
		words.add_child(key_label)
		_grid.add_child(words)

		var slider := HSlider.new()
		slider.name = key
		var step := _step_for(spec)
		# A "0 = never" setting gets one extra notch on the left, which is off.
		slider.min_value = float(spec["min"]) - (step if spec.get("off", false) else 0.0)
		slider.max_value = float(spec["max"])
		slider.step = step
		slider.custom_minimum_size = Vector2(170, 36)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.focus_mode = Control.FOCUS_NONE
		slider.value = Config.get_float(section, key)
		slider.value_changed.connect(func(value: float) -> void: set_setting(key, value))
		_grid.add_child(slider)
		_sliders[key] = slider

		var value_label := Label.new()
		value_label.custom_minimum_size = Vector2(72, 0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.add_theme_font_size_override("font_size", 18)
		_grid.add_child(value_label)
		_value_labels[key] = value_label


func _build_data_box() -> void:
	_data_box = VBoxContainer.new()
	_data_box.name = "Data"
	_data_box.add_theme_constant_override("separation", 6)
	_data_lines = _data_label(15, Color(0.86, 0.91, 1.0))
	_data_box.add_child(_data_lines)
	_data_problem = _data_label(16, PROBLEM_COLOR)
	_data_box.add_child(_data_problem)
	var row := HBoxContainer.new()
	row.name = "Actions"
	row.add_theme_constant_override("separation", 10)
	_backup_button = _data_button("BackupButton", "สำรองตอนนี้", backup_now)
	row.add_child(_backup_button)
	_restore_button = _data_button("RestoreButton", "กู้คืนสำรองล่าสุด", press_restore)
	row.add_child(_restore_button)
	_manage_button = _data_button("ManageButton", "จัดการกระดาน", manage_board)
	row.add_child(_manage_button)
	_acknowledge_button = _data_button("AcknowledgeButton", "รับทราบ", acknowledge)
	row.add_child(_acknowledge_button)
	_data_box.add_child(row)
	_data_result = _data_label(14, Color(0.8, 0.87, 1.0))
	_data_box.add_child(_data_result)
	$Controls/Box.add_child(_data_box)


func _data_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(480, 0)
	return label


func _data_button(node_name: String, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.theme_type_variation = &"MenuPill"
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, 40)
	button.add_theme_font_size_override("font_size", 15)
	button.pressed.connect(action)
	return button


## The small line under a setting's name: when it takes effect (if not at
## once), its game.cfg key, and a hint where the direction isn't obvious.
static func key_line(tab: String, key: String) -> String:
	var parts: PackedStringArray = []
	var applies: String = Config.DEFAULTS[tab][key].get("applies", "")
	if not applies.is_empty():
		parts.append(APPLIES_TEXT[applies])
	parts.append(key)
	if HINTS.has(key):
		parts.append(HINTS[key])
	return " · ".join(parts)


func _build_system_box() -> void:
	_system_box = VBoxContainer.new()
	_system_box.name = "System"
	_system_box.add_theme_constant_override("separation", 6)
	_system_lines = _data_label(15, Color(0.86, 0.91, 1.0))
	_system_lines.name = "Lines"
	_system_lines.text = system_status_text()
	_system_box.add_child(_system_lines)
	var row := HBoxContainer.new()
	row.name = "Actions"
	_close_button = _data_button("CloseButton", CLOSE_TEXT, press_close)
	row.add_child(_close_button)
	# The launcher's note after a restart nobody asked for (ticket 61).
	_recovery_ack_button = _data_button("RecoveryAckButton", "รับทราบ", acknowledge_recovery)
	_recovery_ack_button.visible = Kiosk.has_recovery()
	row.add_child(_recovery_ack_button)
	_system_box.add_child(row)
	_system_result = _data_label(14, Color(0.8, 0.87, 1.0))
	_system_result.name = "Result"
	_system_box.add_child(_system_result)
	$Controls/Box.add_child(_system_box)


## The system tab's lines: the version, what the settings above do, and
## (ticket 61) the last restart the kiosk made by itself and how many today.
static func system_status_text() -> String:
	var lines := PackedStringArray([
		"เวอร์ชัน %s · เริ่มใหม่เองใน 24 ชม.: %d ครั้ง" % [
			load("res://scripts/Title.gd").version_text(), Kiosk.restarts_in_last_day()],
		"ทุกค่ามีผลทันที ไม่ต้องเปิดเกมใหม่ (ยกเว้นที่เขียนว่ามีผลเกมถัดไป)",
		"ซ่อนลูกศรและเต็มจอเสมอ ทำงานเฉพาะเกมตัวจริง",
	])
	if Kiosk.has_recovery():
		lines.append(Kiosk.recovery_text())
		lines.append("บันทึกอยู่ที่ launcher.log และ logs/godot.log ในโฟลเดอร์ข้อมูล")
	return "\n".join(lines)


## Staff have seen the restart note: it goes, and the title's ⚠ with it.
func acknowledge_recovery() -> void:
	Kiosk.acknowledge_recovery()
	_recovery_ack_button.visible = false
	_system_lines.text = system_status_text()
	_system_result.text = "รับทราบแล้ว"


## CLOSE GAME takes two taps: the first arms it, the second within
## CLOSE_CONFIRM_SECONDS closes the game and tells the kiosk launcher not to
## start it again. Unsaved values are lost, as with BACK; the armed text says so.
func press_close() -> void:
	if _close_armed <= 0.0:
		_close_armed = CLOSE_CONFIRM_SECONDS
		_close_button.text = "ยืนยันปิดเกม?"
		_close_button.theme_type_variation = &"KeyDanger"
		_system_result.text = "กดอีกครั้งเพื่อปิดเกม เครื่องจะไม่เปิดเกมใหม่เองจนกว่าจะเปิดเกมหรือรีสตาร์ทเครื่อง"
		if has_unsaved_changes():
			_system_result.text += "\nค่าที่ยังไม่ได้บันทึกจะหายไป"
		return
	_disarm_close()
	if not close_target.call():
		_system_result.text = Kiosk.last_problem


func is_close_armed() -> bool:
	return _close_armed > 0.0


func has_unsaved_changes() -> bool:
	return current_values() != _snapshot


func _disarm_close() -> void:
	_close_armed = 0.0
	if _close_button != null:
		_close_button.text = CLOSE_TEXT
		_close_button.theme_type_variation = &"MenuPill"


## The data tab's status, for the screen and for tests.
static func data_status_text() -> String:
	var lines: PackedStringArray = []
	lines.append("คะแนนบนกระดาน %d / %d แถว · ไฟล์ %s" % [
		Leaderboard.entries.size(), Leaderboard.max_entries(), _bytes_text(Leaderboard.file_bytes())])
	var saved := Leaderboard.last_saved_at.replace("T", " ") if not Leaderboard.last_saved_at.is_empty() else "ยังไม่เคย"
	var folder := ProjectSettings.globalize_path(Leaderboard.file_path).get_base_dir()
	var free := SafeFile.space_left(folder)
	lines.append("บันทึกล่าสุด %s · ที่ว่างในดิสก์ %s" % [saved, "ไม่ทราบ" if free < 0 else _bytes_text(free)])
	var backups := Leaderboard.backups()
	lines.append("สำรองไว้ %d ชุด%s" % [backups.size(), "" if backups.is_empty() else " · ล่าสุด " + backups[0].get_file()])
	return "\n".join(lines)


## Every storage problem staff should see, one per line; "" when all is well.
static func data_problem_text() -> String:
	var lines: PackedStringArray = []
	if not Leaderboard.storage_problem.is_empty():
		lines.append("⚠ " + Leaderboard.storage_problem + " · คะแนนยังอยู่ในเครื่อง จะลองบันทึกใหม่เมื่อมีคนเล่นจบ")
	if not Leaderboard.load_notice.is_empty():
		lines.append("⚠ " + Leaderboard.load_notice)
	if not SessionLog.storage_problem.is_empty():
		lines.append("⚠ " + SessionLog.storage_problem)
	return "\n".join(lines)


static func _bytes_text(bytes: int) -> String:
	if bytes >= 1024 * 1024 * 1024:
		return "%.1f GB" % (bytes / 1073741824.0)
	if bytes >= 1024 * 1024:
		return "%.1f MB" % (bytes / 1048576.0)
	return "%.1f KB" % (bytes / 1024.0)


func backup_now() -> void:
	var path := Leaderboard.backup_now()
	_data_result.text = ("สำรองแล้ว: " + path.get_file()) if not path.is_empty() else "สำรองไม่ได้ (ยังไม่มีไฟล์คะแนน หรือเขียนไม่ได้)"
	_refresh_data()


## RESTORE takes two taps: the first arms it, the second within
## RESTORE_CONFIRM_SECONDS restores.
func press_restore() -> void:
	if _restore_armed <= 0.0:
		_restore_armed = RESTORE_CONFIRM_SECONDS
		_restore_button.text = "ยืนยันกู้คืน?"
		_restore_button.theme_type_variation = &"KeyDanger"
		_data_result.text = "กดอีกครั้งเพื่อแทนกระดานด้วยสำรองล่าสุด (กระดานตอนนี้จะถูกสำรองไว้ก่อน)"
		return
	_disarm_restore()
	var from := Leaderboard.restore_latest_backup()
	_data_result.text = ("กู้คืนจาก %s แล้ว · กดกู้คืนอีกครั้งเพื่อย้อนกลับ" % from.get_file()) if not from.is_empty() else "ไม่มีสำรองที่อ่านได้"
	_refresh_data()


## Off to the board admin screen. Unsaved slider changes are put back on the
## way out, as BACK does (`_exit_tree`).
func manage_board() -> void:
	if _leaving:
		return
	_leaving = true
	manage_target.call()


func is_restore_armed() -> bool:
	return _restore_armed > 0.0


func acknowledge() -> void:
	Leaderboard.acknowledge_notice()
	_refresh_data()


func _disarm_restore() -> void:
	_restore_armed = 0.0
	if _restore_button != null:
		_restore_button.text = "กู้คืนสำรองล่าสุด"
		_restore_button.theme_type_variation = &"MenuPill"


func _refresh_data() -> void:
	if _data_box == null:
		return
	_data_box.visible = section == "leaderboard"
	_data_lines.text = data_status_text()
	_data_problem.text = data_problem_text()
	_data_problem.visible = not _data_problem.text.is_empty()
	_acknowledge_button.visible = not Leaderboard.load_notice.is_empty()


## Real visits so far (SessionLog): how many, the last one, the median of ten.
static func session_summary_text() -> String:
	var summary: Dictionary = SessionLog.summary()
	if summary["runs"] == 0:
		return "ยังไม่มีรอบที่บันทึกเวลาไว้"
	return "เล่นไปแล้ว %d รอบ · รอบล่าสุด %s · มัธยฐาน 10 รอบ %s" % [
		summary["runs"], GameState.format_time(summary["last"]), GameState.format_time(summary["median"])]


## A slider on the tab showing, for tests.
func slider(key: String) -> HSlider:
	return _sliders[key]


func _on_config_changed(changed: String, _key: String) -> void:
	if changed == section:
		_refresh()


func _refresh() -> void:
	var parts: PackedStringArray = ["[%s]" % section]
	for key in SECTIONS[section]:
		var spec: Dictionary = Config.DEFAULTS[section][key]
		var value := Config.get_float(section, key)
		var shown := value
		if spec.get("off", false) and value == 0.0:
			shown = (_sliders[key] as HSlider).min_value
		(_sliders[key] as HSlider).set_value_no_signal(shown)
		(_value_labels[key] as Label).text = _value_text(key, value)
		parts.append(("%s=%d" % [key, roundi(value)]) if typeof(spec["default"]) == TYPE_INT else ("%s=%.2f" % [key, value]))
	_readout.text = "  ".join(parts)
	# The values line is for the Display Test Log, which records the display tab;
	# the timing tab shows how long real visits take (ticket 40) instead.
	_readout.visible = section == "display" or section == "timing"
	if section == "timing":
		_readout.text = session_summary_text()
	_disarm_restore()
	_data_result.text = ""
	_refresh_data()
	_disarm_close()
	if _system_box != null:
		_system_box.visible = section == "kiosk"
		_system_result.text = ""
