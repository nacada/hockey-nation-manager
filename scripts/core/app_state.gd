extends Node
## Passes requests from the main menu to the game screen, and keeps the player's settings
## (user://settings.json).

const MODE_NEW_GAME := "new_game"
const MODE_LOAD_SAVE := "load_save"
const SETTINGS_PATH := "user://settings.json"
const DEFAULT_SETTINGS := {
	# 1.0 = normal; bigger makes everything larger.
	"ui_scale": 1.0,
	# Where "Browse community" looks for rosters and logos (an index.json).
	"community_url": "https://raw.githubusercontent.com/nacada/hockey-nation-manager/main/community/index.json",
}

var active_save_path: String = ""
var active_save_name: String = ""
var pending_boot_mode: String = ""
## New careers: {"mode": "standard" | "random" | "challenge", "tier": 0-5, "roster": path or ""}.
var new_game_options: Dictionary = {}
var settings: Dictionary = {}
## The game opens straight into your most recent save; set this to show the menu instead
## (when you choose New game or the menu from inside a career).
var stay_on_menu := false


func _ready() -> void:
	load_settings()


func begin_new_game(save_path: String, save_name: String = "New Game", options: Dictionary = {}) -> void:
	active_save_path = save_path
	active_save_name = save_name
	pending_boot_mode = MODE_NEW_GAME
	new_game_options = options.duplicate(true)

func begin_load_game(save_path: String) -> void:
	active_save_path = save_path
	active_save_name = ""
	pending_boot_mode = MODE_LOAD_SAVE
	new_game_options = {}

func consume_boot_request() -> Dictionary:
	var payload: Dictionary = {
		"save_path": active_save_path,
		"save_name": active_save_name,
		"mode": pending_boot_mode,
		"options": new_game_options.duplicate(true)
	}
	pending_boot_mode = ""
	new_game_options = {}
	return payload


# ----------------------------------------------------------------- settings

func load_settings() -> void:
	settings = DEFAULT_SETTINGS.duplicate(true)
	if FileAccess.file_exists(SETTINGS_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
		if parsed is Dictionary:
			for k in parsed.keys():
				settings[k] = parsed[k]
	apply_settings()


func save_settings() -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(settings, "\t"))
	apply_settings()


func setting(key: String):
	return settings.get(key, DEFAULT_SETTINGS.get(key))


func apply_settings() -> void:
	if get_tree() != null and get_tree().root != null:
		get_tree().root.content_scale_factor = clampf(float(setting("ui_scale")), 0.8, 1.4)
