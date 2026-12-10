# gdUnit4 test suite for waves within a scene and the battle settings
# (tickets 41-42).
#
# A scene split into waves must still be one scene: ENEMIES LEFT counts the
# whole of it, it clears only after its last wave, its clock still ends it, and
# a staff change never alters a battle already being fought.
extends GdUnitTestSuite


func after_test() -> void:
	Config.reset_to_defaults()
	GameState.difficulty = GameState.Difficulty.MEDIUM
	get_tree().paused = false


func after() -> void:
	GameState.reset_campaign()


func _game(scene_index: int = 1) -> Node3D:
	GameState.scene_index = scene_index
	GameState.set_energy(1.0)
	var game: Node3D = auto_free(load("res://scenes/Game.tscn").instantiate())
	add_child(game)
	return game


func _live() -> Array:
	return get_tree().get_nodes_in_group("aliens").filter(func(a): return is_instance_valid(a) and not a._destroyed)


## Step the spawner until it has sent `n` more ships (or gives up).
func _spawn(game: Node3D, n: int) -> void:
	var before := _live().size()
	for i in 400:
		game._process(0.1)
		if _live().size() >= before + n:
			return


func _shoot_all() -> void:
	for ship in _live():
		ship._explode()


func test_one_wave_is_todays_continuous_stream() -> void:
	var game := _game(1)
	assert_int(game.wave_count()).is_equal(1)
	assert_str(game.get_node("UI/HUD").wave_banner_text()).is_equal("")


func test_a_scene_in_three_waves_breaks_between_them_and_counts_the_whole_scene() -> void:
	Config.set_value("waves", "waves_per_scene", 3)
	var game := _game(1)
	var hud: Control = game.get_node("UI/HUD")
	var total: int = CampaignData.battle_plan(1)["count"]
	var sizes: Array = CampaignData.wave_sizes(total, 3)
	assert_str(hud.wave_banner_text()).is_equal("คลื่นที่ 1/3")
	# Wave 1 spawns its ships and then stops.
	_spawn(game, sizes[0])
	for i in 60:
		game._process(0.1)
	assert_int(_live().size()).is_equal(sizes[0])
	assert_str(hud.enemies_text()).is_equal("%d / %d" % [total, total])
	# Cleared: a breather, the next wave's banner, nothing spawning.
	_shoot_all()
	assert_bool(game.is_between_waves()).is_true()
	assert_str(hud.wave_banner_text()).is_equal("คลื่นที่ 2/3")
	assert_str(hud.enemies_text()).is_equal("%d / %d" % [total - sizes[0], total])
	assert_bool(GameState.scene_running).is_true()
	game._process(Config.get_float("waves", "wave_break_seconds") + 0.1)
	assert_int(game.current_wave()).is_equal(2)
	_spawn(game, sizes[1])
	_shoot_all()
	game._process(Config.get_float("waves", "wave_break_seconds") + 0.1)
	assert_int(game.current_wave()).is_equal(3)
	# The scene ends only with the last wave.
	_spawn(game, sizes[2])
	assert_bool(GameState.scene_running).is_true()
	_shoot_all()
	assert_bool(GameState.scene_running).is_false()


func test_the_clock_setting_ends_the_scene() -> void:
	Config.set_value("waves", "time_limit_seconds", 25.0)
	_game(1)
	assert_float(GameState.scene_time_left).is_equal(25.0)


func test_a_change_mid_battle_waits_for_the_next_scene() -> void:
	var game := _game(2)
	var interval: float = game.get("_spawn_interval")
	Config.set_value("waves", "spawn_interval", 0.5)
	Config.set_value("waves", "waves_per_scene", 4)
	assert_float(game.get("_spawn_interval")).is_equal(interval)
	assert_int(game.wave_count()).is_equal(1)


func test_hard_sends_faster_aliens_sooner() -> void:
	GameState.difficulty = GameState.Difficulty.HARD
	var hard := _game(2)
	var hard_speed: float = hard.get("_alien_speed")
	var hard_interval: float = hard.get("_spawn_interval")
	hard.free()
	GameState.difficulty = GameState.Difficulty.MEDIUM
	var medium := _game(2)
	assert_float(hard_speed).is_greater(medium.get("_alien_speed"))
	assert_float(hard_interval).is_less(medium.get("_spawn_interval"))


func test_the_extremes_still_resolve_every_ship_once() -> void:
	Config.set_value("waves", "alien_speed", 1.5)
	Config.set_value("waves", "spawn_interval", 0.5)
	Config.set_value("waves", "alien_count", 1.5)
	Config.set_value("waves", "waves_per_scene", 5)
	GameState.difficulty = GameState.Difficulty.HARD
	var game := _game(4)
	var total: int = game.get("_wave_total")
	for step in 3000:
		game._process(0.05)
		_shoot_all()
		if not GameState.scene_running:
			break
	assert_bool(GameState.scene_running).is_false()
	assert_int(game.enemies_left()).is_equal(0)
	assert_int(game.get("_alive")).is_equal(0)
	assert_int(total).is_equal(roundi(CampaignData.wave(4)["count"] * 1.5))
