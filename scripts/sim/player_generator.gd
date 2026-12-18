class_name PlayerGenerator
extends RefCounted

const PlayerScript = preload("res://scripts/sim/player.gd")
const BadgeLibraryScript = preload("res://scripts/sim/badge_library.gd")

const FIRST_NAMES := [
	"Liam", "Noah", "Ethan", "Mason", "Logan", "Owen", "Lucas", "Jack",
	"William", "James", "Benjamin", "Alexander", "Samuel", "Nathan", "Cole",
	"Connor", "Ryan", "Matthew", "Dylan", "Caleb"
]

const LAST_NAMES := [
	"Smith", "Johnson", "Dubois", "Roy", "Miller", "Anderson", "Wilson", "Taylor",
	"Brown", "Clark", "Martin", "Young", "White", "Lee", "Walker", "Hall",
	"Campbell", "Parker", "Bennett", "Murphy"
]

const NATION_PROFILES := {
	"Canada": {"goalie_bias": 2.0, "program_quality": 0.82},
	"United States": {"goalie_bias": 1.0, "program_quality": 0.78},
	"Sweden": {"goalie_bias": 1.5, "program_quality": 0.77},
	"Finland": {"goalie_bias": 3.0, "program_quality": 0.76},
	"Czechia": {"goalie_bias": 1.0, "program_quality": 0.72}
}

var _rng := RandomNumberGenerator.new()
var _next_id := 1
var _badge_library := BadgeLibraryScript.new()

func _init(seed_value: int = 0) -> void:
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value

func generate_player(nation: String, age: int = 15):
	var player = PlayerScript.new()
	player.id = _next_id
	_next_id += 1

	var nation_profile: Dictionary = NATION_PROFILES.get(nation, {"skill_bias": 0.0, "size_bias": 0.0, "goalie_bias": 0.0})
	_name_player(player, nation)
	player.nation = nation
	player.age = age
	player.birth_year = Time.get_datetime_dict_from_system()["year"] - age
	player.position = _roll_position(float(nation_profile["goalie_bias"]))
	return _finalize_player(player, nation_profile)

func generate_player_for_position(nation: String, position: String, age: int = 15):
	var player = PlayerScript.new()
	player.id = _next_id
	_next_id += 1

	var nation_profile: Dictionary = NATION_PROFILES.get(nation, {"skill_bias": 0.0, "size_bias": 0.0, "goalie_bias": 0.0})
	_name_player(player, nation)
	player.nation = nation
	player.age = age
	player.birth_year = Time.get_datetime_dict_from_system()["year"] - age
	player.position = position
	return _finalize_player(player, nation_profile)

## A name from the nation's own names file (data/names), or the generic lists.
func _name_player(player, nation: String) -> void:
	var picked := NameBank.pick(nation, _rng)
	if picked.size() == 2:
		player.first_name = String(picked[0])
		player.last_name = String(picked[1])
		return
	player.first_name = FIRST_NAMES[_rng.randi_range(0, FIRST_NAMES.size() - 1)]
	player.last_name = LAST_NAMES[_rng.randi_range(0, LAST_NAMES.size() - 1)]

func generate_player_for_position_quality(nation: String, position: String, age: int = 15, quality: int = 50):
	var player = generate_player_for_position(nation, position, age)
	_apply_quality_profile(player, quality)
	return player

func _finalize_player(player, nation_profile: Dictionary):
	player.handedness = "L" if _rng.randf() < 0.62 else "R"
	player.personality = {}
	player.chemistry_links = []

	player.development_rate = _clampf(_rng.randfn(0.95, 0.18), 0.55, 1.35)
	player.consistency = _clampf(_rng.randfn(0.60, 0.20), 0.15, 0.98)
	# After consistency, since traits like Calm adjust it.
	CharacterTraits.roll_starting_traits(player, _rng)
	player.core_stats = _build_core_stats(player, nation_profile)
	# Traits leave a small mark from day one (a Gym Rat starts a little stronger).
	for stat_name in player.core_stats.keys():
		var bias := CharacterTraits.stat_bias(player, String(stat_name))
		if bias != 0.0:
			player.core_stats[stat_name] = clampf(float(player.core_stats[stat_name]) + bias * 6.0, 20.0, 99.0)
	_roll_badge_slot_split(player)
	player.badge_levels = _badge_library.roll_initial_badges(player, _rng)
	player.refresh_visible_traits(_badge_library.build_visible_badges(player))
	player.current_ability = _estimate_current_ability(player)
	# Face: seeded from the player's identity rather than _rng, so adding faces
	# doesn't change any other roll in an existing world seed.
	player.appearance = FaceGenerator.genome_for_key(player.get_face_key(), player.age, 1, player.nation)
	# Height, weight, hometown, and the minor hockey club he grew up in.
	player.ensure_body()
	player.ensure_youth_history()
	player.ensure_heritage()
	return player

func generate_class(nation: String, count: int, age: int = 15) -> Array:
	var players: Array = []
	for _i in range(count):
		players.append(generate_player(nation, age))
	return players

func _roll_position(goalie_bias: float) -> String:
	var roll := _rng.randf()
	var goalie_share := 0.09 + (goalie_bias * 0.005)
	if roll < goalie_share:
		return "G"
	if roll < 0.33:
		return "C"
	if roll < 0.50:
		return "LW"
	if roll < 0.67:
		return "RW"
	if roll < 0.84:
		return "LD"
	return "RD"

func _roll_personality() -> Dictionary:
	return {
		"work_ethic": _roll_hidden_personality_value(0.62, 0.18),
		"leadership": _roll_hidden_personality_value(0.50, 0.20),
		"composure": _roll_hidden_personality_value(0.56, 0.18),
		"greed": _roll_hidden_personality_value(0.34, 0.16)
	}

func get_visible_traits(player) -> Array[Dictionary]:
	return _badge_library.build_visible_badges(player)

func _build_core_stats(player, _nation_profile: Dictionary) -> Dictionary:
	var stats: Dictionary = {}
	var work_ethic := float(player.trait_axis("work_ethic"))
	var composure := float(player.trait_axis("composure"))

	if player.position == "G":
		stats["speed"] = _roll_attr(46.0, 9.0)
		stats["strength"] = _roll_attr(54.0, 8.0)
		stats["hand_eye"] = _roll_attr(53.0, 9.0)
		stats["creativity"] = _roll_attr(44.0, 8.0)
		stats["awareness"] = _roll_attr(51.0, 9.0)
		stats["compete"] = _roll_attr(42.0 + work_ethic * 25.0 + composure * 8.0, 7.0)
	else:
		stats["speed"] = _roll_attr(50.0, 9.0)
		stats["strength"] = _roll_attr(46.0, 9.0)
		stats["hand_eye"] = _roll_attr(49.0, 9.0)
		stats["creativity"] = _roll_attr(48.0, 9.0)
		stats["awareness"] = _roll_attr(47.0, 9.0)
		stats["compete"] = _roll_attr(42.0 + work_ethic * 25.0 + composure * 8.0, 7.0)

	return stats

## Every player gets 8 badge slots. Each slot is a coin flip between skill and
## tendency, keeping at least one of each so no badge type is locked out.
func _roll_badge_slot_split(player) -> void:
	var total: int = PlayerScript.BADGE_SLOTS_TOTAL
	var skill := 0
	for _i in range(total):
		if _rng.randf() < 0.5:
			skill += 1
	skill = clampi(skill, 1, total - 1)
	player.skill_badge_slots = skill
	player.tendency_badge_slots = total - skill

## The ability formula lives in Player.recalculate_current_ability().
func _estimate_current_ability(player) -> float:
	player.recalculate_current_ability()
	return float(player.current_ability)

func _apply_quality_profile(player, quality: int) -> void:
	var clamped_quality := clampi(quality, 0, 100)
	var q := float(clamped_quality) / 100.0
	player.debug_quality = clamped_quality

	if clamped_quality == 100:
		for stat_name in player.core_stats.keys():
			player.core_stats[stat_name] = 99.0
		player.badge_levels = _build_max_quality_badges(player)
		player.refresh_visible_traits(_badge_library.build_visible_badges(player))
		player.current_ability = _estimate_current_ability(player)
		return

	for stat_name in player.core_stats.keys():
		var rolled := float(player.core_stats[stat_name])
		var target: float = lerp(20.0, 92.0, q)
		var individuality: float = (rolled - 59.5) * 0.35
		var scaled: float = target + individuality
		player.core_stats[stat_name] = clampf(scaled, 20.0, 99.0)

	# Slots stay at 8; quality decides how many of them are already filled.
	player.badge_levels = _build_quality_badges(player, q)
	player.refresh_visible_traits(_badge_library.build_visible_badges(player))
	player.current_ability = _estimate_current_ability(player)

func _build_max_quality_badges(player) -> Dictionary:
	player.badge_slot_types = {}
	var levels := {}
	var skill_badges: Array = []
	var tendency_badges: Array = []
	for definition in _badge_library.get_definitions_for_player(player):
		if String(definition.get("slot_type", "")) == "skill":
			skill_badges.append(definition)
		else:
			tendency_badges.append(definition)
	skill_badges = _shuffle_definitions(skill_badges)
	tendency_badges = _shuffle_definitions(tendency_badges)
	for definition in skill_badges.slice(0, min(skill_badges.size(), player.skill_badge_slots)):
		var badge_id := String(definition["id"])
		levels[badge_id] = 2
		player.badge_slot_types[badge_id] = "skill"
	for definition in tendency_badges.slice(0, min(tendency_badges.size(), player.tendency_badge_slots)):
		var badge_id := String(definition["id"])
		levels[badge_id] = 2
		player.badge_slot_types[badge_id] = "tendency"
	return levels

func _quality_fill_count(q: float, capacity: int, skill_slot: bool) -> int:
	var scaled_q := q
	if not skill_slot:
		scaled_q *= 0.95
	var exact_slots: float = clampf(scaled_q * float(capacity), 0.0, float(capacity))
	var whole_slots := int(floor(exact_slots))
	var fractional: float = exact_slots - float(whole_slots)
	if _rng.randf() < fractional:
		whole_slots += 1
	return clampi(whole_slots, 0, capacity)

func _build_quality_badges(player, q: float) -> Dictionary:
	player.badge_slot_types = {}
	var levels := {}
	var skill_badges: Array = []
	var tendency_badges: Array = []
	for definition in _badge_library.get_definitions_for_player(player):
		if String(definition.get("slot_type", "")) == "skill":
			skill_badges.append(definition)
		else:
			tendency_badges.append(definition)
	skill_badges = _shuffle_definitions(skill_badges)
	tendency_badges = _shuffle_definitions(tendency_badges)
	_assign_quality_badges_for_slot_type(levels, player, skill_badges, _quality_fill_count(q, player.skill_badge_slots, true), q)
	_assign_quality_badges_for_slot_type(levels, player, tendency_badges, _quality_fill_count(q, player.tendency_badge_slots, false), q)
	return levels

func _assign_quality_badges_for_slot_type(levels: Dictionary, player, definitions: Array, slot_count: int, q: float) -> void:
	if slot_count <= 0:
		return
	var chosen: Array = definitions.slice(0, min(definitions.size(), slot_count))
	var elite_progress: float = clampf((q - 0.55) / 0.45, 0.0, 1.0)
	var elite_target := clampi(int(round(elite_progress * float(chosen.size()))), 0, chosen.size())
	for i in range(chosen.size()):
		var definition: Dictionary = chosen[i]
		var badge_id := String(definition["id"])
		var slot_type := String(definition.get("slot_type", "skill"))
		var level := 2 if i < elite_target else 1
		levels[badge_id] = level
		player.badge_slot_types[badge_id] = slot_type

func _shuffle_definitions(definitions: Array) -> Array:
	var shuffled := definitions.duplicate(true)
	for i in range(shuffled.size() - 1, 0, -1):
		var swap_index := _rng.randi_range(0, i)
		var temp = shuffled[i]
		shuffled[i] = shuffled[swap_index]
		shuffled[swap_index] = temp
	return shuffled


func _roll_attr(mean: float, deviation: float) -> float:
	return _clampf(_rng.randfn(mean, deviation), 20.0, 99.0)

func _roll_hidden_personality_value(mean: float, deviation: float) -> float:
	return _clampf(_rng.randfn(mean, deviation), 0.0, 1.0)

func _clampf(value: float, low: float, high: float) -> float:
	return min(max(value, low), high)
