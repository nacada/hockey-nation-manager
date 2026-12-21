class_name WorldCycleSimulator
extends RefCounted

const CountryEvolutionEngineScript = preload("res://scripts/world/country_evolution_engine.gd")
const LeagueDatabaseScript = preload("res://scripts/world/league_database.gd")
const DevelopmentEngineScript = preload("res://scripts/sim/development_engine.gd")

const MONTH_NAMES := [
	"", "January", "February", "March", "April", "May", "June",
	"July", "August", "September", "October", "November", "December"
]

const AGE_GROUPS := [
	{"id": "senior", "label": "Senior", "max_age": 99},
	{"id": "u20", "label": "U20", "max_age": 20},
	{"id": "u18", "label": "U18", "max_age": 18},
	{"id": "u16", "label": "U16", "max_age": 16},
	{"id": "u14", "label": "U14", "max_age": 14}
]

var _rng := RandomNumberGenerator.new()
var _country_growth_engine
var _league_database := LeagueDatabaseScript.new()
var _development_engine
var _quick_sim: QuickSim
var _program: NationalProgram
var _population: WorldPopulationGenerator
## The world being simulated (founded leagues are looked up in it).
var _world_ref: Dictionary = {}
var _country_db_ref = null

func _init(seed_value: int = 0) -> void:
	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value
	_country_growth_engine = CountryEvolutionEngineScript.new(seed_value if seed_value != 0 else 0)
	_development_engine = DevelopmentEngineScript.new(seed_value + 517 if seed_value != 0 else 0)
	_quick_sim = QuickSim.new(seed_value + 911 if seed_value != 0 else 0)
	_program = NationalProgram.new(seed_value + 1201 if seed_value != 0 else 0)
	_population = WorldPopulationGenerator.new(seed_value + 1307 if seed_value != 0 else 0)
	_infra = NationInfrastructure.new(seed_value + 1409 if seed_value != 0 else 0)

func create_world_state(start_year: int = 2026, start_month: int = 1) -> Dictionary:
	return {
		"year": start_year,
		"month": start_month,
		"months_elapsed": 0,
		"last_month_report": {},
		"monthly_history": [],
		"finalized_rosters": {}
	}

func initialize_contracts_for_world(player_pool: Array, year: int, country_database, roster_seeder) -> Dictionary:
	var seeding_report: Dictionary = roster_seeder.seed_players_to_leagues(player_pool)
	country_database.apply_league_representation_summary(seeding_report.get("national_representation", {}))
	var signed_count := 0
	for player in player_pool:
		_assign_contract(player, year)
		signed_count += 1
	return {
		"signed_count": signed_count,
		"seeding_report": seeding_report
	}

func advance_world_month(world_state: Dictionary, player_pool: Array, country_database, roster_seeder) -> Dictionary:
	_world_ref = world_state
	_country_db_ref = country_database
	var year := int(world_state.get("year", 2026))
	var month := int(world_state.get("month", 1))
	# Head coaches and the federation's books (before tournaments, which use the coaches).
	var staff_news := _process_staff_and_money(world_state, country_database, month)
	var month_report := {
		"year": year,
		"staff_news": staff_news,
		"month": month,
		"month_name": MONTH_NAMES[clampi(month, 1, 12)],
		# National programs first (camps), then friendlies and league development.
		"program_report": _program.process_month(country_database, player_pool, year, month),
		# Towns with a rink and a pro from there coach their own kids every month.
		"town_camps": _run_town_camps(world_state, player_pool, country_database),
		# The month before the Worlds or Olympics: every nation's senior camp.
		"senior_camp_news": _run_senior_camps(world_state, player_pool, year, month),
		# Rinks, minor hockey, junior teams, beer leagues: construction, fund, registrations.
		"infrastructure_news": _process_infrastructure_month(world_state, country_database, year, month),
		"friendlies": _simulate_monthly_friendlies(world_state, player_pool),
		# Big tournaments (World Juniors, Olympics...): results can give players traits.
		"tournaments": _play_tournaments(world_state, player_pool, year, month),
		"league_development": _develop_players_in_leagues(player_pool, month, country_database),
		# Seasons, playoffs, promotion, Champions Cups, new leagues (results only).
		"league_news": LeagueSystem.process_month(world_state, league_ctx(world_state, player_pool, country_database), year, month),
		# July: the off-season market (contracts, junior draft, free agency, players moving abroad).
		"market_news": _process_offseason(world_state, player_pool, roster_seeder, country_database, year) if month == OFFSEASON_MONTH else [],
		# Each month every player has a 5% chance of a new trait (if he has room).
		"trait_news": _roll_monthly_traits(player_pool, String(world_state.get("managed_nation", ""))),
		# Morale: ice time, how the team is doing, drifting back toward settled.
		"morale": _update_morale(world_state, player_pool),
		# New badges come once a year (a bell-curved count; see _develop_players_for_year).
		"badge_news": [],
		"year_end": false,
		"expiring_contracts": 0,
		"re_signed_contracts": 0,
		"seeding_report": {},
		"country_growth_report": {}
	}

	month += 1
	if month > 12:
		month = 1
		year += 1
		month_report["year_end"] = true
		# Everyone ages a year (and grows or declines) before contracts and seeding.
		month_report["development_report"] = _develop_players_for_year(player_pool, year - 1)
		month_report["badge_news"] = _roll_yearly_badges(player_pool, String(world_state.get("managed_nation", "")))
		# Budgets follow registration fees, interest follows participation, AI nations build.
		_process_infrastructure_year(world_state, country_database, year - 1)
		# Your federation: the books close, the board sets next year's goals and budget.
		month_report["staff_news"].append_array(_federation_year_end(world_state, country_database, year - 1))
		# Old players retire and each nation's new 15-year-olds arrive, shaped by its ideal.
		month_report["intake_report"] = _process_retirements_and_intake(player_pool, country_database)
		month_report["intake_report"]["youth_topped_up"] = ensure_youth_teams(player_pool, country_database)
		# Retired players leave the record book's running totals (records and leaders keep their names).
		HistoryBook.prune(world_state, player_pool)
		# Rivalries cool off a little each year without games to stoke them.
		Rivalries.cool(world_state)
		# Rosters now carry over; contracts, the draft and free agency happen in July (_process_offseason).
		var country_growth_report: Dictionary = _country_growth_engine.progress_world_year(country_database, world_state, player_pool)
		country_database.save_database()
		month_report["country_growth_report"] = {
			"country_count": int((country_growth_report.get("country_reports", []) as Array).size())
		}

	world_state["year"] = year
	world_state["month"] = month
	world_state["months_elapsed"] = int(world_state.get("months_elapsed", 0)) + 1
	world_state["last_month_report"] = month_report
	# Chemistry reads this season's games together.
	LineChemistry.refresh(world_state, player_pool)
	var monthly_history: Array = world_state.get("monthly_history", []).duplicate(true)
	monthly_history.append(month_report)
	if monthly_history.size() > 24:
		monthly_history = monthly_history.slice(monthly_history.size() - 24, monthly_history.size())
	world_state["monthly_history"] = monthly_history
	return month_report

const TOURNAMENT_AGE_GROUP := {"olympics": "senior", "worlds": "senior", "wjc": "u20", "u18_worlds": "u18"}
var _tournaments := TournamentRunner.new()


## Tournaments the managed nation already played this month (from the tournament
## screen) are kept in world_state["completed_tournaments"] and reported here;
## the rest are quick-simmed in one go.
func _play_tournaments(world_state: Dictionary, player_pool: Array, year: int, month: int) -> Array:
	var reports: Array = []
	var completed: Dictionary = world_state.get("completed_tournaments", {})
	for t in due_tournaments(world_state, year, month):
		var key := TournamentRunner.key_for(t, year)
		if completed.has(key):
			reports.append(completed[key])
			completed.erase(key)
			continue
		reports.append(_tournaments.play(t, _tournament_field(world_state, player_pool, t), year))
	world_state["completed_tournaments"] = completed
	for i in range(reports.size()):
		var t: Dictionary = {}
		for d in TournamentRunner.TOURNAMENTS:
			if String(d["id"]) == String(reports[i].get("id", "")):
				t = d
		if not t.is_empty():
			reports[i]["news"] = _after_tournament(world_state, player_pool, t, reports[i], year)
	return reports


## The nations who play a tournament: the Top Division (Worlds, World Juniors,
## U18s) or the Olympic field (top 8 of the ranking plus 4 qualifiers).
func _tournament_field(world_state: Dictionary, player_pool: Array, t: Dictionary) -> Array:
	var group_id := String(TOURNAMENT_AGE_GROUP.get(String(t["id"]), "senior"))
	var all := _build_age_group_nation_strengths(world_state, player_pool, int(t["max_age"]), group_id)
	var tid := String(t["id"])
	var allowed: Array = []
	if tid == "olympics":
		var year := int(world_state.get("year", 2026))
		var played: Dictionary = _user_results(world_state).get("%s|oq" % TournamentRunner.key_for(t, year), {})
		allowed = InternationalDivisions.olympic_field(world_state, year, _ranked_nations(all),
			_strength_map(all), _rng, played.get("order", []))
	elif not TournamentDatabase.divisions_of(tid).is_empty():
		InternationalDivisions.ensure(world_state, tid, _ranked_nations(all))
		allowed = InternationalDivisions.members(world_state, tid, "top")
	if allowed.is_empty():
		return all
	return all.filter(func(e) -> bool: return allowed.has(String(e["nation"])))


## Nations by world ranking (or by strength if there's no ranking to go on).
func _ranked_nations(entries: Array) -> Array:
	if _country_db_ref != null:
		var out: Array = []
		for n in _country_db_ref.list_countries_by_current_rank():
			out.append(String(n))
		return out
	var sorted := entries.duplicate()
	sorted.sort_custom(func(a, b) -> bool: return float(a["strength"]) > float(b["strength"]))
	var out: Array = []
	for e in sorted:
		out.append(String(e["nation"]))
	return out


func _strength_map(entries: Array) -> Dictionary:
	var out := {}
	for e in entries:
		out[String(e["nation"])] = float(e["strength"])
	return out


## After a tournament: lower divisions, promotion and relegation, ranking points and
## what it does to each nation's interest. Returns news lines for the managed nation.
func _after_tournament(world_state: Dictionary, player_pool: Array, t: Dictionary, report: Dictionary, year: int) -> Array:
	var tid := String(t["id"])
	var managed := String(world_state.get("managed_nation", ""))
	var news: Array = []
	var top_order: Array = (report.get("order", []) as Array).duplicate()
	var overall: Array = top_order
	# Every game between nations feeds their rivalry.
	var meetings: Array = (report.get("meetings", []) as Array).duplicate()
	if tid == "olympics":
		var oq: Dictionary = _user_results(world_state).get("%s|oq" % TournamentRunner.key_for(t, year), {})
		meetings.append_array(oq.get("meetings", []))
	var moves: Dictionary = world_state.get("international_moves", {})
	world_state["international_moves"] = moves
	if not TournamentDatabase.divisions_of(tid).is_empty():
		var group_id := String(TOURNAMENT_AGE_GROUP.get(tid, "senior"))
		var strengths := _strength_map(_build_age_group_nation_strengths(world_state, player_pool, int(t["max_age"]), group_id))
		InternationalDivisions.ensure(world_state, tid, _ranked_nations([]))
		# Top Division nations who couldn't ice a team finish last.
		for n in InternationalDivisions.members(world_state, tid, "top"):
			if not top_order.has(n):
				top_order.append(n)
		var before := {}
		for n in strengths.keys():
			before[n] = InternationalDivisions.division_of(world_state, tid, String(n))
		# Your division, if you played it on the ice.
		var played := {}
		var results := _user_results(world_state)
		var prefix := TournamentRunner.key_for(t, year) + "|"
		for k in results.keys():
			if String(k).begins_with(prefix) and not bool(results[k].get("skipped", false)):
				played[String(results[k]["division"])] = results[k]["order"]
				meetings.append_array(results[k].get("meetings", []))
		var my_div := InternationalDivisions.division_of(world_state, tid, managed) if managed != "" else ""
		var lower := InternationalDivisions.play_lower(world_state, tid, strengths, _rng, played, meetings)
		news.append_array(InternationalDivisions.apply_movement(world_state, tid, top_order, lower, year, managed))
		# The board looks at how you did; prize money and travel go through the books.
		if my_div != "" and not is_clicker(world_state):
			var order: Array = top_order if my_div == "top" else (lower.get(my_div, []) as Array)
			var place := order.find(managed) + 1
			if place > 0:
				var defs_all := TournamentDatabase.divisions_of(tid)
				var my_after := InternationalDivisions.division_of(world_state, tid, managed)
				var moved := _div_index(defs_all, my_after) - _div_index(defs_all, my_div)
				news.append_array(Federation.tournament_result(world_state, tid, my_div, place, order.size(), moved < 0, moved > 0,
					_managed_core_budget(managed)))
		overall = InternationalDivisions.overall_order(tid, top_order, lower)
		if tid == "worlds":
			var defs := TournamentDatabase.divisions_of(tid)
			for n in before.keys():
				var after := InternationalDivisions.division_of(world_state, tid, String(n))
				if after == String(before[n]):
					continue
				var key := "promoted" if _div_index(defs, after) < _div_index(defs, String(before[n])) else "relegated"
				if not moves.has(n):
					moves[n] = {}
				moves[n][key] = int(moves[n].get(key, 0)) + 1
	if tid in ["worlds", "olympics"] and not overall.is_empty():
		CountryEvolutionEngineScript.record_result(world_state, tid, year, overall)
		if _country_db_ref != null:
			CountryEvolutionEngineScript.update_rankings(world_state, _country_db_ref, year)
			if managed != "":
				var rank: int = _country_db_ref.get_current_rank(managed)
				news.append("World ranking after the %s: %s is %d%s." % [String(t["name"]), managed, rank, _rank_suffix(rank)])
		if tid == "olympics" and managed != "" and top_order.has(managed) and not is_clicker(world_state):
			news.append_array(Federation.tournament_result(world_state, tid, "top", top_order.find(managed) + 1, top_order.size(),
				false, false, _managed_core_budget(managed)))
		var medals: Array = report.get("medals", [])
		for i in range(medals.size()):
			var n := String(medals[i])
			if not moves.has(n):
				moves[n] = {}
			moves[n]["gold" if i == 0 else "medal"] = int(moves[n].get("gold" if i == 0 else "medal", 0)) + 1
		for n in top_order:
			if not moves.has(n):
				moves[n] = {}
			moves[n]["top_division"] = int(moves[n].get("top_division", 0)) + 1
	# Where your nation finished at the top level (lower divisions report in apply_movement).
	if managed != "" and top_order.has(managed):
		var place := top_order.find(managed) + 1
		var medal: String = ["  GOLD!", "  Silver.", "  Bronze."][place - 1] if place <= 3 else ""
		news.push_front("%s finish %d%s at the %s %d.%s" % [managed, place, _rank_suffix(place), String(t["name"]), year, medal])
	news.append_array(Rivalries.apply(world_state, meetings, "%s %d" % [String(t["name"]), year], managed))
	# This tournament's results of your own games are used up.
	var used := _user_results(world_state)
	var used_prefix := TournamentRunner.key_for(t, year) + "|"
	for k in used.keys():
		if String(k).begins_with(used_prefix):
			used.erase(k)
	return news


func _managed_core_budget(managed: String) -> float:
	if _country_db_ref == null:
		return 0.25
	return float(_country_db_ref.get_country_ref(managed).get("program_finances", {}).get("annual_budget", 0.25))


func _div_index(defs: Array, id: String) -> int:
	for i in range(defs.size()):
		if String(defs[i]["division_id"]) == id:
			return i
	return 99


func _rank_suffix(n: int) -> String:
	if n % 100 in [11, 12, 13]:
		return "th"
	return String({1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th"))


## The country database (world ranking, for divisions and the Olympic field).
## The tournaments played this month. In Puck Clicker careers every tournament of the
## year is played in December, so they all happen at once when the year turns (7 p.m.).
static func due_tournaments(world_state: Dictionary, year: int, month: int) -> Array:
	if not is_clicker(world_state):
		return TournamentRunner.due(year, month)
	if month != 12:
		return []
	var out: Array = []
	var seen := {}
	for m in range(1, 13):
		for t in TournamentRunner.due(year, m):
			var id := String((t as Dictionary)["id"])
			if not seen.has(id):
				seen[id] = true
				out.append(t)
	return out


## How far a nation's rinks and leagues have moved its birth curve since the start.
## The league count at the start is remembered in its infrastructure the first time.
func curve_shift(country_database, nation: String) -> Dictionary:
	var infra: Dictionary = infrastructure(country_database, nation)
	if infra.is_empty() or _world_ref.is_empty():
		return PlayerTuning.footprint(0, 0, 0, 0)
	var leagues := LeagueSystem.followed(_world_ref.get("venues", {}), nation).size()
	if not infra.has("base_leagues"):
		infra["base_leagues"] = leagues
	return PlayerTuning.footprint(NationInfrastructure.rinks(infra), NationInfrastructure.base_rinks(infra), leagues, int(infra["base_leagues"]))


## Puck Clicker careers keep their economy in world_state["clicker"].
static func is_clicker(world_state: Dictionary) -> bool:
	return not (world_state.get("clicker", {}) as Dictionary).is_empty()


func set_country_database(country_database) -> void:
	_country_db_ref = country_database


## A new career (or an older save): divisions placed, coaches hired, the federation's
## books opened and the board's first goals set.
func setup_management(world_state: Dictionary, country_database) -> void:
	_country_db_ref = country_database
	for tid in ["worlds", "wjc", "u18_worlds"]:
		InternationalDivisions.ensure(world_state, tid, _ranked_nations([]))
	Coaches.seed(world_state, country_database, _rng)
	Coaches.map(world_state)
	var managed := String(world_state.get("managed_nation", ""))
	if managed != "" and not bool(Federation.data(world_state).get("started", false)):
		Federation.ensure(world_state, country_database.get_country_ref(managed))
		Federation.set_goals(world_state, managed)


func tournament_runner() -> TournamentRunner:
	return _tournaments


# ======================================================================= town camps

## Town camps: every town with a rink, where a pro grew up, runs a monthly session for
## its kids (19 and under), as good as that pro: a 95 star gives near-perfect coaching,
## a 55 journeyman not much. It's the pro's speciality that gets taught (his best stat);
## the town's best goalie pro teaches its young goalies. No manager input.
const TOWN_CAMP_MAX_AGE := 19
const TOWN_PRO_MIN_AGE := 20
const TOWN_SESSION_SHARE := 0.35
const STAT_CAMP := {"speed": "Skating", "hand_eye": "Shooting", "creativity": "Skills", "strength": "Strength",
	"awareness": "Defense", "compete": "Strength"}
var _town_camp_sim := CampSimulator.new()


static func town_camp_quality(pro) -> float:
	return clampf((float(pro.current_ability) - 45.0) / 50.0, 0.0, 1.0)


static func town_camp_type(pro) -> String:
	if String(pro.position) == "G":
		return "Goaltending"
	var best := "speed"
	var best_value := -1.0
	for stat in STAT_CAMP.keys():
		var v: float = pro.get_attribute(String(stat))
		if v > best_value:
			best_value = v
			best = String(stat)
	return String(STAT_CAMP[best])


func _run_town_camps(world_state: Dictionary, player_pool: Array, country_database) -> Dictionary:
	var managed := String(world_state.get("managed_nation", ""))
	var kids := {}
	var pros := {}
	for p in player_pool:
		var town: String = p.get_hometown()
		if town == "":
			continue
		var key := "%s|%s" % [String(p.nation), town]
		if int(p.age) <= TOWN_CAMP_MAX_AGE:
			if not kids.has(key):
				kids[key] = {"skaters": [], "goalies": []}
			(kids[key]["goalies" if String(p.position) == "G" else "skaters"] as Array).append(p)
		elif int(p.age) >= TOWN_PRO_MIN_AGE and String(p.current_team_name) != "":
			if not pros.has(key):
				pros[key] = {}
			var slot := "goalie" if String(p.position) == "G" else "skater"
			var best = pros[key].get(slot)
			if best == null or float(p.current_ability) > float(best.current_ability):
				pros[key][slot] = p
	var rinks_cache := {}
	# Named venues per town, counted once.
	var venue_count := {}
	for v in world_state.get("venues", {}).get("venues", {}).values():
		var vk := "%s|%s" % [String(v["nation"]), String(v["city"])]
		venue_count[vk] = int(venue_count.get(vk, 0)) + 1
	var summary := {"towns": 0, "players": 0, "improved": 0, "badges": 0, "list": []}
	for key in kids.keys():
		if not pros.has(key):
			continue
		var parts := String(key).split("|")
		var nation := parts[0]
		var town := parts[1]
		if not rinks_cache.has(nation):
			rinks_cache[nation] = _town_rinks(country_database, nation)
		if float(rinks_cache[nation].get(town, 0.0)) + float(venue_count.get(key, 0)) < 0.5:
			continue
		var group: Dictionary = kids[key]
		var town_pros: Dictionary = pros[key]
		var skater_pro = town_pros.get("skater")
		var goalie_pro = town_pros.get("goalie")
		var ran := false
		if skater_pro != null and not (group["skaters"] as Array).is_empty():
			var q := town_camp_quality(skater_pro)
			if q > 0.0:
				var res := _town_camp_sim.run_session(group["skaters"], town_camp_type(skater_pro), q * TOWN_SESSION_SHARE)
				ran = true
				if nation == managed:
					_add_town_summary(summary, town, skater_pro, town_camp_type(skater_pro), q, res)
		var coach = goalie_pro if goalie_pro != null else skater_pro
		if coach != null and not (group["goalies"] as Array).is_empty():
			var gq := town_camp_quality(coach) * (1.0 if goalie_pro != null else 0.5)
			if gq > 0.0:
				var gres := _town_camp_sim.run_session(group["goalies"], "Goaltending", gq * TOWN_SESSION_SHARE)
				ran = true
				if nation == managed:
					_add_town_summary(summary, town, coach, "Goaltending", gq, gres)
		if ran and nation == managed:
			summary["towns"] = int(summary["towns"]) + 1
	(summary["list"] as Array).sort_custom(func(a, b) -> bool: return float(a["quality"]) > float(b["quality"]))
	world_state["town_camps"] = summary
	return summary


func _add_town_summary(summary: Dictionary, town: String, pro, camp_type: String, q: float, res: Dictionary) -> void:
	summary["players"] = int(summary["players"]) + int(res["players"])
	summary["improved"] = int(summary["improved"]) + int(res["improved"])
	summary["badges"] = int(summary["badges"]) + int(res["badges"])
	(summary["list"] as Array).append({"town": town, "pro": pro.get_full_name(), "ability": int(round(float(pro.current_ability))),
		"type": camp_type, "quality": q, "players": int(res["players"]), "improved": int(res["improved"])})


## Rinks per town: the town's share of the nation's rinks (by population).
func _town_rinks(country_database, nation: String) -> Dictionary:
	var out := {}
	var state := infrastructure(country_database, nation)
	var total := 0
	for t in HockeyTowns.RINK_TIERS:
		total += NationInfrastructure.count(state, String(t))
	var pop := maxf(1.0, float(state.get("pop", 1000000)))
	for c in HockeyTowns.cities(state, nation):
		out[String(c["city"])] = float(total) * float(c["pop"]) * 1000.0 / pop
	return out


# ======================================================================= senior camps

## The month before the Worlds or the Olympics every nation brings its best 40 seniors
## together: they get to know each other (chemistry, as two national team games each
## pair) and the manager sees a camp form rating to help pick the squad.
const SENIOR_CAMP_SIZE := 40
const SENIOR_CAMP_GAMES := 2


func _run_senior_camps(world_state: Dictionary, player_pool: Array, year: int, month: int) -> Array:
	var next_year := year + 1 if month == 12 else year
	var next_month := 1 if month == 12 else month + 1
	var upcoming := {}
	for t in due_tournaments(world_state, next_year, next_month):
		if String(t["id"]) in ["worlds", "olympics"]:
			upcoming = t
			break
	if upcoming.is_empty():
		return []
	var managed := String(world_state.get("managed_nation", ""))
	var by_nation := {}
	for p in player_pool:
		if int(p.age) < 18:
			continue
		var n: String = p.sporting_nation()
		if not by_nation.has(n):
			by_nation[n] = []
		(by_nation[n] as Array).append(p)
	var news: Array = []
	for n in by_nation.keys():
		var list: Array = by_nation[n]
		list.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
		var camp: Array = list.slice(0, mini(SENIOR_CAMP_SIZE, list.size()))
		for i in range(camp.size()):
			for j in range(camp.size()):
				if i != j:
					camp[i].add_intl_games(int(camp[j].id), SENIOR_CAMP_GAMES, year)
		if String(n) != managed or is_clicker(world_state):
			continue
		var form := {}
		var ranked: Array = []
		for p in camp:
			var f := int(round(float(p.current_ability) + _rng.randfn(0.0, 4.0) + CharacterTraits.effect(p, "camp_gain") * 10.0))
			form[str(int(p.id))] = f
			ranked.append([f, p.get_full_name()])
		ranked.sort_custom(func(a, b) -> bool: return int(a[0]) > int(b[0]))
		world_state["senior_camp"] = {"tid": String(upcoming["id"]), "year": next_year, "name": String(upcoming["name"]), "form": form}
		var best: Array = []
		for i in range(mini(3, ranked.size())):
			best.append("%s (%d)" % [String(ranked[i][1]), int(ranked[i][0])])
		news.append("Senior camp before the %s: %d invited. Standouts: %s. Camp form shows on the squad page." % [
			String(upcoming["name"]), camp.size(), ", ".join(PackedStringArray(best))])
	return news


## Your tournament squad starts as your U18/U20 roster (juniors) or your 25 best by camp
## form (seniors). You can still change it until the first game.
func _default_user_squad(world_state: Dictionary, player_pool: Array, state: Dictionary, nation: String) -> void:
	var tid := String(state.get("id", ""))
	var ids: Array = []
	if tid == "wjc" or tid == "u18_worlds":
		var program: Dictionary = _country_db_ref.get_program(nation) if _country_db_ref != null else {}
		ids = NationalProgram.roster_ids(program, "u20" if tid == "wjc" else "u18").duplicate()
	else:
		var camp: Dictionary = world_state.get("senior_camp", {})
		var form: Dictionary = camp.get("form", {}) if String(camp.get("tid", "")) == tid else {}
		if form.is_empty():
			return
		var scored: Array = []
		for k in form.keys():
			scored.append([int(form[k]), int(k)])
		scored.sort_custom(func(a, b) -> bool: return int(a[0]) > int(b[0]))
		for row in scored:
			ids.append(int(row[1]))
	if ids.is_empty():
		return
	var lookup := TournamentRunner.build_lookup(player_pool)
	var max_age := int(state.get("max_age", 99))
	var picked: Array = []
	var goalies := 0
	for pid in ids:
		var p = lookup.get(int(pid))
		if p == null or int(p.age) > max_age:
			continue
		if picked.size() >= TournamentRunner.SQUAD_MAX:
			break
		picked.append(int(pid))
		if String(p.position) == "G":
			goalies += 1
	# Keep enough goalies: swap the last skaters picked for the next goalies in line.
	var slot := picked.size() - 1
	for pid in ids:
		if goalies >= 3 or slot < 0:
			break
		var g = lookup.get(int(pid))
		if g == null or String(g.position) != "G" or picked.has(int(pid)) or int(g.age) > max_age:
			continue
		while slot >= 0 and String(lookup[int(picked[slot])].position) == "G":
			slot -= 1
		if slot < 0:
			break
		picked[slot] = int(pid)
		slot -= 1
		goalies += 1
	_tournaments.set_user_squad(state, picked, lookup)


## Coaches (salaries; the July market) and the managed federation's monthly books.
func _process_staff_and_money(world_state: Dictionary, country_database, month: int) -> Array:
	# Puck Clicker: your nation's coach and books run themselves, like every AI nation's.
	var managed := "" if is_clicker(world_state) else String(world_state.get("managed_nation", ""))
	Coaches.seed(world_state, country_database, _rng)
	var news: Array = []
	if managed != "":
		var country: Dictionary = country_database.get_country_ref(managed)
		var fed := Federation.data(world_state)
		if not bool(fed.get("started", false)):
			Federation.ensure(world_state, country)
			Federation.set_goals(world_state, managed)
		Federation.monthly(world_state, country)
	news.append_array(Coaches.monthly(world_state, country_database, _rng, month, managed))
	_tournaments.coach_map = Coaches.map(world_state)
	return news


## After December, for the managed nation: next year's budget from the board, results and fees.
func _federation_year_end(world_state: Dictionary, country_database, year: int) -> Array:
	var managed := String(world_state.get("managed_nation", ""))
	if managed == "" or is_clicker(world_state):
		return []
	var country: Dictionary = country_database.get_country_ref(managed)
	var finances: Dictionary = country.get("program_finances", {})
	var core := float(finances.get("annual_budget", 0.25))
	var fed := Federation.data(world_state)
	var budget := Federation.year_end(world_state, managed, year, core)
	finances["annual_budget"] = snappedf(budget, 0.01)
	Federation.set_goals(world_state, managed)
	return ["%d books closed: $%.2fM in the bank. The board is %s; next year's budget is $%.2fM (was $%.2fM before results)." % [
		year, float(fed["balance"]), Federation.mood(float(fed["confidence"])).to_lower(), budget, core],
		"New goals for %d are on the Federation page." % (year + 1)]


## Results of the managed nation's lower-division and Olympic qualification tournaments,
## kept until the main tournament is played: {"worlds_2027|d1a": {division, order, meetings}}.
static func _user_results(world_state: Dictionary) -> Dictionary:
	if not world_state.has("user_division_results"):
		world_state["user_division_results"] = {}
	return world_state["user_division_results"]


## A tournament this month the managed nation plays and hasn't played yet, or {}:
## the Top Division or Olympics it qualified for, its lower division, or its Olympic
## qualification group. A lower division or qualification group comes back with
## "division" set (and "members" for qualification).
func user_tournament_due(world_state: Dictionary, player_pool: Array) -> Dictionary:
	var nation := String(world_state.get("managed_nation", ""))
	if nation == "" or not (world_state.get("active_tournament", {}) as Dictionary).is_empty():
		return {}
	var year := int(world_state.get("year", 2026))
	var completed: Dictionary = world_state.get("completed_tournaments", {})
	var results := _user_results(world_state)
	for t in due_tournaments(world_state, year, int(world_state.get("month", 1))):
		var key := TournamentRunner.key_for(t, year)
		if completed.has(key):
			continue
		var tid := String(t["id"])
		if tid == "olympics" and not results.has(key + "|oq"):
			var d := InternationalDivisions.data(world_state)
			if not (d["olympic_fields"] as Dictionary).has(str(year)):
				var group := InternationalDivisions.qualification_group(_ranked_nations([]), nation)
				if not group.is_empty():
					var q: Dictionary = t.duplicate()
					q["division"] = "oq"
					q["members"] = group
					q["name"] = "Olympic Qualification"
					q["label"] = "Final Olympic Qualification"
					q["weight"] = 0.8
					return q
		var field := _tournament_field(world_state, player_pool, t)
		if tid != "olympics" and not TournamentDatabase.divisions_of(tid).is_empty():
			var div := InternationalDivisions.division_of(world_state, tid, nation)
			if div != "" and div != "top":
				if results.has("%s|%s" % [key, div]):
					continue
				var lower: Dictionary = t.duplicate()
				lower["division"] = div
				lower["members"] = InternationalDivisions.members(world_state, tid, div)
				lower["label"] = TournamentDatabase.division_name(tid, div)
				lower["weight"] = 0.5
				return lower
		for entry in TournamentRunner.qualified(t, field):
			if String(entry["nation"]) == nation:
				return t
	return {}


## Draws the tournament with the managed nation in it and keeps it in the world state.
## Returns {} if your nation can't ice a team (the division is then simmed as usual).
func begin_user_tournament(world_state: Dictionary, player_pool: Array, t: Dictionary) -> Dictionary:
	var year := int(world_state.get("year", 2026))
	var nation := String(world_state.get("managed_nation", ""))
	var state := {}
	if t.has("division"):
		var key := "%s|%s" % [TournamentRunner.key_for(t, year), String(t["division"])]
		var group_id := String(TOURNAMENT_AGE_GROUP.get(String(t["id"]), "senior"))
		var all := _build_age_group_nation_strengths(world_state, player_pool, int(t["max_age"]), group_id)
		var by_nation := {}
		for e in all:
			if _has_goalie(e["players"]):
				by_nation[String(e["nation"])] = e
		var entries: Array = []
		for n in t.get("members", []):
			if by_nation.has(String(n)):
				entries.append(by_nation[String(n)])
		if by_nation.has(nation):
			state = _tournaments.start(t, entries, year, nation,
				{"format": "round_robin", "division": String(t["division"]), "label": String(t.get("label", ""))})
		if state.is_empty():
			_user_results(world_state)[key] = {"skipped": true, "division": String(t["division"])}
			return {}
		state["result_key"] = key
		state["name"] = "%s %s" % [String(t["name"]), String(t.get("label", ""))] if String(t["division"]) != "oq" \
			else String(t["label"])
	else:
		state = _tournaments.start(t, _tournament_field(world_state, player_pool, t), year, nation)
	# Head coaches for every nation in it (picked up now, in case you just hired one).
	state["coaches"] = Coaches.map(world_state)
	_default_user_squad(world_state, player_pool, state, nation)
	# How heated each of your matchups is (more fights in heated games).
	var heat := {}
	for n in state.get("nations", []):
		if String(n) != nation:
			heat[String(n)] = float(Rivalries.peek(world_state, nation, String(n))["heat"])
	state["heat"] = heat
	world_state["active_tournament"] = state
	return state


func _has_goalie(players: Array) -> bool:
	for p in players:
		if String(p.position) == "G":
			return true
	return false


## Hands out medals and traits; the month's report picks the result up on Continue.
func complete_user_tournament(world_state: Dictionary, player_pool: Array) -> Dictionary:
	var state: Dictionary = world_state.get("active_tournament", {})
	if state.is_empty():
		return {}
	var report := _tournaments.finish(state, TournamentRunner.build_lookup(player_pool))
	if state.has("result_key"):
		# A lower division or qualification group: the main tournament uses this result.
		_user_results(world_state)[String(state["result_key"])] = {"division": String(state.get("division", "")),
			"order": report.get("order", []), "meetings": report.get("meetings", []), "finish": report.get("user_finish", "")}
		world_state["active_tournament"] = {}
		return report
	var completed: Dictionary = world_state.get("completed_tournaments", {})
	completed["%s_%d" % [String(state["id"]), int(state["year"])]] = report
	world_state["completed_tournaments"] = completed
	world_state["active_tournament"] = {}
	return report


var _infra: NationInfrastructure


## A nation's infrastructure state (created from its hockey culture on first use).
func infrastructure(country_database, nation: String) -> Dictionary:
	if country_database == null:
		return {}
	var country: Dictionary = country_database.get_country_ref(nation)
	if country.is_empty():
		return {}
	var state: Dictionary = country.get("infrastructure", {})
	if state.is_empty():
		state = _infra.default_state(nation, country)
		country["infrastructure"] = state
	return state


func infrastructure_engine() -> NationInfrastructure:
	return _infra


func _process_infrastructure_month(world_state: Dictionary, country_database, year: int, month: int) -> Array:
	var managed := String(world_state.get("managed_nation", ""))
	var news: Array = []
	for nation in country_database.list_countries():
		var state := infrastructure(country_database, nation)
		if state.is_empty():
			continue
		if (state.get("history", []) as Array).is_empty():
			state["history"] = [{"year": year, "youth": NationInfrastructure.total(state, "youth"),
				"adults": NationInfrastructure.total(state, "adults")}]
		var lines: Array = _infra.process_month(state, country_database.get_country_ref(nation), month)
		if nation == managed:
			news = lines
	return news


func _process_infrastructure_year(world_state: Dictionary, country_database, year: int) -> void:
	var managed := String(world_state.get("managed_nation", ""))
	for nation in country_database.list_countries():
		var state := infrastructure(country_database, nation)
		if not state.is_empty():
			var ai: bool = String(nation) != managed or is_clicker(world_state)
			_infra.process_year(state, country_database.get_country_ref(nation), year, ai)
			if ai:
				HockeyTowns.ai_invest(state, world_state.get("venues", {}), nation, _rng)


## Every junior and pro team with a name, a city and a home rink (see VenueRegistry).
## Built on first use; new teams (like the managed nation's new junior teams) are added as they appear.
func venues(world_state: Dictionary, player_pool: Array, country_database) -> Dictionary:
	_world_ref = world_state
	var registry: Dictionary = world_state.get("venues", {})
	world_state["venues"] = registry
	var managed := String(world_state.get("managed_nation", ""))
	var teams: Array = []
	if not registry.has("teams"):
		# Teams of the real leagues, from who plays where.
		var rosters := {}
		for p in player_pool:
			var league_id := String(p.current_league_id)
			var team := String(p.current_team_name)
			if league_id == "" or team == "":
				continue
			var key := "%s|%s" % [league_id, team]
			if not rosters.has(key):
				rosters[key] = {}
			rosters[key][String(p.nation)] = int(rosters[key].get(String(p.nation), 0)) + 1
		for key in rosters.keys():
			var league_id := String(key).get_slice("|", 0)
			var league: Dictionary = _league_database.get_league(league_id)
			var league_type := String(league.get("league_type", "pro"))
			if not (league_type in ["pro", "junior"]):
				continue
			# Home nation: the league country most of the roster comes from.
			var countries: Array = league.get("countries", [])
			var nation := "" if countries.is_empty() else String(countries[0])
			var best := -1
			for c in countries:
				var n := int(rosters[key].get(String(c), 0))
				if n > best:
					best = n
					nation = String(c)
			teams.append({"league_id": league_id, "team_name": String(key).get_slice("|", 1), "nation": nation,
				"level": "junior" if league_type == "junior" else "pro",
				"top": league_type == "pro" and int(league.get("tier", 1)) == 1})
	# Junior teams the nations built during the career play in their national junior league.
	for nation in country_database.list_countries():
		var infra := infrastructure(country_database, nation)
		var built := NationInfrastructure.junior_teams(infra) - int(infra.get("base_junior_teams", 0))
		for i in range(maxi(0, built)):
			teams.append({"league_id": "%s_national_junior" % nation, "team_name": "Juniors %d" % (i + 1), "nation": nation,
				"level": "junior", "top": false, "new": true})
	var infra_of := func(n: String) -> Dictionary: return infrastructure(country_database, n)
	VenueRegistry.ensure(registry, teams, infra_of, managed)
	return registry


func league_info(league_id: String) -> Dictionary:
	var made := LeagueSystem.founded(_world_ref, league_id) if not _world_ref.is_empty() else {}
	if not made.is_empty():
		return made
	if league_id.ends_with("_national_junior"):
		return {"league_id": league_id, "name": "%s Junior League" % league_id.trim_suffix("_national_junior"), "league_type": "junior", "tier": 1}
	return _league_database.get_league(league_id)


# ======================================================================= traits

func _update_morale(world_state: Dictionary, player_pool: Array) -> bool:
	var places := TeamMorale.standings_places(world_state.get("venues", {}), LeagueSystem.data(world_state)["seasons"])
	TeamMorale.monthly(player_pool, build_ice_time_map(player_pool), places)
	return true


const MONTHLY_TRAIT_CHANCE := 0.05


## Monthly badge chance falls as a player collects badges: a style forms fast,
## greatness comes slowly. 15% a month with none, about 9% with one badge level,
## 7% with two, 4.4% with four, 2.6% with eight.
const BADGE_CHANCE_START := 0.15
const BADGE_CHANCE_FALLOFF := 0.6
var _badge_lib := BadgeLibrary.new()


static func monthly_badge_chance(p) -> float:
	return BADGE_CHANCE_START / (1.0 + BADGE_CHANCE_FALLOFF * float(BadgeLibrary.badge_points(p)))


## Each month a player may pick up a completely random badge (or level one up);
## the fewer he has, the likelier. Camps stay the deliberate way to build players.
func _roll_monthly_badges(player_pool: Array, _country_database, managed: String) -> Array:
	var news: Array = []
	for p in player_pool:
		if _rng.randf() >= monthly_badge_chance(p):
			continue
		var id := _badge_lib.gain_badge(p, _rng)
		if id == "":
			continue
		p.refresh_visible_traits(_badge_lib.build_visible_badges(p))
		p.recalculate_current_ability()
		if String(p.nation) == managed:
			var badge_name := ""
			for d in BadgeLibrary.all_badges():
				if String(d[0]) == id:
					badge_name = String(d[1])
			news.append("%s (%s, %d) %s %s." % [p.get_full_name(), String(p.position), int(p.age),
				"levelled up" if int(p.badge_levels.get(id, 0)) >= 2 else "learned", badge_name])
	return news


## Every player with room (max 4) has a 5% chance a month of showing a new trait,
## weighted by personality. Returns news lines for the managed nation's players.
func _roll_monthly_traits(player_pool: Array, managed: String) -> Array:
	var news: Array = []
	for p in player_pool:
		if not CharacterTraits.has_personality_room(p) or _rng.randf() >= MONTHLY_TRAIT_CHANCE:
			continue
		var trait_id := CharacterTraits.pick_weighted_trait(p, _rng)
		if trait_id != "" and CharacterTraits.try_add(p, trait_id) and String(p.nation) == managed:
			news.append("%s (%s, %d) is now %s." % [p.get_full_name(), String(p.position), int(p.age),
				String(CharacterTraits.get_definition(trait_id).get("name", trait_id))])
	return news


# ======================================================================= leagues

## What LeagueSystem needs to know about the world.
func league_ctx(world_state: Dictionary, player_pool: Array, country_database) -> Dictionary:
	_world_ref = world_state
	var infra_of := func(n: String) -> Dictionary: return infrastructure(country_database, n)
	return {"registry": venues(world_state, player_pool, country_database), "pool": player_pool,
		"managed": String(world_state.get("managed_nation", "")), "info": league_info,
		"infra_of": infra_of, "nations": country_database.list_countries(), "rng": _rng}


## kind: "pro", "junior" or "regional" (see LeagueSystem.options).
func league_options(world_state: Dictionary, player_pool: Array, country_database, kind: String) -> Dictionary:
	var ctx := league_ctx(world_state, player_pool, country_database)
	return LeagueSystem.options(world_state, ctx, kind, String(ctx["managed"]), LeagueSystem.free_players(player_pool))


func found_league(world_state: Dictionary, player_pool: Array, country_database, kind: String, team_count: int, structure: String) -> String:
	var ctx := league_ctx(world_state, player_pool, country_database)
	var id := LeagueSystem.found(world_state, ctx, kind, String(ctx["managed"]), team_count, structure,
		int(world_state.get("year", 2026)), LeagueSystem.free_players(player_pool), true)
	if id != "":
		LeagueSystem.prepare(world_state, ctx, int(world_state.get("year", 2026)), int(world_state.get("month", 1)))
	return id


func expand_league(world_state: Dictionary, player_pool: Array, country_database, league_id: String) -> bool:
	return LeagueSystem.expand(world_state, league_ctx(world_state, player_pool, country_database), league_id, true)


## Makes sure this month's games of the managed nation's leagues exist (to show and watch them).
func prepare_league_month(world_state: Dictionary, player_pool: Array, country_database) -> void:
	LeagueSystem.prepare(world_state, league_ctx(world_state, player_pool, country_database),
		int(world_state.get("year", 2026)), int(world_state.get("month", 1)))


## Stores a watched league game. m: the match from QuickSim.
func record_league_game(world_state: Dictionary, league_id: String, index: int, m: Dictionary) -> void:
	var s: Dictionary = LeagueSystem.data(world_state)["seasons"].get(league_id, {})
	if s.is_empty() or index < 0 or index >= (s["fixtures"] as Array).size():
		return
	var f: Dictionary = s["fixtures"][index]
	if bool(f["played"]):
		return
	LeagueSystem.record(s, f, int(m["sim"]["score"]["home"]), int(m["sim"]["score"]["away"]),
		String(m.get("final_type", "")) in ["OT", "SO"])
	HistoryBook.credit_watched(world_state, league_id, String(f["h"]), String(f["a"]), m)


## Unsigned 15-20s who get a spot on one of their nation's new junior teams.
func _junior_assignments(player_pool: Array, country_database) -> Dictionary:
	var out := {}
	if country_database == null:
		return out
	var by_nation := {}
	for p in player_pool:
		if int(p.age) > 20 or String(p.current_league_id) != "":
			continue
		var nation := String(p.nation)
		if not by_nation.has(nation):
			by_nation[nation] = []
		(by_nation[nation] as Array).append(p)
	var in_leagues := {}
	for t in (_world_ref.get("venues", {}) as Dictionary).get("teams", {}).values():
		if String(t["level"]) == "junior" and String(t["key"]).begins_with("%s_national_junior|" % String(t["nation"])) \
				and String(t["league_id"]) != "%s_national_junior" % String(t["nation"]):
			in_leagues[String(t["nation"])] = int(in_leagues.get(String(t["nation"]), 0)) + 1
	for nation in by_nation.keys():
		var state := infrastructure(country_database, String(nation))
		if not state.is_empty():
			state["junior_in_leagues"] = int(in_leagues.get(String(nation), 0))
		out.merge(NationInfrastructure.junior_assignments(String(nation), state, by_nation[nation]))
	return out


func _simulate_monthly_friendlies(world_state: Dictionary, player_pool: Array) -> Array:
	var reports: Array = []
	for age_group_variant in AGE_GROUPS:
		var age_group: Dictionary = age_group_variant
		var eligible := _build_age_group_nation_strengths(
			world_state,
			player_pool,
			int(age_group["max_age"]),
			String(age_group["id"])
		)
		if eligible.size() < 2:
			reports.append({
				"age_group": String(age_group["label"]),
				"match_count": 0,
				"matches": [],
				"finalized_roster_nations": []
			})
			continue
		var matches: Array = []
		var finalized_roster_nations: Array[String] = []
		var match_limit: int = min(4, int(floor(float(eligible.size()) / 2.0)))
		var finalized_eligible: Array = []
		var default_eligible: Array = []
		for nation_variant in eligible:
			var nation_entry: Dictionary = nation_variant
			if bool(nation_entry.get("uses_finalized_roster", false)):
				finalized_eligible.append(nation_entry)
				finalized_roster_nations.append(String(nation_entry.get("nation", "")))
			else:
				default_eligible.append(nation_entry)

		finalized_eligible.sort_custom(func(a: Dictionary, b: Dictionary):
			return float(a.get("strength", 0.0)) > float(b.get("strength", 0.0))
		)
		default_eligible.shuffle()
		var paired_nations: Dictionary = {}
		for finalized_entry_variant in finalized_eligible:
			if matches.size() >= match_limit:
				break
			var finalized_entry: Dictionary = finalized_entry_variant
			var finalized_nation := String(finalized_entry.get("nation", ""))
			if paired_nations.has(finalized_nation):
				continue
			var opponent_index := -1
			for i in range(default_eligible.size()):
				var candidate: Dictionary = default_eligible[i]
				var candidate_nation := String(candidate.get("nation", ""))
				if paired_nations.has(candidate_nation) or candidate_nation == finalized_nation:
					continue
				opponent_index = i
				break
			if opponent_index == -1:
				for i in range(finalized_eligible.size()):
					var candidate: Dictionary = finalized_eligible[i]
					var candidate_nation := String(candidate.get("nation", ""))
					if candidate_nation == finalized_nation or paired_nations.has(candidate_nation):
						continue
					opponent_index = -2 - i
					break
			if opponent_index == -1:
				continue
			var opponent: Dictionary = {}
			if opponent_index >= 0:
				opponent = default_eligible[opponent_index]
				default_eligible.remove_at(opponent_index)
			else:
				opponent = finalized_eligible[(-2 - opponent_index)]
			paired_nations[finalized_nation] = true
			paired_nations[String(opponent.get("nation", ""))] = true
			matches.append(_simulate_friendly_match(finalized_entry, opponent, String(age_group["label"])))

		var leftovers: Array = []
		for nation_variant in eligible:
			var nation_entry: Dictionary = nation_variant
			if paired_nations.has(String(nation_entry.get("nation", ""))):
				continue
			leftovers.append(nation_entry)
		leftovers.shuffle()
		var leftover_index := 0
		while matches.size() < match_limit and leftover_index + 1 < leftovers.size():
			var home: Dictionary = leftovers[leftover_index]
			var away: Dictionary = leftovers[leftover_index + 1]
			matches.append(_simulate_friendly_match(home, away, String(age_group["label"])))
			leftover_index += 2
		reports.append({
			"age_group": String(age_group["label"]),
			"match_count": matches.size(),
			"matches": matches,
			"finalized_roster_nations": finalized_roster_nations
		})
	return reports

func _build_age_group_nation_strengths(world_state: Dictionary, player_pool: Array, max_age: int, age_group_id: String) -> Array:
	var nation_players: Dictionary = {}
	for player in player_pool:
		if int(player.age) > max_age:
			continue
		# The national team he plays for (dual nationals pick one; see PlayerMarket.nationality_year).
		var nation: String = player.sporting_nation()
		if not nation_players.has(nation):
			nation_players[nation] = []
		var players: Array = nation_players[nation]
		players.append(player)
		nation_players[nation] = players

	var finalized_friendly_rosters := _build_finalized_friendly_rosters(world_state, player_pool, age_group_id)

	var strengths: Array = []
	for nation in nation_players.keys():
		var players: Array = nation_players[nation]
		var uses_finalized_roster := false
		if finalized_friendly_rosters.has(nation):
			players = finalized_friendly_rosters[nation]
			uses_finalized_roster = true
		if players.size() < 12:
			continue
		players.sort_custom(func(a, b): return float(a.current_ability) > float(b.current_ability))
		var top_count: int = min(players.size(), 18)
		var total := 0.0
		for i in range(top_count):
			total += float(players[i].current_ability)
		strengths.append({
			"nation": String(nation),
			"strength": total / max(top_count, 1),
			"depth": players.size(),
			"players": players,
			"uses_finalized_roster": uses_finalized_roster
		})
	return strengths

func _build_finalized_friendly_rosters(world_state: Dictionary, player_pool: Array, age_group_id: String) -> Dictionary:
	var finalized_map: Dictionary = world_state.get("finalized_rosters", {})
	var current_year := int(world_state.get("year", 2026))
	var current_month := int(world_state.get("month", 1))
	var roster_lookup: Dictionary = {}
	for finalized_variant in finalized_map.values():
		var finalized: Dictionary = finalized_variant
		var context: Dictionary = finalized.get("context", {})
		if String(context.get("type", "")) != "friendly":
			continue
		if String(context.get("age_group", "")) != age_group_id:
			continue
		if int(context.get("year", -1)) != current_year:
			continue
		if int(context.get("month", -1)) != current_month:
			continue
		var roster_players := _players_from_id_list(player_pool, finalized.get("roster_ids", []))
		if roster_players.size() < 12:
			continue
		roster_lookup[String(context.get("nation", ""))] = roster_players
	return roster_lookup

func _players_from_id_list(player_pool: Array, player_ids_variant) -> Array:
	var player_ids: Array = player_ids_variant if player_ids_variant is Array else []
	var players: Array = []
	var wanted_ids: Dictionary = {}
	for player_id in player_ids:
		wanted_ids[int(player_id)] = true
	for player in player_pool:
		if wanted_ids.has(int(player.id)):
			players.append(player)
	return players

## Friendlies are played by the quick sim with each nation's best available players.
func _simulate_friendly_match(home: Dictionary, away: Dictionary, age_group: String) -> Dictionary:
	var home_name := String(home.get("nation", ""))
	var away_name := String(away.get("nation", ""))
	var home_roster := QuickSim.pick_game_roster(home.get("players", []))
	var away_roster := QuickSim.pick_game_roster(away.get("players", []))
	var game: Dictionary = _quick_sim.play(home_name, home_roster, away_name, away_roster, {"overtime": "shootout"})
	var score: Dictionary = game["sim"]["score"]
	return {
		"age_group": age_group,
		"home": home_name,
		"away": away_name,
		"home_goals": int(score["home"]),
		"away_goals": int(score["away"]),
		"final_type": String(game["final_type"]),
		"home_shots": int(game["team_stats"]["home"]["shots"]),
		"away_shots": int(game["team_stats"]["away"]["shots"]),
		"home_roster_source": "finalized" if bool(home.get("uses_finalized_roster", false)) else "generated",
		"away_roster_source": "finalized" if bool(away.get("uses_finalized_roster", false)) else "generated"
	}

## In-season months: every player develops a little from the league he plays in,
## more if he plays big minutes, shaped by his plan and his nation's ideal.
func _develop_players_in_leagues(player_pool: Array, month: int, country_database = null) -> Dictionary:
	if not DevelopmentEngine.SEASON_MONTHS.has(month):
		return {"in_season": false}
	var breakouts := 0
	var slumps := 0
	var ice_times := build_ice_time_map(player_pool)
	var ideals := {}
	var juniors := _junior_assignments(player_pool, country_database)
	for player in player_pool:
		var nation := String(player.nation)
		if not ideals.has(nation):
			var program: Dictionary = country_database.get_program(nation) if country_database != null else {}
			ideals[nation] = String(program.get("ideal", ""))
		var league: Dictionary = league_info(String(player.current_league_id)) if String(player.current_league_id) != "" else {}
		if league.is_empty() and juniors.has(int(player.id)):
			league = juniors[int(player.id)]
		var outcome: String = _development_engine.develop_in_league_month(player, league, float(ice_times.get(int(player.id), 0.5)), String(ideals[nation]))
		if outcome == "breakout":
			breakouts += 1
		elif outcome == "slump":
			slumps += 1
	return {"in_season": true, "players": player_pool.size(), "breakouts": breakouts, "slumps": slumps}

## Share of ice time from each team's depth chart (by ability within position):
## forwards 1.0 / 0.8 / 0.6 / 0.4 by line, defence 1.0 / 0.8 / 0.6 by pair,
## starting goalie 1.0, backup 0.35; extras 0.15. Players without a team: 0.5.
static func build_ice_time_map(player_pool: Array) -> Dictionary:
	var teams := {}
	for p in player_pool:
		var team := String(p.current_team_name)
		if team == "":
			continue
		var key := "%s|%s" % [String(p.current_league_id), team]
		if not teams.has(key):
			teams[key] = {"F": [], "D": [], "G": []}
		var group := "G" if String(p.position) == "G" else ("D" if String(p.position) in ["LD", "RD"] else "F")
		(teams[key][group] as Array).append(p)
	var out := {}
	var by_ability := func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability)
	for key in teams.keys():
		var t: Dictionary = teams[key]
		for group in ["F", "D", "G"]:
			var list: Array = t[group]
			list.sort_custom(by_ability)
			for i in range(list.size()):
				var share := 0.15
				match group:
					"F":
						share = [1.0, 0.8, 0.6, 0.4][i / 3] if i < 12 else 0.15
					"D":
						share = [1.0, 0.8, 0.6][i / 2] if i < 6 else 0.15
					"G":
						share = [1.0, 0.35][i] if i < 2 else 0.1
				out[int(list[i].id)] = share
	return out

## Year end: retirements, then each nation's intake of new 15-year-olds.
func _process_retirements_and_intake(player_pool: Array, country_database) -> Dictionary:
	var kept: Array = []
	var retired := 0
	var max_id := 0
	var legends: Array = []
	var managed := String(_world_ref.get("managed_nation", ""))
	for p in player_pool:
		max_id = maxi(max_id, int(p.id))
		if _rng.randf() < _retirement_chance(p):
			retired += 1
			# Hall of Fame and national records keep the ones who earned it.
			var line := HistoryBook.retire(_world_ref, p, int(_world_ref.get("year", 2026))) if not _world_ref.is_empty() else ""
			if line != "" and p.sporting_nation() == managed:
				legends.append(line)
		else:
			kept.append(p)
	player_pool.clear()
	player_pool.append_array(kept)

	var added := 0
	var shaped := 0
	var next_id := max_id + 1
	# Who grew up where (a town's best products raise its youth program).
	var alumni := HockeyTowns.alumni(player_pool)
	# Puck Clicker: your clicks, your store and the puck of the day shape your nation's class.
	var clicker_intake: Dictionary = (_world_ref.get("clicker", {}) as Dictionary).get("intake", {})
	for nation in country_database.list_countries():
		# Grassroots: more registered kids means more (and better) 15-year-olds.
		var infra: Dictionary = infrastructure(country_database, nation)
		var count_mult := 1.0
		var extra_quality := 0.0
		var ideal := String(country_database.get_program(nation).get("ideal", ""))
		if nation == managed and not clicker_intake.is_empty():
			count_mult = float(clicker_intake.get("count_mult", 1.0))
			extra_quality = float(clicker_intake.get("quality", 0.0))
			if String(clicker_intake.get("ideal", "")) != "":
				ideal = String(clicker_intake["ideal"])
		var count := maxi(1, int(round(float(_population.estimate_player_pool_size(nation)) / 16.0 * _rng.randf_range(0.8, 1.2) * NationInfrastructure.intake_multiplier(infra) * count_mult)))
		# Rinks and leagues move the nation's bell curve (PlayerTuning.footprint).
		var shift := curve_shift(country_database, nation)
		var quality_bonus := extra_quality
		# Hockey towns: better youth programs send more (and better) kids.
		var towns := HockeyTowns.intake_weights(infra, _world_ref.get("venues", {}), nation, alumni.get(nation, {})) if not infra.is_empty() else []
		# Roll the class first: its best fifth are top prospects, who mostly come from the best programs.
		var rolls: Array = []
		for _i in range(count):
			rolls.append(_population.roll_quality_shifted(nation, float(shift["mean"]), float(shift["sd"])))
		rolls.sort()
		rolls.reverse()
		var elite_count := int(ceil(float(count) * 0.2))
		for i in range(count):
			var town := HockeyTowns.pick(towns, _rng, i < elite_count)
			var position := _population._roll_country_position()
			# Teenagers start well below where they'll end up; programs and leagues do the rest.
			var quality := clampi(int(round(PlayerTuning.intake_quality(float(rolls[i])) + quality_bonus + float(town.get("bonus", 0.0)))), 1, 100)
			var p = _population._player_generator.generate_player_for_position_quality(nation, position, 15, quality)
			p.id = next_id
			if not town.is_empty():
				p.set_hometown(String(town["city"]))
			next_id += 1
			if _program.shape_newgen(p, ideal):
				shaped += 1
			player_pool.append(p)
			added += 1
	return {"retired": retired, "newgens": added, "newgens_with_ideal_badge": shaped, "pool_size": player_pool.size(),
		"legends": legends}

## Every national program keeps at least a full U18 team: 4 C, 4 LW, 4 RW,
## 3 LD, 3 RD, 2 G aged 17 or younger. Missing spots get new 15-17-year-olds.
const YOUTH_TEAM_NEEDS := {"C": 4, "LW": 4, "RW": 4, "LD": 3, "RD": 3, "G": 2}

func ensure_youth_teams(player_pool: Array, country_database) -> int:
	var counts := {}
	var max_id := 0
	for p in player_pool:
		max_id = maxi(max_id, int(p.id))
		if int(p.age) > CampSimulator.MAX_CAMP_AGE:
			continue
		var nation := String(p.nation)
		if not counts.has(nation):
			counts[nation] = {}
		counts[nation][String(p.position)] = int(counts[nation].get(String(p.position), 0)) + 1
	var added := 0
	var next_id := max_id + 1
	for nation in country_database.list_countries():
		var have: Dictionary = counts.get(nation, {})
		var ideal := String(country_database.get_program(nation).get("ideal", ""))
		for position in YOUTH_TEAM_NEEDS.keys():
			var missing := int(YOUTH_TEAM_NEEDS[position]) - int(have.get(position, 0))
			for _i in range(maxi(0, missing)):
				var age := _rng.randi_range(15, CampSimulator.MAX_CAMP_AGE)
				var quality := clampi(int(round(PlayerTuning.intake_quality(float(_population._roll_country_quality(nation))) + float(age - 15) * 3.0)), 1, 100)
				var p = _population._player_generator.generate_player_for_position_quality(nation, String(position), age, quality)
				p.id = next_id
				next_id += 1
				_program.shape_newgen(p, ideal)
				player_pool.append(p)
				added += 1
	return added

## A player made in the creator: a teenager in your program, with skills rolled like any
## other prospect from his nation. data: {face, first, last, position, hand, hometown, age}.
func create_custom_player(world_state: Dictionary, player_pool: Array, nation: String, data: Dictionary):
	var max_id := 0
	for p in player_pool:
		max_id = maxi(max_id, int(p.id))
	var age := clampi(int(data.get("age", 16)), 15, 18)
	var quality := clampi(int(round(PlayerTuning.intake_quality(float(_population._roll_country_quality(nation))) + float(age - 15) * 3.0)), 1, 100)
	var p = _population._player_generator.generate_player_for_position_quality(nation, String(data.get("position", "C")), age, quality)
	p.id = max_id + 1
	p.birth_year = int(world_state.get("year", 2026)) - age
	apply_identity(p, data)
	player_pool.append(p)
	return p


## Name, shot, hometown and face from the creator (position too, for skaters).
func apply_identity(p, data: Dictionary) -> void:
	p.first_name = String(data.get("first", p.first_name))
	p.last_name = String(data.get("last", p.last_name))
	var position := String(data.get("position", p.position))
	if (position == "G") == (String(p.position) == "G"):
		p.position = position
	p.handedness = String(data.get("hand", p.handedness))
	var town := String(data.get("hometown", ""))
	if town != "" and town != String(p.hometown):
		p.set_hometown(town)
	p.ensure_youth_history()
	p.appearance = (data.get("face", p.get_appearance()) as Dictionary).duplicate(true)
	p.custom = true


## A player from a roster pack: any age, with the pack's skills if it has them.
## entry: {nation, first, last, position, hand, hometown, age, face, stats}.
func create_pack_player(world_state: Dictionary, player_pool: Array, entry: Dictionary):
	var nation := String(entry.get("nation", ""))
	if _country_db_ref != null and _country_db_ref.get_country_ref(nation).is_empty():
		return null
	var max_id := 0
	for p in player_pool:
		max_id = maxi(max_id, int(p.id))
	var age := clampi(int(entry.get("age", 20)), 15, 42)
	var p = _population._player_generator.generate_player_for_position_quality(nation, String(entry.get("position", "C")), age, 50)
	p.id = max_id + 1
	p.birth_year = int(world_state.get("year", 2026)) - age
	var stats: Dictionary = entry.get("stats", {})
	for k in stats.keys():
		if p.core_stats.has(k):
			p.core_stats[k] = clampf(float(stats[k]), 20.0, 99.0)
	p.recalculate_current_ability()
	apply_identity(p, entry)
	player_pool.append(p)
	return p


func _retirement_chance(p) -> float:
	var age := int(p.age)
	var ability := float(p.current_ability)
	if age >= 40:
		return 1.0
	if age >= 35:
		return 0.30 + float(age - 35) * 0.15
	if age >= 31:
		return 0.06 + float(age - 31) * 0.04 + (0.10 if ability < 50.0 else 0.0)
	if age >= 22 and ability < 38.0:
		return 0.12
	return 0.0

## Once a year every player picks up a bell-curved number of badges (fewer as he collects
## more; see PlayerTuning). Returns news lines for the managed nation's players.
func _roll_yearly_badges(player_pool: Array, managed: String) -> Array:
	var news: Array = []
	var names := {}
	for d in BadgeLibrary.all_badges():
		names[String(d[0])] = String(d[1])
	for p in player_pool:
		var n := PlayerTuning.badges_this_year(BadgeLibrary.badge_points(p), _rng)
		var gained: Array = []
		for _i in range(n):
			var id := _badge_lib.gain_badge(p, _rng)
			if id != "":
				gained.append(String(names.get(id, id)))
		if gained.is_empty():
			continue
		p.refresh_visible_traits(_badge_lib.build_visible_badges(p))
		p.recalculate_current_ability()
		if String(p.nation) == managed:
			news.append("%s (%s, %d) picked up %s." % [p.get_full_name(), String(p.position), int(p.age), ", ".join(PackedStringArray(gained))])
	return news


func _develop_players_for_year(player_pool: Array, season_year: int) -> Dictionary:
	var breakthroughs := 0
	var new_badges := 0
	var new_traits := 0
	for player in player_pool:
		var league: Dictionary = _league_database.get_league(String(player.current_league_id))
		var competition := 0.3
		if not league.is_empty():
			var rank := int(league.get("seeding_rank", 99))
			competition = clampf(1.0 - float(rank - 1) / 25.0, 0.1, 1.0)
		var environment := {
			"competition_level": competition,
			"coaching_quality": 0.1 + competition * 0.8,
			"ice_time": 0.5,
			"camp_quality": 0.0,
			"year": season_year,
			"league_name": String(player.current_league_name) if String(player.current_league_name) != "" else "Unassigned",
			"team_name": String(player.current_team_name)
		}
		var record: Dictionary = _development_engine.progress_player(player, environment)
		if String(record.get("change", "")) == "Breakthrough":
			breakthroughs += 1
		if String(record.get("new_badge", "")) != "":
			new_badges += 1
		if String(record.get("new_character_trait", "")) != "":
			new_traits += 1
	return {
		"players_developed": player_pool.size(),
		"breakthroughs": breakthroughs,
		"new_badges": new_badges,
		"new_character_traits": new_traits
	}

const OFFSEASON_MONTH := 7


## The off-season: contracts tick down, then the market (see PlayerMarket) moves
## players; founded leagues fill their gaps from who's left; new deals get contracts.
func _process_offseason(world_state: Dictionary, player_pool: Array, roster_seeder, country_database, year: int) -> Array:
	for player in player_pool:
		if int(player.contract_years_remaining) > 0:
			player.contract_years_remaining -= 1
	var ctx := league_ctx(world_state, player_pool, country_database)
	var lp := LeagueSystem.data(world_state)
	var market := PlayerMarket.new(_rng)
	var sign := func(p) -> void: _assign_contract(p, year)
	var report := market.run(player_pool, _league_database.list_leagues(), ctx["registry"], lp["seasons"], sign,
		String(world_state.get("managed_nation", "")), lp["founded"])
	LeagueSystem.fill_rosters(world_state, ctx)
	for player in player_pool:
		if String(player.current_league_id) != "" and int(player.contract_years_remaining) <= 0:
			_assign_contract(player, year)
	country_database.apply_league_representation_summary(roster_seeder._build_national_representation_report(player_pool))
	world_state["last_market"] = {"year": year, "moves": int(report["moves"]), "re_signed": int(report["re_signed"]),
		"released": int(report["released"]), "drafted": int(report["drafted"])}
	return report["news"]


func _process_year_end_contracts(player_pool: Array, year: int, roster_seeder, country_database, world_state: Dictionary = {}) -> Dictionary:
	var expiring_contracts := 0
	for player in player_pool:
		if int(player.contract_years_remaining) > 0:
			player.contract_years_remaining -= 1
		if int(player.contract_years_remaining) <= 0:
			expiring_contracts += 1

	var seeding_report: Dictionary = roster_seeder.seed_players_to_leagues(player_pool)
	country_database.apply_league_representation_summary(seeding_report.get("national_representation", {}))
	# The real leagues were just re-signed; founded leagues take who's left.
	if not world_state.is_empty():
		LeagueSystem.fill_rosters(world_state, league_ctx(world_state, player_pool, country_database))

	var re_signed := 0
	for player in player_pool:
		if int(player.contract_years_remaining) > 0:
			continue
		_assign_contract(player, year)
		re_signed += 1

	return {
		"expiring_contracts": expiring_contracts,
		"re_signed_contracts": re_signed,
		"seeding_report": seeding_report
	}

func _assign_contract(player, year: int) -> void:
	var league := _league_database.get_league(String(player.current_league_id))
	var seeding_rank := int(league.get("seeding_rank", 99))
	var years := _roll_contract_years(seeding_rank, float(player.current_ability))
	var aav := _estimate_contract_aav(seeding_rank, float(player.current_ability))
	player.contract_years_total = years
	player.contract_years_remaining = years
	player.contract_value_aav = aav
	player.contract_value_total = aav * float(years)
	player.contract_signed_year = year

func _roll_contract_years(seeding_rank: int, ability: float) -> int:
	if seeding_rank <= 3:
		return clampi(int(round(_rng.randfn(5.0 + ability / 40.0, 1.2))), 2, 8)
	if seeding_rank <= 10:
		return clampi(int(round(_rng.randfn(3.8 + ability / 55.0, 1.0))), 1, 6)
	return clampi(int(round(_rng.randfn(2.5 + ability / 70.0, 0.8))), 1, 4)

func _estimate_contract_aav(seeding_rank: int, ability: float) -> float:
	if seeding_rank <= 1:
		return snappedf(maxf(0.85, (ability - 35.0) * 0.18), 0.01)
	if seeding_rank <= 3:
		return snappedf(maxf(0.35, (ability - 35.0) * 0.09), 0.01)
	if seeding_rank <= 10:
		return snappedf(maxf(0.12, (ability - 35.0) * 0.04), 0.01)
	return snappedf(maxf(0.04, (ability - 35.0) * 0.015), 0.01)
