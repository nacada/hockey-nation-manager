class_name Federation
extends RefCounted
## The managed nation's federation: the books and the board. Nobody gets fired; the
## board's confidence moves the government grant, results move sponsors and TV.
##
## State in world_state["federation"] (saved):
##   balance            $M in the bank
##   plan               this year's income lines {label: $M for the year}
##   income / spending  this year so far {label: $M}
##   history            past years [{year, income, spending, balance, budget, confidence, met, goals}]
##   confidence         0-100 (starts 60)
##   goals              this year's [{tid, division, target, text, status, result}]
##   log                the board's latest comments
##   season             {prestige, exposure} built up from this year's results
##
## The yearly budget (program_finances.annual_budget) is split like this:
##   income   government grant 45% x (0.8 to 1.2 by board confidence)
##            sponsors 25% x (0.6 + prestige)      prestige: medals, promotions, goals met
##            TV and media 15% x (0.6 + exposure)  exposure: senior division, Olympics, rivalries
##            registration fees 15%
##   spending rinks and programs fund 50%, development camps 20%, the rest pays the head
##            coach and national team travel; prize money comes on top.

const INCOME_SHARES := {"Government grant": 0.45, "Sponsors": 0.25, "TV and media": 0.15, "Registration fees": 0.15}
const START_CONFIDENCE := 60.0
const TITLES := {"worlds": "World Championship", "wjc": "World Juniors", "u18_worlds": "U18 Worlds", "olympics": "Olympics"}


static func data(world: Dictionary) -> Dictionary:
	if not world.has("federation") or not (world["federation"] as Dictionary).has("balance"):
		world["federation"] = {"balance": 0.0, "started": false, "plan": {}, "income": {}, "spending": {}, "history": [],
			"confidence": START_CONFIDENCE, "goals": [], "log": [], "season": {"prestige": 0.0, "exposure": 0.0}}
	return world["federation"]


## First use: the federation's starting money and an even plan.
static func ensure(world: Dictionary, country: Dictionary) -> void:
	var d := data(world)
	if bool(d.get("started", false)):
		return
	d["started"] = true
	var finances: Dictionary = country.get("program_finances", {})
	d["balance"] = float(finances.get("federation_balance", 0.3))
	d["plan"] = _plan(float(finances.get("annual_budget", 0.25)), 1.0, 0.4, 0.4)


static func _plan(core: float, gov: float, prestige: float, exposure: float) -> Dictionary:
	return {"Government grant": snappedf(core * 0.45 * gov, 0.001), "Sponsors": snappedf(core * 0.25 * (0.6 + prestige), 0.001),
		"TV and media": snappedf(core * 0.15 * (0.6 + exposure), 0.001), "Registration fees": snappedf(core * 0.15, 0.001)}


static func budget_of(d: Dictionary) -> float:
	var total := 0.0
	for k in d.get("plan", {}).keys():
		total += float(d["plan"][k])
	return total


static func spend(world: Dictionary, label: String, amount: float) -> void:
	if amount <= 0.0:
		return
	var d := data(world)
	d["balance"] = float(d["balance"]) - amount
	d["spending"][label] = float(d["spending"].get(label, 0.0)) + amount


static func earn(world: Dictionary, label: String, amount: float) -> void:
	if amount <= 0.0:
		return
	var d := data(world)
	d["balance"] = float(d["balance"]) + amount
	d["income"][label] = float(d["income"].get(label, 0.0)) + amount


## Monthly: a twelfth of each income line in, the fund and camp shares out.
static func monthly(world: Dictionary, country: Dictionary) -> void:
	var d := data(world)
	var plan: Dictionary = d.get("plan", {})
	for k in plan.keys():
		earn(world, String(k), float(plan[k]) / 12.0)
	var budget := float(country.get("program_finances", {}).get("annual_budget", budget_of(d)))
	spend(world, "Rinks and programs fund", budget * NationInfrastructure.FUND_SHARE / 12.0)
	spend(world, "Development camps", budget * NationalProgram.CAMP_BUDGET_SHARE / 12.0)


static func mood(confidence: float) -> String:
	if confidence >= 80.0:
		return "Delighted"
	if confidence >= 60.0:
		return "Pleased"
	if confidence >= 40.0:
		return "Patient"
	if confidence >= 20.0:
		return "Concerned"
	return "Unhappy"


# ======================================================================= goals

## The board's goals for the year, from where the nation starts in each pyramid.
static func set_goals(world: Dictionary, nation: String) -> void:
	var d := data(world)
	var goals: Array = []
	for tid in ["worlds", "wjc", "u18_worlds"]:
		var div := InternationalDivisions.division_of(world, tid, nation)
		if div == "":
			continue
		var members: Array = InternationalDivisions.members(world, tid, div)
		var size := members.size()
		var idx := members.find(nation)
		var defs := TournamentDatabase.divisions_of(tid)
		var up := 0
		var down := 0
		var bottom := true
		for i in range(defs.size()):
			if String(defs[i]["division_id"]) == div:
				up = int(defs[i]["up"])
				down = int(defs[i]["down"])
				bottom = i == defs.size() - 1 or InternationalDivisions.members(world, tid, String(defs[i + 1]["division_id"])).is_empty()
		var target := size
		var text := ""
		if div == "top":
			if idx < 3:
				target = 3
				text = "win a medal"
			elif idx < 8:
				target = 8
				text = "reach the quarter-finals"
			else:
				target = size - down
				text = "stay in the Top Division"
		elif idx < up:
			target = up
			text = "win promotion"
		elif idx < size / 2:
			target = int(ceil(float(size) / 2.0))
			text = "finish in the top half"
		elif not bottom:
			target = size - down
			text = "avoid relegation"
		else:
			target = maxi(1, size - 1)
			text = "finish above last place"
		goals.append({"tid": tid, "division": div, "target": target, "status": "open", "result": "",
			"text": "%s: %s (%s)" % [String(TITLES[tid]), text, TournamentDatabase.division_name(tid, div)]})
	goals.append({"tid": "money", "division": "", "target": 0, "status": "open", "result": "",
		"text": "Finances: end the year with money in the bank"})
	d["goals"] = goals


static func _confidence(d: Dictionary, delta: float, line: String) -> void:
	d["confidence"] = clampf(float(d["confidence"]) + delta, 0.0, 100.0)
	var entries: Array = d.get("log", [])
	entries.append(line)
	d["log"] = entries.slice(maxi(0, entries.size() - 8))


## A finished tournament: the board judges the goal, prize money comes in, travel goes out.
## place is within the division played (1 = won it). Returns news lines.
static func tournament_result(world: Dictionary, tid: String, division: String, place: int, size: int,
		promoted: bool, relegated: bool, core_budget: float) -> Array:
	var news: Array = []
	var d := data(world)
	var senior := tid == "worlds" or tid == "olympics"
	var scale := 1.0 if senior else 0.4
	# Travel and staff for the tournament.
	spend(world, "National team travel", core_budget * 0.04 + 0.01)
	# Prize money.
	var prize := 0.0
	if tid == "olympics":
		prize = maxf(0.1, 1.5 - 0.1 * float(place - 1))
	elif division == "top":
		prize = maxf(0.1, 1.0 - 0.055 * float(place - 1)) * scale
	else:
		prize = (0.05 + (0.03 if promoted else 0.0)) * scale
	earn(world, "Prize money", snappedf(prize, 0.001))
	# Prestige and exposure for next year's sponsors and TV.
	var season: Dictionary = d["season"]
	var prestige := float(season.get("prestige", 0.0))
	if division == "top" or tid == "olympics":
		if place == 1:
			prestige += 0.5 * scale
		elif place == 2:
			prestige += 0.35 * scale
		elif place == 3:
			prestige += 0.25 * scale
	if promoted:
		prestige += 0.15 * scale
	if relegated:
		prestige -= 0.1 * scale
	season["prestige"] = clampf(prestige, 0.0, 1.0)
	if tid == "olympics":
		season["exposure"] = clampf(float(season.get("exposure", 0.0)) + 0.2, 0.0, 1.0)
	# The board's goal for this tournament.
	for g in d.get("goals", []):
		if String(g["tid"]) != tid or String(g["status"]) != "open":
			continue
		var target := int(g["target"])
		g["result"] = "%d of %d" % [place, size]
		if place <= target:
			g["status"] = "met"
			var bonus := 5.0 if place <= target - 2 else 0.0
			_confidence(d, 10.0 + bonus, "Goal met: %s (finished %d)." % [String(g["text"]), place])
			news.append("The board is happy: %s, done." % String(g["text"]).to_lower())
		else:
			g["status"] = "missed"
			var drop := 6.0 if place <= target + 2 else 12.0
			_confidence(d, -drop, "Goal missed: %s (finished %d)." % [String(g["text"]), place])
			news.append("The board is disappointed: %s, missed." % String(g["text"]).to_lower())
	return news


## After December: the money goal, then next year's plan from confidence, prestige and exposure.
## core_budget: the budget before this (infrastructure and fees). Returns the new budget.
static func year_end(world: Dictionary, nation: String, year: int, core_budget: float) -> float:
	var d := data(world)
	var met := 0
	for g in d.get("goals", []):
		if String(g["tid"]) == "money" and String(g["status"]) == "open":
			if float(d["balance"]) >= 0.0:
				g["status"] = "met"
				_confidence(d, 5.0, "The books balance.")
			else:
				g["status"] = "missed"
				_confidence(d, -10.0, "The federation is in debt.")
		if String(g["status"]) == "met":
			met += 1
	var goals: Array = d.get("goals", [])
	var season: Dictionary = d["season"]
	var prestige := clampf(float(season.get("prestige", 0.0)) + 0.2 * float(met) / maxf(1.0, float(goals.size())), 0.0, 1.0)
	var div := InternationalDivisions.division_of(world, "worlds", nation)
	var exposure := float(season.get("exposure", 0.0))
	exposure += 0.6 if div == "top" else (0.35 if div.begins_with("d1") else (0.2 if div.begins_with("d2") else 0.1))
	var heated := 0
	for r in Rivalries.top_for(world, nation, 5):
		if float(r["heat"]) >= 55.0:
			heated += 1
	exposure = clampf(exposure + minf(0.2, 0.05 * float(heated)), 0.0, 1.0)
	var gov := 0.8 + 0.4 * float(d["confidence"]) / 100.0
	var history: Array = d.get("history", [])
	history.append({"year": year, "income": _sum(d["income"]), "spending": _sum(d["spending"]), "balance": float(d["balance"]),
		"budget": budget_of(d), "confidence": float(d["confidence"]), "met": met, "goals": goals.size(),
		"income_lines": (d["income"] as Dictionary).duplicate(), "spending_lines": (d["spending"] as Dictionary).duplicate()})
	d["history"] = history.slice(maxi(0, history.size() - 12))
	d["plan"] = _plan(core_budget, gov, prestige, exposure)
	d["income"] = {}
	d["spending"] = {}
	d["season"] = {"prestige": prestige * 0.5, "exposure": 0.0}
	return budget_of(d)


static func _sum(lines: Dictionary) -> float:
	var total := 0.0
	for k in lines.keys():
		total += float(lines[k])
	return total
