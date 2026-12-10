extends Control
## Staff screen: tune the venue readability settings at the kiosk (ticket 13).
##
## One slider per staff setting in `game.cfg`, on three tabs: the display
## (ticket 13), the alien size (ticket 21) and the timings (ticket 18). A
## slider sets the value live, so the `Display` grade, the HUD strip and the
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
		"staff_hold_seconds",
	],
}
## The tabs' Thai names, in order.
const TABS := {
	"display": "การแสดงผล", "aliens": "ยานต่างดาว", "items": "ไอเทม",
	"combo": "คอมโบ", "waves": "คลื่น", "difficulty": "ความยาก",
	"feedback": "เอฟเฟกต์", "timing": "เวลา",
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
}
## A hint under a name, where the direction isn't obvious.
const HINTS := {
	"shadow_lift": "น้อย = เงาสว่างขึ้น",
	"scale": "ใหญ่ = ยิงง่ายขึ้น",
	"shake": "0 = ไม่สั่น",
	"aim_assist_degrees": "0 = ไม่ช่วย",
}
const OFF_TEXT := "ปิด"
## Steps in the grey ramp (0 = black, last = white).
const RAMP_STEPS := 11
const SAVED_TEXT := "บันทึกแล้ว ✔ ค่านี้จะใช้ทุกครั้งที่เปิดเกม"
const FAILED_TEXT := "บันทึกไม่สำเร็จ: เขียนไฟล์ไม่ได้ ค่าจะกลับเป็นเดิมเมื่อออกจากหน้านี้"
const UNSAVED_TEXT := "ยังไม่ได้บันทึก"

## Where SAVE writes; a test points it at a temporary file.
var save_path: String = Config.OVERRIDE_PATH
## Where BACK goes; a test swaps it so nothing changes scene.
var exit_target: Callable = SceneRouter.show_title

## The values to put back on leaving without saving.
var _snapshot := {}
var _sliders := {}
var _value_labels := {}
var _leaving := false
## The tab showing.
var section := "display"
var _tab_buttons := {}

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
	_snapshot = current_values()
	_build_ramp()
	_build_tabs()
	_build_rows()
	$Pattern/Box/Samples/Hud/EnergyMeter.show_energy(70, 100, false)
	_save_button.pressed.connect(save)
	_defaults_button.pressed.connect(use_defaults)
	_back_button.pressed.connect(go_back)
	Config.changed.connect(_on_config_changed)
	_path.text = ProjectSettings.globalize_path(save_path)
	_refresh()


func _exit_tree() -> void:
	restore()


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
		tab.custom_minimum_size = Vector2(110, 34)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_theme_font_size_override("font_size", 15)
		tab.set_pressed_no_signal(name == section)
		tab.pressed.connect(show_section.bind(name))
		_tabs.add_child(tab)
		_tab_buttons[name] = tab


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
	for key in SECTIONS[section]:
		var spec: Dictionary = Config.DEFAULTS[section][key]
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", -2)
		words.custom_minimum_size = Vector2(190, 0)
		var name_label := Label.new()
		name_label.text = NAMES[key]
		name_label.add_theme_font_size_override("font_size", 17)
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.add_child(name_label)
		var key_label := Label.new()
		key_label.text = key if not HINTS.has(key) else "%s · %s" % [key, HINTS[key]]
		key_label.add_theme_font_size_override("font_size", 12)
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
