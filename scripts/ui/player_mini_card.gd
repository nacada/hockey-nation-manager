class_name PlayerMiniCard
extends PanelContainer
## Condensed player card for grids (two per row on a phone): framed portrait,
## name, position and age, ability, trait chips and badge codes. Tapping the
## portrait or name opens the full card. An optional toggle at the bottom is
## used for camp invites.
##     var mini := PlayerMiniCard.new()
##     mini.setup(player, "Invite", invited)
##     mini.card_requested.connect(_show_card)
##     mini.toggled.connect(_on_invite_toggled)

signal card_requested(player)
signal toggled(player, on: bool)

const GOLD := Color(0.80, 0.64, 0.32)
const GOLD_DIM := Color(0.42, 0.35, 0.22)
const INK := Color(0.93, 0.89, 0.80)
const INK_DIM := Color(0.66, 0.62, 0.55)
const BG := Color(0.10, 0.10, 0.13)
const BG_ON := Color(0.16, 0.14, 0.09)
const PORTRAIT_BG := Color(0.18, 0.20, 0.26)
const TONE_COLORS := {
	"good": Color(0.24, 0.50, 0.30),
	"bad": Color(0.58, 0.22, 0.20),
	"neutral": Color(0.26, 0.36, 0.56)
}

var player = null
var _on := false
var _toggle: Button
var _toggle_text := ""


## How far a finger may move and still count as a tap (pixels).
const TAP_SLOP := 18.0
var _press_at := Vector2(-9999, -9999)
var _press_ms := 0


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## toggle_text "" hides the toggle (display-only card).
func setup(p, toggle_text: String = "", on: bool = false, toggle_enabled: bool = true) -> void:
	player = p
	_on = on
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_apply_frame()

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	add_child(col)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	col.add_child(top)

	# Framed portrait.
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _box(PORTRAIT_BG, GOLD, 2, 3, 2))
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	frame.mouse_filter = Control.MOUSE_FILTER_PASS
	frame.gui_input.connect(_on_open_input)
	var portrait := TextureRect.new()
	portrait.texture = p.get_portrait()
	portrait.custom_minimum_size = Vector2(104, 130)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(portrait)
	top.add_child(frame)

	# Name and essentials.
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	info.mouse_filter = Control.MOUSE_FILTER_PASS
	info.gui_input.connect(_on_open_input)
	top.add_child(info)
	var name_label := _label("%s\n%s" % [String(p.first_name), String(p.last_name).to_upper()], 18, INK)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(name_label)
	info.add_child(_label("%s  ·  Age %d" % [String(p.position), int(p.age)], 15, INK_DIM))
	info.add_child(_label(p.body_text(false), 14, INK_DIM))
	var ability := float(p.current_ability)
	info.add_child(_label("%d  %s" % [int(round(ability)), String(p.get_current_label())], 17, _ability_color(ability)))

	# Trait chips (personality at a glance).
	var traits := HBoxContainer.new()
	traits.add_theme_constant_override("separation", 3)
	for trait_id in p.character_traits:
		var definition := CharacterTraits.get_definition(String(trait_id))
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", _box(TONE_COLORS.get(String(definition.get("tone", "neutral")), TONE_COLORS["neutral"]), GOLD_DIM, 1, 8, 3))
		chip.tooltip_text = String(definition.get("name", ""))
		chip.add_child(_label(String(definition.get("glyph", "?")), 12, INK))
		traits.add_child(chip)
	if p.character_traits.is_empty():
		traits.add_child(_label("no traits", 12, INK_DIM))
	col.add_child(traits)

	# Badge shorthand.
	var codes := BadgeLibrary.shorthand(p)
	var badges := _label(codes if codes != "" else "no badges yet", 13, GOLD if codes != "" else INK_DIM)
	badges.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(badges)

	if toggle_text != "":
		_toggle_text = toggle_text
		_toggle = Button.new()
		_toggle.toggle_mode = true
		_toggle.button_pressed = on
		_toggle.disabled = not toggle_enabled
		_toggle.custom_minimum_size = Vector2(0, 52)
		_toggle.add_theme_font_size_override("font_size", 21)
		_toggle.toggled.connect(_on_toggled)
		col.add_child(_toggle)
		_style_toggle()


## Opens the card on a tap: finger down and up without moving (a drag is a scroll).
## Mouse events only: phones also send an emulated mouse click for every touch,
## so listening to both would fire twice.
func _on_open_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed:
		_press_at = mb.global_position
		_press_ms = Time.get_ticks_msec()
		return
	if _press_at.x > -9000.0 and mb.global_position.distance_to(_press_at) < TAP_SLOP \
			and Time.get_ticks_msec() - _press_ms < 700:
		card_requested.emit(player)
	_press_at = Vector2(-9999, -9999)


func _on_toggled(on: bool) -> void:
	_on = on
	_apply_frame()
	_style_toggle()
	toggled.emit(player, on)


## Undo a toggle the owner refused (e.g. camp full) without re-emitting.
func set_on(on: bool) -> void:
	_on = on
	if _toggle != null:
		_toggle.set_pressed_no_signal(on)
		_style_toggle()
	_apply_frame()


func _style_toggle() -> void:
	_toggle.text = "Invited" if _on else _toggle_text
	var fill := GOLD if _on else Color(0.20, 0.20, 0.25)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		_toggle.add_theme_stylebox_override(state, _box(fill, GOLD, 1, 6, 8))
	_toggle.add_theme_stylebox_override("disabled", _box(Color(0.15, 0.15, 0.18), GOLD_DIM, 1, 6, 8))
	var ink := Color(0.10, 0.09, 0.06) if _on else INK
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		_toggle.add_theme_color_override(key, ink)


func _apply_frame() -> void:
	add_theme_stylebox_override("panel", _box(BG_ON if _on else BG, GOLD if _on else GOLD_DIM, 2 if _on else 1, 6, 10))


func _ability_color(a: float) -> Color:
	if a >= 85.0:
		return Color(0.98, 0.80, 0.35)
	if a >= 70.0:
		return Color(0.60, 0.86, 0.55)
	if a >= 55.0:
		return Color(0.62, 0.78, 0.92)
	return INK_DIM


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", maxi(16, font_size + 4))
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _box(fill: Color, border: Color, width: int, radius: int, padding: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = padding
	s.content_margin_right = padding
	s.content_margin_top = padding
	s.content_margin_bottom = padding
	return s
