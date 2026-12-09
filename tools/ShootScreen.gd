extends Node
## Dev-only screenshot rig for the 2D screens: boots any UI scene and writes a PNG.
##
##   godot --path . res://tools/ShootScreen.tscn -- <res://scenes/X.tscn> <out.png> [WxH] [frames]
##
## The battle has its own rig (tools/Shoot.tscn); this one is for the screens
## CLAUDE.md asks to be screenshotted after their text changes, because Thai's
## tall line box can push a row of controls off a fixed 648px screen.
##
## The scene is rendered into a SubViewport of the requested size that stretches
## the game's 1152×648 canvas onto it, exactly as `canvas_items` stretch does on
## the kiosk. So 1920x1080 shows what a 1080p panel shows, with textures sampled
## at that density, regardless of how big the monitor running the tool is.
## Windowed on purpose — headless has no renderer to read back from.

const CANVAS := Vector2i(1152, 648)


func _ready() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var args := OS.get_cmdline_user_args()
	var scene_path := args[0] if args.size() > 0 else "res://scenes/Title.tscn"
	var out := args[1] if args.size() > 1 else "res://screen.png"
	var size := CANVAS
	if args.size() > 2:
		var parts := args[2].split("x")
		size = Vector2i(int(parts[0]), int(parts[1]))
	# Long enough for fades and tweens on arrival to settle.
	var frames := int(args[3]) if args.size() > 3 else 45

	var viewport := SubViewport.new()
	viewport.size = size
	viewport.size_2d_override = CANVAS
	viewport.size_2d_override_stretch = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	viewport.add_child(load(scene_path).instantiate())

	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path(out))
	print("saved ", out, " ", image.get_size())
	get_tree().quit()
