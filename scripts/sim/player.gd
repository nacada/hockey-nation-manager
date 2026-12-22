class_name Player
extends RefCounted

const POSITIONS := ["G", "LD", "RD", "C", "LW", "RW"]
const CORE_STATS := ["speed", "strength", "hand_eye", "creativity", "awareness", "compete"]
## Every player has exactly this many badge slots, split between skill and tendency.
const BADGE_SLOTS_TOTAL := 8
## Most ability can come from badges (8 slots, all level 2). Stats give the rest.
const ABILITY_BADGE_MAX := 12.0
const ABILITY_LABELS := [
	{"threshold": 95.0, "label": "Generational"},
	{"threshold": 85.0, "label": "Star"},
	{"threshold": 75.0, "label": "Elite"},
	{"threshold": 66.0, "label": "Top Line"},
	{"threshold": 57.0, "label": "Core"},
	{"threshold": 48.0, "label": "Depth"},
	{"threshold": 0.0, "label": "Project"}
]

var id: int
var first_name: String
var last_name: String
var nation: String
var position: String
var handedness: String
var age: int
var birth_year: int
var debug_quality: int = -1
var current_league_id: String = ""
var current_league_name: String = ""
var current_team_name: String = ""
var contract_years_total: int = 0
var contract_years_remaining: int = 0
var contract_value_aav: float = 0.0
var contract_value_total: float = 0.0
var contract_signed_year: int = 0

var current_ability: float
var development_rate: float
var consistency: float
var chemistry_links: Array = []
var personality: Dictionary = {}
var core_stats: Dictionary = {}
var skill_badge_slots: int
var tendency_badge_slots: int
var badge_levels: Dictionary = {}
var badge_slot_types: Dictionary = {}
var visible_traits: Array[Dictionary] = []
var career_history: Array[Dictionary] = []
## Face recipe (see FaceGenerator). Empty means "not rolled yet"; get_appearance() fills it.
var appearance: Dictionary = {}
## Crusader Kings style traits (ids from CharacterTraits), max CharacterTraits.MAX_TRAITS.
var character_traits: Array = []
## Individual development plan: one of NationalProgram.IDEALS ("" = none).
## Steers league growth, badge learning and camp gains toward that area.
var dev_focus: String = ""
## Nationality beyond birth: second nations (heritage or naturalized), the nation
## he plays for internationally ("" = his own), and whether that's locked (he has
## played a senior tournament). seasons_in: league seasons played per nation.
var other_nations: Array = []
var represents: String = ""
var national_locked: bool = false
var seasons_in: Dictionary = {}
var heritage_rolled: bool = false
## Mood (0-1; 0.6 is settled) and seasons with his current club.
var morale: float = 0.6
var team_seasons: int = 0
## Awards and international record.
var awards: Array = []
var caps: int = 0
var intl_goals: int = 0
var intl_points: int = 0
var intl_medals: Array = []
## Made or edited in the creator (these go into shared roster packs).
var custom := false
## National team games played with each teammate: {"<id>": [games, last year]}.
var intl_mates: Dictionary = {}
## Body and background: adult height (cm), a build offset (kg) and hometown.
## Empty / 0 means "not rolled yet"; ensure_body() fills them from the player's
## identity (like the face), so older saves get the same values every load.
var adult_height_cm: int = 0
var build_kg: float = 0.0
var hometown: String = ""
## In-game condition from fatigue, set by MatchEngine during a game (not saved).
var match_effectiveness: float = 1.0

func get_full_name() -> String:
	return "%s %s" % [first_name, last_name]

## Returns this player's face recipe, creating a stable one from the player's
## identity if none exists (covers old saves and any code path that skipped it).
func get_appearance() -> Dictionary:
	if appearance.is_empty():
		appearance = FaceGenerator.genome_for_key(get_face_key(), age, 1, nation)
	return appearance

const BODY_HEIGHT_MEAN := {"G": 188.0, "LD": 187.0, "RD": 187.0, "C": 183.0, "LW": 182.0, "RW": 182.0}
## Centimetres still to grow, and kilos still to fill out, by age.
const GROWTH_LEFT := {14: 9.0, 15: 6.0, 16: 3.5, 17: 1.8, 18: 0.8, 19: 0.3}
const FILL_LEFT := {14: 20.0, 15: 15.0, 16: 11.0, 17: 7.5, 18: 4.5, 19: 2.5, 20: 1.0}


func ensure_body() -> void:
	if adult_height_cm > 0 and hometown != "":
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("body|" + get_face_key())
	if adult_height_cm <= 0:
		adult_height_cm = int(round(clampf(rng.randfn(float(BODY_HEIGHT_MEAN.get(position, 183.0)), 5.5), 165.0, 206.0)))
		build_kg = clampf(rng.randfn(0.0, 4.0), -10.0, 12.0)
	if hometown == "":
		hometown = _roll_hometown(rng)


## The nation he plays for internationally.
func sporting_nation() -> String:
	return represents if represents != "" else nation


func eligible_for(n: String) -> bool:
	if national_locked:
		return sporting_nation() == n
	return n == nation or other_nations.has(n)


## Some players have a second nationality from their family (about 3%, rolled once).
const HERITAGE_CHANCE := 0.03
const DIASPORA := {
	"Canada": ["Italy", "United Kingdom", "France", "Germany", "Ukraine", "Poland", "Hungary", "Netherlands"],
	"United States": ["Italy", "Ireland", "Germany", "Poland", "United Kingdom", "Norway", "Sweden"],
	"Russia": ["Kazakhstan", "Belarus", "Latvia", "Ukraine", "Estonia"],
	"Finland": ["Sweden", "Estonia"],
	"Sweden": ["Finland", "Norway", "Denmark"],
	"Czechia": ["Slovakia", "Austria", "Germany"],
	"Slovakia": ["Czechia", "Hungary"],
	"Germany": ["Austria", "Poland", "Kazakhstan"],
	"Australia": ["New Zealand", "United Kingdom", "Canada"],
	"New Zealand": ["Australia", "United Kingdom"]
}


func ensure_heritage() -> void:
	if heritage_rolled:
		return
	heritage_rolled = true
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("heritage|" + get_face_key())
	if rng.randf() >= HERITAGE_CHANCE:
		return
	var options: Array = DIASPORA.get(nation, ["Canada", "United States", "Germany", "United Kingdom"])
	var other := String(options[rng.randi_range(0, options.size() - 1)])
	if other != nation and not other_nations.has(other):
		other_nations.append(other)


func morale_text() -> String:
	if morale >= 0.8:
		return "Delighted"
	if morale >= 0.62:
		return "Happy"
	if morale >= 0.45:
		return "Settled"
	if morale >= 0.3:
		return "Unhappy"
	return "Wants out"


## Today's height (teenagers are still growing).
func get_height_cm() -> int:
	ensure_body()
	return int(round(adult_height_cm - float(GROWTH_LEFT.get(clampi(age, 14, 99), 0.0))))


## Today's weight: frame from height, plus strength (gym work shows), minus what a teenager hasn't filled out.
func get_weight_kg() -> int:
	ensure_body()
	var strength := float(core_stats.get("strength", 50.0))
	var kg := (float(get_height_cm()) - 100.0) * 1.02 + (strength - 50.0) * 0.18 + build_kg
	kg -= float(FILL_LEFT.get(clampi(age, 14, 99), 0.0))
	if position == "G":
		kg -= 2.0
	return int(round(clampf(kg, 55.0, 125.0)))


func get_hometown() -> String:
	ensure_body()
	return hometown


## 6'2", 201 lb (183 cm, 91 kg)
func body_text(metric_too: bool = true) -> String:
	var cm := get_height_cm()
	var inches := int(round(float(cm) / 2.54))
	var lb := int(round(float(get_weight_kg()) * 2.20462))
	var text := "%d'%d\", %d lb" % [inches / 12, inches % 12, lb]
	if metric_too:
		text += " (%d cm, %d kg)" % [cm, get_weight_kg()]
	return text


## The minor hockey club he grew up in: always the first line of his history.
## Bigger cities have more clubs, so players from the same town often share one.
func ensure_youth_history() -> void:
	for r in career_history:
		if bool(r.get("youth", false)):
			return
	career_history.insert(0, {"year": birth_year + 14, "age": mini(age, 14), "youth": true,
		"league_name": youth_club(), "team_name": youth_club(), "change": "youth program"})


## Sets where he grew up (new players from a town's youth program) and his youth club with it.
func set_hometown(town: String) -> void:
	ensure_body()
	hometown = town
	for i in range(career_history.size() - 1, -1, -1):
		if bool(career_history[i].get("youth", false)):
			career_history.remove_at(i)
	ensure_youth_history()


func youth_club() -> String:
	var town := get_hometown()
	var data := NationInfrastructure._load_cities()
	var key := String((data.get("aliases", {}) as Dictionary).get(nation, nation))
	var pop := 100.0
	for c in (data.get("nations", {}) as Dictionary).get(key, []):
		if String(c["name"]) == town:
			pop = float(c["pop"])
	var clubs := clampi(int(pop / 150.0), 1, 8)
	var pick := absi(hash("club|" + get_face_key())) % clubs
	var nick := String(VenueRegistry.NICKNAMES[absi(hash("%s|%d" % [town, pick])) % VenueRegistry.NICKNAMES.size()])
	return "%s %s minor hockey" % [town, nick]


## A city of the player's nation, bigger cities more likely (cities.json).
func _roll_hometown(rng: RandomNumberGenerator) -> String:
	var data := NationInfrastructure._load_cities()
	var key := String((data.get("aliases", {}) as Dictionary).get(nation, nation))
	var cities: Array = (data.get("nations", {}) as Dictionary).get(key, [])
	if cities.is_empty():
		return nation
	var total := 0.0
	for c in cities:
		total += pow(float(c["pop"]), 0.8)
	var r := rng.randf() * total
	for c in cities:
		r -= pow(float(c["pop"]), 0.8)
		if r <= 0.0:
			return String(c["name"])
	return String(cities[cities.size() - 1]["name"])


func get_face_key() -> String:
	return "%d|%s|%s|%d" % [id, first_name, last_name, birth_year]

## 157x200 pixel portrait, cached by recipe.
func get_portrait() -> Texture2D:
	return FaceRenderer.get_texture(get_appearance())

func has_character_trait(trait_id: String) -> bool:
	return character_traits.has(trait_id)

func get_character_trait_names() -> Array[String]:
	var names: Array[String] = []
	for trait_id in character_traits:
		names.append(String(CharacterTraits.get_definition(String(trait_id)).get("name", String(trait_id))))
	return names

## Older saves used 1-4 + 1-4 slots; bring them up to the 8-slot rule
## without ever removing a slot a badge already sits in.
func normalize_badge_slots() -> void:
	if skill_badge_slots + tendency_badge_slots == BADGE_SLOTS_TOTAL:
		return
	skill_badge_slots = clampi(skill_badge_slots, 1, BADGE_SLOTS_TOTAL - 1)
	tendency_badge_slots = BADGE_SLOTS_TOTAL - skill_badge_slots
	if tendency_badge_slots < get_filled_badge_slots("tendency"):
		tendency_badge_slots = get_filled_badge_slots("tendency")
		skill_badge_slots = BADGE_SLOTS_TOTAL - tendency_badge_slots

func get_position_group() -> String:
	if position == "G":
		return "goalie"
	if position in ["LD", "RD"]:
		return "defense"
	return "forward"

func get_attribute(key: String, default_value: float = 0.0) -> float:
	return float(core_stats.get(key, default_value))

func get_stat_line() -> String:
	var parts: Array[String] = []
	for stat_name in CORE_STATS:
		parts.append("%s %.0f" % [stat_name.capitalize(), get_attribute(stat_name)])
	return " | ".join(parts)

func get_ability_label(value: float) -> String:
	for entry in ABILITY_LABELS:
		if value >= float(entry["threshold"]):
			return String(entry["label"])
	return "Project"

func get_current_label() -> String:
	return get_ability_label(current_ability)

func get_total_badge_slots() -> int:
	return skill_badge_slots + tendency_badge_slots

func get_filled_badge_slots(slot_type: String = "") -> int:
	var filled := 0
	for badge_id in badge_levels.keys():
		if int(badge_levels[badge_id]) <= 0:
			continue
		if slot_type != "":
			if String(badge_slot_types.get(String(badge_id), "")) != slot_type:
				continue
			filled += 1
		else:
			filled += 1
	return filled

func get_badge_slot_summary() -> String:
	return "%d/%d slots used (%d/%d skill, %d/%d tendency)" % [
		get_filled_badge_slots(),
		get_total_badge_slots(),
		get_filled_badge_slots("skill"),
		skill_badge_slots,
		get_filled_badge_slots("tendency"),
		tendency_badge_slots
	]

func recalculate_current_ability() -> void:
	var stat_total := 0.0
	for stat_name in core_stats.keys():
		stat_total += float(core_stats[stat_name])
	var stat_average: float = stat_total / max(core_stats.size(), 1)
	# Badges count as their in-game strength: level 1 = 1, 2 = 1.6, 3 = 2.2.
	# A full set of 8 level-2 badges still adds ABILITY_BADGE_MAX (as before level 3 existed);
	# gold badges can push past it, up to ABILITY_BADGE_MAX x 2.2 / 1.6 for a full gold set.
	var badge_points := 0.0
	for badge_id in badge_levels.keys():
		badge_points += BadgeLibrary.level_power(int(badge_levels[badge_id]))
	var max_points := float(BADGE_SLOTS_TOTAL) * 1.6
	var badge_bonus := ABILITY_BADGE_MAX * clampf(badge_points / max_points, 0.0, 2.2 / 1.6)
	current_ability = clampf((stat_average * 0.92) + badge_bonus, 20.0, 99.0)

## Personality now comes entirely from character traits (see CharacterTraits.axis).
func refresh_personality_archetype() -> void:
	personality = {}


## Hidden drive from traits: "work_ethic", "composure", "leadership" or "greed".
func trait_axis(key: String) -> float:
	return CharacterTraits.axis(self, key)

func record_season(record: Dictionary) -> void:
	career_history.append(record.duplicate(true))

## Counts national team games played alongside another player.
func add_intl_games(other_player_id: int, games: int, year: int) -> void:
	var key := str(other_player_id)
	var entry: Array = intl_mates.get(key, [0, year])
	intl_mates[key] = [int(entry[0]) + games, maxi(int(entry[1]), year)]


func get_chemistry_with(other_player_id: int, default_value: int = 0) -> int:
	for entry in chemistry_links:
		if entry is Array and entry.size() >= 2 and int(entry[0]) == other_player_id:
			return int(entry[1])
	return default_value

func set_chemistry_with(other_player_id: int, chemistry_value: int) -> void:
	var clamped_value := clampi(chemistry_value, 1, 10)
	for i in range(chemistry_links.size()):
		var entry = chemistry_links[i]
		if entry is Array and entry.size() >= 2 and int(entry[0]) == other_player_id:
			chemistry_links[i] = [other_player_id, clamped_value]
			return
	chemistry_links.append([other_player_id, clamped_value])

func clear_chemistry_with(other_player_id: int) -> void:
	for i in range(chemistry_links.size() - 1, -1, -1):
		var entry = chemistry_links[i]
		if entry is Array and entry.size() >= 2 and int(entry[0]) == other_player_id:
			chemistry_links.remove_at(i)

func get_chemistry_summary() -> String:
	if chemistry_links.is_empty():
		return "No chemistry links"
	return "%d chemistry links" % chemistry_links.size()

func refresh_visible_traits(traits: Array[Dictionary]) -> void:
	visible_traits = traits.duplicate(true)

func get_trait_summary() -> String:
	if visible_traits.is_empty():
		return "No standout traits yet"

	var parts: Array[String] = []
	for badge in visible_traits:
		parts.append("%s %d" % [badge["name"], int(badge.get("level", 1))])
	return ", ".join(parts)

func get_summary() -> String:
	return "%s | %s | %s | Age %d | Now %s | Badges %s | %s | %s | %s" % [
		get_full_name(),
		nation,
		position,
		age,
		get_current_label(),
		get_badge_slot_summary(),
		get_chemistry_summary(),
		get_trait_summary(),
		get_stat_line()
	]
