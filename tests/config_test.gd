# gdUnit4 test suite for the kiosk's settings (tracker ticket 18).
#
# `Config` is the one place the reading times live, and staff can override it
# with a file. What goes wrong is quiet: a typo in a staff file, a value that
# would lock a child out of LET'S GO for an hour, a string where a number
# belongs. None of those may stop the kiosk, and none may reach a screen as-is.
extends GdUnitTestSuite

const CONFIG := "res://autoload/Config.gd"
const FILE := "user://config_test.cfg"


func after_test() -> void:
	# The file and the previous copy SafeFile keeps beside it.
	for one in [FILE, FILE + SafeFile.BACKUP_SUFFIX]:
		if FileAccess.file_exists(one):
			DirAccess.remove_absolute(one)


## A fresh Config, so these tests never touch the live autoload.
func _config() -> Node:
	var config: Node = auto_free(load(CONFIG).new())
	config.reset_to_defaults()
	return config


func _write(text: String) -> void:
	var file := FileAccess.open(FILE, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_the_defaults_are_the_agreed_reading_times() -> void:
	var config := _config()
	assert_float(config.get_float("timing", "briefing_min_read_seconds")).is_equal(3.0)
	assert_float(config.get_float("timing", "quiz_min_read_seconds")).is_equal(3.0)
	assert_float(config.get_float("timing", "briefing_auto_advance_seconds")).is_equal(0.0)
	assert_float(config.get_float("timing", "quiz_auto_advance_seconds")).is_equal(0.0)
	assert_int(config.get_int("timing", "briefing_countdown_seconds")).is_equal(5)
	assert_int(config.get_int("timing", "quiz_countdown_seconds")).is_equal(3)
	# Off: the quiz draws at random unless a dev asks for a seed.
	assert_int(config.get_int("testing", "quiz_seed")).is_equal(0)


func test_a_dev_seed_can_be_set_and_turned_off() -> void:
	var config := _config()
	config.set_value("testing", "quiz_seed", 42)
	assert_int(config.get_int("testing", "quiz_seed")).is_equal(42)
	config.set_value("testing", "quiz_seed", 0)
	assert_int(config.get_int("testing", "quiz_seed")).is_equal(0)


func test_every_setting_is_documented_and_its_default_in_range() -> void:
	var config := _config()
	for section in config.DEFAULTS:
		for key in config.DEFAULTS[section]:
			var spec: Dictionary = config.DEFAULTS[section][key]
			assert_str(spec.get("doc", "")).override_failure_message(
				"[%s] %s has no doc line" % [section, key]).is_not_empty()
			var value := float(spec["default"])
			var in_range: bool = value >= float(spec["min"]) and value <= float(spec["max"])
			var off: bool = spec.get("off", false) and value == 0.0
			assert_bool(in_range or off).override_failure_message(
				"[%s] %s defaults outside its own range" % [section, key]).is_true()


func test_a_staff_file_overrides_the_defaults() -> void:
	_write("[timing]\nquiz_min_read_seconds=6.5\nquiz_countdown_seconds=2\n")
	var config := _config()
	assert_bool(config.load_from(FILE)).is_true()
	assert_float(config.get_float("timing", "quiz_min_read_seconds")).is_equal(6.5)
	assert_int(config.get_int("timing", "quiz_countdown_seconds")).is_equal(2)
	# Untouched keys keep their defaults.
	assert_float(config.get_float("timing", "briefing_min_read_seconds")).is_equal(3.0)


func test_out_of_range_values_are_clamped() -> void:
	_write("[timing]\nquiz_min_read_seconds=3600\nbriefing_countdown_seconds=-4\n"
		+ "quiz_auto_advance_seconds=2\n")
	var config := _config()
	config.load_from(FILE)
	assert_float(config.get_float("timing", "quiz_min_read_seconds")).is_equal(30.0)
	assert_int(config.get_int("timing", "briefing_countdown_seconds")).is_equal(0)
	# Not zero, so not "off": the shortest auto-advance there is.
	assert_float(config.get_float("timing", "quiz_auto_advance_seconds")).is_equal(10.0)


func test_zero_turns_auto_advance_off() -> void:
	var config := _config()
	config.set_value("timing", "quiz_auto_advance_seconds", 45)
	assert_float(config.get_float("timing", "quiz_auto_advance_seconds")).is_equal(45.0)
	config.set_value("timing", "quiz_auto_advance_seconds", 0)
	assert_float(config.get_float("timing", "quiz_auto_advance_seconds")).is_equal(0.0)


func test_unknown_keys_and_wrong_types_are_ignored() -> void:
	_write("[timing]\nquiz_min_read_secs=9\nquiz_countdown_seconds=\"lots\"\n[sound]\nloud=1\n")
	var config := _config()
	assert_bool(config.load_from(FILE)).is_true()
	assert_int(config.get_int("timing", "quiz_countdown_seconds")).is_equal(3)
	assert_float(config.get_float("timing", "quiz_min_read_seconds")).is_equal(3.0)
	assert_bool(config.set_value("timing", "no_such_key", 1)).is_false()


func test_an_unreadable_file_keeps_the_defaults() -> void:
	var config := _config()
	assert_bool(config.load_from("user://does_not_exist.cfg")).is_false()
	assert_float(config.get_float("timing", "quiz_min_read_seconds")).is_equal(3.0)


func test_integer_settings_stay_integers() -> void:
	# A countdown that reads "3.0" on the button would look like a bug.
	var config := _config()
	config.set_value("timing", "quiz_countdown_seconds", 2.6)
	assert_int(typeof(config._values["timing"]["quiz_countdown_seconds"])).is_equal(TYPE_INT)
	assert_int(config.get_int("timing", "quiz_countdown_seconds")).is_equal(3)


func test_reset_puts_every_value_back() -> void:
	var config := _config()
	config.set_value("timing", "briefing_min_read_seconds", 12)
	config.reset_to_defaults()
	assert_float(config.get_float("timing", "briefing_min_read_seconds")).is_equal(3.0)


func test_the_live_autoload_runs_on_the_defaults_here() -> void:
	# The suite assumes no staff file on the test machine.
	assert_bool(FileAccess.file_exists(Config.OVERRIDE_PATH)).is_false()
	assert_float(Config.get_float("timing", "quiz_min_read_seconds")).is_equal(3.0)


# ---- Venue readability (ticket 13) -------------------------------------------

func test_the_display_defaults_are_the_bright_venue_preset() -> void:
	# Judged under a simulated 30 % glare veil; staff tune them on site.
	var config := _config()
	assert_float(config.get_float("display", "brightness")).is_equal(1.0)
	assert_float(config.get_float("display", "contrast")).is_equal(1.12)
	assert_float(config.get_float("display", "saturation")).is_equal(1.2)
	assert_float(config.get_float("display", "shadow_lift")).is_equal(0.85)
	assert_float(config.get_float("display", "alien_rim")).is_equal(0.8)
	assert_float(config.get_float("display", "hud_backing")).is_equal(0.7)
	assert_float(config.get_float("display", "alien_glow")).is_equal(0.0)
	assert_float(config.get_float("aliens", "scale")).is_equal(1.0)
	assert_float(config.get_float("aliens", "hitbox_scale")).is_equal(1.25)
	assert_float(config.get_float("aliens", "aim_assist_degrees")).is_equal(8.0)
	assert_int(config.get_int("testing", "show_hitboxes")).is_equal(0)
	# Ticket 40-42: today's battle by default (one wave, x1, 60 s).
	assert_int(config.get_int("waves", "waves_per_scene")).is_equal(1)
	assert_float(config.get_float("waves", "alien_speed")).is_equal(1.0)
	assert_float(config.get_float("waves", "time_limit_seconds")).is_equal(60.0)
	assert_float(config.get_float("difficulty", "easy_scale")).is_equal(0.8)
	assert_float(config.get_float("difficulty", "hard_scale")).is_equal(1.2)
	assert_float(config.get_float("timing", "staff_hold_seconds")).is_equal(5.0)
	assert_float(config.default_of("display", "contrast")).is_equal(1.12)


func test_a_change_is_announced_once_and_only_when_it_is_real() -> void:
	var config := _config()
	var seen: Array[String] = []
	config.changed.connect(func(section: String, key: String) -> void: seen.append("%s/%s" % [section, key]))
	config.set_value("display", "brightness", 1.3)
	config.set_value("display", "brightness", 1.3)
	assert_array(seen).is_equal(["display/brightness"])
	config.reset_to_defaults()
	assert_array(seen).is_equal(["display/brightness", "display/brightness"])


func test_a_saved_section_loads_back_and_the_rest_of_the_file_survives() -> void:
	_write("[timing]\nquiz_min_read_seconds=5.0\n")
	var config := _config()
	config.set_value("display", "brightness", 1.3)
	config.set_value("display", "alien_rim", 0.0)
	assert_bool(config.save_section("display", FILE)).is_true()

	var again := _config()
	assert_bool(again.load_from(FILE)).is_true()
	assert_float(again.get_float("display", "brightness")).is_equal(1.3)
	assert_float(again.get_float("display", "alien_rim")).is_equal(0.0)
	# What staff had written by hand in another section is still there.
	assert_float(again.get_float("timing", "quiz_min_read_seconds")).is_equal(5.0)


func test_a_save_that_cannot_be_written_says_so_and_never_stops() -> void:
	var config := _config()
	config.set_value("display", "brightness", 1.3)
	assert_bool(config.save_section("display", "user://no_such_folder/deeper/game.cfg")).is_false()
	# The value stays live for the rest of the session.
	assert_float(config.get_float("display", "brightness")).is_equal(1.3)


func test_an_unreadable_file_is_kept_aside_not_dropped_when_saving() -> void:
	_write("[display\nthis is not a config file")
	var config := _config()
	assert_bool(config.save_section("display", FILE)).is_true()
	var root := ProjectSettings.globalize_path(FILE).get_base_dir()
	var kept := Array(DirAccess.get_files_at(root)).filter(
			func(n: String) -> bool: return n.begins_with("config_test.cfg.corrupt-"))
	assert_int(kept.size()).is_equal(1)
	assert_str(FileAccess.get_file_as_string(root.path_join(kept[0]))).contains("this is not a config file")
	for name in kept:
		DirAccess.remove_absolute(root.path_join(name))
