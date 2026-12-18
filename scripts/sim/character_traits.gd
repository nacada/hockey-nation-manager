class_name CharacterTraits
extends RefCounted
## Crusader Kings style character traits. A player holds at most MAX_TRAITS.
## Traits that share a non-empty "group" are opposites and can't be held together.
##
## Effect keys (all optional, summed across a player's traits):
##   camp_gain    +x  multiplies stat gains at camps by (1 + x)
##   age_growth   +x  multiplies natural yearly growth by (1 + x)
##   decline      +x  multiplies age decline by (1 + x)  (negative = ages slower)
##   badge_learn  +x  multiplies badge learning chance by (1 + x)
##   consistency  +x  added to consistency when the trait is gained
##   peak_shift   +n  years the age curve is shifted (+ = late bloomer)
##   stats        {stat: +x}  extra growth multiplier for one stat (camps and ageing)
##   big_game     +x  multiplies game ratings by (1 + x) in tournament games
## Traits marked "earned" never appear at random; only tournament results give them.

const MAX_TRAITS := 4
## Earned performance traits (Clutch, Shrinks, Battle-Tested) have their own slots.
const MAX_EARNED := 3

## tone: "good" / "bad" / "neutral" (only used for colour on the player card)
const TRAITS := [
	{"id": "ambitious", "name": "Ambitious", "group": "ambition", "glyph": "AMB", "tone": "good",
		"desc": "Wants to be the best and lets everyone know it.",
		"effects": {"camp_gain": 0.10, "badge_learn": 0.15}},
	{"id": "content", "name": "Content", "group": "ambition", "glyph": "CON", "tone": "neutral",
		"desc": "Happy where he is. Pushes less, frets less.",
		"effects": {"camp_gain": -0.10, "decline": -0.10}},
	{"id": "diligent", "name": "Diligent", "group": "effort", "glyph": "DIL", "tone": "good",
		"desc": "First on the ice, last off it.",
		"effects": {"camp_gain": 0.20, "age_growth": 0.15}},
	{"id": "lazy", "name": "Lazy", "group": "effort", "glyph": "LZY", "tone": "bad",
		"desc": "Skips the extra reps whenever he can.",
		"effects": {"camp_gain": -0.25, "age_growth": -0.15, "decline": 0.15}},
	{"id": "bossy", "name": "Bossy", "group": "voice", "glyph": "BSY", "tone": "neutral",
		"desc": "Runs the room, whether or not he wears a letter.",
		"effects": {"stats": {"compete": 0.20}}},
	{"id": "shy", "name": "Shy", "group": "voice", "glyph": "SHY", "tone": "neutral",
		"desc": "Quiet in the room, watches everything.",
		"effects": {"stats": {"awareness": 0.10}}},
	{"id": "calm", "name": "Calm", "group": "temper", "glyph": "CLM", "tone": "good",
		"desc": "Nothing rattles him.",
		"effects": {"consistency": 0.08, "stats": {"awareness": 0.15}}},
	{"id": "hot_headed", "name": "Hot-Headed", "group": "temper", "glyph": "HOT", "tone": "bad",
		"desc": "Plays angry. Sometimes that helps.",
		"effects": {"consistency": -0.08, "stats": {"compete": 0.15, "strength": 0.10}}},
	{"id": "greedy", "name": "Greedy", "group": "money", "glyph": "GRD", "tone": "bad",
		"desc": "Always asking what's in it for him.",
		"effects": {}},
	{"id": "loyal", "name": "Loyal", "group": "money", "glyph": "LOY", "tone": "good",
		"desc": "Sticks with his program and his teammates.",
		"effects": {}},
	{"id": "quick_learner", "name": "Quick Learner", "group": "learning", "glyph": "QLN", "tone": "good",
		"desc": "Picks up new skills in a single session.",
		"effects": {"camp_gain": 0.25, "badge_learn": 0.25}},
	{"id": "slow_learner", "name": "Slow Learner", "group": "learning", "glyph": "SLN", "tone": "bad",
		"desc": "Needs to be shown twice. Or three times.",
		"effects": {"camp_gain": -0.20, "badge_learn": -0.25}},
	{"id": "gym_rat", "name": "Gym Rat", "group": "body", "glyph": "GYM", "tone": "good",
		"desc": "Lives in the weight room.",
		"effects": {"decline": -0.20, "stats": {"strength": 0.50, "speed": 0.10}}},
	{"id": "soft", "name": "Soft", "group": "body", "glyph": "SFT", "tone": "bad",
		"desc": "Avoids the hard areas and the weight room.",
		"effects": {"stats": {"strength": -0.30, "compete": -0.10}}},
	{"id": "early_bloomer", "name": "Early Bloomer", "group": "bloom", "glyph": "EB", "tone": "neutral",
		"desc": "Grew up fast. Peaks early, fades early.",
		"effects": {"peak_shift": -2}},
	{"id": "late_bloomer", "name": "Late Bloomer", "group": "bloom", "glyph": "LB", "tone": "neutral",
		"desc": "Keeps getting better long after his peers stop.",
		"effects": {"peak_shift": 2}},
	{"id": "showboat", "name": "Showboat", "group": "team", "glyph": "SHW", "tone": "neutral",
		"desc": "Plays for the highlight reel.",
		"effects": {"stats": {"creativity": 0.25}}},
	{"id": "team_player", "name": "Team Player", "group": "team", "glyph": "TMP", "tone": "good",
		"desc": "Makes the players around him better.",
		"effects": {"stats": {"awareness": 0.15}}},
	{"id": "rink_rat", "name": "Rink Rat", "group": "", "glyph": "RNK", "tone": "good",
		"desc": "Grew up on the outdoor rink with a puck on his stick.",
		"effects": {"stats": {"hand_eye": 0.30, "creativity": 0.20}}},
	{"id": "iron_man", "name": "Iron Man", "group": "", "glyph": "IRN", "tone": "good",
		"desc": "Never misses a game. Ages like oak.",
		"effects": {"decline": -0.35, "consistency": 0.05}},
	{"id": "enforcer", "name": "Enforcer", "group": "fists", "glyph": "ENF", "tone": "neutral",
		"desc": "Drops the gloves to stand up for his teammates.",
		"effects": {"stats": {"strength": 0.20, "compete": 0.10}}},
	{"id": "gentleman", "name": "Gentleman", "group": "fists", "glyph": "GNT", "tone": "good",
		"desc": "Never fights and rarely takes a penalty.",
		"effects": {"consistency": 0.03}},
	{"id": "agitator", "name": "Agitator", "group": "", "glyph": "AGT", "tone": "neutral",
		"desc": "Gets under opponents' skin. They take dumb penalties around him.",
		"effects": {"stats": {"compete": 0.15}}},
	# Earned only: handed out by results at big tournaments (see TournamentRunner).
	{"id": "clutch", "name": "Clutch", "group": "pressure", "glyph": "CLU", "tone": "good", "earned": true,
		"desc": "Made his name on the big stage. Wants the puck when it matters.",
		"effects": {"big_game": 0.06}},
	{"id": "choker", "name": "Shrinks", "group": "pressure", "glyph": "SHR", "tone": "bad", "earned": true,
		"desc": "Came up small when his country needed him. It's in his head now.",
		"effects": {"big_game": -0.06}},
	{"id": "battle_tested", "name": "Battle-Tested", "group": "", "glyph": "BTL", "tone": "good", "earned": true,
		"desc": "Has a medal around his neck and knows what winning takes.",
		"effects": {"consistency": 0.05, "stats": {"compete": 0.15}}}
]

## Traits ARE the personality. Each one pushes four hidden drives up or down
## from a neutral 0.5; the sim reads them through axis(). A player with no
## traits sits at AXIS_BASE (average).
##   work_ethic - growth speed, slower decline, camp gains, badge learning
##   composure  - fewer penalties, steadier finishing, slower decline
##   leadership - leans badge learning toward defensive-brain badges
##   greed      - leans badge learning toward scoring badges
const TRAIT_AXES := {
	"ambitious": {"work_ethic": 0.10, "greed": 0.15},
	"content": {"work_ethic": -0.05, "greed": -0.15},
	"diligent": {"work_ethic": 0.30},
	"lazy": {"work_ethic": -0.30},
	"bossy": {"leadership": 0.30},
	"shy": {"leadership": -0.25},
	"calm": {"composure": 0.30},
	"hot_headed": {"composure": -0.30},
	"greedy": {"greed": 0.30},
	"loyal": {"greed": -0.25},
	"gym_rat": {"work_ethic": 0.10},
	"soft": {"work_ethic": -0.05},
	"showboat": {"greed": 0.10, "composure": -0.05},
	"team_player": {"leadership": 0.15, "greed": -0.10},
	"rink_rat": {"work_ethic": 0.05},
	"iron_man": {"work_ethic": 0.05, "composure": 0.05},
	"enforcer": {"composure": -0.10, "leadership": 0.10},
	"gentleman": {"composure": 0.20},
	"agitator": {"composure": -0.05}
}
## Neutral values (matched to the old rolled averages so the sim stays calibrated).
const AXIS_BASE := {"work_ethic": 0.60, "composure": 0.55, "leadership": 0.50, "greed": 0.35}
## What the hidden drives do, in words, when a trait pushes them up or down.
const AXIS_EFFECT_UP := {
	"work_ethic": "Works hard: improves faster everywhere",
	"composure": "Keeps his head: fewer penalties, cooler finishing",
	"leadership": "A leader: drawn to smart defensive badges",
	"greed": "Wants the spotlight: drawn to scoring badges"
}
const AXIS_EFFECT_DOWN := {
	"work_ethic": "Coasts: improves slower everywhere",
	"composure": "Loses his cool: more penalties",
	"leadership": "Follows rather than leads",
	"greed": "Puts the team first"
}
const AXIS_NAMES := {"work_ethic": "work ethic", "composure": "composure", "leadership": "leadership", "greed": "greed"}
const STAT_NAMES := {"speed": "Speed", "strength": "Strength", "hand_eye": "Hand-Eye", "creativity": "Creativity",
	"awareness": "Awareness", "compete": "Compete"}

## Starting traits: U18 players (and every newgen) get 2; adults get 3 or 4.
const YOUTH_START_TRAITS := 2
const ADULT_START_TRAITS := [3, 4]

static var _by_id: Dictionary = {}


static func get_definition(trait_id: String) -> Dictionary:
	if _by_id.is_empty():
		for definition in TRAITS:
			_by_id[String(definition["id"])] = definition
	return _by_id.get(trait_id, {})


static func is_earned(trait_id: String) -> bool:
	return bool(get_definition(trait_id).get("earned", false))


## Personality traits held (max MAX_TRAITS).
static func personality(player) -> Array:
	var out: Array = []
	for t in player.character_traits:
		if not is_earned(String(t)):
			out.append(String(t))
	return out


## Earned performance traits held (max MAX_EARNED).
static func earned(player) -> Array:
	var out: Array = []
	for t in player.character_traits:
		if is_earned(String(t)):
			out.append(String(t))
	return out


static func has_personality_room(player) -> bool:
	return personality(player).size() < MAX_TRAITS


static func can_add(player, trait_id: String) -> bool:
	var definition := get_definition(trait_id)
	if definition.is_empty():
		return false
	var held: Array = player.character_traits
	if held.has(trait_id):
		return false
	if is_earned(trait_id):
		if earned(player).size() >= MAX_EARNED:
			return false
	elif personality(player).size() >= MAX_TRAITS:
		return false
	var group := String(definition.get("group", ""))
	if group == "":
		return true
	for other_id in held:
		if String(get_definition(String(other_id)).get("group", "")) == group:
			return false
	return true


## Adds a trait if allowed. Returns true when added.
static func try_add(player, trait_id: String) -> bool:
	if not can_add(player, trait_id):
		return false
	player.character_traits.append(trait_id)
	var definition := get_definition(trait_id)
	var effects: Dictionary = definition.get("effects", {})
	if effects.has("consistency"):
		player.consistency = clampf(float(player.consistency) + float(effects["consistency"]), 0.05, 0.99)
	return true


## Gives an earned trait. It replaces its opposite (a Clutch performance wipes
## out Shrinks, and the reverse), otherwise needs a free slot. True if gained.
static func award(player, trait_id: String) -> bool:
	if player.character_traits.has(trait_id):
		return false
	var group := String(get_definition(trait_id).get("group", ""))
	if group != "":
		for other_id in player.character_traits.duplicate():
			if String(get_definition(String(other_id)).get("group", "")) == group:
				player.character_traits.erase(other_id)
				player.character_traits.append(trait_id)
				return true
	return try_add(player, trait_id)


## Sum of one numeric effect across all of a player's traits.
static func effect(player, key: String) -> float:
	var total := 0.0
	for trait_id in player.character_traits:
		var effects: Dictionary = get_definition(String(trait_id)).get("effects", {})
		total += float(effects.get(key, 0.0))
	return total


## Extra growth multiplier for one stat (e.g. Gym Rat on strength).
static func stat_bias(player, stat_name: String) -> float:
	var total := 0.0
	for trait_id in player.character_traits:
		var effects: Dictionary = get_definition(String(trait_id)).get("effects", {})
		var stats: Dictionary = effects.get("stats", {})
		total += float(stats.get(stat_name, 0.0))
	return total


## Starting traits for a newly generated player, weighted by personality.
static func roll_starting_traits(player, rng: RandomNumberGenerator) -> Array:
	player.character_traits = []
	var count := YOUTH_START_TRAITS
	if int(player.age) >= 18:
		count = int(ADULT_START_TRAITS[rng.randi_range(0, ADULT_START_TRAITS.size() - 1)])
	for _i in range(count):
		var trait_id := pick_weighted_trait(player, rng)
		if trait_id == "":
			break
		try_add(player, trait_id)
	return player.character_traits


## Picks a trait the player could gain, weighted by personality. "" if none fit.
static func pick_weighted_trait(player, rng: RandomNumberGenerator, only_ids: Array = []) -> String:
	var ids: Array = []
	var weights: Array = []
	for definition in TRAITS:
		var trait_id := String(definition["id"])
		if not only_ids.is_empty() and not only_ids.has(trait_id):
			continue
		if not can_add(player, trait_id) or bool(definition.get("earned", false)):
			continue
		var w := _personality_weight(player, trait_id)
		if w <= 0.0:
			continue
		ids.append(trait_id)
		weights.append(w)
	if ids.is_empty():
		return ""
	return String(ids[_weighted_index(rng, weights)])


static func _personality_weight(player, trait_id: String) -> float:
	match trait_id:
		"enforcer":
			# Mostly big, strong players.
			return 0.15 + 0.5 * clampf((float(player.get_attribute("strength", 50.0)) - 55.0) / 30.0, 0.0, 1.0)
		"gentleman", "agitator":
			return 0.45
		"soft", "iron_man":
			return 0.5
		"early_bloomer", "late_bloomer", "showboat":
			return 0.8
		"quick_learner", "slow_learner", "rink_rat":
			return 0.7
		_:
			return 1.0


## Hidden drive (0..1) built from the player's traits. 0.5 = average.
static func axis(player, key: String) -> float:
	var total := float(AXIS_BASE.get(key, 0.5))
	for trait_id in player.character_traits:
		total += float((TRAIT_AXES.get(String(trait_id), {}) as Dictionary).get(key, 0.0))
	return clampf(total, 0.05, 0.95)


## Plain-language lines (at most two): what a trait does to the player and in games.
## Deliberately vague ("grows faster", "much faster") but always true.
## Most noticeable effects first: game behaviour, peak age, stats, development, drives.
static func describe(trait_id: String) -> Array[String]:
	var out: Array[String] = []
	var effects: Dictionary = get_definition(trait_id).get("effects", {})
	match trait_id:
		"calm":
			out.append("Rarely takes penalties")
		"hot_headed":
			out.append("Takes a lot of penalties")
		"enforcer":
			out.append("Fights often, and learns fighter badges")
		"gentleman":
			out.append("Never fights")
		"agitator":
			out.append("Opponents take more penalties when he's on the ice")
	if effects.has("big_game"):
		out.append("Plays %s in tournament games" % ("better" if float(effects["big_game"]) > 0.0 else "worse"))
	if bool(get_definition(trait_id).get("earned", false)):
		out.append("Only earned at big tournaments")
	if effects.has("peak_shift"):
		out.append("Peaks %s" % ("later" if int(effects["peak_shift"]) > 0 else "earlier"))
	var stats: Dictionary = effects.get("stats", {})
	var stat_names: Array = stats.keys()
	stat_names.sort_custom(func(a, b) -> bool: return absf(float(stats[a])) > absf(float(stats[b])))
	for stat_name in stat_names:
		out.append("%s %s" % [String(STAT_NAMES.get(String(stat_name), String(stat_name))), _grows(float(stats[stat_name]))])
	if effects.has("camp_gain"):
		out.append("Gets %s out of camps" % _more_less(float(effects["camp_gain"])))
	if effects.has("age_growth"):
		out.append("Develops %s as he grows up" % _faster_slower(float(effects["age_growth"])))
	if effects.has("decline"):
		var d := float(effects["decline"])
		if d < 0.0:
			out.append("Ages %s" % ("very well" if d <= -0.3 else ("well" if d <= -0.12 else "a little better")))
		else:
			out.append("Declines %ssooner with age" % _degree(d))
	if effects.has("badge_learn"):
		out.append("Learns new badges %s" % ("more easily" if float(effects["badge_learn"]) > 0.0 else "with difficulty"))
	if effects.has("consistency"):
		out.append("%s from game to game" % ("Steadier" if float(effects["consistency"]) > 0.0 else "Streakier"))
	var axes: Dictionary = TRAIT_AXES.get(trait_id, {})
	for key in axes.keys():
		var line := String((AXIS_EFFECT_UP if float(axes[key]) > 0.0 else AXIS_EFFECT_DOWN).get(String(key), ""))
		if line != "":
			out.append(line)
	if out.is_empty():
		out.append("No effect on development or games yet")
	return out.slice(0, 2)


static func _degree(v: float) -> String:
	var a := absf(v)
	if a >= 0.3:
		return "much "
	if a < 0.12:
		return "slightly "
	return ""


static func _more_less(v: float) -> String:
	return _degree(v) + ("more" if v > 0.0 else "less")


static func _faster_slower(v: float) -> String:
	return _degree(v) + ("faster" if v > 0.0 else "slower")


static func _grows(v: float) -> String:
	return "grows " + _faster_slower(v)


static func _weighted_index(rng: RandomNumberGenerator, weights: Array) -> int:
	var total := 0.0
	for w in weights:
		total += float(w)
	var roll := rng.randf() * total
	var acc := 0.0
	for i in range(weights.size()):
		acc += float(weights[i])
		if roll < acc:
			return i
	return weights.size() - 1
