class_name WorldRosterSeeder
extends RefCounted

const LeagueDatabaseScript = preload("res://scripts/world/league_database.gd")

const POSITION_ORDER := ["G", "LD", "RD", "C", "LW", "RW"]
const DEFAULT_POSITION_TEMPLATE := {
	"G": 3,
	"LD": 4,
	"RD": 4,
	"C": 4,
	"LW": 4,
	"RW": 4
}
const HIGH_RANK_LEAGUE_MAX_RANK := 10
const ELITE_LEAGUE_MAX_RANK := 3
## Nobody below this ability gets a league spot at the start (a team runs short instead).
const SEED_MIN_ABILITY := 46.0

var _league_database := LeagueDatabaseScript.new()

func seed_players_to_leagues(player_pool: Array) -> Dictionary:
	_clear_assignments(player_pool)
	var available_players: Array = player_pool.duplicate(false)
	var leagues := _league_database.list_leagues()
	var league_reports: Array = []

	for league in leagues:
		var report := _seed_single_league(available_players, league)
		league_reports.append(report)

	var assigned_players := 0
	for player in player_pool:
		if String(player.current_league_id) != "":
			assigned_players += 1

	return {
		"league_reports": league_reports,
		"national_representation": _build_national_representation_report(player_pool),
		"assigned_player_count": assigned_players,
		"unassigned_player_count": max(player_pool.size() - assigned_players, 0)
	}

func _seed_single_league(available_players: Array, league: Dictionary) -> Dictionary:
	var team_count := int(league.get("team_count", 0))
	var roster_size := int(league.get("roster_size", 23))
	var capacity := team_count * roster_size
	var domestic_share := float(league.get("domestic_player_share_min", 0.0))
	var domestic_target := int(ceil(float(capacity) * domestic_share))
	var domestic_assigned := 0
	var assigned_players: Array = []
	var team_slots := _build_team_slots(team_count)
	var domestic_nations: Array = league.get("countries", [])

	for position in POSITION_ORDER:
		var domestic_position_target: int = min(_position_capacity(team_slots, position), domestic_target - domestic_assigned)
		if domestic_position_target > 0:
			var domestic_candidates := _collect_candidates(available_players, position, league, true)
			domestic_candidates.sort_custom(func(a, b): return float(a.current_ability) > float(b.current_ability))
			for player in domestic_candidates.slice(0, min(domestic_position_target, domestic_candidates.size())):
				if _assign_player_to_open_slot(player, team_slots, league):
					assigned_players.append(player)
					available_players.erase(player)
					domestic_assigned += 1

	for position in POSITION_ORDER:
		var remaining_for_position: int = _position_capacity(team_slots, position)
		if remaining_for_position <= 0:
			continue
		var best_candidates := _collect_candidates(available_players, position, league, false)
		best_candidates.sort_custom(func(a, b): return _league_candidate_score(a, league, domestic_nations) > _league_candidate_score(b, league, domestic_nations))
		for player in best_candidates.slice(0, min(remaining_for_position, best_candidates.size())):
			if _assign_player_to_open_slot(player, team_slots, league):
				assigned_players.append(player)
				available_players.erase(player)

	return {
		"league_id": String(league.get("league_id", "")),
		"league_name": String(league.get("name", "")),
		"assigned_count": assigned_players.size(),
		"capacity": capacity,
		"domestic_target": domestic_target,
		"domestic_assigned": _count_domestic(assigned_players, domestic_nations)
	}

func _build_team_slots(team_count: int) -> Array:
	var teams: Array = []
	for team_index in range(team_count):
		teams.append({
			"team_name": "Team %02d" % (team_index + 1),
			"slots": DEFAULT_POSITION_TEMPLATE.duplicate(true)
		})
	return teams

func _assign_player_to_open_slot(player, team_slots: Array, league: Dictionary) -> bool:
	var best_team = null
	var best_remaining := -1
	for team in team_slots:
		var team_slots_map: Dictionary = team["slots"]
		var remaining := int(team_slots_map.get(player.position, 0))
		if remaining > best_remaining:
			best_remaining = remaining
			best_team = team
	if best_team == null or best_remaining <= 0:
		return false
	var best_team_slots: Dictionary = best_team["slots"]
	best_team_slots[player.position] = int(best_team_slots[player.position]) - 1
	player.current_league_id = String(league.get("league_id", ""))
	player.current_league_name = String(league.get("name", ""))
	player.current_team_name = String(best_team["team_name"])
	return true

func _collect_candidates(available_players: Array, position: String, league: Dictionary, domestic_only: bool) -> Array:
	var countries: Array = league.get("countries", [])
	var candidates: Array = []
	for player in available_players:
		if player.position != position:
			continue
		if float(player.current_ability) < SEED_MIN_ABILITY:
			continue
		if bool(league.get("under_20_only", false)) and int(player.age) >= 20:
			continue
		if domestic_only and not countries.has(player.nation):
			continue
		candidates.append(player)
	return candidates

func _position_capacity(team_slots: Array, position: String) -> int:
	var total := 0
	for team in team_slots:
		var slots: Dictionary = team["slots"]
		total += int(slots.get(position, 0))
	return total

func _league_candidate_score(player, league: Dictionary, domestic_nations: Array) -> float:
	var score := float(player.current_ability)
	if domestic_nations.has(player.nation):
		score += 2.5
	if bool(league.get("under_20_only", false)):
		score += maxf(0.0, 20.0 - float(player.age)) * 0.05
	return score

func _count_domestic(players: Array, domestic_nations: Array) -> int:
	var count := 0
	for player in players:
		if domestic_nations.has(player.nation):
			count += 1
	return count

func _clear_assignments(player_pool: Array) -> void:
	for player in player_pool:
		player.current_league_id = ""
		player.current_league_name = ""
		player.current_team_name = ""

func _build_national_representation_report(player_pool: Array) -> Dictionary:
	var summary_by_nation: Dictionary = {}
	for player in player_pool:
		var nation := String(player.nation)
		if nation == "":
			continue
		if not summary_by_nation.has(nation):
			summary_by_nation[nation] = {
				"total_league_players": 0,
				"high_ranking_league_players": 0,
				"elite_league_players": 0,
				"high_league_points": 0.0,
				"league_breakdown": {}
			}
		var summary: Dictionary = summary_by_nation[nation]
		if String(player.current_league_id) == "":
			summary_by_nation[nation] = summary
			continue
		var league: Dictionary = _league_database.get_league(String(player.current_league_id))
		if league.is_empty():
			summary_by_nation[nation] = summary
			continue
		var seeding_rank := int(league.get("seeding_rank", 999))
		var league_id := String(league.get("league_id", ""))
		var league_breakdown: Dictionary = summary.get("league_breakdown", {}).duplicate(true)
		league_breakdown[league_id] = int(league_breakdown.get(league_id, 0)) + 1
		summary["league_breakdown"] = league_breakdown
		summary["total_league_players"] = int(summary.get("total_league_players", 0)) + 1
		if seeding_rank <= HIGH_RANK_LEAGUE_MAX_RANK:
			summary["high_ranking_league_players"] = int(summary.get("high_ranking_league_players", 0)) + 1
			summary["high_league_points"] = float(summary.get("high_league_points", 0.0)) + _league_presence_points(seeding_rank)
		if seeding_rank <= ELITE_LEAGUE_MAX_RANK:
			summary["elite_league_players"] = int(summary.get("elite_league_players", 0)) + 1
		summary_by_nation[nation] = summary
	return summary_by_nation

func _league_presence_points(seeding_rank: int) -> float:
	if seeding_rank <= 1:
		return 2.0
	if seeding_rank <= 3:
		return 1.35
	if seeding_rank <= 5:
		return 0.95
	if seeding_rank <= 10:
		return 0.55
	return 0.0
