class_name NationalProgramView
extends PanelContainer
## Run a nation's youth program: yearly ideal, camp calendar and budget, the U18 and
## U20 rosters (and their redshirts) that camps invite, and past camp results.
##     var view := NationalProgramView.new()
##     add_child(view)
##     view.open(country_database, player_pool, "Canada")
## Any nation can be viewed; tick "I run this program" to take over its
## decisions (otherwise the AI makes them at the start of each program year).

signal close_requested

const BG := Color(0.06, 0.08, 0.11)
const PANEL := Color(0.10, 0.13, 0.17)
const LINE := Color(0.26, 0.31, 0.36)
const INK := Color(0.93, 0.94, 0.90)
const INK_DIM := Color(0.62, 0.66, 0.68)
const ACCENT := Color(0.85, 0.56, 0.24)
const BAD := Color(0.91, 0.50, 0.44)
const GOOD := Color(0.50, 0.81, 0.54)

const CAMP_TYPES := ["Skating", "Shooting", "Skills", "Strength", "Defense", "Goaltending"]
const STAT_SHORT := {"speed": "SPD", "strength": "STR", "hand_eye": "HND", "creativity": "CRE", "awareness": "AWR", "compete": "CMP"}

var _db
var _pool: Array = []
var _nation := ""
var _nations: Array = []

var _nation_pick: OptionButton
var _human_check: CheckBox
var _summary: Label
var _tabs: TabContainer
var _ideal_box: VBoxContainer
var _calendar_box: VBoxContainer
var _invite_count: Label
var _invite_list: VBoxContainer
var _roster_team := "u18"
var _team_buttons: Dictionary = {}
var _plans_list: VBoxContainer
var _results_box: VBoxContainer
## Ideal whose details are open on the Ideal tab ("" = the current one).
var _ideal_focus := ""
var _planner := NationalProgram.new()
var _year := 2026
var _card: PlayerCardView


func _init() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = BG
	add_theme_stylebox_override("panel", style)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()


func open(country_database, player_pool: Array, nation: String = "", year: int = 2026) -> void:
	_db = country_database
	_year = year
	_pool = player_pool
	_nations = country_database.list_countries()
	_nation_pick.clear()
	for n in _nations:
		_nation_pick.add_item(String(n))
	var pick := nation
	if pick == "":
		for n in _nations:
			if bool(country_database.get_program(String(n)).get("human", false)):
				pick = String(n)
				break
	if pick == "" or not _nations.has(pick):
		pick = "Canada" if _nations.has("Canada") else String(_nations[0])
	_nation_pick.select(_nations.find(pick))
	_select_nation(pick)


# ======================================================================= layout

func _build() -> void:
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + String(side), 12)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)

	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", 10)
	top.add_theme_constant_override("v_separation", 6)
	root.add_child(top)
	top.add_child(_text("National Program", 24, INK))
	_nation_pick = OptionButton.new()
	_nation_pick.item_selected.connect(func(i: int) -> void: _select_nation(String(_nations[i])))
	top.add_child(_nation_pick)
	_human_check = CheckBox.new()
	_human_check.text = "I run this program"
	_human_check.toggled.connect(_on_human_toggled)
	top.add_child(_human_check)
	top.add_child(_button("Close", func() -> void: close_requested.emit()))

	_summary = _text("", 14, ACCENT)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_summary)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.tab_changed.connect(func(_t: int) -> void: _refresh())
	root.add_child(_tabs)

	_ideal_box = _scroll_page("Ideal")
	_calendar_box = _scroll_page("Camp Calendar")

	var invites := VBoxContainer.new()
	invites.name = "Rosters"
	var invite_bar := HFlowContainer.new()
	invite_bar.add_theme_constant_override("h_separation", 8)
	invite_bar.add_theme_constant_override("v_separation", 6)
	for team in ["u18", "u20"]:
		var tb := _button(String(NationalProgram.TEAMS[team]["label"]), _on_team_picked.bind(String(team)))
		tb.toggle_mode = true
		tb.custom_minimum_size = Vector2(110, 56)
		_team_buttons[team] = tb
		invite_bar.add_child(tb)
	invite_bar.add_child(_button("Fill empty spots", _on_auto_invites))
	_invite_count = _text("", 14, ACCENT)
	_invite_count.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	invites.add_child(invite_bar)
	invites.add_child(_invite_count)
	var invite_scroll := ScrollContainer.new()
	invite_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	invite_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	invite_scroll.scroll_deadzone = 12
	_invite_list = VBoxContainer.new()
	_invite_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	invite_scroll.add_child(_invite_list)
	invites.add_child(invite_scroll)
	_tabs.add_child(invites)


	_results_box = _scroll_page("Camp Results")

	# Player card overlay (opened from invite and plan rows).
	_card = PlayerCardView.new()
	_card.visible = false
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card.close_requested.connect(func() -> void: _card.visible = false)
	add_child(_card)


func _show_card(player) -> void:
	_card.show_player(player)
	_card.visible = true


func _scroll_page(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	_tabs.add_child(scroll)
	return box


# ======================================================================= data helpers

func _program() -> Dictionary:
	return _db.get_program(_nation)


func _country() -> Dictionary:
	return _db.get_country_ref(_nation)


func _is_human() -> bool:
	return bool(_program().get("human", false))


func _youth(max_age: int) -> Array:
	var out: Array = []
	for p in _pool:
		if p.sporting_nation() == _nation and int(p.age) <= max_age:
			out.append(p)
	out.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
	return out


func _select_nation(nation: String) -> void:
	_nation = nation
	var program := _program()
	if program.get("camp_plan", []).is_empty():
		program["camp_plan"] = _planner.ai_camp_plan(_country(), String(program.get("ideal", "Skating")))
	_human_check.set_pressed_no_signal(_is_human())
	_refresh()


func _on_human_toggled(on: bool) -> void:
	_program()["human"] = on
	_refresh()


func _update_summary() -> void:
	var program := _program()
	var country := _country()
	_summary.text = "Camp budget $%.2fM  ·  spent $%.2fM  ·  calendar costs $%.2fM  ·  coaching %d%%  ·  ideal: %s  ·  %s" % [
		NationalProgram.camp_budget(country), float(program.get("budget_spent", 0.0)), NationalProgram.planned_cost(program),
		int(round(NationalProgram.coaching(country) * 100.0)), String(program.get("ideal", "")),
		"you make the decisions" if _is_human() else "AI makes the decisions (tick the box to take over)"]


func _refresh() -> void:
	if _db == null or _nation == "":
		return
	_update_summary()
	match _tabs.current_tab:
		0:
			_render_ideals()
		1:
			_render_calendar()
		2:
			_render_invites()
		3:
			_render_history()
	# Drags anywhere reach the page's scroll area.
	NationView.touch_scroll(self)


# ======================================================================= ideal

func _choose_ideal(ideal: String) -> void:
	_program()["ideal"] = ideal
	_ideal_focus = ideal
	_refresh()


func _focus_ideal(ideal: String) -> void:
	_ideal_focus = ideal
	_refresh()


## Two columns of compact ideal cards; the one tapped shows its details below.
func _render_ideals() -> void:
	_clear(_ideal_box)
	var program := _program()
	var current := String(program.get("ideal", ""))
	var focus := _ideal_focus if _ideal_focus != "" and NationalProgram.IDEALS.has(_ideal_focus) else current
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_ideal_box.add_child(grid)
	for ideal in NationalProgram.IDEALS.keys():
		var def: Dictionary = NationalProgram.IDEALS[ideal]
		var selected := current == String(ideal)
		var b := Button.new()
		b.text = "%s\n%s" % [String(ideal), "Current ideal" if selected else "Camp: " + String(def["camp_type"])]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 96)
		b.add_theme_font_size_override("font_size", 20)
		var border := ACCENT if selected else (INK_DIM if String(ideal) == focus else LINE)
		b.add_theme_stylebox_override("normal", _style(PANEL, border, 3 if selected or String(ideal) == focus else 1))
		b.add_theme_stylebox_override("hover", _style(PANEL.lightened(0.05), border, 3 if selected or String(ideal) == focus else 1))
		b.add_theme_stylebox_override("pressed", _style(PANEL.lightened(0.1), border, 3))
		b.add_theme_color_override("font_color", ACCENT if selected else INK)
		b.pressed.connect(_focus_ideal.bind(String(ideal)))
		grid.add_child(b)
	# Details of the tapped one.
	if not NationalProgram.IDEALS.has(focus):
		return
	var def: Dictionary = NationalProgram.IDEALS[focus]
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(PANEL, ACCENT if focus == current else LINE, 2))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)
	col.add_child(_text(String(focus), 22, ACCENT if focus == current else INK))
	col.add_child(_text(String(def["desc"]), 15, INK, true))
	var stats: Array = []
	for st in (def["stats"] as Dictionary).keys():
		stats.append(String(STAT_SHORT.get(st, st)))
	col.add_child(_text("Grows: %s" % ", ".join(stats), 14, INK_DIM, true))
	col.add_child(_text("Badges: %s" % ", ".join(_badge_names(def["badges"])), 14, INK_DIM, true))
	col.add_child(_text("Camp type 10%% more effective: %s" % String(def["camp_type"]), 14, INK_DIM, true))
	col.add_child(_text("The ideal shapes new 15-year-olds and nudges every player 20 and under toward it.", 13, INK_DIM, true))
	if focus == current:
		col.add_child(_text("This is your current ideal.", 16, GOOD))
	else:
		var choose := _button("Make %s the ideal" % String(focus), _choose_ideal.bind(String(focus)))
		choose.custom_minimum_size = Vector2(0, 64)
		choose.add_theme_font_size_override("font_size", 20)
		choose.disabled = not _is_human()
		col.add_child(choose)
	_ideal_box.add_child(panel)


# ======================================================================= calendar

func _render_calendar() -> void:
	_clear(_calendar_box)
	var program := _program()
	var country := _country()
	var plan: Array = program.get("camp_plan", [])
	var budget := NationalProgram.camp_budget(country)
	_calendar_box.add_child(_text("Up to four junior camps a year, each for your U18 or U20 roster plus its redshirts (set them on the Rosters tab). They're held when you continue into their month. Towns run their own camps every month, and the seniors only meet the month before the Worlds or Olympics.", 14, INK_DIM, true))
	for month in NationalProgram.CAMP_MONTHS:
		var camp := _camp_for_month(plan, int(month))
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", _style(PANEL, ACCENT if not camp.is_empty() else LINE, 2 if not camp.is_empty() else 1))
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override("separation", 10)
		row.add_child(stack)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 12)
		stack.add_child(head)
		var month_label := _text(String(NationalProgram.MONTH_NAMES[int(month)]), 24, INK)
		month_label.custom_minimum_size = Vector2(150, 0)
		month_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(month_label)
		var type_pick := OptionButton.new()
		type_pick.add_item("No camp")
		for t in CAMP_TYPES:
			type_pick.add_item(String(t))
		type_pick.select(0 if camp.is_empty() else CAMP_TYPES.find(String(camp["type"])) + 1)
		type_pick.disabled = not _is_human()
		type_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		type_pick.custom_minimum_size = Vector2(0, 64)
		type_pick.add_theme_font_size_override("font_size", 20)
		type_pick.item_selected.connect(func(i: int) -> void: _set_camp_type(int(month), i))
		head.add_child(type_pick)
		if camp.is_empty():
			_calendar_box.add_child(row)
			continue
		var status := String(camp.get("status", "planned"))
		# Quality: - [30%] +
		var q := float(camp.get("quality", 0.5))
		var qrow := HBoxContainer.new()
		qrow.add_theme_constant_override("separation", 10)
		stack.add_child(qrow)
		var minus := _button("-", _step_quality.bind(camp, -0.05))
		var plus := _button("+", _step_quality.bind(camp, 0.05))
		for b in [minus, plus]:
			(b as Button).custom_minimum_size = Vector2(88, 72)
			(b as Button).add_theme_font_size_override("font_size", 30)
			(b as Button).disabled = not _is_human() or status != "planned"
		minus.disabled = minus.disabled or q <= 0.001
		plus.disabled = plus.disabled or q >= 0.999
		qrow.add_child(minus)
		var qbox := VBoxContainer.new()
		qbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qbox.alignment = BoxContainer.ALIGNMENT_CENTER
		var qnum := _text("%d%%" % int(round(q * 100.0)), 30, ACCENT)
		qnum.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		qbox.add_child(qnum)
		var qcap := _text("quality", 14, INK_DIM)
		qcap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		qbox.add_child(qcap)
		qrow.add_child(qbox)
		qrow.add_child(plus)
		var team_row := HBoxContainer.new()
		team_row.add_theme_constant_override("separation", 8)
		for team in ["u18", "u20"]:
			var tb := _button("%s roster + redshirts" % String(NationalProgram.TEAMS[team]["label"]), _set_camp_team.bind(camp, String(team)))
			tb.toggle_mode = true
			tb.set_pressed_no_signal(NationalProgram.team_of(camp) == String(team))
			tb.disabled = not _is_human() or status != "planned"
			tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tb.custom_minimum_size = Vector2(0, 60)
			team_row.add_child(tb)
		stack.add_child(team_row)
		var facts := HBoxContainer.new()
		facts.add_theme_constant_override("separation", 8)
		stack.add_child(facts)
		for fact in [["Cost", "$%.2fM" % NationalProgram.camp_cost(q)],
				["Players feel", "%d%%" % int(NationalProgram.effective_quality(q, country) * 100.0)],
				["Group", String(NationalProgram.TEAMS[NationalProgram.team_of(camp)]["label"])],
				["Status", status.capitalize()]]:
			var f := VBoxContainer.new()
			f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			f.add_theme_constant_override("separation", 0)
			f.add_child(_text(String(fact[0]), 13, INK_DIM))
			f.add_child(_text(String(fact[1]), 19, INK))
			facts.add_child(f)
		_calendar_box.add_child(row)
	var planned := NationalProgram.planned_cost(program)
	var total := _text("Calendar cost $%.2fM of $%.2fM budget%s" % [planned, budget, "  (over budget: later camps will run at lower quality)" if planned > budget + 0.001 else ""],
		16, BAD if planned > budget + 0.001 else GOOD, true)
	_calendar_box.add_child(total)


func _set_camp_team(camp: Dictionary, team: String) -> void:
	camp["team"] = team
	_refresh()


func _step_quality(camp: Dictionary, step: float) -> void:
	camp["quality"] = clampf(snappedf(float(camp.get("quality", 0.5)) + step, 0.05), 0.0, 1.0)
	_refresh()


func _camp_for_month(plan: Array, month: int) -> Dictionary:
	for camp in plan:
		if int(camp.get("month", 0)) == month:
			return camp
	return {}


func _set_camp_type(month: int, index: int) -> void:
	var program := _program()
	var plan: Array = program.get("camp_plan", [])
	var camp := _camp_for_month(plan, month)
	if index == 0:
		if not camp.is_empty():
			plan.erase(camp)
	elif camp.is_empty():
		plan.append({"month": month, "type": String(CAMP_TYPES[index - 1]), "quality": 0.5, "invites": [], "status": "planned",
			"team": String(NationalProgram.CAMP_TEAM_BY_MONTH.get(month, "u18"))})
	else:
		camp["type"] = String(CAMP_TYPES[index - 1])
		camp["invites"] = []
	program["camp_plan"] = plan
	_refresh()


# ======================================================================= invites

func _planned_camps() -> Array:
	var out: Array = []
	for camp in _program().get("camp_plan", []):
		if String(camp.get("status", "planned")) == "planned":
			out.append(camp)
	out.sort_custom(func(a, b) -> bool: return _month_order(int(a["month"])) < _month_order(int(b["month"])))
	return out


## Program year runs June to May.
func _month_order(month: int) -> int:
	return (month - NationalProgram.PROGRAM_YEAR_MONTH + 12) % 12


func _on_team_picked(team: String) -> void:
	_roster_team = team
	_render_invites()


## The junior rosters camps invite: 25 on the roster, 50 redshirts, everyone else below.
func _render_invites() -> void:
	_clear(_invite_list)
	for team in _team_buttons.keys():
		(_team_buttons[team] as Button).set_pressed_no_signal(String(team) == _roster_team)
	var program := _program()
	var team := _roster_team
	var max_age := int(NationalProgram.TEAMS[team]["max_age"])
	var youth := _youth(max_age)
	_planner.refresh_rosters(program, _youth(NationalProgram.YOUTH_PLAN_MAX_AGE), _nation)
	var roster: Array = NationalProgram.roster_ids(program, team)
	var reds: Array = NationalProgram.redshirt_ids(program, team)
	_invite_count.text = "%s roster %d / %d   ·   redshirts %d / %d. Camps for this group invite all of them. Tap a player's button to move him: on the roster, a redshirt, or out." % [
		String(NationalProgram.TEAMS[team]["label"]), roster.size(), NationalProgram.ROSTER_SIZE, reds.size(),
		NationalProgram.ROSTER_SIZE * NationalProgram.REDSHIRT_FACTOR]
	var by_id := {}
	for p in youth:
		by_id[int(p.id)] = p
	var sections := [["Roster", roster, "Roster", true], ["Redshirts", reds, "Redshirt", true]]
	var others: Array = []
	for p in youth:
		if not roster.has(int(p.id)) and not reds.has(int(p.id)):
			others.append(int(p.id))
	sections.append(["Not invited", others, "Add", false])
	for sec in sections:
		var ids: Array = sec[1]
		_invite_list.add_child(_text("%s (%d)" % [String(sec[0]), ids.size()], 18, ACCENT))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		_invite_list.add_child(grid)
		var shown := 0
		for pid in ids:
			var p = by_id.get(int(pid))
			if p == null:
				continue
			shown += 1
			if shown > 80:
				break
			var mini_card := PlayerMiniCard.new()
			mini_card.setup(p, String(sec[2]), bool(sec[3]), _is_human())
			mini_card.card_requested.connect(_show_card)
			mini_card.toggled.connect(_on_roster_toggled.bind(String(sec[0])))
			grid.add_child(mini_card)


## Roster off -> redshirt (or out if full); redshirt off -> out; add -> roster (or redshirt).
func _on_roster_toggled(p, on: bool, section: String) -> void:
	var program := _program()
	var pid := int(p.id)
	var spot := "out"
	match section:
		"Roster":
			spot = "redshirt"
		"Redshirts":
			spot = "out"
		_:
			spot = "roster"
	var why := NationalProgram.set_roster_spot(program, _roster_team, pid, spot)
	if why != "" and spot == "redshirt":
		why = NationalProgram.set_roster_spot(program, _roster_team, pid, "out")
	elif why != "" and spot == "roster":
		why = NationalProgram.set_roster_spot(program, _roster_team, pid, "redshirt")
	_render_invites()
	if why != "":
		_invite_count.text = why


func _on_auto_invites() -> void:
	if not _is_human():
		return
	var program := _program()
	program["benched"] = []
	_planner.refresh_rosters(program, _youth(NationalProgram.YOUTH_PLAN_MAX_AGE), _nation)
	_render_invites()


# ======================================================================= development plans

func _render_plans() -> void:
	_clear(_plans_list)
	var youth := _youth(NationalProgram.YOUTH_PLAN_MAX_AGE)
	if youth.is_empty():
		_plans_list.add_child(_text("No players 20 or under.", 15, INK_DIM))
		return
	var shown := 0
	for p in youth:
		if shown >= 250:
			_plans_list.add_child(_text("... and %d more" % (youth.size() - shown), 13, INK_DIM))
			break
		shown += 1
		var block := VBoxContainer.new()
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var label := _text("%s  (%s, %d)  ·  %d" % [p.get_full_name(), String(p.position), int(p.age), int(round(float(p.current_ability)))], 14, INK)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.clip_text = true
		row.add_child(label)
		var pick := OptionButton.new()
		pick.add_item("No plan")
		var keys: Array = NationalProgram.IDEALS.keys()
		for k in keys:
			pick.add_item(String(k))
		pick.select(keys.find(String(p.dev_focus)) + 1)
		pick.disabled = not _is_human()
		var player = p
		pick.item_selected.connect(func(i: int) -> void: player.dev_focus = "" if i == 0 else String(keys[i - 1]))
		row.add_child(pick)
		row.add_child(_button("Card", _show_card.bind(p)))
		block.add_child(row)
		block.add_child(_text(_detail_line(p), 13, INK_DIM, true))
		_plans_list.add_child(block)


func _on_auto_plans() -> void:
	if not _is_human():
		return
	_planner.assign_ai_development_plans(_program(), _youth(NationalProgram.YOUTH_PLAN_MAX_AGE))
	_render_plans()


# ======================================================================= history

## Each camp held: which camp it was, then the players who earned a badge there.
func _render_history() -> void:
	_clear(_results_box)
	var history: Array = _program().get("history", [])
	if history.is_empty():
		_results_box.add_child(_text("No camps yet. They're held when you continue into their month (see the Camp Calendar).", 16, INK_DIM, true))
		return
	var by_id := {}
	for p in _pool:
		by_id[int(p.id)] = p
	for i in range(history.size() - 1, -1, -1):
		var h: Dictionary = history[i]
		var latest := i == history.size() - 1
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", _style(PANEL, ACCENT if latest else LINE, 2 if latest else 1))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		panel.add_child(col)
		col.add_child(_text("%s %d  ·  %s %s camp" % [String(NationalProgram.MONTH_NAMES[int(h.get("month", 1))]), int(h.get("year", 0)),
			String(h.get("team", "U18")), String(h.get("type", ""))], 22 if latest else 19, ACCENT if latest else INK))
		col.add_child(_text("%d%% quality  ·  %d players  ·  average %+.2f ability%s" % [int(float(h.get("quality", 0.0)) * 100.0),
			int(h.get("players", 0)), float(h.get("avg_gain", 0.0)), "  ·  invites auto-filled" if bool(h.get("auto_invites", false)) else ""], 14, INK_DIM, true))
		var earners: Array = h.get("earners", [])
		if earners.is_empty() and int(h.get("badges", 0)) > 0:
			col.add_child(_text("%d badges were earned (names are kept for camps held from now on)." % int(h.get("badges", 0)), 15, INK_DIM, true))
		elif earners.is_empty():
			col.add_child(_text("No one earned a badge.", 16, INK_DIM))
		else:
			col.add_child(_text("Badges earned", 15, GOOD))
			for e in earners:
				col.add_child(_earner_row(e, by_id.get(int(e.get("pid", -1)))))
		_results_box.add_child(panel)


func _earner_row(e: Dictionary, p) -> Control:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 80)
	b.add_theme_stylebox_override("normal", _style(BG, LINE, 1))
	b.add_theme_stylebox_override("hover", _style(BG.lightened(0.05), ACCENT, 1))
	b.add_theme_stylebox_override("pressed", _style(BG.lightened(0.1), ACCENT, 1))
	if p != null:
		b.pressed.connect(_show_card.bind(p))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 8
	row.offset_right = -8
	row.add_theme_constant_override("separation", 10)
	b.add_child(row)
	if p != null:
		var portrait := TextureRect.new()
		portrait.texture = p.get_portrait()
		portrait.custom_minimum_size = Vector2(56, 70)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(portrait)
	var text := VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	var who := String(e.get("name", ""))
	if p != null:
		who += "  ·  %s, %d" % [String(p.position), int(p.age)]
	var n := _text(who, 17, INK)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_child(n)
	var badges := _text(", ".join(PackedStringArray(e.get("badges", []))), 15, ACCENT, true)
	badges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_child(badges)
	return b


# ======================================================================= widgets

## Second line under a player: his stats, badges (shorthand) and plan.
func _detail_line(p) -> String:
	var stats: Array = []
	for key in ["speed", "strength", "hand_eye", "creativity", "awareness", "compete"]:
		stats.append("%s %d" % [String(STAT_SHORT[key]), int(round(p.get_attribute(key)))])
	var codes := BadgeLibrary.shorthand(p)
	var focus := String(p.dev_focus)
	return "%s  ·  %s%s" % ["  ".join(stats), codes if codes != "" else "no badges", "  ·  plan: " + focus if focus != "" else ""]


func _player_line(p) -> String:
	var stats: Array = []
	for key in ["speed", "strength", "hand_eye", "creativity", "awareness", "compete"]:
		stats.append("%s %d" % [String(STAT_SHORT[key]), int(round(p.get_attribute(key)))])
	var focus := String(p.dev_focus)
	return "%s  (%s, %d)  ·  ability %d  ·  %s%s" % [p.get_full_name(), String(p.position), int(p.age), int(round(float(p.current_ability))),
		"  ".join(stats), "  ·  plan: " + focus if focus != "" else ""]


func _badge_names(ids: Array) -> Array:
	var out: Array = []
	for id in ids:
		out.append(String(id).replace("_", " ").capitalize())
	return out


func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _text(text: String, font_size: int, color: Color, wrap: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", maxi(18, font_size + 4))
	label.add_theme_color_override("font_color", color)
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	return button


func _style(fill: Color, border: Color, width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(8)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	return box
