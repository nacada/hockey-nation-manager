class_name LeagueDatabase
extends RefCounted

const DATA_PATH := "res://data/leagues.json"

var _payload: Dictionary = {}
var _leagues_by_id: Dictionary = {}

func _init() -> void:
	load_database()

func load_database(path: String = DATA_PATH) -> bool:
	if not FileAccess.file_exists(path):
		_payload = {}
		_leagues_by_id = {}
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return false
	_payload = parsed
	_rebuild_indexes()
	return true

func get_league(league_id: String) -> Dictionary:
	return _leagues_by_id.get(league_id, {}).duplicate(true)

func list_leagues() -> Array[Dictionary]:
	var leagues: Array[Dictionary] = []
	for league_id in _leagues_by_id.keys():
		leagues.append(_leagues_by_id[league_id].duplicate(true))
	leagues.sort_custom(func(a: Dictionary, b: Dictionary): return int(a.get("seeding_rank", 999)) < int(b.get("seeding_rank", 999)))
	return leagues

func _rebuild_indexes() -> void:
	_leagues_by_id = {}
	var leagues: Array = _payload.get("leagues", [])
	for entry_variant in leagues:
		var entry: Dictionary = entry_variant
		var league_id := String(entry.get("league_id", ""))
		if league_id == "":
			continue
		_leagues_by_id[league_id] = entry.duplicate(true)
