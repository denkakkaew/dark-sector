# gdUnit4 test suite for the alien hull pool.
#
# Three hulls share one AlienShip scene and one script, and the arrangement rests
# on claims the export scripts make and nothing in the engine enforces: that every
# hull is centred on its own bounds and that the ship's hit box is the size of the
# hull it is wearing. Which hull a ship wears is invisible to the rest of the
# code, so a hull that broke either would break it quietly — an off-centre ship
# that banks around a point outside itself, or one the lasers pass through at the
# edges.
#
# What can't be tested here is the facing: a nose is not something geometry
# declares. That one is settled by looking at the model, which is what the
# FACING table in blender/export_alien_variants.py records.
extends GdUnitTestSuite

const ALIEN_SHIP_SCENE := preload("res://scenes/AlienShip.tscn")
const ORE_CARRIER_SCENE := preload("res://scenes/OreCarrier.tscn")

const FIT_TOLERANCE: float = 0.02
# The biggest hull the game should ever field. A hull past this was almost
# certainly exported at the wrong scale (the generators hand back 1.0-unit
# models), and an oversized hit box makes a ship impossible to miss.
const LARGEST_HULL := Vector3(4.0, 3.0, 4.0)


func _first_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node
	for child in node.get_children():
		var found := _first_mesh(child)
		if found != null:
			return found
	return null


func _true_bounds(mesh: MeshInstance3D) -> AABB:
	"""Bounds of the hull's actual geometry, in the ship's own space.

	Walking the vertices rather than taking `mesh.global_transform *
	mesh.get_aabb()`, which is the obvious one-liner and is wrong here: a
	Transform3D applied to an AABB returns a box enclosing the *rotated box*,
	not the rotated geometry, and it over-reports by up to 40% on a hull whose
	glTF node carries a rotation. Two of the three do — the joined mesh lands in
	whichever Tripo part the export happened to join onto, so the node transform
	carries the difference — and the saucer's is a ~21 degree tilt, which is
	exactly enough to fail a fit this measurement says is fine.
	"""
	var xform := mesh.global_transform
	var bounds := AABB()
	var started := false
	for surface in mesh.mesh.get_surface_count():
		var vertices: PackedVector3Array = mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for vertex in vertices:
			var point := xform * vertex
			if started:
				bounds = bounds.expand(point)
			else:
				bounds = AABB(point, Vector3.ZERO)
				started = true
	return bounds


func _spawn(scene: PackedScene) -> Node3D:
	var ship: Node3D = auto_free(scene.instantiate())
	add_child(ship)
	return ship


func test_the_fleet_is_more_than_one_ship() -> void:
	# The point of the whole change: a wave of identical clones is what this
	# replaces, and an array that got down to one entry would look like working
	# code from every other angle.
	assert_int(AlienShip.HULLS.size()).is_greater(1)
	for hull in AlienShip.HULLS:
		assert_object(hull).is_not_null()


func test_every_hull_is_centred_on_its_own_bounds() -> void:
	for hull in AlienShip.HULLS:
		var root: Node3D = auto_free(hull.instantiate())
		add_child(root)
		var aabb := _true_bounds(_first_mesh(root))
		for axis in 3:
			# The ship wobbles and banks about its own origin, so a hull modelled
			# off to one side would orbit a point out in empty space.
			assert_float(absf(aabb.get_center()[axis])).is_less(FIT_TOLERANCE)
			assert_float(aabb.size[axis]).is_less(LARGEST_HULL[axis])


func test_a_ships_hit_box_is_the_size_of_the_hull_it_wears() -> void:
	# Spawn enough ships to see every hull, and check each one's box against the
	# geometry it is actually wearing — a box left at the scene's placeholder
	# size would be wrong for all of them.
	var seen := {}
	for i in 60:
		var ship := _spawn(ALIEN_SHIP_SCENE)
		var mesh := _first_mesh(ship.get_node("Model"))
		var box: BoxShape3D = ship.get_node("CollisionShape3D").shape
		var aabb := _true_bounds(mesh)
		seen[mesh.mesh] = true
		# The box lives in the ship's own space; the ship flies scaled up
		# (ticket 21), and the box with it.
		for axis in 3:
			assert_float(box.size[axis] * ship.scale[axis]).is_equal_approx(aabb.size[axis], FIT_TOLERANCE * ship.scale[axis])
	assert_int(seen.size()).is_equal(AlienShip.HULLS.size())


func test_a_spawning_ship_puts_a_hull_on() -> void:
	# AlienShip.tscn ships with an empty Model node, so a ship that failed to
	# draw a hull would fly, steer, take hits and score exactly as it should —
	# while being invisible.
	var mesh := _first_mesh(_spawn(ALIEN_SHIP_SCENE).get_node("Model"))
	assert_object(mesh).is_not_null()
	assert_object(mesh.mesh).is_not_null()


func test_the_ore_carrier_wears_its_own_hull_every_time() -> void:
	# The carrier inherits AlienShip.tscn, and that inheritance is the reason it
	# keeps every fix the scout gets. It does not draw from the fleet: it is its
	# own ship, and a carrier that came up as a scaled-up gunship would be a
	# 5-metre one.
	var first: Mesh = null
	for i in 10:
		var mesh := _first_mesh(_spawn(ORE_CARRIER_SCENE).get_node("Model"))
		assert_object(mesh).is_not_null()
		if first == null:
			first = mesh.mesh
		assert_object(mesh.mesh).is_same(first)
	for hull in AlienShip.HULLS:
		var root: Node3D = auto_free(hull.instantiate())
		add_child(root)
		assert_object(_first_mesh(root).mesh).is_not_same(first)


func test_the_draw_reaches_every_hull_in_the_pool() -> void:
	# An off-by-one in the pick — `randi() % (size - 1)`, or an index that never
	# reaches the end — costs a ship nobody would ever notice was missing. Over
	# this many spawns the odds of a reachable hull sitting the whole run out are
	# vanishingly small, so a hull that doesn't show up here is unreachable.
	var seen: Array[Mesh] = []
	for i in 60:
		var mesh := _first_mesh(_spawn(ALIEN_SHIP_SCENE).get_node("Model"))
		if mesh != null and not seen.has(mesh.mesh):
			seen.append(mesh.mesh)
	assert_int(seen.size()).is_equal(AlienShip.HULLS.size())


# ---- Size (ticket 21) ----------------------------------------------------------

func after_test() -> void:
	Config.reset_to_defaults()


func test_every_ship_flies_at_the_fleet_scale() -> void:
	for hull in AlienShip.HULLS:
		var ship: Node3D = auto_free(ALIEN_SHIP_SCENE.instantiate())
		ship.hull_override = hull
		add_child(ship)
		assert_float(ship.scale.x).is_equal_approx(Config.get_float("aliens", "scale"), 0.0001)
		# Uniform: the model's proportions never change.
		assert_float(ship.scale.y).is_equal_approx(ship.scale.x, 0.0001)
		assert_float(ship.scale.z).is_equal_approx(ship.scale.x, 0.0001)


func test_by_default_every_ship_flies_at_its_models_own_size() -> void:
	assert_float(Config.get_float("aliens", "scale")).is_equal(1.0)
	var ship := _spawn(ALIEN_SHIP_SCENE)
	assert_vector(ship.scale).is_equal_approx(Vector3.ONE, Vector3.ONE * 0.0001)


func test_the_carrier_keeps_its_size_on_top_of_the_fleet_scale() -> void:
	var carrier: Node3D = auto_free(ORE_CARRIER_SCENE.instantiate())
	carrier.scale = Vector3.ONE * CampaignData.ORE_CARRIER["size"]
	add_child(carrier)
	var expected: float = CampaignData.ORE_CARRIER["size"] * AlienShip.size_factor(carrier.hull_override)
	assert_float(carrier.scale.x).is_equal_approx(expected, 0.0001)


func test_the_scale_setting_resizes_the_fleet() -> void:
	# Every hull flies at exactly the setting.
	for setting in [1.0, 2.0]:
		Config.set_value("aliens", "scale", setting)
		var ship: Node3D = auto_free(ALIEN_SHIP_SCENE.instantiate())
		ship.hull_override = AlienShip.HULLS[1]
		add_child(ship)
		assert_float(ship.scale.x).is_equal_approx(setting, 0.0001)
