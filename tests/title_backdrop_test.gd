# gdUnit4 test suite for the title screen's backdrop in a bright room.
#
# Requirements tracker item 3: the station and the aliens behind the main menu
# must stay visible in a bright exhibition hall, without washing out the menu.
# What made them hard to see was quiet, and so is drifting back to it: stills at
# a third of the panel's resolution, a photograph held at half strength, ships at
# 35 %. Each just looks like a dimmer build — on the developer's dark monitor it
# looks fine. These pin the treatment, and that the text-first screens sharing
# the same pieces (briefing, fact card, quiz) were left as they were.
extends GdUnitTestSuite

const TITLE := "res://scenes/Title.tscn"
const SPACE_BACKDROP := "res://scenes/SpaceBackdrop.tscn"
const GRADE := "res://assets/shaders/attract_grade.gdshader"
const OUTLINE := "res://assets/shaders/sprite_outline.gdshader"

## A 1080p panel's width: anything smaller is blown up and goes soft.
const MIN_STILL_WIDTH: int = 1920
## Below this the photograph is dimmed again, and room light greys it out.
const MIN_IMAGE_ALPHA: float = 0.8
const MIN_SHIP_OPACITY: float = 0.8


func _title_in_tree() -> Control:
	var title: Control = auto_free(load(TITLE).instantiate())
	add_child(title)
	return title


func test_every_still_is_full_resolution_and_mipmapped() -> void:
	var AttractBackdrop := load("res://scripts/AttractBackdrop.gd")
	for index in range(1, CampaignData.count() + 1):
		var path: String = AttractBackdrop.IMAGE_PATH % index
		var image: Image = (load(path) as Texture2D).get_image()
		assert_int(image.get_width()).override_failure_message(
			"%s is %dpx wide; re-shoot it at 1920x1080 (CLAUDE.md, attract stills)"
			% [path, image.get_width()]
		).is_greater_equal(MIN_STILL_WIDTH)
		# The grade's clarity reads a lower mip level; without mipmaps it reads
		# the full image and the local contrast silently does nothing.
		assert_bool(image.has_mipmaps()).override_failure_message(
			"%s was imported without mipmaps (mipmaps/generate in its .import)" % path
		).is_true()


func test_the_attract_photographs_are_graded_and_near_full_strength() -> void:
	var attract: Control = _title_in_tree().get_node("Attract")
	assert_float(attract.image_alpha).is_greater_equal(MIN_IMAGE_ALPHA)
	var layers: Array[TextureRect] = []
	for child in attract.get_children():
		if child is TextureRect and child.material != null:
			layers.append(child)
	assert_int(layers.size()).override_failure_message(
		"the attract cycle's two photograph layers have no grade material"
	).is_equal(2)
	for layer in layers:
		assert_str((layer.material as ShaderMaterial).shader.resource_path).is_equal(GRADE)
		assert_int(layer.texture_filter).is_equal(CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS)
	assert_float(layers[0].modulate.a).is_equal_approx(attract.image_alpha, 0.001)


func test_the_grade_lifts_and_sharpens_rather_than_dims() -> void:
	var attract: Control = _title_in_tree().get_node("Attract")
	# A gamma above 1 or a negative clarity would darken and soften: the reverse.
	assert_float(attract.lift).is_less(1.0)
	assert_float(attract.clarity).is_greater(0.0)
	assert_float(attract.contrast).is_greater_equal(1.0)


func test_the_title_ships_are_bold_and_outlined() -> void:
	var title := _title_in_tree()
	var traffic: Control = title.get_node("SpaceBackdrop")
	assert_float(traffic.ship_opacity).is_greater_equal(MIN_SHIP_OPACITY)
	assert_float(traffic.ship_outline).is_greater(0.0)
	var ships := traffic.get_node("Traffic").get_children()
	assert_int(ships.size()).is_greater(0)
	for ship in ships:
		var material := (ship as CanvasItem).material as ShaderMaterial
		assert_object(material).override_failure_message(
			"a title ship has no outline material"
		).is_not_null()
		assert_str(material.shader.resource_path).is_equal(OUTLINE)


func test_words_drawn_straight_on_the_photograph_are_outlined() -> void:
	# Everything else on the title sits on an opaque pill or the ribbon; these
	# three are drawn on the scenery itself.
	var title: Control = auto_free(load(TITLE).instantiate())
	for path in ["Attract/Caption", "Attract/Caption/Destination", "Version"]:
		var label: Label = title.get_node(path)
		assert_int(label.get_theme_constant("outline_size")).override_failure_message(
			"%s has no outline, and the brighter backdrop can swallow it" % path
		).is_greater(0)


func test_the_middle_is_shaded_and_the_edges_are_not() -> void:
	var title: Control = auto_free(load(TITLE).instantiate())
	var shade: TextureRect = title.get_node_or_null("Shade")
	assert_object(shade).is_not_null()
	var gradient := (shade.texture as GradientTexture2D).gradient
	# Darker in the middle than anywhere else, and clear by the edge, so the
	# scenery out at the sides is shown at full strength.
	assert_float(gradient.sample(0.0).a).is_greater(gradient.sample(0.5).a)
	assert_float(gradient.sample(1.0).a).is_equal_approx(0.0, 0.001)


func test_the_text_screens_keep_their_faint_backdrop() -> void:
	# The briefing and the quiz use SpaceBackdrop's own defaults; the title's
	# bolder ships are overrides on its instance, not a change to them.
	var backdrop: Control = auto_free(load(SPACE_BACKDROP).instantiate())
	assert_float(backdrop.ship_opacity).is_less_equal(0.4)
	assert_float(backdrop.ship_outline).is_equal(0.0)
