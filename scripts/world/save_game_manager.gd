class_name SaveGameManager
extends RefCounted

const LeagueDatabaseScript = preload("res://scripts/world/league_database.gd")
const PlayerScript = preload("res://scripts/sim/player.gd")
const TournamentDatabaseScript = preload("res://scripts/world/tournament_database.gd")

const SAVE_VERSION := 1
const DEFAULT_SAVE_PATH := "user://saves/debug_world_save.json"

var _league_database: LeagueDatabase = LeagueDatabaseScript.new()
var _tournament_database: TournamentDatabase = TournamentDatabaseScript.new()

func build_save_payload(world_state: Dictionary, player_pool: Array, country_database, save_name: String = "Debug World Save") -> Dictionary:
	var player_section: Dictionary = _build_player_section(player_pool)
	var league_and_team_section: Dictionary = _build_league_and_team_sections(player_pool)
	return {
		"metadata": {
			"save_version": SAVE_VERSION,
			"save_name": save_name,
			"created_at_utc": Time.get_datetime_string_from_system(true, true),
			"updated_at_utc": Time.get_datetime_string_from_system(true, true)
		},
		"world": _build_world_section(world_state),
		"countries": country_database.export_country_states(),
		"players": player_section,
		"leagues": league_and_team_section["leagues"],
		"teams": league_and_team_section["teams"],
		"tournaments": _build_tournament_section(country_database),
		"history": {
			"monthly_world_reports": world_state.get("monthly_history", []).duplicate(true)
		}
	}

func save_world(path: String, world_state: Dictionary, player_pool: Array, country_database, save_name: String = "Debug World Save") -> bool:
	var payload: Dictionary = build_save_payload(world_state, player_pool, country_database, save_name)
	var metadata: Dictionary = payload.get("metadata", {}).duplicate(true)
	metadata["updated_at_utc"] = Time.get_datetime_string_from_system(true, true)
	if not metadata.has("created_at_utc") or String(metadata.get("created_at_utc", "")) == "":
		metadata["created_at_utc"] = metadata["updated_at_utc"]
	payload["metadata"] = metadata
	return write_save_file(path, payload)

func write_save_file(path: String, payload: Dictionary) -> bool:
	var absolute_path: String = ProjectSettings.globalize_path(path)
	var save_dir: String = absolute_path.get_base_dir()
	if DirAccess.make_dir_recursive_absolute(save_dir) != OK and not DirAccess.dir_exists_absolute(save_dir):
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	return true

func load_world(path: String, country_database) -> Dictionary:
	var payload: Dictionary = read_save_file(path)
	if payload.is_empty():
		return {}
	var countries_variant: Variant = payload.get("countries", {})
	if countries_variant is Dictionary:
		country_database.import_country_states(countries_variant)
	var players: Array = _deserialize_players(payload.get("players", {}))
	return {
		"save_path": path,
		"metadata": payload.get("metadata", {}).duplicate(true),
		"world_state": payload.get("world", {}).duplicate(true),
		"player_pool": players,
		"countries": countries_variant.duplicate(true) if countries_variant is Dictionary else {}
	}

func read_save_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		return parsed
	return {}

## Save files only, newest first, without opening them: [{path, modified_unix, save_name, year}].
## Name and year come from the small clicker quick save next to each save, if there is one.
func list_save_files() -> Array:
	var out: Array = []
	var dir: DirAccess = DirAccess.open("user://saves")
	if dir == null:
		return out
	dir.list_dir_begin()
	while true:
		var entry: String = dir.get_next()
		if entry == "":
			break
		if dir.current_is_dir() or not entry.to_lower().ends_with(".json"):
			continue
		var path := "user://saves/" + entry
		var info := {"path": path, "modified_unix": FileAccess.get_modified_time(path), "save_name": entry.get_basename(), "year": 0}
		var quick := path.get_basename() + ".clk"
		if FileAccess.file_exists(quick):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(quick))
			if parsed is Dictionary:
				info["save_name"] = String((parsed as Dictionary).get("save_name", info["save_name"]))
				info["year"] = int((parsed as Dictionary).get("year", 0))
		out.append(info)
	dir.list_dir_end()
	out.sort_custom(func(a, b) -> bool: return int(a["modified_unix"]) > int(b["modified_unix"]))
	return out


func list_save_summaries() -> Array[Dictionary]:
	var summaries: Array[Dictionary] = []
	var dir: DirAccess = DirAccess.open("user://saves")
	if dir == null:
		return summaries
	dir.list_dir_begin()
	while true:
		var entry: String = dir.get_next()
		if entry == "":
			break
		if dir.current_is_dir():
			continue
		if not entry.to_lower().ends_with(".json"):
			continue
		var path: String = "user://saves/%s" % entry
		var payload: Dictionary = read_save_file(path)
		if payload.is_empty():
			continue
		var metadata: Dictionary = payload.get("metadata", {})
		var world: Dictionary = payload.get("world", {})
		summaries.append({
			"path": path,
			"file_name": entry,
			"save_name": String(metadata.get("save_name", entry.get_basename())),
			"updated_at_utc": String(metadata.get("updated_at_utc", "")),
			"created_at_utc": String(metadata.get("created_at_utc", "")),
			"year": int(world.get("year", 2026)),
			"month": int(world.get("month", 1)),
			"months_elapsed": int(world.get("months_elapsed", 0)),
			"modified_unix": FileAccess.get_modified_time(path)
		})
	dir.list_dir_end()
	summaries.sort_custom(func(a: Dictionary, b: Dictionary): return int(a.get("modified_unix", 0)) > int(b.get("modified_unix", 0)))
	return summaries

func get_most_recent_save_summary() -> Dictionary:
	var summaries: Array[Dictionary] = list_save_summaries()
	if summaries.is_empty():
		return {}
	return summaries[0].duplicate(true)

func create_new_save_path() -> String:
	var stamp: Dictionary = Time.get_datetime_dict_from_system(true)
	return "user://saves/save_%04d%02d%02d_%02d%02d%02d.json" % [
		int(stamp.get("year", 2026)),
		int(stamp.get("month", 1)),
		int(stamp.get("day", 1)),
		int(stamp.get("hour", 0)),
		int(stamp.get("minute", 0)),
		int(stamp.get("second", 0))
	]

func _build_world_section(world_state: Dictionary) -> Dictionary:
	return {
		"year": int(world_state.get("year", 2026)),
		"month": int(world_state.get("month", 1)),
		"months_elapsed": int(world_state.get("months_elapsed", 0)),
		"managed_nation": String(world_state.get("managed_nation", "")),
		"last_month_report": world_state.get("last_month_report", {}).duplicate(true),
		"finalized_rosters": world_state.get("finalized_rosters", {}).duplicate(true),
		# A tournament half-played on the tournament screen, and finished ones waiting for Continue.
		"active_tournament": world_state.get("active_tournament", {}).duplicate(true),
		"completed_tournaments": world_state.get("completed_tournaments", {}).duplicate(true),
		# Named junior/pro teams and the rinks they call home.
		"venues": world_state.get("venues", {}).duplicate(true),
		# Founded leagues, seasons, standings, champions and cups.
		"league_play": world_state.get("league_play", {}).duplicate(true),
		# Stats, records, leaders and season archives per league and team.
		"history_book": world_state.get("history_book", {}).duplicate(true),
		# Division tiers, Olympic fields, ranking results and this year's international results.
		"divisions": world_state.get("divisions", {}).duplicate(true),
		"ranking_results": world_state.get("ranking_results", {}).duplicate(true),
		"ranking_history_seeded": bool(world_state.get("ranking_history_seeded", false)),
		"international_moves": world_state.get("international_moves", {}).duplicate(true),
		# Rivalries between nations, and your lower-division results waiting for the main tournament.
		"rivalries": world_state.get("rivalries", {}).duplicate(true),
		"user_division_results": world_state.get("user_division_results", {}).duplicate(true),
		# Head coaches, your federation's books and board, and you.
		"coaches": world_state.get("coaches", {}).duplicate(true),
		"federation": world_state.get("federation", {}).duplicate(true),
		"manager": world_state.get("manager", {}).duplicate(true),
		# Last month's town camps and the latest senior camp (your nation).
		"town_camps": world_state.get("town_camps", {}).duplicate(true),
		"senior_camp": world_state.get("senior_camp", {}).duplicate(true),
		# Puck Clicker: money, store, clicks, the real-time clock and the news feed.
		"clicker": world_state.get("clicker", {}).duplicate(true)
	}

func _build_player_section(player_pool: Array) -> Dictionary:
	var players: Dictionary = {}
	for player in player_pool:
		players[str(player.id)] = _serialize_player(player)
	return {
		"count": player_pool.size(),
		"by_id": players
	}

func _serialize_player(player) -> Dictionary:
	return {
		"id": int(player.id),
		"first_name": String(player.first_name),
		"last_name": String(player.last_name),
		"nation": String(player.nation),
		"position": String(player.position),
		"handedness": String(player.handedness),
		"age": int(player.age),
		"birth_year": int(player.birth_year),
		"debug_quality": int(player.debug_quality),
		"current_ability": float(player.current_ability),
		"development_rate": float(player.development_rate),
		"consistency": float(player.consistency),
		"core_stats": player.core_stats.duplicate(true),
		"personality": player.personality.duplicate(true),
		"chemistry_links": player.chemistry_links.duplicate(true),
		"skill_badge_slots": int(player.skill_badge_slots),
		"tendency_badge_slots": int(player.tendency_badge_slots),
		"badge_levels": player.badge_levels.duplicate(true),
		"badge_slot_types": player.badge_slot_types.duplicate(true),
		"visible_traits": player.visible_traits.duplicate(true),
		"assignment": {
			"current_league_id": String(player.current_league_id),
			"current_league_name": String(player.current_league_name),
			"current_team_name": String(player.current_team_name)
		},
		"contract": {
			"years_total": int(player.contract_years_total),
			"years_remaining": int(player.contract_years_remaining),
			"value_aav": float(player.contract_value_aav),
			"value_total": float(player.contract_value_total),
			"signed_year": int(player.contract_signed_year)
		},
		"season_history": player.career_history.duplicate(true),
		"appearance": player.get_appearance().duplicate(true),
		"body": {"adult_height_cm": int(player.adult_height_cm), "build_kg": float(player.build_kg), "hometown": String(player.hometown)},
		"nationality": {"other": player.other_nations.duplicate(), "represents": String(player.represents),
			"locked": bool(player.national_locked), "seasons_in": player.seasons_in.duplicate(), "rolled": bool(player.heritage_rolled)},
		"club": {"morale": float(player.morale), "team_seasons": int(player.team_seasons)},
		"honours": {"awards": player.awards.duplicate(), "caps": int(player.caps), "intl_goals": int(player.intl_goals),
			"intl_points": int(player.intl_points), "medals": player.intl_medals.duplicate(),
			"mates": player.intl_mates.duplicate(true)},
		"character_traits": player.character_traits.duplicate(),
		"dev_focus": player.dev_focus,
		"custom": bool(player.custom)
	}

func _build_league_and_team_sections(player_pool: Array) -> Dictionary:
	var leagues: Dictionary = {}
	var teams: Dictionary = {}
	for league in _league_database.list_leagues():
		var league_id := String(league.get("league_id", ""))
		leagues[league_id] = {
			"league_id": league_id,
			"name": String(league.get("name", "")),
			"league_type": String(league.get("league_type", "")),
			"tier": int(league.get("tier", 0)),
			"region": String(league.get("region", "")),
			"countries": league.get("countries", []).duplicate(true),
			"team_count": int(league.get("team_count", 0)),
			"games_per_team": int(league.get("games_per_team", 0)),
			"season_state": {
				"status": "not_started",
				"current_day": 0,
				"standings": {},
				"schedule": [],
				"results": []
			}
		}
		var team_lookup: Dictionary = _build_team_state_for_league(league_id, league, player_pool)
		for team_id in team_lookup.keys():
			teams[String(team_id)] = team_lookup[team_id]
	return {
		"leagues": leagues,
		"teams": teams
	}

func _build_team_state_for_league(league_id: String, league: Dictionary, player_pool: Array) -> Dictionary:
	var team_count := int(league.get("team_count", 0))
	var countries: Array = league.get("countries", [])
	var teams: Dictionary = {}
	for team_index in range(team_count):
		var team_name := "Team %02d" % (team_index + 1)
		var team_id := "%s_team_%02d" % [league_id, team_index + 1]
		teams[team_id] = {
			"team_id": team_id,
			"league_id": league_id,
			"name": team_name,
			"country": "" if countries.is_empty() else String(countries[min(team_index, countries.size() - 1)]),
			"roster_player_ids": [],
			"prospect_player_ids": [],
			"staff": {},
			"finances": {
				"cash_balance": 0.0,
				"payroll_current": 0.0,
				"payroll_committed_next_year": 0.0
			},
			"season_record": {
				"wins": 0,
				"losses": 0,
				"ot_losses": 0,
				"points": 0,
				"goals_for": 0,
				"goals_against": 0
			},
			"history": []
		}
	for player in player_pool:
		if String(player.current_league_id) != league_id:
			continue
		var team_name := String(player.current_team_name)
		if team_name == "":
			continue
		var team_id := "%s_%s" % [league_id, team_name.to_lower().replace(" ", "_")]
		if not teams.has(team_id):
			teams[team_id] = {
				"team_id": team_id,
				"league_id": league_id,
				"name": team_name,
				"country": String(player.nation),
				"roster_player_ids": [],
				"prospect_player_ids": [],
				"staff": {},
				"finances": {
					"cash_balance": 0.0,
					"payroll_current": 0.0,
					"payroll_committed_next_year": 0.0
				},
				"season_record": {
					"wins": 0,
					"losses": 0,
					"ot_losses": 0,
					"points": 0,
					"goals_for": 0,
					"goals_against": 0
				},
				"history": []
			}
		var roster_ids: Array = teams[team_id]["roster_player_ids"]
		roster_ids.append(int(player.id))
		teams[team_id]["roster_player_ids"] = roster_ids
		var finances: Dictionary = teams[team_id]["finances"]
		finances["payroll_current"] = float(finances.get("payroll_current", 0.0)) + float(player.contract_value_aav)
		finances["payroll_committed_next_year"] = float(finances.get("payroll_committed_next_year", 0.0)) + float(player.contract_value_aav)
		teams[team_id]["finances"] = finances
	return teams

func _build_tournament_section(country_database) -> Dictionary:
	var tournaments: Dictionary = {}
	var countries: Array[String] = country_database.list_countries()
	for tournament in _tournament_database.list_tournaments():
		var tournament_id := String(tournament.get("tournament_id", ""))
		var assignments: Dictionary = {}
		for country_name in countries:
			var country: Dictionary = country_database.get_country(country_name)
			var country_assignments: Dictionary = country.get("tournament_assignments", {})
			if country_assignments.has(tournament_id):
				assignments[country_name] = country_assignments[tournament_id]
		tournaments[tournament_id] = {
			"tournament_id": tournament_id,
			"name": String(tournament.get("name", "")),
			"gender": String(tournament.get("gender", "")),
			"age_group": String(tournament.get("age_group", "")),
			"assignments_by_country": assignments,
			"results_history": []
		}
	return tournaments

func _deserialize_players(players_section_variant) -> Array:
	var player_pool: Array = []
	var players_section: Dictionary = players_section_variant if players_section_variant is Dictionary else {}
	var by_id: Dictionary = players_section.get("by_id", {})
	for player_id in by_id.keys():
		var player_data_variant = by_id[player_id]
		if not (player_data_variant is Dictionary):
			continue
		player_pool.append(_deserialize_player(player_data_variant))
	player_pool.sort_custom(func(a, b): return int(a.id) < int(b.id))
	return player_pool

func _deserialize_player(player_data: Dictionary):
	var player = PlayerScript.new()
	player.id = int(player_data.get("id", 0))
	player.first_name = String(player_data.get("first_name", ""))
	player.custom = bool(player_data.get("custom", false))
	player.last_name = String(player_data.get("last_name", ""))
	player.nation = String(player_data.get("nation", ""))
	player.position = String(player_data.get("position", ""))
	player.handedness = String(player_data.get("handedness", "L"))
	player.age = int(player_data.get("age", 18))
	player.birth_year = int(player_data.get("birth_year", 2008))
	player.debug_quality = int(player_data.get("debug_quality", -1))
	player.current_ability = float(player_data.get("current_ability", 20.0))
	player.development_rate = float(player_data.get("development_rate", 1.0))
	player.consistency = float(player_data.get("consistency", 0.5))
	player.core_stats = player_data.get("core_stats", {}).duplicate(true)
	player.personality = {}
	player.chemistry_links = player_data.get("chemistry_links", []).duplicate(true)
	player.skill_badge_slots = int(player_data.get("skill_badge_slots", 0))
	player.tendency_badge_slots = int(player_data.get("tendency_badge_slots", 0))
	player.badge_levels = player_data.get("badge_levels", {}).duplicate(true)
	player.badge_slot_types = player_data.get("badge_slot_types", {}).duplicate(true)
	player.visible_traits.assign(player_data.get("visible_traits", []).duplicate(true))
	var assignment: Dictionary = player_data.get("assignment", {})
	player.current_league_id = String(assignment.get("current_league_id", ""))
	player.current_league_name = String(assignment.get("current_league_name", ""))
	player.current_team_name = String(assignment.get("current_team_name", ""))
	var contract: Dictionary = player_data.get("contract", {})
	player.contract_years_total = int(contract.get("years_total", 0))
	player.contract_years_remaining = int(contract.get("years_remaining", 0))
	player.contract_value_aav = float(contract.get("value_aav", 0.0))
	player.contract_value_total = float(contract.get("value_total", 0.0))
	player.contract_signed_year = int(contract.get("signed_year", 0))
	player.career_history.assign(player_data.get("season_history", []).duplicate(true))
	# Older saves have no face; get_appearance() rebuilds the same one from id + name.
	player.appearance = player_data.get("appearance", {}).duplicate(true)
	player.character_traits = player_data.get("character_traits", []).duplicate()
	player.dev_focus = String(player_data.get("dev_focus", ""))
	# Older saves have no body; ensure_body() rolls the same one from id + name.
	var body: Dictionary = player_data.get("body", {})
	player.adult_height_cm = int(body.get("adult_height_cm", 0))
	player.build_kg = float(body.get("build_kg", 0.0))
	player.hometown = String(body.get("hometown", ""))
	player.ensure_youth_history()
	var nat: Dictionary = player_data.get("nationality", {})
	player.other_nations = (nat.get("other", []) as Array).duplicate()
	player.represents = String(nat.get("represents", ""))
	player.national_locked = bool(nat.get("locked", false))
	player.seasons_in = (nat.get("seasons_in", {}) as Dictionary).duplicate()
	player.heritage_rolled = bool(nat.get("rolled", false))
	player.ensure_heritage()
	var club: Dictionary = player_data.get("club", {})
	player.morale = float(club.get("morale", 0.6))
	player.team_seasons = int(club.get("team_seasons", 0))
	var honours: Dictionary = player_data.get("honours", {})
	player.awards = (honours.get("awards", []) as Array).duplicate()
	player.caps = int(honours.get("caps", 0))
	player.intl_goals = int(honours.get("intl_goals", 0))
	player.intl_points = int(honours.get("intl_points", 0))
	player.intl_medals = (honours.get("medals", []) as Array).duplicate()
	player.intl_mates = (honours.get("mates", {}) as Dictionary).duplicate(true)
	player.normalize_badge_slots()
	# Recompute so older saves pick up the current ability formula.
	player.recalculate_current_ability()
	return player
