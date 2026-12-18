class_name LineChemistry
extends RefCounted
## Chemistry between two players, 0-100. It rises with games played together and
## fades with time apart:
##   games together this season (same club)        count in full
##   games together in a past season (same team)    x 0.7 for every season since
##   national team games together                   x 1.5, then x 0.7 per year since the last
##   all of that: 100 x (1 - e^(-games / 50))       about 63 after 50 recent games
##   grew up in the same minor hockey club           +25 if born within a year of each other
##                                                   (+8 otherwise), fading slowly after 18
## A line or pair's chemistry is the average of its pairs (0-1). In a game a unit
## gets up to CHEM_BONUS (5%) more offence and defence.
##
## refresh(world, pool) once a month (and on load) gives it this season's games.

const CHEM_BONUS := 0.05
const SEASON_FADE := 0.7
const GAMES_SCALE := 50.0
const INTL_WEIGHT := 1.5
const YOUTH_MATES := 25.0
const YOUTH_CLUB := 8.0
const UNKNOWN_GAMES := 30

static var _pool: Array = []
static var _year := 2026
static var _season_year := 2025
static var _stamp := -1
static var _season_gp: Dictionary = {}      # pid -> [team_key, games]
static var _index_stamp := -2
static var _by_season: Dictionary = {}      # "year|league|team" -> [players]
static var _by_youth: Dictionary = {}       # youth club -> [players]
static var _by_team: Dictionary = {}        # this season's team_key -> [players]
static var _by_id: Dictionary = {}


## Current date and this season's games so far.
static func refresh(world: Dictionary, pool: Array) -> void:
	_pool = pool
	_year = int(world.get("year", 2026))
	var month := int(world.get("month", 1))
	# League seasons run October to March: the season "year" is the autumn it starts.
	_season_year = _year if month >= 8 else _year - 1
	_stamp = int(world.get("months_elapsed", 0))
	_season_gp = {}
	var season: Dictionary = HistoryBook.data(world).get("season", {})
	for lid in season.keys():
		var teams: Dictionary = season[lid]
		for tk in teams.keys():
			var lines: Dictionary = teams[tk]
			for pid in lines.keys():
				var line: Dictionary = lines[pid]
				_season_gp[int(pid)] = [String(tk), int(line.get("gp", 0)) + int(line.get("gg", 0))]


## Everything about two players' time together:
## {score (0-100), games, last (year), now (bool), youth (bool), intl (games)}.
static func detail(a, b) -> Dictionary:
	var out := {"score": 0.0, "games": 0, "last": 0, "now": false, "youth": false, "intl": 0}
	if a == null or b == null or a == b:
		return out
	var weighted := 0.0
	var games := 0
	var last := 0
	# This season, same club.
	var sa: Array = _season_gp.get(int(a.id), [])
	var sb: Array = _season_gp.get(int(b.id), [])
	if not sa.is_empty() and not sb.is_empty() and String(sa[0]) == String(sb[0]):
		var g := mini(int(sa[1]), int(sb[1]))
		weighted += float(g)
		games += g
		last = _year
		out["now"] = g > 0
	elif String(a.current_team_name) != "" and String(a.current_team_name) == String(b.current_team_name) \
			and String(a.current_league_id) == String(b.current_league_id):
		out["now"] = true
		last = _year
	# Past seasons.
	var a_seasons := {}
	var a_youth := ""
	for r in a.career_history:
		if bool(r.get("youth", false)):
			a_youth = String(r.get("team_name", ""))
		else:
			a_seasons[_season_key(r)] = _games_of(r)
	for r in b.career_history:
		if bool(r.get("youth", false)):
			if a_youth != "" and String(r.get("team_name", "")) == a_youth:
				out["youth"] = true
		elif a_seasons.has(_season_key(r)):
			var g := mini(int(a_seasons[_season_key(r)]), _games_of(r))
			var year := int(r.get("year", 0))
			weighted += float(g) * pow(SEASON_FADE, float(maxi(0, _season_year - year)))
			games += g
			last = maxi(last, year + 1)
	# National team.
	var mate: Array = a.intl_mates.get(str(int(b.id)), [])
	if not mate.is_empty():
		var g := int(mate[0])
		weighted += float(g) * INTL_WEIGHT * pow(SEASON_FADE, float(maxi(0, _year - int(mate[1]))))
		games += g
		out["intl"] = g
		last = maxi(last, int(mate[1]))
	var score := 100.0 * (1.0 - exp(-weighted / GAMES_SCALE))
	if bool(out["youth"]):
		var close := absi(int(a.birth_year) - int(b.birth_year)) <= 1
		var fade := clampf(1.0 - float(mini(int(a.age), int(b.age)) - 18) * 0.04, 0.4, 1.0)
		score += (YOUTH_MATES if close else YOUTH_CLUB) * fade
	out["score"] = clampf(score, 0.0, 100.0)
	out["games"] = games
	out["last"] = last
	return out


static func _season_key(r: Dictionary) -> String:
	return "%s|%s|%s" % [str(r.get("year", "")), String(r.get("league_name", "")), String(r.get("team_name", ""))]


static func _games_of(r: Dictionary) -> int:
	var stats: Dictionary = r.get("season_stats", {})
	return int(stats.get("games", UNKNOWN_GAMES)) if not stats.is_empty() else UNKNOWN_GAMES


## Chemistry between two players, 0-1.
static func pair(a, b) -> float:
	return float(detail(a, b)["score"]) / 100.0


## 0-1 for a group (line, pair, unit): the average of its pairs.
static func group(players: Array) -> float:
	var list: Array = []
	for p in players:
		if p != null:
			list.append(p)
	if list.size() < 2:
		return 0.0
	var total := 0.0
	var count := 0
	for i in range(list.size()):
		for j in range(i + 1, list.size()):
			total += pair(list[i], list[j])
			count += 1
	return total / float(count)


## Chemistry of each forward line and defence pair: {"lines": [..], "pairs": [..]}.
static func of_lineup(lineup: Dictionary) -> Dictionary:
	var lines: Array = []
	for line in lineup.get("lines", []):
		lines.append(group(line))
	var pairs: Array = []
	for p in lineup.get("pairs", []):
		pairs.append(group(p))
	return {"lines": lines, "pairs": pairs}


## The players someone has the most chemistry with: [{player, detail}], best first.
static func top_partners(p, count: int = 5) -> Array:
	if p == null or _pool.is_empty():
		return []
	_ensure_index()
	var candidates := {}
	var team_key := ""
	var sp: Array = _season_gp.get(int(p.id), [])
	if not sp.is_empty():
		team_key = String(sp[0])
	for other in _by_team.get(team_key, []):
		candidates[other] = true
	var current := "%s|%s" % [String(p.current_league_id), String(p.current_team_name)]
	for other in _by_team.get(current, []):
		candidates[other] = true
	for r in p.career_history:
		if bool(r.get("youth", false)):
			for other in _by_youth.get(String(r.get("team_name", "")), []):
				if absi(int(other.birth_year) - int(p.birth_year)) <= 2:
					candidates[other] = true
		else:
			for other in _by_season.get(_season_key(r), []):
				candidates[other] = true
	for k in p.intl_mates.keys():
		var other = _by_id.get(int(k))
		if other != null:
			candidates[other] = true
	candidates.erase(p)
	var rows: Array = []
	for other in candidates.keys():
		var d := detail(p, other)
		if float(d["score"]) >= 1.0:
			rows.append({"player": other, "detail": d})
	rows.sort_custom(func(x, y) -> bool: return float(x["detail"]["score"]) > float(y["detail"]["score"]))
	return rows.slice(0, mini(count, rows.size()))


## Who played where, built once a month (only when someone asks for top partners).
static func _ensure_index() -> void:
	if _index_stamp == _stamp:
		return
	_index_stamp = _stamp
	_by_season = {}
	_by_youth = {}
	_by_team = {}
	_by_id = {}
	var team_of := {}
	for pid in _season_gp.keys():
		team_of[int(pid)] = String(_season_gp[pid][0])
	for p in _pool:
		_by_id[int(p.id)] = p
		# By this season's team and by the club he's signed with now.
		for tk in [String(team_of.get(int(p.id), "")), "%s|%s" % [String(p.current_league_id), String(p.current_team_name)]]:
			if String(tk) == "" or String(tk).ends_with("|"):
				continue
			if not _by_team.has(tk):
				_by_team[tk] = []
			(_by_team[tk] as Array).append(p)
		for r in p.career_history:
			var key := String(r.get("team_name", "")) if bool(r.get("youth", false)) else _season_key(r)
			var bucket: Dictionary = _by_youth if bool(r.get("youth", false)) else _by_season
			if not bucket.has(key):
				bucket[key] = []
			(bucket[key] as Array).append(p)


## A short word for a 0-1 chemistry value.
static func label(value: float) -> String:
	if value >= 0.75:
		return "Telepathic"
	if value >= 0.5:
		return "Strong"
	if value >= 0.25:
		return "Building"
	if value > 0.05:
		return "Raw"
	return "Strangers"
