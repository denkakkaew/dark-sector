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
const TitleScript := preload("res://scripts/Title.gd")
const DisplayCalibrationScript := preload("res://scripts/DisplayCalibration.gd")


func after_test() -> void:
	Config.reset_to_defaults()
	# The file and the previous copy SafeFile keeps beside it.
	for one in [FILE, FILE + SafeFile.BACKUP_SUFFIX]:
		if FileAccess.file_exists(one):
			DirAccess.remove_absolute(one)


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


# ---- The data tab and the title's warning mark (tickets 47-49) ------------------

const BOARD_DIR := "user://test_staff_board"
var _board_state := {}
var _now := ["2026-12-10T09:00:00"]


## Point the real Leaderboard at a throwaway folder for one test.
func _use_test_board() -> void:
	_board_state = {
		"file_path": Leaderboard.file_path, "backup_dir": Leaderboard.backup_dir,
		"audit_path": Leaderboard.audit_path,
		"clock": Leaderboard.clock, "entries": Leaderboard.entries.duplicate(),
		"last_saved_at": Leaderboard.last_saved_at,
	}
	_wipe_board_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BOARD_DIR))
	Leaderboard.file_path = BOARD_DIR + "/leaderboard.json"
	Leaderboard.backup_dir = BOARD_DIR + "/backups"
	Leaderboard.audit_path = BOARD_DIR + "/audit.csv"
	Leaderboard.clock = func() -> String: return _now[0]
	Leaderboard.entries = []
	_now[0] = "2026-12-10T09:00:00"


func _put_back_board() -> void:
	for key in _board_state:
		Leaderboard.set(key, _board_state[key])
	Leaderboard.storage_problem = ""
	Leaderboard.load_notice = ""
	Leaderboard.forget_last_run()
	_wipe_board_dir()


func _wipe_board_dir() -> void:
	var root := ProjectSettings.globalize_path(BOARD_DIR)
	for folder in [root.path_join("backups"), root]:
		if DirAccess.dir_exists_absolute(folder):
			for name in DirAccess.get_files_at(folder):
				DirAccess.remove_absolute(folder.path_join(name))
			DirAccess.remove_absolute(folder)


func _run(name: String, score: int) -> Dictionary:
	return {"name": name, "score": score, "scene_reached": 4, "quiz_correct": 4, "quiz_total": 4, "time": 120.0, "won": true}


func test_the_data_tab_shows_the_board_and_its_backups() -> void:
	_use_test_board()
	Leaderboard.record(_run("NOVA", 12300))
	var screen := _screen()
	assert_bool(screen.get_node("Controls/Box/Data").visible).is_false()
	screen.show_section("leaderboard")
	assert_bool(screen.get_node("Controls/Box/Data").visible).is_true()
	assert_bool(screen.get_node("Controls/Box/Readout").visible).is_false()
	var status: String = screen.data_status_text()
	assert_str(status).contains("1 / 1000")
	assert_str(status).contains("2026-12-10 09:00:00")
	assert_str(status).contains("สำรองไว้ 1 ชุด")
	assert_str(screen.data_problem_text()).is_empty()
	_now[0] = "2026-12-10T09:30:00"
	screen.backup_now()
	assert_int(Leaderboard.backups().size()).is_equal(2)
	_put_back_board()


func test_restore_needs_two_taps() -> void:
	_use_test_board()
	Leaderboard.record(_run("NOVA", 12300))  # the day's backup: NOVA only
	Leaderboard.record(_run("ARIA", 9850))
	var screen := _screen()
	screen.show_section("leaderboard")
	_now[0] = "2026-12-10T10:00:00"
	screen.press_restore()
	assert_bool(screen.is_restore_armed()).is_true()
	assert_int(Leaderboard.entries.size()).is_equal(2)
	# Left alone, it disarms.
	screen._process(screen.RESTORE_CONFIRM_SECONDS + 0.1)
	assert_bool(screen.is_restore_armed()).is_false()
	screen.press_restore()
	screen.press_restore()
	assert_int(Leaderboard.entries.size()).is_equal(1)
	_put_back_board()


func test_a_storage_problem_shows_on_the_tab_and_on_the_title() -> void:
	_use_test_board()
	var title := _title()
	var mark: TextureRect = title.get_node("StorageWarning")
	assert_bool(mark.visible).is_false()
	assert_int(mark.mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)
	SafeFile.space_left_override = func(_folder: String) -> int: return 0
	Leaderboard.record(_run("NOVA", 12300))
	SafeFile.space_left_override = Callable()
	assert_bool(mark.visible).is_true()
	assert_str(DisplayCalibrationScript.data_problem_text()).contains("ดิสก์เต็ม")
	# The next good save clears it.
	Leaderboard.record(_run("ARIA", 100))
	assert_bool(mark.visible).is_false()
	_put_back_board()


func test_a_recovered_board_is_acknowledged_by_staff() -> void:
	_use_test_board()
	Leaderboard.load_notice = "กู้คะแนนคืนจาก leaderboard.json.bak"
	var screen := _screen()
	screen.show_section("leaderboard")
	assert_bool(screen.get_node("Controls/Box/Data/Actions/AcknowledgeButton").visible).is_true()
	assert_bool(TitleScript.storage_needs_attention()).is_true()
	screen.acknowledge()
	assert_bool(TitleScript.storage_needs_attention()).is_false()
	assert_bool(screen.get_node("Controls/Box/Data/Actions/AcknowledgeButton").visible).is_false()
	_put_back_board()


func test_the_version_stamp_reads_the_project_version() -> void:
	var title := _title()
	assert_str(title.get_node("Version").text).is_equal("v" + str(ProjectSettings.get_setting("application/config/version")))
	assert_str(str(ProjectSettings.get_setting("application/config/version"))).is_not_empty()


func test_the_data_tab_opens_board_management_and_comes_back_to_it() -> void:
	var screen := _screen()
	var opened := []
	screen.manage_target = func() -> void: opened.append(true)
	screen.show_section("leaderboard")
	assert_bool(screen.get_node("Controls/Box/Data/Actions/ManageButton").visible).is_true()
	screen.manage_board()
	assert_array(opened).has_size(1)
	# Back from it, the staff screen opens on the data tab.
	SceneRouter.calibration_tab = "leaderboard"
	var again := _screen()
	assert_str(again.section).is_equal("leaderboard")
	assert_str(SceneRouter.calibration_tab).is_empty()


func test_the_system_tab_closes_the_game_only_on_a_second_tap() -> void:
	var screen := _screen()
	var closes := []
	screen.close_target = func() -> bool:
		closes.append(true)
		return true
	screen.show_section("kiosk")
	assert_bool(screen.get_node("Controls/Box/System").visible).is_true()
	assert_bool(screen.get_node("Controls/Box/Data").visible).is_false()
	assert_str(screen.get_node("Controls/Box/System/Lines").text).contains(load("res://scripts/Title.gd").version_text())
	screen.press_close()
	assert_bool(screen.is_close_armed()).is_true()
	assert_array(closes).is_empty()
	# Left alone, it disarms.
	screen._process(screen.CLOSE_CONFIRM_SECONDS + 0.1)
	assert_bool(screen.is_close_armed()).is_false()
	# Armed with unsaved changes, it says they will be lost.
	screen.set_setting("music_level", 0.6)
	screen.press_close()
	assert_str(screen.get_node("Controls/Box/System/Result").text).contains("ค่าที่ยังไม่ได้บันทึกจะหายไป")
	screen.press_close()
	assert_array(closes).has_size(1)
	assert_bool(screen.is_close_armed()).is_false()


func test_a_close_that_fails_says_why() -> void:
	var screen := _screen()
	screen.close_target = func() -> bool:
		Kiosk.last_problem = "ปิดเกมไม่ได้: ทดสอบ"
		return false
	screen.show_section("kiosk")
	screen.press_close()
	screen.press_close()
	assert_str(screen.get_node("Controls/Box/System/Result").text).is_equal("ปิดเกมไม่ได้: ทดสอบ")
	Kiosk.last_problem = ""


func test_the_system_tab_shows_levels_and_switches_in_words() -> void:
	var screen := _screen()
	screen.show_section("kiosk")
	assert_str(screen._value_labels["music_level"].text).is_equal("100%")
	assert_str(screen._value_labels["hide_cursor"].text).is_equal("เปิด")
	screen.set_setting("hide_cursor", 0.0)
	assert_str(screen._value_labels["hide_cursor"].text).is_equal("ปิด")
	assert_bool(screen.get_node("Controls/Box/Tabs").get_child_count() == 10).is_true()
