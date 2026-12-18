class_name TournamentDatabase
extends RefCounted
## International tournaments and their divisions, IIHF style.
##
## World Championship: a 16-team Top Division, then six-nation divisions all the
## way down (I A, I B, II A, II B...), so every nation in the world has a place.
## World Juniors and U18s: the same with a 10-team Top Division.
## Results move nations up and down a division each year.
## Olympics: 12 teams, the top 8 of the world ranking plus the 4 winners of
## the final qualification groups (ranks 9-24).
##
## division fields: division_id, name, total_teams, group_count,
## up (promoted at the end), down (relegated at the end).

## Pyramid: a Top Division, then divisions of six all the way down (I A, I B,
## II A, II B, III A...) until every nation has a place, like a football pyramid.
## top_down / first_up: teams swapped between the Top Division and Division I A;
## every other pair of neighbouring divisions swaps one team.
const MAX_NATIONS := 260
const DIVISION_SIZE := 6
const TOURNAMENTS := {
	"worlds": {"tournament_id": "worlds", "name": "World Championship", "gender": "men", "age_group": "senior",
		"pyramid": {"top": 16, "top_groups": 2, "top_down": 2}},
	"wjc": {"tournament_id": "wjc", "name": "World Juniors", "gender": "men", "age_group": "u20",
		"pyramid": {"top": 10, "top_groups": 2, "top_down": 1}},
	"u18_worlds": {"tournament_id": "u18_worlds", "name": "U18 World Championship", "gender": "men", "age_group": "u18",
		"pyramid": {"top": 10, "top_groups": 2, "top_down": 1}},
	"olympics": {"tournament_id": "olympics", "name": "Olympics", "gender": "men", "age_group": "senior",
		"direct_rank_qualifier_count": 8, "host_auto_qualifies": false,
		"stages": [
			{"stage_id": "olympic_final", "name": "Olympic Tournament", "total_teams": 12, "group_count": 2},
			{"stage_id": "olympic_qualification", "name": "Final Olympic Qualification", "total_teams": 16, "group_count": 4}
		]}
}
const ROMAN := ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV", "XV",
	"XVI", "XVII", "XVIII", "XIX", "XX", "XXI", "XXII", "XXIII", "XXIV", "XXV"]
static var _cache := {}
const ORDER := ["olympics", "u18_worlds", "worlds", "wjc"]


func list_tournaments() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in ORDER:
		out.append(TOURNAMENTS[id])
	return out


func get_tournament(tournament_id: String) -> Dictionary:
	var t: Dictionary = TOURNAMENTS.get(tournament_id, {}).duplicate(true)
	if t.has("pyramid"):
		t["divisions"] = divisions_of(tournament_id)
	return t


## Every division of a tournament's pyramid, top first: {division_id, name,
## total_teams, group_count, up, down}. Empty ones at the bottom are simply unused.
static func divisions_of(tournament_id: String) -> Array:
	if _cache.has(tournament_id):
		return _cache[tournament_id]
	var spec: Dictionary = TOURNAMENTS.get(tournament_id, {}).get("pyramid", {})
	if spec.is_empty():
		return []
	var out: Array = [{"division_id": "top", "name": "Top Division", "total_teams": int(spec["top"]),
		"group_count": int(spec["top_groups"]), "up": 0, "down": int(spec["top_down"])}]
	var placed := int(spec["top"])
	var level := 0
	while placed < MAX_NATIONS and level < ROMAN.size():
		for half in ["A", "B"]:
			var first: bool = level == 0 and String(half) == "A"
			out.append({"division_id": "d%d%s" % [level + 1, half.to_lower()], "name": "Division %s %s" % [ROMAN[level], half],
				"total_teams": DIVISION_SIZE, "group_count": 1, "up": int(spec["top_down"]) if first else 1, "down": 1})
			placed += DIVISION_SIZE
		level += 1
	_cache[tournament_id] = out
	return out


static func division_name(tournament_id: String, division_id: String) -> String:
	for d in divisions_of(tournament_id):
		if String(d["division_id"]) == division_id:
			return String(d["name"])
	return division_id
