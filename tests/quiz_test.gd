# gdUnit4 test suite for the quiz (tracker tickets 14, 15 and 18).
#
# One question about the fact the briefing showed. The answer charges the
# energy meter the battle is fought on, and the result panel says what it
# charged and why. What breaks it is invisible until a child is at the kiosk: a
# question about some other fact, a reward that doesn't say what went up, a
# screen that jumps into the battle mid-sentence, or a long Thai fact pushing
# the result panel off the bottom.
extends GdUnitTestSuite

const QUIZ := "res://scenes/Quiz.tscn"
const CANVAS := Rect2(0, 0, 1152, 648)

## The screen's blocks, none of which may overlap another.
const BLOCKS: PackedStringArray = [
	"Badge", "Header", "Energy", "Speech", "Question", "Result", "NextButton", "NextHint",
]
## The panels whose text wraps inside a fixed box.
const PANELS: PackedStringArray = ["Badge", "Header", "Energy", "Speech", "Question", "Result"]

var _saved := {}


func before_test() -> void:
	for key in ["scene_index", "quiz_variant", "quiz_answer_order", "score", "energy",
			"quiz_correct_count", "quiz_total_count"]:
		_saved[key] = GameState.get(key)


func after_test() -> void:
	for key in _saved:
		GameState.set(key, _saved[key])
	Config.reset_to_defaults()


## A quiz for `scene`, on `variant`, with its own clock stopped so the tests
## drive it, and kept from leaving the test runner. The answers come in `order`
## (indices into the authored answers); empty means as authored.
func _quiz(scene: int = 1, variant: int = 0, order := PackedInt32Array()) -> Control:
	GameState.scene_index = scene
	GameState.quiz_variant = variant
	GameState.quiz_answer_order = order
	var screen: Control = auto_free(load(QUIZ).instantiate())
	screen.launch_target = func() -> void: pass
	add_child(screen)
	screen.set_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	return screen


func _wrong_index(entry: Dictionary) -> int:
	return (int(entry["correct"]) + 1) % entry["answers"].size()


func _answer(screen: Control, index: int) -> Button:
	return screen.get_node("Question/Box/Row/Answers").get_child(index)


func _authored(control: Control) -> Rect2:
	return Rect2(
		control.offset_left, control.offset_top,
		control.offset_right - control.offset_left, control.offset_bottom - control.offset_top
	)


func test_every_part_of_the_quiz_is_there() -> void:
	var screen := await _quiz(2, 1)
	var entry := CampaignData.quiz(2, 1)
	assert_str(screen.get_node("Badge/Row/Number").text).is_equal("2")
	assert_str(screen.get_node("Badge/Row/Words/SceneTitle").text) \
		.is_equal(CampaignData.scene(2)["title"])
	assert_str(screen.get_node("Question/Box/Text").text).is_equal(entry["question"])
	for i in entry["answers"].size():
		var button := _answer(screen, i)
		assert_str(button.text).is_equal(entry["answers"][i])
		assert_str(button.get_node("Letter").text).is_equal(screen.LETTERS[i])
		assert_bool(button.is_visible_in_tree()).is_true()
	var picture: TextureRect = screen.get_node("Question/Box/Row/Picture/Mask/Illustration")
	assert_str(picture.texture.resource_path).is_equal(CampaignData.scene(2)["illustration"])
	assert_object(screen.get_node("Energy")).is_instanceof(EnergyMeter)
	for path in BLOCKS:
		assert_bool(screen.get_node(path).is_visible_in_tree()).override_failure_message(
			"%s is hidden" % path).is_true()


func test_a_shuffled_answer_order_shows_on_the_pills() -> void:
	# Ticket 17: the answers come in the order GameState dealt, and the right
	# one is still the one that turns green and scores.
	GameState.reset_campaign()
	var authored := CampaignData.quiz(3, 0)
	var order := PackedInt32Array([2, 0, 1])
	var screen := await _quiz(3, 0, order)
	for slot in 3:
		assert_str(_answer(screen, slot).text).is_equal(authored["answers"][order[slot]])
	var right_slot := Array(order).find(int(authored["correct"]))
	screen.press_answer(right_slot)
	assert_int(GameState.quiz_correct_count).is_equal(1)
	assert_str(String(_answer(screen, right_slot).theme_type_variation)).is_equal("AnswerRight")


func test_it_asks_about_the_fact_the_briefing_showed() -> void:
	for scene in range(1, CampaignData.count() + 1):
		for variant in CampaignData.quiz_count(scene):
			var screen := await _quiz(scene, variant)
			assert_str(screen.get_node("Question/Box/Text").text) \
				.is_equal(CampaignData.quiz(scene, variant)["question"])


func test_before_the_answer_it_says_what_each_outcome_is_worth() -> void:
	var screen := await _quiz()
	var meter: EnergyMeter = screen.get_node("Energy")
	assert_str(meter.shown_text()).is_equal("0%")
	var stakes: String = screen.get_node("Result/Box/Charge/Lines/Energy").text \
		+ screen.get_node("Result/Box/Charge/Lines/Score").text \
		+ screen.get_node("Result/Box/Answer").text
	assert_str(stakes).contains("พลังงาน 100%")
	assert_str(stakes).contains("+%d คะแนน" % GameState.QUIZ_BONUS)
	assert_str(stakes).contains("พลังงาน 70%")
	# The explanation is the fact itself: held back until the question is answered.
	assert_bool(screen.get_node("Result/Box/Fact").visible).is_false()
	assert_float(screen.get_node("NextButton").modulate.a).is_equal(0.0)
	assert_int(screen.get_node("NextButton").mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)


func test_a_right_answer_shows_a_full_meter_and_the_bonus() -> void:
	GameState.reset_campaign()
	var screen := await _quiz(1, 0)
	var entry := CampaignData.quiz(1, 0)
	screen.press_answer(entry["correct"])
	assert_float(GameState.energy).is_equal(GameState.MAX_ENERGY)
	assert_int(GameState.score).is_equal(GameState.QUIZ_BONUS)
	assert_str(screen.get_node("Result/Box/Title/Label").text).is_equal("ถูกต้อง!")
	assert_str(screen.get_node("Result/Box/Charge/Lines/Energy").text).is_equal("พลังงานเต็ม 100%")
	assert_str(screen.get_node("Result/Box/Charge/Lines/Score").text).is_equal("+500 คะแนน")
	assert_str(String(screen.get_node("Result").theme_type_variation)).is_equal("FactPanel")
	assert_str(String(_answer(screen, entry["correct"]).theme_type_variation)) \
		.is_equal("AnswerRight")
	await await_millis(800)
	assert_str(screen.get_node("Energy").shown_text()).is_equal("100%")


func test_a_wrong_answer_shows_seventy_percent_and_the_right_answer() -> void:
	GameState.reset_campaign()
	var screen := await _quiz(3, 2)
	var entry := CampaignData.quiz(3, 2)
	var wrong := _wrong_index(entry)
	screen.press_answer(wrong)
	assert_int(GameState.score).is_equal(0)
	assert_str(screen.get_node("Result/Box/Title/Label").text).is_equal("เกือบแล้ว!")
	assert_str(screen.get_node("Result/Box/Charge/Lines/Energy").text).is_equal("พลังงาน 70%")
	var shown: String = screen.get_node("Result/Box/Answer").text
	assert_str(shown).contains(screen.LETTERS[entry["correct"]])
	assert_str(shown).contains(entry["answers"][entry["correct"]])
	assert_str(String(screen.get_node("Result").theme_type_variation)).is_equal("ReviewPanel")
	assert_str(String(_answer(screen, wrong).theme_type_variation)).is_equal("AnswerWrong")
	assert_str(String(_answer(screen, entry["correct"]).theme_type_variation)) \
		.is_equal("AnswerRight")
	await await_millis(800)
	assert_str(screen.get_node("Energy").shown_text()).is_equal("70%")


func test_the_explanation_is_the_questions_own_fact() -> void:
	# Ticket 15's "short educational explanation" is the approved fact the
	# briefing showed; nothing new is written for it.
	for scene in range(1, CampaignData.count() + 1):
		var screen := await _quiz(scene, 0)
		var entry := CampaignData.quiz(scene, 0)
		screen.press_answer(_wrong_index(entry))
		var fact: RichTextLabel = screen.get_node("Result/Box/Fact")
		assert_bool(fact.visible).is_true()
		assert_str(fact.get_parsed_text()).is_equal(entry["fact"])


func test_only_the_first_answer_counts() -> void:
	GameState.reset_campaign()
	var screen := await _quiz()
	var entry := CampaignData.quiz(1, 0)
	screen.press_answer(_wrong_index(entry))
	screen.press_answer(entry["correct"])
	screen.press_answer(entry["correct"])
	assert_int(GameState.quiz_total_count).is_equal(1)
	assert_int(GameState.quiz_correct_count).is_equal(0)
	assert_float(GameState.energy_fraction()).is_equal_approx(GameState.PARTIAL_ENERGY, 0.001)


func test_next_waits_for_the_minimum_read() -> void:
	var screen := await _quiz()
	var left := []
	screen.launch_target = func() -> void: left.append(1)
	screen.press_next()
	assert_bool(screen.is_reviewing()).override_failure_message(
		"NEXT does nothing before an answer").is_false()
	screen.press_answer(0)
	assert_bool(screen.is_next_ready()).is_false()
	assert_str(screen.get_node("NextHint").text).is_equal("อ่านก่อนนะ…")
	screen.press_next()
	assert_bool(screen.is_counting()).is_false()
	screen._process(2.5)
	assert_bool(screen.is_next_ready()).is_false()
	screen._process(0.6)
	assert_bool(screen.is_next_ready()).is_true()
	assert_float(screen.get_node("NextButton").modulate.a).is_equal(1.0)
	assert_str(screen.get_node("NextHint").text).is_equal("แตะเพื่อไปต่อ")
	screen.press_next()
	assert_bool(screen.is_counting()).is_true()
	assert_array(left).is_empty()


func test_nothing_moves_on_by_itself() -> void:
	var screen := await _quiz()
	var left := []
	screen.launch_target = func() -> void: left.append(1)
	screen._process(300.0)
	assert_bool(screen.is_reviewing()).is_false()
	screen.press_answer(0)
	for second in 300:
		screen._process(1.0)
	assert_bool(screen.is_counting()).is_false()
	assert_array(left).is_empty()


func test_a_configured_auto_advance_moves_on_once() -> void:
	Config.set_value("timing", "quiz_auto_advance_seconds", 30.0)
	var screen := await _quiz()
	var left := []
	screen.launch_target = func() -> void: left.append(1)
	screen.press_answer(0)
	screen._process(3.0)
	screen._process(29.0)
	assert_bool(screen.is_counting()).is_false()
	screen._process(1.0)
	assert_bool(screen.is_counting()).is_true()
	for second in 10:
		screen._process(1.0)
	assert_int(left.size()).is_equal(1)


func test_next_counts_down_then_leaves_once() -> void:
	var screen := await _quiz()
	var left := []
	screen.launch_target = func() -> void: left.append(1)
	screen.press_answer(0)
	screen._process(3.0)
	screen.press_next()
	var next: Button = screen.get_node("NextButton")
	assert_str(next.text).contains("3")
	screen._process(1.0)
	assert_str(next.text).contains("2")
	screen._process(1.0)
	assert_str(next.text).contains("1")
	assert_array(left).is_empty()
	screen._process(1.0)
	assert_int(left.size()).is_equal(1)
	screen._process(1.0)
	screen.press_next()
	assert_int(left.size()).is_equal(1)


func test_a_second_tap_on_next_goes_at_once() -> void:
	var screen := await _quiz()
	var left := []
	screen.launch_target = func() -> void: left.append(1)
	screen.press_answer(0)
	screen._process(3.0)
	screen.press_next()
	screen.press_next()
	assert_int(left.size()).is_equal(1)


func test_the_reading_times_come_from_config() -> void:
	Config.set_value("timing", "quiz_min_read_seconds", 6.0)
	Config.set_value("timing", "quiz_countdown_seconds", 0)
	var screen := await _quiz()
	var left := []
	screen.launch_target = func() -> void: left.append(1)
	screen.press_answer(0)
	screen._process(5.0)
	assert_bool(screen.is_next_ready()).is_false()
	screen._process(1.0)
	assert_bool(screen.is_next_ready()).is_true()
	screen.press_next()
	assert_int(left.size()).override_failure_message(
		"a zero countdown goes straight into the battle").is_equal(1)


func test_the_blocks_sit_on_screen_without_overlapping() -> void:
	var screen := await _quiz()
	var rects := {}
	for path in BLOCKS:
		var rect: Rect2 = screen.get_node(path).get_global_rect()
		assert_bool(CANVAS.encloses(rect)).override_failure_message(
			"%s runs off the screen: %s" % [path, rect]).is_true()
		rects[path] = rect
	for a in BLOCKS:
		for b in BLOCKS:
			if a < b:
				assert_bool(rects[a].intersects(rects[b])).override_failure_message(
					"%s overlaps %s" % [a, b]).is_false()
	var guide: Rect2 = screen.get_node("Guide").get_global_rect()
	assert_bool(CANVAS.encloses(guide)).is_true()
	for path in BLOCKS:
		if path != "Speech":
			assert_bool(guide.intersects(rects[path])).override_failure_message(
				"the guide covers %s" % path).is_false()


func test_each_tab_sits_on_its_own_panels_top_edge() -> void:
	var screen := await _quiz()
	var tabs := {"QuestionTab": "Question", "ResultTab": "Result"}
	for tab_path in tabs:
		var tab: Rect2 = screen.get_node(tab_path).get_global_rect()
		var panel: Rect2 = screen.get_node(tabs[tab_path]).get_global_rect()
		assert_bool(tab.position.y < panel.position.y and tab.end.y > panel.position.y) \
			.override_failure_message("%s does not sit on its panel's edge" % tab_path).is_true()
		assert_bool(tab.position.x > panel.position.x and tab.end.x < panel.end.x) \
			.override_failure_message("%s overhangs its panel" % tab_path).is_true()
		var first: Control = screen.get_node(tabs[tab_path] + "/Box").get_child(0)
		assert_float(first.get_global_rect().position.y).is_greater_equal(tab.end.y)


func test_no_question_answer_or_fact_overflows_a_panel() -> void:
	# Every scene, every variant, answered right and wrong: the wrong answer adds
	# the "right answer" line, so it is the longest result panel there is.
	for scene in range(1, CampaignData.count() + 1):
		for variant in CampaignData.quiz_count(scene):
			for right in [true, false]:
				var screen := await _quiz(scene, variant)
				var entry := CampaignData.quiz(scene, variant)
				screen.press_answer(entry["correct"] if right else _wrong_index(entry))
				await get_tree().process_frame
				for path in PANELS:
					var panel: Control = screen.get_node(path)
					var room := _authored(panel).size
					var need := panel.get_combined_minimum_size()
					assert_bool(need.x <= room.x + 0.5 and need.y <= room.y + 0.5) \
						.override_failure_message(
							"scene %d variant %d (%s): %s needs %s but has %s"
							% [scene, variant, "right" if right else "wrong", path, need, room]
						).is_true()
				# Out of the tree, so forty of them don't all render; auto_free ends them.
				remove_child(screen)
		var title: Label = (await _quiz(scene)).get_node("Badge/Row/Words/SceneTitle")
		var width := title.get_theme_font("font").get_string_size(
			title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title.get_theme_font_size("font_size")).x
		assert_bool(width <= title.size.x + 0.5).override_failure_message(
			"scene %d's title is cut off" % scene).is_true()


func test_the_controls_are_big_enough_for_a_finger() -> void:
	var screen := await _quiz()
	var paths := ["NextButton"]
	for i in 3:
		paths.append("Question/Box/Row/Answers/" + _answer(screen, i).name)
	for path in paths:
		var size: Vector2 = screen.get_node(path).size
		assert_bool(size.x >= 44.0 and size.y >= 44.0).override_failure_message(
			"%s is only %s" % [path, size]).is_true()


func test_the_guide_waves_and_takes_no_touch() -> void:
	var screen := await _quiz()
	var guide: Control = screen.get_node("Guide")
	assert_bool(guide.player.is_playing()).is_true()
	var controls: Array = guide.find_children("*", "Control", true, false)
	controls.append(guide)
	for control in controls:
		assert_int(control.mouse_filter).override_failure_message(
			"%s takes a touch" % control.name).is_equal(Control.MOUSE_FILTER_IGNORE)
	assert_int(screen.get_node("Energy").mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)
