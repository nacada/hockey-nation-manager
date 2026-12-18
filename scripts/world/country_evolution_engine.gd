extends RefCounted
## How countries change from year to year.
##
## World ranking (IIHF style): every nation gets points for where it finished in
## the World Championship (all divisions) and the Olympics. The ranking adds up the
## last four Worlds and the last Olympics, weighted 100% / 75% / 50% / 25% by age.
## A Top Division win is worth 1600 points; each place lower is 20 fewer.
##
## Once a year, each nation's hockey profile moves toward what is really happening:
##   hockey_strength  toward the quality of its best 23 players (20% a year)
##   hockey_interest  up with medals, Top Division places and promotions,
##                    down with relegations (small steps; infrastructure moves it too)
##   annual_new_player_factor follows interest; goalie_bias drifts slowly
## and a line goes into the country's history.

const PLACE_POINTS_TOP := 1600.0
const PLACE_STEP := 20.0
const AGE_WEIGHTS := [1.0, 0.75, 0.5, 0.25]
const STRENGTH_PULL := 0.2

var _rng := RandomNumberGenerator.new()


func _init(seed_value: int = 0) -> void:
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value


## Points for an overall place (1 = world champion).
## Past 60th the step shrinks so the whole world keeps an order.
static func place_points(place: int) -> float:
	if place <= 60:
		return PLACE_POINTS_TOP - float(place - 1) * PLACE_STEP
	return maxf(10.0, PLACE_POINTS_TOP - 59.0 * PLACE_STEP - float(place - 60) * 2.5)


## Stores a senior tournament's overall order (Worlds or Olympics) for the ranking.
static func record_result(world: Dictionary, tournament_id: String, year: int, overall: Array) -> void:
	var results: Dictionary = world.get("ranking_results", {})
	world["ranking_results"] = results
	var points := {}
	for i in range(overall.size()):
		points[String(overall[i])] = place_points(i + 1)
	results["%s_%d" % [tournament_id, year]] = {"tournament": tournament_id, "year": year, "points": points}
	# Keep only what can still count.
	for key in results.keys():
		if int(results[key]["year"]) < year - 5:
			results.erase(key)


## Recomputes every nation's ranking score and rank from the stored results.
static func update_rankings(world: Dictionary, country_database, year: int) -> void:
	var results: Dictionary = world.get("ranking_results", {})
	if results.is_empty():
		return
	_seed_history(world, results, country_database, year)
	var scores := {}
	var latest_olympics := -1
	for r in results.values():
		if String(r["tournament"]) == "olympics":
			latest_olympics = maxi(latest_olympics, int(r["year"]))
	for r in results.values():
		var age := year - int(r["year"])
		var weight := 0.0
		if String(r["tournament"]) == "worlds" and age >= 0 and age < AGE_WEIGHTS.size():
			weight = float(AGE_WEIGHTS[age])
		elif String(r["tournament"]) == "olympics" and int(r["year"]) == latest_olympics and age < AGE_WEIGHTS.size():
			weight = float(AGE_WEIGHTS[age])
		if weight <= 0.0:
			continue
		for nation in r["points"].keys():
			scores[nation] = float(scores.get(nation, 0.0)) + float(r["points"][nation]) * weight
	var names: Array = country_database.list_countries()
	names.sort_custom(func(a, b) -> bool:
		var sa := float(scores.get(a, 0.0))
		var sb := float(scores.get(b, 0.0))
		if not is_equal_approx(sa, sb):
			return sa > sb
		return country_database.get_current_rank(a) < country_database.get_current_rank(b))
	for i in range(names.size()):
		var n := String(names[i])
		var state: Dictionary = country_database.get_current_ranking_state(n)
		state["previous_rank"] = int(state.get("current_rank", i + 1))
		state["current_rank"] = i + 1
		state["current_score"] = float(scores.get(n, 0.0))
		country_database.set_current_ranking_state(n, "men", state)


## The starting ranking stands in for the three Worlds before the career began, so
## it fades out over four years instead of vanishing after the first tournament.
static func _seed_history(world: Dictionary, results: Dictionary, country_database, year: int) -> void:
	if bool(world.get("ranking_history_seeded", false)):
		return
	world["ranking_history_seeded"] = true
	var points := {}
	for n in country_database.list_countries():
		points[String(n)] = place_points(int(country_database.get_current_rank(String(n))))
	for back in range(1, 4):
		results["start_%d" % back] = {"tournament": "worlds", "year": year - back, "points": points.duplicate()}


## The yearly step. world_state and player_pool are optional (older callers pass only the database).
func progress_world_year(country_database, world_state: Dictionary = {}, player_pool: Array = []) -> Dictionary:
	var reports: Array = []
	var year := int(world_state.get("year", 2026)) - 1
	# Quality of each nation's best 23 (by the national team they play for).
	var best := {}
	for p in player_pool:
		var n: String = p.sporting_nation()
		if not best.has(n):
			best[n] = []
		(best[n] as Array).append(float(p.current_ability))
	var moves: Dictionary = world_state.get("international_moves", {})
	for nation in country_database.list_countries():
		var country: Dictionary = country_database.get_country_ref(nation)
		if country.is_empty():
			continue
		var before_s := float(country.get("hockey_strength", 0.05))
		var before_i := float(country.get("hockey_interest", 0.05))
		var s := before_s
		var list: Array = best.get(nation, [])
		if list.size() >= 12:
			list.sort()
			list.reverse()
			var total := 0.0
			var top := mini(23, list.size())
			for k in range(top):
				total += float(list[k])
			var measured := clampf((total / float(top) - 35.0) / 45.0, 0.02, 1.0)
			s = lerpf(before_s, measured, STRENGTH_PULL)
		# Interest: results this year.
		var interest := before_i
		var m: Dictionary = moves.get(nation, {})
		interest += 0.03 * int(m.get("gold", 0)) + 0.015 * int(m.get("medal", 0)) + 0.01 * int(m.get("promoted", 0)) \
			- 0.01 * int(m.get("relegated", 0)) + 0.004 * int(m.get("top_division", 0))
		interest += _rng.randfn(0.0, 0.004)
		interest = clampf(interest, 0.005, 1.0)
		country["hockey_strength"] = snappedf(s, 0.001)
		country["hockey_interest"] = snappedf(interest, 0.001)
		country["annual_new_player_factor"] = snappedf(0.15 + 0.35 * interest, 0.001)
		country["goalie_bias"] = snappedf(clampf(float(country.get("goalie_bias", 0.0)) + _rng.randfn(0.0, 0.02), 0.0, 3.0), 0.01)
		var history: Array = country.get("country_history", [])
		history.append({"year": year, "rank": country_database.get_current_rank(nation), "strength": country["hockey_strength"],
			"interest": country["hockey_interest"], "players": list.size()})
		if history.size() > 40:
			history.pop_front()
		country["country_history"] = history
		reports.append({"nation": nation, "strength_change": s - before_s, "interest_change": interest - before_i})
	world_state["international_moves"] = {}
	return {"country_reports": reports}
