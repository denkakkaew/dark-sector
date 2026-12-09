class_name CountdownRing
extends Control
## The mission briefing's MISSION STARTS IN ring: a dim track, and a bright arc
## over it that drains clockwise from the top as the countdown runs. The number
## is a Label child; this only draws the ring.

@export var thickness := 10.0
@export var track_color := Color(0.12, 0.2, 0.4, 1)
@export var arc_color := Color(0.3, 0.78, 1, 1)

## How much of the ring is lit: 1 is full, 0 is empty.
var fraction := 1.0:
	set(value):
		fraction = clampf(value, 0.0, 1.0)
		queue_redraw()


func _draw() -> void:
	var centre := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - thickness * 0.5
	draw_arc(centre, radius, 0.0, TAU, 72, track_color, thickness, true)
	if fraction > 0.0:
		var top := -PI * 0.5
		draw_arc(centre, radius, top, top + TAU * fraction, 72, arc_color, thickness, true)
