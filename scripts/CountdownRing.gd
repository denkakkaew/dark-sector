class_name CountdownRing
extends Control
## The mission briefing's MISSION STARTS IN ring: a dim track, and a bright arc
## over it that drains clockwise from the top as the countdown runs. Broken into
## dashes, after the briefing reference. The number is a Label child; this only
## draws the ring.

@export var thickness := 10.0
@export var track_color := Color(0.12, 0.2, 0.4, 1)
@export var arc_color := Color(0.3, 0.78, 1, 1)
## How many dashes the ring is broken into; 0 draws one unbroken ring.
@export var segments := 10
## The gap between dashes, in radians.
@export var gap := 0.16

## How much of the ring is lit: 1 is full, 0 is empty.
var fraction := 1.0:
	set(value):
		fraction = clampf(value, 0.0, 1.0)
		queue_redraw()

const TOP := -PI * 0.5


func _draw() -> void:
	var centre := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - thickness
	var lit_end := TOP + TAU * fraction
	var glow := Color(arc_color, 0.25)
	for dash in _dashes():
		draw_arc(centre, radius, dash.x, dash.y, 16, track_color, thickness, true)
		var end := minf(dash.y, lit_end)
		if end > dash.x:
			draw_arc(centre, radius, dash.x, end, 16, glow, thickness * 1.9, true)
			draw_arc(centre, radius, dash.x, end, 16, arc_color, thickness, true)


## Each dash as (start, end) angles, clockwise from the top.
func _dashes() -> Array[Vector2]:
	var dashes: Array[Vector2] = []
	if segments <= 0:
		dashes.append(Vector2(TOP, TOP + TAU))
		return dashes
	var step := TAU / segments
	for i in segments:
		var start := TOP + i * step + gap * 0.5
		dashes.append(Vector2(start, start + step - gap))
	return dashes
