class_name RinkScene
extends Control
## A looping rink scene: boards, lines and ads slide past while a pixel-art player skates
## along juggling a puck on his blade. Used behind the title screen and on the loading screen.

const ICE := Color(0.86, 0.93, 0.98)
const ICE_SHADE := Color(0.74, 0.85, 0.94)
const BOARDS := Color(0.95, 0.96, 0.97)
const KICK := Color(0.98, 0.80, 0.22)
const RED_LINE := Color(0.86, 0.22, 0.22)
const BLUE_LINE := Color(0.22, 0.42, 0.86)

## Where the ice starts and his feet are, as fractions of the height.
var ice_at := 0.30
var feet_at := 0.86
## Where he skates across, as a fraction of the width.
var skater_x := 0.42
var jersey := Color(0.86, 0.22, 0.22)
## Size of one of his pixels (0 = from the height).
var pixel := 0.0
var _t := 0.0


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	# Pixel size grows with the scene so the skater fills a full screen as well as a strip.
	var px := pixel if pixel > 0.0 else clampf(h / 60.0, 6.0, 18.0)
	var ice_top := h * ice_at
	# Boards with the yellow kick plate, then the ice.
	draw_rect(Rect2(0, ice_top - 70.0, w, 70.0), BOARDS)
	draw_rect(Rect2(0, ice_top - 14.0, w, 14.0), KICK)
	draw_rect(Rect2(0, ice_top, w, h - ice_top), ICE)
	# Lines and scratches slide left: he's skating right.
	var speed := 260.0
	var scroll := fmod(_t * speed, 900.0)
	for i in range(-1, 3):
		var x := float(i) * 900.0 - scroll
		draw_rect(Rect2(x, ice_top, 14.0, h - ice_top), BLUE_LINE)
		draw_rect(Rect2(x + 450.0, ice_top, 14.0, h - ice_top), RED_LINE)
		# Ad panels on the boards.
		draw_rect(Rect2(x + 120.0, ice_top - 60.0, 200.0, 36.0), Color(0.22, 0.42, 0.86, 0.85))
		draw_rect(Rect2(x + 570.0, ice_top - 60.0, 200.0, 36.0), Color(0.86, 0.22, 0.22, 0.85))
	var scratch := fmod(_t * speed, 160.0)
	for i in range(-1, int(w / 160.0) + 2):
		var sx := float(i) * 160.0 - scratch
		draw_rect(Rect2(sx, ice_top + h * 0.45 + float(i % 3) * 30.0, 50.0, 3.0), ICE_SHADE)
	# The skater, built from big pixels; his feet are at (cx, feet).
	var cx := w * skater_x
	var feet := h * feet_at
	var stride := sin(_t * 7.0)
	var bob := absf(sin(_t * 7.0)) * 0.5
	var p := func(x: float, y: float, ww: float, hh: float, c: Color) -> void:
		draw_rect(Rect2(cx + x * px, feet + (y - bob) * px, ww * px, hh * px), c)
	var dark := Color(0.10, 0.11, 0.14)
	var skin := Color(0.93, 0.76, 0.62)
	var white := Color(0.97, 0.97, 0.97)
	var steel := Color(0.80, 0.84, 0.88)
	# Shadow.
	draw_rect(Rect2(cx - 7.0 * px, feet + 0.4 * px, 22.0 * px, 1.0 * px), Color(0.55, 0.66, 0.78, 0.6))
	# Spray off the back skate.
	for i in range(4):
		var k := fmod(_t * 3.0 + float(i) * 0.25, 1.0)
		draw_rect(Rect2(cx + (-6.0 - k * 10.0 + stride * 3.0) * px, feet - (k * 3.0 - k * k * 2.0) * px, px * 0.8, px * 0.8), Color(1, 1, 1, 1.0 - k))
	# Legs: back leg first, then front.
	for side in [-1.0, 1.0]:
		var lx: float = stride * 4.5 * side
		p.call(lx * 0.45 - 1.0, -12.0, 3.0, 5.0, dark)   # pants leg
		p.call(lx - 1.0, -7.0, 3.0, 4.0, jersey)        # socks
		p.call(lx - 2.0, -3.0, 5.0, 2.0, dark)           # skate boot
		p.call(lx - 2.0, -1.0, 6.0, 1.0, steel)          # blade
	# Body leaning forward.
	p.call(-3.0, -16.0, 8.0, 4.0, dark)                  # pants
	p.call(-1.0, -26.0, 9.0, 10.0, jersey)              # jersey
	p.call(-1.0, -21.0, 9.0, 1.0, white)                 # stripe
	p.call(2.0, -26.0, 2.0, 2.0, white)                  # number patch
	# Head: helmet, face, visor.
	p.call(2.0, -31.0, 7.0, 5.0, dark)
	p.call(6.0, -29.0, 3.0, 3.0, skin)
	p.call(7.0, -30.0, 3.0, 1.0, Color(0.6, 0.8, 1.0, 0.8))
	# Arms reaching down to the stick.
	p.call(6.0, -24.0, 4.0, 2.0, jersey)
	p.call(9.0, -22.0, 3.0, 2.0, dark)                   # gloves
	# Stick: from the gloves down and ahead to the blade, swinging a little as he stickhandles.
	var handle := sin(_t * 10.0) * 0.8
	for i in range(11):
		var k := float(i) / 10.0
		p.call(10.0 + k * (5.0 + handle), -21.0 + k * 20.0, 1.0, 2.0, Color(0.55, 0.36, 0.20))
	p.call(14.0 + handle, -1.0, 5.0, 1.0, dark)          # blade (taped)
	# The puck juggled on the blade.
	var hop := absf(sin(_t * 5.0))
	var puck_y := -2.0 - hop * 9.0
	p.call(15.0 + handle, puck_y, 3.0, 1.5, dark)
	# Its shadow on the ice.
	draw_rect(Rect2(cx + (15.0 + handle) * px, feet + 0.2 * px, 3.0 * px * (1.0 - hop * 0.4), 0.6 * px), Color(0.5, 0.6, 0.7, 0.5))
