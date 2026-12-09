extends Control
## The title screen's attract mode: the four destinations, slowly cross-fading.
##
## Storyboard screen 1 asks the idle kiosk to advertise the campaign — "the four
## scene backdrops (ISS, Moon, Mars, Earth) slowly cross-fade behind the logo,
## previewing the campaign". A child walking past should be able to see what
## they would be flying to before deciding to touch anything.
##
## The images are photographs of the *real* battle scenes, taken through
## `Game.tscn` with the HUD hidden, so the attract screen cannot drift out of
## step with what the game actually looks like. Re-shoot them if the scene looks
## change: the harness that made them is described in `planning/IMPLEMENTATION_PLAN.md`.
##
## Everything is driven off `CampaignData`, image path included, so a fifth
## destination is a table entry plus a `destination_5.png` and no code.

## The briefing and the space-facts browser show the same photographs, held still. Aliased
## rather than repeated so there is one path to fix and one test guarding it.
const IMAGE_PATH := DestinationBackdrop.IMAGE_PATH
## Seconds a destination is held before it starts giving way to the next.
const HOLD: float = 6.0
const FADE: float = 2.2
const GRADE := preload("res://assets/shaders/attract_grade.gdshader")

## How the title's backdrop holds up in a bright exhibition hall (tracker ticket
## 3). These are the knobs to turn at the kiosk, under its real lighting; all
## five are shader or alpha values, so none needs the stills re-shot. Tickets 14
## and 57 (venue brightness, staff settings) are expected to drive them from a
## configuration file — keep them here, together, for that.
##
## How strongly the photograph shows over the near-black backdrop. Nearly full:
## the menu is opaque pills and the logo carries its own outline, so the scenery
## no longer has to be dimmed for them. The `Shade` in Title.tscn darkens only
## the middle, behind the logo and the menu, to keep them first.
@export_range(0.0, 1.0) var image_alpha: float = 0.92
## Shadow lift (a gamma; lower = brighter darks). See attract_grade.gdshader.
@export_range(0.3, 1.0) var lift: float = 0.8
## Local contrast: edges of the station, Earth's limb, the buildings.
@export_range(0.0, 2.0) var clarity: float = 0.6
@export_range(0.5, 2.0) var contrast: float = 1.08
@export_range(0.0, 2.0) var saturation: float = 1.15

@onready var _caption: Label = $Caption
@onready var _destination: Label = $Caption/Destination

var _layers: Array[TextureRect] = []
var _textures: Array[Texture2D] = []
var _indices: Array[int] = []
var _front: int = 0
var _showing: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_load_destinations()
	if _textures.is_empty():
		# No photographs yet — the plain dark backdrop underneath is a perfectly
		# good title screen, so this quietly does nothing rather than failing.
		_caption.hide()
		return

	# One material for both layers: they are the same photographs graded the
	# same way, and a cross-fade between two grades would read as a flicker.
	var grade := ShaderMaterial.new()
	grade.shader = GRADE
	grade.set_shader_parameter("lift", lift)
	grade.set_shader_parameter("clarity", clarity)
	grade.set_shader_parameter("contrast", contrast)
	grade.set_shader_parameter("saturation", saturation)

	for i in 2:
		var layer := TextureRect.new()
		layer.material = grade
		# The grade's clarity reads a lower mip level; without a mipmapped filter
		# that read returns the full-size image and the effect does nothing.
		layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		layer.set_anchors_preset(Control.PRESET_FULL_RECT)
		layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		# The stills are 16:9, as is the screen this is built for, so "covered"
		# and "not distorted" are the same thing here. KEEP_ASPECT_COVERED holds
		# that true if the window is ever letterboxed differently.
		layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.modulate.a = 0.0
		add_child(layer)
		# Below the caption, which was authored first.
		move_child(layer, i)
		_layers.append(layer)

	_layers[0].texture = _textures[0]
	_layers[0].modulate.a = image_alpha
	_set_caption(0)
	_cycle()


## The campaign scene whose still is on screen now (1 when there are none), so
## a button on the title can carry on from what the child was looking at.
func current_destination() -> int:
	return _indices[_showing] if not _indices.is_empty() else 1


func _load_destinations() -> void:
	for index in range(1, CampaignData.count() + 1):
		var path := IMAGE_PATH % index
		if not ResourceLoader.exists(path):
			continue
		_textures.append(load(path))
		# Kept alongside, because a missing image must not shift the captions:
		# the third *picture* is not necessarily the third *scene*.
		_indices.append(index)


func _cycle() -> void:
	# One destination is not a slideshow. It is also not a bug — a build with a
	# single backdrop should show it, not blink it at itself forever.
	if _textures.size() < 2:
		return
	while is_inside_tree():
		await get_tree().create_timer(HOLD).timeout
		if not is_inside_tree():
			return
		_advance()
		await get_tree().create_timer(FADE).timeout


func _advance() -> void:
	var next := (_showing + 1) % _textures.size()
	var incoming := _layers[1 - _front]
	incoming.texture = _textures[next]
	incoming.modulate.a = 0.0
	# Draw order is child order, so the one fading in has to be moved on top —
	# otherwise it appears from behind the outgoing image and the cross-fade
	# reads as a flicker rather than a dissolve.
	move_child(incoming, _layers.size() - 1)

	var fade := create_tween().set_parallel(true)
	fade.tween_property(incoming, "modulate:a", image_alpha, FADE)
	fade.tween_property(_layers[_front], "modulate:a", 0.0, FADE)

	# The words change at the darkest point of the dissolve, where neither
	# picture is really on screen, so a destination is never captioned wrong.
	var words := create_tween()
	words.tween_property(_caption, "modulate:a", 0.0, FADE * 0.45)
	words.tween_callback(_set_caption.bind(next))
	words.tween_property(_caption, "modulate:a", 1.0, FADE * 0.45)

	_front = 1 - _front
	_showing = next


func _set_caption(slot: int) -> void:
	var index := _indices[slot]
	_caption.text = "ภารกิจที่ %d จาก %d" % [index, CampaignData.count()]
	_destination.text = CampaignData.scene_name(index)
	_destination.add_theme_color_override("font_color", CampaignData.accent(index))
