class_name PuckButton
extends Control
## The big puck: light rays turning behind it, a squish and ice chips on every tap,
## money popping up where you tapped, little pucks falling behind it (more as income
## grows) and rink ice rising along the bottom as your hockey nation grows.

signal tapped(at: Vector2)

const RAY := Color(0.75, 0.9, 1.0, 0.055)
const GLOW := Color(0.55, 0.8, 1.0, 0.10)
const ICE := Color(0.80, 0.92, 1.0, 0.22)
const ICE_EDGE := Color(0.92, 0.97, 1.0, 0.45)
const CHIP := Color(0.90, 0.96, 1.0)

var texture: Texture2D
## Falling pucks a second (0-14).
var rain_rate := 0.0
## Ice along the bottom, 0..1 of the way to its highest.
var ice_level := 0.0

var _spin := 0.0
var _squash := 0.0
var _t := 0.0
var _chips: Array = []
var _rain: Array = []
var _rain_acc := 0.0
var _popups: Array = []
var _font: Font


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	_font = ThemeDB.fallback_font


func puck_center() -> Vector2:
	return size * 0.5 - Vector2(0, size.y * 0.03)


func puck_radius() -> float:
	return minf(size.x, size.y) * 0.36


func _gui_input(event: InputEvent) -> void:
	# Touches only (the mouse is turned into touches on desktop), so a tap counts once
	# and two fingers can tap at once.
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		var at: Vector2 = (event as InputEventScreenTouch).position
		if at.distance_to(puck_center()) <= puck_radius() * 1.08:
			_squash = 1.0
			for _i in range(6):
				_chips.append({"pos": at, "vel": Vector2(randf_range(-260.0, 260.0), randf_range(-420.0, -120.0)),
					"life": randf_range(0.4, 0.8), "size": randf_range(5.0, 10.0)})
			tapped.emit(at)
			accept_event()


## Text that floats up from where you tapped.
func popup(text: String, at: Vector2, color: Color = Color(1, 1, 1)) -> void:
	_popups.append({"pos": at + Vector2(randf_range(-20.0, 20.0), -30.0), "text": text, "life": 1.0, "color": color})
	if _popups.size() > 30:
		_popups.pop_front()


func _process(delta: float) -> void:
	_t += delta
	_spin += delta * 0.22
	_squash = move_toward(_squash, 0.0, delta * 7.0)
	var kept: Array = []
	for c in _chips:
		var chip: Dictionary = c
		chip["life"] = float(chip["life"]) - delta
		chip["vel"] = (chip["vel"] as Vector2) + Vector2(0, 900.0) * delta
		chip["pos"] = (chip["pos"] as Vector2) + (chip["vel"] as Vector2) * delta
		if float(chip["life"]) > 0.0:
			kept.append(chip)
	_chips = kept
	kept = []
	for p in _popups:
		var pop: Dictionary = p
		pop["life"] = float(pop["life"]) - delta
		pop["pos"] = (pop["pos"] as Vector2) + Vector2(0, -90.0) * delta
		if float(pop["life"]) > 0.0:
			kept.append(pop)
	_popups = kept
	_rain_acc += delta * clampf(rain_rate, 0.0, 14.0)
	while _rain_acc >= 1.0 and _rain.size() < 60:
		_rain_acc -= 1.0
		_rain.append({"pos": Vector2(randf() * size.x, -40.0), "speed": randf_range(110.0, 220.0), "size": randf_range(24.0, 40.0)})
	kept = []
	for r in _rain:
		var drop: Dictionary = r
		drop["pos"] = (drop["pos"] as Vector2) + Vector2(0, float(drop["speed"])) * delta
		if (drop["pos"] as Vector2).y < size.y + 40.0:
			kept.append(drop)
	_rain = kept
	queue_redraw()


func _draw() -> void:
	var c := puck_center()
	var r := puck_radius()
	# Light rays, two sets turning opposite ways.
	var reach := size.length()
	for set_i in range(2):
		var turn: float = _spin if set_i == 0 else -_spin * 0.7
		var count: int = 12 if set_i == 0 else 9
		for i in range(count):
			var a := turn + float(i) * TAU / float(count)
			var half: float = 0.09 if set_i == 0 else 0.06
			var pts := PackedVector2Array([c, c + Vector2(cos(a - half), sin(a - half)) * reach, c + Vector2(cos(a + half), sin(a + half)) * reach])
			draw_colored_polygon(pts, RAY)
	# Falling pucks behind everything else.
	if texture != null:
		for d in _rain:
			var drop: Dictionary = d
			var s := float(drop["size"])
			draw_texture_rect(texture, Rect2((drop["pos"] as Vector2) - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(1, 1, 1, 0.45))
	# Rink ice rising from the bottom.
	if ice_level > 0.001:
		var top := size.y * (1.0 - 0.28 * clampf(ice_level, 0.0, 1.0))
		var poly := PackedVector2Array()
		var steps := 24
		for i in range(steps + 1):
			var x := size.x * float(i) / float(steps)
			poly.append(Vector2(x, top + sin(_t * 1.3 + float(i) * 0.7) * 5.0))
		poly.append(Vector2(size.x, size.y))
		poly.append(Vector2(0, size.y))
		draw_colored_polygon(poly, ICE)
		for i in range(steps):
			draw_line(poly[i], poly[i + 1], ICE_EDGE, 3.0)
	# Glow and the puck (squished a little on a tap, breathing slowly otherwise).
	draw_circle(c, r * 1.22, GLOW)
	draw_circle(c, r * 1.08, GLOW)
	if texture != null:
		var k := 1.0 - 0.07 * _squash + 0.015 * sin(_t * 2.0)
		var half_size := Vector2(r, r) * k
		draw_texture_rect(texture, Rect2(c - half_size, half_size * 2.0), false)
	for ch in _chips:
		var chip: Dictionary = ch
		var s := float(chip["size"])
		draw_rect(Rect2((chip["pos"] as Vector2) - Vector2(s, s) * 0.5, Vector2(s, s)), Color(CHIP, clampf(float(chip["life"]) * 2.0, 0.0, 1.0)))
	for p in _popups:
		var pop: Dictionary = p
		var col: Color = pop["color"]
		col.a = clampf(float(pop["life"]) * 1.6, 0.0, 1.0)
		var pos: Vector2 = pop["pos"]
		draw_string_outline(_font, pos - Vector2(200, 0), String(pop["text"]), HORIZONTAL_ALIGNMENT_CENTER, 400.0, 34, 6, Color(0, 0, 0, col.a * 0.8))
		draw_string(_font, pos - Vector2(200, 0), String(pop["text"]), HORIZONTAL_ALIGNMENT_CENTER, 400.0, 34, col)
