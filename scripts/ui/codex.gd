class_name Codex
extends RefCounted
## Reference text for the player card's info pages: every character trait and
## every badge, what it means and what it does to the player and in games.
## Game effects are read straight from the QuickSim tables, so they stay true
## if the sim is retuned.

const BADGE_DESC := {
	"burner": "Explosive skater. Wins races to loose pucks and drives the rush.",
	"creator": "Playmaker who sees passes nobody else does.",
	"sniper": "Pure shooter. Picks corners from anywhere.",
	"power_driver": "Takes the puck to the net through bodies.",
	"quick_hands": "Dangles in tight spaces and finishes in close.",
	"closer": "Wants the puck when the game is on the line.",
	"two_way_brain": "Reads the play at both ends of the ice.",
	"disruptor": "Breaks up plays with an active stick and quick feet.",
	"anchor": "Calm, positional defender the pairing is built around.",
	"transition_operator": "Moves the puck up ice fast and clean.",
	"support_engine": "Always an option, always in support of the puck.",
	"net_driver": "Lives at the top of the crease. Screens, tips, rebounds.",
	"gap_control": "Kills rushes by closing the gap early.",
	"board_battler": "Wins the puck along the walls.",
	"shot_disruptor": "Blocks shots and takes away lanes.",
	"puck_reader": "Goalie who reads the shooter and is already there.",
	"big_save": "Goalie who makes the save that shouldn't be possible.",
	"scrambler": "Goalie who never gives up on a play. Second and third saves."
}

const RATING_NAMES := [
	["OFFENSE_BADGES", "Offense"],
	["DEFENSE_BADGES", "Defense"],
	["FINISH_BADGES", "Finishing"],
	["PLAYMAKING_BADGES", "Playmaking"],
	["FACEOFF_BADGES", "Faceoffs"],
	["GOALIE_BADGES", "Goaltending"]
]

const SKILL_INTRO := "Skill badges are learned abilities. Each player has 8 badge slots split between skill and tendency slots. Badges have three levels: bronze, silver and gold, each stronger than the last."
const TENDENCY_INTRO := "Tendency badges are habits: how a player likes to play. They use the tendency slots. Badges have three levels: bronze, silver and gold."
const TRAIT_INTRO := "Traits are the player's personality (max 4, most show by his early 20s). Opposites like Bossy and Shy can't be held together. Traits shape how fast he develops, how he plays and which badges he picks up. Clutch, Shrinks and Battle-Tested are earned at big tournaments and have their own slots."


## {"skill": [...], "tendency": [...]} of badge definitions, skaters then goalies.
static func badges_by_type() -> Dictionary:
	var out := {"skill": [], "tendency": []}
	for d in BadgeLibrary.SKATER_BADGES + BadgeLibrary.FIGHTER_BADGES + BadgeLibrary.GOALIE_BADGES:
		(out[String(d.get("slot_type", "skill"))] as Array).append(d)
	return out


## What a badge boost to each game rating looks like in words.
const RATING_WORDS := {
	"OFFENSE_BADGES": "Creates more offence",
	"DEFENSE_BADGES": "Defends better",
	"FINISH_BADGES": "Finishes better",
	"PLAYMAKING_BADGES": "Sets up more goals",
	"FACEOFF_BADGES": "Wins more faceoffs",
	"GOALIE_BADGES": "Stops more pucks"
}


## Plain lines for one badge: game effects, which stats help learn it, which camps teach it.
## Vague on purpose ("finishes much better"), but read from the real sim tables.
static func describe_badge(badge_id: String) -> Array[String]:
	var out: Array[String] = []
	var tables := {
		"OFFENSE_BADGES": QuickSim.OFFENSE_BADGES, "DEFENSE_BADGES": QuickSim.DEFENSE_BADGES,
		"FINISH_BADGES": QuickSim.FINISH_BADGES, "PLAYMAKING_BADGES": QuickSim.PLAYMAKING_BADGES,
		"FACEOFF_BADGES": QuickSim.FACEOFF_BADGES, "GOALIE_BADGES": QuickSim.GOALIE_BADGES
	}
	# Line 1: what it does in games (top two effects). Line 2: where it's learned.
	var found: Array = []
	for key in RATING_WORDS.keys():
		var table: Dictionary = tables[String(key)]
		if table.has(badge_id):
			found.append([float(table[badge_id]), String(RATING_WORDS[key])])
	found.sort_custom(func(a, b) -> bool: return float(a[0]) > float(b[0]))
	var parts: Array = []
	for i in range(mini(2, found.size())):
		var v := float(found[i][0])
		var words := String(found[i][1])
		if v >= 4.0:
			words = words.replace("better", "much better").replace("more ", "a lot more ")
		elif v < 2.0:
			words += " a little"
		parts.append(words if i == 0 else words.to_lower())
	if not parts.is_empty():
		out.append(" and ".join(parts))
	for d in BadgeLibrary.FIGHTER_BADGES:
		if String(d["id"]) == badge_id:
			out.append(String(d["desc"]))
	var camps: Array = []
	for camp_type in BadgeLibrary.CAMP_BADGE_FOCUS.keys():
		if (BadgeLibrary.CAMP_BADGE_FOCUS[camp_type] as Array).has(badge_id):
			camps.append(String(camp_type))
	if not camps.is_empty():
		out.append("Taught at %s camps" % " and ".join(camps))
	return out
