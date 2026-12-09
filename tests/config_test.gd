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
	if FileAccess.file_exists(FILE):
		DirAccess.remove_absolute(FILE)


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
