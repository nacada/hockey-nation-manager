class_name TournamentSeeder
extends RefCounted

const TournamentDatabaseScript = preload("res://scripts/world/tournament_database.gd")

var _tournament_database := TournamentDatabaseScript.new()

func seed_pyramid_tournament(country_database, tournament_id: String, gender: String = "men") -> Dictionary:
	var tournament := _tournament_database.get_tournament(tournament_id)
	if tournament.is_empty():
		return {}
	var ordered_countries: Array[String] = country_database.list_countries_by_current_rank(gender)
	var divisions: Array = tournament.get("divisions", [])
	var assignments: Array = []
	var cursor := 0

	for division_variant in divisions:
		var division: Dictionary = division_variant
		var total_teams := int(division.get("total_teams", 0))
		if total_teams <= 0:
			continue
		var slice_end: int = min(cursor + total_teams, ordered_countries.size())
		var seeded_slice: Array[String] = ordered_countries.slice(cursor, slice_end)
		cursor = slice_end
		var groups := _seed_groups_for_division(seeded_slice, int(division.get("group_count", 1)))
		var division_seed := 0
		for group_name in groups.keys():
			var group_teams: Array = groups[group_name]
			for nation_variant in group_teams:
				var nation := String(nation_variant)
				division_seed += 1
				var assignment := {
					"tournament_id": tournament_id,
					"tournament_name": String(tournament.get("name", "")),
					"division_id": String(division.get("division_id", "")),
					"division_name": String(division.get("name", "")),
					"group": String(group_name),
					"overall_seed": country_database.get_current_rank(nation, gender),
					"division_seed": division_seed,
					"gender": gender
				}
				country_database.set_tournament_assignment(nation, tournament_id, assignment)
				assignments.append(assignment)

	return {
		"tournament_id": tournament_id,
		"assignment_count": assignments.size(),
		"divisions_seeded": divisions.size(),
		"assignments": assignments
	}

func seed_olympic_qualification(country_database, tournament_id: String, gender: String = "men", host_country: String = "") -> Dictionary:
	var tournament := _tournament_database.get_tournament(tournament_id)
	if tournament.is_empty():
		return {}
	var ordered_countries: Array[String] = country_database.list_countries_by_current_rank(gender)
	var direct_slots := int(tournament.get("direct_rank_qualifier_count", 0))
	var host_auto := bool(tournament.get("host_auto_qualifies", false))
	var stages: Array = tournament.get("stages", [])
	if stages.size() < 2:
		return {}
	var final_stage: Dictionary = stages[0]
	var qualifier_stage: Dictionary = stages[1]
	var direct_qualifiers: Array[String] = []

	if host_auto and host_country != "" and ordered_countries.has(host_country):
		direct_qualifiers.append(host_country)
		ordered_countries.erase(host_country)
	for nation_variant in ordered_countries.slice(0, direct_slots):
		direct_qualifiers.append(String(nation_variant))

	var assignment_count := 0
	for i in range(direct_qualifiers.size()):
		var nation := direct_qualifiers[i]
		country_database.set_tournament_assignment(nation, tournament_id, {
			"tournament_id": tournament_id,
			"tournament_name": String(tournament.get("name", "")),
			"stage_id": String(final_stage.get("stage_id", "olympic_final")),
			"stage_name": String(final_stage.get("name", "Olympic Tournament")),
			"group": "",
			"overall_seed": country_database.get_current_rank(nation, gender),
			"stage_seed": i + 1,
			"qualified_directly": true,
			"gender": gender
		})
		assignment_count += 1

	var qualifier_pool: Array[String] = []
	for nation_variant in ordered_countries:
		var nation := String(nation_variant)
		if direct_qualifiers.has(nation):
			continue
		qualifier_pool.append(nation)
		if qualifier_pool.size() >= int(qualifier_stage.get("total_teams", 0)):
			break
	var qualifier_groups := _seed_groups_for_division(qualifier_pool, int(qualifier_stage.get("group_count", 1)))
	for group_name in qualifier_groups.keys():
		var group_teams: Array = qualifier_groups[group_name]
		for i in range(group_teams.size()):
			var nation := String(group_teams[i])
			country_database.set_tournament_assignment(nation, tournament_id, {
				"tournament_id": tournament_id,
				"tournament_name": String(tournament.get("name", "")),
				"stage_id": String(qualifier_stage.get("stage_id", "")),
				"stage_name": String(qualifier_stage.get("name", "")),
				"group": String(group_name),
				"overall_seed": country_database.get_current_rank(nation, gender),
				"stage_seed": i + 1,
				"qualified_directly": false,
				"gender": gender
			})
			assignment_count += 1

	return {
		"tournament_id": tournament_id,
		"assignment_count": assignment_count,
		"direct_qualifier_count": direct_qualifiers.size(),
		"qualifier_group_count": qualifier_groups.size()
	}

func _seed_groups_for_division(countries: Array, group_count: int) -> Dictionary:
	var groups := {}
	var count: int = max(group_count, 1)
	for i in range(count):
		groups[_group_label(i)] = []
	if count == 1:
		groups["A"] = countries.duplicate(true)
		return groups

	var direction := 1
	var group_index := 0
	for nation_variant in countries:
		var nation := String(nation_variant)
		var label := _group_label(group_index)
		groups[label].append(nation)
		group_index += direction
		if group_index >= count:
			group_index = count - 1
			direction = -1
		elif group_index < 0:
			group_index = 0
			direction = 1
	return groups

func _group_label(index: int) -> String:
	return char(65 + index)
