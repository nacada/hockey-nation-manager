class_name PlayerMarket
extends RefCounted
## The off-season, run at each year end instead of re-seeding every roster:
##   1. Contracts run out. Teams keep the players they want, if the player wants
##      to stay (morale, Loyal / Greedy, a league too weak for him...).
##   2. Junior draft: junior teams fill up with 15-17 year olds from their own
##      countries (worst teams pick first; a couple of imports each).
##   3. Free agency, best players first. Each picks the best team that wants him:
##      a stronger league pulls (players go abroad), home pulls too (and more so
##      after 30, when players come home). Import limits per league.
##   4. Leftover spots go to the best players still available.
## Then: seasons played in each country (4 seasons = naturalized, a second
## nationality) and who plays for which national team.

const POSITION_SLOTS := {"G": 3, "LD": 4, "RD": 4, "C": 4, "LW": 4, "RW": 4}
const JUNIOR_MAX_AGE := 20
const DRAFT_MAX_AGE := 17
const JUNIOR_IMPORTS := 2
const NATURALIZE_SEASONS := 4
const NATIONAL_SQUAD := 23
## Nobody below this ability gets a league contract, even to fill a gap (as at the start).
const MIN_LEAGUE_ABILITY := 46.0
## Junior teams only draft 15-17 year olds at least this good.
const MIN_DRAFT_ABILITY := 42.0

var _rng: RandomNumberGenerator


func _init(rng: RandomNumberGenerator) -> void:
	_rng = rng


## leagues: the real leagues (LeagueDatabase rows). registry: VenueRegistry (team names).
## seasons: LeagueSystem seasons (last standings, for the draft order).
## sign: Callable(player) that writes a new contract. Returns {news: [...], moves, re_signed, released}.
func run(pool: Array, leagues: Array, registry: Dictionary, seasons: Dictionary, sign: Callable, managed: String,
		founded: Dictionary) -> Dictionary:
	var news: Array = []
	var before := {}
	for p in pool:
		before[int(p.id)] = "%s|%s" % [String(p.current_league_id), String(p.current_team_name)]

	# Teams of the real leagues and who is on them.
	var by_id := {}
	for l in leagues:
		by_id[String(l["league_id"])] = l
	var teams := {}
	for l in leagues:
		for i in range(int(l.get("team_count", 0))):
			var key := "%s|Team %02d" % [String(l["league_id"]), i + 1]
			teams[key] = {"league": l, "name": "Team %02d" % (i + 1), "roster": [], "imports": 0}
	for p in pool:
		var key := "%s|%s" % [String(p.current_league_id), String(p.current_team_name)]
		if teams.has(key):
			(teams[key]["roster"] as Array).append(p)
	var level := _league_levels(leagues, teams)

	# 1. Contracts.
	var released := 0
	var re_signed := 0
	for p in pool:
		if String(p.current_league_id) == "" or int(p.contract_years_remaining) > 0:
			continue
		var league: Dictionary = by_id.get(String(p.current_league_id), founded.get(String(p.current_league_id), {}))
		var key := "%s|%s" % [String(p.current_league_id), String(p.current_team_name)]
		var junior := String(league.get("league_type", "pro")) == "junior"
		var stays := false
		if not (junior and int(p.age) > JUNIOR_MAX_AGE):
			stays = _team_wants(p, teams.get(key, {}), float(level.get(String(p.current_league_id), 50.0))) \
				and _rng.randf() < _will_stay(p, league, float(level.get(String(p.current_league_id), 50.0)))
		if stays:
			sign.call(p)
			re_signed += 1
		else:
			if teams.has(key):
				(teams[key]["roster"] as Array).erase(p)
			_release(p)
			released += 1

	# Import counts after the releases.
	for key in teams.keys():
		var t: Dictionary = teams[key]
		var countries: Array = t["league"].get("countries", [])
		t["imports"] = 0
		for p in t["roster"]:
			if not countries.has(String(p.nation)):
				t["imports"] = int(t["imports"]) + 1

	# 2. Junior draft.
	var free: Array = []
	for p in pool:
		if String(p.current_league_id) == "":
			free.append(p)
	free.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
	var drafted := _junior_draft(free, teams, seasons, sign)
	if drafted > 0 and managed != "":
		var ours := 0
		for p in pool:
			if String(p.nation) == managed and int(p.age) <= DRAFT_MAX_AGE and before.get(int(p.id), "|") == "|" \
					and String(p.current_league_id) != "":
				ours += 1
		if ours > 0:
			news.append("Junior draft: %d of your teenagers were picked by junior teams." % ours)

	# 3. Free agency for the pro leagues, best players first.
	free = free.filter(func(p) -> bool: return String(p.current_league_id) == "" and int(p.age) >= 18)
	var moves: Array = []
	for p in free:
		var key := _best_offer(p, teams, level, true)
		if key == "":
			continue
		_join(p, teams[key], sign)
		moves.append(p)
	# 4. Spots nobody good enough took: the best still available (like before).
	for key in teams.keys():
		var t: Dictionary = teams[key]
		if String(t["league"].get("league_type", "pro")) == "junior":
			continue
		for pos in POSITION_SLOTS.keys():
			var open := _open(t, String(pos))
			for p in free:
				if open <= 0:
					break
				if String(p.current_league_id) != "" or String(p.position) != String(pos) or not _import_ok(t, p):
					continue
				_join(p, t, sign)
				moves.append(p)
				open -= 1

	# News: the managed nation's players who moved abroad or came home.
	var abroad := 0
	var home := 0
	for p in moves:
		if String(p.nation) != managed:
			continue
		var countries: Array = by_id.get(String(p.current_league_id), {}).get("countries", [])
		var was: String = before.get(int(p.id), "|")
		var was_league := was.split("|")[0]
		var was_home: bool = (by_id.get(was_league, {}).get("countries", []) as Array).has(managed)
		if not countries.has(managed) and float(p.current_ability) >= 55.0:
			abroad += 1
			if abroad <= 3:
				news.append("%s (%s, %d) signs abroad: %s." % [p.get_full_name(), String(p.position), int(p.age),
					String(p.current_league_name)])
		elif countries.has(managed) and was_league != "" and not was_home:
			home += 1
			if home <= 3:
				news.append("%s comes home to the %s." % [p.get_full_name(), String(p.current_league_name)])
	if abroad > 3:
		news.append("%d more of your players signed abroad." % (abroad - 3))

	# Seasons together and seasons in each country.
	for p in pool:
		var now := "%s|%s" % [String(p.current_league_id), String(p.current_team_name)]
		p.team_seasons = int(p.team_seasons) + 1 if now == String(before.get(int(p.id), "")) and String(p.current_league_id) != "" else 0
	news.append_array(nationality_year(pool, by_id, founded, managed))
	return {"news": news, "moves": moves.size(), "re_signed": re_signed, "released": released, "drafted": drafted}


# ======================================================================= contracts

func _release(p) -> void:
	p.current_league_id = ""
	p.current_league_name = ""
	p.current_team_name = ""
	p.team_seasons = 0


## The team keeps a player who's in the better half at his position, or a young one good enough for the league.
func _team_wants(p, team: Dictionary, league_level: float) -> bool:
	if int(p.age) >= 37:
		return _rng.randf() < 0.2
	var ability := float(p.current_ability)
	if team.is_empty():
		return ability >= league_level - 12.0
	var same: Array = []
	for o in team["roster"]:
		if String(o.position) == String(p.position):
			same.append(float(o.current_ability))
	same.sort()
	var median: float = float(same[same.size() / 2]) if not same.is_empty() else league_level
	if ability >= median - 2.0:
		return true
	return int(p.age) <= 22 and ability >= league_level - 10.0


## Chance he signs again: morale, loyalty, money, and whether the league is beneath him.
func _will_stay(p, league: Dictionary, league_level: float) -> float:
	var chance := 0.6 + (float(p.morale) - 0.6) * 1.2 + minf(4.0, float(p.team_seasons)) * 0.03
	if p.has_character_trait("loyal"):
		chance += 0.25
	if p.has_character_trait("greedy"):
		chance -= 0.25
	if (league.get("countries", []) as Array).has(String(p.nation)):
		chance += 0.1
	if float(p.current_ability) > league_level + 8.0:
		chance -= 0.3 + (0.1 if p.has_character_trait("ambitious") else 0.0)
	return clampf(chance, 0.05, 0.97)


# ======================================================================= draft and free agency

## Junior teams (real junior leagues) pick 15-17 year olds, worst teams first.
func _junior_draft(free: Array, teams: Dictionary, seasons: Dictionary, sign: Callable) -> int:
	var order: Array = []
	for key in teams.keys():
		if String(teams[key]["league"].get("league_type", "pro")) == "junior":
			order.append(key)
	if order.is_empty():
		return 0
	# Worst first: last season's standings (bottom = early pick), unknown = random.
	var rank := {}
	for key in order:
		var lid := String(key).split("|")[0]
		var s: Dictionary = seasons.get(lid, {})
		var pos := 0.5 + _rng.randf() * 0.1
		if not s.is_empty():
			var st := LeagueSystem.standings_order(s)
			var i := st.find(key)
			if i >= 0:
				pos = float(i) / float(maxi(1, st.size()))
		rank[key] = pos
	order.sort_custom(func(a, b) -> bool: return float(rank[a]) > float(rank[b]))
	var drafted := 0
	var picking := true
	while picking:
		picking = false
		for key in order:
			var t: Dictionary = teams[key]
			var countries: Array = t["league"].get("countries", [])
			var pick = null
			for p in free:
				if String(p.current_league_id) != "" or int(p.age) > DRAFT_MAX_AGE or int(p.age) < 15:
					continue
				if float(p.current_ability) < MIN_DRAFT_ABILITY:
					continue
				if _open(t, String(p.position)) <= 0:
					continue
				var domestic := countries.has(String(p.nation))
				if not domestic and int(t["imports"]) >= JUNIOR_IMPORTS:
					continue
				pick = p
				break
			if pick == null:
				continue
			_join(pick, t, sign)
			drafted += 1
			picking = true
	return drafted


## The team a free agent signs with ("" = none wants him / suits him).
func _best_offer(p, teams: Dictionary, level: Dictionary, strict: bool) -> String:
	var best := ""
	var best_score := -INF
	var ability := float(p.current_ability)
	var by_league := {}
	for key in teams.keys():
		var t: Dictionary = teams[key]
		var l: Dictionary = t["league"]
		var lid := String(l["league_id"])
		if String(l.get("league_type", "pro")) == "junior":
			if int(p.age) > JUNIOR_MAX_AGE or int(p.age) < 18:
				continue
		elif bool(l.get("under_20_only", false)) and int(p.age) >= 20:
			continue
		if _open(t, String(p.position)) <= 0 or not _import_ok(t, p):
			continue
		var lv := float(level.get(lid, 50.0))
		if ability < MIN_LEAGUE_ABILITY:
			continue
		if strict and ability < lv - 10.0:
			continue
		# One team per league: the one with the most room at his position.
		if by_league.has(lid) and _open(teams[by_league[lid]], String(p.position)) >= _open(t, String(p.position)):
			continue
		by_league[lid] = key
	for lid in by_league.keys():
		var t: Dictionary = teams[by_league[lid]]
		var l: Dictionary = t["league"]
		var lv := float(level.get(String(lid), 50.0))
		var countries: Array = l.get("countries", [])
		var score := lv * (1.25 if p.has_character_trait("greedy") else 1.0)
		# Playing time: a league far above him means sitting in the press box.
		score -= maxf(0.0, lv - ability) * 1.5
		if countries.has(String(p.nation)):
			score += 6.0 + (6.0 if int(p.age) >= 31 else 0.0) + (4.0 if p.has_character_trait("loyal") else 0.0)
		elif not countries.is_empty() and LeagueSystem.region_of(String(countries[0])) == LeagueSystem.region_of(String(p.nation)):
			score += 2.0
		score += _rng.randf() * 2.0
		if score > best_score:
			best_score = score
			best = String(by_league[lid])
	return best


func _join(p, t: Dictionary, sign: Callable) -> void:
	var l: Dictionary = t["league"]
	p.current_league_id = String(l["league_id"])
	p.current_league_name = String(l.get("name", ""))
	p.current_team_name = String(t["name"])
	p.team_seasons = 0
	(t["roster"] as Array).append(p)
	if not (l.get("countries", []) as Array).has(String(p.nation)):
		t["imports"] = int(t["imports"]) + 1
	sign.call(p)


func _open(t: Dictionary, position: String) -> int:
	var n := 0
	for p in t["roster"]:
		if String(p.position) == position:
			n += 1
	return int(POSITION_SLOTS.get(position, 0)) - n


## Import limit: the league's minimum share of domestic players, per team.
func _import_ok(t: Dictionary, p) -> bool:
	var l: Dictionary = t["league"]
	if (l.get("countries", []) as Array).has(String(p.nation)):
		return true
	var roster := 0
	for v in POSITION_SLOTS.values():
		roster += int(v)
	var max_imports := int(floor(float(roster) * (1.0 - float(l.get("domestic_player_share_min", 0.0)))))
	if String(l.get("league_type", "pro")) == "junior":
		max_imports = mini(max_imports, JUNIOR_IMPORTS)
	return int(t["imports"]) < max_imports


## A league's level: the average of its teams' best 18 (or a guess from its rank when empty).
func _league_levels(leagues: Array, teams: Dictionary) -> Dictionary:
	var sums := {}
	for key in teams.keys():
		var t: Dictionary = teams[key]
		var lid := String(t["league"]["league_id"])
		var abilities: Array = []
		for p in t["roster"]:
			abilities.append(float(p.current_ability))
		abilities.sort()
		abilities.reverse()
		if abilities.size() < 10:
			continue
		var total := 0.0
		for i in range(mini(18, abilities.size())):
			total += float(abilities[i])
		if not sums.has(lid):
			sums[lid] = [0.0, 0]
		sums[lid][0] = float(sums[lid][0]) + total / float(mini(18, abilities.size()))
		sums[lid][1] = int(sums[lid][1]) + 1
	var out := {}
	for l in leagues:
		var lid := String(l["league_id"])
		if sums.has(lid) and int(sums[lid][1]) > 0:
			out[lid] = float(sums[lid][0]) / float(sums[lid][1])
		else:
			out[lid] = clampf(80.0 - float(l.get("seeding_rank", 20)) * 1.5, 35.0, 80.0)
	return out


# ======================================================================= nationality

## Once a year: league seasons count toward naturalization (4 in a country = a
## second nationality), and unlocked dual nationals pick the national team they'd make.
func nationality_year(pool: Array, by_id: Dictionary, founded: Dictionary, managed: String) -> Array:
	var news: Array = []
	for p in pool:
		if String(p.current_league_id) == "" or int(p.age) < 18:
			continue
		var league: Dictionary = by_id.get(String(p.current_league_id), founded.get(String(p.current_league_id), {}))
		var countries: Array = league.get("countries", [])
		if countries.is_empty():
			continue
		var country := String(countries[0])
		p.seasons_in[country] = int(p.seasons_in.get(country, 0)) + 1
		if country != String(p.nation) and not p.other_nations.has(country) and not p.national_locked \
				and int(p.seasons_in[country]) >= NATURALIZE_SEASONS:
			p.other_nations.append(country)
			if country == managed:
				news.append("%s (%s, %s) is now eligible to play for %s." % [p.get_full_name(), String(p.position),
					String(p.nation), country])
	# Who'd make which national team: the best 23 by ability of each nation's pool.
	var ranked := {}
	for p in pool:
		var n: String = p.sporting_nation()
		if not ranked.has(n):
			ranked[n] = []
		(ranked[n] as Array).append(float(p.current_ability))
	var cut := {}
	for n in ranked.keys():
		var a: Array = ranked[n]
		a.sort()
		a.reverse()
		cut[n] = float(a[mini(NATIONAL_SQUAD, a.size()) - 1]) if not a.is_empty() else 0.0
	for p in pool:
		if p.national_locked or p.other_nations.is_empty():
			continue
		var ability := float(p.current_ability)
		if ability >= float(cut.get(String(p.nation), 0.0)):
			if p.represents != "":
				p.represents = ""
			continue
		for other in p.other_nations:
			if ability >= float(cut.get(String(other), 999.0)) and p.represents != String(other):
				p.represents = String(other)
				if String(other) == managed:
					news.append("%s (%s, born in %s) will play for %s." % [p.get_full_name(), String(p.position),
						String(p.nation), String(other)])
				break
	return news
