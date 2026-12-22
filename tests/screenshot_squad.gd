extends Node
## Renders the Squad tab of a quick career to tests/out/squad.png (needs a display, e.g. xvfb-run).
## Run: xvfb-run -s "-screen 0 720x1280x24" godot --path . --rendering-driver opengl3 res://tests/screenshot_squad.tscn

var _home: Control


func _ready() -> void:
	get_window().size = Vector2i(720, 1280)
	var nation := OS.get_environment("NATION")
	if nation == "":
		nation = "Canada"
	AppState.begin_new_game("user://saves/shot_test.json", "Shot", {"mode": "nation", "nation": nation})
	_home = load("res://scenes/ui/game_home.tscn").instantiate()
	add_child(_home)
	while not _home._game_root.visible:
		await get_tree().process_frame
	var got := 0
	for p in _home._pool:
		if p.sporting_nation() == nation and got < (int(OS.get_environment("COUNT")) if OS.get_environment("COUNT") != "" else 90):
			_home._collect(p)
			got += 1
	var page := OS.get_environment("PAGE")
	_home._on_tab("squad" if page == "" else page)
	_home._squad_group = "senior"
	_home._on_autofill()
	if OS.get_environment("SLOT") != "":
		_home._squad_slot = int(OS.get_environment("SLOT"))
		_home._render_tab()
	if OS.get_environment("CARD") != "":
		var best = null
		for p in _home._collected_players():
			if best == null or p.badge_levels.size() > best.badge_levels.size():
				best = p
		_home._open_card(best)
	for i in range(10):
		await get_tree().process_frame
	var scroll := int(OS.get_environment("SCROLL")) if OS.get_environment("SCROLL") != "" else 0
	_home._scroll.scroll_vertical = scroll
	for i in range(5):
		await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/out"))
	get_viewport().get_texture().get_image().save_png("res://tests/out/shot.png")
	print("saved")
	get_tree().quit(0)
