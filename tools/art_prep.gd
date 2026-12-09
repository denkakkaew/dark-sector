extends RefCounted
## Trim-and-cap for generated UI art: the logo (tools/prepare_logo.gd) and the
## sign-in astronaut (tools/prepare_astronaut.gd). Generated pictures arrive on a
## big empty canvas at whatever size the generator chose; this cuts each down to
## its own silhouette, so a TextureRect's box is the picture and not a margin of
## nothing, and caps it so the repository is not carrying pixels no panel shows.
##
## Not part of the game; it lives in tools/ with the other dev rigs.

## Trims `src` to its opaque pixels, shrinks it to fit `cap` (0 = that axis is
## free) keeping its aspect, and writes it to `out`.
static func prepare(src: String, out: String, cap: Vector2i) -> bool:
	# planning/ is .gdignore'd, so these were never imported: read the raw file.
	var image := Image.load_from_file(ProjectSettings.globalize_path(src))
	if image == null or image.is_empty():
		push_error("cannot read %s" % src)
		return false
	image.convert(Image.FORMAT_RGBA8)
	var original := image.get_size()

	if not corners_transparent(image):
		# Not fatal — a stand-in can be opaque — but the shipped art must not be,
		# and the art's own test (title_logo_test, sign_in_keyboard_test) says so too.
		push_warning("%s has opaque corners: it will draw as a rectangle, not a cut-out" % src)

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

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.get_base_dir()))
	var err := image.save_png(ProjectSettings.globalize_path(out))
	if err != OK:
		push_error("cannot write %s (%s)" % [out, error_string(err)])
		return false
	print("%s %s -> %s %s" % [src, original, out, image.get_size()])
	return true


static func corners_transparent(image: Image) -> bool:
	var w := image.get_width() - 1
	var h := image.get_height() - 1
	for p in [Vector2i(0, 0), Vector2i(w, 0), Vector2i(0, h), Vector2i(w, h)]:
		if image.get_pixelv(p).a > 0.05:
			return false
	return true
