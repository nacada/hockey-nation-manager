extends Control
## The main menu: a header with the crest and a two-column grid of big tiles, each opening
## its own page (new career modes, saves, history, roster packs, community, settings,
## patch notes). Everything is built in code.

const SaveGameManagerScript = preload("res://scripts/world/save_game_manager.gd")
const GAME_HOME_SCENE := "res://scenes/ui/game_home.tscn"
const MATCH_TEST_SCENE := "res://scenes/ui/match_test.tscn"
const REPO_URL := "https://github.com/nacada/hockey-nation-manager"

const BG := Color("0f1317")
const TILE := Color("22272d")
const TILE_LINE := Color(1, 1, 1, 0.07)
const HEADER := Color("173a5e")
const ACCENT := Color("e0943f")
const INK := Color("f2f3ee")
const INK_DIM := Color("a9b2b5")
const BAD := Color("eb8575")
const GOOD := Color("85d18f")
const TAP_SLOP := 18.0

const TIERS := [["Contender", "A medal favourite. Expectations are sky high."],
	["Established", "A Top Division nation. Stay up, then chase the quarter-finals."],
	["Climber", "Division I. One good spring from the Top Division."],
	["Underdog", "Divisions II and III. A small program with a long climb."],
	["Fledgling", "A federation at the bottom of the pyramid."],
	["Blank Slate", "No federation and barely any players."]]

var _save_manager: SaveGameManager = SaveGameManagerScript.new()
var _saves: Array[Dictionary] = []
var _page := "root"
var _history: Array = []
var _back: Button
var _crest: Control
var _header: PanelContainer
var _splash: Control
var _title: Label
var _body: VBoxContainer
var _scroll: ScrollContainer
var _message := ""
var _armed := ""
var _roster_choice := 0
var _community: Array = []
var _community_status := ""
var _community_query := ""
var _community_kind := "all"
var _community_list: VBoxContainer
var _http: HTTPRequest
var _download_name := ""
const CountryDatabaseScript = preload("res://scripts/world/country_database.gd")
var _countries = null
var _nation_rows: Array = []
var _roll_tier := -1
var _rolled: Dictionary = {}


func _ready() -> void:
	AppState.apply_settings()
	# With a save around, go straight back to the puck (the newest file, without opening them all).
	var files: Array = _save_manager.list_save_files()
	if not AppState.stay_on_menu and not files.is_empty():
		var bg := ColorRect.new()
		bg.color = BG
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(bg)
		AppState.begin_load_game(String(files[0]["path"]))
		get_tree().change_scene_to_file.call_deferred(GAME_HOME_SCENE)
		return
	AppState.stay_on_menu = false
	_saves = _save_manager.list_save_summaries()
	_saves.sort_custom(func(a, b) -> bool: return int(a.get("modified_unix", 0)) > int(b.get("modified_unix", 0)))
	_build()
	_show("splash")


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

	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", _box(HEADER, HEADER, 0, 0, 16))
	header.custom_minimum_size = Vector2(0, 150)
	root.add_child(header)
	_header = header
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	header.add_child(bar)
	_back = _flat_button("<", _on_back, 44)
	_back.custom_minimum_size = Vector2(90, 0)
	bar.add_child(_back)
	var left_pad := Control.new()
	left_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(left_pad)
	_crest = Crest.new()
	_crest.custom_minimum_size = Vector2(120, 120)
	bar.add_child(_crest)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 40)
	_title.add_theme_color_override("font_color", INK)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(_title)
	var right_pad := Control.new()
	right_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(right_pad)
	var version := Label.new()
	version.text = BuildInfo.label()
	version.add_theme_font_size_override("font_size", 22)
	version.add_theme_color_override("font_color", ACCENT)
	version.custom_minimum_size = Vector2(150, 0)
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	version.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(version)

	_scroll = ScrollContainer.new()
	TouchScroll.setup(_scroll)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = 12
	root.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 0)
	_scroll.add_child(_body)

	_http = HTTPRequest.new()
	_http.timeout = 15.0
	_http.request_completed.connect(_on_http_done)
	add_child(_http)


func _show(page: String, remember: bool = true) -> void:
	if remember and page != _page:
		_history.append(_page)
	_page = page
	_armed = ""
	for c in _body.get_children():
		c.queue_free()
	_back.visible = page != "splash"
	_header.visible = page != "splash"
	if _splash != null:
		_splash.visible = page == "splash"
	_crest.visible = page == "root"
	_title.visible = page != "root"
	_scroll.scroll_vertical = 0
	match page:
		"splash":
			_history.clear()
			_render_splash()
		"root":
			_render_root()
		"new":
			_render_new()
		"challenge":
			_render_challenge()
		"roll":
			_render_roll()
		"load":
			_render_load()
		"history":
			_render_history_mode()
		"roster":
			_render_roster()
		"export":
			_render_export()
		"community":
			_render_community()
		"settings":
			_render_settings()
		"feedback":
			_render_feedback()
		"notes":
			_render_notes()
	TouchScroll.pass_drags(_body)


func _on_back() -> void:
	var to := "splash" if _history.is_empty() else String(_history.pop_back())
	_show(to, false)


func _note() -> void:
	if _message != "":
		_body.add_child(_pad(_text(_message, 24, ACCENT, true)))
		_message = ""


# ======================================================================= root

## First screen (styled like a mobile game's title screen): the rink scene playing behind a
## big pixel logo, a big play button (New Game) and an icon bar along the bottom.
func _render_splash() -> void:
	if _splash == null:
		_build_splash()
	_splash.visible = true


func _build_splash() -> void:
	_splash = Control.new()
	_splash.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_splash)
	var rink := RinkScene.new()
	rink.set_anchors_preset(Control.PRESET_FULL_RECT)
	rink.ice_at = 0.18
	rink.feet_at = 0.66
	rink.skater_x = 0.30
	rink.pixel = 11.0
	_splash.add_child(rink)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 0)
	_splash.add_child(col)
	var version := _text(BuildInfo.label(), 22, Color(0.1, 0.12, 0.16))
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var vm := MarginContainer.new()
	vm.add_theme_constant_override("margin_right", 20)
	vm.add_theme_constant_override("margin_top", 14)
	vm.add_child(version)
	col.add_child(vm)
	# The logo: chunky letters with a thick black outline, tilted a little.
	var logo_space := Control.new()
	logo_space.custom_minimum_size = Vector2(0, 420)
	col.add_child(logo_space)
	var logo := VBoxContainer.new()
	logo.add_theme_constant_override("separation", -30)
	logo.rotation_degrees = -6.0
	logo_space.add_child(logo)
	for word in ["HOCKEY", "NATION"]:
		var l := Label.new()
		l.text = String(word)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 128)
		l.add_theme_color_override("font_color", Color(1, 1, 1))
		l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.07))
		l.add_theme_constant_override("outline_size", 40)
		l.add_theme_color_override("font_shadow_color", Color(0.05, 0.05, 0.07))
		l.add_theme_constant_override("shadow_offset_x", 10)
		l.add_theme_constant_override("shadow_offset_y", 12)
		l.add_theme_constant_override("shadow_outline_size", 40)
		logo.add_child(l)
	logo_space.resized.connect(func() -> void:
		logo.size = Vector2(logo_space.size.x, logo.get_combined_minimum_size().y)
		logo.position = Vector2(0, (logo_space.size.y - logo.size.y) * 0.5)
		logo.pivot_offset = logo.size * 0.5)
	var sub := _text("PUCK CLICKER", 34, ACCENT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.07))
	sub.add_theme_constant_override("outline_size", 14)
	col.add_child(sub)
	var grow := Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(grow)
	# The big yellow play button: New Game.
	var play_row := CenterContainer.new()
	col.add_child(play_row)
	var play := Button.new()
	play.custom_minimum_size = Vector2(320, 150)
	var yellow := Color(0.96, 0.74, 0.18)
	play.add_theme_stylebox_override("normal", _play_style(yellow))
	play.add_theme_stylebox_override("hover", _play_style(yellow.lightened(0.08)))
	play.add_theme_stylebox_override("pressed", _play_style(yellow.darkened(0.12)))
	play.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	play.pressed.connect(_start.bind({"mode": "standard"}))
	play_row.add_child(play)
	var tri := Control.new()
	tri.set_anchors_preset(Control.PRESET_FULL_RECT)
	tri.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tri.draw.connect(func() -> void:
		var c := tri.size * 0.5 + Vector2(0, -4)
		tri.draw_colored_polygon(PackedVector2Array([c + Vector2(-30, -42), c + Vector2(-30, 42), c + Vector2(44, 0)]), Color(1, 1, 1)))
	play.add_child(tri)
	var play_label := _text("NEW GAME", 24, Color(0.1, 0.12, 0.16))
	play_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(play_label)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 50)
	col.add_child(gap)
	# Icon bar: Saves, Rosters, Home (here), Random nation, More.
	var bar_bg := PanelContainer.new()
	bar_bg.add_theme_stylebox_override("panel", _box(Color(0.07, 0.08, 0.10), Color(0.07, 0.08, 0.10), 0, 0, 0))
	col.add_child(bar_bg)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 4)
	bar_bg.add_child(bar)
	for item in [["disk", "Saves", "load"], ["minor", "Rosters", "roster"], ["home", "Home", ""], ["dice", "Random", "roll"], ["gear", "More", "root"]]:
		var b := Button.new()
		var home := String(item[0]) == "home"
		b.icon = PuckArt.puck("gold", "logo") if home else PuckArt.icon(String(item[0]))
		b.expand_icon = true
		b.text = String(item[1])
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 150 if home else 130)
		b.add_theme_font_size_override("font_size", 18)
		b.add_theme_constant_override("icon_max_width", 72)
		var fill := Color(0.30, 0.66, 0.92) if home else Color(0.12, 0.13, 0.16)
		var edge := Color(0.95, 0.45, 0.45) if home else Color(0.12, 0.13, 0.16)
		b.add_theme_stylebox_override("normal", _box(fill, edge, 3 if home else 0, 0, 10))
		b.add_theme_stylebox_override("hover", _box(fill.lightened(0.08), edge, 3 if home else 0, 0, 10))
		b.add_theme_stylebox_override("pressed", _box(fill.darkened(0.15), edge, 3 if home else 0, 0, 10))
		b.add_theme_color_override("font_color", INK)
		if not home:
			b.pressed.connect(_show.bind(String(item[2])))
		bar.add_child(b)
	var bottom_pad := Control.new()
	bottom_pad.custom_minimum_size = Vector2(0, 30)
	col.add_child(bottom_pad)


func _play_style(fill: Color) -> StyleBoxFlat:
	var st := _box(fill, Color(1.0, 0.96, 0.85), 5, 14, 0)
	st.shadow_color = Color(0.55, 0.30, 0.05)
	st.shadow_size = 0
	st.shadow_offset = Vector2(0, 12)
	st.border_width_bottom = 14
	st.border_color = Color(0.80, 0.45, 0.10)
	return st


func _render_root() -> void:
	var latest := "Play your latest career" if _saves.is_empty() else "Continue %s" % String(_saves[0].get("save_name", ""))
	var tiles := [
		["New Career", "Click the puck, grow a hockey nation", _show.bind("new")],
		["Load Career", latest if not _saves.is_empty() else "No saved careers yet", _show.bind("load")],
		["History Mode", "Start a career in the past", _show.bind("history")],
		["Roster", "Create and share players and rosters", _show.bind("roster")],
		["Exhibition", "Watch a one-off game between two nations", _on_exhibition],
		["Patch Notes", "What's new in %s" % String(ProjectSettings.get_setting("application/config/version", "")), _show.bind("notes")],
		["Settings", "General settings", _show.bind("settings")],
		["Community", "Bugs, ideas and shared rosters", _show.bind("feedback")]]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for t in tiles:
		grid.add_child(_tile(String(t[0]), String(t[1]), t[2], 470.0, 56))
	_body.add_child(grid)


func _on_exhibition() -> void:
	get_tree().change_scene_to_file(MATCH_TEST_SCENE)


# ======================================================================= new career

func _render_new() -> void:
	_title.text = "New Career"
	_note()
	var packs := _roster_packs()
	var names: Array = ["Default world"]
	for p in packs:
		names.append(String(p["name"]))
	_roster_choice = clampi(_roster_choice, 0, names.size() - 1)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(_text("Roster:", 26, INK_DIM))
	var pick := _flat_button(String(names[_roster_choice]), _on_cycle_roster.bind(names.size()), 26)
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.add_theme_stylebox_override("normal", _box(TILE, ACCENT, 2, 10, 12))
	row.add_child(pick)
	_body.add_child(_pad(row))
	_body.add_child(_pad(_text("Packs from the Roster page add their players to the world. Tap to change.", 20, INK_DIM, true)))
	_body.add_child(_tile("Choose Your Nation", "Any of the 201 nations, from Canada to Tuvalu", _start.bind({"mode": "standard"}), 300.0, 48))
	_body.add_child(_tile("Random Nation", "Roll a nation from anywhere in the world, as many times as you like", _open_roll.bind(-1), 300.0, 48))
	_body.add_child(_tile("Challenge", "A random nation from the difficulty tier you choose", _show.bind("challenge"), 300.0, 48))


func _render_challenge() -> void:
	_title.text = "Challenge"
	for i in range(TIERS.size()):
		_body.add_child(_tile(String(TIERS[i][0]), String(TIERS[i][1]), _open_roll.bind(i), 240.0, 44))


## Random and Challenge: roll a nation, look at it, roll again until you like one.
func _open_roll(tier: int) -> void:
	_roll_tier = tier
	_rolled = {}
	_show("roll")


func _roll() -> void:
	if _countries == null:
		_countries = CountryDatabaseScript.new()
		_nation_rows = InternationalDivisions.nation_rows(_countries)
	var pool: Array = []
	for r in _nation_rows:
		if _roll_tier < 0 or int(r["level"]) == _roll_tier:
			if _rolled.is_empty() or String(r["nation"]) != String(_rolled["nation"]):
				pool.append(r)
	if not pool.is_empty():
		_rolled = pool[randi() % pool.size()]


func _render_roll() -> void:
	_title.text = "Random Nation" if _roll_tier < 0 else String(TIERS[_roll_tier][0])
	if _rolled.is_empty():
		_roll()
	if _rolled.is_empty():
		_body.add_child(_pad(_text("No nations to roll.", 26, INK_DIM, true)))
		return
	var r := _rolled
	var level := int(r["level"])
	var sub := "#%d in the world   ·   %s\n%s: %s" % [int(r["rank"]), String(r["division"]),
		String(TIERS[level][0]), String(TIERS[level][1])]
	_body.add_child(_tile(String(r["nation"]), sub, Callable(), 420.0, 64))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var again := _flat_button("Roll again", _on_roll_again, 30)
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	again.custom_minimum_size = Vector2(0, 110)
	row.add_child(again)
	var go := _flat_button("Start as %s" % String(r["nation"]), _start.bind({"mode": "nation", "nation": String(r["nation"])}), 30)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.custom_minimum_size = Vector2(0, 110)
	go.add_theme_stylebox_override("normal", _box(ACCENT.darkened(0.15), ACCENT, 2, 10, 12))
	go.clip_text = true
	row.add_child(go)
	_body.add_child(_pad(row))


func _on_roll_again() -> void:
	_roll()
	_show("roll", false)


func _on_cycle_roster(count: int) -> void:
	_roster_choice = (_roster_choice + 1) % maxi(1, count)
	_show("new", false)


func _roster_packs() -> Array:
	var out: Array = []
	for p in RosterPack.list_installed():
		if String(p["kind"]) == "roster":
			out.append(p)
	return out


func _start(options: Dictionary) -> void:
	var packs := _roster_packs()
	var opts := options.duplicate()
	opts["roster"] = String(packs[_roster_choice - 1]["path"]) if _roster_choice > 0 and _roster_choice - 1 < packs.size() else ""
	var stamp: Dictionary = Time.get_datetime_dict_from_system()
	var save_name := "Career %04d-%02d-%02d %02d:%02d" % [int(stamp["year"]), int(stamp["month"]), int(stamp["day"]), int(stamp["hour"]), int(stamp["minute"])]
	AppState.begin_new_game(_save_manager.create_new_save_path(), save_name, opts)
	get_tree().change_scene_to_file(GAME_HOME_SCENE)


# ======================================================================= load

func _render_load() -> void:
	_title.text = "Load Career"
	_note()
	if _saves.is_empty():
		_body.add_child(_pad(_text("No saved careers yet. Start one from New Career.", 26, INK_DIM, true)))
		return
	for i in range(_saves.size()):
		var s: Dictionary = _saves[i]
		var sub := "Year %d, %s   ·   %d months played\nSaved %s" % [int(s.get("year", 2026)),
			NationalProgram.MONTH_NAMES[clampi(int(s.get("month", 1)), 1, 12)], int(s.get("months_elapsed", 0)),
			String(s.get("updated_at_utc", "")).replace("T", " ").left(16)]
		var tile := _tile(String(s.get("save_name", "Career")), sub, _on_load.bind(String(s["path"])), 230.0, 40)
		_body.add_child(tile)
		var del := _flat_button("Tap again to delete" if _armed == String(s["path"]) else "Delete", _on_delete_save.bind(String(s["path"])), 22)
		del.add_theme_color_override("font_color", BAD)
		_body.add_child(_pad(del))
	var all := _flat_button("Tap again to delete all %d saves" % _saves.size() if _armed == "all" else "Delete all saves", _on_delete_save.bind("all"), 24)
	all.add_theme_color_override("font_color", BAD)
	_body.add_child(_pad(all))


func _on_load(path: String) -> void:
	AppState.begin_load_game(path)
	get_tree().change_scene_to_file(GAME_HOME_SCENE)


## Two taps: the first arms it.
func _on_delete_save(path: String) -> void:
	if _armed != path:
		_show("load", false)
		_armed = path
		_rerender_keep_armed()
		return
	var removed := 0
	for s in _saves:
		if path == "all" or String(s["path"]) == path:
			if DirAccess.remove_absolute(ProjectSettings.globalize_path(String(s["path"]))) == OK:
				removed += 1
			# The clicker's quick save next to it.
			var quick := String(s["path"]).get_basename() + ".clk"
			if FileAccess.file_exists(quick):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(quick))
	if path == "all" and FileAccess.file_exists("user://country_runtime_state.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://country_runtime_state.json"))
	_saves = _save_manager.list_save_summaries()
	_saves.sort_custom(func(a, b) -> bool: return int(a.get("modified_unix", 0)) > int(b.get("modified_unix", 0)))
	_message = "Deleted %d save%s." % [removed, "" if removed == 1 else "s"]
	_show("load", false)


func _rerender_keep_armed() -> void:
	var keep := _armed
	for c in _body.get_children():
		c.queue_free()
	_armed = keep
	_render_load()


# ======================================================================= history

func _render_history_mode() -> void:
	_title.text = "History Mode"
	_body.add_child(_pad(_text("Start in another era, with that era's nations, rankings and divisions. Only today's world exists so far; the eras below are planned.", 22, INK_DIM, true)))
	_body.add_child(_tile("2026-27: Today", "The current IIHF ranking and divisions", _start.bind({"mode": "standard"}), 240.0, 44))
	for era in [["2010: Vancouver", "Canada's golden goal era"], ["1998: Nagano", "The first Olympics with the best pros"],
			["1980: Lake Placid", "Amateurs, the Soviet machine and a miracle"], ["1972: Summit Series", "Cold war hockey, Canada vs the USSR"]]:
		var t := _tile(String(era[0]), "%s   ·   coming later" % String(era[1]), Callable(), 220.0, 40)
		t.modulate = Color(1, 1, 1, 0.45)
		_body.add_child(t)


# ======================================================================= roster packs

func _render_roster() -> void:
	_title.text = "Roster"
	_note()
	var actions := GridContainer.new()
	actions.columns = 2
	actions.add_theme_constant_override("h_separation", 16)
	actions.add_theme_constant_override("v_separation", 16)
	actions.add_child(_tile("Browse", "Search rosters and logos other players made", _show.bind("community"), 260.0, 40))
	actions.add_child(_tile("Paste a Pack", "Install a pack someone sent you (copy its text first)", _on_import_clipboard, 260.0, 40))
	actions.add_child(_tile("Share Mine", "Pack up the players you made or edited in a save", _show.bind("export"), 260.0, 40))
	actions.add_child(_tile("Make Players", "Create and edit players inside a career (Players > Create)", _show.bind("load"), 260.0, 40))
	_body.add_child(actions)
	_body.add_child(_pad(_text("Installed", 30, ACCENT)))
	var installed := RosterPack.list_installed()
	if installed.is_empty():
		_body.add_child(_pad(_text("Nothing yet. Browse the community or paste a pack.", 22, INK_DIM, true)))
	for p in installed:
		var sub := "%s%s   ·   %s" % [("by %s   ·   " % String(p["author"])) if String(p["author"]) != "" else "",
			"%d players" % int(p["players"]) if String(p["kind"]) == "roster" else "logos", String(p["description"])]
		_body.add_child(_tile(String(p["name"]), sub, Callable(), 200.0, 36))
		var remove := _flat_button("Tap again to remove" if _armed == String(p["path"]) else "Remove", _on_remove_pack.bind(String(p["path"])), 22)
		remove.add_theme_color_override("font_color", BAD)
		_body.add_child(_pad(remove))


func _on_remove_pack(path: String) -> void:
	if _armed != path:
		_show("roster", false)
		_armed = path
		for c in _body.get_children():
			c.queue_free()
		_render_roster()
		return
	RosterPack.remove(path)
	_message = "Removed."
	_show("roster", false)


func _on_import_clipboard() -> void:
	var why := RosterPack.install(DisplayServer.clipboard_get())
	_message = why if why != "" else "Installed! Pick it on the New Career page."
	_show("roster", false)


func _render_export() -> void:
	_title.text = "Share Mine"
	_body.add_child(_pad(_text("Pick a save: every player you created or edited in it goes into a pack. It's installed here and copied as text, so you can paste it to a friend (or send it in to the community list).", 22, INK_DIM, true)))
	for s in _saves:
		_body.add_child(_tile(String(s.get("save_name", "Career")), "Year %d, month %d" % [int(s.get("year", 2026)), int(s.get("month", 1))],
			_on_export.bind(String(s["path"]), String(s.get("save_name", "Career"))), 200.0, 36))


func _on_export(path: String, save_name: String) -> void:
	var payload := _save_manager.read_save_file(path)
	var pack := RosterPack.from_save(payload, "%s players" % save_name, "")
	if (pack["players"] as Array).is_empty():
		_message = "No created or edited players in that save yet."
		_show("roster", false)
		return
	var text := JSON.stringify(pack)
	DisplayServer.clipboard_set(text)
	RosterPack.install(text)
	_message = "Packed %d players, installed it and copied it. Paste it anywhere to share." % (pack["players"] as Array).size()
	_show("roster", false)


# ======================================================================= community

func _render_community() -> void:
	_title.text = "Browse"
	var search := LineEdit.new()
	search.placeholder_text = "Search rosters and logos"
	search.text = _community_query
	search.custom_minimum_size = Vector2(0, 80)
	search.add_theme_font_size_override("font_size", 28)
	search.text_changed.connect(_on_community_search)
	_body.add_child(_pad(search))
	var kinds := HBoxContainer.new()
	kinds.add_theme_constant_override("separation", 10)
	for k in [["all", "All"], ["roster", "Rosters"], ["logos", "Logos"]]:
		var b := _flat_button(String(k[1]), _on_community_kind.bind(String(k[0])), 26)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_stylebox_override("normal", _box(ACCENT if _community_kind == String(k[0]) else TILE, ACCENT, 2, 10, 10))
		kinds.add_child(b)
	_body.add_child(_pad(kinds))
	_community_list = VBoxContainer.new()
	_community_list.add_theme_constant_override("separation", 0)
	_body.add_child(_community_list)
	if _community.is_empty() and _community_status == "":
		_community_status = "Loading the community list..."
		_http.cancel_request()
		_download_name = ""
		_http.request(String(AppState.setting("community_url")))
	_render_community_list()


func _on_community_search(text: String) -> void:
	_community_query = text
	_render_community_list()


func _on_community_kind(kind: String) -> void:
	_community_kind = kind
	_show("community", false)


func _render_community_list() -> void:
	if _community_list == null or not is_instance_valid(_community_list):
		return
	for c in _community_list.get_children():
		c.queue_free()
	if _community_status != "":
		_community_list.add_child(_pad(_text(_community_status, 22, ACCENT, true)))
	var q := _community_query.strip_edges().to_lower()
	for entry in _community:
		var kind := String(entry.get("kind", "roster"))
		if _community_kind != "all" and kind != _community_kind:
			continue
		var hay := ("%s %s %s" % [String(entry.get("name", "")), String(entry.get("author", "")), String(entry.get("description", ""))]).to_lower()
		if q != "" and not hay.contains(q):
			continue
		var sub := "%s   ·   %s%s" % ["Roster" if kind == "roster" else "Logos", ("by %s   ·   " % String(entry["author"])) if String(entry.get("author", "")) != "" else "",
			String(entry.get("description", ""))]
		_community_list.add_child(_tile(String(entry.get("name", "Pack")), sub + "\nTap to download", _on_download.bind(entry), 220.0, 36))


func _on_download(entry: Dictionary) -> void:
	_http.cancel_request()
	_download_name = String(entry.get("name", "pack"))
	_community_status = "Downloading %s..." % _download_name
	_render_community_list()
	_http.request(String(entry.get("url", "")))


func _on_http_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var text := body.get_string_from_utf8()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_community_status = "Couldn't reach the community list (error %d). Check your connection, or the address in Settings (the repository has to be public)." % code \
			if _download_name == "" else "Couldn't download %s (error %d)." % [_download_name, code]
		_render_community_list()
		return
	if _download_name == "":
		var parsed = JSON.parse_string(text)
		_community = (parsed.get("packs", []) as Array) if parsed is Dictionary else []
		_community_status = "" if not _community.is_empty() else "The community list is empty so far."
	else:
		var why := RosterPack.install(text)
		_community_status = why if why != "" else "Installed %s. Pick it on the New Career page." % _download_name
		_download_name = ""
	_render_community_list()


# ======================================================================= settings, community, notes

func _render_settings() -> void:
	_title.text = "Settings"
	_note()
	_body.add_child(_pad(_text("Text and button size", 28, INK)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var ui_scale := float(AppState.setting("ui_scale"))
	var minus := _flat_button("-", _on_scale.bind(-0.1), 40)
	minus.custom_minimum_size = Vector2(110, 90)
	row.add_child(minus)
	var value := _text("%d%%" % int(round(ui_scale * 100.0)), 36, ACCENT)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(value)
	var plus := _flat_button("+", _on_scale.bind(0.1), 40)
	plus.custom_minimum_size = Vector2(110, 90)
	row.add_child(plus)
	_body.add_child(_pad(row))
	_body.add_child(_pad(_text("Community list address (an index.json of roster packs)", 28, INK, true)))
	var url := LineEdit.new()
	url.text = String(AppState.setting("community_url"))
	url.custom_minimum_size = Vector2(0, 80)
	url.add_theme_font_size_override("font_size", 20)
	_body.add_child(_pad(url))
	var save := _flat_button("Save address", _on_save_url.bind(url), 26)
	_body.add_child(_pad(save))
	var reset := _flat_button("Back to the default address", _on_reset_url, 22)
	_body.add_child(_pad(reset))


func _on_scale(step: float) -> void:
	AppState.settings["ui_scale"] = clampf(snappedf(float(AppState.setting("ui_scale")) + step, 0.1), 0.8, 1.4)
	AppState.save_settings()
	_show("settings", false)


func _on_save_url(edit: LineEdit) -> void:
	AppState.settings["community_url"] = edit.text.strip_edges()
	AppState.save_settings()
	_community = []
	_community_status = ""
	_message = "Saved."
	_show("settings", false)


func _on_reset_url() -> void:
	AppState.settings.erase("community_url")
	AppState.save_settings()
	_community = []
	_community_status = ""
	_message = "Back to the default."
	_show("settings", false)


func _render_feedback() -> void:
	_title.text = "Community"
	_body.add_child(_tile("Report a Bug", "Something broke? Tell us what happened", _open_url.bind(REPO_URL + "/issues/new"), 240.0, 44))
	_body.add_child(_tile("Ideas", "See what's planned and suggest more", _open_url.bind(REPO_URL + "/blob/main/ROADMAP.md"), 240.0, 44))
	_body.add_child(_tile("Shared Rosters", "The community pack list, and how to add yours", _open_url.bind(REPO_URL + "/tree/main/community"), 240.0, 44))
	_body.add_child(_tile("The Project", "Code, patch notes and every version", _open_url.bind(REPO_URL), 240.0, 44))


func _open_url(url: String) -> void:
	OS.shell_open(url)


func _render_notes() -> void:
	_title.text = "Patch Notes"
	var text := "No patch notes found."
	if FileAccess.file_exists("res://CHANGELOG.md"):
		text = FileAccess.get_file_as_string("res://CHANGELOG.md")
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.add_theme_font_size_override("normal_font_size", 22)
	label.add_theme_font_size_override("bold_font_size", 28)
	label.add_theme_color_override("default_color", INK)
	var lines: Array = []
	for line in text.split("\n"):
		var l := String(line)
		if l.begins_with("# "):
			continue
		if l.begins_with("## "):
			lines.append("\n[b][color=#%s]%s[/color][/b]" % [ACCENT.to_html(false), l.substr(3)])
		else:
			lines.append(l.replace("**", ""))
	label.text = "\n".join(PackedStringArray(lines))
	_body.add_child(_pad(label))


# ======================================================================= widgets

## A big menu tile: rink lines behind, title, accent bar, subtitle. Tapping it (not
## dragging) runs callback; an empty Callable makes it a plain card.
func _tile(title: String, subtitle: String, callback: Callable, height: float, title_size: int) -> Control:
	var tile := Tile.new()
	tile.callback = callback
	tile.custom_minimum_size = Vector2(0, height)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.add_theme_stylebox_override("panel", _box(TILE, TILE, 0, 0, 0))
	var lines := RinkLines.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(lines)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + String(side), 24)
	tile.add_child(margin)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.alignment = BoxContainer.ALIGNMENT_END
	stack.add_theme_constant_override("separation", 14)
	margin.add_child(stack)
	var t := _text(title, title_size, INK, true)
	t.add_theme_constant_override("outline_size", 2)
	t.add_theme_color_override("font_outline_color", INK)
	stack.add_child(t)
	var accent := ColorRect.new()
	accent.color = ACCENT
	accent.custom_minimum_size = Vector2(150, 16)
	accent.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(accent)
	if subtitle != "":
		stack.add_child(_text(subtitle, 26, INK, true))
	var outer := MarginContainer.new()
	outer.add_theme_constant_override("margin_bottom", 16)
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_child(tile)
	return outer


func _text(text: String, font_size: int, color: Color, wrapped: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrapped:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _pad(node: Control) -> Control:
	var m := MarginContainer.new()
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + String(side), 20)
	m.add_theme_constant_override("margin_bottom", 14)
	m.add_child(node)
	return m


func _flat_button(text: String, callback: Callable, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 76)
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_stylebox_override("normal", _box(TILE, TILE, 0, 10, 12))
	b.add_theme_stylebox_override("hover", _box(TILE.lightened(0.08), ACCENT, 1, 10, 12))
	b.add_theme_stylebox_override("pressed", _box(ACCENT.darkened(0.3), ACCENT, 1, 10, 12))
	b.pressed.connect(callback)
	return b


func _box(fill: Color, border: Color, width: int, radius: int, padding: int) -> StyleBoxFlat:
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


## A tile that reacts to a tap, not to a drag (so scrolling never opens anything).
class Tile extends PanelContainer:
	var callback: Callable
	var _down := Vector2.ZERO
	var _pressing := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _gui_input(event: InputEvent) -> void:
		if not callback.is_valid():
			return
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var e := event as InputEventMouseButton
			if e.pressed:
				_down = e.position
				_pressing = true
				modulate = Color(1.15, 1.15, 1.15)
			else:
				modulate = Color(1, 1, 1)
				if _pressing and e.position.distance_to(_down) < 18.0:
					_pressing = false
					callback.call()
				_pressing = false
		elif event is InputEventMouseMotion and _pressing and (event as InputEventMouseMotion).position.distance_to(_down) >= 18.0:
			_pressing = false
			modulate = Color(1, 1, 1)


## Faint rink markings behind a tile: a faceoff circle, a dot and a few lines.
class RinkLines extends Control:
	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		var c := Color(1, 1, 1, 0.06)
		var w := size.x
		var h := size.y
		var r := minf(w, h) * 0.32
		var center := Vector2(w * 0.62, h * 0.55)
		draw_arc(center, r, 0.0, TAU, 64, c, 4.0)
		draw_circle(center, 10.0, c)
		draw_line(Vector2(0, h * 0.22), Vector2(w, h * 0.22), c, 4.0)
		draw_line(Vector2(w * 0.25, 0), Vector2(w * 0.38, h * 0.22), c, 3.0)
		draw_line(center + Vector2(-r * 0.25, -r * 0.12), center + Vector2(-r * 0.6, -r * 0.12), c, 3.0)
		draw_line(center + Vector2(r * 0.25, r * 0.12), center + Vector2(r * 0.6, r * 0.12), c, 3.0)


## Our crest: a shield in navy and orange with HNM on it.
class Crest extends Control:
	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var shield := PackedVector2Array([Vector2(w * 0.1, h * 0.12), Vector2(w * 0.5, 0), Vector2(w * 0.9, h * 0.12),
			Vector2(w * 0.86, h * 0.62), Vector2(w * 0.5, h), Vector2(w * 0.14, h * 0.62)])
		draw_colored_polygon(shield, Color("e0943f"))
		var inner := PackedVector2Array()
		var mid := Vector2(w * 0.5, h * 0.5)
		for pt in shield:
			inner.append(mid + (pt - mid) * 0.84)
		draw_colored_polygon(inner, Color("10263f"))
		var font := ThemeDB.fallback_font
		var fs := int(h * 0.3)
		var text_size := font.get_string_size("HNM", HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(font, Vector2((w - text_size.x) * 0.5, h * 0.55), "HNM", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("f2f3ee"))
		draw_line(Vector2(w * 0.28, h * 0.66), Vector2(w * 0.72, h * 0.66), Color("e0943f"), 4.0)
