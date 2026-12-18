class_name NameBank
extends RefCounted
## Culturally fitting names for each nation, from data/names/name_<nation>.json:
##   {"nation", "groups": [{"culture", "weight", "first": [...], "last": [...]}]}
## A nation with several cultures (Canada: English and French; Switzerland: German, French,
## Italian) picks a group by weight first, so first and last names always match.
## Nations without a file fall back to the generator's generic lists.

const DIR := "res://data/names"

static var _cache: Dictionary = {}


static func slug(nation: String) -> String:
	var out := ""
	var last_was_sep := false
	for ch in nation.to_lower():
		var ok: bool = (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9")
		if ok:
			out += ch
			last_was_sep = false
		elif not last_was_sep and out != "":
			out += "_"
			last_was_sep = true
	return out.trim_suffix("_")


static func groups(nation: String) -> Array:
	if _cache.has(nation):
		return _cache[nation]
	var path := "%s/name_%s.json" % [DIR, slug(nation)]
	var out: Array = []
	if FileAccess.file_exists(path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			out = parsed.get("groups", [])
	_cache[nation] = out
	return out


## [first, last] for someone from this nation, or [] if it has no names file.
static func pick(nation: String, rng: RandomNumberGenerator) -> Array:
	var gs := groups(nation)
	if gs.is_empty():
		return []
	var total := 0.0
	for g in gs:
		total += float(g.get("weight", 1.0))
	var roll := rng.randf() * total
	var chosen: Dictionary = gs[gs.size() - 1]
	for g in gs:
		roll -= float(g.get("weight", 1.0))
		if roll <= 0.0:
			chosen = g
			break
	var first: Array = chosen.get("first", [])
	var last: Array = chosen.get("last", [])
	if first.is_empty() or last.is_empty():
		return []
	return [String(first[rng.randi_range(0, first.size() - 1)]), String(last[rng.randi_range(0, last.size() - 1)])]
