class_name NationalProgram
extends RefCounted
## Every nation's youth development program, AI and human alike, on the same rules.
##
## A program has:
##   - a yearly development IDEAL (Skating, Shooting, Playmaking, Truculence, Defense,
##     Goaltending). It shapes that year's newgens, nudges every youth player's growth
##     and badge learning toward it, and makes camps of the matching type work better.
##   - JUNIOR ROSTERS: a 25-man U18 and U20 national roster kept all year, each with
##     twice as many redshirts (50) behind it. The manager picks them; empty spots fill
##     with the best eligible players.
##   - a CAMP CALENDAR: up to 4 junior camps a year (July, August, December, April), each
##     for the U18 or U20 group (roster + redshirts), with a type and a quality paid for
##     out of the budget. There are no senior camps except the one before the Worlds and
##     Olympics (see WorldCycleSimulator), and towns run camps of their own every month.
## AI programs choose all of this themselves. A human-run program uses the manager's
## choices and only auto-fills what was left empty (e.g. invites for a camp).
##
## Program data lives on the country (country["national_program"]) and is saved with it.

const CampSimulatorScript = preload("res://scripts/sim/camp_simulator.gd")

const IDEALS := {
	"Skating": {"camp_type": "Skating", "stats": {"speed": 1.0, "awareness": 0.2},
		"badges": ["burner", "transition_operator", "gap_control"],
		"desc": "Fast, mobile players who win races and carry the puck through the neutral zone."},
	"Shooting": {"camp_type": "Shooting", "stats": {"hand_eye": 1.0, "compete": 0.2},
		"badges": ["sniper", "quick_hands", "closer"],
		"desc": "Finishers. More goal scorers and better shooters across the depth chart."},
	"Playmaking": {"camp_type": "Skills", "stats": {"creativity": 1.0, "awareness": 0.4},
		"badges": ["creator", "support_engine", "transition_operator"],
		"desc": "Vision and passing. Players who set others up and drive possession."},
	"Truculence": {"camp_type": "Strength", "stats": {"strength": 1.0, "compete": 0.8},
		"badges": ["power_driver", "board_battler", "net_driver"],
		"desc": "Size, grit and physical play. Winning battles along the boards and in front of the net."},
	"Defense": {"camp_type": "Defense", "stats": {"awareness": 0.8, "compete": 0.5},
		"badges": ["two_way_brain", "disruptor", "anchor", "shot_disruptor"],
		"desc": "Structure and positioning. Responsible two-way players and shutdown defenders."},
	"Goaltending": {"camp_type": "Goaltending", "stats": {"hand_eye": 0.6, "awareness": 0.6, "speed": 0.3},
		"badges": ["puck_reader", "big_save", "scrambler"], "goalies_only": true,
		"desc": "Build a goalie factory. Better young goaltenders and goalie badges."}
}

## Camp windows (months) and how many players each camp can take.
const CAMP_MONTHS := [7, 8, 12, 4]
## Which group each window is for by default (the U20 camp in December is right before
## the World Juniors, the April one before the U18 Worlds).
const CAMP_TEAM_BY_MONTH := {7: "u20", 8: "u18", 12: "u20", 4: "u18"}
## Junior national rosters: size, redshirts per roster spot, age limit.
const TEAMS := {"u18": {"label": "U18", "max_age": 18}, "u20": {"label": "U20", "max_age": 20}}
const ROSTER_SIZE := 25
const REDSHIRT_FACTOR := 2
const ROSTER_GOALIES := 3
const REDSHIRT_GOALIES := 4
const SKATER_CAMP_SPOTS := 24
const GOALIE_CAMP_SPOTS := 8
## Program year starts in June: budgets reset, AI picks its ideal and calendar.
const PROGRAM_YEAR_MONTH := 6
## Share of the federation's annual budget available for youth camps.
const CAMP_BUDGET_SHARE := 0.20
## A camp of quality q costs CAMP_COST_BASE * (0.05 + 0.6 q^2) million.
const CAMP_COST_BASE := 1.0
## Camp age limit (U18) comes from CampSimulator.MAX_CAMP_AGE.
const YOUTH_PLAN_MAX_AGE := 20
const MONTH_NAMES := ["", "January", "February", "March", "April", "May", "June", "July",
	"August", "September", "October", "November", "December"]

var _rng := RandomNumberGenerator.new()
var _camp_sim


func _init(seed_value: int = 0) -> void:
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value
	_camp_sim = CampSimulatorScript.new(seed_value + 31 if seed_value != 0 else 0)


# ======================================================================= program data

static func ideal_names() -> Array:
	return IDEALS.keys()


static func default_program(country: Dictionary) -> Dictionary:
	return {
		"human": false,
		"ideal": "Skating",
		"ideal_year": 0,
		"budget_spent": 0.0,
		"camp_plan": [],
		"history": []
	}


## Money available for camps this program year (USD millions).
static func camp_budget(country: Dictionary) -> float:
	var finances: Dictionary = country.get("program_finances", {})
	return maxf(0.05, float(finances.get("annual_budget", 0.25)) * CAMP_BUDGET_SHARE)


## 0-1: how good the program's coaches are (hockey culture, strength, money).
static func coaching(country: Dictionary) -> float:
	var strength := float(country.get("hockey_strength", 0.05))
	var interest := float(country.get("hockey_interest", 0.05))
	var money := clampf(log(1.0 + camp_budget(country)) / log(6.0), 0.0, 1.0)
	return clampf(strength * 0.55 + interest * 0.25 + money * 0.20, 0.05, 1.0)


static func camp_cost(quality: float) -> float:
	return CAMP_COST_BASE * (0.05 + 0.6 * quality * quality)


## Highest quality affordable for a given amount of money.
static func quality_for_money(money: float) -> float:
	return clampf(sqrt(maxf(0.0, money / CAMP_COST_BASE - 0.05) / 0.6), 0.0, 1.0)


## The quality players actually feel: what you paid for, limited by your coaches.
static func effective_quality(quality: float, country: Dictionary) -> float:
	# The head coach's development rating lifts (or drags) every camp.
	return quality * lerpf(0.6, 1.0, coaching(country)) * Coaches.dev_factor(String(country.get("name", "")))


static func planned_cost(program: Dictionary) -> float:
	var total := 0.0
	for camp in program.get("camp_plan", []):
		total += camp_cost(float(camp.get("quality", 0.0)))
	return total


static func camp_spots(camp_type: String) -> int:
	return GOALIE_CAMP_SPOTS if camp_type == "Goaltending" else SKATER_CAMP_SPOTS


# ======================================================================= junior rosters

static func team_of(camp: Dictionary) -> String:
	return String(camp.get("team", CAMP_TEAM_BY_MONTH.get(int(camp.get("month", 7)), "u18")))


static func rosters(program: Dictionary) -> Dictionary:
	if not program.has("rosters"):
		program["rosters"] = {"u18": [], "u20": []}
	if not program.has("redshirts"):
		program["redshirts"] = {"u18": [], "u20": []}
	return program


static func roster_ids(program: Dictionary, team: String) -> Array:
	return rosters(program)["rosters"].get(team, [])


static func redshirt_ids(program: Dictionary, team: String) -> Array:
	return rosters(program)["redshirts"].get(team, [])


static func is_team_eligible(player, team: String, nation: String) -> bool:
	return int(player.age) <= int(TEAMS[team]["max_age"]) and player.sporting_nation() == nation


## Drops players who aged out or left, then fills empty spots with the best eligible
## players (keeping a few goalies in each group). youth: the nation's players 20 and under.
func refresh_rosters(program: Dictionary, youth: Array, nation: String) -> void:
	rosters(program)
	for team in TEAMS.keys():
		var eligible := {}
		for p in youth:
			if is_team_eligible(p, String(team), nation):
				eligible[int(p.id)] = p
		var roster: Array = []
		for pid in roster_ids(program, String(team)):
			if eligible.has(int(pid)) and not roster.has(int(pid)):
				roster.append(int(pid))
		var reds: Array = []
		for pid in redshirt_ids(program, String(team)):
			if eligible.has(int(pid)) and not roster.has(int(pid)) and not reds.has(int(pid)):
				reds.append(int(pid))
		var rest: Array = []
		var benched: Array = program.get("benched", [])
		for pid in eligible.keys():
			if not roster.has(pid) and not reds.has(pid) and not benched.has(pid):
				rest.append(eligible[pid])
		rest.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
		_fill(roster, rest, eligible, ROSTER_SIZE, ROSTER_GOALIES)
		_fill(reds, rest, eligible, ROSTER_SIZE * REDSHIRT_FACTOR, REDSHIRT_GOALIES)
		program["rosters"][team] = roster
		program["redshirts"][team] = reds


## Fill a group to size from the best of rest (which shrinks), with at least min_goalies.
func _fill(group: Array, rest: Array, eligible: Dictionary, size_limit: int, min_goalies: int) -> void:
	var goalies := 0
	for pid in group:
		if String(eligible[int(pid)].position) == "G":
			goalies += 1
	var i := 0
	while goalies < min_goalies and i < rest.size() and group.size() < size_limit:
		if String(rest[i].position) == "G":
			group.append(int(rest[i].id))
			rest.remove_at(i)
			goalies += 1
		else:
			i += 1
	while group.size() < size_limit and not rest.is_empty():
		group.append(int(rest[0].id))
		rest.remove_at(0)


## Moves a player to "roster", "redshirt" or "out" of a team's group. Returns "" or why not.
static func set_roster_spot(program: Dictionary, team: String, pid: int, spot: String) -> String:
	rosters(program)
	var roster: Array = program["rosters"][team]
	var reds: Array = program["redshirts"][team]
	if spot == "roster" and not roster.has(pid) and roster.size() >= ROSTER_SIZE:
		return "The roster is full (%d). Move someone to the redshirts first." % ROSTER_SIZE
	if spot == "redshirt" and not reds.has(pid) and reds.size() >= ROSTER_SIZE * REDSHIRT_FACTOR:
		return "The redshirts are full (%d)." % (ROSTER_SIZE * REDSHIRT_FACTOR)
	roster.erase(pid)
	reds.erase(pid)
	if spot == "roster":
		roster.append(pid)
	elif spot == "redshirt":
		reds.append(pid)
	# Out players stay out until the manager adds them back.
	var benched: Array = program.get("benched", [])
	benched.erase(pid)
	if spot == "out":
		benched.append(pid)
	program["benched"] = benched
	return ""


static func is_camp_eligible(player, camp_type: String) -> bool:
	if not CampSimulatorScript.is_camp_eligible(player):
		return false
	var goalie := String(player.position) == "G"
	return goalie if camp_type == "Goaltending" else not goalie


# ======================================================================= monthly processing

## Runs every nation's program for one month. Call before league development.
func process_month(country_database, player_pool: Array, year: int, month: int) -> Dictionary:
	var by_nation := _youth_by_nation(player_pool)
	var report := {"camps_run": 0, "players_in_camps": 0, "new_ideals": 0, "human_camps": []}
	for nation in country_database.list_countries():
		var program: Dictionary = country_database.get_program(nation)
		var country: Dictionary = country_database.get_country_ref(nation)
		var youth: Array = by_nation.get(nation, [])
		if month == PROGRAM_YEAR_MONTH or int(program.get("ideal_year", 0)) == 0:
			_start_program_year(program, country, youth, year)
			report["new_ideals"] += 1
		# Development focuses are automatic for every nation (no plans screen).
		if month == 1:
			assign_ai_development_plans(program, youth)
		refresh_rosters(program, youth, nation)
		for camp in program.get("camp_plan", []):
			if int(camp.get("month", 0)) == month and String(camp.get("status", "planned")) == "planned":
				var result := _run_planned_camp(program, country, camp, youth, year)
				if not result.is_empty():
					report["camps_run"] += 1
					report["players_in_camps"] += int(result.get("players", 0))
					if bool(program.get("human", false)):
						result["nation"] = nation
						report["human_camps"].append(result)
	return report


## New program year: reset the budget; AI picks an ideal and a camp calendar.
func _start_program_year(program: Dictionary, country: Dictionary, youth: Array, year: int) -> void:
	program["budget_spent"] = 0.0
	program["ideal_year"] = year
	if bool(program.get("human", false)):
		# Keep the manager's choices; re-open last year's camps for the new year.
		var plan: Array = program.get("camp_plan", [])
		if plan.is_empty():
			program["camp_plan"] = ai_camp_plan(country, String(program.get("ideal", "Skating")))
		else:
			for camp in plan:
				camp["status"] = "planned"
				camp["invites"] = []
				camp["team"] = team_of(camp)
		return
	program["ideal"] = ai_pick_ideal(program, youth)
	program["camp_plan"] = ai_camp_plan(country, String(program["ideal"]))


## AI ideal: work on the youth pool's weakest area, but tend to stick with a plan.
func ai_pick_ideal(program: Dictionary, youth: Array) -> String:
	var current := String(program.get("ideal", ""))
	if current != "" and int(program.get("ideal_year", 0)) != 0 and _rng.randf() < 0.45:
		return current
	if youth.is_empty():
		return String(IDEALS.keys()[_rng.randi_range(0, IDEALS.size() - 1)])
	var weights := {}
	var goalies := 0
	for p in youth:
		if String(p.position) == "G":
			goalies += 1
	for ideal in IDEALS.keys():
		var def: Dictionary = IDEALS[ideal]
		if bool(def.get("goalies_only", false)):
			# Goalie factory when goalies are scarce.
			weights[ideal] = 1.6 if goalies < maxi(2, youth.size() / 10) else 0.4
			continue
		var total := 0.0
		var count := 0
		for p in youth:
			if String(p.position) == "G":
				continue
			total += _stat_blend(p, def["stats"])
			count += 1
		var avg := total / float(maxi(count, 1))
		weights[ideal] = maxf(0.2, (75.0 - avg) / 10.0)
	return _weighted_key(weights)


## AI calendar: up to 4 camps (the ideal's type first), as good as the budget allows.
func ai_camp_plan(country: Dictionary, ideal: String) -> Array:
	var budget := camp_budget(country)
	var camp_count := 4 if budget >= 0.6 else (3 if budget >= 0.25 else 2)
	var ideal_type := String(IDEALS.get(ideal, IDEALS["Skating"])["camp_type"])
	var types: Array = [ideal_type]
	var others: Array = ["Skating", "Shooting", "Skills", "Strength", "Defense"]
	others.erase(ideal_type)
	others.shuffle()
	while types.size() < camp_count:
		if types.size() == camp_count - 1 and ideal_type != "Goaltending" and _rng.randf() < 0.6:
			types.append("Goaltending")
		else:
			types.append(others.pop_front())
	var quality := quality_for_money(budget / float(camp_count))
	var plan: Array = []
	for i in range(camp_count):
		plan.append({"month": int(CAMP_MONTHS[i]), "type": String(types[i]), "quality": snappedf(quality, 0.01),
			"invites": [], "status": "planned", "team": String(CAMP_TEAM_BY_MONTH[int(CAMP_MONTHS[i])])})
	return plan


## AI development plans: each youth player without one gets a focus that fits him
## (his best area, or the nation's ideal).
func assign_ai_development_plans(program: Dictionary, youth: Array) -> void:
	for p in youth:
		if int(p.age) > YOUTH_PLAN_MAX_AGE or String(p.dev_focus) != "":
			continue
		p.dev_focus = suggest_focus(p, String(program.get("ideal", "")))


func suggest_focus(player, ideal: String) -> String:
	if String(player.position) == "G":
		return "Goaltending"
	if ideal != "" and ideal != "Goaltending" and _rng.randf() < 0.4:
		return ideal
	var best := "Skating"
	var best_value := -1.0
	for key in IDEALS.keys():
		if bool(IDEALS[key].get("goalies_only", false)):
			continue
		var v := _stat_blend(player, IDEALS[key]["stats"]) + _rng.randf_range(0.0, 6.0)
		if v > best_value:
			best_value = v
			best = String(key)
	return best


## Best eligible U18s for a camp: ability first, with a little scouting noise.
func auto_invites(camp_type: String, youth: Array) -> Array:
	var eligible: Array = []
	for p in youth:
		if is_camp_eligible(p, camp_type):
			eligible.append(p)
	var scored: Array = []
	for p in eligible:
		scored.append([float(p.current_ability) + _rng.randfn(0.0, 3.0), p])
	scored.sort_custom(func(a, b) -> bool: return float(a[0]) > float(b[0]))
	var out: Array = []
	for i in range(mini(camp_spots(camp_type), scored.size())):
		out.append(int(scored[i][1].id))
	return out


## Lock in a camp and run it right now (the manager's "run camp" button).
func run_camp_now(program: Dictionary, country: Dictionary, camp: Dictionary, youth: Array, year: int) -> Dictionary:
	return _run_planned_camp(program, country, camp, youth, year)


## Lock in the whole calendar and run every remaining camp now, in order.
func run_all_camps_now(program: Dictionary, country: Dictionary, youth: Array, year: int) -> Array:
	var camps: Array = []
	for camp in program.get("camp_plan", []):
		if String(camp.get("status", "planned")) == "planned":
			camps.append(camp)
	camps.sort_custom(func(a, b) -> bool: return (int(a["month"]) - PROGRAM_YEAR_MONTH + 12) % 12 < (int(b["month"]) - PROGRAM_YEAR_MONTH + 12) % 12)
	var results: Array = []
	for camp in camps:
		var entry := _run_planned_camp(program, country, camp, youth, year)
		if not entry.is_empty():
			results.append(entry)
	return results


func _run_planned_camp(program: Dictionary, country: Dictionary, camp: Dictionary, youth: Array, year: int) -> Dictionary:
	var camp_type := String(camp.get("type", "Skills"))
	var quality := float(camp.get("quality", 0.0))
	var cost := camp_cost(quality)
	var budget := camp_budget(country)
	if float(program.get("budget_spent", 0.0)) + cost > budget + 0.001:
		# Over budget: run it at whatever quality is left.
		quality = quality_for_money(maxf(0.0, budget - float(program.get("budget_spent", 0.0))))
		cost = camp_cost(quality)
	# Invitational: the team's roster plus its redshirts (goalies only for goalie camps).
	var team := team_of(camp)
	var max_age := int(TEAMS[team]["max_age"])
	var wanted := {}
	for pid in roster_ids(program, team):
		wanted[int(pid)] = true
	for pid in redshirt_ids(program, team):
		wanted[int(pid)] = true
	var auto_filled := false
	var players: Array = []
	for p in youth:
		if wanted.has(int(p.id)) and int(p.age) <= max_age and (String(p.position) == "G") == (camp_type == "Goaltending"):
			players.append(p)
	camp["status"] = "done"
	if players.is_empty():
		return {}
	program["budget_spent"] = float(program.get("budget_spent", 0.0)) + cost
	var ideal := String(program.get("ideal", ""))
	var context := {"ideal_camp_type": String(IDEALS.get(ideal, {}).get("camp_type", "")), "ideal": ideal, "max_age": max_age}
	var result: Dictionary = _camp_sim.run_camp(players, camp_type, effective_quality(quality, country), context)
	var gains := 0.0
	var badges := 0
	var best_name := ""
	var best_gain := -999.0
	var details: Array = []
	var earners: Array = []
	for r in result["results"]:
		var delta := float(r.get("ability_delta", 0.0))
		gains += delta
		var learned: Array = r.get("badge_changes", [])
		var new_traits: Array = r.get("trait_changes", [])
		badges += learned.size()
		if not learned.is_empty():
			earners.append({"pid": int(r.get("player_id", -1)), "name": String(r.get("player_name", "")), "badges": learned.duplicate()})
		if delta > best_gain:
			best_gain = delta
			best_name = String(r.get("player_name", ""))
		var line := "%s  %+.1f  (%s)" % [String(r.get("player_name", "")), delta, ", ".join(r.get("stat_changes", []))]
		if not learned.is_empty():
			line += "  New badges: " + ", ".join(learned)
		if not new_traits.is_empty():
			line += "  New trait: " + ", ".join(new_traits)
		details.append(line)
	var entry := {"year": year, "month": int(camp.get("month", 0)), "type": camp_type, "team": String(TEAMS[team]["label"]), "quality": snappedf(quality, 0.01),
		"players": players.size(), "avg_gain": snappedf(gains / float(players.size()), 0.01), "badges": badges,
		"standout": best_name, "auto_invites": auto_filled, "details": details, "earners": earners}
	camp["last_result"] = entry
	var history: Array = program.get("history", [])
	history.append(entry)
	if history.size() > 24:
		history = history.slice(history.size() - 24)
	program["history"] = history
	return entry


# ======================================================================= helpers

## Nation -> players of camp / development-plan age (20 and under).
func _youth_by_nation(player_pool: Array) -> Dictionary:
	var out := {}
	for p in player_pool:
		if int(p.age) > YOUTH_PLAN_MAX_AGE:
			continue
		var nation: String = p.sporting_nation()
		if not out.has(nation):
			out[nation] = []
		(out[nation] as Array).append(p)
	return out


static func _stat_blend(player, blend: Dictionary) -> float:
	var total := 0.0
	var weight := 0.0
	for stat_name in blend.keys():
		total += float(player.get_attribute(String(stat_name), 50.0)) * float(blend[stat_name])
		weight += float(blend[stat_name])
	return total / maxf(weight, 0.001)


func _weighted_key(weights: Dictionary) -> String:
	var total := 0.0
	for k in weights.keys():
		total += float(weights[k])
	var roll := _rng.randf() * total
	for k in weights.keys():
		roll -= float(weights[k])
		if roll <= 0.0:
			return String(k)
	return String(weights.keys()[0])


## Stats an ideal or focus works on, and its badges (used by development code).
static func focus_stats(key: String) -> Dictionary:
	return IDEALS.get(key, {}).get("stats", {})


static func focus_badges(key: String) -> Array:
	return IDEALS.get(key, {}).get("badges", [])


## Newgen shaping: the nation's current ideal leaves a mark on its new 15-year-olds.
## Returns true if the player was given a starting badge.
func shape_newgen(player, ideal: String) -> bool:
	var def: Dictionary = IDEALS.get(ideal, {})
	if def.is_empty():
		return false
	# Goalie ideals shape goalies; skater ideals shape skaters.
	if bool(def.get("goalies_only", false)) != (String(player.position) == "G"):
		return false
	var stats: Dictionary = def["stats"]
	for stat_name in stats.keys():
		var bump := _rng.randf_range(2.0, 6.0) * float(stats[stat_name])
		player.core_stats[stat_name] = clampf(player.get_attribute(String(stat_name)) + bump, 20.0, 99.0)
	if _rng.randf() < 0.22:
		var badges: Array = def["badges"]
		var badge_id := String(badges[_rng.randi_range(0, badges.size() - 1)])
		if int(player.badge_levels.get(badge_id, 0)) == 0:
			var slot_type := "tendency" if badge_id in ["closer", "power_driver", "anchor", "support_engine", "net_driver", "board_battler", "scrambler"] else "skill"
			var capacity := int(player.skill_badge_slots) if slot_type == "skill" else int(player.tendency_badge_slots)
			if player.get_filled_badge_slots(slot_type) < capacity:
				player.badge_levels[badge_id] = 1
				player.badge_slot_types[badge_id] = slot_type
				player.recalculate_current_ability()
				return true
	player.recalculate_current_ability()
	return false
