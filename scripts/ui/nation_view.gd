class_name NationView
extends VBoxContainer
## The Nation tab, organised like Cookie Clicker:
##   summary  - hockey level (progress to the next), registered players, the fund
##   effects  - a tray of pixel buff tiles (sign-up boosts, ice shortage, climate,
##              culture, junior league, newgens, fees) and milestone badges; tap for details
##   chart    - registered kids per year
##   building - what's under construction
##   store    - one row per facility/program: owned / cap, price, +1 / +10 / Max
## Emits buy_requested(building, count); the home screen buys, saves and calls refresh().

signal buy_requested(building: String, count: int)
## A team moved home (or got its first one), or a league was founded: save.
signal changed
## Watch a league game of this month: LeagueSystem fixture index in the league's season.
signal watch_requested(league_id: String, index: int)
## Open a player's card (record book names).
signal player_requested(pid: int)

const CARD := Color(0.095, 0.13, 0.17)
const LINE := Color(0.22, 0.29, 0.33)
const INK := Color(0.94, 0.95, 0.91)
const INK_DIM := Color(0.66, 0.71, 0.72)
const ACCENT := Color(0.88, 0.58, 0.25)
const GOOD := Color(0.52, 0.82, 0.56)
const BAD := Color(0.92, 0.52, 0.46)
const GOLD := Color(0.94, 0.78, 0.38)
const ICE := Color(0.62, 0.83, 0.94)

var _state: Dictionary = {}
var _nation := ""
var _interest := 0.05
var _detail: Label
var _venues: Dictionary = {}
var _league_name: Callable
var _page := "overview"   # overview / league:<id> / city:<name>
var _moving := ""          # team key whose move options are open
## Leagues: {options: Callable(kind), found: Callable(kind, count, structure) -> String,
##  expand: Callable(id) -> bool, info: Callable(id) -> Dictionary, data: Callable() -> Dictionary}
var _api: Dictionary = {}
var _found_count := 8
var _tab := "build"        # overview tab: build / towns / leagues / legends
var _towns_all := false
var _alumni_cache: Dictionary = {}
var _trail: Array = []     # pages to go back to
var _found_structure := "promrel"


func setup(state: Dictionary, nation: String, interest: float, venues: Dictionary = {}, league_name: Callable = Callable(), api: Dictionary = {}) -> void:
	_api = api
	_state = state
	_nation = nation
	_interest = interest
	_venues = venues
	_league_name = league_name
	add_theme_constant_override("separation", 12)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_render()


## Called by the home screen after a purchase.
func refresh(interest: float = -1.0) -> void:
	if interest >= 0.0:
		_interest = interest
	_render()


func _render() -> void:
	_build()
	touch_scroll(self)


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if _state.is_empty():
		add_child(_label("No hockey data for %s yet." % _nation, 16, INK_DIM, true))
		return
	if _page.begins_with("league:"):
		_render_league(_page.substr(7))
		return
	if _page.begins_with("city:"):
		_render_city(_page.substr(5))
		return
	if _page.begins_with("found:"):
		_render_found(_page.substr(6))
		return
	if _page.begins_with("records:"):
		_render_records(_page.substr(8))
		return
	if _page.begins_with("season:"):
		_render_archived_season(_page.substr(7).get_slice("#", 0), int(_page.get_slice("#", 1)))
		return
	if _page.begins_with("team:"):
		_render_team(_page.substr(5))
		return
	if _page.begins_with("town:"):
		_render_town(_page.substr(5))
		return
	for key in _venues.get("pending", []):
		add_child(_home_card(String(key)))
	if not _api.is_empty():
		add_child(_tabs())
	if _tab == "towns":
		add_child(_towns_card())
		return
	if _tab == "legends":
		_render_legends()
		return
	if _tab == "leagues" and not _api.is_empty():
		add_child(_leagues_card())
		add_child(_found_card())
		add_child(_cups_card())
		return
	add_child(_summary_card())
	add_child(_effects_card())
	add_child(_chart_card())
	if not (_state.get("projects", []) as Array).is_empty():
		add_child(_projects_card())
	add_child(_store_card())
	if not _venues.is_empty():
		add_child(_rinks_card())


func _tabs() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	for entry in [["build", "Build"], ["towns", "Towns"], ["leagues", "Leagues"], ["legends", "Legends"]]:
		var b := _button(String(entry[1]), _on_tab.bind(String(entry[0])), _tab == String(entry[0]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 60)
		row.add_child(b)
	return row


func _on_tab(tab: String) -> void:
	_tab = tab
	_render()


# ======================================================================= cards

func _summary_card() -> Control:
	var box := _card("Hockey at home")
	var level := NationInfrastructure.level_index(_state)
	var levels: Array = NationInfrastructure.LEVELS
	box.add_child(_label(String(levels[level]["name"]).to_upper(), 24, GOLD))
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 24)
	bar.max_value = 1.0
	bar.step = 0.001
	bar.value = NationInfrastructure.level_progress(_state)
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", _style(Color(0.05, 0.07, 0.10), LINE, 1, 0, 0))
	bar.add_theme_stylebox_override("fill", _style(GOOD, GOOD.lightened(0.2), 1, 0, 0))
	box.add_child(bar)
	var per_k := NationInfrastructure.per_thousand(_state)
	if level < levels.size() - 1:
		box.add_child(_label("%.2f kids per 1,000 people. %s at %.1f." % [per_k, String(levels[level + 1]["name"]),
			float(levels[level + 1]["per_k"])], 14, INK_DIM, true))
	box.add_child(_label("%s kids   ·   %s adults   ·   ice for %s" % [_n(int(_state.get("youth", 0))),
		_n(int(_state.get("adults", 0))), _n(NationInfrastructure.ice_capacity(_state))], 17, INK, true))
	box.add_child(_label("Fund $%.2fM   ·   upkeep $%.2fM a year" % [float(_state.get("fund", 0.0)), NationInfrastructure.upkeep(_state)], 17, ACCENT, true))
	return box.get_parent().get_parent()


func _effects_card() -> Control:
	var box := _card("Effects")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	for b in NationInfrastructure.buffs(_state, _interest):
		grid.add_child(_chip(String(b["id"]), String(b["name"]), String(b["value"]), GOOD if bool(b["good"]) else BAD,
			"%s: %s" % [String(b["name"]), String(b["detail"])]))
	var done: Array = _state.get("milestones", [])
	box.add_child(_label("MILESTONES  %d of %d" % [done.size(), NationInfrastructure.MILESTONES.size()], 14, ACCENT))
	var medals := GridContainer.new()
	medals.columns = 2
	medals.add_theme_constant_override("h_separation", 8)
	medals.add_theme_constant_override("v_separation", 8)
	box.add_child(medals)
	for m in NationInfrastructure.MILESTONES:
		var got := done.has(String(m["id"]))
		var grant := "+%d%% budget" % int(round(float(m["grant"]) * 100.0))
		var text := "%s: %s.%s" % [String(m["name"]), String(m["text"]),
			"  Reached." if got else "  Reward: a grant of %d%% of a year's budget." % int(round(float(m["grant"]) * 100.0))]
		medals.add_child(_chip("medal" if got else "medal_locked", String(m["name"]), "Reached" if got else grant,
			GOLD if got else INK_DIM, text))
	_detail = _label("", 15, INK, true)
	_detail.visible = false
	box.add_child(_detail)
	return box.get_parent().get_parent()


func _chart_card() -> Control:
	var box := _card("Registered kids by year")
	var chart := GrowthChart.new()
	var values: Array = []
	for h in _state.get("history", []):
		values.append(float(h.get("youth", 0)))
	values.append(float(_state.get("youth", 0)))
	chart.values = values
	if not (_state.get("history", []) as Array).is_empty():
		chart.first_year = int(_state["history"][0].get("year", 0))
	box.add_child(chart)
	return box.get_parent().get_parent()


func _projects_card() -> Control:
	var box := _card("Under construction")
	for p in _state["projects"]:
		var def: Dictionary = NationInfrastructure.BUILDINGS[String(p["building"])]
		var months := int(p["months_left"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var icon := PixelIcon.new()
		icon.id = String(p["building"])
		icon.custom_minimum_size = Vector2(48, 48)
		row.add_child(icon)
		var l := _label("%d x %s, %d month%s left" % [int(p["count"]), String(def["name"]).to_lower(), months,
			"" if months == 1 else "s"], 16, INK, true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		box.add_child(row)
	return box.get_parent().get_parent()


func _store_card() -> Control:
	var box := _card("Build")
	for b in NationInfrastructure.BUILD_ORDER:
		box.add_child(_store_row(String(b)))
	return box.get_parent().get_parent()


func _store_row(b: String) -> Control:
	var def: Dictionary = NationInfrastructure.BUILDINGS[b]
	var lock := NationInfrastructure.lock_reason(_state, b)
	var owned := NationInfrastructure.count(_state, b)
	var cap := NationInfrastructure.cap(_state, b)
	var queued := NationInfrastructure.queued(_state, b)
	var room := NationInfrastructure.room(_state, b)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(Color(0.07, 0.10, 0.14), LINE, 1, 8, 8))
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	panel.add_child(outer)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	outer.add_child(top)
	var icon := PixelIcon.new()
	icon.id = b
	icon.dim = lock != ""
	icon.custom_minimum_size = Vector2(72, 72)
	top.add_child(icon)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 2)
	top.add_child(text)
	text.add_child(_label(String(def["name"]), 18, INK if lock == "" else INK_DIM))
	var owned_text := "%s / %s" % [_n(owned), _n(cap)]
	if queued > 0:
		owned_text += "   (+%s building)" % _n(queued)
	text.add_child(_label(owned_text, 16, GOLD if lock == "" else INK_DIM))
	text.add_child(_label(lock if lock != "" else String(def["blurb"]), 13, BAD if lock != "" else INK_DIM, true))

	if lock == "":
		var buttons := HBoxContainer.new()
		buttons.add_theme_constant_override("separation", 6)
		outer.add_child(buttons)
		var fund := float(_state.get("fund", 0.0))
		var max_n := NationInfrastructure.max_affordable(_state, b)
		for n in [1, 10, -1]:
			var amount: int = max_n if int(n) == -1 else mini(int(n), room)
			var price := NationInfrastructure.batch_price(_state, b, maxi(1, amount))
			var label := ""
			if int(n) == -1:
				label = "Max %s\n$%s" % [_n(max_n), _money(price if max_n > 0 else 0.0)]
			else:
				label = "+%d\n$%s" % [int(n), _money(price)]
			var btn := _button(label, _on_buy.bind(b, amount), int(n) == 1)
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.custom_minimum_size = Vector2(0, 74)
			btn.disabled = amount <= 0 or price > fund + 0.00001 or (int(n) > 1 and amount < int(n))
			buttons.add_child(btn)
		var months := int(def["months"])
		outer.add_child(_label("%d month%s to build   ·   room for %s more" % [months, "" if months == 1 else "s", _n(room)], 13, INK_DIM))
	return panel


func _on_buy(b: String, amount: int) -> void:
	if amount > 0:
		buy_requested.emit(b, amount)


func _on_tile(text: String) -> void:
	if _detail != null:
		_detail.visible = true
		_detail.text = text


# ======================================================================= rinks and teams

## C: every kind of rink, with the junior and pro teams it hosts and the pro slots still free.
func _rinks_card() -> Control:
	var box := _card("Rinks & teams")
	box.add_child(_label("Every rink can host one team of each level.", 14, INK_DIM, true))
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 6)
	for entry in [["Y", "Youth"], ["J", "Junior"], ["S", "Senior"], ["P", "Pro"]]:
		legend.add_child(_badge(String(entry[0]), true))
		legend.add_child(_label(String(entry[1]), 13, INK_DIM))
	box.add_child(legend)
	box.add_child(_label("Youth teams (minor hockey): %s   ·   senior teams (beer leagues): %s" % [
		_n(NationInfrastructure.count(_state, "youth_program")), _n(NationInfrastructure.count(_state, "beer_league"))], 14, INK, true))
	var hosted := VenueRegistry.hosted_by_tier(_venues, _nation)
	for tier in VenueRegistry.TIERS:
		var owned := NationInfrastructure.count(_state, String(tier))
		if owned == 0:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var icon := PixelIcon.new()
		icon.id = String(tier)
		icon.custom_minimum_size = Vector2(56, 56)
		row.add_child(icon)
		var text := VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		text.add_child(_label("%s  %s" % [String(VenueRegistry.TIER_NAMES[tier]), _n(owned)], 16, INK))
		var counts := HBoxContainer.new()
		counts.add_theme_constant_override("separation", 4)
		var h: Dictionary = hosted[tier]
		for entry in [["J", int(h["junior"])], ["P", int(h["pro"])]]:
			counts.add_child(_badge(String(entry[0]), int(entry[1]) > 0))
			counts.add_child(_label(_n(int(entry[1])), 14, INK))
		counts.add_child(_label("   free pro slots %s" % _n(maxi(0, owned - int(h["pro"]))), 13, INK_DIM))
		text.add_child(counts)
		box.add_child(row)
	return box.get_parent().get_parent()


## Every league with one of this nation's teams; tap for its page.
func _leagues_card() -> Control:
	var box := _card("Leagues")
	var by_league := {}
	for t in VenueRegistry.teams_in(_venues, _nation):
		var id := String(t["league_id"])
		if id.ends_with("_national_junior"):
			continue
		by_league[id] = int(by_league.get(id, 0)) + 1
	var spare := LeagueSystem.spare_junior_teams(_venues, _nation).size()
	if by_league.is_empty():
		box.add_child(_label("No junior or pro teams play here yet. Found a league below.", 15, INK_DIM, true))
	var ids: Array = by_league.keys()
	ids.sort_custom(func(a, b) -> bool: return int(_info(String(a)).get("seeding_rank", 99)) < int(_info(String(b)).get("seeding_rank", 99)))
	for id in ids:
		var b := _button("%s\n%s" % [_league(String(id)), _league_status(String(id), int(by_league[id]))],
			_go.bind("league:" + String(id)), false)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 16)
		b.custom_minimum_size = Vector2(0, 76)
		box.add_child(b)
	if spare > 0:
		box.add_child(_label("%d junior team%s from the store not in a league yet (they still develop players)." % [spare,
			"" if spare == 1 else "s"], 14, INK_DIM, true))
	return box.get_parent().get_parent()


## "8 teams here · 2nd after 14 games" / "Season starts in October".
func _league_status(id: String, ours: int) -> String:
	var s := _season(id)
	var text := "%d team%s here" % [ours, "" if ours == 1 else "s"]
	if s.is_empty():
		return text + " · season starts in October"
	var order := LeagueSystem.standings_order(s)
	var best := -1
	for i in range(order.size()):
		if String(LeagueSystem.team(_venues, String(order[i])).get("nation", "")) == _nation:
			best = i
			break
	if String(s["phase"]) == "done":
		return text + " · champions: %s" % VenueRegistry.team_name(_venues, String(s["champion"]))
	var gp := 0
	if best >= 0:
		gp = int(s["standings"][order[best]]["gp"])
	if gp == 0:
		return text + " · season under way"
	return text + " · best: %s of %d" % [_ordinal(best + 1), order.size()]


## A: a league page: table, this month's games, playoffs, champions, then our teams and rinks.
func _render_league(league_id: String) -> void:
	add_child(_back_button())
	var info := _info(league_id)
	var made := not _founded(league_id).is_empty()
	var head := _card(_league(league_id))
	add_child(head.get_parent().get_parent())
	var bits: Array = []
	if made:
		var l := _founded(league_id)
		bits.append("Founded %d" % int(l["founded_year"]))
		bits.append("Pro/rel tier %d" % int(l["tier"]) if String(l["structure"]) == "promrel" else ("Closed league" if String(l["league_type"]) == "pro" else "Junior league"))
		if String(l["scope"]) == "regional":
			bits.append(", ".join(PackedStringArray(l["countries"])))
	else:
		bits.append("Junior league" if String(info.get("league_type", "pro")) == "junior" else "Pro league")
	var s := _season(league_id)
	if s.is_empty():
		bits.append("Season starts in October")
	elif String(s["phase"]) == "regular":
		bits.append("Season %d-%02d · round %d of %d" % [int(s["year"]), (int(s["year"]) + 1) % 100, int(s["round"]), int(s["rounds_total"])])
	else:
		bits.append("Season %d-%02d finished" % [int(s["year"]), (int(s["year"]) + 1) % 100])
	head.add_child(_label(" · ".join(PackedStringArray(bits)), 15, INK_DIM, true))
	if made and String(_founded(league_id)["league_type"]) == "pro" and (_founded(league_id)["countries"] as Array).has(_nation):
		var opt: Dictionary = _api["options"].call("pro")
		var b := _button("Add an expansion team (%.2f)" % LeagueSystem.EXPANSION_COST, _on_expand.bind(league_id), false)
		var room := VenueRegistry.nation_room(_venues, _state, _nation, "pro", int(_founded(league_id)["tier"]) == 1)
		b.disabled = float(opt.get("fund", 0.0)) < LeagueSystem.EXPANSION_COST or LeagueSystem.free_rinks(_venues, _state, _nation, "pro") < 1 or room < 1
		b.custom_minimum_size = Vector2(0, 56)
		head.add_child(b)
		if room < 1:
			head.add_child(_label("Every city already has as many teams of this level as it can hold (one per town, plus one per 1.5 million people for top-tier teams, per 300,000 below).", 13, INK_DIM, true))
	var book_button := _button("Record book", _go.bind("records:" + league_id), false)
	book_button.custom_minimum_size = Vector2(0, 56)
	head.add_child(book_button)
	if not s.is_empty():
		add_child(_standings_card(league_id, s))
		var leaders: Control = _leaders_card(league_id)
		if leaders != null:
			add_child(leaders)
		var games := _fixtures_card(league_id, s)
		if games != null:
			add_child(games)
		if not (s["playoffs"] as Array).is_empty():
			add_child(_playoffs_card(s))
	var past: Array = _data().get("history", {}).get(league_id, [])
	if not past.is_empty():
		var hist := _card("Champions")
		for i in range(past.size() - 1, maxi(-1, past.size() - 6), -1):
			var h: Dictionary = past[i]
			hist.add_child(_label("%d  %s  (beat %s)" % [int(h["year"]), String(h["champion"]), String(h["runner_up"])], 15, GOLD if i == past.size() - 1 else INK, true))
		add_child(hist.get_parent().get_parent())
	var box := _card("Our teams & rinks")
	add_child(box.get_parent().get_parent())
	var teams: Array = []
	for t in VenueRegistry.teams_in(_venues, _nation):
		if String(t["league_id"]) == league_id:
			teams.append(t)
	teams.sort_custom(func(a, b) -> bool:
		var sa := int(VenueRegistry.venue_of(_venues, String(a["key"])).get("seats", 0))
		var sb := int(VenueRegistry.venue_of(_venues, String(b["key"])).get("seats", 0))
		return sa > sb)
	for t in teams:
		box.add_child(_team_row(t))


func _standings_card(league_id: String, s: Dictionary) -> Control:
	var box := _card("Standings")
	var order := LeagueSystem.standings_order(s)
	var l := _founded(league_id)
	var swap := 0
	if not l.is_empty() and String(l["structure"]) == "promrel":
		swap = 2 if order.size() >= 10 else 1
	var has_below := false
	var has_above := false
	if swap > 0:
		for other in _data().get("founded", {}).values():
			if String(other["pyramid"]) == String(l["pyramid"]):
				has_below = has_below or int(other["tier"]) == int(l["tier"]) + 1
				has_above = has_above or int(other["tier"]) == int(l["tier"]) - 1
	box.add_child(_table_row(["", "Team", "GP", "W-L-OT", "PTS"], INK_DIM, false))
	for i in range(order.size()):
		var key := String(order[i])
		var row: Dictionary = s["standings"][key]
		var ours := String(LeagueSystem.team(_venues, key).get("nation", "")) == _nation
		var color := GOLD if ours else INK
		if has_above and i < swap:
			color = GOOD
		elif has_below and i >= order.size() - swap:
			color = BAD
		box.add_child(_table_row([str(i + 1), VenueRegistry.team_name(_venues, key), str(int(row["gp"])),
			"%d-%d-%d" % [int(row["w"]), int(row["l"]), int(row["otl"])], str(int(row["pts"]))], color, ours, "team:" + key))
	var notes: Array = []
	if has_above:
		notes.append("green: promotion")
	if has_below:
		notes.append("red: relegation")
	var playoff := 8 if order.size() >= 10 else (4 if order.size() >= 5 else 2)
	notes.append("top %d make the playoffs" % playoff)
	var note := ", ".join(PackedStringArray(notes))
	box.add_child(_label(note.substr(0, 1).to_upper() + note.substr(1) + ".", 13, INK_DIM, true))
	return box.get_parent().get_parent()


func _table_row(cells: Array, color: Color, bold: bool, link: String = "", widths: Array = [34, 0, 44, 96, 48]) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for i in range(cells.size()):
		if int(widths[i]) == 0 and link != "":
			row.add_child(_link(String(cells[i]), _go.bind(link), color, 15 if not bold else 16))
			continue
		var l := _label(String(cells[i]), 15 if not bold else 16, color)
		if int(widths[i]) == 0:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.clip_text = true
		else:
			l.custom_minimum_size = Vector2(int(widths[i]), 0)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if i > 1 else HORIZONTAL_ALIGNMENT_LEFT
		row.add_child(l)
	return row


## This month's games (watch the ones with our teams) and last month's results.
func _fixtures_card(league_id: String, s: Dictionary) -> Control:
	var fixtures: Array = s.get("fixtures", [])
	var results: Array = s.get("results", [])
	if fixtures.is_empty() and results.is_empty():
		return null
	var box := _card("This month" if not fixtures.is_empty() else "Last month")
	var list: Array = fixtures if not fixtures.is_empty() else results
	var ours: Array = []
	var others := 0
	for i in range(list.size()):
		var f: Dictionary = list[i]
		if _ours(String(f["h"])) or _ours(String(f["a"])):
			ours.append(i)
		else:
			others += 1
	var shown := 0
	for i in ours:
		if shown >= 14:
			break
		shown += 1
		var f: Dictionary = list[int(i)]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var text := "R%d  %s – %s" % [int(f["round"]), VenueRegistry.team_name(_venues, String(f["h"])), VenueRegistry.team_name(_venues, String(f["a"]))]
		if bool(f["played"]):
			text += "   %d-%d%s" % [int(f["hs"]), int(f["as"]), " OT" if bool(f["ot"]) else ""]
		var l := _label(text, 15, INK if not bool(f["played"]) else INK_DIM, true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		if not bool(f["played"]) and list == fixtures:
			var b := _button("Watch", _on_watch.bind(league_id, int(i)), true)
			b.custom_minimum_size = Vector2(110, 52)
			row.add_child(b)
		box.add_child(row)
	if ours.size() > shown:
		box.add_child(_label("%d more of our games." % (ours.size() - shown), 14, INK_DIM))
	if others > 0:
		box.add_child(_label("%d other games are simmed when the month is played." % others if list == fixtures else "%d other games." % others, 14, INK_DIM, true))
	if list == fixtures:
		box.add_child(_label("Unwatched games are simmed when you continue.", 13, INK_DIM, true))
	return box.get_parent().get_parent()


func _playoffs_card(s: Dictionary) -> Control:
	var box := _card("Playoffs")
	var names := ["Final", "Semifinals", "Quarterfinals", "Round of 16"]
	var rounds: Array = s["playoffs"]
	for r in range(rounds.size()):
		var left := rounds.size() - 1 - r
		box.add_child(_label(String(names[mini(left, names.size() - 1)]), 15, ACCENT))
		for series in rounds[r]:
			var winner_hi := String(series["winner"]) == String(series["hi"])
			box.add_child(_label("%s beat %s %d-%d" % [VenueRegistry.team_name(_venues, String(series["winner"])),
				VenueRegistry.team_name(_venues, String(series["loser"])),
				int(series["hw"]) if winner_hi else int(series["lw"]), int(series["lw"]) if winner_hi else int(series["hw"])], 15, INK, true))
	if String(s["champion"]) != "":
		box.add_child(_label("Champions: %s" % VenueRegistry.team_name(_venues, String(s["champion"])), 17, GOLD, true))
	return box.get_parent().get_parent()


## The Champions Cup of this nation's part of the world.
func _cups_card() -> Control:
	var group := String(LeagueSystem.CUP_GROUP.get(LeagueSystem.region_of(_nation), ""))
	var cup: Dictionary = _data().get("cups", {}).get(group, {})
	var past: Array = _data().get("cup_history", {}).get(group, [])
	var box := _card("%s Champions Cup" % group)
	if cup.is_empty():
		box.add_child(_label("Each May, the champions of the region's pro leagues meet in a knockout cup. It starts once the region has 4 or more teams to send.", 15, INK_DIM, true))
		return box.get_parent().get_parent()
	box.add_child(_label("%d winners: %s (%s)" % [int(cup["year"]), VenueRegistry.team_name(_venues, String(cup["champion"])),
		String(cup["from"].get(String(cup["champion"]), ""))], 16, GOLD, true))
	for stage in cup["rounds"]:
		for g in stage:
			if _ours(String(g["h"])) or _ours(String(g["a"])):
				box.add_child(_label("%s %d-%d%s %s" % [VenueRegistry.team_name(_venues, String(g["h"])), int(g["hs"]), int(g["as"]),
					" OT" if bool(g["ot"]) else "", VenueRegistry.team_name(_venues, String(g["a"]))], 15, INK, true))
	if past.size() > 1:
		var lines: Array = []
		for i in range(past.size() - 2, maxi(-1, past.size() - 5), -1):
			lines.append("%d %s" % [int(past[i]["year"]), String(past[i]["champion"])])
		box.add_child(_label("Before: " + ", ".join(PackedStringArray(lines)), 14, INK_DIM, true))
	return box.get_parent().get_parent()


# ======================================================================= history

## This season's top scorers.
func _leaders_card(league_id: String) -> Control:
	var rows: Array = _api["leaders"].call(league_id) if _api.has("leaders") else []
	if rows.is_empty():
		return null
	var box := _card("Scoring leaders")
	box.add_child(_table_row(["", "Player", "GP", "G-A", "P"], INK_DIM, false, "", [34, 0, 44, 96, 48]))
	for i in range(mini(8, rows.size())):
		var r: Dictionary = rows[i]
		var row := _table_row([str(i + 1), "%s (%s)" % [String(r["name"]), String(r["team"])], str(int(r["gp"])),
			"%d-%d" % [int(r["g"]), int(r["a"])], str(int(r["pts"]))], INK, false)
		box.add_child(row)
	return box.get_parent().get_parent()


## A league's record book: titles, every season, single-season records, all-time leaders.
func _render_records(league_id: String) -> void:
	add_child(_back_button())
	var book: Dictionary = _book().get("leagues", {}).get(league_id, {})
	var head := _card("%s record book" % _league(league_id))
	add_child(head.get_parent().get_parent())
	if book.is_empty():
		head.add_child(_label("Nothing on record yet. Records are written when a season ends (after the April playoffs).", 15, INK_DIM, true))
		return
	# Titles.
	var titles: Array = (book["titles"] as Dictionary).values()
	if not titles.is_empty():
		titles.sort_custom(func(a, b) -> bool: return int(a["n"]) > int(b["n"]))
		var box := _card("Most titles")
		for i in range(mini(8, titles.size())):
			box.add_child(_label("%d   %s" % [int(titles[i]["n"]), String(titles[i]["name"])], 16, GOLD if i == 0 else INK))
		add_child(box.get_parent().get_parent())
	# Seasons.
	var seasons: Array = book["seasons"]
	var sbox := _card("Season by season")
	for i in range(seasons.size() - 1, maxi(-1, seasons.size() - 16), -1):
		var se: Dictionary = seasons[i]
		var scorer: Dictionary = se.get("scorer", {})
		var text := "%s   Champions: %s" % [String(se["year"]), String(se["champion"])]
		if not scorer.is_empty():
			text += "\nTop scorer: %s, %d pts" % [String(scorer["name"]), int(scorer["value"])]
		var b := _button(text, _go.bind("season:%s#%d" % [league_id, i]), false)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 15)
		b.custom_minimum_size = Vector2(0, 72)
		sbox.add_child(b)
	add_child(sbox.get_parent().get_parent())
	add_child(_records_card("Single-season records", book.get("records", {}), HistoryBook.PLAYER_RECORDS + HistoryBook.TEAM_RECORDS, 3, true))
	add_child(_records_card("All-time leaders", book.get("leaders", {}), HistoryBook.LEADERS, 5, false))


## Records or leaders, category by category. Player names open their card.
func _records_card(title: String, lists: Dictionary, cats: Array, depth: int, seasons: bool) -> Control:
	var box := _card(title)
	var any := false
	for cat in cats:
		var list: Array = lists.get(String(cat), [])
		if list.is_empty():
			continue
		any = true
		box.add_child(_label(String(HistoryBook.CATEGORY_NAMES.get(String(cat), cat)), 15, ACCENT))
		for i in range(mini(depth, list.size())):
			var e: Dictionary = list[i]
			var who := String(e["name"])
			if String(e.get("nation", "")) != "":
				who += " (%s)" % String(e["nation"])
			var extra := ""
			if seasons:
				extra = "  ·  %s" % String(e.get("year", ""))
				if String(e.get("pid", "")) != "":
					extra = "  ·  %s, %s" % [String(e.get("team", "")), String(e.get("year", ""))]
			else:
				extra = "  ·  %d season%s" % [int(e.get("seasons", 0)), "" if int(e.get("seasons", 0)) == 1 else "s"]
			var text := "%s   %s%s" % [HistoryBook.format_value(String(cat), int(e["value"])), who, extra]
			if String(e.get("pid", "")) != "" and _api.has("has_player") and bool(_api["has_player"].call(int(e["pid"]))):
				box.add_child(_link(text, _on_player.bind(int(e["pid"])), GOLD if i == 0 else INK, 15))
			else:
				box.add_child(_label(text, 15, GOLD if i == 0 else INK_DIM if not seasons else INK, true))
	if not any:
		box.add_child(_label("Nothing yet.", 15, INK_DIM))
	return box.get_parent().get_parent()


## One finished season from the archive: final table and award winners.
func _render_archived_season(league_id: String, index: int) -> void:
	add_child(_back_button())
	var seasons: Array = _book().get("leagues", {}).get(league_id, {}).get("seasons", [])
	if index < 0 or index >= seasons.size():
		return
	var se: Dictionary = seasons[index]
	var head := _card("%s %s" % [_league(league_id), String(se["year"])])
	add_child(head.get_parent().get_parent())
	head.add_child(_label("Champions: %s" % String(se["champion"]), 17, GOLD, true))
	head.add_child(_label("Final: beat %s   ·   regular season winner: %s" % [String(se["runner_up"]), String(se["first"])], 15, INK, true))
	var scorer: Dictionary = se.get("scorer", {})
	if not scorer.is_empty():
		head.add_child(_label("Top scorer: %s (%s), %d points, %d goals" % [String(scorer["name"]), String(scorer["team"]),
			int(scorer["value"]), int(scorer["g"])], 15, INK, true))
	var goalie: Dictionary = se.get("goalie", {})
	if not goalie.is_empty():
		head.add_child(_label("Top goalie: %s (%s), %d wins, %.3f" % [String(goalie["name"]), String(goalie["team"]),
			int(goalie["value"]), float(goalie["sv"])], 15, INK, true))
	var box := _card("Final table")
	add_child(box.get_parent().get_parent())
	box.add_child(_table_row(["", "Team", "GP", "W-L-OT", "PTS"], INK_DIM, false))
	var table: Array = se.get("table", [])
	for i in range(table.size()):
		var r: Array = table[i]
		var key := String(r[9]) if r.size() > 9 else ""
		var ours := String(LeagueSystem.team(_venues, key).get("nation", "")) == _nation
		box.add_child(_table_row([str(i + 1), String(r[0]), str(int(r[1])), "%d-%d-%d" % [int(r[2]), int(r[3]), int(r[4])],
			str(int(r[5]))], GOLD if ours else INK, ours, "team:" + key if key != "" else ""))
		box.add_child(_label("      %s" % String(r[8]), 12, INK_DIM))


## A team's history: titles, season by season, franchise leaders, best seasons.
func _render_team(key: String) -> void:
	add_child(_back_button())
	var book: Dictionary = _book().get("teams", {}).get(key, {})
	var t := LeagueSystem.team(_venues, key)
	var team_title := VenueRegistry.team_name(_venues, key) if not t.is_empty() else String(book.get("name", key))
	var head := _card(team_title)
	add_child(head.get_parent().get_parent())
	if not t.is_empty():
		var v := VenueRegistry.venue_of(_venues, key)
		head.add_child(_label("%s · %s%s" % [String(t["nation"]), _league(String(t["league_id"])),
			"  ·  home: %s" % String(v["name"]) if not v.is_empty() else ""], 15, INK_DIM, true))
	if book.is_empty():
		head.add_child(_label("No finished seasons on record yet.", 15, INK_DIM, true))
		return
	var titles: Array = book.get("titles", [])
	head.add_child(_label("%d title%s%s" % [titles.size(), "" if titles.size() == 1 else "s",
		(": " + ", ".join(PackedStringArray(titles))) if not titles.is_empty() else ""], 16, GOLD if not titles.is_empty() else INK, true))
	var seasons_log: Array = book.get("log", [])
	var lbox := _card("Season by season")
	add_child(lbox.get_parent().get_parent())
	lbox.add_child(_table_row(["Year", "League", "Pos", "W-L-OT", "PTS"], INK_DIM, false, "", [74, 0, 56, 96, 48]))
	for i in range(seasons_log.size() - 1, maxi(-1, seasons_log.size() - 20), -1):
		var e: Dictionary = seasons_log[i]
		var champ := String(e["playoffs"]) == "Champions"
		lbox.add_child(_table_row([String(e["year"]), String(e["league"]), "%d/%d" % [int(e["pos"]), int(e["of"])],
			"%d-%d-%d" % [int(e["w"]), int(e["l"]), int(e["otl"])], str(int(e["pts"]))], GOLD if champ else INK, champ, "", [74, 0, 56, 96, 48]))
		lbox.add_child(_label("      %s" % String(e["playoffs"]), 12, INK_DIM))
	add_child(_records_card("Franchise leaders", book.get("leaders", {}), HistoryBook.LEADERS, 5, false))
	add_child(_records_card("Best seasons", book.get("records", {}), HistoryBook.PLAYER_RECORDS + HistoryBook.TEAM_RECORDS, 3, true))


func _link(text: String, callback: Callable, color: Color, size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", size)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, color)
	b.pressed.connect(callback)
	return b


func _on_player(pid: int) -> void:
	player_requested.emit(pid)


func _on_back() -> void:
	_page = String(_trail.pop_back()) if not _trail.is_empty() else "overview"
	_moving = ""
	_render()


func _book() -> Dictionary:
	return _api["book"].call() if _api.has("book") else {}


# ======================================================================= legends

## Hall of Fame, national team records, and last season's award winners in our leagues.
func _render_legends() -> void:
	var data: Dictionary = _api["legends"].call() if _api.has("legends") else {}
	var hof: Array = data.get("hall_of_fame", [])
	var box := _card("%s Hall of Fame" % _nation)
	add_child(box.get_parent().get_parent())
	if hof.is_empty():
		box.add_child(_label("No one yet. Players are judged when they retire: league points, awards, all-star teams, games for the national team and medals.", 15, INK_DIM, true))
	var sorted := hof.duplicate()
	sorted.sort_custom(func(a, b) -> bool: return int(a["score"]) > int(b["score"]))
	for i in range(mini(20, sorted.size())):
		var r: Dictionary = sorted[i]
		box.add_child(_label("%s  ·  %s  ·  %s" % [String(r["name"]), String(r["pos"]), String(r["years"])], 17, GOLD if i == 0 else INK))
		var bits: Array = []
		bits.append("%d wins" % int(r["wins"]) if String(r["pos"]) == "G" else "%d points" % int(r["points"]))
		if int(r["awards"]) > 0:
			bits.append("%d award%s" % [int(r["awards"]), "" if int(r["awards"]) == 1 else "s"])
		if int(r["all_stars"]) > 0:
			bits.append("%dx all-star" % int(r["all_stars"]))
		if int(r["caps"]) > 0:
			bits.append("%d national team games" % int(r["caps"]))
		if int(r["medals"]) > 0:
			bits.append("%d medal%s" % [int(r["medals"]), "" if int(r["medals"]) == 1 else "s"])
		box.add_child(_label("     " + ", ".join(PackedStringArray(bits)), 13, INK_DIM, true))
	for entry in [["caps", "Most national team games"], ["intl_points", "Most national team points"]]:
		var key := String(entry[0])
		var rows: Array = data.get("records", {}).get(key, [])
		var rec := _card(String(entry[1]))
		add_child(rec.get_parent().get_parent())
		if rows.is_empty():
			rec.add_child(_label("Nobody has played for %s yet." % _nation, 15, INK_DIM))
		for i in range(mini(10, rows.size())):
			var r: Dictionary = rows[i]
			var text := "%d   %s%s" % [int(r[key]), String(r["name"]), "" if bool(r.get("active", false)) else "  (retired)"]
			if bool(r.get("active", false)) and _api.has("has_player") and bool(_api["has_player"].call(int(r["pid"]))):
				rec.add_child(_link(text, _on_player.bind(int(r["pid"])), GOLD if i == 0 else INK, 16))
			else:
				rec.add_child(_label(text, 16, GOLD if i == 0 else INK_DIM))
	var awards: Array = data.get("awards", [])
	if not awards.is_empty():
		var a := _card("Last season's awards")
		add_child(a.get_parent().get_parent())
		for line in awards:
			a.add_child(_label(String(line), 14, INK, true))


# ======================================================================= hockey towns

## Every town's youth program: how much of the nation's new talent it sends and how good.
func _towns_card() -> Control:
	var box := _card("Hockey towns")
	box.add_child(_label("Better youth programs send more and better 15-year-olds each January. A program grows with the town's rinks, its teams and the players it has produced; you can add a training centre or an academy.", 15, INK_DIM, true))
	var weights := HockeyTowns.intake_weights(_state, _venues, _nation, _alumni())
	var share := HockeyTowns.shares(weights)
	var elite := HockeyTowns.shares(weights, "elite_weight")
	weights.sort_custom(func(a, b) -> bool:
		if absf(float(a["rating"]) - float(b["rating"])) > 0.01:
			return float(a["rating"]) > float(b["rating"])
		return float(a["weight"]) > float(b["weight"]))
	var shown := weights.size() if _towns_all else mini(10, weights.size())
	for i in range(shown):
		var w: Dictionary = weights[i]
		var city := String(w["city"])
		var r := int(round(float(w["rating"])))
		var b := _button("%s   ·   program %d\n%s of new players  ·  %s of top prospects  ·  +%.1f skill" % [city, r,
			_pct(float(share.get(city, 0.0))), _pct(float(elite.get(city, 0.0))), float(w["bonus"])], _go.bind("town:" + city), false)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 16)
		b.custom_minimum_size = Vector2(0, 76)
		if r >= 40:
			b.add_theme_color_override("font_color", GOLD)
		box.add_child(b)
	if weights.size() > shown:
		var more := _button("Show all %d towns" % weights.size(), _on_all_towns, false)
		more.custom_minimum_size = Vector2(0, 56)
		box.add_child(more)
	return box.get_parent().get_parent()


func _render_town(city: String) -> void:
	add_child(_back_button())
	var weights := HockeyTowns.intake_weights(_state, _venues, _nation, _alumni())
	var share := HockeyTowns.shares(weights)
	var elite := HockeyTowns.shares(weights, "elite_weight")
	var r := HockeyTowns.rating(_state, _venues, _nation, city, _alumni())
	var total := float(r["total"])
	var head := _card(city)
	add_child(head.get_parent().get_parent())
	head.add_child(_label("YOUTH PROGRAM %d / 100" % int(round(total)), 22, GOLD if total >= 40.0 else INK))
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 22)
	bar.max_value = 100.0
	bar.value = total
	bar.show_percentage = false
	head.add_child(bar)
	head.add_child(_label("%s of %s's new players each year, %s of its top prospects. Kids from here start +%.1f skill." % [
		_pct(float(share.get(city, 0.0))), _nation, _pct(float(elite.get(city, 0.0))),
		maxf(0.0, (total - HockeyTowns.BASE_RATING) * HockeyTowns.QUALITY_PER_POINT)], 16, INK, true))
	for part in r["parts"]:
		head.add_child(_label("+%d  %s" % [int(round(float(part[1]))), String(part[0])], 14, INK_DIM))
	# Upgrades.
	var up := _card("Build in %s" % city)
	add_child(up.get_parent().get_parent())
	up.add_child(_label("Hockey fund: %.2f  ·  changes show in next January's new players." % float(_state.get("fund", 0.0)), 14, INK_DIM, true))
	var icons := {"training": "newgens", "academy": "school_program"}
	for id in HockeyTowns.UPGRADE_ORDER:
		var def: Dictionary = HockeyTowns.UPGRADES[id]
		var lv := HockeyTowns.level(_state, city, String(id))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var icon := PixelIcon.new()
		icon.id = String(icons.get(id, "culture"))
		icon.custom_minimum_size = Vector2(52, 52)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)
		var text := VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		text.add_child(_label(String(def["name"]) + ("  built" if lv > 0 else ""), 17, GOOD if lv > 0 else INK))
		text.add_child(_label("%s +%d program." % [String(def["blurb"]), int(def["rating"])], 13, INK_DIM, true))
		var lock := HockeyTowns.lock_reason(_state, _venues, _nation, city, String(id))
		var cost := HockeyTowns.next_cost(_state, city, String(id))
		var b := _button("Done" if cost < 0.0 else "%.2f" % cost, _on_buy_town.bind(city, String(id)), lock == "")
		b.custom_minimum_size = Vector2(100, 60)
		b.disabled = lock != ""
		row.add_child(b)
		up.add_child(row)
		if lock != "" and lock != "Done" and not lock.begins_with("Costs"):
			up.add_child(_label(lock, 13, BAD, true))
	# Players who grew up here.
	var players: Array = _api["town_players"].call(city) if _api.has("town_players") else []
	var grew := _card("Grew up in %s" % city)
	add_child(grew.get_parent().get_parent())
	if players.is_empty():
		grew.add_child(_label("No players from here yet.", 15, INK_DIM))
	for i in range(mini(10, players.size())):
		var p = players[i]
		grew.add_child(_link("%s  ·  %s, %d  ·  %d" % [p.get_full_name(), String(p.position), int(p.age), int(round(float(p.current_ability)))],
			_on_player.bind(int(p.id)), GOLD if i == 0 else INK, 16))
	if players.size() > 10:
		grew.add_child(_label("and %d more." % (players.size() - 10), 14, INK_DIM))
	var rinks := _button("Rinks & teams in %s" % city, _go.bind("city:" + city), false)
	rinks.custom_minimum_size = Vector2(0, 60)
	add_child(rinks)


func _on_all_towns() -> void:
	_towns_all = true
	_render()


func _on_buy_town(city: String, upgrade: String) -> void:
	if HockeyTowns.buy(_state, _venues, _nation, city, upgrade):
		changed.emit()
	_render()


## This nation's {city: {count, best}} of players who grew up there.
func _alumni() -> Dictionary:
	if _alumni_cache.is_empty() and _api.has("alumni"):
		_alumni_cache = _api["alumni"].call()
	return _alumni_cache


func _pct(x: float) -> String:
	if x < 0.01:
		return "<1%"
	return "%d%%" % int(round(x * 100.0))


# ======================================================================= founding

func _found_card() -> Control:
	var box := _card("Found a league")
	box.add_child(_label("Any rink can host a team, even an outdoor one. New leagues start their first season in October.", 14, INK_DIM, true))
	for entry in [["pro", "Pro league", "big_arena"], ["junior", "Junior league", "junior_league"], ["regional", "Regional league", "culture"]]:
		var kind := String(entry[0])
		var opt: Dictionary = _api["options"].call(kind)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var icon := PixelIcon.new()
		icon.id = String(entry[2])
		icon.custom_minimum_size = Vector2(56, 56)
		row.add_child(icon)
		var text := VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		var title := String(entry[1])
		if String(opt.get("join", "")) != "":
			title = "Join the " + _league(String(opt["join"])) if kind == "regional" else "Add junior teams to the league"
		text.add_child(_label(title, 17, INK, true))
		var reasons: Array = opt.get("reasons", [])
		if bool(opt.get("ok", false)):
			text.add_child(_label(_ready_text(kind, opt), 14, GOOD, true))
		elif not reasons.is_empty():
			text.add_child(_label(String(reasons[0]), 14, BAD, true))
		var b := _button("Plan", _go.bind("found:" + kind), bool(opt.get("ok", false)))
		b.custom_minimum_size = Vector2(96, 56)
		row.add_child(b)
		box.add_child(row)
	return box.get_parent().get_parent()


func _ready_text(kind: String, opt: Dictionary) -> String:
	match kind:
		"pro":
			return "Ready: up to %d teams." % int(opt["max"])
		"junior":
			return "Ready: %d junior team%s." % [int(opt["max"]), "" if int(opt["max"]) == 1 else "s"]
	var n := 0
	for p in opt.get("partners", []):
		n += int(p["teams"])
	if String(opt.get("join", "")) != "":
		return "Ready: up to %d of your teams can join." % int(opt["max"])
	return "Ready: %d neighbour teams plus up to %d of yours." % [n, int(opt["max"])]


func _render_found(kind: String) -> void:
	add_child(_back_button())
	var opt: Dictionary = _api["options"].call(kind)
	var titles := {"pro": "Found a pro league", "junior": "Found a junior league", "regional": "Found a regional league"}
	var box := _card(String(titles[kind]))
	add_child(box.get_parent().get_parent())
	match kind:
		"pro":
			box.add_child(_label("Clubs in your biggest cities, each at a rink that has no pro team yet. Unsigned adult players fill the rosters, up to %d imports per team; empty spots go to local amateurs." % int(LeagueSystem.IMPORTS["pro"]), 15, INK, true))
		"junior":
			box.add_child(_label("The junior teams you bought in the store form a league for 15 to 20 year olds. Players get real rosters and develop faster than in plain minor hockey. Junior teams you buy later join it each August.", 15, INK, true))
		"regional":
			box.add_child(_label("Small hockey nations of %s share one cross-border pro league until they can support their own." % String(opt.get("region", "")), 15, INK, true))
	box.add_child(_label("Rinks free: %s   ·   unsigned players: %s   ·   hockey fund: %.2f" % [_n(int(opt["rinks"])), _n(int(opt["players"])), float(opt["fund"])], 14, INK_DIM, true))
	for r in opt.get("reasons", []):
		box.add_child(_label(String(r), 15, BAD, true))
	if int(opt["max"]) < int(opt["min"]):
		return
	_found_count = clampi(_found_count, int(opt["min"]), int(opt["max"]))
	# Team count.
	var count_row := HBoxContainer.new()
	count_row.add_theme_constant_override("separation", 10)
	var minus := _button("-", _on_found_count.bind(-1), false)
	minus.custom_minimum_size = Vector2(64, 56)
	minus.disabled = _found_count <= int(opt["min"])
	count_row.add_child(minus)
	var count_label := _label("%d %s team%s" % [_found_count, "of your" if kind == "regional" else "", "" if _found_count == 1 else "s"], 18, INK)
	count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count_row.add_child(count_label)
	var plus := _button("+", _on_found_count.bind(1), false)
	plus.custom_minimum_size = Vector2(64, 56)
	plus.disabled = _found_count >= int(opt["max"])
	count_row.add_child(plus)
	box.add_child(count_row)
	if kind == "pro":
		var toggle := HBoxContainer.new()
		toggle.add_theme_constant_override("separation", 8)
		var pyramid := String(opt.get("pyramid", ""))
		var promrel_text := "Tier below the %s" % _league(pyramid) if pyramid != "" else "Promotion & relegation"
		for choice in [["promrel", promrel_text], ["closed", "Closed league"]]:
			var b := _button(String(choice[1]), _on_found_structure.bind(String(choice[0])), _found_structure == String(choice[0]))
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size = Vector2(0, 56)
			b.add_theme_font_size_override("font_size", 15)
			toggle.add_child(b)
		box.add_child(toggle)
		var explain := "The bottom team swaps places with the top of the tier below each spring. Found a second league later to add that tier." \
			if _found_structure == "promrel" else "No promotion: the league grows by adding expansion teams."
		box.add_child(_label(explain, 14, INK_DIM, true))
	if kind == "regional":
		for p in opt.get("partners", []):
			box.add_child(_label("%s: %d team%s" % [String(p["nation"]), int(p["teams"]), "" if int(p["teams"]) == 1 else "s"], 15, ICE))
	var cost := float(opt["cost_per_team"]) * _found_count
	var go := _button("Found it  (%.2f)" % cost if String(opt.get("join", "")) == "" else "Join  (%.2f)" % cost, _on_found.bind(kind), true)
	go.disabled = not bool(opt["ok"]) or cost > float(opt["fund"]) + 0.00001
	go.custom_minimum_size = Vector2(0, 68)
	box.add_child(go)


func _on_found_count(step: int) -> void:
	_found_count += step
	_render()


func _on_found_structure(structure: String) -> void:
	_found_structure = structure
	_render()


func _on_found(kind: String) -> void:
	var id := String(_api["found"].call(kind, _found_count, _found_structure))
	if id == "":
		return
	changed.emit()
	_trail.clear()
	_page = "overview"
	_go("league:" + id)


func _on_expand(league_id: String) -> void:
	if bool(_api["expand"].call(league_id)):
		changed.emit()
	_render()


func _on_watch(league_id: String, index: int) -> void:
	watch_requested.emit(league_id, index)


# ======================================================================= league helpers

func _data() -> Dictionary:
	return _api["data"].call() if _api.has("data") else {}


func _season(id: String) -> Dictionary:
	return _data().get("seasons", {}).get(id, {})


func _founded(id: String) -> Dictionary:
	return _data().get("founded", {}).get(id, {})


func _info(id: String) -> Dictionary:
	return _api["info"].call(id) if _api.has("info") else {}


func _ours(key: String) -> bool:
	return String(LeagueSystem.team(_venues, key).get("nation", "")) == _nation


func _ordinal(n: int) -> String:
	if n % 100 in [11, 12, 13]:
		return "%dth" % n
	return "%d%s" % [n, {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")]


func _team_row(t: Dictionary) -> Control:
	var key := String(t["key"])
	var v := VenueRegistry.venue_of(_venues, key)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(Color(0.07, 0.10, 0.14), LINE, 1, 8, 8))
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 4)
	panel.add_child(outer)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	outer.add_child(row)
	var icon := PixelIcon.new()
	icon.id = String(v.get("tier", "outdoor_rink"))
	icon.custom_minimum_size = Vector2(64, 64)
	row.add_child(icon)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	row.add_child(text)
	text.add_child(_label(VenueRegistry.team_name(_venues, key), 18, INK))
	if v.is_empty():
		text.add_child(_label("No home rink yet", 15, BAD))
	else:
		var outdoor := String(v["tier"]) == "outdoor_rink"
		text.add_child(_label("%s · %s %s" % [String(v["name"]), _n(int(v["seats"])), "standing" if outdoor else "seats"], 15, ICE if outdoor else GOLD, true))
		text.add_child(_label("avg crowd %s%s" % [_n(VenueRegistry.crowd(v, t, _interest)), "   ·   weather risk" if outdoor else ""], 14, BAD if outdoor else INK_DIM))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	outer.add_child(actions)
	var city := _button(String(t["city"]), _go.bind("city:" + String(t["city"])), false)
	city.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	city.custom_minimum_size = Vector2(0, 56)
	actions.add_child(city)
	var history := _button("History", _go.bind("team:" + key), false)
	history.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	history.custom_minimum_size = Vector2(0, 56)
	actions.add_child(history)
	var infra_ok := not _state.is_empty()
	if infra_ok:
		var move := _button("Close" if _moving == key else "Move home", _on_toggle_move.bind(key), false)
		move.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		move.custom_minimum_size = Vector2(0, 56)
		actions.add_child(move)
	if _moving == key:
		outer.add_child(_home_options(t))
	return panel


## "New team needs a home": the managed nation's new teams pick a rink.
func _home_card(key: String) -> Control:
	var t: Dictionary = _venues["teams"].get(key, {})
	var box := _card("New team needs a home")
	if t.is_empty():
		return box.get_parent().get_parent()
	box.add_child(_label("%s (%s) is ready to play. Pick a rink in %s:" % [VenueRegistry.team_name(_venues, key),
		_league(String(t["league_id"])), String(t["city"])], 16, INK, true))
	box.add_child(_home_options(t))
	return box.get_parent().get_parent()


func _home_options(t: Dictionary) -> Control:
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	var options := VenueRegistry.home_options(_venues, t, _state)
	if options.is_empty():
		list.add_child(_label("No free rink. Build one in the store below.", 14, BAD, true))
	for o in options:
		var outdoor := String(o["tier"]) == "outdoor_rink"
		var b := _button("%s%s" % [String(o["label"]), "  (weather risk)" if outdoor else ""],
			_on_pick_home.bind(String(t["key"]), String(o["venue_id"]), String(o["tier"])), not outdoor)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 60)
		list.add_child(b)
	return list


## B: a city's named rinks, the teams they host and their level slots.
func _render_city(city: String) -> void:
	add_child(_back_button())
	var program := _button("Youth program in %s" % city, _go.bind("town:" + city), false)
	program.custom_minimum_size = Vector2(0, 60)
	add_child(program)
	var venues := VenueRegistry.venues_in_city(_venues, _nation, city)
	var box := _card(city)
	add_child(box.get_parent().get_parent())
	var teams := 0
	for v in venues:
		for level in ["junior", "pro"]:
			if String(v["slots"].get(level, "")) != "":
				teams += 1
	box.add_child(_label("%d named rink%s · %d junior and pro team%s" % [venues.size(), "" if venues.size() == 1 else "s",
		teams, "" if teams == 1 else "s"], 15, INK_DIM, true))
	for v in venues:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", _style(Color(0.07, 0.10, 0.14), LINE, 1, 8, 8))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		panel.add_child(row)
		var icon := PixelIcon.new()
		icon.id = String(v["tier"])
		icon.custom_minimum_size = Vector2(64, 64)
		row.add_child(icon)
		var text := VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		text.add_child(_label(String(v["name"]), 17, INK))
		var slots := HBoxContainer.new()
		slots.add_theme_constant_override("separation", 4)
		slots.add_child(_label("%s %s   " % [_n(int(v["seats"])), "standing" if String(v["tier"]) == "outdoor_rink" else "seats"], 14, INK_DIM))
		# Youth and senior: named rinks host minor hockey and a rec team when the nation has them.
		slots.add_child(_badge("Y", NationInfrastructure.count(_state, "youth_program") > 0))
		slots.add_child(_badge("J", String(v["slots"].get("junior", "")) != ""))
		slots.add_child(_badge("S", NationInfrastructure.count(_state, "beer_league") > 0))
		slots.add_child(_badge("P", String(v["slots"].get("pro", "")) != ""))
		text.add_child(slots)
		var names: Array = []
		for level in ["pro", "junior"]:
			var k := String(v["slots"].get(level, ""))
			if k != "":
				names.append("%s (%s)" % [VenueRegistry.team_name(_venues, k), level])
		text.add_child(_label(", ".join(PackedStringArray(names)) if not names.is_empty() else "Free for a new team", 14, GOLD if not names.is_empty() else INK_DIM, true))
		box.add_child(panel)
	box.add_child(_label("The town's other rinks host minor hockey and beer league teams.", 14, INK_DIM, true))


func _back_button() -> Control:
	var b := _button("Back", _on_back, false)
	b.custom_minimum_size = Vector2(0, 60)
	return b


func _badge(letter: String, filled: bool) -> Control:
	var colors := {"Y": ICE, "J": GOLD, "S": GOOD, "P": ACCENT}
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(colors[letter] if filled else Color(0.11, 0.14, 0.20), Color(0.02, 0.03, 0.06), 2, 2, 2))
	p.custom_minimum_size = Vector2(36, 36)
	var l := _label(letter, 13, Color(0.04, 0.07, 0.12) if filled else LINE)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p


func _league(id: String) -> String:
	if _league_name.is_valid():
		return String(_league_name.call(id))
	return id


func _go(page: String) -> void:
	if page == "overview":
		_trail.clear()
	elif page != _page:
		_trail.append(_page)
	_page = page
	_moving = ""
	_render()


func _on_toggle_move(key: String) -> void:
	_moving = "" if _moving == key else key
	_render()


func _on_pick_home(key: String, venue_id: String, tier: String) -> void:
	var t: Dictionary = _venues["teams"].get(key, {})
	if t.is_empty():
		return
	VenueRegistry.move(_venues, t, venue_id, tier, _state)
	_moving = ""
	changed.emit()
	_render()


# ======================================================================= helpers

## An icon with its name and value; tapping shows the full explanation.
func _chip(id: String, title: String, value: String, color: Color, detail: String) -> Control:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 76)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var border := color if id != "medal_locked" else LINE
	b.add_theme_stylebox_override("normal", _style(Color(0.06, 0.08, 0.12), border, 2, 6, 4))
	b.add_theme_stylebox_override("hover", _style(Color(0.09, 0.12, 0.17), border, 2, 6, 4))
	b.add_theme_stylebox_override("pressed", _style(Color(0.12, 0.16, 0.22), border, 2, 6, 4))
	b.pressed.connect(_on_tile.bind(detail))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 6
	row.offset_right = -6
	row.add_theme_constant_override("separation", 8)
	b.add_child(row)
	var icon := PixelIcon.new()
	icon.id = id
	icon.dim = id == "medal_locked"
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = Vector2(56, 56)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var text := VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", 0)
	row.add_child(text)
	var n := _label(title, 15, INK if id != "medal_locked" else INK_DIM)
	n.clip_text = true
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_child(n)
	if value != "":
		var v := _label(value, 17, color.lightened(0.15))
		v.clip_text = true
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text.add_child(v)
	return b


## Touch scrolling: drags that start on a card, a tile or a button reach the
## page's ScrollContainer instead of stopping at the control under the finger.
static func touch_scroll(node: Node) -> void:
	for child in node.get_children():
		if child is Control and not (child is ScrollContainer):
			var c := child as Control
			if c.mouse_filter == Control.MOUSE_FILTER_STOP:
				c.mouse_filter = Control.MOUSE_FILTER_PASS
		touch_scroll(child)


func _n(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


func _money(m: float) -> String:
	if m >= 1.0:
		return "%.2fM" % m
	return "%dk" % int(round(m * 1000.0))


func _card(title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(CARD, LINE, 1, 12, 14))
	var margin := MarginContainer.new()
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)
	box.add_child(_label(title.to_upper(), 14, ACCENT))
	return box


func _label(text: String, size: int, color: Color, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size + 6)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _button(text: String, callback: Callable, primary: bool = true) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 19)
	var fill := ACCENT if primary else Color(0.14, 0.21, 0.35)
	var ink := Color(0.08, 0.11, 0.16) if primary else INK
	b.add_theme_stylebox_override("normal", _style(fill, fill.lightened(0.25), 1, 8, 6))
	b.add_theme_stylebox_override("hover", _style(fill.lightened(0.1), fill.lightened(0.3), 1, 8, 6))
	b.add_theme_stylebox_override("pressed", _style(fill.darkened(0.15), fill, 1, 8, 6))
	b.add_theme_stylebox_override("disabled", _style(LINE, LINE, 1, 8, 6))
	for key in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(key, ink)
	b.add_theme_color_override("font_disabled_color", INK_DIM)
	b.pressed.connect(callback)
	return b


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


# ======================================================================= pixel art

## A 16x16 pixel icon, scaled to the control's size (whole pixels).
class PixelIcon:
	extends Control
	var id := ""
	var dim := false

	func _px() -> float:
		return maxf(1.0, floorf(minf(size.x, size.y) / 16.0))

	func _p(x: int, y: int, w: int, h: int, c: Color) -> void:
		var s := _px()
		var ox := floorf((size.x - s * 16.0) / 2.0)
		var oy := floorf((size.y - s * 16.0) / 2.0)
		if dim:
			c = Color(c.r * 0.35 + 0.1, c.g * 0.35 + 0.1, c.b * 0.35 + 0.12)
		draw_rect(Rect2(ox + x * s, oy + y * s, w * s, h * s), c)

	func _draw() -> void:
		var ice := Color(0.62, 0.83, 0.94)
		var white := Color(0.94, 0.96, 1.0)
		var red := Color(0.85, 0.31, 0.25)
		var gold := Color(0.94, 0.78, 0.38)
		var orange := Color(0.88, 0.58, 0.25)
		var steel := Color(0.36, 0.48, 0.64)
		var dark := Color(0.10, 0.12, 0.16)
		var lit := Color(0.98, 0.88, 0.55)
		var green := Color(0.52, 0.82, 0.56)
		match id:
			"outdoor_rink", "open_ice", "ice_shortage":
				_p(1, 6, 14, 8, white)
				_p(2, 7, 12, 6, ice)
				_p(2, 9, 1, 2, red)
				_p(13, 9, 1, 2, red)
				_p(7, 7, 1, 6, Color(0.85, 0.40, 0.40))
				if id == "outdoor_rink":
					_p(1, 2, 1, 4, Color(0.6, 0.6, 0.65))
					_p(0, 1, 3, 1, lit)
					_p(14, 2, 1, 4, Color(0.6, 0.6, 0.65))
					_p(13, 1, 3, 1, lit)
				elif id == "ice_shortage":
					for i in range(6):
						_p(5 + i, 0 + i, 1, 1, red)
						_p(10 - i, 0 + i, 1, 1, red)
				else:
					_p(10, 2, 1, 1, green)
					_p(11, 3, 1, 1, green)
					_p(12, 2, 1, 1, green)
					_p(13, 1, 1, 1, green)
			"indoor_rink":
				_p(2, 7, 12, 8, steel)
				_p(1, 5, 14, 2, white)
				_p(3, 4, 10, 1, white)
				_p(3, 9, 3, 2, lit)
				_p(10, 9, 3, 2, lit)
				_p(7, 11, 2, 4, dark)
			"complex":
				_p(0, 7, 16, 8, steel)
				_p(0, 5, 16, 2, white)
				for i in range(4):
					_p(1 + i * 4, 9, 2, 2, lit)
				_p(7, 12, 2, 3, dark)
			"youth_program":
				_p(6, 2, 4, 4, Color(0.95, 0.80, 0.65))
				_p(5, 6, 6, 5, red)
				_p(5, 11, 2, 3, dark)
				_p(9, 11, 2, 3, dark)
				_p(11, 4, 1, 9, Color(0.75, 0.55, 0.30))
				_p(11, 13, 3, 1, Color(0.75, 0.55, 0.30))
			"school_program":
				_p(2, 7, 12, 8, Color(0.72, 0.36, 0.28))
				_p(1, 6, 14, 1, Color(0.45, 0.20, 0.16))
				_p(4, 4, 8, 2, Color(0.45, 0.20, 0.16))
				_p(7, 1, 2, 3, gold)
				_p(4, 9, 2, 2, lit)
				_p(10, 9, 2, 2, lit)
				_p(7, 11, 2, 4, dark)
			"beer_league":
				_p(4, 4, 7, 10, Color(0.94, 0.70, 0.20))
				_p(4, 2, 7, 2, white)
				_p(11, 6, 2, 1, Color(0.85, 0.85, 0.9))
				_p(12, 6, 1, 5, Color(0.85, 0.85, 0.9))
				_p(11, 10, 2, 1, Color(0.85, 0.85, 0.9))
			"junior_team", "junior_league":
				_p(3, 1, 1, 14, Color(0.75, 0.75, 0.8))
				_p(4, 1, 9, 2, gold)
				_p(4, 3, 7, 2, gold)
				_p(4, 5, 4, 2, gold)
				if id == "junior_league":
					_p(9, 10, 5, 3, gold)
					_p(10, 13, 3, 2, gold)
			"small_arena":
				_p(2, 7, 12, 8, steel)
				_p(1, 5, 14, 2, white)
				_p(3, 4, 10, 1, white)
				for c in range(5):
					_p(3 + c * 2, 9, 1, 1, lit)
					_p(3 + c * 2, 11, 1, 1, lit)
				_p(7, 12, 2, 3, dark)
				_p(13, 2, 1, 3, red)
			"big_arena", "big_arenas":
				_p(1, 6, 14, 9, Color(0.30, 0.33, 0.40))
				_p(2, 3, 12, 3, orange)
				_p(4, 1, 8, 2, orange)
				for r in range(2):
					for c in range(4):
						_p(3 + c * 3, 8 + r * 3, 2, 2, lit)
			"massive_arena":
				_p(0, 7, 16, 8, Color(0.26, 0.28, 0.36))
				_p(0, 4, 16, 3, red)
				_p(2, 2, 12, 2, red)
				_p(5, 1, 6, 1, red)
				for r in range(2):
					for c in range(7):
						_p(1 + c * 2, 9 + r * 3, 1, 2, lit)
				_p(6, 5, 4, 1, white)
			"cold":
				_p(7, 1, 2, 14, white)
				_p(1, 7, 14, 2, white)
				for i in range(4):
					_p(3 + i, 3 + i, 1, 1, ice)
					_p(12 - i, 3 + i, 1, 1, ice)
					_p(3 + i, 12 - i, 1, 1, ice)
					_p(12 - i, 12 - i, 1, 1, ice)
			"warm":
				_p(5, 5, 6, 6, gold)
				_p(7, 1, 2, 3, orange)
				_p(7, 12, 2, 3, orange)
				_p(1, 7, 3, 2, orange)
				_p(12, 7, 3, 2, orange)
			"culture":
				_p(3, 4, 4, 4, red)
				_p(9, 4, 4, 4, red)
				_p(2, 5, 12, 4, red)
				_p(4, 9, 8, 2, red)
				_p(6, 11, 4, 2, red)
				_p(7, 13, 2, 1, red)
			"newgens":
				_p(7, 1, 2, 3, gold)
				_p(2, 5, 12, 2, gold)
				_p(4, 7, 8, 2, gold)
				_p(5, 9, 6, 2, gold)
				_p(4, 11, 3, 3, gold)
				_p(9, 11, 3, 3, gold)
			"fees":
				_p(4, 2, 8, 12, gold)
				_p(3, 4, 10, 8, gold)
				_p(7, 4, 2, 8, Color(0.55, 0.40, 0.10))
				_p(6, 5, 4, 1, Color(0.55, 0.40, 0.10))
				_p(6, 10, 4, 1, Color(0.55, 0.40, 0.10))
			"medal", "medal_locked":
				_p(4, 1, 3, 5, red)
				_p(9, 1, 3, 5, Color(0.36, 0.55, 0.85))
				_p(4, 6, 8, 8, gold)
				_p(5, 5, 6, 10, gold)
				_p(7, 8, 2, 4, Color(0.98, 0.95, 0.70))
			_:
				_p(4, 4, 8, 8, steel)


## Pixel bar chart of registered kids per year; the last bar is this season.
class GrowthChart:
	extends Control
	const PX := 3
	const H := 34
	var values: Array = []
	var first_year := 0

	func _init() -> void:
		custom_minimum_size = Vector2(0, (H + 12) * PX)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func _draw() -> void:
		var w := int(size.x / PX)
		draw_rect(Rect2(0, 0, size.x, H * PX), Color(0.05, 0.07, 0.10))
		if values.is_empty():
			return
		var top := 1.0
		for v in values:
			top = maxf(top, float(v))
		var n := values.size()
		var slot := maxi(3, mini(14, int(w / maxi(1, n))))
		var start := maxi(0, n - int(w / slot))
		for i in range(start, n):
			var bh := int(round(float(values[i]) / top * float(H - 3)))
			var bx := (i - start) * slot + 1
			var col := Color(0.88, 0.58, 0.25) if i == n - 1 else Color(0.62, 0.83, 0.94)
			draw_rect(Rect2(bx * PX, (H - bh) * PX, (slot - 1) * PX, bh * PX), col)
			draw_rect(Rect2(bx * PX, (H - bh) * PX, (slot - 1) * PX, PX), col.lightened(0.3))
		var font := get_theme_default_font()
		if font != null:
			if first_year > 0:
				draw_string(font, Vector2(2, (H + 10) * PX), str(first_year + start), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.66, 0.71, 0.72))
			draw_string(font, Vector2(size.x - 240, (H + 10) * PX), "%d now" % int(values[n - 1]), HORIZONTAL_ALIGNMENT_RIGHT, 236, 18, Color(0.88, 0.58, 0.25))
