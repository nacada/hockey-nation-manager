class_name HistoryBook
extends RefCounted
## The record book: player stats from every league game, and at each season's
## end the archive, records and all-time leaders per league and per team.
##
## Games are results only, so the goals are handed out to the dressed players
## by ice time and skill (top-line forwards score most, defencemen set up more
## than they score). Watched games use the real match-engine stats instead.
##
## State lives in world_state["history_book"] (saved):
##   season:  {league_id: {team_key: {pid: line}}}   this season so far
##            line = {gp, g, a, gg (goalie games), w, ga, sa}
##   leagues: {league_id: book}  /  teams: {team_key: book}
##     book = {name, seasons: [...] (leagues) or log: [...] (teams), titles,
##             records: {category: [entry...]}  best single seasons, top 5
##             leaders: {category: [entry...]}  all-time, top 10
##             careers: {pid: totals}}           totals of current players (and leaders)
##   entry = {value, pid, name, nation, team, year}
## Players also get their real season line in their own career history.

const PLAYER_RECORDS := ["points", "goals", "assists", "wins", "sv_pct"]
const TEAM_RECORDS := ["team_points", "team_wins", "team_gf", "team_fewest_ga"]
const LEADERS := ["points", "goals", "assists", "gp", "wins"]
const CATEGORY_NAMES := {"points": "Points", "goals": "Goals", "assists": "Assists", "wins": "Goalie wins",
	"sv_pct": "Save %", "gp": "Games played", "team_points": "Team points", "team_wins": "Team wins",
	"team_gf": "Goals for", "team_fewest_ga": "Fewest goals against"}
const RECORD_DEPTH := 5
const LEADER_DEPTH := 10
const STARTER_SHARE := 0.78


static func data(world: Dictionary) -> Dictionary:
	var d: Dictionary = world.get("history_book", {})
	if d.is_empty():
		d = {"season": {}, "leagues": {}, "teams": {}}
		world["history_book"] = d
	return d


static func season_label(sy: int) -> String:
	return "%d-%02d" % [sy, (sy + 1) % 100]


# ======================================================================= during the season

## Who dresses for each team this month and how likely each one is to score or
## set up a goal: {team_key: {sk: [[pid, goal_w, assist_w]], gw, aw, goalies: [pid...]}}.
static func team_lines(registry: Dictionary, pool: Array) -> Dictionary:
	var by_sim := {}
	for t in registry.get("teams", {}).values():
		by_sim[LeagueSystem.sim_key(t)] = String(t["key"])
	var groups := {}
	for p in pool:
		if String(p.current_team_name) == "":
			continue
		var key := String(by_sim.get("%s|%s" % [String(p.current_league_id), String(p.current_team_name)], ""))
		if key == "":
			continue
		if not groups.has(key):
			groups[key] = {"F": [], "D": [], "G": []}
		(groups[key][LeagueSystem._group(p)] as Array).append(p)
	var out := {}
	var by_ability := func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability)
	for key in groups.keys():
		var g: Dictionary = groups[key]
		var sk: Array = []
		var gw := 0.0
		var aw := 0.0
		for group in ["F", "D"]:
			var list: Array = g[group]
			list.sort_custom(by_ability)
			var dressed := 12 if group == "F" else 6
			for i in range(mini(dressed, list.size())):
				# Top line and top pair also get the power play (+25% ice).
				var ice: float = [1.25, 0.8, 0.6, 0.4][i / 3] if group == "F" else [1.25, 0.8, 0.6][i / 2]
				var skill := maxf(5.0, float(list[i].current_ability) - 20.0) / 40.0
				# Stars stand out: skill counts a lot for goals, a bit less for assists.
				var w_goal := ice * (1.0 if group == "F" else 0.3) * pow(skill, 3.0)
				var w_assist := ice * (1.0 if group == "F" else 0.75) * pow(skill, 2.2)
				sk.append([str(int(list[i].id)), w_goal, w_assist])
				gw += w_goal
				aw += w_assist
			# Empty spots are local amateurs: they score too, but aren't tracked.
			var missing := dressed - mini(dressed, list.size())
			var amateur := pow(12.0 / 40.0, 3.0) * 0.5 * missing
			gw += amateur
			aw += amateur
		var goalies: Array = g["G"]
		goalies.sort_custom(by_ability)
		var gl: Array = []
		for i in range(mini(2, goalies.size())):
			gl.append(str(int(goalies[i].id)))
		out[key] = {"sk": sk, "gw": gw, "aw": aw, "goalies": gl}
	return out


## Hands out a simmed game's goals to the players.
static func credit_game(world: Dictionary, league_id: String, hk: String, ak: String, hs: int, as_: int,
		lines: Dictionary, rng: RandomNumberGenerator) -> void:
	var season: Dictionary = data(world)["season"]
	if not season.has(league_id):
		season[league_id] = {}
	for side in [[hk, hs, as_], [ak, as_, hs]]:
		var key := String(side[0])
		var line: Dictionary = lines.get(key, {})
		if line.is_empty():
			continue
		if not season[league_id].has(key):
			season[league_id][key] = {}
		var team: Dictionary = season[league_id][key]
		for s in line["sk"]:
			_bump(team, String(s[0]), "gp", 1)
		for n in range(int(side[1])):
			var scorer := _pick(line["sk"], 1, float(line["gw"]), rng, "")
			if scorer != "":
				_bump(team, scorer, "g", 1)
			var helpers := 2 if rng.randf() < 0.65 else (1 if rng.randf() < 0.8 else 0)
			var first := ""
			for h in range(helpers):
				var helper := _pick(line["sk"], 2, float(line["aw"]), rng, scorer if h == 0 else first)
				if helper != "" and helper != scorer:
					_bump(team, helper, "a", 1)
					first = helper
		var goalies: Array = line["goalies"]
		if not goalies.is_empty():
			var g := String(goalies[0]) if goalies.size() == 1 or rng.randf() < STARTER_SHARE else String(goalies[1])
			_bump(team, g, "gg", 1)
			_bump(team, g, "ga", int(side[2]))
			_bump(team, g, "sa", int(side[2]) + maxi(8, int(round(rng.randfn(25.0, 4.5)))))
			if int(side[1]) > int(side[2]):
				_bump(team, g, "w", 1)


## A watched game: the real stats from the match engine.
static func credit_watched(world: Dictionary, league_id: String, hk: String, ak: String, m: Dictionary) -> void:
	var season: Dictionary = data(world)["season"]
	if not season.has(league_id):
		season[league_id] = {}
	var home_won := int(m["sim"]["score"]["home"]) > int(m["sim"]["score"]["away"])
	for pid in m.get("player_stats", {}).keys():
		var st: Dictionary = m["player_stats"][pid]
		var home := String(st.get("side", "home")) == "home"
		var key := hk if home else ak
		if not season[league_id].has(key):
			season[league_id][key] = {}
		var team: Dictionary = season[league_id][key]
		var id := str(int(pid))
		if String(st.get("position", "")) == "G":
			if int(st.get("sa", 0)) > 0 or float(st.get("toi", 0.0)) > 0.0:
				_bump(team, id, "gg", 1)
				_bump(team, id, "ga", int(st.get("ga", 0)))
				_bump(team, id, "sa", int(st.get("sa", 0)))
				if String(st.get("decision", "")) == "W" or (String(st.get("decision", "")) == "" and home == home_won):
					_bump(team, id, "w", 1)
			continue
		_bump(team, id, "gp", 1)
		_bump(team, id, "g", int(st.get("g", 0)))
		_bump(team, id, "a", int(st.get("a", 0)))


static func _bump(team: Dictionary, pid: String, field: String, n: int) -> void:
	if not team.has(pid):
		team[pid] = {"gp": 0, "g": 0, "a": 0, "gg": 0, "w": 0, "ga": 0, "sa": 0}
	team[pid][field] = int(team[pid][field]) + n


## Weighted pick of a skater (index 1 = goal weight, 2 = assist weight). "" = an amateur.
static func _pick(sk: Array, index: int, total: float, rng: RandomNumberGenerator, skip: String) -> String:
	var r := rng.randf() * total
	for s in sk:
		if String(s[0]) == skip:
			continue
		r -= float(s[index])
		if r <= 0.0:
			return String(s[0])
	return ""


# ======================================================================= the season's end

## Called right after a league's playoffs: archives the season and updates the
## records, leaders and titles of the league and its teams.
static func close_season(world: Dictionary, ctx: Dictionary, league_id: String, s: Dictionary) -> void:
	var d := data(world)
	var registry: Dictionary = ctx["registry"]
	var info: Dictionary = ctx["info"].call(league_id)
	var league_name := String(info.get("name", league_id))
	var label := season_label(int(s["year"]))
	var players := {}
	for p in ctx["pool"]:
		players[str(int(p.id))] = p
	var lb := _book(d["leagues"], league_id, league_name, true)
	lb["name"] = league_name
	var order := LeagueSystem.standings_order(s)
	var reached := _playoff_reach(s)
	var games := int(s.get("rounds_total", 40))

	# Teams: the season log, titles and team records.
	var table: Array = []
	for i in range(order.size()):
		var key := String(order[i])
		var row: Dictionary = s["standings"][key]
		var name := VenueRegistry.team_name(registry, key)
		var finish := String(reached.get(key, "Missed playoffs"))
		table.append([name, int(row["gp"]), int(row["w"]), int(row["l"]), int(row["otl"]), int(row["pts"]),
			int(row["gf"]), int(row["ga"]), finish, key])
		var tb := _book(d["teams"], key, name)
		tb["name"] = name
		(tb["log"] as Array).append({"year": label, "league": league_name, "pos": i + 1, "of": order.size(),
			"gp": int(row["gp"]), "w": int(row["w"]), "l": int(row["l"]), "otl": int(row["otl"]), "pts": int(row["pts"]),
			"gf": int(row["gf"]), "ga": int(row["ga"]), "playoffs": finish})
		if finish == "Champions":
			(tb["titles"] as Array).append("%s %s" % [label, league_name])
			lb["titles"][key] = {"name": name, "n": int(lb["titles"].get(key, {}).get("n", 0)) + 1}
		var full := int(row["gp"]) >= int(games * 0.8)
		for book in [lb, tb]:
			_offer(book, "team_points", int(row["pts"]), "", name, "", name, label, false)
			_offer(book, "team_wins", int(row["w"]), "", name, "", name, label, false)
			_offer(book, "team_gf", int(row["gf"]), "", name, "", name, label, false)
			if full:
				_offer(book, "team_fewest_ga", int(row["ga"]), "", name, "", name, label, true)

	# Players: season lines per team, then summed over the league.
	var season: Dictionary = d["season"].get(league_id, {})
	var league_lines := {}
	var scorer := {}
	var goalie := {}
	for key in season.keys():
		var team_name := VenueRegistry.team_name(registry, String(key))
		var tb := _book(d["teams"], String(key), team_name)
		for pid in season[key].keys():
			var line: Dictionary = season[key][pid]
			var p = players.get(String(pid))
			var pname := String(p.get_full_name()) if p != null else String(tb["careers"].get(pid, {}).get("name", "Unknown"))
			var nation := String(p.nation) if p != null else ""
			var pos := String(p.position) if p != null else ""
			_add_career(tb, String(pid), line, pname, nation, pos)
			_offer_player(tb, String(pid), line, pname, nation, team_name, label, games)
			if not league_lines.has(pid):
				league_lines[pid] = {"gp": 0, "g": 0, "a": 0, "gg": 0, "w": 0, "ga": 0, "sa": 0, "team": team_name,
					"name": pname, "nation": nation, "pos": pos}
			for f in ["gp", "g", "a", "gg", "w", "ga", "sa"]:
				league_lines[pid][f] = int(league_lines[pid][f]) + int(line[f])
			league_lines[pid]["team"] = team_name
	# Before this season's lines go in: who had never played in this league (rookies).
	var prior: Dictionary = (lb["careers"] as Dictionary).duplicate()
	for pid in league_lines.keys():
		var line: Dictionary = league_lines[pid]
		_add_career(lb, String(pid), line, String(line["name"]), String(line["nation"]), String(line["pos"]))
		_offer_player(lb, String(pid), line, String(line["name"]), String(line["nation"]), String(line["team"]), label, games)
		var pts := int(line["g"]) + int(line["a"])
		if scorer.is_empty() or pts > int(scorer["value"]) or (pts == int(scorer["value"]) and int(line["g"]) > int(scorer["g"])):
			scorer = {"value": pts, "g": int(line["g"]), "name": String(line["name"]), "team": String(line["team"]), "pid": String(pid)}
		if int(line["gg"]) > 0 and (goalie.is_empty() or int(line["w"]) > int(goalie["value"])):
			goalie = {"value": int(line["w"]), "name": String(line["name"]), "team": String(line["team"]), "pid": String(pid),
				"sv": _sv(line)}
		# The player's own career history gets the real numbers.
		var p = players.get(String(pid))
		if p != null:
			_write_player_season(p, int(s["year"]), league_name, String(line["team"]), line)
	var honours := _season_awards(league_lines, prior, players, games)
	for a in honours["awards"]:
		var p = players.get(String(a["pid"]))
		if p != null:
			(p.awards as Array).append("%s %s %s" % [label, league_name, String(a["award"])])
	for a in honours["all_stars"]:
		var p = players.get(String(a["pid"]))
		if p != null:
			(p.awards as Array).append("%s %s All-Star" % [label, league_name])
	(lb["seasons"] as Array).append({"year": label, "champion": VenueRegistry.team_name(registry, String(s["champion"])),
		"runner_up": VenueRegistry.team_name(registry, String(s["runner_up"])),
		"first": String(table[0][0]) if not table.is_empty() else "", "scorer": scorer, "goalie": goalie, "table": table,
		"awards": honours["awards"], "all_stars": honours["all_stars"]})
	_refresh_leaders(lb)
	for key in season.keys():
		_refresh_leaders(d["teams"][String(key)])
	d["season"].erase(league_id)


## Leagues keep titles per team ({team_key: {name, n}}); teams keep a list of their titles.
## Season awards and the all-star team from the season's player lines.
## awards: [{award, pid, name, team, text}]  all_stars: [{pos, pid, name, team}]
static func _season_awards(lines: Dictionary, prior: Dictionary, players: Dictionary, games: int) -> Dictionary:
	var best := {}
	var qualified := maxi(5, games / 2)
	var by_pos := {"C": [], "LW": [], "RW": [], "D": [], "G": []}
	for pid in lines.keys():
		var l: Dictionary = lines[pid]
		var pts := int(l["g"]) + int(l["a"])
		var pos := String(l["pos"])
		var p = players.get(String(pid))
		var entry := {"pid": String(pid), "name": String(l["name"]), "team": String(l["team"])}
		if int(l["gg"]) > 0:
			if int(l["gg"]) < qualified:
				continue
			var sv := _sv(l)
			var gscore := float(l["w"]) * 2.2 + (sv - 0.9) * 300.0
			_keep(best, "Most Valuable Player", gscore, entry, "%d wins, %.3f" % [int(l["w"]), sv])
			_keep(best, "Best Goalie", sv, entry, "%.3f save %%, %d wins" % [sv, int(l["w"])])
			(by_pos["G"] as Array).append([sv, entry])
			continue
		_keep(best, "Most Valuable Player", float(pts) + float(l["g"]) * 0.3, entry, "%d points" % pts)
		if pos in ["LD", "RD"]:
			_keep(best, "Best Defenceman", float(pts), entry, "%d points" % pts)
			(by_pos["D"] as Array).append([float(pts), entry])
		elif by_pos.has(pos):
			(by_pos[pos] as Array).append([float(pts), entry])
		if not prior.has(pid) and p != null and int(p.age) <= 21:
			_keep(best, "Rookie of the Year", float(pts), entry, "%d points" % pts)
	var awards: Array = []
	for award in ["Most Valuable Player", "Best Goalie", "Best Defenceman", "Rookie of the Year"]:
		if best.has(award):
			var e: Dictionary = (best[award]["entry"] as Dictionary).duplicate()
			e["award"] = award
			e["text"] = String(best[award]["text"])
			awards.append(e)
	var all_stars: Array = []
	for pos in ["C", "LW", "RW", "D", "G"]:
		var list: Array = by_pos[pos]
		list.sort_custom(func(a, b) -> bool: return float(a[0]) > float(b[0]))
		for i in range(mini(2 if pos == "D" else 1, list.size())):
			var e: Dictionary = (list[i][1] as Dictionary).duplicate()
			e["pos"] = pos
			all_stars.append(e)
	return {"awards": awards, "all_stars": all_stars}


static func _keep(best: Dictionary, award: String, score: float, entry: Dictionary, text: String) -> void:
	if not best.has(award) or score > float(best[award]["score"]):
		best[award] = {"score": score, "entry": entry, "text": text}


# ======================================================================= Hall of Fame

const HALL_OF_FAME_SCORE := 450.0


## A retiring player: into his nation's Hall of Fame if his career earns it, and onto
## the national records list if he played for his country. Returns a news line or "".
static func retire(world: Dictionary, p, year: int) -> String:
	var d := data(world)
	if not d.has("hall_of_fame"):
		d["hall_of_fame"] = {}
		d["national_alumni"] = {}
	var points := 0
	var wins := 0
	var first := year
	for r in p.career_history:
		var st: Dictionary = r.get("season_stats", {})
		if bool(st.get("real", false)):
			points += int(st.get("points", 0))
			wins += int(st.get("wins", 0))
			first = mini(first, int(r.get("year", year)))
	var big_awards := 0
	var all_stars := 0
	for a in p.awards:
		if String(a).ends_with("All-Star"):
			all_stars += 1
		else:
			big_awards += 1
	var golds := 0
	var medals := 0
	for m in p.intl_medals:
		medals += 1
		if String(m).ends_with("gold"):
			golds += 1
	var score := float(points) + float(wins) * 2.0 + big_awards * 30.0 + all_stars * 10.0 + int(p.caps) * 2.0 \
		+ golds * 40.0 + (medals - golds) * 20.0
	var nation: String = p.sporting_nation()
	var record := {"name": p.get_full_name(), "pos": String(p.position), "pid": int(p.id), "years": "%d-%d" % [first, year],
		"points": points, "wins": wins, "awards": big_awards, "all_stars": all_stars, "caps": int(p.caps),
		"intl_points": int(p.intl_points), "medals": medals, "golds": golds, "score": int(round(score)), "inducted": year,
		"hometown": String(p.hometown)}
	if int(p.caps) >= 5:
		if not d["national_alumni"].has(nation):
			d["national_alumni"][nation] = []
		(d["national_alumni"][nation] as Array).append(record)
	if score < HALL_OF_FAME_SCORE:
		return ""
	if not d["hall_of_fame"].has(nation):
		d["hall_of_fame"][nation] = []
	(d["hall_of_fame"][nation] as Array).append(record)
	return "%s retires and goes into the %s Hall of Fame." % [p.get_full_name(), nation]


static func _book(books: Dictionary, key: String, name: String, league: bool = false) -> Dictionary:
	if not books.has(key):
		books[key] = {"name": name, "seasons": [], "log": [], "titles": {} if league else [], "records": {}, "leaders": {}, "careers": {}}
	return books[key]


## How far each playoff team got.
static func _playoff_reach(s: Dictionary) -> Dictionary:
	var out := {}
	var rounds: Array = s.get("playoffs", [])
	var names := ["Final", "Semifinal", "Quarterfinal", "Round of 16"]
	for r in range(rounds.size()):
		var left := rounds.size() - 1 - r
		for series in rounds[r]:
			out[String(series["loser"])] = "Lost in %s" % String(names[mini(left, names.size() - 1)]).to_lower() \
				if left > 0 else "Lost in final"
	if String(s.get("champion", "")) != "":
		out[String(s["champion"])] = "Champions"
	return out


static func _add_career(book: Dictionary, pid: String, line: Dictionary, name: String, nation: String, pos: String) -> void:
	var careers: Dictionary = book["careers"]
	if not careers.has(pid):
		careers[pid] = {"gp": 0, "g": 0, "a": 0, "gg": 0, "w": 0, "ga": 0, "sa": 0, "seasons": 0}
	var c: Dictionary = careers[pid]
	for f in ["gp", "g", "a", "gg", "w", "ga", "sa"]:
		c[f] = int(c[f]) + int(line[f])
	c["seasons"] = int(c["seasons"]) + 1
	c["name"] = name
	c["nation"] = nation
	c["pos"] = pos


static func _offer_player(book: Dictionary, pid: String, line: Dictionary, name: String, nation: String, team: String,
		label: String, games: int) -> void:
	_offer(book, "points", int(line["g"]) + int(line["a"]), pid, name, nation, team, label, false)
	_offer(book, "goals", int(line["g"]), pid, name, nation, team, label, false)
	_offer(book, "assists", int(line["a"]), pid, name, nation, team, label, false)
	if int(line["gg"]) > 0:
		_offer(book, "wins", int(line["w"]), pid, name, nation, team, label, false)
	if int(line["gg"]) >= maxi(5, games / 2):
		_offer(book, "sv_pct", int(round(_sv(line) * 1000.0)), pid, name, nation, team, label, false)


static func _sv(line: Dictionary) -> float:
	if int(line["sa"]) <= 0:
		return 0.0
	return 1.0 - float(line["ga"]) / float(line["sa"])


## Keeps the best RECORD_DEPTH single seasons of a category (low = better for goals against).
static func _offer(book: Dictionary, cat: String, value: int, pid: String, name: String, nation: String, team: String,
		label: String, low_is_good: bool) -> void:
	if value <= 0 and not low_is_good:
		return
	var records: Dictionary = book["records"]
	if not records.has(cat):
		records[cat] = []
	var list: Array = records[cat]
	list.append({"value": value, "pid": pid, "name": name, "nation": nation, "team": team, "year": label})
	list.sort_custom(func(a, b) -> bool: return int(a["value"]) < int(b["value"]) if low_is_good else int(a["value"]) > int(b["value"]))
	if list.size() > RECORD_DEPTH:
		list.resize(RECORD_DEPTH)


static func _refresh_leaders(book: Dictionary) -> void:
	var careers: Dictionary = book["careers"]
	var leaders := {}
	for cat in LEADERS:
		var rows: Array = []
		for pid in careers.keys():
			var c: Dictionary = careers[pid]
			var v := _career_value(c, String(cat))
			if v > 0:
				rows.append({"value": v, "pid": String(pid), "name": String(c.get("name", "")), "nation": String(c.get("nation", "")),
					"seasons": int(c["seasons"])})
		rows.sort_custom(func(a, b) -> bool: return int(a["value"]) > int(b["value"]))
		if rows.size() > LEADER_DEPTH:
			rows.resize(LEADER_DEPTH)
		leaders[cat] = rows
	book["leaders"] = leaders


static func _career_value(c: Dictionary, cat: String) -> int:
	match cat:
		"points":
			return int(c["g"]) + int(c["a"])
		"goals":
			return int(c["g"])
		"assists":
			return int(c["a"])
		"gp":
			return int(c["gp"]) + int(c["gg"])
		"wins":
			return int(c["w"])
	return 0


## Puts the real season line into the player's career history (the yearly
## development record of that season, or a new one if he has none yet).
static func _write_player_season(p, sy: int, league_name: String, team: String, line: Dictionary) -> void:
	var stats := {"games": int(line["gp"]) + int(line["gg"]), "goals": int(line["g"]), "assists": int(line["a"]),
		"points": int(line["g"]) + int(line["a"]), "real": true}
	if int(line["gg"]) > 0:
		stats = {"games": int(line["gg"]), "wins": int(line["w"]), "save_pct": snappedf(_sv(line), 0.001),
			"gaa": snappedf(float(line["ga"]) / float(int(line["gg"])), 0.01), "real": true}
	var history: Array = p.career_history
	var record: Dictionary = {}
	for i in range(history.size() - 1, -1, -1):
		if int(history[i].get("year", -1)) == sy and not bool(history[i].get("youth", false)):
			record = history[i]
			break
	if record.is_empty():
		p.record_season({"year": sy, "age": int(p.age), "league_name": league_name, "team_name": team, "change": "",
			"season_stats": stats})
		return
	var old: Dictionary = record.get("season_stats", {})
	if bool(old.get("real", false)) and String(record.get("league_name", "")) != league_name:
		# Played in two leagues this season: add them up.
		for f in stats.keys():
			if f in ["games", "goals", "assists", "points", "wins"]:
				stats[f] = int(stats[f]) + int(old.get(f, 0))
		league_name = "%s / %s" % [String(record.get("league_name", "")), league_name]
	record["season_stats"] = stats
	record["league_name"] = league_name
	record["team_name"] = team


# ======================================================================= upkeep

## Year end: forget the career totals of players who are gone, unless they're
## on an all-time leaders list (their names stay in the records either way).
static func prune(world: Dictionary, pool: Array) -> void:
	var d := data(world)
	var active := {}
	for p in pool:
		active[str(int(p.id))] = true
	for books in [d["leagues"], d["teams"]]:
		for b in books.values():
			var keep := {}
			for cat in b.get("leaders", {}).keys():
				for e in b["leaders"][cat]:
					keep[String(e["pid"])] = true
			var careers: Dictionary = b["careers"]
			for pid in careers.keys():
				if not active.has(String(pid)) and not keep.has(String(pid)):
					careers.erase(pid)


# ======================================================================= reading

static func league_book(world: Dictionary, league_id: String) -> Dictionary:
	return data(world)["leagues"].get(league_id, {})


static func team_book(world: Dictionary, team_key: String) -> Dictionary:
	return data(world)["teams"].get(team_key, {})


## This season so far for a league: [{pid, name, team, gp, g, a, pts}] best first.
static func season_leaders(world: Dictionary, league_id: String, registry: Dictionary, pool: Array, n: int = 10) -> Array:
	var season: Dictionary = data(world)["season"].get(league_id, {})
	var names := {}
	for p in pool:
		names[str(int(p.id))] = p.get_full_name()
	var rows: Array = []
	for key in season.keys():
		for pid in season[key].keys():
			var line: Dictionary = season[key][pid]
			if int(line["gp"]) == 0:
				continue
			rows.append({"pid": String(pid), "name": String(names.get(String(pid), "?")), "team": VenueRegistry.team_name(registry, String(key)),
				"gp": int(line["gp"]), "g": int(line["g"]), "a": int(line["a"]), "pts": int(line["g"]) + int(line["a"])})
	rows.sort_custom(func(a, b) -> bool:
		if int(a["pts"]) != int(b["pts"]):
			return int(a["pts"]) > int(b["pts"])
		return int(a["g"]) > int(b["g"]))
	if rows.size() > n:
		rows.resize(n)
	return rows


static func format_value(cat: String, value: int) -> String:
	if cat == "sv_pct":
		return ".%03d" % value if value < 1000 else "1.000"
	return str(value)
