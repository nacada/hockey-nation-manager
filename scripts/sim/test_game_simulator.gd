class_name TestGameSimulator
extends RefCounted

const PlayerGeneratorScript = preload("res://scripts/sim/player_generator.gd")
const MatchRulesV2Script = preload("res://scripts/sim/match_rules_v2.gd")
const BadgeLibraryScript = preload("res://scripts/sim/badge_library.gd")

const GRID_LOCATIONS := ["state_overview"]
const HIGHLIGHTED_PLAYER_SELECTION_BONUS := 0.65
const HIGHLIGHTED_PLAYER_OUTCOME_BONUS := 1.5

## ---- Stats in the sim ---------------------------------------------------
## Badges are specialist tricks; core stats are the foundation. Both count.
## Head-to-head rolls add (stat blend - STAT_BASELINE) * weight, so a 40-point
## stat gap is worth roughly one strong badge.
const STAT_BASELINE := 55.0
## Shot vs goalie: goal if (shot roll - goalie roll) >= goal threshold, rebound if >= rebound threshold.
## Tuned from 50-game tests: even teams should score on about 8-9% of shots.
const SHOT_GOAL_THRESHOLD := {"shot": 9.6, "high_danger_shot": 5.25}
const SHOT_REBOUND_THRESHOLD := {"shot": 3.75, "high_danger_shot": -0.75}
## Badge and stat bonuses on shots and saves are scaled down by this, so a much
## better team scores more often without every shot becoming a goal.
const SHOT_CONTEST_COMPRESSION := 0.5
## Each extra skater (power play) adds this to the shooter's roll...
const MANPOWER_SHOT_BONUS := 3.0
## ...and tilts every situation's odds by this much toward the bigger side.
const MANPOWER_EDGE := 0.20
const FACEOFF_STATS := {"hand_eye": 0.45, "strength": 0.30, "awareness": 0.25}
const LOOSE_PUCK_STATS := {"speed": 0.40, "compete": 0.35, "strength": 0.25}
const SHOT_STATS := {"hand_eye": 0.70, "creativity": 0.15, "compete": 0.15}
const HIGH_DANGER_SHOT_STATS := {"hand_eye": 0.50, "creativity": 0.30, "strength": 0.20}
const GOALIE_STATS := {"hand_eye": 0.45, "awareness": 0.35, "speed": 0.20}
const SHOT_SUPPORT_STATS := {"awareness": 0.5, "compete": 0.5}
const FACEOFF_STAT_WEIGHT := 0.20
const LOOSE_PUCK_STAT_WEIGHT := 0.18
const SHOT_STAT_WEIGHT := 0.15
const GOALIE_STAT_WEIGHT := 0.15
const SHOT_SUPPORT_STAT_WEIGHT := 0.03

## Situation matchups: attackers' stat blend vs defenders'. The better side
## tilts that situation's outcome odds by up to STAT_EDGE_STRENGTH (35%).
const STAT_EDGE_STRENGTH := 0.25
const STAT_EDGE_SCALE := 50.0
const STAT_MATCHUPS := {
	"breakout": {"attack": {"creativity": 0.4, "awareness": 0.4, "speed": 0.2},
		"defend": {"speed": 0.5, "compete": 0.5},
		"good": ["rush", "cycle"], "bad": ["turnover", "loose_puck"]},
	"rush": {"attack": {"speed": 0.5, "hand_eye": 0.25, "creativity": 0.25},
		"defend": {"speed": 0.4, "awareness": 0.6},
		"good": ["shot", "high_danger_shot", "chance"], "bad": ["turnover", "loose_puck"]},
	"cycle": {"attack": {"strength": 0.4, "compete": 0.3, "creativity": 0.3},
		"defend": {"strength": 0.4, "awareness": 0.4, "compete": 0.2},
		"good": ["shot", "chance"], "bad": ["turnover", "breakout", "loose_puck"]},
	"chance": {"attack": {"creativity": 0.4, "hand_eye": 0.4, "awareness": 0.2},
		"defend": {"awareness": 0.6, "compete": 0.4},
		"good": ["high_danger_shot", "shot"], "bad": ["breakout"]}
}
const STATE_DEFAULT_ZONES := {
	"faceoff": "neutral",
	"loose_puck": "neutral",
	"breakout": "neutral",
	"turnover": "neutral",
	"rush": "attacking_high",
	"cycle": "attacking_high",
	"chance": "attacking_slot",
	"shot": "attacking_slot",
	"high_danger_shot": "attacking_slot"
}
const STATE_PUCK_LOCATION_HINTS := {
	"faceoff": "neutral_middle",
	"loose_puck": "neutral_middle",
	"breakout": "neutral_middle",
	"turnover": "neutral_middle",
	"rush": "attacking_high_middle",
	"cycle": "attacking_high_middle",
	"chance": "attacking_mid_slot",
	"shot": "attacking_mid_slot",
	"high_danger_shot": "top_crease"
}

var _generator := PlayerGeneratorScript.new()
var _match_rules := MatchRulesV2Script.new()
var _badge_library := BadgeLibraryScript.new()
var _rng := RandomNumberGenerator.new()

func _init(seed_value: int = 0) -> void:
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value
		_generator = PlayerGeneratorScript.new(seed_value + 11)

func run_test_game(home_nation: String = "Canada", away_nation: String = "United States", event_count: int = 18) -> Dictionary:
	var state := create_game_state(home_nation, away_nation)
	for _i in range(event_count):
		advance_game_state(state)
	return state

func create_game_state(home_nation: String = "Canada", away_nation: String = "United States") -> Dictionary:
	return create_game_state_for_teams(_generate_test_lineup(home_nation), _generate_test_lineup(away_nation), home_nation, away_nation)

func create_game_state_for_teams(home_team: Array, away_team: Array, home_label: String = "Home", away_label: String = "Away") -> Dictionary:
	return {
		"home_nation": home_label,
		"away_nation": away_label,
		"home_team": home_team,
		"away_team": away_team,
		"score": {"home": 0, "away": 0},
		"log": [],
		"player_stats": {
			"home": _build_team_player_stats(home_team),
			"away": _build_team_player_stats(away_team)
		},
		"goal_origin_counts": {},
		"goal_events": [],
		"possession_side": "none",
		"current_state": "faceoff",
		"state_context": {"zone": "neutral", "source": "opening_faceoff", "reference_side": "home", "highlighted_player_id": -1},
		"highlighted_player_id": -1,
		"event_number": 0,
		"pending_event": {}
	}

func run_quality_debug_series(home_quality: Dictionary, away_quality: Dictionary, match_count: int, event_count: int = 180) -> Dictionary:
	var home_team := _generate_quality_lineup("Canada", home_quality)
	var away_team := _generate_quality_lineup("United States", away_quality)
	var report := {
		"match_count": match_count,
		"event_count": event_count,
		"home_team": home_team,
		"away_team": away_team,
		"home_total_goals": 0,
		"away_total_goals": 0,
		"goal_origin_counts": {},
		"home_player_totals": _build_team_player_stats(home_team),
		"away_player_totals": _build_team_player_stats(away_team),
		"matches": []
	}
	for _i in range(match_count):
		var state := create_game_state_for_teams(home_team, away_team, "Debug Home", "Debug Away")
		for _j in range(event_count):
			advance_game_state(state)
		report["home_total_goals"] = int(report["home_total_goals"]) + int(state["score"]["home"])
		report["away_total_goals"] = int(report["away_total_goals"]) + int(state["score"]["away"])
		_merge_player_stats(report["home_player_totals"], state["player_stats"]["home"])
		_merge_player_stats(report["away_player_totals"], state["player_stats"]["away"])
		_merge_goal_origin_counts(report["goal_origin_counts"], state["goal_origin_counts"])
		report["matches"].append({
			"index": _i + 1,
			"home_score": int(state["score"]["home"]),
			"away_score": int(state["score"]["away"]),
			"log": state["log"].duplicate(true),
			"goal_events": state["goal_events"].duplicate(true),
			"goal_origin_counts": state["goal_origin_counts"].duplicate(true)
		})
	report["goal_differential"] = int(report["home_total_goals"]) - int(report["away_total_goals"])
	return report

func ensure_pending_event(state: Dictionary) -> Dictionary:
	if not state["pending_event"].is_empty():
		return state["pending_event"]

	var current_state: String = String(state.get("current_state", "faceoff"))
	match current_state:
		"faceoff":
			return _build_faceoff_pending_event(state)
		"loose_puck":
			return _build_loose_puck_pending_event(state)
		"rush":
			return _build_rush_pending_event(state)
		_:
			return _build_possession_pending_event(state)

func advance_game_state(state: Dictionary) -> Dictionary:
	var pending: Dictionary = ensure_pending_event(state)
	match String(pending.get("event_type", "")):
		"faceoff":
			return _advance_faceoff_event(state, pending)
		"loose_puck":
			return _advance_loose_puck_event(state, pending)
		"rush":
			return _advance_rush_event(state, pending)
	return _advance_state_event(state, pending)

func build_grid_snapshot(state: Dictionary) -> Array[Dictionary]:
	var pending: Dictionary = ensure_pending_event(state)
	var context: Dictionary = pending.get("context", {})
	var home_players: Array[String] = []
	var away_players: Array[String] = []

	for player in _team_skaters(state, "home"):
		home_players.append("%s (%s)" % [player.get_full_name(), player.position])
	for player in _team_skaters(state, "away"):
		away_players.append("%s (%s)" % [player.get_full_name(), player.position])

	return [{
		"location": "state_overview",
		"defense_location": "%s | %s" % [String(state.get("current_state", "faceoff")), String(context.get("zone", "neutral"))],
		"home_players": home_players,
		"away_players": away_players,
		"has_puck": true,
		"active": true,
		"team_with_puck": String(pending.get("team_with_puck", "none")),
		"analysis": pending.get("analysis", {})
	}]

func _build_faceoff_pending_event(state: Dictionary) -> Dictionary:
	var away_center = _faceoff_taker(state["away_team"])
	var home_center = _faceoff_taker(state["home_team"])
	var zone := _state_zone(state)
	var context := {
		"event_type": "faceoff",
		"state_id": "faceoff",
		"zone": zone,
		"pressure": "heavy",
		"carrier_location": _faceoff_zone_label(zone),
		"defender_location": _faceoff_zone_label(zone),
		"reference_side": String(state.get("state_context", {}).get("reference_side", "home"))
	}
	state["pending_event"] = {
		"event_type": "faceoff",
		"team_with_puck": "none",
		"defending_team": "none",
		"carrier": away_center,
		"defender": home_center,
		"context": context,
		"analysis": _build_faceoff_analysis(away_center, home_center)
	}
	return state["pending_event"]

func _build_loose_puck_pending_event(state: Dictionary) -> Dictionary:
	var reference_side: String = String(state.get("state_context", {}).get("reference_side", "home"))
	var home_racer = _pick_loose_puck_racer(state, "home")
	var away_racer = _pick_loose_puck_racer(state, "away")
	var context := {
		"event_type": "loose_puck",
		"state_id": "loose_puck",
		"zone": _state_zone(state),
		"pressure": "heavy",
		"carrier_location": "loose puck battle",
		"defender_location": "loose puck battle",
		"reference_side": reference_side
	}
	state["pending_event"] = {
		"event_type": "loose_puck",
		"team_with_puck": "loose",
		"defending_team": "loose",
		"carrier": away_racer,
		"defender": home_racer,
		"context": context,
		"analysis": _build_loose_puck_analysis(away_racer, home_racer)
	}
	return state["pending_event"]

func _build_rush_pending_event(state: Dictionary) -> Dictionary:
	var team_with_puck: String = String(state["possession_side"])
	var carrier = _highlighted_player_or_default(state, team_with_puck, "rush")
	var rush_result := _resolve_rush_sequence(state, team_with_puck, carrier, _state_zone(state))
	var rush_class: String = String(rush_result.get("rush_class", "3-3"))
	var weights: Dictionary = _match_rules.get_rush_class_outcome_weights(rush_class)
	var rows: Array[Dictionary] = []
	var total := 0.0
	for key in weights.keys():
		total += float(weights[key])
	for key in weights.keys():
		rows.append({
			"label": String(key).capitalize(),
			"action_probability": snapped(float(weights[key]) / maxf(total, 0.001) * 100.0, 0.1),
			"success_probability": snapped(float(weights[key]) / maxf(total, 0.001) * 100.0, 0.1),
			"action_weight": snapped(float(weights[key]), 0.01),
			"offense_score": 0.0,
			"defense_score": 0.0,
			"weight_formula": "rush class outcome weights",
			"offense_formula": "rush class selected from on-ice badge pressure",
			"defense_formula": "defensive badges reduce clean rush outcomes"
		})
	state["pending_event"] = {
		"event_type": "rush",
		"team_with_puck": team_with_puck,
		"defending_team": _other_side(team_with_puck),
		"carrier": carrier,
		"defender": _pick_primary_defender(state, _other_side(team_with_puck), "rush"),
		"context": {
			"event_type": "rush",
			"state_id": "rush",
			"zone": "attacking_high",
			"pressure": "medium",
			"carrier_location": "transition lane",
			"defender_location": "backpressure lane",
			"rush_class": rush_class
		},
		"analysis": {
			"carrier": carrier.get_full_name(),
			"defender": "Rush State",
			"rows": rows
		},
		"rush_result": rush_result
	}
	return state["pending_event"]

func _build_possession_pending_event(state: Dictionary) -> Dictionary:
	var current_state: String = String(state.get("current_state", "cycle"))
	var team_with_puck: String = String(state["possession_side"])
	var defending_team: String = _other_side(team_with_puck)
	var carrier = _highlighted_player_or_default(state, team_with_puck, current_state)
	var defender = _pick_primary_defender(state, defending_team, current_state)
	var context: Dictionary = _build_state_context(current_state, state.get("state_context", {}), carrier, defender)
	state["pending_event"] = {
		"event_type": current_state,
		"team_with_puck": team_with_puck,
		"defending_team": defending_team,
		"carrier": carrier,
		"defender": defender,
		"context": context,
		"analysis": _build_state_analysis(state, current_state, team_with_puck, carrier)
	}
	return state["pending_event"]

func _build_state_analysis(state: Dictionary, state_id: String, possession_side: String, featured_player) -> Dictionary:
	var rows: Array[Dictionary] = []
	var weights := _state_outcome_weights_for_analysis(state, state_id, possession_side, featured_player)
	var total := 0.0
	for key in weights.keys():
		total += float(weights[key])
	for key in weights.keys():
		rows.append({
			"label": String(key).capitalize(),
			"action_probability": snapped(float(weights[key]) / maxf(total, 0.001) * 100.0, 0.1),
			"success_probability": snapped(float(weights[key]) / maxf(total, 0.001) * 100.0, 0.1),
			"action_weight": snapped(float(weights[key]), 0.01),
			"offense_score": 0.0,
			"defense_score": 0.0,
			"weight_formula": "%s outcome weights" % state_id,
			"offense_formula": "state-driven outcome roll",
			"defense_formula": "badge and state pressure modify the table"
		})
	rows.sort_custom(func(a, b): return float(a["action_probability"]) > float(b["action_probability"]))
	return {
		"carrier": featured_player.get_full_name(),
		"defender": "State resolution",
		"rows": rows
	}

func _state_outcome_weights_for_analysis(state: Dictionary, state_id: String, possession_side: String, featured_player) -> Dictionary:
	match state_id:
		"breakout":
			var breakout_role := "defender_led" if featured_player != null and featured_player.get_position_group() == "defense" else "forward_led"
			var breakout_weights := _match_rules.get_breakout_outcome_weights(breakout_role).duplicate(true)
			_apply_breakout_outcome_badge_bias(state, possession_side, breakout_weights)
			return breakout_weights
		"turnover":
			var turnover_source_state := String(state.get("state_context", {}).get("turnover_source_state", "default"))
			var turnover_weights := _match_rules.get_turnover_outcome_weights(turnover_source_state).duplicate(true)
			_apply_turnover_outcome_badge_bias(state, possession_side, turnover_weights)
			return turnover_weights
		"cycle":
			var cycle_role := "defender_led" if featured_player != null and featured_player.get_position_group() == "defense" else "forward_led"
			var cycle_weights := _match_rules.get_cycle_outcome_weights(cycle_role).duplicate(true)
			_apply_cycle_outcome_badge_bias(state, possession_side, cycle_weights)
			return cycle_weights
		"chance":
			var chance_role := "defender_led" if featured_player != null and featured_player.get_position_group() == "defense" else "forward_led"
			var chance_weights := _match_rules.get_chance_outcome_weights(chance_role).duplicate(true)
			_apply_chance_outcome_badge_bias(state, possession_side, chance_weights)
			return chance_weights
		"shot", "high_danger_shot":
			var shot_weights := _match_rules.get_shot_outcome_weights(state_id).duplicate(true)
			_apply_shot_outcome_badge_bias(state, possession_side, shot_weights, state_id)
			return shot_weights
	return {"cycle": 1.0}

func _generate_test_lineup(nation: String) -> Array:
	var positions := ["LD", "RD", "LW", "C", "RW", "G"]
	var lineup: Array = []
	for position in positions:
		lineup.append(_generator.generate_player_for_position(nation, position, 22))
	return lineup

func _generate_quality_lineup(nation: String, quality_by_position: Dictionary) -> Array:
	var positions := ["LD", "RD", "LW", "C", "RW", "G"]
	var lineup: Array = []
	for position in positions:
		var quality := int(quality_by_position.get(position, 50))
		lineup.append(_generator.generate_player_for_position_quality(nation, position, 22, quality))
	return lineup

func _build_team_player_stats(team: Array) -> Dictionary:
	var stats := {}
	for player in team:
		stats[int(player.id)] = {
			"name": player.get_full_name(),
			"position": player.position,
			"quality": int(player.debug_quality),
			"goals": 0,
			"assists": 0
		}
	return stats

func _merge_player_stats(target: Dictionary, source: Dictionary) -> void:
	for player_id in source.keys():
		if not target.has(player_id):
			target[player_id] = source[player_id].duplicate(true)
			continue
		target[player_id]["goals"] = int(target[player_id].get("goals", 0)) + int(source[player_id].get("goals", 0))
		target[player_id]["assists"] = int(target[player_id].get("assists", 0)) + int(source[player_id].get("assists", 0))

func _merge_goal_origin_counts(target: Dictionary, source: Dictionary) -> void:
	for key in source.keys():
		target[String(key)] = int(target.get(String(key), 0)) + int(source[key])

## Centre takes the draw; with no centre on the ice (special teams, 3-on-3), a forward does.
func _faceoff_taker(team: Array):
	var center = _find_player_by_position(team, "C")
	if center != null:
		return center
	for position in ["LW", "RW", "LD", "RD"]:
		var player = _find_player_by_position(team, position)
		if player != null:
			return player
	return team[0] if not team.is_empty() else null

func _find_player_by_position(team: Array, position: String):
	for player in team:
		if player.position == position:
			return player
	return null

func _build_faceoff_analysis(away_center, home_center) -> Dictionary:
	var away_score := _faceoff_score(away_center)
	var home_score := _faceoff_score(home_center)
	var away_probability := _estimate_faceoff_probability(away_score, home_score)
	var home_probability := 1.0 - away_probability
	return {
		"carrier": "%s (Away C)" % away_center.get_full_name(),
		"defender": "%s (Home C)" % home_center.get_full_name(),
		"rows": [
			{
				"label": "Away Wins Draw",
				"action_probability": snapped(away_probability * 100.0, 0.1),
				"success_probability": snapped(away_probability * 100.0, 0.1),
				"action_weight": snapped(away_score, 0.1),
				"offense_score": snapped(away_score, 0.1),
				"defense_score": snapped(home_score, 0.1),
				"weight_formula": "faceoff weight = hand_eye*0.34 + awareness*0.26 + strength*0.20 + compete*0.20 + creativity*0.10",
				"offense_formula": "away center draw blend",
				"defense_formula": "home center draw blend"
			},
			{
				"label": "Home Wins Draw",
				"action_probability": snapped(home_probability * 100.0, 0.1),
				"success_probability": snapped(home_probability * 100.0, 0.1),
				"action_weight": snapped(home_score, 0.1),
				"offense_score": snapped(home_score, 0.1),
				"defense_score": snapped(away_score, 0.1),
				"weight_formula": "faceoff weight = hand_eye*0.34 + awareness*0.26 + strength*0.20 + compete*0.20 + creativity*0.10",
				"offense_formula": "home center draw blend",
				"defense_formula": "away center draw blend"
			}
		]
	}

func _faceoff_score(player) -> float:
	return 50.0 + _badge_library.get_faceoff_roll_bonus(player) + _stat_term(player, FACEOFF_STATS, FACEOFF_STAT_WEIGHT)

func _estimate_faceoff_probability(score_a: float, score_b: float) -> float:
	var swing := (score_a - score_b) / 8.0
	return clampf(1.0 / (1.0 + exp(-swing)), 0.10, 0.90)

func _advance_faceoff_event(state: Dictionary, pending: Dictionary) -> Dictionary:
	var away_center = pending["carrier"]
	var home_center = pending["defender"]
	var faceoff_zone: String = String(pending.get("context", {}).get("zone", _state_zone(state)))
	var reference_side: String = String(state.get("state_context", {}).get("reference_side", "home"))
	var faceoff_zone_key := _faceoff_transition_zone_key(faceoff_zone, reference_side)
	var away_roll := _faceoff_score(away_center) + _rng.randfn(0.0, 5.5)
	var home_roll := _faceoff_score(home_center) + _rng.randfn(0.0, 5.5)
	var winning_side := "away" if away_roll > home_roll else "home"
	var puckholder = away_center if winning_side == "away" else home_center
	var winner_context_key := _faceoff_winner_context_key(faceoff_zone_key, reference_side, winning_side)
	var transition := _match_rules.get_faceoff_transition(faceoff_zone_key, winner_context_key)
	var next_state := String(transition.get("next_state", "breakout"))
	var next_zone := String(transition.get("next_zone", "neutral"))
	var reason := String(transition.get("reason", "Faceoff win starts the next state"))
	state["possession_side"] = winning_side
	state["current_state"] = next_state
	state["highlighted_player_id"] = int(puckholder.id)
	state["state_context"] = {"zone": next_zone, "source": "faceoff_win", "reference_side": winning_side, "highlighted_player_id": state["highlighted_player_id"]}
	state["event_number"] = int(state["event_number"]) + 1
	state["pending_event"] = {}

	var outcome := {
		"carrier": away_center.get_full_name(),
		"zone": faceoff_zone,
		"pressure": "heavy",
		"action": "faceoff",
		"success": true,
		"offense_roll": snapped(away_roll, 0.1),
		"defense_roll": snapped(home_roll, 0.1),
		"result_text": "%s wins the draw. %s." % [away_center.get_full_name() if winning_side == "away" else home_center.get_full_name(), reason]
	}
	var scoring_result := {"goal": false, "shot_roll": 0.0, "goalie_roll": 0.0, "team_with_puck": winning_side}
	var possession_result := {
		"turnover": false,
		"loose_puck": false,
		"next_possession": winning_side,
		"next_state": next_state,
		"next_state_context": {"zone": next_zone, "source": "faceoff_win", "reference_side": winning_side},
		"reason": reason,
		"next_puckholder": puckholder
	}
	var log_line := _format_faceoff_log_line(int(state["event_number"]), away_center, home_center, away_roll, home_roll, winning_side, state["score"], faceoff_zone, next_state)
	state["log"].append(log_line)
	return {
		"log_line": log_line,
		"outcome": outcome,
		"scoring_result": scoring_result,
		"possession_result": possession_result
	}

func _advance_loose_puck_event(state: Dictionary, pending: Dictionary) -> Dictionary:
	var away_racer = pending["carrier"]
	var home_racer = pending["defender"]
	var origin_context: Dictionary = state.get("state_context", {}).duplicate(true)
	var away_roll := _profile_score(away_racer, "loose_puck_recovery") + _rng.randfn(0.0, 6.0)
	var home_roll := _profile_score(home_racer, "loose_puck_recovery") + _rng.randfn(0.0, 6.0)
	var winning_side := "away" if away_roll > home_roll else "home"
	var winner = away_racer if winning_side == "away" else home_racer
	var possession_result := _resolve_loose_puck_recovery(state, winning_side, winner)
	_apply_possession_result(state, possession_result, winner, null)
	state["event_number"] = int(state["event_number"]) + 1
	state["pending_event"] = {}

	var outcome := {
		"carrier": away_racer.get_full_name(),
		"zone": _state_zone(state),
		"pressure": "heavy",
		"action": "loose_puck",
		"success": true,
		"offense_roll": snapped(away_roll, 0.1),
		"defense_roll": snapped(home_roll, 0.1),
		"result_text": "%s recovers the loose puck." % winner.get_full_name()
	}
	var scoring_result := {"goal": false, "shot_roll": 0.0, "goalie_roll": 0.0, "team_with_puck": winning_side}
	_apply_state_scoring_result(scoring_result, possession_result)
	if bool(scoring_result["goal"]):
		state["score"][String(scoring_result["team_with_puck"])] += 1
		_record_goal_event(state, String(scoring_result["team_with_puck"]), winner, String(possession_result.get("scoring_play_state", "loose_puck")), origin_context)
	var log_line := _format_loose_puck_log_line(int(state["event_number"]), away_racer, home_racer, away_roll, home_roll, winner, winning_side, possession_result, state["score"])
	state["log"].append(log_line)
	return {
		"log_line": log_line,
		"outcome": outcome,
		"scoring_result": scoring_result,
		"possession_result": possession_result
	}

func _advance_rush_event(state: Dictionary, pending: Dictionary) -> Dictionary:
	var team_with_puck: String = String(pending["team_with_puck"])
	var carrier = pending["carrier"]
	var defender = pending["defender"]
	var origin_context: Dictionary = state.get("state_context", {}).duplicate(true)
	var possession_result: Dictionary = pending["rush_result"]
	var scoring_result := {"goal": false, "shot_roll": 0.0, "goalie_roll": 0.0, "team_with_puck": team_with_puck}
	_apply_state_scoring_result(scoring_result, possession_result)
	if bool(scoring_result["goal"]):
		state["score"][String(scoring_result["team_with_puck"])] += 1
		_record_goal_event(state, String(scoring_result["team_with_puck"]), carrier, String(possession_result.get("scoring_play_state", "rush")), origin_context)
	_apply_possession_result(state, possession_result, carrier, defender)
	state["event_number"] = int(state["event_number"]) + 1
	state["pending_event"] = {}

	var rush_class: String = String(possession_result.get("rush_class", "3-3"))
	var outcome := {
		"carrier": carrier.get_full_name(),
		"zone": "attacking_high",
		"pressure": "medium",
		"action": "rush",
		"success": true,
		"offense_roll": 0.0,
		"defense_roll": 0.0,
		"result_text": "Rush %s resolves: %s." % [rush_class, String(possession_result["reason"])]
	}
	var log_line := _format_rush_log_line(int(state["event_number"]), team_with_puck, carrier, defender, possession_result, scoring_result, state["score"])
	state["log"].append(log_line)
	return {
		"log_line": log_line,
		"outcome": outcome,
		"scoring_result": scoring_result,
		"possession_result": possession_result
	}

func _advance_state_event(state: Dictionary, pending: Dictionary) -> Dictionary:
	var current_state: String = String(state.get("current_state", "cycle"))
	var team_with_puck: String = String(pending["team_with_puck"])
	var defending_team: String = String(pending["defending_team"])
	var carrier = pending["carrier"]
	var defender = pending["defender"]
	var context: Dictionary = pending["context"]
	var origin_context: Dictionary = state.get("state_context", {}).duplicate(true)
	var possession_result := {}
	match current_state:
		"breakout":
			possession_result = _resolve_breakout_sequence(state, team_with_puck, carrier)
		"turnover":
			possession_result = _resolve_turnover_sequence(state, team_with_puck, carrier)
		"cycle":
			possession_result = _resolve_cycle_sequence(state, team_with_puck, carrier)
		"chance":
			possession_result = _resolve_chance_sequence(state, team_with_puck, carrier)
		"shot", "high_danger_shot":
			possession_result = _resolve_shot_sequence(state, team_with_puck, carrier, current_state)
		_:
			possession_result = _build_state_result(team_with_puck, "cycle", carrier, "Possession team keeps the puck", _state_zone(state))

	var scoring_result := {"goal": false, "shot_roll": 0.0, "goalie_roll": 0.0, "team_with_puck": team_with_puck}
	_apply_state_scoring_result(scoring_result, possession_result)
	var outcome := {
		"carrier": carrier.get_full_name(),
		"zone": String(context.get("zone", _state_zone(state))),
		"pressure": String(context.get("pressure", "medium")),
		"action": current_state,
		"success": true,
		"offense_roll": 0.0,
		"defense_roll": 0.0,
		"result_text": String(possession_result["reason"])
	}
	if bool(scoring_result["goal"]):
		state["score"][String(scoring_result.get("team_with_puck", team_with_puck))] += 1
		_record_goal_event(state, String(scoring_result.get("team_with_puck", team_with_puck)), carrier, String(possession_result.get("scoring_play_state", current_state)), origin_context)
	_apply_possession_result(state, possession_result, carrier, defender)
	state["event_number"] = int(state["event_number"]) + 1
	var log_line := _format_log_line(int(state["event_number"]), team_with_puck, defending_team, carrier, defender, outcome, scoring_result, possession_result, state["score"], context)
	state["log"].append(log_line)
	state["pending_event"] = {}
	return {
		"log_line": log_line,
		"outcome": outcome,
		"scoring_result": scoring_result,
		"possession_result": possession_result
	}

func _format_faceoff_log_line(event_number: int, away_center, home_center, away_roll: float, home_roll: float, winning_side: String, score: Dictionary, zone: String, next_state: String) -> String:
	return "Event %02d | Faceoff | %s | %s vs %s | away=%.1f home=%.1f | %s wins the draw | Next: %s -> %s | Score %d-%d" % [
		event_number,
		_faceoff_zone_label(zone),
		away_center.get_full_name(),
		home_center.get_full_name(),
		away_roll,
		home_roll,
		winning_side.capitalize(),
		winning_side.capitalize(),
		next_state,
		int(score["home"]),
		int(score["away"])
	]

func _format_loose_puck_log_line(event_number: int, away_racer, home_racer, away_roll: float, home_roll: float, winner, winning_side: String, possession_result: Dictionary, score: Dictionary) -> String:
	return "Event %02d | Loose puck | %s vs %s | away=%.1f home=%.1f | %s recovers for %s | Next: %s -> %s | %s | Score %d-%d" % [
		event_number,
		away_racer.get_full_name(),
		home_racer.get_full_name(),
		away_roll,
		home_roll,
		winner.get_full_name(),
		winning_side.capitalize(),
		String(possession_result["next_possession"]).capitalize(),
		String(possession_result["next_state"]),
		String(possession_result["reason"]),
		int(score["home"]),
		int(score["away"])
	]

func _format_rush_log_line(event_number: int, _team_with_puck: String, carrier, defender, possession_result: Dictionary, scoring_result: Dictionary, score: Dictionary) -> String:
	var defender_name: String = "space" if defender == null else defender.get_full_name()
	var text := "Event %02d | Rush %s | %s vs %s | %s" % [
		event_number,
		String(possession_result.get("rush_class", "3-3")),
		carrier.get_full_name(),
		defender_name,
		String(possession_result["reason"])
	]
	text += " | Next: %s -> %s" % [String(possession_result["next_possession"]).capitalize(), String(possession_result["next_state"])]
	if bool(scoring_result["goal"]):
		text += " | GOAL | Score %d-%d" % [int(score["home"]), int(score["away"])]
	else:
		text += " | Score %d-%d" % [int(score["home"]), int(score["away"])]
	return text

func _build_loose_puck_analysis(away_racer, home_racer) -> Dictionary:
	var away_score := _profile_score(away_racer, "loose_puck_recovery")
	var home_score := _profile_score(home_racer, "loose_puck_recovery")
	var away_probability := _estimate_faceoff_probability(away_score, home_score)
	var home_probability := 1.0 - away_probability
	return {
		"carrier": "%s (Away)" % away_racer.get_full_name(),
		"defender": "%s (Home)" % home_racer.get_full_name(),
		"rows": [
			{
				"label": "Away Recovers",
				"action_probability": snapped(away_probability * 100.0, 0.1),
				"success_probability": snapped(away_probability * 100.0, 0.1),
				"action_weight": snapped(away_score, 0.1),
				"offense_score": snapped(away_score, 0.1),
				"defense_score": snapped(home_score, 0.1),
				"weight_formula": "temporary recovery profile",
				"offense_formula": "away skater chases, reads, and wins the race",
				"defense_formula": "home skater chases, reads, and wins the race"
			},
			{
				"label": "Home Recovers",
				"action_probability": snapped(home_probability * 100.0, 0.1),
				"success_probability": snapped(home_probability * 100.0, 0.1),
				"action_weight": snapped(home_score, 0.1),
				"offense_score": snapped(home_score, 0.1),
				"defense_score": snapped(away_score, 0.1),
				"weight_formula": "temporary recovery profile",
				"offense_formula": "home skater chases, reads, and wins the race",
				"defense_formula": "away skater chases, reads, and wins the race"
			}
		]
	}

func _profile_score(player, profile_id: String) -> float:
	match profile_id:
		"loose_puck_recovery":
			return 50.0 + _badge_library.get_loose_puck_roll_bonus(player) + _stat_term(player, LOOSE_PUCK_STATS, LOOSE_PUCK_STAT_WEIGHT)
	return 50.0

func _created_by_source(state: Dictionary, fallback: String) -> String:
	return String(state.get("state_context", {}).get("created_by_state", fallback))

func _shot_state_label(shot_state: String) -> String:
	return "high-danger shot" if shot_state == "high_danger_shot" else "shot"

func _shot_attack_score(shooter, shot_state: String) -> float:
	if shooter == null:
		return 50.0
	var blend: Dictionary = HIGH_DANGER_SHOT_STATS if shot_state == "high_danger_shot" else SHOT_STATS
	var bonus: float = _badge_library.get_shot_attack_bonus(shooter, shot_state) + _stat_term(shooter, blend, SHOT_STAT_WEIGHT)
	return 50.0 + bonus * SHOT_CONTEST_COMPRESSION

func _goalie_contest_score(state: Dictionary, defending_side: String, goalie, shot_state: String) -> float:
	var bonus: float = 0.0
	if goalie != null:
		bonus += _badge_library.get_goalie_contest_bonus(goalie, shot_state)
		bonus += _stat_term(goalie, GOALIE_STATS, GOALIE_STAT_WEIGHT)
	for defender in _team_skaters(state, defending_side):
		bonus += _badge_library.get_goalie_support_bonus(defender, shot_state)
		bonus += _stat_term(defender, SHOT_SUPPORT_STATS, SHOT_SUPPORT_STAT_WEIGHT)
	return 50.0 + bonus * SHOT_CONTEST_COMPRESSION

func _resolve_loose_puck_recovery(state: Dictionary, winning_side: String, winner) -> Dictionary:
	var reference_side: String = String(state.get("state_context", {}).get("reference_side", "home"))
	var winner_context_key := _loose_puck_winner_context_key(reference_side, winning_side, winner)
	var zone_key := _loose_puck_zone_key(_state_zone(state), reference_side, winning_side)
	var transition_weights: Dictionary = _match_rules.get_loose_puck_transition(zone_key, winner_context_key)
	var transition := _weighted_choice(transition_weights)
	if transition == "":
		transition = "breakout" if winning_side != reference_side else "cycle"

	match transition:
		"breakout":
			var breakout_result := _resolve_breakout_sequence(state, winning_side, winner)
			breakout_result["reason"] = "Loose recovery into %s" % String(breakout_result["reason"])
			return breakout_result
		"rush":
			var rush_result := _resolve_rush_sequence(state, winning_side, winner, _state_zone(state))
			rush_result["reason"] = "Loose recovery launches %s" % String(rush_result["reason"])
			return rush_result
		"cycle":
			return _build_state_result(winning_side, "cycle", winner, "Loose recovery settles into cycle pressure", _attacking_zone_for_side(winning_side, reference_side), "", "loose_puck")
		"chance":
			return _build_state_result(winning_side, "chance", winner, "Loose recovery creates a scoring chance", "attacking_slot", "", "loose_puck")
		_:
			return {
				"turnover": false,
				"loose_puck": true,
				"next_possession": "loose",
				"next_state": "loose_puck",
				"next_state_context": {"zone": _state_zone(state), "source": "extended_loose_puck", "reference_side": winning_side},
				"reason": "Loose puck stays contested",
				"next_puckholder": null
			}

func _resolve_breakout_sequence(state: Dictionary, possession_side: String, featured_player) -> Dictionary:
	var role_key := "defender_led" if featured_player != null and featured_player.get_position_group() == "defense" else "forward_led"
	var breakout_weights: Dictionary = _match_rules.get_breakout_outcome_weights(role_key).duplicate(true)
	_apply_breakout_outcome_badge_bias(state, possession_side, breakout_weights)
	var transition := _weighted_choice(breakout_weights)

	match transition:
		"rush":
			return _resolve_rush_sequence(state, possession_side, featured_player, "attacking_high")
		"cycle":
			return _build_state_result(possession_side, "cycle", featured_player, "Breakout turns into offensive-zone possession", "attacking_high", "", "breakout")
		"loose_puck":
			return {
				"turnover": false,
				"loose_puck": true,
				"next_possession": "loose",
				"next_state": "loose_puck",
				"next_state_context": {"zone": "neutral", "source": "failed_breakout", "reference_side": possession_side},
				"reason": "Breakout bobbled into a loose puck",
				"next_puckholder": null
			}
		"turnover":
			var new_side := _other_side(possession_side)
			return _build_turnover_state_result(new_side, _pick_state_carrier(state, new_side, "turnover"), "Breakout pass turns over", "neutral", "breakout")
		_:
			return _build_state_result(possession_side, "breakout", featured_player, "Breakout keeps possession", "neutral")

func _resolve_rush_sequence(state: Dictionary, possession_side: String, featured_player, zone: String) -> Dictionary:
	var defending_side := _other_side(possession_side)
	var rush_class := _select_rush_class(state, possession_side)
	var outcome_weights := _match_rules.get_rush_class_outcome_weights(rush_class).duplicate(true)
	_apply_rush_outcome_badge_bias(state, possession_side, outcome_weights)
	var transition := _weighted_choice(outcome_weights)

	match transition:
		"shot":
			return _build_state_result(possession_side, "shot", featured_player, "rush %s ends in a shot" % rush_class, "attacking_slot", rush_class, "rush")
		"high_danger_shot":
			return _build_state_result(possession_side, "high_danger_shot", featured_player, "rush %s creates a high-danger shot" % rush_class, "attacking_slot", rush_class, "rush")
		"chance":
			return _build_state_result(possession_side, "chance", featured_player, "rush %s creates a chance" % rush_class, "attacking_slot", rush_class, "rush")
		"cycle":
			return _build_state_result(possession_side, "cycle", featured_player, "rush %s settles into cycle pressure" % rush_class, "attacking_high", rush_class, "rush")
		"loose_puck":
			return {
				"turnover": false,
				"loose_puck": true,
				"next_possession": "loose",
				"next_state": "loose_puck",
				"next_state_context": {"zone": zone, "source": "failed_rush", "reference_side": possession_side, "rush_class": rush_class},
				"reason": "rush %s ends in a loose puck" % rush_class,
				"next_puckholder": null,
				"rush_class": rush_class
			}
		"turnover":
			var new_carrier = _pick_state_carrier(state, defending_side, "turnover")
			return {
				"turnover": true,
				"loose_puck": false,
				"next_possession": defending_side,
				"next_state": "turnover",
				"next_state_context": {"zone": "neutral", "source": "rush_turnover", "reference_side": defending_side, "rush_class": rush_class, "turnover_source_state": "rush"},
				"reason": "rush %s turns over" % rush_class,
				"next_puckholder": new_carrier,
				"rush_class": rush_class
			}
		_:
			return _build_state_result(possession_side, "rush", featured_player, "rush %s stays alive" % rush_class, zone, rush_class, "rush")

func _build_state_result(side: String, next_state: String, puckholder, reason: String, zone: String, rush_class: String = "", created_by_state: String = "") -> Dictionary:
	var source_state := created_by_state if created_by_state != "" else next_state
	return {
		"turnover": false,
		"loose_puck": false,
		"next_possession": side,
		"next_state": next_state,
		"next_state_context": {"zone": zone, "source": next_state, "reference_side": side, "rush_class": rush_class, "created_by_state": source_state},
		"reason": reason,
		"next_puckholder": puckholder,
		"rush_class": rush_class
	}

func _build_turnover_state_result(side: String, puckholder, reason: String, zone: String, turnover_source_state: String, rush_class: String = "") -> Dictionary:
	return {
		"turnover": true,
		"loose_puck": false,
		"next_possession": side,
		"next_state": "turnover",
		"next_state_context": {"zone": zone, "source": "turnover", "reference_side": side, "rush_class": rush_class, "turnover_source_state": turnover_source_state},
		"reason": reason,
		"next_puckholder": puckholder,
		"rush_class": rush_class
	}

func _resolve_turnover_sequence(state: Dictionary, possession_side: String, featured_player) -> Dictionary:
	var turnover_source_state := String(state.get("state_context", {}).get("turnover_source_state", "default"))
	var weights := _match_rules.get_turnover_outcome_weights(turnover_source_state).duplicate(true)
	_apply_turnover_outcome_badge_bias(state, possession_side, weights)
	var transition := _weighted_choice(weights)
	var zone := _turnover_zone_for_outcome(turnover_source_state, transition)
	match transition:
		"rush":
			return _build_state_result(possession_side, "rush", featured_player, "Turnover from %s launches a rush" % turnover_source_state, zone, "", "turnover")
		"cycle":
			var next_carrier = featured_player if _rng.randf() < 0.65 else _pick_state_carrier(state, possession_side, "cycle")
			return _build_state_result(possession_side, "cycle", next_carrier, "Turnover from %s settles into cycle pressure" % turnover_source_state, zone, "", "turnover")
		"chance":
			return _build_state_result(possession_side, "chance", featured_player, "Turnover from %s creates an immediate chance" % turnover_source_state, zone, "", "turnover")
		_:
			var next_carrier = featured_player if _rng.randf() < 0.55 else _pick_state_carrier(state, possession_side, "breakout")
			return _build_state_result(possession_side, "breakout", next_carrier, "Turnover from %s resets into breakout possession" % turnover_source_state, zone, "", "turnover")

func _resolve_chance_sequence(state: Dictionary, possession_side: String, featured_player) -> Dictionary:
	var defending_side := _other_side(possession_side)
	var role_key := "defender_led" if featured_player != null and featured_player.get_position_group() == "defense" else "forward_led"
	var weights := _match_rules.get_chance_outcome_weights(role_key).duplicate(true)
	_apply_chance_outcome_badge_bias(state, possession_side, weights)
	var transition := _weighted_choice(weights)

	match transition:
		"high_danger_shot":
			var origin_source := _created_by_source(state, "chance")
			return _build_state_result(possession_side, "high_danger_shot", featured_player, "Chance creates a high-danger shot", "attacking_slot", "", origin_source)
		"shot":
			var origin_source := _created_by_source(state, "chance")
			return _build_state_result(possession_side, "shot", featured_player, "Chance turns into a contested shot", "attacking_slot", "", origin_source)
		"cycle":
			var next_carrier = featured_player if _rng.randf() < 0.70 else _pick_state_carrier(state, possession_side, "cycle")
			return _build_state_result(possession_side, "cycle", next_carrier, "Chance stays alive and rolls back into cycle pressure", "attacking_high", "", "chance")
		"breakout":
			return _build_state_result(defending_side, "breakout", _pick_state_carrier(state, defending_side, "breakout"), "Defense survives the chance and starts a breakout", "neutral", "", "chance")
		_:
			return _build_state_result(possession_side, "cycle", featured_player, "Chance falls back into cycle pressure", "attacking_high", "", "chance")

func _resolve_cycle_sequence(state: Dictionary, possession_side: String, featured_player) -> Dictionary:
	var defending_side := _other_side(possession_side)
	var role_key := "defender_led" if featured_player != null and featured_player.get_position_group() == "defense" else "forward_led"
	var weights := _match_rules.get_cycle_outcome_weights(role_key).duplicate(true)
	_apply_cycle_outcome_badge_bias(state, possession_side, weights)
	var transition := _weighted_choice(weights)

	match transition:
		"shot":
			return _build_state_result(possession_side, "shot", featured_player, "Cycle pressure generates a shot", "attacking_slot", "", "cycle")
		"chance":
			return _build_state_result(possession_side, "chance", featured_player, "Cycle pressure creates a chance", "attacking_slot", "", "cycle")
		"cycle":
			var next_carrier = featured_player if _rng.randf() < 0.65 else _pick_state_carrier(state, possession_side, "cycle")
			return _build_state_result(possession_side, "cycle", next_carrier, "Cycle pressure stays alive", "attacking_high", "", "cycle")
		"loose_puck":
			return {
				"turnover": false,
				"loose_puck": true,
				"next_possession": "loose",
				"next_state": "loose_puck",
				"next_state_context": {"zone": "attacking_high", "source": "failed_cycle", "reference_side": possession_side},
				"reason": "Cycle battle creates a loose puck",
				"next_puckholder": null
			}
		"breakout":
			return _build_state_result(defending_side, "breakout", _pick_state_carrier(state, defending_side, "breakout"), "Defense wins the cycle and starts a breakout", "neutral", "", "cycle")
		"turnover":
			return _build_turnover_state_result(defending_side, _pick_state_carrier(state, defending_side, "turnover"), "Cycle pass is picked off", "attacking_high", "cycle")
		_:
			return _build_state_result(possession_side, "cycle", featured_player, "Cycle continues", "attacking_high", "", "cycle")

func _resolve_shot_sequence(state: Dictionary, possession_side: String, featured_player, shot_state: String) -> Dictionary:
	var defending_side := _other_side(possession_side)
	var goalie = _find_player_by_position(state["home_team"] if defending_side == "home" else state["away_team"], "G")
	var weights := _match_rules.get_shot_outcome_weights(shot_state).duplicate(true)
	_apply_shot_outcome_badge_bias(state, possession_side, weights, shot_state)
	var shot_roll := _shot_attack_score(featured_player, shot_state) + _rng.randfn(0.0, 6.0)
	shot_roll += float(_manpower_difference(state, possession_side)) * MANPOWER_SHOT_BONUS
	var goalie_roll := _goalie_contest_score(state, defending_side, goalie, shot_state) + _rng.randfn(0.0, 6.0)
	var contest_delta := shot_roll - goalie_roll
	# Thresholds give NHL-like results for an even matchup (about 8% of shots
	# and 19% of high-danger shots score). Badges shift them through the weights.
	var base_weights: Dictionary = _match_rules.get_shot_outcome_weights(shot_state)
	var goal_shift := (float(weights.get("goal", 0.0)) - float(base_weights.get("goal", 0.0))) * 20.0
	var rebound_shift := (float(weights.get("rebound", 0.0)) - float(base_weights.get("rebound", 0.0))) * 4.0
	rebound_shift -= (float(weights.get("save", 0.0)) - float(base_weights.get("save", 0.0))) * 4.0
	var goal_threshold: float = float(SHOT_GOAL_THRESHOLD.get(shot_state, 11.9)) - goal_shift
	var rebound_threshold: float = minf(float(SHOT_REBOUND_THRESHOLD.get(shot_state, 6.0)) - rebound_shift, goal_threshold - 1.0)
	var transition := "save"
	if contest_delta >= goal_threshold:
		transition = "goal"
	elif contest_delta >= rebound_threshold:
		transition = "rebound"

	match transition:
		"goal":
			return {
				"turnover": false,
				"loose_puck": false,
				"next_possession": "none",
				"next_state": "faceoff",
				"next_state_context": {"zone": "neutral", "source": "goal", "reference_side": defending_side},
				"reason": "%s beats the goalie" % _shot_state_label(shot_state),
				"next_puckholder": null,
				"state_goal": true,
				"goal_scoring_side": possession_side,
				"scoring_play_state": shot_state,
				"shot_roll": shot_roll,
				"goalie_roll": goalie_roll
			}
		"rebound":
			return {
				"turnover": false,
				"loose_puck": true,
				"next_possession": "loose",
				"next_state": "loose_puck",
				"next_state_context": {"zone": "attacking_slot", "source": "save_rebound", "reference_side": possession_side, "created_by_state": _created_by_source(state, shot_state)},
				"reason": "%s creates a rebound" % _shot_state_label(shot_state),
				"next_puckholder": null,
				"shot_roll": shot_roll,
				"goalie_roll": goalie_roll
			}
		_:
			var next_carrier = goalie if goalie != null else _pick_state_carrier(state, defending_side, "breakout")
			return {
				"turnover": false,
				"loose_puck": false,
				"next_possession": defending_side,
				"next_state": "breakout",
				"next_state_context": {"zone": "neutral", "source": "goalie_save", "reference_side": defending_side, "created_by_state": _created_by_source(state, shot_state)},
				"reason": "Goalie controls the %s" % _shot_state_label(shot_state),
				"next_puckholder": next_carrier,
				"shot_roll": shot_roll,
				"goalie_roll": goalie_roll
			}

## Roll bonus from core stats (0 for a player right at the baseline).
func _stat_term(player, blend: Dictionary, weight: float) -> float:
	if player == null:
		return 0.0
	return (_stat_blend(player, blend) - STAT_BASELINE) * weight

## Weighted average of some core stats. Tired players play a little below their ratings.
func _stat_blend(player, blend: Dictionary) -> float:
	var value := 0.0
	var weight_sum := 0.0
	for stat_name in blend.keys():
		var w := float(blend[stat_name])
		value += float(player.get_attribute(String(stat_name), 50.0)) * w
		weight_sum += w
	var condition := clampf((float(player.match_effectiveness) - 0.7) / 0.3, 0.0, 1.0)
	return value / maxf(weight_sum, 0.001) * lerpf(0.9, 1.0, condition)

## On-ice stat average for one side; the featured puck carrier counts for half.
func _side_stat_blend(state: Dictionary, side: String, blend: Dictionary) -> float:
	var skaters := _team_skaters(state, side)
	if skaters.is_empty():
		return STAT_BASELINE
	var total := 0.0
	var featured = null
	for player in skaters:
		total += _stat_blend(player, blend)
		if _is_highlighted_player(state, player):
			featured = player
	var team_average := total / float(skaters.size())
	if featured != null:
		return team_average * 0.5 + _stat_blend(featured, blend) * 0.5
	return team_average

## Skaters on the ice for this side minus the other side (+1 on a 5-on-4 power play).
func _manpower_difference(state: Dictionary, side: String) -> int:
	return _team_skaters(state, side).size() - _team_skaters(state, _other_side(side)).size()

## Tilts a situation's outcome odds toward whichever side has the better stats for it.
func _apply_stat_edge(state: Dictionary, possession_side: String, weights: Dictionary, state_id: String) -> void:
	var matchup: Dictionary = STAT_MATCHUPS.get(state_id, {})
	if matchup.is_empty() or not (possession_side in ["home", "away"]):
		return
	var attack := _side_stat_blend(state, possession_side, matchup["attack"])
	var defend := _side_stat_blend(state, _other_side(possession_side), matchup["defend"])
	var edge := clampf((attack - defend) / STAT_EDGE_SCALE, -1.0, 1.0) * STAT_EDGE_STRENGTH
	edge += float(_manpower_difference(state, possession_side)) * MANPOWER_EDGE
	edge = clampf(edge, -0.6, 0.6)
	for key in matchup["good"]:
		if weights.has(key):
			weights[key] = float(weights[key]) * (1.0 + edge)
	for key in matchup["bad"]:
		if weights.has(key):
			weights[key] = float(weights[key]) * maxf(0.3, 1.0 - edge)

func _apply_turnover_outcome_badge_bias(state: Dictionary, possession_side: String, weights: Dictionary) -> void:
	for player in _team_skaters(state, possession_side):
		_badge_library.apply_state_weight_modifiers(player, "turnover", weights, true)
	for player in _team_skaters(state, _other_side(possession_side)):
		_badge_library.apply_state_weight_modifiers(player, "turnover", weights, false)

func _apply_breakout_outcome_badge_bias(state: Dictionary, possession_side: String, weights: Dictionary) -> void:
	for player in _team_skaters(state, possession_side):
		_badge_library.apply_state_weight_modifiers(player, "breakout", weights, true)
	for player in _team_skaters(state, _other_side(possession_side)):
		_badge_library.apply_state_weight_modifiers(player, "breakout", weights, false)
	_apply_stat_edge(state, possession_side, weights, "breakout")

func _apply_cycle_outcome_badge_bias(state: Dictionary, possession_side: String, weights: Dictionary) -> void:
	for player in _team_skaters(state, possession_side):
		_badge_library.apply_state_weight_modifiers(player, "cycle", weights, true)
	for player in _team_skaters(state, _other_side(possession_side)):
		_badge_library.apply_state_weight_modifiers(player, "cycle", weights, false)
	_apply_stat_edge(state, possession_side, weights, "cycle")

func _apply_chance_outcome_badge_bias(state: Dictionary, possession_side: String, weights: Dictionary) -> void:
	for player in _team_skaters(state, possession_side):
		_badge_library.apply_state_weight_modifiers(player, "chance", weights, true)
	for player in _team_skaters(state, _other_side(possession_side)):
		_badge_library.apply_state_weight_modifiers(player, "chance", weights, false)
	_apply_stat_edge(state, possession_side, weights, "chance")

func _apply_shot_outcome_badge_bias(state: Dictionary, possession_side: String, weights: Dictionary, shot_state: String) -> void:
	for player in _team_skaters(state, possession_side):
		_badge_library.apply_state_weight_modifiers(player, shot_state, weights, true)
	for player in _team_skaters(state, _other_side(possession_side)):
		_badge_library.apply_state_weight_modifiers(player, shot_state, weights, false)

func _turnover_chance_for_action(action: String) -> float:
	var turnover_chance := 0.55
	match action:
		"pass":
			turnover_chance += 0.18
		"shoot":
			turnover_chance += 0.08
		"attack_middle":
			turnover_chance += 0.10
		"drive_wide":
			turnover_chance += 0.06
	return turnover_chance

func _state_zone(state: Dictionary) -> String:
	return String(state.get("state_context", {}).get("zone", STATE_DEFAULT_ZONES.get(String(state.get("current_state", "faceoff")), "neutral")))

func _turnover_zone_for_outcome(turnover_source_state: String, next_state: String) -> String:
	match next_state:
		"chance":
			return "attacking_slot"
		"cycle":
			return "attacking_high"
		"rush":
			return "attacking_high" if turnover_source_state in ["breakout", "cycle"] else "neutral"
		_:
			return "neutral"

func _faceoff_zone_label(zone: String) -> String:
	match zone:
		"attacking_slot", "attacking_high":
			return "offensive-zone setup"
		"neutral":
			return "center-ice setup"
		_:
			return "%s setup" % zone.replace("_", " ")

func _faceoff_transition_zone_key(zone: String, reference_side: String) -> String:
	if zone == "neutral":
		return "neutral"
	if zone.begins_with("attacking_"):
		return "offensive"
	if zone.begins_with("defensive_"):
		return "defensive"
	return "offensive" if reference_side in ["home", "away"] else "neutral"

func _faceoff_winner_context_key(zone_key: String, reference_side: String, winning_side: String) -> String:
	if zone_key == "neutral":
		return "attacking_win"
	return "attacking_win" if winning_side == reference_side else "defending_win"

func _attacking_zone_for_side(winning_side: String, reference_side: String) -> String:
	return "attacking_high" if winning_side == reference_side else "neutral"

func _loose_puck_winner_context_key(reference_side: String, winning_side: String, winner) -> String:
	var possession_context := "attacking" if winning_side == reference_side else "defending"
	return "%s_%s" % [possession_context, _player_role_bucket(winner)]

func _loose_puck_zone_key(zone: String, reference_side: String, winning_side: String) -> String:
	if zone == "neutral":
		return "neutral_zone"
	return "offensive_zone" if winning_side == reference_side else "defensive_zone"

func _player_role_bucket(player) -> String:
	if player == null:
		return "forward"
	return "defender" if player.get_position_group() == "defense" else "forward"

func _select_rush_class(state: Dictionary, possession_side: String) -> String:
	var weights := _match_rules.get_rush_class_selection_weights()
	for player in _team_skaters(state, possession_side):
		_apply_rush_class_bias_for_player(weights, player, true)
	for player in _team_skaters(state, _other_side(possession_side)):
		_apply_rush_class_bias_for_player(weights, player, false)
	return _weighted_choice(weights)

func _apply_rush_class_bias_for_player(weights: Dictionary, player, attacking: bool) -> void:
	_badge_library.apply_rush_class_weight_modifiers(player, weights, attacking)

func _apply_rush_outcome_badge_bias(state: Dictionary, possession_side: String, weights: Dictionary) -> void:
	for player in _team_skaters(state, possession_side):
		_badge_library.apply_state_weight_modifiers(player, "rush", weights, true)
	for player in _team_skaters(state, _other_side(possession_side)):
		_badge_library.apply_state_weight_modifiers(player, "rush", weights, false)
	_apply_stat_edge(state, possession_side, weights, "rush")

func _team_skaters(state: Dictionary, side: String) -> Array:
	var team: Array = state["home_team"] if side == "home" else state["away_team"]
	var skaters: Array = []
	for player in team:
		if player.position != "G":
			skaters.append(player)
	return skaters

func _highlighted_player_or_default(state: Dictionary, side: String, state_id: String):
	var highlighted_player_id: int = int(state.get("highlighted_player_id", -1))
	if highlighted_player_id != -1:
		for player in _team_skaters(state, side):
			if int(player.id) == highlighted_player_id:
				return player
	return _pick_state_carrier(state, side, state_id)

func _pick_state_carrier(state: Dictionary, side: String, state_id: String):
	var candidates := _team_skaters(state, side)
	var preferred_positions: Array[String] = []
	match state_id:
		"breakout":
			preferred_positions = ["LD", "RD", "C"]
		"chance":
			preferred_positions = ["C", "LW", "RW"]
		"shot", "high_danger_shot":
			preferred_positions = ["C", "LW", "RW"]
		"rush":
			preferred_positions = ["LW", "C", "RW"]
		_:
			preferred_positions = ["LW", "C", "RW", "LD", "RD"]
	return _pick_weighted_player(state, candidates, preferred_positions)

func _pick_primary_defender(state: Dictionary, side: String, state_id: String):
	var candidates := _team_skaters(state, side)
	var preferred_positions: Array[String] = ["LD", "RD"]
	if state_id in ["chance", "cycle", "rush", "shot", "high_danger_shot"]:
		preferred_positions.append("C")
	return _pick_weighted_player(state, candidates, preferred_positions)

func _pick_loose_puck_racer(state: Dictionary, side: String):
	var best_player = null
	var best_score := -9999.0
	for player in _team_skaters(state, side):
		var score := _profile_score(player, "loose_puck_recovery") + _rng.randf_range(-4.0, 4.0)
		if _is_highlighted_player(state, player):
			score += HIGHLIGHTED_PLAYER_SELECTION_BONUS
		if score > best_score:
			best_score = score
			best_player = player
	return best_player

func _pick_weighted_player(state: Dictionary, candidates: Array, preferred_positions: Array[String]):
	var weighted := {}
	for player in candidates:
		var weight := 1.0
		if preferred_positions.has(player.position):
			weight += 2.5
		if player.position == "C":
			weight += 0.4
		if _is_highlighted_player(state, player):
			weight += HIGHLIGHTED_PLAYER_SELECTION_BONUS
		weighted[player] = weight
	var choice = _weighted_object_choice(weighted)
	return candidates[0] if choice == null else choice

func _weighted_object_choice(weights: Dictionary):
	var total := 0.0
	for key in weights.keys():
		total += float(weights[key])
	if total <= 0.0:
		return null
	var roll := _rng.randf_range(0.0, total)
	var running := 0.0
	for key in weights.keys():
		running += float(weights[key])
		if roll <= running:
			return key
	return weights.keys()[0]

func _build_state_context(state_id: String, state_context: Dictionary, carrier, defender) -> Dictionary:
	var pressures := {
		"breakout": "medium",
		"turnover": "medium",
		"cycle": "medium",
		"chance": "heavy",
		"shot": "heavy",
		"high_danger_shot": "max"
	}
	var zone := String(state_context.get("zone", STATE_DEFAULT_ZONES.get(state_id, "neutral")))
	var synthetic_location := _synthetic_puck_location(state_id, zone)
	var highlighted_bonus := HIGHLIGHTED_PLAYER_OUTCOME_BONUS if _is_highlighted_player_in_state_context(state_context, carrier) else 0.0
	return {
		"state_id": state_id,
		"zone": zone,
		"puck_location": synthetic_location,
		"defensive_coverage_location": _synthetic_defensive_coverage(state_id, zone),
		"pressure": String(pressures.get(state_id, "medium")),
		"uncontested": defender == null,
		"action_bias_bonus": highlighted_bonus * 0.35,
		"offense_bonus": highlighted_bonus,
		"defense_bonus": 0.0,
		"carrier_location": _state_carrier_label(state_id, carrier),
		"defender_location": "no defender in contest" if defender == null else _state_defender_label(state_id, defender)
	}

func _synthetic_puck_location(state_id: String, zone: String) -> String:
	if state_id == "chance":
		return "attacking_mid_slot"
	if state_id == "shot":
		return "attacking_mid_slot"
	if state_id == "high_danger_shot":
		return "top_crease"
	if state_id == "rush":
		return "attacking_high_middle"
	if zone == "neutral":
		return "neutral_middle"
	return String(STATE_PUCK_LOCATION_HINTS.get(state_id, "attacking_high_middle"))

func _synthetic_defensive_coverage(state_id: String, zone: String) -> String:
	if state_id == "breakout":
		return "forecheck pressure"
	if state_id == "cycle":
		return "set defensive box"
	if state_id == "chance":
		return "slot collapse"
	if state_id in ["shot", "high_danger_shot"]:
		return "goalie set and slot collapse"
	if zone == "neutral":
		return "neutral gap"
	return "contain coverage"

func _state_carrier_label(state_id: String, carrier) -> String:
	match state_id:
		"breakout":
			return "transition support"
		"rush":
			return "rush lane"
		"chance":
			return "inner slot"
		"shot":
			return "release lane"
		"high_danger_shot":
			return "net-front finish"
		_:
			return "%s support" % carrier.position

func _state_defender_label(state_id: String, defender) -> String:
	match state_id:
		"breakout":
			return "gap pressure"
		"rush":
			return "backpressure lane"
		"chance":
			return "slot coverage"
		"shot", "high_danger_shot":
			return "shot lane contest"
		_:
			return "%s matchup" % defender.position

func _apply_possession_result(state: Dictionary, possession_result: Dictionary, default_carrier, default_defender) -> void:
	state["possession_side"] = String(possession_result["next_possession"])
	state["current_state"] = String(possession_result["next_state"])
	state["state_context"] = possession_result.get("next_state_context", {}).duplicate(true)
	var puckholder = null
	if possession_result.has("next_puckholder"):
		puckholder = possession_result["next_puckholder"]
	elif String(possession_result["next_possession"]) == "none":
		puckholder = null
	elif String(possession_result["next_possession"]) == String(state["possession_side"]):
		puckholder = default_carrier
	else:
		puckholder = default_defender
	state["highlighted_player_id"] = -1 if puckholder == null else int(puckholder.id)
	state["state_context"]["highlighted_player_id"] = state["highlighted_player_id"]

func _is_highlighted_player(state: Dictionary, player) -> bool:
	return int(state.get("highlighted_player_id", -1)) != -1 and int(player.id) == int(state.get("highlighted_player_id", -1))

func _is_highlighted_player_in_state_context(state_context: Dictionary, player) -> bool:
	return int(state_context.get("highlighted_player_id", -1)) != -1 and int(player.id) == int(state_context.get("highlighted_player_id", -1))

func _apply_state_scoring_result(scoring_result: Dictionary, possession_result: Dictionary) -> void:
	if possession_result.has("shot_roll"):
		scoring_result["shot_roll"] = float(possession_result.get("shot_roll", 0.0))
	if possession_result.has("goalie_roll"):
		scoring_result["goalie_roll"] = float(possession_result.get("goalie_roll", 0.0))
	if not bool(possession_result.get("state_goal", false)):
		return
	scoring_result["goal"] = true
	scoring_result["team_with_puck"] = String(possession_result.get("goal_scoring_side", scoring_result.get("team_with_puck", "home")))

func _record_goal_event(state: Dictionary, scoring_side: String, featured_player, goal_state: String, origin_context: Dictionary = {}) -> void:
	if not state.has("player_stats"):
		return
	var player_stats: Dictionary = state["player_stats"].get(scoring_side, {})
	var scorer = _pick_goal_scorer(state, scoring_side, featured_player, goal_state)
	if scorer == null:
		return
	var scorer_id := int(scorer.id)
	if not player_stats.has(scorer_id):
		return
	player_stats[scorer_id]["goals"] = int(player_stats[scorer_id].get("goals", 0)) + 1
	var assists := _pick_goal_assists(state, scoring_side, scorer, goal_state)
	for assist_player in assists:
		var assist_id := int(assist_player.id)
		if player_stats.has(assist_id):
			player_stats[assist_id]["assists"] = int(player_stats[assist_id].get("assists", 0)) + 1
	var origin_label := _goal_origin_label(goal_state, origin_context)
	state["goal_origin_counts"][origin_label] = int(state["goal_origin_counts"].get(origin_label, 0)) + 1
	state["goal_events"].append({
		"team": scoring_side,
		"scorer_id": scorer_id,
		"scorer": scorer.get_full_name(),
		"assists": assists.map(func(player): return player.get_full_name()),
		"origin": origin_label
	})

func _pick_goal_scorer(state: Dictionary, scoring_side: String, featured_player, goal_state: String):
	var candidates := _team_skaters(state, scoring_side)
	if candidates.is_empty():
		return featured_player
	var weighted := {}
	for player in candidates:
		weighted[player] = _goal_scorer_weight(state, player, featured_player, goal_state)
	var choice = _weighted_object_choice(weighted)
	return featured_player if choice == null else choice

func _goal_scorer_weight(state: Dictionary, player, featured_player, goal_state: String) -> float:
	var weight := 1.0
	match player.position:
		"LW", "RW":
			weight += 1.2
		"C":
			weight += 0.8
		"LD", "RD":
			weight += 0.2
	if featured_player != null and int(player.id) == int(featured_player.id):
		weight += 0.45
	if _is_highlighted_player(state, player):
		weight += 0.30
	weight += _badge_library.get_goal_scorer_bonus(player, goal_state)
	# Good hands finish more of the team's goals.
	weight += clampf((float(player.get_attribute("hand_eye")) - STAT_BASELINE) / 40.0, -0.5, 0.8) * 0.6
	return maxf(0.1, weight)

func _pick_goal_assists(state: Dictionary, scoring_side: String, scorer, current_state: String) -> Array:
	var teammates: Array = []
	for player in _team_skaters(state, scoring_side):
		if int(player.id) != int(scorer.id):
			teammates.append(player)
	if teammates.is_empty():
		return []
	var assists: Array = []
	var primary_chance := 0.75 if current_state in ["cycle", "chance", "shot", "high_danger_shot"] else 0.60
	var secondary_chance := 0.35 if current_state in ["cycle", "chance", "shot", "high_danger_shot"] else 0.18
	if _rng.randf() < primary_chance:
		var primary = _pick_playmaker(teammates)
		assists.append(primary)
		teammates.erase(primary)
	if not teammates.is_empty() and _rng.randf() < secondary_chance:
		var secondary = _pick_playmaker(teammates)
		assists.append(secondary)
	return assists

## Creative, aware players pick up more assists.
func _pick_playmaker(candidates: Array):
	var weighted := {}
	for player in candidates:
		var vision: float = (float(player.get_attribute("creativity")) + float(player.get_attribute("awareness"))) / 2.0
		weighted[player] = maxf(0.2, 1.0 + (vision - STAT_BASELINE) / 40.0)
	var choice = _weighted_object_choice(weighted)
	return candidates[0] if choice == null else choice

func _goal_origin_label(goal_state: String, origin_context: Dictionary) -> String:
	if goal_state == "rush":
		return "rush"
	if goal_state == "chance":
		var created_by := String(origin_context.get("created_by_state", "unknown"))
		return "%s->chance" % created_by
	if goal_state in ["shot", "high_danger_shot"]:
		var created_by := String(origin_context.get("created_by_state", "unknown"))
		return "%s->%s" % [created_by, goal_state]
	return goal_state

func _adjust_weight(weights: Dictionary, key: String, delta: float) -> void:
	var current := float(weights.get(key, 0.0))
	weights[key] = maxf(0.01, current + delta)

func _weighted_choice(weights: Dictionary) -> String:
	var total := 0.0
	for key in weights.keys():
		total += float(weights[key])
	if total <= 0.0:
		return ""
	var roll := _rng.randf_range(0.0, total)
	var running := 0.0
	for key in weights.keys():
		running += float(weights[key])
		if roll <= running:
			return String(key)
	return String(weights.keys()[0])

func _other_side(side: String) -> String:
	return "away" if side == "home" else "home"

func _format_log_line(event_number: int, team_with_puck: String, _defending_team: String, carrier, defender, outcome: Dictionary, scoring_result: Dictionary, possession_result: Dictionary, score: Dictionary, context: Dictionary) -> String:
	var defender_name: String = "No direct matchup" if defender == null else defender.get_full_name()
	var text := "Event %02d | State=%s | Zone=%s | %s in possession | %s vs %s | pressure=%s | choice=%s | off=%.1f def=%.1f | %s" % [
		event_number,
		String(context.get("state_id", "cycle")),
		String(context.get("zone", "neutral")),
		team_with_puck.capitalize(),
		carrier.get_full_name(),
		defender_name,
		String(outcome["pressure"]),
		String(outcome["action"]),
		float(outcome["offense_roll"]),
		float(outcome["defense_roll"]),
		String(outcome["result_text"])
	]
	text += " | Next: %s -> %s | %s" % [
		String(possession_result["next_possession"]).capitalize(),
		String(possession_result["next_state"]),
		String(possession_result["reason"])
	]
	if bool(scoring_result["goal"]):
		text += " | FINISH %.1f > %.1f | GOAL | Score %d-%d" % [
			float(scoring_result["shot_roll"]),
			float(scoring_result["goalie_roll"]),
			int(score["home"]),
			int(score["away"])
		]
	elif float(scoring_result["shot_roll"]) > 0.0 or float(scoring_result["goalie_roll"]) > 0.0:
		text += " | FINISH %.1f <= %.1f | SAVE/MISS | Score %d-%d" % [
			float(scoring_result["shot_roll"]),
			float(scoring_result["goalie_roll"]),
			int(score["home"]),
			int(score["away"])
		]
	else:
		text += " | No shot | Score %d-%d" % [int(score["home"]), int(score["away"])]
	return text
