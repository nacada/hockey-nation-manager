class_name TournamentRunner
extends RefCounted
## Plays the big international tournaments with the QuickSim and hands out
## earned traits from what happened on the ice:
##   Battle-Tested  - medal winners
##   Clutch         - stars of the tournament and heroes of knockout wins
##   Shrinks        - players who came up small in a knockout loss
## Format: two snake-seeded groups (round robin), top four of each to the
## quarter-finals, then semis, bronze game and final. Knockout games go to
## sudden-death overtime. Every tournament game is a "big game", so Clutch and
## Shrinks players play up or down in them.
##
## A tournament is a plain Dictionary ("state") so it can sit in the save file
## half-played. The managed nation's games are played one at a time from the
## UI (live, period by period or instantly); every other game is quick-simmed.
##     var state := runner.start(t, field, year, "Canada")
##     while not runner.is_complete(state):
##         var gi := runner.user_game_index(state, "Canada")
##         if gi >= 0: ...play it in the match screen, then runner.record(state, gi, match, lookup)
##         runner.sim_day(state, lookup, "Canada")
##     var report := runner.finish(state, lookup)
## Players are stored by id; "lookup" is {id: Player} (see build_lookup).

const TOURNAMENTS := [
	{"id": "olympics", "name": "Olympics", "month": 2, "max_age": 99, "teams": 12, "weight": 1.8, "every": 4, "offset": 2},
	{"id": "u18_worlds", "name": "U18 World Championship", "month": 4, "max_age": 18, "teams": 10, "weight": 1.0},
	{"id": "worlds", "name": "World Championship", "month": 5, "max_age": 99, "teams": 16, "weight": 0.8},
	{"id": "wjc", "name": "World Juniors", "month": 12, "max_age": 20, "teams": 10, "weight": 1.3}
]

## Base chances, multiplied by the tournament's weight.
const GOLD_BATTLE_TESTED := 0.20
const MEDAL_BATTLE_TESTED := 0.09
const STAR_CLUTCH := 0.45
const HERO_CLUTCH := 0.22
const GOAT_SHRINKS := 0.18

## The managed nation may take a bigger squad than the 20 who dress each game.
const SQUAD_MIN := 18
const SQUAD_MAX := 25
const SQUAD_MIN_GOALIES := 2

const STAGE_NAMES := {"group": "Group stage", "qf": "Quarter-final", "sf": "Semi-final", "bronze": "Bronze medal game", "final": "Gold medal game"}

var _sim := QuickSim.new()
## {nation: coach} for every tournament started or played (set by the world cycle).
var coach_map: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


## Tournaments played in this month and year.
static func due(year: int, month: int) -> Array:
	var out: Array = []
	for t in TOURNAMENTS:
		if int(t["month"]) != month:
			continue
		if t.has("every") and year % int(t["every"]) != int(t.get("offset", 0)):
			continue
		out.append(t)
	return out


static func key_for(t: Dictionary, year: int) -> String:
	return "%s_%d" % [String(t["id"]), year]


static func build_lookup(players: Array) -> Dictionary:
	var lookup := {}
	for p in players:
		lookup[int(p.id)] = p
	return lookup


## Strongest teams of a field (entries from WorldCycleSimulator._build_age_group_nation_strengths).
static func qualified(t: Dictionary, field: Array) -> Array:
	var entries := field.duplicate()
	entries.sort_custom(func(a, b) -> bool: return float(a["strength"]) > float(b["strength"]))
	return entries.slice(0, mini(int(t["teams"]), entries.size()))


## AI-only tournament in one call (nobody is managing a team in it).
func play(t: Dictionary, field: Array, year: int) -> Dictionary:
	var lookup := {}
	for e in field:
		for p in e["players"]:
			lookup[int(p.id)] = p
	var state := start(t, field, year, "")
	if state.is_empty():
		return {"id": String(t["id"]), "name": String(t["name"]), "year": year, "medals": [], "awards": [], "games": 0}
	while not is_complete(state):
		sim_day(state, lookup, "")
	return finish(state, lookup)


# ======================================================================= setup

## options: {"format": "round_robin", "division": id, "label": "Division I A"} plays one
## table with no knockouts (lower divisions, Olympic qualification groups).
func start(t: Dictionary, field: Array, year: int, user_nation: String = "", options: Dictionary = {}) -> Dictionary:
	var round_robin := String(options.get("format", "")) == "round_robin"
	var entries := field.duplicate() if round_robin else qualified(t, field)
	if entries.size() < (2 if round_robin else 4):
		return {}
	var nations: Array = []
	var seeds := {}
	var squads := {}
	for i in range(entries.size()):
		var nation := String(entries[i]["nation"])
		nations.append(nation)
		seeds[nation] = i
		var ids: Array = []
		for p in QuickSim.pick_game_roster(entries[i]["players"]):
			ids.append(int(p.id))
		squads[nation] = ids

	# Groups (snake seeding); a division plays as one table.
	var groups := [[], []]
	if round_robin:
		groups = [nations.duplicate()]
	else:
		for i in range(nations.size()):
			var g := i % 2 if (i / 2) % 2 == 0 else 1 - i % 2
			(groups[g] as Array).append(nations[i])
	var standings: Array = []
	for g in range(groups.size()):
		standings.append({})
	for g in range(groups.size()):
		for n in groups[g]:
			standings[g][n] = {"gp": 0, "w": 0, "otw": 0, "otl": 0, "l": 0, "gf": 0, "ga": 0, "pts": 0}

	# Group games, a round per day (circle method) so every team plays once a day.
	var games: Array = []
	var group_days := 0
	for g in range(groups.size()):
		var rounds := _round_robin(groups[g])
		group_days = maxi(group_days, rounds.size())
		for d in range(rounds.size()):
			for pair in rounds[d]:
				games.append(_new_game(d, "group", String(pair[0]), String(pair[1]), g))
	return {
		"id": String(t["id"]), "name": String(t["name"]), "year": year, "month": int(t["month"]),
		"max_age": int(t["max_age"]), "weight": float(t["weight"]), "user_nation": user_nation,
		"nations": nations, "seeds": seeds, "groups": groups, "squads": squads, "standings": standings,
		"games": games, "stage": "group", "next_day": group_days, "stats": {}, "awards": [],
		"medals": [], "finished": false, "user_started": false, "meetings": [],
		"coaches": coach_map.duplicate(),
		"format": "round_robin" if round_robin else "", "division": String(options.get("division", "")),
		"label": String(options.get("label", ""))
	}


## Every pairing once; rounds of games where nobody plays twice.
func _round_robin(teams_in: Array) -> Array:
	var teams := teams_in.duplicate()
	if teams.size() % 2 == 1:
		teams.append("")
	var n := teams.size()
	var rounds: Array = []
	for r in range(n - 1):
		var pairs: Array = []
		for i in range(n / 2):
			var a := String(teams[i])
			var b := String(teams[n - 1 - i])
			if a != "" and b != "":
				pairs.append([a, b] if (r + i) % 2 == 0 else [b, a])
		rounds.append(pairs)
		# Rotate everyone but the first team.
		var last = teams.pop_back()
		teams.insert(1, last)
	return rounds


func _new_game(day: int, stage: String, home: String, away: String, group: int = -1) -> Dictionary:
	return {"day": day, "stage": stage, "group": group, "home": home, "away": away, "played": false,
		"hg": 0, "ag": 0, "final_type": "", "winner": "", "loser": ""}


## Squad for a nation, as Player objects.
func squad(state: Dictionary, nation: String, lookup: Dictionary) -> Array:
	var out: Array = []
	for pid in state["squads"].get(nation, []):
		var p = lookup.get(int(pid))
		if p != null:
			out.append(p)
	return out


## The managed nation's squad can change until its first game. Returns an error or "".
func set_user_squad(state: Dictionary, ids: Array, lookup: Dictionary) -> String:
	if bool(state.get("user_started", false)):
		return "The squad is locked once the tournament starts."
	if ids.size() < SQUAD_MIN or ids.size() > SQUAD_MAX:
		return "Pick between %d and %d players." % [SQUAD_MIN, SQUAD_MAX]
	var goalies := 0
	for pid in ids:
		var p = lookup.get(int(pid))
		if p != null and String(p.position) == "G":
			goalies += 1
	if goalies < SQUAD_MIN_GOALIES:
		return "You need at least %d goalies." % SQUAD_MIN_GOALIES
	var clean: Array = []
	for pid in ids:
		clean.append(int(pid))
	state["squads"][String(state["user_nation"])] = clean
	# New squad, new lines.
	state.erase("user_lines")
	return ""


# ======================================================================= progress

func is_complete(state: Dictionary) -> bool:
	return current_day(state) < 0


## The earliest day with an unplayed game, or -1 when every game is played.
func current_day(state: Dictionary) -> int:
	var day := -1
	for g in state["games"]:
		if not bool(g["played"]) and (day < 0 or int(g["day"]) < day):
			day = int(g["day"])
	return day


## Index of the nation's unplayed game on the current day, or -1.
func user_game_index(state: Dictionary, nation: String) -> int:
	if nation == "":
		return -1
	var day := current_day(state)
	var games: Array = state["games"]
	for i in range(games.size()):
		var g: Dictionary = games[i]
		if int(g["day"]) == day and not bool(g["played"]) and (String(g["home"]) == nation or String(g["away"]) == nation):
			return i
	return -1


## Is the nation still playing (an unplayed game now, or the group stage still running)?
func nation_alive(state: Dictionary, nation: String) -> bool:
	if is_complete(state):
		return false
	for g in state["games"]:
		if not bool(g["played"]) and (String(g["home"]) == nation or String(g["away"]) == nation):
			return true
	return false


## The two lineups' dressed players for a game: [home_players, away_players].
func game_rosters(state: Dictionary, gi: int, lookup: Dictionary) -> Array:
	var g: Dictionary = state["games"][gi]
	return [lineup_players(lineup_for(state, String(g["home"]), lookup)),
		lineup_players(lineup_for(state, String(g["away"]), lookup))]


## Options to pass the match engine for a game (with both lineups when lookup is given).
func game_options(state: Dictionary, gi: int, lookup: Dictionary = {}) -> Dictionary:
	var g: Dictionary = state["games"][gi]
	var knockout := String(g["stage"]) != "group"
	var opts := {"overtime": "playoff" if knockout else "shootout", "big_game": true, "feed": true}
	# Rivalry heat with your opponent: heated games see more fights.
	var user := String(state.get("user_nation", ""))
	var heat: Dictionary = state.get("heat", {})
	if user == String(g["home"]):
		opts["rivalry_heat"] = float(heat.get(String(g["away"]), 0.0))
	elif user == String(g["away"]):
		opts["rivalry_heat"] = float(heat.get(String(g["home"]), 0.0))
	# Head coaches (an interim coach for anyone without one).
	var coaches: Dictionary = state.get("coaches", {})
	opts["home_coach"] = coaches.get(String(g["home"]), {})
	opts["away_coach"] = coaches.get(String(g["away"]), {})
	if not lookup.is_empty():
		opts["home_lineup"] = lineup_for(state, String(g["home"]), lookup)
		opts["away_lineup"] = lineup_for(state, String(g["away"]), lookup)
	return opts


## A nation's lineup: the manager's own lines for the managed nation, else the best 20.
func lineup_for(state: Dictionary, nation: String, lookup: Dictionary) -> Dictionary:
	if nation == String(state.get("user_nation", "")):
		var own := _user_lineup(state, lookup)
		if not own.is_empty():
			return own
	return MatchEngine.auto_lineup(QuickSim.pick_game_roster(squad(state, nation, lookup)))


static func lineup_players(lineup: Dictionary) -> Array:
	var out: Array = []
	for key in ["lines", "pairs"]:
		for g in lineup.get(key, []):
			for p in g:
				if p != null and not out.has(p):
					out.append(p)
	for p in lineup.get("goalies", []):
		if p != null and not out.has(p):
			out.append(p)
	return out


## The manager's lines as ids: {"lines": [[LW, C, RW] x4], "pairs": [[LD, RD] x3], "goalies": [starter, backup]}.
## Made from the automatic lineup the first time.
func user_lines(state: Dictionary, lookup: Dictionary) -> Dictionary:
	var stored: Dictionary = state.get("user_lines", {})
	if not stored.is_empty():
		return stored
	return auto_user_lines(state, lookup)


func auto_user_lines(state: Dictionary, lookup: Dictionary) -> Dictionary:
	var auto := MatchEngine.auto_lineup(QuickSim.pick_game_roster(squad(state, String(state.get("user_nation", "")), lookup)))
	var out := {"lines": [], "pairs": [], "goalies": []}
	for i in range(4):
		var ids: Array = []
		var line: Array = auto["lines"][i] if i < (auto["lines"] as Array).size() else []
		for p in line:
			ids.append(int(p.id))
		while ids.size() < 3:
			ids.append(-1)
		out["lines"].append(ids)
	for i in range(3):
		var ids: Array = []
		var pair: Array = auto["pairs"][i] if i < (auto["pairs"] as Array).size() else []
		for p in pair:
			ids.append(int(p.id))
		while ids.size() < 2:
			ids.append(-1)
		out["pairs"].append(ids)
	for p in auto.get("goalies", []):
		out["goalies"].append(int(p.id))
	while (out["goalies"] as Array).size() < 2:
		out["goalies"].append(-1)
	state["user_lines"] = out
	return out


## Puts a player in a slot ("lines", line, spot) and swaps whoever was there into his old spot.
func assign_user_slot(state: Dictionary, lookup: Dictionary, kind: String, row: int, spot: int, pid: int) -> void:
	var lines := user_lines(state, lookup)
	var target: Array = lines[kind] if kind == "goalies" else lines[kind][row]
	var index := spot if kind != "goalies" else row
	var previous := int(target[index])
	# Where was the incoming player?
	for k in ["lines", "pairs"]:
		for g in lines[k]:
			var list: Array = g
			for i in range(list.size()):
				if int(list[i]) == pid:
					list[i] = previous
	var gl: Array = lines["goalies"]
	for i in range(gl.size()):
		if int(gl[i]) == pid:
			gl[i] = previous
	target[index] = pid
	state["user_lines"] = lines


func _user_lineup(state: Dictionary, lookup: Dictionary) -> Dictionary:
	var stored: Dictionary = state.get("user_lines", {})
	if stored.is_empty():
		return {}
	var in_squad := {}
	for pid in state["squads"].get(String(state.get("user_nation", "")), []):
		in_squad[int(pid)] = true
	var lineup := {"lines": [], "pairs": [], "goalies": []}
	for key in ["lines", "pairs"]:
		for g in stored.get(key, []):
			var group: Array = []
			for pid in g:
				if in_squad.has(int(pid)) and lookup.has(int(pid)):
					group.append(lookup[int(pid)])
			lineup[key].append(group)
	for pid in stored.get("goalies", []):
		if in_squad.has(int(pid)) and lookup.has(int(pid)):
			lineup["goalies"].append(lookup[int(pid)])
	if (lineup["goalies"] as Array).is_empty():
		return {}
	lineup["pp_units"] = MatchEngine._build_special_units(lineup, true)
	lineup["pk_units"] = MatchEngine._build_special_units(lineup, false)
	return lineup


## Quick-sims every unplayed game on the current day except the skipped nation's.
func sim_day(state: Dictionary, lookup: Dictionary, skip_nation: String = "") -> void:
	var day := current_day(state)
	if day < 0:
		return
	var games: Array = state["games"]
	for i in range(games.size()):
		var g: Dictionary = games[i]
		if int(g["day"]) != day or bool(g["played"]):
			continue
		if skip_nation != "" and (String(g["home"]) == skip_nation or String(g["away"]) == skip_nation):
			continue
		sim_game(state, i, lookup)
	_advance_stage(state)


func sim_game(state: Dictionary, gi: int, lookup: Dictionary) -> Dictionary:
	var rosters := game_rosters(state, gi, lookup)
	var g: Dictionary = state["games"][gi]
	var opts := game_options(state, gi, lookup)
	opts["feed"] = String(g["stage"]) != "group"   # knockouts keep the goal log for OT heroes
	var m := _sim.play(String(g["home"]), rosters[0], String(g["away"]), rosters[1], opts)
	record(state, gi, m, lookup)
	return m


## Stores a finished match (quick-simmed or played in the match screen).
func record(state: Dictionary, gi: int, m: Dictionary, lookup: Dictionary) -> void:
	var g: Dictionary = state["games"][gi]
	if bool(g["played"]):
		return
	var user := String(state.get("user_nation", ""))
	if user != "" and (String(g["home"]) == user or String(g["away"]) == user):
		state["user_started"] = true
	var hg := int(m["sim"]["score"]["home"])
	var ag := int(m["sim"]["score"]["away"])
	var final_type := String(m["final_type"])
	var home_won := hg > ag
	g["played"] = true
	g["hg"] = hg
	g["ag"] = ag
	g["final_type"] = final_type
	g["winner"] = String(g["home"]) if home_won else String(g["away"])
	g["loser"] = String(g["away"]) if home_won else String(g["home"])
	var seeds: Dictionary = state["seeds"]
	if not state.has("meetings"):
		state["meetings"] = []
	(state["meetings"] as Array).append({"home": String(g["home"]), "away": String(g["away"]), "hg": hg, "ag": ag,
		"ot": final_type != "REG", "stage": String(g["stage"]), "fights": int(m.get("fights", 0)),
		"upset": int(seeds.get(String(g["winner"]), 0)) > int(seeds.get(String(g["loser"]), 0)) + 1})

	# Player stats for the tournament.
	var stats: Dictionary = state["stats"]
	for pid in m["player_stats"].keys():
		var line: Dictionary = m["player_stats"][pid]
		var key := str(int(pid))
		var total: Dictionary = stats.get(key, {"g": 0, "a": 0, "sa": 0, "sv": 0, "gp": 0})
		for k in ["g", "a", "sa", "sv"]:
			total[k] = int(total[k]) + int(line.get(k, 0))
		total["gp"] = int(total["gp"]) + 1
		stats[key] = total
		# International record: caps and points; a senior tournament ties him to this nation.
		var p = lookup.get(int(pid))
		if p != null:
			p.caps = int(p.caps) + 1
			p.intl_goals = int(p.intl_goals) + int(line.get("g", 0))
			p.intl_points = int(p.intl_points) + int(line.get("g", 0)) + int(line.get("a", 0))
			if int(state.get("max_age", 99)) >= 99 and not p.national_locked:
				var side_nation := String(g["home"]) if String(line.get("side", "home")) == "home" else String(g["away"])
				p.national_locked = true
				p.represents = "" if side_nation == String(p.nation) else side_nation

	# Teammates remember every national team game they play together.
	var sides := {"home": [], "away": []}
	for pid in m["player_stats"].keys():
		var side := String(m["player_stats"][pid].get("side", "home"))
		var mate = lookup.get(int(pid))
		if mate != null and sides.has(side):
			(sides[side] as Array).append(mate)
	for side in sides.keys():
		var list: Array = sides[side]
		for i in range(list.size()):
			for j in range(list.size()):
				if i != j:
					list[i].add_intl_games(int(list[j].id), 1, int(state.get("year", 2026)))

	if String(g["stage"]) == "group":
		var table: Dictionary = state["standings"][int(g["group"])]
		_add_result(table, String(g["home"]), hg, ag, final_type)
		_add_result(table, String(g["away"]), ag, hg, final_type)
	else:
		_knockout_awards(state, g, m, lookup)


func _add_result(table: Dictionary, nation: String, gf: int, ga: int, final_type: String) -> void:
	var row: Dictionary = table[nation]
	row["gp"] = int(row["gp"]) + 1
	row["gf"] = int(row["gf"]) + gf
	row["ga"] = int(row["ga"]) + ga
	var won := gf > ga
	var col := ""
	if final_type == "REG":
		col = "w" if won else "l"
		row["pts"] = int(row["pts"]) + (3 if won else 0)
	else:
		col = "otw" if won else "otl"
		row["pts"] = int(row["pts"]) + (2 if won else 1)
	row[col] = int(row[col]) + 1


## When a stage is finished, draw the next one.
func _advance_stage(state: Dictionary) -> void:
	var stage := String(state["stage"])
	for g in state["games"]:
		if String(g["stage"]) == stage and not bool(g["played"]):
			return
	var day := int(state["next_day"])
	var games: Array = state["games"]
	if String(state.get("format", "")) == "round_robin":
		state["stage"] = "done"
		return
	match stage:
		"group":
			var a := standings_order(state, 0)
			var b := standings_order(state, 1)
			if a.size() >= 4 and b.size() >= 4:
				# A1-B4 and B2-A3 meet in one semi; B1-A4 and A2-B3 in the other.
				for pair in [[a[0], b[3]], [b[1], a[2]], [b[0], a[3]], [a[1], b[2]]]:
					games.append(_new_game(day, "qf", String(pair[0]), String(pair[1])))
				state["stage"] = "qf"
			else:
				games.append(_new_game(day, "sf", String(a[0]), String(b[1])))
				games.append(_new_game(day, "sf", String(b[0]), String(a[1])))
				state["stage"] = "sf"
		"qf":
			var w := _winners(state, "qf")
			games.append(_new_game(day, "sf", String(w[0]), String(w[1])))
			games.append(_new_game(day, "sf", String(w[2]), String(w[3])))
			state["stage"] = "sf"
		"sf":
			var sf := _stage_games(state, "sf")
			games.append(_new_game(day, "bronze", String(sf[0]["loser"]), String(sf[1]["loser"])))
			games.append(_new_game(day + 1, "final", String(sf[0]["winner"]), String(sf[1]["winner"])))
			state["stage"] = "medals"
			day += 1
		_:
			return
	state["next_day"] = day + 1


func _stage_games(state: Dictionary, stage: String) -> Array:
	var out: Array = []
	for g in state["games"]:
		if String(g["stage"]) == stage:
			out.append(g)
	return out


func _winners(state: Dictionary, stage: String) -> Array:
	var out: Array = []
	for g in _stage_games(state, stage):
		out.append(String(g["winner"]))
	return out


## Group table order: points, goal difference, goals for, then seeding.
func standings_order(state: Dictionary, group: int) -> Array:
	var table: Dictionary = state["standings"][group]
	var seeds: Dictionary = state["seeds"]
	var teams: Array = table.keys()
	teams.sort_custom(func(x, y) -> bool:
		var rx: Dictionary = table[x]
		var ry: Dictionary = table[y]
		if int(rx["pts"]) != int(ry["pts"]):
			return int(rx["pts"]) > int(ry["pts"])
		var dx := int(rx["gf"]) - int(rx["ga"])
		var dy := int(ry["gf"]) - int(ry["ga"])
		if dx != dy:
			return dx > dy
		if int(rx["gf"]) != int(ry["gf"]):
			return int(rx["gf"]) > int(ry["gf"])
		return int(seeds.get(x, 0)) < int(seeds.get(y, 0)))
	return teams


static func stage_name(stage: String) -> String:
	return String(STAGE_NAMES.get(stage, stage.capitalize()))


# ======================================================================= awards

## Knockout game: heroes of the winners can turn Clutch, goats of the losers Shrink.
## Upsets make both more likely.
func _knockout_awards(state: Dictionary, g: Dictionary, m: Dictionary, lookup: Dictionary) -> void:
	var seeds: Dictionary = state["seeds"]
	var winner := String(g["winner"])
	var loser := String(g["loser"])
	var win_side := "home" if winner == String(g["home"]) else "away"
	var upset := int(seeds.get(winner, 0)) > int(seeds.get(loser, 0))
	var mult := float(state["weight"]) * (1.4 if upset else 1.0)
	var overtime := String(g["final_type"]) != "REG"
	# Hero: a 3+ point night or a 95%+ goalie; goat: a leaky goalie, 4+ PIM or -3.
	for pid in m["player_stats"].keys():
		var line: Dictionary = m["player_stats"][pid]
		var p = lookup.get(int(pid))
		if p == null:
			continue
		var won := String(line["side"]) == win_side
		var pts := int(line["g"]) + int(line["a"])
		var sa := int(line["sa"])
		var sv_pct := float(line["sv"]) / float(sa) if sa > 0 else 0.0
		if won:
			var hero := pts >= 3 or (String(line["position"]) == "G" and sa >= 25 and sv_pct >= 0.95)
			if hero and _rng.randf() < HERO_CLUTCH * mult:
				_give(p, "clutch", "starred in a knockout win over %s" % loser, state)
		else:
			var goat := String(line["position"]) == "G" and sa >= 15 and sv_pct < 0.85
			goat = goat or (int(line["pim"]) >= 4) or (String(line["position"]) != "G" and int(line["pm"]) <= -3)
			if goat and _rng.randf() < GOAT_SHRINKS * mult:
				_give(p, "choker", "came up small in a knockout loss to %s" % winner, state)
	# Overtime winner.
	var goals: Array = m.get("goals", [])
	if overtime and not goals.is_empty():
		var last: Dictionary = goals[goals.size() - 1]
		var scorer_name := String(last.get("scorer", ""))
		for p in squad(state, winner, lookup):
			if p.get_full_name() == scorer_name:
				if _rng.randf() < HERO_CLUTCH * 1.5 * mult:
					_give(p, "clutch", "scored the overtime winner against %s" % loser, state)
				break


## Medals, stars of the tournament and the report for the news. Awards are given once.
func finish(state: Dictionary, lookup: Dictionary) -> Dictionary:
	var report := {"id": String(state["id"]), "name": String(state["name"]), "year": int(state["year"]),
		"medals": [], "awards": state["awards"], "games": 0, "user_nation": String(state.get("user_nation", ""))}
	for g in state["games"]:
		if bool(g["played"]):
			report["games"] = int(report["games"]) + 1
	report["meetings"] = state.get("meetings", [])
	if String(state.get("format", "")) == "round_robin":
		report["order"] = standings_order(state, 0)
		report["division"] = String(state.get("division", ""))
		report["label"] = String(state.get("label", ""))
		if String(state.get("user_nation", "")) != "":
			report["user_finish"] = finishing_place(state, String(state["user_nation"]))
		if not bool(state.get("finished", false)) and is_complete(state):
			state["finished"] = true
		return report
	var gold_game := _stage_games(state, "final")
	var bronze_game := _stage_games(state, "bronze")
	if gold_game.is_empty() or bronze_game.is_empty() or not bool(gold_game[0]["played"]):
		return report
	var fg: Dictionary = gold_game[0]
	report["medals"] = [String(fg["winner"]), String(fg["loser"]), String(bronze_game[0]["winner"])]
	report["final_score"] = "%s %d, %s %d%s" % [String(fg["home"]), int(fg["hg"]), String(fg["away"]), int(fg["ag"]),
		"" if String(fg["final_type"]) == "REG" else " (OT)"]
	report["order"] = final_order(state)
	var user := String(state.get("user_nation", ""))
	if user != "":
		report["user_finish"] = finishing_place(state, user)
	if bool(state.get("finished", false)):
		return report
	state["finished"] = true
	var weight := float(state["weight"])

	for place in range(3):
		var nation := String(report["medals"][place])
		var chance := (GOLD_BATTLE_TESTED if place == 0 else MEDAL_BATTLE_TESTED) * weight
		for p in squad(state, nation, lookup):
			(p.intl_medals as Array).append("%d %s %s" % [int(state["year"]), String(state["name"]), ["gold", "silver", "bronze"][place]])
			if _rng.randf() < chance:
				_give(p, "battle_tested", "won %s" % ["gold", "silver", "bronze"][place], state)

	# Stars of the tournament: top scorer and best goalie.
	var leaders := scoring_leaders(state, lookup, 1)
	if not leaders.is_empty():
		var top: Dictionary = leaders[0]
		var top_scorer = top["player"]
		report["top_scorer"] = "%s (%s), %d points" % [top_scorer.get_full_name(), top_scorer.sporting_nation(), int(top["pts"])]
		if _rng.randf() < STAR_CLUTCH * weight:
			_give(top_scorer, "clutch", "led the tournament in scoring", state)
	var best_goalie = null
	var best_sv := 0.0
	for key in state["stats"].keys():
		var st: Dictionary = state["stats"][key]
		var p = lookup.get(int(key))
		if p == null or String(p.position) != "G" or int(st.get("sa", 0)) < 60:
			continue
		var sv := float(st.get("sv", 0)) / float(st.get("sa", 1))
		if sv > best_sv:
			best_sv = sv
			best_goalie = p
	if best_goalie != null:
		report["best_goalie"] = "%s (%s), %.3f" % [best_goalie.get_full_name(), best_goalie.sporting_nation(), best_sv]
		if _rng.randf() < STAR_CLUTCH * weight:
			_give(best_goalie, "clutch", "was the tournament's best goalie", state)
	report["awards"] = state["awards"]
	return report


## Every team's final place: medals, 4th, then quarter-final losers, then by group
## position (5th in each group, then 6th...), points and goal difference.
func final_order(state: Dictionary) -> Array:
	var out: Array = []
	for stage in ["final", "bronze"]:
		var games := _stage_games(state, stage)
		if not games.is_empty() and bool(games[0]["played"]):
			out.append(String(games[0]["winner"]))
			out.append(String(games[0]["loser"]))
	var group_pos := {}
	var group_row := {}
	for g in range(state["standings"].size()):
		var order := standings_order(state, g)
		for i in range(order.size()):
			group_pos[String(order[i])] = i
			group_row[String(order[i])] = state["standings"][g][order[i]]
	var by_group := func(a, b) -> bool:
		if int(group_pos.get(a, 99)) != int(group_pos.get(b, 99)):
			return int(group_pos.get(a, 99)) < int(group_pos.get(b, 99))
		var ra: Dictionary = group_row.get(a, {})
		var rb: Dictionary = group_row.get(b, {})
		if int(ra.get("pts", 0)) != int(rb.get("pts", 0)):
			return int(ra.get("pts", 0)) > int(rb.get("pts", 0))
		return int(ra.get("gf", 0)) - int(ra.get("ga", 0)) > int(rb.get("gf", 0)) - int(rb.get("ga", 0))
	for stage in ["sf", "qf"]:
		var losers: Array = []
		for g in _stage_games(state, stage):
			if bool(g["played"]) and not out.has(String(g["loser"])):
				losers.append(String(g["loser"]))
		losers.sort_custom(by_group)
		out.append_array(losers)
	var rest: Array = []
	for n in state["nations"]:
		if not out.has(String(n)):
			rest.append(String(n))
	rest.sort_custom(by_group)
	out.append_array(rest)
	return out


## Where a nation finished: "Gold", "Silver", "Bronze", "4th", "Quarter-finals" or "Group stage"
## (a division: "1st of 6").
func finishing_place(state: Dictionary, nation: String) -> String:
	if String(state.get("format", "")) == "round_robin":
		var order := standings_order(state, 0)
		var place := order.find(nation) + 1
		var suffix := "th"
		if place % 100 < 11 or place % 100 > 13:
			suffix = String({1: "st", 2: "nd", 3: "rd"}.get(place % 10, "th"))
		return "%d%s of %d" % [place, suffix, order.size()]
	for g in _stage_games(state, "final"):
		if bool(g["played"]):
			if String(g["winner"]) == nation:
				return "Gold"
			if String(g["loser"]) == nation:
				return "Silver"
	for g in _stage_games(state, "bronze"):
		if bool(g["played"]):
			if String(g["winner"]) == nation:
				return "Bronze"
			if String(g["loser"]) == nation:
				return "4th"
	for g in _stage_games(state, "qf"):
		if String(g["loser"]) == nation:
			return "Quarter-finals"
	return "Group stage"


## Top point scorers: [{player, g, a, pts, gp}], best first. Optionally one nation's.
func scoring_leaders(state: Dictionary, lookup: Dictionary, count: int = 10, nation: String = "") -> Array:
	var rows: Array = []
	for key in state["stats"].keys():
		var p = lookup.get(int(key))
		if p == null or String(p.position) == "G":
			continue
		if nation != "" and p.sporting_nation() != nation:
			continue
		var st: Dictionary = state["stats"][key]
		rows.append({"player": p, "g": int(st.get("g", 0)), "a": int(st.get("a", 0)),
			"pts": int(st.get("g", 0)) + int(st.get("a", 0)), "gp": int(st.get("gp", 0))})
	rows.sort_custom(func(x, y) -> bool:
		if int(x["pts"]) != int(y["pts"]):
			return int(x["pts"]) > int(y["pts"])
		return int(x["g"]) > int(y["g"]))
	return rows.slice(0, mini(count, rows.size()))


func _give(p, trait_id: String, reason: String, state: Dictionary) -> void:
	var group := String(CharacterTraits.get_definition(trait_id).get("group", ""))
	var replaced := ""
	if group != "":
		for t in p.character_traits:
			if String(CharacterTraits.get_definition(String(t)).get("group", "")) == group:
				replaced = String(CharacterTraits.get_definition(String(t)).get("name", ""))
	if CharacterTraits.award(p, trait_id):
		(state["awards"] as Array).append({"player_id": int(p.id), "player": p.get_full_name(), "nation": p.sporting_nation(),
			"trait": String(CharacterTraits.get_definition(trait_id).get("name", trait_id)), "reason": reason,
			"replaced": replaced})
