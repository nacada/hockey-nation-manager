class_name PlayerRow
extends PanelContainer
## The condensed player card: a wide row with the player's face, name, a detail line
## (position, age, rating...), team and his badges as small pixel icons (BadgeArt). Tap it for `tapped`; press and
## hold for `held` (open the full card). Drags pass through, so lists still scroll by swiping.
##     var row := PlayerRow.new()
##     row.setup(player, "RW · Age 24 · 72")
##     row.tapped.connect(_on_pick)
##     row.held.connect(_show_card)

signal tapped(player)
signal held(player)

const HOLD_MS := 450
const SLOP := 16.0
const BG := Color(0.12, 0.17, 0.25)
const BG_DOWN := Color(0.18, 0.24, 0.34)
const LINE := Color(0.24, 0.32, 0.42)
const INK := Color(0.95, 0.96, 0.92)
const INK_DIM := Color(0.64, 0.70, 0.76)
const GOLD := Color(1.0, 0.82, 0.40)
const PORTRAIT_BG := Color(0.18, 0.22, 0.30)

var player = null
var _down := false
var _fired := false
var _down_ms := 0
var _down_at := Vector2.ZERO
var _row_at := Vector2.ZERO
var _edge := LINE


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## detail: the line under the name; note: an extra line (e.g. "now L2 C"), "" for none.
func setup(p, detail: String, note: String = "", edge: Color = LINE) -> void:
	player = p
	_edge = edge
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_style(BG)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hb)
	var frame := PanelContainer.new()
	var fs := StyleBoxFlat.new()
	fs.bg_color = PORTRAIT_BG
	fs.set_corner_radius_all(6)
	frame.add_theme_stylebox_override("panel", fs)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(frame)
	var face := TextureRect.new()
	face.texture = p.get_portrait()
	face.custom_minimum_size = Vector2(84, 107)
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(face)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 1)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(info)
	info.add_child(_label(p.get_full_name(), 19, INK))
	info.add_child(_label(detail, 15, INK))
	var team := String(p.current_team_name)
	info.add_child(_label((team if team != "" else "No team") + (("   ·   " + note) if note != "" else ""), 14, INK_DIM))
	# Badges: small icons, gold rims first (level 2), then bronze.
	var held: Array = []
	for badge_id in p.badge_levels.keys():
		var level := int(p.badge_levels[badge_id])
		if level > 0:
			held.append([level, String(badge_id)])
	held.sort_custom(func(a, b) -> bool: return int(a[0]) > int(b[0]))
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 4)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(strip)
	if held.is_empty():
		strip.add_child(_label("No badges yet", 14, INK_DIM))
	for i in range(mini(8, held.size())):
		var ic := TextureRect.new()
		ic.texture = BadgeArt.icon(String(held[i][1]), int(held[i][0]), false)
		ic.custom_minimum_size = Vector2(26, 26)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip.add_child(ic)
	var names := BadgeLibrary.synopsis(p, 2)
	if names != "":
		var nl := _label("  " + names, 13, GOLD)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		strip.add_child(nl)


func _gui_input(event: InputEvent) -> void:
	# Mouse events only: phones send an emulated mouse event for every touch.
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			_down = true
			_fired = false
			_down_ms = Time.get_ticks_msec()
			_down_at = mb.global_position
			_row_at = global_position
			_style(BG_DOWN)
		else:
			if _down and not _fired and not _moved(mb.global_position):
				tapped.emit(player)
			_down = false
			_style(BG)
	elif event is InputEventMouseMotion and _down:
		if _moved((event as InputEventMouseMotion).global_position):
			_down = false
			_style(BG)


func _process(_delta: float) -> void:
	if _down and not _fired and Time.get_ticks_msec() - _down_ms >= HOLD_MS:
		if _moved(_down_at):
			_down = false
			_style(BG)
			return
		_fired = true
		_down = false
		_style(BG)
		held.emit(player)


## Did the finger move, or the list scroll under it?
func _moved(at: Vector2) -> bool:
	return at.distance_to(_down_at) > SLOP or global_position.distance_to(_row_at) > SLOP


func _style(fill: Color) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = _edge
	s.set_border_width_all(1 if _edge == LINE else 2)
	s.set_corner_radius_all(8)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	add_theme_stylebox_override("panel", s)


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l
