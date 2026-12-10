extends Control
class_name ItemButton
## One of the battle's item buttons, SHIELD, BOOST or NUKE (tickets 25-27, 44).
##
## A round, coloured, finger-sized button with a white icon, a count badge and
## its name underneath, drawn here rather than styled, so its states read at a
## glance across a hall:
##   ready    — full colour, the badge showing what is left
##   active   — a white ring draining round the rim as the effect runs out
##   holding  — (NUKE) a white ring filling round the rim while it is held
##   empty    — grey and faded, the badge at 0
##
## `hold_seconds` 0 fires on the touch (SHIELD, BOOST: a wasted one costs
## little). Above 0 (NUKE) the button must be held that long: lifting the finger,
## or sliding it off, before the ring is full cancels it, so an imprecise touch
## can never set it off. The button takes the touch (mouse_filter STOP), so a
## finger on it never aims or fires the turret.

signal activated(kind: String)

const DISC := 88.0
const BADGE := 30.0
const RING := 6.0

var kind: String = ""
var colour: Color = Color.WHITE
var icon: Texture2D
var title: String = ""
var hold_seconds: float = 0.0
var charges: int = 0
## 0..1 of the effect still to run, while it runs; 0 = not running.
var active_fraction: float = 0.0

var _held: bool = false
var _held_for: float = 0.0
## Who is holding it (ticket 37): a touch index, MOUSE, or NOBODY. Only that
## finger lifting, cancelling or sliding off ends the hold, so a second finger
## elsewhere on the screen can't cancel a NUKE being held.
const NOBODY := -1
const MOUSE := -2
## A key or a pad button (ticket 62).
const ACTION := -3
var _holder: int = NOBODY


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(DISC + 16.0, DISC + 34.0)
	# The real mouse sliding off; a finger sliding off is a ScreenDrag below.
	mouse_exited.connect(func() -> void:
		if _holder == MOUSE:
			_cancel_hold())


func usable() -> bool:
	return charges > 0 and active_fraction <= 0.0


## How far a hold has got, 0..1 (always 0 for a tap item).
func hold_progress() -> float:
	return 0.0 if hold_seconds <= 0.0 else clampf(_held_for / hold_seconds, 0.0, 1.0)


func is_holding() -> bool:
	return _held


## A finger (or the mouse) goes down on the button.
func press() -> void:
	if not usable():
		return
	if hold_seconds <= 0.0:
		activated.emit(kind)
		return
	_held = true
	_held_for = 0.0


## A key or a pad button down or up (ticket 62). It holds like a finger: NUKE
## still needs its full second, and letting go early cancels. A finger already
## holding keeps the hold.
func hold_with_action(down: bool) -> void:
	if down:
		if _holder == NOBODY:
			press()
			if _held:
				_holder = ACTION
	elif _holder == ACTION:
		release()


## It lifts: a hold not yet full is cancelled.
func release() -> void:
	_cancel_hold()


func _cancel_hold() -> void:
	_held = false
	_held_for = 0.0
	_holder = NOBODY
	queue_redraw()


func _process(delta: float) -> void:
	if _held:
		_held_for += delta
		if _held_for >= hold_seconds:
			_held = false
			_held_for = 0.0
			activated.emit(kind)
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		accept_event()
		if event.pressed and not event.canceled:
			if _holder == NOBODY:
				press()
				if _held:
					_holder = event.index
		elif event.index == _holder:
			release()
	elif event is InputEventScreenDrag:
		if event.index == _holder and not Rect2(Vector2.ZERO, size).has_point(event.position):
			_cancel_hold()
	elif event.device == InputEvent.DEVICE_ID_EMULATION:
		# The mouse click Godot makes up from finger 0: the touch above was the
		# press, so this would be a second one (a double SHIELD tap).
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if event.pressed:
			press()
			if _held:
				_holder = MOUSE
		elif _holder == MOUSE:
			release()


func refresh() -> void:
	queue_redraw()


func _draw() -> void:
	var centre := Vector2(size.x * 0.5, DISC * 0.5 + 4.0)
	var radius := DISC * 0.5
	var ready := usable()
	var fill := colour if ready or active_fraction > 0.0 else Color(0.32, 0.35, 0.42)
	var alpha := 1.0 if ready or active_fraction > 0.0 else 0.6
	# A dark rim first, so the disc reads against sky, sand or city alike.
	draw_circle(centre, radius + 3.0, Color(0.02, 0.03, 0.08, 0.85 * alpha))
	draw_circle(centre, radius, Color(fill, alpha))
	draw_circle(centre - Vector2(0, radius * 0.35), radius * 0.62, Color(1, 1, 1, 0.14 * alpha))
	if icon != null:
		var side := radius * 1.05
		draw_texture_rect(icon, Rect2(centre - Vector2(side, side) * 0.5, Vector2(side, side)), false, Color(1, 1, 1, alpha))
	# The ring: draining while active, filling while held.
	var ring := active_fraction if active_fraction > 0.0 else hold_progress()
	if ring > 0.0:
		draw_arc(centre, radius - RING * 0.5, -PI * 0.5, -PI * 0.5 + TAU * ring, 48, Color(1, 1, 1, 0.95), RING, true)
	# The count badge, top right.
	var badge := centre + Vector2(radius * 0.72, -radius * 0.72)
	draw_circle(badge, BADGE * 0.5 + 2.0, Color(0.02, 0.03, 0.08, 0.9))
	draw_circle(badge, BADGE * 0.5, Color(1, 1, 1) if charges > 0 else Color(0.55, 0.58, 0.65))
	var font := get_theme_default_font()
	var digits := str(charges)
	var digit_size := font.get_string_size(digits, HORIZONTAL_ALIGNMENT_CENTER, -1, 20)
	draw_string(font, badge + Vector2(-digit_size.x * 0.5, 7.0), digits, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.06, 0.08, 0.16))
	# The name under the disc, outlined for glare.
	var name_size := font.get_string_size(title, HORIZONTAL_ALIGNMENT_CENTER, -1, 18)
	var at := Vector2(size.x * 0.5 - name_size.x * 0.5, DISC + 28.0)
	draw_string_outline(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 6, Color(0.02, 0.03, 0.08))
	draw_string(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, alpha))
