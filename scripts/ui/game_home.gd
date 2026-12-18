extends Control
## The main career screen (phone portrait). Uncluttered home for the person
## running a nation's hockey program:
##   header  - nation, date, budget
##   Continue button - advance one month
##   cards   - this month's news, youth program, top prospects, national team
##   bottom bar - Home / Players / Program / Matches / Menu
## New games start with a nation picker; the world is generated and saved here.

const SaveGameManagerScript = preload("res://scripts/world/save_game_manager.gd")
const CountryDatabaseScript = preload("res://scripts/world/country_database.gd")
const WorldPopulationGeneratorScript = preload("res://scripts/world/world_population_generator.gd")
const WorldCycleSimulatorScript = preload("res://scripts/world/world_cycle_simulator.gd")
const WorldRosterSeederScript = preload("res://scripts/world/world_roster_seeder.gd")
const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const DEBUG_HUB_SCENE := "res://scenes/debug/debug_hub.tscn"

const BG := Color(0.055, 0.075, 0.10)
const CARD := Color(0.095, 0.13, 0.17)
const LINE := Color(0.22, 0.29, 0.33)
const INK := Color(0.94, 0.95, 0.91)
const INK_DIM := Color(0.66, 0.71, 0.72)
const ACCENT := Color(0.88, 0.58, 0.25)
const GOOD := Color(0.52, 0.82, 0.56)
const BAD := Color(0.92, 0.52, 0.46)
const TOURNAMENT_TITLES := {"worlds": "World Championship", "wjc": "World Juniors", "u18_worlds": "U18 Worlds"}
const MEMBER_TITLES := {"full": "IIHF member", "associate": "IIHF associate", "none": "No hockey federation"}
const MONTH_NAMES := ["", "January", "February", "March", "April", "May", "June", "July",
	"August", "September", "October", "November", "December"]

var _countries: CountryDatabase = CountryDatabaseScript.new()
var _population: WorldPopulationGenerator = WorldPopulationGeneratorScript.new()
var _cycle: WorldCycleSimulator = WorldCycleSimulatorScript.new()
var _seeder: WorldRosterSeeder = WorldRosterSeederScript.new()
var _saves: SaveGameManager = SaveGameManagerScript.new()

var _pool: Array = []
var _world: Dictionary = {}
var _nation := ""
var _save_path := ""
var _save_name := ""
var _page := "home"
var _player_sort := "ability"
var _picking_for_loaded := false
var _picker_rows: Array = []
var _picker_query := ""
var _picker_sort := "ranking"
var _picker_list: VBoxContainer
var _sort_keys: Array = []

var _title: Label
var _subtitle: Label
var _continue_button: Button
var _body: VBoxContainer
var _scroll: ScrollContainer
var _nav: HBoxContainer
var _overlay_layer: CanvasLayer
var _card_view: PlayerCardView
var _program_view: NationalProgramView
var _match_view: MatchCenterView
var _tour_view: TournamentMatchView
var _nation_view: NationView
var _menu_button: Button
var _tour_gi := -1
var _nav_panel: PanelContainer
## How many players the Players page shows (grows with "Show more").
var _players_shown := 40
## The league game being watched: {league_id, index}.
var _league_watch: Dictionary = {}
var _lookup: Dictionary = {}
var _squad_pick: Dictionary = {}
var _squad_message := ""
var _lines_sel: Dictionary = {}
## Roster pack chosen on the New Career screen (added before the first month).
var _boot_roster := ""
var _creator_mode := "manager"
var _creator_player = null
var _staff_message := ""
var _profile_nation := ""
var _profile_back := "world"
var _world_query := ""
var _world_list: VBoxContainer
var _loading: PanelContainer
var _loading_label: Label
var _loading_bar: ProgressBar


func _ready() -> void:
	_build()
	var boot: Dictionary = AppState.consume_boot_request()
	_save_path = String(boot.get("save_path", ""))
	_save_name = String(boot.get("save_name", "Career"))
	if String(boot.get("mode", "")) == "load_save" and _save_path != "":
		_load_career()
	else:
		if _save_path == "":
			_save_path = _saves.create_new_save_path()
		var options: Dictionary = boot.get("options", {})
		_boot_roster = String(options.get("roster", ""))
		match String(options.get("mode", "standard")):
			"random", "challenge":
				# A nation picked for you: anywhere, or from one difficulty tier.
				var rows := _build_picker_rows()
				var tier := int(options.get("tier", -1))
				var pool: Array = []
				for r in rows:
					if String(options.get("mode", "")) == "random" or int(r["level"]) == tier:
						pool.append(String(r["nation"]))
				if pool.is_empty():
					_show_nation_picker()
				else:
					_start_career(String(pool[randi() % pool.size()]))
			_:
				_show_nation_picker()


# ======================================================================= layout

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	# Header.
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", _style(CARD, LINE, 0, 0, 16))
	root.add_child(header)
	var header_box := VBoxContainer.new()
	header_box.add_theme_constant_override("separation", 2)
	header.add_child(header_box)
	var title_row := HBoxContainer.new()
	header_box.add_child(title_row)
	_title = _label("Hockey Nation Manager", 26, INK)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(_title)
	_menu_button = _button("Menu", _on_nav.bind("menu"), 15)
	_menu_button.custom_minimum_size = Vector2(110, 56)
	title_row.add_child(_menu_button)
	_subtitle = _label("", 15, INK_DIM, true)
	header_box.add_child(_subtitle)
	_continue_button = _button("Continue", _on_continue_pressed, 20)
	_continue_button.custom_minimum_size = Vector2(0, 84)
	header_box.add_child(_continue_button)

	# Page body.
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# A little slack so a tap that wobbles isn't taken as a scroll.
	_scroll.scroll_deadzone = 12
	root.add_child(_scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + String(side), 12)
	_scroll.add_child(margin)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 12)
	margin.add_child(_body)

	# Bottom navigation.
	var nav_panel := PanelContainer.new()
	nav_panel.add_theme_stylebox_override("panel", _style(CARD, LINE, 0, 0, 6))
	root.add_child(nav_panel)
	_nav_panel = nav_panel
	# The program and match screens stop above the bar so it's always there.
	nav_panel.resized.connect(_fit_overlays)
	_nav = HBoxContainer.new()
	_nav.add_theme_constant_override("separation", 4)
	nav_panel.add_child(_nav)
	for entry in [["Home", "home"], ["Players", "players"], ["Program", "program"], ["Nation", "nation"], ["World", "world"], ["Matches", "matches"]]:
		var b := _button(String(entry[0]), _on_nav.bind(String(entry[1])), 13)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 72)
		_nav.add_child(b)

	# Full-screen overlays (cards, program, matches) and the loading screen.
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 5
	add_child(_overlay_layer)
	_card_view = PlayerCardView.new()
	_card_view.visible = false
	_card_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card_view.close_requested.connect(func() -> void: _card_view.visible = false)
	_card_view.edit_requested.connect(_on_edit_player)
	_overlay_layer.add_child(_card_view)
	_program_view = NationalProgramView.new()
	_program_view.visible = false
	_program_view.close_requested.connect(_close_overlays)
	_overlay_layer.add_child(_program_view)
	_match_view = MatchCenterView.new()
	_match_view.visible = false
	_match_view.close_requested.connect(_close_overlays)
	_overlay_layer.add_child(_match_view)
	_tour_view = TournamentMatchView.new()
	_tour_view.visible = false
	_tour_view.finished.connect(_on_user_game_finished)
	_overlay_layer.add_child(_tour_view)

	_loading = PanelContainer.new()
	_loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading.add_theme_stylebox_override("panel", _style(BG, BG, 0, 0, 40))
	_loading.visible = false
	var loading_box := VBoxContainer.new()
	loading_box.alignment = BoxContainer.ALIGNMENT_CENTER
	loading_box.add_theme_constant_override("separation", 14)
	_loading.add_child(loading_box)
	_loading_label = _label("", 18, INK, true)
	_loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_box.add_child(_loading_label)
	_loading_bar = ProgressBar.new()
	_loading_bar.custom_minimum_size = Vector2(0, 26)
	loading_box.add_child(_loading_bar)
	_overlay_layer.add_child(_loading)


# ======================================================================= new career

func _show_nation_picker() -> void:
	_page = "picker"
	_nav.get_parent().visible = false
	_menu_button.visible = false
	_continue_button.visible = false
	_title.text = "Choose your nation"
	_subtitle.text = "You'll run its national hockey program: youth camps, development and national teams. Stronger hockey nations have bigger budgets and better coaches.   (build %s)" % String(ProjectSettings.get_setting("application/config/version", "?"))
	_clear(_body)
	_picker_rows = _build_picker_rows()
	# Search bar and sort switch stay put; only the list below them is rebuilt.
	var search := LineEdit.new()
	search.placeholder_text = "Search nations, codes or regions"
	search.clear_button_enabled = true
	search.custom_minimum_size = Vector2(0, 64)
	search.add_theme_font_size_override("font_size", 22)
	search.text = _picker_query
	search.text_changed.connect(_on_picker_search)
	_body.add_child(search)
	var sorts := HBoxContainer.new()
	sorts.add_theme_constant_override("separation", 8)
	for mode in [["ranking", "By ranking"], ["difficulty", "By difficulty"]]:
		var sb := _button(String(mode[1]), _set_picker_sort.bind(String(mode[0])), 16)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0, 60)
		sb.toggle_mode = true
		sb.button_pressed = _picker_sort == String(mode[0])
		sorts.add_child(sb)
	_body.add_child(sorts)
	_picker_list = VBoxContainer.new()
	_picker_list.add_theme_constant_override("separation", 8)
	_picker_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(_picker_list)
	_render_picker_list()


func _on_picker_search(text: String) -> void:
	_picker_query = text
	_render_picker_list()


func _set_picker_sort(mode: String) -> void:
	_picker_sort = mode
	_show_nation_picker()


## One row per nation, worked out once when the picker opens.
func _build_picker_rows() -> Array:
	var ranked: Array = []
	for n in _countries.list_countries_by_current_rank():
		ranked.append(String(n))
	var order := InternationalDivisions.seed_order("worlds", ranked)
	var division_by_nation := {}
	var cursor := 0
	for div in TournamentDatabase.divisions_of("worlds"):
		var teams := int(div["total_teams"])
		for i in range(cursor, mini(order.size(), cursor + teams)):
			division_by_nation[String(order[i])] = String(div["name"])
		cursor += teams
	var rows: Array = []
	for i in range(order.size()):
		var nation := String(order[i])
		var country: Dictionary = _countries.get_country_ref(nation)
		var member := String(country.get("iihf_member", "full"))
		var lvl := 5
		if member != "none":
			if i < 16:
				lvl = 0 if ranked.find(nation) < 8 else 1
			elif i < 28:
				lvl = 2
			elif i < 52:
				lvl = 3
			else:
				lvl = 4
		rows.append({"nation": nation, "rank": _countries.get_current_rank(nation), "seed": i, "level": lvl,
			"division": String(division_by_nation.get(nation, "Unplaced")),
			"search": ("%s %s %s" % [nation, String(country.get("code", "")), String(country.get("region", ""))]).to_lower(),
			"budget": NationalProgram.camp_budget(country), "coaching": NationalProgram.coaching(country)})
	return rows


func _render_picker_list() -> void:
	if _picker_list == null or not is_instance_valid(_picker_list):
		return
	_clear(_picker_list)
	var q := _picker_query.strip_edges().to_lower()
	var rows: Array = []
	for r in _picker_rows:
		if q == "" or String(r["search"]).contains(q):
			rows.append(r)
	if rows.is_empty():
		_picker_list.add_child(_label("No nation matches \"%s\"." % _picker_query, 15, INK_DIM, true))
		return
	var tier_colors := [GOOD, GOOD, ACCENT, ACCENT, BAD, BAD]
	if _picker_sort == "difficulty":
		rows.sort_custom(func(x, y) -> bool:
			if int(x["level"]) != int(y["level"]):
				return int(x["level"]) < int(y["level"])
			return int(x["seed"]) < int(y["seed"]))
	else:
		rows.sort_custom(func(x, y) -> bool: return int(x["rank"]) < int(y["rank"]))
	var last_level := -1
	for r in rows:
		var lvl := int(r["level"])
		var info: Dictionary = InternationalDivisions.DIFFICULTY[lvl]
		if _picker_sort == "difficulty" and lvl != last_level:
			last_level = lvl
			var count := 0
			for x in rows:
				if int(x["level"]) == lvl:
					count += 1
			_picker_list.add_child(_label("%s  (%d)" % [String(info["name"]), count], 20, tier_colors[lvl]))
			_picker_list.add_child(_label(String(info["blurb"]), 13, INK_DIM, true))
		var b := _button("#%d %s   ·   %s\n%s   ·   budget $%.1fM   ·   coaching %d%%" % [int(r["rank"]), String(r["nation"]),
			String(r["division"]), String(info["name"]), float(r["budget"]), int(round(float(r["coaching"]) * 100.0))],
			_on_nation_picked.bind(String(r["nation"])), 15)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 76)
		_picker_list.add_child(b)


func _start_career(nation: String) -> void:
	_nation = nation
	_loading.visible = true
	var countries: Array[String] = _countries.list_countries()
	var total := countries.size() + 3
	var step := 0
	_pool = []
	for country_name in countries:
		step += 1
		if step % 4 == 0:
			_set_loading("Scouting the hockey world: %s" % country_name, step, total)
			await get_tree().process_frame
		_pool.append_array(_population.generate_country_player_pool(country_name))
	_set_loading("Building youth programs", step + 1, total)
	await get_tree().process_frame
	_cycle.ensure_youth_teams(_pool, _countries)
	_world = _cycle.create_world_state(2026, 1)
	_world["managed_nation"] = _nation
	LineChemistry.refresh(_world, _pool)
	_set_loading("Seeding leagues and signing contracts", step + 2, total)
	await get_tree().process_frame
	_cycle.set_country_database(_countries)
	if _boot_roster != "":
		RosterPack.apply(RosterPack.read(_boot_roster), _cycle, _world, _pool)
	_cycle.initialize_contracts_for_world(_pool, int(_world.get("year", 2026)), _countries, _seeder)
	var program := _countries.get_program(_nation)
	program["human"] = true
	if (program.get("camp_plan", []) as Array).is_empty():
		program["camp_plan"] = NationalProgram.new().ai_camp_plan(_countries.get_country_ref(_nation), String(program.get("ideal", "Skating")))
	_set_loading("Saving your career", total, total)
	await get_tree().process_frame
	_cycle.setup_management(_world, _countries)
	_save_name = "%s %d" % [_nation, int(_world.get("year", 2026))]
	_save()
	_loading.visible = false
	_nav.get_parent().visible = true
	_menu_button.visible = true
	_continue_button.visible = true
	# First thing: who are you?
	_open_creator("manager", null)


func _load_career() -> void:
	_loading.visible = true
	_set_loading("Loading your career", 1, 2)
	await get_tree().process_frame
	var result: Dictionary = _saves.load_world(_save_path, _countries)
	_loading.visible = false
	if result.is_empty():
		_title.text = "Could not load that save"
		_subtitle.text = _save_path
		return
	_world = result.get("world_state", {})
	_pool = result.get("player_pool", [])
	LineChemistry.refresh(_world, _pool)
	_cycle.set_country_database(_countries)
	_save_name = String(result.get("metadata", {}).get("save_name", "Career"))
	_nation = String(_world.get("managed_nation", ""))
	if _nation == "":
		for n in _countries.list_countries():
			if bool(_countries.get_program(n).get("human", false)):
				_nation = n
				break
	if _nation == "":
		_show_nation_picker_for_loaded()
		return
	Coaches.map(_world)
	_show_page("home")


## Old saves had no managed nation: let the player pick one without regenerating.
func _show_nation_picker_for_loaded() -> void:
	_show_nation_picker()
	_picking_for_loaded = true


func _on_nation_picked(nation: String) -> void:
	if not _picking_for_loaded:
		_start_career(nation)
		return
	_picking_for_loaded = false
	_nation = nation
	_world["managed_nation"] = nation
	_countries.get_program(nation)["human"] = true
	_nav.get_parent().visible = true
	_menu_button.visible = true
	_continue_button.visible = true
	_save()
	_show_page("home")


func _set_loading(text: String, step: int, total: int) -> void:
	_loading_label.text = text
	_loading_bar.max_value = float(maxi(1, total))
	_loading_bar.value = float(step)


func _save() -> void:
	_saves.save_world(_save_path, _world, _pool, _countries, _save_name)


# ======================================================================= continue

func _on_continue_pressed() -> void:
	if _world.is_empty():
		return
	# A tournament with your nation in it pauses the calendar until it's played.
	if _tournament_active():
		_show_page("tournament")
		return
	var due: Dictionary = _cycle.user_tournament_due(_world, _pool)
	if not due.is_empty():
		var started: Dictionary = _cycle.begin_user_tournament(_world, _pool, due)
		_squad_pick = {}
		_lines_sel = {}
		_save()
		if started.is_empty():
			# Couldn't ice a team: the division is simmed with everyone else.
			_on_continue_pressed()
			return
		_show_page("tournament")
		return
	_continue_button.disabled = true
	_continue_button.text = "Playing the month..."
	await get_tree().process_frame
	_cycle.advance_world_month(_world, _pool, _countries, _seeder)
	_lookup = {}
	_save()
	_continue_button.disabled = false
	_show_page("home")


# ======================================================================= pages

func _on_nav(page: String) -> void:
	_show_page(page)


func _show_page(page: String) -> void:
	_page = page
	# Leaving the program or match screen from the bottom bar.
	if page != "program":
		_program_view.visible = false
	if page != "matches":
		_match_view.visible = false
	_refresh_header()
	match page:
		"home":
			_render_home()
		"players":
			_render_players()
		"program":
			_close_overlays()
			_program_view.open(_countries, _pool, _nation, int(_world.get("year", 2026)))
			_fit_overlays()
			_program_view.visible = true
		"matches":
			_close_overlays()
			_match_view.use_player_pool(_pool)
			_fit_overlays()
			_match_view.visible = true
		"menu":
			_render_menu()
		"tournament":
			_render_tournament()
		"nation":
			_render_nation()
		"squad":
			_render_squad()
		"lines":
			_render_lines()
		"world":
			_render_world()
		"profile":
			_render_profile()
		"staff":
			_render_staff()
		"federation":
			_render_federation()
		"creator":
			_render_creator()
	NationView.touch_scroll(_body)


func _fit_overlays() -> void:
	if _nav_panel == null:
		return
	for view in [_program_view, _match_view]:
		if view != null:
			(view as Control).set_anchors_preset(Control.PRESET_FULL_RECT)
			(view as Control).offset_bottom = -_nav_panel.size.y


func _close_overlays() -> void:
	_program_view.visible = false
	_match_view.visible = false
	_card_view.visible = false
	if _page == "program" or _page == "matches":
		_page = "home"
		_render_home()


func _refresh_header() -> void:
	var month := int(_world.get("month", 1))
	var year := int(_world.get("year", 2026))
	var program := _countries.get_program(_nation)
	var country := _countries.get_country_ref(_nation)
	_title.text = _nation
	_subtitle.text = "%s %d   ·   camp budget $%.2fM (spent $%.2fM)   ·   ideal: %s" % [MONTH_NAMES[month], year,
		NationalProgram.camp_budget(country), float(program.get("budget_spent", 0.0)), String(program.get("ideal", ""))]
	var next_month := month % 12 + 1
	_continue_button.text = "Continue to %s" % MONTH_NAMES[next_month]
	if _tournament_active():
		var state: Dictionary = _world["active_tournament"]
		_continue_button.text = "%s: %s" % [String(state["name"]),
			"finish" if _runner().is_complete(state) else "next game"]


func _render_home() -> void:
	_clear(_body)
	# Older saves: coaches, the federation and the board appear on first look.
	if not _world.has("coaches") or not bool(Federation.data(_world).get("started", false)):
		_world["managed_nation"] = _nation
		_cycle.setup_management(_world, _countries)
	if _tournament_active():
		_body.add_child(_tournament_home_card())
	_body.add_child(_manager_card())
	_body.add_child(_news_card())
	_body.add_child(_federation_card())
	_body.add_child(_coach_card())
	_body.add_child(_hockey_at_home_card())
	_body.add_child(_program_card())
	_body.add_child(_prospects_card())
	_body.add_child(_national_team_card())


func _news_card() -> Control:
	var lines: Array[String] = []
	var report: Dictionary = _world.get("last_month_report", {})
	if report.is_empty():
		lines.append("Welcome to your new job. Set this year's development ideal and plan your camps in the Program tab, then press Continue.")
	else:
		var program_report: Dictionary = report.get("program_report", {})
		for camp in program_report.get("human_camps", []):
			if String(camp.get("nation", "")) == _nation:
				var earned: Array = []
				for e in camp.get("earners", []):
					earned.append(String(e.get("name", "")))
				lines.append("%s camp held: %d players, %s. See Program > Camp Results." % [
					String(camp.get("type", "")), int(camp.get("players", 0)),
					("badges for " + ", ".join(PackedStringArray(earned))) if not earned.is_empty() else "no new badges"])
		for group in report.get("friendlies", []):
			for game in group.get("matches", []):
				if String(game.get("home", "")) == _nation or String(game.get("away", "")) == _nation:
					lines.append("%s friendly: %s %d, %s %d%s" % [String(group.get("age_group", "")), String(game.get("away", "")),
						int(game.get("away_goals", 0)), String(game.get("home", "")), int(game.get("home_goals", 0)),
						"" if String(game.get("final_type", "REG")) == "REG" else " (%s)" % String(game.get("final_type", ""))])
		for t in report.get("tournaments", []):
			# Division results, promotion and relegation (see InternationalDivisions).
			for line in t.get("news", []):
				lines.append(String(line))
			var medals: Array = t.get("medals", [])
			if medals.size() < 3:
				continue
			var placed := ""
			var place := medals.find(_nation)
			if place >= 0:
				placed = "  %s won %s!" % [_nation, ["GOLD", "silver", "bronze"][place]]
			lines.append("%s %d: %s gold, %s silver, %s bronze.%s" % [String(t.get("name", "")), int(t.get("year", 0)),
				String(medals[0]), String(medals[1]), String(medals[2]), placed])
			var others := 0
			for award in t.get("awards", []):
				if String(award.get("nation", "")) == _nation:
					var swap := String(award.get("replaced", ""))
					lines.append("%s is now %s: he %s.%s" % [String(award.get("player", "")), String(award.get("trait", "")),
						String(award.get("reason", "")), "" if swap == "" else " (no longer %s)" % swap])
				else:
					others += 1
			if others > 0:
				lines.append("%d players from other nations earned traits at the %s." % [others, String(t.get("name", ""))])
		for line in report.get("staff_news", []):
			lines.append(String(line))
		for line in report.get("senior_camp_news", []):
			lines.append(String(line))
		var towns: Dictionary = report.get("town_camps", {})
		if int(towns.get("towns", 0)) > 0:
			var tops: Array = []
			for t in (towns.get("list", []) as Array).slice(0, 3):
				tops.append("%s (%s, %d: %s)" % [String(t["town"]), String(t["pro"]), int(t["ability"]), String(t["type"]).to_lower()])
			lines.append("Town camps: %d towns coached %d kids; %d got better, %d new badges. Best: %s." % [int(towns["towns"]),
				int(towns["players"]), int(towns["improved"]), int(towns["badges"]), ", ".join(PackedStringArray(tops))])
		for line in report.get("infrastructure_news", []):
			lines.append(String(line))
		for line in report.get("league_news", []):
			lines.append(String(line))
		for line in report.get("market_news", []):
			lines.append(String(line))
		for line in report.get("intake_report", {}).get("legends", []):
			lines.append(String(line))
		var traits: Array = report.get("trait_news", [])
		for i in range(mini(3, traits.size())):
			lines.append(String(traits[i]))
		if traits.size() > 3:
			lines.append("%d more of your players showed new traits." % (traits.size() - 3))
		var badges: Array = report.get("badge_news", [])
		for i in range(mini(3, badges.size())):
			lines.append(String(badges[i]))
		if badges.size() > 3:
			lines.append("%d more of your players picked up badges." % (badges.size() - 3))
		var intake: Dictionary = report.get("intake_report", {})
		if not intake.is_empty():
			lines.append("New season: %d players retired worldwide and %d new 15-year-olds joined programs." % [int(intake.get("retired", 0)), int(intake.get("newgens", 0))])
		var dev: Dictionary = report.get("league_development", {})
		if bool(dev.get("in_season", false)):
			lines.append("League play this month: %d breakout performances worldwide." % int(dev.get("breakouts", 0)))
		if lines.is_empty():
			lines.append("A quiet month. Nothing needed your attention.")
	var card := _card("This month")
	for line in lines:
		card.add_child(_label("•  " + line, 16, INK, true))
	return card.get_parent().get_parent()


func _program_card() -> Control:
	var program := _countries.get_program(_nation)
	var card := _card("Youth program")
	card.add_child(_label("Ideal: %s" % String(program.get("ideal", "")), 17, ACCENT))
	var upcoming: Array = []
	for camp in program.get("camp_plan", []):
		if String(camp.get("status", "planned")) == "planned":
			upcoming.append("%s: %s (%d%%)" % [MONTH_NAMES[int(camp.get("month", 1))], String(camp.get("type", "")), int(float(camp.get("quality", 0.0)) * 100.0)])
	card.add_child(_label("Upcoming camps: " + (", ".join(upcoming) if not upcoming.is_empty() else "none planned"), 15, INK_DIM, true))
	var open := _button("Open program", _on_nav.bind("program"), 16)
	open.custom_minimum_size = Vector2(0, 64)
	card.add_child(open)
	return card.get_parent().get_parent()


func _prospects_card() -> Control:
	var card := _card("Top prospects (17 and under)")
	var kids: Array = []
	for p in _pool:
		if String(p.nation) == _nation and int(p.age) <= 17:
			kids.append(p)
	kids.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	card.add_child(grid)
	for i in range(mini(6, kids.size())):
		var mini_card := PlayerMiniCard.new()
		mini_card.setup(kids[i])
		mini_card.card_requested.connect(_show_card)
		grid.add_child(mini_card)
	if kids.is_empty():
		card.add_child(_label("No prospects yet.", 15, INK_DIM))
	return card.get_parent().get_parent()


func _national_team_card() -> Control:
	var card := _card("Best players")
	var players: Array = []
	for p in _pool:
		if String(p.nation) == _nation:
			players.append(p)
	players.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	card.add_child(grid)
	for i in range(mini(6, players.size())):
		var mini_card := PlayerMiniCard.new()
		mini_card.setup(players[i])
		mini_card.card_requested.connect(_show_card)
		grid.add_child(mini_card)
	var all := _button("All players", _on_nav.bind("players"), 16)
	all.custom_minimum_size = Vector2(0, 64)
	card.add_child(all)
	return card.get_parent().get_parent()


func _render_players() -> void:
	_clear(_body)
	var bar := HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", 6)
	bar.add_theme_constant_override("v_separation", 6)
	bar.add_child(_label("Sort:", 16, INK_DIM))
	var sort_pick := OptionButton.new()
	var options: Array = [["ability", "Ability"], ["age", "Youngest"]]
	for stat_name in Player.CORE_STATS:
		options.append(["stat:" + String(stat_name), String(stat_name).replace("_", "-").capitalize()])
	for badge in BadgeLibrary.all_badges():
		options.append(["badge:" + String(badge[0]), "Badge: " + String(badge[1])])
	for i in range(options.size()):
		sort_pick.add_item(String(options[i][1]))
		if String(options[i][0]) == _player_sort:
			sort_pick.select(i)
	_sort_keys = []
	for o in options:
		_sort_keys.append(String(o[0]))
	sort_pick.item_selected.connect(_on_sort_picked)
	bar.add_child(sort_pick)
	var create := _button("Create a player", _open_creator.bind("new", null), 15)
	create.custom_minimum_size = Vector2(0, 52)
	bar.add_child(create)
	_body.add_child(bar)

	var players: Array = []
	for p in _pool:
		if String(p.nation) == _nation:
			players.append(p)
	var key := _player_sort
	players.sort_custom(func(a, b) -> bool: return _sort_value(a, key) > _sort_value(b, key))
	_body.add_child(_label("%d players" % players.size(), 14, INK_DIM))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_body.add_child(grid)
	for i in range(mini(_players_shown, players.size())):
		var mini_card := PlayerMiniCard.new()
		mini_card.setup(players[i])
		mini_card.card_requested.connect(_show_card)
		grid.add_child(mini_card)
		if key.begins_with("stat:"):
			# Sorted by a stat: show it on the card.
			for c in mini_card.get_children():
				if c is VBoxContainer:
					c.add_child(_label("%s %d" % [key.substr(5).replace("_", "-").capitalize(),
						int(round(float(players[i].get_attribute(key.substr(5)))))], 15, ACCENT))
					break
	if players.size() > _players_shown:
		var more := _button("Show more (%d left)" % (players.size() - _players_shown), _on_more_players, 16)
		more.custom_minimum_size = Vector2(0, 64)
		_body.add_child(more)


func _on_more_players() -> void:
	var at := _scroll.scroll_vertical
	_players_shown += 40
	_render_players()
	await get_tree().process_frame
	_scroll.scroll_vertical = at


func _on_sort_picked(i: int) -> void:
	_player_sort = String(_sort_keys[i])
	_players_shown = 40
	_render_players()


func _sort_value(p, key: String) -> float:
	if key == "age":
		return -float(p.age)
	if key.begins_with("stat:"):
		return float(p.get_attribute(key.substr(5)))
	if key.begins_with("badge:"):
		return float(int(p.badge_levels.get(key.substr(6), 0))) * 1000.0 + float(p.current_ability)
	return float(p.current_ability)


func _render_menu() -> void:
	_clear(_body)
	var card := _card("Career")
	card.add_child(_label("Save: %s" % _save_name, 15, INK_DIM, true))
	for entry in [["Save now", _on_save_pressed], ["Debug hub (testing tools)", _on_debug_pressed], ["Quit to main menu", _on_quit_pressed]]:
		var b := _button(String(entry[0]), entry[1], 18)
		b.custom_minimum_size = Vector2(0, 72)
		card.add_child(b)
	_body.add_child(card.get_parent().get_parent())


func _on_save_pressed() -> void:
	_save()
	_subtitle.text = "Saved."


func _on_debug_pressed() -> void:
	_save()
	AppState.begin_load_game(_save_path)
	get_tree().change_scene_to_file(DEBUG_HUB_SCENE)


func _on_quit_pressed() -> void:
	_save()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


# ======================================================================= nation

func _infra_state() -> Dictionary:
	return _cycle.infrastructure(_countries, _nation)


func _hockey_at_home_card() -> Control:
	var state := _infra_state()
	var card := _card("Hockey at home")
	if state.is_empty():
		return card.get_parent().get_parent()
	var level: Dictionary = NationInfrastructure.LEVELS[NationInfrastructure.level_index(state)]
	card.add_child(_label("%s   ·   %d registered kids   ·   fund $%.2fM" % [String(level["name"]),
		NationInfrastructure.total(state, "youth"), float(state.get("fund", 0.0))], 16, INK, true))
	var building: Array = state.get("projects", [])
	if not building.is_empty():
		card.add_child(_label("%d project%s under construction." % [building.size(), "" if building.size() == 1 else "s"], 15, INK_DIM))
	var waiting: Array = _cycle.venues(_world, _pool, _countries).get("pending", [])
	if not waiting.is_empty():
		card.add_child(_label("%d new team%s need%s a home rink." % [waiting.size(), "" if waiting.size() == 1 else "s",
			"s" if waiting.size() == 1 else ""], 16, ACCENT, true))
	var open := _button("Build up the nation", _on_nav.bind("nation"), 16)
	open.custom_minimum_size = Vector2(0, 64)
	card.add_child(open)
	return card.get_parent().get_parent()


func _render_nation() -> void:
	_clear(_body)
	_nation_view = NationView.new()
	var venues: Dictionary = _cycle.venues(_world, _pool, _countries)
	_cycle.prepare_league_month(_world, _pool, _countries)
	var api := {}
	api["options"] = func(kind: String) -> Dictionary: return _cycle.league_options(_world, _pool, _countries, kind)
	api["found"] = func(kind: String, count: int, structure: String) -> String: return _cycle.found_league(_world, _pool, _countries, kind, count, structure)
	api["expand"] = func(id: String) -> bool: return _cycle.expand_league(_world, _pool, _countries, id)
	api["info"] = func(id: String) -> Dictionary: return _cycle.league_info(id)
	api["data"] = func() -> Dictionary: return LeagueSystem.data(_world)
	api["book"] = func() -> Dictionary: return HistoryBook.data(_world)
	api["leaders"] = func(id: String) -> Array: return HistoryBook.season_leaders(_world, id, venues, _pool)
	var by_id := TournamentRunner.build_lookup(_pool)
	api["has_player"] = func(pid: int) -> bool: return by_id.has(pid)
	api["town_players"] = func(city: String) -> Array: return _town_players(city)
	api["alumni"] = func() -> Dictionary: return HockeyTowns.alumni(_pool).get(_nation, {})
	api["legends"] = func() -> Dictionary: return _legends_data(venues)
	var league_name := func(id: String) -> String: return String(_cycle.league_info(id).get("name", id))
	_nation_view.setup(_infra_state(), _nation, _hockey_interest(), venues, league_name, api)
	_nation_view.watch_requested.connect(_on_watch_league_game)
	_nation_view.player_requested.connect(func(pid: int) -> void:
		if by_id.has(pid):
			_show_card(by_id[pid]))
	_nation_view.buy_requested.connect(_on_buy_requested)
	_nation_view.changed.connect(_save)
	_body.add_child(_nation_view)


func _hockey_interest() -> float:
	return float(_countries.get_country_ref(_nation).get("hockey_interest", 0.05))


func _on_buy_requested(building: String, count: int) -> void:
	var state := _infra_state()
	var why := _cycle.infrastructure_engine().buy(state, building, count)
	if why == "":
		var def: Dictionary = NationInfrastructure.BUILDINGS[building]
		var months := int(def["months"])
		_subtitle.text = "Ordered %d x %s. Ready in %d month%s." % [count, String(def["name"]).to_lower(), months, "" if months == 1 else "s"]
		_save()
	else:
		_subtitle.text = why
	if _nation_view != null:
		_nation_view.refresh(_hockey_interest())


# ======================================================================= tournaments

func _runner() -> TournamentRunner:
	return _cycle.tournament_runner()


func _tournament_active() -> bool:
	return not (_world.get("active_tournament", {}) as Dictionary).is_empty()


func _players_by_id() -> Dictionary:
	if _lookup.is_empty():
		_lookup = TournamentRunner.build_lookup(_pool)
	return _lookup


func _tournament_home_card() -> Control:
	var state: Dictionary = _world["active_tournament"]
	var card := _card("%s %d" % [String(state["name"]), int(state["year"])])
	var text := "The tournament is under way."
	if _runner().is_complete(state):
		text = "The tournament is over. See the medals and close it out."
	elif _runner().user_game_index(state, _nation) >= 0:
		text = "Your next game is ready."
	elif not _runner().nation_alive(state, _nation):
		text = "You're out. The rest of the tournament can be simmed."
	card.add_child(_label(text, 16, INK, true))
	var open := _button("Go to the tournament", _show_page.bind("tournament"), 18)
	open.custom_minimum_size = Vector2(0, 72)
	card.add_child(open)
	return card.get_parent().get_parent()


func _render_tournament() -> void:
	_clear(_body)
	if not _tournament_active():
		_show_page("home")
		return
	var state: Dictionary = _world["active_tournament"]
	var runner := _runner()
	var lookup := _players_by_id()
	_title.text = "%s %d" % [String(state["name"]), int(state["year"])]
	var division := String(state.get("format", "")) == "round_robin"
	var stage_text := "Medal games" if String(state["stage"]) == "medals" else TournamentRunner.stage_name(String(state["stage"]))
	if division:
		stage_text = String(state.get("label", "Round robin"))
	_subtitle.text = "%s   ·   %s" % [_nation, stage_text]

	# What happens next.
	var next := _card("Next")
	_body.add_child(next.get_parent().get_parent())
	if runner.is_complete(state):
		var gold: Array = []
		for g in state["games"]:
			if String(g["stage"]) == "final":
				gold.append(g)
		var place := runner.finishing_place(state, _nation)
		next.add_child(_label("%s finished: %s" % [_nation, place], 20, GOOD if place in ["Gold", "Silver", "Bronze"] or place.begins_with("1st") else INK, true))
		if division:
			next.add_child(_label(_division_stakes(state), 15, INK_DIM, true))
		if not gold.is_empty():
			var fg: Dictionary = gold[0]
			next.add_child(_label("Gold medal game: %s" % _score_line(fg), 16, INK_DIM, true))
		var done := _button("Finish the tournament", _on_tournament_finish, 18)
		done.custom_minimum_size = Vector2(0, 76)
		next.add_child(done)
	else:
		var gi := runner.user_game_index(state, _nation)
		if gi >= 0:
			var g: Dictionary = state["games"][gi]
			var opponent := String(g["away"]) if String(g["home"]) == _nation else String(g["home"])
			next.add_child(_label("%s vs %s" % [_nation, opponent], 22, INK, true))
			next.add_child(_label("%s · %s" % [_game_stage_text(state, g), "home" if String(g["home"]) == _nation else "away"], 15, INK_DIM))
			next.add_child(_rivalry_bar(opponent))
			var scout := _button("Scout %s" % opponent, _open_profile.bind(opponent, "tournament"), 15)
			scout.custom_minimum_size = Vector2(0, 56)
			next.add_child(scout)
			var play := _button("Play the game", _on_play_user_game.bind(gi), 18)
			play.custom_minimum_size = Vector2(0, 76)
			next.add_child(play)
			var quick := _button("Quick result", _on_quick_user_game.bind(gi), 16)
			quick.custom_minimum_size = Vector2(0, 64)
			next.add_child(quick)
		else:
			var alive := runner.nation_alive(state, _nation)
			next.add_child(_label("No game for %s today." % _nation if alive else "%s is out of the tournament." % _nation, 18, INK, true))
			var day := _button("Play the next day", _on_tournament_sim_day, 18)
			day.custom_minimum_size = Vector2(0, 72)
			next.add_child(day)
			if not alive:
				var rest := _button("Sim to the end", _on_tournament_sim_rest, 16)
				rest.custom_minimum_size = Vector2(0, 64)
				next.add_child(rest)
		if not bool(state.get("user_started", false)):
			var squad_ids: Array = state["squads"].get(_nation, [])
			var squad := _button("Your squad (%d players)" % squad_ids.size(), _show_page.bind("squad"), 16)
			squad.custom_minimum_size = Vector2(0, 64)
			next.add_child(squad)
		if runner.nation_alive(state, _nation):
			var lines := _button("Lines and chemistry", _show_page.bind("lines"), 16)
			lines.custom_minimum_size = Vector2(0, 64)
			next.add_child(lines)
		if division:
			next.add_child(_label(_division_stakes(state), 14, INK_DIM, true))

	# Group tables (a division is one table).
	for gidx in range((state["standings"] as Array).size()):
		var table := _card(String(state.get("label", "Table")) if division else "Group %s" % ["A", "B"][gidx])
		var rows: Dictionary = state["standings"][gidx]
		var order := runner.standings_order(state, gidx)
		table.add_child(_label("GP  W  OTW  OTL  L   GF-GA   PTS", 13, INK_DIM))
		for i in range(order.size()):
			var n := String(order[i])
			var r: Dictionary = rows[n]
			table.add_child(_label("%d. %s   %d  %d  %d  %d  %d   %d-%d   %d" % [i + 1, n, int(r["gp"]), int(r["w"]), int(r["otw"]),
				int(r["otl"]), int(r["l"]), int(r["gf"]), int(r["ga"]), int(r["pts"])], 15, ACCENT if n == _nation else INK))
		_body.add_child(table.get_parent().get_parent())

	# Knockouts and recent results, newest first.
	var results := _card("Results")
	var played: Array = []
	for g in state["games"]:
		if bool(g["played"]):
			played.append(g)
	played.reverse()
	if played.is_empty():
		results.add_child(_label("No games played yet.", 15, INK_DIM))
	for i in range(mini(16, played.size())):
		var g: Dictionary = played[i]
		var mine := String(g["home"]) == _nation or String(g["away"]) == _nation
		results.add_child(_label("%s:  %s" % [_game_stage_text(state, g), _score_line(g)], 15, ACCENT if mine else INK, true))
	_body.add_child(results.get_parent().get_parent())

	# Your scorers.
	var scorers := _card("%s scoring" % _nation)
	var leaders := runner.scoring_leaders(state, lookup, 8, _nation)
	if leaders.is_empty():
		scorers.add_child(_label("No points yet.", 15, INK_DIM))
	for row in leaders:
		scorers.add_child(_label("%s   %d GP   %d G   %d A   %d P" % [row["player"].get_full_name(), int(row["gp"]),
			int(row["g"]), int(row["a"]), int(row["pts"])], 15, INK))
	_body.add_child(scorers.get_parent().get_parent())


func _game_stage_text(state: Dictionary, g: Dictionary) -> String:
	if String(state.get("format", "")) == "round_robin":
		return "Round %d" % (int(g["day"]) + 1)
	if String(g["stage"]) == "group":
		return "Group %s, day %d" % [["A", "B"][int(g["group"])], int(g["day"]) + 1]
	return TournamentRunner.stage_name(String(g["stage"]))


func _score_line(g: Dictionary) -> String:
	if not bool(g["played"]):
		return "%s at %s" % [String(g["away"]), String(g["home"])]
	var tag := "" if String(g["final_type"]) == "REG" else " (%s)" % String(g["final_type"])
	return "%s %d, %s %d%s" % [String(g["away"]), int(g["ag"]), String(g["home"]), int(g["hg"]), tag]


func _on_play_user_game(gi: int) -> void:
	var state: Dictionary = _world["active_tournament"]
	var runner := _runner()
	var g: Dictionary = state["games"][gi]
	var rosters := runner.game_rosters(state, gi, _players_by_id())
	_tour_gi = gi
	_tour_view.play_game(String(g["home"]), rosters[0], String(g["away"]), rosters[1], runner.game_options(state, gi, _players_by_id()),
		"%s %d · %s" % [String(state["name"]), int(state["year"]), _game_stage_text(state, g)])
	_tour_view.visible = true


## Watches one of this month's league games in the match viewer.
func _on_watch_league_game(league_id: String, index: int) -> void:
	var s: Dictionary = LeagueSystem.data(_world)["seasons"].get(league_id, {})
	if s.is_empty() or index >= (s["fixtures"] as Array).size():
		return
	var f: Dictionary = s["fixtures"][index]
	var reg: Dictionary = _cycle.venues(_world, _pool, _countries)
	var home := LeagueSystem.team(reg, String(f["h"]))
	var away := LeagueSystem.team(reg, String(f["a"]))
	var home_players := LeagueSystem.team_players(_pool, home)
	var away_players := LeagueSystem.team_players(_pool, away)
	if not (_can_ice(home_players) and _can_ice(away_players)):
		# Mostly local amateurs (not tracked players): there's no one to watch, so it's simmed.
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var power := LeagueSystem.strengths(_pool)
		var r := LeagueSystem.play(LeagueSystem._power(power, home), LeagueSystem._power(power, away), rng)
		LeagueSystem.record(s, f, int(r["hs"]), int(r["as"]), bool(r["ot"]))
		_save()
		_nation_view.refresh(_hockey_interest())
		return
	_league_watch = {"league_id": league_id, "index": index}
	_tour_view.play_game(VenueRegistry.team_name(reg, String(f["h"])), QuickSim.pick_game_roster(home_players),
		VenueRegistry.team_name(reg, String(f["a"])), QuickSim.pick_game_roster(away_players),
		{"overtime": "shootout", "big_game": false, "feed": true},
		"%s · round %d" % [String(_cycle.league_info(league_id).get("name", league_id)), int(f["round"])])
	_tour_view.visible = true


## Hall of Fame, national team records (active and retired) and last season's awards in our leagues.
func _legends_data(registry: Dictionary) -> Dictionary:
	var book := HistoryBook.data(_world)
	var hof: Array = book.get("hall_of_fame", {}).get(_nation, [])
	var rows: Array = []
	for r in book.get("national_alumni", {}).get(_nation, []):
		var row: Dictionary = (r as Dictionary).duplicate()
		row["active"] = false
		rows.append(row)
	for p in _pool:
		if p.sporting_nation() == _nation and int(p.caps) > 0:
			rows.append({"name": p.get_full_name(), "pid": int(p.id), "caps": int(p.caps), "intl_points": int(p.intl_points), "active": true})
	var records := {}
	for key in ["caps", "intl_points"]:
		var list := rows.duplicate()
		list.sort_custom(func(a, b) -> bool: return int(a[key]) > int(b[key]))
		records[key] = list.slice(0, mini(10, list.size()))
	var awards: Array = []
	for lid in LeagueSystem.followed(registry, _nation).keys():
		var seasons: Array = book.get("leagues", {}).get(lid, {}).get("seasons", [])
		if seasons.is_empty():
			continue
		var last: Dictionary = seasons[seasons.size() - 1]
		for a in last.get("awards", []):
			awards.append("%s %s · %s: %s (%s), %s" % [String(last["year"]), String(_cycle.league_info(String(lid)).get("name", lid)),
				String(a["award"]), String(a["name"]), String(a["team"]), String(a.get("text", ""))])
	return {"hall_of_fame": hof, "records": records, "awards": awards}


## Active players of the managed nation who grew up in a town, best first.
func _town_players(city: String) -> Array:
	var out: Array = []
	for p in _pool:
		if String(p.nation) == _nation and p.get_hometown() == city:
			out.append(p)
	out.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
	return out


func _can_ice(players: Array) -> bool:
	var goalies := 0
	for p in players:
		if String(p.position) == "G":
			goalies += 1
	return goalies >= 1 and players.size() >= 12


func _on_user_game_finished(m: Dictionary) -> void:
	_tour_view.visible = false
	if not _league_watch.is_empty():
		_cycle.record_league_game(_world, String(_league_watch["league_id"]), int(_league_watch["index"]), m)
		_league_watch = {}
		_save()
		if _nation_view != null:
			_nation_view.refresh(_hockey_interest())
		return
	if not _tournament_active() or _tour_gi < 0:
		return
	var state: Dictionary = _world["active_tournament"]
	_runner().record(state, _tour_gi, m, _players_by_id())
	_tour_gi = -1
	_runner().sim_day(state, _players_by_id())
	_save()
	_show_page("tournament")


func _on_quick_user_game(gi: int) -> void:
	var state: Dictionary = _world["active_tournament"]
	_runner().sim_game(state, gi, _players_by_id())
	_runner().sim_day(state, _players_by_id())
	_save()
	_show_page("tournament")


func _on_tournament_sim_day() -> void:
	_runner().sim_day(_world["active_tournament"], _players_by_id())
	_save()
	_show_page("tournament")


func _on_tournament_sim_rest() -> void:
	var state: Dictionary = _world["active_tournament"]
	var guard := 0
	while not _runner().is_complete(state) and guard < 50:
		_runner().sim_day(state, _players_by_id())
		guard += 1
	_save()
	_show_page("tournament")


## Medals and traits are handed out; the month then carries on as normal.
func _on_tournament_finish() -> void:
	_cycle.complete_user_tournament(_world, _pool)
	_save()
	_on_continue_pressed()


# ----------------------------------------------------------------- squad

func _render_squad() -> void:
	_clear(_body)
	if not _tournament_active():
		_show_page("home")
		return
	var state: Dictionary = _world["active_tournament"]
	var lookup := _players_by_id()
	if _squad_pick.is_empty():
		for pid in state["squads"].get(_nation, []):
			_squad_pick[int(pid)] = true
	_title.text = "Your %s squad" % String(state["name"])
	var goalies := 0
	for pid in _squad_pick.keys():
		var p = lookup.get(int(pid))
		if p != null and String(p.position) == "G":
			goalies += 1
	_subtitle.text = "%d picked (%d-%d), %d goalies. Set who plays with whom on the Lines page." % [_squad_pick.size(),
		TournamentRunner.SQUAD_MIN, TournamentRunner.SQUAD_MAX, goalies]

	var actions := _card("Squad")
	if _squad_message != "":
		actions.add_child(_label(_squad_message, 16, BAD, true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	actions.add_child(row)
	for entry in [["Save squad", _on_squad_save], ["Auto-pick", _on_squad_auto], ["Back", _on_squad_back]]:
		var b := _button(String(entry[0]), entry[1], 16)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 68)
		row.add_child(b)
	_body.add_child(actions.get_parent().get_parent())

	# Everyone eligible, by position then ability.
	var max_age := int(state["max_age"])
	var eligible: Array = []
	for p in _pool:
		if p.sporting_nation() == _nation and int(p.age) <= max_age:
			eligible.append(p)
	eligible.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
	for position in ["G", "LD", "RD", "C", "LW", "RW"]:
		var card := _card(position)
		var shown := 0
		for p in eligible:
			if String(p.position) != position:
				continue
			# Keep the list short: the top players plus anyone already picked.
			if shown >= 12 and not _squad_pick.has(int(p.id)):
				continue
			shown += 1
			card.add_child(_squad_row(p))
		_body.add_child(card.get_parent().get_parent())


func _squad_row(p) -> Control:
	var picked := _squad_pick.has(int(p.id))
	var b := Button.new()
	var camp: Dictionary = _world.get("senior_camp", {})
	var form: Dictionary = camp.get("form", {}) if _tournament_active() and String(camp.get("tid", "")) == String(_world["active_tournament"].get("id", "")) else {}
	var form_text := "   ·   camp form %d" % int(form[str(int(p.id))]) if form.has(str(int(p.id))) else ""
	b.text = "%s  %s   %s · age %d · %d%s%s" % ["[x]" if picked else "[  ]", p.get_full_name(), String(p.position), int(p.age),
		int(round(float(p.current_ability))), form_text, "\n      %s" % String(p.current_team_name) if String(p.current_team_name) != "" else ""]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 68)
	b.add_theme_font_size_override("font_size", 20)
	var fill := Color(0.16, 0.22, 0.18) if picked else BG
	b.add_theme_stylebox_override("normal", _style(fill, ACCENT if picked else LINE, 1, 8, 10))
	b.add_theme_stylebox_override("hover", _style(fill.lightened(0.05), ACCENT, 1, 8, 10))
	b.add_theme_stylebox_override("pressed", _style(fill.lightened(0.05), ACCENT, 1, 8, 10))
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", INK)
	b.pressed.connect(_on_squad_toggle.bind(int(p.id)))
	return b


func _on_squad_toggle(pid: int) -> void:
	if _squad_pick.has(pid):
		_squad_pick.erase(pid)
	else:
		_squad_pick[pid] = true
	_squad_message = ""
	var at := _scroll.scroll_vertical
	_render_squad()
	await get_tree().process_frame
	_scroll.scroll_vertical = at


func _on_squad_save() -> void:
	var state: Dictionary = _world["active_tournament"]
	_squad_message = _runner().set_user_squad(state, _squad_pick.keys(), _players_by_id())
	if _squad_message != "":
		_render_squad()
		return
	_save()
	_show_page("tournament")


func _on_squad_auto() -> void:
	var state: Dictionary = _world["active_tournament"]
	var eligible: Array = []
	for p in _pool:
		if p.sporting_nation() == _nation and int(p.age) <= int(state["max_age"]):
			eligible.append(p)
	_squad_pick = {}
	for p in QuickSim.pick_game_roster(eligible):
		_squad_pick[int(p.id)] = true
	_squad_message = ""
	_render_squad()


func _on_squad_back() -> void:
	_squad_pick = {}
	_squad_message = ""
	_show_page("tournament")


## What's at stake in a lower division or qualification group.
func _division_stakes(state: Dictionary) -> String:
	var div := String(state.get("division", ""))
	if div == "oq":
		return "The group winner goes to the Olympics."
	var tid := String(state.get("id", ""))
	var defs := TournamentDatabase.divisions_of(tid)
	for i in range(defs.size()):
		var d: Dictionary = defs[i]
		if String(d["division_id"]) == div:
			var up := int(d["up"])
			var above := "the Top Division" if div == "d1a" else "the division above"
			var text := "The top %d go%s up to %s" % [up, "es" if up == 1 else "", above]
			# Nobody goes down from the bottom division.
			if i < defs.size() - 1 and InternationalDivisions.members(_world, tid, String(defs[i + 1]["division_id"])).size() > 0:
				text += "; the bottom %d go%s down" % [int(d["down"]), "es" if int(d["down"]) == 1 else ""]
			return text + "."
	return ""


# ----------------------------------------------------------------- lines

func _render_lines() -> void:
	_clear(_body)
	if not _tournament_active():
		_show_page("home")
		return
	var state: Dictionary = _world["active_tournament"]
	var runner := _runner()
	var lookup := _players_by_id()
	var lines := runner.user_lines(state, lookup)
	if _lines_sel.is_empty():
		_lines_sel = {"kind": "lines", "row": 0, "spot": 1}
	_title.text = "Lines"
	_subtitle.text = "Tap a spot, then a player to put there. Chemistry comes from games played together (recent ones count most, for club or country) and growing up in the same minor hockey club. A line with full chemistry plays up to 5% better at both ends."

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	for entry in [["Auto lines", _on_lines_auto], ["Done", _show_page.bind("tournament")]]:
		var b := _button(String(entry[0]), entry[1], 16)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 64)
		actions.add_child(b)
	_body.add_child(actions)

	var spots := {"lines": ["LW", "C", "RW"], "pairs": ["LD", "RD"]}
	for kind in ["lines", "pairs"]:
		var groups: Array = lines[kind]
		for row in range(groups.size()):
			var players: Array = []
			for pid in groups[row]:
				players.append(lookup.get(int(pid)))
			var chem := LineChemistry.group(players)
			var title: String = ("Line %d" if String(kind) == "lines" else "Pair %d") % (row + 1)
			var card := _card("%s   ·   chemistry %s %d%%" % [title, LineChemistry.label(chem), int(round(chem * 100.0))])
			card.add_child(_chem_bar(chem))
			var slots := HBoxContainer.new()
			slots.add_theme_constant_override("separation", 6)
			for spot in range((groups[row] as Array).size()):
				slots.add_child(_slot_button(kind, row, spot, String(spots[kind][spot]), lookup.get(int(groups[row][spot]))))
			card.add_child(slots)
			_body.add_child(card.get_parent().get_parent())
	var gcard := _card("Goalies")
	var grow := HBoxContainer.new()
	grow.add_theme_constant_override("separation", 6)
	var gl: Array = lines["goalies"]
	for i in range(gl.size()):
		grow.add_child(_slot_button("goalies", i, 0, "Starter" if i == 0 else "Backup", lookup.get(int(gl[i]))))
	gcard.add_child(grow)
	_body.add_child(gcard.get_parent().get_parent())

	# The squad: who goes in the picked spot, with the chemistry he'd bring.
	var placed := {}
	for kind in ["lines", "pairs"]:
		for r in range((lines[kind] as Array).size()):
			for sp in range((lines[kind][r] as Array).size()):
				placed[int(lines[kind][r][sp])] = "%s%d %s" % ["L" if kind == "lines" else "D", r + 1, String(spots[kind][sp])]
	for i in range(gl.size()):
		placed[int(gl[i])] = "Starter" if i == 0 else "Backup"
	var sel_kind := String(_lines_sel["kind"])
	var sel_row := int(_lines_sel["row"])
	var sel_spot := int(_lines_sel["spot"])
	var mates: Array = []
	if sel_kind != "goalies":
		var g: Array = lines[sel_kind][sel_row]
		for i in range(g.size()):
			if i != sel_spot and lookup.has(int(g[i])):
				mates.append(lookup[int(g[i])])
	var list := _card("Put in %s" % _slot_name(sel_kind, sel_row, sel_spot))
	var squad: Array = runner.squad(state, _nation, lookup)
	squad.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
	for p in squad:
		var is_goalie := String(p.position) == "G"
		if is_goalie != (sel_kind == "goalies"):
			continue
		var fit := ""
		if not mates.is_empty():
			var trial: Array = mates.duplicate()
			trial.append(p)
			fit = "   ·   chemistry %d%%" % int(round(LineChemistry.group(trial) * 100.0))
		var where := String(placed.get(int(p.id), "Scratched"))
		var b := _button("%s   %s · %d   [%s]%s%s" % [p.get_full_name(), String(p.position), int(round(float(p.current_ability))),
			where, fit, "\n%s" % String(p.current_team_name) if String(p.current_team_name) != "" else ""],
			_on_lines_pick.bind(int(p.id)), 14)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 64)
		list.add_child(b)
	_body.add_child(list.get_parent().get_parent())


func _slot_name(kind: String, row: int, spot: int) -> String:
	match kind:
		"lines":
			return "line %d %s" % [row + 1, ["LW", "C", "RW"][spot]]
		"pairs":
			return "pair %d %s" % [row + 1, ["LD", "RD"][spot]]
	return "the starter's crease" if row == 0 else "the backup spot"


func _slot_button(kind: String, row: int, spot: int, tag: String, p) -> Button:
	var selected := String(_lines_sel.get("kind", "")) == kind and int(_lines_sel.get("row", -1)) == row and int(_lines_sel.get("spot", -1)) == spot
	var text := "%s\n%s" % [tag, "(empty)" if p == null else "%s %d" % [String(p.last_name), int(round(float(p.current_ability)))]]
	var b := Button.new()
	b.text = text
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 76)
	b.add_theme_font_size_override("font_size", 18)
	var fill := ACCENT if selected else BG
	var ink := Color(0.08, 0.11, 0.16) if selected else INK
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, _style(fill, ACCENT, 1, 8, 6))
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, ink)
	b.pressed.connect(_on_lines_select.bind(kind, row, spot))
	return b


func _chem_bar(value: float) -> Control:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	bar.add_theme_stylebox_override("background", _style(BG, LINE, 1, 6, 0))
	bar.add_theme_stylebox_override("fill", _style(BAD.lerp(GOOD, value), BAD.lerp(GOOD, value), 0, 6, 0))
	return bar


func _on_lines_select(kind: String, row: int, spot: int) -> void:
	_lines_sel = {"kind": kind, "row": row, "spot": spot}
	var at := _scroll.scroll_vertical
	_render_lines()
	await get_tree().process_frame
	_scroll.scroll_vertical = at


func _on_lines_pick(pid: int) -> void:
	var state: Dictionary = _world["active_tournament"]
	_runner().assign_user_slot(state, _players_by_id(), String(_lines_sel["kind"]), int(_lines_sel["row"]), int(_lines_sel["spot"]), pid)
	_save()
	var at := _scroll.scroll_vertical
	_render_lines()
	await get_tree().process_frame
	_scroll.scroll_vertical = at


func _on_lines_auto() -> void:
	var state: Dictionary = _world["active_tournament"]
	_runner().auto_user_lines(state, _players_by_id())
	_save()
	_render_lines()


# ----------------------------------------------------------------- world and rivalries

func _render_world() -> void:
	_clear(_body)
	_title.text = "World"
	_subtitle.text = "World ranking and every nation's place in the IIHF pyramids. Tap a nation for its profile and your rivalry."
	var rivals := _card("Your rivalries")
	for r in Rivalries.top_for(_world, _nation, 5):
		var b := _button("%s   ·   %s" % [String(r["nation"]), Rivalries.stage(float(r["heat"]))], _open_profile.bind(String(r["nation"]), "world"), 15)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 56)
		rivals.add_child(b)
		rivals.add_child(_heat_bar(float(r["heat"])))
	_body.add_child(rivals.get_parent().get_parent())
	var search := LineEdit.new()
	search.placeholder_text = "Search nations, codes or regions"
	search.clear_button_enabled = true
	search.custom_minimum_size = Vector2(0, 64)
	search.add_theme_font_size_override("font_size", 22)
	search.text = _world_query
	search.text_changed.connect(_on_world_search)
	_body.add_child(search)
	_world_list = VBoxContainer.new()
	_world_list.add_theme_constant_override("separation", 6)
	_body.add_child(_world_list)
	_render_world_list()


func _on_world_search(text: String) -> void:
	_world_query = text
	_render_world_list()


func _render_world_list() -> void:
	if _world_list == null or not is_instance_valid(_world_list):
		return
	_clear(_world_list)
	var q := _world_query.strip_edges().to_lower()
	var shown := 0
	for n in _countries.list_countries_by_current_rank():
		var nation := String(n)
		var c: Dictionary = _countries.get_country_ref(nation)
		var hay := ("%s %s %s" % [nation, String(c.get("code", "")), String(c.get("region", ""))]).to_lower()
		if q != "" and not hay.contains(q):
			continue
		shown += 1
		if q == "" and shown > 60:
			_world_list.add_child(_label("Search to find the other %d nations." % (_countries.list_countries().size() - 60), 14, INK_DIM, true))
			break
		var div := InternationalDivisions.division_of(_world, "worlds", nation)
		var heat := "" if nation == _nation else "   ·   %s" % Rivalries.stage(float(Rivalries.peek(_world, _nation, nation)["heat"]))
		var b := _button("#%d %s   ·   %s%s" % [_countries.get_current_rank(nation), nation,
			TournamentDatabase.division_name("worlds", div) if div != "" else "Not placed yet", heat], _open_profile.bind(nation, "world"), 14)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 58)
		_world_list.add_child(b)


func _open_profile(nation: String, back: String) -> void:
	_profile_nation = nation
	_profile_back = back
	_show_page("profile")


func _render_profile() -> void:
	_clear(_body)
	var nation := _profile_nation
	var c: Dictionary = _countries.get_country_ref(nation)
	_title.text = nation
	_subtitle.text = "#%d in the world   ·   %s   ·   %s" % [_countries.get_current_rank(nation), String(c.get("region", "")),
		String(MEMBER_TITLES.get(String(c.get("iihf_member", "full")), ""))]
	var back := _button("Back", _show_page.bind(_profile_back), 16)
	back.custom_minimum_size = Vector2(0, 60)
	_body.add_child(back)

	var places := _card("International")
	for tid in ["worlds", "wjc", "u18_worlds"]:
		var div := InternationalDivisions.division_of(_world, tid, nation)
		places.add_child(_label("%s:  %s" % [String(TOURNAMENT_TITLES[tid]),
			TournamentDatabase.division_name(tid, div) if div != "" else "Not placed yet"], 16, INK, true))
	places.add_child(_label("Hockey strength %d%%   ·   interest %d%%   ·   %.1fM people" % [int(round(float(c.get("hockey_strength", 0.0)) * 100.0)),
		int(round(float(c.get("hockey_interest", 0.0)) * 100.0)), float(c.get("population_millions", 0.0))], 15, INK_DIM, true))
	_body.add_child(places.get_parent().get_parent())

	if nation != _nation:
		var r := Rivalries.peek(_world, _nation, nation)
		var heat := float(r["heat"])
		var card := _card("Rivalry with %s" % _nation)
		card.add_child(_label(Rivalries.stage(heat), 24, BAD.lerp(GOOD, 1.0 - heat / 100.0)))
		card.add_child(_heat_bar(heat))
		var wins: Dictionary = r.get("wins", {})
		card.add_child(_label("%d meetings   ·   %s %d - %d %s   ·   %d to overtime" % [int(r.get("games", 0)), _nation,
			int(wins.get(_nation, 0)), int(wins.get(nation, 0)), nation, int(r.get("ot", 0))], 15, INK, true))
		var last: Array = r.get("last", [])
		if not last.is_empty():
			card.add_child(_label("Recent", 14, ACCENT))
			for i in range(last.size() - 1, -1, -1):
				card.add_child(_label(String(last[i]), 14, INK_DIM, true))
		var moments: Array = r.get("moments", [])
		if not moments.is_empty():
			card.add_child(_label("Moments", 14, ACCENT))
			for i in range(moments.size() - 1, -1, -1):
				card.add_child(_label(String(moments[i]), 14, INK_DIM, true))
		if last.is_empty() and moments.is_empty():
			card.add_child(_label("You haven't met yet. Close games, knockouts, upsets and fights heat a rivalry up; blowouts and time apart cool it down.", 14, INK_DIM, true))
		_body.add_child(card.get_parent().get_parent())

	# Their best players right now.
	var best: Array = []
	for p in _pool:
		if p.sporting_nation() == nation:
			best.append(p)
	best.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
	var stars := _card("Best players")
	if best.is_empty():
		stars.add_child(_label("No players yet.", 15, INK_DIM))
	for i in range(mini(8, best.size())):
		var p = best[i]
		stars.add_child(_label("%s   %s · age %d · %d%s" % [p.get_full_name(), String(p.position), int(p.age), int(round(float(p.current_ability))),
			"   ·   %s" % String(p.current_team_name) if String(p.current_team_name) != "" else ""], 15, INK, true))
	_body.add_child(stars.get_parent().get_parent())


## Amicable (green) to heated (red).
func _heat_bar(heat: float) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = heat
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 18)
	var col := GOOD.lerp(ACCENT, clampf(heat / 55.0, 0.0, 1.0)).lerp(BAD, clampf((heat - 55.0) / 45.0, 0.0, 1.0))
	bar.add_theme_stylebox_override("background", _style(BG, LINE, 1, 8, 0))
	bar.add_theme_stylebox_override("fill", _style(col, col, 0, 8, 0))
	box.add_child(bar)
	var ends := HBoxContainer.new()
	var left := _label("Amicable", 11, INK_DIM)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ends.add_child(left)
	ends.add_child(_label("Heated", 11, INK_DIM))
	box.add_child(ends)
	return box


## Rivalry with an opponent, for the tournament's next game.
func _rivalry_bar(opponent: String) -> Control:
	var heat := float(Rivalries.peek(_world, _nation, opponent)["heat"])
	var box := VBoxContainer.new()
	box.add_child(_label("Rivalry: %s" % Rivalries.stage(heat), 15, INK_DIM))
	box.add_child(_heat_bar(heat))
	return box


# ----------------------------------------------------------------- you, the coach and the board

func _manager_card() -> Control:
	var m: Dictionary = _world.get("manager", {})
	var card := _card("Your manager")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var face := TextureRect.new()
	face.custom_minimum_size = Vector2(79, 100)
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not m.is_empty():
		face.texture = FaceRenderer.get_texture(m.get("face", {}))
	row.add_child(face)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if m.is_empty():
		info.add_child(_label("You haven't made your manager yet.", 16, INK_DIM, true))
	else:
		info.add_child(_label("%s %s" % [String(m.get("first", "")), String(m.get("last", ""))], 22, INK))
		info.add_child(_label("Head of the %s hockey program" % _nation, 15, INK_DIM, true))
	var edit := _button("Make your manager" if m.is_empty() else "Edit", _open_creator.bind("manager", null), 15)
	edit.custom_minimum_size = Vector2(0, 52)
	info.add_child(edit)
	row.add_child(info)
	card.add_child(row)
	return card.get_parent().get_parent()


func _federation_card() -> Control:
	var fed := Federation.data(_world)
	var card := _card("Federation")
	var conf := float(fed.get("confidence", 60.0))
	card.add_child(_label("$%.2fM in the bank   ·   budget $%.2fM a year" % [float(fed.get("balance", 0.0)), Federation.budget_of(fed)], 16, INK, true))
	card.add_child(_label("Board: %s (%d)" % [Federation.mood(conf), int(round(conf))], 16, GOOD.lerp(BAD, 1.0 - conf / 100.0)))
	var met := 0
	var open := 0
	for g in fed.get("goals", []):
		if String(g["status"]) == "met":
			met += 1
		elif String(g["status"]) == "open":
			open += 1
	card.add_child(_label("Goals this year: %d met, %d still to play for." % [met, open], 15, INK_DIM, true))
	var go := _button("Books and board", _show_page.bind("federation"), 16)
	go.custom_minimum_size = Vector2(0, 60)
	card.add_child(go)
	return card.get_parent().get_parent()


func _coach_card() -> Control:
	var c := Coaches.coach_of(_world, _nation)
	var card := _card("Head coach")
	if c.is_empty():
		card.add_child(_label("No head coach. An interim coach runs the bench, and it shows (weaker games and camps).", 15, BAD, true))
	else:
		card.add_child(_label("%s   ·   %s   ·   rated %d" % [Coaches.full_name(c), String(c["style"]), Coaches.overall(c)], 16, INK, true))
		card.add_child(_label("%d year%s left at $%.2fM a year" % [int(c["years"]), "" if int(c["years"]) == 1 else "s", float(c["salary"])], 14, INK_DIM))
	var go := _button("Staff", _show_page.bind("staff"), 16)
	go.custom_minimum_size = Vector2(0, 60)
	card.add_child(go)
	return card.get_parent().get_parent()


func _coach_block(c: Dictionary, parent: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var face := TextureRect.new()
	face.custom_minimum_size = Vector2(79, 100)
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	face.texture = FaceRenderer.get_texture(c.get("face", {}))
	row.add_child(face)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(_label("%s   ·   %s, age %d" % [Coaches.full_name(c), String(c["nation"]), int(c["age"])], 17, INK, true))
	info.add_child(_label("%s: %s" % [String(c["style"]), String(Coaches.STYLES[String(c["style"])]["text"])], 14, ACCENT, true))
	for stat in [["Tactics", "tactics"], ["Motivation", "motivation"], ["Development", "development"]]:
		var line := HBoxContainer.new()
		var name_label := _label(String(stat[0]), 13, INK_DIM)
		name_label.custom_minimum_size = Vector2(120, 0)
		line.add_child(name_label)
		var bar := ProgressBar.new()
		bar.min_value = 0.0
		bar.max_value = 100.0
		bar.value = float(c[stat[1]])
		bar.show_percentage = false
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(0, 14)
		var col := BAD.lerp(GOOD, clampf((float(c[stat[1]]) - 30.0) / 60.0, 0.0, 1.0))
		bar.add_theme_stylebox_override("background", _style(BG, LINE, 1, 6, 0))
		bar.add_theme_stylebox_override("fill", _style(col, col, 0, 6, 0))
		line.add_child(bar)
		line.add_child(_label(" %d" % int(c[stat[1]]), 13, INK))
		info.add_child(line)
	row.add_child(info)
	parent.add_child(row)


func _render_staff() -> void:
	_clear(_body)
	_title.text = "Staff"
	_subtitle.text = "Your head coach changes every national team game (tactics, big-game motivation, style) and every camp (development). Contracts end in July; richer nations sometimes poach good coaches."
	if _staff_message != "":
		_body.add_child(_label(_staff_message, 16, ACCENT, true))
		_staff_message = ""
	var fed := Federation.data(_world)
	var mine := Coaches.coach_of(_world, _nation)
	var card := _card("Your head coach")
	if mine.is_empty():
		card.add_child(_label("Nobody. Hire someone below.", 16, BAD))
	else:
		_coach_block(mine, card)
		card.add_child(_label("Rated %d   ·   %d year%s left at $%.2fM a year%s" % [Coaches.overall(mine), int(mine["years"]),
			"" if int(mine["years"]) == 1 else "s", float(mine["salary"]),
			"   ·   home coach: can't be poached, always re-signs" if Coaches.is_home(mine) else ""], 15, INK, true))
		var actions := HBoxContainer.new()
		actions.add_theme_constant_override("separation", 8)
		for entry in [["Extend 2 years", _on_coach_extend], ["Release ($%.2fM)" % Coaches.release_cost(mine), _on_coach_release]]:
			var b := _button(String(entry[0]), entry[1], 15)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size = Vector2(0, 60)
			actions.add_child(b)
		card.add_child(actions)
	_body.add_child(card.get_parent().get_parent())
	_body.add_child(_label("You have $%.2fM. Hiring pays the first year up front; taking another nation's coach costs 15%% more salary plus compensation." % float(fed.get("balance", 0.0)), 15, INK_DIM, true))

	var free: Array = []
	var employed: Array = []
	var natives: Array = []
	for c in Coaches.data(_world)["list"]:
		if String(c["employer"]) == _nation:
			continue
		if String(c["nation"]) == _nation:
			natives.append(c)
		elif String(c["employer"]) == "":
			free.append(c)
		else:
			employed.append(c)
	natives.sort_custom(func(a, b) -> bool: return Coaches.overall(a) > Coaches.overall(b))
	if not natives.is_empty():
		var home := _card("From %s (always say yes)" % _nation)
		home.add_child(_label("Coaches from your own nation come home whenever you ask, at a salary you can afford, with nothing owed to anyone. Once home, nobody can poach them and they always re-sign.", 14, INK_DIM, true))
		for c in natives:
			var where := "free agent" if String(c["employer"]) == "" else "coaching %s" % String(c["employer"])
			var b := _button("%s   ·   %s   ·   rated %d   ·   %s\nT %d  M %d  D %d   ·   $%.3fM a year" % [Coaches.full_name(c), String(c["style"]),
				Coaches.overall(c), where, int(c["tactics"]), int(c["motivation"]), int(c["development"]),
				Coaches.home_salary(c, Federation.budget_of(fed))], _on_coach_hire.bind(int(c["id"])), 14)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.custom_minimum_size = Vector2(0, 72)
			home.add_child(b)
		_body.add_child(home.get_parent().get_parent())
	free.sort_custom(func(a, b) -> bool: return Coaches.overall(a) > Coaches.overall(b))
	employed.sort_custom(func(a, b) -> bool: return Coaches.overall(a) > Coaches.overall(b))
	for group in [["Free agents", free.slice(0, mini(15, free.size()))], ["Coaching other nations", employed.slice(0, mini(15, employed.size()))]]:
		var list := _card(String(group[0]))
		for c in group[1]:
			var cost := Coaches.offer_salary(c, _nation)
			var comp := Coaches.compensation(c, _nation)
			var where := "" if String(c["employer"]) == "" else "   ·   coaches %s" % String(c["employer"])
			var b := _button("%s   ·   %s   ·   rated %d%s\nT %d  M %d  D %d   ·   $%.2fM a year%s" % [Coaches.full_name(c), String(c["style"]),
				Coaches.overall(c), where, int(c["tactics"]), int(c["motivation"]), int(c["development"]), cost,
				"   ·   +$%.2fM compensation" % comp if comp > 0.0 else ""], _on_coach_hire.bind(int(c["id"])), 14)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.custom_minimum_size = Vector2(0, 72)
			list.add_child(b)
		_body.add_child(list.get_parent().get_parent())


func _on_coach_hire(coach_id: int) -> void:
	var c := Coaches.find(_world, coach_id)
	var why := Coaches.hire(_world, _nation, coach_id, 3)
	_staff_message = why if why != "" else "%s is your new head coach (3 years)." % Coaches.full_name(c)
	Coaches.map(_world)
	_save()
	_render_staff()


func _on_coach_extend() -> void:
	var why := Coaches.extend(_world, _nation, 2)
	_staff_message = why if why != "" else "Contract extended by 2 years."
	_save()
	_render_staff()


func _on_coach_release() -> void:
	var why := Coaches.release(_world, _nation)
	_staff_message = why if why != "" else "Coach released. Hire a new one before your next tournament."
	Coaches.map(_world)
	_save()
	_render_staff()


func _render_federation() -> void:
	_clear(_body)
	var fed := Federation.data(_world)
	var conf := float(fed.get("confidence", 60.0))
	_title.text = "Federation"
	_subtitle.text = "The board sets goals each year. Meeting them raises its confidence and the government grant; medals and promotions bring sponsors, a higher division brings TV money. Nobody gets fired."
	var board := _card("The board: %s" % Federation.mood(conf))
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = conf
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 18)
	var col := BAD.lerp(GOOD, conf / 100.0)
	bar.add_theme_stylebox_override("background", _style(BG, LINE, 1, 8, 0))
	bar.add_theme_stylebox_override("fill", _style(col, col, 0, 8, 0))
	board.add_child(bar)
	board.add_child(_label("Confidence %d of 100: next year's government grant is %d%% of normal." % [int(round(conf)),
		int(round((0.8 + 0.4 * conf / 100.0) * 100.0))], 14, INK_DIM, true))
	for g in fed.get("goals", []):
		var status := String(g["status"])
		var mark := "Met" if status == "met" else ("Missed" if status == "missed" else "Open")
		var colour := GOOD if status == "met" else (BAD if status == "missed" else INK)
		board.add_child(_label("%s   %s%s" % [mark, String(g["text"]), "  (%s)" % String(g["result"]) if String(g["result"]) != "" else ""], 15, colour, true))
	var board_log: Array = fed.get("log", [])
	if not board_log.is_empty():
		board.add_child(_label("Recent", 14, ACCENT))
		for i in range(board_log.size() - 1, maxi(-1, board_log.size() - 5), -1):
			board.add_child(_label(String(board_log[i]), 14, INK_DIM, true))
	_body.add_child(board.get_parent().get_parent())

	var books := _card("This year's books   ·   $%.2fM in the bank" % float(fed.get("balance", 0.0)))
	books.add_child(_label("Planned income: $%.2fM" % Federation.budget_of(fed), 15, INK))
	for k in (fed.get("plan", {}) as Dictionary).keys():
		books.add_child(_label("   %s: $%.2fM planned, $%.2fM so far" % [String(k), float(fed["plan"][k]), float(fed["income"].get(k, 0.0))], 14, INK_DIM, true))
	for k in (fed.get("income", {}) as Dictionary).keys():
		if not (fed.get("plan", {}) as Dictionary).has(k):
			books.add_child(_label("   %s: $%.2fM" % [String(k), float(fed["income"][k])], 14, GOOD, true))
	books.add_child(_label("Spending so far", 15, INK))
	for k in (fed.get("spending", {}) as Dictionary).keys():
		books.add_child(_label("   %s: $%.2fM" % [String(k), float(fed["spending"][k])], 14, INK_DIM, true))
	_body.add_child(books.get_parent().get_parent())

	var history: Array = fed.get("history", [])
	if not history.is_empty():
		var past := _card("Past years")
		for i in range(history.size() - 1, -1, -1):
			var h: Dictionary = history[i]
			past.add_child(_label("%d: in $%.2fM, out $%.2fM, $%.2fM in the bank   ·   goals %d of %d   ·   board %d" % [int(h["year"]),
				float(h["income"]), float(h["spending"]), float(h["balance"]), int(h["met"]), int(h["goals"]), int(round(float(h["confidence"])))], 14, INK, true))
		_body.add_child(past.get_parent().get_parent())


# ----------------------------------------------------------------- character creator

func _open_creator(mode: String, player) -> void:
	_creator_mode = mode
	_creator_player = player
	_card_view.visible = false
	_show_page("creator")


func _on_edit_player(player) -> void:
	_open_creator("edit", player)


func _render_creator() -> void:
	_clear(_body)
	var view := FaceCreatorView.new()
	var fields := {}
	var face: Dictionary = {}
	match _creator_mode:
		"manager":
			var m: Dictionary = _world.get("manager", {})
			_title.text = "Your manager"
			_subtitle.text = "This is you: the head of the %s hockey program." % _nation
			fields = {"first": String(m.get("first", "")), "last": String(m.get("last", "")), "age": 40}
			face = m.get("face", {})
		"edit":
			var p = _creator_player
			_title.text = "Edit player"
			_subtitle.text = "Name, shot, hometown and look. Skills don't change here."
			fields = {"first": String(p.first_name), "last": String(p.last_name), "position": String(p.position),
				"hand": String(p.handedness), "hometown": String(p.hometown), "age": int(p.age)}
			face = p.get_appearance()
		_:
			_title.text = "Create a player"
			_subtitle.text = "A new teenager in the %s program. His skills are rolled like any prospect's; camps and leagues do the rest." % _nation
			fields = {"first": "", "last": "", "position": "C", "hand": "L", "hometown": "", "age": 16}
	view.setup(_creator_mode, face, fields)
	view.saved.connect(_on_creator_saved)
	view.cancelled.connect(_on_creator_cancelled)
	_body.add_child(view)


func _on_creator_saved(result: Dictionary) -> void:
	match _creator_mode:
		"manager":
			_world["manager"] = {"first": String(result["first"]), "last": String(result["last"]), "face": result["face"], "nation": _nation}
			_save()
			_show_page("home")
		"edit":
			_cycle.apply_identity(_creator_player, result)
			_save()
			_show_page("players")
			_show_card(_creator_player)
		_:
			var p = _cycle.create_custom_player(_world, _pool, _nation, result)
			_save()
			_show_page("players")
			_show_card(p)


func _on_creator_cancelled() -> void:
	_show_page("players" if _creator_mode != "manager" else "home")


# ======================================================================= widgets

## A tappable row: name, position, age, ability and badge codes. Opens the card.
func _player_row(p, sort_key: String = "") -> Control:
	var extra := ""
	if sort_key.begins_with("stat:"):
		extra = "   ·   %s %d" % [sort_key.substr(5).replace("_", "-").capitalize(), int(round(float(p.get_attribute(sort_key.substr(5)))))]
	var codes := BadgeLibrary.shorthand(p)
	var b := Button.new()
	b.text = "%s   %s · %d · %d%s\n%s" % [p.get_full_name(), String(p.position), int(p.age), int(round(float(p.current_ability))), extra,
		codes if codes != "" else "no badges"]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 84)
	b.add_theme_font_size_override("font_size", 21)
	b.add_theme_stylebox_override("normal", _style(BG, LINE, 1, 8, 10))
	b.add_theme_stylebox_override("hover", _style(Color(0.12, 0.16, 0.21), ACCENT, 1, 8, 10))
	b.add_theme_stylebox_override("pressed", _style(Color(0.12, 0.16, 0.21), ACCENT, 1, 8, 10))
	b.add_theme_color_override("font_color", INK)
	b.pressed.connect(_show_card.bind(p))
	return b


func _show_card(p) -> void:
	_card_view.show_player(p)
	_card_view.visible = true


## Returns the card's content box; the outer panel is box.get_parent().get_parent().
func _card(title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(CARD, LINE, 1, 12, 14))
	var margin := MarginContainer.new()
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)
	box.add_child(_label(title.to_upper(), 14, ACCENT))
	return box


func _label(text: String, size: int, color: Color, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size + 6)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _button(text: String, callback: Callable, size: int = 16) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size + 6)
	b.add_theme_stylebox_override("normal", _style(ACCENT, ACCENT.lightened(0.2), 1, 10, 10))
	b.add_theme_stylebox_override("hover", _style(ACCENT.lightened(0.12), ACCENT.lightened(0.3), 1, 10, 10))
	b.add_theme_stylebox_override("pressed", _style(ACCENT.darkened(0.15), ACCENT, 1, 10, 10))
	b.add_theme_stylebox_override("disabled", _style(LINE, LINE, 1, 10, 10))
	b.add_theme_color_override("font_color", Color(0.08, 0.11, 0.16))
	b.add_theme_color_override("font_hover_color", Color(0.08, 0.11, 0.16))
	b.add_theme_color_override("font_pressed_color", Color(0.08, 0.11, 0.16))
	b.pressed.connect(callback)
	return b


func _style(fill: Color, border: Color, width: int, radius: int, padding: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = padding
	s.content_margin_right = padding
	s.content_margin_top = padding
	s.content_margin_bottom = padding
	return s


func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
