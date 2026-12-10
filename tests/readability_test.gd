# gdUnit4 test suite: every word on every screen stays readable under venue
# glare (tracker ticket 13).
#
# Glare washes a screen toward grey: it lifts the dark and dims the bright, so
# what survives is contrast. The rule this checks, for every visible Label,
# RichTextLabel and button caption on every screen a visitor (or staff) sees,
# is that the text has a readable edge of one of two kinds:
#
#   - an outline whose colour stands off the text by a WCAG contrast ratio of
#     4.5, which carries it over anything (a photo, the 3D battle, a bright tab);
#   - or an opaque card behind it (a panel or button whose fill is at least
#     85 % opaque) that the text itself reaches 4.5 against, or 3 for large
#     text (24 px and up).
#
# Text over the picture with neither fails, whatever the picture is today:
# what is behind it is a photograph or a moving scene, and glare flattens it.
#
# A deliberately dimmed control (LET'S GO before the minimum read) is dimmed by
# modulate, which this does not read: that dimming is a state, and it always
# has a readable hint beside it.
extends GdUnitTestSuite

## Fill opacity from which a panel counts as a card the text sits on.
const OPAQUE := 0.85
const NORMAL_RATIO := 4.5
const LARGE_RATIO := 3.0
const LARGE_SIZE := 24

## Labels the rule doesn't apply to, each with its reason.
const EXEMPT := {
	# The calibration ramp's step numbers are part of the test pattern.
	"DisplayCalibration:Ramp": "test pattern",
}


func after() -> void:
	GameState.reset_campaign()
	GameState.player_name = ""


# ---- Contrast ----------------------------------------------------------------

static func _channel(c: float) -> float:
	return c / 12.92 if c <= 0.03928 else pow((c + 0.055) / 1.055, 2.4)


## WCAG relative luminance of an sRGB colour.
static func _luminance(color: Color) -> float:
	return 0.2126 * _channel(color.r) + 0.7152 * _channel(color.g) + 0.0722 * _channel(color.b)


static func contrast(a: Color, b: Color) -> float:
	var la := _luminance(a)
	var lb := _luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


func test_the_contrast_formula_matches_wcag() -> void:
	assert_float(contrast(Color.BLACK, Color.WHITE)).is_equal_approx(21.0, 0.01)
	assert_float(contrast(Color.WHITE, Color.WHITE)).is_equal_approx(1.0, 0.001)
	# WCAG's own example: #777 on white is about 4.48.
	assert_float(contrast(Color8(0x77, 0x77, 0x77), Color.WHITE)).is_equal_approx(4.48, 0.02)


# ---- The walk ------------------------------------------------------------------

## The opaque fill a control sits on, or null when it sits on nothing solid.
func _card_behind(control: Control) -> Variant:
	var node: Node = control
	while node != null and node is Control:
		var box: StyleBox = null
		if node is BaseButton:
			box = (node as Control).get_theme_stylebox("normal")
		elif node is PanelContainer or node is Panel:
			box = (node as Control).get_theme_stylebox("panel")
		if box is StyleBoxFlat and (box as StyleBoxFlat).bg_color.a >= OPAQUE:
			return (box as StyleBoxFlat).bg_color
		node = node.get_parent()
	return null


func _text_of(label: Control) -> String:
	if label is RichTextLabel:
		return (label as RichTextLabel).get_parsed_text()
	if label is Button:
		return (label as Button).text
	return (label as Label).text


func _problems(screen: String, root: Node) -> Array[String]:
	var problems: Array[String] = []
	var labels: Array = root.find_children("*", "Label", true, false) 		+ root.find_children("*", "RichTextLabel", true, false) 		+ root.find_children("*", "Button", true, false)
	for label in labels:
		var control := label as Control
		if not control.is_visible_in_tree() or _text_of(control).strip_edges().is_empty():
			continue
		if _exempt(screen, control):
			continue
		var rich := control is RichTextLabel
		var font_color := control.get_theme_color("default_color" if rich else "font_color")
		var size := control.get_theme_font_size("normal_font_size" if rich else "font_size")
		var needed := LARGE_RATIO if size >= LARGE_SIZE else NORMAL_RATIO
		var where := "%s:%s" % [screen, root.get_path_to(control)]
		# An outline in the text's own colour is faux bold, not an edge, so it
		# only counts when it stands off the text.
		if control.get_theme_constant("outline_size") > 0 				and contrast(font_color, control.get_theme_color("font_outline_color")) >= NORMAL_RATIO:
			continue
		var card: Variant = _card_behind(control)
		if card == null:
			problems.append("%s: over the picture with no readable outline" % where)
			continue
		var ratio := contrast(font_color, card)
		if ratio < needed:
			problems.append("%s: %.1f:1 on its card, needs %.1f" % [where, ratio, needed])
	return problems


func _exempt(screen: String, control: Control) -> bool:
	for key in EXEMPT:
		var parts: PackedStringArray = key.split(":")
		if parts[0] == screen and str(control.get_path()).contains("/%s/" % parts[1]):
			return true
	return false


func _open(path: String) -> Node:
	var root: Node = auto_free(load(path).instantiate())
	add_child(root)
	return root


func _assert_readable(screen: String, root: Node) -> void:
	var problems := _problems(screen, root)
	assert_array(problems) \
		.override_failure_message("Hard to read under glare:\n  " + "\n  ".join(problems)) \
		.is_empty()


# ---- Every screen ------------------------------------------------------------

func test_the_title_and_its_settings_pop_up() -> void:
	var title := _open("res://scenes/Title.tscn")
	await get_tree().process_frame
	_assert_readable("Title", title)
	title.get_node("SettingsPanel").open()
	await get_tree().process_frame
	_assert_readable("SettingsPanel", title.get_node("SettingsPanel"))


func test_sign_in() -> void:
	var screen := _open("res://scenes/SignIn.tscn")
	await get_tree().process_frame
	_assert_readable("SignIn", screen)


func test_every_briefing() -> void:
	for index in range(1, CampaignData.count() + 1):
		GameState.scene_index = index
		GameState.quiz_variant = 0
		var screen := _open("res://scenes/Briefing.tscn")
		await get_tree().process_frame
		_assert_readable("Briefing %d" % index, screen)
		screen.queue_free()


func test_the_quiz_asking_and_reviewing() -> void:
	GameState.scene_index = 2
	GameState.quiz_variant = 0
	for pick in [-1, 0, 1]:
		var screen := _open("res://scenes/Quiz.tscn")
		screen.launch_target = func() -> void: pass
		await get_tree().process_frame
		if pick >= 0:
			screen.press_answer(pick)
			await get_tree().process_frame
		_assert_readable("Quiz %d" % pick, screen)
		screen.queue_free()


func test_space_facts() -> void:
	var screen := _open("res://scenes/SpaceFacts.tscn")
	await get_tree().process_frame
	_assert_readable("SpaceFacts", screen)


func test_results() -> void:
	var screen := _open("res://scenes/Results.tscn")
	await get_tree().process_frame
	_assert_readable("Results", screen)


func test_the_battle_hud_and_its_cards() -> void:
	var hud := _open("res://scenes/HUD.tscn")
	await get_tree().process_frame
	_assert_readable("HUD", hud)
	for card in ["GameOverPanel", "SceneClearedPanel"]:
		hud.get_node(card).show()
		_assert_readable("HUD " + card, hud.get_node(card))
		hud.get_node(card).hide()


func test_the_staff_calibration_screen() -> void:
	var screen := _open("res://scenes/DisplayCalibration.tscn")
	screen.exit_target = func() -> void: pass
	await get_tree().process_frame
	_assert_readable("DisplayCalibration", screen)
