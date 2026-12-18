class_name MatchCenterView
extends PanelContainer
## Full-screen match screen. Add it as a full-rect child and give it teams:
##     var view := MatchCenterView.new()
##     add_child(view)
##     view.set_teams("Canada", canada_players, "Sweden", sweden_players)
## or, inside a world, let the manager pick two nations from the player pool:
##     view.use_player_pool(players)
##
## Layout (fits 1152x648 and up):
##   scoreboard  |  controls  |  tabs: Play-by-play / Box Score / Lines / Balance Test

signal close_requested

const PlayerGeneratorScript = preload("res://scripts/sim/player_generator.gd")

const BG := Color(0.06, 0.08, 0.11)
const PANEL := Color(0.10, 0.13, 0.17)
const LINE := Color(0.26, 0.31, 0.36)
const INK := Color(0.93, 0.94, 0.90)
const INK_DIM := Color(0.62, 0.66, 0.68)
const ACCENT := Color(0.85, 0.56, 0.24)
const GOAL_COLOR := "#f0c860"
const PENALTY_COLOR := "#e98070"
const DIM_COLOR := "#9aa4a8"

const SPEEDS := [["Slow", 1, 0.6], ["Normal", 2, 0.35], ["Fast", 6, 0.25], ["Very fast", 25, 0.2]]
const OVERTIME_RULES := [["OT + shootout", "shootout"], ["Sudden-death OT", "sudden_death"], ["Ties allowed", "none"]]
const AGE_GROUPS := [["Senior", 99], ["U20", 19], ["U18", 17]]
const ROSTER_NEEDS := {"C": 4, "LW": 4, "RW": 4, "LD": 3, "RD": 3, "G": 2}
const TEST_GAMES := 50
const TAB_FEED := 0
const TAB_BOX := 1
const TAB_LINES := 2

## Quick sim (time slices, used for every game in the world) or the detailed
## event-by-event engine. Both share the same match data and controls.
const ENGINES := [["Quick sim", "quick"], ["Detailed sim", "detailed"]]
var _quick := QuickSim.new()
var _detailed := MatchEngine.new()
var _engine = _quick
var _engine_pick: OptionButton
var _generator = PlayerGeneratorScript.new()
var _match: Dictionary = {}
var _teams := {"home": {"name": "", "players": []}, "away": {"name": "", "players": []}}
var _options: Dictionary = {}
var _all_feed: Array = []
var _pool: Array = []
var _nations: Array = []

var _setup_bar: HFlowContainer
var _away_pick: OptionButton
var _home_pick: OptionButton
var _age_pick: OptionButton
var _ot_pick: OptionButton
var _away_name: Label
var _home_name: Label
var _away_score: Label
var _home_score: Label
var _clock_label: Label
var _situation_label: Label
var _shots_label: Label
var _pressure: PressureBar
var _play_button: Button
var _speed_pick: OptionButton
var _step_buttons: Array = []
var _tabs: TabContainer
var _feed_label: RichTextLabel
var _key_only: CheckBox
var _box_root: VBoxContainer
var _lines_label: RichTextLabel
var _test_label: RichTextLabel
var _timer: Timer


func _init() -> void:
	add_theme_stylebox_override("panel", _style(BG, BG, 0, 0))
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build()


# ======================================================================= public

func set_teams(home_name: String, home_players: Array, away_name: String, away_players: Array, options: Dictionary = {}) -> void:
	_teams = {"home": {"name": home_name, "players": home_players}, "away": {"name": away_name, "players": away_players}}
	_options = options
	_setup_bar.visible = false
	_start_new_game()


## World mode: pick any two nations from the pool.
func use_player_pool(pool: Array) -> void:
	_pool = pool
	_setup_bar.visible = true
	var counts := {}
	for p in pool:
		counts[String(p.nation)] = int(counts.get(String(p.nation), 0)) + 1
	_nations = counts.keys()
	_nations.sort_custom(func(a, b) -> bool: return int(counts[a]) > int(counts[b]))
	for pick in [_away_pick, _home_pick]:
		pick.clear()
		for nation in _nations:
			pick.add_item(String(nation))
	if _nations.size() > 1:
		_home_pick.select(0)
		_away_pick.select(1)


# ======================================================================= layout

func _build() -> void:
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + String(side), 10)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)

	# World mode only: nation pickers.
	_setup_bar = HFlowContainer.new()
	_setup_bar.add_theme_constant_override("separation", 6)
	_setup_bar.visible = false
	root.add_child(_setup_bar)
	_away_pick = OptionButton.new()
	_home_pick = OptionButton.new()
	_age_pick = _option_button(AGE_GROUPS)
	_ot_pick = _option_button(OVERTIME_RULES)
	_setup_bar.add_child(_text("Away", 14, INK_DIM))
	_setup_bar.add_child(_away_pick)
	_setup_bar.add_child(_text("at", 14, INK_DIM))
	_setup_bar.add_child(_home_pick)
	_setup_bar.add_child(_age_pick)
	_setup_bar.add_child(_ot_pick)
	_setup_bar.add_child(_button("Start Game", _on_pool_start))

	# Scoreboard.
	var board := PanelContainer.new()
	board.add_theme_stylebox_override("panel", _style(PANEL, LINE, 1, 8))
	root.add_child(board)
	var board_row := HBoxContainer.new()
	board_row.add_theme_constant_override("separation", 8)
	board.add_child(board_row)
	_away_name = _text("Away", 19, INK)
	_away_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_away_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_away_name.clip_text = true
	_away_score = _text("0", 36, ACCENT)
	var middle := VBoxContainer.new()
	middle.custom_minimum_size = Vector2(190, 0)
	middle.add_theme_constant_override("separation", 0)
	_clock_label = _centered(_text("", 20, INK))
	_situation_label = _centered(_text("", 14, ACCENT))
	_shots_label = _centered(_text("", 14, INK_DIM))
	middle.add_child(_clock_label)
	middle.add_child(_situation_label)
	middle.add_child(_shots_label)
	_pressure = PressureBar.new()
	middle.add_child(_pressure)
	_home_score = _text("0", 36, ACCENT)
	_home_name = _text("Home", 19, INK)
	_home_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_home_name.clip_text = true
	for c in [_away_name, _away_score, middle, _home_score, _home_name]:
		board_row.add_child(c)

	# Controls.
	# Wraps onto extra rows on a narrow (phone) screen.
	var controls := HFlowContainer.new()
	controls.add_theme_constant_override("h_separation", 6)
	controls.add_theme_constant_override("v_separation", 6)
	root.add_child(controls)
	_engine_pick = _option_button(ENGINES)
	_engine_pick.item_selected.connect(_on_engine_selected)
	controls.add_child(_engine_pick)
	_play_button = _button("Watch Live", _on_play_pressed)
	_play_button.custom_minimum_size = Vector2(120, 0)
	controls.add_child(_play_button)
	_speed_pick = _option_button(SPEEDS)
	_speed_pick.select(1)
	_speed_pick.item_selected.connect(func(_i: int) -> void: _apply_speed())
	controls.add_child(_speed_pick)
	for entry in [["Next Event", _on_next_pressed], ["Sim Period", _on_period_pressed], ["Sim to End", _on_end_pressed]]:
		var b := _button(String(entry[0]), entry[1])
		_step_buttons.append(b)
		controls.add_child(b)
	controls.add_child(_button("Replay", _on_replay_pressed))
	controls.add_child(_button("Close", _on_close_pressed))

	# Tabs.
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.tab_changed.connect(func(_t: int) -> void: _refresh_tab())
	root.add_child(_tabs)

	var feed_page := VBoxContainer.new()
	feed_page.name = "Play-by-play"
	_key_only = CheckBox.new()
	_key_only.text = "Key moments only (goals, penalties, periods)"
	_key_only.toggled.connect(func(_on: bool) -> void: _rerender_feed())
	feed_page.add_child(_key_only)
	_feed_label = _rich(16)
	_feed_label.scroll_following = true
	feed_page.add_child(_feed_label)
	_tabs.add_child(feed_page)

	var box_scroll := ScrollContainer.new()
	box_scroll.name = "Box Score"
	box_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box_root = VBoxContainer.new()
	_box_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box_root.add_theme_constant_override("separation", 6)
	box_scroll.add_child(_box_root)
	_tabs.add_child(box_scroll)

	_lines_label = _rich(15)
	_lines_label.name = "Lines"
	_tabs.add_child(_lines_label)

	var test_page := VBoxContainer.new()
	test_page.name = "Balance Test"
	test_page.add_child(_button("Play instant games with these teams (200 quick / 50 detailed)", _on_test_pressed))
	_test_label = _rich(16)
	_test_label.text = "Plays many games between the current teams, times them, and compares the averages with the NHL."
	test_page.add_child(_test_label)
	_tabs.add_child(test_page)

	_timer = Timer.new()
	_timer.timeout.connect(_on_live_tick)
	add_child(_timer)
	_apply_speed()
	_update_controls()


# ======================================================================= game flow

func _start_new_game() -> void:
	_stop_live()
	var home: Dictionary = _teams["home"]
	var away: Dictionary = _teams["away"]
	if (home["players"] as Array).is_empty() or (away["players"] as Array).is_empty():
		return
	_match = _engine.start_match(String(home["name"]), home["players"], String(away["name"]), away["players"], _options)
	_all_feed = []
	_feed_label.clear()
	_add_feed(_match["feed"])
	_tabs.current_tab = TAB_FEED
	_refresh()


func _on_pool_start() -> void:
	if _nations.size() < 2:
		_situation_label.text = "Generate a world first (need two nations)."
		return
	var home := String(_nations[_home_pick.selected])
	var away := String(_nations[_away_pick.selected])
	if home == away:
		_situation_label.text = "Pick two different nations."
		return
	var max_age := int(AGE_GROUPS[_age_pick.selected][1])
	_teams = {"home": {"name": home, "players": _build_pool_team(home, max_age)},
		"away": {"name": away, "players": _build_pool_team(away, max_age)}}
	_options = {"overtime": String(OVERTIME_RULES[_ot_pick.selected][1])}
	_start_new_game()


func _on_engine_selected(index: int) -> void:
	_engine = _quick if String(ENGINES[index][1]) == "quick" else _detailed
	_start_new_game()


func _on_replay_pressed() -> void:
	_start_new_game()


func _on_close_pressed() -> void:
	_stop_live()
	close_requested.emit()


func _on_play_pressed() -> void:
	if _match.is_empty() or _engine.is_final(_match):
		return
	if _timer.is_stopped():
		_tabs.current_tab = TAB_FEED if _tabs.current_tab == 3 else _tabs.current_tab
		_timer.start()
	else:
		_timer.stop()
	_update_controls()


func _on_live_tick() -> void:
	if _match.is_empty():
		_stop_live()
		return
	var events := int(SPEEDS[_speed_pick.selected][1])
	for _i in range(events):
		var before := String(_match["phase"])
		_add_feed(_engine.step(_match))
		var after := String(_match["phase"])
		# Pause at intermissions, before a shootout and at the final.
		if _engine.is_final(_match) or (before == "in_play" and after != "in_play"):
			_stop_live()
			break
	_refresh()


func _on_next_pressed() -> void:
	if _match.is_empty():
		return
	_add_feed(_engine.step(_match))
	_refresh()


func _on_period_pressed() -> void:
	if _match.is_empty():
		return
	_stop_live()
	_add_feed(_engine.sim_period(_match))
	_refresh()


func _on_end_pressed() -> void:
	if _match.is_empty():
		return
	_stop_live()
	_add_feed(_engine.sim_to_end(_match))
	_tabs.current_tab = TAB_BOX
	_refresh()


func _stop_live() -> void:
	if _timer != null:
		_timer.stop()
	_update_controls()


func _apply_speed() -> void:
	_timer.wait_time = float(SPEEDS[_speed_pick.selected][2])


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
	_clock_label.text = _engine.period_label(_match)
	_situation_label.text = _engine.strength_text(_match) if String(_match["phase"]) == "in_play" else ""
	_shots_label.text = "Shots  %d  –  %d" % [int(ts["away"]["shots"]), int(ts["home"]["shots"])]
	_pressure.pressure = float(_match.get("pressure", 0.0))
	_refresh_tab()
	_update_controls()


func _refresh_tab() -> void:
	if _match.is_empty():
		return
	match _tabs.current_tab:
		TAB_BOX:
			_render_box_score()
		TAB_LINES:
			_render_lines()


func _update_controls() -> void:
	var playable: bool = not _match.is_empty() and not _engine.is_final(_match)
	if _play_button == null:
		return
	_play_button.disabled = not playable
	for b in _step_buttons:
		(b as Button).disabled = not playable
	var live := _timer != null and not _timer.is_stopped()
	_play_button.text = "Pause" if live else "Watch Live"


func _add_feed(entries: Array) -> void:
	for e in entries:
		_all_feed.append(e)
		if _feed_passes(e):
			_feed_label.append_text(_feed_line(e) + "\n")


func _rerender_feed() -> void:
	_feed_label.clear()
	for e in _all_feed:
		if _feed_passes(e):
			_feed_label.append_text(_feed_line(e) + "\n")


func _feed_passes(entry: Dictionary) -> bool:
	if not _key_only.button_pressed:
		return true
	return String(entry["type"]) in ["goal", "penalty", "period", "final", "shootout"]


func _feed_line(entry: Dictionary) -> String:
	var kind := String(entry["type"])
	var text := String(entry["text"])
	var stamp := ""
	if not (kind in ["period", "final", "shootout"]):
		stamp = "[color=%s]%s %s[/color]   " % [DIM_COLOR, _engine._period_name(int(entry["period"])), String(entry["clock"])]
	var line := stamp + "[color=%s]%s[/color]" % [DIM_COLOR, text]
	if kind == "goal":
		line = stamp + "[b][color=%s]%s[/color][/b]" % [GOAL_COLOR, text]
	elif kind == "penalty":
		line = stamp + "[color=%s]%s[/color]" % [PENALTY_COLOR, text]
	elif kind == "period" or kind == "final":
		line = "\n[b]%s[/b]" % text
	elif kind == "shootout":
		line = "[b]%s[/b]" % text
	return line


func _render_box_score() -> void:
	for child in _box_root.get_children():
		_box_root.remove_child(child)
		child.queue_free()
	var box: Dictionary = _engine.box_score(_match)
	var teams: Dictionary = box["teams"]

	var total_fo: int = int(teams["home"]["fow"]) + int(teams["away"]["fow"])
	var summary_rows: Array = []
	for side in ["away", "home"]:
		var t: Dictionary = teams[side]
		summary_rows.append([String(t["name"]), str(int(t["goals"])), str(int(t["shots"])), String(t["pp"]),
			str(int(t["pim"])), "%.0f%%" % (100.0 * float(t["fow"]) / maxf(float(total_fo), 1.0))])
	_box_root.add_child(_table(["Team", "G", "SOG", "PP", "PIM", "FO%"], summary_rows))

	var events: Array[String] = []
	for g in box["goals"]:
		var assists: Array = g["assists"]
		events.append("[color=%s]%s %s[/color]  [b]%s[/b]  %s%s  (%s)" % [DIM_COLOR, _engine._period_name(int(g["period"])),
			String(g["clock"]), String(_match["names"][String(g["side"])]), String(g["scorer"]),
			"" if String(g["strength"]) == "EV" else " [%s]" % String(g["strength"]),
			"unassisted" if assists.is_empty() else ", ".join(assists)])
	for p in box["penalties"]:
		events.append("[color=%s]%s %s  %s, %d min %s[/color]" % [PENALTY_COLOR, _engine._period_name(int(p["period"])),
			String(p["clock"]), String(p["player"]), int(p["minutes"]), String(p["infraction"]).to_lower()])
	var so: Dictionary = box["shootout"]
	if not so.is_empty():
		events.append("[b]Shootout:[/b] %s %d, %s %d" % [String(teams["away"]["name"]), int(so["away"]), String(teams["home"]["name"]), int(so["home"])])
	if not events.is_empty():
		var summary := _rich(14)
		summary.fit_content = true
		summary.scroll_active = false
		summary.text = "\n".join(events)
		_box_root.add_child(summary)

	for side in ["away", "home"]:
		var t: Dictionary = teams[side]
		_box_root.add_child(_text(String(t["name"]), 18, ACCENT))
		var rows: Array = []
		for s in t["skaters"]:
			var fo := ""
			if int(s["fow"]) + int(s["fol"]) > 0:
				fo = "%d-%d" % [int(s["fow"]), int(s["fol"])]
			rows.append([String(s["name"]), String(s["position"]), str(int(s["g"])), str(int(s["a"])),
				str(int(s["g"]) + int(s["a"])), "%+d" % int(s["pm"]), str(int(s["shots"])), str(int(s["pim"])),
				MatchEngine.toi_text(float(s["toi"])), fo])
		_box_root.add_child(_table(["Player", "Pos", "G", "A", "P", "+/-", "SOG", "PIM", "TOI", "FO"], rows))
		var goalie_rows: Array = []
		for g in t["goalies"]:
			var sa := int(g["sa"])
			goalie_rows.append([String(g["name"]), str(sa), str(int(g["sv"])), str(int(g["ga"])),
				("%.3f" % (float(g["sv"]) / float(sa))) if sa > 0 else "-", MatchEngine.toi_text(float(g["toi"])), String(g["decision"])])
		_box_root.add_child(_table(["Goalie", "SA", "SV", "GA", "SV%", "TOI", "Dec"], goalie_rows))


func _render_lines() -> void:
	var out: Array[String] = []
	for side in ["away", "home"]:
		var lineup: Dictionary = _match["lineups"][side]
		var on_ice := {}
		for p in _match["units"][side]:
			on_ice[int(p.id)] = true
		out.append("[b][color=#d98f3d]%s[/color][/b]" % String(_match["names"][side]))
		var i := 0
		for line in lineup["lines"]:
			i += 1
			out.append("  Line %d:  %s" % [i, _players_text(line, on_ice)])
		i = 0
		for pair in lineup["pairs"]:
			i += 1
			out.append("  Pair %d:  %s" % [i, _players_text(pair, on_ice)])
		i = 0
		for unit in lineup["pp_units"]:
			i += 1
			out.append("  [color=%s]PP%d:  %s[/color]" % [DIM_COLOR, i, _players_text(unit, {})])
		i = 0
		for unit in lineup["pk_units"]:
			i += 1
			out.append("  [color=%s]PK%d:  %s[/color]" % [DIM_COLOR, i, _players_text(unit, {})])
		var goalies: Array = lineup["goalies"]
		if not goalies.is_empty():
			out.append("  Goalie:  %s" % goalies[0].get_full_name())
		out.append("")
	out.append("[color=%s]Bold = on the ice now.  Number = energy (100 = fresh).[/color]" % DIM_COLOR)
	_lines_label.text = "\n".join(out)


func _players_text(players: Array, on_ice: Dictionary) -> String:
	var parts: Array[String] = []
	for p in players:
		var energy := int(round(float(_match["energy"].get(int(p.id), 100.0))))
		var energy_color := "#7fcf8a" if energy >= 70 else ("#e8c060" if energy >= 45 else "#e98070")
		var label := "%s %s [color=%s]%d[/color]" % [String(p.position), p.get_full_name(), energy_color, energy]
		if on_ice.has(int(p.id)):
			label = "[b]%s[/b]" % label
		parts.append(label)
	return "   ".join(parts)


# ======================================================================= balance test

func _on_test_pressed() -> void:
	_stop_live()
	var home: Dictionary = _teams["home"]
	var away: Dictionary = _teams["away"]
	if (home["players"] as Array).is_empty():
		_test_label.text = "Start a game first."
		return
	var totals := {"goals": 0.0, "shots": 0.0, "pp_opps": 0.0, "pp_goals": 0.0, "pim": 0.0,
		"home_wins": 0.0, "away_wins": 0.0, "ot": 0.0, "so": 0.0, "events": 0.0,
		"home_goals": 0.0, "away_goals": 0.0}
	var started := Time.get_ticks_msec()
	var game_count := test_game_count()
	# Lineups are built once (as a league would) so the timing shows the games themselves.
	var lineup_start := Time.get_ticks_usec()
	var game_options := _options.duplicate()
	game_options["feed"] = false
	game_options["home_lineup"] = MatchEngine.auto_lineup(home["players"])
	game_options["away_lineup"] = MatchEngine.auto_lineup(away["players"])
	var lineup_us := float(Time.get_ticks_usec() - lineup_start)
	var setup_us := 0.0
	var play_us := 0.0
	var highest_total := 0
	var highest_score := ""
	var big_games := 0
	var scorer_goals := {}
	var scorer_names := {}
	for _g in range(game_count):
		var t0 := Time.get_ticks_usec()
		var m: Dictionary = _engine.start_match(String(home["name"]), home["players"], String(away["name"]), away["players"], game_options)
		var t1 := Time.get_ticks_usec()
		_engine.sim_to_end(m)
		var t2 := Time.get_ticks_usec()
		setup_us += float(t1 - t0)
		play_us += float(t2 - t1)
		var total := int(m["sim"]["score"]["home"]) + int(m["sim"]["score"]["away"])
		if total >= 9:
			big_games += 1
		if total > highest_total:
			highest_total = total
			highest_score = "%s %d, %s %d" % [String(away["name"]), int(m["sim"]["score"]["away"]), String(home["name"]), int(m["sim"]["score"]["home"])]
		for pid in m["player_stats"].keys():
			var ps: Dictionary = m["player_stats"][pid]
			if int(ps["g"]) > 0:
				scorer_goals[pid] = int(scorer_goals.get(pid, 0)) + int(ps["g"])
				scorer_names[pid] = "%s (%s, %s)" % [String(ps["name"]), String(ps["position"]), String(m["names"][String(ps["side"])])]
		for side in ["home", "away"]:
			var ts: Dictionary = m["team_stats"][side]
			totals["goals"] += float(m["sim"]["score"][side])
			totals[side + "_goals"] += float(m["sim"]["score"][side])
			totals["shots"] += float(ts["shots"])
			totals["pim"] += float(ts["pim"])
			totals["pp_goals"] += float(ts["pp_goals"])
			totals["pp_opps"] += float(ts["pp_opps"])
		var hs := int(m["sim"]["score"]["home"])
		var as_ := int(m["sim"]["score"]["away"])
		if hs > as_:
			totals["home_wins"] += 1.0
		elif as_ > hs:
			totals["away_wins"] += 1.0
		if String(m["final_type"]) == "OT":
			totals["ot"] += 1.0
		elif String(m["final_type"]) == "SO":
			totals["so"] += 1.0
		totals["events"] += float(m["sim"]["event_number"])
	var team_games := float(game_count * 2)
	var n := float(game_count)
	var elapsed_ms := float(Time.get_ticks_msec() - started)
	var lines: Array[String] = []
	lines.append("[b]%d games, %s at %s[/b]   [color=%s]%s: %.2f seconds, %.1f ms per game[/color]" % [game_count, String(away["name"]), String(home["name"]),
		DIM_COLOR, String(ENGINES[_engine_pick.selected][0]), elapsed_ms / 1000.0, elapsed_ms / n])
	lines.append("")
	lines.append("%s won [b]%.0f%%[/b], %s won [b]%.0f%%[/b]   (average score %.1f – %.1f)" % [String(away["name"]), 100.0 * totals["away_wins"] / n,
		String(home["name"]), 100.0 * totals["home_wins"] / n, totals["away_goals"] / n, totals["home_goals"] / n])
	lines.append("")
	lines.append(_test_row("Goals per team per game", "%.2f" % (totals["goals"] / team_games), "about 3.0"))
	lines.append(_test_row("Shots per team per game", "%.1f" % (totals["shots"] / team_games), "about 29"))
	lines.append(_test_row("Save %", "%.3f" % (1.0 - totals["goals"] / maxf(totals["shots"], 1.0)), "about .900"))
	lines.append(_test_row("Power plays per team per game", "%.2f" % (totals["pp_opps"] / team_games), "about 3.0"))
	lines.append(_test_row("Power play %", "%.1f%%" % (100.0 * totals["pp_goals"] / maxf(totals["pp_opps"], 1.0)), "about 21%"))
	lines.append(_test_row("PIM per team per game", "%.1f" % (totals["pim"] / team_games), "about 8"))
	lines.append(_test_row("Games to overtime", "%.0f%%" % (100.0 * (totals["ot"] + totals["so"]) / n), "about 23%"))
	lines.append(_test_row("Shootouts", "%.0f%%" % (100.0 * totals["so"] / n), "about 8%"))
	lines.append(_test_row("Events (or time slices) per game", "%.0f" % (totals["events"] / n), ""))
	lines.append("")
	lines.append("[b]Swings[/b]")
	lines.append(_test_row("Highest-scoring game", "%s" % highest_score, ""))
	lines.append(_test_row("Games with 9+ total goals", "%.1f%%" % (100.0 * float(big_games) / n), "about 15-20%"))
	var top_id = null
	for pid in scorer_goals.keys():
		if top_id == null or int(scorer_goals[pid]) > int(scorer_goals[top_id]):
			top_id = pid
	if top_id != null:
		var per_82 := float(scorer_goals[top_id]) / n * 82.0
		lines.append(_test_row("Top goal scorer", "%s: %d goals, a %.0f-goal pace over 82 games" % [String(scorer_names[top_id]), int(scorer_goals[top_id]), per_82], ""))
	lines.append("")
	lines.append("[color=%s]Time: lineups %.2f ms (once), setup %.2f ms per game, play %.2f ms per game[/color]" % [DIM_COLOR, lineup_us / 1000.0, setup_us / n / 1000.0, play_us / n / 1000.0])
	_test_label.text = "\n".join(lines)


func test_game_count() -> int:
	return 200 if _engine == _quick else TEST_GAMES


func _test_row(label: String, value: String, nhl: String) -> String:
	if nhl == "":
		return "%s:  [b]%s[/b]" % [label, value]
	return "%s:  [b]%s[/b]   [color=%s](NHL %s)[/color]" % [label, value, DIM_COLOR, nhl]


# ======================================================================= teams from a world

func _build_pool_team(nation: String, max_age: int) -> Array:
	var by_position := {}
	for position in ROSTER_NEEDS.keys():
		by_position[position] = []
	for p in _pool:
		if String(p.nation) == nation and int(p.age) <= max_age and by_position.has(String(p.position)):
			(by_position[String(p.position)] as Array).append(p)
	var team: Array = []
	for position in ROSTER_NEEDS.keys():
		var list: Array = by_position[position]
		list.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
		for i in range(int(ROSTER_NEEDS[position])):
			if i < list.size():
				team.append(list[i])
			else:
				var depth = _generator.generate_player_for_position(nation, String(position), clampi(max_age if max_age < 99 else 24, 16, 30))
				depth.id = 900000000 + depth.id
				team.append(depth)
	return team


# ======================================================================= widgets

## A simple grid table: header row, then rows of strings. First column left-aligned.
func _table(headers: Array, rows: Array) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(PANEL, LINE, 1, 6))
	var grid := GridContainer.new()
	grid.columns = headers.size()
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 3)
	panel.add_child(grid)
	for i in range(headers.size()):
		var h := _text(String(headers[i]), 13, ACCENT)
		if i == 0:
			h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			h.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(h)
	for row in rows:
		for i in range(headers.size()):
			var cell := _text(String(row[i]) if i < row.size() else "", 14, INK)
			if i > 0:
				cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			grid.add_child(cell)
	return panel


func _text(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", maxi(18, font_size + 4))
	label.add_theme_color_override("font_color", color)
	return label


func _centered(label: Label) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	return button


func _option_button(entries: Array) -> OptionButton:
	var pick := OptionButton.new()
	for entry in entries:
		pick.add_item(String(entry[0]))
	return pick


func _rich(font_size: int) -> RichTextLabel:
	var rich := RichTextLabel.new()
	rich.bbcode_enabled = true
	rich.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rich.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rich.add_theme_font_size_override("normal_font_size", maxi(18, font_size + 4))
	rich.add_theme_font_size_override("bold_font_size", maxi(18, font_size + 4))
	rich.add_theme_color_override("default_color", INK)
	return rich


func _style(fill: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	return box
