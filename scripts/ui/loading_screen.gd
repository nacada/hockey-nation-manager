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
var _anim: RinkScene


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
	_anim = RinkScene.new()
	_anim.custom_minimum_size = Vector2(0, 420)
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
	_anim.jersey = color


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_tip_t += delta
	if _tip_t >= 4.5:
		_tip_t = 0.0
		_tip_i = (_tip_i + 1) % TIPS.size()
		_tip.text = String(TIPS[_tip_i])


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
