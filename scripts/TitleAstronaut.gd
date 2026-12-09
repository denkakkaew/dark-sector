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
## Decoration only — it never takes a touch.

const MODEL := preload("res://assets/object/astronaut/astronaut.glb")
const ANIMATION := &"wave"
## A slow float on top of the wave's own sway: he is in space.
const FLOAT_HEIGHT := 5.0
const FLOAT_SECONDS := 2.6

@onready var _viewport: SubViewport = $Viewport
@onready var _picture: TextureRect = $Picture
@onready var _stage: Node3D = $Viewport/Stage

var player: AnimationPlayer


func _ready() -> void:
	var model: Node3D = MODEL.instantiate()
	_stage.add_child(model)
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

	var rest := _picture.position.y
	var bob := create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	bob.tween_property(_picture, "position:y", rest - FLOAT_HEIGHT, FLOAT_SECONDS)
	bob.tween_property(_picture, "position:y", rest, FLOAT_SECONDS)


## Renders at the size this control really covers on the panel.
func _fit_viewport() -> void:
	var scale := get_viewport().get_final_transform().get_scale()
	_viewport.size = Vector2i((size * scale).ceil()).max(Vector2i.ONE)
