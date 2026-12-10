extends Node
## The venue grade over the whole picture (tracker ticket 13).
##
## One CanvasLayer above every other layer (IdleWatch's warning included)
## holds a full-screen ColorRect running `display_grade.gdshader` over what has
## already been drawn. It lives under /root, so it outlasts every scene change
## and grades the 3D battle, the HUD and all the 2D screens the same way.
##
## Its four numbers are the `display` section of `Config`, which staff tune
## standing at the kiosk on the calibration screen (`DisplayCalibration.tscn`)
## and which the idle reset never touches: they belong to the venue, not to a
## visitor. The layer follows `Config.changed`, so dragging a slider regrades
## the screen at once. When all four are neutral the layer is hidden and costs
## nothing.
##
## The targeted fixes for the same ticket read the same section themselves:
## `AlienShip` (alien_rim) and `HUD` (hud_backing).

const SHADER := preload("res://assets/shaders/display_grade.gdshader")
## Above IdleWatch's warning (100), so that is graded too.
const LAYER := 128
## The `display` keys the shader takes, each named as its uniform.
const GRADE_KEYS: Array[String] = ["brightness", "contrast", "saturation", "shadow_lift"]

var _layer: CanvasLayer


func _ready() -> void:
	_layer = make_filter()
	add_child(_layer)
	Config.changed.connect(_on_config_changed)


## The graded layer, live at the current settings. Also used by
## tools/ShootScreen, whose SubViewport this autoload's layer can't reach.
static func make_filter() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "DisplayGrade"
	layer.layer = LAYER
	var rect := ColorRect.new()
	rect.name = "Grade"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = SHADER
	rect.material = material
	layer.add_child(rect)
	refresh(layer)
	return layer


## Push the current settings into a layer made by `make_filter()`.
static func refresh(layer: CanvasLayer) -> void:
	var material: ShaderMaterial = layer.get_node("Grade").material
	for key in GRADE_KEYS:
		material.set_shader_parameter(key, Config.get_float("display", key))
	layer.visible = not is_neutral()


## One grey level (0-1) through the grade at the current settings: the shader's
## arithmetic, in GDScript, so a test can hold the shipped preset to what the
## calibration ramp asks of staff (the ends of the ramp stay apart). Keep it in
## step with display_grade.gdshader.
static func grade_level(level: float) -> float:
	var c := pow(maxf(level, 0.0), Config.get_float("display", "shadow_lift"))
	c = (c - 0.5) * Config.get_float("display", "contrast") + 0.5
	# Saturation does nothing to a grey.
	c *= Config.get_float("display", "brightness")
	return clampf(c, 0.0, 1.0)


## True when the grade would change nothing.
static func is_neutral() -> bool:
	for key in GRADE_KEYS:
		if not is_equal_approx(Config.get_float("display", key), 1.0):
			return false
	return true


## A white veil over everything, `alpha` strong: the dev tools' stand-in for
## reflected glare (`SHOOT_GLARE=0.3`), so a change is judged the way the venue
## will see it and not on a dark monitor. Never used by the game itself.
static func make_glare(alpha: float) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "Glare"
	layer.layer = LAYER + 1
	var veil := ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.color = Color(1, 1, 1, alpha)
	layer.add_child(veil)
	return layer


## The live layer, for tests.
func layer() -> CanvasLayer:
	return _layer


func _on_config_changed(section: String, _key: String) -> void:
	if section == "display":
		refresh(_layer)
