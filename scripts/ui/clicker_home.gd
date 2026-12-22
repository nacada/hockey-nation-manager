extends Control
## Puck Clicker: the game screen. Tap the puck for money and talent, buy store buildings
## and upgrades, and watch your nation grow on a real-time calendar (2 real hours are a
## game month, a real day is a game year). The world sims exactly as before: leagues,
## development, World Juniors and Worlds every year, Olympics every four.

const SaveGameManagerScript = preload("res://scripts/world/save_game_manager.gd")
const CountryDatabaseScript = preload("res://scripts/world/country_database.gd")
const WorldPopulationGeneratorScript = preload("res://scripts/world/world_population_generator.gd")
const WorldCycleSimulatorScript = preload("res://scripts/world/world_cycle_simulator.gd")
const WorldRosterSeederScript = preload("res://scripts/world/world_roster_seeder.gd")
const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const GAME_SCENE := "res://scenes/ui/game_home.tscn"

const BG := Color(0.05, 0.08, 0.13)
const PANEL := Color(0.09, 0.13, 0.20)
const ROW := Color(0.12, 0.17, 0.25)
const LINE := Color(0.24, 0.32, 0.42)
const INK := Color(0.95, 0.96, 0.92)
const INK_DIM := Color(0.64, 0.70, 0.76)
const ACCENT := Color(0.98, 0.66, 0.26)
const GOOD := Color(0.52, 0.86, 0.58)
const BAD := Color(0.92, 0.52, 0.46)
const GOLD := Color(1.0, 0.85, 0.35)
const MONTH_SHORT := ["", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const MONTH_NAMES := ["", "January", "February", "March", "April", "May", "June", "July", "August", "September",
	"October", "November", "December"]
## Lineups: id, name, oldest age allowed, how much of its income bonus counts.
const SQUADS := [["u16", "U16", 16, 0.10], ["u18", "U18", 18, 0.15], ["u20", "U20", 20, 0.25], ["senior", "Senior", 99, 1.0]]
const TEAM_GROUPS := [["senior", "Senior"], ["u20", "U20"], ["u18", "U18"], ["class", "Newest class"]]
const FLAVOR := [
	"Local dad floods backyard again; neighbours report a very slippery driveway.",
	"Study finds 9 out of 10 kids would rather be at the rink.",
	"Stick tape sales hit an all-time high.",
	"Goalie spotted talking to his posts. Coaches say it's working.",
	"Minor hockey parents agree on something for the first time.",
	"Ice resurfacer driver named most popular person in town.",
	"Scientists confirm: the puck is, in fact, round.",
	"Beer league team wins its first game in six years.",
]

var _countries: CountryDatabase = CountryDatabaseScript.new()
var _population: WorldPopulationGenerator = WorldPopulationGeneratorScript.new()
var _cycle: WorldCycleSimulator = WorldCycleSimulatorScript.new()
var _seeder: WorldRosterSeeder = WorldRosterSeederScript.new()
var _saves: SaveGameManager = SaveGameManagerScript.new()
var _rng := RandomNumberGenerator.new()

var _pool: Array = []
var _world: Dictionary = {}
var _ck: Dictionary = {}
var _nation := ""
var _save_path := ""
var _save_name := ""
var _boot_roster := ""
var _simming := false
var _tab := "store"
var _team_group := "senior"
var _buy_amount := 1
var _selected_up := ""
var _up_signature := ""
var _puck_date := ""

# Game screen.
var _game_root: VBoxContainer
var _ticker: Label
var _nation_label: Label
var _date_label: Label
var _money_label: Label
var _cps_label: Label
var _next_label: Label
var _puck: PuckButton
var _daily_label: Label
var _class_label: Label
var _tab_buttons: Dictionary = {}
var _scroll: ScrollContainer
var _body: VBoxContainer
var _store_rows: Array = []
var _up_flow: HFlowContainer
var _up_info: VBoxContainer
var _countdowns: Array = []
var _golden: TextureButton
var _golden_left := 0.0
var _golden_wait := 0.0
# Recruits popping up, the lineup builder and quick player lookups.
var _recruit: Button
var _recruit_portrait: TextureRect
var _recruit_name: Label
var _recruit_info: Label
var _recruit_player = null
var _recruit_left := 0.0
var _recruit_wait := 20.0
var _recruit_tag: Label
# The same pop-up shows prospects from your own nation (kind "prospect").
var _pop_kind := "recruit"
var _pop_tier := 0
var _prospect_wait := 45.0
var _program := NationalProgram.new(randi())
var _alumni: Dictionary = {}
var _next_id := -1
## Unlocked prospects live in the world save, which is written at most every few minutes.
var _world_dirty := false
## Store tab: picking the town your buildings go into.
var _town_pick := false
var _town_label: Label
var _full_timer := 0.0
var _squad_slot := -1
var _squad_group := "senior"
var _by_id: Dictionary = {}
var _top_cache: Array = []
# Picker, overlays.
var _picker_root: VBoxContainer
var _picker_list: VBoxContainer
var _picker_query := ""
var _picker_sort := "ranking"
var _picker_rows: Array = []
var _picker_scroll: ScrollContainer
## Scroll positions when a button went down: a drag that scrolled isn't a tap.
var _press_at := Vector2i.ZERO
var _overlay_layer: CanvasLayer
var _card_view: PlayerCardView
var _loading: LoadingScreen
var _yield_at := 0
var _toast: Label
var _toast_left := 0.0

var _ui_timer := 0.0
var _clock_timer := 0.0
var _save_timer := 0.0
var _ticker_timer := 0.0


func _ready() -> void:
	_rng.randomize()
	_golden_wait = _rng.randf_range(PuckEconomy.GOLDEN_MIN_WAIT * 0.4, PuckEconomy.GOLDEN_MAX_WAIT * 0.6)
	_build()
	var boot: Dictionary = AppState.consume_boot_request()
	_save_path = String(boot.get("save_path", ""))
	_save_name = String(boot.get("save_name", "Career"))
	if String(boot.get("mode", "")) == "load_save" and _save_path != "":
		_load_career()
		return
	if _save_path == "":
		_save_path = _saves.create_new_save_path()
	var options: Dictionary = boot.get("options", {})
	_boot_roster = String(options.get("roster", ""))
	match String(options.get("mode", "standard")):
		"nation":
			_start_career(String(options.get("nation", "")))
		"random", "challenge":
			var tier := int(options.get("tier", -1))
			var pool: Array = []
			for r in InternationalDivisions.nation_rows(_countries):
				if String(options.get("mode", "")) == "random" or int(r["level"]) == tier:
					pool.append(String(r["nation"]))
			if pool.is_empty():
				_show_picker()
			else:
				_start_career(String(pool[randi() % pool.size()]))
		_:
			_show_picker()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _world_dirty and not _simming:
			_save_full()
		else:
			_save_quick()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _card_view != null and _card_view.visible:
			_card_view.visible = false
		else:
			_quit_to_menu()


# ======================================================================= layout

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	_game_root = VBoxContainer.new()
	_game_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_game_root.add_theme_constant_override("separation", 0)
	_game_root.visible = false
	add_child(_game_root)

	# News ticker along the top.
	var ticker_panel := PanelContainer.new()
	ticker_panel.add_theme_stylebox_override("panel", _style(Color(0.02, 0.03, 0.05), LINE, 0, 0, 8))
	_game_root.add_child(ticker_panel)
	_ticker = _label("", 17, INK_DIM)
	_ticker.clip_text = true
	_ticker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ticker_panel.add_child(_ticker)

	# Money and the clock.
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", _style(PANEL, LINE, 0, 0, 12))
	_game_root.add_child(header)
	var hb := VBoxContainer.new()
	hb.add_theme_constant_override("separation", 0)
	header.add_child(hb)
	var top_row := HBoxContainer.new()
	hb.add_child(top_row)
	_nation_label = _label("", 22, ACCENT)
	_nation_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nation_label.clip_text = true
	top_row.add_child(_nation_label)
	_date_label = _label("", 22, INK)
	top_row.add_child(_date_label)
	_money_label = _centered(_label("$0", 46, INK))
	hb.add_child(_money_label)
	_cps_label = _centered(_label("", 20, INK_DIM))
	hb.add_child(_cps_label)
	_next_label = _centered(_label("", 16, INK_DIM))
	hb.add_child(_next_label)

	# The puck.
	_puck = PuckButton.new()
	_puck.custom_minimum_size = Vector2(0, 430)
	_puck.tapped.connect(_on_puck_tapped)
	_game_root.add_child(_puck)
	var under := VBoxContainer.new()
	under.add_theme_constant_override("separation", 0)
	_game_root.add_child(under)
	_daily_label = _centered(_label("", 18, ACCENT))
	_daily_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	under.add_child(_daily_label)
	_class_label = _centered(_label("", 17, INK_DIM))
	under.add_child(_class_label)

	# Tabs.
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	_game_root.add_child(tabs)
	for t in [["store", "Store"], ["squad", "Squad"], ["team", "Team"], ["world", "World"], ["news", "News"], ["menu", "Menu"]]:
		var b := _button(String(t[1]), _on_tab.bind(String(t[0])), 16)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 64)
		b.toggle_mode = true
		tabs.add_child(b)
		_tab_buttons[String(t[0])] = b
	_scroll = ScrollContainer.new()
	TouchScroll.setup(_scroll)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = 12
	_game_root.add_child(_scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + String(side), 10)
	_scroll.add_child(margin)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	margin.add_child(_body)

	# Golden puck: shows up somewhere on the screen now and then.
	_golden = TextureButton.new()
	_golden.texture_normal = PuckArt.puck("gold", "golden")
	_golden.ignore_texture_size = true
	_golden.stretch_mode = TextureButton.STRETCH_SCALE
	_golden.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_golden.custom_minimum_size = Vector2(120, 120)
	_golden.size = Vector2(120, 120)
	_golden.visible = false
	_golden.pressed.connect(_on_golden)
	add_child(_golden)

	# A player who pops up to be recruited: tap him before he skates off.
	_recruit = Button.new()
	_recruit.custom_minimum_size = Vector2(190, 270)
	_recruit.size = Vector2(190, 270)
	_recruit.add_theme_stylebox_override("normal", _style(PANEL, GOLD, 3, 12, 6))
	_recruit.add_theme_stylebox_override("hover", _style(PANEL, GOLD, 3, 12, 6))
	_recruit.add_theme_stylebox_override("pressed", _style(ROW, INK, 3, 12, 6))
	_recruit.visible = false
	_recruit.pressed.connect(_on_recruit)
	add_child(_recruit)
	var rb := VBoxContainer.new()
	rb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	rb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rb.add_theme_constant_override("separation", 0)
	_recruit.add_child(rb)
	_recruit_tag = _centered(_label("RECRUIT!", 18, GOLD))
	_recruit_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rb.add_child(_recruit_tag)
	_recruit_portrait = TextureRect.new()
	_recruit_portrait.custom_minimum_size = Vector2(0, 160)
	_recruit_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_recruit_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_recruit_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_recruit_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rb.add_child(_recruit_portrait)
	_recruit_name = _centered(_label("", 16, INK))
	_recruit_name.clip_text = true
	_recruit_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rb.add_child(_recruit_name)
	_recruit_info = _centered(_label("", 15, INK_DIM))
	_recruit_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rb.add_child(_recruit_info)

	# Nation picker.
	_picker_root = VBoxContainer.new()
	_picker_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_picker_root.visible = false
	add_child(_picker_root)

	# Overlays: player cards, loading/catch-up, toasts.
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 5
	add_child(_overlay_layer)
	_card_view = PlayerCardView.new()
	_card_view.visible = false
	_card_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card_view.close_requested.connect(func() -> void: _card_view.visible = false)
	_overlay_layer.add_child(_card_view)
	_loading = LoadingScreen.new()
	_loading.visible = false
	_overlay_layer.add_child(_loading)
	_toast = _centered(_label("", 22, INK))
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_toast.position = Vector2(0, 150)
	_toast.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_toast.add_theme_constant_override("outline_size", 8)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	_overlay_layer.add_child(_toast)


# ======================================================================= new career / load

func _show_picker() -> void:
	_game_root.visible = false
	_picker_root.visible = true
	_clear(_picker_root)
	var head := PanelContainer.new()
	head.add_theme_stylebox_override("panel", _style(PANEL, LINE, 0, 0, 16))
	_picker_root.add_child(head)
	var hb := VBoxContainer.new()
	head.add_child(hb)
	hb.add_child(_label("Choose your nation", 30, INK))
	hb.add_child(_label("Your hockey nation starts here: click the puck, build the game at home, and watch your national teams on a real-time calendar.   (build %s)" % BuildInfo.label(), 16, INK_DIM, true))
	var search := LineEdit.new()
	search.placeholder_text = "Search nations, codes or regions"
	search.clear_button_enabled = true
	search.custom_minimum_size = Vector2(0, 64)
	search.add_theme_font_size_override("font_size", 22)
	search.text = _picker_query
	search.text_changed.connect(_on_picker_search)
	hb.add_child(search)
	var sorts := HBoxContainer.new()
	sorts.add_theme_constant_override("separation", 8)
	for mode in [["ranking", "By ranking"], ["difficulty", "By difficulty"]]:
		var sb := _button(String(mode[1]), _set_picker_sort.bind(String(mode[0])), 18)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0, 60)
		sb.toggle_mode = true
		sb.button_pressed = _picker_sort == String(mode[0])
		sorts.add_child(sb)
	hb.add_child(sorts)
	var back := _button("Back to the main menu", _quit_to_menu, 16)
	back.custom_minimum_size = Vector2(0, 56)
	hb.add_child(back)
	var scroll := ScrollContainer.new()
	TouchScroll.setup(scroll)
	_picker_scroll = scroll
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	_picker_root.add_child(scroll)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + String(side), 10)
	scroll.add_child(m)
	_picker_list = VBoxContainer.new()
	_picker_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker_list.add_theme_constant_override("separation", 8)
	m.add_child(_picker_list)
	if _picker_rows.is_empty():
		_picker_rows = InternationalDivisions.nation_rows(_countries)
	_render_picker_list()


func _on_picker_search(text: String) -> void:
	_picker_query = text
	_render_picker_list()


func _set_picker_sort(mode: String) -> void:
	_picker_sort = mode
	_show_picker()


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
		_picker_list.add_child(_label("No nation matches \"%s\"." % _picker_query, 18, INK_DIM, true))
		return
	if _picker_sort == "difficulty":
		rows.sort_custom(func(x, y) -> bool:
			if int(x["level"]) != int(y["level"]):
				return int(x["level"]) < int(y["level"])
			return int(x["seed"]) < int(y["seed"]))
	else:
		rows.sort_custom(func(x, y) -> bool: return int(x["rank"]) < int(y["rank"]))
	var tier_colors := [GOOD, GOOD, ACCENT, ACCENT, BAD, BAD]
	var last_level := -1
	for r in rows:
		var lvl := int(r["level"])
		var info: Dictionary = InternationalDivisions.DIFFICULTY[lvl]
		if _picker_sort == "difficulty" and lvl != last_level:
			last_level = lvl
			_picker_list.add_child(_label(String(info["name"]), 24, tier_colors[lvl]))
		var b := _row_button("#%d %s   ·   %s\n%s" % [int(r["rank"]), String(r["nation"]), String(r["division"]), String(info["name"])], 20)
		b.pressed.connect(_start_career.bind(String(r["nation"])))
		_picker_list.add_child(b)
	_pass_drags(_picker_list)


func _start_career(nation: String) -> void:
	if _picker_root.visible and not _tap_ok():
		return
	_nation = nation
	_picker_root.visible = false
	_loading.set_title("Building your hockey world\nfor %s" % nation)
	_loading.visible = true
	# Draw the loading screen before the heavy lifting starts.
	await get_tree().process_frame
	await get_tree().process_frame
	var countries: Array[String] = _countries.list_countries()
	var total := countries.size() + 6
	var step := 0
	_pool = []
	for country_name in countries:
		step += 1
		if _breathe():
			_set_loading("Scouting players: %s" % country_name, step, total, float(step) / float(countries.size()))
			await get_tree().process_frame
		_pool.append_array(_population.generate_country_player_pool(country_name))
	_set_loading("Building youth programs (%d players so far)" % _pool.size(), step + 1, total, 0.0)
	await get_tree().process_frame
	_cycle.ensure_youth_teams(_pool, _countries)
	_world = _cycle.create_world_state(2026, 1)
	_world["managed_nation"] = _nation
	LineChemistry.refresh(_world, _pool)
	_set_loading("Creating the calendar and line chemistry", step + 2, total, 0.0)
	await get_tree().process_frame
	_set_loading("Seeding leagues and signing contracts", step + 3, total, 0.0)
	await get_tree().process_frame
	_cycle.set_country_database(_countries)
	if _boot_roster != "":
		RosterPack.apply(RosterPack.read(_boot_roster), _cycle, _world, _pool)
	_cycle.initialize_contracts_for_world(_pool, int(_world.get("year", 2026)), _countries, _seeder)
	# Remember every nation's leagues at the start (rinks and leagues move birth curves from here).
	_set_loading("Opening the rinks and leagues", step + 4, total, 0.0)
	await get_tree().process_frame
	_cycle.venues(_world, _pool, _countries)
	for n in _countries.list_countries():
		_cycle.curve_shift(_countries, String(n))
	# Your program runs itself, like every other nation's.
	_countries.get_program(_nation)["human"] = false
	var now := _now()
	_world["clicker"] = PuckEconomy.new_state(now)
	_ck = _world["clicker"]
	PuckEconomy.add_feed(_ck, _when(), "%s's hockey nation is born. Tap the puck!" % _nation)
	_set_loading("Saving your career (%d players)" % _pool.size(), total - 1, total, 0.0)
	await get_tree().process_frame
	_save_name = "%s %d" % [_nation, int(_world.get("year", 2026))]
	_save_full()
	_set_loading("Faceoff!", total, total, 1.0)
	await get_tree().process_frame
	_loading.visible = false
	_enter_game()


func _load_career() -> void:
	_loading.set_title("Loading your career")
	_loading.visible = true
	_set_loading("Reading the save file", 1, 3, 0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var result: Dictionary = _saves.load_world(_save_path, _countries)
	if result.is_empty():
		# Don't get stuck on a broken save: say so, then go to the menu.
		_set_loading("Could not load that save:\n%s" % _save_path, 0, 1)
		await get_tree().create_timer(2.5).timeout
		AppState.stay_on_menu = true
		get_tree().change_scene_to_file(MAIN_MENU_SCENE)
		return
	_world = result.get("world_state", {})
	_pool = result.get("player_pool", [])
	_save_name = String(result.get("metadata", {}).get("save_name", "Career"))
	_nation = String(_world.get("managed_nation", ""))
	if _nation == "":
		for n in _countries.list_countries():
			if bool(_countries.get_program(n).get("human", false)):
				_nation = n
				break
	if _nation == "":
		_loading.visible = false
		_show_picker()
		return
	LineChemistry.refresh(_world, _pool)
	_cycle.set_country_database(_countries)
	_cycle.venues(_world, _pool, _countries)
	Coaches.map(_world)
	var now := _now()
	var ck: Dictionary = _world.get("clicker", {})
	if ck.is_empty():
		# A management career from before v18: it carries on as a clicker career from today.
		ck = PuckEconomy.new_state(now)
		ck["months_done"] = int(_world.get("months_elapsed", 0))
		PuckEconomy.reschedule(ck, now)
		_countries.get_program(_nation)["human"] = false
		PuckEconomy.add_feed(ck, "", "Your career carries on as a Puck Clicker career.")
	_world["clicker"] = ck
	_ck = ck
	_merge_quick_save()
	if not _ck.has("seg_turn") and not bool(_ck.get("fast", false)):
		# Early v18 careers ran on a plain 2-hour clock; move them onto the 7 p.m. schedule.
		PuckEconomy.reschedule(_ck, now)
	_refresh_squad()
	# Full catch-up: the store earned the whole time you were away.
	var away := now - float(_ck.get("last_tick", now))
	if away > 30.0:
		var made := PuckEconomy.base_cps(_ck) * away
		PuckEconomy.earn(_ck, made)
		if made >= 1.0:
			PuckEconomy.add_feed(_ck, _when(), "While you were away (%s): +%s." % [PuckEconomy.duration_text(away), PuckEconomy.money_text(made)])
			_show_toast("Welcome back! +%s while you were away." % PuckEconomy.money_text(made))
	_ck["last_tick"] = now
	_loading.visible = false
	_enter_game()


func _enter_game() -> void:
	_picker_root.visible = false
	_game_root.visible = true
	_nation_label.text = _nation
	# Buildings bought before towns existed go into your biggest city.
	var infra: Dictionary = _cycle.infrastructure(_countries, _nation)
	if not infra.is_empty() and (infra.get("store_towns", {}) as Dictionary).is_empty():
		var town := _build_town()
		for i in range(PuckEconomy.BUILDINGS.size()):
			var n := PuckEconomy.owned(_ck, i)
			if n > 0 and town != "":
				HockeyTowns.add_store(infra, town, String(PuckEconomy.BUILDINGS[i]["id"]), n)
	_refresh_puck_texture(true)
	_on_tab(_tab)
	_refresh_live()


# ======================================================================= the clock

func _now() -> float:
	return Time.get_unix_time_from_system()


func _process(delta: float) -> void:
	if _ck.is_empty() or not _game_root.visible:
		return
	if _toast_left > 0.0:
		_toast_left -= delta
		_toast.modulate.a = clampf(_toast_left, 0.0, 1.0)
		if _toast_left <= 0.0:
			_toast.visible = false
	if _simming:
		return
	var now := _now()
	var dt := now - float(_ck.get("last_tick", now))
	if dt > 0.0:
		# Short gaps earn at the boosted rate; long ones (the app was asleep) at the store rate.
		var rate: float = PuckEconomy.cps(_ck, now) if dt < 5.0 else PuckEconomy.base_cps(_ck)
		PuckEconomy.earn(_ck, rate * dt)
	_ck["last_tick"] = now
	# Talent a second from the store, up to tonight's turn (the turn itself resets it).
	PuckEconomy.accrue_talent(_ck, minf(now, PuckEconomy.month_end_time(_ck, int(_ck.get("months_done", 0)) + 12 - int(_world.get("month", 1)))))
	_process_golden(delta, now)
	_process_recruit(delta)
	_ui_timer += delta
	if _ui_timer >= 0.2:
		_ui_timer = 0.0
		_refresh_live()
	_ticker_timer -= delta
	if _ticker_timer <= 0.0:
		_ticker_timer = 9.0
		_next_ticker()
	_clock_timer += delta
	if _clock_timer >= 1.0:
		_clock_timer = 0.0
		_refresh_puck_texture(false)
		if PuckEconomy.months_due(_ck, now) > int(_ck.get("months_done", 0)):
			_run_months()
	_save_timer += delta
	if _save_timer >= 20.0:
		_save_timer = 0.0
		_save_quick()
	_full_timer += delta
	if _world_dirty and _full_timer >= 180.0:
		_full_timer = 0.0
		_save_full()


## Plays every game month that's due (one now, or many after time away).
func _run_months() -> void:
	_simming = true
	var due := PuckEconomy.months_due(_ck, _now())
	var start := int(_ck.get("months_done", 0))
	var total := due - start
	if total > 1:
		_loading.set_title("Catching up on the world")
		_loading.visible = true
	while int(_ck.get("months_done", 0)) < due:
		var done := int(_ck.get("months_done", 0))
		var label := "%s %d" % [MONTH_NAMES[int(_world.get("month", 1))], int(_world.get("year", 2026))]
		if total > 1:
			_set_loading("Playing %s   (%d of %d months)" % [label, done - start + 1, total], done - start, total, 0.0)
		else:
			_show_toast("Playing %s..." % label)
		await get_tree().process_frame
		await get_tree().process_frame
		_play_one_month()
		due = maxi(due, PuckEconomy.months_due(_ck, _now()))
		total = due - start
	# Time spent playing the months is earned on the next frame.
	_by_id = {}
	_top_cache = []
	_alumni = {}
	_next_id = -1
	_refresh_squad()
	_save_full()
	_loading.visible = false
	_simming = false
	_on_tab(_tab)


func _play_one_month() -> void:
	var month := int(_world.get("month", 1))
	var year := int(_world.get("year", 2026))
	var index := int(_ck.get("months_done", 0))
	var when := "%s %d" % [MONTH_SHORT[month], year]
	var ideal := ""
	if month == 12:
		# The year turns: the class is shaped by the puck of the day it's born on and by the day's talent
		# (store talent up to this turn, even if you were away).
		PuckEconomy.accrue_talent(_ck, PuckEconomy.month_end_time(_ck, index))
		ideal = PuckEconomy.puck_of_day(PuckEconomy.month_end_time(_ck, index))
		_ck["intake"] = {"ideal": ideal, "quality": PuckEconomy.intake_quality(_ck), "count_mult": PuckEconomy.intake_count_mult(_ck)}
	var rep: Dictionary = _cycle.advance_world_month(_world, _pool, _countries, _seeder)
	_ck["months_done"] = index + 1
	for t in rep.get("tournaments", []):
		for line in (t as Dictionary).get("news", []):
			PuckEconomy.add_feed(_ck, when, String(line))
	for key in ["infrastructure_news", "market_news", "badge_news", "trait_news"]:
		var lines: Array = rep.get(key, [])
		for i in range(mini(3, lines.size())):
			PuckEconomy.add_feed(_ck, when, String(lines[i]))
	if bool(rep.get("year_end", false)):
		for line in (rep.get("intake_report", {}) as Dictionary).get("legends", []):
			PuckEconomy.add_feed(_ck, when, String(line))
		var intake: Dictionary = _ck.get("intake", {})
		var kids := _class_players()
		var best := ""
		if not kids.is_empty():
			best = "  Best: %s (%s, %d)." % [kids[0].get_full_name(), String(kids[0].position), int(round(float(kids[0].current_ability)))]
		var bonus := float(intake.get("quality", 0.0))
		PuckEconomy.add_feed(_ck, "%s %d" % [MONTH_SHORT[1], year + 1], "Tournament night is over. Class of %d: %d new 15-year-olds, shaped by the %s puck (+%.1f quality).%s" % [
			year + 1, kids.size(), String(intake.get("ideal", ideal)), bonus, best])
		var classes: Array = _ck.get("classes", [])
		classes.append({"year": year + 1, "ideal": String(intake.get("ideal", ideal)), "bonus": snappedf(bonus, 0.1),
			"size": kids.size(), "talent": int(float(_ck.get("talent", 0.0)))})
		_ck["classes"] = classes
		# Talent is daily: a new day starts from zero.
		_ck["talent"] = 0.0
		_ck["prospects_today"] = 0
		_ck.erase("intake")


# ======================================================================= clicking and buying

func _on_puck_tapped(at: Vector2) -> void:
	if _ck.is_empty() or _simming:
		return
	var got := PuckEconomy.click(_ck, _now())
	_puck.popup("+" + PuckEconomy.money_text(float(got["money"])), at, INK)
	_refresh_live()


func _on_buy_building(index: int) -> void:
	if not _tap_ok():
		return
	var n: int = _buy_amount if _buy_amount > 0 else PuckEconomy.affordable(_ck, index)
	if PuckEconomy.buy_building(_ck, index, n) > 0:
		# It goes into the town you're building in and lifts its rating.
		var town := _build_town()
		var infra: Dictionary = _cycle.infrastructure(_countries, _nation)
		if town != "" and not infra.is_empty():
			var before := _town_rating(town)
			HockeyTowns.add_store(infra, town, String(PuckEconomy.BUILDINGS[index]["id"]), n)
			_world_dirty = true
			var after := _town_rating(town)
			if int(after) > int(before):
				_show_toast("%s: rating %d → %d" % [town, int(before), int(after)])
			if _town_label != null and is_instance_valid(_town_label):
				_town_label.text = _town_text(town)
		_refresh_live()


## The town your store buildings go into (your biggest city to start).
func _build_town() -> String:
	var town := String(_ck.get("build_town", ""))
	if town != "":
		return town
	var infra: Dictionary = _cycle.infrastructure(_countries, _nation)
	var list: Array = HockeyTowns.cities(infra, _nation) if not infra.is_empty() else []
	if list.is_empty():
		return ""
	town = String(list[0]["city"])
	_ck["build_town"] = town
	return town


func _town_rating(town: String) -> float:
	var infra: Dictionary = _cycle.infrastructure(_countries, _nation)
	if infra.is_empty():
		return 0.0
	if _alumni.is_empty():
		_alumni = HockeyTowns.alumni(_pool)
	return float(HockeyTowns.rating(infra, _world.get("venues", {}), _nation, town, _alumni.get(_nation, {}))["total"])


func _town_text(town: String) -> String:
	var infra: Dictionary = _cycle.infrastructure(_countries, _nation)
	return "Building in: %s   ·   rating %d   ·   %d of your buildings" % [town, int(_town_rating(town)), HockeyTowns.store_total(infra, town)]


func _on_town_pick(open: bool) -> void:
	_town_pick = open
	_render_tab()
	_scroll.scroll_vertical = 0


func _on_choose_town(town: String) -> void:
	if not _tap_ok():
		return
	_ck["build_town"] = town
	_town_pick = false
	_render_tab()


func _on_buy_mode(n: int) -> void:
	_buy_amount = n
	if _tab == "store":
		_render_tab()


func _on_select_upgrade(key: String) -> void:
	if not _tap_ok():
		return
	_selected_up = key
	_render_upgrade_info()


func _on_buy_upgrade() -> void:
	for up in PuckEconomy.available_upgrades(_ck):
		if String(up["key"]) == _selected_up:
			if PuckEconomy.buy_upgrade(_ck, up):
				_show_toast("%s bought!" % String(up["name"]))
				_selected_up = ""
				_up_signature = ""
				_refresh_live()
			return


func _process_golden(delta: float, now: float) -> void:
	if _golden.visible:
		_golden_left -= delta
		var k := 1.0 + 0.08 * sin(_golden_left * 6.0)
		_golden.scale = Vector2(k, k)
		_golden.modulate.a = clampf(_golden_left, 0.0, 1.0)
		if _golden_left <= 0.0:
			_golden.visible = false
		return
	_golden_wait -= delta
	if _golden_wait <= 0.0 and _tab_buttons.size() > 0:
		_golden_wait = _rng.randf_range(PuckEconomy.GOLDEN_MIN_WAIT, PuckEconomy.GOLDEN_MAX_WAIT)
		var area := _puck.get_global_rect()
		_golden.pivot_offset = _golden.size * 0.5
		_golden.position = Vector2(_rng.randf_range(area.position.x + 10.0, maxf(area.position.x + 20.0, area.end.x - 130.0)),
			_rng.randf_range(area.position.y + 10.0, maxf(area.position.y + 20.0, area.end.y - 130.0)))
		_golden_left = PuckEconomy.GOLDEN_LIFE
		_golden.modulate.a = 1.0
		_golden.visible = true


func _on_golden() -> void:
	_golden.visible = false
	var text := PuckEconomy.golden(_ck, _now(), _rng)
	PuckEconomy.add_feed(_ck, _when(), "Golden puck: " + text)
	_show_toast(text)
	_refresh_live()


# ======================================================================= live refresh

func _refresh_live() -> void:
	if _ck.is_empty():
		return
	var now := _now()
	_money_label.text = PuckEconomy.money_text(float(_ck.get("money", 0.0)))
	var buffs: Array = PuckEconomy.active_buffs(_ck, now)
	var buff_text := ""
	for b in buffs:
		var buff: Dictionary = b
		buff_text += "   ·   %s %s" % [String(buff.get("name", "")), PuckEconomy.duration_text(float(buff["until"]) - now)]
	_cps_label.text = "per second: %s%s" % [PuckEconomy.money_text(PuckEconomy.cps(_ck, now)), buff_text]
	_cps_label.add_theme_color_override("font_color", GOLD if not buffs.is_empty() else INK_DIM)
	_date_label.text = "%s %d" % [MONTH_SHORT[int(_world.get("month", 1))], int(_world.get("year", 2026))]
	var done := int(_ck.get("months_done", 0))
	var next_at := PuckEconomy.month_end_time(_ck, done)
	var turn_at := PuckEconomy.month_end_time(_ck, done + 12 - int(_world.get("month", 1)))
	_next_label.text = "Next month in %s   ·   Tournament night in %s (%s)%s" % [PuckEconomy.duration_text(next_at - now),
		PuckEconomy.duration_text(turn_at - now), PuckEconomy.clock_text(turn_at), "   ·   FAST CLOCK" if bool(_ck.get("fast", false)) else ""]
	_class_label.text = "Today: +%.1f quality   ·   %s talent (+%s/s)   ·   %d prospects" % [PuckEconomy.intake_quality(_ck),
		PuckEconomy.number_text(float(_ck.get("talent", 0.0))), PuckEconomy.number_text(PuckEconomy.talent_rate(_ck)),
		int(_ck.get("prospects_today", 0))]
	var level := PuckEconomy.nation_level(_ck)
	_puck.rain_rate = level * 1.2
	_puck.ice_level = level / 12.0
	for c in _countdowns:
		var entry: Array = c
		var lab: Label = entry[0]
		if is_instance_valid(lab):
			lab.text = "%s   ·   in %s (at %s)" % [String(entry[1]), PuckEconomy.duration_text(float(entry[2]) - now), PuckEconomy.clock_text(float(entry[2]))]
	if _tab == "store":
		_refresh_store_live()


func _refresh_puck_texture(force: bool) -> void:
	var key := PuckEconomy.date_key(_now())
	if not force and key == _puck_date:
		return
	_puck_date = key
	var ideal := PuckEconomy.puck_of_day(_now())
	_puck.texture = PuckArt.puck(ideal, key)
	_daily_label.text = "Puck of the day: %s   ·   %s" % [ideal, String(PuckEconomy.IDEAL_BLURB.get(ideal, ""))]


func _refresh_store_live() -> void:
	var money := float(_ck.get("money", 0.0))
	var ups: Array = PuckEconomy.available_upgrades(_ck)
	var sig := ""
	for up in ups:
		sig += "%s%d," % [String(up["key"]), int(up["tier"])]
	if sig != _up_signature:
		_up_signature = sig
		_render_upgrades(ups)
	elif _up_flow != null and is_instance_valid(_up_flow):
		for i in range(mini(ups.size(), _up_flow.get_child_count())):
			(_up_flow.get_child(i) as Control).modulate = Color(1, 1, 1) if float(ups[i]["cost"]) <= money else Color(0.55, 0.55, 0.6)
	var shown_locked := 0
	for row in _store_rows:
		var entry: Dictionary = row
		var i := int(entry["index"])
		var b: Button = entry["button"]
		if not is_instance_valid(b):
			continue
		var count := PuckEconomy.owned(_ck, i)
		var n: int = _buy_amount if _buy_amount > 0 else maxi(1, PuckEconomy.affordable(_ck, i))
		var cost := PuckEconomy.building_cost(_ck, i, n)
		var def: Dictionary = PuckEconomy.BUILDINGS[i]
		var known := count > 0 or float(_ck.get("earned", 0.0)) >= float(def["cost"]) * 0.5
		if not known:
			shown_locked += 1
		b.visible = known or shown_locked <= 2
		var title := String(def["name"]) if known else "???"
		var boost := pow(2.0, float(PuckEconomy.tier(_ck, String(def["id"]))))
		b.text = "%s%s\n%s\n+%s/s  ·  +%s talent/s, each" % [title, ("   x%d" % n) if n > 1 else "", PuckEconomy.money_text(cost),
			PuckEconomy.number_text(float(def["cps"]) * boost), PuckEconomy.number_text(float(def["talent"]) * boost)]
		b.icon = PuckArt.icon(String(def["icon"])) if known else null
		(entry["count"] as Label).text = str(count) if count > 0 else ""
		b.modulate = Color(1, 1, 1) if cost <= money else Color(0.6, 0.6, 0.65)


# ======================================================================= tabs

func _on_tab(tab: String) -> void:
	_tab = tab
	for k in _tab_buttons.keys():
		(_tab_buttons[k] as Button).button_pressed = String(k) == tab
	_render_tab()


func _render_tab() -> void:
	_clear(_body)
	_store_rows = []
	_countdowns = []
	_town_label = null
	_up_flow = null
	_up_info = null
	_up_signature = ""
	if _ck.is_empty():
		return
	match _tab:
		"store":
			_render_store()
		"squad":
			_render_squad()
		"team":
			_render_team()
		"world":
			_render_world()
		"news":
			_render_news()
		_:
			_render_menu()
	_pass_drags(_body)


func _render_store() -> void:
	# Where your buildings go.
	var town := _build_town()
	if _town_pick:
		_render_town_list(town)
		return
	if town != "":
		var trow := HBoxContainer.new()
		trow.add_theme_constant_override("separation", 6)
		_town_label = _label(_town_text(town), 17, INK, true)
		_town_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		trow.add_child(_town_label)
		var change := _button("Change", _on_town_pick.bind(true), 17)
		change.custom_minimum_size = Vector2(130, 56)
		trow.add_child(change)
		_body.add_child(trow)
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 6)
	modes.add_child(_label("Buy", 20, INK_DIM))
	for n in [1, 10, 100, -1]:
		var b := _button("Max" if n < 0 else str(n), _on_buy_mode.bind(n), 18)
		b.toggle_mode = true
		b.button_pressed = _buy_amount == n
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 54)
		modes.add_child(b)
	_body.add_child(modes)
	_body.add_child(_label("UPGRADES", 18, ACCENT))
	_up_flow = HFlowContainer.new()
	_up_flow.add_theme_constant_override("h_separation", 6)
	_up_flow.add_theme_constant_override("v_separation", 6)
	_body.add_child(_up_flow)
	_up_info = VBoxContainer.new()
	_body.add_child(_up_info)
	_body.add_child(_label("STORE", 18, ACCENT))
	for i in range(PuckEconomy.BUILDINGS.size()):
		var row := HBoxContainer.new()
		var b := _row_button("", 19)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 112)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 84)
		b.pressed.connect(_on_buy_building.bind(i))
		row.add_child(b)
		var count := _label("", 34, INK_DIM)
		count.custom_minimum_size = Vector2(80, 0)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		b.add_child(count)
		count.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE, Control.PRESET_MODE_KEEP_SIZE, 14)
		_body.add_child(row)
		_store_rows.append({"index": i, "button": b, "count": count})
	_refresh_store_live()


## Your towns: tap one to build there. Better-rated towns send more of your top prospects
## and give their kids a quality bonus.
func _render_town_list(current: String) -> void:
	_body.add_child(_label("Build in which town?", 24, ACCENT))
	_body.add_child(_label("Every store building goes into the town you pick and raises its rating. Higher-rated towns produce more of your top prospects and give their kids +0.15 quality per rating point. The first Hockey Academy in a town opens its academy (+15), the first Training Centre its training centre (+8).", 16, INK_DIM, true))
	var back := _button("Back to the store", _on_town_pick.bind(false), 18)
	back.custom_minimum_size = Vector2(0, 60)
	_body.add_child(back)
	var infra: Dictionary = _cycle.infrastructure(_countries, _nation)
	if infra.is_empty():
		return
	if _alumni.is_empty():
		_alumni = HockeyTowns.alumni(_pool)
	var weights: Array = HockeyTowns.intake_weights(infra, _world.get("venues", {}), _nation, _alumni.get(_nation, {}))
	var elite: Dictionary = HockeyTowns.shares(weights, "elite_weight")
	var list: Array = HockeyTowns.cities(infra, _nation)
	for i in range(mini(40, list.size())):
		var c: Dictionary = list[i]
		var city := String(c["city"])
		var r := _town_rating(city)
		var mine := HockeyTowns.store_total(infra, city)
		var b := _row_button("%s%s   ·   %s people\nRating %d   ·   %d%% of top prospects   ·   %d of your buildings" % [city, "   (building here)" if city == current else "",
			PuckEconomy.number_text(float(c["pop"]) * 1000.0), int(r), int(round(float(elite.get(city, 0.0)) * 100.0)), mine], 17)
		b.custom_minimum_size = Vector2(0, 70)
		b.pressed.connect(_on_choose_town.bind(city))
		_body.add_child(b)


func _render_upgrades(ups: Array) -> void:
	if _up_flow == null or not is_instance_valid(_up_flow):
		return
	_clear(_up_flow)
	var money := float(_ck.get("money", 0.0))
	for up in ups:
		var b := Button.new()
		b.icon = PuckArt.icon(String(up["icon"]))
		b.expand_icon = true
		b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		b.custom_minimum_size = Vector2(84, 84)
		var frame: Color = [INK_DIM, GOOD, Color(0.45, 0.7, 1.0), Color(0.75, 0.55, 1.0), GOLD][mini(int(up["tier"]), 4)]
		var sel := String(up["key"]) == _selected_up
		b.add_theme_stylebox_override("normal", _style(ROW, ACCENT if sel else frame, 3, 8, 8))
		b.add_theme_stylebox_override("hover", _style(ROW, ACCENT, 3, 8, 8))
		b.add_theme_stylebox_override("pressed", _style(ROW.lightened(0.1), ACCENT, 3, 8, 8))
		b.modulate = Color(1, 1, 1) if float(up["cost"]) <= money else Color(0.55, 0.55, 0.6)
		b.pressed.connect(_on_select_upgrade.bind(String(up["key"])))
		_up_flow.add_child(b)
	_pass_drags(_up_flow)
	_render_upgrade_info()


## Lets a swipe that starts on a button scroll the list (buttons would swallow the drag), and
## notes where the list was when a button went down so the swipe doesn't count as a tap.
func _pass_drags(node: Node) -> void:
	TouchScroll.pass_drags(node)
	_watch_buttons(node)


func _watch_buttons(node: Node) -> void:
	for c in node.get_children():
		if c is Control:
			if c is BaseButton:
				var bb := c as BaseButton
				if not bb.button_down.is_connected(_on_any_button_down):
					bb.button_down.connect(_on_any_button_down)
		_watch_buttons(c)


func _scroll_positions() -> Vector2i:
	var picker := 0
	if _picker_scroll != null and is_instance_valid(_picker_scroll):
		picker = _picker_scroll.scroll_vertical
	return Vector2i(_scroll.scroll_vertical, picker)


func _on_any_button_down() -> void:
	_press_at = _scroll_positions()


## False if the list scrolled between pressing and letting go (it was a swipe).
func _tap_ok() -> bool:
	var now := _scroll_positions()
	return absi(now.x - _press_at.x) < 10 and absi(now.y - _press_at.y) < 10


func _render_upgrade_info() -> void:
	if _up_info == null or not is_instance_valid(_up_info):
		return
	_clear(_up_info)
	if _selected_up == "":
		return
	for up in PuckEconomy.available_upgrades(_ck):
		if String(up["key"]) != _selected_up:
			continue
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", _style(PANEL, ACCENT, 2, 10, 12))
		var box := VBoxContainer.new()
		panel.add_child(box)
		box.add_child(_label(String(up["name"]), 24, INK))
		box.add_child(_label(String(up["desc"]), 18, INK_DIM, true))
		var buy := _button("Buy for %s" % PuckEconomy.money_text(float(up["cost"])), _on_buy_upgrade, 20)
		buy.custom_minimum_size = Vector2(0, 64)
		box.add_child(buy)
		_up_info.add_child(panel)
		_pass_drags(_up_info)
		return
	_selected_up = ""


func _render_team() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	for g in TEAM_GROUPS:
		var b := _button(String(g[1]), _on_team_group.bind(String(g[0])), 16)
		b.toggle_mode = true
		b.button_pressed = _team_group == String(g[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 54)
		row.add_child(b)
	_body.add_child(row)
	var players: Array = []
	if _team_group == "class":
		players = _class_players()
		_body.add_child(_label("Your 15-year-olds: tonight's class plus every prospect you've unlocked. The day's talent and your nation's size make them better; the puck of the day shapes them.", 17, INK_DIM, true))
	else:
		var max_age := 20 if _team_group == "u20" else (18 if _team_group == "u18" else 99)
		for p in _pool:
			if p.sporting_nation() == _nation and int(p.age) <= max_age and (_team_group != "senior" or int(p.age) >= 17):
				players.append(p)
		players.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
		players = players.slice(0, mini(25, players.size()))
		_body.add_child(_label("The best %d eligible players. National teams pick themselves before every tournament." % players.size(), 17, INK_DIM, true))
	if players.is_empty():
		_body.add_child(_label("Nobody yet.", 18, INK_DIM))
	for p in players.slice(0, mini(40, players.size())):
		var b := _row_button("%s   %s · %d · %d\n%s" % [p.get_full_name(), String(p.position), int(p.age), int(round(float(p.current_ability))),
			String(p.current_team_name) if String(p.current_team_name) != "" else "No team"], 19)
		b.pressed.connect(_show_card.bind(p))
		_body.add_child(b)


func _on_team_group(g: String) -> void:
	if not _tap_ok():
		return
	_team_group = g
	_render_tab()


## This nation's 15-year-olds, best first.
func _class_players() -> Array:
	var kids: Array = []
	for p in _pool:
		if p.sporting_nation() == _nation and int(p.age) <= 15:
			kids.append(p)
	kids.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
	return kids


func _render_world() -> void:
	_body.add_child(_label("NEXT UP", 18, ACCENT))
	var seen := {}
	var y := int(_world.get("year", 2026))
	var m := int(_world.get("month", 1))
	var done := int(_ck.get("months_done", 0))
	for k in range(60):
		for t in WorldCycleSimulator.due_tournaments(_world, y, m):
			var id := String(t["id"])
			if seen.has(id):
				continue
			seen[id] = true
			var lab := _label("", 19, INK, true)
			_body.add_child(lab)
			_countdowns.append([lab, "%s %d" % [String(t["name"]), y], PuckEconomy.month_end_time(_ck, done + k)])
		m += 1
		if m > 12:
			m = 1
			y += 1
	_body.add_child(_label("YOUR NATION", 18, ACCENT))
	_body.add_child(_label("#%d in the world" % _countries.get_current_rank(_nation), 22, INK))
	# The nation's birth curve and how rinks and leagues have moved it.
	var prof: Dictionary = _population.get_country_profile(_nation)
	var shift := _cycle.curve_shift(_countries, _nation)
	var mean := PlayerTuning.birth_mean(float(prof["hockey_strength"]), float(prof["hockey_interest"])) + float(shift["mean"])
	var spread := maxf(1.0, PlayerTuning.birth_sd(float(prof["hockey_strength"])) + float(shift["sd"]))
	_body.add_child(_label("New players: average %.0f, spread %.0f   ·   rinks %+.1f, leagues %+.1f since the start" % [mean, spread,
		PlayerTuning.RINK_MEAN_PER_DOUBLING * float(shift["doublings"]), PlayerTuning.LEAGUE_MEAN_EACH * float(shift["leagues"])], 17, INK_DIM, true))
	for tid in [["worlds", "Worlds"], ["wjc", "World Juniors"], ["u18_worlds", "U18 Worlds"]]:
		var div := InternationalDivisions.division_of(_world, String(tid[0]), _nation)
		_body.add_child(_label("%s:  %s" % [String(tid[1]), TournamentDatabase.division_name(String(tid[0]), div) if div != "" else "Not placed yet"], 18, INK_DIM, true))
	_body.add_child(_label("WORLD RANKING", 18, ACCENT))
	var shown := 0
	for n in _countries.list_countries_by_current_rank():
		shown += 1
		if shown > 20:
			break
		var nation := String(n)
		_body.add_child(_label("%d.  %s" % [shown, nation], 19, ACCENT if nation == _nation else INK))
	_refresh_live()


func _render_news() -> void:
	var feed: Array = _ck.get("feed", [])
	if feed.is_empty():
		_body.add_child(_label("Nothing yet. Results, new classes and golden pucks show up here.", 18, INK_DIM, true))
	for i in range(feed.size() - 1, maxi(-1, feed.size() - 61), -1):
		var e: Dictionary = feed[i]
		var when := String(e.get("when", ""))
		_body.add_child(_label(("%s   %s" % [when, String(e.get("text", ""))]) if when != "" else String(e.get("text", "")), 18, INK, true))


func _render_menu() -> void:
	var stats := "Clicks: %s   ·   Earned: %s\nNation size: level %.1f (bigger, slightly better classes)\nBuild %s" % [
		PuckEconomy.number_text(float(_ck.get("clicks", 0))), PuckEconomy.money_text(float(_ck.get("earned", 0.0))),
		PuckEconomy.nation_level(_ck), BuildInfo.label()]
	_body.add_child(_label(stats, 18, INK_DIM, true))
	var save := _button("Save now", _on_save_now, 20)
	save.custom_minimum_size = Vector2(0, 70)
	_body.add_child(save)
	var fast := _button("Testing clock: %s" % ("ON (a month a minute)" if bool(_ck.get("fast", false)) else "off (2 hours a month)"), _on_toggle_fast, 18)
	fast.custom_minimum_size = Vector2(0, 70)
	_body.add_child(fast)
	var quit := _button("New game / main menu", _quit_to_menu, 20)
	quit.custom_minimum_size = Vector2(0, 70)
	_body.add_child(quit)
	# Every save, most recent first: tap one to switch to it (this one is saved first).
	_body.add_child(_label("SAVES", 18, ACCENT))
	for sv in _saves.list_save_files():
		var entry: Dictionary = sv
		var path := String(entry.get("path", ""))
		var current := path == _save_path
		var year := int(entry.get("year", 0))
		var b := _row_button("%s%s\n%s" % [String(entry.get("save_name", "Career")), "   (playing now)" if current else "",
			("Year %d" % year) if year > 0 else "Older save"], 18)
		b.custom_minimum_size = Vector2(0, 70)
		b.disabled = current
		if not current:
			b.pressed.connect(_on_load_other.bind(path))
		_body.add_child(b)
	_body.add_child(_label("PAST CLASSES", 18, ACCENT))
	var classes: Array = _ck.get("classes", [])
	if classes.is_empty():
		_body.add_child(_label("Your first class arrives when the year turns.", 18, INK_DIM, true))
	for i in range(classes.size() - 1, -1, -1):
		var c: Dictionary = classes[i]
		_body.add_child(_label("%d:  %s puck   ·   %d players   ·   +%.1f quality   ·   %s talent" % [int(c.get("year", 0)), String(c.get("ideal", "")),
			int(c.get("size", 0)), float(c.get("bonus", 0.0)), PuckEconomy.number_text(float(c.get("talent", 0)))], 17, INK, true))
	_body.add_child(_label("2 real hours are a game month and a real day is a game year. Every night at 7 p.m. the year turns: U18 Worlds, World Juniors, Worlds (and the Olympics every 4th year) all play at once and your new class arrives. The world keeps playing while the app is closed and catches up when you come back.", 16, INK_DIM, true))


func _on_toggle_fast() -> void:
	PuckEconomy.set_fast(_ck, not bool(_ck.get("fast", false)), _now())
	_render_tab()


func _on_save_now() -> void:
	_save_full()
	_show_toast("Saved.")


func _quit_to_menu() -> void:
	if not _world.is_empty() and not _simming:
		_save_full()
	# Show the menu (otherwise it would open this save again).
	AppState.stay_on_menu = true
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


## Saves this career and opens another one.
func _on_load_other(path: String) -> void:
	if not _tap_ok():
		return
	if _simming:
		return
	_save_full()
	AppState.begin_load_game(path)
	get_tree().change_scene_to_file(GAME_SCENE)


# ======================================================================= recruits and the lineup

func _process_recruit(delta: float) -> void:
	if _recruit.visible:
		_recruit_left -= delta
		_recruit.modulate.a = clampf(_recruit_left, 0.0, 1.0)
		if _recruit_left <= 0.0:
			_recruit.visible = false
			_recruit_player = null
		return
	_recruit_wait -= delta
	_prospect_wait -= delta
	if _card_view.visible:
		return
	if _prospect_wait <= 0.0:
		_prospect_wait = _rng.randf_range(0.6, 1.4) * PuckEconomy.PROSPECT_WAIT / PuckEconomy.prospect_rate(_ck)
		var tier := PuckEconomy.roll_prospect_tier(_ck, _rng)
		var kid = _make_prospect(tier)
		if kid != null:
			_show_popup(kid, "prospect", tier)
		return
	if _recruit_wait > 0.0:
		return
	_recruit_wait = _rng.randf_range(PuckEconomy.RECRUIT_MIN_WAIT, PuckEconomy.RECRUIT_MAX_WAIT)
	var p = _pick_recruit()
	if p == null:
		return
	_show_popup(p, "recruit", 0)


const TIER_COLORS := [Color(0.72, 0.76, 0.80), Color(0.52, 0.86, 0.58), Color(0.45, 0.70, 1.0), Color(1.0, 0.85, 0.35)]


func _show_popup(p, kind: String, tier: int) -> void:
	_pop_kind = kind
	_pop_tier = tier
	var frame: Color = TIER_COLORS[tier] if kind == "prospect" else ACCENT
	_recruit.add_theme_stylebox_override("normal", _style(PANEL, frame, 4 if tier >= 2 else 3, 12, 6))
	_recruit.add_theme_stylebox_override("hover", _style(PANEL, frame, 4 if tier >= 2 else 3, 12, 6))
	_recruit_tag.text = ("%s PROSPECT!" % String(PuckEconomy.PROSPECT_TIERS[tier]).to_upper()) if kind == "prospect" else "RECRUIT!"
	_recruit_tag.add_theme_color_override("font_color", frame)
	_recruit_player = p
	_recruit_portrait.texture = p.get_portrait()
	_recruit_name.text = p.get_full_name()
	_recruit_info.text = "%s · %d · %d" % [String(p.position), int(p.age), int(round(float(p.current_ability)))]
	var area := _puck.get_global_rect()
	_recruit.position = Vector2(_rng.randf_range(area.position.x + 6.0, maxf(area.position.x + 10.0, area.end.x - 200.0)),
		_rng.randf_range(area.position.y + 6.0, maxf(area.position.y + 10.0, area.end.y - 280.0)))
	_recruit_left = PuckEconomy.PROSPECT_LIFE if kind == "prospect" else PuckEconomy.RECRUIT_LIFE
	_recruit.modulate.a = 1.0
	_recruit.visible = true


## A 15-year-old from your nation, built like the 7 p.m. class: rarity sets his base roll,
## then the usual teenager scaling, your nation's bonuses, today's talent and his hometown.
## He only joins your nation if you tap him.
func _make_prospect(tier: int):
	if _pool.is_empty() or _nation == "":
		return null
	var infra: Dictionary = _cycle.infrastructure(_countries, _nation)
	if _alumni.is_empty():
		_alumni = HockeyTowns.alumni(_pool)
	var towns: Array = []
	if not infra.is_empty():
		towns = HockeyTowns.intake_weights(infra, _world.get("venues", {}), _nation, _alumni.get(_nation, {}))
	var town: Dictionary = HockeyTowns.pick(towns, _rng, tier >= 2) if not towns.is_empty() else {}
	var shift := _cycle.curve_shift(_countries, _nation)
	var bonus := PuckEconomy.intake_quality(_ck) + float(town.get("bonus", 0.0))
	var quality := clampi(int(round(PlayerTuning.intake_quality(PuckEconomy.prospect_roll(tier, _rng) + float(shift["mean"])) + bonus)), 1, 100)
	var p = _population._player_generator.generate_player_for_position_quality(_nation, _population._roll_country_position(), 15, quality)
	if not town.is_empty():
		p.set_hometown(String(town["city"]))
	_program.shape_newgen(p, PuckEconomy.puck_of_day(_now()))
	return p


func _new_player_id() -> int:
	if _next_id < 0:
		var top := 0
		for p in _pool:
			top = maxi(top, int(p.id))
		_next_id = top + 1
	_next_id += 1
	return _next_id - 1


func _on_prospect(p) -> void:
	p.id = _new_player_id()
	_pool.append(p)
	_by_id[int(p.id)] = p
	_world_dirty = true
	var placed := _collect(p)
	_ck["prospects_today"] = int(_ck.get("prospects_today", 0)) + 1
	_ck["prospects_total"] = int(_ck.get("prospects_total", 0)) + 1
	var rarity := String(PuckEconomy.PROSPECT_TIERS[_pop_tier])
	var text := "%s prospect unlocked: %s (%s, %d)%s!%s" % [rarity, p.get_full_name(), String(p.position), int(round(float(p.current_ability))),
		(" from " + String(p.hometown)) if String(p.hometown) != "" else "", placed]
	PuckEconomy.add_feed(_ck, _when(), text)
	_show_toast(text)
	# Top and Elite kids get the full card reveal.
	if _pop_tier >= 2:
		_show_card(p)
	elif _tab == "team":
		_render_tab()


## Mostly ordinary players, sometimes good ones, now and then a star.
func _pick_recruit():
	if _pool.is_empty():
		return null
	if _top_cache.is_empty():
		# Your own nation's players only: it's your national pool.
		for p in _pool:
			if int(p.age) >= 15 and p.sporting_nation() == _nation:
				_top_cache.append(p)
		_top_cache.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
	if _top_cache.is_empty():
		return null
	var owned := {}
	for id in _ck.get("collection", []):
		owned[int(id)] = true
	for _attempt in range(20):
		var roll := _rng.randf()
		var p = null
		if roll < 0.05:
			p = _top_cache[_rng.randi_range(0, mini(25, _top_cache.size()) - 1)]
		elif roll < 0.30:
			p = _top_cache[_rng.randi_range(0, maxi(1, _top_cache.size() / 4) - 1)]
		else:
			var a = _top_cache[_rng.randi_range(0, _top_cache.size() - 1)]
			var b = _top_cache[_rng.randi_range(0, _top_cache.size() - 1)]
			p = a if float(a.current_ability) < float(b.current_ability) else b
		if not owned.has(int(p.id)):
			return p
	return null


func _on_recruit() -> void:
	var p = _recruit_player
	_recruit.visible = false
	_recruit_player = null
	if p == null:
		return
	if _pop_kind == "prospect":
		_on_prospect(p)
		return
	var text := "Recruited %s (%s, %d, %s)!" % [p.get_full_name(), String(p.position), int(round(float(p.current_ability))),
		String(p.current_team_name) if String(p.current_team_name) != "" else "no team"]
	text += _collect(p)
	PuckEconomy.add_feed(_ck, _when(), text)
	_show_toast(text)
	if _tab == "squad":
		_render_tab()


## Adds a player to your collection and drops him into the youngest lineup he's eligible
## for that has an open spot in his position. Returns a note for the news ("He takes ...").
func _collect(p) -> String:
	var collection: Array = _ck.get("collection", [])
	if not collection.has(int(p.id)):
		collection.append(int(p.id))
	_ck["collection"] = collection
	_by_id[int(p.id)] = p
	var note := ""
	for g in SQUADS:
		var group := String(g[0])
		if not _eligible(p, group):
			continue
		var ids := _lineup_ids(group)
		var placed := false
		for i in range(ids.size()):
			if int(ids[i]) < 0 and String(PuckEconomy.SLOTS[i]) == String(p.position):
				ids[i] = int(p.id)
				_set_lineup(group, ids)
				note = "  He takes %s %s." % [String(g[1]), String(PuckEconomy.SLOT_NAMES[i])]
				placed = true
				break
		if placed:
			break
	_refresh_squad()
	return note


func _lookup(id: int):
	if _by_id.is_empty():
		for p in _pool:
			_by_id[int(p.id)] = p
	return _by_id.get(id, null)


## Can this player play for that lineup (your nation, young enough)?
func _eligible(p, group: String) -> bool:
	if p == null or p.sporting_nation() != _nation:
		return false
	for g in SQUADS:
		if String(g[0]) == group:
			return int(p.age) <= int(g[2])
	return false


## A lineup as 20 player ids (-1 = empty). Lineups live in clicker["lineups"][group].
func _lineup_ids(group: String) -> Array:
	var all: Dictionary = _ck.get("lineups", {})
	if all.is_empty() and _ck.has("lineup"):
		# Lineups from before U16/U18/U20 became the senior lineup.
		all = {"senior": _ck["lineup"]}
		_ck["lineups"] = all
		_ck.erase("lineup")
	var ids: Array = (all.get(group, []) as Array).duplicate()
	ids.resize(PuckEconomy.SLOTS.size())
	for i in range(ids.size()):
		ids[i] = -1 if ids[i] == null else int(ids[i])
	return ids


func _set_lineup(group: String, ids: Array) -> void:
	var all: Dictionary = _ck.get("lineups", {})
	all[group] = ids
	_ck["lineups"] = all


## The lineup's players (null for empty slots and players who aged out or left).
func _lineup_players(group: String) -> Array:
	var out: Array = []
	for id in _lineup_ids(group):
		var p = _lookup(int(id)) if int(id) >= 0 else null
		out.append(p if _eligible(p, group) else null)
	return out


## Works out the income bonus: the senior lineup's in full, the junior lineups' partly.
func _refresh_squad() -> void:
	if _ck.is_empty():
		return
	var total := 1.0
	var mults := {}
	for g in SQUADS:
		var group := String(g[0])
		var m := float(PuckEconomy.squad_strength(_lineup_players(group))["mult"])
		mults[group] = m
		total *= 1.0 + float(g[3]) * (m - 1.0)
	_ck["squad_mults"] = mults
	_ck["squad_mult"] = total


## Your collected players, eligible for `group` if one is given.
func _collected_players(group: String = "") -> Array:
	var out: Array = []
	for id in _ck.get("collection", []):
		var p = _lookup(int(id))
		if p == null or p.sporting_nation() != _nation:
			continue
		if group != "" and not _eligible(p, group):
			continue
		out.append(p)
	return out


func _squad_name(group: String) -> String:
	for g in SQUADS:
		if String(g[0]) == group:
			return String(g[1])
	return group


func _render_squad() -> void:
	# U16 / U18 / U20 / Senior across the top.
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 4)
	for g in SQUADS:
		var gb := _button(String(g[1]), _on_squad_group.bind(String(g[0])), 18)
		gb.toggle_mode = true
		gb.button_pressed = _squad_group == String(g[0])
		gb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gb.custom_minimum_size = Vector2(0, 58)
		bar.add_child(gb)
	_body.add_child(bar)
	var group := _squad_group
	var collected := _collected_players(group)
	var strength := PuckEconomy.squad_strength(_lineup_players(group))
	_body.add_child(_label("%s lineup %.1f   ·   chemistry %d%%   ·   x%.2f   (all lineups x%.2f income)" % [_squad_name(group),
		float(strength["rating"]), int(round(float(strength["chemistry"]) * 100.0)), float(strength["mult"]), float(_ck.get("squad_mult", 1.0))], 18, INK, true))
	if _squad_slot >= 0:
		_render_slot_picker(collected)
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var auto := _button("Auto-fill best", _on_autofill, 18)
	auto.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	auto.custom_minimum_size = Vector2(0, 56)
	row.add_child(auto)
	var clear := _button("Clear", _on_clear_lineup, 18)
	clear.custom_minimum_size = Vector2(140, 56)
	row.add_child(clear)
	_body.add_child(row)
	# The lineup, EA NHL style: LW - C - RW, line under line, then the pairs and goalies.
	var width := _scroll.size.x if _scroll.size.x > 100.0 else get_viewport_rect().size.x
	var box := floorf((width - 20.0 - 16.0) / 3.0)
	var players := _lineup_players(group)
	var ids := _lineup_ids(group)
	for line in range(4):
		_body.add_child(_box_row([line * 3, line * 3 + 1, line * 3 + 2], players, ids, box))
	_body.add_child(_label("DEFENCE", 16, INK_DIM))
	for pair in range(3):
		_body.add_child(_box_row([12 + pair * 2, 13 + pair * 2], players, ids, box))
	_body.add_child(_label("GOALIES", 16, INK_DIM))
	_body.add_child(_box_row([18, 19], players, ids, box))
	_body.add_child(_label("%d of your players can play %s. Players pop up on the puck screen now and then: tap them before they skate off." % [collected.size(), _squad_name(group)], 16, INK_DIM, true))
	collected.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
	var in_lineup := _lineup_ids(group)
	for p in collected.slice(0, mini(80, collected.size())):
		# Condensed cards: tap or hold for the full card.
		var pr := PlayerRow.new()
		var where := in_lineup.find(int(p.id))
		pr.setup(p, "%s · Age %d · %d" % [String(p.position), int(p.age), int(round(float(p.current_ability)))],
			("in " + String(PuckEconomy.SLOT_NAMES[where])) if where >= 0 else "")
		pr.tapped.connect(_open_card)
		pr.held.connect(_open_card)
		_body.add_child(pr)


## A centred row of square player boxes for these slots.
func _box_row(slots: Array, players: Array, ids: Array, box: float) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 8)
	for sl in slots:
		hb.add_child(_player_box(int(sl), players[int(sl)], int(ids[int(sl)]) >= 0, box))
	return hb


## One square slot: the player's pixel portrait, "Z. HYMAN" and "LW | 84" (or + for empty).
func _player_box(slot: int, p, had_player: bool, box: float) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(box, box)
	var want := String(PuckEconomy.SLOTS[slot])
	var off_position: bool = p != null and String(p.position) != want
	var edge := ACCENT if off_position else LINE
	b.add_theme_stylebox_override("normal", _style(ROW, edge, 2, 6, 6))
	b.add_theme_stylebox_override("hover", _style(ROW.lightened(0.05), ACCENT, 2, 6, 6))
	b.add_theme_stylebox_override("pressed", _style(ROW.lightened(0.1), ACCENT, 2, 6, 6))
	b.pressed.connect(_on_pick_slot.bind(slot))
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	if p == null:
		var plus := _centered(_label("+", 64, INK_DIM))
		plus.size_flags_vertical = Control.SIZE_EXPAND_FILL
		plus.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		plus.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(plus)
		var slot_label := _centered(_label(want if not had_player else "%s (aged out)" % want, 18, INK_DIM))
		slot_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(slot_label)
		return b
	var face := TextureRect.new()
	face.texture = p.get_portrait()
	face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.size_flags_vertical = Control.SIZE_EXPAND_FILL
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(face)
	var short := ("%s. %s" % [String(p.first_name).left(1), String(p.last_name)]).to_upper()
	var nm := _centered(_label(short, 17, INK))
	nm.clip_text = true
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(nm)
	var info := _centered(_label("%s | %d" % [String(p.position), int(round(PuckEconomy.slot_rating(p, slot)))], 15, ACCENT if off_position else INK_DIM))
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(info)
	return b


func _on_squad_group(group: String) -> void:
	_squad_group = group
	_squad_slot = -1
	_render_tab()


## Picking for a slot: only your players who play that position, can play for this lineup and
## aren't in it already. Each is a condensed card (face, rating, team, badges): tap to put him
## in, press and hold to see his full card.
func _render_slot_picker(collected: Array) -> void:
	var slot := _squad_slot
	var want := String(PuckEconomy.SLOTS[slot])
	_body.add_child(_label("Pick a %s for %s %s" % [want, _squad_name(_squad_group), String(PuckEconomy.SLOT_NAMES[slot])], 22, ACCENT))
	_body.add_child(_label("Tap to pick · press and hold to see his card", 15, INK_DIM))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var back := _button("Back", _on_pick_slot.bind(-1), 18)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back.custom_minimum_size = Vector2(0, 60)
	row.add_child(back)
	var empty := _button("Leave empty", _on_assign.bind(slot, -1), 18)
	empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	empty.custom_minimum_size = Vector2(0, 60)
	row.add_child(empty)
	_body.add_child(row)
	var ids := _lineup_ids(_squad_group)
	# Who's there now.
	var current = _lookup(int(ids[slot])) if int(ids[slot]) >= 0 else null
	if _eligible(current, _squad_group):
		_body.add_child(_label("NOW IN THIS SPOT", 16, INK_DIM))
		var now_row := PlayerRow.new()
		now_row.setup(current, _row_detail(current, slot), "", ACCENT)
		now_row.held.connect(_open_card)
		_body.add_child(now_row)
	var ranked: Array = []
	for p in collected:
		if String(p.position) == want and not ids.has(int(p.id)):
			ranked.append(p)
	ranked.sort_custom(func(a, b) -> bool: return float(a.current_ability) > float(b.current_ability))
	_body.add_child(_label("AVAILABLE %sS (%d)" % [want, ranked.size()], 16, INK_DIM))
	if ranked.is_empty():
		_body.add_child(_label("No free %s %ss yet: recruit more from the puck screen, or use someone out of position below." % [_squad_name(_squad_group), want], 16, INK_DIM, true))
	for p in ranked:
		var pr := PlayerRow.new()
		pr.setup(p, _row_detail(p, slot))
		pr.tapped.connect(_on_row_pick.bind(slot))
		pr.held.connect(_open_card)
		_body.add_child(pr)
	# Out of position: other forwards for a forward spot, the other D side for a D spot.
	var others: Array = []
	var forwards := ["LW", "C", "RW"]
	var defence := ["LD", "RD"]
	for p in collected:
		var pos := String(p.position)
		if pos == want or ids.has(int(p.id)) or pos == "G" or want == "G":
			continue
		if (forwards.has(want) and forwards.has(pos)) or (defence.has(want) and defence.has(pos)):
			others.append(p)
	others.sort_custom(func(a, b) -> bool: return PuckEconomy.slot_rating(a, slot) > PuckEconomy.slot_rating(b, slot))
	if not others.is_empty():
		_body.add_child(_label("OUT OF POSITION (%d) · rated lower at %s" % [others.size(), want], 16, INK_DIM))
	for p in others:
		var pr := PlayerRow.new()
		pr.setup(p, "%s · Age %d · %d  →  %d at %s" % [String(p.position), int(p.age), int(round(float(p.current_ability))),
			int(round(PuckEconomy.slot_rating(p, slot))), want], "", Color(0.98, 0.66, 0.26))
		pr.tapped.connect(_on_row_pick.bind(slot))
		pr.held.connect(_open_card)
		_body.add_child(pr)
	# Already in another spot of this lineup: picking one swaps the two.
	var elsewhere: Array = []
	for p in collected:
		var where := ids.find(int(p.id))
		if where < 0 or where == slot:
			continue
		var pos := String(p.position)
		if pos == want or (want != "G" and pos != "G" and ((forwards.has(want) and forwards.has(pos)) or (defence.has(want) and defence.has(pos)))):
			elsewhere.append(p)
	elsewhere.sort_custom(func(a, b) -> bool: return PuckEconomy.slot_rating(a, slot) > PuckEconomy.slot_rating(b, slot))
	if not elsewhere.is_empty():
		_body.add_child(_label("IN ANOTHER SPOT (%d) · tap to swap" % elsewhere.size(), 16, INK_DIM))
	for p in elsewhere:
		var pr := PlayerRow.new()
		pr.setup(p, "%s · Age %d · %d  →  %d at %s" % [String(p.position), int(p.age), int(round(float(p.current_ability))),
			int(round(PuckEconomy.slot_rating(p, slot))), want], "now " + String(PuckEconomy.SLOT_NAMES[ids.find(int(p.id))]))
		pr.tapped.connect(_on_row_pick.bind(slot))
		pr.held.connect(_open_card)
		_body.add_child(pr)


func _row_detail(p, slot: int) -> String:
	return "%s · Age %d · %d" % [String(p.position), int(p.age), int(round(PuckEconomy.slot_rating(p, slot)))]


func _on_row_pick(p, slot: int) -> void:
	_assign(slot, int(p.id))


## The full card, without the tap-vs-swipe check (callers have done their own).
func _open_card(p) -> void:
	_card_view.show_player(p)
	_card_view.visible = true


func _on_pick_slot(slot: int) -> void:
	if not _tap_ok():
		return
	_squad_slot = slot
	_render_tab()
	_scroll.scroll_vertical = 0


## Puts a player in a slot; if he was in another slot, the two swap.
func _on_assign(slot: int, id: int) -> void:
	if not _tap_ok():
		return
	_assign(slot, id)


func _assign(slot: int, id: int) -> void:
	var ids := _lineup_ids(_squad_group)
	if id >= 0:
		var was := ids.find(id)
		if was >= 0:
			ids[was] = ids[slot]
	ids[slot] = id
	_set_lineup(_squad_group, ids)
	_squad_slot = -1
	_refresh_squad()
	_render_tab()


## Fills the lineup: first every spot with the best player of exactly that position, then the
## spots still open with the best fit out of position (never a skater in goal or a goalie out).
func _on_autofill() -> void:
	var ids: Array = []
	ids.resize(PuckEconomy.SLOTS.size())
	ids.fill(-1)
	var used := {}
	var collected := _collected_players(_squad_group)
	var order := [18, 19, 12, 13, 14, 15, 16, 17, 1, 4, 7, 10, 0, 2, 3, 5, 6, 8, 9, 11]
	for exact_pass in [true, false]:
		for slot in order:
			if int(ids[int(slot)]) >= 0:
				continue
			var want := String(PuckEconomy.SLOTS[int(slot)])
			var best = null
			var best_r := 0.0
			for p in collected:
				if used.has(int(p.id)):
					continue
				var pos := String(p.position)
				if (pos == "G") != (want == "G"):
					continue
				if exact_pass and pos != want:
					continue
				var r := PuckEconomy.slot_rating(p, int(slot))
				if r > best_r:
					best_r = r
					best = p
			if best != null:
				used[int(best.id)] = true
				ids[int(slot)] = int(best.id)
	_set_lineup(_squad_group, ids)
	_refresh_squad()
	_render_tab()


func _on_clear_lineup() -> void:
	_set_lineup(_squad_group, [])
	_refresh_squad()
	_render_tab()


# ======================================================================= saving

## The world (big) is saved after game months and from the menu; the clicker (small) every 20 s.
func _save_full() -> void:
	if _world.is_empty():
		return
	_ck["saved_at"] = _now()
	_world_dirty = false
	_saves.save_world(_save_path, _world, _pool, _countries, _save_name)
	_save_quick()


func _quick_path() -> String:
	return _save_path.get_basename() + ".clk"


func _save_quick() -> void:
	if _ck.is_empty() or _save_path == "":
		return
	_ck["saved_at"] = _now()
	# For the save list (read without opening the big save).
	_ck["save_name"] = _save_name
	_ck["year"] = int(_world.get("year", 2026))
	var f := FileAccess.open(_quick_path(), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_ck))


## Money, store and clicks from the quick save, if it's newer than the world save.
func _merge_quick_save() -> void:
	if not FileAccess.file_exists(_quick_path()):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(_quick_path()))
	if not parsed is Dictionary:
		return
	var quick: Dictionary = parsed
	if float(quick.get("saved_at", 0.0)) <= float(_ck.get("saved_at", 0.0)):
		return
	for key in ["money", "earned", "clicks", "talent", "buildings", "upgrades", "buffs", "last_tick", "fast", "fast_anchor",
			"seg_start", "seg_index", "seg_turn", "collection", "lineup", "lineups", "squad_mult", "squad_mults", "talent_until", "prospects_today", "prospects_total",
			"build_town"]:
		if quick.has(key):
			_ck[key] = quick[key]


# ======================================================================= bits

func _next_ticker() -> void:
	var feed: Array = _ck.get("feed", [])
	if not feed.is_empty() and _rng.randf() < 0.6:
		var e: Dictionary = feed[_rng.randi_range(maxi(0, feed.size() - 12), feed.size() - 1)]
		_ticker.text = String(e.get("text", ""))
	else:
		_ticker.text = String(FLAVOR[_rng.randi_range(0, FLAVOR.size() - 1)])


func _when() -> String:
	if _world.is_empty():
		return ""
	return "%s %d" % [MONTH_SHORT[int(_world.get("month", 1))], int(_world.get("year", 2026))]


func _show_toast(text: String) -> void:
	_toast.text = text
	_toast.visible = true
	_toast.modulate.a = 1.0
	_toast_left = 3.0


func _show_card(p) -> void:
	if not _tap_ok():
		return
	_card_view.show_player(p)
	_card_view.visible = true


func _set_loading(text: String, step: int, total: int, sub: float = -1.0) -> void:
	_loading.set_progress(float(step) / float(maxi(1, total)), text, sub)


## Lets the loading screen draw a frame if we've been busy for a while (keeps him skating).
func _breathe() -> bool:
	var now := Time.get_ticks_msec()
	if now - _yield_at < 60:
		return false
	_yield_at = now
	return true


func _row_button(text: String, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 80)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_stylebox_override("normal", _style(ROW, LINE, 1, 8, 10))
	b.add_theme_stylebox_override("hover", _style(ROW.lightened(0.05), ACCENT, 1, 8, 10))
	b.add_theme_stylebox_override("pressed", _style(ROW.lightened(0.1), ACCENT, 1, 8, 10))
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", INK)
	return b


func _label(text: String, font_size: int, color: Color, wrapped: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	if wrapped:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _centered(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _button(text: String, callback: Callable, font_size: int = 16) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_stylebox_override("normal", _style(ACCENT, ACCENT.lightened(0.2), 1, 10, 10))
	b.add_theme_stylebox_override("hover", _style(ACCENT.lightened(0.12), ACCENT.lightened(0.3), 1, 10, 10))
	b.add_theme_stylebox_override("pressed", _style(ACCENT.darkened(0.25), INK, 2, 10, 10))
	b.add_theme_stylebox_override("disabled", _style(LINE, LINE, 1, 10, 10))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(String(k), Color(0.08, 0.10, 0.15))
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
