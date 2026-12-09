extends SceneTree
## Turns the title-logo art into the two files the title screen ships with.
##
##   godot --headless --path . -s tools/prepare_logo.gd [-- <lockup.png> <ribbon.png>]
##
## The art is generated outside the project (the prompts are in tools/logo_prompts.md)
## and kept, like every other design source, under the gitignored
## `planning/logo/`. This trims each picture to its own silhouette, so the
## TextureRect's box is the logo and not a margin of empty canvas, and caps its
## size. Replacing the logo is: drop new PNGs over the sources, run this, let
## Godot reimport. Neither output needs a code or scene change.
##
## Not part of the game; it lives in tools/ with the other dev rigs.

const LOCKUP_SRC := "res://planning/logo/logo_lockup_2k.png"
const RIBBON_SRC := "res://planning/logo/logo_ribbon_2k.png"
const LOCKUP_OUT := "res://assets/ui/logo/dark_sector_logo.png"
const RIBBON_OUT := "res://assets/ui/logo/logo_ribbon.png"

## The logo is drawn ~440 of the 1152 canvas pixels wide (290 tall): ~730 real
## pixels on a 1080p panel and ~1470 on 4K. 2560 covers 4K with room to spare; past that is
## only download size, since the import's mipmaps do the shrinking either way.
const LOCKUP_MAX_WIDTH := 2560
## The ribbon is ~58 canvas pixels tall — ~190 on 4K.
const RIBBON_MAX_HEIGHT := 240


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var lockup_src := args[0] if args.size() > 0 else LOCKUP_SRC
	var ribbon_src := args[1] if args.size() > 1 else RIBBON_SRC
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LOCKUP_OUT.get_base_dir()))

	var ok := _prepare(lockup_src, LOCKUP_OUT, Vector2i(LOCKUP_MAX_WIDTH, 0))
	ok = _prepare(ribbon_src, RIBBON_OUT, Vector2i(0, RIBBON_MAX_HEIGHT)) and ok
	quit(0 if ok else 1)


## Trims `src` to its opaque pixels, shrinks it to fit `cap` (0 = that axis is
## free) keeping its aspect, and writes it to `out`.
func _prepare(src: String, out: String, cap: Vector2i) -> bool:
	# planning/ is .gdignore'd, so these were never imported: read the raw file.
	var image := Image.load_from_file(ProjectSettings.globalize_path(src))
	if image == null or image.is_empty():
		push_error("cannot read %s" % src)
		return false
	image.convert(Image.FORMAT_RGBA8)
	var original := image.get_size()

	if not _corners_transparent(image):
		# Not fatal — a stand-in can be opaque — but the shipped art must not be,
		# and tests/title_logo_test.gd will say so too.
		push_warning("%s has opaque corners: it will draw as a rectangle, not a logo" % src)

	var used := image.get_used_rect()
	if used.size.x > 0 and used.size != image.get_size():
		image = image.get_region(used)

	var size := image.get_size()
	var factor := 1.0
	if cap.x > 0 and size.x > cap.x:
		factor = float(cap.x) / size.x
	if cap.y > 0 and size.y > cap.y:
		factor = minf(factor, float(cap.y) / size.y)
	if factor < 1.0:
		image.resize(roundi(size.x * factor), roundi(size.y * factor), Image.INTERPOLATE_LANCZOS)

	var err := image.save_png(ProjectSettings.globalize_path(out))
	if err != OK:
		push_error("cannot write %s (%s)" % [out, error_string(err)])
		return false
	print("%s %s -> %s %s" % [src, original, out, image.get_size()])
	return true


func _corners_transparent(image: Image) -> bool:
	var w := image.get_width() - 1
	var h := image.get_height() - 1
	for p in [Vector2i(0, 0), Vector2i(w, 0), Vector2i(0, h), Vector2i(w, h)]:
		if image.get_pixelv(p).a > 0.05:
			return false
	return true
