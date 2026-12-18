extends Node

const PlayerGeneratorScript = preload("res://scripts/sim/player_generator.gd")
const DevelopmentEngineScript = preload("res://scripts/sim/development_engine.gd")
const SituationEngineScript = preload("res://scripts/sim/situation_engine.gd")

func _ready() -> void:
	var generator = PlayerGeneratorScript.new()
	var dev_engine = DevelopmentEngineScript.new()
	var situation_engine = SituationEngineScript.new()
	var prospects: Array = generator.generate_class("Canada", 12, 15)

	prospects.sort_custom(func(a, b): return a.badge_slots > b.badge_slots)

	print("=== Hockey Nation Manager: Player Simulation Debug ===")
	print("Top generated Canadian prospects")
	for i in range(min(5, prospects.size())):
		var player = prospects[i]
		print(player.get_summary())

	print("")
	print("=== Five-year development sample ===")
	for player in prospects.slice(0, 3):
		print("")
		print(player.get_full_name(), " starting tier ", player.get_current_label(), " | ", player.get_trait_summary())
		for year in range(5):
			var environment := {
				"camp_quality": 0.70,
				"coaching_quality": 0.68,
				"competition_level": lerp(0.35, 0.75, float(year) / 4.0),
				"ice_time": 0.65,
				"big_game_result": 0.15 if year == 3 else 0.0,
				"tournament_prestige": 0.20 if year >= 3 else 0.0
			}
			var record: Dictionary = dev_engine.progress_player(player, environment)
			print(
				"Age ", record["age"],
				" -> ", record["level"],
				" (", record["change"], ") ",
				player.get_trait_summary(), " ",
				record["season_stats"]
			)

	print("")
	print("=== Situation simulation sample ===")
	if prospects.size() >= 4:
		var carrier = prospects[0]
		var defender = null
		for candidate in prospects:
			if candidate != carrier and candidate.position != "G":
				defender = candidate
				break
		if defender == null:
			defender = prospects[1]
		var situations := [
			{"zone": "neutral", "pressure": "light"},
			{"zone": "attacking_high", "pressure": "medium"},
			{"zone": "attacking_slot", "pressure": "heavy"}
		]
		for context in situations:
			var outcome: Dictionary = situation_engine.resolve_possession(carrier, [defender], context)
			print(
				outcome["zone"], " / ", outcome["pressure"],
				" -> ", outcome["action"],
				" | ", outcome["result_text"],
				" Off ", outcome["offense_roll"],
				" Def ", outcome["defense_roll"]
			)

	get_tree().quit()
