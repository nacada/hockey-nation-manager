class_name PlayerCardView
extends PanelContainer
## Crusader Kings style character page for a player: framed portrait and name on
## the left; character traits, skills, the 8 badge slots, personality and career
## on the right. Built entirely in code, so it can be dropped into any popup:
##     var card := PlayerCardView.new()
##     some_container.add_child(card)
##     card.show_player(player)

const BadgeLibraryScript = preload("res://scripts/sim/badge_library.gd")

## Emitted by the Close button (the popup holding the card should hide itself).
signal close_requested
signal edit_requested(player)

const GOLD := Color(0.80, 0.64, 0.32)
const GOLD_DIM := Color(0.55, 0.44, 0.24)
const INK := Color(0.93, 0.89, 0.80)
const INK_DIM := Color(0.66, 0.62, 0.55)
const BG := Color(0.075, 0.08, 0.11)
const BG_PANEL := Color(0.12, 0.12, 0.16)
const BG_SLOT := Color(0.16, 0.16, 0.21)

const TONE_COLORS := {
	"good": Color(0.24, 0.50, 0.30),
	"bad": Color(0.58, 0.22, 0.20),
	"neutral": Color(0.26, 0.36, 0.56)
}
const SLOT_COLORS := {
	"skill": Color(0.22, 0.40, 0.66),
	"tendency": Color(0.72, 0.45, 0.16)
}
const STAT_LABELS := {
	"speed": ["SPD", "Speed"],
	"strength": ["STR", "Strength"],
	"hand_eye": ["HND", "Hand-Eye"],
	"creativity": ["CRE", "Creativity"],
	"awareness": ["AWR", "Awareness"],
	"compete": ["CMP", "Compete"]
}
const POSITION_NAMES := {
	"G": "Goaltender", "LD": "Left Defence", "RD": "Right Defence",
	"C": "Centre", "LW": "Left Wing", "RW": "Right Wing"
}

var _badge_library = BadgeLibraryScript.new()
var _portrait: TextureRect
var _name_label: Label
var _subtitle_label: Label
var _body_label: Label
var _team_label: Label
var _ability_label: Label
var _traits_row: HBoxContainer
var _skills_grid: GridContainer
var _badges_grid: GridContainer
var _player = null
var _info: PanelContainer
var _info_list: VBoxContainer
var _info_scroll: ScrollContainer
var _info_tab := "traits"
var _career_box: VBoxContainer
var _chem_box: VBoxContainer
var _contract_label: Label


func _init() -> void:
	add_theme_stylebox_override("panel", _box(BG, GOLD, 2, 6))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_build()


func show_player(player) -> void:
	_player = player
	_info.visible = false
	_portrait.texture = player.get_portrait()
	_name_label.text = player.get_full_name()
	_subtitle_label.text = "%s  ·  %s  ·  Age %d  ·  Shoots %s" % [
		String(POSITION_NAMES.get(String(player.position), String(player.position))),
		String(player.nation), int(player.age), String(player.handedness)]
	_body_label.text = "%s\nFrom %s, %s" % [player.body_text(), player.get_hometown(), String(player.nation)]
	var league := String(player.current_league_name)
	var team := String(player.current_team_name)
	_team_label.text = ("%s, %s" % [team, league]) if league != "" else "Unassigned"
	_ability_label.text = "%s  ·  Ability %.0f" % [player.get_current_label(), float(player.current_ability)]
	_fill_traits(player)
	_fill_skills(player)
	_fill_badges(player)
	_fill_career(player)
	_fill_chemistry(player)
	if int(player.contract_years_total) > 0:
		_contract_label.text = "Contract: %d of %d years left  ·  AAV %.2f  ·  Signed %d" % [
			int(player.contract_years_remaining), int(player.contract_years_total),
			float(player.contract_value_aav), int(player.contract_signed_year)]
	else:
		_contract_label.text = "No contract"
	# Swipe anywhere on the card to scroll.
	TouchScroll.pass_drags(self)


# ------------------------------------------------------------------ layout

func _build() -> void:
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	add_child(margin)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	margin.add_child(outer)

	# Top bar: Close is always visible, whatever the window size.
	var top_bar := HBoxContainer.new()
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)
	var edit_button := Button.new()
	edit_button.text = "Edit"
	edit_button.pressed.connect(func() -> void: edit_requested.emit(_player))
	top_bar.add_child(edit_button)
	var close_button := Button.new()
	close_button.text = "Close  (Esc)"
	close_button.pressed.connect(func() -> void: close_requested.emit())
	top_bar.add_child(close_button)
	outer.add_child(top_bar)

	# Everything else scrolls, so nothing ends up off-screen on small windows.
	var scroll := ScrollContainer.new()
	TouchScroll.setup(scroll)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)

	# Phone portrait: one column, portrait and name on top, details below.
	var columns := VBoxContainer.new()
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 14)
	scroll.add_child(columns)

	# Left: portrait and identity.
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(0, 0)
	left.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	left.add_theme_constant_override("separation", 6)
	columns.add_child(left)

	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _box(Color(0.20, 0.22, 0.30), GOLD, 3, 4))
	left.add_child(frame)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(314, 400)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frame.add_child(_portrait)

	_name_label = _label("", 26, INK)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(_name_label)
	_subtitle_label = _label("", 14, INK_DIM)
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(_subtitle_label)
	_body_label = _label("", 14, INK)
	_body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_body_label)
	_team_label = _label("", 14, GOLD)
	_team_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(_team_label)
	_ability_label = _label("", 16, INK)
	_ability_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(_ability_label)

	# Right: traits, skills, badges, personality, career.
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	columns.add_child(right)

	right.add_child(_header("Traits  (personality)"))
	_traits_row = HBoxContainer.new()
	_traits_row.add_theme_constant_override("separation", 8)
	right.add_child(_traits_row)

	right.add_child(_header("Skills"))
	_skills_grid = GridContainer.new()
	_skills_grid.columns = 3
	_skills_grid.add_theme_constant_override("h_separation", 8)
	_skills_grid.add_theme_constant_override("v_separation", 8)
	right.add_child(_skills_grid)

	right.add_child(_header("Badges"))
	_badges_grid = GridContainer.new()
	_badges_grid.columns = 2
	_badges_grid.add_theme_constant_override("h_separation", 6)
	_badges_grid.add_theme_constant_override("v_separation", 6)
	right.add_child(_badges_grid)

	right.add_child(_header("Chemistry  (who he clicks with)"))
	_chem_box = VBoxContainer.new()
	_chem_box.add_theme_constant_override("separation", 4)
	right.add_child(_chem_box)

	right.add_child(_header("Career"))
	_career_box = VBoxContainer.new()
	right.add_child(_career_box)
	_contract_label = _label("", 13, INK_DIM)
	right.add_child(_contract_label)
	right.add_child(_label("Tap a trait or badge to see what it does.", 12, INK_DIM))

	_build_info()


# ------------------------------------------------------------------ sections

func _fill_traits(player) -> void:
	_clear(_traits_row)
	# Personality: four slots.
	var held := CharacterTraits.personality(player)
	for i in range(CharacterTraits.MAX_TRAITS):
		if i < held.size():
			_traits_row.add_child(_trait_chip(String(held[i])))
		else:
			var empty := _chip("", "", BG_SLOT, GOLD_DIM)
			empty.gui_input.connect(_on_tap.bind("traits", ""))
			_traits_row.add_child(empty)
	# Earned at big tournaments: their own slots, shown when he has any.
	var won := CharacterTraits.earned(player)
	if not won.is_empty():
		_traits_row.add_child(VSeparator.new())
		for t in won:
			_traits_row.add_child(_trait_chip(String(t)))


func _trait_chip(trait_id: String) -> Control:
	var definition := CharacterTraits.get_definition(trait_id)
	var tone := String(definition.get("tone", "neutral"))
	var chip := _chip(String(definition.get("glyph", "?")), String(definition.get("name", "?")),
		TONE_COLORS.get(tone, TONE_COLORS["neutral"]), GOLD)
	chip.tooltip_text = "%s\n%s" % [String(definition.get("name", "")), String(definition.get("desc", ""))]
	chip.gui_input.connect(_on_tap.bind("traits", trait_id))
	return chip


func _fill_skills(player) -> void:
	_clear(_skills_grid)
	for stat_name in Player.CORE_STATS:
		var labels: Array = STAT_LABELS.get(stat_name, [stat_name, stat_name])
		var value: float = player.get_attribute(String(stat_name))
		var box := PanelContainer.new()
		box.custom_minimum_size = Vector2(205, 0)
		box.add_theme_stylebox_override("panel", _box(BG_PANEL, GOLD_DIM, 1, 4))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		box.add_child(row)
		var icon := PanelContainer.new()
		icon.custom_minimum_size = Vector2(52, 52)
		icon.add_theme_stylebox_override("panel", _box(_value_color(value).darkened(0.45), GOLD, 1, 20))
		var glyph := _label(String(labels[0]), 11, INK)
		glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon.add_child(glyph)
		row.add_child(icon)
		var text := VBoxContainer.new()
		text.add_theme_constant_override("separation", 0)
		text.add_child(_label(String(labels[1]), 12, INK_DIM))
		text.add_child(_label("%d" % int(round(value)), 22, _value_color(value)))
		row.add_child(text)
		_skills_grid.add_child(box)


func _fill_badges(player) -> void:
	_clear(_badges_grid)
	var held := {"skill": [], "tendency": []}
	for definition in _badge_library.get_definitions_for_player(player):
		var badge_id := String(definition["id"])
		var level := int(player.badge_levels.get(badge_id, 0))
		if level <= 0:
			continue
		var slot_type := String(player.badge_slot_types.get(badge_id, definition.get("slot_type", "skill")))
		(held[slot_type] as Array).append({"id": badge_id, "name": String(definition["name"]), "level": level})
	for slot_type in ["skill", "tendency"]:
		var capacity := int(player.skill_badge_slots) if slot_type == "skill" else int(player.tendency_badge_slots)
		var badges: Array = held[slot_type]
		for i in range(capacity):
			if i < badges.size():
				var badge: Dictionary = badges[i]
				var slot := _badge_slot(slot_type, String(badge["name"]), int(badge["level"]), String(badge["id"]))
				slot.gui_input.connect(_on_tap.bind(slot_type, String(badge["id"])))
				_badges_grid.add_child(slot)
			else:
				var empty_slot := _badge_slot(slot_type, "", 0)
				empty_slot.gui_input.connect(_on_tap.bind(slot_type, ""))
				_badges_grid.add_child(empty_slot)


func _fill_career(player) -> void:
	_clear(_career_box)
	# Mood, club, country, honours.
	var club := "no club" if String(player.current_team_name) == "" else "%d season%s with his club" % [int(player.team_seasons),
		"" if int(player.team_seasons) == 1 else "s"]
	_career_box.add_child(_label("Morale: %s  ·  %s" % [player.morale_text(), club], 13, INK))
	if player.sporting_nation() != String(player.nation):
		_career_box.add_child(_label("Plays for %s (born in %s)" % [player.sporting_nation(), String(player.nation)], 13, Color(0.62, 0.83, 0.94)))
	elif not player.other_nations.is_empty() and not player.national_locked:
		_career_box.add_child(_label("Also eligible for %s" % ", ".join(PackedStringArray(player.other_nations)), 13, Color(0.62, 0.83, 0.94)))
	if int(player.caps) > 0:
		var medals := "" if player.intl_medals.is_empty() else "  ·  %d medal%s" % [player.intl_medals.size(), "" if player.intl_medals.size() == 1 else "s"]
		_career_box.add_child(_label("International: %d games, %d goals, %d points%s" % [int(player.caps), int(player.intl_goals),
			int(player.intl_points), medals], 13, INK))
	if not player.awards.is_empty():
		var recent: Array = player.awards.slice(maxi(0, player.awards.size() - 4))
		recent.reverse()
		_career_box.add_child(_label("Awards: %s%s" % [", ".join(PackedStringArray(recent)),
			" (+%d more)" % (player.awards.size() - 4) if player.awards.size() > 4 else ""], 13, GOLD))
	if player.career_history.is_empty():
		_career_box.add_child(_label("No recorded seasons yet", 13, INK_DIM))
		return
	# Latest seasons first; the youth club always closes the list.
	var youth: Dictionary = {}
	var seasons: Array = []
	for r in player.career_history:
		if bool(r.get("youth", false)):
			youth = r
		else:
			seasons.append(r)
	for i in range(seasons.size() - 1, maxi(-1, seasons.size() - 6), -1):
		var record: Dictionary = seasons[i]
		var stats: Dictionary = record.get("season_stats", {})
		var line := "Age %d  ·  %s  ·  %s" % [int(record.get("age", 0)),
			String(record.get("league_name", "")), String(record.get("change", ""))]
		if stats.has("points"):
			line += "  ·  %d GP  %d G  %d A  %d P" % [int(stats.get("games", 0)), int(stats.get("goals", 0)),
				int(stats.get("assists", 0)), int(stats.get("points", 0))]
		elif stats.has("save_pct"):
			line += "  ·  %d GP  %.3f SV%%" % [int(stats.get("games", 0)), float(stats.get("save_pct", 0.0))]
		_career_box.add_child(_label(line, 13, INK))
	if seasons.size() > 5:
		_career_box.add_child(_label("…", 13, INK_DIM))
	if not youth.is_empty():
		_career_box.add_child(_label("Grew up playing for %s" % String(youth.get("league_name", "")).replace(" minor hockey", " (minor hockey)"), 13, GOLD))


## His five best partners: games together, how recent, youth club and national team.
func _fill_chemistry(player) -> void:
	_clear(_chem_box)
	var rows := LineChemistry.top_partners(player, 5)
	if rows.is_empty():
		_chem_box.add_child(_label("No real chemistry with anyone yet.", 13, INK_DIM))
		return
	for row in rows:
		var mate = row["player"]
		var d: Dictionary = row["detail"]
		var score := float(d["score"])
		var head := HBoxContainer.new()
		var who := _label("%s  (%s)" % [mate.get_full_name(), String(mate.position)], 14, INK)
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(who)
		head.add_child(_label("%d" % int(round(score)), 14, _value_color(score)))
		_chem_box.add_child(head)
		var bar := ProgressBar.new()
		bar.min_value = 0.0
		bar.max_value = 100.0
		bar.value = score
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 12)
		bar.add_theme_stylebox_override("background", _box(BG_SLOT, GOLD_DIM, 1, 4))
		bar.add_theme_stylebox_override("fill", _box(_value_color(score), _value_color(score), 0, 4))
		_chem_box.add_child(bar)
		var bits: Array = []
		if bool(d["now"]):
			bits.append("teammates now")
		if int(d["games"]) > 0:
			bits.append("%d games together" % int(d["games"]))
		if int(d["intl"]) > 0:
			bits.append("%d for %s" % [int(d["intl"]), player.sporting_nation()])
		if bool(d["youth"]):
			bits.append("same minor hockey club")
		if int(d["last"]) > 0 and not bool(d["now"]):
			bits.append("last together %d" % int(d["last"]))
		_chem_box.add_child(_wrapped("  ·  ".join(PackedStringArray(bits)), 12, INK_DIM))


# ------------------------------------------------------------------ info pages

## Full-card page listing every trait or badge with what it does. Sits on top of
## the card (a PanelContainer stacks its children), hidden until a tap.
func _build_info() -> void:
	_info = PanelContainer.new()
	_info.visible = false
	_info.add_theme_stylebox_override("panel", _box(BG, GOLD, 2, 6))
	add_child(_info)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	_info.add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	margin.add_child(outer)
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 6)
	tabs.add_theme_constant_override("v_separation", 6)
	outer.add_child(tabs)
	for entry in [["traits", "Traits"], ["skill", "Skill badges"], ["tendency", "Tendency badges"]]:
		var b := Button.new()
		b.text = String(entry[1])
		b.pressed.connect(_show_info.bind(String(entry[0]), ""))
		tabs.add_child(b)
	var back := Button.new()
	back.text = "Back to card"
	back.pressed.connect(func() -> void: _info.visible = false)
	tabs.add_child(back)
	_info_scroll = ScrollContainer.new()
	TouchScroll.setup(_info_scroll)
	_info_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(_info_scroll)
	_info_list = VBoxContainer.new()
	_info_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info_list.add_theme_constant_override("separation", 8)
	_info_scroll.add_child(_info_list)


func _on_tap(event: InputEvent, tab: String, focus_id: String) -> void:
	# Mouse only: phones also send an emulated mouse click for every touch,
	# so listening to both would fire twice.
	var tapped := false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		tapped = mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	if tapped:
		_show_info(tab, focus_id)


func _show_info(tab: String, focus_id: String) -> void:
	_info_tab = tab
	_clear(_info_list)
	var focus: Control = null
	var held: Array = []
	if _player != null:
		held = _player.character_traits if tab == "traits" else _player.badge_levels.keys()
	if tab == "traits":
		_info_list.add_child(_wrapped(Codex.TRAIT_INTRO, 13, INK_DIM))
		for definition in CharacterTraits.TRAITS:
			var trait_id := String(definition["id"])
			var tone := String(definition.get("tone", "neutral"))
			var entry := _info_entry(String(definition.get("name", "")), String(definition.get("glyph", "")),
				TONE_COLORS.get(tone, TONE_COLORS["neutral"]), String(definition.get("desc", "")),
				CharacterTraits.describe(trait_id), held.has(trait_id))
			_info_list.add_child(entry)
			if trait_id == focus_id:
				focus = entry
	else:
		_info_list.add_child(_wrapped(Codex.SKILL_INTRO if tab == "skill" else Codex.TENDENCY_INTRO, 13, INK_DIM))
		for definition in Codex.badges_by_type()[tab]:
			var badge_id := String(definition["id"])
			var level := 0
			if _player != null:
				level = int(_player.badge_levels.get(badge_id, 0))
			var title := String(definition.get("name", ""))
			if (definition.get("tags", []) as Array).has("goalie"):
				title += "  (goalie)"
			if level > 0:
				title += "  ·  Level %d" % level
			var entry := _info_entry(title, String(BadgeLibrary.BADGE_SHORT.get(badge_id, "")),
				SLOT_COLORS.get(tab, SLOT_COLORS["skill"]), String(Codex.BADGE_DESC.get(badge_id, "")),
				Codex.describe_badge(badge_id), level > 0)
			_info_list.add_child(entry)
			if badge_id == focus_id:
				focus = entry
	_info.visible = true
	_info_scroll.scroll_vertical = 0
	if focus != null:
		await get_tree().process_frame
		# A second tap may have rebuilt the list meanwhile.
		if is_instance_valid(focus) and _info_list.is_ancestor_of(focus):
			_info_scroll.ensure_control_visible(focus)


func _info_entry(title: String, glyph: String, color: Color, desc: String, lines: Array, owned: bool) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(color.darkened(0.55) if owned else BG_PANEL, GOLD if owned else GOLD_DIM, 2 if owned else 1, 6))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	var icon := PanelContainer.new()
	icon.custom_minimum_size = Vector2(64, 64)
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	icon.add_theme_stylebox_override("panel", _box(color, GOLD, 1, 26))
	var g := _label(glyph, 12, INK)
	g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon.add_child(g)
	row.add_child(icon)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)
	col.add_child(_label(title + ("   (has it)" if owned else ""), 15, GOLD if owned else INK))
	if desc != "":
		col.add_child(_wrapped(desc, 12, INK_DIM))
	for line in lines:
		col.add_child(_wrapped("•  " + String(line), 12, INK))
	return panel


func _wrapped(text: String, font_size: int, color: Color) -> Label:
	var l := _label(text, font_size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


# ------------------------------------------------------------------ widgets

func _chip(glyph: String, caption: String, fill: Color, border: Color) -> Control:
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(110, 0)
	col.add_theme_constant_override("separation", 2)
	var icon := PanelContainer.new()
	icon.custom_minimum_size = Vector2(68, 68)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.add_theme_stylebox_override("panel", _box(fill, border, 2, 28))
	var g := _label(glyph, 14, INK)
	g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon.add_child(g)
	col.add_child(icon)
	var c := _label(caption, 12, INK)
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(c)
	col.mouse_filter = Control.MOUSE_FILTER_STOP
	return col


func _badge_slot(slot_type: String, badge_name: String, level: int, badge_id: String = "") -> Control:
	var color: Color = SLOT_COLORS.get(slot_type, SLOT_COLORS["skill"])
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(320, 76)
	var filled := badge_name != ""
	box.add_theme_stylebox_override("panel", _box(color.darkened(0.35) if filled else BG_SLOT,
		GOLD if level >= 3 else (Color(0.80, 0.84, 0.90) if level == 2 else (color if filled else GOLD_DIM)), 2 if level >= 2 else 1, 4))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	if filled and badge_id != "":
		# The badge's large pixel icon.
		var ic := TextureRect.new()
		ic.texture = BadgeArt.icon(badge_id, level, true)
		ic.custom_minimum_size = Vector2(52, 52)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(ic)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	col.add_child(_label(slot_type.capitalize(), 10, INK_DIM))
	if filled:
		col.add_child(_label(badge_name, 13, INK))
		col.add_child(_label("Level %d · %s%s" % [level, String(BadgeLibrary.LEVEL_NAMES[clampi(level, 0, 3)]), "  (max)" if level >= BadgeLibrary.MAX_LEVEL else ""], 11, GOLD))
		box.tooltip_text = "%s (%s, level %d)" % [badge_name, slot_type, level]
	else:
		col.add_child(_label("Empty", 13, INK_DIM))
		box.tooltip_text = "Empty %s slot. Camps can fill it." % slot_type
	return box


func _header(text: String) -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.add_child(_label(text.to_upper(), 13, GOLD))
	var rule := ColorRect.new()
	rule.color = GOLD_DIM
	rule.custom_minimum_size = Vector2(0, 1)
	col.add_child(rule)
	return col


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", maxi(18, font_size + 6))
	label.add_theme_color_override("font_color", color)
	return label


func _box(fill: Color, border: Color, border_width: int, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 6
	box.content_margin_right = 6
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	return box


func _value_color(value: float) -> Color:
	if value >= 85.0:
		return Color(0.95, 0.78, 0.35)
	if value >= 70.0:
		return Color(0.55, 0.82, 0.50)
	if value >= 55.0:
		return INK
	if value >= 40.0:
		return Color(0.85, 0.62, 0.42)
	return Color(0.85, 0.42, 0.40)


func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
