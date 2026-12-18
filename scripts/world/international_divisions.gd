class_name InternationalDivisions
extends RefCounted
## Division tiers for the World Championship, World Juniors and U18s, plus the
## Olympic field. State in world_state["divisions"] (saved):
##   divisions: {tournament_id: {division_id: [nations]}}
##   olympic_fields: {"<year>": [nations]}
##   division_history: {tournament_id: [{year, division_id: [finishing order]}]}
## The Top Division is played with the full TournamentRunner (and by you, if your
## nation is in it); the divisions below are a round robin of quick results.
## Points: 3 for a win, 2 for an overtime win, 1 for an overtime loss.

const WEAK_STRENGTH := 25.0


static func data(world: Dictionary) -> Dictionary:
	var d: Dictionary = world.get("divisions", {})
	if d.is_empty():
		d = {"divisions": {}, "olympic_fields": {}, "division_history": {}}
		world["divisions"] = d
	return d


## Seeds a tournament's divisions from the world ranking the first time it's needed.
static func ensure(world: Dictionary, tournament_id: String, ranked: Array) -> Dictionary:
	var d := data(world)
	if (d["divisions"] as Dictionary).has(tournament_id):
		var stored: Dictionary = d["divisions"][tournament_id]
		if _fits(tournament_id, stored):
			return stored
		# An older, shorter pyramid: keep everyone's order and re-slice into the new divisions.
		var kept: Array = []
		for div in TournamentDatabase.divisions_of(tournament_id):
			kept.append_array(stored.get(String(div["division_id"]), []))
		for id in stored.keys():
			for n in stored[id]:
				if not kept.has(n):
					kept.append(n)
		for n in ranked:
			if not kept.has(n):
				kept.append(n)
		ranked = kept
	else:
		ranked = seed_order(tournament_id, ranked)
	var out := {}
	var cursor := 0
	for div in TournamentDatabase.divisions_of(tournament_id):
		var n := int(div["total_teams"])
		var slice: Array = ranked.slice(cursor, mini(ranked.size(), cursor + n))
		cursor += slice.size()
		out[String(div["division_id"])] = slice
	d["divisions"][tournament_id] = out
	return out


static var _seeds: Dictionary = {}


## The fixed starting order for a new career: data/tournament_seeds.json (real IIHF
## placements), then everyone else in world-ranking order. The same for every career,
## so each nation always starts at the same level of challenge.
static func seed_order(tournament_id: String, ranked: Array) -> Array:
	if _seeds.is_empty():
		_seeds["_loaded"] = true
		if FileAccess.file_exists("res://data/tournament_seeds.json"):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/tournament_seeds.json"))
			if parsed is Dictionary:
				_seeds = parsed
				_seeds["_loaded"] = true
	var known := {}
	for n in ranked:
		known[String(n)] = true
	var out: Array = []
	for n in _seeds.get(tournament_id, []):
		if known.has(String(n)) and not out.has(String(n)):
			out.append(String(n))
	for n in ranked:
		if not out.has(String(n)):
			out.append(String(n))
	return out


## Where a nation starts a new career: {division_id, name, place} (place counts from 1).
static func starting_division(tournament_id: String, nation: String, ranked: Array) -> Dictionary:
	var order := seed_order(tournament_id, ranked)
	var idx := order.find(nation)
	var cursor := 0
	for div in TournamentDatabase.divisions_of(tournament_id):
		var n := int(div["total_teams"])
		if idx >= cursor and idx < cursor + n:
			return {"division_id": String(div["division_id"]), "name": String(div["name"]), "place": idx + 1}
		cursor += n
	return {"division_id": "", "name": "Unplaced", "place": idx + 1}


const DIFFICULTY := [
	{"name": "Contender", "blurb": "A medal favourite. Expectations are sky high."},
	{"name": "Established", "blurb": "A Top Division nation. Stay up, then chase the quarterfinals."},
	{"name": "Climber", "blurb": "Division I. One good spring from the Top Division."},
	{"name": "Underdog", "blurb": "Divisions II and III. A small program with a long climb."},
	{"name": "Fledgling", "blurb": "A federation at the bottom of the pyramid. Build almost everything."},
	{"name": "Blank Slate", "blurb": "No federation and barely any players. Hockey starts with you."}]


## Starting challenge level, from the nation's place in the Worlds pyramid (0 easiest).
static func difficulty_level(nation: String, ranked: Array, iihf_member: String) -> int:
	if iihf_member == "none":
		return 5
	var place := int(starting_division("worlds", nation, ranked)["place"])
	if place <= 16:
		# Top Division: the world's top 8 are the favourites.
		return 0 if ranked.find(nation) < 8 else 1
	if place <= 28:
		return 2
	if place <= 52:
		return 3
	return 4


## True if a stored set of divisions matches the current pyramid.
static func _fits(tournament_id: String, stored: Dictionary) -> bool:
	var ids := {}
	for div in TournamentDatabase.divisions_of(tournament_id):
		ids[String(div["division_id"])] = int(div["total_teams"])
	for id in stored.keys():
		if not ids.has(String(id)) or (stored[id] as Array).size() > int(ids[String(id)]):
			return false
	return true


static func members(world: Dictionary, tournament_id: String, division_id: String) -> Array:
	return data(world)["divisions"].get(tournament_id, {}).get(division_id, [])


## The division a nation plays in ("" if none yet).
static func division_of(world: Dictionary, tournament_id: String, nation: String) -> String:
	var divs: Dictionary = data(world)["divisions"].get(tournament_id, {})
	for id in divs.keys():
		if (divs[id] as Array).has(nation):
			return String(id)
	return ""


## Plays every division below the top: a single round robin each. Returns {division_id: order}.
## played: {division_id: order} for divisions already played on the ice (yours).
## meetings: every quick game is added to it (for rivalries).
static func play_lower(world: Dictionary, tournament_id: String, strengths: Dictionary, rng: RandomNumberGenerator,
		played: Dictionary = {}, meetings: Array = []) -> Dictionary:
	var out := {}
	for div in TournamentDatabase.divisions_of(tournament_id):
		var id := String(div["division_id"])
		if id == "top":
			continue
		var teams: Array = members(world, tournament_id, id)
		if played.has(id):
			# Played by you: anyone who couldn't ice a team finishes last.
			var order: Array = (played[id] as Array).duplicate()
			for n in teams:
				if not order.has(n):
					order.append(n)
			out[id] = order.filter(func(n) -> bool: return teams.has(n))
			continue
		if teams.size() < 2:
			out[id] = teams.duplicate()
			continue
		out[id] = round_robin(teams, strengths, rng, meetings)
	return out


## The Olympic qualification group a nation would play in (ranks 9-24, snake seeded), or [].
static func qualification_group(ranked: Array, nation: String) -> Array:
	for g in _qualification_groups(ranked):
		if (g as Array).has(nation):
			return g
	return []


static func _qualification_groups(ranked: Array) -> Array:
	var pool: Array = ranked.slice(8, mini(24, ranked.size()))
	var groups: Array = [[], [], [], []]
	for i in range(pool.size()):
		# Snake seeding into four groups.
		var g := i % 4 if (i / 4) % 2 == 0 else 3 - i % 4
		(groups[g] as Array).append(pool[i])
	return groups


## Round robin of quick results; returns the finishing order.
static func round_robin(teams: Array, strengths: Dictionary, rng: RandomNumberGenerator, meetings: Array = []) -> Array:
	var table := {}
	for t in teams:
		table[String(t)] = {"pts": 0, "gd": 0, "gf": 0}
	for i in range(teams.size()):
		for j in range(i + 1, teams.size()):
			var a := String(teams[i])
			var b := String(teams[j])
			var r := LeagueSystem.play(float(strengths.get(a, WEAK_STRENGTH)), float(strengths.get(b, WEAK_STRENGTH)), rng)
			var ga := int(r["hs"])
			var gb := int(r["as"])
			var ot := bool(r["ot"])
			table[a]["gf"] = int(table[a]["gf"]) + ga
			table[b]["gf"] = int(table[b]["gf"]) + gb
			table[a]["gd"] = int(table[a]["gd"]) + ga - gb
			table[b]["gd"] = int(table[b]["gd"]) + gb - ga
			var winner := a if ga > gb else b
			var loser := b if ga > gb else a
			meetings.append({"home": a, "away": b, "hg": ga, "ag": gb, "ot": ot, "stage": "group", "fights": 0,
				"upset": float(strengths.get(winner, WEAK_STRENGTH)) + 4.0 < float(strengths.get(loser, WEAK_STRENGTH))})
			table[winner]["pts"] = int(table[winner]["pts"]) + (2 if ot else 3)
			if ot:
				table[loser]["pts"] = int(table[loser]["pts"]) + 1
	var order: Array = table.keys()
	order.sort_custom(func(x, y) -> bool:
		if int(table[x]["pts"]) != int(table[y]["pts"]):
			return int(table[x]["pts"]) > int(table[y]["pts"])
		if int(table[x]["gd"]) != int(table[y]["gd"]):
			return int(table[x]["gd"]) > int(table[y]["gd"])
		return int(table[x]["gf"]) > int(table[y]["gf"]))
	return order


## After a tournament: promotion and relegation between divisions. top_order is the
## Top Division's full finishing order. Returns news lines for the managed nation.
static func apply_movement(world: Dictionary, tournament_id: String, top_order: Array, lower: Dictionary, year: int,
		managed: String) -> Array:
	var news: Array = []
	var divs: Dictionary = data(world)["divisions"].get(tournament_id, {})
	var defs := TournamentDatabase.divisions_of(tournament_id)
	var results := lower.duplicate()
	results["top"] = top_order
	# Record the finishes.
	var hist: Dictionary = data(world)["division_history"]
	if not hist.has(tournament_id):
		hist[tournament_id] = []
	var entry := {"year": year}
	for id in results.keys():
		entry[id] = (results[id] as Array).duplicate()
	(hist[tournament_id] as Array).append(entry)
	if (hist[tournament_id] as Array).size() > 12:
		(hist[tournament_id] as Array).pop_front()
	# Move teams between each pair of neighbouring divisions.
	var moves: Array = []
	for i in range(defs.size() - 1):
		var upper_id := String(defs[i]["division_id"])
		var lower_id := String(defs[i + 1]["division_id"])
		var upper_order: Array = results.get(upper_id, divs.get(upper_id, []))
		var lower_order: Array = results.get(lower_id, divs.get(lower_id, []))
		var down := mini(int(defs[i]["down"]), upper_order.size())
		var up := mini(int(defs[i + 1]["up"]), lower_order.size())
		var n := mini(down, up)
		for k in range(n):
			moves.append([String(upper_order[upper_order.size() - 1 - k]), upper_id, lower_id])
			moves.append([String(lower_order[k]), lower_id, upper_id])
	for m in moves:
		var nation := String(m[0])
		(divs[String(m[1])] as Array).erase(nation)
		(divs[String(m[2])] as Array).append(nation)
		if nation == managed:
			var promoted := _index(defs, String(m[2])) < _index(defs, String(m[1]))
			news.append("%s %s: %s to %s." % [TournamentDatabase.TOURNAMENTS[tournament_id]["name"],
				"promoted" if promoted else "relegated", nation, TournamentDatabase.division_name(tournament_id, String(m[2]))])
	# Where the managed nation finished, if below the top.
	for id in lower.keys():
		var order: Array = lower[id]
		var place := order.find(managed)
		if place >= 0:
			news.push_front("%s %s: %s finished %s of %d." % [TournamentDatabase.TOURNAMENTS[tournament_id]["name"],
				TournamentDatabase.division_name(tournament_id, String(id)), managed, _ordinal(place + 1), order.size()])
	return news


## Every nation's overall place this year: Top Division first, then each division in turn.
static func overall_order(tournament_id: String, top_order: Array, lower: Dictionary) -> Array:
	var out: Array = top_order.duplicate()
	for div in TournamentDatabase.divisions_of(tournament_id):
		var id := String(div["division_id"])
		if id != "top":
			out.append_array(lower.get(id, []))
	return out


## The Olympic field for a year: the top 8 of the world ranking, then 4 qualification
## groups of ranks 9-24 (each winner goes). Fixed once worked out.
## user_order: the finishing order of the group you played on the ice, if you did.
static func olympic_field(world: Dictionary, year: int, ranked: Array, strengths: Dictionary, rng: RandomNumberGenerator,
		user_order: Array = []) -> Array:
	var d := data(world)
	var key := str(year)
	if (d["olympic_fields"] as Dictionary).has(key):
		return d["olympic_fields"][key]
	var field: Array = ranked.slice(0, mini(8, ranked.size()))
	for g in _qualification_groups(ranked):
		if (g as Array).is_empty():
			continue
		if not user_order.is_empty() and (g as Array).has(user_order[0]):
			field.append(String(user_order[0]))
		else:
			field.append(round_robin(g, strengths, rng)[0])
	d["olympic_fields"][key] = field
	return field


static func _index(defs: Array, id: String) -> int:
	for i in range(defs.size()):
		if String(defs[i]["division_id"]) == id:
			return i
	return -1


static func _ordinal(n: int) -> String:
	if n % 100 in [11, 12, 13]:
		return "%dth" % n
	return "%d%s" % [n, {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")]


## Every nation for a new career, in Worlds pyramid order: {nation, rank, seed, level
## (difficulty 0-5), division, search, budget, coaching}.
static func nation_rows(_countries) -> Array:
	var ranked: Array = []
	for n in _countries.list_countries_by_current_rank():
		ranked.append(String(n))
	var order := InternationalDivisions.seed_order("worlds", ranked)
	var division_by_nation := {}
	var cursor := 0
	for div in TournamentDatabase.divisions_of("worlds"):
		var teams := int(div["total_teams"])
		for i in range(cursor, mini(order.size(), cursor + teams)):
			division_by_nation[String(order[i])] = String(div["name"])
		cursor += teams
	var rows: Array = []
	for i in range(order.size()):
		var nation := String(order[i])
		var country: Dictionary = _countries.get_country_ref(nation)
		var member := String(country.get("iihf_member", "full"))
		var lvl := 5
		if member != "none":
			if i < 16:
				lvl = 0 if ranked.find(nation) < 8 else 1
			elif i < 28:
				lvl = 2
			elif i < 52:
				lvl = 3
			else:
				lvl = 4
		rows.append({"nation": nation, "rank": _countries.get_current_rank(nation), "seed": i, "level": lvl,
			"division": String(division_by_nation.get(nation, "Unplaced")),
			"search": ("%s %s %s" % [nation, String(country.get("code", "")), String(country.get("region", ""))]).to_lower(),
			"budget": NationalProgram.camp_budget(country), "coaching": NationalProgram.coaching(country)})
	return rows
