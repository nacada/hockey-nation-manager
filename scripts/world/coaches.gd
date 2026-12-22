class_name Coaches
extends RefCounted
## National team head coaches. State in world_state["coaches"] (saved):
##   {"list": [coach...], "next_id": n}
##   coach = {id, first, last, nation, age, style, tactics, motivation, development,
##            salary ($M/yr), years (left on contract), employer (nation or ""), face (genome)}
##
## In games (both ends, every game for that nation):
##   tactics 30-95       about -2.5% to +3% offence and defence
##   motivation          up to +/-2% more in big games (tournaments)
##   style               shifts offence vs defence (see STYLES)
## Camps: development rating makes camps up to 12% better (Developer style +6% more).
##
## The market opens in July: contracts run out, AI nations hire the best coach they can
## afford, rich nations sometimes poach a coach from a smaller one (who gets compensation).
##
## Homeland first: a coach always says yes to coaching his own nation (at a salary it can
## afford, with no compensation owed), is never poached from it, and always re-signs there.

const STYLES := {
	"Two-way": {"off": 0.01, "def": 0.01, "fights": 1.0, "dev": 0.0, "text": "Balanced at both ends."},
	"Defensive": {"off": -0.02, "def": 0.04, "fights": 1.0, "dev": 0.0, "text": "Shuts the game down; fewer goals both ways."},
	"Run and gun": {"off": 0.04, "def": -0.03, "fights": 1.0, "dev": 0.0, "text": "All-out attack; high-scoring games."},
	"Grinder": {"off": 0.0, "def": 0.02, "fights": 1.4, "dev": 0.0, "text": "Physical, heavy forecheck; more fights."},
	"Developer": {"off": 0.0, "def": 0.0, "fights": 1.0, "dev": 0.06, "text": "Builds players: better camps, no game edge."},
}
const INTERIM := {"style": "Two-way", "tactics": 35, "motivation": 40, "development": 35}
const MARKET_MONTH := 7
const FREE_AGENTS := 40

static var _dev: Dictionary = {}


static func data(world: Dictionary) -> Dictionary:
	# A save can hold an empty {} here (careers that never hired), so check for the list too.
	if not world.has("coaches") or not (world["coaches"] as Dictionary).has("list"):
		world["coaches"] = {"list": [], "next_id": 1}
	return world["coaches"]


static func overall(c: Dictionary) -> int:
	return int(round(float(c["tactics"]) * 0.45 + float(c["motivation"]) * 0.30 + float(c["development"]) * 0.25))


static func full_name(c: Dictionary) -> String:
	return "%s %s" % [String(c["first"]), String(c["last"])]


## What a coach asks for per year ($M), from his rating.
static func asking_salary(c: Dictionary) -> float:
	return snappedf(0.01 + pow(float(overall(c)) / 100.0, 4.0) * 0.8, 0.005)


## Every federation with a real program gets a coach; extra free agents wait for jobs.
static func seed(world: Dictionary, country_database, rng: RandomNumberGenerator) -> void:
	var d := data(world)
	if not (d["list"] as Array).is_empty():
		ensure_natives(world, country_database, rng)
		return
	var strong: Array = []
	for n in country_database.list_countries_by_current_rank():
		var c: Dictionary = country_database.get_country_ref(String(n))
		if String(c.get("iihf_member", "full")) != "none":
			strong.append(String(n))
	for nation in strong:
		var c: Dictionary = country_database.get_country_ref(nation)
		var level := float(c.get("hockey_strength", 0.1))
		var coach := _make(d, rng, _home_of_coach(nation, strong, rng), level)
		coach["employer"] = nation
		coach["salary"] = minf(asking_salary(coach), _budget(country_database, nation) * 0.2)
		d["list"].append(coach)
	for i in range(FREE_AGENTS):
		var coach := _make(d, rng, String(strong[rng.randi_range(0, mini(19, strong.size() - 1))]), rng.randf_range(0.2, 0.8))
		coach["years"] = 0
		d["list"].append(coach)
	ensure_natives(world, country_database, rng)


## Every nation has at least one coach of its own nationality somewhere (a free agent if
## need be), so it can always bring one home.
static func ensure_natives(world: Dictionary, country_database, rng: RandomNumberGenerator) -> void:
	var d := data(world)
	var have := {}
	for c in d["list"]:
		have[String(c["nation"])] = true
	for n in country_database.list_countries():
		var nation := String(n)
		if have.has(nation):
			continue
		var level := float(country_database.get_country_ref(nation).get("hockey_strength", 0.05))
		var coach := _make(d, rng, nation, level)
		coach["years"] = 0
		(d["list"] as Array).append(coach)


## Coaches mostly come from home, sometimes from the big hockey nations.
static func _home_of_coach(nation: String, strong: Array, rng: RandomNumberGenerator) -> String:
	if rng.randf() < 0.7 or strong.size() < 10:
		return nation
	return String(strong[rng.randi_range(0, 9)])


static func _make(d: Dictionary, rng: RandomNumberGenerator, nation: String, level: float) -> Dictionary:
	var mean := 40.0 + level * 45.0
	var styles := STYLES.keys()
	var named := NameBank.pick(nation, rng)
	if named.size() != 2:
		named = [String(PlayerGenerator.FIRST_NAMES[rng.randi_range(0, PlayerGenerator.FIRST_NAMES.size() - 1)]),
			String(PlayerGenerator.LAST_NAMES[rng.randi_range(0, PlayerGenerator.LAST_NAMES.size() - 1)])]
	var coach := {"id": int(d["next_id"]), "first": String(named[0]), "last": String(named[1]),
		"nation": nation, "age": rng.randi_range(38, 66), "style": String(styles[rng.randi_range(0, styles.size() - 1)]),
		"tactics": clampi(int(round(rng.randfn(mean, 10.0))), 25, 95),
		"motivation": clampi(int(round(rng.randfn(mean, 12.0))), 25, 95),
		"development": clampi(int(round(rng.randfn(mean, 12.0))), 25, 95),
		"years": rng.randi_range(1, 4), "employer": ""}
	coach["salary"] = asking_salary(coach)
	coach["face"] = FaceGenerator.genome_for_key("coach%d%s" % [int(coach["id"]), String(coach["last"])], int(coach["age"]), 0, nation)
	d["next_id"] = int(d["next_id"]) + 1
	return coach


static func _budget(country_database, nation: String) -> float:
	var c: Dictionary = country_database.get_country_ref(nation)
	return float(c.get("program_finances", {}).get("annual_budget", 0.25))


static func coach_of(world: Dictionary, nation: String) -> Dictionary:
	for c in data(world)["list"]:
		if String(c["employer"]) == nation:
			return c
	return {}


static func find(world: Dictionary, id: int) -> Dictionary:
	for c in data(world)["list"]:
		if int(c["id"]) == id:
			return c
	return {}


## {nation: {style, tactics, motivation, development}} for tournaments (interim if none).
static func map(world: Dictionary) -> Dictionary:
	var out := {}
	_dev = {}
	for c in data(world)["list"]:
		var nation := String(c["employer"])
		if nation == "":
			continue
		out[nation] = {"style": String(c["style"]), "tactics": int(c["tactics"]), "motivation": int(c["motivation"]),
			"development": int(c["development"])}
		_dev[nation] = 1.0 + (float(c["development"]) - 50.0) / 45.0 * 0.12 + float(STYLES[String(c["style"])]["dev"])
	return out


## Multiplier on camp quality from the head coach (1.0 without one).
static func dev_factor(nation: String) -> float:
	return clampf(float(_dev.get(nation, 0.94)), 0.85, 1.2)


## Offence and defence multipliers and fight factor for a coach in a game.
static func game_effect(coach: Dictionary, big_game: bool) -> Dictionary:
	var c: Dictionary = coach if not coach.is_empty() else INTERIM
	var st: Dictionary = STYLES.get(String(c.get("style", "Two-way")), STYLES["Two-way"])
	var base := (float(c.get("tactics", 35)) - 60.0) / 35.0 * 0.03
	if big_game:
		base += (float(c.get("motivation", 40)) - 60.0) / 35.0 * 0.02
	return {"off": 1.0 + base + float(st["off"]), "def": 1.0 + base + float(st["def"]), "fights": float(st["fights"])}


# ======================================================================= the managed nation

## Hire a coach for the managed nation. Returns "" or why not.
## Free agents ask their salary; an employed coach needs 15% more and his federation
## gets compensation (75% of what's left on his contract).
static func hire(world: Dictionary, nation: String, coach_id: int, years: int) -> String:
	var c := find(world, coach_id)
	if c.is_empty():
		return "That coach is gone."
	if String(c["nation"]) == nation:
		return _come_home(world, nation, c, years)
	var salary := offer_salary(c, nation)
	var fed := Federation.data(world)
	var cost := compensation(c, nation)
	if float(fed["balance"]) < salary + cost:
		return "Not enough money: you need $%.2fM up front." % (salary + cost)
	var current := coach_of(world, nation)
	if not current.is_empty():
		var payoff := release_cost(current)
		if float(fed["balance"]) < salary + cost + payoff:
			return "Not enough money to pay off your current coach too ($%.2fM)." % payoff
		Federation.spend(world, "Coach payoff", payoff)
		current["employer"] = ""
		current["years"] = 0
	if cost > 0.0:
		Federation.spend(world, "Coach compensation", cost)
	c["employer"] = nation
	c["salary"] = salary
	c["years"] = clampi(years, 1, 5)
	return ""


## A coach coming home: always yes, no compensation, a salary the federation can pay.
static func _come_home(world: Dictionary, nation: String, c: Dictionary, years: int) -> String:
	var fed := Federation.data(world)
	var current := coach_of(world, nation)
	if not current.is_empty() and int(current["id"]) != int(c["id"]):
		Federation.spend(world, "Coach payoff", minf(release_cost(current), maxf(0.0, float(fed["balance"]))))
		current["employer"] = ""
		current["years"] = 0
	c["employer"] = nation
	c["salary"] = home_salary(c, Federation.budget_of(fed))
	c["years"] = clampi(years, 1, 5)
	return ""


## What a coach takes to coach his own nation: his asking price, or what it can afford.
static func home_salary(c: Dictionary, budget: float) -> float:
	return snappedf(minf(asking_salary(c), maxf(0.005, budget * 0.15)), 0.005)


static func is_home(c: Dictionary) -> bool:
	return String(c["nation"]) != "" and String(c["nation"]) == String(c["employer"])


static func offer_salary(c: Dictionary, nation: String) -> float:
	if String(c["nation"]) == nation:
		return asking_salary(c)
	var ask := asking_salary(c)
	if String(c["employer"]) != "" and String(c["employer"]) != nation:
		return snappedf(maxf(ask, float(c["salary"])) * 1.15, 0.01)
	return ask


static func compensation(c: Dictionary, nation: String) -> float:
	if String(c["employer"]) == "" or String(c["employer"]) == nation or String(c["nation"]) == nation:
		return 0.0
	return snappedf(float(c["salary"]) * float(c["years"]) * 0.75, 0.01)


## Half of what's left on the contract.
static func release_cost(c: Dictionary) -> float:
	return snappedf(float(c["salary"]) * float(c["years"]) * 0.5, 0.01)


static func release(world: Dictionary, nation: String) -> String:
	var c := coach_of(world, nation)
	if c.is_empty():
		return "You have no head coach."
	var payoff := release_cost(c)
	if float(Federation.data(world)["balance"]) < payoff:
		return "Not enough money to pay him off ($%.2fM)." % payoff
	Federation.spend(world, "Coach payoff", payoff)
	c["employer"] = ""
	c["years"] = 0
	return ""


## Add years at his current asking price.
static func extend(world: Dictionary, nation: String, years: int) -> String:
	var c := coach_of(world, nation)
	if c.is_empty():
		return "You have no head coach."
	c["salary"] = maxf(float(c["salary"]), asking_salary(c))
	c["years"] = mini(5, int(c["years"]) + years)
	return ""


# ======================================================================= yearly market

## Each month: salaries of the managed nation's coach. In July: contracts tick down,
## AI hiring and poaching. Returns news for the managed nation.
static func monthly(world: Dictionary, country_database, rng: RandomNumberGenerator, month: int, managed: String) -> Array:
	var news: Array = []
	var d := data(world)
	var mine := coach_of(world, managed)
	if not mine.is_empty():
		Federation.spend(world, "Coach salary", float(mine["salary"]) / 12.0)
	if month == 5 and not mine.is_empty() and int(mine["years"]) <= 1 and not is_home(mine):
		news.append("Coach %s's contract runs out in July. Extend it on the Staff page or he leaves." % full_name(mine))
	if month != MARKET_MONTH:
		return news
	# Contracts tick down; expired coaches become free agents.
	for c in d["list"]:
		c["age"] = int(c["age"]) + 1
		if String(c["employer"]) == "":
			continue
		c["years"] = int(c["years"]) - 1
		if int(c["years"]) > 0:
			continue
		var nation := String(c["employer"])
		if is_home(c) and int(c["age"]) < 70:
			# Home coaches always stay.
			c["years"] = rng.randi_range(2, 4)
			if nation == managed:
				news.append("Coach %s re-signed with his home nation for %d more years." % [full_name(c), int(c["years"])])
			continue
		if nation == managed:
			news.append("Coach %s's contract ran out; he leaves. Hire a new one on the Staff page." % full_name(c))
			c["employer"] = ""
		elif rng.randf() < 0.6 and int(c["age"]) < 68:
			c["years"] = rng.randi_range(1, 4)
			c["salary"] = minf(asking_salary(c), _budget(country_database, nation) * 0.2)
		else:
			c["employer"] = ""
	# Old coaches retire; new ones appear.
	var kept: Array = []
	for c in d["list"]:
		if String(c["employer"]) == "" and int(c["age"]) >= 70:
			continue
		kept.append(c)
	d["list"] = kept
	var strong: Array = []
	for n in country_database.list_countries_by_current_rank():
		if String(country_database.get_country_ref(String(n)).get("iihf_member", "full")) != "none":
			strong.append(String(n))
	var free := 0
	for c in kept:
		if String(c["employer"]) == "":
			free += 1
	for i in range(maxi(0, FREE_AGENTS - free)):
		var coach := _make(d, rng, String(strong[rng.randi_range(0, mini(29, strong.size() - 1))]), rng.randf_range(0.15, 0.85))
		coach["years"] = 0
		coach["age"] = rng.randi_range(36, 50)
		(d["list"] as Array).append(coach)
	ensure_natives(world, country_database, rng)
	# Poaching: a richer nation takes a clearly better coach from a poorer one.
	for nation in strong.slice(0, mini(30, strong.size())):
		if nation == managed:
			continue
		var own := coach_of(world, nation)
		var own_rating := overall(own) if not own.is_empty() else 30
		var budget := _budget(country_database, nation)
		for c in d["list"]:
			var from := String(c["employer"])
			if from == "" or from == nation or is_home(c) or _budget(country_database, from) >= budget:
				continue
			if overall(c) < own_rating + 12 or asking_salary(c) * 1.15 > budget * 0.25 or rng.randf() > 0.35:
				continue
			if from == managed:
				var paid := compensation(c, nation)
				Federation.earn(world, "Coach compensation", paid)
				news.append("%s poached your coach %s. They pay you $%.2fM. Hire a new one on the Staff page." % [nation, full_name(c), paid])
			if not own.is_empty():
				own["employer"] = ""
				own["years"] = 0
			c["salary"] = offer_salary(c, nation)
			c["employer"] = nation
			c["years"] = rng.randi_range(2, 4)
			break
	# Homeland first: an AI nation takes back its best own-national coach who's free
	# (or coaching abroad) if he's about as good as its current one.
	for nation in strong:
		if nation == managed:
			continue
		var own := coach_of(world, nation)
		if not own.is_empty() and is_home(own):
			continue
		var native := {}
		for c in d["list"]:
			if String(c["nation"]) == nation and String(c["employer"]) != nation and int(c["age"]) < 70 \
					and (native.is_empty() or overall(c) > overall(native)):
				native = c
		if native.is_empty() or (not own.is_empty() and overall(native) < overall(own) - 5):
			continue
		var left := String(native["employer"])
		if left == managed:
			var paid := snappedf(float(native["salary"]) * float(native["years"]) * 0.75, 0.01)
			Federation.earn(world, "Coach compensation", paid)
			news.append("Coach %s goes home to coach %s. They pay you $%.2fM." % [full_name(native), nation, paid])
		if not own.is_empty():
			own["employer"] = ""
			own["years"] = 0
		native["employer"] = nation
		native["salary"] = home_salary(native, _budget(country_database, nation))
		native["years"] = rng.randi_range(2, 4)
	# AI nations without a coach hire the best free agent they can afford.
	for nation in strong:
		if nation == managed or not coach_of(world, nation).is_empty():
			continue
		var budget := _budget(country_database, nation)
		var best := {}
		for c in d["list"]:
			if String(c["employer"]) == "" and asking_salary(c) <= budget * 0.25 and (best.is_empty() or overall(c) > overall(best)):
				best = c
		if not best.is_empty():
			best["employer"] = nation
			best["years"] = rng.randi_range(1, 4)
			best["salary"] = asking_salary(best)
	return news
