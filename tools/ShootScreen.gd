extends Node
## Dev-only screenshot rig for the 2D screens: boots any UI scene and writes a PNG.
##
##   godot --path . res://tools/ShootScreen.tscn -- <res://scenes/X.tscn> <out.png> [WxH] [frames] [Node:method]
##
## `Node:method[:arg]` (an int, or else text) is called on the screen once it is up — `SettingsPanel:open`
## photographs the title with its settings pop-up showing, `.:show_destination:3`
## the space-facts screen on its third tab. `.` is the root. A trailing `*N` calls
## it N times — `Attract:_advance*2` with ~160 frames is the title on its third
## destination, once the cross-fade has settled. `|` chains several calls.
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
##
## The venue grade (the `Display` autoload) can't reach into the SubViewport, so
## the same layer is added inside it: the PNG is graded as the kiosk would be.
## `SHOOT_CFG=<file>` loads a ConfigFile over the settings first (a display
## preset to compare, say), and `SHOOT_GLARE=0.3` lays a 30 % white veil over
## the result to judge it under simulated glare.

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
	# Screens that read the run before they draw (the briefing): SHOOT_SCENE=3
	# photographs Mars' briefing, SHOOT_NAME the callsign of a signed-in player.
	if OS.has_environment("SHOOT_SCENE"):
		GameState.scene_index = int(OS.get_environment("SHOOT_SCENE"))
	if OS.has_environment("SHOOT_NAME"):
		GameState.player_name = OS.get_environment("SHOOT_NAME")
	if OS.has_environment("SHOOT_CFG"):
		Config.load_from(OS.get_environment("SHOOT_CFG"))
	var grade := Display.make_filter()
	viewport.add_child(grade)
	# Live, like the real one, so a shot after a calibration slider call regrades.
	Config.changed.connect(func(_section: String, _key: String) -> void: Display.refresh(grade))
	if OS.has_environment("SHOOT_GLARE"):
		viewport.add_child(Display.make_glare(float(OS.get_environment("SHOOT_GLARE"))))
	# Which of the scene's facts (0-4), and the answers' order as the quiz
	# would deal it: SHOOT_ORDER=2,0,1 puts the third authored answer first.
	# Without them it is fact 0, answers as authored.
	if OS.has_environment("SHOOT_VARIANT"):
		GameState.quiz_variant = int(OS.get_environment("SHOOT_VARIANT"))
	if OS.has_environment("SHOOT_ORDER"):
		GameState.quiz_answer_order = PackedInt32Array(
				Array(OS.get_environment("SHOOT_ORDER").split(",")).map(func(s): return int(s)))
	var screen: Node = load(scene_path).instantiate()
	viewport.add_child(screen)
	if args.size() > 4:
		await get_tree().process_frame
		# A trailing "*N" repeats the call: `Attract:_advance*2` is the title
		# showing its third destination. "|" chains calls, in order:
		# `.:set_mode:1|.:press_shift` is the English keyboard with shift on.
		for one in args[4].split("|"):
			var spec := one.split("*")
			var repeat := int(spec[1]) if spec.size() > 1 else 1
			var call := spec[0].split(":")
			for n in repeat:
				if call.size() > 2:
					# A number goes as an int, anything else as text:
					# `.:type_key:ก` types a letter on the sign-in keyboard.
					var arg: Variant = int(call[2]) if call[2].is_valid_int() else call[2]
					screen.get_node(call[0]).call(call[1], arg)
				else:
					screen.get_node(call[0]).call(call[1])

	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path(out))
	print("saved ", out, " ", image.get_size())
	get_tree().quit()
