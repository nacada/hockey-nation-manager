class_name WorldPopulationGenerator
extends RefCounted

const PlayerGeneratorScript = preload("res://scripts/sim/player_generator.gd")
const CountryDatabaseScript = preload("res://scripts/world/country_database.gd")

const INTERNATIONAL_ROSTER_TEMPLATE := {
	"G": 3,
	"LD": 4,
	"RD": 4,
	"C": 4,
	"LW": 4,
	"RW": 4
}

const DEFAULT_COUNTRY_PROFILE := {
	"hockey_strength": 0.08,
	"population_factor": 0.18,
	"hockey_interest": 0.05,
	"goalie_bias": 0.0
}

const COUNTRY_PROFILES := {
	"Canada": {"hockey_strength": 1.00, "population_factor": 0.30, "hockey_interest": 1.00, "goalie_bias": 2.0},
	"United States": {"hockey_strength": 0.96, "population_factor": 1.00, "hockey_interest": 0.68, "goalie_bias": 1.0},
	"Sweden": {"hockey_strength": 0.92, "population_factor": 0.10, "hockey_interest": 0.95, "goalie_bias": 1.5},
	"Finland": {"hockey_strength": 0.91, "population_factor": 0.06, "hockey_interest": 0.98, "goalie_bias": 3.0},
	"Czechia": {"hockey_strength": 0.89, "population_factor": 0.10, "hockey_interest": 0.90, "goalie_bias": 1.0},
	"Russia": {"hockey_strength": 0.93, "population_factor": 0.42, "hockey_interest": 0.78, "goalie_bias": 1.4},
	"Germany": {"hockey_strength": 0.80, "population_factor": 0.25, "hockey_interest": 0.42, "goalie_bias": 0.8},
	"Switzerland": {"hockey_strength": 0.83, "population_factor": 0.09, "hockey_interest": 0.86, "goalie_bias": 1.2},
	"Slovakia": {"hockey_strength": 0.79, "population_factor": 0.06, "hockey_interest": 0.82, "goalie_bias": 1.0},
	"Norway": {"hockey_strength": 0.69, "population_factor": 0.06, "hockey_interest": 0.62, "goalie_bias": 0.8},
	"Denmark": {"hockey_strength": 0.72, "population_factor": 0.06, "hockey_interest": 0.60, "goalie_bias": 0.8},
	"Latvia": {"hockey_strength": 0.78, "population_factor": 0.03, "hockey_interest": 0.92, "goalie_bias": 1.0},
	"Belarus": {"hockey_strength": 0.71, "population_factor": 0.10, "hockey_interest": 0.68, "goalie_bias": 0.8},
	"Austria": {"hockey_strength": 0.68, "population_factor": 0.09, "hockey_interest": 0.52, "goalie_bias": 0.7},
	"France": {"hockey_strength": 0.63, "population_factor": 0.20, "hockey_interest": 0.26, "goalie_bias": 0.5},
	"United Kingdom": {"hockey_strength": 0.58, "population_factor": 0.20, "hockey_interest": 0.18, "goalie_bias": 0.4},
	"Japan": {"hockey_strength": 0.54, "population_factor": 0.38, "hockey_interest": 0.18, "goalie_bias": 0.5},
	"Kazakhstan": {"hockey_strength": 0.66, "population_factor": 0.10, "hockey_interest": 0.52, "goalie_bias": 0.7},
	"Slovenia": {"hockey_strength": 0.64, "population_factor": 0.02, "hockey_interest": 0.72, "goalie_bias": 0.7},
	"Italy": {"hockey_strength": 0.57, "population_factor": 0.18, "hockey_interest": 0.22, "goalie_bias": 0.5},
	"Poland": {"hockey_strength": 0.55, "population_factor": 0.12, "hockey_interest": 0.20, "goalie_bias": 0.4},
	"Hungary": {"hockey_strength": 0.53, "population_factor": 0.10, "hockey_interest": 0.24, "goalie_bias": 0.4},
	"Ukraine": {"hockey_strength": 0.49, "population_factor": 0.13, "hockey_interest": 0.18, "goalie_bias": 0.4},
	"Netherlands": {"hockey_strength": 0.42, "population_factor": 0.07, "hockey_interest": 0.10, "goalie_bias": 0.3},
	"South Korea": {"hockey_strength": 0.43, "population_factor": 0.16, "hockey_interest": 0.12, "goalie_bias": 0.3},
	"China": {"hockey_strength": 0.34, "population_factor": 1.00, "hockey_interest": 0.06, "goalie_bias": 0.2},
	"India": {"hockey_strength": 0.08, "population_factor": 1.00, "hockey_interest": 0.03, "goalie_bias": 0.0},
	"Cabo Verde": {"hockey_strength": 0.02, "population_factor": 0.01, "hockey_interest": 0.01, "goalie_bias": 0.0}
}

var _player_generator: PlayerGenerator
var _rng := RandomNumberGenerator.new()
var _country_database

func _init(seed_value: int = 0) -> void:
	_player_generator = PlayerGeneratorScript.new(seed_value if seed_value != 0 else 0)
	_country_database = CountryDatabaseScript.new()
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value + 913

func get_country_profile(nation: String) -> Dictionary:
	var profile: Dictionary = DEFAULT_COUNTRY_PROFILE.duplicate(true)
	var database_profile: Dictionary = _country_database.get_hockey_profile(nation)
	for key in database_profile.keys():
		profile[key] = database_profile[key]
	var overrides: Dictionary = COUNTRY_PROFILES.get(nation, {})
	for key in overrides.keys():
		profile[key] = overrides[key]
	return profile

func estimate_player_pool_size(nation: String) -> int:
	var profile := get_country_profile(nation)
	var strength := float(profile["hockey_strength"])
	var population_factor := float(profile["population_factor"])
	var hockey_interest := float(profile["hockey_interest"])
	# Nations without a federation start with a small group (enough to ice a national team).
	var base := 26
	match String(_country_database.get_country(nation).get("iihf_member", "full")):
		"none":
			base = 14
		"associate":
			base = 20
	var estimate := float(base)
	estimate += population_factor * 22.0
	estimate += hockey_interest * 40.0
	# Hockey countries carry the world's leagues (about 16,600 players in all, enough to
	# fill the 9,150 league spots with players good enough to play in them).
	estimate += population_factor * hockey_interest * strength * 5500.0
	return max(base, int(round(estimate)))

func generate_country_player_pool(nation: String, target_count: int = -1, age_min: int = 14, age_max: int = 38) -> Array:
	var count := target_count if target_count > 0 else estimate_player_pool_size(nation)
	var players: Array = []
	for _i in range(count):
		var age := _roll_country_age(age_min, age_max)
		var position := _roll_country_position()
		var quality := _roll_country_quality(nation)
		players.append(_player_generator.generate_player_for_position_quality(nation, position, age, quality))
	return players

func generate_world_player_pools(nations: Array[String]) -> Dictionary:
	var world: Dictionary = {}
	for nation in nations:
		world[nation] = generate_country_player_pool(nation)
	return world

func generate_flat_world_player_pool(nations: Array[String]) -> Array:
	var players: Array = []
	for nation in nations:
		players.append_array(generate_country_player_pool(nation))
	return players

func build_international_roster(nation: String, player_pool: Array = []) -> Array:
	var source_pool: Array = player_pool if not player_pool.is_empty() else generate_country_player_pool(nation)
	var by_position := {}
	for position in INTERNATIONAL_ROSTER_TEMPLATE.keys():
		by_position[position] = []
	for player in source_pool:
		var position: String = String(player.position)
		if not by_position.has(position):
			by_position[position] = []
		by_position[position].append(player)
	for position in by_position.keys():
		by_position[position].sort_custom(func(a, b): return float(a.current_ability) > float(b.current_ability))

	var roster: Array = []
	for position in INTERNATIONAL_ROSTER_TEMPLATE.keys():
		var target_count: int = int(INTERNATIONAL_ROSTER_TEMPLATE[position])
		var candidates: Array = by_position.get(position, [])
		for player in candidates.slice(0, min(target_count, candidates.size())):
			roster.append(player)

	if roster.size() < 23:
		var leftovers: Array = []
		for position in by_position.keys():
			for player in by_position[position]:
				if not roster.has(player):
					leftovers.append(player)
		leftovers.sort_custom(func(a, b): return float(a.current_ability) > float(b.current_ability))
		for player in leftovers:
			roster.append(player)
			if roster.size() >= 23:
				break

	roster.sort_custom(func(a, b): return float(a.current_ability) > float(b.current_ability))
	return roster

func summarize_country(nation: String, player_pool: Array = []) -> Dictionary:
	var source_pool: Array = player_pool if not player_pool.is_empty() else generate_country_player_pool(nation)
	var total_ability := 0.0
	var best_player = null
	for player in source_pool:
		total_ability += float(player.current_ability)
		if best_player == null or float(player.current_ability) > float(best_player.current_ability):
			best_player = player
	return {
		"nation": nation,
		"pool_size": source_pool.size(),
		"average_ability": total_ability / max(source_pool.size(), 1),
		"best_player_ability": 0.0 if best_player == null else float(best_player.current_ability)
	}

func _roll_country_age(age_min: int, age_max: int) -> int:
	var age := int(round(_rng.randfn(24.0, 4.8)))
	return clampi(age, age_min, age_max)

func _roll_country_position() -> String:
	var roll := _rng.randf()
	if roll < 0.12:
		return "G"
	if roll < 0.28:
		return "C"
	if roll < 0.46:
		return "LW"
	if roll < 0.64:
		return "RW"
	if roll < 0.82:
		return "LD"
	return "RD"

func _roll_country_quality(nation: String) -> int:
	var profile := get_country_profile(nation)
	var strength := float(profile["hockey_strength"])
	var population_factor := float(profile["population_factor"])
	var hockey_interest := float(profile["hockey_interest"])
	var roll := _rng.randf()
	# Elite and top prospects come from hockey culture: a nation without one rarely rolls them.
	var elite_cutoff := 0.02 * pow(strength, 1.5)
	var top_cutoff := elite_cutoff + 0.12 * pow(strength, 1.2)
	var core_cutoff := top_cutoff + 0.36 * strength + hockey_interest * 0.08
	var mean := 0.0
	var deviation := 0.0

	if roll < elite_cutoff:
		mean = 86.0 + strength * 8.0
		deviation = 4.0
	elif roll < top_cutoff:
		mean = 70.0 + strength * 12.0
		deviation = 5.5
	elif roll < core_cutoff:
		mean = 50.0 + strength * 18.0 + hockey_interest * 4.0
		deviation = 8.0 + population_factor * 1.5
	else:
		mean = 24.0 + strength * 16.0 + hockey_interest * 3.0
		deviation = 9.0 + population_factor * 3.0

	var quality := _rng.randfn(mean, deviation)
	# A nation's hockey strength caps how good its players can start: nations without a
	# federation top out around 30 (about 45 ability), too weak for any league.
	var ceiling := 22.0 + 78.0 * sqrt(clampf(strength, 0.0, 1.0))
	if quality > ceiling:
		quality = ceiling - _rng.randf() * 4.0
	return clampi(int(round(quality)), 0, 100)
