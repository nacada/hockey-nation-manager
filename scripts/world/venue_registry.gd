class_name VenueRegistry
extends RefCounted
## Every rink can host one team of each level: youth, junior, senior, pro.
## Youth and senior teams stay counts (minor hockey associations and beer
## leagues in the Nation store). Junior and pro teams get a name, a city and a
## named home rink ("venue"). Rinks only get a name once they host such a team,
## so even Canada only has a few hundred venue records.
##
## Rinks come from the nation's infrastructure counts: a venue of a tier can only
## exist while the nation owns that many rinks of the tier. A pro team can call an
## outdoor rink home (like 1910s Canada); its games carry a weather risk.
##
## State lives in the world (world_state["venues"], saved):
##   {teams: {team_key: {key, league_id, team_name, level, nation, city, nick, venue_id}},
##    venues: {venue_id: {id, nation, city, tier, name, seats, slots: {junior: key, pro: key}}},
##    pending: [team_key...]  (the managed nation's teams waiting for a home), next_id}
## team_key is "<league_id>|<team name in the sim>", e.g. "shl|Team 03".

const TIERS := ["massive_arena", "big_arena", "small_arena", "complex", "indoor_rink", "outdoor_rink"]
const TIER_NAMES := {"massive_arena": "Massive arena", "big_arena": "Big arena", "small_arena": "Small arena",
	"complex": "Multi-pad complex", "indoor_rink": "Indoor sheet", "outdoor_rink": "Outdoor rink"}
const SEATS := {"massive_arena": [17000, 21500], "big_arena": [10000, 14500], "small_arena": [2000, 7000],
	"complex": [600, 2500], "indoor_rink": [200, 1500], "outdoor_rink": [300, 600]}
## Where a team would rather play, best first.
const PREFERENCE := {
	"pro_top": ["massive_arena", "big_arena", "small_arena", "complex", "indoor_rink", "outdoor_rink"],
	"pro": ["small_arena", "big_arena", "complex", "indoor_rink", "massive_arena", "outdoor_rink"],
	"junior": ["small_arena", "indoor_rink", "complex", "big_arena", "outdoor_rink", "massive_arena"]}
const NICKNAMES := ["Wolves", "Bears", "Lynx", "Eagles", "Stars", "Kings", "Tigers", "Blades", "Storm", "Ravens",
	"Hawks", "Frost", "Pioneers", "Comets", "Thunder", "Huskies", "Owls", "Falcons", "Bison", "Moose", "Vikings",
	"Knights", "Pirates", "Rangers", "Sharks", "Lions", "Foxes", "Cougars", "Rockets", "Flyers", "Steelers",
	"Miners", "Lumberjacks", "Polar Bears", "Penguins", "Eskimos", "Northmen", "Avalanche", "Blizzard", "Glaciers"]
const VENUE_WORDS := {"Norway": "Ishall", "Sweden": "Ishall", "Finland": "Areena", "Germany": "Eisstadion",
	"Austria": "Eishalle", "Switzerland": "Eishalle", "Czechia": "Zimní stadion", "Slovakia": "Zimný štadión",
	"Russia": "Ice Palace", "Belarus": "Ice Palace", "Latvia": "Ledus halle", "Denmark": "Skøjtehal",
	"France": "Patinoire", "Italy": "Palaghiaccio", "Poland": "Lodowisko", "Hungary": "Jégcsarnok"}


# ======================================================================= build

## Makes sure every junior and pro team has a name, a city and a home.
## teams: [{league_id, team_name, level ("junior"/"pro"), top (bool), nation}] from the world.
static func ensure(registry: Dictionary, teams: Array, infra_of: Callable, managed_nation: String) -> Dictionary:
	# The first build is the real world as it is: teams that need a better rink than
	# the nation's starting counts allow get one, added as already existing.
	var first_build := not registry.has("teams")
	if first_build:
		registry["teams"] = {}
		registry["venues"] = {}
		registry["pending"] = []
		registry["next_id"] = 1
	for t in teams:
		var key := "%s|%s" % [String(t["league_id"]), String(t["team_name"])]
		if registry["teams"].has(key):
			continue
		var nation := String(t["nation"])
		var infra: Dictionary = infra_of.call(nation)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(key)
		var city := String(t.get("city", ""))
		if city == "":
			city = _pick_city(registry, infra, nation, String(t["level"]), rng, bool(t.get("top", false)))
		var team := {"key": key, "league_id": String(t["league_id"]), "team_name": String(t["team_name"]),
			"level": String(t["level"]), "top": bool(t.get("top", false)), "nation": nation, "city": city,
			"nick": String(t.get("nick", NICKNAMES[rng.randi_range(0, NICKNAMES.size() - 1)])), "venue_id": ""}
		registry["teams"][key] = team
		# New teams of the managed nation wait for the player to pick a home; the rest move in.
		if nation == managed_nation and bool(t.get("new", false)):
			(registry["pending"] as Array).append(key)
		else:
			if first_build:
				_grandfather(registry, team, infra)
			auto_home(registry, team, infra, rng)
	return registry


## Adds the rink a team really plays in to the nation's starting infrastructure.
static func _grandfather(registry: Dictionary, team: Dictionary, infra: Dictionary) -> void:
	if infra.is_empty():
		return
	var want := "small_arena"
	if bool(team["top"]) and NationInfrastructure.count(infra, "big_arena") < NationInfrastructure.cap(infra, "big_arena"):
		want = "big_arena"
	if bool(team["top"]) and NationInfrastructure.count(infra, "massive_arena") < NationInfrastructure.cap(infra, "massive_arena"):
		want = "massive_arena"
	if unnamed(registry, infra, String(team["nation"]), want) > 0:
		return
	if NationInfrastructure.count(infra, "indoor_rink") == 0:
		infra["counts"]["indoor_rink"] = 1
		infra["base"]["indoor_rink"] = 1
	infra["counts"][want] = NationInfrastructure.count(infra, want) + 1
	infra["base"][want] = int(infra["base"].get(want, 0)) + 1


static func _pick_city(registry: Dictionary, infra: Dictionary, nation: String, level: String, rng: RandomNumberGenerator, top: bool = false) -> String:
	var cities: Array = infra.get("cities", [])
	if cities.is_empty():
		return nation
	# Bigger cities first (the list is sorted by size), but spread teams out: cities
	# that already have a team at this level are less likely.
	var taken := {}
	for tm in registry["teams"].values():
		if String(tm["nation"]) == nation and String(tm["level"]) == level:
			taken[String(tm["city"])] = int(taken.get(String(tm["city"]), 0)) + 1
	var best := String(cities[0])
	var best_score := -INF
	for i in range(cities.size()):
		var c := String(cities[i])
		var score := -float(i) * 0.6 - float(taken.get(c, 0)) * 2.5 + rng.randf() * 2.0
		# Full cities only if every city is full (the real leagues as they are).
		if city_room(registry, nation, c, level, top) <= 0:
			score -= 1000.0
		if score > best_score:
			best_score = score
			best = c
	return best


# ======================================================================= city caps

## People per extra team in one city: one team per town at each level always, plus
## one more per 1.5 million people for top-tier pro teams (Stockholm has one SHL
## team, Melbourne two AIHL teams) and per 300,000 for lower pro tiers and juniors.
const PEOPLE_PER_EXTRA_TOP := 1500.0   # thousands
const PEOPLE_PER_EXTRA := 300.0        # thousands


## City size in thousands of people (cities.json; 100 if unknown).
static func city_pop_k(nation: String, city: String) -> float:
	for c in HockeyTowns.cities({}, nation):
		if String(c["city"]) == city:
			return float(c["pop"])
	return 100.0


## The most teams of a class (level, top tier or not) one city can hold.
static func city_cap(nation: String, city: String, level: String, top: bool) -> int:
	var per := PEOPLE_PER_EXTRA_TOP if level == "pro" and top else PEOPLE_PER_EXTRA
	return 1 + int(city_pop_k(nation, city) / per)


static func teams_in_city(registry: Dictionary, nation: String, city: String, level: String, top: bool) -> int:
	var n := 0
	for t in registry.get("teams", {}).values():
		if String(t["nation"]) == nation and String(t["city"]) == city and String(t["level"]) == level \
				and (level != "pro" or bool(t.get("top", false)) == top):
			n += 1
	return n


static func city_room(registry: Dictionary, nation: String, city: String, level: String, top: bool) -> int:
	return city_cap(nation, city, level, top) - teams_in_city(registry, nation, city, level, top)


## How many more teams of this class the whole nation's cities can take.
static func nation_room(registry: Dictionary, infra: Dictionary, nation: String, level: String, top: bool) -> int:
	var room := 0
	for c in infra.get("cities", [nation]):
		room += maxi(0, city_room(registry, nation, String(c), level, top))
	return room


# ======================================================================= rinks

## How many rinks of a tier the nation owns but hasn't named yet (free to become venues).
static func unnamed(registry: Dictionary, infra: Dictionary, nation: String, tier: String) -> int:
	var named := 0
	for v in registry.get("venues", {}).values():
		if String(v["nation"]) == nation and String(v["tier"]) == tier:
			named += 1
	return NationInfrastructure.count(infra, tier) - named


## Venues of a tier in a city with a free slot for the level.
static func open_venues(registry: Dictionary, nation: String, city: String, tier: String, level: String) -> Array:
	var out: Array = []
	for v in registry.get("venues", {}).values():
		if String(v["nation"]) == nation and String(v["city"]) == city and String(v["tier"]) == tier \
				and String(v["slots"].get(level, "")) == "":
			out.append(v)
	return out


## Tiers the team could move into right now: [{tier, venue_id ("" = a new venue), label}].
static func home_options(registry: Dictionary, team: Dictionary, infra: Dictionary) -> Array:
	var out: Array = []
	var level := String(team["level"])
	for tier in TIERS:
		var here := open_venues(registry, String(team["nation"]), String(team["city"]), String(tier), level)
		if not here.is_empty():
			var v: Dictionary = here[0]
			out.append({"tier": String(tier), "venue_id": String(v["id"]), "label": "%s · %s seats" % [String(v["name"]), _n(int(v["seats"]))]})
		elif unnamed(registry, infra, String(team["nation"]), String(tier)) > 0:
			out.append({"tier": String(tier), "venue_id": "", "label": "New %s in %s" % [String(TIER_NAMES[tier]).to_lower(), String(team["city"])]})
	return out


static func auto_home(registry: Dictionary, team: Dictionary, infra: Dictionary, rng: RandomNumberGenerator) -> void:
	var pref: Array = PREFERENCE["junior"] if String(team["level"]) == "junior" else (PREFERENCE["pro_top"] if bool(team["top"]) else PREFERENCE["pro"])
	for tier in pref:
		var here := open_venues(registry, String(team["nation"]), String(team["city"]), String(tier), String(team["level"]))
		if not here.is_empty():
			move(registry, team, String(here[0]["id"]), String(tier), infra, rng)
			return
		if unnamed(registry, infra, String(team["nation"]), String(tier)) > 0:
			move(registry, team, "", String(tier), infra, rng)
			return
	# No rinks at all in the nation: the team plays on a frozen pond that isn't counted anywhere.
	move(registry, team, "", "outdoor_rink", infra, rng)


## Moves a team into a venue (venue_id "" = name a new rink of the tier in the team's city).
static func move(registry: Dictionary, team: Dictionary, venue_id: String, tier: String, _infra: Dictionary, rng: RandomNumberGenerator = null) -> void:
	var level := String(team["level"])
	var old_id := String(team.get("venue_id", ""))
	if old_id != "" and registry["venues"].has(old_id):
		registry["venues"][old_id]["slots"][level] = ""
	if venue_id == "":
		if rng == null:
			rng = RandomNumberGenerator.new()
			rng.seed = hash(String(team["key"]) + tier)
		var id := "v%d" % int(registry["next_id"])
		registry["next_id"] = int(registry["next_id"]) + 1
		var seats_range: Array = SEATS[tier]
		registry["venues"][id] = {"id": id, "nation": String(team["nation"]), "city": String(team["city"]), "tier": tier,
			"name": _venue_name(registry, String(team["nation"]), String(team["city"]), tier),
			"seats": rng.randi_range(int(seats_range[0]), int(seats_range[1])), "slots": {"junior": "", "pro": ""}}
		venue_id = id
	registry["venues"][venue_id]["slots"][level] = String(team["key"])
	team["venue_id"] = venue_id
	(registry["pending"] as Array).erase(String(team["key"]))


static func _venue_name(registry: Dictionary, nation: String, city: String, tier: String) -> String:
	var word := String(VENUE_WORDS.get(nation, "Arena"))
	if tier == "outdoor_rink":
		word = "Outdoor Rink"
	elif tier in ["indoor_rink", "complex"] and word == "Arena":
		word = "Ice Rink"
	var name := "%s %s" % [city, word]
	var n := 1
	for v in registry["venues"].values():
		if String(v["city"]) == city and String(v["name"]).begins_with(name):
			n += 1
	return name if n == 1 else "%s %d" % [name, n]


# ======================================================================= reading

static func team_name(registry: Dictionary, key: String) -> String:
	var t: Dictionary = registry.get("teams", {}).get(key, {})
	if t.is_empty():
		return key.get_slice("|", 1)
	return "%s %s" % [String(t["city"]), String(t["nick"])]


static func venue_of(registry: Dictionary, key: String) -> Dictionary:
	var t: Dictionary = registry.get("teams", {}).get(key, {})
	return registry.get("venues", {}).get(String(t.get("venue_id", "")), {})


## Average crowd: seats x how full they get (hockey interest, league level, outdoor weather).
static func crowd(venue: Dictionary, team: Dictionary, interest: float) -> int:
	if venue.is_empty():
		return 0
	var fill := 0.35 + interest * 0.5 + (0.15 if bool(team.get("top", false)) else 0.0) - (0.1 if String(team["level"]) == "junior" else 0.0)
	return int(float(venue["seats"]) * clampf(fill, 0.2, 0.98))


static func teams_in(registry: Dictionary, nation: String) -> Array:
	var out: Array = []
	for t in registry.get("teams", {}).values():
		if String(t["nation"]) == nation:
			out.append(t)
	return out


static func venues_in_city(registry: Dictionary, nation: String, city: String) -> Array:
	var out: Array = []
	for v in registry.get("venues", {}).values():
		if String(v["nation"]) == nation and String(v["city"]) == city:
			out.append(v)
	out.sort_custom(func(a, b) -> bool: return TIERS.find(String(a["tier"])) < TIERS.find(String(b["tier"])))
	return out


## Junior and pro teams hosted at each tier: {tier: {junior: n, pro: n}}.
static func hosted_by_tier(registry: Dictionary, nation: String) -> Dictionary:
	var out := {}
	for tier in TIERS:
		out[tier] = {"junior": 0, "pro": 0}
	for v in registry.get("venues", {}).values():
		if String(v["nation"]) != nation:
			continue
		for level in ["junior", "pro"]:
			if String(v["slots"].get(level, "")) != "":
				out[String(v["tier"])][level] = int(out[String(v["tier"])][level]) + 1
	return out


static func _n(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out
