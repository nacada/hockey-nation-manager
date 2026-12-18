extends Node

const MODE_NEW_GAME := "new_game"
const MODE_LOAD_SAVE := "load_save"

var active_save_path: String = ""
var active_save_name: String = ""
var pending_boot_mode: String = ""

func begin_new_game(save_path: String, save_name: String = "New Game") -> void:
	active_save_path = save_path
	active_save_name = save_name
	pending_boot_mode = MODE_NEW_GAME

func begin_load_game(save_path: String) -> void:
	active_save_path = save_path
	active_save_name = ""
	pending_boot_mode = MODE_LOAD_SAVE

func consume_boot_request() -> Dictionary:
	var payload: Dictionary = {
		"save_path": active_save_path,
		"save_name": active_save_name,
		"mode": pending_boot_mode
	}
	pending_boot_mode = ""
	return payload
