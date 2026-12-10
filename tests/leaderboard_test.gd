# gdUnit4 test suite for the Leaderboard autoload (Phase 8: ranking).
#
# Each test builds its own instance of the script and points `file_path` at a
# throwaway file, so nothing here can read or overwrite a real player's board.
# `.new()` doesn't run `_ready()`, so the instance starts empty until a test
# calls `load_board()` itself — which is what makes the persistence test honest.
extends GdUnitTestSuite

const LeaderboardScript := preload("res://autoload/Leaderboard.gd")
## Everything a test writes lives in this folder, emptied before and after.
const TEST_DIR := "user://test_board"
const TEST_PATH := TEST_DIR + "/leaderboard.json"
const BACKUP_DIR := TEST_DIR + "/backups"

## The board's clock, which tests move between days.
var _now := ["2026-12-10T09:00:00"]


func before_test() -> void:
	_wipe_test_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	_now[0] = "2026-12-10T09:00:00"


func after_test() -> void:
	_wipe_test_dir()
	Config.reset_to_defaults()
	SafeFile.space_left_override = Callable()


func _wipe_test_dir() -> void:
	var root := ProjectSettings.globalize_path(TEST_DIR)
	for folder in [root.path_join("backups"), root]:
		if DirAccess.dir_exists_absolute(folder):
			for name in DirAccess.get_files_at(folder):
				DirAccess.remove_absolute(folder.path_join(name))
			DirAccess.remove_absolute(folder)


func _make_board() -> Node:
	var board: Node = auto_free(LeaderboardScript.new())
	board.file_path = TEST_PATH
	board.backup_dir = BACKUP_DIR
	board.audit_path = TEST_DIR + "/audit.csv"
	board.clock = func() -> String: return _now[0]
	return board


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _files(folder: String) -> PackedStringArray:
	var absolute := ProjectSettings.globalize_path(folder)
	return DirAccess.get_files_at(absolute) if DirAccess.dir_exists_absolute(absolute) else PackedStringArray()


# One run, with everything but the interesting field defaulted — so each test
# below reads as the one thing it is actually about.
func _run(
	name: String,
	score: int,
	scene_reached: int = 4,
	quiz_correct: int = 4,
	time: float = 120.0,
	won: bool = true
) -> Dictionary:
	return {
		"name": name,
		"score": score,
		"scene_reached": scene_reached,
		"quiz_correct": quiz_correct,
		"quiz_total": 4,
		"time": time,
		"won": won,
	}


func _names(board: Node) -> Array:
	var out: Array = []
	for entry in board.entries:
		out.append(entry["name"])
	return out


func test_board_ranks_by_score_and_reports_the_new_rank() -> void:
	var board := _make_board()
	assert_int(board.record(_run("REX", 8420))).is_equal(0)
	assert_int(board.record(_run("NOVA", 12300))).is_equal(0)
	# Lands between the two already there.
	assert_int(board.record(_run("ARIA", 9850))).is_equal(1)

	assert_array(_names(board)).is_equal(["NOVA", "ARIA", "REX"])
	assert_int(board.last_run_rank).is_equal(1)
	assert_str(board.last_run["name"]).is_equal("ARIA")


func test_equal_scores_break_on_scene_then_quiz_then_time() -> void:
	var board := _make_board()
	# All on 5000, and each name says what that run is worst at.
	board.record(_run("SLOW", 5000, 4, 4, 200.0))
	board.record(_run("FAST", 5000, 4, 4, 100.0))
	board.record(_run("GUESSER", 5000, 4, 2, 100.0))
	board.record(_run("SHALLOW", 5000, 3, 4, 10.0))

	# Getting further beats everything else, so SHALLOW is last however fast it
	# was. Among the three that reached scene 4, knowing more beats being quicker
	# — GUESSER's fast time doesn't lift it over SLOW. Time only separates FAST
	# and SLOW, who are level on both.
	assert_array(_names(board)).is_equal(["FAST", "SLOW", "GUESSER", "SHALLOW"])


func test_board_is_trimmed_and_a_run_that_misses_it_reports_no_rank() -> void:
	Config.set_value("leaderboard", "max_entries", 20)
	var board := _make_board()
	for i in 20:
		board.record(_run("P%d" % i, 1000 + i))

	assert_int(board.entries.size()).is_equal(20)
	assert_int(board.record(_run("LATE", 1))).is_equal(-1)
	assert_int(board.entries.size()).is_equal(20)
	assert_int(board.last_run_rank).is_equal(-1)
	# The run is still remembered even though it isn't on the board — Results
	# shows it as an extra row rather than dropping it silently.
	assert_str(board.last_run["name"]).is_equal("LATE")


func test_personal_best_is_measured_against_the_players_earlier_runs() -> void:
	var board := _make_board()
	# A player's first run is always their best, even at zero.
	board.record(_run("ARIA", 0))
	assert_bool(board.last_run_personal_best).is_true()

	board.record(_run("NOVA", 9000))
	board.record(_run("ARIA", 4000))
	assert_bool(board.last_run_personal_best).is_true()

	# Beaten by their own earlier run, not by the board leader.
	board.record(_run("ARIA", 3000))
	assert_bool(board.last_run_personal_best).is_false()

	# Names are matched case-insensitively: the kiosk upper-cases them, but a
	# board carried over from an older file may not have.
	board.record(_run("aria", 5000))
	assert_bool(board.last_run_personal_best).is_true()


func test_forget_last_run_leaves_the_board_alone() -> void:
	var board := _make_board()
	board.record(_run("ARIA", 9850))
	board.forget_last_run()

	assert_int(board.last_run_rank).is_equal(-1)
	assert_bool(board.last_run.is_empty()).is_true()
	assert_bool(board.last_run_personal_best).is_false()
	assert_int(board.entries.size()).is_equal(1)


func test_board_survives_a_reload_from_disk() -> void:
	var board := _make_board()
	board.record(_run("NOVA", 12300, 4, 4, 158.0))
	board.record(_run("ARIA", 9850, 3, 2, 174.0, false))

	var reloaded := _make_board()
	reloaded.load_board()
	assert_array(_names(reloaded)).is_equal(["NOVA", "ARIA"])

	var second: Dictionary = reloaded.entries[1]
	assert_int(second["score"]).is_equal(9850)
	assert_int(second["scene_reached"]).is_equal(3)
	assert_int(second["quiz_correct"]).is_equal(2)
	assert_float(second["time"]).is_equal_approx(174.0, 0.001)
	# JSON has no bool/int distinction worth trusting — the sanitiser has to hand
	# these back as the types the sorter and the screen expect.
	assert_bool(second["won"]).is_false()


func test_an_unreadable_board_with_no_backup_starts_empty_and_is_kept() -> void:
	_write(TEST_PATH, "{ this is not a leaderboard")

	var board := _make_board()
	board.load_board()
	assert_int(board.entries.size()).is_equal(0)
	assert_bool(board.needs_attention()).is_true()
	# The bad file is kept beside it, never overwritten, for recovery by hand.
	var kept := Array(_files(TEST_DIR)).filter(func(n: String) -> bool: return n.contains(".corrupt-"))
	assert_int(kept.size()).is_equal(1)
	assert_str(FileAccess.get_file_as_string(TEST_DIR.path_join(kept[0]))).is_equal("{ this is not a leaderboard")
	# And it recovers: the next run starts a fresh board.
	assert_int(board.record(_run("ARIA", 100))).is_equal(0)


func test_the_file_is_format_2_with_a_count_a_checksum_and_dates() -> void:
	var board := _make_board()
	board.record(_run("NOVA", 12300))
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEST_PATH))
	assert_int(int(data["format"])).is_equal(2)
	assert_int(int(data["count"])).is_equal(1)
	assert_str(data["checksum"]).has_length(64)
	assert_str(data["saved_at"]).is_equal("2026-12-10T09:00:00")
	assert_str(data["entries"][0]["date"]).is_equal("")
	# record_run() stamps the date; a row from an older file has none.
	GameState.player_name = "ARIA"
	board.record_run(true)
	GameState.player_name = ""
	assert_str(board.last_run["date"]).is_equal("2026-12-10T09:00:00")


func test_a_format_1_board_still_loads() -> void:
	_write(TEST_PATH, JSON.stringify([_run("OLD", 500), _run("OLDER", 700)]))
	var board := _make_board()
	board.load_board()
	assert_array(_names(board)).is_equal(["OLDER", "OLD"])
	assert_bool(board.needs_attention()).is_false()


func test_a_board_that_fails_its_checksum_comes_back_from_the_previous_copy() -> void:
	var board := _make_board()
	board.record(_run("NOVA", 12300))
	board.record(_run("ARIA", 9850))
	# Someone edits a score by hand: the checksum no longer matches.
	var text := FileAccess.get_file_as_string(TEST_PATH).replace("9850", "99999")
	_write(TEST_PATH, text)

	var reloaded := _make_board()
	reloaded.load_board()
	# The previous copy (.bak) is the board before ARIA's save.
	assert_array(_names(reloaded)).is_equal(["NOVA"])
	assert_str(reloaded.load_notice).contains("leaderboard.json.bak")
	assert_bool(reloaded.needs_attention()).is_true()
	# The restored board was written back, so the next start is clean.
	var again := _make_board()
	again.load_board()
	assert_array(_names(again)).is_equal(["NOVA"])
	assert_bool(again.needs_attention()).is_false()
	reloaded.acknowledge_notice()
	assert_bool(reloaded.needs_attention()).is_false()


func test_with_no_good_previous_copy_the_newest_dated_backup_is_used() -> void:
	var board := _make_board()
	board.record(_run("NOVA", 12300))  # first save of the day: a dated backup
	board.record(_run("ARIA", 9850))
	_write(TEST_PATH, "[broken")
	_write(TEST_PATH + ".bak", "[broken too")

	var reloaded := _make_board()
	reloaded.load_board()
	assert_array(_names(reloaded)).is_equal(["NOVA"])
	assert_str(reloaded.load_notice).contains("leaderboard-2026-12-10")


func test_a_save_cut_off_between_its_renames_loads_from_the_previous_copy() -> void:
	var board := _make_board()
	board.record(_run("NOVA", 12300))
	board.record(_run("ARIA", 9850))
	# The main file was moved aside and the new one never arrived.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	_write(TEST_PATH + ".tmp", "half a fi")
	var reloaded := _make_board()
	reloaded.load_board()
	assert_array(_names(reloaded)).is_equal(["NOVA"])


## Ticket 61: the game killed mid-write (a freeze the launcher ended, a crash)
## leaves a half-written .tmp beside a good board. Loading ignores it, and the
## next save writes over it.
func test_a_half_written_temp_file_from_a_killed_save_is_ignored_then_replaced() -> void:
	var board := _make_board()
	board.record(_run("NOVA", 12300))
	_write(TEST_PATH + ".tmp", "{\"format\": 2, \"entr")
	var reloaded := _make_board()
	reloaded.load_board()
	assert_array(_names(reloaded)).is_equal(["NOVA"])
	assert_str(reloaded.load_notice).is_empty()
	reloaded.record(_run("ARIA", 9850))
	assert_bool(FileAccess.file_exists(TEST_PATH + ".tmp")).is_false()
	var again := _make_board()
	again.load_board()
	assert_array(_names(again)).is_equal(["NOVA", "ARIA"])


func test_a_failed_save_keeps_every_score_and_tells_staff() -> void:
	var board := _make_board()
	board.record(_run("NOVA", 12300))
	var before := FileAccess.get_file_as_string(TEST_PATH)

	SafeFile.space_left_override = func(_folder: String) -> int: return 10
	assert_int(board.record(_run("ARIA", 9850))).is_equal(1)
	# In memory the run is there and ranked; on disk nothing was touched.
	assert_array(_names(board)).is_equal(["NOVA", "ARIA"])
	assert_str(FileAccess.get_file_as_string(TEST_PATH)).is_equal(before)
	assert_str(SafeFile.last_reason).is_equal("disk_full")
	assert_str(board.storage_problem).contains("ดิสก์เต็ม")
	assert_bool(board.needs_attention()).is_true()

	# The disk has room again: the next save writes both and clears the warning.
	SafeFile.space_left_override = Callable()
	board.record(_run("LUNA", 100))
	assert_str(board.storage_problem).is_empty()
	var reloaded := _make_board()
	reloaded.load_board()
	assert_array(_names(reloaded)).is_equal(["NOVA", "ARIA", "LUNA"])


func test_a_save_into_a_missing_folder_fails_without_a_crash() -> void:
	var board := _make_board()
	board.file_path = TEST_DIR + "/no/such/folder/leaderboard.json"
	assert_int(board.record(_run("ARIA", 100))).is_equal(0)
	assert_bool(board.needs_attention()).is_true()
	assert_int(board.entries.size()).is_equal(1)


func test_the_cap_follows_staff_and_lowering_it_keeps_the_best() -> void:
	var board := _make_board()
	for i in 30:
		board.record(_run("P%d" % i, i))
	assert_int(board.entries.size()).is_equal(30)
	Config.set_value("leaderboard", "max_entries", 20)
	board.record(_run("NEW", 1000))
	assert_int(board.entries.size()).is_equal(20)
	assert_str(board.entries[0]["name"]).is_equal("NEW")
	assert_str(board.entries[19]["name"]).is_equal("P11")


func test_the_first_save_of_each_day_keeps_a_dated_backup_and_30_are_kept() -> void:
	var board := _make_board()
	board.record(_run("A", 1))
	board.record(_run("B", 2))
	assert_int(board.backups().size()).is_equal(1)
	for day in range(1, 40):
		_now[0] = "2027-01-%02dT10:00:00" % mini(day, 31) if day <= 31 else "2027-02-%02dT10:00:00" % (day - 31)
		board.record(_run("D%d" % day, day))
	assert_int(board.backups().size()).is_equal(board.MAX_BACKUPS)
	# Newest first, and the oldest days were the ones dropped.
	assert_str(board.backups()[0].get_file()).starts_with("leaderboard-2027-02-08")


func test_restore_latest_backup_can_itself_be_undone() -> void:
	var board := _make_board()
	board.record(_run("NOVA", 12300))  # dated backup holds just NOVA
	board.record(_run("ARIA", 9850))
	_now[0] = "2026-12-10T10:00:00"
	assert_str(board.restore_latest_backup()).contains("leaderboard-2026-12-10-090000")
	assert_array(_names(board)).is_equal(["NOVA"])
	# The board before the restore was backed up first: restoring again brings it back.
	_now[0] = "2026-12-10T10:05:00"
	board.restore_latest_backup()
	assert_array(_names(board)).is_equal(["NOVA", "ARIA"])


func test_backup_now_writes_a_new_dated_copy() -> void:
	var board := _make_board()
	assert_str(board.backup_now()).is_empty()  # nothing on disk yet
	board.record(_run("NOVA", 12300))
	_now[0] = "2026-12-10T11:30:00"
	var path: String = board.backup_now()
	assert_str(path.get_file()).is_equal("leaderboard-2026-12-10-113000.json")
	assert_str(FileAccess.get_file_as_string(path)).is_equal(FileAccess.get_file_as_string(TEST_PATH))


func test_rows_are_coerced_into_shape_on_the_way_in() -> void:
	var board := _make_board()
	# A hand-edited or older row: missing fields, a name past the limit, a
	# negative score, a scene index off the end of the campaign, and more correct
	# answers than questions asked.
	board.record({
		"name": "  A_VERY_LONG_CALL_SIGN  ",
		"score": -500,
		"scene_reached": 99,
		"quiz_correct": 9,
		"quiz_total": 2,
	})

	var entry: Dictionary = board.entries[0]
	assert_int(entry["name"].length()).is_less_equal(board.NAME_LIMIT)
	assert_int(entry["score"]).is_equal(0)
	assert_int(entry["scene_reached"]).is_equal(CampaignData.count())
	assert_int(entry["quiz_correct"]).is_equal(2)
	assert_float(entry["time"]).is_equal(0.0)
	assert_bool(entry["won"]).is_false()


func test_record_run_takes_the_finished_run_off_game_state() -> void:
	var board := _make_board()
	var restore := [
		GameState.player_name, GameState.score, GameState.scene_index,
		GameState.quiz_correct_count, GameState.quiz_total_count, GameState.elapsed_time,
	]
	GameState.player_name = "ARIA"
	GameState.score = 9850
	GameState.scene_index = 3
	GameState.quiz_correct_count = 2
	GameState.quiz_total_count = 3
	GameState.elapsed_time = 174.0

	board.record_run(false)
	var entry: Dictionary = board.entries[0]
	assert_str(entry["name"]).is_equal("ARIA")
	assert_int(entry["score"]).is_equal(9850)
	assert_int(entry["scene_reached"]).is_equal(3)
	assert_int(entry["quiz_correct"]).is_equal(2)
	assert_int(entry["quiz_total"]).is_equal(3)
	# `won` is passed in, not derived: dying on scene 4 and clearing it leave the
	# same scene index behind.
	assert_bool(entry["won"]).is_false()

	# An unnamed run — only reachable by launching a gameplay scene directly in
	# development — is still recorded, under the anonymous call sign.
	GameState.player_name = ""
	board.record_run(true)
	assert_str(board.last_run["name"]).is_equal(board.ANONYMOUS)

	GameState.player_name = restore[0]
	GameState.score = restore[1]
	GameState.scene_index = restore[2]
	GameState.quiz_correct_count = restore[3]
	GameState.quiz_total_count = restore[4]
	GameState.elapsed_time = restore[5]


# ---- Staff deletes (ticket 52) ------------------------------------------------

func test_remove_entry_deletes_only_that_row_after_a_backup_and_logs_it() -> void:
	var board := _make_board()
	for i in 5:
		board.record(_run("P%d" % i, 1000 * (i + 1)))
	var others: Array = []
	for row in board.entries:
		others.append(row.duplicate())
	_now[0] = "2026-12-10T12:00:00"
	var target: Dictionary = board.entries[2]
	assert_bool(board.remove_entry(2, target)).is_true()
	others.remove_at(2)
	assert_array(board.entries).is_equal(others)
	assert_str(board.last_backup_path.get_file()).is_equal("leaderboard-2026-12-10-120000.json")
	# The backup holds the board before the delete.
	assert_str(FileAccess.get_file_as_string(board.last_backup_path)).contains('"P2"')
	var reloaded := _make_board()
	reloaded.load_board()
	assert_array(_names(reloaded)).is_equal(["P4", "P3", "P1", "P0"])
	var audit := FileAccess.get_file_as_string(TEST_DIR + "/audit.csv").split("\n", false)
	assert_str(audit[0]).is_equal(board.AUDIT_HEADER)
	assert_str(audit[1]).is_equal("2026-12-10T12:00:00,delete,P2,3000,4,,4")


func test_a_stale_row_is_never_deleted() -> void:
	var board := _make_board()
	board.record(_run("NOVA", 12300))
	board.record(_run("ARIA", 9850))
	var aria: Dictionary = board.entries[1]
	# The board moved on under the staff screen: index 1 is now someone else.
	board.record(_run("LUNA", 11000))
	assert_bool(board.remove_entry(1, aria)).is_false()
	assert_bool(board.remove_entry(9, aria)).is_false()
	assert_bool(board.remove_entry(1, aria.duplicate())).is_false()
	assert_int(board.entries.size()).is_equal(3)
	assert_bool(FileAccess.file_exists(TEST_DIR + "/audit.csv")).is_false()


func test_deleting_the_last_run_forgets_it() -> void:
	var board := _make_board()
	board.record(_run("ARIA", 9850))
	assert_bool(board.remove_entry(0, board.entries[0])).is_true()
	assert_bool(board.last_run.is_empty()).is_true()


func test_a_rude_name_reaching_the_board_is_stored_anonymous() -> void:
	var board := _make_board()
	board.record(_run("ไอ้ควย", 500))
	assert_str(board.entries[0]["name"]).is_equal(board.ANONYMOUS)


func test_restore_and_clear_are_audited_and_names_with_commas_are_quoted() -> void:
	var board := _make_board()
	board.record(_run("A,B", 100))
	board.remove_entry(0, board.entries[0])
	_now[0] = "2026-12-10T13:00:00"
	board.restore_latest_backup()
	board.clear()
	var audit := FileAccess.get_file_as_string(TEST_DIR + "/audit.csv").split("\n", false)
	assert_str(audit[1]).contains('delete,"A,B",100')
	assert_str(audit[2]).contains(",restore,leaderboard-")
	assert_str(audit[3]).contains(",clear,1 rows")
