class_name NationInfrastructure
extends RefCounted
## Grassroots hockey for a whole nation, run like a store (Cookie Clicker style):
## each kind of facility or program has a count, a cap set by population (and
## climate, for outdoor ice), a price that climbs as you near the cap, and buys
## of 1, 10 or the max. What's built decides how many people play:
##   registered kids   -> bigger and better yearly intake of 15-year-olds
##   new junior teams  -> unsigned 15-20s develop as juniors, not amateurs
##   registration fees -> a bigger yearly budget (camps and the fund)
##   participation, arenas -> hockey interest (reputation, coaching)
## Two limits decide registrations: ice (rink capacity) and demand (interest,
## minor hockey, schools, role models). The buff tray shows which one bites.
##
## State (saved with the country as "infrastructure"):
##   {counts: {building: n}, base: {building: n}, projects: [{building, count, months_left}],
##    pop, cold_share, cities: [names for news], youth, adults, fund ($M), history, milestones,
##    news, base_youth, base_fees, base_budget, base_rate, base_junior_teams}

const CITIES_PATH := "res://data/cities.json"

## cost/upkeep in $M per unit, capacity in registered players per unit.
const BUILDINGS := {
	"outdoor_rink": {"name": "Outdoor rink", "cost": 0.004, "months": 1, "upkeep": 0.0005, "capacity": 60,
		"blurb": "Boards and lights at the park. Only where winters freeze."},
	"indoor_rink": {"name": "Indoor sheet", "cost": 0.45, "months": 8, "upkeep": 0.04, "capacity": 400,
		"blurb": "A community rink: year-round ice for 400 players."},
	"complex": {"name": "Multi-pad complex", "cost": 1.6, "months": 14, "upkeep": 0.12, "capacity": 1800,
		"blurb": "Four sheets under one roof for 1,800 players."},
	"youth_program": {"name": "Minor hockey association", "cost": 0.01, "months": 1, "upkeep": 0.003, "capacity": 0,
		"blurb": "Coaches and learn-to-play at a rink. Up to +60% sign-ups when every rink has one."},
	"school_program": {"name": "School hockey program", "cost": 0.02, "months": 2, "upkeep": 0.004, "capacity": 0,
		"blurb": "Sticks and skates in gym class. Up to +40% sign-ups."},
	"beer_league": {"name": "Beer league", "cost": 0.005, "months": 1, "upkeep": 0.0, "capacity": 0,
		"blurb": "Adults play late nights. Fees, volunteers, culture."},
	"junior_team": {"name": "Junior team", "cost": 0.15, "months": 4, "upkeep": 0.04, "capacity": 0,
		"blurb": "25 unsigned 15-20s play junior hockey. Role models: up to +15% sign-ups."},
	"small_arena": {"name": "Small arena", "cost": 1.2, "months": 12, "upkeep": 0.08, "capacity": 0,
		"blurb": "2,000-6,000 seats around an indoor sheet. Enough for a pro club. Tickets, +1% sign-ups."},
	"big_arena": {"name": "Big arena", "cost": 6.0, "months": 24, "upkeep": 0.3, "capacity": 300,
		"blurb": "10,000+ seats. One per city of 250,000. Tickets, +3% sign-ups, hockey interest."},
	"massive_arena": {"name": "Massive arena", "cost": 25.0, "months": 36, "upkeep": 1.0, "capacity": 300,
		"blurb": "18,000+ seats. One per city of a million. Big tickets, +5% sign-ups, hockey interest."},
}
const BUILD_ORDER := ["outdoor_rink", "indoor_rink", "complex", "youth_program", "school_program", "beer_league", "junior_team",
	"small_arena", "big_arena", "massive_arena"]
## Yearly ticket money per arena ($M), counted like fees toward the budget.
const TICKETS := {"small_arena": 0.02, "big_arena": 0.15, "massive_arena": 0.5}

const FUND_SHARE := 0.50          # share of the yearly budget paid into the development fund
const FEE_YOUTH := 0.000025       # $M per registered kid per year
const FEE_ADULT := 0.00006        # $M per beer-league player per year
const FEE_BUDGET_SHARE := 0.5     # share of fee growth that lands in the yearly budget
const YOUTH_SHARE := 0.12
const ADULT_SHARE := 0.55
const SMOOTHING := 0.08           # monthly step toward the target registration
const PRICE_CLIMB := 0.6          # price x(1 + PRICE_CLIMB * owned/cap)
const JUNIOR_TEAM_SIZE := 25
const JUNIOR_LEAGUE_MIN_TEAMS := 2

## Hockey level by registered kids per 1000 people.
const LEVELS := [
	{"name": "Emerging", "per_k": 0.0}, {"name": "Developing", "per_k": 0.5}, {"name": "Established", "per_k": 2.0},
	{"name": "Hockey Nation", "per_k": 8.0}, {"name": "Powerhouse", "per_k": 20.0}]

const MILESTONES := [
	{"id": "first_indoor", "name": "Year-round ice", "text": "the first indoor rink", "grant": 0.10},
	{"id": "youth_1k", "name": "1,000 kids", "text": "1,000 registered young players", "grant": 0.05},
	{"id": "youth_10k", "name": "10,000 kids", "text": "10,000 registered young players", "grant": 0.10},
	{"id": "youth_100k", "name": "100,000 kids", "text": "100,000 registered young players", "grant": 0.15},
	{"id": "junior_league", "name": "Junior league", "text": "two junior teams: a national junior league starts", "grant": 0.10},
	{"id": "first_complex", "name": "Four pads", "text": "the first multi-pad complex", "grant": 0.10},
	{"id": "minor_everywhere", "name": "Every rink a club", "text": "a minor hockey association at nine of every ten rinks", "grant": 0.12},
	{"id": "first_arena", "name": "Big-time building", "text": "the first big arena", "grant": 0.20},
	{"id": "hockey_nation", "name": "Hockey Nation", "text": "8 registered kids per 1,000 people", "grant": 0.25},
]

static var _city_data: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func _init(seed_value: int = 0) -> void:
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value


# ======================================================================= data

static func _load_cities() -> Dictionary:
	if not _city_data.is_empty():
		return _city_data
	var f := FileAccess.open(CITIES_PATH, FileAccess.READ)
	if f != null:
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			_city_data = parsed
	if _city_data.is_empty():
		_city_data = {"nations": {}, "aliases": {}, "nation_info": {}}
	return _city_data


static func _key(nation: String) -> String:
	var data := _load_cities()
	if (data.get("nations", {}) as Dictionary).has(nation):
		return nation
	return String((data.get("aliases", {}) as Dictionary).get(nation, nation))


## Population (people), share of people in cold climates, and city names for news.
static func nation_info(nation: String, country: Dictionary) -> Dictionary:
	var data := _load_cities()
	var key := _key(nation)
	var info: Dictionary = (data.get("nation_info", {}) as Dictionary).get(key, {})
	var pop_m := float(info.get("population_m", country.get("population_millions", 0.5 + float(country.get("population_factor", 0.18)) * 20.0)))
	var cities: Array = []
	var big := 0
	var massive := 0
	for c in (data.get("nations", {}) as Dictionary).get(key, []):
		cities.append(String(c["name"]))
		if int(c["pop"]) >= 250:
			big += 1
		if int(c["pop"]) >= 1000:
			massive += 1
	if cities.is_empty():
		cities = ["%s Capital" % nation] if pop_m < 1.0 else ["%s Capital" % nation, "Northern %s" % nation, "Southern %s" % nation, "Coastal %s" % nation]
		# Generated regions: the capital holds about a fifth of the people.
		var capital_k := pop_m * 1000.0 * 0.2
		big = (1 if capital_k >= 250.0 else 0) + (1 if pop_m >= 5.0 else 0)
		massive = 1 if capital_k >= 1000.0 else 0
	return {"pop": int(pop_m * 1000000.0), "cold_share": float(info.get("cold_share", country.get("cold_share", 0.0))), "cities": cities,
		"big_markets": big, "massive_markets": massive}


# ======================================================================= setup

## Starting infrastructure that fits the nation's hockey culture today.
func default_state(nation: String, country: Dictionary) -> Dictionary:
	var interest := clampf(float(country.get("hockey_interest", 0.05)), 0.0, 1.0)
	var strength := clampf(float(country.get("hockey_strength", 0.05)), 0.0, 1.0)
	var info := nation_info(nation, country)
	var state := {"counts": {}, "base": {}, "projects": [], "pop": int(info["pop"]), "cold_share": float(info["cold_share"]),
		"cities": info["cities"], "big_markets": int(info["big_markets"]), "massive_markets": int(info["massive_markets"]), "fund": 0.0, "history": [], "milestones": [], "news": [], "youth": 0, "adults": 0}
	var counts: Dictionary = state["counts"]
	for b in BUILD_ORDER:
		counts[b] = 0
	var coverage := pow(interest, 2.0) * _rng.randf_range(0.85, 1.1)
	counts["indoor_rink"] = int(round(float(cap(state, "indoor_rink")) * coverage))
	counts["outdoor_rink"] = int(round(float(cap(state, "outdoor_rink")) * pow(interest, 1.5)))
	counts["complex"] = int(round(float(cap(state, "complex")) * coverage * strength * 0.6))
	counts["youth_program"] = int(round(float(cap(state, "youth_program")) * minf(1.0, interest * 1.4)))
	counts["school_program"] = int(round(float(cap(state, "school_program")) * interest * 0.5))
	counts["beer_league"] = int(round(float(cap(state, "beer_league")) * interest))
	counts["junior_team"] = int(round(float(cap(state, "junior_team")) * strength * 0.8))
	counts["small_arena"] = int(round(float(cap(state, "small_arena")) * strength * strength * 0.15))
	counts["big_arena"] = int(round(float(cap(state, "big_arena")) * strength * 0.8)) if strength > 0.3 else 0
	counts["massive_arena"] = int(round(float(cap(state, "massive_arena")) * strength * 0.6)) if strength > 0.5 else 0
	for b in BUILD_ORDER:
		counts[b] = mini(int(counts[b]), cap(state, b))
	# Nothing that needs a rink (or a club) exists without one.
	if int(counts["indoor_rink"]) + int(counts["complex"]) == 0:
		counts["junior_team"] = 0
		counts["small_arena"] = 0
		counts["big_arena"] = 0
		counts["massive_arena"] = 0
	if int(counts["youth_program"]) == 0:
		counts["school_program"] = 0
	for b in BUILD_ORDER:
		state["base"][b] = int(counts[b])
	# Start at the steady state so nothing jumps on day one.
	var t := _targets(state, interest)
	state["youth"] = int(t["youth"])
	state["adults"] = int(t["adults"])
	var finances: Dictionary = country.get("program_finances", {})
	state["base_budget"] = float(finances.get("annual_budget", 0.25))
	state["fund"] = snappedf(float(state["base_budget"]) * FUND_SHARE, 0.001)
	state["base_youth"] = int(state["youth"])
	state["base_fees"] = fees(state)
	state["base_rate"] = per_thousand(state)
	state["base_junior_teams"] = int(counts["junior_team"])
	for m in MILESTONES:
		if _milestone_met(state, String(m["id"])):
			(state["milestones"] as Array).append(String(m["id"]))
	return state


# ======================================================================= model

static func count(state: Dictionary, building: String) -> int:
	return int((state.get("counts", {}) as Dictionary).get(building, 0))


static func queued(state: Dictionary, building: String) -> int:
	var n := 0
	for p in state.get("projects", []):
		if String(p["building"]) == building:
			n += int(p["count"])
	return n


## Most of a building the nation can have.
static func cap(state: Dictionary, building: String) -> int:
	var pop := float(state.get("pop", 1000000))
	var rink_units := count(state, "indoor_rink") + count(state, "complex") * 4
	match building:
		"outdoor_rink":
			return int(pop * float(state.get("cold_share", 0.0)) / 8000.0)
		"indoor_rink":
			return maxi(1, int(pop / 12000.0))
		"complex":
			return int(pop / 150000.0)
		"youth_program":
			return rink_units + int(count(state, "outdoor_rink") / 20)
		"school_program":
			return maxi(1, int(pop / 100000.0))
		"beer_league":
			return rink_units
		"junior_team":
			return int(pop / 250000.0) + 2
		"small_arena":
			return count(state, "indoor_rink")
		"big_arena":
			return int(state.get("big_markets", 0))
		"massive_arena":
			return int(state.get("massive_markets", 0))
	return 0


static func ice_capacity(state: Dictionary) -> int:
	return count(state, "outdoor_rink") * 60 + count(state, "indoor_rink") * 400 + count(state, "complex") * 1800 \
		+ (count(state, "big_arena") + count(state, "massive_arena")) * 300


## Sign-up multiplier pieces (for the buff tray too).
static func signup_boosts(state: Dictionary) -> Dictionary:
	var rink_units := maxi(1, count(state, "indoor_rink") + count(state, "complex") * 4 + int(count(state, "outdoor_rink") / 20))
	var minor := 0.6 * minf(1.0, float(count(state, "youth_program")) / float(rink_units))
	var schools := 0.4 * minf(1.0, float(count(state, "school_program")) / float(maxi(1, cap(state, "school_program"))))
	var juniors := 0.15 * minf(1.0, float(count(state, "junior_team")) / float(maxi(1, cap(state, "junior_team"))))
	var arenas := minf(0.25, 0.01 * float(count(state, "small_arena")) + 0.03 * float(count(state, "big_arena")) + 0.05 * float(count(state, "massive_arena")))
	return {"minor": minor, "schools": schools, "juniors": juniors, "arenas": arenas}


## Kids who'd play if there were ice for them, and where registrations settle.
static func _targets(state: Dictionary, interest: float) -> Dictionary:
	var pop := float(state.get("pop", 1000000))
	# Share of school-age kids who'd play: steep in interest (Canada ~13%, Norway ~1.5%, Japan ~0.2%).
	var rate := 0.0005 + 0.06 * pow(interest, 1.6)
	var boosts := signup_boosts(state)
	rate *= (1.0 + float(boosts["minor"])) * (1.0 + float(boosts["schools"])) * (1.0 + float(boosts["juniors"])) * (1.0 + float(boosts["arenas"]))
	var demand := pop * YOUTH_SHARE * rate
	var capacity := float(ice_capacity(state))
	var beer := minf(1.0, float(count(state, "beer_league")) / float(maxi(1, count(state, "indoor_rink") + count(state, "complex") * 4)))
	var adults := minf(pop * ADULT_SHARE * (0.0002 + 0.012 * pow(interest, 1.3)) * (0.3 + 1.7 * beer), capacity * (0.05 + 0.25 * beer))
	return {"youth": int(minf(demand, capacity)), "demand": int(demand), "adults": int(adults)}


static func total(state: Dictionary, key: String) -> int:
	if key in ["youth", "adults"]:
		return int(state.get(key, 0))
	return count(state, key)


## Rinks for the birth curve: outdoor + indoor + 4 per complex, plus the Puck Clicker store's
## Backyard Rinks and Indoor Arenas in your towns.
static func rinks(state: Dictionary) -> int:
	var n := count(state, "outdoor_rink") + count(state, "indoor_rink") + 4 * count(state, "complex")
	for c in (state.get("store_towns", {}) as Dictionary).values():
		var counts: Dictionary = c
		n += int(counts.get("backyard", 0)) + int(counts.get("arena", 0))
	return n


## Rinks the nation had when the career started.
static func base_rinks(state: Dictionary) -> int:
	var base: Dictionary = state.get("base", {})
	return int(base.get("outdoor_rink", 0)) + int(base.get("indoor_rink", 0)) + 4 * int(base.get("complex", 0))


static func per_thousand(state: Dictionary) -> float:
	return float(state.get("youth", 0)) / maxf(1.0, float(state.get("pop", 1000000)) / 1000.0)


## Registration fees plus arena tickets ($M a year).
static func fees(state: Dictionary) -> float:
	var sum := float(state.get("youth", 0)) * FEE_YOUTH + float(state.get("adults", 0)) * FEE_ADULT
	for b in TICKETS.keys():
		sum += float(count(state, String(b))) * float(TICKETS[b])
	return sum


## Yearly running costs of what the federation built (what was there is run by clubs and towns).
static func upkeep(state: Dictionary) -> float:
	var sum := 0.0
	var base: Dictionary = state.get("base", {})
	for b in BUILD_ORDER:
		sum += float(maxi(0, count(state, b) - int(base.get(b, 0)))) * float(BUILDINGS[b]["upkeep"])
	# Town youth programs (coaches, academies...).
	return sum + HockeyTowns.upkeep(state)


static func level_index(state: Dictionary) -> int:
	var r := per_thousand(state)
	var idx := 0
	for i in range(LEVELS.size()):
		if r >= float(LEVELS[i]["per_k"]):
			idx = i
	return idx


static func level_progress(state: Dictionary) -> float:
	var i := level_index(state)
	if i >= LEVELS.size() - 1:
		return 1.0
	var lo := float(LEVELS[i]["per_k"])
	var hi := float(LEVELS[i + 1]["per_k"])
	return clampf((per_thousand(state) - lo) / maxf(0.001, hi - lo), 0.0, 1.0)


static func junior_teams(state: Dictionary) -> int:
	return count(state, "junior_team")


static func junior_league_running(state: Dictionary) -> bool:
	return junior_teams(state) >= JUNIOR_LEAGUE_MIN_TEAMS


# ======================================================================= effects

static func _growth_ratio(state: Dictionary) -> float:
	return float(int(state.get("youth", 0)) + 200) / float(int(state.get("base_youth", 0)) + 200)


## Multiplier on how many 15-year-olds arrive each year (1.0 at the start of the career).
static func intake_multiplier(state: Dictionary) -> float:
	if state.is_empty():
		return 1.0
	return clampf(sqrt(_growth_ratio(state)), 0.6, 3.0)


## Points added to the quality of new 15-year-olds; real hockey culture caps it.
static func quality_bonus(state: Dictionary) -> float:
	if state.is_empty():
		return 0.0
	var cap_by_level: float = [3.0, 5.0, 7.0, 8.0, 8.0][level_index(state)]
	var bonus := clampf(4.0 * log(_growth_ratio(state)) / log(2.0), -3.0, cap_by_level)
	var new_teams := junior_teams(state) - int(state.get("base_junior_teams", 0))
	if junior_league_running(state) and new_teams > 0:
		bonus += minf(2.0, float(new_teams) * 0.25)
	return bonus


## Virtual junior league for unsigned 15-20s: {player_id: league Dictionary}.
## The world's real junior leagues already hold players; only teams built since the start add spots.
static func junior_assignments(nation: String, state: Dictionary, youth_players: Array) -> Dictionary:
	var out := {}
	if state.is_empty() or not junior_league_running(state):
		return out
	# Teams that play in a founded junior league carry real rosters instead.
	var spots := maxi(0, junior_teams(state) - int(state.get("base_junior_teams", 0)) - int(state.get("junior_in_leagues", 0))) * JUNIOR_TEAM_SIZE
	if spots == 0:
		return out
	var pool := youth_players.duplicate()
	pool.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
	var rank := clampi(26 - mini(junior_teams(state), 10) - level_index(state) * 2, 6, 24)
	var league := {"league_id": "%s_national_junior" % nation, "league_type": "junior", "seeding_rank": rank,
		"name": "%s Junior League" % nation}
	for i in range(mini(spots, pool.size())):
		out[int(pool[i].id)] = league
	return out


## Active effects for the buff tray: [{id, name, value, detail, good}].
static func buffs(state: Dictionary, interest: float) -> Array:
	var out: Array = []
	var t := _targets(state, interest)
	var demand := int(t["demand"])
	var capacity := ice_capacity(state)
	if demand > int(float(capacity) * 1.05):
		out.append({"id": "ice_shortage", "name": "Ice shortage", "value": "-%s" % _short(demand - capacity), "good": false,
			"detail": "%s kids want to play but there's no ice for them. Build rinks." % _short(demand - capacity)})
	elif capacity > int(float(demand) * 1.25):
		out.append({"id": "open_ice", "name": "Open ice", "value": "%d%%" % int(100.0 * float(demand) / maxf(1.0, float(capacity))),
			"good": true, "detail": "Rinks have room to spare. Demand is the limit: minor hockey, schools and role models bring kids in."})
	var boosts := signup_boosts(state)
	for entry in [["minor", "youth_program", "Minor hockey"], ["schools", "school_program", "Schools"], ["juniors", "junior_team", "Role models"], ["arenas", "big_arena", "Arenas"]]:
		var v := float(boosts[String(entry[0])])
		if v > 0.0:
			out.append({"id": String(entry[1]), "name": String(entry[2]), "value": "+%d%%" % int(round(v * 100.0)), "good": true,
				"detail": "+%d%% kids signing up." % int(round(v * 100.0))})
	var cold := float(state.get("cold_share", 0.0))
	if cold >= 0.05:
		out.append({"id": "cold", "name": "Frozen ponds", "value": "%d%%" % int(round(cold * 100.0)), "good": true,
			"detail": "%d%% of people live where winters freeze: outdoor rinks work there." % int(round(cold * 100.0))})
	else:
		out.append({"id": "warm", "name": "Warm climate", "value": "no ice", "good": false,
			"detail": "Too warm for outdoor rinks. Every sheet of ice has to be indoors."})
	out.append({"id": "culture", "name": "Hockey culture", "value": "%d%%" % int(round(interest * 100.0)), "good": interest >= 0.3,
		"detail": "How much the country cares about hockey. Grows with participation, arenas and results."})
	if junior_league_running(state):
		var new_teams := maxi(0, junior_teams(state) - int(state.get("base_junior_teams", 0)))
		out.append({"id": "junior_league", "name": "Junior league", "value": "%d" % junior_teams(state), "good": true,
			"detail": "%d junior teams; %d new ones give %d unsigned teens junior development." % [junior_teams(state), new_teams, new_teams * JUNIOR_TEAM_SIZE]})
	var mult := intake_multiplier(state)
	var qb := quality_bonus(state)
	if absf(mult - 1.0) >= 0.01 or absf(qb) >= 0.1:
		out.append({"id": "newgens", "name": "Newgens", "value": "x%.2f" % mult, "good": mult >= 1.0,
			"detail": "Yearly intake of 15-year-olds: x%.2f players, %+.1f quality, from registrations since you took over." % [mult, qb]})
	var fee_gain := (fees(state) - float(state.get("base_fees", 0.0))) * FEE_BUDGET_SHARE
	if absf(fee_gain) >= 0.005:
		out.append({"id": "fees", "name": "Fees", "value": "%+.2fM" % fee_gain, "good": fee_gain >= 0.0,
			"detail": "Growth in registrations and arena tickets adds $%.2fM a year to the budget." % fee_gain})
	return out


static func _short(n: int) -> String:
	if n >= 1000000:
		return "%.1fM" % (float(n) / 1000000.0)
	if n >= 10000:
		return "%dk" % int(n / 1000)
	if n >= 1000:
		return "%.1fk" % (float(n) / 1000.0)
	return str(n)


# ======================================================================= store

## Price of the next unit (it climbs as you approach the cap).
static func unit_price(state: Dictionary, building: String, extra: int = 0) -> float:
	var owned := count(state, building) + queued(state, building) + extra
	var c := maxi(1, cap(state, building))
	return float(BUILDINGS[building]["cost"]) * (1.0 + PRICE_CLIMB * minf(1.0, float(owned) / float(c)))


## Cost of buying n more right now.
static func batch_price(state: Dictionary, building: String, n: int) -> float:
	var sum := 0.0
	for i in range(n):
		sum += unit_price(state, building, i)
	return sum


## How many more can be bought (cap and requirements; not money).
static func room(state: Dictionary, building: String) -> int:
	if lock_reason(state, building) != "":
		return 0
	return maxi(0, cap(state, building) - count(state, building) - queued(state, building))


## Most of a building affordable now (up to the room left).
static func max_affordable(state: Dictionary, building: String) -> int:
	var n := 0
	var money := float(state.get("fund", 0.0))
	var left := room(state, building)
	while n < left:
		var p := unit_price(state, building, n)
		if p > money:
			break
		money -= p
		n += 1
	return n


## Why a building can't be bought at all yet, or "".
static func lock_reason(state: Dictionary, building: String) -> String:
	var rinks := count(state, "indoor_rink") + count(state, "complex") + count(state, "outdoor_rink")
	match building:
		"outdoor_rink":
			if float(state.get("cold_share", 0.0)) < 0.05:
				return "Too warm for outdoor ice"
		"complex":
			if cap(state, "complex") == 0:
				return "Needs a population of 150,000"
			if count(state, "indoor_rink") < 2:
				return "Needs 2 indoor sheets first"
		"youth_program", "beer_league":
			if rinks == 0:
				return "Needs a rink"
		"school_program":
			if count(state, "youth_program") == 0:
				return "Needs a minor hockey association"
		"junior_team":
			if count(state, "indoor_rink") + count(state, "complex") == 0:
				return "Needs an indoor rink"
		"small_arena":
			if count(state, "indoor_rink") == 0:
				return "Needs an indoor sheet"
		"big_arena":
			if cap(state, "big_arena") == 0:
				return "Needs a city of 250,000"
			if count(state, "small_arena") == 0:
				return "Needs a small arena first"
		"massive_arena":
			if cap(state, "massive_arena") == 0:
				return "Needs a city of a million"
			if count(state, "big_arena") == 0:
				return "Needs a big arena first"
	return ""


## Buys n units (fewer if the cap is closer). Returns "" or the reason it couldn't.
func buy(state: Dictionary, building: String, n: int) -> String:
	var why := lock_reason(state, building)
	if why != "":
		return why
	n = mini(n, room(state, building))
	if n <= 0:
		return "Maxed out"
	var price := batch_price(state, building, n)
	if price > float(state.get("fund", 0.0)) + 0.00001:
		return "Not enough money"
	state["fund"] = snappedf(float(state["fund"]) - price, 0.0001)
	(state["projects"] as Array).append({"building": building, "count": n, "months_left": int(BUILDINGS[building]["months"])})
	return ""


# ======================================================================= time

## Monthly: income, construction, registrations, milestones. Returns the month's news lines.
func process_month(state: Dictionary, country: Dictionary, month: int) -> Array:
	var news: Array = []
	var finances: Dictionary = country.get("program_finances", {})
	var budget := float(finances.get("annual_budget", state.get("base_budget", 0.25)))
	state["fund"] = snappedf(float(state["fund"]) + (budget * FUND_SHARE - upkeep(state)) / 12.0, 0.0001)

	var still: Array = []
	for p in state.get("projects", []):
		p["months_left"] = int(p["months_left"]) - 1
		if int(p["months_left"]) > 0:
			still.append(p)
			continue
		var b := String(p["building"])
		var n := int(p["count"])
		state["counts"][b] = count(state, b) + n
		var name := String(BUILDINGS[b]["name"])
		if n == 1:
			news.append("New %s in %s." % [name.to_lower(), _city(state)])
		else:
			news.append("%d new %ss open, from %s to %s." % [n, name.to_lower(), _city(state), _city(state)])
	state["projects"] = still

	var interest := clampf(float(country.get("hockey_interest", 0.05)), 0.0, 1.0)
	var t := _targets(state, interest)
	state["youth"] = int(round(float(state["youth"]) + (float(t["youth"]) - float(state["youth"])) * SMOOTHING))
	state["adults"] = int(round(float(state["adults"]) + (float(t["adults"]) - float(state["adults"])) * SMOOTHING))

	for m in MILESTONES:
		var id := String(m["id"])
		if (state["milestones"] as Array).has(id) or not _milestone_met(state, id):
			continue
		(state["milestones"] as Array).append(id)
		var grant := snappedf(budget * float(m["grant"]), 0.001)
		state["fund"] = float(state["fund"]) + grant
		news.append("Milestone: %s - %s. Sponsors add $%.2fM to the fund." % [String(m["name"]), String(m["text"]), grant])
	state["news"] = news
	return news


## A city name for news, bigger cities more often.
func _city(state: Dictionary) -> String:
	var cities: Array = state.get("cities", [])
	if cities.is_empty():
		return "town"
	var i := int(floor(pow(_rng.randf(), 1.8) * float(cities.size())))
	return String(cities[clampi(i, 0, cities.size() - 1)])


## Yearly (after December): budget follows fees, interest follows participation, AI nations buy.
func process_year(state: Dictionary, country: Dictionary, year: int, ai: bool) -> void:
	var history: Array = state.get("history", [])
	history.append({"year": year, "youth": int(state.get("youth", 0)), "adults": int(state.get("adults", 0))})
	if history.size() > 40:
		history = history.slice(history.size() - 40, history.size())
	state["history"] = history

	var finances: Dictionary = country.get("program_finances", {})
	if not finances.is_empty():
		var bonus := maxf(-0.5 * float(state["base_budget"]), (fees(state) - float(state.get("base_fees", 0.0))) * FEE_BUDGET_SHARE)
		finances["annual_budget"] = snappedf(maxf(0.05, float(state["base_budget"]) + bonus), 0.01)

	var base_rate := maxf(0.05, float(state.get("base_rate", 0.05)))
	var arena_pull := minf(0.005, 0.0003 * float(count(state, "small_arena"))) + 0.001 * float(mini(count(state, "big_arena"), 5)) \
		+ 0.002 * float(mini(count(state, "massive_arena"), 3))
	var change := clampf((per_thousand(state) / base_rate - 1.0) * 0.01, -0.005, 0.02) + arena_pull
	country["hockey_interest"] = clampf(float(country.get("hockey_interest", 0.05)) + change, 0.0, 1.0)

	if ai:
		_ai_invest(state, clampf(float(country.get("hockey_interest", 0.05)), 0.0, 1.0))


## AI federations: fix the binding limit first (ice or demand), cheap things first.
func _ai_invest(state: Dictionary, interest: float) -> void:
	var reserve := float(state.get("base_budget", 0.25)) * 0.05
	var t := _targets(state, interest)
	var short_on_ice := int(t["demand"]) > ice_capacity(state)
	var order: Array = ["outdoor_rink", "indoor_rink", "youth_program", "junior_team", "school_program", "beer_league", "complex"] if short_on_ice \
		else ["youth_program", "school_program", "junior_team", "beer_league", "outdoor_rink", "indoor_rink"]
	for b in order:
		var budget := float(state["fund"]) - reserve
		if budget <= 0.0:
			return
		var n := mini(max_affordable(state, String(b)), 1 + int(budget / maxf(0.001, unit_price(state, String(b))) * 0.5))
		if n > 0 and _rng.randf() < 0.8:
			buy(state, String(b), n)


static func _milestone_met(state: Dictionary, id: String) -> bool:
	match id:
		"first_indoor":
			return count(state, "indoor_rink") + count(state, "complex") > 0
		"youth_1k":
			return int(state.get("youth", 0)) >= 1000
		"youth_10k":
			return int(state.get("youth", 0)) >= 10000
		"youth_100k":
			return int(state.get("youth", 0)) >= 100000
		"junior_league":
			return junior_league_running(state)
		"first_complex":
			return count(state, "complex") > 0
		"minor_everywhere":
			return float(signup_boosts(state)["minor"]) >= 0.54 and count(state, "youth_program") > 0
		"first_arena":
			return count(state, "big_arena") + count(state, "massive_arena") > 0
		"hockey_nation":
			return per_thousand(state) >= 8.0
	return false


static func next_milestone(state: Dictionary) -> Dictionary:
	for m in MILESTONES:
		if not (state.get("milestones", []) as Array).has(String(m["id"])):
			return m
	return {}
