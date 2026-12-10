# gdUnit4 tests for SafeFile (ticket 49): a write that fails never damages the
# file it was replacing.
extends GdUnitTestSuite

const DIR := "user://test_safe_file"
const PATH := DIR + "/data.txt"


func before_test() -> void:
	_wipe()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))


func after_test() -> void:
	_wipe()
	SafeFile.space_left_override = Callable()


func _wipe() -> void:
	var root := ProjectSettings.globalize_path(DIR)
	if DirAccess.dir_exists_absolute(root):
		for name in DirAccess.get_files_at(root):
			DirAccess.remove_absolute(root.path_join(name))
		DirAccess.remove_absolute(root)


func test_a_write_round_trips_and_keeps_the_previous_copy() -> void:
	assert_int(SafeFile.write_text(PATH, "first")).is_equal(OK)
	assert_str(FileAccess.get_file_as_string(PATH)).is_equal("first")
	assert_bool(FileAccess.file_exists(PATH + ".bak")).is_false()
	assert_int(SafeFile.write_text(PATH, "second ไทย")).is_equal(OK)
	assert_str(FileAccess.get_file_as_string(PATH)).is_equal("second ไทย")
	assert_str(FileAccess.get_file_as_string(PATH + ".bak")).is_equal("first")
	assert_bool(FileAccess.file_exists(PATH + ".tmp")).is_false()
	assert_str(SafeFile.last_error).is_empty()


func test_a_full_disk_leaves_the_file_exactly_as_it_was() -> void:
	SafeFile.write_text(PATH, "good scores")
	SafeFile.space_left_override = func(_folder: String) -> int: return 100
	assert_int(SafeFile.write_text(PATH, "new scores")).is_not_equal(OK)
	assert_str(FileAccess.get_file_as_string(PATH)).is_equal("good scores")
	assert_str(SafeFile.last_reason).is_equal("disk_full")
	assert_str(SafeFile.reason_text()).contains("ดิสก์เต็ม")
	assert_bool(FileAccess.file_exists(PATH + ".tmp")).is_false()


func test_a_missing_folder_fails_cleanly() -> void:
	assert_int(SafeFile.write_text(DIR + "/missing/data.txt", "x")).is_not_equal(OK)
	assert_str(SafeFile.last_reason).is_equal("no_folder")


func test_a_leftover_temp_file_from_an_interrupted_write_is_ignored() -> void:
	SafeFile.write_text(PATH, "good")
	var stale := FileAccess.open(PATH + ".tmp", FileAccess.WRITE)
	stale.store_string("half a fi")
	stale.close()
	assert_str(FileAccess.get_file_as_string(PATH)).is_equal("good")
	assert_int(SafeFile.write_text(PATH, "better")).is_equal(OK)
	assert_str(FileAccess.get_file_as_string(PATH)).is_equal("better")
	assert_bool(FileAccess.file_exists(PATH + ".tmp")).is_false()


func test_copy_copies_and_reports_a_missing_source() -> void:
	SafeFile.write_text(PATH, "board")
	assert_int(SafeFile.copy(PATH, DIR + "/copy.txt")).is_equal(OK)
	assert_str(FileAccess.get_file_as_string(DIR + "/copy.txt")).is_equal("board")
	assert_int(SafeFile.copy(DIR + "/nothing.txt", DIR + "/copy2.txt")).is_not_equal(OK)


func test_free_space_is_read_from_the_disk() -> void:
	assert_int(SafeFile.space_left(ProjectSettings.globalize_path(DIR))).is_greater(0)
