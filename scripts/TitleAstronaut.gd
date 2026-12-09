extends Control
## The waving astronaut on the title screen, after the splash reference
## (planning/1. Title Splash screen.png): the sign-in astronaut as a 3D model,
## rigged and animated by blender/export_astronaut.py.
##
## The model renders into its own transparent SubViewport, which is drawn here
## as a picture. That viewport is sized in real screen pixels, not in the
## 1152×648 canvas units the rest of the title is laid out in: with
## `canvas_items` stretch a canvas-sized viewport would be scaled up ~1.7× on a
## 1080p panel and look soft next to the logo.
##
## Drawn unlit: the model's texture is a painting with its own shading, so
## lighting it again would shade it twice and stop it matching the 2D art.
## He floats rather than stands: leaning back, rocking and turning slowly about
## his middle, and drifting a little, each motion on its own period so the
## drift never visibly repeats. The wave plays on top.
##
## Decoration only — it never takes a touch.

const MODEL := preload("res://assets/object/astronaut/astronaut.glb")
const ANIMATION := &"wave"
## The model's origin is between its feet; it floats about its middle.
const MIDDLE_HEIGHT := 0.95
## How far he leans back (degrees, head toward the screen's left), and how
## much he rocks, nods and turns around that: (degrees, seconds per cycle).
const LEAN := 10.0
const ROCK := Vector2(5.0, 7.0)
const NOD := Vector2(4.0, 9.0)
const TURN := Vector2(9.0, 11.0)
## Drift in model units (he is 1.9 tall): (distance, seconds per cycle).
const BOB := Vector2(0.06, 5.0)
const SWAY := Vector2(0.04, 8.0)

@onready var _viewport: SubViewport = $Viewport
@onready var _picture: TextureRect = $Picture
@onready var _stage: Node3D = $Viewport/Stage

var player: AnimationPlayer
## What floats: the model hangs from this, at its middle.
var pivot: Node3D
var _time := 0.0


func _ready() -> void:
	pivot = Node3D.new()
	pivot.name = "Pivot"
	pivot.position.y = MIDDLE_HEIGHT
	_stage.add_child(pivot)
	var model: Node3D = MODEL.instantiate()
	model.position.y = -MIDDLE_HEIGHT
	pivot.add_child(model)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface).duplicate() as BaseMaterial3D
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mesh.set_surface_override_material(surface, material)
	player = model.find_child("AnimationPlayer", true, false)
	player.get_animation(ANIMATION).loop_mode = Animation.LOOP_LINEAR
	player.play(ANIMATION)

	_picture.texture = _viewport.get_texture()
	resized.connect(_fit_viewport)
	get_viewport().size_changed.connect(_fit_viewport)
	_fit_viewport()
	_float(0.0)


func _process(delta: float) -> void:
	_float(delta)


func _float(delta: float) -> void:
	_time += delta
	pivot.rotation_degrees = Vector3(
		_wave(NOD), _wave(TURN), LEAN + _wave(ROCK))
	pivot.position = Vector3(_wave(SWAY), MIDDLE_HEIGHT + _wave(BOB), 0.0)


## A sine of `amount_and_period.x`, one cycle every `amount_and_period.y` seconds.
func _wave(amount_and_period: Vector2) -> float:
	return amount_and_period.x * sin(TAU * _time / amount_and_period.y)


## Renders at the size this control really covers on the panel.
func _fit_viewport() -> void:
	var scale := get_viewport().get_final_transform().get_scale()
	_viewport.size = Vector2i((size * scale).ceil()).max(Vector2i.ONE)
