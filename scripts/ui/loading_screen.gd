class_name LoadingScreen
extends Control
## Full-screen loading: a pixel-art player skating along (the ice and boards slide past),
## juggling a puck on his blade, with a status line, an overall bar, a bar for the
## current step and rotating tips. Used for new careers, loading and catching up.

const BG := Color(0.05, 0.08, 0.13)
const ICE := Color(0.86, 0.93, 0.98)
const ICE_SHADE := Color(0.74, 0.85, 0.94)
const BOARDS := Color(0.95, 0.96, 0.97)
const KICK := Color(0.98, 0.80, 0.22)
const RED_LINE := Color(0.86, 0.22, 0.22)
const BLUE_LINE := Color(0.22, 0.42, 0.86)
const INK := Color(0.95, 0.96, 0.92)
const INK_DIM := Color(0.64, 0.70, 0.76)
const ACCENT := Color(0.98, 0.66, 0.26)
const TIPS := [
	"Tap the puck: clicks make money and talent for tonight's class.",
	"Every night at 7 p.m. the year turns: all the tournaments play and your new class arrives.",
	"Prospects pop up on the puck screen. Elite ones are gold: catch them!",
	"Build in one town to make a hotbed, or spread out to lift the whole nation.",
	"Rinks and leagues move your nation's bell curve: more kids out at the far end.",
	"The puck of the day shapes the kids born that day.",
	"A golden puck can mean a power play: income x7.",
	"Small nations start without a single league player. Every pro you produce is earned.",
]

var _t := 0.0
var _tip_t := 0.0
var _tip_i := 0
var _jersey := Color(0.86, 0.22, 0.22)
var _title: Label
var _status: Label
var _overall: ProgressBar
var _step: ProgressBar
var _tip: Label
var _anim: Control


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 14)
	add_child(box)
	var top_pad := Control.new()
	top_pad.custom_minimum_size = Vector2(0, 120)
	box.add_child(top_pad)
	_title = _make_label("Building your hockey world", 32, INK)
	box.add_child(_title)
	_anim = Control.new()
	_anim.custom_minimum_size = Vector2(0, 420)
	_anim.clip_contents = true
	_anim.draw.connect(_draw_rink)
	box.add_child(_anim)
	_status = _make_label("", 22, INK)
	box.add_child(_status)
	var bars := MarginContainer.new()
	for side in ["left", "right"]:
		bars.add_theme_constant_override("margin_" + String(side), 40)
	box.add_child(bars)
	var bars_box := VBoxContainer.new()
	bars_box.add_theme_constant_override("separation", 10)
	bars.add_child(bars_box)
	_overall = _make_bar(30, ACCENT)
	bars_box.add_child(_overall)
	_step = _make_bar(14, Color(0.45, 0.70, 1.0))
	bars_box.add_child(_step)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 30)
	box.add_child(gap)
	_tip = _make_label(String(TIPS[0]), 18, INK_DIM)
	box.add_child(_tip)


## Overall progress (0-1), what's happening now, and how far along that step is (0-1).
func set_progress(overall: float, text: String = "", step: float = -1.0) -> void:
	_overall.value = clampf(overall, 0.0, 1.0) * 100.0
	if text != "":
		_status.text = text
	if step >= 0.0:
		_step.value = clampf(step, 0.0, 1.0) * 100.0


func set_title(text: String) -> void:
	_title.text = text


## The skater wears your nation's colours if you like.
func set_jersey(color: Color) -> void:
	_jersey = color


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_tip_t += delta
	if _tip_t >= 4.5:
		_tip_t = 0.0
		_tip_i = (_tip_i + 1) % TIPS.size()
		_tip.text = String(TIPS[_tip_i])
	_anim.queue_redraw()


func _draw_rink() -> void:
	var w := _anim.size.x
	var h := _anim.size.y
	var px := 7.0
	var ice_top := h * 0.30
	# Boards with the yellow kick plate, then the ice.
	_anim.draw_rect(Rect2(0, ice_top - 70.0, w, 70.0), BOARDS)
	_anim.draw_rect(Rect2(0, ice_top - 14.0, w, 14.0), KICK)
	_anim.draw_rect(Rect2(0, ice_top, w, h - ice_top), ICE)
	# Lines and scratches slide left: he's skating right.
	var speed := 260.0
	var scroll := fmod(_t * speed, 900.0)
	for i in range(-1, 3):
		var x := float(i) * 900.0 - scroll
		_anim.draw_rect(Rect2(x, ice_top, 14.0, h - ice_top), BLUE_LINE)
		_anim.draw_rect(Rect2(x + 450.0, ice_top, 14.0, h - ice_top), RED_LINE)
		# Ad panels on the boards.
		_anim.draw_rect(Rect2(x + 120.0, ice_top - 60.0, 200.0, 36.0), Color(0.22, 0.42, 0.86, 0.85))
		_anim.draw_rect(Rect2(x + 570.0, ice_top - 60.0, 200.0, 36.0), Color(0.86, 0.22, 0.22, 0.85))
	var scratch := fmod(_t * speed, 160.0)
	for i in range(-1, int(w / 160.0) + 2):
		var sx := float(i) * 160.0 - scratch
		_anim.draw_rect(Rect2(sx, ice_top + h * 0.45 + float(i % 3) * 30.0, 50.0, 3.0), ICE_SHADE)
	# The skater, built from big pixels; his feet are at (cx, feet).
	var cx := w * 0.42
	var feet := h * 0.86
	var stride := sin(_t * 7.0)
	var bob := absf(sin(_t * 7.0)) * 0.5
	var p := func(x: float, y: float, ww: float, hh: float, c: Color) -> void:
		_anim.draw_rect(Rect2(cx + x * px, feet + (y - bob) * px, ww * px, hh * px), c)
	var dark := Color(0.10, 0.11, 0.14)
	var skin := Color(0.93, 0.76, 0.62)
	var white := Color(0.97, 0.97, 0.97)
	var steel := Color(0.80, 0.84, 0.88)
	# Shadow.
	_anim.draw_rect(Rect2(cx - 7.0 * px, feet + 0.4 * px, 22.0 * px, 1.0 * px), Color(0.55, 0.66, 0.78, 0.6))
	# Spray off the back skate.
	for i in range(4):
		var k := fmod(_t * 3.0 + float(i) * 0.25, 1.0)
		_anim.draw_rect(Rect2(cx + (-6.0 - k * 10.0 + stride * 3.0) * px, feet - (k * 3.0 - k * k * 2.0) * px, px * 0.8, px * 0.8), Color(1, 1, 1, 1.0 - k))
	# Legs: back leg first, then front.
	for side in [-1.0, 1.0]:
		var lx: float = stride * 4.5 * side
		p.call(lx * 0.45 - 1.0, -12.0, 3.0, 5.0, dark)   # pants leg
		p.call(lx - 1.0, -7.0, 3.0, 4.0, _jersey)        # socks
		p.call(lx - 2.0, -3.0, 5.0, 2.0, dark)           # skate boot
		p.call(lx - 2.0, -1.0, 6.0, 1.0, steel)          # blade
	# Body leaning forward.
	p.call(-3.0, -16.0, 8.0, 4.0, dark)                  # pants
	p.call(-1.0, -26.0, 9.0, 10.0, _jersey)              # jersey
	p.call(-1.0, -21.0, 9.0, 1.0, white)                 # stripe
	p.call(2.0, -26.0, 2.0, 2.0, white)                  # number patch
	# Head: helmet, face, visor.
	p.call(2.0, -31.0, 7.0, 5.0, dark)
	p.call(6.0, -29.0, 3.0, 3.0, skin)
	p.call(7.0, -30.0, 3.0, 1.0, Color(0.6, 0.8, 1.0, 0.8))
	# Arms reaching down to the stick.
	p.call(6.0, -24.0, 4.0, 2.0, _jersey)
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
	_anim.draw_rect(Rect2(cx + (15.0 + handle) * px, feet + 0.2 * px, 3.0 * px * (1.0 - hop * 0.4), 0.6 * px), Color(0.5, 0.6, 0.7, 0.5))


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _make_bar(height: int, fill: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(0, height)
	b.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.12, 0.17, 0.25)
	bg.set_corner_radius_all(6)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill
	fg.set_corner_radius_all(6)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	return b
