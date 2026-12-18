class_name LeagueSystem
extends RefCounted
## League seasons for every junior and pro league with named teams (the real
## leagues and the ones nations found during the career), plus founding new
## leagues, promotion and relegation, and the regional Champions Cups.
##
## Games are results only (a quick strength-based score). The managed nation's
## leagues get their month's fixtures a month ahead, so any game with one of the
## nation's teams can be watched in the match viewer before the month is played.
##
## State lives in world_state["league_play"] (saved):
##   founded: {league_id: league}      leagues founded during the career
##   seasons: {league_id: season}      the current season of every playing league
##   history: {league_id: [{year, champion, runner_up}]}
##   cups:    {group: cup}             this year's Champions Cups
##   cup_history: {group: [{year, champion, league}]}
##   next_id
## Teams themselves live in the venue registry (VenueRegistry); a team's
## league_id there is the league it plays in now (it changes with promotion).

const REGION := {
	"Canada": "North America", "United States": "North America",
	"Mexico": "Latin America", "Brazil": "Latin America", "Argentina": "Latin America", "Chile": "Latin America",
	"Colombia": "Latin America", "Jamaica": "Latin America", "Puerto Rico": "Latin America",
	"Russia": "Eurasia", "Belarus": "Eurasia", "Kazakhstan": "Eurasia",
	"Kyrgyzstan": "Central Asia", "Uzbekistan": "Central Asia", "Mongolia": "Central Asia", "Tajikistan": "Central Asia",
	"Turkmenistan": "Central Asia",
	"China": "East Asia", "Japan": "East Asia", "South Korea": "East Asia", "North Korea": "East Asia",
	"Chinese Taipei": "East Asia", "Hong Kong": "East Asia", "Macau": "East Asia",
	"Thailand": "Southeast Asia", "Malaysia": "Southeast Asia", "Singapore": "Southeast Asia", "Philippines": "Southeast Asia",
	"Indonesia": "Southeast Asia", "Vietnam": "Southeast Asia", "Cambodia": "Southeast Asia", "Myanmar": "Southeast Asia",
	"Australia": "Oceania", "New Zealand": "Oceania", "Fiji": "Oceania", "Cook Islands": "Oceania", "Samoa": "Oceania",
	"Tonga": "Oceania", "Papua New Guinea": "Oceania", "Vanuatu": "Oceania", "Solomon Islands": "Oceania",
	"India": "South Asia", "Pakistan": "South Asia", "Nepal": "South Asia", "Sri Lanka": "South Asia", "Bangladesh": "South Asia",
	"Iran": "Middle East", "Kuwait": "Middle East", "United Arab Emirates": "Middle East", "Qatar": "Middle East",
	"Bahrain": "Middle East", "Oman": "Middle East", "Saudi Arabia": "Middle East", "Lebanon": "Middle East",
	"Jordan": "Middle East", "Iraq": "Middle East",
	"Kenya": "Africa", "Nigeria": "Africa", "Egypt": "Africa", "Morocco": "Africa", "South Africa": "Africa",
	"Algeria": "Africa", "Tunisia": "Africa", "Namibia": "Africa", "Ghana": "Africa"}
## Champions Cups pull regions together so each one has enough leagues.
const CUP_GROUP := {"Europe": "Europe", "Eurasia": "Europe", "North America": "North America",
	"Latin America": "North America", "East Asia": "Asia-Pacific", "Southeast Asia": "Asia-Pacific",
	"Oceania": "Asia-Pacific", "Central Asia": "Asia-Pacific", "South Asia": "Asia-Pacific",
	"Middle East": "Asia-Pacific", "Africa": "Africa"}

const MIN_TEAMS := {"pro": 6, "junior": 4, "regional": 6}
const MAX_TEAMS := 16
## Founding fee per team, from the nation's hockey fund (same money as the store).
const COST_PER_TEAM := {"pro": 0.12, "junior": 0.03, "regional": 0.1}
const EXPANSION_COST := 0.25
const GAMES := {"pro": 40, "junior": 48, "regional": 30}
const ROSTER := {"G": 2, "D": 7, "F": 12}
const IMPORTS := {"pro": 6, "junior": 3}
## Rating of the local amateurs who fill an empty roster spot.
const REPLACEMENT := 32.0
## How much games vary between tight and wide open (0 = every game the same pace).
const TEMPO_SD := 0.2
const REGULAR_MONTHS := [10, 11, 12, 1, 2, 3]
const PLAYOFF_MONTH := 4
const CUP_MONTH := 5
const OFFSEASON_MONTH := 8


# ======================================================================= state

static func data(world: Dictionary) -> Dictionary:
	var d: Dictionary = world.get("league_play", {})
	if d.is_empty():
		d = {"founded": {}, "seasons": {}, "history": {}, "cups": {}, "cup_history": {}, "next_id": 1}
		world["league_play"] = d
	return d


static func founded(world: Dictionary, league_id: String) -> Dictionary:
	return data(world)["founded"].get(league_id, {})


static var _regions: Dictionary = {}


## A nation's region: countries.json first, then the table above.
static func region_of(nation: String) -> String:
	if _regions.is_empty():
		_regions["_loaded"] = true
		if FileAccess.file_exists("res://data/countries.json"):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/countries.json"))
			if parsed is Dictionary:
				for c in parsed.get("countries", []):
					_regions[String(c.get("name", ""))] = String(c.get("region", "Europe"))
	if _regions.has(nation):
		return String(_regions[nation])
	return String(REGION.get(nation, "Europe"))


static func season_year(year: int, month: int) -> int:
	return year if month >= 7 else year - 1


## League id -> its teams' keys, for every league that plays (2+ named teams).
static func playing_leagues(registry: Dictionary) -> Dictionary:
	var out := {}
	for t in registry.get("teams", {}).values():
		var id := String(t["league_id"])
		if id.ends_with("_national_junior"):
			continue
		if not out.has(id):
			out[id] = []
		(out[id] as Array).append(String(t["key"]))
	for id in out.keys():
		if (out[id] as Array).size() < 2:
			out.erase(id)
		else:
			(out[id] as Array).sort()
	return out


## Leagues the managed nation has a team in.
static func followed(registry: Dictionary, nation: String) -> Dictionary:
	var out := {}
	for t in registry.get("teams", {}).values():
		if String(t["nation"]) == nation and not String(t["league_id"]).ends_with("_national_junior"):
			out[String(t["league_id"])] = true
	return out


static func team(registry: Dictionary, key: String) -> Dictionary:
	return registry.get("teams", {}).get(key, {})


## The id the team's players carry: "<league_id>|<team_name>".
static func sim_key(t: Dictionary) -> String:
	return "%s|%s" % [String(t["league_id"]), String(t["team_name"])]


static func team_players(pool: Array, t: Dictionary) -> Array:
	var out: Array = []
	for p in pool:
		if String(p.current_league_id) == String(t["league_id"]) and String(p.current_team_name) == String(t["team_name"]):
			out.append(p)
	return out


## Team strength: average rating of the best 18 (empty spots = local amateurs), plus chemistry.
static func strengths(pool: Array) -> Dictionary:
	var lists := {}
	var rosters := {}
	for p in pool:
		if String(p.current_team_name) == "":
			continue
		var k := "%s|%s" % [String(p.current_league_id), String(p.current_team_name)]
		if not lists.has(k):
			lists[k] = []
			rosters[k] = []
		(lists[k] as Array).append(float(p.current_ability))
		(rosters[k] as Array).append(p)
	var out := {}
	for k in lists.keys():
		var a: Array = lists[k]
		a.sort()
		a.reverse()
		var total := 0.0
		for i in range(18):
			total += float(a[i]) if i < a.size() else REPLACEMENT
		# Plus chemistry: seasons together, leaders in the room, mood (TeamMorale).
		out[k] = total / 18.0 + TeamMorale.chemistry(rosters[k])
	return out


# ======================================================================= one game

## Quick result from team strengths. Outdoor home rinks make games more random.
static func play(sh: float, sa: float, rng: RandomNumberGenerator, outdoor: bool = false) -> Dictionary:
	var diff := (sh - sa) * (0.7 if outdoor else 1.0)
	# Game tempo: some nights are tight 2-1 games, some are wide open, for both teams
	# at once (log-normal, average 1). Gives the NHL's spread of scores.
	var tempo := exp(rng.randfn(-TEMPO_SD * TEMPO_SD / 2.0, TEMPO_SD))
	var lh := (2.95 * exp(0.035 * diff) + 0.12) * tempo
	var la := 2.95 * exp(-0.035 * diff) * tempo
	var hs := _poisson(lh, rng)
	var as_ := _poisson(la, rng)
	var ot := false
	if hs == as_:
		ot = true
		if rng.randf() < 1.0 / (1.0 + exp(-0.05 * diff - 0.1)):
			hs += 1
		else:
			as_ += 1
	return {"hs": hs, "as": as_, "ot": ot}


static func _poisson(l: float, rng: RandomNumberGenerator) -> int:
	var limit := exp(-l)
	var k := 0
	var p := rng.randf()
	while p > limit and k < 15:
		k += 1
		p *= rng.randf()
	return k


# ======================================================================= the month

## Plays one month for every league: regular season (Oct-Mar), playoffs (Apr),
## Champions Cups (May), founding and expansion by AI nations (Aug).
## ctx: {registry, pool, managed, info: Callable(id)->league dict, infra_of: Callable(nation)->infra,
##       nations: Array, rng}
static func process_month(world: Dictionary, ctx: Dictionary, year: int, month: int) -> Array:
	var news: Array = []
	var d := data(world)
	var registry: Dictionary = ctx["registry"]
	var rng: RandomNumberGenerator = ctx["rng"]
	var managed := String(ctx["managed"])
	var playing := playing_leagues(registry)
	var follow := followed(registry, managed)
	var sy := season_year(year, month)
	var power := strengths(ctx["pool"])
	if month in REGULAR_MONTHS:
		var lines := HistoryBook.team_lines(registry, ctx["pool"])
		for id in playing.keys():
			var s := _season(d, ctx, String(id), playing[id], sy, month)
			if s.is_empty():
				continue
			if (s["fixtures"] as Array).is_empty() or int(s.get("fixture_month", 0)) != month:
				s["fixtures"] = _month_fixtures(s, month)
			for i in range((s["fixtures"] as Array).size()):
				var f: Dictionary = s["fixtures"][i]
				if not bool(f["played"]):
					_sim_fixture(s, f, registry, power, rng)
					HistoryBook.credit_game(world, String(id), String(f["h"]), String(f["a"]), int(f["hs"]), int(f["as"]), lines, rng)
			s["results"] = s["fixtures"] if follow.has(id) else []
			s["fixtures"] = []
	elif month == PLAYOFF_MONTH:
		for id in playing.keys():
			var s: Dictionary = d["seasons"].get(String(id), {})
			if s.is_empty() or int(s["year"]) != sy or String(s["phase"]) != "regular":
				continue
			_playoffs(d, String(id), s, registry, power, rng)
			HistoryBook.close_season(world, ctx, String(id), s)
			if follow.has(id):
				news.append("%s won the %s." % [VenueRegistry.team_name(registry, String(s["champion"])), _name(ctx, String(id))])
		news.append_array(_promotion(d, ctx, sy))
	elif month == CUP_MONTH:
		news.append_array(_cups(d, ctx, sy, power))
	elif month == OFFSEASON_MONTH:
		news.append_array(_offseason(world, ctx, year))
	news = news.filter(func(line) -> bool: return String(line) != "")
	# Next month's games for the managed nation's leagues, so they can be watched.
	prepare(world, ctx, year if month < 12 else year + 1, month % 12 + 1)
	return news


## Makes sure the managed nation's leagues have this month's fixtures.
static func prepare(world: Dictionary, ctx: Dictionary, year: int, month: int) -> void:
	if not (month in REGULAR_MONTHS):
		return
	var d := data(world)
	var registry: Dictionary = ctx["registry"]
	var playing := playing_leagues(registry)
	var sy := season_year(year, month)
	for id in followed(registry, String(ctx["managed"])).keys():
		if not playing.has(id):
			continue
		var s := _season(d, ctx, String(id), playing[id], sy, month)
		if s.is_empty():
			continue
		if (s["fixtures"] as Array).is_empty() or int(s.get("fixture_month", 0)) != month:
			s["fixtures"] = _month_fixtures(s, month)


## The league's season for this year: a new one starts in October; a league
## founded mid-season waits for the next October.
static func _season(d: Dictionary, ctx: Dictionary, id: String, keys: Array, sy: int, month: int) -> Dictionary:
	var s: Dictionary = d["seasons"].get(id, {})
	if not s.is_empty() and int(s["year"]) == sy:
		return s if String(s["phase"]) == "regular" else {}
	if month != 10:
		return {}
	var info: Dictionary = ctx["info"].call(id)
	var games := int(info.get("games_per_team", GAMES["pro"]))
	var standings := {}
	for k in keys:
		standings[String(k)] = {"gp": 0, "w": 0, "l": 0, "otl": 0, "gf": 0, "ga": 0, "pts": 0}
	s = {"year": sy, "teams": keys.duplicate(), "round": 0, "rounds_total": games, "standings": standings,
		"fixtures": [], "fixture_month": 0, "results": [], "playoffs": [], "champion": "", "runner_up": "", "phase": "regular"}
	d["seasons"][id] = s
	return s


## This month's share of the schedule (round robin, circle method).
static func _month_fixtures(s: Dictionary, month: int) -> Array:
	var keys: Array = s["teams"]
	var total := int(s["rounds_total"])
	var left := REGULAR_MONTHS.size() - REGULAR_MONTHS.find(month)
	var rounds := int(ceil(float(total - int(s["round"])) / float(maxi(1, left))))
	var out: Array = []
	# Home ice goes to whichever team has had fewer home games.
	var home: Dictionary = s.get("home_games", {})
	s["home_games"] = home
	for r in range(int(s["round"]), mini(total, int(s["round"]) + rounds)):
		for pair in _round_pairs(keys, r):
			var h := String(pair[0])
			var a := String(pair[1])
			if int(home.get(a, 0)) < int(home.get(h, 0)):
				h = String(pair[1])
				a = String(pair[0])
			home[h] = int(home.get(h, 0)) + 1
			out.append({"h": h, "a": a, "round": r + 1, "played": false, "hs": 0, "as": 0, "ot": false})
	s["round"] = mini(total, int(s["round"]) + rounds)
	s["fixture_month"] = month
	return out


static func _round_pairs(keys: Array, r: int) -> Array:
	var list: Array = keys.duplicate()
	if list.size() % 2 == 1:
		list.append("")
	var n := list.size()
	var rot := r % (n - 1)
	var rest: Array = list.slice(1)
	var turned: Array = rest.slice(rest.size() - rot) + rest.slice(0, rest.size() - rot)
	var arr: Array = [list[0]] + turned
	var out: Array = []
	for i in range(n / 2):
		var a := String(arr[i])
		var b := String(arr[n - 1 - i])
		if a == "" or b == "":
			continue
		out.append([a, b])
	return out


static func _sim_fixture(s: Dictionary, f: Dictionary, registry: Dictionary, power: Dictionary, rng: RandomNumberGenerator) -> void:
	var h := team(registry, String(f["h"]))
	var a := team(registry, String(f["a"]))
	var outdoor := String(VenueRegistry.venue_of(registry, String(f["h"])).get("tier", "")) == "outdoor_rink"
	var r := play(_power(power, h), _power(power, a), rng, outdoor)
	record(s, f, int(r["hs"]), int(r["as"]), bool(r["ot"]))


static func _power(power: Dictionary, t: Dictionary) -> float:
	if t.is_empty():
		return REPLACEMENT
	return float(power.get(sim_key(t), REPLACEMENT))


## Stores a result (from the quick sim or a watched game) in the standings.
static func record(s: Dictionary, f: Dictionary, hs: int, as_: int, ot: bool) -> void:
	if bool(f["played"]):
		return
	f["played"] = true
	f["hs"] = hs
	f["as"] = as_
	f["ot"] = ot
	var st: Dictionary = s["standings"]
	for side in [["h", hs, as_], ["a", as_, hs]]:
		var key := String(f[String(side[0])])
		if not st.has(key):
			st[key] = {"gp": 0, "w": 0, "l": 0, "otl": 0, "gf": 0, "ga": 0, "pts": 0}
		var row: Dictionary = st[key]
		row["gp"] = int(row["gp"]) + 1
		row["gf"] = int(row["gf"]) + int(side[1])
		row["ga"] = int(row["ga"]) + int(side[2])
		if int(side[1]) > int(side[2]):
			row["w"] = int(row["w"]) + 1
			row["pts"] = int(row["pts"]) + 2
		elif ot:
			row["otl"] = int(row["otl"]) + 1
			row["pts"] = int(row["pts"]) + 1
		else:
			row["l"] = int(row["l"]) + 1


static func standings_order(s: Dictionary) -> Array:
	var st: Dictionary = s.get("standings", {})
	var keys: Array = st.keys()
	keys.sort_custom(func(a, b) -> bool:
		var ra: Dictionary = st[a]
		var rb: Dictionary = st[b]
		if int(ra["pts"]) != int(rb["pts"]):
			return int(ra["pts"]) > int(rb["pts"])
		if int(ra["w"]) != int(rb["w"]):
			return int(ra["w"]) > int(rb["w"])
		var ga := int(ra["gf"]) - int(ra["ga"])
		var gb := int(rb["gf"]) - int(rb["ga"])
		if ga != gb:
			return ga > gb
		return String(a) < String(b))
	return keys


# ======================================================================= playoffs

static func _playoffs(d: Dictionary, id: String, s: Dictionary, registry: Dictionary, power: Dictionary, rng: RandomNumberGenerator) -> void:
	var order := standings_order(s)
	var n := order.size()
	var q := 8 if n >= 10 else (4 if n >= 5 else 2)
	var seeds: Array = order.slice(0, q)
	var alive: Array = seeds.duplicate()
	var rounds: Array = []
	var runner_up := ""
	while alive.size() > 1:
		var stage: Array = []
		var next: Array = []
		for i in range(alive.size() / 2):
			var hi := String(alive[i])
			var lo := String(alive[alive.size() - 1 - i])
			var series := _series(hi, lo, registry, power, rng)
			stage.append(series)
			next.append(String(series["winner"]))
			if alive.size() == 2:
				runner_up = String(series["loser"])
		next.sort_custom(func(a, b) -> bool: return seeds.find(a) < seeds.find(b))
		rounds.append(stage)
		alive = next
	s["playoffs"] = rounds
	s["champion"] = String(alive[0]) if not alive.is_empty() else ""
	s["runner_up"] = runner_up
	s["phase"] = "done"
	if not d["history"].has(id):
		d["history"][id] = []
	(d["history"][id] as Array).append({"year": int(s["year"]) + 1,
		"champion": VenueRegistry.team_name(registry, String(s["champion"])),
		"runner_up": VenueRegistry.team_name(registry, runner_up)})


## Best of seven, higher seed at home in games 1, 2, 5, 7.
static func _series(hi: String, lo: String, registry: Dictionary, power: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var ph := _power(power, team(registry, hi))
	var pl := _power(power, team(registry, lo))
	var wh := 0
	var wl := 0
	var g := 0
	while wh < 4 and wl < 4:
		var home_hi := g in [0, 1, 4, 6]
		var r := play(ph, pl, rng) if home_hi else play(pl, ph, rng)
		var hi_won := (int(r["hs"]) > int(r["as"])) == home_hi
		if hi_won:
			wh += 1
		else:
			wl += 1
		g += 1
	return {"hi": hi, "lo": lo, "hw": wh, "lw": wl, "winner": hi if wh == 4 else lo, "loser": lo if wh == 4 else hi}


# ======================================================================= promotion

## Founded leagues with promotion/relegation: the bottom of each tier swaps with
## the top of the tier below (1 team, or 2 in leagues of 10+).
static func _promotion(d: Dictionary, ctx: Dictionary, sy: int) -> Array:
	var news: Array = []
	var registry: Dictionary = ctx["registry"]
	var pyramids := {}
	for l in d["founded"].values():
		if String(l["structure"]) == "promrel":
			var p := String(l["pyramid"])
			if not pyramids.has(p):
				pyramids[p] = []
			(pyramids[p] as Array).append(l)
	for p in pyramids.keys():
		var tiers: Array = pyramids[p]
		tiers.sort_custom(func(a, b) -> bool: return int(a["tier"]) < int(b["tier"]))
		for i in range(tiers.size() - 1):
			var upper: Dictionary = tiers[i]
			var lower: Dictionary = tiers[i + 1]
			var su: Dictionary = d["seasons"].get(String(upper["league_id"]), {})
			var sl: Dictionary = d["seasons"].get(String(lower["league_id"]), {})
			if su.is_empty() or sl.is_empty() or int(su["year"]) != sy or int(sl["year"]) != sy:
				continue
			var ou := standings_order(su)
			var ol := standings_order(sl)
			var k := 2 if ou.size() >= 10 and ol.size() >= 4 else 1
			for j in range(k):
				var down := team(registry, String(ou[ou.size() - 1 - j]))
				var up := team(registry, String(ol[j]))
				if down.is_empty() or up.is_empty():
					continue
				_move_team(ctx, down, String(lower["league_id"]), int(lower["tier"]) == 1)
				_move_team(ctx, up, String(upper["league_id"]), int(upper["tier"]) == 1)
				if String(up["nation"]) == String(ctx["managed"]) or String(down["nation"]) == String(ctx["managed"]):
					news.append("%s are promoted to the %s; %s go down." % [VenueRegistry.team_name(registry, String(up["key"])),
						String(upper["name"]), VenueRegistry.team_name(registry, String(down["key"]))])
	return news


static func _move_team(ctx: Dictionary, t: Dictionary, league_id: String, top: bool) -> void:
	var old := String(t["league_id"])
	var info: Dictionary = ctx["info"].call(league_id)
	for p in ctx["pool"]:
		if String(p.current_league_id) == old and String(p.current_team_name) == String(t["team_name"]):
			p.current_league_id = league_id
			p.current_league_name = String(info.get("name", league_id))
	t["league_id"] = league_id
	t["top"] = top


# ======================================================================= Champions Cups

## Each region's league champions (plus runners-up of the strongest leagues to
## fill a bracket of 4 or 8) play a knockout cup at the higher seed's rink.
static func _cups(d: Dictionary, ctx: Dictionary, sy: int, power: Dictionary) -> Array:
	var news: Array = []
	var registry: Dictionary = ctx["registry"]
	var rng: RandomNumberGenerator = ctx["rng"]
	var managed := String(ctx["managed"])
	var by_group := {}
	for id in d["seasons"].keys():
		var s: Dictionary = d["seasons"][id]
		if int(s["year"]) != sy or String(s["champion"]) == "":
			continue
		var info: Dictionary = ctx["info"].call(String(id))
		if String(info.get("league_type", "pro")) != "pro":
			continue
		var countries: Array = info.get("countries", [])
		var region := String(info.get("region", ""))
		if not CUP_GROUP.has(region):
			region = region_of(String(countries[0]) if not countries.is_empty() else "")
		var group := String(CUP_GROUP.get(region, region))
		if not by_group.has(group):
			by_group[group] = []
		(by_group[group] as Array).append({"id": String(id), "rank": int(info.get("seeding_rank", 99)), "s": s,
			"name": String(info.get("name", id))})
	for group in by_group.keys():
		var leagues: Array = by_group[group]
		leagues.sort_custom(func(a, b) -> bool: return int(a["rank"]) < int(b["rank"]))
		var entrants: Array = []
		var from := {}
		for l in leagues:
			entrants.append(String(l["s"]["champion"]))
			from[String(l["s"]["champion"])] = String(l["name"])
		for l in leagues:
			if entrants.size() >= 8:
				break
			var ru := String(l["s"]["runner_up"])
			if ru != "" and not entrants.has(ru):
				entrants.append(ru)
				from[ru] = String(l["name"])
		if entrants.size() < 4:
			continue
		var size := 8 if entrants.size() >= 8 else 4
		var alive: Array = entrants.slice(0, size)
		var seeds: Array = alive.duplicate()
		var rounds: Array = []
		while alive.size() > 1:
			var stage: Array = []
			var next: Array = []
			for i in range(alive.size() / 2):
				var hk := String(alive[i])
				var ak := String(alive[alive.size() - 1 - i])
				var r := play(_power(power, team(registry, hk)), _power(power, team(registry, ak)), rng)
				var winner := hk if int(r["hs"]) > int(r["as"]) else ak
				stage.append({"h": hk, "a": ak, "hs": int(r["hs"]), "as": int(r["as"]), "ot": bool(r["ot"]), "winner": winner})
				next.append(winner)
			next.sort_custom(func(a, b) -> bool: return seeds.find(a) < seeds.find(b))
			rounds.append(stage)
			alive = next
		var champ := String(alive[0])
		d["cups"][group] = {"year": sy + 1, "name": "%s Champions Cup" % group, "rounds": rounds, "champion": champ,
			"from": from}
		if not d["cup_history"].has(group):
			d["cup_history"][group] = []
		(d["cup_history"][group] as Array).append({"year": sy + 1, "champion": VenueRegistry.team_name(registry, champ),
			"league": String(from.get(champ, ""))})
		var ours := false
		for k in seeds:
			if String(team(registry, String(k)).get("nation", "")) == managed:
				ours = true
		if ours:
			news.append("%s won the %s Champions Cup." % [VenueRegistry.team_name(registry, champ), group])
	return news


# ======================================================================= founding

## What it takes to found a league. kind: "pro", "junior" or "regional".
## free: {nation: {"adult": n, "junior": n}} unassigned players.
## Returns {ok, reasons, min, max, cost_per_team, partners: [{nation, teams}], pyramid, join, ...}.
static func options(world: Dictionary, ctx: Dictionary, kind: String, nation: String, free: Dictionary) -> Dictionary:
	var registry: Dictionary = ctx["registry"]
	var infra: Dictionary = ctx["infra_of"].call(nation)
	var out := {"kind": kind, "ok": false, "reasons": [], "min": int(MIN_TEAMS[kind]), "max": 0,
		"cost_per_team": float(COST_PER_TEAM[kind]), "fund": float(infra.get("fund", 0.0)), "partners": [],
		"pyramid": "", "join": "", "rinks": 0, "players": 0}
	if infra.is_empty():
		(out["reasons"] as Array).append("No hockey data for %s." % nation)
		return out
	match kind:
		"pro":
			var rinks := free_rinks(registry, infra, nation, "pro")
			var players := int(free.get(nation, {}).get("adult", 0))
			out["rinks"] = rinks
			out["players"] = players
			var city_room := VenueRegistry.nation_room(registry, infra, nation, "pro", true)
			out["max"] = mini(MAX_TEAMS, mini(mini(rinks, players / 6), city_room))
			if city_room < int(out["min"]):
				(out["reasons"] as Array).append("Only %d cities have room for another top-tier team." % city_room)
			if rinks < int(out["min"]):
				(out["reasons"] as Array).append("Needs %d rinks free to host a pro team (%d now)." % [int(out["min"]), rinks])
			if players / 6 < int(out["min"]):
				(out["reasons"] as Array).append("Needs %d unsigned adult players (%d now)." % [int(out["min"]) * 6, players])
			for l in data(world)["founded"].values():
				if String(l["structure"]) == "promrel" and String(l["scope"]) == "national" and String(l["league_type"]) == "pro" \
						and (l["countries"] as Array).has(nation):
					out["pyramid"] = String(l["pyramid"])
		"junior":
			var spare := spare_junior_teams(registry, nation)
			out["rinks"] = spare.size()
			out["players"] = int(free.get(nation, {}).get("junior", 0))
			out["max"] = mini(MAX_TEAMS, spare.size())
			out["cost_per_team"] = float(COST_PER_TEAM["junior"])
			var existing := national_league(world, nation, "junior")
			if existing != "":
				out["join"] = existing
				out["min"] = 1
				if spare.is_empty():
					(out["reasons"] as Array).append("Every junior team you've built already plays in the league. Buy junior teams in the store.")
			elif spare.size() < int(out["min"]):
				(out["reasons"] as Array).append("Needs %d junior teams from the store (%d built)." % [int(out["min"]), spare.size()])
		"regional":
			var region := region_of(nation)
			out["region"] = region
			var mine := mini(mini(4, free_rinks(registry, infra, nation, "pro")), VenueRegistry.nation_room(registry, infra, nation, "pro", false))
			out["players"] = int(free.get(nation, {}).get("adult", 0))
			mine = mini(mine, maxi(1, int(out["players"]) / 6) if int(out["players"]) >= 6 else 0)
			out["rinks"] = mine
			out["max"] = mine
			out["min"] = 1
			var existing := regional_league(world, region)
			if existing != "":
				out["join"] = existing
				if (founded(world, existing)["countries"] as Array).has(nation):
					(out["reasons"] as Array).append("You're already in the %s." % String(founded(world, existing)["name"]))
			else:
				var partner_teams := 0
				for other in ctx["nations"]:
					var o := String(other)
					if o == nation or region_of(o) != region or has_pro_team(registry, o):
						continue
					var oi: Dictionary = ctx["infra_of"].call(o)
					var n := mini(mini(2, mini(free_rinks(registry, oi, o, "pro"), int(free.get(o, {}).get("adult", 0)) / 6)),
						VenueRegistry.nation_room(registry, oi, o, "pro", false))
					if n > 0:
						(out["partners"] as Array).append({"nation": o, "teams": n})
						partner_teams += n
				if out["partners"].is_empty():
					(out["reasons"] as Array).append("No other %s nation can field a team yet." % region)
				elif partner_teams + mine < int(MIN_TEAMS["regional"]):
					(out["reasons"] as Array).append("The region can only field %d teams (needs %d)." % [partner_teams + mine, int(MIN_TEAMS["regional"])])
			if mine < 1:
				(out["reasons"] as Array).append("Needs a rink free to host a pro team and 6 unsigned adult players.")
	if int(out["max"]) >= int(out["min"]) and float(out["fund"]) + 0.00001 < float(out["cost_per_team"]) * int(out["min"]):
		(out["reasons"] as Array).append("Costs %.2f from the hockey fund." % (float(out["cost_per_team"]) * int(out["min"])))
	out["ok"] = (out["reasons"] as Array).is_empty() and int(out["max"]) >= int(out["min"])
	return out


## Rinks (of any kind) that don't host a team of this level yet.
static func free_rinks(registry: Dictionary, infra: Dictionary, nation: String, level: String) -> int:
	var rinks := 0
	for tier in VenueRegistry.TIERS:
		rinks += NationInfrastructure.count(infra, String(tier))
	var used := 0
	for t in registry.get("teams", {}).values():
		if String(t["nation"]) == nation and String(t["level"]) == level:
			used += 1
	return maxi(0, rinks - used)


static func has_pro_team(registry: Dictionary, nation: String) -> bool:
	for t in registry.get("teams", {}).values():
		if String(t["nation"]) == nation and String(t["level"]) == "pro":
			return true
	return false


## Junior teams bought in the store that don't play in a league yet.
static func spare_junior_teams(registry: Dictionary, nation: String) -> Array:
	var out: Array = []
	for t in registry.get("teams", {}).values():
		if String(t["nation"]) == nation and String(t["league_id"]) == "%s_national_junior" % nation:
			out.append(String(t["key"]))
	out.sort()
	return out


static func national_league(world: Dictionary, nation: String, level: String) -> String:
	for l in data(world)["founded"].values():
		if String(l["scope"]) == "national" and String(l["league_type"]) == level and (l["countries"] as Array).has(nation) \
				and int(l["tier"]) == 1:
			return String(l["league_id"])
	return ""


static func regional_league(world: Dictionary, region: String) -> String:
	for l in data(world)["founded"].values():
		if String(l["scope"]) == "regional" and String(l["region"]) == region:
			return String(l["league_id"])
	return ""


## Founds (or joins) a league. structure: "promrel" or "closed" (pro only).
## Returns the league id, or "" if it can't be done. charge: take the fee from the fund.
static func found(world: Dictionary, ctx: Dictionary, kind: String, nation: String, team_count: int, structure: String,
		year: int, free: Dictionary, charge: bool) -> String:
	var opt := options(world, ctx, kind, nation, free)
	if not bool(opt["ok"]):
		return ""
	team_count = clampi(team_count, int(opt["min"]), int(opt["max"]))
	var infra: Dictionary = ctx["infra_of"].call(nation)
	var cost := float(opt["cost_per_team"]) * team_count
	if charge:
		if float(infra.get("fund", 0.0)) + 0.00001 < cost:
			return ""
		infra["fund"] = snappedf(float(infra["fund"]) - cost, 0.0001)
	var d := data(world)
	var registry: Dictionary = ctx["registry"]
	var join := String(opt["join"])
	var id := join
	if id == "":
		id = "fl%d" % int(d["next_id"])
		d["next_id"] = int(d["next_id"]) + 1
		var fresh := {"league_id": id, "league_type": "junior" if kind == "junior" else "pro", "scope": "regional" if kind == "regional" else "national",
			"structure": "closed", "tier": 1, "pyramid": id, "countries": [nation], "region": region_of(nation),
			"founded_year": year, "founder": nation, "games_per_team": int(GAMES[kind]), "roster_size": 21,
			"name": "", "seeding_rank": 30}
		var level := NationInfrastructure.level_index(infra)
		if kind == "pro":
			fresh["structure"] = structure
			if structure == "promrel" and String(opt["pyramid"]) != "":
				fresh["pyramid"] = String(opt["pyramid"])
				var bottom := 1
				for l in d["founded"].values():
					if String(l["pyramid"]) == String(opt["pyramid"]):
						bottom = maxi(bottom, int(l["tier"]))
				fresh["tier"] = bottom + 1
			fresh["seeding_rank"] = clampi(28 - level * 2 + (int(fresh["tier"]) - 1) * 3, 12, 40)
			fresh["name"] = _pro_name(d, nation, fresh)
		elif kind == "junior":
			fresh["seeding_rank"] = clampi(26 - level * 2, 8, 30)
			fresh["name"] = "%s Junior Hockey League" % nation
		else:
			fresh["name"] = "%s Hockey League" % region_of(nation)
			fresh["seeding_rank"] = 30
			var countries: Array = [nation]
			for p in opt["partners"]:
				countries.append(String(p["nation"]))
			fresh["countries"] = countries
		d["founded"][id] = fresh
	var league: Dictionary = d["founded"][id]
	if kind == "regional" and not (league["countries"] as Array).has(nation):
		(league["countries"] as Array).append(nation)
	# The teams.
	if kind == "junior":
		var spare := spare_junior_teams(registry, nation)
		for i in range(mini(team_count, spare.size())):
			var t := team(registry, String(spare[i]))
			t["league_id"] = id
	else:
		var top := int(league["tier"]) == 1 and kind == "pro"
		var new_teams: Array = _new_teams(registry, infra, nation, id, team_count, top, ctx["rng"])
		if kind == "regional" and join == "":
			for p in opt["partners"]:
				var pn := String(p["nation"])
				new_teams.append_array(_new_teams(registry, ctx["infra_of"].call(pn), pn, id, int(p["teams"]), false, ctx["rng"]))
		VenueRegistry.ensure(registry, new_teams, ctx["infra_of"], "")
	fill_rosters(world, ctx)
	return id


static func _pro_name(d: Dictionary, nation: String, league: Dictionary) -> String:
	if String(league["structure"]) == "promrel":
		if int(league["tier"]) == 1:
			return "%s Premier League" % nation
		return "%s Division %d" % [nation, int(league["tier"]) - 1]
	var n := 1
	for l in d["founded"].values():
		if String(l["structure"]) == "closed" and String(l["league_type"]) == "pro" and (l["countries"] as Array).has(nation):
			n += 1
	return "%s Hockey League" % nation if n == 1 else "%s Hockey League %d" % [nation, n]


## Team records for new clubs: biggest cities first, spread out, unique names.
static func _new_teams(registry: Dictionary, infra: Dictionary, nation: String, league_id: String, n: int, top: bool,
		rng: RandomNumberGenerator) -> Array:
	var cities: Array = infra.get("cities", [])
	if cities.is_empty():
		cities = [nation]
	var taken := {}
	var names := {}
	for t in registry.get("teams", {}).values():
		if String(t["nation"]) == nation and String(t["level"]) == "pro":
			taken[String(t["city"])] = int(taken.get(String(t["city"]), 0)) + 1
		names["%s %s" % [String(t["city"]), String(t["nick"])]] = true
	var out: Array = []
	# Room left in each city for this class of team (see VenueRegistry.city_cap).
	var room := {}
	for c in cities:
		room[String(c)] = VenueRegistry.city_room(registry, nation, String(c), "pro", top)
	for i in range(n):
		var best := ""
		var best_score := -INF
		for c in range(cities.size()):
			var city := String(cities[c])
			if int(room[city]) <= 0:
				continue
			var score := -float(c) * 0.5 - float(taken.get(city, 0)) * 3.0 + rng.randf()
			if score > best_score:
				best_score = score
				best = city
		if best == "":
			break
		room[best] = int(room[best]) - 1
		taken[best] = int(taken.get(best, 0)) + 1
		var nick := ""
		for tries in range(60):
			var cand := String(VenueRegistry.NICKNAMES[rng.randi_range(0, VenueRegistry.NICKNAMES.size() - 1)])
			if not names.has("%s %s" % [best, cand]):
				nick = cand
				break
		if nick == "":
			nick = "Club %d" % (i + 1)
		names["%s %s" % [best, nick]] = true
		out.append({"league_id": league_id, "team_name": "%s %s" % [best, nick], "nick": nick, "city": best,
			"level": "pro", "top": top, "nation": nation, "new": false})
	return out


## One more team in a founded league, in the founding nation.
static func expand(world: Dictionary, ctx: Dictionary, league_id: String, charge: bool) -> bool:
	var league := founded(world, league_id)
	if league.is_empty() or String(league["league_type"]) != "pro":
		return false
	var nation := String(ctx["managed"]) if (league["countries"] as Array).has(String(ctx["managed"])) else String(league["founder"])
	var infra: Dictionary = ctx["infra_of"].call(nation)
	var registry: Dictionary = ctx["registry"]
	if free_rinks(registry, infra, nation, "pro") < 1 or (playing_leagues(registry).get(league_id, []) as Array).size() >= 24 \
			or VenueRegistry.nation_room(registry, infra, nation, "pro", int(league["tier"]) == 1) < 1:
		return false
	if charge:
		if float(infra.get("fund", 0.0)) + 0.00001 < EXPANSION_COST:
			return false
		infra["fund"] = snappedf(float(infra["fund"]) - EXPANSION_COST, 0.0001)
	var teams := _new_teams(registry, infra, nation, league_id, 1, int(league["tier"]) == 1, ctx["rng"])
	VenueRegistry.ensure(registry, teams, ctx["infra_of"], "")
	fill_rosters(world, ctx)
	return true


# ======================================================================= rosters

## Fills the founded leagues' rosters from unsigned players: the team's own
## nation first, then its region, then a few imports. Junior leagues pick first
## (15-20 year olds), then pro leagues (18+). Run after the year-end signings.
static func fill_rosters(world: Dictionary, ctx: Dictionary) -> int:
	var registry: Dictionary = ctx["registry"]
	var leagues: Array = data(world)["founded"].values()
	if leagues.is_empty():
		return 0
	leagues.sort_custom(func(a, b) -> bool:
		if String(a["league_type"]) != String(b["league_type"]):
			return String(a["league_type"]) == "junior"
		return int(a["tier"]) < int(b["tier"]))
	# Who's on each team now.
	var have := {}
	for p in ctx["pool"]:
		if String(p.current_team_name) != "":
			var k := "%s|%s" % [String(p.current_league_id), String(p.current_team_name)]
			if not have.has(k):
				have[k] = {"G": 0, "D": 0, "F": 0, "imports": 0}
			have[k][_group(p)] = int(have[k][_group(p)]) + 1
	var added := 0
	for level in ["junior", "pro"]:
		var by_nation := {}
		var by_region := {}
		var everyone := {"G": [], "D": [], "F": []}
		for p in ctx["pool"]:
			if String(p.current_league_id) != "":
				continue
			var age := int(p.age)
			if (level == "junior" and (age < 15 or age > 20)) or (level == "pro" and age < 18):
				continue
			var g := _group(p)
			var n := String(p.nation)
			var r := region_of(n)
			if not by_nation.has(n):
				by_nation[n] = {"G": [], "D": [], "F": []}
			if not by_region.has(r):
				by_region[r] = {"G": [], "D": [], "F": []}
			(by_nation[n][g] as Array).append(p)
			(by_region[r][g] as Array).append(p)
			(everyone[g] as Array).append(p)
		for lists in [by_nation, by_region, {"all": everyone}]:
			for key in lists.keys():
				for g in ["G", "D", "F"]:
					(lists[key][g] as Array).sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
		var ptr := {}
		for l in leagues:
			if String(l["league_type"]) != level:
				continue
			var keys: Array = playing_leagues(registry).get(String(l["league_id"]), [])
			# Round-robin draft, one player per team per pass, so teams stay even.
			var progress := true
			while progress:
				progress = false
				for k in keys:
					var t := team(registry, String(k))
					var sk := sim_key(t)
					if not have.has(sk):
						have[sk] = {"G": 0, "D": 0, "F": 0, "imports": 0}
					var need := ""
					for g in ["G", "D", "F"]:
						if int(have[sk][g]) < int(ROSTER[g]):
							need = g
							break
					if need == "":
						continue
					var nation := String(t["nation"])
					var p = _take(by_nation.get(nation, {}).get(need, []), "n:%s:%s" % [nation, need], ptr)
					var imported := false
					if p == null and int(have[sk]["imports"]) < int(IMPORTS[level]):
						var region := region_of(nation)
						p = _take(by_region.get(region, {}).get(need, []), "r:%s:%s" % [region, need], ptr)
						if p == null:
							p = _take(everyone[need], "a:%s" % need, ptr)
						imported = p != null
					if p == null:
						# Nobody left: the spot goes to a local amateur (not a tracked player).
						have[sk][need] = int(ROSTER[need])
						continue
					p.current_league_id = String(t["league_id"])
					p.current_league_name = String(l["name"])
					p.current_team_name = String(t["team_name"])
					have[sk][need] = int(have[sk][need]) + 1
					if imported:
						have[sk]["imports"] = int(have[sk]["imports"]) + 1
					added += 1
					progress = true
	return added


static func _take(list: Array, ptr_key: String, ptr: Dictionary):
	var i := int(ptr.get(ptr_key, 0))
	while i < list.size() and String(list[i].current_league_id) != "":
		i += 1
	ptr[ptr_key] = i + 1
	return list[i] if i < list.size() else null


static func _group(p) -> String:
	if String(p.position) == "G":
		return "G"
	return "D" if String(p.position) in ["LD", "RD"] else "F"


## Unsigned players by nation: {nation: {adult, junior}}.
static func free_players(pool: Array) -> Dictionary:
	var out := {}
	for p in pool:
		if String(p.current_league_id) != "":
			continue
		var n := String(p.nation)
		if not out.has(n):
			out[n] = {"adult": 0, "junior": 0}
		if int(p.age) >= 18:
			out[n]["adult"] = int(out[n]["adult"]) + 1
		if int(p.age) >= 15 and int(p.age) <= 20:
			out[n]["junior"] = int(out[n]["junior"]) + 1
	return out


# ======================================================================= the offseason

## AI nations found leagues, and new junior teams join their nation's junior league.
static func _offseason(world: Dictionary, ctx: Dictionary, year: int) -> Array:
	var news: Array = []
	var registry: Dictionary = ctx["registry"]
	var rng: RandomNumberGenerator = ctx["rng"]
	var managed := String(ctx["managed"])
	var free := free_players(ctx["pool"])
	for nation in ctx["nations"]:
		var n := String(nation)
		# New junior teams join the junior league (the managed nation's too: they were bought for it).
		var junior := national_league(world, n, "junior")
		if junior != "":
			for k in spare_junior_teams(registry, n):
				team(registry, String(k))["league_id"] = junior
		if n == managed:
			continue
		if junior == "" and spare_junior_teams(registry, n).size() >= int(MIN_TEAMS["junior"]):
			var id := found(world, ctx, "junior", n, MAX_TEAMS, "closed", year, free, false)
			if id != "":
				news.append(_founded_news(world, id, managed))
		if not has_pro_team(registry, n) and rng.randf() < 0.5:
			var o := options(world, ctx, "pro", n, free)
			if bool(o["ok"]):
				var structure := "closed" if region_of(n) in ["North America", "Latin America"] else "promrel"
				var id := found(world, ctx, "pro", n, mini(int(o["max"]), 10), structure, year, free, false)
				if id != "":
					news.append(_founded_news(world, id, managed))
					free = free_players(ctx["pool"])
	# Regions where several small nations could share a league.
	var done := {}
	for nation in ctx["nations"]:
		var n := String(nation)
		var region := region_of(n)
		if n == managed or done.has(region) or regional_league(world, region) != "" or has_pro_team(registry, n):
			continue
		done[region] = true
		if rng.randf() < 0.35:
			var o := options(world, ctx, "regional", n, free)
			if bool(o["ok"]):
				var id := found(world, ctx, "regional", n, int(o["max"]), "closed", year, free, false)
				if id != "":
					news.append(_founded_news(world, id, managed))
	fill_rosters(world, ctx)
	return news


static func _founded_news(world: Dictionary, id: String, managed: String) -> String:
	var l := founded(world, id)
	var region := region_of(managed)
	if not (l["countries"] as Array).has(managed) and String(l["region"]) != region:
		return ""
	return "New league: the %s is founded." % String(l["name"])


static func _name(ctx: Dictionary, id: String) -> String:
	return String(ctx["info"].call(id).get("name", id))
