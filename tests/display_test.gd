# gdUnit4 test suite for the venue readability treatment (tracker ticket 13).
#
# Three things carry it: the `Display` autoload's grade over the whole picture,
# the strip behind the battle's top bar, and the rim round every alien ship.
# All three read Config's `display` section and follow it live, because staff
# tune it on the calibration screen while looking at the result. What would go
# wrong is quiet: a grade layer under some other layer (half the screen
# ungraded), one that eats touches (a dead kiosk), a setting that does nothing.
extends GdUnitTestSuite

const ALIEN_SHIP_SCENE := preload("res://scenes/AlienShip.tscn")
const ORE_CARRIER_SCENE := preload("res://scenes/OreCarrier.tscn")


func after_test() -> void:
	Config.reset_to_defaults()


func after() -> void:
	GameState.reset_campaign()


func _neutral() -> void:
	for key in Display.GRADE_KEYS:
		Config.set_value("display", key, 1.0)


# ---- The grade ---------------------------------------------------------------

func test_the_grade_covers_everything_and_takes_no_touch() -> void:
	var layer: CanvasLayer = Display.layer()
	# Above IdleWatch's "are you still there?" layer, so that is graded too.
	assert_int(layer.layer).is_greater(IdleWatch._layer.layer)
	var rect: ColorRect = layer.get_node("Grade")
	assert_float(rect.anchor_right).is_equal(1.0)
	assert_float(rect.anchor_bottom).is_equal(1.0)
	assert_int(rect.mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)
	assert_object((rect.material as ShaderMaterial).shader).is_same(Display.SHADER)


func test_the_shader_takes_each_setting_by_name() -> void:
	var names: Array = Display.SHADER.get_shader_uniform_list().map(func(u: Dictionary) -> String: return u["name"])
	for key in Display.GRADE_KEYS:
		assert_array(names).contains([key])


func test_neutral_settings_turn_the_pass_off() -> void:
	_neutral()
	assert_bool(Display.is_neutral()).is_true()
	assert_bool(Display.layer().visible).is_false()


func test_the_grade_follows_a_setting_live() -> void:
	_neutral()
	Config.set_value("display", "brightness", 1.25)
	assert_bool(Display.layer().visible).is_true()
	var material: ShaderMaterial = Display.layer().get_node("Grade").material
	assert_float(material.get_shader_parameter("brightness")).is_equal_approx(1.25, 0.0001)


func test_the_shipped_preset_is_on() -> void:
	assert_bool(Display.is_neutral()).is_false()
	assert_bool(Display.layer().visible).is_true()


func test_the_shipped_preset_keeps_the_ramp_ends_apart() -> void:
	# What the calibration screen asks staff to check: 0 and 1, and 9 and 10,
	# of its grey ramp stay distinguishable. A preset that clipped either end
	# would bury dark scenery or merge highlights before anyone tuned it.
	var steps: Array[float] = []
	for step in 11:
		steps.append(Display.grade_level(step / 10.0))
	assert_float(steps[1] - steps[0]).is_greater(0.05)
	assert_float(steps[10] - steps[9]).is_greater(0.03)
	for step in range(1, 11):
		assert_float(steps[step]).is_greater(steps[step - 1])


func test_the_grade_mirror_is_neutral_at_neutral() -> void:
	_neutral()
	for step in 11:
		assert_float(Display.grade_level(step / 10.0)).is_equal_approx(step / 10.0, 0.0001)


func test_the_tools_build_the_same_filter() -> void:
	var layer: CanvasLayer = auto_free(Display.make_filter())
	assert_int(layer.layer).is_equal(Display.LAYER)
	var material: ShaderMaterial = layer.get_node("Grade").material
	assert_object(material.shader).is_same(Display.SHADER)
	assert_float(material.get_shader_parameter("contrast")) \
		.is_equal_approx(Config.get_float("display", "contrast"), 0.0001)


func test_the_idle_reset_leaves_the_venue_tuning_alone() -> void:
	var source := FileAccess.get_file_as_string("res://autoload/IdleWatch.gd")
	var reset := source.substr(source.find("func _reset()"))
	reset = reset.substr(0, reset.find("\nfunc ", 1))
	assert_str(reset).not_contains("Config.")


# ---- The HUD strip -----------------------------------------------------------

func _hud() -> Control:
	var hud: Control = auto_free(load("res://scenes/HUD.tscn").instantiate())
	add_child(hud)
	return hud


func test_the_strip_behind_the_top_bar_follows_the_setting() -> void:
	var hud := _hud()
	var backing: TextureRect = hud.get_node("Backing")
	assert_float(backing.modulate.a).is_equal_approx(Config.get_float("display", "hud_backing"), 0.0001)
	# Behind the bar, not over it.
	assert_int(backing.get_index()).is_less(hud.get_node("TopBar").get_index())
	assert_int(backing.mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)
	Config.set_value("display", "hud_backing", 0.3)
	assert_float(backing.modulate.a).is_equal_approx(0.3, 0.0001)
	Config.set_value("display", "hud_backing", 0.0)
	assert_bool(backing.visible).is_false()


func test_the_top_bar_words_are_outlined() -> void:
	var hud := _hud()
	for path in ["TopBar/ScenePanel/Row/Words/SceneLabel", "TopBar/TimerPanel/Row/TimerLabel", "TopBar/ScorePanel/Row/Words/ScoreLabel",
			"TopBar/EnergyMeter/Row/Words/Label", "TopBar/EnergyMeter/Row/Percent"]:
		assert_int((hud.get_node(path) as Label).get_theme_constant("outline_size")) \
			.override_failure_message("%s has no outline" % path) \
			.is_greater(0)


# ---- The alien rim -----------------------------------------------------------

func _ship(scene: PackedScene) -> Node3D:
	var ship: Node3D = auto_free(scene.instantiate())
	add_child(ship)
	return ship


func _meshes(ship: Node3D) -> Array:
	return ship.get_node("Model").find_children("*", "MeshInstance3D", true, false)


func test_every_hull_wears_the_rim() -> void:
	for scene in [ALIEN_SHIP_SCENE, ORE_CARRIER_SCENE]:
		# Several, so every hull in the pool turns up.
		for n in 8:
			var ship := _ship(scene)
			assert_array(_meshes(ship)).is_not_empty()
			for mesh in _meshes(ship):
				assert_object((mesh as MeshInstance3D).material_overlay).is_same(AlienShip.rim_material())
	assert_float(AlienShip.rim_material().get_shader_parameter("strength")) \
		.is_equal_approx(Config.get_float("display", "alien_rim"), 0.0001)


func test_a_rim_of_zero_comes_off_and_comes_back_live() -> void:
	var ship := _ship(ALIEN_SHIP_SCENE)
	Config.set_value("display", "alien_rim", 0.0)
	for mesh in _meshes(ship):
		assert_object((mesh as MeshInstance3D).material_overlay).is_null()
	Config.set_value("display", "alien_rim", 0.6)
	for mesh in _meshes(ship):
		assert_object((mesh as MeshInstance3D).material_overlay).is_same(AlienShip.rim_material())
	assert_float(AlienShip.rim_material().get_shader_parameter("strength")).is_equal_approx(0.6, 0.0001)


func test_the_rim_stands_off_each_scenes_sky() -> void:
	var game: Node = auto_free(load("res://scenes/Game.tscn").instantiate())
	add_child(game)
	for index in range(1, CampaignData.count() + 1):
		game.get_node("SceneLook").apply(index)
		var expected: Color = CampaignData.look(index).get("rim", AlienShip.RIM_LIGHT)
		assert_object(AlienShip.rim_material().get_shader_parameter("rim_color")).is_equal(expected)
	# Mars is the bright sky, so its rim is the dark one.
	var mars: Color = CampaignData.look(3)["rim"]
	assert_float(mars.get_luminance()).is_less(0.2)
	assert_float(AlienShip.RIM_LIGHT.get_luminance()).is_greater(0.8)


# ---- The alien glow (ticket 22) ------------------------------------------------

func test_by_default_every_hull_wears_its_own_material() -> void:
	# Glow 0 (the default): the ships look exactly as exported.
	assert_float(Config.get_float("display", "alien_glow")).is_equal(0.0)
	var ship := _ship(ALIEN_SHIP_SCENE)
	for mesh in _meshes(ship):
		for surface in (mesh as MeshInstance3D).get_surface_override_material_count():
			assert_object((mesh as MeshInstance3D).get_surface_override_material(surface)).is_null()


func test_with_glow_every_hull_glows_in_its_own_colours() -> void:
	Config.set_value("display", "alien_glow", 0.3)
	for scene in [ALIEN_SHIP_SCENE, ORE_CARRIER_SCENE]:
		for n in 8:
			var ship := _ship(scene)
			for mesh in _meshes(ship):
				for surface in (mesh as MeshInstance3D).get_surface_override_material_count():
					var material := (mesh as MeshInstance3D).get_surface_override_material(surface) as StandardMaterial3D
					assert_object(material).is_not_null()
					assert_bool(material.emission_enabled).is_true()
					# Its own picture as the glow, and the full base colour back.
					assert_object(material.emission_texture).is_same(material.albedo_texture)
					assert_float(material.albedo_color.r).is_equal(1.0)
					assert_float(material.emission_energy_multiplier).is_equal_approx(0.3, 0.0001)


func test_ships_wearing_one_hull_share_its_glow_material() -> void:
	Config.set_value("display", "alien_glow", 0.3)
	var a := _ship(ORE_CARRIER_SCENE)
	var b := _ship(ORE_CARRIER_SCENE)
	var mesh_a: MeshInstance3D = _meshes(a)[0]
	var mesh_b: MeshInstance3D = _meshes(b)[0]
	assert_object(mesh_a.get_surface_override_material(0)).is_same(mesh_b.get_surface_override_material(0))


func test_the_glow_turns_on_and_off_live() -> void:
	var ship := _ship(ALIEN_SHIP_SCENE)
	var mesh := _meshes(ship)[0] as MeshInstance3D
	Config.set_value("display", "alien_glow", 0.8)
	var material := mesh.get_surface_override_material(0) as StandardMaterial3D
	assert_object(material).is_not_null()
	assert_float(material.emission_energy_multiplier).is_equal_approx(0.8, 0.0001)
	Config.set_value("display", "alien_glow", 0.0)
	assert_object(mesh.get_surface_override_material(0)).is_null()
