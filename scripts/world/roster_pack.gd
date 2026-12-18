class_name RosterPack
extends RefCounted
## Roster packs: players (and later team logos) people make and share.
## Installed packs live in user://rosters/*.json:
##   {"format": 1, "kind": "roster" | "logos", "name", "author", "description",
##    "players": [{nation, first, last, position, hand, hometown, age, face, stats}],
##    "logos": {}}                     (logos are kept for when team logos arrive)
## A pack chosen for a new career adds its players to the world before the first month.
## Sharing: export copies a pack as text (to paste anywhere); import takes pasted text;
## the community list is an index.json at the URL in Settings:
##   {"packs": [{"name", "author", "kind", "description", "players", "url"}]}

const DIR := "user://rosters"
const FORMAT := 1


static func list_installed() -> Array:
	var out: Array = []
	var dir := DirAccess.open(DIR)
	if dir == null:
		return out
	for f in dir.get_files():
		if not f.ends_with(".json"):
			continue
		var path := "%s/%s" % [DIR, f]
		var pack := read(path)
		if pack.is_empty():
			continue
		out.append({"path": path, "name": String(pack.get("name", f.get_basename())), "author": String(pack.get("author", "")),
			"kind": String(pack.get("kind", "roster")), "description": String(pack.get("description", "")),
			"players": (pack.get("players", []) as Array).size()})
	out.sort_custom(func(a, b) -> bool: return String(a["name"]) < String(b["name"]))
	return out


static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary and parsed.has("format") else {}


## Saves pack text (JSON) as an installed pack. Returns "" or what's wrong with it.
static func install(text: String) -> String:
	var parsed = JSON.parse_string(text.strip_edges())
	if not (parsed is Dictionary) or not parsed.has("format"):
		return "That isn't a roster pack."
	var pack: Dictionary = parsed
	if (pack.get("players", []) as Array).is_empty() and (pack.get("logos", {}) as Dictionary).is_empty():
		return "That pack is empty."
	DirAccess.make_dir_recursive_absolute(DIR)
	var base := String(pack.get("name", "pack")).to_lower().strip_edges()
	var clean := ""
	for ch in base:
		clean += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	var path := "%s/%s.json" % [DIR, clean if clean != "" else "pack"]
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "Couldn't save it."
	f.store_string(JSON.stringify(pack, "\t"))
	return ""


static func remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## A pack of every created or edited player in a save file.
static func from_save(save_payload: Dictionary, pack_name: String, author: String) -> Dictionary:
	var players: Array = []
	var by_id: Dictionary = save_payload.get("players", {}).get("by_id", {})
	for k in by_id.keys():
		var d: Dictionary = by_id[k]
		if not bool(d.get("custom", false)):
			continue
		players.append({"nation": String(d.get("nation", "")), "first": String(d.get("first_name", "")),
			"last": String(d.get("last_name", "")), "position": String(d.get("position", "C")),
			"hand": String(d.get("handedness", "L")), "hometown": String(d.get("body", {}).get("hometown", "")),
			"age": int(d.get("age", 18)), "face": d.get("appearance", {}), "stats": d.get("core_stats", {})})
	return {"format": FORMAT, "kind": "roster", "name": pack_name, "author": author,
		"description": "%d player%s" % [players.size(), "" if players.size() == 1 else "s"], "players": players}


## Adds a pack's players to a new world. Returns how many joined.
static func apply(pack: Dictionary, cycle, world: Dictionary, pool: Array) -> int:
	var added := 0
	for entry in pack.get("players", []):
		if entry is Dictionary and cycle.create_pack_player(world, pool, entry) != null:
			added += 1
	return added
