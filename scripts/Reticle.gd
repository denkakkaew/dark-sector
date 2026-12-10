extends Control
## The crosshair (ticket 36): exactly where the aiming finger (or the mouse) is,
## drawn the same frame with no smoothing, so it never lags or jumps behind it.
##
## Its ring is wider than a fingertip, so with a finger on the glass the ring and
## its ticks stay visible *around* it — the hand never hides where the shot goes.
## Small enough, at about 52 canvas px across, not to cover a far ship. A dark
## edge under the white keeps it readable under venue glare (ticket 13), and the
## centre dot brightens while firing. Game shows it only while something aims.

var reticle_pos: Vector2 = Vector2.ZERO
var firing: bool = false

const RADIUS: float = 26.0
const GAP: float = 5.0
const LINE_LEN: float = 13.0
const THICKNESS: float = 2.5
const EDGE: float = 2.0
const EDGE_COLOUR := Color(0.02, 0.03, 0.08, 0.85)


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	# Twice: a wider dark pass under the white one.
	for pass_ in [[EDGE_COLOUR, THICKNESS + EDGE * 2.0], [Color.WHITE, THICKNESS]]:
		var colour: Color = pass_[0]
		var width: float = pass_[1]
		draw_arc(reticle_pos, RADIUS, 0.0, TAU, 40, colour, width, true)
		var r := RADIUS + GAP
		for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(reticle_pos + dir * r, reticle_pos + dir * (r + LINE_LEN), colour, width, true)
	draw_circle(reticle_pos, 4.0, EDGE_COLOUR)
	draw_circle(reticle_pos, 2.5, Color(1.0, 0.45, 0.35) if firing else Color.WHITE)
