extends Control

const SaveGameManagerScript = preload("res://scripts/world/save_game_manager.gd")
const DEBUG_HUB_SCENE := "res://scenes/debug/debug_hub.tscn"
const GAME_HOME_SCENE := "res://scenes/ui/game_home.tscn"
const MATCH_TEST_SCENE := "res://scenes/ui/match_test.tscn"

@onready var _continue_button: Button = %ContinueButton
@onready var _save_list: ItemList = %SaveList
@onready var _save_detail: RichTextLabel = %SaveDetail
@onready var _status_label: Label = %StatusLabel
@onready var _load_button: Button = %LoadButton

var _save_manager: SaveGameManager = SaveGameManagerScript.new()
var _save_summaries: Array[Dictionary] = []
var _delete_button: Button
var _delete_armed := false

func _ready() -> void:
	_apply_theme()
	_delete_button = Button.new()
	_delete_button.text = "Delete all saves"
	_delete_button.pressed.connect(_on_delete_saves_pressed)
	_load_button.get_parent().add_child(_delete_button)
	var build := Label.new()
	build.text = "Build %s" % String(ProjectSettings.get_setting("application/config/version", "?"))
	_load_button.get_parent().add_child(build)
	_refresh_saves()

func _apply_theme() -> void:
	var ui_theme: Theme = Theme.new()

	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color("13202b")
	panel_style.border_color = Color("c4d7cf")
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(14)
	panel_style.content_margin_left = 14
	panel_style.content_margin_top = 14
	panel_style.content_margin_right = 14
	panel_style.content_margin_bottom = 14

	var button_normal: StyleBoxFlat = StyleBoxFlat.new()
	button_normal.bg_color = Color("d98f3d")
	button_normal.border_color = Color("f1d4a6")
	button_normal.set_border_width_all(1)
	button_normal.set_corner_radius_all(10)
	button_normal.content_margin_left = 12
	button_normal.content_margin_top = 8
	button_normal.content_margin_right = 12
	button_normal.content_margin_bottom = 8

	var button_hover: StyleBoxFlat = button_normal.duplicate()
	button_hover.bg_color = Color("e8a75c")

	var button_pressed: StyleBoxFlat = button_normal.duplicate()
	button_pressed.bg_color = Color("b7732d")

	ui_theme.set_stylebox("panel", "PanelContainer", panel_style)
	ui_theme.set_stylebox("normal", "Button", button_normal)
	ui_theme.set_stylebox("hover", "Button", button_hover)
	ui_theme.set_stylebox("pressed", "Button", button_pressed)
	ui_theme.set_color("font_color", "Button", Color("14212f"))
	ui_theme.set_color("font_hover_color", "Button", Color("14212f"))
	ui_theme.set_color("font_pressed_color", "Button", Color("14212f"))
	ui_theme.set_color("font_color", "Label", Color("eef2ea"))
	ui_theme.set_color("default_color", "RichTextLabel", Color("eef2ea"))
	ui_theme.set_color("font_color", "ItemList", Color("eef2ea"))
	ui_theme.set_color("font_selected_color", "ItemList", Color("14212f"))
	ui_theme.set_color("guide_color", "ItemList", Color("5d7c77"))

	self.theme = ui_theme

func _refresh_saves() -> void:
	_save_summaries = _save_manager.list_save_summaries()
	_save_list.clear()
	for summary in _save_summaries:
		_save_list.add_item("%s | Y%d M%d" % [
			String(summary.get("save_name", "Save")),
			int(summary.get("year", 2026)),
			int(summary.get("month", 1))
		])
	var has_saves: bool = not _save_summaries.is_empty()
	if _delete_button != null:
		_delete_button.disabled = not has_saves
	_continue_button.disabled = not has_saves
	_load_button.disabled = not has_saves
	if has_saves:
		_save_list.select(0)
		_render_save_detail(0)
		_status_label.text = "Most recent save is ready to continue."
	else:
		_save_detail.text = "No save files found in user://saves."
		_status_label.text = "Start a new game to create the first save."

func _render_save_detail(index: int) -> void:
	if index < 0 or index >= _save_summaries.size():
		_save_detail.text = "Select a save to inspect it."
		return
	var summary: Dictionary = _save_summaries[index]
	_save_detail.text = "\n".join([
		"[b]%s[/b]" % String(summary.get("save_name", "Save")),
		"Path: %s" % String(summary.get("path", "")),
		"Updated: %s" % String(summary.get("updated_at_utc", "")),
		"World Date: Year %d, Month %d" % [int(summary.get("year", 2026)), int(summary.get("month", 1))],
		"Months Played: %d" % int(summary.get("months_elapsed", 0))
	])

func _open_debug_hub() -> void:
	get_tree().change_scene_to_file(GAME_HOME_SCENE)

## Two taps: the first arms it, the second deletes every file in user://saves.
func _on_delete_saves_pressed() -> void:
	if not _delete_armed:
		_delete_armed = true
		_delete_button.text = "Tap again to delete %d saves for good" % _save_summaries.size()
		return
	_delete_armed = false
	_delete_button.text = "Delete all saves"
	var removed := 0
	var dir: DirAccess = DirAccess.open("user://saves")
	if dir != null:
		for entry in dir.get_files():
			if dir.remove(entry) == OK:
				removed += 1
	if FileAccess.file_exists("user://country_runtime_state.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://country_runtime_state.json"))
	_refresh_saves()
	_status_label.text = "Deleted %d save files." % removed

func _on_continue_button_pressed() -> void:
	if _save_summaries.is_empty():
		return
	AppState.begin_load_game(String(_save_summaries[0].get("path", "")))
	_open_debug_hub()

func _on_new_game_button_pressed() -> void:
	var save_path: String = _save_manager.create_new_save_path()
	var stamp: Dictionary = Time.get_datetime_dict_from_system()
	var save_name: String = "Career %04d-%02d-%02d %02d:%02d:%02d" % [
		int(stamp.get("year", 2026)),
		int(stamp.get("month", 1)),
		int(stamp.get("day", 1)),
		int(stamp.get("hour", 0)),
		int(stamp.get("minute", 0)),
		int(stamp.get("second", 0))
	]
	AppState.begin_new_game(save_path, save_name)
	_open_debug_hub()

func _on_load_button_pressed() -> void:
	var selected: PackedInt32Array = _save_list.get_selected_items()
	if selected.is_empty():
		_status_label.text = "Select a save first."
		return
	var index := int(selected[0])
	if index < 0 or index >= _save_summaries.size():
		return
	AppState.begin_load_game(String(_save_summaries[index].get("path", "")))
	_open_debug_hub()

func _on_save_list_item_selected(index: int) -> void:
	_render_save_detail(index)

## Quick match test: two generated teams, no world or save.
func _on_match_test_button_pressed() -> void:
	get_tree().change_scene_to_file(MATCH_TEST_SCENE)
