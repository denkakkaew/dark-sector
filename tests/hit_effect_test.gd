# gdUnit4 test suite for the explosion and armour-hit effect (ticket 23).
#
# The old effect was twenty particles with no mesh — in practice a light
# flicker and nothing to see. What matters now: the layers are there and
# visible (each has a mesh), they are one-shot CPU particles within a budget a
# kiosk can afford several of at once, and the node cleans itself up.
extends GdUnitTestSuite

const EFFECT := preload("res://scenes/HitEffect.tscn")


func _effect(kind: HitEffect.Kind, size: float = 1.0) -> HitEffect:
	var effect: HitEffect = EFFECT.instantiate()
	effect.kind = kind
	effect.size = size
	add_child(effect)
	return effect


func _names(effect: HitEffect) -> Array:
	return effect.layers().map(func(p): return String(p.name))


func test_an_explosion_has_every_layer_and_each_can_be_seen() -> void:
	var effect := _effect(HitEffect.Kind.EXPLOSION)
	assert_array(_names(effect)).contains_exactly_in_any_order(["Flash", "Fireball", "Sparks", "Debris", "Ring"])
	var total := 0
	for layer in effect.layers():
		var particles := layer as CPUParticles3D
		assert_object(particles.mesh).override_failure_message("%s has no mesh" % particles.name).is_not_null()
		assert_object(particles.mesh.surface_get_material(0)).is_not_null()
		assert_bool(particles.one_shot).is_true()
		total += particles.amount
	assert_int(total).is_less_equal(HitEffect.MAX_PARTICLES)
	effect.free()


func test_an_armour_hit_only_sparks() -> void:
	var effect := _effect(HitEffect.Kind.SPARKS)
	assert_array(_names(effect)).contains_exactly_in_any_order(["Flash", "Sparks"])
	effect.free()


func test_a_bigger_ship_goes_up_bigger() -> void:
	var small := _effect(HitEffect.Kind.EXPLOSION, 1.0)
	var big := _effect(HitEffect.Kind.EXPLOSION, 2.0)
	var small_size: Vector2 = (small.get_node("Fireball") as CPUParticles3D).mesh.size
	var big_size: Vector2 = (big.get_node("Fireball") as CPUParticles3D).mesh.size
	assert_float(big_size.x).is_equal_approx(small_size.x * 2.0, 0.001)
	small.free()
	big.free()


func test_every_effect_shares_its_looks() -> void:
	# Materials and textures are made once, not per explosion.
	var a := _effect(HitEffect.Kind.EXPLOSION)
	var b := _effect(HitEffect.Kind.EXPLOSION)
	for name in ["Fireball", "Sparks", "Ring"]:
		assert_object((a.get_node(name) as CPUParticles3D).mesh.surface_get_material(0)) \
			.is_same((b.get_node(name) as CPUParticles3D).mesh.surface_get_material(0))
	a.free()
	b.free()


func test_it_starts_where_it_was_put_and_then_cleans_itself_up() -> void:
	var effect := _effect(HitEffect.Kind.EXPLOSION)
	effect.global_position = Vector3(5, 2, -10)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool((effect.get_node("Fireball") as CPUParticles3D).emitting).is_true()
	await get_tree().create_timer(1.2).timeout
	assert_bool(is_instance_valid(effect)).is_false()
