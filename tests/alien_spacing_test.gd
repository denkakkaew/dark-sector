# gdUnit4 test suite: bigger ships keep out of each other's way (ticket 21).
#
# The fleet flies ~1.6x bigger than its models now, and nothing used to stop
# two ships passing through one another — rare at the old size, common at the
# new. Three things keep them apart: a new ship's entry point keeps its
# distance from ships already flying, the head-on approach is fanned out over
# the base instead of converging on one point, and ships that close on each
# other slide apart sideways without changing pace along their course.
extends GdUnitTestSuite

const ALIEN_SCENE := preload("res://scenes/AlienShip.tscn")


func after_test() -> void:
	Engine.time_scale = 1.0
	Config.reset_to_defaults()


func after() -> void:
	GameState.reset_campaign()


func _game(scene_index: int) -> Node3D:
	GameState.scene_index = scene_index
	var game: Node3D = auto_free(load("res://scenes/Game.tscn").instantiate())
	add_child(game)
	game.set("_to_spawn", 0)
	return game


func _ship(at: Vector3, velocity: Vector3, hull: int = 1) -> AlienShip:
	var ship: AlienShip = auto_free(ALIEN_SCENE.instantiate())
	ship.hull_override = AlienShip.HULLS[hull]
	add_child(ship)
	ship.global_position = at
	ship.velocity = velocity
	return ship


func test_the_spawn_gap_grows_with_the_fleet() -> void:
	var game := _game(1)
	var at_default: float = game.spawn_gap()
	Config.set_value("aliens", "scale", 2.0)
	assert_float(game.spawn_gap()).is_greater(at_default)


func test_a_new_ship_does_not_enter_on_top_of_one_in_the_air() -> void:
	var game := _game(1)
	var flying := _ship(Vector3(0, 3, -30), Vector3.ZERO)
	assert_bool(game._clear_of_others(flying.global_position + Vector3(0.5, 0, 0))).is_false()
	assert_bool(game._clear_of_others(flying.global_position + Vector3(game.spawn_gap() + 0.5, 0, 0))).is_true()


func test_the_head_on_approach_is_fanned_over_the_base() -> void:
	# Scene 1 is mostly head-on ships. Where each one would cross the base line
	# (z = 7) should spread out, not be one point.
	var game := _game(1)
	seed(11)
	var crossings: Array[float] = []
	for n in 30:
		game._spawn_alien()
	for node in get_tree().get_nodes_in_group("aliens"):
		var ship := node as AlienShip
		if ship.flight_mode == AlienShip.FlightMode.STRAFE or ship.velocity.z <= 0.0:
			continue
		var t := (7.0 - ship.global_position.z) / ship.velocity.z
		crossings.append(ship.global_position.x + ship.velocity.x * t)
	assert_int(crossings.size()).is_greater(10)
	assert_float(crossings.max() - crossings.min()).is_greater(4.0)


func test_two_ships_on_top_of_each_other_slide_apart_and_keep_their_pace() -> void:
	var a := _ship(Vector3(0.0, 3.0, -20.0), Vector3(0, 0, 8))
	var b := _ship(Vector3(0.3, 3.0, -20.0), Vector3(0, 0, 8))
	for step in 60:
		a._physics_process(1.0 / 60.0)
		b._physics_process(1.0 / 60.0)
	var apart := Vector2(a.global_position.x - b.global_position.x, a.global_position.y - b.global_position.y).length()
	assert_float(apart).is_greater_equal(a.core_radius() + b.core_radius())
	# Pushed sideways only: both are exactly as far down their course.
	assert_float(a.global_position.z).is_equal_approx(-12.0, 0.05)
	assert_float(b.global_position.z).is_equal_approx(-12.0, 0.05)


func test_a_real_wave_rarely_flies_one_ship_through_another() -> void:
	# Mars: the carriers are slow and big, so faster ships catch them up. Before
	# the spacing, ~18 % of crowded moments had two ships' cores intersecting.
	var game := _game(3)
	game.set("_to_spawn", CampaignData.wave(3)["count"])
	seed(3)
	Engine.time_scale = 6.0
	var crowded := 0
	var overlapping := 0
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 6000:
		await get_tree().physics_frame
		GameState.energy = GameState.MAX_ENERGY
		var ships: Array = get_tree().get_nodes_in_group("aliens").filter(func(s): return is_instance_valid(s) and not s._destroyed)
		if ships.size() < 2:
			continue
		crowded += 1
		for i in ships.size():
			var hit := false
			for j in range(i + 1, ships.size()):
				if ships[i].global_position.distance_to(ships[j].global_position) < ships[i].core_radius() + ships[j].core_radius():
					hit = true
			if hit:
				overlapping += 1
				break
	Engine.time_scale = 1.0
	assert_int(crowded).is_greater(50)
	assert_float(float(overlapping) / crowded) \
		.override_failure_message("%d of %d crowded frames had ships inside each other" % [overlapping, crowded]) \
		.is_less(0.07)
