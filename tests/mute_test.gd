# gdUnit4 tests for the always-visible MUTE (ticket 60): on the title and in
# the battle's top bar, muting everything, for the visitor's session.
#
# The acceptance line is "takes effect immediately, reversible without a
# restart, an obvious muted/unmuted state". So: one tap mutes the Master bus,
# a second brings it back; every copy (title, battle, the SETTINGS pop-up)
# shows the same state; the idle reset unmutes and the buttons say so.
extends GdUnitTestSuite


func after_test() -> void:
	Audio.reset_to_defaults()
	get_tree().paused = false


func after() -> void:
	GameState.reset_campaign()


func _in_tree(path: String) -> Node:
	var node: Node = auto_free(load(path).instantiate())
	add_child(node)
	return node


func _game() -> Node3D:
	GameState.scene_index = 1
	GameState.set_energy(1.0)
	var game: Node3D = _in_tree("res://scenes/Game.tscn")
	game.set("_to_spawn", 0)
	return game


func test_one_tap_mutes_everything_and_a_second_brings_it_back() -> void:
	var title := _in_tree("res://scenes/Title.tscn")
	var mute: MuteButton = title.get_node("MuteButton")
	assert_bool(mute.is_showing_muted()).is_false()
	mute.button_pressed = true
	assert_bool(Audio.is_muted()).is_true()
	assert_bool(AudioServer.is_bus_mute(AudioServer.get_bus_index("Master"))).is_true()
	mute.button_pressed = false
	assert_bool(Audio.is_muted()).is_false()


func test_the_state_is_obvious_icon_word_and_colour_together() -> void:
	var title := _in_tree("res://scenes/Title.tscn")
	var mute: MuteButton = title.get_node("MuteButton")
	assert_str(mute.text).is_equal(MuteButton.ON_TEXT)
	assert_object(mute.icon).is_same(MuteButton.ON_ICON)
	assert_str(String(mute.theme_type_variation)).is_equal("MenuPill")
	Audio.set_muted(true)
	assert_str(mute.text).is_equal(MuteButton.MUTED_TEXT)
	assert_object(mute.icon).is_same(MuteButton.MUTED_ICON)
	assert_str(String(mute.theme_type_variation)).is_equal("GoldPill")
	assert_bool(mute.button_pressed).is_true()


func test_title_battle_and_settings_always_agree() -> void:
	var title := _in_tree("res://scenes/Title.tscn")
	var game := _game()
	var title_mute: MuteButton = title.get_node("MuteButton")
	var battle_mute: MuteButton = game.get_node("UI/HUD/TopBar/MuteButton")
	var settings: Button = title.get_node("SettingsPanel/Center/Card/Box/MuteButton")
	battle_mute.button_pressed = true
	assert_bool(title_mute.is_showing_muted()).is_true()
	assert_bool(settings.button_pressed).is_true()
	settings.button_pressed = false
	assert_bool(Audio.is_muted()).is_false()
	assert_bool(title_mute.is_showing_muted()).is_false()
	assert_bool(battle_mute.is_showing_muted()).is_false()


func test_it_works_while_the_battle_is_paused_and_never_takes_focus_there() -> void:
	var game := _game()
	var hud: Control = game.get_node("UI/HUD")
	var battle_mute: MuteButton = hud.get_node("TopBar/MuteButton")
	hud.press_pause()
	assert_bool(battle_mute.can_process()).is_true()
	battle_mute.button_pressed = true
	assert_bool(Audio.is_muted()).is_true()
	# Space fires and is also ui_accept: a focused MUTE would toggle on every shot.
	assert_int(battle_mute.focus_mode).is_equal(Control.FOCUS_NONE)
	hud.press_resume()


func test_the_idle_reset_unmutes_and_the_buttons_show_it() -> void:
	var title := _in_tree("res://scenes/Title.tscn")
	var mute: MuteButton = title.get_node("MuteButton")
	Audio.set_muted(true)
	assert_bool(mute.is_showing_muted()).is_true()
	Audio.reset_to_defaults()  # what both of IdleWatch's resets call
	assert_bool(Audio.is_muted()).is_false()
	assert_bool(mute.is_showing_muted()).is_false()


func test_m_and_the_pads_back_button_toggle_it_anywhere() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_M
	key.pressed = true
	Controls._unhandled_input(key)
	assert_bool(Audio.is_muted()).is_true()
	var back := InputEventJoypadButton.new()
	back.button_index = JOY_BUTTON_BACK
	back.pressed = true
	Controls._unhandled_input(back)
	assert_bool(Audio.is_muted()).is_false()


func test_it_sits_clear_of_the_title_menu_and_characters() -> void:
	var title := _in_tree("res://scenes/Title.tscn")
	await get_tree().process_frame
	var mute := (title.get_node("MuteButton") as Control).get_global_rect()
	assert_bool(Rect2(Vector2.ZERO, Vector2(1152, 648)).encloses(mute)).is_true()
	# The logo's box spans the column; its art is drawn centred at its aspect.
	var logo: TextureRect = title.get_node("Layout/Column/Lockup/Logo")
	var box := logo.get_global_rect()
	var art_width := box.size.y * logo.texture.get_width() / logo.texture.get_height()
	var art := Rect2(box.get_center().x - art_width / 2.0, box.position.y, art_width, box.size.y)
	assert_bool(mute.intersects(art)).override_failure_message("MUTE overlaps the logo art %s" % art).is_false()
	for path in ["Layout/Column/Menu", "Tiles", "Alien", "Version"]:
		var other := (title.get_node(path) as Control).get_global_rect()
		assert_bool(mute.intersects(other)).override_failure_message(
			"MUTE overlaps %s (%s / %s)" % [path, mute, other]).is_false()
