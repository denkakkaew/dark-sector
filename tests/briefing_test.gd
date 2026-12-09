# gdUnit4 test suite for the mission briefing (tracker tickets 9-12).
#
# One screen holds the story, the DID YOU KNOW fact, three objectives, the
# astronaut guide, a tip and the countdown into the quiz. What breaks it is
# invisible in a running game until a child is standing at it: a fact the quiz
# doesn't ask about, a countdown that runs before anyone has read a word, a
# single stray tap on ✕ throwing away a run, or a long Thai fact pushing a panel
# over its neighbour.
extends GdUnitTestSuite

const BRIEFING := "res://scenes/Briefing.tscn"
const CANVAS := Rect2(0, 0, 1152, 648)

## The screen's blocks, none of which may overlap another.
const BLOCKS: PackedStringArray = [
	"Badge", "Header", "CloseButton", "Story", "Fact", "Speech", "Countdown",
	"Go", "Goals", "Tip",
]
## The panels whose text wraps inside a fixed box.
const PANELS: PackedStringArray = ["Badge", "Story", "Fact", "Speech", "Countdown", "Goals", "Tip"]

var _saved_scene: int
var _saved_variant: int
var _saved_name: String


func before_test() -> void:
	_saved_scene = GameState.scene_index
	_saved_variant = GameState.quiz_variant
	_saved_name = GameState.player_name


func after_test() -> void:
	GameState.scene_index = _saved_scene
	GameState.quiz_variant = _saved_variant
	GameState.player_name = _saved_name
	Config.reset_to_defaults()


## A briefing for `scene`, drawn on `variant`, revealed and past its minimum
## read, with its own clock stopped so the tests drive it, and kept from leaving
## the test runner. `read` false leaves it inside the minimum read.
func _briefing(scene: int = 1, variant: int = 0, read: bool = true) -> Control:
	GameState.scene_index = scene
	GameState.quiz_variant = variant
	var screen: Control = auto_free(load(BRIEFING).instantiate())
	screen.launch_target = func() -> void: pass
	screen.exit_target = func() -> void: pass
	add_child(screen)
	screen.set_process(false)
	screen._settle()
	if read:
		screen._process(screen.min_read_seconds())
	await get_tree().process_frame
	await get_tree().process_frame
	return screen


func _objective_rows(screen: Control) -> Array:
	return screen.get_node("Goals/Box/List").get_children() \
		.filter(func(node: Node) -> bool: return node is HBoxContainer)


func _authored(control: Control) -> Rect2:
	return Rect2(
		control.offset_left, control.offset_top,
		control.offset_right - control.offset_left, control.offset_bottom - control.offset_top
	)


func test_every_part_of_the_briefing_is_there() -> void:
	GameState.player_name = "ทดสอบ"
	var screen := await _briefing(2)
	var entry := CampaignData.scene(2)
	assert_str(screen.get_node("Badge/Row/Number").text).is_equal("2")
	assert_str(screen.get_node("Badge/Row/Words/Mission").text).contains("2")
	assert_str(screen.get_node("Badge/Row/Words/SceneTitle").text).is_equal(entry["title"])
	assert_str(screen.get_node("Story/Box/Text").text).is_equal(entry["story"])
	assert_str(screen.get_node("Story/Box/Callsign/Name").text).contains("ทดสอบ")
	assert_str(screen.get_node("Tip/Row/Text").text).is_equal(entry["tip"])
	var rows := _objective_rows(screen)
	assert_int(rows.size()).is_equal(3)
	for i in 3:
		assert_str(rows[i].get_node("Text").text).is_equal(entry["objectives"][i])
	for path in BLOCKS:
		var node: CanvasItem = screen.get_node(path)
		assert_bool(node.is_visible_in_tree()).override_failure_message(
			"%s is hidden" % path).is_true()
		assert_float(node.modulate.a).is_equal(1.0)


func test_the_card_shows_the_fact_the_quiz_will_ask_about() -> void:
	for scene in range(1, CampaignData.count() + 1):
		var variant := CampaignData.quiz_count(scene) - 1
		var screen := await _briefing(scene, variant)
		assert_str(screen.get_node("Fact/Box/Words/Text").get_parsed_text()) \
			.is_equal(CampaignData.quiz(scene, variant)["fact"])
		var picture: TextureRect = screen.get_node("Fact/Box/Picture/Mask/Illustration")
		assert_object(picture.texture).is_not_null()
		assert_str(picture.texture.resource_path) \
			.is_equal(CampaignData.scene(scene)["illustration"])


func test_nothing_is_timed_until_lets_go_is_tapped() -> void:
	var screen := await _briefing()
	var left := []
	screen.launch_target = func() -> void: left.append(1)
	screen._process(60.0)
	assert_bool(screen.is_counting()).is_false()
	assert_array(left).is_empty()
	assert_str(screen.get_node("Countdown/Box/Ring/Number").text) \
		.is_equal(str(screen.countdown_seconds()))


func test_lets_go_counts_down_five_and_then_leaves_once() -> void:
	var screen := await _briefing()
	var left := []
	screen.launch_target = func() -> void: left.append(1)
	var ring: CountdownRing = screen.get_node("Countdown/Box/Ring")
	screen.press_go()
	assert_bool(screen.is_counting()).is_true()
	assert_int(screen.countdown_seconds()).is_equal(5)
	for second in screen.countdown_seconds() - 1:
		screen._process(1.0)
	assert_array(left).is_empty()
	assert_str(screen.get_node("Countdown/Box/Ring/Number").text).is_equal("1")
	assert_float(ring.fraction).is_equal_approx(1.0 / screen.countdown_seconds(), 0.001)
	screen._process(1.0)
	assert_int(left.size()).is_equal(1)
	screen._process(1.0)
	screen.press_go()
	assert_int(left.size()).is_equal(1)


func test_a_second_tap_on_lets_go_goes_at_once() -> void:
	var screen := await _briefing()
	var left := []
	screen.launch_target = func() -> void: left.append(1)
	screen.press_go()
	screen.press_go()
	assert_int(left.size()).is_equal(1)


func test_lets_go_waits_for_the_minimum_read() -> void:
	# Ticket 18: a child tapping straight through must not skip the fact unseen,
	# even after the reveal has been tapped away.
	var screen := await _briefing(1, 0, false)
	var left := []
	screen.launch_target = func() -> void: left.append(1)
	assert_float(screen.min_read_seconds()).is_equal(3.0)
	assert_bool(screen.is_go_ready()).is_false()
	assert_str(screen.get_node("Go/GoHint").text).is_equal("อ่านก่อนนะ…")
	screen.press_go()
	screen.press_go()
	assert_bool(screen.is_counting()).is_false()
	assert_array(left).is_empty()
	screen._process(screen.min_read_seconds() - 0.5)
	assert_bool(screen.is_go_ready()).is_false()
	screen._process(0.6)
	assert_bool(screen.is_go_ready()).is_true()
	assert_str(screen.get_node("Go/GoHint").text).is_equal("แตะเพื่อเริ่ม")
	screen.press_go()
	assert_bool(screen.is_counting()).is_true()


func test_the_reading_times_come_from_config() -> void:
	Config.set_value("timing", "briefing_min_read_seconds", 6.0)
	Config.set_value("timing", "briefing_countdown_seconds", 2)
	var screen := await _briefing(1, 0, false)
	var left := []
	screen.launch_target = func() -> void: left.append(1)
	screen._process(5.0)
	screen.press_go()
	assert_bool(screen.is_counting()).is_false()
	screen._process(1.0)
	screen.press_go()
	assert_str(screen.get_node("Countdown/Box/Ring/Number").text).is_equal("2")
	screen._process(1.0)
	assert_array(left).is_empty()
	screen._process(1.0)
	assert_int(left.size()).is_equal(1)


func test_a_zero_countdown_goes_straight_to_the_quiz() -> void:
	Config.set_value("timing", "briefing_countdown_seconds", 0)
	var screen := await _briefing()
	var left := []
	screen.launch_target = func() -> void: left.append(1)
	screen.press_go()
	assert_int(left.size()).is_equal(1)


func test_auto_advance_is_off_unless_configured() -> void:
	var screen := await _briefing()
	screen._process(600.0)
	assert_bool(screen.is_counting()).is_false()
	Config.set_value("timing", "briefing_auto_advance_seconds", 20.0)
	var timed := await _briefing()
	timed._process(19.0)
	assert_bool(timed.is_counting()).is_false()
	timed._process(1.0)
	assert_bool(timed.is_counting()).override_failure_message(
		"the countdown should start by itself once the configured wait is over").is_true()


func test_one_tap_on_close_only_arms_it() -> void:
	var screen := await _briefing()
	var exited := []
	screen.exit_target = func() -> void: exited.append(1)
	var close: Button = screen.get_node("CloseButton")
	screen.press_go()
	screen.press_close()
	assert_bool(screen.is_close_armed()).is_true()
	assert_bool(screen.is_counting()).override_failure_message(
		"the countdown should stop while the child decides").is_false()
	assert_str(String(close.theme_type_variation)).is_equal("CloseArmed")
	assert_bool(screen.get_node("CloseHint").visible).is_true()
	assert_array(exited).is_empty()
	screen._process(screen.CLOSE_CONFIRM_SECONDS + 0.1)
	assert_bool(screen.is_close_armed()).is_false()
	assert_str(String(close.theme_type_variation)).is_equal("CloseButton")
	assert_bool(screen.get_node("CloseHint").visible).is_false()
	screen.press_close()
	screen.press_close()
	assert_int(exited.size()).is_equal(1)


func test_lets_go_disarms_close() -> void:
	var screen := await _briefing()
	screen.press_close()
	screen.press_go()
	assert_bool(screen.is_close_armed()).is_false()
	assert_bool(screen.is_counting()).is_true()


func test_the_buttons_wait_for_the_reveal() -> void:
	GameState.scene_index = 1
	var screen: Control = auto_free(load(BRIEFING).instantiate())
	var left := []
	screen.launch_target = func() -> void: left.append(1)
	add_child(screen)
	# A tap before the reveal ends finishes the reveal and does nothing else.
	screen.press_go()
	assert_bool(screen.is_revealed()).is_true()
	assert_bool(screen.is_counting()).is_false()
	assert_array(left).is_empty()


func test_the_blocks_sit_on_screen_without_overlapping() -> void:
	var screen := await _briefing()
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
		assert_bool(guide.intersects(rects[path])).override_failure_message(
			"the guide covers %s" % path).is_false()


func test_each_tab_sits_on_its_own_panels_top_edge() -> void:
	# After the reference: a panel's heading is a tab across its top border, and
	# it touches nothing but its own panel.
	var screen := await _briefing()
	var tabs := {"StoryTab": "Story", "FactTab": "Fact", "GoalTab": "Goals"}
	for tab_path in tabs:
		var tab: Rect2 = screen.get_node(tab_path).get_global_rect()
		var panel: Rect2 = screen.get_node(tabs[tab_path]).get_global_rect()
		assert_bool(tab.position.y < panel.position.y and tab.end.y > panel.position.y) \
			.override_failure_message("%s does not sit on its panel's edge" % tab_path).is_true()
		assert_bool(tab.position.x > panel.position.x and tab.end.x < panel.end.x) \
			.override_failure_message("%s overhangs its panel" % tab_path).is_true()
		for other in BLOCKS:
			if other != tabs[tab_path]:
				assert_bool(tab.intersects(screen.get_node(other).get_global_rect())) \
					.override_failure_message("%s overlaps %s" % [tab_path, other]).is_false()
		# The panel's content starts below the tab.
		var first: Control = screen.get_node(tabs[tab_path] + "/Box").get_child(0)
		assert_float(first.get_global_rect().position.y).is_greater_equal(tab.end.y)


func test_the_facts_numbers_are_picked_out() -> void:
	var marked: String = load("res://scripts/Briefing.gd").highlight_numbers(
		"ราว 400 กม. ด้วยความเร็ว 28,000 กม./ชม. [x]")
	assert_str(marked).contains("]400[/color]")
	assert_str(marked).contains("]28,000[/color]")
	assert_str(marked).contains("[lb]x]")


func test_the_story_panel_carries_the_real_mission_intel() -> void:
	# Read off the wave table, never written by hand, so it cannot drift from
	# the battle the child is about to fight.
	for scene in range(1, CampaignData.count() + 1):
		var screen := await _briefing(scene)
		var table := CampaignData.wave(scene)
		var intel := "Story/Box/Intel/"
		assert_str(screen.get_node(intel + "Row/Ships").find_child("Label", true, false).text) \
			.contains(str(table["count"]))
		assert_str(screen.get_node(intel + "Row/Time").find_child("Label", true, false).text) \
			.contains(str(int(table["time_limit"])))
		assert_str(screen.get_node(intel + "Watch").find_child("Label", true, false).text) \
			.contains(CampaignData.watch_for(scene))


func test_what_to_watch_for_is_an_enemy_the_scene_really_sends() -> void:
	for scene in range(1, CampaignData.count() + 1):
		var table := CampaignData.wave(scene)
		var watch := CampaignData.watch_for(scene)
		if table["ore_carriers"] > 0:
			assert_str(watch).contains(str(table["ore_carriers"]))
		else:
			var mode := CampaignData.FLIGHT_MODE_NAMES.find(watch)
			assert_int(mode).is_greater_equal(0)
			assert_float(table["mode_weights"][mode]).is_greater(0.0)


func test_the_fact_card_says_which_fact_and_where() -> void:
	var screen := await _briefing(3, 1)
	var count: String = screen.get_node("Fact/Box/Words/More/Label").text
	assert_str(count).contains("2 จาก %d" % CampaignData.quiz_count(3))
	assert_str(screen.get_node("Fact/Box/Picture/Tag/Row/Label").text) \
		.contains(CampaignData.scene_name(3))
	# The tag sits inside the picture.
	var picture: Rect2 = screen.get_node("Fact/Box/Picture").get_global_rect()
	assert_bool(picture.encloses(screen.get_node("Fact/Box/Picture/Tag").get_global_rect())) \
		.is_true()


func test_the_controls_are_big_enough_for_a_finger() -> void:
	var screen := await _briefing()
	for path in ["CloseButton", "Go/GoButton"]:
		var size: Vector2 = screen.get_node(path).size
		assert_bool(size.x >= 44.0 and size.y >= 44.0).override_failure_message(
			"%s is only %s" % [path, size]).is_true()


func test_the_guide_waves_and_takes_no_touch() -> void:
	var screen := await _briefing()
	var guide: Control = screen.get_node("Guide")
	assert_bool(guide.player.is_playing()).is_true()
	assert_str(String(guide.player.current_animation)).is_equal("wave")
	var controls: Array = guide.find_children("*", "Control", true, false)
	controls.append(guide)
	for control in controls:
		assert_int(control.mouse_filter).override_failure_message(
			"%s takes a touch" % control.name).is_equal(Control.MOUSE_FILTER_IGNORE)


func test_no_scene_overflows_a_panel_with_any_of_its_facts() -> void:
	# The longest Thai lines wrap furthest; a panel whose content needs more than
	# its authored box grows into its neighbour. Every scene, every fact.
	for scene in range(1, CampaignData.count() + 1):
		var screen := await _briefing(scene)
		for variant in CampaignData.quiz_count(scene):
			screen.get_node("Fact/Box/Words/Text").text = \
				screen.highlight_numbers(CampaignData.quiz(scene, variant)["fact"])
			await get_tree().process_frame
			for path in PANELS:
				var panel: Control = screen.get_node(path)
				var room := _authored(panel).size
				var need := panel.get_combined_minimum_size()
				assert_bool(need.x <= room.x + 0.5 and need.y <= room.y + 0.5) \
					.override_failure_message(
						"scene %d variant %d: %s needs %s but has %s" % [scene, variant, path, need, room]
					).is_true()
		# The two lines that cut off rather than wrap must not need to.
		for path in ["Badge/Row/Words/SceneTitle", "Tip/Row/Text"]:
			var label: Label = screen.get_node(path)
			var font := label.get_theme_font("font")
			var width := font.get_string_size(
				label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")
			).x
			assert_bool(width <= label.size.x + 0.5).override_failure_message(
				"scene %d: %s is cut off (%d > %d)" % [scene, path, width, label.size.x]
			).is_true()
