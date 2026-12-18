extends Control
## Quick match test from the main menu. Pick how strong each position is for
## both teams, generate just the 20 players each side needs, and play the game
## in the Match Center. No world, no save file.

const PlayerGeneratorScript = preload("res://scripts/sim/player_generator.gd")
const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"

const BG := Color(0.055, 0.09, 0.118)
const PANEL := Color(0.075, 0.125, 0.17)
const LINE := Color(0.30, 0.38, 0.40)
const INK := Color(0.93, 0.95, 0.92)
const INK_DIM := Color(0.62, 0.68, 0.68)
const ACCENT := Color(0.85, 0.56, 0.24)

const NATIONS := ["Canada", "United States", "Sweden", "Finland", "Czechia", "Russia",
	"Switzerland", "Germany", "Slovakia", "Latvia", "Denmark", "Norway"]
## [label, position, how many lines/pairs/goalies use it]
const POSITION_ROWS := [["Centres", "C", 4], ["Left wings", "LW", 4], ["Right wings", "RW", 4],
	["Left D", "LD", 3], ["Right D", "RD", 3], ["Goalies", "G", 2]]
const OVERTIME_RULES := [["OT + shootout", "shootout"], ["Sudden-death OT", "sudden_death"], ["Ties allowed", "none"]]
const DEFAULT_STRENGTH := 60
const DEFAULT_DEPTH_DROP := 6
const PLAYER_AGE := 26

var _setup: Control
var _view: MatchCenterView
var _controls := {"away": {}, "home": {}}
var _nation_picks := {}
var _ot_pick: OptionButton
var _status: Label
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_build_setup()
	_view = MatchCenterView.new()
	_view.visible = false
	_view.close_requested.connect(_back_to_setup)
	add_child(_view)


func _build_setup() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + String(side), 24)
	add_child(margin)
	_setup = margin
	# Scrolls on small phones; everything is stacked vertically for portrait.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 12)
	scroll.add_child(root)

	root.add_child(_text("Quick Match Test", 30, INK))
	root.add_child(_text("Set how strong each position is (1–100), then generate two teams and play. Lines 2–4 get weaker by the depth drop.", 14, INK_DIM, true))

	var columns := VBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	root.add_child(columns)
	columns.add_child(_build_team_panel("away", "Away", "Sweden"))
	columns.add_child(_build_team_panel("home", "Home", "Canada"))

	var presets := HFlowContainer.new()
	presets.add_theme_constant_override("h_separation", 8)
	presets.add_theme_constant_override("v_separation", 8)
	root.add_child(presets)
	presets.add_child(_text("Presets:", 14, INK_DIM))
	presets.add_child(_button("Even", func() -> void: _preset(60, 60)))
	presets.add_child(_button("Home much stronger", func() -> void: _preset(45, 80)))
	presets.add_child(_button("Away much stronger", func() -> void: _preset(80, 45)))
	presets.add_child(_button("Both elite", func() -> void: _preset(85, 85)))
	presets.add_child(_button("Randomize", _randomize))

	var bottom := HFlowContainer.new()
	bottom.add_theme_constant_override("h_separation", 10)
	bottom.add_theme_constant_override("v_separation", 10)
	root.add_child(bottom)
	bottom.add_child(_button("Back to Menu", func() -> void: get_tree().change_scene_to_file(MAIN_MENU_SCENE)))
	_ot_pick = OptionButton.new()
	for entry in OVERTIME_RULES:
		_ot_pick.add_item(String(entry[0]))
	bottom.add_child(_ot_pick)
	var start := _button("Generate Teams & Play", _on_start_pressed)
	start.custom_minimum_size = Vector2(0, 56)
	root.add_child(start)
	_status = _text("", 14, INK_DIM)
	root.add_child(_status)


func _build_team_panel(side: String, title: String, default_nation: String) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.border_color = LINE
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)

	var head := HBoxContainer.new()
	head.add_child(_text(title, 20, ACCENT))
	var nation := OptionButton.new()
	for n in NATIONS:
		nation.add_item(String(n))
	nation.select(maxi(0, NATIONS.find(default_nation)))
	nation.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(nation)
	_nation_picks[side] = nation
	col.add_child(head)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	col.add_child(grid)
	for row in POSITION_ROWS:
		_add_slider_row(grid, side, String(row[1]), String(row[0]), 1, 100, DEFAULT_STRENGTH)
	_add_slider_row(grid, side, "depth", "Depth drop", 0, 20, DEFAULT_DEPTH_DROP)
	return panel


func _add_slider_row(grid: GridContainer, side: String, key: String, label: String, min_v: int, max_v: int, value: int) -> void:
	var name_label := _text(label, 15, INK)
	name_label.custom_minimum_size = Vector2(110, 0)
	grid.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = 1
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_child(slider)
	var value_label := _text(str(value), 15, ACCENT)
	value_label.custom_minimum_size = Vector2(34, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	grid.add_child(value_label)
	slider.value_changed.connect(func(v: float) -> void: value_label.text = str(int(v)))
	_controls[side][key] = slider


func _preset(away: int, home: int) -> void:
	for side in ["away", "home"]:
		var strength := away if side == "away" else home
		for row in POSITION_ROWS:
			(_controls[side][String(row[1])] as HSlider).value = strength
		(_controls[side]["depth"] as HSlider).value = DEFAULT_DEPTH_DROP


func _randomize() -> void:
	for side in ["away", "home"]:
		var base := _rng.randi_range(35, 85)
		for row in POSITION_ROWS:
			(_controls[side][String(row[1])] as HSlider).value = clampi(base + _rng.randi_range(-15, 15), 1, 100)
		(_controls[side]["depth"] as HSlider).value = _rng.randi_range(2, 12)


func _on_start_pressed() -> void:
	var generator = PlayerGeneratorScript.new()
	var away_nation := String(NATIONS[(_nation_picks["away"] as OptionButton).selected])
	var home_nation := String(NATIONS[(_nation_picks["home"] as OptionButton).selected])
	var away_name := away_nation
	var home_name := home_nation
	if away_name == home_name:
		away_name += " B"
	var away_players := _generate_team(generator, "away", away_nation)
	var home_players := _generate_team(generator, "home", home_nation)
	var overtime := String(OVERTIME_RULES[_ot_pick.selected][1])
	_setup.visible = false
	_view.visible = true
	_view.set_teams(home_name, home_players, away_name, away_players, {"overtime": overtime})


## 4 C, 4 LW, 4 RW, 3 LD, 3 RD, 2 G. Each line down is weaker by the depth drop.
func _generate_team(generator, side: String, nation: String) -> Array:
	var drop := int((_controls[side]["depth"] as HSlider).value)
	var team: Array = []
	for row in POSITION_ROWS:
		var position := String(row[1])
		var base := int((_controls[side][position] as HSlider).value)
		for i in range(int(row[2])):
			var quality := clampi(base - drop * i, 1, 100)
			team.append(generator.generate_player_for_position_quality(nation, position, PLAYER_AGE, quality))
	return team


func _back_to_setup() -> void:
	_view.visible = false
	_setup.visible = true


func _text(text: String, font_size: int, color: Color, wrap: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	return button
