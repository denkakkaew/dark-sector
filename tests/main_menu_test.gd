# gdUnit4 test suite for the main menu (client requirement 2) and the two things
# hanging off it: the settings pop-up and the space-facts browser.
#
# The requirement's acceptance line is "every required menu item is visible,
# readable, touch-operable, and opens the correct screen" with no dead buttons.
# A dead button is the quietest bug there is: it draws, it highlights, it clicks
# — Audio gives every button its click — and then nothing happens. So the
# connection check below ignores Audio's and asks for one that actually does
# something.
extends GdUnitTestSuite

const TITLE := "res://scenes/Title.tscn"
const SETTINGS := "res://scenes/SettingsPanel.tscn"
const SPACE_FACTS := "res://scenes/SpaceFacts.tscn"

const MENU_BUTTONS: PackedStringArray = [
	"Layout/Column/Menu/StartButton",
	"Layout/Column/Menu/SignInButton",
	"Layout/Column/Menu/SettingsButton",
	"Tiles/LearnButton",
	"Tiles/RankButton",
	"MuteButton",
]
const SETTINGS_BUTTONS: PackedStringArray = [
	"Center/Card/Box/MuteButton",
	"Center/Card/Box/Difficulty/Easy",
	"Center/Card/Box/Difficulty/Medium",
	"Center/Card/Box/Difficulty/Hard",
	"Center/Card/Box/CloseButton",
]
const FACTS_BUTTONS: PackedStringArray = [
	"Layout/Column/Row/PrevButton",
	"Layout/Column/Row/NextButton",
	"Layout/Column/BackButton",
]

## Canvas pixels; ~73 real pixels on a 1080p panel, comfortably past the size a
## child's fingertip needs.
const MIN_TOUCH_HEIGHT: float = 44.0

## Every icon the menu draws. None of them is in the Thai text font, so each one
## is only on screen because the UI font's symbol fallback has it.
const ICONS: String = "▶🧑🚀⚙🎓🏆🎵🔊🔇✔◄►⌂●"

const THAI_START: int = 0x0E00
const THAI_END: int = 0x0E7F


func _in_tree(path: String) -> Node:
	var node: Node = auto_free(load(path).instantiate())
	add_child(node)
	return node


func _has_thai(text: String) -> bool:
	for i in text.length():
		var c := text.unicode_at(i)
		if c >= THAI_START and c <= THAI_END:
			return true
	return false


## True when `button` does something on press besides Audio's click. A toggle
## (the mute pill) does its work on `toggled` rather than `pressed`; both count.
func _is_wired(button: BaseButton) -> bool:
	for connection in button.pressed.get_connections() + button.toggled.get_connections():
		var callable: Callable = connection["callable"]
		# Only the automatic click is discounted — a button may well call Audio
		# on purpose (mute does).
		if not (callable.get_object() == Audio and callable.get_method() == &"_on_any_button_pressed"):
			return true
	return false


func _assert_all_wired(root: Node, paths: PackedStringArray) -> void:
	for path in paths:
		var button := root.get_node_or_null(path) as BaseButton
		assert_object(button).override_failure_message(
			"%s has no button at %s" % [root.scene_file_path, path]
		).is_not_null()
		assert_bool(_is_wired(button)).override_failure_message(
			"%s in %s is a dead button — pressing it only clicks"
			% [path, root.scene_file_path]
		).is_true()


func test_no_menu_button_is_dead() -> void:
	_assert_all_wired(_in_tree(TITLE), MENU_BUTTONS)


func test_no_settings_button_is_dead() -> void:
	_assert_all_wired(_in_tree(SETTINGS), SETTINGS_BUTTONS)


func test_no_space_facts_button_is_dead() -> void:
	var facts := _in_tree(SPACE_FACTS)
	_assert_all_wired(facts, FACTS_BUTTONS)
	for tab in facts.get_node("Layout/Column/Tabs").get_children():
		assert_bool(_is_wired(tab)).override_failure_message(
			"the %s tab is a dead button" % tab.text
		).is_true()


func test_every_menu_button_is_a_comfortable_touch_target() -> void:
	var title := _in_tree(TITLE)
	for path in MENU_BUTTONS:
		var button: Control = title.get_node(path)
		assert_float(button.get_combined_minimum_size().y).override_failure_message(
			"%s is only %dpx tall" % [path, button.get_combined_minimum_size().y]
		).is_greater_equal(MIN_TOUCH_HEIGHT)


func test_every_menu_label_is_thai() -> void:
	var title := _in_tree(TITLE)
	for path in ["Layout/Column/Menu/StartButton", "Layout/Column/Menu/SignInButton",
			"Layout/Column/Menu/SettingsButton"]:
		var text: String = title.get_node(path).text
		assert_bool(_has_thai(text)).override_failure_message(
			"%s is not Thai: %s" % [path, text]
		).is_true()
	for tile in ["Tiles/LearnButton", "Tiles/RankButton"]:
		for line in ["Words/Lines/Line1", "Words/Lines/Line2"]:
			var text: String = title.get_node("%s/%s" % [tile, line]).text
			assert_bool(_has_thai(text)).override_failure_message(
				"%s's %s is not Thai: %s" % [tile, line, text]
			).is_true()


func test_every_menu_icon_has_a_glyph() -> void:
	var font: Font = load(ProjectSettings.get_setting("gui/theme/custom_font"))
	for i in ICONS.length():
		var c := ICONS.unicode_at(i)
		var has_it := font.has_char(c)
		for fallback in font.fallbacks:
			has_it = has_it or fallback.has_char(c)
		assert_bool(has_it).override_failure_message(
			"no font can draw the icon U+%X — it would show as a tofu box" % c
		).is_true()


func test_start_plays_at_once_for_a_signed_in_player_and_asks_otherwise() -> void:
	var title := _in_tree(TITLE)
	var before := GameState.player_name
	GameState.player_name = ""
	assert_int(title.start_target()).is_equal(title.StartTarget.SIGN_IN)
	GameState.player_name = "   "
	assert_int(title.start_target()).is_equal(title.StartTarget.SIGN_IN)
	GameState.player_name = "มายา"
	assert_int(title.start_target()).is_equal(title.StartTarget.CAMPAIGN)
	GameState.player_name = before


func test_the_sign_in_button_says_who_is_signed_in() -> void:
	var before := GameState.player_name
	GameState.player_name = "มายา"
	var title := _in_tree(TITLE)
	assert_str(title.get_node("Layout/Column/Menu/SignInButton").text).contains("มายา")
	GameState.player_name = before


func test_volume_is_a_fraction_of_the_tuned_mix() -> void:
	var music := AudioServer.get_bus_index("Music")
	Audio.reset_to_defaults()
	var tuned := AudioServer.get_bus_volume_db(music)

	Audio.set_volume_fraction("Music", 0.5)
	assert_float(AudioServer.get_bus_volume_db(music)).is_equal_approx(tuned + linear_to_db(0.5), 0.01)
	assert_float(Audio.volume_fraction("Music")).is_equal_approx(0.5, 0.001)

	# Never louder than the mix: anything over 1 is clamped back to it.
	Audio.set_volume_fraction("Music", 3.0)
	assert_float(AudioServer.get_bus_volume_db(music)).is_equal_approx(tuned, 0.01)

	Audio.set_volume_fraction("Music", 0.0)
	assert_bool(AudioServer.is_bus_mute(music)).is_true()

	Audio.set_muted(true)
	assert_bool(Audio.is_muted()).is_true()

	Audio.reset_to_defaults()
	assert_bool(AudioServer.is_bus_mute(music)).is_false()
	assert_bool(Audio.is_muted()).is_false()
	assert_float(AudioServer.get_bus_volume_db(music)).is_equal_approx(tuned, 0.01)


func test_the_settings_panel_drives_the_sound_and_difficulty() -> void:
	var panel := _in_tree(SETTINGS)
	panel.open()
	panel.get_node("Center/Card/Box/Volume/EffectsSlider").value = 40.0
	assert_float(Audio.volume_fraction("SFX")).is_equal_approx(0.4, 0.001)
	panel.get_node("Center/Card/Box/Difficulty/Hard").pressed.emit()
	assert_int(GameState.difficulty).is_equal(GameState.Difficulty.HARD)
	Audio.reset_to_defaults()
	GameState.difficulty = GameState.Difficulty.MEDIUM


func test_difficulty_belongs_to_the_session_not_the_run() -> void:
	GameState.difficulty = GameState.Difficulty.HARD
	GameState.reset_campaign()
	assert_int(GameState.difficulty).is_equal(GameState.Difficulty.HARD)
	GameState.difficulty = GameState.Difficulty.MEDIUM


func test_the_idle_reset_puts_the_settings_back() -> void:
	# Read rather than run: the reset changes scene. Crude, like the quiz-variant
	# check in screen_flow_test, and for the same reason — it is one line whose
	# absence nobody would notice until a child finds the kiosk silent.
	var source := FileAccess.get_file_as_string("res://autoload/IdleWatch.gd")
	assert_str(source).contains("Audio.reset_to_defaults()")
	assert_str(source).contains("GameState.difficulty = GameState.Difficulty.MEDIUM")


func test_space_facts_shows_every_fact_of_every_destination() -> void:
	var facts := _in_tree(SPACE_FACTS)
	var tabs: Node = facts.get_node("Layout/Column/Tabs")
	var dots: Node = facts.get_node("Layout/Column/Dots")
	var text: Label = facts.get_node("Layout/Column/Row/Card/CardBox/FactText")
	assert_int(tabs.get_child_count()).is_equal(CampaignData.count())

	for i in range(1, CampaignData.count() + 1):
		facts.show_destination(i)
		# The old dots are freed at the end of the frame; count the live ones.
		var live := dots.get_children().filter(func(d: Node) -> bool: return not d.is_queued_for_deletion())
		assert_int(live.size()).is_equal(CampaignData.quiz_count(i))
		for v in CampaignData.quiz_count(i):
			facts.show_fact(v)
			assert_str(text.text).is_equal(CampaignData.quiz(i, v)["fact"])
		# Past the last fact wraps to the first, and before the first to the last.
		facts.show_fact(CampaignData.quiz_count(i))
		assert_int(facts.fact_index).is_equal(0)
		facts.show_fact(-1)
		assert_int(facts.fact_index).is_equal(CampaignData.quiz_count(i) - 1)


func test_browsing_facts_does_not_touch_the_quiz_draw() -> void:
	var variant := GameState.quiz_variant
	var last: Dictionary = GameState.get("_last_quiz_variant").duplicate()
	var decks: Dictionary = GameState.get("_quiz_decks").duplicate(true)
	var order: PackedInt32Array = GameState.quiz_answer_order
	var facts := _in_tree(SPACE_FACTS)
	for i in range(1, CampaignData.count() + 1):
		facts.show_destination(i)
		facts.show_fact(2)
	assert_int(GameState.quiz_variant).is_equal(variant)
	assert_dict(GameState.get("_last_quiz_variant")).is_equal(last)
	assert_dict(GameState.get("_quiz_decks")).is_equal(decks)
	assert_array(Array(GameState.quiz_answer_order)).is_equal(Array(order))
