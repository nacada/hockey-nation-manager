class_name MatchEngine
extends RefCounted
## A full hockey game built around the existing event state machine
## (TestGameSimulator): three 20-minute periods on a clock, 4 forward lines,
## 3 defence pairs and a goalie, line changes, fatigue, penalties and power
## plays, overtime and a shootout, plus a full box score and play-by-play feed.
##
## The same match can be played three ways:
##   step(match)        one event at a time (watch live)
##   sim_period(match)  to the end of the current period (period summaries)
##   sim_to_end(match)  straight to the final (instant result)
## Each returns the new play-by-play entries.

const TestGameSimulatorScript = preload("res://scripts/sim/test_game_simulator.gd")
const BadgeLibraryScript = preload("res://scripts/sim/badge_library.gd")

const PERIOD_SECONDS := 1200
const OT_SECONDS := 300
const REGULATION_PERIODS := 3

## Seconds of game time each kind of event takes, [min, max].
## TIME_SCALE stretches all of them; raise it for fewer events (and goals) per game.
const EVENT_SECONDS := {
	"faceoff": [3.0, 8.0],
	"loose_puck": [8.0, 18.0],
	"breakout": [10.0, 22.0],
	"turnover": [6.0, 14.0],
	"rush": [8.0, 18.0],
	"cycle": [18.0, 40.0],
	"chance": [6.0, 14.0],
	"shot": [4.0, 10.0],
	"high_danger_shot": [3.0, 8.0]
}
const TIME_SCALE := 0.80

## Shift targets (seconds) and how ice time is shared between lines / pairs.
const FORWARD_SHIFT := 45.0
const DEFENCE_SHIFT := 52.0
const SPECIAL_TEAMS_SHIFT := 55.0
const LINE_SHARES := [0.34, 0.29, 0.21, 0.16]
const PAIR_SHARES := [0.39, 0.34, 0.27]

## Fatigue: energy 0-100. Drain on ice, recover on the bench.
const ENERGY_DRAIN_PER_SEC := 0.55
const ENERGY_RECOVER_PER_SEC := 0.30
const ENERGY_INTERMISSION_RECOVER := 45.0

## Penalties: chance per event that the team without the puck takes a minor.
const PENALTY_CHANCE := 0.027
const ATTACKER_PENALTY_SHARE := 0.25
const DOUBLE_MINOR_CHANCE := 0.06
const MINOR_PENALTIES := ["Tripping", "Hooking", "Slashing", "Holding", "Interference",
	"Roughing", "High-sticking", "Cross-checking", "Holding the stick", "Delay of game"]

const SHOOTOUT_ROUNDS := 3
const SHOOTOUT_SHOOTER_STATS := {"hand_eye": 0.5, "creativity": 0.5}
const SHOOTOUT_GOALIE_STATS := {"hand_eye": 0.5, "speed": 0.3, "awareness": 0.2}
const PERIOD_NAMES := ["", "1st", "2nd", "3rd", "OT", "2OT", "3OT", "4OT"]

var _sim
var _badges = BadgeLibraryScript.new()
var _rng := RandomNumberGenerator.new()


func _init(seed_value: int = 0) -> void:
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value
	_sim = TestGameSimulatorScript.new(_rng.randi())


# ======================================================================= setup

## options: overtime ("shootout" | "sudden_death" | "none"),
##          home_lineup / away_lineup (from auto_lineup, edited by the manager)
func start_match(home_name: String, home_players: Array, away_name: String, away_players: Array, options: Dictionary = {}) -> Dictionary:
	var home_lineup: Dictionary = options.get("home_lineup", auto_lineup(home_players))
	var away_lineup: Dictionary = options.get("away_lineup", auto_lineup(away_players))
	var home_dressed := _dressed_players(home_lineup)
	var away_dressed := _dressed_players(away_lineup)

	var m := {
		"sim": _sim.create_game_state_for_teams(home_dressed, away_dressed, home_name, away_name),
		"names": {"home": home_name, "away": away_name},
		"lineups": {"home": home_lineup, "away": away_lineup},
		"overtime": String(options.get("overtime", "shootout")),
		"verbose": String(options.get("verbose", "")),
		"period": 1,
		"clock": float(PERIOD_SECONDS),
		"elapsed": 0.0,
		"phase": "in_play",
		"final_type": "",
		"units": {"home": [], "away": []},
		"fwd_line": {"home": 0, "away": 0},
		"def_pair": {"home": 0, "away": 0},
		"special_unit": {"home": 0, "away": 0},
		"shift": {"home": {"f": 0.0, "d": 0.0}, "away": {"f": 0.0, "d": 0.0}},
		"line_toi": {"home": {"f": [0.0, 0.0, 0.0, 0.0], "d": [0.0, 0.0, 0.0]},
			"away": {"f": [0.0, 0.0, 0.0, 0.0], "d": [0.0, 0.0, 0.0]}},
		"strength_key": "",
		"energy": {},
		"box": {"home": [], "away": []},
		"player_stats": {},
		"team_stats": {"home": _empty_team_stats(), "away": _empty_team_stats()},
		"goals": [],
		"penalties": [],
		"shootout": {},
		"feed": []
	}
	for side in ["home", "away"]:
		for player in (home_dressed if side == "home" else away_dressed):
			m["energy"][int(player.id)] = 100.0
			m["player_stats"][int(player.id)] = _empty_player_stats(player, side)
	m["dressed_skaters"] = {"home": _dressed_skaters(m, "home"), "away": _dressed_skaters(m, "away")}
	_refresh_units(m, true)
	_feed(m, "period", "", "Puck drop: %s at %s." % [away_name, home_name])
	return m


## Best-available lineup: 4 lines, 3 pairs, 2 goalies, 2 PP and 2 PK units.
static func auto_lineup(players: Array) -> Dictionary:
	var pool := players.duplicate()
	pool.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
	var centers: Array = []
	var wings_l: Array = []
	var wings_r: Array = []
	var defence: Array = []
	var goalies: Array = []
	for player in pool:
		match String(player.position):
			"C":
				centers.append(player)
			"LW":
				wings_l.append(player)
			"RW":
				wings_r.append(player)
			"LD", "RD":
				defence.append(player)
			"G":
				goalies.append(player)
	var forwards_left: Array = centers + wings_l + wings_r
	forwards_left.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))

	var lists: Array = [centers, wings_l, wings_r, forwards_left]
	var lines: Array = []
	for i in range(4):
		var c = _take_first(centers, forwards_left, lists)
		var lw = _take_first(wings_l, forwards_left, lists)
		var rw = _take_first(wings_r, forwards_left, lists)
		var line: Array = []
		for p in [lw, c, rw]:
			if p != null:
				line.append(p)
		if line.is_empty() and not lines.is_empty():
			line = lines[i % lines.size()].duplicate()
		lines.append(line)

	var pairs: Array = []
	for i in range(3):
		var pair: Array = []
		for _j in range(2):
			if not defence.is_empty():
				pair.append(defence.pop_front())
		if pair.is_empty() and not pairs.is_empty():
			pair = pairs[i % pairs.size()].duplicate()
		pairs.append(pair)

	var lineup := {"lines": lines, "pairs": pairs, "goalies": goalies.slice(0, 2)}
	lineup["pp_units"] = _build_special_units(lineup, true)
	lineup["pk_units"] = _build_special_units(lineup, false)
	return lineup


## Best player at the natural position, else the best forward left.
## The pick is removed from every list so nobody plays on two lines.
static func _take_first(preferred: Array, fallback: Array, all_lists: Array):
	var pick = null
	if not preferred.is_empty():
		pick = preferred[0]
	elif not fallback.is_empty():
		pick = fallback[0]
	if pick != null:
		for list in all_lists:
			(list as Array).erase(pick)
	return pick


## PP units lean on offensive badges/ability, PK units on defensive ones.
static func _build_special_units(lineup: Dictionary, power_play: bool) -> Array:
	var forwards: Array = []
	var defence: Array = []
	for line in lineup["lines"]:
		for p in line:
			if not forwards.has(p):
				forwards.append(p)
	for pair in lineup["pairs"]:
		for p in pair:
			if not defence.has(p):
				defence.append(p)
	var keys: Array = ["hand_eye", "creativity"] if power_play else ["awareness", "compete"]
	var score := func(p) -> float: return float(p.current_ability) + (float(p.get_attribute(keys[0])) + float(p.get_attribute(keys[1]))) * 0.15
	forwards.sort_custom(func(a, b) -> bool: return score.call(a) > score.call(b))
	defence.sort_custom(func(a, b) -> bool: return score.call(a) > score.call(b))
	var fwd_count := 3 if power_play else 2
	var units: Array = []
	for u in range(2):
		var unit: Array = []
		for i in range(fwd_count):
			var idx := u * fwd_count + i
			if idx < forwards.size():
				unit.append(forwards[idx])
		for i in range(2):
			var idx := u * 2 + i
			if idx < defence.size():
				unit.append(defence[idx])
		units.append(unit)
	return units


func _dressed_players(lineup: Dictionary) -> Array:
	var dressed: Array = []
	for group in [lineup["lines"], lineup["pairs"]]:
		for unit in group:
			for p in unit:
				if not dressed.has(p):
					dressed.append(p)
	for g in lineup["goalies"]:
		if not dressed.has(g):
			dressed.append(g)
	return dressed


# ======================================================================= play

func is_final(m: Dictionary) -> bool:
	return String(m["phase"]) == "final"


## One event. Returns new feed entries.
func step(m: Dictionary) -> Array:
	var feed_start: int = m["feed"].size()
	match String(m["phase"]):
		"final":
			return []
		"intermission":
			_start_next_period(m)
			return m["feed"].slice(feed_start)
		"shootout":
			_run_shootout(m)
			return m["feed"].slice(feed_start)

	var sim: Dictionary = m["sim"]
	_load_units_into_sim(m)
	var pending: Dictionary = _sim.ensure_pending_event(sim)
	var state_before := String(sim.get("current_state", "faceoff"))
	var attacking_side := String(pending.get("team_with_puck", "none"))
	var carrier = pending.get("carrier")
	var defender = pending.get("defender")
	var goals_before: int = sim["goal_events"].size()

	var result: Dictionary = _sim.advance_game_state(sim)

	var duration := _event_duration(state_before)
	duration = minf(duration, float(m["clock"]))
	_tick_clock(m, duration)

	var possession_result: Dictionary = result.get("possession_result", {})
	if state_before == "faceoff":
		_record_faceoff(m, pending, String(sim.get("possession_side", "home")))
	if possession_result.has("shot_roll") and attacking_side in ["home", "away"]:
		_record_shot(m, attacking_side, carrier, sim["goal_events"].size() > goals_before)
	elif sim["goal_events"].size() > goals_before:
		_record_shot(m, String(sim["goal_events"].back()["team"]), carrier, true)
	elif attacking_side in ["home", "away"] and String(m["phase"]) == "in_play":
		_maybe_add_play_text(m, attacking_side, possession_result)

	if String(m["phase"]) == "in_play" and state_before != "faceoff":
		_maybe_call_penalty(m, attacking_side, carrier, defender)

	if String(m["phase"]) == "in_play" and float(m["clock"]) <= 0.0:
		_end_period(m)
	elif String(m["phase"]) == "in_play":
		_maybe_change_lines(m)
	return m["feed"].slice(feed_start)


func sim_period(m: Dictionary) -> Array:
	var out: Array = []
	var period: int = int(m["period"])
	if String(m["phase"]) == "intermission":
		out += step(m)
		period = int(m["period"])
	var guard := 0
	while not is_final(m) and int(m["period"]) == period and String(m["phase"]) != "intermission" and guard < 2000:
		out += step(m)
		guard += 1
	return out


func sim_to_end(m: Dictionary) -> Array:
	var out: Array = []
	var guard := 0
	while not is_final(m) and guard < 20000:
		out += step(m)
		guard += 1
	return out


# ======================================================================= clock

func _event_duration(state_id: String) -> float:
	var r: Array = EVENT_SECONDS.get(state_id, [8.0, 20.0])
	return _rng.randf_range(float(r[0]), float(r[1])) * TIME_SCALE


func _tick_clock(m: Dictionary, seconds: float) -> void:
	m["clock"] = float(m["clock"]) - seconds
	m["elapsed"] = float(m["elapsed"]) + seconds
	for side in ["home", "away"]:
		m["shift"][side]["f"] = float(m["shift"][side]["f"]) + seconds
		m["shift"][side]["d"] = float(m["shift"][side]["d"]) + seconds
		var even := _skaters_allowed(m, side) == _skaters_allowed(m, _other(side)) and _skaters_allowed(m, side) == 5
		if even:
			m["line_toi"][side]["f"][int(m["fwd_line"][side])] += seconds
			m["line_toi"][side]["d"][int(m["def_pair"][side])] += seconds
		var on_ice_ids := {}
		for p in m["units"][side]:
			on_ice_ids[int(p.id)] = true
			m["player_stats"][int(p.id)]["toi"] += seconds
		var goalie = _goalie(m, side)
		if goalie != null:
			m["player_stats"][int(goalie.id)]["toi"] += seconds
		for p in _dressed_skaters(m, side):
			var pid := int(p.id)
			var e: float = float(m["energy"].get(pid, 100.0))
			if on_ice_ids.has(pid):
				e -= ENERGY_DRAIN_PER_SEC * _stamina_drain(p) * seconds
			else:
				e += ENERGY_RECOVER_PER_SEC * seconds
			m["energy"][pid] = clampf(e, 5.0, 100.0)
	_tick_penalties(m, seconds)


## Strong, competitive players tire more slowly.
func _stamina_drain(player) -> float:
	var engine: float = (player.get_attribute("strength") + player.get_attribute("compete")) / 2.0
	var drain := lerpf(1.25, 0.80, clampf((engine - 30.0) / 60.0, 0.0, 1.0))
	if player.has_character_trait("iron_man"):
		drain *= 0.85
	return drain


func _end_period(m: Dictionary) -> void:
	var period: int = int(m["period"])
	var score: Dictionary = m["sim"]["score"]
	var tied := int(score["home"]) == int(score["away"])
	_feed(m, "period", "", "End of the %s period. %s" % [_period_name(period), score_text(m)])
	if period < REGULATION_PERIODS:
		m["phase"] = "intermission"
		return
	if not tied:
		_finish(m, "REG" if period == REGULATION_PERIODS else "OT")
		return
	match String(m["overtime"]):
		"none":
			_finish(m, "TIE")
		"shootout":
			if period == REGULATION_PERIODS:
				m["phase"] = "intermission"
			else:
				m["phase"] = "shootout"
				_feed(m, "period", "", "Still tied after overtime. Shootout!")
		_:
			m["phase"] = "intermission"


func _start_next_period(m: Dictionary) -> void:
	m["period"] = int(m["period"]) + 1
	var period: int = int(m["period"])
	var overtime := period > REGULATION_PERIODS
	m["clock"] = float(OT_SECONDS if overtime and String(m["overtime"]) == "shootout" else PERIOD_SECONDS)
	m["phase"] = "in_play"
	for pid in m["energy"].keys():
		m["energy"][pid] = minf(100.0, float(m["energy"][pid]) + ENERGY_INTERMISSION_RECOVER)
	var sim: Dictionary = m["sim"]
	sim["current_state"] = "faceoff"
	sim["possession_side"] = "none"
	sim["pending_event"] = {}
	sim["state_context"] = {"zone": "neutral", "source": "opening_faceoff", "reference_side": "home", "highlighted_player_id": -1}
	sim["highlighted_player_id"] = -1
	m["fwd_line"] = {"home": 0, "away": 0}
	m["def_pair"] = {"home": 0, "away": 0}
	_refresh_units(m, true)
	var label := "Overtime (3-on-3, sudden death)" if overtime and String(m["overtime"]) == "shootout" else ("Overtime (sudden death)" if overtime else "Start of the %s period" % _period_name(period))
	_feed(m, "period", "", label + ".")


func _finish(m: Dictionary, final_type: String) -> void:
	m["phase"] = "final"
	m["final_type"] = final_type
	var suffix := ""
	match final_type:
		"OT":
			suffix = " (OT)"
		"SO":
			suffix = " (SO)"
		"TIE":
			suffix = " (tie)"
	_feed(m, "final", "", "FINAL%s: %s" % [suffix, score_text(m)])
	for side in ["home", "away"]:
		for p in _dressed_skaters(m, side):
			p.match_effectiveness = 1.0
	_credit_goalie_decisions(m)


# ======================================================================= lines

## How many skaters a side may dress right now (5, minus players in the box; 3 in 3-on-3 OT).
func _skaters_allowed(m: Dictionary, side: String) -> int:
	var base := 5
	if int(m["period"]) > REGULATION_PERIODS and String(m["overtime"]) == "shootout":
		base = 3
	var in_box: int = m["box"][side].size()
	var allowed := base - in_box
	if base == 3 and in_box > 0:
		# 3-on-3 OT penalties give the other side a 4th skater instead.
		allowed = 3
	return clampi(allowed, 3, 5)


func _ot_power_play_bonus(m: Dictionary, side: String) -> int:
	if int(m["period"]) <= REGULATION_PERIODS or String(m["overtime"]) != "shootout":
		return 0
	return mini(m["box"][_other(side)].size(), 2)


func _strength(m: Dictionary, side: String) -> int:
	return _skaters_allowed(m, side) + _ot_power_play_bonus(m, side)


## Builds the on-ice skater group for each side for the current strength.
func _refresh_units(m: Dictionary, force: bool) -> void:
	var key := "%d-%d" % [_strength(m, "home"), _strength(m, "away")]
	if not force and key == String(m["strength_key"]):
		return
	m["strength_key"] = key
	for side in ["home", "away"]:
		m["units"][side] = _build_unit(m, side)
		m["shift"][side] = {"f": 0.0, "d": 0.0}


func _build_unit(m: Dictionary, side: String) -> Array:
	var lineup: Dictionary = m["lineups"][side]
	var mine := _strength(m, side)
	var theirs := _strength(m, _other(side))
	var unit: Array = []
	if mine > theirs and not lineup["pp_units"].is_empty():
		unit = _fresh_unit(m, lineup["pp_units"], side)
	elif mine < theirs and not lineup["pk_units"].is_empty():
		unit = _fresh_unit(m, lineup["pk_units"], side)
	else:
		var line: Array = lineup["lines"][int(m["fwd_line"][side]) % lineup["lines"].size()]
		var pair: Array = lineup["pairs"][int(m["def_pair"][side]) % lineup["pairs"].size()]
		unit = line + pair
	return _trim_unit(unit, mine)


func _fresh_unit(m: Dictionary, units: Array, side: String) -> Array:
	var idx: int = int(m["special_unit"][side]) % units.size()
	return (units[idx] as Array).duplicate()


## Cut a group down to the skater count (keep a centre and a defenceman), or
## top it up from the bench if a unit is short.
func _trim_unit(unit: Array, count: int) -> Array:
	var result: Array = []
	var forwards: Array = []
	var defence: Array = []
	for p in unit:
		if String(p.position) in ["LD", "RD"]:
			defence.append(p)
		else:
			forwards.append(p)
	forwards.sort_custom(func(a, b) -> bool: return (1 if String(a.position) == "C" else 0) > (1 if String(b.position) == "C" else 0))
	var want_d := 2 if count >= 4 else 1
	for i in range(mini(want_d, defence.size())):
		result.append(defence[i])
	for p in forwards:
		if result.size() >= count:
			break
		result.append(p)
	for p in defence:
		if result.size() >= count:
			break
		if not result.has(p):
			result.append(p)
	return result


func _maybe_change_lines(m: Dictionary) -> void:
	var strength_key := "%d-%d" % [_strength(m, "home"), _strength(m, "away")]
	if strength_key != String(m["strength_key"]):
		_refresh_units(m, true)
		return
	var sim: Dictionary = m["sim"]
	var stoppage := String(sim.get("current_state", "")) == "faceoff"
	for side in ["home", "away"]:
		var pinned := String(sim.get("possession_side", "")) == _other(side) and String(sim.get("current_state", "")) in ["cycle", "chance", "shot", "high_danger_shot"]
		var special := _strength(m, side) != _strength(m, _other(side))
		if special:
			if float(m["shift"][side]["f"]) >= SPECIAL_TEAMS_SHIFT and (stoppage or not pinned):
				m["special_unit"][side] = int(m["special_unit"][side]) + 1
				m["units"][side] = _build_unit(m, side)
				m["shift"][side] = {"f": 0.0, "d": 0.0}
			continue
		var changed := false
		var f_shift: float = float(m["shift"][side]["f"])
		if (stoppage and f_shift >= 25.0) or (f_shift >= FORWARD_SHIFT and not pinned) or f_shift >= FORWARD_SHIFT * 1.8:
			m["fwd_line"][side] = _next_group(m["line_toi"][side]["f"], LINE_SHARES, int(m["fwd_line"][side]))
			m["shift"][side]["f"] = 0.0
			changed = true
		var d_shift: float = float(m["shift"][side]["d"])
		if (stoppage and d_shift >= 30.0) or (d_shift >= DEFENCE_SHIFT and not pinned) or d_shift >= DEFENCE_SHIFT * 1.8:
			m["def_pair"][side] = _next_group(m["line_toi"][side]["d"], PAIR_SHARES, int(m["def_pair"][side]))
			m["shift"][side]["d"] = 0.0
			changed = true
		if changed:
			m["units"][side] = _build_unit(m, side)


## The group furthest behind its share of ice time goes next (never the same one).
func _next_group(toi: Array, shares: Array, current: int) -> int:
	var total := 0.0
	for t in toi:
		total += float(t)
	var best := (current + 1) % toi.size()
	var best_deficit := -INF
	for i in range(toi.size()):
		if i == current:
			continue
		var deficit := float(shares[i]) * (total + 60.0) - float(toi[i])
		if deficit > best_deficit:
			best_deficit = deficit
			best = i
	return best


func _load_units_into_sim(m: Dictionary) -> void:
	for side in ["home", "away"]:
		var on_ice: Array = (m["units"][side] as Array).duplicate()
		for p in on_ice:
			p.match_effectiveness = lerpf(0.70, 1.0, float(m["energy"].get(int(p.id), 100.0)) / 100.0)
		var goalie = _goalie(m, side)
		if goalie != null:
			on_ice.append(goalie)
		m["sim"][side + "_team"] = on_ice


func _goalie(m: Dictionary, side: String):
	var goalies: Array = m["lineups"][side]["goalies"]
	return goalies[0] if not goalies.is_empty() else null


func _dressed_skaters(m: Dictionary, side: String) -> Array:
	if m.has("dressed_skaters"):
		return m["dressed_skaters"][side]
	var out: Array = []
	for p in _dressed_players(m["lineups"][side]):
		if String(p.position) != "G":
			out.append(p)
	return out


# ======================================================================= penalties

func _maybe_call_penalty(m: Dictionary, attacking_side: String, carrier, defender) -> void:
	if not attacking_side in ["home", "away"]:
		return
	var offending := _other(attacking_side)
	var culprit = defender
	if _rng.randf() < ATTACKER_PENALTY_SHARE:
		offending = attacking_side
		culprit = carrier
	if m["box"][offending].size() >= 2:
		return
	if culprit == null or not (m["units"][offending] as Array).has(culprit):
		var unit: Array = m["units"][offending]
		if unit.is_empty():
			return
		culprit = unit[_rng.randi_range(0, unit.size() - 1)]
	var chance := PENALTY_CHANCE * _discipline(culprit)
	if _rng.randf() >= chance:
		return
	var minutes := 4 if _rng.randf() < DOUBLE_MINOR_CHANCE else 2
	var infraction := String(MINOR_PENALTIES[_rng.randi_range(0, MINOR_PENALTIES.size() - 1)])
	m["box"][offending].append({"player_id": int(culprit.id), "remaining": float(minutes * 60), "minutes": minutes})
	m["player_stats"][int(culprit.id)]["pim"] += minutes
	m["team_stats"][offending]["pim"] += minutes
	m["team_stats"][_other(offending)]["pp_opps"] += 1
	m["penalties"].append({"period": int(m["period"]), "clock": clock_text(m), "side": offending,
		"player": culprit.get_full_name(), "infraction": infraction, "minutes": minutes})
	_feed(m, "penalty", offending, "PENALTY %s: %s, %d minutes for %s." % [
		String(m["names"][offending]), culprit.get_full_name(), minutes, infraction.to_lower()])
	# Whistle: faceoff in the offending team's end.
	var sim: Dictionary = m["sim"]
	sim["current_state"] = "faceoff"
	sim["possession_side"] = "none"
	sim["pending_event"] = {}
	sim["state_context"] = {"zone": "attacking_high", "source": "stoppage", "reference_side": _other(offending), "highlighted_player_id": -1}
	sim["highlighted_player_id"] = -1
	m["special_unit"][_other(offending)] = 0
	m["special_unit"][offending] = 0
	_refresh_units(m, true)


## Hot heads take more penalties, calm players fewer.
func _discipline(player) -> float:
	var d := lerpf(0.8, 1.25, clampf((player.get_attribute("compete") - 40.0) / 50.0, 0.0, 1.0))
	d *= lerpf(1.35, 0.75, float(player.trait_axis("composure")))
	if player.has_character_trait("hot_headed"):
		d *= 1.6
	if player.has_character_trait("calm"):
		d *= 0.7
	return d


func _tick_penalties(m: Dictionary, seconds: float) -> void:
	for side in ["home", "away"]:
		var still: Array = []
		for pen in m["box"][side]:
			pen["remaining"] = float(pen["remaining"]) - seconds
			if float(pen["remaining"]) > 0.0:
				still.append(pen)
			else:
				_feed(m, "info", side, "%s back to full strength." % String(m["names"][side]))
		m["box"][side] = still


## A power-play goal ends the oldest minor (or the current half of a double minor).
func _release_on_pp_goal(m: Dictionary, shorthanded_side: String) -> void:
	var box: Array = m["box"][shorthanded_side]
	if box.is_empty():
		return
	var pen: Dictionary = box[0]
	if float(pen["remaining"]) > 120.0:
		pen["remaining"] = 120.0
	else:
		box.remove_at(0)
		_feed(m, "info", shorthanded_side, "%s back to full strength." % String(m["names"][shorthanded_side]))


# ======================================================================= stats

func _record_faceoff(m: Dictionary, pending: Dictionary, winning_side: String) -> void:
	var away_c = pending.get("carrier")
	var home_c = pending.get("defender")
	if away_c == null or home_c == null:
		return
	var winner = away_c if winning_side == "away" else home_c
	var loser = home_c if winning_side == "away" else away_c
	m["player_stats"][int(winner.id)]["fow"] += 1
	m["player_stats"][int(loser.id)]["fol"] += 1
	m["team_stats"][winning_side]["fow"] += 1


func _record_shot(m: Dictionary, side: String, shooter, scored: bool) -> void:
	var defending := _other(side)
	var goalie = _goalie(m, defending)
	m["team_stats"][side]["shots"] += 1
	if goalie != null:
		m["player_stats"][int(goalie.id)]["sa"] += 1
	if not scored:
		if shooter != null and m["player_stats"].has(int(shooter.id)):
			m["player_stats"][int(shooter.id)]["shots"] += 1
		if goalie != null:
			m["player_stats"][int(goalie.id)]["sv"] += 1
		_feed(m, "shot", side, "%s shot, saved by %s." % [
				shooter.get_full_name() if shooter != null else String(m["names"][side]),
				goalie.get_full_name() if goalie != null else "the goalie"])
		return

	var goal_event: Dictionary = m["sim"]["goal_events"].back()
	var scorer_id := int(goal_event.get("scorer_id", -1))
	if m["player_stats"].has(scorer_id):
		m["player_stats"][scorer_id]["shots"] += 1
		m["player_stats"][scorer_id]["g"] += 1
	var assist_names: Array = goal_event.get("assists", [])
	var assist_ids: Array = []
	for name in assist_names:
		for p in m["units"][side]:
			if p.get_full_name() == String(name) and int(p.id) != scorer_id:
				assist_ids.append(int(p.id))
				m["player_stats"][int(p.id)]["a"] += 1
				break
	if goalie != null:
		m["player_stats"][int(goalie.id)]["ga"] += 1

	var mine := _strength(m, side)
	var theirs := _strength(m, defending)
	var strength_label := "EV"
	if mine > theirs:
		strength_label = "PP"
		m["team_stats"][side]["pp_goals"] += 1
	elif mine < theirs:
		strength_label = "SH"
	if strength_label != "PP":
		for p in m["units"][side]:
			m["player_stats"][int(p.id)]["pm"] += 1
		for p in m["units"][defending]:
			m["player_stats"][int(p.id)]["pm"] -= 1

	var assists_text := "unassisted"
	if not assist_names.is_empty():
		assists_text = "assists: " + ", ".join(assist_names)
	var tag := "" if strength_label == "EV" else " (%s)" % strength_label
	m["goals"].append({"period": int(m["period"]), "clock": clock_text(m), "side": side,
		"scorer": String(goal_event.get("scorer", "")), "assists": assist_names, "strength": strength_label})
	_feed(m, "goal", side, "GOAL%s %s! %s (%s). %s" % [tag, String(m["names"][side]),
		String(goal_event.get("scorer", "")), assists_text, score_text(m)])

	if strength_label == "PP":
		_release_on_pp_goal(m, defending)
		_refresh_units(m, false)
	if int(m["period"]) > REGULATION_PERIODS:
		_finish(m, "OT")


func _maybe_add_play_text(m: Dictionary, side: String, possession_result: Dictionary) -> void:
	if String(m.get("verbose", "")) != "all":
		return
	var reason := String(possession_result.get("reason", ""))
	if reason != "":
		_feed(m, "play", side, "%s: %s." % [String(m["names"][side]), reason])


func _credit_goalie_decisions(m: Dictionary) -> void:
	var score: Dictionary = m["sim"]["score"]
	if int(score["home"]) == int(score["away"]):
		return
	var winner := "home" if int(score["home"]) > int(score["away"]) else "away"
	var wg = _goalie(m, winner)
	var lg = _goalie(m, _other(winner))
	if wg != null:
		m["player_stats"][int(wg.id)]["decision"] = "W"
	if lg != null:
		m["player_stats"][int(lg.id)]["decision"] = "OTL" if String(m["final_type"]) in ["OT", "SO"] else "L"


func _empty_player_stats(player, side: String) -> Dictionary:
	return {"name": player.get_full_name(), "position": String(player.position), "side": side,
		"g": 0, "a": 0, "pm": 0, "shots": 0, "pim": 0, "toi": 0.0, "fow": 0, "fol": 0,
		"sa": 0, "sv": 0, "ga": 0, "decision": ""}


func _empty_team_stats() -> Dictionary:
	return {"shots": 0, "pp_goals": 0, "pp_opps": 0, "pim": 0, "fow": 0}


# ======================================================================= shootout

func _run_shootout(m: Dictionary) -> void:
	var shooters := {"home": _shootout_order(m, "home"), "away": _shootout_order(m, "away")}
	var made := {"home": 0, "away": 0}
	var round_no := 0
	_feed(m, "period", "", "Shootout begins.")
	while round_no < 20:
		for side in ["away", "home"]:
			var list: Array = shooters[side]
			var shooter = list[round_no % list.size()]
			var goalie = _goalie(m, _other(side))
			var attack: float = _badges.get_shot_attack_bonus(shooter, "high_danger_shot")
			attack += _sim._stat_term(shooter, SHOOTOUT_SHOOTER_STATS, 0.22)
			var save: float = 0.0
			if goalie != null:
				save = _badges.get_goalie_contest_bonus(goalie, "high_danger_shot") + _sim._stat_term(goalie, SHOOTOUT_GOALIE_STATS, 0.22)
			var p := clampf(0.33 + (attack - save) / 60.0, 0.12, 0.65)
			var scored := _rng.randf() < p
			if scored:
				made[side] = int(made[side]) + 1
			_feed(m, "shootout", side, "%s: %s %s." % [String(m["names"][side]), shooter.get_full_name(), "SCORES" if scored else "is stopped"])
		round_no += 1
		if round_no >= SHOOTOUT_ROUNDS and int(made["home"]) != int(made["away"]):
			break
		# Can't catch up anymore within the first three rounds?
		if round_no < SHOOTOUT_ROUNDS:
			var left := SHOOTOUT_ROUNDS - round_no
			if absi(int(made["home"]) - int(made["away"])) > left:
				break
	var winner := "home" if int(made["home"]) > int(made["away"]) else "away"
	m["shootout"] = {"home": made["home"], "away": made["away"], "winner": winner}
	m["sim"]["score"][winner] = int(m["sim"]["score"][winner]) + 1
	_finish(m, "SO")


func _shootout_order(m: Dictionary, side: String) -> Array:
	var skaters := _dressed_skaters(m, side)
	var shooter_score := func(p) -> float: return float(_badges.get_shot_attack_bonus(p, "high_danger_shot")) + float(_sim._stat_term(p, SHOOTOUT_SHOOTER_STATS, 0.22))
	skaters.sort_custom(func(a, b) -> bool: return shooter_score.call(a) > shooter_score.call(b))
	return skaters


# ======================================================================= output

func _feed(m: Dictionary, kind: String, side: String, text: String) -> void:
	m["feed"].append({"period": int(m["period"]), "clock": clock_text(m), "type": kind, "side": side, "text": text})


func clock_text(m: Dictionary) -> String:
	var seconds := maxi(0, int(ceil(float(m["clock"]))))
	return "%d:%02d" % [seconds / 60, seconds % 60]


func period_label(m: Dictionary) -> String:
	match String(m["phase"]):
		"final":
			return "Final" + ("" if String(m["final_type"]) == "REG" else " (%s)" % String(m["final_type"]))
		"intermission":
			return "End of %s" % _period_name(int(m["period"]))
		"shootout":
			return "Shootout"
	return "%s  %s" % [_period_name(int(m["period"])), clock_text(m)]


func score_text(m: Dictionary) -> String:
	var score: Dictionary = m["sim"]["score"]
	return "%s %d, %s %d" % [String(m["names"]["away"]), int(score["away"]), String(m["names"]["home"]), int(score["home"])]


func strength_text(m: Dictionary) -> String:
	var home := _strength(m, "home")
	var away := _strength(m, "away")
	if home == away:
		return "%d on %d" % [home, away]
	var pp_side := "home" if home > away else "away"
	return "%s power play (%d on %d)" % [String(m["names"][pp_side]), maxi(home, away), mini(home, away)]


func _period_name(period: int) -> String:
	if period < PERIOD_NAMES.size():
		return String(PERIOD_NAMES[period])
	return "%dOT" % (period - REGULATION_PERIODS)


func _other(side: String) -> String:
	return "away" if side == "home" else "home"


## Everything needed to show a box score.
func box_score(m: Dictionary) -> Dictionary:
	var teams := {}
	for side in ["home", "away"]:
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
		skaters.sort_custom(func(a, b) -> bool: return float(a["toi"]) > float(b["toi"]))
		var ts: Dictionary = m["team_stats"][side]
		teams[side] = {
			"name": String(m["names"][side]),
			"goals": int(m["sim"]["score"][side]),
			"shots": int(ts["shots"]),
			"pp": "%d/%d" % [int(ts["pp_goals"]), int(ts["pp_opps"])],
			"pim": int(ts["pim"]),
			"fow": int(ts["fow"]),
			"skaters": skaters,
			"goalies": goalies
		}
	return {"teams": teams, "goals": m["goals"], "penalties": m["penalties"], "shootout": m["shootout"],
		"status": period_label(m)}


## mm:ss for a number of seconds.
static func toi_text(seconds: float) -> String:
	var s := int(round(seconds))
	return "%d:%02d" % [s / 60, s % 60]
