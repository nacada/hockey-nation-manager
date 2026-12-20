class_name HockeyTowns
extends RefCounted
## Hockey towns: every city's youth program has a rating (0-100). Most of it
## comes by itself from what the town already has:
##   - rinks: the town's share of the nation's rinks (by population) plus its named venues;
##   - players it has produced: the best players who grew up there (a hotbed feeds itself);
##   - junior and pro teams in town (kids see the level above them);
## plus two things you can build: a training centre and a hockey academy.
##
## The rating shapes each year's new 15-year-olds:
##   - where they come from: most kids by size, pop^0.8 x (1 + rating / 20);
##     the class's top prospects (best 20%) by program, pop^0.5 x (rating / 10)^2,
##     so a strong small-town program turns out a big share of the elite talent;
##   - how good they are: +0.15 quality per rating point above the base 10.
##
## Built upgrades live in the nation's infrastructure state (saved):
##   state["towns"] = {city: {training: 0/1, academy: 0/1}}
## Puck Clicker: every store building you buy goes into a town you pick and raises its
## rating (diminishing: points x log2(1 + count) per kind, up to +60 in all). The first
## Hockey Academy in a town also opens its academy, the first Training Centre its training centre.
##   state["store_towns"] = {city: {building_id: count}}

const BASE_RATING := 10.0
const QUALITY_PER_POINT := 0.15
const RINK_POINTS_MAX := 20.0
const ALUMNI_POINTS_MAX := 25.0

const UPGRADES := {
	"training": {"name": "Training centre", "max": 1, "costs": [0.25], "rating": 8.0, "upkeep": 0.02,
		"blurb": "Gym and dryland for the town's young players."},
	"academy": {"name": "Hockey academy", "max": 1, "costs": [0.6], "rating": 15.0, "upkeep": 0.05,
		"blurb": "A hockey school where kids train every day. Needs an indoor rink or junior team in town.",
		"needs_rink": true},
}
const UPGRADE_ORDER := ["training", "academy"]
## Rating points per store building kind (times log2(1 + how many the town has)).
const STORE_POINTS := {"backyard": 2.0, "tape": 1.0, "minor": 2.5, "coach": 3.0, "resurfacer": 2.0, "junior": 4.0,
	"academy": 5.0, "arena": 4.0, "pro": 5.0, "centre": 6.0, "tv": 3.0, "host": 6.0}
const STORE_POINTS_MAX := 60.0
const RINK_TIERS := ["outdoor_rink", "indoor_rink", "complex", "small_arena", "big_arena", "massive_arena"]


# ======================================================================= state

static func towns(state: Dictionary) -> Dictionary:
	if not state.has("towns"):
		state["towns"] = {}
	return state["towns"]


## Store buildings in a town: {building_id: count}.
static func store_counts(state: Dictionary, city: String) -> Dictionary:
	return (state.get("store_towns", {}) as Dictionary).get(city, {})


static func store_total(state: Dictionary, city: String) -> int:
	var n := 0
	for v in store_counts(state, city).values():
		n += int(v)
	return n


## Rating points from the store buildings in a town.
static func store_points(state: Dictionary, city: String) -> float:
	var pts := 0.0
	var counts := store_counts(state, city)
	for id in counts.keys():
		pts += float(STORE_POINTS.get(String(id), 1.0)) * log(1.0 + float(counts[id])) / log(2.0)
	return minf(STORE_POINTS_MAX, pts)


## Puts `n` store buildings of a kind into a town.
static func add_store(state: Dictionary, city: String, id: String, n: int) -> void:
	if not state.has("store_towns"):
		state["store_towns"] = {}
	var all: Dictionary = state["store_towns"]
	if not all.has(city):
		all[city] = {}
	var counts: Dictionary = all[city]
	counts[id] = int(counts.get(id, 0)) + n
	var t := towns(state)
	if not t.has(city):
		t[city] = {}
	if id == "academy":
		t[city]["academy"] = 1
	elif id == "centre":
		t[city]["training"] = 1


static func level(state: Dictionary, city: String, upgrade: String) -> int:
	return int(towns(state).get(city, {}).get(upgrade, 0))


## Cities of the nation with their size (thousands of people), biggest first.
static func cities(state: Dictionary, nation: String) -> Array:
	var data := NationInfrastructure._load_cities()
	var key := String((data.get("aliases", {}) as Dictionary).get(nation, nation))
	var out: Array = []
	for c in (data.get("nations", {}) as Dictionary).get(key, []):
		out.append({"city": String(c["name"]), "pop": float(c["pop"])})
	if out.is_empty():
		for c in state.get("cities", [nation]):
			out.append({"city": String(c), "pop": 100.0})
	out.sort_custom(func(a, b) -> bool: return float(a["pop"]) > float(b["pop"]))
	return out


## Best players who grew up in each town: {nation: {city: {count, best: [abilities, best first]}}}.
static func alumni(pool: Array) -> Dictionary:
	var out := {}
	for p in pool:
		var n := String(p.nation)
		var city: String = p.get_hometown()
		if not out.has(n):
			out[n] = {}
		if not out[n].has(city):
			out[n][city] = {"count": 0, "best": []}
		var a: Dictionary = out[n][city]
		a["count"] = int(a["count"]) + 1
		(a["best"] as Array).append(float(p.current_ability))
	for n in out.keys():
		for city in out[n].keys():
			var best: Array = out[n][city]["best"]
			best.sort()
			best.reverse()
			if best.size() > 5:
				best.resize(5)
	return out


# ======================================================================= rating

## {total, parts: [[label, points]...], rinks} for one town.
## alumni: this nation's entry of alumni(pool) ({city: {count, best}}).
static func rating(state: Dictionary, registry: Dictionary, nation: String, city: String, town_alumni: Dictionary = {}) -> Dictionary:
	var parts: Array = [["Minor hockey", BASE_RATING]]
	# Rinks: the town's share of the nation's rinks, plus the named venues it has.
	var pop_k := 100.0
	for c in cities(state, nation):
		if String(c["city"]) == city:
			pop_k = float(c["pop"])
	var nation_rinks := 0
	for t in RINK_TIERS:
		nation_rinks += NationInfrastructure.count(state, String(t))
	var rinks := float(nation_rinks) * pop_k * 1000.0 / maxf(1.0, float(state.get("pop", 1000000)))
	var junior := 0
	var pro := 0
	for v in registry.get("venues", {}).values():
		if String(v["nation"]) != nation or String(v["city"]) != city:
			continue
		rinks += 1.0
		if String(v["slots"].get("junior", "")) != "":
			junior += 1
		if String(v["slots"].get("pro", "")) != "":
			pro += 1
	var rink_count := int(round(rinks))
	if rink_count > 0:
		parts.append(["%d rink%s" % [rink_count, "" if rink_count == 1 else "s"], minf(RINK_POINTS_MAX, 4.0 * log(1.0 + rinks) / log(2.0))])
	# Players it has produced: the best five who grew up here.
	var a: Dictionary = town_alumni.get(city, {})
	var best: Array = a.get("best", [])
	if not best.is_empty():
		var avg := 0.0
		for v in best:
			avg += float(v)
		avg /= float(best.size())
		var pts := clampf((avg - 40.0) * 0.6, 0.0, ALUMNI_POINTS_MAX) * minf(1.0, float(best.size()) / 5.0)
		if pts >= 0.5:
			parts.append(["Players from here (best avg %d)" % int(round(avg)), pts])
	if junior > 0:
		parts.append(["Junior team%s in town" % ("" if junior == 1 else "s"), minf(16.0, 8.0 * junior)])
	if pro > 0:
		parts.append(["Pro team%s to look up to" % ("" if pro == 1 else "s"), minf(12.0, 6.0 * pro)])
	for id in UPGRADE_ORDER:
		if level(state, city, String(id)) > 0:
			parts.append([String(UPGRADES[id]["name"]), float(UPGRADES[id]["rating"])])
	var store := store_points(state, city)
	if store >= 0.5:
		parts.append(["Your store buildings (%d)" % store_total(state, city), store])
	var total := 0.0
	for p in parts:
		total += float(p[1])
	return {"total": minf(100.0, total), "parts": parts, "rinks": rink_count}


## Every town's pull on this year's new players: [{city, weight, elite_weight, bonus, rating}].
static func intake_weights(state: Dictionary, registry: Dictionary, nation: String, town_alumni: Dictionary = {}) -> Array:
	var out: Array = []
	for c in cities(state, nation):
		var r := float(rating(state, registry, nation, String(c["city"]), town_alumni)["total"])
		out.append({"city": String(c["city"]), "weight": pow(float(c["pop"]), 0.8) * (1.0 + r / 20.0),
			"elite_weight": pow(float(c["pop"]), 0.5) * pow(r / 10.0, 2.0),
			"bonus": maxf(0.0, (r - BASE_RATING) * QUALITY_PER_POINT), "rating": r})
	return out


## Share of new players (key "weight") or of top prospects ("elite_weight") from each town, keyed by city.
static func shares(weights: Array, key: String = "weight") -> Dictionary:
	var total := 0.0
	for w in weights:
		total += float(w[key])
	var out := {}
	for w in weights:
		out[String(w["city"])] = float(w[key]) / maxf(0.0001, total)
	return out


## A hometown for a new player; elite: one of the class's top prospects.
static func pick(weights: Array, rng: RandomNumberGenerator, elite: bool = false) -> Dictionary:
	if weights.is_empty():
		return {}
	var key := "elite_weight" if elite else "weight"
	var total := 0.0
	for w in weights:
		total += float(w[key])
	var r := rng.randf() * total
	for w in weights:
		r -= float(w[key])
		if r <= 0.0:
			return w
	return weights[weights.size() - 1]


# ======================================================================= building

static func next_cost(state: Dictionary, city: String, upgrade: String) -> float:
	var def: Dictionary = UPGRADES[upgrade]
	var lv := level(state, city, upgrade)
	if lv >= int(def["max"]):
		return -1.0
	return float((def["costs"] as Array)[lv])


## "" if it can be built, else why not.
static func lock_reason(state: Dictionary, registry: Dictionary, nation: String, city: String, upgrade: String) -> String:
	var def: Dictionary = UPGRADES[upgrade]
	if level(state, city, upgrade) >= int(def["max"]):
		return "Done"
	if bool(def.get("needs_rink", false)) and not _has_indoor(registry, nation, city):
		return "Needs an indoor rink or junior team in %s" % city
	if float(state.get("fund", 0.0)) + 0.00001 < next_cost(state, city, upgrade):
		return "Costs %.2f" % next_cost(state, city, upgrade)
	return ""


static func buy(state: Dictionary, registry: Dictionary, nation: String, city: String, upgrade: String) -> bool:
	if lock_reason(state, registry, nation, city, upgrade) != "":
		return false
	state["fund"] = snappedf(float(state["fund"]) - next_cost(state, city, upgrade), 0.0001)
	var t := towns(state)
	if not t.has(city):
		t[city] = {}
	t[city][upgrade] = level(state, city, upgrade) + 1
	return true


static func upkeep(state: Dictionary) -> float:
	var sum := 0.0
	for city in towns(state).keys():
		for id in UPGRADE_ORDER:
			sum += float(UPGRADES[id]["upkeep"]) * level(state, String(city), String(id))
	return sum


static func _has_indoor(registry: Dictionary, nation: String, city: String) -> bool:
	for v in registry.get("venues", {}).values():
		if String(v["nation"]) == nation and String(v["city"]) == city and String(v["tier"]) != "outdoor_rink":
			return true
	return false


## AI nations: sometimes build a training centre or academy in their biggest (or second) city.
static func ai_invest(state: Dictionary, registry: Dictionary, nation: String, rng: RandomNumberGenerator) -> void:
	var list := cities(state, nation)
	if list.is_empty() or rng.randf() > 0.4:
		return
	var city := String(list[0]["city"]) if list.size() == 1 or rng.randf() < 0.7 else String(list[1]["city"])
	var budget := float(state.get("fund", 0.0)) * 0.3
	for id in UPGRADE_ORDER:
		var cost := next_cost(state, city, String(id))
		if cost > 0.0 and cost <= budget and lock_reason(state, registry, nation, city, String(id)) == "":
			buy(state, registry, nation, city, String(id))
			return
