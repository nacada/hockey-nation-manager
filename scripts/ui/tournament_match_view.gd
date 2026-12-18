class_name TournamentMatchView
extends PanelContainer
## Phone-portrait match screen for the managed nation's tournament games.
## Three ways to play it, mixable at any time:
##   Watch live    - play-by-play ticks along (pauses at intermissions)
##   Next period   - jump to the next intermission and read the summary
##   Sim to end    - instant result and box score
## You watch: there are no in-game decisions. Lines, goalie pulls and
## goalie changes are handled by the sim for both teams.
## When the game is over, "Done" emits finished(match) with the match Dictionary
## (same shape as QuickSim.play), ready for TournamentRunner.record.
##     view.play_game("Canada", players, "Sweden", players, options, "World Juniors · Day 2")

signal finished(match: Dictionary)

const BG := Color(0.055, 0.075, 0.10)
const CARD := Color(0.095, 0.13, 0.17)
const LINE := Color(0.22, 0.29, 0.33)
const INK := Color(0.94, 0.95, 0.91)
const INK_DIM := Color(0.66, 0.71, 0.72)
const ACCENT := Color(0.88, 0.58, 0.25)
const GOAL_COLOR := "#f0c860"
const PENALTY_COLOR := "#e98070"
const DIM_COLOR := "#9aa4a8"
## [label, slices per tick, seconds per tick]
const SPEEDS := [["Slow", 1, 0.6], ["Normal", 2, 0.35], ["Fast", 6, 0.25], ["Very fast", 25, 0.2]]

var _sim := QuickSim.new()
var _match: Dictionary = {}
var _feed_all: Array = []
var _key_only := false
var _tab := "feed"   # feed / box
var _speed := 1

var _title: Label
var _away_name: Label
var _home_name: Label
var _away_score: Label
var _home_score: Label
var _clock: Label
var _situation: Label
var _shots: Label
var _pressure: PressureBar
var _live_button: Button
var _speed_button: Button
var _period_button: Button
var _end_button: Button
var _feed_tab: Button
var _box_tab: Button
var _key_button: Button
var _feed: RichTextLabel
var _box: RichTextLabel
var _done_button: Button
var _timer: Timer


func _init() -> void:
	add_theme_stylebox_override("panel", _style(BG, BG, 0, 0, 0))
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()


# ======================================================================= public

func play_game(home_name: String, home_players: Array, away_name: String, away_players: Array, options: Dictionary, title: String) -> void:
	_stop_live()
	var opts := options.duplicate()
	opts["feed"] = true
	_match = _sim.start_match(home_name, home_players, away_name, away_players, opts)
	_feed_all = []
	_feed.clear()
	_title.text = title
	_set_tab("feed")
	_add_feed(_match["feed"])
	_refresh()


func is_playing() -> bool:
	return not _match.is_empty() and not _sim.is_final(_match)


# ======================================================================= layout

func _build() -> void:
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + String(side), 12)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	_title = _label("", 16, ACCENT, true)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_title)

	# Scoreboard: away on the left, home on the right.
	var board := PanelContainer.new()
	board.add_theme_stylebox_override("panel", _style(CARD, LINE, 1, 12, 12))
	root.add_child(board)
	var board_box := VBoxContainer.new()
	board_box.add_theme_constant_override("separation", 4)
	board.add_child(board_box)
	var row := HBoxContainer.new()
	board_box.add_child(row)
	var away_col := VBoxContainer.new()
	away_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(away_col)
	_away_name = _centered(_label("", 18, INK, true))
	away_col.add_child(_away_name)
	_away_score = _centered(_label("0", 48, INK))
	away_col.add_child(_away_score)
	var mid := VBoxContainer.new()
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(mid)
	mid.add_child(_centered(_label("at", 14, INK_DIM)))
	var home_col := VBoxContainer.new()
	home_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(home_col)
	_home_name = _centered(_label("", 18, INK, true))
	home_col.add_child(_home_name)
	_home_score = _centered(_label("0", 48, INK))
	home_col.add_child(_home_score)
	_clock = _centered(_label("", 18, ACCENT))
	board_box.add_child(_clock)
	_situation = _centered(_label("", 14, INK_DIM))
	board_box.add_child(_situation)
	_shots = _centered(_label("", 15, INK_DIM))
	board_box.add_child(_shots)
	_pressure = PressureBar.new()
	board_box.add_child(_pressure)

	# Controls.
	var controls := GridContainer.new()
	controls.columns = 2
	controls.add_theme_constant_override("h_separation", 8)
	controls.add_theme_constant_override("v_separation", 8)
	root.add_child(controls)
	_live_button = _button("Watch live", _on_live_pressed)
	_speed_button = _button("Speed: Normal", _on_speed_pressed, false)
	_period_button = _button("Next period", _on_period_pressed)
	_end_button = _button("Sim to end", _on_end_pressed)
	for b in [_live_button, _speed_button, _period_button, _end_button]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 76)
		controls.add_child(b)

	# Tabs: play-by-play / box score, plus a key-moments filter.
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	root.add_child(tabs)
	_feed_tab = _button("Plays", _on_tab.bind("feed"), false)
	_box_tab = _button("Box score", _on_tab.bind("box"), false)
	_key_button = _button("Key only", _on_key_toggled, false)
	for b in [_feed_tab, _box_tab, _key_button]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 60)
		tabs.add_child(b)

	var page := PanelContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_stylebox_override("panel", _style(CARD, LINE, 1, 12, 10))
	root.add_child(page)
	_feed = _rich()
	page.add_child(_feed)
	_box = _rich()
	_box.scroll_following = false
	_box.visible = false
	page.add_child(_box)

	_done_button = _button("Done", _on_done_pressed)
	_done_button.custom_minimum_size = Vector2(0, 84)
	_done_button.visible = false
	root.add_child(_done_button)

	_timer = Timer.new()
	_timer.timeout.connect(_on_tick)
	add_child(_timer)
	_apply_speed()


# ======================================================================= controls

func _on_live_pressed() -> void:
	if not is_playing():
		return
	if _timer.is_stopped():
		if _tab == "box":
			_set_tab("feed")
		_timer.start()
	else:
		_timer.stop()
	_update_controls()


func _on_speed_pressed() -> void:
	_speed = (_speed + 1) % SPEEDS.size()
	_apply_speed()


func _apply_speed() -> void:
	_speed_button.text = "Speed: %s" % String(SPEEDS[_speed][0])
	_timer.wait_time = float(SPEEDS[_speed][2])


func _on_tick() -> void:
	if not is_playing():
		_stop_live()
		return
	for _i in range(int(SPEEDS[_speed][1])):
		var before := String(_match["phase"])
		_add_feed(_sim.step(_match))
		var after := String(_match["phase"])
		# Pause at intermissions, before a shootout and at the final horn.
		if _sim.is_final(_match) or (before == "in_play" and after != "in_play"):
			_stop_live()
			break
	_refresh()


func _on_period_pressed() -> void:
	if not is_playing():
		return
	_stop_live()
	_add_feed(_sim.sim_period(_match))
	_refresh()


func _on_end_pressed() -> void:
	if not is_playing():
		return
	_stop_live()
	_add_feed(_sim.sim_to_end(_match))
	_set_tab("box")
	_refresh()


func _on_tab(tab: String) -> void:
	_set_tab(tab)
	_refresh()


func _on_key_toggled() -> void:
	_key_only = not _key_only
	_key_button.text = "All plays" if _key_only else "Key only"
	_feed.clear()
	for e in _feed_all:
		if _passes(e):
			_feed.append_text(_feed_line(e) + "\n")


func _on_done_pressed() -> void:
	if _match.is_empty() or not _sim.is_final(_match):
		return
	_stop_live()
	var m := _match
	_match = {}
	finished.emit(m)


func _stop_live() -> void:
	if _timer != null:
		_timer.stop()
	_update_controls()


func _set_tab(tab: String) -> void:
	_tab = tab
	_feed.visible = tab == "feed"
	_box.visible = tab == "box"


# ======================================================================= display

func _refresh() -> void:
	if _match.is_empty():
		return
	var score: Dictionary = _match["sim"]["score"]
	var ts: Dictionary = _match["team_stats"]
	_away_name.text = String(_match["names"]["away"])
	_home_name.text = String(_match["names"]["home"])
	_away_score.text = str(int(score["away"]))
	_home_score.text = str(int(score["home"]))
	_clock.text = _sim.period_label(_match)
	_situation.text = _sim.strength_text(_match) if String(_match["phase"]) == "in_play" else ""
	_shots.text = "Shots  %d  –  %d   ·   Chances  %d  –  %d" % [int(ts["away"]["shots"]), int(ts["home"]["shots"]),
		int(ts["away"].get("high_danger", 0)), int(ts["home"].get("high_danger", 0))]
	_pressure.pressure = float(_match.get("pressure", 0.0))
	if _tab == "box":
		_render_box()
	_update_controls()


func _update_controls() -> void:
	if _live_button == null:
		return
	var playing := is_playing()
	for b in [_live_button, _period_button, _end_button]:
		(b as Button).disabled = not playing
	var live := _timer != null and not _timer.is_stopped()
	_live_button.text = "Pause" if live else "Watch live"
	_done_button.visible = not _match.is_empty() and not playing


func _add_feed(entries: Array) -> void:
	for e in entries:
		_feed_all.append(e)
		if _passes(e):
			_feed.append_text(_feed_line(e) + "\n")


func _passes(entry: Dictionary) -> bool:
	return not _key_only or String(entry["type"]) in ["goal", "penalty", "period", "final", "shootout"]


func _feed_line(entry: Dictionary) -> String:
	var kind := String(entry["type"])
	var text := String(entry["text"])
	var stamp := ""
	if not (kind in ["period", "final", "shootout"]):
		stamp = "[color=%s]%s %s[/color]   " % [DIM_COLOR, _sim._period_name(int(entry["period"])), String(entry["clock"])]
	match kind:
		"goal":
			return stamp + "[b][color=%s]%s[/color][/b]" % [GOAL_COLOR, text]
		"penalty":
			return stamp + "[color=%s]%s[/color]" % [PENALTY_COLOR, text]
		"period", "final":
			return "\n[b]%s[/b]" % text
		"shootout":
			return "[b]%s[/b]" % text
	return stamp + "[color=%s]%s[/color]" % [DIM_COLOR, text]


## Box score as text: scoring summary, then each team's skaters with points and its goalies.
func _render_box() -> void:
	var box: Dictionary = _sim.box_score(_match)
	var lines: Array[String] = []
	lines.append("[b]%s[/b]" % String(box["status"]))
	var goals: Array = box["goals"]
	if not goals.is_empty():
		lines.append("")
		lines.append("[color=%s]SCORING[/color]" % DIM_COLOR)
		for g in goals:
			var assists: Array = g.get("assists", [])
			lines.append("%s %s  [b]%s[/b] (%s)%s" % [_sim._period_name(int(g.get("period", 1))), String(g.get("clock", "")),
				String(g.get("scorer", "")), String(_match["names"][String(g.get("side", "home"))]),
				"" if assists.is_empty() else "  from " + ", ".join(PackedStringArray(assists))])
	for side in ["away", "home"]:
		var t: Dictionary = box["teams"][side]
		lines.append("")
		lines.append("[b][color=%s]%s[/color][/b]   %d goals · %d shots · %d high-danger · %d breakaways · PP %s · %d PIM" % [GOAL_COLOR, String(t["name"]),
			int(t["goals"]), int(t["shots"]), int(t.get("high_danger", 0)), int(t.get("breakaways", 0)), String(t["pp"]), int(t["pim"])])
		var skaters: Array = (t["skaters"] as Array).duplicate()
		skaters.sort_custom(func(x, y) -> bool:
			var px := int(x["g"]) + int(x["a"])
			var py := int(y["g"]) + int(y["a"])
			if px != py:
				return px > py
			return int(x["g"]) > int(y["g"]))
		for s in skaters:
			if int(s["g"]) + int(s["a"]) == 0 and int(s["pim"]) == 0:
				continue
			lines.append("  %s (%s)   %dG %dA   %+d%s" % [String(s["name"]), String(s["position"]), int(s["g"]), int(s["a"]),
				int(s["pm"]), "" if int(s["pim"]) == 0 else "   %d PIM" % int(s["pim"])])
		for gl in t["goalies"]:
			var sa := int(gl["sa"])
			lines.append("  [color=%s]%s (G)   %d saves on %d%s[/color]" % [DIM_COLOR, String(gl["name"]), int(gl["sv"]), sa,
				"" if sa == 0 else "   %.3f" % (float(gl["sv"]) / float(sa))])
	_box.clear()
	_box.append_text("\n".join(lines))


# ======================================================================= widgets

func _label(text: String, size: int, color: Color, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size + 6)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _centered(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _button(text: String, callback: Callable, primary: bool = true) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 22)
	var fill := ACCENT if primary else CARD
	var ink := Color(0.08, 0.11, 0.16) if primary else INK
	b.add_theme_stylebox_override("normal", _style(fill, ACCENT, 1, 10, 8))
	b.add_theme_stylebox_override("hover", _style(fill.lightened(0.1), ACCENT, 1, 10, 8))
	b.add_theme_stylebox_override("pressed", _style(fill.darkened(0.15), ACCENT, 1, 10, 8))
	b.add_theme_stylebox_override("disabled", _style(LINE, LINE, 1, 10, 8))
	for key in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(key, ink)
	b.pressed.connect(callback)
	return b


func _rich() -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.scroll_following = true
	r.selection_enabled = false
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_theme_font_size_override("normal_font_size", 20)
	r.add_theme_font_size_override("bold_font_size", 20)
	r.add_theme_color_override("default_color", INK)
	return r


func _style(fill: Color, border: Color, width: int, radius: int, padding: int) -> StyleBoxFlat:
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
