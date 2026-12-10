# gdUnit4 test suite for the session-timing log (ticket 40).
#
# Staff check the 2-3 minute target against real visits with it, so its times
# must be right per phase, one line per run, abandoned runs marked as such, and
# no child's name anywhere in the file.
extends GdUnitTestSuite

const FILE := "user://session_log_test.csv"

var _clock := [0]


func before_test() -> void:
	SessionLog.path = FILE
	SessionLog.now_ms = func() -> int: return _clock[0]
	_clock[0] = 0


func after_test() -> void:
	SessionLog.end_run("exited")
	# The file and the previous copy SafeFile keeps beside it.
	for one in [FILE, FILE + SafeFile.BACKUP_SUFFIX]:
		if FileAccess.file_exists(one):
			DirAccess.remove_absolute(one)
	SessionLog.path = SessionLog.PATH
	SessionLog.now_ms = Time.get_ticks_msec
	GameState.reset_campaign()
	GameState.player_name = ""


func _step(seconds: float) -> void:
	_clock[0] += int(seconds * 1000.0)


func _rows() -> Array:
	var out: Array = []
	for line in FileAccess.get_file_as_string(FILE).split("\n", false):
		if not line.begins_with("finished_at"):
			out.append(line.split(","))
	return out


func _column(name: String) -> int:
	return Array(SessionLog.HEADER.split(",")).find(name)


func test_a_run_is_timed_phase_by_phase_and_logged_once() -> void:
	GameState.player_name = "เด็กทดสอบ"
	SessionLog.begin_run()
	SessionLog.enter(SceneRouter.SIGN_IN); _step(10)
	GameState.scene_index = 1
	SessionLog.enter(SceneRouter.BRIEFING); _step(13)
	SessionLog.enter(SceneRouter.QUIZ); _step(14)
	SessionLog.enter(SceneRouter.GAME); _step(22)
	SessionLog.set_outcome("lost")
	SessionLog.enter(SceneRouter.RESULTS); _step(5)
	SessionLog.end_run("exited")
	var rows := _rows()
	assert_int(rows.size()).is_equal(1)
	var row: PackedStringArray = rows[0]
	assert_str(row[_column("outcome")]).is_equal("lost")
	assert_str(row[_column("scenes")]).is_equal("1")
	assert_float(float(row[_column("total_s")])).is_equal(64.0)
	assert_float(float(row[_column("signin_s")])).is_equal(10.0)
	assert_float(float(row[_column("s1_briefing_s")])).is_equal(13.0)
	assert_float(float(row[_column("s1_quiz_s")])).is_equal(14.0)
	assert_float(float(row[_column("s1_battle_s")])).is_equal(22.0)
	assert_float(float(row[_column("results_s")])).is_equal(5.0)
	assert_str(row[_column("s2_briefing_s")]).is_equal("")
	# No names, ever.
	assert_str(FileAccess.get_file_as_string(FILE)).not_contains("เด็กทดสอบ")


func test_an_abandoned_run_is_logged_as_such_and_a_visit_without_play_is_not() -> void:
	SessionLog.begin_run()
	SessionLog.enter(SceneRouter.SIGN_IN); _step(4)
	SessionLog.end_run("exited")
	assert_bool(FileAccess.file_exists(FILE)).is_false()
	SessionLog.begin_run()
	GameState.scene_index = 1
	SessionLog.enter(SceneRouter.BRIEFING); _step(30)
	SessionLog.end_run("idle")
	assert_str(_rows()[0][_column("outcome")]).is_equal("idle")


func test_the_staff_summary_is_the_last_run_and_the_median() -> void:
	for seconds in [200.0, 180.0, 220.0]:
		SessionLog.begin_run()
		GameState.scene_index = 1
		SessionLog.enter(SceneRouter.BRIEFING); _step(seconds)
		SessionLog.end_run("won")
	var summary := SessionLog.summary()
	assert_int(summary["runs"]).is_equal(3)
	assert_float(summary["last"]).is_equal(220.0)
	assert_float(summary["median"]).is_equal(200.0)
