class_name BadgeLibrary
extends RefCounted

const SKATER_BADGES := [
	{
		"id": "burner",
		"name": "Burner",
		"slot_type": "skill",
		"tags": ["skater", "transition"],
		"state_weights_offense": {
			"rush": {"goal": 0.03, "turnover": -0.02},
			"cycle": {"chance": 0.03},
			"turnover": {"rush": 0.05, "chance": 0.02},
			"breakout": {"rush": 0.04, "turnover": -0.02},
			"chance": {"high_danger_shot": 0.05, "shot": 0.02}
		},
		"rush_class_offense": {"1-0": 0.04, "2-1": 0.09, "3-1": 0.05, "3-2": 0.06, "2-2": -0.05, "3-3": -0.05}
	},
	{
		"id": "creator",
		"name": "Creator",
		"slot_type": "skill",
		"tags": ["skater", "playmaking"],
		"state_weights_offense": {
			"rush": {"chance": 0.05, "turnover": -0.03},
			"cycle": {"chance": 0.05, "cycle": 0.03, "turnover": -0.02},
			"chance": {"high_danger_shot": 0.03, "shot": 0.04, "cycle": 0.04},
			"shot": {"goal": 0.03, "rebound": 0.02},
			"high_danger_shot": {"goal": 0.04, "rebound": 0.03},
			"turnover": {"rush": 0.03, "cycle": 0.04},
			"breakout": {"rush": 0.04, "cycle": 0.03, "turnover": -0.03}
		},
		"rush_class_offense": {"2-0": 0.05, "2-1": 0.08, "3-0": 0.03, "3-2": 0.08}
	},
	{
		"id": "sniper",
		"name": "Sniper",
		"slot_type": "skill",
		"tags": ["skater", "finishing"],
		"state_weights_offense": {
			"rush": {"goal": 0.06, "chance": 0.04},
			"chance": {"high_danger_shot": 0.04, "shot": 0.06},
			"shot": {"goal": 0.08},
			"high_danger_shot": {"goal": 0.10},
			"cycle": {"shot": 0.02}
		}
	},
	{
		"id": "power_driver",
		"name": "Bulldozer",
		"slot_type": "tendency",
		"tags": ["skater", "pressure"],
		"state_weights_offense": {
			"cycle": {"shot": 0.02, "loose_puck": 0.02},
			"chance": {"high_danger_shot": 0.04, "shot": 0.02},
			"high_danger_shot": {"goal": 0.04, "rebound": 0.02},
			"rush": {"chance": 0.02}
		},
		"rush_class_offense": {"1-1": 0.03, "2-1": 0.05, "3-2": 0.03}
	},
	{
		"id": "quick_hands",
		"name": "Quick Hands",
		"slot_type": "skill",
		"tags": ["skater", "finishing"],
		"state_weights_offense": {
			"rush": {"goal": 0.03, "loose_puck": -0.02},
			"cycle": {"shot": 0.03, "chance": 0.03},
			"chance": {"high_danger_shot": 0.05, "shot": 0.03, "cycle": 0.02},
			"shot": {"goal": 0.05},
			"high_danger_shot": {"goal": 0.07},
			"turnover": {"chance": 0.04}
		},
		"rush_class_offense": {"1-0": 0.03, "2-1": 0.06, "3-1": 0.04}
	},
	{
		"id": "closer",
		"name": "Closer",
		"slot_type": "tendency",
		"tags": ["skater", "finishing"],
		"state_weights_offense": {
			"rush": {"goal": 0.05},
			"cycle": {"shot": 0.04},
			"chance": {"high_danger_shot": 0.04, "shot": 0.04},
			"shot": {"goal": 0.06},
			"high_danger_shot": {"goal": 0.08}
		}
	},
	{
		"id": "two_way_brain",
		"name": "Two-Way Brain",
		"slot_type": "skill",
		"tags": ["skater", "defense"],
		"state_weights_offense": {
			"turnover": {"breakout": 0.04, "rush": 0.02}
		},
		"state_weights_defense": {
			"rush": {"goal": -0.02, "cycle": 0.03},
			"cycle": {"goal": -0.02, "breakout": 0.03},
			"chance": {"high_danger_shot": -0.03, "shot": -0.02, "cycle": 0.02},
			"shot": {"goal": -0.03, "save": 0.03},
			"high_danger_shot": {"goal": -0.04, "save": 0.02}
		},
		"rush_class_defense": {"1-1": 0.05, "2-2": 0.06, "3-3": 0.06, "2-1": -0.04}
	},
	{
		"id": "disruptor",
		"name": "Disruptor",
		"slot_type": "skill",
		"tags": ["skater", "defense"],
		"state_weights_defense": {
			"rush": {"goal": -0.03, "loose_puck": 0.03, "turnover": 0.03},
			"cycle": {"chance": -0.03, "loose_puck": 0.03, "turnover": 0.03},
			"chance": {"high_danger_shot": -0.04, "shot": -0.03, "breakout": 0.04},
			"shot": {"goal": -0.05, "save": 0.04, "rebound": -0.02},
			"high_danger_shot": {"goal": -0.06, "save": 0.04, "rebound": -0.03},
			"turnover": {"breakout": 0.04, "rush": -0.03}
		},
		"rush_class_defense": {"1-2": 0.05, "2-2": 0.08, "3-3": 0.07, "2-1": -0.05, "3-2": -0.04}
	},
	{
		"id": "anchor",
		"name": "Anchor",
		"slot_type": "tendency",
		"tags": ["skater", "defense"],
		"state_weights_offense": {
			"turnover": {"breakout": 0.04}
		},
		"state_weights_defense": {
			"rush": {"goal": -0.04, "turnover": 0.04},
			"cycle": {"goal": -0.03, "breakout": 0.04, "turnover": 0.03},
			"chance": {"high_danger_shot": -0.05, "shot": -0.04, "breakout": 0.05},
			"shot": {"goal": -0.06, "save": 0.05, "rebound": -0.03},
			"high_danger_shot": {"goal": -0.07, "save": 0.06, "rebound": -0.04},
			"turnover": {"breakout": 0.03, "chance": -0.03}
		},
		"rush_class_defense": {"1-2": 0.07, "2-2": 0.08, "3-3": 0.08, "2-1": -0.05, "3-1": -0.05}
	},
	{
		"id": "transition_operator",
		"name": "Transition Operator",
		"slot_type": "skill",
		"tags": ["skater", "transition"],
		"state_weights_offense": {
			"breakout": {"rush": 0.06, "cycle": 0.02, "turnover": -0.03},
			"turnover": {"rush": 0.04, "breakout": 0.03},
			"chance": {"shot": 0.03}
		},
		"rush_class_offense": {"2-0": 0.04, "2-1": 0.05, "3-2": 0.05}
	},
	{
		"id": "support_engine",
		"name": "Support Engine",
		"slot_type": "tendency",
		"tags": ["skater", "support"],
		"state_weights_offense": {
			"breakout": {"cycle": 0.03, "loose_puck": -0.02},
			"cycle": {"cycle": 0.04, "chance": 0.02, "turnover": -0.02},
			"turnover": {"cycle": 0.03, "breakout": 0.02}
		}
	},
	{
		"id": "net_driver",
		"name": "Net Driver",
		"slot_type": "tendency",
		"tags": ["skater", "pressure"],
		"state_weights_offense": {
			"cycle": {"shot": 0.03, "chance": 0.03},
			"chance": {"high_danger_shot": 0.06, "shot": 0.03},
			"shot": {"goal": 0.04, "rebound": 0.02},
			"high_danger_shot": {"goal": 0.07, "rebound": 0.03},
			"rush": {"chance": 0.03}
		}
	},
	{
		"id": "gap_control",
		"name": "Gap Control",
		"slot_type": "skill",
		"tags": ["skater", "defense"],
		"state_weights_defense": {
			"rush": {"goal": -0.04, "turnover": 0.03},
			"turnover": {"breakout": 0.03, "rush": -0.03},
			"shot": {"goal": -0.03, "save": 0.03},
			"high_danger_shot": {"goal": -0.04, "save": 0.04}
		},
		"rush_class_defense": {"1-1": 0.04, "1-2": 0.04, "2-2": 0.05, "3-3": 0.05, "2-1": -0.04}
	},
	{
		"id": "board_battler",
		"name": "Board Battler",
		"slot_type": "tendency",
		"tags": ["skater", "pressure"],
		"state_weights_offense": {
			"cycle": {"cycle": 0.03, "loose_puck": -0.02},
			"breakout": {"loose_puck": -0.02}
		},
		"state_weights_defense": {
			"cycle": {"loose_puck": 0.03, "turnover": 0.02}
		}
	},
	{
		"id": "shot_disruptor",
		"name": "Shot Disruptor",
		"slot_type": "skill",
		"tags": ["skater", "defense"],
		"state_weights_defense": {
			"rush": {"goal": -0.03, "chance": -0.02},
			"chance": {"high_danger_shot": -0.05, "shot": -0.03, "breakout": 0.03},
			"shot": {"goal": -0.07, "save": 0.06, "rebound": -0.03},
			"high_danger_shot": {"goal": -0.09, "save": 0.08, "rebound": -0.04},
			"cycle": {"shot": -0.02}
		}
	}
]

## Fighter badges (read by QuickSim's fights, not by the play-by-play ratings).
const FIGHTER_BADGES := [
	{"id": "heavyweight", "name": "Heavyweight", "slot_type": "skill", "tags": ["skater", "fight"],
		"desc": "Wins most of his fights, and is more willing to have them."},
	{"id": "spark_plug", "name": "Spark Plug", "slot_type": "tendency", "tags": ["skater", "fight"],
		"desc": "Winning a fight fires up his whole bench (a bigger push for the rest of the period)."}
]

const GOALIE_BADGES := [
	{"id": "puck_reader", "name": "Puck Reader", "slot_type": "skill", "tags": ["goalie"]},
	{"id": "big_save", "name": "Big Save", "slot_type": "skill", "tags": ["goalie"]},
	{"id": "scrambler", "name": "Scrambler", "slot_type": "tendency", "tags": ["goalie"]}
]

## Which core stats a badge grows out of. A player learns a badge more easily
## (and more often) when these stats are high.
const BADGE_STAT_AFFINITY := {
	"burner": {"speed": 1.0},
	"creator": {"creativity": 0.6, "awareness": 0.4},
	"sniper": {"hand_eye": 1.0},
	"power_driver": {"strength": 0.7, "compete": 0.3},
	"quick_hands": {"hand_eye": 0.6, "creativity": 0.4},
	"closer": {"hand_eye": 0.5, "compete": 0.5},
	"two_way_brain": {"awareness": 0.7, "compete": 0.3},
	"disruptor": {"awareness": 0.5, "speed": 0.5},
	"anchor": {"strength": 0.6, "awareness": 0.4},
	"transition_operator": {"speed": 0.5, "creativity": 0.5},
	"support_engine": {"awareness": 0.5, "compete": 0.5},
	"net_driver": {"strength": 0.6, "compete": 0.4},
	"gap_control": {"awareness": 0.6, "speed": 0.4},
	"board_battler": {"strength": 0.5, "compete": 0.5},
	"shot_disruptor": {"compete": 0.6, "awareness": 0.4},
	"puck_reader": {"awareness": 0.7, "hand_eye": 0.3},
	"big_save": {"hand_eye": 0.7, "speed": 0.3},
	"scrambler": {"compete": 0.6, "speed": 0.4},
	"heavyweight": {"strength": 0.8, "compete": 0.2},
	"spark_plug": {"compete": 0.7, "strength": 0.3}
}

## Badges each camp type teaches. Camps pick from these far more often.
const CAMP_BADGE_FOCUS := {
	"Strength": ["power_driver", "board_battler", "net_driver", "anchor", "heavyweight"],
	"Skills": ["creator", "quick_hands", "transition_operator", "support_engine"],
	"Skating": ["burner", "transition_operator", "gap_control", "disruptor"],
	"Shooting": ["sniper", "quick_hands", "closer", "net_driver"],
	"Defense": ["two_way_brain", "disruptor", "anchor", "gap_control", "shot_disruptor"],
	"Goaltending": ["puck_reader", "big_save", "scrambler"]
}

## Three-letter codes for compact lists ("SNP+" = Sniper level 2).
const BADGE_SHORT := {
	"burner": "BRN", "creator": "CRT", "sniper": "SNP", "power_driver": "BDZ", "quick_hands": "QHN",
	"closer": "CLS", "two_way_brain": "2WY", "disruptor": "DSR", "anchor": "ANC",
	"transition_operator": "TRN", "support_engine": "SUP", "net_driver": "NET", "gap_control": "GAP",
	"board_battler": "BRD", "shot_disruptor": "SHB", "puck_reader": "PRD", "big_save": "BIG", "scrambler": "SCR",
	"heavyweight": "HVY", "spark_plug": "SPK"
}

## Badges go up to level 3 (bronze, silver, gold).
const MAX_LEVEL := 3
const LEVEL_NAMES := ["", "Bronze", "Silver", "Gold"]


## How strong a badge is at a level: 1.0, 1.6, 2.2 (0 without it).
static func level_power(level: int) -> float:
	return 0.0 if level <= 0 else 1.0 + 0.6 * float(level - 1)


## "SNP++ BDZ+ BRN": the player's badges, highest level first ("+" per level above 1).
static func shorthand(player) -> String:
	var by_level := [[], [], [], []]
	for badge_id in player.badge_levels.keys():
		var level := clampi(int(player.badge_levels[badge_id]), 0, MAX_LEVEL)
		if level <= 0:
			continue
		var code := String(BADGE_SHORT.get(String(badge_id), String(badge_id).substr(0, 3).to_upper()))
		(by_level[level] as Array).append(code + "+".repeat(level - 1))
	var out: Array = []
	for level in range(MAX_LEVEL, 0, -1):
		var codes: Array = by_level[level]
		codes.sort()
		out.append_array(codes)
	return " ".join(PackedStringArray(out))

## A short read of a player's badges: the best few by level, e.g. "Sniper II · Net Driver · +2 more".
static func synopsis(player, count: int = 3) -> String:
	var names := {}
	for d in all_badges():
		names[String(d[0])] = String(d[1])
	var list: Array = []
	for badge_id in player.badge_levels.keys():
		var level := int(player.badge_levels[badge_id])
		if level > 0:
			list.append([level, String(names.get(String(badge_id), String(badge_id)))])
	list.sort_custom(func(a, b) -> bool: return int(a[0]) > int(b[0]) if int(a[0]) != int(b[0]) else String(a[1]) < String(b[1]))
	var parts: Array = []
	for i in range(mini(count, list.size())):
		parts.append(String(list[i][1]) + ["", "", " II", " III"][clampi(int(list[i][0]), 0, 3)])
	if list.size() > count:
		parts.append("+%d more" % (list.size() - count))
	return " · ".join(PackedStringArray(parts))


## [id, name] for every badge, skaters then goalies (for sort menus).
static func all_badges() -> Array:
	var out: Array = []
	for d in SKATER_BADGES + FIGHTER_BADGES + GOALIE_BADGES:
		out.append([String(d["id"]), String(d["name"])])
	return out

const FACEOFF_ROLL_BONUSES := {
	"creator": 2.6,
	"quick_hands": 2.0,
	"two_way_brain": 1.0
}

const LOOSE_PUCK_ROLL_BONUSES := {
	"burner": 3.2,
	"board_battler": 3.0,
	"two_way_brain": 2.2,
	"disruptor": 2.2,
	"gap_control": 1.8,
	"power_driver": 1.6,
	"transition_operator": 1.4,
	"quick_hands": 1.2
}

const SHOT_ATTACK_BONUSES := {
	"creator": {"shot": 2.8, "high_danger_shot": 4.2},
	"sniper": {"shot": 6.5, "high_danger_shot": 8.5},
	"closer": {"shot": 5.4, "high_danger_shot": 7.0},
	"quick_hands": {"shot": 5.6, "high_danger_shot": 7.6},
	"net_driver": {"shot": 3.0, "high_danger_shot": 6.8},
	"power_driver": {"shot": 2.8, "high_danger_shot": 5.8},
	"burner": {"shot": 2.6, "high_danger_shot": 5.2}
}

const GOALIE_SUPPORT_BONUSES := {
	"shot_disruptor": {"shot": 1.0, "high_danger_shot": 1.0},
	"anchor": {"shot": 0.8, "high_danger_shot": 0.8},
	"disruptor": {"shot": 0.6, "high_danger_shot": 0.6},
	"gap_control": {"shot": 0.5, "high_danger_shot": 0.25}
}

const GOAL_SCORER_BONUSES := {
	"sniper": {"default": 1.35},
	"closer": {"default": 1.10},
	"quick_hands": {"default": 0.70},
	"net_driver": {"default": 0.30, "cycle": 0.85, "chance": 0.85, "shot": 0.85, "high_danger_shot": 0.85},
	"power_driver": {"default": 0.25, "cycle": 0.60, "chance": 0.60, "shot": 0.60, "high_danger_shot": 0.60},
	"creator": {"default": 0.30},
	"burner": {"default": 0.15, "rush": 0.45, "high_danger_shot": 0.45}
}

const GOALIE_CONTEST_BONUSES := {
	"puck_reader": {"shot": 3.5, "high_danger_shot": 5.0},
	"big_save": {"shot": 4.5, "high_danger_shot": 6.0},
	"scrambler": {"shot": 3.0, "high_danger_shot": 4.5}
}

func get_definitions_for_player(player) -> Array:
	return GOALIE_BADGES if player.position == "G" else SKATER_BADGES + FIGHTER_BADGES

func build_visible_badges(player) -> Array[Dictionary]:
	var badges: Array[Dictionary] = []
	for definition in get_definitions_for_player(player):
		var badge_id: String = String(definition["id"])
		var level: int = int(player.badge_levels.get(badge_id, 0))
		if level >= 1:
			badges.append({"name": definition["name"], "level": level})
	return badges

func roll_initial_badges(player, rng: RandomNumberGenerator) -> Dictionary:
	var levels := {}
	player.badge_slot_types = {}
	_roll_initial_badges_for_slot_type(player, rng, levels, "skill", player.skill_badge_slots)
	_roll_initial_badges_for_slot_type(player, rng, levels, "tendency", player.tendency_badge_slots)
	return levels

## Weighted average (20-99) of the stats a badge grows out of.
func badge_readiness(player, badge_id: String) -> float:
	var affinity: Dictionary = BADGE_STAT_AFFINITY.get(badge_id, {})
	if affinity.is_empty():
		return 50.0
	var total := 0.0
	var weight_sum := 0.0
	for stat_name in affinity.keys():
		var w := float(affinity[stat_name])
		total += player.get_attribute(String(stat_name), 50.0) * w
		weight_sum += w
	return total / maxf(weight_sum, 0.001)

## One attempt to learn a new badge or level an existing one up.
## focus_ids (e.g. a camp's badges) are strongly preferred when given.
## Returns the badge id that changed, or "" if nothing happened.
func progress_random_badge(player, rng: RandomNumberGenerator, growth_signal: float, environment: Dictionary, focus_ids: Array = []) -> String:
	var defs := get_definitions_for_player(player)
	if defs.is_empty():
		return ""

	var weighted := {}
	for definition in defs:
		var w := _development_weight(player, definition, growth_signal, environment)
		if not focus_ids.is_empty():
			w *= 4.0 if focus_ids.has(String(definition["id"])) else 0.35
		weighted[String(definition["id"])] = w

	var chosen_id := _weighted_choice(weighted, rng)
	if chosen_id == "":
		return ""

	var definition := _find_definition_by_id(player, chosen_id)
	if definition.is_empty():
		return ""

	var current_level: int = int(player.badge_levels.get(chosen_id, 0))
	if current_level >= MAX_LEVEL:
		return ""
	if current_level == 0:
		var slot_type := String(definition.get("slot_type", "skill"))
		var slot_capacity := _badge_slot_capacity(player, slot_type)
		if player.get_filled_badge_slots(slot_type) >= slot_capacity:
			return ""

	var camp_quality := float(environment.get("camp_quality", 0.5))
	var coaching_quality := float(environment.get("coaching_quality", 0.5))
	var big_game_result := float(environment.get("big_game_result", 0.0))
	var tournament_prestige := float(environment.get("tournament_prestige", 0.0))
	var upgrade_chance := 0.01
	upgrade_chance += camp_quality * 0.10
	upgrade_chance += coaching_quality * 0.08
	upgrade_chance += maxf(big_game_result, 0.0) * 0.12
	upgrade_chance += maxf(tournament_prestige, 0.0) * 0.06
	upgrade_chance += maxf(growth_signal, 0.0) * 0.004
	upgrade_chance += float(player.trait_axis("work_ethic")) * 0.03
	if current_level == 1:
		upgrade_chance *= 0.40
	elif current_level == 2:
		# Gold is rare.
		upgrade_chance *= 0.18
	# Stats behind the badge: weak foundations make it hard, strong ones easy.
	var readiness := badge_readiness(player, chosen_id)
	upgrade_chance *= lerpf(0.35, 1.6, clampf((readiness - 35.0) / 50.0, 0.0, 1.0))
	upgrade_chance *= maxf(0.1, 1.0 + CharacterTraits.effect(player, "badge_learn"))

	if rng.randf() < upgrade_chance:
		player.badge_levels[chosen_id] = current_level + 1
		player.badge_slot_types[chosen_id] = String(definition.get("slot_type", "skill"))
		return chosen_id
	return ""

## The monthly roll hit: a completely random badge the player can still take,
## a new one (if he has a free slot of its type) or a level 2 of one he has.
## Only rule beyond slots: a Gentleman never picks up a fighter badge.
## (Camps are the deliberate way to build a player: they lean toward their focus.)
func gain_badge(player, rng: RandomNumberGenerator) -> String:
	var options: Array = []
	for definition in get_definitions_for_player(player):
		var id := String(definition["id"])
		var level := int(player.badge_levels.get(id, 0))
		if level >= MAX_LEVEL:
			continue
		# Silver to gold is the hard step: only one roll in three even considers it.
		if level == 2 and rng.randf() > 0.33:
			continue
		var slot := String(definition.get("slot_type", "skill"))
		if level == 0 and player.get_filled_badge_slots(slot) >= _badge_slot_capacity(player, slot):
			continue
		if (definition.get("tags", []) as Array).has("fight") and player.has_character_trait("gentleman"):
			continue
		options.append(definition)
	if options.is_empty():
		return ""
	var definition: Dictionary = options[rng.randi_range(0, options.size() - 1)]
	var chosen := String(definition["id"])
	player.badge_levels[chosen] = int(player.badge_levels.get(chosen, 0)) + 1
	player.badge_slot_types[chosen] = String(definition.get("slot_type", "skill"))
	return chosen


## Badge levels held in total (a level-2 badge counts 2).
static func badge_points(player) -> int:
	var total := 0
	for id in player.badge_levels.keys():
		total += int(player.badge_levels[id])
	return total


func apply_state_weight_modifiers(player, state_id: String, weights: Dictionary, attacking: bool) -> void:
	for definition in get_definitions_for_player(player):
		var badge_id := String(definition["id"])
		var level: int = int(player.badge_levels.get(badge_id, 0))
		if level <= 0:
			continue
		var modifier_group: Dictionary = definition.get("state_weights_offense", {}) if attacking else definition.get("state_weights_defense", {})
		var state_modifiers: Dictionary = modifier_group.get(state_id, {})
		var scale := _tier_multiplier(level) * _condition(player)
		for key in state_modifiers.keys():
			_apply_weight_multiplier(weights, String(key), float(state_modifiers[key]) * scale)

func apply_rush_class_weight_modifiers(player, weights: Dictionary, attacking: bool) -> void:
	for definition in get_definitions_for_player(player):
		var badge_id := String(definition["id"])
		var level: int = int(player.badge_levels.get(badge_id, 0))
		if level <= 0:
			continue
		var modifier_group: Dictionary = definition.get("rush_class_offense", {}) if attacking else definition.get("rush_class_defense", {})
		var scale := _tier_multiplier(level) * _condition(player)
		for key in modifier_group.keys():
			_apply_weight_multiplier(weights, String(key), float(modifier_group[key]) * scale)

func get_action_bias(_player, _action: String) -> float:
	return 0.0

func get_offense_bonus(_player, _action: String) -> float:
	return 0.0

func get_defense_bonus(_player, _action: String) -> float:
	return 0.0

func get_goalie_bonus(player) -> float:
	var total := 0.0
	for definition in GOALIE_BADGES:
		var level: int = int(player.badge_levels.get(String(definition["id"]), 0))
		if level <= 0:
			continue
		match String(definition["id"]):
			"puck_reader":
				total += 5.0 * _tier_multiplier(level)
			"big_save":
				total += 6.0 * _tier_multiplier(level)
			"scrambler":
				total += 4.0 * _tier_multiplier(level)
	return total

func get_goalie_contest_bonus(player, shot_state: String) -> float:
	return _scaled_bonus_by_state(player, GOALIE_CONTEST_BONUSES, shot_state) + _fatigue_penalty(player)

func get_faceoff_roll_bonus(player) -> float:
	return _scaled_flat_bonus(player, FACEOFF_ROLL_BONUSES) + _fatigue_penalty(player)

func get_loose_puck_roll_bonus(player) -> float:
	return _scaled_flat_bonus(player, LOOSE_PUCK_ROLL_BONUSES) + _fatigue_penalty(player)

func get_shot_attack_bonus(player, shot_state: String) -> float:
	return _scaled_bonus_by_state(player, SHOT_ATTACK_BONUSES, shot_state) + _fatigue_penalty(player)

func get_goalie_support_bonus(player, shot_state: String) -> float:
	return _scaled_bonus_by_state(player, GOALIE_SUPPORT_BONUSES, shot_state)

func get_goal_scorer_bonus(player, goal_state: String) -> float:
	return _scaled_bonus_by_state(player, GOAL_SCORER_BONUSES, goal_state)

func get_level_scale(level: int) -> float:
	return _tier_multiplier(level)

func _roll_initial_badges_for_slot_type(player, rng: RandomNumberGenerator, levels: Dictionary, slot_type: String, slot_count: int) -> void:
	if slot_count <= 0:
		return
	var candidates: Array = []
	var filled := 0
	for definition in get_definitions_for_player(player):
		if String(definition.get("slot_type", "")) == slot_type:
			candidates.append(definition)
	candidates = _shuffled_definitions(candidates, rng)
	for definition in candidates:
		if filled >= slot_count:
			break
		var chance := _starting_badge_chance(player, definition)
		var roll := rng.randf()
		var badge_id := String(definition["id"])
		if roll < chance * 0.03:
			levels[badge_id] = 2
			player.badge_slot_types[badge_id] = slot_type
			filled += 1
		elif roll < chance:
			levels[badge_id] = 1
			player.badge_slot_types[badge_id] = slot_type
			filled += 1

func _starting_badge_chance(player, definition: Dictionary) -> float:
	var base := 0.020
	var badge_id := String(definition["id"])
	var work_ethic := float(player.trait_axis("work_ethic"))
	var leadership := float(player.trait_axis("leadership"))
	var composure := float(player.trait_axis("composure"))
	var greed := float(player.trait_axis("greed"))
	if player.position in ["LD", "RD"] and badge_id in ["two_way_brain", "disruptor", "anchor", "gap_control", "shot_disruptor"]:
		base += 0.025
	if player.position in ["C", "LW", "RW"] and badge_id in ["creator", "sniper", "burner", "quick_hands", "net_driver", "support_engine"]:
		base += 0.025
	if badge_id in ["transition_operator", "support_engine"] and work_ethic >= 0.65:
		base += 0.015
	if badge_id in ["anchor", "two_way_brain", "gap_control"] and leadership >= 0.60:
		base += 0.010
	if badge_id in ["sniper", "closer", "quick_hands"] and composure >= 0.60:
		base += 0.012
	if badge_id in ["sniper", "closer"] and greed >= 0.48:
		base += 0.010
	# Fighter badges: mostly enforcers and agitators.
	if badge_id in ["heavyweight", "spark_plug"]:
		base = 0.004
		if player.has_character_trait("enforcer"):
			base += 0.12
		if player.has_character_trait("agitator") and badge_id == "spark_plug":
			base += 0.05
		if player.has_character_trait("gentleman"):
			base = 0.0
	return base

func _development_weight(player, definition: Dictionary, growth_signal: float, environment: Dictionary) -> float:
	var badge_id := String(definition["id"])
	var weight := 1.0 + maxf(growth_signal, 0.0) * 0.25
	weight += float(environment.get("coaching_quality", 0.5)) * 0.6
	weight += float(player.trait_axis("work_ethic")) * 0.5
	if badge_id in ["anchor", "two_way_brain", "gap_control"] and float(player.trait_axis("leadership")) >= 0.60:
		weight += 0.45
	if badge_id in ["sniper", "closer", "quick_hands"] and float(player.trait_axis("composure")) >= 0.60:
		weight += 0.35
	# Badges follow the player's strengths...
	var readiness := badge_readiness(player, badge_id)
	weight *= lerpf(0.3, 2.0, clampf((readiness - 30.0) / 55.0, 0.0, 1.0))
	# ...and his position.
	var tags: Array = definition.get("tags", [])
	if tags.has("fight"):
		if player.has_character_trait("gentleman"):
			return 0.0
		if not (player.has_character_trait("enforcer") or player.has_character_trait("agitator") or player.has_character_trait("hot_headed")):
			weight *= 0.15
	if player.position in ["LD", "RD"] and tags.has("finishing"):
		weight *= 0.5
	elif player.position in ["C", "LW", "RW"] and tags.has("defense"):
		weight *= 0.6
	return weight

func _badge_slot_capacity(player, slot_type: String) -> int:
	return player.skill_badge_slots if slot_type == "skill" else player.tendency_badge_slots

func _find_definition_by_id(player, badge_id: String) -> Dictionary:
	for definition in get_definitions_for_player(player):
		if String(definition["id"]) == badge_id:
			return definition
	return {}

func _shuffled_definitions(definitions: Array, rng: RandomNumberGenerator) -> Array:
	var shuffled := definitions.duplicate(true)
	for i in range(shuffled.size() - 1, 0, -1):
		var swap_index := rng.randi_range(0, i)
		var temp = shuffled[i]
		shuffled[i] = shuffled[swap_index]
		shuffled[swap_index] = temp
	return shuffled

func _tier_multiplier(level: int) -> float:
	return maxf(1.0, level_power(level))

## In-game condition (1.0 = fresh). Tired players' badges work less well.
func _condition(player) -> float:
	if player == null:
		return 1.0
	return clampf(float(player.match_effectiveness), 0.5, 1.0)

## Tired players also lose a little on head-to-head rolls (about -6 when exhausted).
func _fatigue_penalty(player) -> float:
	return (_condition(player) - 1.0) * 24.0

func _scaled_flat_bonus(player, bonus_table: Dictionary) -> float:
	if player == null:
		return 0.0
	var total := 0.0
	for badge_id in bonus_table.keys():
		var level: int = int(player.badge_levels.get(String(badge_id), 0))
		if level <= 0:
			continue
		total += float(bonus_table[badge_id]) * _tier_multiplier(level)
	return total * _condition(player)

func _scaled_bonus_by_state(player, bonus_table: Dictionary, state_key: String) -> float:
	if player == null:
		return 0.0
	var total := 0.0
	for badge_id in bonus_table.keys():
		var level: int = int(player.badge_levels.get(String(badge_id), 0))
		if level <= 0:
			continue
		var state_values: Dictionary = bonus_table[badge_id]
		var value: float = float(state_values.get(state_key, state_values.get("default", 0.0)))
		total += value * _tier_multiplier(level)
	return total * _condition(player)

func _apply_weight_multiplier(weights: Dictionary, key: String, modifier: float) -> void:
	var current := float(weights.get(key, 0.0))
	if current <= 0.0:
		return
	var factor := maxf(0.05, 1.0 + modifier)
	weights[key] = maxf(0.01, current * factor)

func _weighted_choice(weights: Dictionary, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for key in weights.keys():
		total += float(weights[key])
	if total <= 0.0:
		return ""

	var roll := rng.randf_range(0.0, total)
	var running := 0.0
	for key in weights.keys():
		running += float(weights[key])
		if roll <= running:
			return String(key)
	return String(weights.keys()[0])
