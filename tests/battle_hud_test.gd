# gdUnit4 test suite for the battle HUD (tickets 25-29, 33-34), after
# planning/4. Gameplay — the core screen (HUD).png.
#
# What the tickets ask is that what the HUD shows is the truth: the item
# badges and states follow the actual charges and effects, ENEMIES LEFT is the
# wave's real count, the combo is the real hit sequence, and the red warning
# fires only for a real loss. Plus the touch rules: the item buttons take the
# touch (never aim or fire through them), and NUKE cannot go off from a brush.
extends GdUnitTestSuite

const ALIEN_SCENE := preload("res://scenes/AlienShip.tscn")


func after_test() -> void:
	Config.reset_to_defaults()
	# A wave resolved to its end pauses the tree behind the cleared card.
	get_tree().paused = false


func after() -> void:
	GameState.reset_campaign()


func _game(scene_index: int = 1) -> Node3D:
	GameState.scene_index = scene_index
	GameState.set_energy(1.0)
	var game: Node3D = auto_free(load("res://scenes/Game.tscn").instantiate())
	add_child(game)
	return game


func _hud(game: Node3D) -> Control:
	return game.get_node("UI/HUD")


const BLOCKS: PackedStringArray = [
	"TopBar/ScenePanel", "TopBar/EnergyMeter", "TopBar/ScorePanel", "TopBar/MuteButton", "TopBar/PauseButton",
	"TopBar/TimerPanel", "ComboPanel", "EnemiesPanel", "Items",
]


func test_no_hud_block_overlaps_another_and_all_are_on_screen() -> void:
	var hud := _hud(_game())
	await get_tree().process_frame
	var screen := Rect2(Vector2.ZERO, Vector2(1152, 648))
	for i in BLOCKS.size():
		var a := (hud.get_node(BLOCKS[i]) as Control).get_global_rect()
		assert_bool(screen.encloses(a)).override_failure_message("%s is off screen: %s" % [BLOCKS[i], a]).is_true()
		for j in range(i + 1, BLOCKS.size()):
			var b := (hud.get_node(BLOCKS[j]) as Control).get_global_rect()
			assert_bool(a.intersects(b)).override_failure_message("%s overlaps %s" % [BLOCKS[i], BLOCKS[j]]).is_false()


func test_the_layout_follows_the_reference() -> void:
	var hud := _hud(_game())
	await get_tree().process_frame
	var pause := (hud.get_node("TopBar/PauseButton") as Control).get_global_rect()
	assert_float(pause.end.x).is_greater(1100.0)
	assert_float(pause.position.y).is_less(40.0)
	var timer := (hud.get_node("TopBar/TimerPanel") as Control).get_global_rect()
	assert_float(timer.position.y).is_greater_equal(pause.end.y)
	var items := (hud.get_node("Items") as Control).get_global_rect()
	assert_float(items.position.x).is_greater(700.0)
	assert_float(items.position.y).is_greater(450.0)
	var scene_panel := (hud.get_node("TopBar/ScenePanel") as Control).get_global_rect()
	assert_float(scene_panel.position.x).is_less(40.0)


func test_only_the_buttons_take_a_touch() -> void:
	var hud := _hud(_game())
	for kind in ["shield", "boost", "nuke"]:
		assert_int(hud.item_button(kind).mouse_filter).is_equal(Control.MOUSE_FILTER_STOP)
	for path in ["TopBar/ScenePanel", "TopBar/ScorePanel", "TopBar/TimerPanel", "ComboPanel", "EnemiesPanel", "Items"]:
		for node in [hud.get_node(path)] + hud.get_node(path).find_children("*", "Control", true, false):
			if node is ItemButton or node is BaseButton:
				continue
			assert_int((node as Control).mouse_filter) \
				.override_failure_message("%s takes touches" % node.get_path()).is_equal(Control.MOUSE_FILTER_IGNORE)


func test_the_item_buttons_show_the_real_charges_and_effects() -> void:
	var game := _game()
	var hud := _hud(game)
	var shield: ItemButton = hud.item_button("shield")
	assert_int(shield.charges).is_equal(Config.get_int("items", "shield_charges"))
	assert_bool(shield.usable()).is_true()
	game.use_item("shield")
	assert_int(shield.charges).is_equal(Config.get_int("items", "shield_charges") - 1)
	hud._process(0.0)
	assert_float(shield.active_fraction).is_greater(0.9)
	assert_bool(shield.usable()).is_false()
	# Spent out: greyed and inert.
	var nuke: ItemButton = hud.item_button("nuke")
	game.use_item("nuke")
	assert_int(nuke.charges).is_equal(0)
	assert_bool(nuke.usable()).is_false()


func test_a_tap_item_works_on_the_touch() -> void:
	var hud := _hud(_game())
	var asked: Array = []
	hud.item_requested.connect(func(kind: String) -> void: asked.append(kind))
	hud.item_button("boost").press()
	assert_array(asked).is_equal(["boost"])


func test_nuke_needs_the_full_hold() -> void:
	var hud := _hud(_game())
	var asked: Array = []
	hud.item_requested.connect(func(kind: String) -> void: asked.append(kind))
	var nuke: ItemButton = hud.item_button("nuke")
	var hold := Config.get_float("items", "nuke_hold_seconds")
	# A brush: pressed and lifted before the ring fills.
	nuke.press()
	nuke._process(hold * 0.6)
	nuke.release()
	nuke._process(hold)
	assert_array(asked).is_empty()
	# Held the whole way: fires once.
	nuke.press()
	nuke._process(hold * 0.5)
	assert_float(nuke.hold_progress()).is_greater(0.4)
	nuke._process(hold * 0.6)
	nuke._process(hold)
	assert_array(asked).is_equal(["nuke"])


func test_enemies_left_is_the_waves_real_count() -> void:
	var game := _game(2)
	var hud := _hud(game)
	var total: int = CampaignData.wave(2)["count"]
	assert_str(hud.enemies_text()).is_equal("%d / %d" % [total, total])
	# Spawning moves a ship from "to come" to "in the air": still left.
	game.set("_to_spawn", total - 2)
	game._spawn_alien()
	game._spawn_alien()
	game._report_wave()
	assert_str(hud.enemies_text()).is_equal("%d / %d" % [total, total])
	var ships := get_tree().get_nodes_in_group("aliens")
	ships[0].destroyed.emit(ships[0].global_position, 100)
	assert_str(hud.enemies_text()).is_equal("%d / %d" % [total - 1, total])
	ships[1].got_through.emit()
	assert_str(hud.enemies_text()).is_equal("%d / %d" % [total - 2, total])
	assert_int(game.enemies_left()).is_equal(total - 2)


func test_the_combo_on_screen_is_the_hit_sequence() -> void:
	var hud := _hud(_game())
	assert_str(hud.combo_text()).is_equal("")
	GameState.register_kill()
	assert_str(hud.combo_text()).is_equal("")
	GameState.register_kill()
	GameState.register_kill()
	assert_str(hud.combo_text()).is_equal("×3")
	GameState.take_damage()
	assert_str(hud.combo_text()).is_equal("")


func test_a_real_loss_flashes_red_and_a_blocked_one_does_not() -> void:
	var game := _game()
	var hud := _hud(game)
	var pulse: Control = hud.get_node("EdgePulse")
	game.set("_to_spawn", 2)
	game._spawn_alien()
	game._spawn_alien()
	var ships := get_tree().get_nodes_in_group("aliens")
	ships[0].got_through.emit()
	assert_float(pulse._intensity).is_greater(0.5)
	assert_object(pulse._colour).is_equal(pulse.RED)
	assert_int(hud.get_node("Popups").get_child_count()).is_greater(0)
	var energy := GameState.energy
	game.use_item("shield")
	ships[1].got_through.emit()
	assert_float(GameState.energy).is_equal(energy)
	assert_object(pulse._colour).is_equal(hud.BLOCKED_COLOR)


func test_boost_doubles_the_fire_rate_while_it_runs() -> void:
	var game := _game()
	var turret: Node3D = game.get_node("Turret")
	var base: float = turret.fire_cooldown
	game.use_item("boost")
	assert_float(turret.fire_cooldown).is_equal_approx(base / Config.get_float("items", "boost_fire_rate"), 0.0001)
	GameState.tick(Config.get_float("items", "boost_seconds") + 0.1)
	assert_float(turret.fire_cooldown).is_equal_approx(base, 0.0001)


func test_the_shield_shows_over_the_base_while_it_is_up() -> void:
	var game := _game()
	var bubble: Node3D = game.get_node("ShieldBubble")
	assert_bool(bubble.visible).is_false()
	game.use_item("shield")
	assert_bool(bubble.visible).is_true()
	GameState.tick(Config.get_float("items", "shield_seconds") + 0.1)
	assert_bool(bubble.visible).is_false()


func test_nuke_clears_the_air_and_scores_each_ship_but_not_the_combo() -> void:
	var game := _game()
	game.set("_to_spawn", 4)
	for n in 3:
		game._spawn_alien()
	var score := GameState.score
	assert_bool(game.use_item("nuke")).is_true()
	var left: Array = get_tree().get_nodes_in_group("aliens").filter(func(a): return not a._destroyed)
	assert_array(left).is_empty()
	assert_int(GameState.score).is_equal(score + 300)
	assert_int(GameState.combo).is_equal(0)
	# One per scene: a second is refused.
	assert_bool(game.use_item("nuke")).is_false()
