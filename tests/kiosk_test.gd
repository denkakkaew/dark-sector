# gdUnit4 tests for the kiosk lockdown, the staff exit and the venue volume
# (tickets 55, 56, 58), and the freeze heartbeat and recovery note (ticket 61).
#
# The Kiosk autoload's hooks are swapped for each test, so nothing touches the
# real window, the mouse or quits the test run.
extends GdUnitTestSuite

const FLAG := "user://test_staff_exit.flag"
const BEAT := "user://test_heartbeat"
const RECOVERED := "user://test_recovered.txt"
const LAUNCHER_LOG := "user://test_launcher.log"

var _hooks := {}
var _modes: Array = []
var _mouse: Array = []
var _quits: Array = []
var _window_mode := [DisplayServer.WINDOW_MODE_WINDOWED]
var _release := [true]


func before_test() -> void:
	for key in ["flag_path", "is_release", "get_window_mode", "set_window_mode", "set_mouse_mode", "quit_target",
			"heartbeat_path", "recovered_path", "launcher_log_path"]:
		_hooks[key] = Kiosk.get(key)
	_modes.clear()
	_mouse.clear()
	_quits.clear()
	_window_mode[0] = DisplayServer.WINDOW_MODE_WINDOWED
	_release[0] = true
	Kiosk.flag_path = FLAG
	Kiosk.heartbeat_path = BEAT
	Kiosk.recovered_path = RECOVERED
	Kiosk.launcher_log_path = LAUNCHER_LOG
	Kiosk.is_release = func() -> bool: return _release[0]
	Kiosk.get_window_mode = func() -> int: return _window_mode[0]
	Kiosk.set_window_mode = func(mode: int) -> void: _modes.append(mode)
	Kiosk.set_mouse_mode = func(mode: int) -> void: _mouse.append(mode)
	Kiosk.quit_target = func() -> void: _quits.append(true)


func after_test() -> void:
	Config.reset_to_defaults()
	for key in _hooks:
		Kiosk.set(key, _hooks[key])
	Kiosk.last_problem = ""
	SafeFile.space_left_override = Callable()
	Kiosk.last_recovery = {}
	for path in [FLAG, FLAG + SafeFile.BACKUP_SUFFIX, FLAG + SafeFile.TEMP_SUFFIX, BEAT, RECOVERED, LAUNCHER_LOG]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	Audio.reset_to_defaults()
	Kiosk.apply_cursor()


func test_the_pointer_is_hidden_only_in_a_release_build_with_the_switch_on() -> void:
	Kiosk.apply_cursor()
	assert_int(_mouse.back()).is_equal(Input.MOUSE_MODE_HIDDEN)
	Config.set_value("kiosk", "hide_cursor", 0)  # follows the setting live
	assert_int(_mouse.back()).is_equal(Input.MOUSE_MODE_VISIBLE)
	Config.set_value("kiosk", "hide_cursor", 1)
	assert_int(_mouse.back()).is_equal(Input.MOUSE_MODE_HIDDEN)
	_release[0] = false
	Kiosk.apply_cursor()
	assert_int(_mouse.back()).is_equal(Input.MOUSE_MODE_VISIBLE)


func test_only_a_windows_release_build_locks_down() -> void:
	# The web build is a release build too, and a browser visitor needs the
	# pointer to click; a debug build is a developer's.
	assert_bool(Kiosk.locks_down(false, false)).is_true()
	assert_bool(Kiosk.locks_down(false, true)).is_false()
	assert_bool(Kiosk.locks_down(true, false)).is_false()
	assert_bool(Kiosk.locks_down(true, true)).is_false()


func test_a_window_or_minimised_game_goes_back_to_full_screen() -> void:
	for mode in [DisplayServer.WINDOW_MODE_WINDOWED, DisplayServer.WINDOW_MODE_MINIMIZED, DisplayServer.WINDOW_MODE_MAXIMIZED]:
		_window_mode[0] = mode
		assert_bool(Kiosk.keep_fullscreen()).is_true()
		assert_int(_modes.back()).is_equal(Kiosk.fullscreen_mode)
	_modes.clear()
	_window_mode[0] = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	assert_bool(Kiosk.keep_fullscreen()).is_false()
	_window_mode[0] = DisplayServer.WINDOW_MODE_WINDOWED
	Config.set_value("kiosk", "keep_fullscreen", 0)
	assert_bool(Kiosk.keep_fullscreen()).is_false()
	Config.set_value("kiosk", "keep_fullscreen", 1)  # turning it on applies at once
	assert_int(_modes.size()).is_equal(1)
	_release[0] = false  # a developer's window is left alone
	assert_bool(Kiosk.keep_fullscreen()).is_false()
	assert_int(_modes.size()).is_equal(1)


func test_staff_exit_leaves_the_flag_for_the_launcher_then_quits() -> void:
	assert_bool(Kiosk.staff_exit()).is_true()
	assert_bool(FileAccess.file_exists(FLAG)).is_true()
	assert_array(_quits).has_size(1)
	assert_str(Kiosk.last_problem).is_empty()


func test_staff_exit_stays_open_when_the_flag_cannot_be_written() -> void:
	SafeFile.space_left_override = func(_folder: String) -> int: return 0
	assert_bool(Kiosk.staff_exit()).is_false()
	assert_array(_quits).is_empty()
	assert_bool(FileAccess.file_exists(FLAG)).is_false()
	assert_str(Kiosk.last_problem).starts_with("ปิดเกมไม่ได้")


func test_the_venue_level_is_the_ceiling_for_visitors() -> void:
	var music := AudioServer.get_bus_index("Music")
	Audio.reset_to_defaults()
	var tuned := AudioServer.get_bus_volume_db(music)
	Config.set_value("kiosk", "music_level", 0.5)  # live, from the staff screen
	assert_float(AudioServer.get_bus_volume_db(music)).is_equal_approx(tuned + linear_to_db(0.5), 0.01)
	Audio.set_volume_fraction("Music", 0.5)  # a visitor turns it down from there
	assert_float(Audio.effective_fraction("Music")).is_equal_approx(0.25, 0.001)
	assert_float(AudioServer.get_bus_volume_db(music)).is_equal_approx(tuned + linear_to_db(0.25), 0.01)
	Audio.set_volume_fraction("Music", 3.0)  # and never above it
	assert_float(AudioServer.get_bus_volume_db(music)).is_equal_approx(tuned + linear_to_db(0.5), 0.01)
	Audio.set_volume_fraction("Music", 0.2)
	Audio.reset_to_defaults()  # the idle reset: back to the venue level, not the mix
	assert_float(AudioServer.get_bus_volume_db(music)).is_equal_approx(tuned + linear_to_db(0.5), 0.01)
	Config.set_value("kiosk", "music_level", 0.0)
	assert_bool(AudioServer.is_bus_mute(music)).is_true()
	Config.reset_to_defaults()
	assert_bool(AudioServer.is_bus_mute(music)).is_false()
	assert_float(AudioServer.get_bus_volume_db(music)).is_equal_approx(tuned, 0.01)


func test_effects_follow_their_own_venue_level() -> void:
	var sfx := AudioServer.get_bus_index("SFX")
	Audio.reset_to_defaults()
	var tuned := AudioServer.get_bus_volume_db(sfx)
	Config.set_value("kiosk", "effects_level", 0.8)
	assert_float(AudioServer.get_bus_volume_db(sfx)).is_equal_approx(tuned + linear_to_db(0.8), 0.01)
	assert_float(Audio.venue_level("Music")).is_equal_approx(1.0, 0.001)


func test_every_when_it_applies_tag_is_one_the_staff_screen_knows() -> void:
	var screen_script := load("res://scripts/DisplayCalibration.gd")
	for section in Config.DEFAULTS:
		for key in Config.DEFAULTS[section]:
			var spec: Dictionary = Config.DEFAULTS[section][key]
			if spec.has("applies"):
				assert_bool(screen_script.APPLIES_TEXT.has(spec["applies"])) \
					.override_failure_message("%s/%s: unknown applies '%s'" % [section, key, spec["applies"]]).is_true()
			if spec.get("toggle", false):
				assert_bool(spec["min"] == 0 and spec["max"] == 1 and typeof(spec["default"]) == TYPE_INT).is_true()
	# What waits for the next game says so on its row.
	assert_str(screen_script.key_line("waves", "alien_count")).starts_with("มีผลเกมถัดไป")
	assert_str(screen_script.key_line("display", "brightness")).is_equal("brightness")


func test_the_launcher_and_the_game_agree_on_the_flag() -> void:
	var launcher := FileAccess.get_file_as_string("res://deploy/kiosk/DarkSectorKiosk.ps1")
	assert_str(launcher).contains('"staff_exit.flag"')
	assert_str(Kiosk.FLAG_PATH.get_file()).is_equal("staff_exit.flag")
	# Windows PowerShell 5.1 reads a script without a BOM as ANSI: keep them ASCII.
	for path in ["res://deploy/kiosk/DarkSectorKiosk.ps1", "res://deploy/kiosk/setup-kiosk.ps1", "res://deploy/install.ps1"]:
		var text := FileAccess.get_file_as_string(path)
		assert_bool(text.is_empty()).override_failure_message("%s missing" % path).is_false()
		for i in text.length():
			if text.unicode_at(i) > 127:
				fail("%s has a non-ASCII character at %d" % [path, i])
				break


# ---- Ticket 61: heartbeat, recovery note, simulated failures -----------------

func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_a_release_build_writes_a_heartbeat_naming_the_screen() -> void:
	assert_bool(Kiosk.beat()).is_true()
	var text := FileAccess.get_file_as_string(BEAT)
	assert_str(text).contains("time=")
	assert_str(text).contains("scene=")
	assert_str(text).contains("mission=")
	# Every HEARTBEAT_SECONDS from _process, which runs while paused too.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(BEAT))
	Kiosk._process(Kiosk.HEARTBEAT_SECONDS + 0.1)
	assert_bool(FileAccess.file_exists(BEAT)).is_true()
	assert_int(Kiosk.process_mode).is_equal(Node.PROCESS_MODE_ALWAYS)
	# A developer's build writes none.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(BEAT))
	_release[0] = false
	assert_bool(Kiosk.beat()).is_false()
	assert_bool(FileAccess.file_exists(BEAT)).is_false()


func test_the_launchers_note_is_read_shown_and_acknowledged() -> void:
	var TitleScript := load("res://scripts/Title.gd")
	Kiosk.read_recovery()
	assert_bool(Kiosk.has_recovery()).is_false()
	assert_bool(TitleScript.needs_attention()).is_false()
	_write(RECOVERED, "time=2026-12-10 14:02:11\ncause=frozen\ncode=frozen\nseconds=31\nscene=Game\nmission=3\n")
	Kiosk.read_recovery()
	assert_bool(Kiosk.has_recovery()).is_true()
	assert_bool(TitleScript.needs_attention()).is_true()
	var text := Kiosk.recovery_text()
	assert_str(text).contains("14:02:11")
	assert_str(text).contains("ค้าง")
	assert_str(text).contains("31")
	assert_str(text).contains("Game ภารกิจที่ 3")
	Kiosk.acknowledge_recovery()
	assert_bool(Kiosk.has_recovery()).is_false()
	assert_bool(FileAccess.file_exists(RECOVERED)).is_false()
	assert_bool(TitleScript.needs_attention()).is_false()


func test_each_cause_reads_as_its_own_reason() -> void:
	Kiosk.last_recovery = {"cause": "exit", "code": "-1073741819", "time": "t"}
	assert_str(Kiosk.recovery_text()).contains("ปิดตัวเอง (รหัส -1073741819)")
	Kiosk.last_recovery = {"cause": "exit", "code": "0", "time": "t"}
	assert_str(Kiosk.recovery_text()).contains("ไม่ได้กดปุ่มปิดเกม")
	Kiosk.last_recovery = {"cause": "start_failed", "time": "t"}
	assert_str(Kiosk.recovery_text()).contains("เปิดเกมไม่สำเร็จ")
	# A note the launcher couldn't finish still counts as one.
	_write(RECOVERED, "garbage")
	Kiosk.read_recovery()
	assert_bool(Kiosk.has_recovery()).is_true()
	assert_str(Kiosk.recovery_text()).contains("ไม่ทราบสาเหตุ")


func test_restarts_in_the_last_day_are_counted_from_the_launcher_log() -> void:
	assert_int(Kiosk.restarts_in_last_day()).is_equal(0)
	var now := Time.get_unix_time_from_datetime_string(Time.get_datetime_string_from_system())
	var recent := Time.get_datetime_string_from_unix_time(now - 3600, true)
	var old := Time.get_datetime_string_from_unix_time(now - 2 * 86400, true)
	_write(LAUNCHER_LOG, "\n".join(PackedStringArray([
		"%s  Starting the game (start 1)." % recent,
		"%s  Frozen: no heartbeat for 31 s (scene=Game). Ending the game." % recent,
		"%s  The game exited (code frozen) after 95 s without the staff button; starting it again." % recent,
		"%s  The game exited (code 1) after 5 s without the staff button; starting it again." % old,
	])))
	assert_int(Kiosk.restarts_in_last_day()).is_equal(1)


func test_simulated_failures_are_read_from_the_command_line_only() -> void:
	assert_dict(Kiosk.parse_simulation(PackedStringArray())).is_empty()
	assert_dict(Kiosk.parse_simulation(PackedStringArray(["--simulate-freeze=20"]))).is_equal({"freeze": 20.0})
	assert_dict(Kiosk.parse_simulation(PackedStringArray(["--other", "--simulate-crash=5"]))).is_equal({"crash": 5.0})
	assert_dict(Kiosk.parse_simulation(PackedStringArray(["--simulate-freeze=soon"]))).is_empty()
	# This test run was started without one.
	assert_dict(Kiosk.simulate).is_empty()


func test_the_launcher_watches_the_heartbeat_and_setup_passes_the_limit() -> void:
	var launcher := FileAccess.get_file_as_string("res://deploy/kiosk/DarkSectorKiosk.ps1")
	assert_str(launcher).contains("[int]$HangSeconds = 30")
	assert_str(launcher).contains('"%s"' % Kiosk.HEARTBEAT_PATH.get_file())
	assert_str(launcher).contains('"%s"' % Kiosk.RECOVERED_PATH.get_file())
	# The log line the staff screen counts.
	assert_str(launcher).contains("starting it again")
	var setup := FileAccess.get_file_as_string("res://deploy/kiosk/setup-kiosk.ps1")
	assert_str(setup).contains("-HangSeconds $HangSeconds")
	assert_bool(ProjectSettings.get_setting("debug/file_logging/enable_file_logging.pc")).is_true()
