class_name FaceCreatorView
extends VBoxContainer
## The character creator: a pixel portrait you build part by part, plus name (and for
## players: position, shot, hometown, age). Used for the manager avatar, editing any
## player and creating new players.
##
##   var view := FaceCreatorView.new()
##   view.setup("manager" | "edit" | "new", genome, {"first", "last", "position", "hand", "hometown", "age"})
##   view.saved.connect(...)      # gets {"face", "first", "last", "position", "hand", "hometown", "age"}
##   view.cancelled.connect(...)

signal saved(result: Dictionary)
signal cancelled

const INK := Color(0.94, 0.95, 0.91)
const INK_DIM := Color(0.66, 0.71, 0.72)
const ACCENT := Color(0.88, 0.58, 0.25)
const BG := Color(0.11, 0.14, 0.17)
const LINE := Color(0.22, 0.29, 0.31)

## [genome key, label, kind, table or choices]
const PARTS := [
	["skin", "Skin", "index", "skins"], ["hair_color", "Hair colour", "index", "hairs"], ["iris", "Eye colour", "index", "irises"],
	["hair", "Hair", "key", "hairstyles"], ["beard", "Beard", "key", "facial_hair"], ["brow", "Brows", "key", "brows"],
	["eye", "Eyes", "key", "eyes"], ["nose", "Nose", "key", "noses"], ["mouth", "Mouth", "key", "mouths"],
	["jaw", "Jaw", "key", "jaws"], ["skull", "Head shape", "key", "skulls"], ["definition", "Definition", "key", "definitions"],
	["paint", "Face paint", "list", ["none", "eyeblack", "half", "clown"]],
	["mark", "Mark", "list", ["none", "scar", "bandaid", "shiner", "earring"]],
	["jersey", "Jersey", "index", "teams"]]
const SKATER_POSITIONS := ["C", "LW", "RW", "LD", "RD"]
const ALL_POSITIONS := ["C", "LW", "RW", "LD", "RD", "G"]

var _mode := "manager"
var _genome: Dictionary = {}
var _fields: Dictionary = {}
var _preview: TextureRect
var _values: Dictionary = {}
var _first: LineEdit
var _last: LineEdit
var _hometown: LineEdit
var _rng := RandomNumberGenerator.new()


func setup(mode: String, genome: Dictionary, fields: Dictionary) -> void:
	_mode = mode
	_genome = genome.duplicate(true)
	_fields = fields.duplicate(true)
	_rng.randomize()
	if _genome.is_empty():
		_genome = FaceGenerator.random_genome(_rng, int(_fields.get("age", 30)), 1, String(_fields.get("nation", "")))
	_build()


func _build() -> void:
	for c in get_children():
		c.queue_free()
	add_theme_constant_override("separation", 8)

	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _box(Color(0.2, 0.22, 0.3), ACCENT, 3, 4))
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_preview = TextureRect.new()
	_preview.custom_minimum_size = Vector2(314, 400)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frame.add_child(_preview)
	add_child(frame)

	var dice := _button("Random face", _on_randomize)
	add_child(dice)

	_first = _line_edit("First name", String(_fields.get("first", "")))
	_last = _line_edit("Last name", String(_fields.get("last", "")))
	add_child(_first)
	add_child(_last)
	if _mode != "manager":
		var positions: Array = ALL_POSITIONS if _mode == "new" or String(_fields.get("position", "C")) == "G" else SKATER_POSITIONS
		if _mode == "edit" and String(_fields.get("position", "C")) == "G":
			positions = ["G"]
		add_child(_choice_row("Position", "position", positions))
		add_child(_choice_row("Shoots", "hand", ["L", "R"]))
		_hometown = _line_edit("Hometown", String(_fields.get("hometown", "")))
		add_child(_hometown)
	if _mode == "new":
		add_child(_choice_row("Age", "age", ["15", "16", "17", "18"]))

	for part in PARTS:
		add_child(_part_row(part))

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	var cancel := _button("Cancel", func() -> void: cancelled.emit())
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(cancel)
	var save := _button("Create player" if _mode == "new" else "Save", _on_save)
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(save)
	add_child(actions)
	_refresh()


func _part_row(part: Array) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var label := _label(String(part[1]), 16, INK_DIM)
	label.custom_minimum_size = Vector2(150, 0)
	row.add_child(label)
	var prev := _button("<", _on_step.bind(part, -1))
	prev.custom_minimum_size = Vector2(64, 60)
	row.add_child(prev)
	var value := _label("", 16, INK)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.clip_text = true
	row.add_child(value)
	_values[String(part[0])] = value
	var next := _button(">", _on_step.bind(part, 1))
	next.custom_minimum_size = Vector2(64, 60)
	row.add_child(next)
	var roll := _button("Roll", _on_roll.bind(String(part[0])))
	roll.custom_minimum_size = Vector2(80, 60)
	row.add_child(roll)
	return row


func _choice_row(title: String, field: String, choices: Array) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var label := _label(title, 16, INK_DIM)
	label.custom_minimum_size = Vector2(150, 0)
	row.add_child(label)
	if not choices.has(String(_fields.get(field, ""))):
		_fields[field] = String(choices[0])
	for c in choices:
		var b := _button(String(c), _on_choice.bind(field, String(c), row))
		b.toggle_mode = true
		b.button_pressed = String(_fields.get(field, "")) == String(c)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 60)
		row.add_child(b)
	return row


func _on_choice(field: String, value: String, row: HBoxContainer) -> void:
	_fields[field] = value
	for child in row.get_children():
		if child is Button:
			(child as Button).button_pressed = (child as Button).text == value


## Options for a part: keys of a table, a fixed list, or indexes 0..n-1.
func _options(part: Array) -> Array:
	var kind := String(part[2])
	if kind == "list":
		return part[3]
	var table = FaceData.get_data().get(String(part[3]), [])
	if kind == "key":
		return (table as Dictionary).keys() if table is Dictionary else []
	var out: Array = []
	for i in range((table as Array).size() if table is Array else 0):
		out.append(i)
	return out


func _on_step(part: Array, step: int) -> void:
	var options := _options(part)
	if options.is_empty():
		return
	var key := String(part[0])
	var current = _genome.get(key)
	var at := -1
	for i in range(options.size()):
		if str(options[i]) == str(current) or (current is float and options[i] is int and int(current) == int(options[i])):
			at = i
			break
	at = posmod(at + step, options.size())
	_genome[key] = options[at]
	_refresh()


func _on_roll(key: String) -> void:
	_genome = FaceGenerator.reroll_part(_genome, key, _rng, int(_fields.get("age", 30)), String(_fields.get("nation", "")))
	_refresh()


func _on_randomize() -> void:
	_genome = FaceGenerator.random_genome(_rng, int(_fields.get("age", 30)), 1, String(_fields.get("nation", "")))
	_refresh()


func _refresh() -> void:
	_preview.texture = FaceRenderer.get_texture(_genome)
	for part in PARTS:
		var key := String(part[0])
		var value: Label = _values.get(key)
		if value == null:
			continue
		var current = _genome.get(key)
		if String(part[2]) == "index":
			value.text = "%d of %d" % [int(current) + 1, _options(part).size()]
		else:
			value.text = String(str(current)).replace("_", " ").capitalize()


func _on_save() -> void:
	var first := _first.text.strip_edges()
	var last := _last.text.strip_edges()
	if first == "" or last == "":
		_first.placeholder_text = "First name (needed)"
		_last.placeholder_text = "Last name (needed)"
		return
	var result := {"face": _genome.duplicate(true), "first": first, "last": last,
		"position": String(_fields.get("position", "C")), "hand": String(_fields.get("hand", "L")),
		"hometown": _hometown.text.strip_edges() if _hometown != null else "", "age": int(_fields.get("age", 16))}
	saved.emit(result)


# ------------------------------------------------------------------ widgets

func _line_edit(placeholder: String, text: String) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.text = text
	e.custom_minimum_size = Vector2(0, 60)
	e.add_theme_font_size_override("font_size", 20)
	return e


func _button(text: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 60)
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_stylebox_override("normal", _box(BG, LINE, 1, 8))
	b.add_theme_stylebox_override("hover", _box(BG, ACCENT, 1, 8))
	b.add_theme_stylebox_override("pressed", _box(ACCENT.darkened(0.3), ACCENT, 1, 8))
	b.add_theme_color_override("font_color", INK)
	b.pressed.connect(callback)
	return b


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _box(fill: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s
