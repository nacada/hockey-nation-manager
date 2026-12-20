class_name DevelopmentEngine
extends RefCounted
## Natural year-over-year development: age, personality and character traits.
## There is no hidden potential. Camps (CampSimulator) are where the national
## program shapes a player; this is what happens to him on his own.

const BadgeLibraryScript = preload("res://scripts/sim/badge_library.gd")

## Stats age differently: legs go first, hands later, the hockey brain last.
const STAT_GROUPS := {
	"speed": "physical",
	"strength": "physical",
	"hand_eye": "skill",
	"creativity": "skill",
	"awareness": "mental",
	"compete": "mental"
}

## [max_age, yearly change] per group, checked in order. Last entry covers everyone older.
const AGE_CURVES := {
	"physical": [[17, 2.2], [20, 1.6], [23, 0.8], [26, 0.2], [29, -0.4], [32, -1.2], [99, -2.2]],
	"skill": [[17, 1.8], [20, 1.5], [23, 1.0], [27, 0.4], [30, 0.0], [33, -0.6], [99, -1.4]],
	"mental": [[17, 1.0], [20, 1.2], [23, 1.2], [27, 0.9], [31, 0.4], [34, 0.0], [99, -0.6]]
}

## In-season development from playing in a league, applied once per season month.
## growth: how much a league develops players; coaching: typical coaching level.
const LEAGUE_DEVELOPMENT := {
	"junior": {"growth": 1.00, "coaching": 0.65},
	"college": {"growth": 0.90, "coaching": 0.70},
	"pro": {"growth": 0.75, "coaching": 0.60},
	"amateur": {"growth": 0.45, "coaching": 0.35},
	"beer_league": {"growth": 0.15, "coaching": 0.10}
}
const SEASON_MONTHS := [10, 11, 12, 1, 2, 3, 4]
## The spreads and averages for growth live in PlayerTuning.

## Yearly chance to pick up a new character trait (if under the cap).
const TRAIT_GAIN_CHANCE_YOUNG := 0.10
const TRAIT_GAIN_CHANCE_OLD := 0.05

var _rng := RandomNumberGenerator.new()
var _badge_library = BadgeLibraryScript.new()

func _init(seed_value: int = 0) -> void:
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value

## One year of natural development. environment keys (all optional, 0-1):
##   coaching_quality, competition_level, ice_time, camp_quality,
##   big_game_result, tournament_prestige
## plus record-only keys: year, league_name, team_name.
func progress_player(player, environment: Dictionary = {}) -> Dictionary:
	var competition_level := float(environment.get("competition_level", 0.5))
	var previous_ability: float = player.current_ability

	var stat_changes := _progress_attributes(player, environment)
	var growth_signal := 0.0
	for key in stat_changes.keys():
		growth_signal += float(stat_changes[key])
	# Badges are no longer rolled here: once a year each player gets a bell-curved number
	# (WorldCycleSimulator._roll_yearly_badges, PlayerTuning); camps still teach them too.
	var new_badge := ""
	# Traits are no longer gained here: every month each player has a 5% chance
	# (WorldCycleSimulator._roll_monthly_traits).
	var new_trait := ""

	player.recalculate_current_ability()
	var ability_delta: float = player.current_ability - previous_ability

	var season_stats := _simulate_season_stats(player, competition_level)
	var record := {
		"age": player.age,
		"level": player.get_current_label(),
		"change": _describe_ability_change(ability_delta),
		"ability_delta": snappedf(ability_delta, 0.1),
		"competition_level": competition_level,
		"season_stats": season_stats,
		"new_badge": new_badge,
		"new_character_trait": new_trait,
		"traits": []
	}
	for key in ["year", "league_name", "team_name"]:
		if environment.has(key):
			record[key] = environment[key]
	player.refresh_visible_traits(_badge_library.build_visible_badges(player))
	record["traits"] = player.visible_traits.duplicate(true)
	player.record_season(record)
	player.age += 1
	return record

## Yearly change for every core stat. Returns {stat: change}.
func _progress_attributes(player, environment: Dictionary) -> Dictionary:
	var work_ethic := float(player.trait_axis("work_ethic"))
	var composure := float(player.trait_axis("composure"))
	var ice_time := float(environment.get("ice_time", 0.5))
	var competition := float(environment.get("competition_level", 0.5))
	var coaching := float(environment.get("coaching_quality", 0.5))

	var peak_shift := int(round(CharacterTraits.effect(player, "peak_shift")))
	var effective_age: int = int(player.age) - peak_shift
	var growth_mult := lerpf(0.7, 1.3, work_ethic) * maxf(0.2, 1.0 + CharacterTraits.effect(player, "age_growth"))
	growth_mult *= lerpf(0.85, 1.15, ice_time) * lerpf(0.9, 1.15, (competition + coaching) / 2.0)
	var decline_mult := lerpf(1.15, 0.85, work_ethic) * lerpf(1.05, 0.95, composure)
	decline_mult *= maxf(0.2, 1.0 + CharacterTraits.effect(player, "decline"))

	var changes := {}
	for key in player.core_stats.keys():
		var stat_name := String(key)
		var base := _age_change(String(STAT_GROUPS.get(stat_name, "skill")), effective_age)
		var before: float = player.get_attribute(stat_name)
		var change := 0.0
		if base >= 0.0:
			change = base * growth_mult * maxf(0.0, 1.0 + CharacterTraits.stat_bias(player, stat_name))
			change *= CampSimulator.room_to_grow(before)
		else:
			# A trait that helps a stat grow also slows its decline a little.
			change = base * decline_mult * maxf(0.3, 1.0 - CharacterTraits.stat_bias(player, stat_name) * 0.5)
		change += _rng.randfn(0.0, PlayerTuning.AGE_NOISE_SD)
		change += float(environment.get("big_game_result", 0.0)) * 0.25
		var after := clampf(before + change, 20.0, 99.0)
		player.core_stats[stat_name] = after
		changes[stat_name] = after - before
	return changes

## League type for development. Players with no league play amateur hockey
## when young and beer league after that.
static func league_type_for(player, league: Dictionary) -> String:
	if league.is_empty():
		return "amateur" if int(player.age) <= 23 else "beer_league"
	var league_type := String(league.get("league_type", "pro"))
	return league_type if LEAGUE_DEVELOPMENT.has(league_type) else "pro"

## Coaching for a team: the league's usual level, better in stronger leagues,
## plus a fixed per-team offset so some clubs are known for developing players.
static func team_coaching(league: Dictionary, league_type: String, team_name: String) -> float:
	var profile: Dictionary = LEAGUE_DEVELOPMENT.get(league_type, LEAGUE_DEVELOPMENT["pro"])
	var coaching := float(profile["coaching"])
	coaching += league_competition(league) * 0.20 - 0.10
	var team_key := "%s|%s" % [String(league.get("league_id", league_type)), team_name]
	coaching += (float(absi(hash(team_key)) % 1000) / 1000.0 - 0.5) * 0.30
	return clampf(coaching, 0.0, 1.0)

## 0.1-1.0 from the league's seeding rank (1 = strongest).
static func league_competition(league: Dictionary) -> float:
	if league.is_empty():
		return 0.15
	var rank := int(league.get("seeding_rank", 99))
	return clampf(1.0 - float(rank - 1) / 25.0, 0.1, 1.0)

## One month of playing in a league. Returns "breakout", "slump" or "".
## ice_time: 0-1 share of minutes (top line 1.0, depth 0.4, scratched ~0.15).
## ideal: the nation's development ideal (shapes players 20 and under).
func develop_in_league_month(player, league: Dictionary, ice_time: float = 0.5, ideal: String = "") -> String:
	var league_type := league_type_for(player, league)
	var profile: Dictionary = LEAGUE_DEVELOPMENT[league_type]
	var competition := league_competition(league)
	var coaching := team_coaching(league, league_type, String(player.current_team_name))
	var work_ethic := float(player.trait_axis("work_ethic"))
	var age := int(player.age)

	# Young players grow from playing; veterans mostly don't.
	var age_factor := 0.1
	if age <= 17:
		age_factor = 1.2
	elif age <= 20:
		age_factor = 1.0
	elif age <= 23:
		age_factor = 0.8
	elif age <= 26:
		age_factor = 0.5
	elif age <= 29:
		age_factor = 0.25

	var gain := PlayerTuning.LEAGUE_MONTH_BASE_GAIN * float(profile["growth"]) * age_factor
	gain *= lerpf(0.7, 1.3, coaching) * lerpf(0.8, 1.2, competition) * lerpf(0.8, 1.2, work_ethic)
	gain *= maxf(0.2, 1.0 + CharacterTraits.effect(player, "age_growth"))
	# Minutes matter: top-line players grow, healthy scratches stall.
	gain *= lerpf(0.55, 1.25, clampf(ice_time, 0.0, 1.0))
	# Where the growth goes: the player's plan, then the nation's ideal for youth.
	var focus_stats: Dictionary = NationalProgram.focus_stats(String(player.dev_focus))
	var ideal_stats: Dictionary = NationalProgram.focus_stats(ideal) if age <= NationalProgram.YOUTH_PLAN_MAX_AGE else {}

	# This month's form: a bell curve around 1. The top end is a breakout, below zero a slump.
	var form := _rng.randfn(1.0, PlayerTuning.MONTH_FORM_SD)
	var outcome := ""
	if form >= PlayerTuning.BREAKOUT_FORM:
		outcome = "breakout"
	elif form <= PlayerTuning.SLUMP_FORM:
		outcome = "slump"

	for key in player.core_stats.keys():
		var stat_name := String(key)
		var before: float = player.get_attribute(stat_name)
		var change := gain * form * _rng.randfn(1.0, PlayerTuning.MONTH_STAT_SD)
		if change > 0.0:
			change *= CampSimulator.room_to_grow(before) * maxf(0.0, 1.0 + CharacterTraits.stat_bias(player, stat_name))
			if not focus_stats.is_empty():
				change *= (1.0 + 0.5 * float(focus_stats[stat_name])) if focus_stats.has(stat_name) else 0.85
			if ideal_stats.has(stat_name):
				change *= 1.0 + 0.3 * float(ideal_stats[stat_name])
		player.core_stats[stat_name] = clampf(before + change, 20.0, 99.0)

	# (Badges come from the monthly roll in WorldCycleSimulator, which leans toward the plan / ideal.)
	player.refresh_visible_traits(_badge_library.build_visible_badges(player))
	player.recalculate_current_ability()
	return outcome

func _age_change(group: String, age: int) -> float:
	var curve: Array = AGE_CURVES.get(group, AGE_CURVES["skill"])
	for entry in curve:
		if age <= int(entry[0]):
			return float(entry[1])
	return float(curve[curve.size() - 1][1])

func _maybe_gain_trait(player) -> String:
	if not CharacterTraits.has_personality_room(player):
		return ""
	var chance := TRAIT_GAIN_CHANCE_YOUNG if int(player.age) <= 25 else TRAIT_GAIN_CHANCE_OLD
	if _rng.randf() >= chance:
		return ""
	var trait_id := CharacterTraits.pick_weighted_trait(player, _rng)
	if trait_id != "" and CharacterTraits.try_add(player, trait_id):
		return trait_id
	return ""

func _simulate_season_stats(player, competition_level: float) -> Dictionary:
	var scale: float = clampf(player.current_ability / 100.0, 0.2, 1.2)
	var consistency_factor: float = lerp(0.75, 1.10, player.consistency)

	if player.position == "G":
		var goalie_quality: float = (
			player.get_attribute("hand_eye") * 0.36 +
			player.get_attribute("awareness") * 0.30 +
			player.get_attribute("compete") * 0.18 +
			player.get_attribute("speed") * 0.16
		) / 100.0
		goalie_quality += _badge_library.get_goalie_bonus(player) / 100.0
		var sv_pct: float = 0.860 + (goalie_quality * 0.08) + _rng.randfn(0.0, 0.006)
		sv_pct -= maxf(competition_level - 0.65, 0.0) * 0.02
		return {
			"games": _rng.randi_range(18, 54),
			"save_pct": snapped(clamp(sv_pct, 0.840, 0.950), 0.001),
			"gaa": snapped(clamp(3.9 - (scale * 1.6) + _rng.randfn(0.0, 0.25), 1.4, 4.8), 0.01)
		}

	var games := _rng.randi_range(24, 68)
	var offense_factor: float = (
		player.get_attribute("hand_eye") * 0.30 +
		player.get_attribute("creativity") * 0.25 +
		player.get_attribute("awareness") * 0.20 +
		player.get_attribute("speed") * 0.15 +
		player.get_attribute("compete") * 0.10
	) / 100.0
	offense_factor *= consistency_factor
	offense_factor *= lerp(1.08, 0.92, competition_level)

	var points := int(round(games * offense_factor * 0.82))
	var goals := int(round(points * _goal_share_for_position(player.position)))
	return {
		"games": games,
		"goals": max(goals, 0),
		"assists": max(points - goals, 0),
		"points": max(points, 0)
	}

func _describe_ability_change(delta: float) -> String:
	if delta >= 3.0:
		return "Breakthrough"
	if delta >= 1.0:
		return "Progressed"
	if delta > -1.0:
		return "Held"
	return "Slipped"

func _goal_share_for_position(position: String) -> float:
	match position:
		"C":
			return 0.42
		"LW", "RW":
			return 0.50
		"LD", "RD":
			return 0.22
		_:
			return 0.42
