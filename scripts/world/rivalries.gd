class_name Rivalries
extends RefCounted
## How two nations feel about each other on the ice, from 0 (amicable) to 100 (heated).
## State in world_state["rivalries"] (saved): {"A|B": {"heat", "games", "wins": {A: n, B: n},
## "ot": n, "last": [up to 6 recent results], "moments": [up to 8 lines]}}.
##
## Every meeting adds a little; close games, overtime, knockouts, finals, upsets and
## fights add more; blowouts cool things down. Once a year heat drifts 10% of the way
## back to where the rivalry "naturally" sits (its starting value).

const DEFAULT_HEAT := 15.0
const YEARLY_COOLING := 0.10

## Starting heat for long-standing hockey rivalries (everyone else starts amicable).
const HISTORIC := {
	"Canada|United States": 80.0, "Canada|Russia": 78.0, "Finland|Sweden": 80.0, "Czechia|Slovakia": 70.0,
	"Czechia|Russia": 62.0, "Finland|Russia": 58.0, "Russia|Sweden": 55.0, "Norway|Sweden": 55.0,
	"Denmark|Norway": 50.0, "Austria|Germany": 50.0, "Germany|Switzerland": 48.0, "Canada|Sweden": 45.0,
	"Canada|Finland": 45.0, "Czechia|Sweden": 45.0, "Czechia|Finland": 42.0, "Russia|United States": 60.0,
	"Hungary|Slovakia": 45.0, "Latvia|Russia": 40.0, "Belarus|Latvia": 40.0, "Kazakhstan|Russia": 40.0,
	"Japan|South Korea": 55.0, "China|Japan": 45.0, "China|South Korea": 42.0, "Australia|New Zealand": 60.0,
	"Italy|Austria": 38.0, "France|Switzerland": 38.0, "Poland|Lithuania": 35.0, "Estonia|Latvia": 40.0,
	"Slovenia|Austria": 45.0, "Croatia|Serbia": 50.0, "Spain|Netherlands": 25.0, "Romania|Hungary": 45.0,
	"United Kingdom|France": 40.0
}

const STAGES := [
	{"min": 90.0, "name": "Heated"},
	{"min": 75.0, "name": "Bitter"},
	{"min": 55.0, "name": "Rivals"},
	{"min": 35.0, "name": "Competitive"},
	{"min": 15.0, "name": "Friendly"},
	{"min": -1.0, "name": "Amicable"}]


static func key(a: String, b: String) -> String:
	return "%s|%s" % [a, b] if a < b else "%s|%s" % [b, a]


static func data(world: Dictionary) -> Dictionary:
	var d: Dictionary = world.get("rivalries", {})
	if not world.has("rivalries"):
		world["rivalries"] = d
	return d


static func baseline(a: String, b: String) -> float:
	var k := key(a, b)
	if HISTORIC.has(k):
		return float(HISTORIC[k])
	var parts := k.split("|")
	var flipped := "%s|%s" % [parts[1], parts[0]]
	return float(HISTORIC.get(flipped, DEFAULT_HEAT))


## The rivalry record between two nations (made on first use).
static func get_pair(world: Dictionary, a: String, b: String) -> Dictionary:
	var d := data(world)
	var k := key(a, b)
	if not d.has(k):
		d[k] = {"heat": baseline(a, b), "games": 0, "wins": {a: 0, b: 0}, "ot": 0, "last": [], "moments": []}
	return d[k]


## Read-only look (doesn't create an entry).
static func peek(world: Dictionary, a: String, b: String) -> Dictionary:
	var d := data(world)
	var k := key(a, b)
	if d.has(k):
		return d[k]
	return {"heat": baseline(a, b), "games": 0, "wins": {a: 0, b: 0}, "ot": 0, "last": [], "moments": []}


static func stage(heat: float) -> String:
	for s in STAGES:
		if heat >= float(s["min"]):
			return String(s["name"])
	return "Amicable"


## Applies a list of meetings ({home, away, hg, ag, ot, stage, fights, upset}).
## event: "Worlds 2027" etc. for the moments list. Returns lines about the managed nation.
static func apply(world: Dictionary, meetings: Array, event: String, managed: String = "") -> Array:
	var news: Array = []
	for m in meetings:
		var a := String(m["home"])
		var b := String(m["away"])
		if a == "" or b == "" or a == b:
			continue
		var r := get_pair(world, a, b)
		var before := float(r["heat"])
		var hg := int(m["hg"])
		var ag := int(m["ag"])
		var diff := absi(hg - ag)
		var st := String(m.get("stage", "group"))
		var delta := 1.5
		var moment := ""
		if diff <= 1:
			delta += 3.0
		elif diff >= 5:
			delta -= 3.0
		if bool(m.get("ot", false)):
			delta += 2.0
			r["ot"] = int(r.get("ot", 0)) + 1
		match st:
			"qf":
				delta += 4.0
				moment = "quarter-final"
			"sf":
				delta += 6.0
				moment = "semi-final"
			"bronze":
				delta += 6.0
				moment = "bronze medal game"
			"final":
				delta += 10.0
				moment = "gold medal game"
		if bool(m.get("upset", false)):
			delta += 4.0
		var fights := int(m.get("fights", 0))
		delta += 3.0 * float(fights)
		# Already-heated rivalries climb more slowly.
		if delta > 0.0:
			delta *= 1.0 - before / 120.0
		r["heat"] = clampf(before + delta, 0.0, 100.0)
		r["games"] = int(r.get("games", 0)) + 1
		var winner := a if hg > ag else b
		var wins: Dictionary = r.get("wins", {})
		wins[winner] = int(wins.get(winner, 0)) + 1
		r["wins"] = wins
		var line := "%s: %s %d, %s %d%s" % [event, b, ag, a, hg, " (OT)" if bool(m.get("ot", false)) else ""]
		var last: Array = r.get("last", [])
		last.append(line)
		r["last"] = last.slice(maxi(0, last.size() - 6))
		if moment != "" or fights > 0 or bool(m.get("upset", false)):
			var what := moment if moment != "" else "game"
			var text := "%s %s: %s beat %s %d-%d" % [event, what, winner, a if winner == b else b, maxi(hg, ag), mini(hg, ag)]
			if fights > 0:
				text += ", %d fight%s" % [fights, "" if fights == 1 else "s"]
			if bool(m.get("upset", false)):
				text += " (upset)"
			var moments: Array = r.get("moments", [])
			moments.append(text)
			r["moments"] = moments.slice(maxi(0, moments.size() - 8))
		if managed != "" and (a == managed or b == managed):
			var other := b if a == managed else a
			var was := stage(before)
			var now := stage(float(r["heat"]))
			if was != now:
				news.append("Rivalry with %s is now %s." % [other, now.to_lower()])
	return news


## Once a year every rivalry drifts back toward its natural level.
static func cool(world: Dictionary) -> void:
	var d := data(world)
	for k in d.keys():
		var parts := String(k).split("|")
		if parts.size() != 2:
			continue
		var r: Dictionary = d[k]
		var base := baseline(parts[0], parts[1])
		r["heat"] = float(r["heat"]) + (base - float(r["heat"])) * YEARLY_COOLING


## The managed nation's hottest rivalries: [{nation, heat}], hottest first.
static func top_for(world: Dictionary, nation: String, count: int = 5) -> Array:
	var out: Array = []
	var seen := {}
	for k in data(world).keys():
		var parts := String(k).split("|")
		if parts.size() == 2 and (parts[0] == nation or parts[1] == nation):
			var other := parts[1] if parts[0] == nation else parts[0]
			seen[other] = true
			out.append({"nation": other, "heat": float(data(world)[k]["heat"])})
	for hk in HISTORIC.keys():
		var parts := String(hk).split("|")
		if parts[0] == nation or parts[1] == nation:
			var other := parts[1] if parts[0] == nation else parts[0]
			if not seen.has(other):
				out.append({"nation": other, "heat": float(HISTORIC[hk])})
	out.sort_custom(func(x, y) -> bool: return float(x["heat"]) > float(y["heat"]))
	return out.slice(0, mini(count, out.size()))
