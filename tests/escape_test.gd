# gdUnit4 test suite: an alien that gets through costs its penalty exactly
# once (ticket 32).
#
# The hole this closes: an escaping ship used to keep `_destroyed` false until
# its deferred free, so a laser touching it in the same moment could still shoot
# it down — a kill and a leak for one ship, its slot in the wave resolved twice,
# and the scene ending with ships still to come.
extends GdUnitTestSuite

const ALIEN_SCENE := preload("res://scenes/AlienShip.tscn")


func after_test() -> void:
	# Resolving a wave's last ship ends the scene, whose card pauses the tree.
	get_tree().paused = false


func after() -> void:
	GameState.reset_campaign()


func _game() -> Node3D:
	GameState.scene_index = 1
	GameState.set_energy(1.0)
	var game: Node3D = auto_free(load("res://scenes/Game.tscn").instantiate())
	add_child(game)
	game.set("_to_spawn", 0)
	return game


func test_an_escaping_ship_can_no_longer_be_shot_down() -> void:
	var ship: AlienShip = auto_free(ALIEN_SCENE.instantiate())
	add_child(ship)
	ship.global_position = Vector3(0, 2, AlienShip.EARTH_Z - 0.01)
	ship.velocity = Vector3(0, 0, 5)
	var kills := [0]
	ship.destroyed.connect(func(_p, _s) -> void: kills[0] += 1)
	ship._physics_process(0.1)
	assert_bool(ship.escaped).is_true()
	ship.take_hit()
	assert_int(kills[0]).is_equal(0)


func test_each_escape_costs_twenty_energy_once() -> void:
	var game := _game()
	game._spawn_alien()
	var ship: AlienShip = get_tree().get_nodes_in_group("aliens")[-1]
	var before := GameState.energy
	ship.got_through.emit()
	ship.got_through.emit()
	assert_float(GameState.energy).is_equal(before - GameState.LEAK_DAMAGE)


func test_a_ship_can_be_resolved_only_once_whichever_way() -> void:
	var game := _game()
	game.set("_to_spawn", 1)
	game._spawn_alien()
	game.set("_to_spawn", 0)
	var ship: AlienShip = get_tree().get_nodes_in_group("aliens")[-1]
	ship.got_through.emit()
	ship.destroyed.emit(ship.global_position, 100)
	assert_int(game.get("_alive")).is_equal(0)
	assert_int(GameState.score).is_equal(0)


func test_a_strafer_crosses_the_line_inside_the_base_area() -> void:
	var game := _game()
	seed(5)
	for n in 20:
		var alien: AlienShip = ALIEN_SCENE.instantiate()
		var path: Array = game._flight_path(AlienShip.FlightMode.STRAFE, alien)
		alien.free()
		var spawn: Vector3 = path[0]
		var target: Vector3 = path[1]
		var t := (AlienShip.EARTH_Z - spawn.z) / (target.z - spawn.z)
		var cross_x := spawn.x + (target.x - spawn.x) * t
		assert_float(absf(cross_x)).is_less(9.0)
