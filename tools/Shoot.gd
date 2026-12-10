extends Node
## Dev-only screenshot rig: boots the real Game.tscn, optionally parks one ship of
## each hull in front of the camera, and writes a PNG.
##
##   godot --path . res://tools/Shoot.tscn -- <scene 1-4> <out.png> [lineup|strafe|explode|recoil|play] [top]
##
## `explode` shoots down the lineup and saves numbered frames through the burst;
## `recoil` fires the turret once, seen from beside it, through the kick.
##
## Windowed on purpose — headless has no renderer to read back from. Not part of
## the game; it lives in tools/ so both export presets leave it out.
##
## It shoots the real window, so the `Display` venue grade is in the picture;
## `SHOOT_CFG=<file>` loads a ConfigFile over the settings first and
## `SHOOT_GLARE=0.3` adds a 30 % white veil to judge it under simulated glare.
## A `still` is shot ungraded: the title grades its stills itself.

const ALIEN_SCENE := preload("res://scenes/AlienShip.tscn")
const AlienShipScript := preload("res://scripts/AlienShip.gd")


func _ready() -> void:
	# The game starts fullscreen; a screenshot wants a fixed, repeatable size.
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	var scene_index := int(args[0]) if args.size() > 0 else 1
	var out := args[1] if args.size() > 1 else "res://shot.png"
	var lineup := args.size() > 2 and (args[2] == "lineup" or args[2] == "strafe" or args[2] == "explode" or args[2] == "touch")
	var strafe := args.size() > 2 and args[2] == "strafe"

	if OS.has_environment("SHOOT_CFG"):
		Config.load_from(OS.get_environment("SHOOT_CFG"))
	if args.size() > 2 and args[2] == "still":
		Display.layer().hide()
	elif OS.has_environment("SHOOT_GLARE"):
		add_child(Display.make_glare(float(OS.get_environment("SHOOT_GLARE"))))

	GameState.scene_index = scene_index
	var game: Node3D = load("res://scenes/Game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	if args.size() > 2 and args[2] == "still":
		# An attract still: the scene as the player sees it, minus the HUD and the
		# reticle, with no ships on the field. assets/backdrop/destination_N.png.
		game.get_node("UI").visible = false
		game.set("_to_spawn", 0)
	if args.size() > 3 and args[3] == "rig":
		# Close to the drilling rig, clock sped up, to watch what works there.
		var rig_cam: Camera3D = game.get_node("Camera3D")
		rig_cam.global_position = Vector3(42.0, 4.5, -38.0)
		rig_cam.look_at(Vector3(42.0, 2.5, -62.0), Vector3.UP)
		rig_cam.fov = 40.0
		Engine.time_scale = 4.0
		game.set("_to_spawn", 0)

	if lineup:
		# No wave: the field is ours.
		game.set("_to_spawn", 0)
		var hulls := AlienShipScript.HULLS
		for i in hulls.size():
			var alien: Area3D = ALIEN_SCENE.instantiate()
			alien.speed = 0.0
			# Chosen before it is in the tree, so it is dressed (size, glow) the
			# way the spawner's ships are.
			alien.hull_override = hulls[i]
			game.add_child(alien)
			alien.global_position = Vector3((i - 1) * 4.4 - 2.2, 2.6, 3.0)
			if strafe:
				# Flown, not parked: heading comes from the step it travels, so this
				# is the only way to see which end of a hull leads.
				alien.flight_mode = AlienShipScript.FlightMode.STRAFE
				alien.velocity = Vector3(3.0, 0.0, 0.0)
				alien.global_position = Vector3((i - 1) * 3.6 - 1.5, 2.6 + i * 0.0, 3.0 - i * 0.5)
	if lineup and not strafe:
		# And the ore carrier, at the size the spawner gives it.
		var carrier: Area3D = load("res://scenes/OreCarrier.tscn").instantiate()
		carrier.speed = 0.0
		game.add_child(carrier)
		carrier.scale = Vector3.ONE * CampaignData.ORE_CARRIER["size"]
		carrier.global_position = Vector3(4.4, 2.6, 1.0)
	if args.size() > 2 and args[2] == "size":
		# The fleet as the player sees it, parked at fixed spots so two runs
		# compare: one of each hull and a carrier at spawn distance (back row) and
		# again at mid-field (front row), from the real gameplay camera.
		game.set("_to_spawn", 0)
		var kinds: Array = AlienShipScript.HULLS.duplicate()
		kinds.append(null)
		for row in [[-30.0, 7.0, 5.0], [-10.0, 3.0, 3.6]]:
			for i in kinds.size():
				var ship: Area3D = (ALIEN_SCENE if kinds[i] != null else load("res://scenes/OreCarrier.tscn")).instantiate()
				ship.speed = 0.0
				if kinds[i] != null:
					ship.hull_override = kinds[i]
				else:
					ship.scale = Vector3.ONE * CampaignData.ORE_CARRIER["size"]
				game.add_child(ship)
				ship.global_position = Vector3((i - 1.5) * row[2] * 2.0, row[1], row[0])
	if args.size() > 2 and args[2] == "touch":
		# Tickets 35-39: the lineup with a finger down on the middle ship (the
		# crosshair round it), then with every hit box drawn (debug), then with
		# the finger lifted (no crosshair). Saves _down, _hitbox and _up.
		var camera: Camera3D = game.get_node("Camera3D")
		var target: Node3D = get_tree().get_nodes_in_group("aliens")[1]
		var at := camera.unproject_position(target.global_position)
		var down := InputEventScreenTouch.new()
		down.index = 0
		down.position = at
		down.pressed = true
		game._unhandled_input(down)
		for i in 4:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out.replace(".png", "_down.png")))
		AlienShipScript.debug_hitboxes = true
		get_tree().call_group("aliens", "_refresh_hitbox_view")
		for i in 3:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out.replace(".png", "_hitbox.png")))
		var up := InputEventScreenTouch.new()
		up.index = 0
		up.position = at
		up.pressed = false
		game._unhandled_input(up)
		AlienShipScript.debug_hitboxes = false
		get_tree().call_group("aliens", "_refresh_hitbox_view")
		for i in 3:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out.replace(".png", "_up.png")))
		get_tree().quit()
		return
	if args.size() > 2 and args[2] == "hud":
		# The battle HUD in the reference's moment: a wave in flight, combo x12,
		# 18/25 left, a SHIELD running, BOOST spent, NUKE half-held; then the
		# pause menu, and with EXIT armed. Saves _play, _pause and _exit.
		var hud: Control = game.get_node("UI/HUD")
		for i in 150:
			await get_tree().process_frame
		game.use_item("shield")
		game.use_item("boost")
		GameState.tick(1.5)
		for n in 12:
			GameState.register_kill()
		hud.show_enemies(18, 25)
		var nuke: ItemButton = hud.item_button("nuke")
		nuke.press()
		nuke._process(Config.get_float("items", "nuke_hold_seconds") * 0.55)
		nuke.set_process(false)
		for i in 3:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out.replace(".png", "_play.png")))
		hud.press_pause()
		for i in 3:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out.replace(".png", "_pause.png")))
		hud.exit_target = func() -> void: pass
		hud.press_exit()
		for i in 3:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out.replace(".png", "_exit.png")))
		get_tree().quit()
		return
	if args.size() > 2 and args[2] == "explode":
		# The lineup, then every ship shot down at once: numbered frames through
		# the burst (2, 5, 9, 14, 21, 30 frames after), to judge the explosion.
		for i in 20:
			await get_tree().process_frame
		for node in get_tree().get_nodes_in_group("aliens"):
			node._explode()
		var at := 0
		for n in [2, 5, 9, 14, 21, 30]:
			while at < n:
				await get_tree().process_frame
				at += 1
			get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out.replace(".png", "_%d.png" % n)))
		get_tree().quit()
		return
	if args.size() > 2 and args[2] == "recoil":
		# Beside the turret, one shot: numbered frames through the kick and back.
		game.set("_to_spawn", 0)
		var recoil_cam: Camera3D = game.get_node("Camera3D")
		# Game re-aims the turret at the reticle and settles the camera every
		# frame; this shot sets both itself. (The turret keeps processing.)
		game.set_process(false)
		recoil_cam.global_position = Vector3(1.2, 2.3, 3.6)
		recoil_cam.look_at(Vector3(-0.9, 1.4, 7.4), Vector3.UP)
		game.get_node("UI").visible = false
		for i in 20:
			await get_tree().process_frame
		var turret: Node3D = game.get_node("Turret")
		turret.aim_at(Vector3(-14.0, 3.0, 2.0))
		await get_tree().process_frame
		turret.try_fire()
		var at := 0
		for n in [0, 1, 2, 3, 5, 9, 14]:
			while at < n:
				await get_tree().process_frame
				at += 1
			get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out.replace(".png", "_%d.png" % n)))
		get_tree().quit()
		return
	if args.size() > 3 and args[3] == "top":
		# Straight down, so a hull's long axis is plain to see against its heading.
		var camera: Camera3D = game.get_node("Camera3D")
		camera.global_position = Vector3(0.0, 16.0, 7.5)
		camera.global_rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	if args.size() > 2 and args[2] == "fast":
		# The real battle at 30x, two frames apart, to see anything that drifts.
		Engine.time_scale = 30.0
		for i in 70:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out.replace(".png", "_a.png")))
		for i in 30:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out.replace(".png", "_b.png")))
		Engine.time_scale = 1.0
		get_tree().quit()
		return
	if args.size() > 2 and args[2] == "crew":
		# The Moon base's drones, close, a numbered frame every 0.4 s — to watch them
		# walk, hop and work.
		game.set("_to_spawn", 0)
		var crew_cam: Camera3D = game.get_node("Camera3D")
		crew_cam.global_position = Vector3(-4.0, 5.0, -32.0)
		crew_cam.look_at(Vector3(-6.0, 0.5, -56.0), Vector3.UP)
		crew_cam.fov = 50.0
		for n in 6:
			for i in 24:
				await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out.replace(".png", "_%d.png" % n)))
		get_tree().quit()
		return
	if args.size() > 2 and args[2] == "climb":
		# Mars: side on to the big left-corner ledge, one ship flown straight at it,
		# a numbered frame every fifth of a second — to watch it climb over the rock.
		game.set("_to_spawn", 0)
		var climb_cam: Camera3D = game.get_node("Camera3D")
		climb_cam.global_position = Vector3(4.0, 3.0, -2.0)
		climb_cam.look_at(Vector3(-15.5, 2.0, -2.0), Vector3.UP)
		climb_cam.fov = 55.0
		var ship: Area3D = ALIEN_SCENE.instantiate()
		ship.flight_floor = game.get_node("SceneLook").flight_floor
		game.add_child(ship)
		ship.global_position = Vector3(-15.5, 1.0, -14.0)
		ship.velocity = Vector3(0.0, 0.0, 8.0)
		for n in 10:
			for i in 12:
				await get_tree().physics_frame
			get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out.replace(".png", "_%d.png" % n)))
		get_tree().quit()
		return
	if args.size() > 2 and args[2] == "play":
		# The real wave, untouched: a numbered frame every half second.
		for n in 6:
			for i in 30:
				await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(out.replace(".png", "_%d.png" % n)))
		get_tree().quit()
		return
	if args.size() > 3 and args[3] == "module":
		# The ISS module part-way across, rather than waiting for it to drift in.
		var module := game.get_node_or_null("SceneLook/Set/ISSSet/Module")
		if module != null:
			module.position.x = -18.0
			module.velocity = Vector3.ZERO
	if args.size() > 3 and args[3] == "bridge":
		# Earth's bridge from a few hundred metres, to judge its lights and detail.
		var bridge_cam: Camera3D = game.get_node("Camera3D")
		bridge_cam.global_position = Vector3(10.0, -55.0, -110.0)
		bridge_cam.look_at(Vector3(80.0, -100.0, -232.0), Vector3.UP)
		bridge_cam.fov = 45.0
	if args.size() > 3 and args[3] == "side":
		# Level with the ships and close, so a hull flown across the view is seen
		# in profile, large enough to tell nose from tail.
		var side_cam: Camera3D = game.get_node("Camera3D")
		side_cam.global_position = Vector3(0.0, 2.8, 40.0)
		side_cam.look_at(Vector3(0.0, 2.6, 2.5), Vector3.UP)
		side_cam.fov = 12.0
	if args.size() > 3 and args[3] == "close":
		# Beside and just above the turret, to judge how it meets the deck.
		var cam: Camera3D = game.get_node("Camera3D")
		cam.global_position = Vector3(2.6, 2.0, 10.4)
		cam.look_at(Vector3(0.0, 0.7, 7.5), Vector3.UP)
	for i in 20:
		await get_tree().process_frame
	for node in get_tree().get_nodes_in_group("aliens"):
		print("alien +Z in world: ", node.global_basis.z.snapped(Vector3.ONE * 0.01), " pos ", node.global_position.snapped(Vector3.ONE * 0.1), " vel ", node.velocity)
	var image := get_viewport().get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path(out))
	print("saved ", out, " ", image.get_size())
	get_tree().quit()
