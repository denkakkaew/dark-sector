# gdUnit4 test suite for the turret's recoil and muzzle flash (ticket 24).
#
# The kick is a look, and must never be more than that: the shot leaves from
# the muzzle in the direction the turret aims, whether or not the barrel is
# mid-kick. So the barrel (AimPivot/Gun) moves and Muzzle — a sibling of Gun,
# where the laser is spawned — does not.
extends GdUnitTestSuite

const TURRET := preload("res://scenes/Turret.tscn")


func _turret() -> Node3D:
	var stage: Node3D = auto_free(Node3D.new())
	add_child(stage)
	var turret: Node3D = TURRET.instantiate()
	stage.add_child(turret)
	turret.aim_at(Vector3(-3.0, 4.0, -20.0))
	return turret


func _lasers() -> Array:
	return get_tree().get_nodes_in_group("lasers")


func test_a_shot_kicks_the_barrel_back_and_it_comes_home() -> void:
	var turret := _turret()
	var gun: Node3D = turret.get_node("AimPivot/Gun")
	turret.try_fire()
	await get_tree().create_timer(0.03).timeout
	assert_float(gun.position.z).is_greater(turret.gun_rest().z + 0.02)
	await get_tree().create_timer(0.3).timeout
	assert_vector(gun.position).is_equal_approx(turret.gun_rest(), Vector3.ONE * 0.001)


func test_the_kick_never_moves_the_aim_or_the_shot() -> void:
	var turret := _turret()
	var muzzle: Node3D = turret.get_node("AimPivot/Muzzle")
	var pivot: Node3D = turret.get_node("AimPivot")
	var muzzle_before := muzzle.global_transform
	var pivot_before := pivot.global_transform
	turret.try_fire()
	var laser: Node3D = _lasers()[-1]
	assert_bool(laser.global_transform.is_equal_approx(muzzle_before)).is_true()
	await get_tree().create_timer(0.03).timeout
	# Mid-kick: the barrel is back, the aim and the muzzle are exactly where they were.
	assert_bool(muzzle.global_transform.is_equal_approx(muzzle_before)).is_true()
	assert_bool(pivot.global_transform.is_equal_approx(pivot_before)).is_true()
	for node in _lasers():
		node.queue_free()


func test_the_muzzle_flashes_for_a_moment() -> void:
	var turret := _turret()
	assert_bool(turret.is_flashing()).is_false()
	turret.try_fire()
	assert_bool(turret.is_flashing()).is_true()
	await get_tree().create_timer(0.15).timeout
	assert_bool(turret.is_flashing()).is_false()
	for node in _lasers():
		node.queue_free()


func test_the_kick_fits_inside_one_cooldown() -> void:
	var turret := _turret()
	assert_float(turret.KICK_OUT + turret.KICK_BACK).is_less(turret.fire_cooldown)
