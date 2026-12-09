extends Control
## A floating, waving 3D character on the title screen, after the splash
## reference (planning/1. Title Splash screen.png). Two scenes use it:
## TitleAstronaut.tscn (the sign-in astronaut, rigged by
## blender/export_astronaut.py) on the left of the menu and TitleAlien.tscn
## (the green alien, built and rigged by blender/export_alien_mascot.py) on
## its right. Each scene picks its model and tunes the float below.
##
## The model renders into its own transparent SubViewport, which is drawn here
## as a picture. That viewport is sized in real screen pixels, not in the
## 1152×648 canvas units the rest of the title is laid out in: with
## `canvas_items` stretch a canvas-sized viewport would be scaled up ~1.7× on a
## 1080p panel and look soft next to the logo.
##
## `unlit` is for a model whose texture is a painting with its own shading (the
## astronaut): lighting it again would shade it twice and stop it matching the
## 2D art. A flat-coloured model (the alien) is lit by its scene's own light.
##
## The character floats rather than stands: leaning back, rocking and turning
## slowly about its middle, and drifting a little, each motion on its own
## period so the drift never visibly repeats. The wave plays on top.
##
## Decoration only — it never takes a touch.

const ANIMATION := &"wave"

@export var model: PackedScene
@export var unlit := true
## The model's origin is between its feet; it floats about its middle.
@export var middle_height := 0.95
## How far it leans back (degrees; positive tips the head toward the screen's
## left), and how much it rocks, nods and turns around that: (degrees, seconds
## per cycle).
@export var lean := 10.0
@export var rock := Vector2(5.0, 7.0)
@export var nod := Vector2(4.0, 9.0)
@export var turn := Vector2(9.0, 11.0)
## Drift in model units (the characters are 1.9 tall): (distance, seconds per cycle).
@export var bob := Vector2(0.06, 5.0)
@export var sway := Vector2(0.04, 8.0)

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
	pivot.position.y = middle_height
	_stage.add_child(pivot)
	var body: Node3D = model.instantiate()
	body.position.y = -middle_height
	pivot.add_child(body)
	if unlit:
		# Set on the model's own material, shared by every screen that shows it
		# (all of them want it unlit). A per-instance override copy does the same
		# on screen, but freeing one logs an error under the headless test runner.
		for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
			for surface in mesh.mesh.get_surface_count():
				var material := mesh.get_active_material(surface) as BaseMaterial3D
				material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	player = body.find_child("AnimationPlayer", true, false)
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
		_wave(nod), _wave(turn), lean + _wave(rock))
	pivot.position = Vector3(_wave(sway), middle_height + _wave(bob), 0.0)


## A sine of `amount_and_period.x`, one cycle every `amount_and_period.y` seconds.
func _wave(amount_and_period: Vector2) -> float:
	return amount_and_period.x * sin(TAU * _time / amount_and_period.y)


## Renders at the size this control really covers on the panel.
func _fit_viewport() -> void:
	var scale := get_viewport().get_final_transform().get_scale()
	_viewport.size = Vector2i((size * scale).ceil()).max(Vector2i.ONE)
