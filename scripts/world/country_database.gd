class_name CountryDatabase
extends RefCounted

const DATA_PATH := "res://data/countries.json"
const DEFAULT_RUNTIME_EXPORT_PATH := "user://country_runtime_state.json"
const DEFAULT_RANKING_GENDER := "men"
const MUTABLE_COUNTRY_KEYS := {
	"hockey_strength": true,
	"hockey_interest": true,
	"annual_new_player_factor": true,
	"goalie_bias": true,
	"league_counts": true,
	"league_rankings": true,
	"player_nationality_pool_ids": true,
	"junior_programs": true,
	"development_context": true,
	"development_state": true,
	"ranking_state": true,
	"tournament_assignments": true,
	"country_history": true,
	"emergent_leagues": true,
	"program_finances": true,
	"national_program": true,
	"infrastructure": true
}

var _static_payload: Dictionary = {}
var _static_countries_by_name: Dictionary = {}
var _country_states_by_name: Dictionary = {}

func _init() -> void:
	load_database()

func load_database(path: String = DATA_PATH) -> bool:
	if not FileAccess.file_exists(path):
		_static_payload = {}
		_static_countries_by_name = {}
		_country_states_by_name = {}
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return false
	_static_payload = parsed
	_rebuild_static_indexes()
	reset_runtime_state()
	return true

func reset_runtime_state() -> void:
	_country_states_by_name = {}
	for country_name in _static_countries_by_name.keys():
		var static_country: Dictionary = _static_countries_by_name[country_name]
		_country_states_by_name[country_name] = _build_runtime_country_from_static(static_country)

func save_database(path: String = DEFAULT_RUNTIME_EXPORT_PATH) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var payload := export_runtime_payload()
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	return true

func export_runtime_payload() -> Dictionary:
	return {
		"metadata": {
			"version": 1,
			"source_static_path": DATA_PATH,
			"country_count": _country_states_by_name.size()
		},
		"countries": export_country_states()
	}

func export_country_states() -> Dictionary:
	var countries: Dictionary = {}
	for name in _country_states_by_name.keys():
		countries[String(name)] = _extract_mutable_country_state(_country_states_by_name[name])
	return countries

func import_country_states(country_states: Dictionary) -> void:
	reset_runtime_state()
	for country_name in country_states.keys():
		var name := String(country_name)
		if not _country_states_by_name.has(name):
			continue
		var merged: Dictionary = _country_states_by_name[name].duplicate(true)
		var incoming_variant = country_states[country_name]
		if incoming_variant is Dictionary:
			var incoming: Dictionary = incoming_variant
			for key in incoming.keys():
				if MUTABLE_COUNTRY_KEYS.has(String(key)):
					merged[String(key)] = incoming[key]
		_apply_runtime_defaults(merged)
		_country_states_by_name[name] = merged

func get_country(name: String) -> Dictionary:
	return _country_states_by_name.get(name, {}).duplicate(true)

## Live (not copied) country state, for systems that update it every month.
func get_country_ref(name: String) -> Dictionary:
	return _country_states_by_name.get(name, {})

## Live youth development program for a nation (created on first use).
func get_program(name: String) -> Dictionary:
	var country: Dictionary = _country_states_by_name.get(name, {})
	if country.is_empty():
		return {}
	if not country.has("national_program"):
		country["national_program"] = NationalProgram.default_program(country)
	return country["national_program"]

func has_country(name: String) -> bool:
	return _country_states_by_name.has(name)

func list_countries() -> Array[String]:
	var names: Array[String] = []
	for name in _country_states_by_name.keys():
		names.append(String(name))
	names.sort()
	return names

func upsert_country(country: Dictionary) -> void:
	var name: String = String(country.get("name", "")).strip_edges()
	if name == "":
		return
	var merged: Dictionary = _country_states_by_name.get(name, {}).duplicate(true)
	if merged.is_empty():
		merged = _build_runtime_country_from_static(country)
	for key in country.keys():
		var key_name := String(key)
		if key_name == "name":
			continue
		if MUTABLE_COUNTRY_KEYS.has(key_name):
			merged[key_name] = country[key]
	_apply_runtime_defaults(merged)
	_country_states_by_name[name] = merged

func get_country_value(name: String, key: String, default_value = null):
	var country := get_country(name)
	return country.get(key, default_value)

func get_hockey_profile(name: String) -> Dictionary:
	var country := get_country(name)
	if country.is_empty():
		return {}
	return {
		"hockey_strength": float(country.get("hockey_strength", 0.08)),
		"hockey_interest": float(country.get("hockey_interest", 0.05)),
		"population_factor": float(country.get("population_factor", 0.18)),
		"goalie_bias": float(country.get("goalie_bias", 0.0)),
		"annual_new_player_factor": float(country.get("annual_new_player_factor", 0.25))
	}

func get_current_ranking_state(name: String, gender: String = DEFAULT_RANKING_GENDER) -> Dictionary:
	var country := get_country(name)
	if country.is_empty():
		return {}
	var ranking_state: Dictionary = country.get("ranking_state", {})
	var gender_state: Dictionary = ranking_state.get(gender, {})
	if gender_state.is_empty():
		return {
			"current_rank": int(country.get("world_ranking", 9999)),
			"current_score": float(country.get("national_team_score", 0.0)),
			"base_rank": int(country.get("world_ranking", 9999)),
			"base_score": float(country.get("national_team_score", 0.0))
		}
	return gender_state.duplicate(true)

func get_current_rank(name: String, gender: String = DEFAULT_RANKING_GENDER) -> int:
	return int(get_current_ranking_state(name, gender).get("current_rank", 9999))

func get_current_score(name: String, gender: String = DEFAULT_RANKING_GENDER) -> float:
	return float(get_current_ranking_state(name, gender).get("current_score", 0.0))

func list_countries_by_current_rank(gender: String = DEFAULT_RANKING_GENDER) -> Array[String]:
	var names := list_countries()
	names.sort_custom(func(a: String, b: String):
		var rank_a := get_current_rank(a, gender)
		var rank_b := get_current_rank(b, gender)
		if rank_a != rank_b:
			return rank_a < rank_b
		var score_a := get_current_score(a, gender)
		var score_b := get_current_score(b, gender)
		if not is_equal_approx(score_a, score_b):
			return score_a > score_b
		return a < b
	)
	return names

func set_current_ranking_state(name: String, gender: String, state: Dictionary) -> void:
	var country := get_country(name)
	if country.is_empty():
		return
	var ranking_state: Dictionary = country.get("ranking_state", {}).duplicate(true)
	ranking_state[gender] = state.duplicate(true)
	country["ranking_state"] = ranking_state
	upsert_country(country)

func set_tournament_assignment(name: String, tournament_id: String, assignment: Dictionary) -> void:
	var country := get_country(name)
	if country.is_empty():
		return
	var assignments: Dictionary = country.get("tournament_assignments", {}).duplicate(true)
	assignments[tournament_id] = assignment.duplicate(true)
	country["tournament_assignments"] = assignments
	upsert_country(country)

func clear_tournament_assignment(name: String, tournament_id: String) -> void:
	var country := get_country(name)
	if country.is_empty():
		return
	var assignments: Dictionary = country.get("tournament_assignments", {}).duplicate(true)
	assignments.erase(tournament_id)
	country["tournament_assignments"] = assignments
	upsert_country(country)

func apply_tournament_finish_results(tournament_id: String, ordered_finish: Array[String], gender: String = DEFAULT_RANKING_GENDER, weight: float = 1.0) -> void:
	if ordered_finish.is_empty():
		return
	var total_teams := ordered_finish.size()
	for i in range(ordered_finish.size()):
		var nation := String(ordered_finish[i])
		var country := get_country(nation)
		if country.is_empty():
			continue
		var state := get_current_ranking_state(nation, gender)
		var current_score := float(state.get("current_score", 0.0))
		var tournament_points := _ranking_points_for_finish(i + 1, total_teams)
		var adjusted_score := (current_score * 0.85) + (tournament_points * clampf(weight, 0.1, 2.0) * 0.15)
		state["current_score"] = adjusted_score
		state["last_tournament_id"] = tournament_id
		state["last_finish"] = i + 1
		set_current_ranking_state(nation, gender, state)
	_recompute_ranks_from_scores(gender)

func apply_league_representation_summary(summary_by_nation: Dictionary) -> void:
	for nation in summary_by_nation.keys():
		var country := get_country(String(nation))
		if country.is_empty():
			continue
		var representation: Dictionary = summary_by_nation[nation]
		var development_state: Dictionary = country.get("development_state", {}).duplicate(true)
		development_state["league_representation"] = {
			"total_league_players": int(representation.get("total_league_players", 0)),
			"high_ranking_league_players": int(representation.get("high_ranking_league_players", 0)),
			"elite_league_players": int(representation.get("elite_league_players", 0)),
			"high_league_points": float(representation.get("high_league_points", 0.0)),
			"league_breakdown": representation.get("league_breakdown", {}).duplicate(true)
		}
		country["development_state"] = development_state
		upsert_country(country)

func initialize_dynamic_state() -> void:
	reset_runtime_state()

func _recompute_ranks_from_scores(gender: String) -> void:
	var ordered := list_countries()
	ordered.sort_custom(func(a: String, b: String):
		var score_a := get_current_score(a, gender)
		var score_b := get_current_score(b, gender)
		if not is_equal_approx(score_a, score_b):
			return score_a > score_b
		return a < b
	)
	for i in range(ordered.size()):
		var nation := ordered[i]
		var state := get_current_ranking_state(nation, gender)
		state["current_rank"] = i + 1
		set_current_ranking_state(nation, gender, state)

func _ranking_points_for_finish(finish: int, total_teams: int) -> float:
	var clamped_finish := clampi(finish, 1, max(total_teams, 1))
	return maxf(100.0, 1600.0 - float(clamped_finish - 1) * (1200.0 / max(float(total_teams - 1), 1.0)))

func _rebuild_static_indexes() -> void:
	_static_countries_by_name = {}
	var countries: Array = _static_payload.get("countries", [])
	for entry_variant in countries:
		var entry: Dictionary = entry_variant
		var name: String = String(entry.get("name", ""))
		if name == "":
			continue
		_static_countries_by_name[name] = entry.duplicate(true)

func _build_runtime_country_from_static(static_country: Dictionary) -> Dictionary:
	var country := static_country.duplicate(true)
	_apply_runtime_defaults(country)
	return country

func _apply_runtime_defaults(country: Dictionary) -> void:
	var ranking_state: Dictionary = country.get("ranking_state", {}).duplicate(true)
	if not ranking_state.has("men"):
		ranking_state["men"] = {
			"current_rank": int(country.get("world_ranking", 9999)),
			"current_score": float(country.get("national_team_score", 0.0)),
			"base_rank": int(country.get("world_ranking", 9999)),
			"base_score": float(country.get("national_team_score", 0.0))
		}
	if not ranking_state.has("women"):
		ranking_state["women"] = {
			"current_rank": int(country.get("world_ranking", 9999)),
			"current_score": float(country.get("national_team_score", 0.0)),
			"base_rank": int(country.get("world_ranking", 9999)),
			"base_score": float(country.get("national_team_score", 0.0))
		}
	country["ranking_state"] = ranking_state
	country["tournament_assignments"] = country.get("tournament_assignments", {}).duplicate(true)
	country["country_history"] = country.get("country_history", []).duplicate(true)
	country["emergent_leagues"] = country.get("emergent_leagues", []).duplicate(true)
	country["junior_programs"] = country.get("junior_programs", []).duplicate(true)
	country["league_counts"] = country.get("league_counts", {}).duplicate(true)
	country["league_rankings"] = country.get("league_rankings", []).duplicate(true)
	country["player_nationality_pool_ids"] = country.get("player_nationality_pool_ids", []).duplicate(true)
	country["development_context"] = country.get("development_context", {}).duplicate(true)
	if not country.has("development_state"):
		country["development_state"] = _default_development_state()
	else:
		var development_state: Dictionary = country["development_state"].duplicate(true)
		if not development_state.has("league_representation"):
			development_state["league_representation"] = _default_league_representation()
		country["development_state"] = development_state
	if not country.has("program_finances"):
		country["program_finances"] = _build_initial_program_finances(country)

func _extract_mutable_country_state(country: Dictionary) -> Dictionary:
	var mutable_state := {}
	for key in MUTABLE_COUNTRY_KEYS.keys():
		if country.has(key):
			mutable_state[String(key)] = country[key]
	return mutable_state

func _default_development_state() -> Dictionary:
	return {
		"estimated_player_pool": 0,
		"hockey_revenue_score": 0.0,
		"player_surplus": 0,
		"supportable_pro_leagues": 0,
		"supportable_junior_programs": 0,
		"league_foundation_progress": 0.0,
		"junior_program_progress": 0.0,
		"league_ready_years": 0,
		"junior_ready_years": 0,
		"league_representation": _default_league_representation()
	}

func _default_league_representation() -> Dictionary:
	return {
		"total_league_players": 0,
		"high_ranking_league_players": 0,
		"elite_league_players": 0,
		"high_league_points": 0.0,
		"league_breakdown": {}
	}

func _build_initial_program_finances(country: Dictionary) -> Dictionary:
	var gdp_value = country.get("gdp_current_usd_billions", 0.0)
	var gdp_billions := 0.0 if gdp_value == null else float(gdp_value)
	var strength := float(country.get("hockey_strength", 0.05))
	var interest := float(country.get("hockey_interest", 0.05))
	var annual_budget := snappedf(maxf(0.25, (gdp_billions * 0.0065) * maxf(0.10, strength * interest)), 0.01)
	return {
		"currency": "USD_MILLIONS",
		"federation_balance": snappedf(annual_budget * 1.15, 0.01),
		"annual_budget": annual_budget,
		"revenue_ytd": 0.0,
		"expenses_ytd": 0.0,
		"last_year_revenue": annual_budget,
		"last_year_expenses": snappedf(annual_budget * 0.94, 0.01)
	}
