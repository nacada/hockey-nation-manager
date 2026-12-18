extends SceneTree

const TestGameSimulatorScript = preload("res://scripts/sim/test_game_simulator.gd")
const PlayerGeneratorScript = preload("res://scripts/sim/player_generator.gd")
const BadgeLibraryScript = preload("res://scripts/sim/badge_library.gd")

const SKATER_POSITIONS := ["LD", "RD", "LW", "C", "RW"]
const BADGE_LEVELS := [1, 2, 3, 4, 5]
const APPLY_MODES := ["single_player", "full_team"]
const MATCH_COUNT := 100
const EVENT_COUNT := 180
const BASE_QUALITY := 50
const BADGE_ID := "burner"

const HOME_SEED := 5000
const AWAY_SEED := 7000
const SIMULATOR_SEED := 9000

func _init() -> void:
	var export_started_at: int = Time.get_unix_time_from_system()
	var active_match_count: int = _active_match_count()
	var active_base_quality: int = _active_base_quality()
	var active_badge_levels: Array = _active_badge_levels()
	var active_positions: Array = _active_positions()
	var active_apply_modes: Array = _active_apply_modes()
	var active_badge_ids: Array = _active_badge_ids()

	var baseline_report: Dictionary = _run_series_variant(active_base_quality, "", "", "", 0, active_match_count)
	var scenarios: Array = []
	var scenario_id := 0

	for badge_id_variant in active_badge_ids:
		var badge_id: String = String(badge_id_variant)
		for apply_mode_variant in active_apply_modes:
			var apply_mode: String = String(apply_mode_variant)
			var mode_positions: Array = ["ALL_SKATERS"] if apply_mode == "full_team" else active_positions
			for position_variant in mode_positions:
				var target_position: String = String(position_variant)
				for badge_level_variant in active_badge_levels:
					var badge_level: int = int(badge_level_variant)
					scenario_id += 1
					var variant_report := _run_series_variant(active_base_quality, apply_mode, target_position, badge_id, badge_level, active_match_count)
					scenarios.append(_build_scenario_row(
						scenario_id,
						active_base_quality,
						badge_id,
						apply_mode,
						target_position,
						badge_level,
						baseline_report,
						variant_report,
						active_match_count
					))
				print("Progress %d scenarios..." % scenario_id)

	var payload := {
		"metadata": {
			"generated_at_unix": Time.get_unix_time_from_system(),
			"match_count": active_match_count,
			"event_count": EVENT_COUNT,
			"scenario_count": scenario_id,
			"base_quality": active_base_quality,
			"badge_id": active_badge_ids[0] if active_badge_ids.size() == 1 else "all",
			"badge_ids": active_badge_ids,
			"badge_levels": active_badge_levels,
			"positions": active_positions,
			"apply_modes": active_apply_modes,
			"elapsed_seconds": Time.get_unix_time_from_system() - export_started_at
		},
		"baseline": _build_report_metrics(baseline_report, active_match_count),
		"scenarios": scenarios
	}
	var output_path: String = _write_payload(payload)
	print("OUTPUT_PATH=%s" % output_path)
	quit()

func _run_series_variant(base_quality: int, apply_mode: String, target_position: String, badge_id: String, badge_level: int, match_count: int) -> Dictionary:
	var home_team := _build_clean_team("Canada", base_quality, HOME_SEED)
	var away_team := _build_clean_team("United States", base_quality, AWAY_SEED)
	if badge_level > 0:
		_apply_badge_variant(home_team, apply_mode, target_position, badge_id, badge_level)
	var simulator = TestGameSimulatorScript.new(SIMULATOR_SEED)
	var report: Dictionary = {
		"home_total_goals": 0,
		"away_total_goals": 0,
		"home_goal_origins": {},
		"away_goal_origins": {}
	}
	for _match_index in range(match_count):
		var state := simulator.create_game_state_for_teams(home_team, away_team, "Badge Home", "Badge Away")
		for _event_index in range(EVENT_COUNT):
			simulator.advance_game_state(state)
		report["home_total_goals"] = int(report["home_total_goals"]) + int(state["score"]["home"])
		report["away_total_goals"] = int(report["away_total_goals"]) + int(state["score"]["away"])
		_merge_goal_origin_counts_by_side(report["home_goal_origins"], report["away_goal_origins"], state.get("goal_events", []))
	return report

func _build_clean_team(nation: String, quality: int, seed_value: int) -> Array:
	var generator = PlayerGeneratorScript.new(seed_value)
	var team: Array = []
	var empty_traits: Array[Dictionary] = []
	for position in ["LD", "RD", "LW", "C", "RW", "G"]:
		var player = generator.generate_player_for_position_quality(nation, position, 22, quality)
		player.badge_levels = {}
		player.badge_slot_types = {}
		player.refresh_visible_traits(empty_traits)
		player.recalculate_current_ability()
		team.append(player)
	return team

func _apply_badge_variant(team: Array, apply_mode: String, target_position: String, badge_id: String, badge_level: int) -> void:
	if apply_mode == "full_team":
		for player in team:
			if player.position != "G":
				_apply_single_badge(player, badge_id, badge_level)
		return
	for player in team:
		if player.position == target_position:
			_apply_single_badge(player, badge_id, badge_level)
			return

func _apply_single_badge(player, badge_id: String, badge_level: int) -> void:
	if player == null:
		return
	var library = BadgeLibraryScript.new()
	var slot_type := "skill"
	for definition in library.get_definitions_for_player(player):
		if String(definition["id"]) == badge_id:
			slot_type = String(definition.get("slot_type", "skill"))
			break
	player.badge_levels = {badge_id: badge_level}
	player.badge_slot_types = {badge_id: slot_type}
	player.refresh_visible_traits(library.build_visible_badges(player))
	player.recalculate_current_ability()

func _build_report_metrics(report: Dictionary, match_count: int) -> Dictionary:
	var home_total_goals: int = int(report["home_total_goals"])
	var away_total_goals: int = int(report["away_total_goals"])
	var goal_diff: int = home_total_goals - away_total_goals
	return {
		"home_goals_per_game": float(home_total_goals) / float(match_count),
		"away_goals_per_game": float(away_total_goals) / float(match_count),
		"goal_diff_per_game": float(goal_diff) / float(match_count),
		"home_goal_origins": report.get("home_goal_origins", {}).duplicate(true),
		"away_goal_origins": report.get("away_goal_origins", {}).duplicate(true)
	}

func _build_scenario_row(scenario_id: int, base_quality: int, badge_id: String, apply_mode: String, target_position: String, badge_level: int, baseline_report: Dictionary, variant_report: Dictionary, match_count: int) -> Dictionary:
	var baseline_home_gf: int = int(baseline_report["home_total_goals"])
	var baseline_away_gf: int = int(baseline_report["away_total_goals"])
	var variant_home_gf: int = int(variant_report["home_total_goals"])
	var variant_away_gf: int = int(variant_report["away_total_goals"])
	var baseline_gd: int = baseline_home_gf - baseline_away_gf
	var variant_gd: int = variant_home_gf - variant_away_gf
	return {
		"scenario_id": scenario_id,
		"base_quality": base_quality,
		"badge_id": badge_id,
		"apply_mode": apply_mode,
		"target_position": target_position,
		"badge_level": badge_level,
		"games": match_count,
		"baseline_home_goals_per_game": float(baseline_home_gf) / float(match_count),
		"baseline_away_goals_per_game": float(baseline_away_gf) / float(match_count),
		"baseline_goal_diff_per_game": float(baseline_gd) / float(match_count),
		"variant_home_goals_per_game": float(variant_home_gf) / float(match_count),
		"variant_away_goals_per_game": float(variant_away_gf) / float(match_count),
		"variant_goal_diff_per_game": float(variant_gd) / float(match_count),
		"delta_home_goals_per_game": float(variant_home_gf - baseline_home_gf) / float(match_count),
		"delta_away_goals_per_game": float(variant_away_gf - baseline_away_gf) / float(match_count),
		"delta_goal_diff_per_game": float(variant_gd - baseline_gd) / float(match_count),
		"variant_home_goal_origins": variant_report.get("home_goal_origins", {}).duplicate(true),
		"variant_away_goal_origins": variant_report.get("away_goal_origins", {}).duplicate(true)
	}

func _merge_goal_origin_counts_by_side(home_counts: Dictionary, away_counts: Dictionary, goal_events: Array) -> void:
	for event_variant in goal_events:
		var event: Dictionary = event_variant
		var side: String = String(event.get("team", "home"))
		var origin: String = String(event.get("origin", "unknown"))
		if side == "home":
			home_counts[origin] = int(home_counts.get(origin, 0)) + 1
		else:
			away_counts[origin] = int(away_counts.get(origin, 0)) + 1

func _active_match_count() -> int:
	return int(OS.get_environment("BALANCE_MATCH_COUNT")) if OS.get_environment("BALANCE_MATCH_COUNT") != "" else MATCH_COUNT

func _active_base_quality() -> int:
	return int(OS.get_environment("BADGE_TEST_QUALITY")) if OS.get_environment("BADGE_TEST_QUALITY") != "" else BASE_QUALITY

func _active_badge_levels() -> Array:
	var limit_text := OS.get_environment("BADGE_LEVEL_LIMIT")
	if limit_text == "":
		return BADGE_LEVELS.duplicate(true)
	var limit := clampi(int(limit_text), 1, BADGE_LEVELS.size())
	return BADGE_LEVELS.slice(0, limit)

func _active_positions() -> Array:
	var limit_text := OS.get_environment("BALANCE_POSITION_LIMIT")
	if limit_text == "":
		return SKATER_POSITIONS.duplicate(true)
	var limit := clampi(int(limit_text), 1, SKATER_POSITIONS.size())
	return SKATER_POSITIONS.slice(0, limit)

func _active_apply_modes() -> Array:
	var mode_value := OS.get_environment("BADGE_APPLY_MODE")
	if mode_value == "":
		return APPLY_MODES.duplicate(true)
	return [mode_value]

func _active_badge_id() -> String:
	var badge_id := OS.get_environment("BADGE_TEST_ID")
	return BADGE_ID if badge_id == "" else badge_id

func _active_badge_ids() -> Array:
	var badge_id := _active_badge_id()
	if badge_id != "all":
		return [badge_id]
	var ids: Array = []
	for definition in BadgeLibraryScript.SKATER_BADGES:
		ids.append(String(definition["id"]))
	return ids

func _write_payload(payload: Dictionary) -> String:
	var directory_path := "user://debug_reports"
	var absolute_directory: String = ProjectSettings.globalize_path(directory_path)
	if DirAccess.make_dir_recursive_absolute(absolute_directory) != OK and not DirAccess.dir_exists_absolute(absolute_directory):
		return ""
	var stamp: Dictionary = Time.get_datetime_dict_from_system()
	var file_path := "%s/sim_badge_focus_%s_%04d%02d%02d_%02d%02d%02d.json" % [
		directory_path,
		String(payload["metadata"]["badge_id"]),
		int(stamp["year"]),
		int(stamp["month"]),
		int(stamp["day"]),
		int(stamp["hour"]),
		int(stamp["minute"]),
		int(stamp["second"])
	]
	var file = FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(JSON.stringify(payload))
	file.close()
	return ProjectSettings.globalize_path(file_path)
