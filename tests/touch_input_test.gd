# gdUnit4 test suite for the battle's touch input (tickets 35-39).
#
# A child's hand on a kiosk is not a mouse: several fingers, a palm, quick taps,
# a finger the OS cancels. What must hold: the shot goes where the newest finger
# is, the crosshair is exactly there and only while something aims, firing
# stops the moment the last finger lifts and never sticks, Godot's made-up mouse
# events never double a touch, and hitting is generous near a ship but not far
# from it.
extends GdUnitTestSuite

const ALIEN_SCENE := preload("res://scenes/AlienShip.tscn")
const TURRET := preload("res://scenes/Turret.tscn")


func after_test() -> void:
	Config.reset_to_defaults()
	get_tree().paused = false
	AlienShip.debug_hitboxes = false


func after() -> void:
	GameState.reset_campaign()


func _game() -> Node3D:
	GameState.scene_index = 1
	GameState.set_energy(1.0)
	var game: Node3D = auto_free(load("res://scenes/Game.tscn").instantiate())
	add_child(game)
	game.set("_to_spawn", 0)
	return game


static func touch(index: int, at: Vector2, pressed: bool, canceled: bool = false) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	event.canceled = canceled
	return event


static func drag(index: int, at: Vector2) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	return event


static func click(at: Vector2, pressed: bool, emulated: bool = false) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = pressed
	if emulated:
		event.device = InputEvent.DEVICE_ID_EMULATION
	return event


func _aim(game: Node3D) -> Vector2:
	return game.get("_reticle_screen_pos")


func test_one_finger_aims_where_it_is_and_fires() -> void:
	var game := _game()
	game._unhandled_input(touch(0, Vector2(300, 200), true))
	assert_vector(_aim(game)).is_equal(Vector2(300, 200))
	assert_bool(game.is_firing()).is_true()
	game._unhandled_input(drag(0, Vector2(320, 210)))
	assert_vector(_aim(game)).is_equal(Vector2(320, 210))
	game._unhandled_input(touch(0, Vector2(320, 210), false))
	assert_bool(game.is_firing()).is_false()


func test_the_newest_finger_takes_over_and_hands_back() -> void:
	var game := _game()
	game._unhandled_input(touch(0, Vector2(300, 200), true))
	game._unhandled_input(touch(1, Vector2(800, 300), true))
	assert_int(game.aim_finger()).is_equal(1)
	assert_vector(_aim(game)).is_equal(Vector2(800, 300))
	# The older finger moving doesn't steal the aim back.
	game._unhandled_input(drag(0, Vector2(310, 205)))
	assert_vector(_aim(game)).is_equal(Vector2(800, 300))
	# The newest lifts: the aim returns to the one still down, still firing.
	game._unhandled_input(touch(1, Vector2(800, 300), false))
	assert_int(game.aim_finger()).is_equal(0)
	assert_vector(_aim(game)).is_equal(Vector2(310, 205))
	assert_bool(game.is_firing()).is_true()


func test_a_cancelled_touch_is_let_go() -> void:
	var game := _game()
	game._unhandled_input(touch(0, Vector2(300, 200), true))
	game._unhandled_input(touch(0, Vector2(300, 200), false, true))
	assert_bool(game.is_firing()).is_false()


func test_made_up_mouse_events_never_double_a_touch() -> void:
	var game := _game()
	game._unhandled_input(touch(0, Vector2(300, 200), true))
	game._unhandled_input(click(Vector2(300, 200), true, true))
	game._unhandled_input(touch(0, Vector2(300, 200), false))
	# The emulated button-down must not keep it firing after the finger lifted.
	game._unhandled_input(click(Vector2(300, 200), false, true))
	assert_bool(game.is_firing()).is_false()
	assert_bool(game.get("_pointer_held")).is_false()


func test_a_real_mouse_still_aims_and_fires() -> void:
	var game := _game()
	game._unhandled_input(click(Vector2(500, 250), true))
	assert_vector(_aim(game)).is_equal(Vector2(500, 250))
	assert_bool(game.is_firing()).is_true()
	game._unhandled_input(click(Vector2(500, 250), false))
	assert_bool(game.is_firing()).is_false()


func test_a_touch_on_the_letterbox_aims_at_the_nearest_edge() -> void:
	var game := _game()
	var canvas: Vector2 = game.get_viewport().get_visible_rect().size
	game._unhandled_input(touch(0, Vector2(-40, canvas.y + 30), true))
	assert_vector(_aim(game)).is_equal(Vector2(0, canvas.y))


func test_nothing_stays_held_through_focus_loss_a_pause_or_the_end_of_a_scene() -> void:
	var game := _game()
	game._unhandled_input(touch(0, Vector2(300, 200), true))
	game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_bool(game.is_firing()).is_false()
	game._unhandled_input(touch(1, Vector2(300, 200), true))
	var hud: Control = game.get_node("UI/HUD")
	hud.press_pause()
	hud.press_resume()
	assert_bool(game.is_firing()).is_false()
	game._unhandled_input(touch(2, Vector2(300, 200), true))
	GameState.complete_scene()
	assert_bool(game.is_firing()).is_false()


func test_the_crosshair_shows_only_while_aiming_and_exactly_there() -> void:
	var game := _game()
	var reticle: Control = game.get_node("UI/Reticle")
	await get_tree().process_frame
	assert_bool(reticle.visible).is_false()
	game._unhandled_input(touch(0, Vector2(420, 260), true))
	await get_tree().process_frame
	assert_bool(reticle.visible).is_true()
	assert_vector(reticle.reticle_pos).is_equal(Vector2(420, 260))
	game._unhandled_input(touch(0, Vector2(420, 260), false))
	await get_tree().process_frame
	assert_bool(reticle.visible).is_false()


# ---- Hitting (ticket 39) -----------------------------------------------------------

func _stage_turret() -> Node3D:
	var stage: Node3D = auto_free(Node3D.new())
	add_child(stage)
	var turret: Node3D = TURRET.instantiate()
	stage.add_child(turret)
	return turret


func _alien_at(at: Vector3) -> AlienShip:
	var ship: AlienShip = auto_free(ALIEN_SCENE.instantiate())
	ship.speed = 0.0
	add_child(ship)
	ship.global_position = at
	return ship


func _muzzle_points_at(turret: Node3D, at: Vector3) -> bool:
	var muzzle: Node3D = turret.get_node("AimPivot/Muzzle")
	return (-muzzle.global_basis.z).dot((at - muzzle.global_position).normalized()) > 0.995


func test_a_shot_near_a_ship_snaps_to_it_and_one_clearly_beside_it_does_not() -> void:
	var turret := _stage_turret()
	var eye := Vector3(0, 4.2, 11)
	var ahead := Vector3(0, 0, -1)
	# 5 degrees off the finger's ray: snapped to.
	var near := _alien_at(eye + ahead.rotated(Vector3.UP, deg_to_rad(5.0)) * 30.0 + Vector3(0, 0, 0))
	turret.aim_at(eye + ahead * 20.0)
	turret.set_aim_ray(eye, ahead)
	turret.try_fire()
	assert_bool(_muzzle_points_at(turret, near.global_position)).is_true()
	near.free()
	# 20 degrees off: the shot goes where the finger is, not to the ship.
	var far := _alien_at(eye + ahead.rotated(Vector3.UP, deg_to_rad(20.0)) * 30.0)
	turret.aim_at(eye + ahead * 20.0)
	turret.set_aim_ray(eye, ahead)
	turret.set("_fire_cooldown_remaining", 0.0)
	turret.try_fire()
	assert_bool(_muzzle_points_at(turret, far.global_position)).is_false()
	for laser in get_tree().get_nodes_in_group("lasers"):
		laser.queue_free()


func test_a_hit_box_is_a_little_bigger_than_the_ship_and_the_shape_stays_exact() -> void:
	var ship := _alien_at(Vector3(0, 3, -20))
	var shape: CollisionShape3D = ship.get_node("CollisionShape3D")
	assert_vector(shape.scale).is_equal_approx(Vector3.ONE * Config.get_float("aliens", "hitbox_scale"), Vector3.ONE * 0.0001)
	var exact: Vector3 = (shape.shape as BoxShape3D).size
	Config.set_value("aliens", "hitbox_scale", 1.5)
	assert_vector(shape.scale).is_equal_approx(Vector3.ONE * 1.5, Vector3.ONE * 0.0001)
	# The shape (spacing, rock clearance) is untouched.
	assert_vector((shape.shape as BoxShape3D).size).is_equal(exact)


func test_the_hit_box_view_is_for_debug_builds_only() -> void:
	assert_bool(AlienShip.hitbox_view_allowed(1, false)).is_false()
	assert_bool(AlienShip.hitbox_view_allowed(1, true)).is_true()
	assert_bool(AlienShip.hitbox_view_allowed(0, true)).is_false()
	var ship := _alien_at(Vector3(0, 3, -20))
	assert_object(ship.get_node("CollisionShape3D").get_node_or_null("HitboxView")).is_null()
	AlienShip.debug_hitboxes = true
	ship._refresh_hitbox_view()
	# Tests run in a debug build, so the view appears.
	assert_object(ship.get_node("CollisionShape3D").get_node_or_null("HitboxView")).is_not_null()


# ---- Item buttons with more than one finger (ticket 37) ------------------------

func test_one_touch_on_an_item_is_one_press() -> void:
	var hud: Control = _game().get_node("UI/HUD")
	var asked: Array = []
	hud.item_requested.connect(func(kind: String) -> void: asked.append(kind))
	var boost: ItemButton = hud.item_button("boost")
	boost._gui_input(touch(0, Vector2(40, 40), true))
	boost._gui_input(click(Vector2(40, 40), true, true))
	assert_array(asked).is_equal(["boost"])


func test_a_nuke_hold_belongs_to_its_finger() -> void:
	var hud: Control = _game().get_node("UI/HUD")
	var nuke: ItemButton = hud.item_button("nuke")
	nuke._gui_input(touch(1, Vector2(40, 40), true))
	assert_bool(nuke.is_holding()).is_true()
	# Another finger lifting, or Godot's made-up mouse, changes nothing.
	nuke._gui_input(touch(0, Vector2(40, 40), false))
	nuke._gui_input(click(Vector2(40, 40), false, true))
	assert_bool(nuke.is_holding()).is_true()
	# Its own finger sliding off the button cancels it.
	nuke._gui_input(drag(1, Vector2(400, 40)))
	assert_bool(nuke.is_holding()).is_false()
	# And its own finger lifting does too.
	nuke._gui_input(touch(1, Vector2(40, 40), true))
	nuke._gui_input(touch(1, Vector2(40, 40), false))
	assert_bool(nuke.is_holding()).is_false()


func test_rapid_taps_on_shield_use_one_charge() -> void:
	var game := _game()
	var hud: Control = game.get_node("UI/HUD")
	var shield: ItemButton = hud.item_button("shield")
	var before: int = GameState.items["shield"]
	for n in 6:
		shield._gui_input(touch(0, Vector2(40, 40), true))
		shield._gui_input(click(Vector2(40, 40), true, true))
		shield._gui_input(touch(0, Vector2(40, 40), false))
	assert_int(GameState.items["shield"]).is_equal(before - 1)
