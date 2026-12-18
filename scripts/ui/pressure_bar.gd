class_name PressureBar
extends Control
## The game's pressure meter: fills from the middle toward whichever team is pressing
## (away on the left, home on the right, as on the scoreboard). The outer marks show
## where a team gets pinned in its own end.

const BG := Color(0.11, 0.14, 0.17)
const EDGE := Color(0.3, 0.36, 0.4)
const PRESS := Color(0.88, 0.58, 0.25)
const PINNED := Color(0.92, 0.42, 0.36)

var pressure := 0.0:
	set(v):
		pressure = clampf(v, -1.0, 1.0)
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(0, 18)


func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(0, 0, w, h), BG)
	var mid := w * 0.5
	# Home pressing = positive = fills to the right.
	var reach := pressure * mid
	var colour := PINNED if absf(pressure) > QuickSim.HEMMED else PRESS
	if reach >= 0.0:
		draw_rect(Rect2(mid, 2, reach, h - 4), colour)
	else:
		draw_rect(Rect2(mid + reach, 2, -reach, h - 4), colour)
	draw_line(Vector2(mid, 0), Vector2(mid, h), EDGE, 2.0)
	for side in [-1.0, 1.0]:
		var x: float = mid + float(side) * QuickSim.HEMMED * mid
		draw_line(Vector2(x, 0), Vector2(x, h), EDGE, 1.0)
	draw_rect(Rect2(0, 0, w, h), EDGE, false, 1.0)
