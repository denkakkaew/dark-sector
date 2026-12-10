# gdUnit4 tests for the unattended-kiosk reset (ticket 50).
#
# IdleWatch is driven by hand: `title_check` says whether the title is showing
# and `reset_target` catches the reset, so nothing changes scene.
extends GdUnitTestSuite

const TitleScript := preload("res://scripts/Title.gd")

var _on_title := [false]
var _resets: Array = []


func before_test() -> void:
	_on_title[0] = false
	_resets.clear()
	IdleWatch.title_check = func() -> bool: return _on_title[0]
	IdleWatch.reset_target = func() -> void: _resets.append(true)
	_touch()


func after_test() -> void:
	IdleWatch.title_check = Callable()
	IdleWatch.reset_target = Callable()
	_touch()
	Config.reset_to_defaults()
	GameState.player_name = ""
	GameState.difficulty = GameState.Difficulty.MEDIUM
	Audio.reset_to_defaults()


func _touch() -> void:
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	IdleWatch._input(touch)


func test_the_defaults_are_90_seconds_with_a_12_second_warning() -> void:
	assert_float(IdleWatch.idle_seconds()).is_equal(IdleWatch.IDLE_SECONDS)
	assert_float(IdleWatch.warning_seconds()).is_equal(IdleWatch.WARNING_SECONDS)
	assert_float(Config.default_of("timing", "idle_seconds")).is_equal(90.0)
	assert_float(Config.default_of("timing", "idle_warning_seconds")).is_equal(12.0)


func test_the_warning_shows_before_the_reset_and_a_touch_hides_it() -> void:
	IdleWatch._process(IdleWatch.idle_seconds() - IdleWatch.warning_seconds() - 1.0)
	assert_bool(IdleWatch.is_warning_shown()).is_false()
	IdleWatch._process(2.0)
	assert_bool(IdleWatch.is_warning_shown()).is_true()
	_touch()
	assert_bool(IdleWatch.is_warning_shown()).is_false()
	assert_float(IdleWatch.idle_time()).is_equal(0.0)
	assert_array(_resets).is_empty()


func test_the_reset_clears_the_visitor() -> void:
	GameState.player_name = "MAYA"
	GameState.difficulty = GameState.Difficulty.HARD
	Audio.set_muted(true)
	IdleWatch._process(IdleWatch.idle_seconds() + 0.1)
	assert_array(_resets).has_size(1)
	assert_str(GameState.player_name).is_empty()
	assert_int(GameState.difficulty).is_equal(GameState.Difficulty.MEDIUM)
	assert_bool(Audio.is_muted()).is_false()
	assert_bool(IdleWatch.is_warning_shown()).is_false()


func test_staff_set_the_idle_time_and_the_warning_stays_inside_it() -> void:
	Config.set_value("timing", "idle_seconds", 30.0)
	IdleWatch._process(29.0)
	assert_array(_resets).is_empty()
	IdleWatch._process(1.5)
	assert_array(_resets).has_size(1)
	Config.set_value("timing", "idle_warning_seconds", 30.0)
	assert_float(IdleWatch.warning_seconds()).is_equal(29.0)


func test_on_the_title_it_resets_quietly_once_per_idle_spell() -> void:
	_on_title[0] = true
	GameState.player_name = "MAYA"
	GameState.difficulty = GameState.Difficulty.HARD
	Audio.set_volume_fraction("Music", 0.2)
	IdleWatch._process(IdleWatch.idle_seconds() - 1.0)
	assert_str(GameState.player_name).is_equal("MAYA")
	IdleWatch._process(1.5)
	# No card and no scene change: just the visitor's choices and name gone.
	assert_array(_resets).is_empty()
	assert_bool(IdleWatch.is_warning_shown()).is_false()
	assert_str(GameState.player_name).is_empty()
	assert_int(GameState.difficulty).is_equal(GameState.Difficulty.MEDIUM)
	assert_float(Audio.volume_fraction("Music")).is_equal_approx(1.0, 0.01)
	# Once: a name set afterwards (nobody touched) stays until the next touch.
	GameState.player_name = "LATER"
	IdleWatch._process(IdleWatch.idle_seconds() * 2.0)
	assert_str(GameState.player_name).is_equal("LATER")
	_touch()
	IdleWatch._process(IdleWatch.idle_seconds() + 0.1)
	assert_str(GameState.player_name).is_empty()


func test_the_title_closes_its_settings_and_forgets_the_name_on_an_idle_reset() -> void:
	GameState.player_name = "MAYA"
	var title: Control = auto_free(load("res://scenes/Title.tscn").instantiate())
	add_child(title)
	var settings: Control = title.get_node("SettingsPanel")
	settings.open()
	assert_str(title.get_node("Layout/Column/Menu/SignInButton").text).contains("MAYA")
	GameState.player_name = ""
	title.on_idle_reset()
	assert_bool(settings.visible).is_false()
	assert_str(title.get_node("Layout/Column/Menu/SignInButton").text).is_equal(TitleScript.SIGN_IN_TEXT)
