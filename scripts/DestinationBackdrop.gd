class_name DestinationBackdrop
extends Control
## The scene's own photograph, held still behind a menu screen.
##
## Same images and the same cover-fit as the title's attract cycle — this is that
## screen's still frame rather than its slideshow. The briefing and the space-facts
## browser both use it, so a mission reads as a *place* from the moment it opens instead
## of only once the battle loads.
##
## The pictures are photographs of the real `Game.tscn` scenes with the HUD
## hidden, which is why they are worth showing here: the briefing then advertises
## the game the player is about to be dropped into, and cannot drift out of step
## with it. (`CampaignData`'s `look.photo` plates are the other candidate and the
## wrong one — those are authored for a 3D quad, in assorted aspect ratios and
## tinted for scene lighting, not composed to sit behind a paragraph of text.)

## Shared with `AttractBackdrop`, which aliases this rather than keeping its own
## copy — one source of truth, and one test guarding both screens' art.
const IMAGE_PATH := "res://assets/backdrop/destination_%d.png"

## How strongly the photograph is allowed to show. The attract screen can afford
## 0.5 behind its outlined logo art; these screens are read at 28 and the story
## line has to win, so they set this lower per instance.
@export_range(0.0, 1.0) var image_alpha: float = 0.40
## Faded in rather than cut to, so the screen arrives instead of appearing.
@export var fade_in: float = 0.9
## Run the photograph through the title's grade (`attract_grade.gdshader`), so a
## screen can show it as bright as the title does. The four knobs below default
## to `AttractBackdrop`'s, the values tuned for a bright exhibition hall.
@export var graded: bool = false
@export_range(0.3, 1.0) var lift: float = 0.8
@export_range(0.0, 2.0) var clarity: float = 0.6
@export_range(0.5, 2.0) var contrast: float = 1.08
@export_range(0.0, 2.0) var saturation: float = 1.15

const GRADE := preload("res://assets/shaders/attract_grade.gdshader")

var _image: TextureRect
## Shared by every layer, so a cross-fade never runs between two grades.
var _grade: ShaderMaterial


func _ready() -> void:
	# Scenery, never a target: the screens above this one own every touch.
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var path := IMAGE_PATH % GameState.scene_index
	if not ResourceLoader.exists(path):
		# No still for this destination. The dark backdrop underneath is a
		# perfectly good screen, so this quietly does nothing — same deliberate
		# silence as a missing sound, for the same reason: a kiosk with a child
		# standing at it must not stop for a missing asset.
		return

	if graded:
		_grade = ShaderMaterial.new()
		_grade.shader = GRADE
		_grade.set_shader_parameter("lift", lift)
		_grade.set_shader_parameter("clarity", clarity)
		_grade.set_shader_parameter("contrast", contrast)
		_grade.set_shader_parameter("saturation", saturation)

	_image = _make_layer(path)

	create_tween().tween_property(_image, "modulate:a", image_alpha, fade_in)


## Switch to another destination's still, cross-fading from the current one.
## The briefing never needs this — it shows the scene being played,
## read in `_ready()` — but the space-facts browser changes destination in place.
func show_destination(index: int) -> void:
	var path := IMAGE_PATH % index
	if not ResourceLoader.exists(path):
		if _image != null:
			create_tween().tween_property(_image, "modulate:a", 0.0, 0.25)
		return
	var incoming := _make_layer(path)
	var outgoing := _image
	_image = incoming
	var fade := create_tween().set_parallel(true)
	fade.tween_property(incoming, "modulate:a", image_alpha, 0.35)
	if outgoing != null:
		fade.tween_property(outgoing, "modulate:a", 0.0, 0.35)
		fade.chain().tween_callback(outgoing.queue_free)


## Jump to the fully-revealed state — what a tap during a screen's reveal asks
## for. Safe to call when there is no photograph.
func settle() -> void:
	if _image != null:
		_image.modulate.a = image_alpha


## One photograph, invisible, ready to fade in.
func _make_layer(path: String) -> TextureRect:
	var layer := TextureRect.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	# The stills are 16:9, as is the screen this is built for, so "covered" and
	# "not distorted" are the same thing here. COVERED keeps that true if the
	# window is ever letterboxed differently.
	layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _grade != null:
		layer.material = _grade
		# The grade's clarity reads a lower mip level; without a mipmapped
		# filter that read returns the full-size image and does nothing.
		layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	layer.texture = load(path)
	layer.modulate.a = 0.0
	add_child(layer)
	return layer
