# gdUnit4 test suite for the screens the router can send a player to.
#
# Everything here guards a failure that a running game does not report. A typo in
# a path constant is a `change_scene_to_file` error into a black screen with the
# kiosk still happily running; a renamed node in a hand-edited `.tscn` is a null
# `@onready` the first time a real player reaches that screen; and a screen that
# rolls its own quiz variant shows one fact and is then quizzed on another, which
# looks like nothing at all until a child gets a question about something they
# were never told.
extends GdUnitTestSuite

## The `@onready` paths in `Briefing.gd` and the menu screens. Kept by hand, like the
## sound list in `audio_test.gd` and for the same reason: writing the line here is
## the moment to notice the node has to exist. The scene paths are spelled out
## rather than taken from `SceneRouter` because an autoload is not available in a
## constant expression — `test_the_router_and_this_suite_agree_on_the_new_screen`
## ties the two back together.
const REQUIRED_NODES: Dictionary = {
	"res://scenes/DisplayCalibration.tscn": [
		"Pattern/Box/Ramp",
		"Pattern/Box/Samples/Hud/EnergyMeter",
		"Controls/Box/Grid",
		"Controls/Box/Readout",
		"Controls/Box/Path",
		"Status",
		"Buttons/SaveButton",
		"Buttons/DefaultsButton",
		"Buttons/BackButton",
	],
	"res://scenes/Briefing.tscn": [
		"AccentWash",
		"Photo",
		"Badge",
		"Badge/Row/Number",
		"Badge/Row/Words/Mission",
		"Badge/Row/Words/SceneTitle",
		"Header",
		"CloseButton",
		"CloseHint",
		"Story",
		"Story/Box/Text",
		"Story/Box/Callsign",
		"Story/Box/Callsign/Name",
		"StoryTab",
		"FactTab",
		"GoalTab",
		"Fact",
		"Fact/Box/Words/Text",
		"Fact/Box/Words/More/Label",
		"Fact/Box/Picture",
		"Fact/Box/Picture/Mask/Illustration",
		"Fact/Box/Picture/Tag/Row/Label",
		"Story/Box/Intel",
		"Guide",
		"Speech",
		"Countdown",
		"Countdown/Box/Ring",
		"Countdown/Box/Ring/Number",
		"Go",
		"Go/GoButton",
		"Go/GoHint",
		"Goals",
		"Goals/Box/List",
		"Tip",
		"Tip/Row/Text",
	],
	"res://scenes/Quiz.tscn": [
		"AccentWash",
		"Badge/Row/Number",
		"Badge/Row/Words/Mission",
		"Badge/Row/Words/SceneTitle",
		"Energy",
		"Speech/Label",
		"Guide",
		"Question/Box/Text",
		"Question/Box/Row/Picture",
		"Question/Box/Row/Picture/Mask/Illustration",
		"Question/Box/Row/Answers",
		"QuestionTab",
		"Result",
		"ResultTab",
		"ResultTab/Row/Label",
		"Result/Box/Title/Icon",
		"Result/Box/Title/Label",
		"Result/Box/Charge/Battery",
		"Result/Box/Charge/Lines/Energy",
		"Result/Box/Charge/Lines/Score",
		"Result/Box/Answer",
		"Result/Box/Rule",
		"Result/Box/Lead",
		"Result/Box/Fact",
		"NextButton",
		"NextHint",
	],
	"res://scenes/Title.tscn": [
		"Version",
		"Attract",
		"Layout/Column/Lockup/Logo",
		"Layout/Column/Menu/StartButton",
		"Layout/Column/Menu/SignInButton",
		"Layout/Column/Menu/SettingsButton",
		"Tiles/LearnButton",
		"Tiles/RankButton",
		"SettingsPanel",
	],
	"res://scenes/SettingsPanel.tscn": [
		"Dim",
		"Center/Card/Box/Volume/MusicSlider",
		"Center/Card/Box/Volume/EffectsSlider",
		"Center/Card/Box/MuteButton",
		"Center/Card/Box/Difficulty/Easy",
		"Center/Card/Box/Difficulty/Medium",
		"Center/Card/Box/Difficulty/Hard",
		"Center/Card/Box/CloseButton",
	],
	"res://scenes/SpaceFacts.tscn": [
		"Photo",
		"AccentWash",
		"Layout/Column/Tabs",
		"Layout/Column/Row/Card",
		"Layout/Column/Row/Card/CardBox/Rule",
		"Layout/Column/Row/Card/CardBox/FactText",
		"Layout/Column/Row/PrevButton",
		"Layout/Column/Row/NextButton",
		"Layout/Column/Dots",
		"Layout/Column/BackButton",
	],
}

## The screens that read the drawn fact. None may draw it — see
## `SceneRouter.show_briefing()`.
## The space-facts browser is on the list too: it reads every fact, and drawing a
## variant there would change which fact the next run teaches.
const READING_SCREENS: PackedStringArray = [
	"res://scripts/Briefing.gd",
	"res://scripts/Quiz.gd",
	"res://scripts/SpaceFacts.gd",
]


func test_every_screen_the_router_can_reach_exists_on_disk() -> void:
	# Every screen constant on SceneRouter, in the order a session visits them.
	var screens: PackedStringArray = [
		SceneRouter.TITLE,
		SceneRouter.SIGN_IN,
		SceneRouter.BRIEFING,
		SceneRouter.QUIZ,
		SceneRouter.GAME,
		SceneRouter.RESULTS,
		SceneRouter.SPACE_FACTS,
		SceneRouter.DISPLAY_CALIBRATION,
	]
	for path in screens:
		assert_bool(ResourceLoader.exists(path)) \
			.override_failure_message("SceneRouter points at a missing scene: %s" % path) \
			.is_true()


func test_the_router_and_this_suite_agree_on_the_new_screen() -> void:
	assert_str(SceneRouter.BRIEFING).is_equal("res://scenes/Briefing.tscn")


func test_each_reading_screen_has_the_nodes_its_script_reaches_for() -> void:
	for scene_path in REQUIRED_NODES:
		var root: Node = load(scene_path).instantiate()
		for node_path in REQUIRED_NODES[scene_path]:
			assert_object(root.get_node_or_null(node_path)) \
				.override_failure_message("%s has no node at %s" % [scene_path, node_path]) \
				.is_not_null()
		root.free()


func test_neither_reading_screen_rolls_its_own_quiz_variant() -> void:
	# Crude on purpose. The scene's fact is drawn once, in the router, so that the
	# card the player reads and the question they are asked are the same entry. A
	# second roll anywhere downstream breaks that silently.
	for script_path in READING_SCREENS:
		var source := FileAccess.get_file_as_string(script_path)
		assert_str(source) \
			.override_failure_message(
				"%s rolls the quiz variant — only SceneRouter.show_briefing() may" % script_path
			) \
			.not_contains("roll_quiz_variant")


func test_the_briefing_leads_straight_to_the_quiz() -> void:
	# The briefing holds the fact card itself now (ticket 9), so the quiz is the
	# very next screen, and nothing routes to a separate fact card any more.
	assert_str(FileAccess.get_file_as_string("res://scripts/Briefing.gd")) \
		.contains("SceneRouter.show_quiz")
	assert_bool(ResourceLoader.exists("res://scenes/FactCard.tscn")).is_false()
	assert_bool(SceneRouter.has_method("show_fact_card")).is_false()
