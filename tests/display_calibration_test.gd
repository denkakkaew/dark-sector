# gdUnit4 test suite for the staff display calibration screen (ticket 13).
#
# Staff tune the venue readability settings on it standing at the kiosk, so it
# has to do exactly three things right: a slider changes the picture at once,
# SAVE makes it stick across restarts, and anything short of SAVE (BACK, or the
# idle reset taking an abandoned screen back to the title) leaves the kiosk as
# it was. And it must be reachable by a long hold on the title's version stamp,
# but not by a tap.
extends GdUnitTestSuite

const FILE := "user://display_calibration_test.cfg"


func after_test() -> void:
	Config.reset_to_defaults()
	if FileAccess.file_exists(FILE):
		DirAccess.remove_absolute(FILE)


func _screen() -> Control:
	var screen: Control = auto_free(load("res://scenes/DisplayCalibration.tscn").instantiate())
	screen.save_path = FILE
	screen.exit_target = func() -> void: pass
	add_child(screen)
	return screen


func test_every_staff_setting_has_a_slider_on_some_tab() -> void:
	var screen := _screen()
	# Every game.cfg section but the developer-only seed.
	var sections: Array = Config.DEFAULTS.keys().filter(func(s): return s != "testing")
	assert_array(screen.SECTIONS.keys()).contains_exactly_in_any_order(sections)
	for section in screen.SECTIONS:
		assert_array(screen.SECTIONS[section]).contains_exactly_in_any_order(Config.DEFAULTS[section].keys())
		screen.show_section(section)
		for key in screen.SECTIONS[section]:
			var spec: Dictionary = Config.DEFAULTS[section][key]
			var slider: HSlider = screen.slider(key)
			assert_float(slider.max_value).is_equal(float(spec["max"]))
			assert_float(slider.min_value).is_less_equal(float(spec["min"]))


func test_the_alien_size_tab_sets_the_fleet_scale() -> void:
	var screen := _screen()
	screen.show_section("aliens")
	screen.slider("scale").value = 1.8
	assert_float(Config.get_float("aliens", "scale")).is_equal_approx(1.8, 0.001)


func test_a_never_setting_has_an_off_notch() -> void:
	var screen := _screen()
	screen.show_section("timing")
	var slider: HSlider = screen.slider("quiz_auto_advance_seconds")
	slider.value = 60.0
	assert_float(Config.get_float("timing", "quiz_auto_advance_seconds")).is_equal(60.0)
	slider.value = slider.min_value
	assert_float(Config.get_float("timing", "quiz_auto_advance_seconds")).is_equal(0.0)
	assert_str(screen._value_labels["quiz_auto_advance_seconds"].text).is_equal(screen.OFF_TEXT)


func test_a_countdown_moves_in_whole_seconds() -> void:
	var screen := _screen()
	screen.show_section("timing")
	assert_float(screen.slider("quiz_countdown_seconds").step).is_equal(1.0)
	screen.slider("quiz_countdown_seconds").value = 4.0
	assert_int(Config.get_int("timing", "quiz_countdown_seconds")).is_equal(4)


func test_leaving_unsaved_puts_every_tab_back() -> void:
	var screen := _screen()
	var before_scale := Config.get_float("aliens", "scale")
	var before_read := Config.get_float("timing", "quiz_min_read_seconds")
	screen.show_section("aliens")
	screen.slider("scale").value = 1.1
	screen.show_section("timing")
	screen.slider("quiz_min_read_seconds").value = 12.0
	screen.go_back()
	assert_float(Config.get_float("aliens", "scale")).is_equal(before_scale)
	assert_float(Config.get_float("timing", "quiz_min_read_seconds")).is_equal(before_read)


func test_a_slider_changes_the_setting_live() -> void:
	var screen := _screen()
	screen.slider("brightness").value = 1.3
	assert_float(Config.get_float("display", "brightness")).is_equal_approx(1.3, 0.001)
	# The grade is already showing it.
	var material: ShaderMaterial = Display.layer().get_node("Grade").material
	assert_float(material.get_shader_parameter("brightness")).is_equal_approx(1.3, 0.001)
	assert_str(screen.get_node("Controls/Box/Readout").text).contains("brightness=1.30")


func test_save_writes_the_section_and_keeps_it() -> void:
	var screen := _screen()
	screen.slider("contrast").value = 1.4
	assert_bool(screen.save()).is_true()
	assert_str(screen.get_node("Status").text).is_equal(screen.SAVED_TEXT)
	var file := ConfigFile.new()
	assert_int(file.load(FILE)).is_equal(OK)
	assert_float(file.get_value("display", "contrast")).is_equal_approx(1.4, 0.001)
	# Every tab's section goes into the file, not only the display one.
	for section in screen.SECTIONS:
		assert_bool(file.has_section(section)).is_true()
	# Saved is what leaving keeps.
	screen.go_back()
	assert_float(Config.get_float("display", "contrast")).is_equal_approx(1.4, 0.001)


func test_back_without_saving_puts_everything_back() -> void:
	var before := Config.get_float("display", "saturation")
	var screen := _screen()
	var left := []
	screen.exit_target = func() -> void: left.append(true)
	screen.slider("saturation").value = 0.6
	screen.go_back()
	assert_float(Config.get_float("display", "saturation")).is_equal(before)
	assert_array(left).has_size(1)


func test_an_abandoned_screen_freed_unsaved_puts_everything_back() -> void:
	# The idle reset changes scene; the screen goes without anyone pressing BACK.
	var before := Config.get_float("display", "alien_rim")
	var screen: Control = load("res://scenes/DisplayCalibration.tscn").instantiate()
	screen.save_path = FILE
	add_child(screen)
	screen.slider("alien_rim").value = 0.1
	screen.free()
	assert_float(Config.get_float("display", "alien_rim")).is_equal(before)
	assert_bool(FileAccess.file_exists(FILE)).is_false()


func test_venue_defaults_brings_back_the_shipped_preset() -> void:
	var screen := _screen()
	screen.slider("brightness").value = 0.8
	screen.slider("hud_backing").value = 0.0
	screen.use_defaults()
	for key in screen.KEYS:
		assert_float(Config.get_float("display", key)).is_equal_approx(float(Config.default_of("display", key)), 0.001)


func test_a_failed_save_says_so() -> void:
	var screen := _screen()
	screen.save_path = "user://no_such_folder/deeper/game.cfg"
	assert_bool(screen.save()).is_false()
	assert_str(screen.get_node("Status").text).is_equal(screen.FAILED_TEXT)


# ---- The way in --------------------------------------------------------------

func _title() -> Control:
	var title: Control = auto_free(load("res://scenes/Title.tscn").instantiate())
	add_child(title)
	return title


func test_a_long_hold_on_the_version_stamp_opens_it() -> void:
	var title := _title()
	var opened := []
	title.calibration_target = func() -> void: opened.append(true)
	assert_int(title.get_node("Version").mouse_filter).is_equal(Control.MOUSE_FILTER_STOP)
	var hold := Config.get_float("timing", "staff_hold_seconds")
	title.press_version()
	title._process(hold - 0.5)
	assert_array(opened).is_empty()
	title._process(1.0)
	assert_array(opened).has_size(1)


func test_a_tap_or_a_short_hold_does_nothing() -> void:
	var title := _title()
	var opened := []
	title.calibration_target = func() -> void: opened.append(true)
	var hold := Config.get_float("timing", "staff_hold_seconds")
	title.press_version()
	title._process(hold - 1.0)
	title.release_version()
	# Lifting starts it again from nothing.
	title.press_version()
	title._process(hold - 1.0)
	title.release_version()
	title._process(hold)
	assert_array(opened).is_empty()


func test_the_router_knows_the_screen() -> void:
	assert_bool(ResourceLoader.exists(SceneRouter.DISPLAY_CALIBRATION)).is_true()
	assert_str(FileAccess.get_file_as_string("res://scripts/Title.gd")) \
		.contains("SceneRouter.show_display_calibration")


func test_no_tab_runs_into_the_buttons() -> void:
	var screen := _screen()
	for section in screen.SECTIONS:
		screen.show_section(section)
		await get_tree().process_frame
		await get_tree().process_frame
		var panel: Rect2 = screen.get_node("Controls").get_global_rect()
		var buttons: Rect2 = screen.get_node("Buttons").get_global_rect()
		assert_bool(panel.intersects(buttons)) \
			.override_failure_message("the %s tab runs into the buttons" % section).is_false()
		assert_float(panel.end.y).is_less_equal(648.0)
