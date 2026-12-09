extends Control
## The title's LEARN SPACE FACTS: every fact the campaign teaches, by destination.
##
## A browser, not a lesson. Nothing is timed, nothing is asked, and it never
## touches the quiz draw — it reads `CampaignData` directly and leaves
## `GameState.quiz_variant` alone, so looking up a fact here cannot change which
## fact the next run teaches (see `SceneRouter.show_briefing()`).
##
## Tabs and dots are built from the data: `CampaignData.count()` destinations,
## `quiz_count(i)` facts each. A fact appended to a scene's pool, or a fifth
## scene, appears here with no change to this file or the scene.

const DOT_ON := Color(1, 0.84, 0.3, 1)
const DOT_OFF := Color(0.5, 0.58, 0.72, 0.6)

## Shared by the tab buttons, so choosing one un-chooses the rest. Set in the scene.
@export var tab_group: ButtonGroup

@onready var _photo: DestinationBackdrop = $Photo
@onready var _accent_wash: ColorRect = $AccentWash
@onready var _tabs: HBoxContainer = $Layout/Column/Tabs
@onready var _card: PanelContainer = $Layout/Column/Row/Card
@onready var _rule: ColorRect = $Layout/Column/Row/Card/CardBox/Rule
@onready var _fact_text: Label = $Layout/Column/Row/Card/CardBox/FactText
@onready var _prev: Button = $Layout/Column/Row/PrevButton
@onready var _next: Button = $Layout/Column/Row/NextButton
@onready var _dots: HBoxContainer = $Layout/Column/Dots
@onready var _back: Button = $Layout/Column/BackButton

## Which destination (1-based, as CampaignData counts) and which of its facts.
var destination: int = 1
var fact_index: int = 0

var _leaving: bool = false


func _ready() -> void:
	for i in range(1, CampaignData.count() + 1):
		var tab := Button.new()
		tab.text = CampaignData.scene_name(i)
		tab.toggle_mode = true
		tab.button_group = tab_group
		tab.theme_type_variation = &"ChoicePill"
		tab.custom_minimum_size = Vector2(190, 54)
		tab.add_theme_font_size_override("font_size", 24)
		tab.pressed.connect(show_destination.bind(i))
		_tabs.add_child(tab)

	_prev.pressed.connect(func() -> void: show_fact(fact_index - 1))
	_next.pressed.connect(func() -> void: show_fact(fact_index + 1))
	_back.pressed.connect(_on_back_pressed)

	show_destination(SceneRouter.space_facts_start)
	if OS.is_debug_build():
		_next.grab_focus()


## Switch to a destination's facts, starting from its first.
func show_destination(index: int) -> void:
	destination = clampi(index, 1, CampaignData.count())
	# Every tab set, not just the chosen one: setting a grouped button without its
	# signal does not un-press the others.
	for i in _tabs.get_child_count():
		(_tabs.get_child(i) as Button).set_pressed_no_signal(i == destination - 1)

	var accent := CampaignData.accent(destination)
	var style := (_card.get_theme_stylebox("panel") as StyleBoxFlat).duplicate()
	style.border_color = accent
	_card.add_theme_stylebox_override("panel", style)
	_rule.color = accent
	_accent_wash.color = Color(accent, 0.12)
	_photo.show_destination(destination)

	for dot in _dots.get_children():
		_dots.remove_child(dot)
		dot.queue_free()
	for i in CampaignData.quiz_count(destination):
		var dot := Label.new()
		dot.text = "●"
		dot.add_theme_font_size_override("font_size", 22)
		# An edge for venue glare (ticket 13): the dots sit on the photograph.
		dot.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.08))
		dot.add_theme_constant_override("outline_size", 4)
		_dots.add_child(dot)

	show_fact(0)


## Show one fact of the current destination. Wraps at both ends, so the arrows
## never run into a wall a child has to work out how to get back from.
func show_fact(index: int) -> void:
	var total := CampaignData.quiz_count(destination)
	fact_index = wrapi(index, 0, total)
	_fact_text.text = CampaignData.quiz(destination, fact_index)["fact"]
	for i in _dots.get_child_count():
		(_dots.get_child(i) as Label).add_theme_color_override(
			"font_color", DOT_ON if i == fact_index else DOT_OFF
		)


func _on_back_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	SceneRouter.show_title()
