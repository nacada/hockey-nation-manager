class_name SituationEngine
extends RefCounted

const BadgeLibraryScript = preload("res://scripts/sim/badge_library.gd")
const ACTIONS := ["attack_middle", "drive_wide", "shoot", "pass"]
const ACTION_LABELS := {
	"attack_middle": "Attack Middle",
	"drive_wide": "Drive Wide",
	"shoot": "Shoot",
	"pass": "Pass"
}
const LOCATION_ACTION_FACTORS := {
	"behind_net_left": {"pass": 1.35, "attack_middle": 0.75, "drive_wide": 0.95, "shoot": 0.10},
	"behind_net_middle": {"pass": 1.30, "attack_middle": 0.95, "drive_wide": 0.80, "shoot": 0.08},
	"behind_net_right": {"pass": 1.35, "attack_middle": 0.75, "drive_wide": 0.95, "shoot": 0.10},
	"attacking_high_left": {"pass": 1.15, "attack_middle": 0.90, "drive_wide": 1.05, "shoot": 0.75},
	"attacking_high_middle": {"pass": 1.05, "attack_middle": 1.10, "drive_wide": 0.85, "shoot": 0.95},
	"attacking_high_right": {"pass": 1.15, "attack_middle": 0.90, "drive_wide": 1.05, "shoot": 0.75},
	"attacking_mid_left": {"pass": 1.00, "attack_middle": 1.00, "drive_wide": 1.05, "shoot": 0.95},
	"attacking_mid_slot": {"pass": 0.80, "attack_middle": 1.15, "drive_wide": 0.65, "shoot": 1.30},
	"attacking_mid_right": {"pass": 1.00, "attack_middle": 1.00, "drive_wide": 1.05, "shoot": 0.95},
	"neutral_left": {"pass": 1.20, "attack_middle": 0.80, "drive_wide": 0.95, "shoot": 0.20},
	"neutral_middle": {"pass": 1.10, "attack_middle": 0.90, "drive_wide": 0.90, "shoot": 0.18},
	"neutral_right": {"pass": 1.20, "attack_middle": 0.80, "drive_wide": 0.95, "shoot": 0.20}
}
const PRESSURE_FACTORS := {
	"open": 0.85,
	"light": 1.0,
	"medium": 1.15,
	"heavy": 1.35
}
const ZONE_FACTORS := {
	"defensive": {"pass": 1.25, "drive_wide": 0.90, "attack_middle": 0.60, "shoot": 0.20},
	"neutral": {"pass": 1.15, "drive_wide": 1.00, "attack_middle": 0.90, "shoot": 0.45},
	"attacking_high": {"pass": 1.00, "drive_wide": 1.05, "attack_middle": 1.10, "shoot": 0.95},
	"attacking_slot": {"pass": 0.70, "drive_wide": 0.90, "attack_middle": 1.10, "shoot": 1.35}
}

var _rng := RandomNumberGenerator.new()
var _badge_library := BadgeLibraryScript.new()

func _init(seed_value: int = 0) -> void:
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value

func resolve_possession(carrier, defenders: Array, context: Dictionary) -> Dictionary:
	var chosen_action: String = _choose_action(carrier, context)
	var primary_defender = defenders[0] if not defenders.is_empty() else null
	var offense_score: float = _offense_score(carrier, chosen_action, context)
	if bool(context.get("uncontested", false)):
		return {
			"carrier": carrier.get_full_name(),
			"zone": context.get("zone", "neutral"),
			"pressure": context.get("pressure", "open"),
			"action": chosen_action,
			"success": true,
			"offense_roll": snapped(offense_score, 0.1),
			"defense_roll": 0.0,
			"result_text": _describe_uncontested_result(carrier, chosen_action)
		}
	var defense_score: float = _defense_score(primary_defender, chosen_action, context)
	var offense_roll: float = offense_score + _rng.randfn(0.0, 7.5)
	var defense_roll: float = defense_score + _rng.randfn(0.0, 7.5)
	var success := offense_roll > defense_roll

	return {
		"carrier": carrier.get_full_name(),
		"zone": context.get("zone", "neutral"),
		"pressure": context.get("pressure", "light"),
		"action": chosen_action,
		"success": success,
		"offense_roll": snapped(offense_roll, 0.1),
		"defense_roll": snapped(defense_roll, 0.1),
		"result_text": _describe_result(carrier, primary_defender, chosen_action, success)
	}

func analyze_context(carrier, defenders: Array, context: Dictionary) -> Dictionary:
	var primary_defender = defenders[0] if not defenders.is_empty() else null
	var action_rows: Array[Dictionary] = []
	var weight_total := 0.0
	var weights := {}

	for action in ACTIONS:
		var action_weight: float = _action_weight(carrier, action, context)
		weights[action] = action_weight
		weight_total += action_weight

	for action in ACTIONS:
		var offense_score: float = _offense_score(carrier, action, context)
		var defense_score: float = _defense_score(primary_defender, action, context)
		var action_probability := float(weights[action]) / maxf(weight_total, 0.001)
		var success_probability := 1.0 if bool(context.get("uncontested", false)) else _estimate_success_probability(offense_score, defense_score)
		action_rows.append({
			"action": action,
			"label": ACTION_LABELS[action],
			"action_weight": snapped(float(weights[action]), 0.1),
			"action_probability": snapped(action_probability * 100.0, 0.1),
			"offense_score": snapped(offense_score, 0.1),
			"defense_score": snapped(defense_score, 0.1),
			"success_probability": snapped(success_probability * 100.0, 0.1),
			"weight_formula": _action_weight_formula(action, context),
			"offense_formula": _offense_formula(action),
			"defense_formula": _defense_formula(action)
		})

	action_rows.sort_custom(func(a, b): return float(a["action_probability"]) > float(b["action_probability"]))
	return {
		"carrier": carrier.get_full_name(),
		"defender": "None in cell" if primary_defender == null else primary_defender.get_full_name(),
		"rows": action_rows
	}

func _choose_action(carrier, context: Dictionary) -> String:
	var weights := {}
	for action in ACTIONS:
		weights[action] = _action_weight(carrier, action, context)
	return _weighted_choice(weights)

func _action_weight(carrier, action: String, context: Dictionary) -> float:
	var zone: String = String(context.get("zone", "neutral"))
	var puck_location: String = String(context.get("puck_location", "neutral_middle"))
	var pressure: String = String(context.get("pressure", "light"))
	var zone_profile: Dictionary = ZONE_FACTORS.get(zone, ZONE_FACTORS["neutral"])
	var location_profile: Dictionary = LOCATION_ACTION_FACTORS.get(puck_location, LOCATION_ACTION_FACTORS["neutral_middle"])
	var pressure_factor: float = float(PRESSURE_FACTORS.get(pressure, 1.0))
	var action_context_bonus: float = float(context.get("action_bias_bonus", 0.0))

	match action:
		"attack_middle":
			return maxf(0.1, (
				carrier.get_attribute("speed") * 0.25 +
				carrier.get_attribute("strength") * 0.20 +
				carrier.get_attribute("creativity") * 0.25 +
				carrier.get_attribute("compete") * 0.30
			) * float(zone_profile[action]) * float(location_profile[action]) / pressure_factor + _badge_library.get_action_bias(carrier, action) + action_context_bonus)
		"drive_wide":
			return maxf(0.1, (
				carrier.get_attribute("speed") * 0.45 +
				carrier.get_attribute("hand_eye") * 0.20 +
				carrier.get_attribute("creativity") * 0.10 +
				carrier.get_attribute("compete") * 0.25
			) * float(zone_profile[action]) * float(location_profile[action]) / pressure_factor + _badge_library.get_action_bias(carrier, action) + action_context_bonus)
		"shoot":
			return maxf(0.1, (
				carrier.get_attribute("hand_eye") * 0.45 +
				carrier.get_attribute("awareness") * 0.25 +
				carrier.get_attribute("compete") * 0.15 +
				carrier.get_attribute("creativity") * 0.15
			) * float(zone_profile[action]) * float(location_profile[action]) / pressure_factor + _badge_library.get_action_bias(carrier, action) + action_context_bonus)
		"pass":
			return maxf(0.1, (
				carrier.get_attribute("creativity") * 0.40 +
				carrier.get_attribute("awareness") * 0.35 +
				carrier.get_attribute("hand_eye") * 0.15 +
				carrier.get_attribute("compete") * 0.10
			) * float(zone_profile[action]) * float(location_profile[action]) / pressure_factor + _badge_library.get_action_bias(carrier, action) + action_context_bonus)
		_:
			return 1.0

func _offense_score(carrier, action: String, context: Dictionary) -> float:
	var pressure_factor: float = float(PRESSURE_FACTORS.get(String(context.get("pressure", "light")), 1.0))
	var offense_context_bonus: float = float(context.get("offense_bonus", 0.0))
	match action:
		"attack_middle":
			return (
				carrier.get_attribute("speed") * 0.22 +
				carrier.get_attribute("strength") * 0.24 +
				carrier.get_attribute("creativity") * 0.18 +
				carrier.get_attribute("awareness") * 0.16 +
				carrier.get_attribute("compete") * 0.20
			) / pressure_factor + _badge_library.get_offense_bonus(carrier, action) + offense_context_bonus
		"drive_wide":
			return (
				carrier.get_attribute("speed") * 0.36 +
				carrier.get_attribute("hand_eye") * 0.24 +
				carrier.get_attribute("creativity") * 0.12 +
				carrier.get_attribute("awareness") * 0.10 +
				carrier.get_attribute("compete") * 0.18
			) / pressure_factor + _badge_library.get_offense_bonus(carrier, action) + offense_context_bonus
		"shoot":
			return (
				carrier.get_attribute("hand_eye") * 0.38 +
				carrier.get_attribute("awareness") * 0.22 +
				carrier.get_attribute("creativity") * 0.10 +
				carrier.get_attribute("strength") * 0.12 +
				carrier.get_attribute("compete") * 0.18
			) / pressure_factor + _badge_library.get_offense_bonus(carrier, action) + offense_context_bonus
		"pass":
			return (
				carrier.get_attribute("creativity") * 0.34 +
				carrier.get_attribute("awareness") * 0.28 +
				carrier.get_attribute("hand_eye") * 0.18 +
				carrier.get_attribute("speed") * 0.08 +
				carrier.get_attribute("compete") * 0.12
			) / pressure_factor + _badge_library.get_offense_bonus(carrier, action) + offense_context_bonus
		_:
			return 0.0

func _defense_score(defender, action: String, context: Dictionary) -> float:
	if defender == null:
		return 35.0

	var pressure_factor: float = float(PRESSURE_FACTORS.get(String(context.get("pressure", "light")), 1.0))
	var defense_context_bonus: float = float(context.get("defense_bonus", 0.0))
	match action:
		"attack_middle":
			return (
				defender.get_attribute("strength") * 0.30 +
				defender.get_attribute("awareness") * 0.28 +
				defender.get_attribute("compete") * 0.24 +
				defender.get_attribute("speed") * 0.18
			) * pressure_factor + _badge_library.get_defense_bonus(defender, action) + defense_context_bonus
		"drive_wide":
			return (
				defender.get_attribute("speed") * 0.34 +
				defender.get_attribute("awareness") * 0.28 +
				defender.get_attribute("compete") * 0.20 +
				defender.get_attribute("strength") * 0.18
			) * pressure_factor + _badge_library.get_defense_bonus(defender, action) + defense_context_bonus
		"shoot":
			return (
				defender.get_attribute("awareness") * 0.36 +
				defender.get_attribute("compete") * 0.26 +
				defender.get_attribute("strength") * 0.22 +
				defender.get_attribute("speed") * 0.16
			) * pressure_factor + _badge_library.get_defense_bonus(defender, action) + defense_context_bonus
		"pass":
			return (
				defender.get_attribute("awareness") * 0.40 +
				defender.get_attribute("speed") * 0.20 +
				defender.get_attribute("compete") * 0.24 +
				defender.get_attribute("hand_eye") * 0.16
			) * pressure_factor + _badge_library.get_defense_bonus(defender, action) + defense_context_bonus
		_:
			return 0.0

func _weighted_choice(weights: Dictionary) -> String:
	var total := 0.0
	for key in weights.keys():
		total += float(weights[key])

	var roll := _rng.randf_range(0.0, total)
	var running := 0.0
	for key in weights.keys():
		running += float(weights[key])
		if roll <= running:
			return String(key)
	return String(weights.keys()[0])

func _estimate_success_probability(offense_score: float, defense_score: float) -> float:
	var swing := (offense_score - defense_score) / 8.0
	return clampf(1.0 / (1.0 + exp(-swing)), 0.05, 0.95)

func _action_weight_formula(action: String, context: Dictionary) -> String:
	var pressure_factor: float = float(PRESSURE_FACTORS.get(String(context.get("pressure", "light")), 1.0))
	var location_profile: Dictionary = LOCATION_ACTION_FACTORS.get(String(context.get("puck_location", "neutral_middle")), LOCATION_ACTION_FACTORS["neutral_middle"])
	var zone_profile: Dictionary = ZONE_FACTORS.get(String(context.get("zone", "neutral")), ZONE_FACTORS["neutral"])
	return "weight = ((base traits) * zone %.2f * location %.2f / pressure %.2f) + badge bias + momentum bias" % [
		float(zone_profile[action]),
		float(location_profile[action]),
		pressure_factor
	]

func _offense_formula(action: String) -> String:
	match action:
		"attack_middle":
			return "off = (speed*0.22 + strength*0.24 + creativity*0.18 + awareness*0.16 + compete*0.20) / pressure + badge + momentum"
		"drive_wide":
			return "off = (speed*0.36 + hand_eye*0.24 + creativity*0.12 + awareness*0.10 + compete*0.18) / pressure + badge + momentum"
		"shoot":
			return "off = (hand_eye*0.38 + awareness*0.22 + creativity*0.10 + strength*0.12 + compete*0.18) / pressure + badge + momentum"
		"pass":
			return "off = (creativity*0.34 + awareness*0.28 + hand_eye*0.18 + speed*0.08 + compete*0.12) / pressure + badge + momentum"
	return ""

func _defense_formula(action: String) -> String:
	match action:
		"attack_middle":
			return "def = (strength*0.30 + awareness*0.28 + compete*0.24 + speed*0.18) * pressure + badge + team pressure"
		"drive_wide":
			return "def = (speed*0.34 + awareness*0.28 + compete*0.20 + strength*0.18) * pressure + badge + team pressure"
		"shoot":
			return "def = (awareness*0.36 + compete*0.26 + strength*0.22 + speed*0.16) * pressure + badge + team pressure"
		"pass":
			return "def = (awareness*0.40 + speed*0.20 + compete*0.24 + hand_eye*0.16) * pressure + badge + team pressure"
	return ""

func _describe_result(carrier, defender, action: String, success: bool) -> String:
	var defender_name: String = "space" if defender == null else defender.get_full_name()
	if success:
		match action:
			"attack_middle":
				return "%s cuts inside past %s." % [carrier.get_full_name(), defender_name]
			"drive_wide":
				return "%s beats %s wide." % [carrier.get_full_name(), defender_name]
			"shoot":
				return "%s gets a clean shot off over %s." % [carrier.get_full_name(), defender_name]
			"pass":
				return "%s threads a pass through %s." % [carrier.get_full_name(), defender_name]
	else:
		match action:
			"attack_middle":
				return "%s is stood up by %s in the middle." % [carrier.get_full_name(), defender_name]
			"drive_wide":
				return "%s is forced off the wall by %s." % [carrier.get_full_name(), defender_name]
			"shoot":
				return "%s has the shot taken away by %s." % [carrier.get_full_name(), defender_name]
			"pass":
				return "%s has the lane read by %s." % [carrier.get_full_name(), defender_name]
	return "%s battles %s." % [carrier.get_full_name(), defender_name]

func _describe_uncontested_result(carrier, action: String) -> String:
	match action:
		"attack_middle":
			return "%s attacks through open ice." % carrier.get_full_name()
		"drive_wide":
			return "%s skates wide with no defender in the lane." % carrier.get_full_name()
		"shoot":
			return "%s gets an uncontested shot away." % carrier.get_full_name()
		"pass":
			return "%s makes an uncontested pass." % carrier.get_full_name()
	return "%s uses the open ice." % carrier.get_full_name()
