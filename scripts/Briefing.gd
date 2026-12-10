extends Control
## Storyboard screen 3: the mission briefing that opens every scene.
##
## One screen holds everything the player needs before the quiz (tracker
## tickets 9-12): the scene badge, the story, the DID YOU KNOW card, the three
## objectives, the astronaut guide, a tip, and the countdown into the quiz. Every
## word comes from `CampaignData`; nothing is written here.
##
## The fact on the card is the one the quiz asks about. It is drawn once by
## `SceneRouter.show_briefing()` and only *read* here, through
## `GameState.quiz_entry()`. Rolling it in `_ready()` would show one fact and ask
## about another.
##
## Nothing is on a clock until the child asks for it. The reveal is a flourish
## that a tap skips, and the countdown starts only when LET'S GO is tapped: kids
## read at very different speeds. A second tap on LET'S GO goes at once. An
## abandoned screen is `IdleWatch`'s job, not this one's.
##
## LET'S GO stays inert for a minimum read (ticket 18), so a child tapping
## through can't skip the fact unseen. That, the countdown's length and an
## optional auto-advance are `Config`'s `timing` settings, not constants here.

## How LET'S GO looks while the child is still reading.
const LOCKED_ALPHA := 0.5
## How long the armed ✕ waits for its second tap.
const CLOSE_CONFIRM_SECONDS := 3.0
## Numbers in the fact are picked out in this gold, as in the reference.
const NUMBER_COLOR := Color(1, 0.84, 0.25)
const STAR_ICON := preload("res://assets/ui/icons/star_stud.svg")
const SAUCER_ICON := preload("res://assets/ui/icons/saucer.svg")
const TIMER_ICON := preload("res://assets/ui/icons/timer.svg")
const WARNING_ICON := preload("res://assets/ui/icons/warning.svg")

## The reveal schedule, in seconds from the screen opening, one block to tune.
const HEADER_AT := 0.00
const STORY_AT := 0.20
const FACT_AT := 0.45
const GOALS_AT := 0.70
const GUIDE_AT := 0.90
const START_AT := 1.10
const TIP_AT := 1.25
const REVEAL_ENDS := 1.60

## Where LET'S GO leads, and where the ✕ leads. Empty means the real screens
## (the quiz; the title after a reset). Tests set them to stay on this screen.
var launch_target := Callable()
var exit_target := Callable()

@onready var _accent_wash: ColorRect = $AccentWash
@onready var _photo: DestinationBackdrop = $Photo
@onready var _badge: PanelContainer = $Badge
@onready var _number: Label = $Badge/Row/Number
@onready var _mission: Label = $Badge/Row/Words/Mission
@onready var _scene_title: Label = $Badge/Row/Words/SceneTitle
@onready var _header: Control = $Header
@onready var _close_button: Button = $CloseButton
@onready var _close_hint: Label = $CloseHint
@onready var _story_panel: PanelContainer = $Story
@onready var _story: Label = $Story/Box/Text
@onready var _callsign: Control = $Story/Box/Callsign
@onready var _callsign_name: Label = $Story/Box/Callsign/Name
@onready var _story_tab: PanelContainer = $StoryTab
@onready var _fact_panel: PanelContainer = $Fact
@onready var _intel: VBoxContainer = $Story/Box/Intel
@onready var _fact: RichTextLabel = $Fact/Box/Words/Text
@onready var _fact_count: Label = $Fact/Box/Words/More/Label
@onready var _picture: Control = $Fact/Box/Picture
@onready var _destination: Label = $Fact/Box/Picture/Tag/Row/Label
@onready var _fact_tab: PanelContainer = $FactTab
@onready var _illustration: TextureRect = $Fact/Box/Picture/Mask/Illustration
@onready var _guide: Control = $Guide
@onready var _speech: PanelContainer = $Speech
@onready var _countdown_panel: PanelContainer = $Countdown
@onready var _ring: CountdownRing = $Countdown/Box/Ring
@onready var _count_number: Label = $Countdown/Box/Ring/Number
@onready var _go: Control = $Go
@onready var _go_button: Button = $Go/GoButton
@onready var _go_hint: Label = $Go/GoHint
@onready var _goals_panel: PanelContainer = $Goals
@onready var _goal_list: VBoxContainer = $Goals/Box/List
@onready var _goal_tab: PanelContainer = $GoalTab
@onready var _tip_panel: PanelContainer = $Tip
@onready var _tip: Label = $Tip/Row/Text

## False until the reveal has finished or been skipped. Until then LET'S GO and
## the ✕ are inert, and a tap finishes the reveal instead.
var _revealed := false
var _reveal_tween: Tween
## Seconds left on the countdown, or a negative number while it is not running.
var _remaining := -1.0
## Seconds the armed ✕ still waits, or zero while it is not armed.
var _close_wait := 0.0
## The router's scene change is deferred, so the screen can be asked to leave
## again in the frames before it goes. It leaves once.
var _leaving := false
## Seconds since the screen opened, for the minimum read.
var _open_time := 0.0
## True once the minimum read is over and LET'S GO answers a tap.
var _go_ready := false


func _ready() -> void:
	var index := GameState.scene_index
	var entry := CampaignData.scene(index)
	var accent := CampaignData.accent(index)

	_number.text = str(index)
	_mission.text = "ภารกิจที่ %d จาก %d" % [index, CampaignData.count()]
	_scene_title.text = entry["title"]
	_story.text = entry["story"]
	# Read, never drawn: see the header.
	_fact.text = highlight_numbers(GameState.quiz_entry()["fact"])
	_tip.text = entry["tip"]
	_fill_objectives(entry["objectives"])
	_fill_intel(index)
	_fact_count.text = "ข้อเท็จจริงที่ %d จาก %d · %s\nอยากรู้อีก? ดูได้ที่ปุ่ม “เรียนรู้เรื่องอวกาศ!” หน้าแรก" % [
		GameState.quiz_variant + 1, CampaignData.quiz_count(index), CampaignData.scene_name(index)
	]
	_destination.text = "ปลายทาง · %s" % CampaignData.scene_name(index)
	if ResourceLoader.exists(entry["illustration"]):
		_illustration.texture = load(entry["illustration"])
	else:
		_picture.hide()

	if GameState.player_name.is_empty():
		_callsign.hide()
		$Story/Box/Rule.hide()
	else:
		_callsign_name.text = "ผู้พิทักษ์ %s" % GameState.player_name

	_accent_wash.color = Color(accent, 0.05)
	# Duplicated so the recolour cannot leak into anything else.
	var disc: StyleBoxFlat = _number.get_theme_stylebox("normal").duplicate()
	disc.border_color = accent
	disc.shadow_color = Color(accent, 0.45)
	_number.add_theme_stylebox_override("normal", disc)

	_ring.fraction = 1.0
	_count_number.text = str(countdown_seconds())
	_go_button.pressed.connect(press_go)
	_close_button.pressed.connect(press_close)

	_hide_for_reveal()
	_reveal()
	_go_ready = min_read_seconds() <= 0.0
	_show_go_lock()


## The fact as BBCode, every number in it gold: 400, 28,000, 1 ใน 6.
static func highlight_numbers(fact: String) -> String:
	var plain := fact.replace("[", "[lb]")
	var numbers := RegEx.create_from_string("[0-9][0-9,.]*[0-9]|[0-9]")
	return numbers.sub(plain, "[color=#%s]$0[/color]" % NUMBER_COLOR.to_html(false), true)


## The story panel's mission intel, all read off the scene's wave table: how
## many ships, how long, and what to watch for (`CampaignData.watch_for`).
func _fill_intel(index: int) -> void:
	# The battle as it will really be fought: the staff settings and the
	# visitor's difficulty applied, so the intel never promises another fight.
	var table := CampaignData.battle_plan(index, GameState.difficulty_scale())
	var row := HBoxContainer.new()
	row.name = "Row"
	row.add_theme_constant_override("separation", 6)
	row.add_child(_chip("Ships", SAUCER_ICON, "ศัตรู %d ลำ" % table["count"]))
	row.add_child(_chip("Time", TIMER_ICON, "%d วินาที" % int(table["time_limit"])))
	_intel.add_child(row)
	_intel.add_child(_chip("Watch", WARNING_ICON, "ระวัง: %s" % CampaignData.watch_for(index)))


func _chip(chip_name: String, icon: Texture2D, text: String) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.name = chip_name
	chip.theme_type_variation = &"IntelChip"
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	var picture := TextureRect.new()
	picture.texture = icon
	picture.custom_minimum_size = Vector2(20, 20)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Label.new()
	label.name = "Label"
	label.text = text
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(0.9, 0.95, 1))
	row.add_child(picture)
	row.add_child(label)
	chip.add_child(row)
	return chip


## One row per objective, a gold star and the line, with a faint rule between.
func _fill_objectives(objectives: Array) -> void:
	var rule := StyleBoxLine.new()
	rule.color = Color(0.7, 0.55, 1, 0.3)
	rule.thickness = 1
	for i in objectives.size():
		if i > 0:
			var line := HSeparator.new()
			line.add_theme_stylebox_override("separator", rule)
			line.add_theme_constant_override("separation", 6)
			_goal_list.add_child(line)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var star := TextureRect.new()
		star.texture = STAR_ICON
		star.custom_minimum_size = Vector2(22, 22)
		star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := Label.new()
		label.name = "Text"
		label.text = objectives[i]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 17)
		label.add_theme_color_override("font_color", Color(0.96, 0.94, 1))
		row.add_child(star)
		row.add_child(label)
		_goal_list.add_child(row)


## Seconds from LET'S GO to the quiz (`Config`, `briefing_countdown_seconds`).
func countdown_seconds() -> int:
	return Config.get_int("timing", "briefing_countdown_seconds")


## Seconds the screen is up before LET'S GO answers (`briefing_min_read_seconds`).
func min_read_seconds() -> float:
	return Config.get_float("timing", "briefing_min_read_seconds")


func _process(delta: float) -> void:
	_open_time += delta
	if not _go_ready and _open_time >= min_read_seconds():
		_go_ready = true
		_show_go_lock()
	var auto := Config.get_float("timing", "briefing_auto_advance_seconds")
	if auto > 0.0 and _go_ready and _revealed and not is_counting() and not is_close_armed() \
			and not _leaving and _open_time >= min_read_seconds() + auto:
		press_go()
	if _close_wait > 0.0:
		_close_wait -= delta
		if _close_wait <= 0.0:
			_disarm_close()
	if _remaining < 0.0 or _leaving:
		return
	var shown := ceili(_remaining)
	_remaining -= delta
	_ring.fraction = maxf(_remaining, 0.0) / maxi(countdown_seconds(), 1)
	if _remaining <= 0.0:
		_launch()
		return
	var now := ceili(_remaining)
	if now != shown:
		_count_number.text = str(now)
		Audio.play("countdown")


func _unhandled_input(event: InputEvent) -> void:
	if not _revealed and _is_tap(event):
		_settle()


## LET'S GO. Inert until the minimum read is over; then the first tap starts
## the countdown, and a tap while it runs goes now.
func press_go() -> void:
	if not _revealed:
		_settle()
		return
	if not _go_ready:
		return
	_disarm_close()
	if is_counting() or countdown_seconds() <= 0:
		_launch()
		return
	_remaining = float(countdown_seconds())
	_ring.fraction = 1.0
	_count_number.text = str(countdown_seconds())
	_go_hint.text = "แตะอีกครั้งเพื่อไปเลย"
	Audio.play("countdown")


## The ✕. One stray tap must not throw away a child's run, so the first tap only
## arms it (red, with a hint) and stops the countdown; a second tap within
## CLOSE_CONFIRM_SECONDS leaves. LET'S GO or the timeout disarms it.
func press_close() -> void:
	if not _revealed:
		_settle()
		return
	if is_close_armed():
		_leave(exit_target, _exit_to_title)
		return
	_stop_countdown()
	_close_wait = CLOSE_CONFIRM_SECONDS
	_close_button.theme_type_variation = &"CloseArmed"
	_close_hint.show()


func is_counting() -> bool:
	return _remaining >= 0.0


func is_close_armed() -> bool:
	return _close_wait > 0.0


func is_go_ready() -> bool:
	return _go_ready


## LET'S GO faint and saying "read first" until the minimum read is over.
func _show_go_lock() -> void:
	_go_button.self_modulate.a = 1.0 if _go_ready else LOCKED_ALPHA
	if not is_counting():
		_go_hint.text = "แตะเพื่อเริ่ม" if _go_ready else "อ่านก่อนนะ…"


func _stop_countdown() -> void:
	_remaining = -1.0
	_ring.fraction = 1.0
	_count_number.text = str(countdown_seconds())
	_show_go_lock()


func _disarm_close() -> void:
	_close_wait = 0.0
	_close_button.theme_type_variation = &"CloseButton"
	_close_hint.hide()


func _launch() -> void:
	_ring.fraction = 0.0
	_leave(launch_target, SceneRouter.show_quiz)


func _leave(target: Callable, fallback: Callable) -> void:
	if _leaving:
		return
	_leaving = true
	_remaining = -1.0
	(target if target.is_valid() else fallback).call()


## Ends the run but keeps the signed-in name, as the title's PLAY expects.
func _exit_to_title() -> void:
	GameState.reset_campaign()
	SceneRouter.show_title()


## Everything the reveal brings in starts invisible, and the two buttons take no
## touch: an invisible button would swallow the tap meant to skip the reveal.
func _hide_for_reveal() -> void:
	for node in _revealed_nodes():
		node.modulate.a = 0.0
	for button in [_go_button, _close_button]:
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _reveal() -> void:
	# One parallel tween with a delay per step: a skip is a single `kill()`, and
	# the schedule above reads as the timeline it is.
	_reveal_tween = create_tween().set_parallel(true)
	_fade_in([_badge, _header, _close_button], HEADER_AT)
	_fade_in([_story_panel, _story_tab], STORY_AT)
	_fade_in([_fact_panel, _fact_tab], FACT_AT)
	_fade_in([_goals_panel, _goal_tab], GOALS_AT)
	_fade_in([_guide, _speech], GUIDE_AT)
	_fade_in([_countdown_panel, _go], START_AT)
	_fade_in([_tip_panel], TIP_AT)
	# Under the music rather than on top of it.
	_reveal_tween.tween_callback(Audio.play.bind("launch", -9.0)).set_delay(STORY_AT)
	_reveal_tween.tween_callback(_settle).set_delay(REVEAL_ENDS)


func _fade_in(nodes: Array, at: float) -> void:
	for node in nodes:
		_reveal_tween.tween_property(node, "modulate:a", 1.0, 0.35).set_delay(at)


## The fully revealed state, reached by the schedule finishing or by a tap.
func _settle() -> void:
	if _revealed:
		return
	_revealed = true
	if _reveal_tween != null and _reveal_tween.is_valid():
		_reveal_tween.kill()
	_photo.settle()
	for node in _revealed_nodes():
		node.modulate.a = 1.0
	for button in [_go_button, _close_button]:
		button.mouse_filter = Control.MOUSE_FILTER_STOP
	# Debug builds only, so Enter can drive the dev loop; a kiosk never shows a
	# focus ring nobody asked for.
	if OS.is_debug_build():
		_go_button.grab_focus()


func is_revealed() -> bool:
	return _revealed


func _revealed_nodes() -> Array[CanvasItem]:
	var nodes: Array[CanvasItem] = [
		_badge, _header, _close_button, _story_panel, _story_tab, _fact_panel,
		_fact_tab, _goals_panel, _goal_tab, _guide, _speech, _countdown_panel, _go,
		_tip_panel,
	]
	return nodes


func _is_tap(event: InputEvent) -> bool:
	return (
		(event is InputEventScreenTouch and event.pressed)
		# Not Godot's made-up mouse click from the same touch: one tap, once.
		or (event is InputEventMouseButton and event.pressed and event.device != InputEvent.DEVICE_ID_EMULATION)
		or event.is_action_pressed("ui_accept")
		or event.is_action_pressed("fire")
	)

