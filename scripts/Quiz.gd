extends Control
## Storyboard screen 4: one question about the fact the briefing just showed,
## and the answer charges the energy meter the battle is fought on.
##
## Correct → a full meter and a score bonus. Wrong → the meter charges to ~70%
## and the right answer is shown, warmly. There is no other penalty: the
## storyboard is firm that kids can't lose here, only learn. The rule itself
## lives in `GameState.record_quiz_answer()`; this screen only presents it.
##
## Tracker tickets 14, 15 and 18 shape the screen:
## - The meter is `EnergyMeter`, the one the battle's top bar shows, and the
##   result panel names what the answer charged ("พลังงาน 100%", "+500 คะแนน").
##   Before the answer, the same panel says what each outcome is worth.
## - After the answer the screen waits. The result panel shows whether it was
##   right, the right answer, and the question's own fact as the explanation (the
##   approved text the briefing showed; nothing new is written here). NEXT stays
##   inert for `Config`'s `quiz_min_read_seconds`, then the child taps it.
## - Nothing moves on by itself unless `quiz_auto_advance_seconds` is set. An
##   abandoned screen is `IdleWatch`'s job.
##
## Everything is driven from `_process`, like the briefing, so a test can step it.

const LETTERS: PackedStringArray = ["ก", "ข", "ค", "ง"]
const BriefingScript := preload("res://scripts/Briefing.gd")
const CHECK_ICON := preload("res://assets/ui/icons/check.svg")
const BULB_ICON := preload("res://assets/ui/icons/bulb.svg")
## Seconds the meter takes to fill to what the answer earned.
const FILL_SECONDS := 0.6
## How faint NEXT sits while the child is still reading.
const LOCKED_ALPHA := 0.45
## Pills that are neither the right answer nor the child's pick fade back.
const DIM_ALPHA := 0.45

## Where NEXT leads. Empty means the battle. Tests set it to stay on this screen.
var launch_target := Callable()

enum Step { ASKING, REVIEW, COUNTING, LEAVING }

@onready var _accent_wash: ColorRect = $AccentWash
@onready var _number: Label = $Badge/Row/Number
@onready var _mission: Label = $Badge/Row/Words/Mission
@onready var _scene_title: Label = $Badge/Row/Words/SceneTitle
@onready var _energy: EnergyMeter = $Energy
@onready var _speech: Label = $Speech/Label
@onready var _question: Label = $Question/Box/Text
@onready var _picture: Control = $Question/Box/Row/Picture
@onready var _illustration: TextureRect = $Question/Box/Row/Picture/Mask/Illustration
@onready var _answers: VBoxContainer = $Question/Box/Row/Answers
@onready var _result_panel: PanelContainer = $Result
@onready var _result_tab: PanelContainer = $ResultTab
@onready var _result_tab_label: Label = $ResultTab/Row/Label
@onready var _title_icon: TextureRect = $Result/Box/Title/Icon
@onready var _title: Label = $Result/Box/Title/Label
@onready var _energy_line: Label = $Result/Box/Charge/Lines/Energy
@onready var _score_line: Label = $Result/Box/Charge/Lines/Score
@onready var _battery: TextureRect = $Result/Box/Charge/Battery
@onready var _answer_line: Label = $Result/Box/Answer
@onready var _rule: Control = $Result/Box/Rule
@onready var _lead: Label = $Result/Box/Lead
@onready var _fact: RichTextLabel = $Result/Box/Fact
@onready var _next: Button = $NextButton
@onready var _next_hint: Label = $NextHint

var _step := Step.ASKING
var _correct_index := 0
## Seconds since the answer was chosen.
var _review_time := 0.0
var _next_ready := false
## Seconds left on the countdown into the battle, while counting.
var _remaining := 0.0


func _ready() -> void:
	var index := GameState.scene_index
	var scene := CampaignData.scene(index)
	# The variant the briefing just showed, drawn once per scene by the router,
	# so this screen asks about the fact the player actually read.
	var entry := GameState.quiz_entry()
	_correct_index = entry["correct"]
	_question.text = entry["question"]

	_number.text = str(index)
	_mission.text = "ภารกิจที่ %d จาก %d" % [index, CampaignData.count()]
	_scene_title.text = scene["title"]
	var accent := CampaignData.accent(index)
	_accent_wash.color = Color(accent, 0.05)
	var disc: StyleBoxFlat = _number.get_theme_stylebox("normal").duplicate()
	disc.border_color = accent
	disc.shadow_color = Color(accent, 0.45)
	_number.add_theme_stylebox_override("normal", disc)

	if ResourceLoader.exists(scene["illustration"]):
		_illustration.texture = load(scene["illustration"])
	else:
		_picture.hide()

	var answers: Array = entry["answers"]
	for i in _answers.get_child_count():
		var button: Button = _answers.get_child(i)
		if i >= answers.size():
			button.hide()
			continue
		button.text = answers[i]
		button.get_node("Letter").text = LETTERS[i]
		button.pressed.connect(press_answer.bind(i))

	# The meter starts empty and fills to what the answer earns, so the reward
	# reads as the thing being carried into the fight.
	_energy.show_energy(0.0, GameState.MAX_ENERGY, false)
	_show_stakes()

	_next.pressed.connect(press_next)
	_next.modulate.a = 0.0
	_next.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next.focus_mode = Control.FOCUS_NONE
	_next_hint.text = ""
	# For keys and a pad (ticket 62): the first answer takes focus.
	Controls.offer_focus(_answers.get_child(0))


## Before the answer: what each outcome is worth, in the meter's own words.
func _show_stakes() -> void:
	_result_panel.theme_type_variation = &"GoalPanel"
	_result_tab.theme_type_variation = &"GoalChip"
	_result_tab_label.text = "รางวัล"
	_title_icon.texture = EnergyMeter.ICON
	_title.text = "ตอบให้ถูกนะ!"
	_battery.modulate = Color(1, 1, 1, 0.5)
	_energy_line.text = "ตอบถูก: %s" % energy_text(1.0)
	_score_line.text = bonus_text()
	_answer_line.text = "ตอบผิด: %s\nไม่เป็นไรนะ ยังได้ลุยต่อ!" % energy_text(GameState.PARTIAL_ENERGY)
	for node in [_rule, _lead, _fact]:
		node.hide()


## "พลังงาน 70%": the meter's word and its percentage, used for every line that
## says what the answer charged.
static func energy_text(fraction: float) -> String:
	return "%s %s" % [EnergyMeter.LABEL, EnergyMeter.percent_text(fraction)]


static func bonus_text() -> String:
	return "+%d คะแนน" % GameState.QUIZ_BONUS


func _process(delta: float) -> void:
	match _step:
		Step.REVIEW:
			_review_time += delta
			var min_read := Config.get_float("timing", "quiz_min_read_seconds")
			if not _next_ready and _review_time >= min_read:
				_unlock_next()
			var auto := Config.get_float("timing", "quiz_auto_advance_seconds")
			if _next_ready and auto > 0.0 and _review_time >= min_read + auto:
				press_next()
		Step.COUNTING:
			var shown := ceili(_remaining)
			_remaining -= delta
			if _remaining <= 0.0:
				_launch()
				return
			var now := ceili(_remaining)
			if now != shown:
				_show_count(now)
				Audio.play("countdown")


## An answer pill. The first tap is the answer; any later tap does nothing.
func press_answer(chosen: int) -> void:
	if _step != Step.ASKING or chosen < 0 or chosen >= GameState.quiz_entry()["answers"].size():
		return
	_step = Step.REVIEW
	_review_time = 0.0
	var correct := chosen == _correct_index
	GameState.record_quiz_answer(correct)
	# A rising arpeggio, or a soft two-note shrug. Never a buzzer: a kid cannot
	# lose here, and a buzzer is the sound of being told off.
	Audio.play("quiz_correct" if correct else "quiz_wrong", 1.0)

	_mark_answers(chosen, correct)
	_energy.show_energy(GameState.energy, GameState.MAX_ENERGY, true, FILL_SECONDS)
	_show_result(correct)

	_next.modulate.a = LOCKED_ALPHA
	_next_hint.text = "อ่านก่อนนะ…"
	if Config.get_float("timing", "quiz_min_read_seconds") <= 0.0:
		_unlock_next()


## NEXT. Inert until the minimum read is over; then it starts the countdown into
## the battle, and a tap while that runs goes at once.
func press_next() -> void:
	match _step:
		Step.REVIEW:
			if not _next_ready:
				return
			var seconds := Config.get_int("timing", "quiz_countdown_seconds")
			if seconds <= 0:
				_launch()
				return
			_step = Step.COUNTING
			_remaining = float(seconds)
			_show_count(seconds)
			_next_hint.text = "แตะอีกครั้งเพื่อไปเลย"
			Audio.play("countdown")
		Step.COUNTING:
			_launch()


func is_reviewing() -> bool:
	return _step == Step.REVIEW or _step == Step.COUNTING


func is_next_ready() -> bool:
	return _next_ready


func is_counting() -> bool:
	return _step == Step.COUNTING


func _unlock_next() -> void:
	_next_ready = true
	_next.modulate.a = 1.0
	_next.mouse_filter = Control.MOUSE_FILTER_STOP
	_next_hint.text = "แตะเพื่อไปต่อ"
	# Focus only in a debug build or for keys and a pad (ticket 62): a touch
	# kiosk never shows a focus ring nobody asked for.
	_next.focus_mode = Control.FOCUS_ALL
	if is_inside_tree():
		Controls.offer_focus(_next)


func _show_count(seconds: int) -> void:
	_next.text = "ไปใน %d" % seconds


func _mark_answers(chosen: int, correct: bool) -> void:
	for i in _answers.get_child_count():
		var button: Button = _answers.get_child(i)
		# Left looking live but inert (`_step` guards it): `disabled` would grey
		# out the colour that says which answer was right.
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if i == _correct_index:
			button.theme_type_variation = &"AnswerRight"
			button.icon = CHECK_ICON
			button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			button.add_theme_constant_override("icon_max_width", 30)
		elif i == chosen and not correct:
			button.theme_type_variation = &"AnswerWrong"
		else:
			button.modulate.a = DIM_ALPHA


## After the answer: right or not, what it charged, the right answer if it was
## missed, and the fact as the explanation.
func _show_result(correct: bool) -> void:
	var entry := GameState.quiz_entry()
	_battery.modulate = Color.WHITE
	_result_tab_label.text = "ผลลัพธ์"
	if correct:
		_result_panel.theme_type_variation = &"FactPanel"
		_result_tab.theme_type_variation = &"FactChip"
		_title_icon.texture = CHECK_ICON
		_title.text = "ถูกต้อง!"
		_energy_line.text = "%sเต็ม %s" % [EnergyMeter.LABEL, EnergyMeter.percent_text(1.0)]
		_score_line.text = bonus_text()
		_score_line.show()
		_answer_line.hide()
		_speech.text = "เก่งมาก!\nจำได้แม่นเลย"
	else:
		_result_panel.theme_type_variation = &"ReviewPanel"
		_result_tab.theme_type_variation = &"ReviewChip"
		_title_icon.texture = BULB_ICON
		_title.text = "เกือบแล้ว!"
		_energy_line.text = energy_text(GameState.energy_fraction())
		_score_line.hide()
		_answer_line.text = "คำตอบที่ถูก: %s · %s" % [
			LETTERS[_correct_index], entry["answers"][_correct_index]
		]
		_answer_line.show()
		_speech.text = "ไม่เป็นไร!\nอ่านข้อ\u2060เท็จ\u2060จริงอีกที\nแล้วไปลุย\u2060กันเลย!"
	_fact.text = BriefingScript.highlight_numbers(entry["fact"])
	for node in [_rule, _lead, _fact]:
		node.show()


func _launch() -> void:
	if _step == Step.LEAVING:
		return
	_step = Step.LEAVING
	Audio.play("launch")
	(launch_target if launch_target.is_valid() else SceneRouter.start_battle).call()
