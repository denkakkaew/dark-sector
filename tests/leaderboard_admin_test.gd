# gdUnit4 tests for the staff board management screen (ticket 52).
#
# The real Leaderboard is pointed at a throwaway folder for each test, so the
# kiosk's own board is never read or written.
extends GdUnitTestSuite

const BOARD_DIR := "user://test_admin_board"
const SCREEN := "res://scenes/LeaderboardAdmin.tscn"

var _board_state := {}
var _now := ["2026-12-10T09:00:00"]
var _exits: Array = []


func before_test() -> void:
	_board_state = {
		"file_path": Leaderboard.file_path, "backup_dir": Leaderboard.backup_dir,
		"audit_path": Leaderboard.audit_path, "clock": Leaderboard.clock,
		"entries": Leaderboard.entries.duplicate(), "last_saved_at": Leaderboard.last_saved_at,
	}
	_wipe()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BOARD_DIR))
	Leaderboard.file_path = BOARD_DIR + "/leaderboard.json"
	Leaderboard.backup_dir = BOARD_DIR + "/backups"
	Leaderboard.audit_path = BOARD_DIR + "/audit.csv"
	Leaderboard.clock = func() -> String: return _now[0]
	Leaderboard.entries = []
	_exits.clear()


func after_test() -> void:
	for key in _board_state:
		Leaderboard.set(key, _board_state[key])
	Leaderboard.storage_problem = ""
	Leaderboard.load_notice = ""
	Leaderboard.forget_last_run()
	_wipe()


func _wipe() -> void:
	var root := ProjectSettings.globalize_path(BOARD_DIR)
	for folder in [root.path_join("backups"), root]:
		if DirAccess.dir_exists_absolute(folder):
			for name in DirAccess.get_files_at(folder):
				DirAccess.remove_absolute(folder.path_join(name))
			DirAccess.remove_absolute(folder)


func _fill(count: int) -> void:
	var names := ["ผู้พิทักษ์โลกา", "นักบินอวกาศ", "ARIA", "NOVA-2026", "กัปตันมูน"]
	for i in count:
		Leaderboard.entries.append(Leaderboard._sanitised({
			"name": names[i % names.size()], "score": 20000 - i * 100, "scene_reached": 4 - (i % 4),
			"quiz_correct": 3, "quiz_total": 4, "time": 150.0, "won": i % 3 == 0,
			"date": "2026-12-%02dT10:%02d:00" % [1 + i % 9, i % 60]}))
	Leaderboard.save_board()


func _screen() -> Control:
	var screen: Control = auto_free(load(SCREEN).instantiate())
	screen.exit_target = func() -> void: _exits.append(true)
	add_child(screen)
	return screen


func test_rows_are_paged_ten_at_a_time() -> void:
	_fill(23)
	var screen := _screen()
	assert_int(screen.page_count()).is_equal(3)
	assert_str(screen.get_node("Pager/PageLabel").text).is_equal("หน้า 1/3")
	assert_bool(screen.get_node("Pager/PrevButton").disabled).is_true()
	screen.show_page(2)
	var shown := 0
	for slot in 10:
		if screen.get_node("Card/List/Row%d" % slot).visible:
			shown += 1
	assert_int(shown).is_equal(3)
	assert_str(screen.get_node("Card/List/Row0/Cells/rank").text).is_equal("21")
	assert_bool(screen.get_node("Pager/NextButton").disabled).is_true()
	assert_str(screen.get_node("Count").text).contains("23 แถว")


func test_delete_needs_a_selection_and_two_taps() -> void:
	_fill(12)
	var screen := _screen()
	assert_bool(screen.get_node("Buttons/DeleteButton").disabled).is_true()
	screen.press_delete()
	assert_bool(screen.is_delete_armed()).is_false()
	screen.show_page(1)
	screen.select_slot(0)  # the 11th row
	var chosen: Dictionary = Leaderboard.entries[10]
	assert_bool(screen.get_node("Card/List/Row0").button_pressed).is_true()
	screen.press_delete()
	assert_bool(screen.is_delete_armed()).is_true()
	assert_int(Leaderboard.entries.size()).is_equal(12)
	# Left alone, it disarms; another tap (a page change) disarms it too.
	screen._process(screen.DELETE_CONFIRM_SECONDS + 0.1)
	assert_bool(screen.is_delete_armed()).is_false()
	screen.press_delete()
	screen.show_page(1)
	assert_bool(screen.is_delete_armed()).is_false()

	screen.select_slot(0)
	_now[0] = "2026-12-10T11:00:00"
	screen.press_delete()
	screen.press_delete()
	assert_int(Leaderboard.entries.size()).is_equal(11)
	assert_bool(Leaderboard.entries.any(func(row: Dictionary) -> bool: return is_same(row, chosen))).is_false()
	var result: String = screen.get_node("Result").text
	assert_str(result).contains("ลบ %s" % chosen["name"])
	assert_str(result).contains("leaderboard-2026-12-10-110000.json")
	assert_int(FileAccess.get_file_as_string(Leaderboard.audit_path).split("\n", false).size()).is_equal(2)


func test_an_empty_board_says_so() -> void:
	var screen := _screen()
	assert_bool(screen.get_node("Card/List/Empty").visible).is_true()
	assert_str(screen.get_node("Pager/PageLabel").text).is_equal("หน้า 1/1")


func test_back_goes_to_the_staff_screen() -> void:
	var screen := _screen()
	screen.go_back()
	assert_array(_exits).has_size(1)
	assert_bool(FileAccess.get_file_as_string("res://scripts/LeaderboardAdmin.gd") \
		.contains('show_display_calibration.bind("leaderboard")')).is_true()


func test_nothing_overlaps_and_everything_fits_the_canvas() -> void:
	_fill(10)
	var screen := _screen()
	screen.select_slot(0)
	await get_tree().process_frame
	await get_tree().process_frame
	var blocks := ["Heading", "Count", "Card", "Pager", "Result", "Buttons"]
	for i in blocks.size():
		var a: Rect2 = screen.get_node(blocks[i]).get_global_rect()
		assert_bool(Rect2(Vector2.ZERO, Vector2(1152, 648)).encloses(a)) \
			.override_failure_message("%s leaves the canvas: %s" % [blocks[i], a]).is_true()
		for j in range(i + 1, blocks.size()):
			var b: Rect2 = screen.get_node(blocks[j]).get_global_rect()
			assert_bool(a.intersects(b)).override_failure_message("%s overlaps %s" % [blocks[i], blocks[j]]).is_false()
	# The card's rows all fit inside it (none pushed past its bottom edge).
	var card: Rect2 = screen.get_node("Card").get_global_rect()
	assert_float(card.end.y).is_less_equal(520.0)
