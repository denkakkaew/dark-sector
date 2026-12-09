extends Control
## Staff screen: tune the venue readability settings at the kiosk (ticket 13).
##
## One slider per key of Config's `display` section. A slider sets the value
## live, so the `Display` grade, the HUD strip and the alien rim all follow as
## it moves, and the test pattern on the left (a grey ramp, Thai text at three
## sizes, a photo with a ship, the energy meter, the pills) shows the result
## under the venue's real lights. SAVE writes the section into `game.cfg`;
## leaving any other way (BACK, or the idle reset taking an abandoned screen
## back to the title) puts back what was there when the screen opened, so
## half-tuned values never outlive the visit that made them.
##
## Reached only by holding the title's version stamp (Title.gd). No PIN, by the
## client's choice. The first piece of the staff settings ticket 56 asks for.

## The settings, in the order the sliders show them.
const KEYS: Array[String] = ["brightness", "contrast", "saturation", "shadow_lift", "alien_rim", "hud_backing"]
const NAMES := {
	"brightness": "ความสว่าง",
	"contrast": "ความต่างของสี",
	"saturation": "ความสดของสี",
	"shadow_lift": "ยกเงามืด",
	"alien_rim": "ขอบเรืองแสงยาน",
	"hud_backing": "แถบเข้มหลังแถบบน",
}
## A hint under a name, where the direction isn't obvious.
const HINTS := {
	"shadow_lift": "น้อย = เงาสว่างขึ้น",
}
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

@onready var _ramp: HBoxContainer = $Pattern/Box/Ramp
@onready var _grid: GridContainer = $Controls/Box/Grid
@onready var _readout: Label = $Controls/Box/Readout
@onready var _path: Label = $Controls/Box/Path
@onready var _status: Label = $Status
@onready var _save_button: Button = $Buttons/SaveButton
@onready var _defaults_button: Button = $Buttons/DefaultsButton
@onready var _back_button: Button = $Buttons/BackButton


func _ready() -> void:
	_snapshot = current_values()
	_build_ramp()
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


## The section as it is now, key -> value.
func current_values() -> Dictionary:
	var values := {}
	for key in KEYS:
		values[key] = Config.get_float("display", key)
	return values


## One setting, as a slider moving would set it.
func set_setting(key: String, value: float) -> void:
	# Two decimals, through text: a slider's float steps land on values like
	# 1.2999999999999998, which is what game.cfg would otherwise say.
	Config.set_value("display", key, float("%.2f" % value))
	_status.text = UNSAVED_TEXT


## Write the section to `save_path`. What was saved is what leaving keeps.
func save() -> bool:
	var ok := Config.save_section("display", save_path)
	if ok:
		_snapshot = current_values()
	_status.text = SAVED_TEXT if ok else FAILED_TEXT
	return ok


## Every slider back to the shipped venue preset (not saved until SAVE).
func use_defaults() -> void:
	for key in KEYS:
		Config.set_value("display", key, Config.default_of("display", key))
	_status.text = UNSAVED_TEXT


## Put back the values from when the screen opened (or were last saved).
func restore() -> void:
	for key in KEYS:
		Config.set_value("display", key, _snapshot[key])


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


func _build_rows() -> void:
	for key in KEYS:
		var spec: Dictionary = Config.DEFAULTS["display"][key]
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", -2)
		words.custom_minimum_size = Vector2(170, 0)
		var name_label := Label.new()
		name_label.text = NAMES[key]
		name_label.add_theme_font_size_override("font_size", 17)
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.add_child(name_label)
		var key_label := Label.new()
		key_label.text = key if not HINTS.has(key) else "%s · %s" % [key, HINTS[key]]
		key_label.add_theme_font_size_override("font_size", 12)
		key_label.add_theme_color_override("font_color", Color(0.7, 0.76, 0.88))
		words.add_child(key_label)
		_grid.add_child(words)

		var slider := HSlider.new()
		slider.name = key
		slider.min_value = float(spec["min"])
		slider.max_value = float(spec["max"])
		slider.step = 0.01
		slider.custom_minimum_size = Vector2(200, 44)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.focus_mode = Control.FOCUS_NONE
		slider.value = Config.get_float("display", key)
		slider.value_changed.connect(func(value: float) -> void: set_setting(key, value))
		_grid.add_child(slider)
		_sliders[key] = slider

		var value_label := Label.new()
		value_label.custom_minimum_size = Vector2(52, 0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.add_theme_font_size_override("font_size", 18)
		_grid.add_child(value_label)
		_value_labels[key] = value_label


## A slider, for tests.
func slider(key: String) -> HSlider:
	return _sliders[key]


func _on_config_changed(section: String, _key: String) -> void:
	if section == "display":
		_refresh()


func _refresh() -> void:
	var parts: PackedStringArray = ["[display]"]
	for key in KEYS:
		var value := Config.get_float("display", key)
		(_sliders[key] as HSlider).set_value_no_signal(value)
		(_value_labels[key] as Label).text = "%.2f" % value
		parts.append("%s=%.2f" % [key, value])
	_readout.text = "  ".join(parts)
