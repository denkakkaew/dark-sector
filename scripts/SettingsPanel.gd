extends Control
## The title's SETTINGS pop-up: sound and difficulty, for the visitor.
##
## Everything here is a *session* choice. The values live where they act —
## volume on the audio buses (`Audio`), difficulty in `GameState` — so this panel
## holds no state of its own, and `IdleWatch` putting those back to their
## defaults is enough to undo whatever the last child chose here.
##
## Staff settings (difficulty tuning, wave counts, idle timeout) are a separate,
## protected screen — a different ticket — and deliberately not reachable from
## here.
##
## The difficulty picker is live but **has no effect on play yet**: the modes
## themselves are a later ticket. See `GameState.difficulty`.

signal closed

@onready var _dim: ColorRect = $Dim
@onready var _music: HSlider = $Center/Card/Box/Volume/MusicSlider
@onready var _effects: HSlider = $Center/Card/Box/Volume/EffectsSlider
@onready var _mute: Button = $Center/Card/Box/MuteButton
@onready var _easy: Button = $Center/Card/Box/Difficulty/Easy
@onready var _medium: Button = $Center/Card/Box/Difficulty/Medium
@onready var _hard: Button = $Center/Card/Box/Difficulty/Hard
@onready var _close: Button = $Center/Card/Box/CloseButton


func _ready() -> void:
	hide()
	_music.value_changed.connect(func(v: float) -> void: Audio.set_volume_fraction("Music", v / 100.0))
	_effects.value_changed.connect(func(v: float) -> void: Audio.set_volume_fraction("SFX", v / 100.0))
	# Let go of the effects slider and hear the level it is now at — the music
	# answers for itself, but effects are silent until something happens.
	_effects.drag_ended.connect(func(_changed: bool) -> void: Audio.play("ui_click"))
	_mute.toggled.connect(Audio.set_muted)
	# The title and the battle have their own MUTE (ticket 60); all agree.
	Audio.muted_changed.connect(_mute.set_pressed_no_signal)
	_easy.pressed.connect(_choose.bind(GameState.Difficulty.EASY))
	_medium.pressed.connect(_choose.bind(GameState.Difficulty.MEDIUM))
	_hard.pressed.connect(_choose.bind(GameState.Difficulty.HARD))
	_close.pressed.connect(close)
	_dim.gui_input.connect(_on_dim_input)


## Show the panel with the controls reading the current values, which may have
## been changed by the idle reset since it was last open.
func open() -> void:
	_music.set_value_no_signal(Audio.volume_fraction("Music") * 100.0)
	_effects.set_value_no_signal(Audio.volume_fraction("SFX") * 100.0)
	_mute.set_pressed_no_signal(Audio.is_muted())
	# All three set, not just the chosen one: setting a grouped button without its
	# signal does not un-press the others.
	_easy.set_pressed_no_signal(GameState.difficulty == GameState.Difficulty.EASY)
	_medium.set_pressed_no_signal(GameState.difficulty == GameState.Difficulty.MEDIUM)
	_hard.set_pressed_no_signal(GameState.difficulty == GameState.Difficulty.HARD)
	show()
	Controls.offer_focus(_close)


## Esc or a pad's B (ticket 62) closes it, like a tap on the dim.
func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	if not visible:
		return
	hide()
	closed.emit()


func _choose(level: GameState.Difficulty) -> void:
	GameState.difficulty = level


func _on_dim_input(event: InputEvent) -> void:
	var tapped: bool = (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventScreenTouch and event.pressed)
	if tapped:
		accept_event()
		close()
