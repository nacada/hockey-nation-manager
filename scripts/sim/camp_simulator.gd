class_name CampSimulator
extends RefCounted
## National program development camps. With no hidden potential, camps are the
## main way a player gets better: what you send him to decides what he becomes.
## Gains depend on camp quality, the player's age, personality and character traits.

const BadgeLibraryScript = preload("res://scripts/sim/badge_library.gd")

const CAMP_FOCUS := {
	"Strength": {"strength": 1.0, "compete": 0.35},
	"Skills": {"hand_eye": 0.8, "creativity": 0.7, "awareness": 0.3},
	"Skating": {"speed": 1.0, "awareness": 0.25, "compete": 0.2},
	"Shooting": {"hand_eye": 0.9, "awareness": 0.45, "creativity": 0.2},
	"Defense": {"awareness": 0.8, "strength": 0.4, "compete": 0.4},
	"Goaltending": {"hand_eye": 0.8, "awareness": 0.6, "speed": 0.4}
}

## Traits a great or awful camp can reveal (still capped at 4, no opposites).
const GREAT_CAMP_TRAITS := ["diligent", "quick_learner", "ambitious", "gym_rat", "rink_rat"]
const BAD_CAMP_TRAITS := ["lazy", "slow_learner", "soft", "content"]

## Invitation camps are for U18 players: 17 and younger.
const MAX_CAMP_AGE := 17

var _rng := RandomNumberGenerator.new()
var _badge_library := BadgeLibraryScript.new()

func _init(seed_value: int = 0) -> void:
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value

static func is_camp_eligible(player) -> bool:
	return int(player.age) <= MAX_CAMP_AGE

static func camp_types() -> Array:
	return CAMP_FOCUS.keys()

## context (optional): {"ideal_camp_type": camp type matching the nation's ideal}.
## A camp that matches the national ideal works 10% better, and 15% better again
## for players whose development plan matches it.
func run_camp(players: Array, camp_type: String, quality: float, context: Dictionary = {}) -> Dictionary:
	var normalized_quality := clampf(quality, 0.0, 1.0)
	var results: Array[Dictionary] = []
	var focus: Dictionary = CAMP_FOCUS.get(camp_type, CAMP_FOCUS["Skills"])

	var max_age := int(context.get("max_age", MAX_CAMP_AGE))
	for player in players:
		if int(player.age) > max_age:
			continue
		var before_stats: Dictionary = player.core_stats.duplicate(true)
		var before_badges: Array[Dictionary] = player.visible_traits.duplicate(true)
		var before_ability: float = player.current_ability
		var growth_roll: float = _build_growth_roll(player, normalized_quality)
		var alignment := _alignment(player, camp_type, context)
		var stat_changes: Array[String] = _apply_stat_growth(player, focus, normalized_quality, growth_roll, alignment)
		_run_camp_badges(player, normalized_quality, growth_roll, camp_type)
		var trait_changes := _maybe_reveal_trait(player, growth_roll)
		player.refresh_visible_traits(_badge_library.build_visible_badges(player))
		player.recalculate_current_ability()

		var badge_changes := _describe_new_badges(before_badges, player.visible_traits)
		results.append({
			"player_name": player.get_full_name(),
			"player_id": int(player.id),
			"camp_type": camp_type,
			"growth_roll": snapped(growth_roll, 0.1),
			"ability_before": snapped(before_ability, 0.1),
			"ability_after": snapped(player.current_ability, 0.1),
			"ability_delta": snapped(player.current_ability - before_ability, 0.1),
			"stat_changes": stat_changes,
			"badge_changes": badge_changes,
			"trait_changes": trait_changes,
			"summary": _build_summary(player, before_stats, before_ability, stat_changes, badge_changes, trait_changes, growth_roll)
		})

	return {
		"camp_type": camp_type,
		"quality": normalized_quality,
		"results": results
	}

func _build_growth_roll(player, quality: float) -> float:
	var work_ethic := float(player.trait_axis("work_ethic"))
	var composure := float(player.trait_axis("composure"))
	var base := 28.0
	base += quality * 42.0
	base += work_ethic * 11.0
	base += composure * 4.0
	base += CharacterTraits.effect(player, "camp_gain") * 20.0
	base += _rng.randfn(0.0, 9.0)
	return clampf(base, 1.0, 99.0)

## A town's monthly session: lighter than a national camp. Players only change if the
## session clicks for them (most months nothing happens for most kids), and a badge
## attempt comes with chance badge_chance x quality. Returns {players, improved, gain, badges}.
func run_session(players: Array, camp_type: String, quality: float, badge_chance: float = 0.25) -> Dictionary:
	var q := clampf(quality, 0.0, 1.0)
	var focus: Dictionary = CAMP_FOCUS.get(camp_type, CAMP_FOCUS["Skills"])
	var focus_ids: Array = BadgeLibraryScript.CAMP_BADGE_FOCUS.get(camp_type, [])
	var out := {"players": players.size(), "improved": 0, "gain": 0.0, "badges": 0}
	for player in players:
		var roll := _build_growth_roll(player, q)
		var grows := _growth_scale_from_roll(roll, q) > 0.0
		var badge := _rng.randf() < badge_chance * q
		if not grows and not badge:
			continue
		var before: float = player.current_ability
		var before_badges: Array[Dictionary] = player.visible_traits.duplicate(true)
		if grows:
			_apply_stat_growth(player, focus, q, roll)
		if badge:
			var environment := {"camp_quality": q, "coaching_quality": q, "big_game_result": 0.0, "tournament_prestige": 0.0}
			_badge_library.progress_random_badge(player, _rng, (roll - 40.0) / 10.0, environment, focus_ids)
		player.refresh_visible_traits(_badge_library.build_visible_badges(player))
		player.recalculate_current_ability()
		var delta: float = player.current_ability - before
		if delta > 0.05:
			out["improved"] = int(out["improved"]) + 1
			out["gain"] = float(out["gain"]) + delta
		out["badges"] = int(out["badges"]) + _describe_new_badges(before_badges, player.visible_traits).size()
	return out


## Young players soak up coaching; veterans mostly maintain.
func _age_absorption(age: int) -> float:
	if age <= 17:
		return 1.25
	if age <= 20:
		return 1.10
	if age <= 24:
		return 1.0
	if age <= 28:
		return 0.8
	if age <= 31:
		return 0.6
	return 0.4

func _alignment(player, camp_type: String, context: Dictionary) -> float:
	var bonus := 1.0
	if String(context.get("ideal_camp_type", "")) == camp_type:
		bonus += 0.10
	var dev_focus := String(player.dev_focus)
	if dev_focus != "" and String(NationalProgram.IDEALS.get(dev_focus, {}).get("camp_type", "")) == camp_type:
		bonus += 0.15
	return bonus

func _apply_stat_growth(player, focus: Dictionary, quality: float, growth_roll: float, alignment: float = 1.0) -> Array[String]:
	var changes: Array[String] = []
	var growth_scale := _growth_scale_from_roll(growth_roll, quality) * alignment
	growth_scale *= _age_absorption(int(player.age))
	growth_scale *= maxf(0.2, 1.0 + CharacterTraits.effect(player, "camp_gain"))

	for stat_name in focus.keys():
		var weight := float(focus[stat_name])
		weight *= maxf(0.0, 1.0 + CharacterTraits.stat_bias(player, String(stat_name)))
		var before: float = player.get_attribute(String(stat_name))
		var delta := growth_scale * weight * _rng.randf_range(0.8, 1.25) * room_to_grow(before)
		if delta < 0.15:
			continue
		var after := clampf(before + delta, 20.0, 99.0)
		player.core_stats[String(stat_name)] = after
		changes.append("%s +%.1f" % [String(stat_name).capitalize(), after - before])

	for stat_name in player.core_stats.keys():
		if focus.has(stat_name):
			continue
		var spillover := growth_scale * 0.10 * _rng.randf_range(0.0, 0.7)
		if spillover < 0.1:
			continue
		var before: float = player.get_attribute(String(stat_name))
		var after := clampf(before + spillover, 20.0, 99.0)
		player.core_stats[String(stat_name)] = after

	if changes.is_empty():
		changes.append("No major gains")
	return changes

## Gains shrink as a stat nears 99, so camps make players elite, not maxed.
static func room_to_grow(value: float) -> float:
	return clampf(pow(maxf(99.0 - value, 0.0) / 45.0, 1.3), 0.08, 1.0)

func _growth_scale_from_roll(growth_roll: float, quality: float) -> float:
	if growth_roll >= 78.0:
		return 2.8 + quality * 1.8
	if growth_roll >= 62.0:
		return 1.6 + quality * 1.4
	if growth_roll >= 48.0:
		return 0.8 + quality * 1.1
	if growth_roll >= 34.0:
		return 0.3 + quality * 0.8
	return 0.0

## Badge attempts lean hard toward what this camp teaches.
func _run_camp_badges(player, quality: float, growth_roll: float, camp_type: String) -> void:
	var environment := {
		"camp_quality": quality,
		"coaching_quality": quality,
		"big_game_result": 0.0,
		"tournament_prestige": 0.0
	}
	var focus_ids: Array = BadgeLibraryScript.CAMP_BADGE_FOCUS.get(camp_type, [])

	var attempts := 1
	if quality >= 0.75:
		attempts += 1
	if growth_roll >= 75.0:
		attempts += 1

	for _i in range(attempts):
		_badge_library.progress_random_badge(player, _rng, (growth_roll - 40.0) / 10.0, environment, focus_ids)

## A standout or disastrous camp can show who a player really is.
func _maybe_reveal_trait(player, growth_roll: float) -> Array[String]:
	var revealed: Array[String] = []
	var pool: Array = []
	if growth_roll >= 85.0 and _rng.randf() < 0.12:
		pool = GREAT_CAMP_TRAITS
	elif growth_roll <= 25.0 and _rng.randf() < 0.12:
		pool = BAD_CAMP_TRAITS
	if pool.is_empty():
		return revealed
	var trait_id := CharacterTraits.pick_weighted_trait(player, _rng, pool)
	if trait_id != "" and CharacterTraits.try_add(player, trait_id):
		revealed.append(String(CharacterTraits.get_definition(trait_id).get("name", trait_id)))
	return revealed

func _describe_new_badges(before_badges: Array[Dictionary], after_badges: Array[Dictionary]) -> Array[String]:
	var before_keys := {}
	for badge in before_badges:
		before_keys["%s:%d" % [badge["name"], int(badge.get("level", 1))]] = true

	var changes: Array[String] = []
	for badge in after_badges:
		var key := "%s:%d" % [badge["name"], int(badge.get("level", 1))]
		if not before_keys.has(key):
			changes.append("%s %d" % [badge["name"], int(badge.get("level", 1))])
	return changes

func _build_summary(player, _before_stats: Dictionary, before_ability: float, stat_changes: Array[String], badge_changes: Array[String], trait_changes: Array[String], growth_roll: float) -> String:
	var summary := "%s | Roll %.1f | Tier %.1f -> %.1f" % [
		player.get_full_name(),
		growth_roll,
		before_ability,
		player.current_ability
	]
	summary += " | " + ", ".join(stat_changes)
	if not badge_changes.is_empty():
		summary += " | New badges: " + ", ".join(badge_changes)
	if not trait_changes.is_empty():
		summary += " | New trait: " + ", ".join(trait_changes)
	return summary
