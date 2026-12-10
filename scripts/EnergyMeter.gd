class_name EnergyMeter
extends PanelContainer
## The energy meter (tracker ticket 14): a battery, the word "พลังงาน", the bar
## and a percentage. The quiz and the battle HUD both show this one scene, so
## the resource the quiz charges is visibly the one the aliens drain. Its name,
## icon and colours live here and nowhere else.
##
## It only draws. Whoever owns it passes the energy in with `show_energy()`.

## The resource's name, everywhere it is mentioned: the meter, the quiz's
## reward lines, the briefing's objectives. `tests/energy_meter_test.gd` checks
## they agree.
const LABEL := "พลังงาน"
const ICON := preload("res://assets/ui/icons/battery.svg")
## Bar colour at full and at empty. It reddens as the run gets dangerous, so
## trouble reads without measuring the bar.
const FULL_COLOR := Color(0.25, 0.92, 0.62)
const LOW_COLOR := Color(0.95, 0.24, 0.2)
## How long a change takes to slide in.
const SLIDE_SECONDS := 0.25

@onready var _icon: TextureRect = $Row/Icon
@onready var _label: Label = $Row/Words/Label
@onready var _bar: ProgressBar = $Row/Words/Bar
@onready var _percent: Label = $Row/Percent

var _fill: StyleBoxFlat
var _tween: Tween
var _blink: Tween


func _ready() -> void:
	_icon.texture = ICON
	_label.text = LABEL
	# Own copy of the fill, so recolouring one meter can't touch another.
	_fill = _bar.get_theme_stylebox("fill").duplicate()
	_bar.add_theme_stylebox_override("fill", _fill)
	_show(_bar.value)


## The bar colour for a fraction of full. Weighted toward red early: the last
## third of the bar is the dangerous part.
static func color_for(fraction: float) -> Color:
	return LOW_COLOR.lerp(FULL_COLOR, sqrt(clampf(fraction, 0.0, 1.0)))


## "70%" for a fraction of full.
static func percent_text(fraction: float) -> String:
	return "%d%%" % roundi(clampf(fraction, 0.0, 1.0) * 100.0)


## Show `energy` out of `max_energy`, sliding there unless `animate` is false.
func show_energy(energy: float, max_energy: float, animate: bool = true, seconds: float = SLIDE_SECONDS) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_bar.max_value = max_energy
	if not animate or not is_inside_tree():
		_show(energy)
		return
	_tween = create_tween()
	_tween.tween_method(_show, _bar.value, energy, seconds) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## A red blink, for a ship getting through. A new blink replaces one still
## running, rather than two tweens fighting over the bar's colour.
func flash() -> void:
	if _blink != null and _blink.is_valid():
		_blink.kill()
	var blink := create_tween()
	_blink = blink
	blink.tween_property(_bar, "modulate", Color(1.8, 0.5, 0.45), 0.06)
	blink.tween_property(_bar, "modulate", Color.WHITE, 0.35)


func fraction() -> float:
	return 0.0 if _bar.max_value <= 0.0 else _bar.value / _bar.max_value


func shown_text() -> String:
	return _percent.text


func _show(value: float) -> void:
	_bar.value = value
	var shown := fraction()
	_percent.text = percent_text(shown)
	if _fill != null:
		_fill.bg_color = color_for(shown)
