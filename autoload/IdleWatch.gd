extends Node
## The kiosk's way of putting itself away.
##
## Phase 8 left the machine with no way out of a run: a player who walks off
## mid-scene leaves it on an outcome card, or halfway through a briefing, until
## somebody touches it. The attract screen never comes back on its own, so the
## next child in the queue arrives at a stranger's dead game rather than at the
## title.
##
## This watches for the absence of input and takes the kiosk home. It is an
## autoload because the thing it measures — "nobody has touched this in a while"
## — spans every screen, and because the screens most likely to be abandoned are
## exactly the ones that have paused the tree.
##
## Deliberately *not* a countdown on the last action: it is a countdown on the
## last input of any kind, which a player who is reading is still producing at
## the tiny scale of a finger resting on the glass. Hence the warning below,
## rather than a shorter timeout.

## The shipped default of `[timing] idle_seconds`, which staff can change on the
## staff screen (ticket 50); the live value is `idle_seconds()`.
##
## Seconds of no input at all before the kiosk resets itself. Long, because the
## briefing is a screen kids are *supposed* to sit still in front of and reading
## it is not idling.
##
## The briefing and the quiz's answer review both wait for a tap and never move
## on by themselves (unless `Config`'s `timing` auto-advance settings are set),
## so this is what takes an abandoned one home. Each is one screen's worth of
## reading, and the tap that leaves it is input, which restarts the clock.
const IDLE_SECONDS: float = 90.0
## How long the "still there?" card is up before the reset. Counted inside
## IDLE_SECONDS, not added to it. The default of `[timing] idle_warning_seconds`.
const WARNING_SECONDS: float = 12.0

## Emitted when the kiosk has taken itself back to the title. Nothing listens
## yet; it is here so a future attract mode can restart itself cleanly.
signal reset_to_title

var _idle_time: float = 0.0
## True once the title's quiet reset has run this idle spell; the next input
## re-arms it.
var _title_reset_done: bool = false
## Is the title showing? Tests swap it so `_process()` can run without a scene.
var title_check: Callable = Callable()
## Where a reset goes. Tests swap it so nothing changes scene.
var reset_target: Callable = Callable()
var _layer: CanvasLayer
var _card: PanelContainer
var _message: Label


func _ready() -> void:
	# The screens this exists for — the game-over card, the scene-cleared card —
	# have paused the tree. A pausable watchdog would stop counting at precisely
	# the moment it is needed.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_warning()


func _input(event: InputEvent) -> void:
	# Purely an observer: the event is never marked handled, so gameplay,
	# buttons and the sign-in keyboard all see it exactly as before.
	if is_noise(event):
		return
	_idle_time = 0.0
	_title_reset_done = false
	if _layer.visible:
		_layer.hide()


## Input that isn't a person (ticket 62): a gamepad stick resting inside its
## deadzone. A worn stick drifts and reports a trickle of tiny motions, which
## would otherwise hold off the idle reset forever.
func is_noise(event: InputEvent) -> bool:
	return event is InputEventJoypadMotion and absf(event.axis_value) <= Controls.deadzone()


func _process(delta: float) -> void:
	# The title *is* where being idle is the correct state: no warning and no
	# reload. But a visitor can leave things on it (the settings pop-up open,
	# the sound muted, Hard chosen, their name signed in), so after the same
	# idle time it puts those back quietly, once per idle spell.
	if _is_title():
		if _layer.visible:
			_layer.hide()
		if not _title_reset_done:
			_idle_time += delta
			if _idle_time >= idle_seconds():
				_quiet_title_reset()
		return

	_idle_time += delta
	var remaining := idle_seconds() - _idle_time
	if remaining <= 0.0:
		_reset()
	elif remaining <= warning_seconds():
		_show_warning(remaining)


## Seconds of no input before a reset: staff's `[timing] idle_seconds`.
func idle_seconds() -> float:
	return Config.get_float("timing", "idle_seconds")


## The countdown's length, kept a second short of the whole idle time.
func warning_seconds() -> float:
	return minf(Config.get_float("timing", "idle_warning_seconds"), idle_seconds() - 1.0)


## Seconds of idle so far, for tests.
func idle_time() -> float:
	return _idle_time


func is_warning_shown() -> bool:
	return _layer.visible


func _is_title() -> bool:
	return title_check.call() if title_check.is_valid() else _on_title()


## The title's reset: the visitor's choices and name go, the screen stays.
## Not a session (nothing was played) and no card (nobody is there to read it).
func _quiet_title_reset() -> void:
	_title_reset_done = true
	_idle_time = 0.0
	GameState.player_name = ""
	GameState.difficulty = GameState.Difficulty.MEDIUM
	Audio.reset_to_defaults()
	var current := get_tree().current_scene
	if current != null and current.has_method("on_idle_reset"):
		current.on_idle_reset()


func _on_title() -> bool:
	var current := get_tree().current_scene
	return current != null and current.scene_file_path == SceneRouter.TITLE


## Back to the attract screen with nothing of the last player left on it.
##
## The name goes too. A kiosk that returns to the title still holding "MAYA"
## would hand her sign-in — and her place on the board — to whoever walks up
## next, which is the one thing the sign-in screen exists to prevent. So do the
## settings panel's choices: the next child should not find the kiosk muted, or
## on Hard, because the last one left it that way.
func _reset() -> void:
	_idle_time = 0.0
	_layer.hide()
	GameState.reset_campaign()
	GameState.player_name = ""
	GameState.difficulty = GameState.Difficulty.MEDIUM
	Audio.reset_to_defaults()
	# An abandoned visit is still a visit: logged as idle (ticket 40).
	SessionLog.end_run("idle")
	# Config's display section is deliberately left alone: it is the venue's
	# tuning (ticket 13), set by staff, not a visitor's choice.
	if reset_target.is_valid():
		reset_target.call()
	else:
		SceneRouter.show_title()
	reset_to_title.emit()


func _show_warning(remaining: float) -> void:
	_message.text = "ยังอยู่ไหม?\nแตะหน้าจอเพื่อเล่นต่อ\n\n%d" % ceili(remaining)
	if not _layer.visible:
		_layer.show()


## Built in code rather than as a scene: it belongs to the autoload, and a
## `.tscn` for it would be one more file that has to be kept in the tree of
## every screen it can appear over.
func _build_warning() -> void:
	_layer = CanvasLayer.new()
	# Above the HUD (layer 0) and above the outcome cards inside it.
	_layer.layer = 100
	_layer.hide()
	add_child(_layer)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.02, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	# The card is a notice, not a button. Letting it eat input would mean the
	# touch that dismisses it is also a touch the game never sees.
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(dim)

	_card = PanelContainer.new()
	_card.set_anchors_preset(Control.PRESET_CENTER)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.1, 0.18, 0.96)
	style.border_color = Color(0.35, 0.68, 1.0)
	style.set_border_width_all(3)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(46)
	_card.add_theme_stylebox_override("panel", style)
	_layer.add_child(_card)

	_message = Label.new()
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.add_theme_font_size_override("font_size", 36)
	_message.add_theme_color_override("font_color", Color(0.93, 0.97, 1.0))
	_card.add_child(_message)

	# PRESET_CENTER sizes off the node's rect, which is only known once the label
	# has its font — so the card re-centres itself whenever that changes.
	_card.resized.connect(_centre_card)


func _centre_card() -> void:
	var screen := _layer.get_viewport().get_visible_rect().size
	_card.position = (screen - _card.size) * 0.5
