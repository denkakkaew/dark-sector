# gdUnit4 test suite for pausing and leaving a battle (tickets 30-31).
#
# A pause must stop everything that plays — the ships, the clock, the combo
# window, the effects — while the pause menu itself still answers, and resume
# exactly where it froze. Leaving takes a second tap, says the score won't be
# kept, and leaves nothing of the run behind.
extends GdUnitTestSuite

const ALIEN_SCENE := preload("res://scenes/AlienShip.tscn")


func after_test() -> void:
	get_tree().paused = false


func after() -> void:
	GameState.reset_campaign()


func _game() -> Node3D:
	GameState.scene_index = 1
	GameState.set_energy(1.0)
	var game: Node3D = auto_free(load("res://scenes/Game.tscn").instantiate())
	add_child(game)
	return game


func test_pause_freezes_the_battle_and_resume_carries_on() -> void:
	var game := _game()
	var hud: Control = game.get_node("UI/HUD")
	game.set("_to_spawn", 1)
	game._spawn_alien()
	var ship: Node3D = get_tree().get_nodes_in_group("aliens")[-1]
	hud.press_pause()
	assert_bool(get_tree().paused).is_true()
	assert_bool(hud.is_paused()).is_true()
	var at := ship.global_position
	var clock := GameState.scene_time_left
	await get_tree().create_timer(0.3).timeout
	assert_vector(ship.global_position).is_equal(at)
	assert_float(GameState.scene_time_left).is_equal(clock)
	hud.press_resume()
	assert_bool(get_tree().paused).is_false()
	await get_tree().create_timer(0.2).timeout
	assert_bool(ship.global_position.is_equal_approx(at)).is_false()


func test_effects_freeze_with_the_battle() -> void:
	var game := _game()
	var hud: Control = game.get_node("UI/HUD")
	hud.pop_score(Vector3(0, 3, -10), 100)
	var label: Label = hud.get_node("Popups").get_child(-1)
	var effect: Node3D = load("res://scenes/HitEffect.tscn").instantiate()
	game.add_child(effect)
	hud.press_pause()
	var y := label.position.y
	await get_tree().create_timer(1.4).timeout
	# The number hasn't risen, and the explosion hasn't been tidied away.
	assert_float(label.position.y).is_equal(y)
	assert_bool(is_instance_valid(effect)).is_true()


func test_resume_forgets_a_finger_that_was_down() -> void:
	var game := _game()
	var hud: Control = game.get_node("UI/HUD")
	game.set("_pointer_held", true)
	hud.press_pause()
	hud.press_resume()
	assert_bool(game.get("_pointer_held")).is_false()


func test_exit_needs_a_second_tap_and_says_the_score_is_not_kept() -> void:
	var game := _game()
	var hud: Control = game.get_node("UI/HUD")
	var left := [0]
	hud.exit_target = func() -> void: left[0] += 1
	hud.press_pause()
	hud.press_exit()
	assert_int(left[0]).is_equal(0)
	assert_bool(hud.is_exit_armed()).is_true()
	assert_bool(hud.get_node("PausePanel/Center/Card/Box/ExitHint").visible).is_true()
	hud.press_exit()
	assert_int(left[0]).is_equal(1)


func test_an_armed_exit_gives_up_after_three_seconds() -> void:
	var game := _game()
	var hud: Control = game.get_node("UI/HUD")
	var left := [0]
	hud.exit_target = func() -> void: left[0] += 1
	hud.press_pause()
	hud.press_exit()
	hud._process(hud.EXIT_CONFIRM_SECONDS + 0.1)
	assert_bool(hud.is_exit_armed()).is_false()
	hud.press_exit()
	assert_int(left[0]).is_equal(0)


func test_leaving_discards_the_run_and_posts_nothing() -> void:
	# The real exit: reset the run, then the title. Nothing about it records a
	# run on the board (that is SceneRouter.finish_run's job, never called here).
	var source := FileAccess.get_file_as_string("res://scripts/HUD.gd")
	var exit := source.substr(source.find("func _exit_to_title"))
	exit = exit.substr(0, exit.find("\nfunc ", 1))
	assert_str(exit).contains("GameState.reset_campaign()")
	assert_str(exit).contains("SceneRouter.show_title()")
	assert_str(exit).not_contains("finish_run")
	assert_str(exit).not_contains("Leaderboard")


func test_pause_is_refused_once_the_scene_is_over() -> void:
	var game := _game()
	var hud: Control = game.get_node("UI/HUD")
	GameState.complete_scene()
	get_tree().paused = false
	hud.get_node("SceneClearedPanel").hide()
	hud.press_pause()
	assert_bool(hud.is_paused()).is_false()
