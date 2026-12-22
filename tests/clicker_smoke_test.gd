extends Node
## Headless smoke test for Puck Clicker: starts a new career, plays 13 game months (through
## tournament night and a new class), saves, reloads and reports timings.
## Run: godot --headless --path . res://tests/clicker_smoke_test.tscn  (NATION env var picks the nation)

var _home: Control


func _ready() -> void:
	var nation := OS.get_environment("NATION")
	if nation == "":
		nation = "Nepal"
	var path := "user://saves/smoke_test.json"
	AppState.begin_new_game(path, "Smoke test", {"mode": "nation", "nation": nation})
	var t0 := Time.get_ticks_msec()
	_home = load("res://scenes/ui/game_home.tscn").instantiate()
	add_child(_home)
	while not _home._game_root.visible:
		await get_tree().process_frame
		if Time.get_ticks_msec() - t0 > 600000:
			print("FAIL: career never started")
			get_tree().quit(1)
			return
	print("career start: %.1f s, %d players, nation %s" % [(Time.get_ticks_msec() - t0) / 1000.0, _home._pool.size(), nation])
	var in_league := 0
	var mine := 0
	for p in _home._pool:
		if p.sporting_nation() == nation:
			mine += 1
			if String(p.current_league_id) != "":
				in_league += 1
	print("%s: %d players, %d in a league" % [nation, mine, in_league])
	for i in range(13):
		var m0 := Time.get_ticks_msec()
		var label := "%d/%d" % [int(_home._world.get("month", 1)), int(_home._world.get("year", 2026))]
		_home._play_one_month()
		print("month %s: %.2f s" % [label, (Time.get_ticks_msec() - m0) / 1000.0])
	for i in range(200):
		_home._on_puck_tapped(Vector2(360, 300))
	var s0 := Time.get_ticks_msec()
	_home._save_full()
	var size := FileAccess.get_file_as_bytes(path).size()
	print("save: %.2f s, %.1f MB" % [(Time.get_ticks_msec() - s0) / 1000.0, size / 1048576.0])
	var feed: Array = _home._ck.get("feed", [])
	for e in feed.slice(maxi(0, feed.size() - 8), feed.size()):
		print("  news: %s" % String((e as Dictionary).get("text", "")))
	# Collect players into the lineups and draw every squad page.
	var got := 0
	for p in _home._pool:
		if p.sporting_nation() == nation and got < 40:
			_home._collect(p)
			got += 1
	_home._on_tab("squad")
	for g in ["u16", "u18", "u20", "senior"]:
		_home._squad_group = g
		_home._on_autofill()
		await get_tree().process_frame
	print("squad: %d collected, income x%.2f, lineups %s" % [got, float(_home._ck.get("squad_mult", 1.0)), str(_home._ck.get("squad_mults", {}))])
	for tab in ["store", "squad", "team", "world", "news", "menu"]:
		_home._on_tab(tab)
		await get_tree().process_frame
	print("tabs rendered")
	# Load the save back in a fresh screen and play a month from it.
	_home._save_full()
	_home.queue_free()
	await get_tree().process_frame
	AppState.begin_load_game(path)
	var l0 := Time.get_ticks_msec()
	_home = load("res://scenes/ui/game_home.tscn").instantiate()
	add_child(_home)
	while not _home._game_root.visible:
		await get_tree().process_frame
		if Time.get_ticks_msec() - l0 > 300000:
			print("FAIL: save never loaded")
			get_tree().quit(1)
			return
	print("load: %.1f s, %d players" % [(Time.get_ticks_msec() - l0) / 1000.0, _home._pool.size()])
	_home._play_one_month()
	for tab in ["store", "squad", "team", "world", "news", "menu"]:
		_home._on_tab(tab)
		await get_tree().process_frame
	print("played a month after loading")
	print("PASS")
	get_tree().quit(0)
