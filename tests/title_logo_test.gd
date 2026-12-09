# gdUnit4 test suite for the title screen logo.
#
# The client brief for it (requirements tracker item 1) says: a high-resolution
# production asset, never plain text, nothing clipped or unreadable. None of those
# breaks loudly. A logo swapped back to a Label just looks like an older build; an
# opaque export draws as a rectangle that is easy to mistake for a design choice;
# a texture that lost its mipmaps only shimmers on the kiosk panel, not on the
# 1152×648 window it was checked in; and a tagline that outgrew the ribbon spills
# over the stars at each end without a single warning.
extends GdUnitTestSuite

const TITLE := "res://scenes/Title.tscn"

## The share of the width of the ribbon each folded end (and its star) takes up,
## measured off the art. The tagline has to fit in what is left between them.
## Re-measure this if the ribbon art is replaced.
const RIBBON_END_FRACTION: float = 0.15
## Below this the logo is not a high-resolution asset any more: a 1080p panel
## draws it ~730px wide and 4K ~1470px; 2048 keeps 4K sampling down, never up.
const MIN_LOGO_WIDTH: int = 2048

const THAI_START: int = 0x0E00
const THAI_END: int = 0x0E7F


func _title() -> Control:
	# Not added to the tree: the nodes are what is under test, not the _ready
	# of Title.gd, which would grab focus and start a tween.
	return auto_free(load(TITLE).instantiate())


func test_the_logo_is_art_not_a_line_of_text() -> void:
	var logo := _title().get_node_or_null("Layout/Column/Lockup/Logo")
	assert_object(logo).override_failure_message(
		"Title.tscn has no Layout/Column/Lockup/Logo — the @onready in Title.gd would be null"
	).is_not_null()
	assert_bool(logo is TextureRect).override_failure_message(
		"the logo is a %s; the brief rules out a plain-text logo" % logo.get_class()
	).is_true()
	assert_object((logo as TextureRect).texture).is_not_null()


func test_the_logo_is_high_resolution_and_mipmapped() -> void:
	var logo: TextureRect = _title().get_node("Layout/Column/Lockup/Logo")
	var image := logo.texture.get_image()
	assert_int(image.get_width()).override_failure_message(
		"the logo is %dpx wide — under the %dpx a 4K panel needs"
		% [image.get_width(), MIN_LOGO_WIDTH]
	).is_greater_equal(MIN_LOGO_WIDTH)
	# The import has to make them and the node has to sample them; either alone
	# leaves a 2300px picture shrunk to ~730 with jagged, shimmering edges.
	assert_bool(image.has_mipmaps()).override_failure_message(
		"the logo was imported without mipmaps (mipmaps/generate in its .import)"
	).is_true()
	assert_int(logo.texture_filter).is_equal(CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS)


func test_the_logo_and_ribbon_are_cut_out() -> void:
	# An opaque corner means the art kept its background, and the title would
	# show a rectangle of another sky instead of a logo.
	var title := _title()
	for path in ["Layout/Column/Lockup/Logo", "Layout/Column/Lockup/Ribbon"]:
		var image := (title.get_node(path) as TextureRect).texture.get_image()
		image.decompress()
		var w := image.get_width() - 1
		var h := image.get_height() - 1
		for corner in [Vector2i(0, 0), Vector2i(w, 0), Vector2i(0, h), Vector2i(w, h)]:
			assert_float(image.get_pixelv(corner).a).override_failure_message(
				"the art of %s is opaque at %s — it has no transparent background" % [path, corner]
			).is_less(0.05)


func test_the_tagline_is_thai_and_fits_between_the_ribbon_ends() -> void:
	var ribbon: TextureRect = _title().get_node("Layout/Column/Lockup/Ribbon")
	var tagline: Label = ribbon.get_node("Tagline")

	var has_thai := false
	for i in tagline.text.length():
		var c := tagline.text.unicode_at(i)
		has_thai = has_thai or (c >= THAI_START and c <= THAI_END)
	assert_bool(has_thai).override_failure_message(
		"the tagline is not Thai: %s" % tagline.text
	).is_true()

	# The ribbon keeps its aspect inside its box, so the drawn width is whichever
	# of the sides of the box runs out first.
	var tex_size := ribbon.texture.get_size()
	var box := ribbon.custom_minimum_size
	var drawn_width := minf(box.x, box.y * tex_size.x / tex_size.y)
	var room := drawn_width * (1.0 - 2.0 * RIBBON_END_FRACTION)

	var font: Font = load(ProjectSettings.get_setting("gui/theme/custom_font"))
	var font_size := tagline.get_theme_font_size("font_size")
	var outline := tagline.get_theme_constant("outline_size")
	var text_width := font.get_string_size(
		tagline.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size
	).x + outline * 2
	assert_float(text_width).override_failure_message(
		"the tagline is %dpx wide but the ribbon has %dpx between its ends"
		% [text_width, room]
	).is_less_equal(room)
