class_name QuickSim
extends RefCounted
## Fast game engine for every game in the world.
##
## Instead of resolving ~350 puck events, a game is played in 25-second time
## slices. Before the game each player is rated once from his stats and badges;
## in each slice the units on the ice set how many shots each side gets
## (random, around an expected number), how likely each shot is to go in, and
## whether a penalty is called. Individual stats are handed out from those
## ratings, so stronger players shoot, score and set up more.
##
## Same API and match data as MatchEngine, so the Match Center can show it:
##   start_match / step (one slice) / sim_period / sim_to_end / box_score
## For background games, pass {"feed": false} to skip the play-by-play text.
##
## Shot quality: the units on the ice also decide WHERE shots come from. Each shot is
## low, medium or high danger, rolled from the attackers' chance creation (playmaking,
## hands, speed) against the defenders' suppression (awareness, speed, compete). The
## tier sets the base odds; shooter vs goalie then matters more on the best chances.
## Saves on outside shots can leave a rebound (a high-danger second chance).
##
## Pressure: a meter swings between the teams every slice. Out-chancing the other side
## pushes it your way; past HEMMED the other team is pinned in: you get more shots and
## better ones, they can't get a change, and they live on counters (breakaways).
##
## Tuning (model, even teams): 3.1 goals and 34 shots per team, .908 save %, 22% of
## shots high-danger making 45% of goals, 0.4 breakaways a team, about 4 minutes a game
## pinned in each way.

const SLICE_SECONDS := 25.0
const PERIOD_SECONDS := 1200.0
const OT_SECONDS := 300.0
const REGULATION_PERIODS := 3

## Shots per second for one team at even strength, even matchup (about 30.5 a game).
const BASE_SHOTS_PER_SEC := 30.5 / 3600.0
## Shot volume: x e^(K * rating gap / 10). A 10-point edge = about 8% more shots.
const K_SHOT := 0.08
## Finishing: logit shift per 10 points of shooter-vs-goalie gap.
const K_FINISH := 0.15
## Base finishing (kept for the shootout).
const BASE_GOAL_LOGIT := -2.337
## ---- Shot quality ----------------------------------------------------------------
## Low / medium / high danger: share of shots at an even matchup, how the share moves
## per 10 points of creation-vs-suppression edge, base goal odds (logit), and how much
## shooter-vs-goalie counts on that kind of shot.
const TIER_SHARE := [0.50, 0.35, 0.15]
const TIER_Q := [-0.35, 0.0, 0.45]
const TIER_LOGIT := [-3.62, -2.47, -1.52]
const TIER_FINISH := [0.6, 1.0, 1.4]
const TIER_NAMES := ["low", "medium", "high"]
## Power play and 3-on-3 chances are better (in 10-point edge units).
const PP_QUALITY := 1.0
const TWO_MAN_QUALITY := 1.8
const THREE_ON_THREE_QUALITY := 1.0
## Rebounds after saves on low/medium shots; weaker goalies give up more.
const REBOUND_BASE := 0.05
const REBOUND_PER_GOALIE_POINT := 0.003
## ---- Pressure and counters ----------------------------------------------------------
## Each slice: pressure = pressure x KEEP + PUSH x tanh(edge / 20) + noise.
const PRESSURE_KEEP := 0.55
const PRESSURE_PUSH := 0.25
const PRESSURE_NOISE := 0.30
## Past this, the other team is pinned in.
const HEMMED := 0.55
const HEMMED_SHOTS := 0.7
const HEMMED_QUALITY := 1.5
const HEMMED_AGAINST_SHOTS := 0.6
## A pinned team can't get off the ice: most of their changes don't happen.
const HEMMED_NO_CHANGE := 0.7
## Breakaways: a small chance any slice, much more when you're pinned in and someone gets loose.
const BREAKAWAY_BASE := 0.0025
const BREAKAWAY_HEMMED := 0.02
const BREAKAWAY_LOGIT := -1.0
const BREAKAWAY_FINISH := 1.6
## Tired defenders suppress less the longer a shift runs past 45 seconds.
const LONG_SHIFT_FADE := 0.006
## ---- Volatility: things ratings don't decide --------------------------------
## Every shot has at least this chance to go in (deflections, bad bounces)...
const FLUKE_GOAL_FLOOR := 0.01
## ...and the rest is the ratings contest, scaled into the remaining range.
const CONTESTED_SHARE := 0.95
## Nightly form (in goal-logit units): a goalie can steal a game or get shelled,
## a shooter can be hot, a whole team can come out flat.
const GOALIE_NIGHT_SD := 0.25
const SHOOTER_NIGHT_SD := 0.15
const TEAM_NIGHT_SD := 0.10
## A goalie who has allowed this many, on a bad save %, gets pulled for the backup.
const HOOK_GOALS := 4
const HOOK_SAVE_PCT := 0.750
## Trailing by 1-2 late in the 3rd: pull the goalie for an extra attacker.
const PULL_GOALIE_SECONDS := 90.0
const EXTRA_ATTACKER_SHOT_MULT := 1.4
const EMPTY_NET_GOAL_CHANCE := 0.55
## Minor penalties per team per game (before discipline).
const BASE_PENALTIES_PER_SEC := 3.1 / 3600.0
const DOUBLE_MINOR_CHANCE := 0.06
## Special teams.
const PP_SHOT_MULT := 1.9
const PK_SHOT_MULT := 0.45
const PP_GOAL_LOGIT := 0.35
const TWO_MAN_SHOT_MULT := 3.0
const TWO_MAN_GOAL_LOGIT := 0.6
const FOUR_ON_FOUR_SHOT_MULT := 1.05
const THREE_ON_THREE_SHOT_MULT := 1.3
const THREE_ON_THREE_GOAL_LOGIT := 0.2
## Home ice and score effects (trailing teams push, leading teams sit back late).
const HOME_SHOT_MULT := 1.03
const TRAILING_SHOT_MULT := 1.15
const LEADING_SHOT_MULT := 0.90
## Shot share: forwards take most shots.
const FORWARD_SHOT_WEIGHT := 1.6
const DEFENCE_SHOT_WEIGHT := 1.0
## Assists per goal (NHL: about 1.7).
const PRIMARY_ASSIST_CHANCE := 0.92
const SECONDARY_ASSIST_CHANCE := 0.75
const FACEOFFS_PER_SEC := 60.0 / 3600.0
## Ice time.
const FORWARD_SHIFT := 45.0
const DEFENCE_SHIFT := 50.0
const LINE_SHARES := [0.34, 0.29, 0.21, 0.16]
const PAIR_SHARES := [0.39, 0.34, 0.27]
const SHOOTOUT_ROUNDS := 3
const PERIOD_NAMES := ["", "1st", "2nd", "3rd", "OT", "2OT", "3OT", "4OT"]
## Fights: about 0.15 a game between ordinary rosters, many more with enforcers dressed.
## Each fighter gets 5 minutes (offsetting, no power play); the winner's team gets a
## push for the rest of the period (more shots), bigger with a Spark Plug.
const BASE_FIGHTS_PER_SEC := 0.1 / 3600.0
const FIGHT_MOMENTUM := 0.05
## Agitators on the ice make the other team take more penalties (+30% each).
const AGITATOR_DRAW := 0.30
const MINOR_PENALTIES := ["Tripping", "Hooking", "Slashing", "Holding", "Interference",
	"Roughing", "High-sticking", "Cross-checking", "Holding the stick", "Delay of game"]

## Badge contributions to ratings (rating points per level-1 badge; level 2 = x1.6).
const OFFENSE_BADGES := {"sniper": 2.5, "creator": 3.0, "quick_hands": 2.5, "closer": 2.0, "net_driver": 2.0,
	"power_driver": 2.0, "burner": 2.5, "transition_operator": 2.5, "support_engine": 2.0}
const DEFENSE_BADGES := {"two_way_brain": 3.0, "disruptor": 2.5, "anchor": 3.0, "gap_control": 3.0,
	"shot_disruptor": 2.5, "board_battler": 2.0, "support_engine": 1.0}
const FINISH_BADGES := {"sniper": 4.5, "closer": 3.5, "quick_hands": 3.5, "net_driver": 2.5, "power_driver": 1.5}
const PLAYMAKING_BADGES := {"creator": 4.0, "support_engine": 3.0, "transition_operator": 2.5, "quick_hands": 1.5}
## Chance creation (playmaking, hands, speed) and suppression (awareness, speed, compete).
const CREATE_BADGES := {"creator": 3.5, "quick_hands": 2.5, "transition_operator": 2.5, "burner": 2.5, "support_engine": 2.0}
const SUPPRESS_BADGES := {"gap_control": 3.5, "disruptor": 3.0, "two_way_brain": 2.5, "shot_disruptor": 2.5, "anchor": 2.0}
const GOALIE_BADGES := {"puck_reader": 4.0, "big_save": 5.0, "scrambler": 3.5}
const FACEOFF_BADGES := {"creator": 2.0, "quick_hands": 1.5, "two_way_brain": 1.0}

var _rng := RandomNumberGenerator.new()


func _init(seed_value: int = 0) -> void:
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value


# ======================================================================= ratings

static func player_ratings(p) -> Dictionary:
	var st: Dictionary = p.core_stats
	var speed := float(st.get("speed", 50.0))
	var strength := float(st.get("strength", 50.0))
	var hands := float(st.get("hand_eye", 50.0))
	var creativity := float(st.get("creativity", 50.0))
	var awareness := float(st.get("awareness", 50.0))
	var compete := float(st.get("compete", 50.0))
	if String(p.position) == "G":
		return {"goalie": hands * 0.45 + awareness * 0.35 + speed * 0.20 + _badge_points(p, GOALIE_BADGES)}
	var r := {
		"offense": hands * 0.30 + creativity * 0.25 + speed * 0.20 + awareness * 0.15 + strength * 0.10 + _badge_points(p, OFFENSE_BADGES),
		"defense": awareness * 0.35 + compete * 0.25 + strength * 0.20 + speed * 0.20 + _badge_points(p, DEFENSE_BADGES),
		"finish": hands * 0.70 + creativity * 0.15 + compete * 0.15 + _badge_points(p, FINISH_BADGES),
		"playmaking": creativity * 0.50 + awareness * 0.35 + hands * 0.15 + _badge_points(p, PLAYMAKING_BADGES),
		"faceoff": hands * 0.45 + strength * 0.30 + awareness * 0.25 + _badge_points(p, FACEOFF_BADGES),
		"create": creativity * 0.40 + hands * 0.35 + speed * 0.25 + _badge_points(p, CREATE_BADGES),
		"suppress": awareness * 0.45 + speed * 0.30 + compete * 0.25 + _badge_points(p, SUPPRESS_BADGES),
		"speed": speed,
		"discipline": _discipline(p)
	}
	var fight := _fight_profile(p)
	r["fight_will"] = fight["will"]
	r["fight_skill"] = fight["skill"]
	r["spark"] = fight["spark"]
	r["agitator"] = 1.0 if p.has_character_trait("agitator") else 0.0
	# Precomputed pick weights (who shoots, who gets assists).
	var position_weight := DEFENCE_SHOT_WEIGHT if String(p.position) in ["LD", "RD"] else FORWARD_SHOT_WEIGHT
	r["shot_w"] = maxf(1.0, float(r["finish"]) + float(r["offense"]) - 60.0) * position_weight
	r["assist_w"] = maxf(1.0, float(r["playmaking"]) - 30.0)
	return r


static func _badge_points(p, table: Dictionary) -> float:
	var total := 0.0
	for badge_id in table.keys():
		var level := int(p.badge_levels.get(badge_id, 0))
		if level >= 2:
			total += float(table[badge_id]) * 1.6
		elif level == 1:
			total += float(table[badge_id])
	return total


## How willing a player is to drop the gloves, how well he fights, and his Spark Plug level.
static func _fight_profile(p) -> Dictionary:
	var will := 0.15
	if p.has_character_trait("enforcer"):
		will += 1.0
	if p.has_character_trait("hot_headed"):
		will += 0.35
	if p.has_character_trait("agitator"):
		will += 0.25
	will *= lerpf(1.4, 0.7, float(p.trait_axis("composure")))
	if p.has_character_trait("gentleman"):
		will *= 0.05
	var heavy := int(p.badge_levels.get("heavyweight", 0))
	if heavy > 0:
		will += 0.4
	var skill := float(p.get_attribute("strength", 50.0)) * 0.6 + float(p.get_attribute("compete", 50.0)) * 0.25
	if p.has_method("get_weight_kg"):
		skill += (float(p.get_weight_kg()) - 88.0) * 0.4
	skill += 10.0 * (1.6 if heavy >= 2 else (1.0 if heavy == 1 else 0.0))
	var spark_level := int(p.badge_levels.get("spark_plug", 0))
	return {"will": will, "skill": skill, "spark": 1.6 if spark_level >= 2 else (1.0 if spark_level == 1 else 0.0)}


## Penalty rate multiplier: hot heads take more, calm players fewer.
static func _discipline(p) -> float:
	var d := lerpf(0.8, 1.25, clampf((float(p.get_attribute("compete", 50.0)) - 40.0) / 50.0, 0.0, 1.0))
	d *= lerpf(1.35, 0.75, float(p.trait_axis("composure")))
	if p.has_character_trait("hot_headed"):
		d *= 1.6
	if p.has_character_trait("calm"):
		d *= 0.7
	return d


# ======================================================================= setup

## Picks a 20-player game roster (4 C, 4 LW, 4 RW, 3 LD, 3 RD, 2 G) from a
## nation's or club's players, best first. Short positions are filled with the
## best remaining skaters, so small nations can still ice a team.
const ROSTER_NEEDS := {"C": 4, "LW": 4, "RW": 4, "LD": 3, "RD": 3, "G": 2}
const ROSTER_SIZE := 20

static func pick_game_roster(players: Array) -> Array:
	var sorted := players.duplicate()
	sorted.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
	var taken := {}
	var roster: Array = []
	for position in ROSTER_NEEDS.keys():
		var need := int(ROSTER_NEEDS[position])
		for p in sorted:
			if need <= 0:
				break
			if String(p.position) == String(position) and not taken.has(p):
				roster.append(p)
				taken[p] = true
				need -= 1
	for p in sorted:
		if roster.size() >= ROSTER_SIZE:
			break
		if String(p.position) != "G" and not taken.has(p):
			roster.append(p)
			taken[p] = true
	return roster

## ======================================================================
## Game state lives in typed arrays indexed by "slot" (one slot per dressed
## player, both teams) and by side (0 = home, 1 = away). This is several
## times faster in GDScript than nested Dictionaries. The match Dictionary
## handed to callers wraps it and is refreshed by _sync() after each call.
## ======================================================================

const SIDES := ["home", "away"]

class Game:
	var players: Array = []
	var side_of := PackedInt32Array()
	var is_d := PackedByteArray()
	var is_g := PackedByteArray()
	var is_c := PackedByteArray()
	# ratings
	var off := PackedFloat32Array()
	var dfn := PackedFloat32Array()
	var fin := PackedFloat32Array()
	var fo := PackedFloat32Array()
	var disc := PackedFloat32Array()
	var fwill := PackedFloat32Array()
	var fskill := PackedFloat32Array()
	var spark := PackedFloat32Array()
	var agit := PackedFloat32Array()
	var fights := PackedInt32Array()
	var shot_w := PackedFloat32Array()
	var assist_w := PackedFloat32Array()
	var goalie_r := PackedFloat32Array()
	var form := PackedFloat32Array()
	var create := PackedFloat32Array()
	var supp := PackedFloat32Array()
	var spd := PackedFloat32Array()
	# player stats
	var g := PackedInt32Array()
	var a := PackedInt32Array()
	var pm := PackedInt32Array()
	var shots := PackedInt32Array()
	var pim := PackedInt32Array()
	var fow := PackedInt32Array()
	var fol := PackedInt32Array()
	var sa := PackedInt32Array()
	var sv := PackedInt32Array()
	var ga := PackedInt32Array()
	var toi := PackedFloat32Array()
	var energy := PackedFloat32Array()
	var decision: Array = []
	# lineups as slot lists, per side
	var lines: Array = [[], []]
	var pairs: Array = [[], []]
	var pp_units: Array = [[], []]
	var pk_units: Array = [[], []]
	var goalies: Array = [PackedInt32Array(), PackedInt32Array()]
	# Line and pair chemistry (0-1), per side.
	var line_chem: Array = [PackedFloat32Array(), PackedFloat32Array()]
	var pair_chem: Array = [PackedFloat32Array(), PackedFloat32Array()]
	var dressed_skaters: Array = [PackedInt32Array(), PackedInt32Array()]
	# on ice
	var unit: Array = [PackedInt32Array(), PackedInt32Array()]
	var unit_off := PackedFloat32Array([50.0, 50.0])
	var unit_def := PackedFloat32Array([50.0, 50.0])
	var unit_disc := PackedFloat32Array([1.0, 1.0])
	var unit_create := PackedFloat32Array([50.0, 50.0])
	var unit_supp := PackedFloat32Array([50.0, 50.0])
	# Pressure meter: + = home pressing, - = away pressing (-1..1).
	var pressure := 0.0
	var t_hd := PackedInt32Array([0, 0])
	var t_breakaways := PackedInt32Array([0, 0])
	var t_hemmed := PackedFloat32Array([0.0, 0.0])
	var unit_center := PackedInt32Array([-1, -1])
	var fwd_line := PackedInt32Array([0, 0])
	var def_pair := PackedInt32Array([0, 0])
	var special := PackedInt32Array([0, 0])
	var shift_f := PackedFloat32Array([0.0, 0.0])
	var shift_d := PackedFloat32Array([0.0, 0.0])
	var line_toi: Array = [PackedFloat32Array([0, 0, 0, 0]), PackedFloat32Array([0, 0, 0, 0])]
	var pair_toi: Array = [PackedFloat32Array([0, 0, 0]), PackedFloat32Array([0, 0, 0])]
	var strength := PackedInt32Array([5, 5])
	# penalty box: per side, remaining seconds of each penalty
	var box: Array = [PackedFloat32Array(), PackedFloat32Array()]
	# team / game
	var names: Array = ["", ""]
	var score := PackedInt32Array([0, 0])
	var t_shots := PackedInt32Array([0, 0])
	var t_pp_goals := PackedInt32Array([0, 0])
	var t_pp_opps := PackedInt32Array([0, 0])
	var t_pim := PackedInt32Array([0, 0])
	var t_fow := PackedInt32Array([0, 0])
	var team_form := PackedFloat32Array([1.0, 1.0])
	# Fight momentum: shot multiplier for the rest of the period it was won in.
	var momentum := PackedFloat32Array([1.0, 1.0])
	var momentum_period := PackedInt32Array([0, 0])
	var t_fights := 0
	# Heated rivalries: up to twice the fights.
	var fight_mult := 1.0
	# Head coach effect per side: offence and defence multipliers.
	var coach_off := PackedFloat32Array([1.0, 1.0])
	var coach_def := PackedFloat32Array([1.0, 1.0])
	var goalie_index := PackedInt32Array([0, 0])
	var goalie_pulled := PackedByteArray([0, 0])
	var period := 1
	var clock := 1200.0
	var phase := "in_play"
	var final_type := ""
	var overtime := "shootout"
	var with_feed := true
	var big_game := false
	var slices := 0
	var goals: Array = []
	var penalties: Array = []
	var feed: Array = []
	var shootout: Dictionary = {}


func start_match(home_name: String, home_players: Array, away_name: String, away_players: Array, options: Dictionary = {}) -> Dictionary:
	var lineups := {
		"home": options.get("home_lineup", MatchEngine.auto_lineup(home_players)),
		"away": options.get("away_lineup", MatchEngine.auto_lineup(away_players))
	}
	var gm := Game.new()
	gm.names = [home_name, away_name]
	gm.overtime = String(options.get("overtime", "shootout"))
	gm.with_feed = bool(options.get("feed", true))
	# Tournament games: Clutch players rise, chokers shrink.
	gm.big_game = bool(options.get("big_game", false))
	gm.fight_mult = 1.0 + clampf(float(options.get("rivalry_heat", 0.0)), 0.0, 100.0) / 100.0
	if options.has("home_coach") or options.has("away_coach"):
		var fights := 1.0
		for s in range(2):
			var effect := Coaches.game_effect(options.get(SIDES[s] + "_coach", {}), gm.big_game)
			gm.coach_off[s] = float(effect["off"])
			gm.coach_def[s] = float(effect["def"])
			fights = maxf(fights, float(effect["fights"]))
		gm.fight_mult *= fights
	gm.clock = PERIOD_SECONDS
	var slot_of := {}
	for s in range(2):
		var lineup: Dictionary = lineups[SIDES[s]]
		gm.team_form[s] = exp(_rng.randfn(0.0, TEAM_NIGHT_SD))
		for p in _dressed_players(lineup):
			slot_of[p] = gm.players.size()
			_add_slot(gm, p, s)
		gm.lines[s] = _slots(lineup["lines"], slot_of)
		gm.pairs[s] = _slots(lineup["pairs"], slot_of)
		gm.pp_units[s] = _slots(lineup["pp_units"], slot_of)
		gm.pk_units[s] = _slots(lineup["pk_units"], slot_of)
		var chem: Dictionary = lineup.get("chem", {})
		if chem.is_empty():
			chem = LineChemistry.of_lineup(lineup)
		gm.line_chem[s] = PackedFloat32Array(chem.get("lines", []) as Array)
		gm.pair_chem[s] = PackedFloat32Array(chem.get("pairs", []) as Array)
		var gl := PackedInt32Array()
		for p in lineup["goalies"]:
			gl.append(int(slot_of[p]))
		gm.goalies[s] = gl
		var dk := PackedInt32Array()
		for i in range(gm.players.size()):
			if gm.side_of[i] == s and gm.is_g[i] == 0:
				dk.append(i)
		gm.dressed_skaters[s] = dk
	_build_units(gm)
	var m := {"engine": "quick", "game": gm, "lineups": lineups, "names": {"home": home_name, "away": away_name},
		"sim": {"score": {"home": 0, "away": 0}, "event_number": 0}}
	_feed(gm, "period", -1, "Puck drop: %s at %s." % [away_name, home_name], gm.clock)
	_sync(m)
	return m


func _add_slot(gm: Game, p, s: int) -> void:
	var r := player_ratings(p)
	if gm.big_game:
		var bg := 1.0 + CharacterTraits.effect(p, "big_game")
		if bg != 1.0:
			for key in ["offense", "defense", "finish", "goalie"]:
				if r.has(key):
					r[key] = float(r[key]) * bg
	var goalie := String(p.position) == "G"
	gm.players.append(p)
	gm.side_of.append(s)
	gm.is_d.append(1 if String(p.position) in ["LD", "RD"] else 0)
	gm.is_g.append(1 if goalie else 0)
	gm.is_c.append(1 if String(p.position) == "C" else 0)
	gm.off.append(float(r.get("offense", 0.0)))
	gm.dfn.append(float(r.get("defense", 0.0)))
	gm.fin.append(float(r.get("finish", 0.0)))
	gm.fo.append(float(r.get("faceoff", 0.0)))
	gm.disc.append(float(r.get("discipline", 0.0)))
	gm.fwill.append(float(r.get("fight_will", 0.0)))
	gm.fskill.append(float(r.get("fight_skill", 0.0)))
	gm.spark.append(float(r.get("spark", 0.0)))
	gm.agit.append(float(r.get("agitator", 0.0)))
	gm.fights.append(0)
	gm.shot_w.append(float(r.get("shot_w", 0.0)))
	gm.assist_w.append(float(r.get("assist_w", 0.0)))
	gm.goalie_r.append(float(r.get("goalie", 0.0)))
	gm.create.append(float(r.get("create", 50.0)))
	gm.supp.append(float(r.get("suppress", 50.0)))
	gm.spd.append(float(r.get("speed", 50.0)))
	gm.form.append(_rng.randfn(0.0, GOALIE_NIGHT_SD if goalie else SHOOTER_NIGHT_SD))
	# Packed arrays are values in GDScript, so each one is appended directly.
	gm.g.append(0)
	gm.a.append(0)
	gm.pm.append(0)
	gm.shots.append(0)
	gm.pim.append(0)
	gm.fow.append(0)
	gm.fol.append(0)
	gm.sa.append(0)
	gm.sv.append(0)
	gm.ga.append(0)
	gm.toi.append(0.0)
	gm.energy.append(100.0)
	gm.decision.append("")


## Player groups (lines, pairs, units) as lists of slots.
static func _slots(groups: Array, slot_of: Dictionary) -> Array:
	var out: Array = []
	for group in groups:
		var list := PackedInt32Array()
		for p in group:
			if slot_of.has(p):
				list.append(int(slot_of[p]))
		out.append(list)
	return out


## One-call background game: returns the finished match (no play-by-play text).
func play(home_name: String, home_players: Array, away_name: String, away_players: Array, options: Dictionary = {}) -> Dictionary:
	var opts := options.duplicate()
	if not opts.has("feed"):
		opts["feed"] = false
	var m := start_match(home_name, home_players, away_name, away_players, opts)
	sim_to_end(m)
	return m


func _dressed_players(lineup: Dictionary) -> Array:
	var dressed: Array = []
	for group in [lineup["lines"], lineup["pairs"]]:
		for unit in group:
			for p in unit:
				if not dressed.has(p):
					dressed.append(p)
	for gl in lineup["goalies"]:
		if not dressed.has(gl):
			dressed.append(gl)
	return dressed


# ======================================================================= play

func is_final(m: Dictionary) -> bool:
	return (m["game"] as Game).phase == "final"


## One 25-second slice (or an intermission / shootout step). Returns new feed entries.
func step(m: Dictionary) -> Array:
	var gm: Game = m["game"]
	var feed_start := gm.feed.size()
	_step(gm)
	_sync(m)
	return gm.feed.slice(feed_start)


func sim_period(m: Dictionary) -> Array:
	var gm: Game = m["game"]
	var feed_start := gm.feed.size()
	if gm.phase == "intermission":
		_step(gm)
	var period := gm.period
	var guard := 0
	while gm.phase == "in_play" and gm.period == period and guard < 1000:
		_step(gm)
		guard += 1
	if gm.phase == "shootout":
		_step(gm)
	_sync(m)
	return gm.feed.slice(feed_start)


func sim_to_end(m: Dictionary) -> Array:
	var gm: Game = m["game"]
	var feed_start := gm.feed.size()
	var guard := 0
	while gm.phase != "final" and guard < 5000:
		_step(gm)
		guard += 1
	_sync(m)
	return gm.feed.slice(feed_start)


func _step(gm: Game) -> void:
	match gm.phase:
		"final":
			return
		"intermission":
			_start_next_period(gm)
		"shootout":
			_run_shootout(gm)
		_:
			_play_slice(gm)


func _play_slice(gm: Game) -> void:
	var seconds := minf(SLICE_SECONDS, gm.clock)
	var slice_start := gm.clock
	gm.slices += 1
	_update_goalie_pulls(gm, slice_start)

	_update_pressure(gm, seconds)

	# Most slices have 0-1 events; collect (time, kind, side) and play them in order.
	var times := PackedFloat32Array()
	var kinds := PackedInt32Array()   # 0 = shot, 1 = penalty, 2 = fight, 3 = breakaway
	var sides := PackedInt32Array()
	# Fights happen at even strength in regulation, mostly when a willing player is out.
	if gm.strength[0] == 5 and gm.strength[1] == 5 and gm.period <= REGULATION_PERIODS:
		if _rng.randf() < BASE_FIGHTS_PER_SEC * gm.fight_mult * seconds * (_unit_fight_will(gm, 0) + _unit_fight_will(gm, 1)):
			times.append(_rng.randf() * seconds)
			kinds.append(2)
			sides.append(0)
	for s in range(2):
		# Agitators on the other side draw penalties.
		var drawn := 1.0
		for i in gm.unit[1 - s]:
			drawn += AGITATOR_DRAW * gm.agit[i]
		if _rng.randf() < BASE_PENALTIES_PER_SEC * gm.unit_disc[s] * drawn * seconds:
			times.append(_rng.randf() * seconds)
			kinds.append(1)
			sides.append(s)
		var n := _poisson(_expected_shots(gm, s, seconds))
		for _i in range(n):
			times.append(_rng.randf() * seconds)
			kinds.append(0)
			sides.append(s)
		# Counters: someone gets loose behind the defence (most of all when pinned in).
		if gm.strength[s] >= gm.strength[1 - s] and gm.goalie_pulled[1 - s] == 0:
			var chance := BREAKAWAY_BASE + (BREAKAWAY_HEMMED if _pressure_for(gm, 1 - s) > HEMMED else 0.0)
			if _rng.randf() < chance * seconds / SLICE_SECONDS:
				times.append(_rng.randf() * seconds)
				kinds.append(3)
				sides.append(s)
	var count := times.size()
	if count > 0:
		var order := range(count)
		if count > 1:
			order.sort_custom(func(x, y) -> bool: return times[x] < times[y])
		for idx in order:
			if gm.phase != "in_play":
				break
			var at := slice_start - times[idx]
			if kinds[idx] == 3:
				_breakaway(gm, sides[idx], at)
			elif kinds[idx] == 2:
				_fight(gm, at)
			elif kinds[idx] == 1:
				_call_penalty(gm, sides[idx], at)
			else:
				_take_shot(gm, sides[idx], at)

	if gm.phase != "in_play":
		return
	_faceoffs(gm, seconds)
	_tick(gm, seconds)
	if gm.clock <= 0.0:
		_end_period(gm)
	else:
		_change_lines(gm)


func _expected_shots(gm: Game, s: int, seconds: float) -> float:
	var o := 1 - s
	var lam := BASE_SHOTS_PER_SEC * seconds * exp(K_SHOT * (gm.unit_off[s] - gm.unit_def[o]) / 10.0)
	var mine := gm.strength[s]
	var theirs := gm.strength[o]
	if mine > theirs:
		lam *= TWO_MAN_SHOT_MULT if mine - theirs >= 2 else PP_SHOT_MULT
	elif mine < theirs:
		lam *= PK_SHOT_MULT
	elif mine == 4:
		lam *= FOUR_ON_FOUR_SHOT_MULT
	elif mine == 3:
		lam *= THREE_ON_THREE_SHOT_MULT
	lam *= gm.team_form[s]
	if gm.momentum_period[s] == gm.period:
		lam *= gm.momentum[s]
	if gm.goalie_pulled[s] == 1:
		lam *= EXTRA_ATTACKER_SHOT_MULT
	var press := _pressure_for(gm, s)
	if press > HEMMED:
		lam *= 1.0 + HEMMED_SHOTS * (press - HEMMED) / (1.0 - HEMMED) + 0.15
	elif -press > HEMMED:
		lam *= HEMMED_AGAINST_SHOTS
	if s == 0:
		lam *= HOME_SHOT_MULT
	if gm.period == REGULATION_PERIODS:
		var diff := gm.score[s] - gm.score[o]
		if diff < 0 and diff >= -2:
			lam *= TRAILING_SHOT_MULT
		elif diff > 0 and diff <= 2:
			lam *= LEADING_SHOT_MULT
	return lam


func _take_shot(gm: Game, s: int, at: float) -> void:
	var o := 1 - s
	var shooter := _pick(gm.unit[s], gm.shot_w, -1)
	if shooter < 0:
		return
	var goalie := _goalie(gm, o)
	gm.t_shots[s] += 1
	gm.shots[shooter] += 1
	if goalie < 0 and gm.goalie_pulled[o] == 1:
		if _rng.randf() < EMPTY_NET_GOAL_CHANCE:
			_score_goal(gm, s, shooter, -1, at, true)
		elif gm.with_feed:
			_feed(gm, "shot", s, "%s fires at the empty net and misses." % _name(gm, shooter), at)
		return
	var tier := _shot_tier(gm, s)
	if _resolve_shot(gm, s, shooter, goalie, tier, at):
		return
	# An outside shot that's saved can leave a rebound for someone else.
	if tier < 2 and goalie >= 0 and gm.phase == "in_play":
		var rebound := REBOUND_BASE + REBOUND_PER_GOALIE_POINT * maxf(0.0, 70.0 - gm.goalie_r[goalie])
		if _rng.randf() < rebound:
			var second := _pick(gm.unit[s], gm.shot_w, shooter)
			if second >= 0:
				gm.t_shots[s] += 1
				gm.shots[second] += 1
				_resolve_shot(gm, s, second, goalie, 2, at, "rebound")


## Low (0), medium (1) or high (2) danger, from creation vs suppression, the
## situation and pressure.
func _shot_tier(gm: Game, s: int) -> int:
	var o := 1 - s
	var q := (gm.unit_create[s] - gm.unit_supp[o] * _fatigue(gm, o)) / 10.0
	var mine := gm.strength[s]
	var theirs := gm.strength[o]
	if mine > theirs:
		q += TWO_MAN_QUALITY if mine - theirs >= 2 else PP_QUALITY
	elif mine == 3 and theirs == 3:
		q += THREE_ON_THREE_QUALITY
	var press := _pressure_for(gm, s)
	if press > HEMMED:
		q += HEMMED_QUALITY * press
	var weights: Array = []
	var total := 0.0
	for t in range(3):
		var w := float(TIER_SHARE[t]) * exp(float(TIER_Q[t]) * q)
		weights.append(w)
		total += w
	var roll := _rng.randf() * total
	for t in range(3):
		roll -= float(weights[t])
		if roll <= 0.0:
			return t
	return 2


## One shot at a goalie: true if it went in.
func _resolve_shot(gm: Game, s: int, shooter: int, goalie: int, tier: int, at: float, how: String = "") -> bool:
	var goalie_rating := 55.0 if goalie < 0 else gm.goalie_r[goalie]
	var finish_k := K_FINISH * (BREAKAWAY_FINISH if how == "breakaway" else float(TIER_FINISH[tier]))
	var logit := (BREAKAWAY_LOGIT if how == "breakaway" else float(TIER_LOGIT[tier])) \
		+ finish_k * (gm.fin[shooter] - goalie_rating) / 10.0 + gm.form[shooter]
	if goalie >= 0:
		logit -= gm.form[goalie]
		gm.sa[goalie] += 1
	if tier == 2:
		gm.t_hd[s] += 1
		# A big chance swings the play.
		gm.pressure = clampf(gm.pressure + (0.12 if s == 0 else -0.12), -1.0, 1.0)
	if _rng.randf() < FLUKE_GOAL_FLOOR + (1.0 - FLUKE_GOAL_FLOOR) / (1.0 + exp(-logit)):
		if gm.with_feed and how != "":
			_feed(gm, "info", s, "%s %s!" % [_name(gm, shooter), "buries the rebound" if how == "rebound" else "scores on the breakaway"], at)
		_score_goal(gm, s, shooter, goalie, at, false)
		gm.pressure = 0.0
		return true
	if goalie >= 0:
		gm.sv[goalie] += 1
	if gm.with_feed:
		_feed(gm, "shot", s, _shot_text(gm, shooter, goalie, tier, how), at)
	return false


func _shot_text(gm: Game, shooter: int, goalie: int, tier: int, how: String) -> String:
	var keeper := _name(gm, goalie) if goalie >= 0 else "the goalie"
	if how == "rebound":
		return "%s jumps on the rebound, but %s scrambles across." % [_name(gm, shooter), keeper]
	if how == "breakaway":
		return "%s is in alone... %s stops him!" % [_name(gm, shooter), keeper]
	var texts: Array = []
	match tier:
		0:
			texts = ["%s fires from the point, %s sees it all the way.", "%s wrister from the outside, easy for %s.",
				"%s tries a bad-angle shot; %s covers up."]
		1:
			texts = ["%s snap shot from the circle, saved by %s.", "%s one-timer from the top of the circle, %s with the glove.",
				"%s shot through traffic, %s finds it."]
		_:
			texts = ["%s alone in the slot... robbed by %s!", "%s one-timer backdoor, %s goes post to post!",
				"%s backhand in tight, %s gets the pad on it!"]
	return String(texts[_rng.randi_range(0, texts.size() - 1)]) % [_name(gm, shooter), keeper]


## A breakaway: the quickest of the unit (weighted by speed and finishing) goes in alone.
func _breakaway(gm: Game, s: int, at: float) -> void:
	var o := 1 - s
	var weights := PackedFloat32Array()
	weights.resize(gm.players.size())
	for i in gm.unit[s]:
		weights[i] = maxf(1.0, gm.spd[i] - 40.0) * maxf(1.0, gm.fin[i] - 40.0) * (0.3 if gm.is_d[i] == 1 else 1.0)
	var skater := _pick(gm.unit[s], weights, -1)
	if skater < 0:
		return
	var goalie := _goalie(gm, o)
	gm.t_breakaways[s] += 1
	gm.t_shots[s] += 1
	gm.shots[skater] += 1
	if gm.with_feed:
		_feed(gm, "info", s, "Turnover! %s breaks away!" % _name(gm, skater), at)
	if not _resolve_shot(gm, s, skater, goalie, 2, at, "breakaway"):
		# The counter takes the sting out of the pressure.
		gm.pressure *= 0.5


## How much side s is pressing (0..1; negative when it's being pressed).
func _pressure_for(gm: Game, s: int) -> float:
	return gm.pressure if s == 0 else -gm.pressure


## Defenders who've been out too long suppress less.
func _fatigue(gm: Game, s: int) -> float:
	return clampf(1.0 - LONG_SHIFT_FADE * maxf(0.0, gm.shift_f[s] - FORWARD_SHIFT), 0.7, 1.0)


## The pressure meter moves toward whoever is out-chancing the other side.
func _update_pressure(gm: Game, seconds: float) -> void:
	var edge := (gm.unit_create[0] - gm.unit_supp[1] * _fatigue(gm, 1)) - (gm.unit_create[1] - gm.unit_supp[0] * _fatigue(gm, 0))
	var k := seconds / SLICE_SECONDS
	var before := gm.pressure
	gm.pressure = clampf(gm.pressure * pow(PRESSURE_KEEP, k) + PRESSURE_PUSH * k * tanh(edge / 20.0) + _rng.randfn(0.0, PRESSURE_NOISE * sqrt(k)), -1.0, 1.0)
	for s in range(2):
		if _pressure_for(gm, s) > HEMMED:
			gm.t_hemmed[s] += seconds
	if gm.with_feed:
		var now_side := 0 if gm.pressure > HEMMED else (1 if gm.pressure < -HEMMED else -1)
		var was_side := 0 if before > HEMMED else (1 if before < -HEMMED else -1)
		if now_side >= 0 and now_side != was_side:
			_feed(gm, "info", now_side, "%s have %s hemmed in their own end!" % [String(gm.names[now_side]), String(gm.names[1 - now_side])], gm.clock)


func _score_goal(gm: Game, s: int, shooter: int, goalie: int, at: float, empty_net: bool) -> void:
	var o := 1 - s
	var mine := gm.strength[s]
	var theirs := gm.strength[o]
	gm.score[s] += 1
	gm.g[shooter] += 1
	if goalie >= 0:
		gm.ga[goalie] += 1
	var assist_names: Array = []
	if _rng.randf() < PRIMARY_ASSIST_CHANCE:
		var first := _pick(gm.unit[s], gm.assist_w, shooter)
		if first >= 0:
			gm.a[first] += 1
			assist_names.append(_name(gm, first))
			if _rng.randf() < SECONDARY_ASSIST_CHANCE:
				var second := _pick2(gm.unit[s], gm.assist_w, shooter, first)
				if second >= 0:
					gm.a[second] += 1
					assist_names.append(_name(gm, second))
	var label := "EV"
	if empty_net:
		label = "EN"
	elif mine > theirs:
		label = "PP"
		gm.t_pp_goals[s] += 1
	elif mine < theirs:
		label = "SH"
	if label != "PP":
		for i in gm.unit[s]:
			gm.pm[i] += 1
		for i in gm.unit[o]:
			gm.pm[i] -= 1
	if gm.with_feed:
		var clock := _clock_text(at)
		gm.goals.append({"period": gm.period, "clock": clock, "side": SIDES[s], "scorer": _name(gm, shooter),
			"assists": assist_names, "strength": label})
		var tag := "" if label == "EV" else " (%s)" % label
		var assists_text := "unassisted" if assist_names.is_empty() else "assists: " + ", ".join(assist_names)
		_feed(gm, "goal", s, "GOAL%s %s! %s (%s). %s" % [tag, String(gm.names[s]), _name(gm, shooter), assists_text, _score_text(gm)], at)
	if label == "PP":
		_release_on_pp_goal(gm, o, at)
	if gm.period > REGULATION_PERIODS:
		_finish(gm, "OT")
		return
	if goalie >= 0:
		_maybe_hook_goalie(gm, o, goalie, at)
	_update_goalie_pulls(gm, at)


## Rough night: a goalie who has given up HOOK_GOALS on a bad save % is replaced.
func _maybe_hook_goalie(gm: Game, s: int, goalie: int, at: float) -> void:
	var gl: PackedInt32Array = gm.goalies[s]
	if gl.size() < 2 or gm.goalie_index[s] != 0:
		return
	if gm.ga[goalie] >= HOOK_GOALS and float(gm.sv[goalie]) / float(maxi(1, gm.sa[goalie])) < HOOK_SAVE_PCT:
		gm.goalie_index[s] = 1
		if gm.with_feed:
			_feed(gm, "info", s, "%s pulls %s. %s takes over in goal." % [String(gm.names[s]), _name(gm, goalie), _name(gm, gl[1])], at)


## Late in the 3rd, a team down by 1 or 2 pulls its goalie; he returns once the deficit is gone.
func _update_goalie_pulls(gm: Game, at: float) -> void:
	var late := gm.period == REGULATION_PERIODS and at <= PULL_GOALIE_SECONDS
	for s in range(2):
		var deficit := gm.score[1 - s] - gm.score[s]
		var should_pull := late and deficit >= 1 and deficit <= 2 and _goalie_of_record(gm, s) >= 0
		if should_pull and gm.goalie_pulled[s] == 0:
			gm.goalie_pulled[s] = 1
			if gm.with_feed:
				_feed(gm, "info", s, "%s pulls the goalie for an extra attacker." % String(gm.names[s]), at)
		elif not should_pull and gm.goalie_pulled[s] == 1:
			gm.goalie_pulled[s] = 0


## The most willing skater on the ice for a side (goalies don't count).
func _unit_fight_will(gm: Game, s: int) -> float:
	var best := 0.0
	for i in gm.unit[s]:
		if gm.is_g[i] == 0:
			best = maxf(best, gm.fwill[i])
	return best


## Two players drop the gloves: 5 minutes each, and the winner's team gets a push.
func _fight(gm: Game, at: float) -> void:
	var fighters := PackedInt32Array([-1, -1])
	for s in range(2):
		var pool := PackedInt32Array()
		var weights := PackedFloat32Array()
		for i in gm.unit[s]:
			if gm.is_g[i] == 0 and gm.fwill[i] > 0.0:
				pool.append(i)
				weights.append(gm.fwill[i] * gm.fwill[i])
		if pool.is_empty():
			return
		var total := 0.0
		for w in weights:
			total += w
		var r := _rng.randf() * total
		fighters[s] = pool[pool.size() - 1]
		for k in range(pool.size()):
			r -= weights[k]
			if r <= 0.0:
				fighters[s] = pool[k]
				break
	var a := fighters[0]
	var b := fighters[1]
	var home_wins := _rng.randf() < 1.0 / (1.0 + exp(-(gm.fskill[a] - gm.fskill[b]) / 8.0))
	var w := 0 if home_wins else 1
	var winner := a if home_wins else b
	for i in [a, b]:
		gm.pim[i] += 5
		gm.fights[i] += 1
	gm.t_pim[0] += 5
	gm.t_pim[1] += 5
	gm.t_fights += 1
	gm.momentum[w] = 1.0 + FIGHT_MOMENTUM * (1.0 + gm.spark[winner])
	gm.momentum_period[w] = gm.period
	gm.momentum_period[1 - w] = 0
	if gm.with_feed:
		for i in [a, b]:
			gm.penalties.append({"period": gm.period, "clock": _clock_text(at), "side": SIDES[gm.side_of[i]],
				"player": _name(gm, i), "infraction": "Fighting", "minutes": 5})
		_feed(gm, "penalty", w, "FIGHT! %s and %s drop the gloves. %s gets the better of it, and %s get a lift." % [
			_name(gm, a), _name(gm, b), _name(gm, winner), String(gm.names[w])], at)


func _call_penalty(gm: Game, s: int, at: float) -> void:
	var box: PackedFloat32Array = gm.box[s]
	if box.size() >= 2:
		return
	var culprit := _pick(gm.unit[s], gm.disc, -1)
	if culprit < 0:
		return
	var minutes := 4 if _rng.randf() < DOUBLE_MINOR_CHANCE else 2
	# The end-of-slice tick takes off the whole slice; add back the part before the call.
	box.append(float(minutes * 60) + (gm.clock - at))
	gm.box[s] = box
	gm.pim[culprit] += minutes
	gm.t_pim[s] += minutes
	gm.t_pp_opps[1 - s] += 1
	if gm.with_feed:
		var infraction := String(MINOR_PENALTIES[_rng.randi_range(0, MINOR_PENALTIES.size() - 1)])
		gm.penalties.append({"period": gm.period, "clock": _clock_text(at), "side": SIDES[s],
			"player": _name(gm, culprit), "infraction": infraction, "minutes": minutes})
		_feed(gm, "penalty", s, "PENALTY %s: %s, %d minutes for %s." % [String(gm.names[s]), _name(gm, culprit), minutes, infraction.to_lower()], at)
	gm.special[0] = 0
	gm.special[1] = 0
	_build_units(gm)


func _release_on_pp_goal(gm: Game, s: int, at: float) -> void:
	var box: PackedFloat32Array = gm.box[s]
	if box.is_empty():
		return
	if box[0] > 120.0:
		box[0] = 120.0
	else:
		box.remove_at(0)
		if gm.with_feed:
			_feed(gm, "info", s, "%s back to full strength." % String(gm.names[s]), at)
	gm.box[s] = box
	_build_units(gm)


func _faceoffs(gm: Game, seconds: float) -> void:
	var n := _poisson(FACEOFFS_PER_SEC * seconds)
	if n <= 0:
		return
	var hc := gm.unit_center[0]
	var ac := gm.unit_center[1]
	if hc < 0 or ac < 0:
		return
	var p_home := clampf(0.5 + (gm.fo[hc] - gm.fo[ac]) / 80.0, 0.25, 0.75)
	for _i in range(n):
		if _rng.randf() < p_home:
			gm.fow[hc] += 1
			gm.fol[ac] += 1
			gm.t_fow[0] += 1
		else:
			gm.fow[ac] += 1
			gm.fol[hc] += 1
			gm.t_fow[1] += 1


func _tick(gm: Game, seconds: float) -> void:
	gm.clock -= seconds
	var box_changed := false
	for s in range(2):
		for i in gm.unit[s]:
			gm.toi[i] += seconds
		var goalie := _goalie(gm, s)
		if goalie >= 0:
			gm.toi[goalie] += seconds
		if gm.with_feed:
			# Energy is only shown in the Match Center; background games skip it.
			for i in gm.dressed_skaters[s]:
				gm.energy[i] = clampf(gm.energy[i] + 0.30 * seconds, 5.0, 100.0)
			for i in gm.unit[s]:
				gm.energy[i] = clampf(gm.energy[i] - 0.85 * seconds, 5.0, 100.0)
		gm.shift_f[s] += seconds
		gm.shift_d[s] += seconds
		if gm.strength[0] == 5 and gm.strength[1] == 5:
			var lt: PackedFloat32Array = gm.line_toi[s]
			lt[gm.fwd_line[s] % lt.size()] += seconds
			gm.line_toi[s] = lt
			var pt: PackedFloat32Array = gm.pair_toi[s]
			pt[gm.def_pair[s] % pt.size()] += seconds
			gm.pair_toi[s] = pt
		var box: PackedFloat32Array = gm.box[s]
		if not box.is_empty():
			var still := PackedFloat32Array()
			for remaining in box:
				if remaining - seconds > 0.0:
					still.append(remaining - seconds)
				elif gm.with_feed:
					_feed(gm, "info", s, "%s back to full strength." % String(gm.names[s]), gm.clock)
			if still.size() != box.size():
				box_changed = true
			gm.box[s] = still
	if box_changed:
		_build_units(gm)


# ======================================================================= lines

func _compute_strength(gm: Game) -> void:
	var three_on_three := gm.period > REGULATION_PERIODS and gm.overtime == "shootout"
	for s in range(2):
		var mine: int = gm.box[s].size()
		var theirs: int = gm.box[1 - s].size()
		if three_on_three:
			# A 3-on-3 penalty gives the other side an extra skater instead.
			gm.strength[s] = clampi(3 + mini(theirs, 2), 3, 5)
		else:
			gm.strength[s] = clampi(5 - mine, 3, 5)


func _build_units(gm: Game) -> void:
	_compute_strength(gm)
	for s in range(2):
		var mine := gm.strength[s]
		var theirs := gm.strength[1 - s]
		var pool := PackedInt32Array()
		var chem_bonus := 0.0
		var pp: Array = gm.pp_units[s]
		var pk: Array = gm.pk_units[s]
		if mine > theirs and not pp.is_empty():
			pool = pp[gm.special[s] % pp.size()]
		elif mine < theirs and not pk.is_empty():
			pool = pk[gm.special[s] % pk.size()]
		else:
			var lines: Array = gm.lines[s]
			var pairs: Array = gm.pairs[s]
			var lc: PackedFloat32Array = gm.line_chem[s]
			var pc: PackedFloat32Array = gm.pair_chem[s]
			if not lines.is_empty():
				var li := gm.fwd_line[s] % lines.size()
				pool.append_array(lines[li])
				if li < lc.size():
					chem_bonus += LineChemistry.CHEM_BONUS * 0.5 * lc[li]
			if not pairs.is_empty():
				var pi := gm.def_pair[s] % pairs.size()
				pool.append_array(pairs[pi])
				if pi < pc.size():
					chem_bonus += LineChemistry.CHEM_BONUS * 0.5 * pc[pi]
		var unit := _trim(gm, pool, mine)
		gm.unit[s] = unit
		var off := 0.0
		var dfn := 0.0
		var dis := 0.0
		var cre := 0.0
		var sup := 0.0
		var center := -1
		var fallback := -1
		for i in unit:
			off += gm.off[i]
			dfn += gm.dfn[i]
			dis += gm.disc[i]
			cre += gm.create[i]
			sup += gm.supp[i]
			if center < 0 and gm.is_c[i] == 1:
				center = i
			if fallback < 0 and gm.is_d[i] == 0:
				fallback = i
		var n := float(maxi(1, unit.size()))
		gm.unit_off[s] = (off / n if not unit.is_empty() else 50.0) * (1.0 + chem_bonus) * gm.coach_off[s]
		gm.unit_def[s] = (dfn / n if not unit.is_empty() else 50.0) * (1.0 + chem_bonus) * gm.coach_def[s]
		gm.unit_disc[s] = dis / n if not unit.is_empty() else 1.0
		gm.unit_create[s] = (cre / n if not unit.is_empty() else 50.0) * (1.0 + chem_bonus) * gm.coach_off[s]
		gm.unit_supp[s] = (sup / n if not unit.is_empty() else 50.0) * (1.0 + chem_bonus) * gm.coach_def[s]
		if center < 0:
			center = fallback if fallback >= 0 else (unit[0] if not unit.is_empty() else -1)
		gm.unit_center[s] = center


## Cut a group to the skater count, keeping a defenceman or two.
func _trim(gm: Game, pool: PackedInt32Array, count: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	var want_d := 2 if count >= 4 else 1
	for i in pool:
		if result.size() >= want_d:
			break
		if gm.is_d[i] == 1:
			result.append(i)
	for i in pool:
		if result.size() >= count:
			break
		if gm.is_d[i] == 0:
			result.append(i)
	for i in pool:
		if result.size() >= count:
			break
		if not result.has(i):
			result.append(i)
	return result


func _change_lines(gm: Game) -> void:
	var changed := false
	for s in range(2):
		if gm.strength[s] != gm.strength[1 - s]:
			if gm.shift_f[s] >= 55.0:
				gm.special[s] += 1
				gm.shift_f[s] = 0.0
				gm.shift_d[s] = 0.0
				changed = true
			continue
		# Pinned in your own end: you can't get off the ice.
		if _pressure_for(gm, s) < -HEMMED and _rng.randf() < HEMMED_NO_CHANGE:
			continue
		if gm.shift_f[s] >= FORWARD_SHIFT:
			gm.fwd_line[s] = _next_group(gm.line_toi[s], LINE_SHARES, gm.fwd_line[s])
			gm.shift_f[s] = 0.0
			changed = true
		if gm.shift_d[s] >= DEFENCE_SHIFT:
			gm.def_pair[s] = _next_group(gm.pair_toi[s], PAIR_SHARES, gm.def_pair[s])
			gm.shift_d[s] = 0.0
			changed = true
	if changed:
		_build_units(gm)


func _next_group(toi: PackedFloat32Array, shares: Array, current: int) -> int:
	var total := 0.0
	for t in toi:
		total += t
	var best := (current + 1) % toi.size()
	var best_deficit := -INF
	for i in range(toi.size()):
		if i == current:
			continue
		var deficit := float(shares[i % shares.size()]) * (total + 60.0) - toi[i]
		if deficit > best_deficit:
			best_deficit = deficit
			best = i
	return best


## Slot of the goalie in net, or -1 when pulled / none.
func _goalie(gm: Game, s: int) -> int:
	if gm.goalie_pulled[s] == 1:
		return -1
	return _goalie_of_record(gm, s)


func _goalie_of_record(gm: Game, s: int) -> int:
	var gl: PackedInt32Array = gm.goalies[s]
	if gl.is_empty():
		return -1
	return gl[mini(gm.goalie_index[s], gl.size() - 1)]


# ======================================================================= periods

func _end_period(gm: Game) -> void:
	var tied := gm.score[0] == gm.score[1]
	_feed(gm, "period", -1, "End of the %s period. %s" % [period_name(gm.period), _score_text(gm)], 0.0)
	if gm.period < REGULATION_PERIODS:
		gm.phase = "intermission"
		return
	if not tied:
		_finish(gm, "REG" if gm.period == REGULATION_PERIODS else "OT")
		return
	match gm.overtime:
		"none":
			_finish(gm, "TIE")
		"shootout":
			if gm.period == REGULATION_PERIODS:
				gm.phase = "intermission"
			else:
				gm.phase = "shootout"
				_feed(gm, "period", -1, "Still tied after overtime. Shootout!", 0.0)
		_:
			gm.phase = "intermission"


func _start_next_period(gm: Game) -> void:
	gm.period += 1
	var overtime := gm.period > REGULATION_PERIODS
	var three_on_three := overtime and gm.overtime == "shootout"
	gm.clock = OT_SECONDS if three_on_three else PERIOD_SECONDS
	gm.phase = "in_play"
	gm.pressure = 0.0
	if gm.with_feed:
		for i in range(gm.energy.size()):
			gm.energy[i] = minf(100.0, gm.energy[i] + 45.0)
	gm.fwd_line = PackedInt32Array([0, 0])
	gm.def_pair = PackedInt32Array([0, 0])
	gm.shift_f = PackedFloat32Array([0.0, 0.0])
	gm.shift_d = PackedFloat32Array([0.0, 0.0])
	gm.goalie_pulled = PackedByteArray([0, 0])
	_build_units(gm)
	var label := "Start of the %s period." % period_name(gm.period)
	if three_on_three:
		label = "Overtime (3-on-3, sudden death)."
	elif overtime:
		label = "Overtime (sudden death)."
	_feed(gm, "period", -1, label, gm.clock)


func _finish(gm: Game, final_type: String) -> void:
	gm.phase = "final"
	gm.final_type = final_type
	var suffix: String = {"OT": " (OT)", "SO": " (SO)", "TIE": " (tie)"}.get(final_type, "")
	_feed(gm, "final", -1, "FINAL%s: %s" % [suffix, _score_text(gm)], 0.0)
	if gm.score[0] == gm.score[1]:
		return
	var winner := 0 if gm.score[0] > gm.score[1] else 1
	var wg := _goalie_of_record(gm, winner)
	var lg := _goalie_of_record(gm, 1 - winner)
	if wg >= 0:
		gm.decision[wg] = "W"
	if lg >= 0:
		gm.decision[lg] = "OTL" if final_type in ["OT", "SO"] else "L"


func _run_shootout(gm: Game) -> void:
	var made := PackedInt32Array([0, 0])
	var order: Array = []
	for s in range(2):
		var list: Array = Array(gm.dressed_skaters[s])
		list.sort_custom(func(x, y) -> bool: return gm.fin[x] > gm.fin[y])
		order.append(list)
	_feed(gm, "period", -1, "Shootout begins.", 0.0)
	var round_no := 0
	while round_no < 20:
		for s in [1, 0]:
			var list: Array = order[s]
			if list.is_empty():
				continue
			var shooter: int = list[round_no % list.size()]
			var goalie := _goalie_of_record(gm, 1 - s)
			var g_rating := 55.0 if goalie < 0 else gm.goalie_r[goalie]
			var scored := _rng.randf() < clampf(0.33 + (gm.fin[shooter] - g_rating) / 120.0, 0.15, 0.6)
			if scored:
				made[s] += 1
			_feed(gm, "shootout", s, "%s: %s %s." % [String(gm.names[s]), _name(gm, shooter), "SCORES" if scored else "is stopped"], 0.0)
		round_no += 1
		var gap := absi(made[0] - made[1])
		if round_no >= SHOOTOUT_ROUNDS and gap > 0:
			break
		if round_no < SHOOTOUT_ROUNDS and gap > SHOOTOUT_ROUNDS - round_no:
			break
	var winner := 0 if made[0] > made[1] else 1
	gm.shootout = {"home": made[0], "away": made[1], "winner": SIDES[winner]}
	gm.score[winner] += 1
	_finish(gm, "SO")


# ======================================================================= output

## Copies the typed game state into the plain match Dictionary that the
## Match Center and box score read. Called once per public call, not per slice.
func _sync(m: Dictionary) -> void:
	var gm: Game = m["game"]
	m["phase"] = gm.phase
	m["period"] = gm.period
	m["clock"] = gm.clock
	m["final_type"] = gm.final_type
	m["overtime"] = gm.overtime
	m["sim"]["score"] = {"home": gm.score[0], "away": gm.score[1]}
	m["sim"]["event_number"] = gm.slices
	m["team_stats"] = {}
	for s in range(2):
		m["team_stats"][SIDES[s]] = {"shots": gm.t_shots[s], "pp_goals": gm.t_pp_goals[s], "pp_opps": gm.t_pp_opps[s],
			"pim": gm.t_pim[s], "fow": gm.t_fow[s], "high_danger": gm.t_hd[s], "breakaways": gm.t_breakaways[s],
			"pinned_in": int(round(gm.t_hemmed[1 - s]))}
	m["pressure"] = gm.pressure
	var units := {"home": [], "away": []}
	for s in range(2):
		for i in gm.unit[s]:
			(units[SIDES[s]] as Array).append(gm.players[i])
	m["units"] = units
	var stats := {}
	var energy := {}
	for i in range(gm.players.size()):
		var p = gm.players[i]
		energy[int(p.id)] = gm.energy[i]
		stats[int(p.id)] = {"name": p.get_full_name(), "position": String(p.position), "side": SIDES[gm.side_of[i]],
			"g": gm.g[i], "a": gm.a[i], "pm": gm.pm[i], "shots": gm.shots[i], "pim": gm.pim[i], "toi": gm.toi[i],
			"fow": gm.fow[i], "fol": gm.fol[i], "sa": gm.sa[i], "sv": gm.sv[i], "ga": gm.ga[i], "decision": String(gm.decision[i]),
			"fights": gm.fights[i]}
	m["player_stats"] = stats
	m["energy"] = energy
	m["goals"] = gm.goals
	m["penalties"] = gm.penalties
	m["feed"] = gm.feed
	m["shootout"] = gm.shootout
	m["fights"] = gm.t_fights


func box_score(m: Dictionary) -> Dictionary:
	var teams := {}
	for side in SIDES:
		var skaters: Array = []
		var goalies: Array = []
		for pid in m["player_stats"].keys():
			var s: Dictionary = m["player_stats"][pid]
			if String(s["side"]) != side:
				continue
			if String(s["position"]) == "G":
				if int(s["sa"]) > 0 or float(s["toi"]) > 0.0:
					goalies.append(s)
			else:
				skaters.append(s)
		skaters.sort_custom(func(x, y) -> bool: return float(x["toi"]) > float(y["toi"]))
		var ts: Dictionary = m["team_stats"][side]
		teams[side] = {"name": String(m["names"][side]), "goals": int(m["sim"]["score"][side]), "shots": int(ts["shots"]),
			"pp": "%d/%d" % [int(ts["pp_goals"]), int(ts["pp_opps"])], "pim": int(ts["pim"]), "fow": int(ts["fow"]),
			"high_danger": int(ts.get("high_danger", 0)), "breakaways": int(ts.get("breakaways", 0)),
			"skaters": skaters, "goalies": goalies}
	return {"teams": teams, "goals": m["goals"], "penalties": m["penalties"], "shootout": m["shootout"], "status": period_label(m)}


func period_label(m: Dictionary) -> String:
	var gm: Game = m["game"]
	match gm.phase:
		"final":
			return "Final" + ("" if gm.final_type == "REG" else " (%s)" % gm.final_type)
		"intermission":
			return "End of %s" % period_name(gm.period)
		"shootout":
			return "Shootout"
	return "%s  %s" % [period_name(gm.period), _clock_text(gm.clock)]


func score_text(m: Dictionary) -> String:
	return _score_text(m["game"])


func _score_text(gm: Game) -> String:
	return "%s %d, %s %d" % [String(gm.names[1]), gm.score[1], String(gm.names[0]), gm.score[0]]


func strength_text(m: Dictionary) -> String:
	var gm: Game = m["game"]
	var home := gm.strength[0]
	var away := gm.strength[1]
	if home == away:
		return "%d on %d" % [home, away]
	var pp := 0 if home > away else 1
	return "%s power play (%d on %d)" % [String(gm.names[pp]), maxi(home, away), mini(home, away)]


func period_name(period: int) -> String:
	if period < PERIOD_NAMES.size():
		return String(PERIOD_NAMES[period])
	return "%dOT" % (period - REGULATION_PERIODS)


## Kept for the Match Center, which calls the full engine's private name.
func _period_name(period: int) -> String:
	return period_name(period)


func _feed(gm: Game, kind: String, s: int, text: String, clock_seconds: float) -> void:
	if not gm.with_feed and not (kind in ["period", "final"]):
		return
	gm.feed.append({"period": gm.period, "clock": _clock_text(clock_seconds), "type": kind,
		"side": SIDES[s] if s >= 0 else "", "text": text})


func _name(gm: Game, slot: int) -> String:
	return gm.players[slot].get_full_name()


static func _clock_text(seconds: float) -> String:
	var s := maxi(0, int(ceil(seconds)))
	return "%d:%02d" % [s / 60, s % 60]


# ======================================================================= random helpers

func _poisson(lam: float) -> int:
	if lam <= 0.0:
		return 0
	var limit := exp(-lam)
	var k := 0
	var p := _rng.randf()
	while p > limit and k < 30:
		k += 1
		p *= _rng.randf()
	return k


## Weighted pick of a slot from `slots`, weight from `weights`, skipping `exclude`.
func _pick(slots: PackedInt32Array, weights: PackedFloat32Array, exclude: int) -> int:
	var total := 0.0
	for i in slots:
		if i != exclude:
			total += maxf(0.0001, weights[i])
	if total <= 0.0:
		return -1
	var roll := _rng.randf() * total
	var last := -1
	for i in slots:
		if i == exclude:
			continue
		last = i
		roll -= maxf(0.0001, weights[i])
		if roll <= 0.0:
			return i
	return last


func _pick2(slots: PackedInt32Array, weights: PackedFloat32Array, exclude_a: int, exclude_b: int) -> int:
	var rest := PackedInt32Array()
	for i in slots:
		if i != exclude_a and i != exclude_b:
			rest.append(i)
	return _pick(rest, weights, -1)
