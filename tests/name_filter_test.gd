# gdUnit4 tests for the leaderboard name filter (ticket 51).
#
# The real shipped list is used, so these are also its regression cases: the
# blocked set must stay blocked and the ordinary names must stay allowed when
# the client edits the list.
extends GdUnitTestSuite

const STAFF_FILE := "user://test_blocked_names.txt"


func before_test() -> void:
	NameFilter.staff_list_path = STAFF_FILE
	NameFilter.reload_lists()


func after_test() -> void:
	if FileAccess.file_exists(STAFF_FILE):
		DirAccess.remove_absolute(STAFF_FILE)
	NameFilter.staff_list_path = NameFilter.STAFF_LIST_PATH
	NameFilter.reload_lists()
	GameState.player_name = ""


func test_known_rude_names_are_blocked() -> void:
	for name in [
		"fuck", "FUCK", "Fuck You", "f u c k", "f.u.c.k", "fuuuuck", "f_ck_fuck",
		"sh1t", "$hit", "bitch99", "B1TCH", "ass", "@ss", "big ass", "a-s-s",
		"ควย", "ค ว ย", "ควยยยย", "ไอ้ควย", "เหี้ย", "เหี่ย", "ไอ้เหี้ย", "สัส", "อีสัส", "เย็ด",
		"หี", "กะหรี่", "ส้นตีน", "พ่อมึงเหี้ย", "ชาติหมา",
	]:
		assert_bool(NameFilter.is_allowed(name)).override_failure_message("%s was allowed" % name).is_false()


func test_ordinary_names_are_allowed() -> void:
	for name in [
		"ARIA", "NOVA-2026", "Cassie", "class", "Scunthorpe", "Pornchai", "Dickens", "Hello",
		"Michelle", "Bob", "สมชาย", "นักบินอวกาศ", "ผู้พิทักษ์โลก", "กัปตันมูน", "ควายทอง",
		"หีบเพลง", "จูน", "ดอกไม้เหี่ยว", "มีดอกไม้", "Pisit", "ดาวอังคาร",
	]:
		assert_bool(NameFilter.is_allowed(name)).override_failure_message("%s was blocked" % name).is_true()


func test_normalising_reads_look_alikes_and_drops_marks() -> void:
	assert_str(NameFilter.normalise("F u_C-k!!")).is_equal("fucki")
	assert_str(NameFilter.normalise("sh1t")).is_equal("shit")
	assert_str(NameFilter.normalise("เหี้ย")).is_equal(NameFilter.normalise("เหี่ย"))
	assert_str(NameFilter.normalise("ค​ว⁠ย")).is_equal("ควย")
	assert_str(NameFilter.normalise("๑๒๓")).is_equal("ie")


func test_staff_can_add_words_without_a_rebuild() -> void:
	assert_bool(NameFilter.is_allowed("zorblax")).is_true()
	var file := FileAccess.open(STAFF_FILE, FileAccess.WRITE)
	file.store_string("# kiosk additions\n[anywhere]\nzorblax\n[whole]\nboo\n")
	file.close()
	NameFilter.reload_lists()
	assert_bool(NameFilter.is_allowed("xxZORBLAXxx")).is_false()
	assert_bool(NameFilter.is_allowed("boo")).is_false()
	assert_bool(NameFilter.is_allowed("booker")).is_true()


func test_the_word_list_ships_with_the_game() -> void:
	assert_bool(FileAccess.file_exists(NameFilter.LIST_PATH)).is_true()
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	assert_int(presets.count('include_filter="assets/data/*.txt"')).is_equal(2)


func test_sign_in_refuses_a_rude_name_and_keeps_nothing() -> void:
	var screen: Control = auto_free(load("res://scenes/SignIn.tscn").instantiate())
	var launched := []
	screen.launch_target = func() -> void: launched.append(true)
	add_child(screen)
	var prompt: Label = screen.get_node("Layout/Column/Frame/Inset/Box/Prompt")
	var asked := prompt.text
	screen._set_text("ไอ้ควย", 6)
	screen._play()
	assert_array(launched).is_empty()
	assert_str(GameState.player_name).is_empty()
	assert_bool(screen.is_name_refused()).is_true()
	assert_str(prompt.text).is_equal(screen.REFUSED_TEXT)
	# The name stays to be edited; the message goes after a while or on an edit.
	assert_str(screen.get_node("Layout/Column/Frame/Inset/Box/FieldBox/NameField").text).is_equal("ไอ้ควย")
	screen._process(screen.REFUSED_SECONDS + 0.1)
	assert_str(prompt.text).is_equal(asked)

	screen._set_text("นักบิน", 6)
	screen._play()
	assert_array(launched).has_size(1)
	assert_str(GameState.player_name).is_equal("นักบิน")
