extends Control

const PlayerScript = preload("res://scripts/sim/player.gd")
const PlayerGeneratorScript = preload("res://scripts/sim/player_generator.gd")
const TestGameSimulatorScript = preload("res://scripts/sim/test_game_simulator.gd")
const CampSimulatorScript = preload("res://scripts/sim/camp_simulator.gd")
const WorldPopulationGeneratorScript = preload("res://scripts/world/world_population_generator.gd")
const CountryDatabaseScript = preload("res://scripts/world/country_database.gd")
const SaveGameManagerScript = preload("res://scripts/world/save_game_manager.gd")
const WorldRosterSeederScript = preload("res://scripts/world/world_roster_seeder.gd")
const WorldCycleSimulatorScript = preload("res://scripts/world/world_cycle_simulator.gd")
const MATCH_LAB_POSITIONS := ["LD", "RD", "LW", "C", "RW", "G"]
const ROSTER_SORT_OPTIONS := {
	"name_asc": "Name A-Z",
	"position": "Position",
	"ability_desc": "Ability Desc",
	"badge_levels_desc": "Badge Levels Desc"
}
const ROSTER_VIEW_OPTIONS := {
	"badges": "Show Badges",
	"year_stats": "Year Stats"
}
const ROSTER_POSITION_FILTER_OPTIONS := {
	"all": "All",
	"forward": "Forward",
	"defense": "Defense",
	"goalie": "Goalie",
	"C": "C",
	"LW": "LW",
	"RW": "RW",
	"LD": "LD",
	"RD": "RD",
	"G": "G"
}
const ROSTER_TARGET_SIZE := 23
const ROSTER_MIN_GOALIES := 3
const PLAYER_SORT_OPTIONS := {
	"quality_desc": "Quality Desc",
	"quality_asc": "Quality Asc",
	"age_desc": "Age Desc",
	"age_asc": "Age Asc",
	"country_asc": "Country A-Z",
	"country_desc": "Country Z-A",
	"name_asc": "Name A-Z"
}

@onready var _nation_option: OptionButton = %NationOption
@onready var _player_pool_list: ItemList = %PlayerPoolList
@onready var _player_count_label: Label = %PlayerCountLabel
@onready var _country_filter_option: OptionButton = %CountryFilterOption
@onready var _player_sort_option: OptionButton = %PlayerSortOption
@onready var _camp_type_option: OptionButton = %CampTypeOption
@onready var _camp_quality_slider: HSlider = %CampQualitySlider
@onready var _camp_quality_label: Label = %CampQualityLabel
@onready var _player_output: RichTextLabel = %PlayerOutput
@onready var _event_output: RichTextLabel = %EventOutput
@onready var _score_label: Label = %ScoreLabel
@onready var _status_label: Label = %StatusLabel
@onready var _back_event_button: Button = %BackEventButton
@onready var _advance_event_button: Button = %AdvanceEventButton
@onready var _forward_event_button: Button = %ForwardEventButton
@onready var _current_event_label: Label = %CurrentEventLabel
@onready var _ice_grid: GridContainer = %IceGrid
@onready var _game_controls: HBoxContainer = %AdvanceEventButton.get_parent()
@onready var _ice_grid_panel: PanelContainer = %IceGrid.get_parent()
@onready var _camp_popup: AcceptDialog = %CampPopup
@onready var _camp_popup_output: RichTextLabel = %CampPopupOutput
@onready var _cell_detail_popup: AcceptDialog = %CellDetailPopup
@onready var _cell_detail_popup_output: RichTextLabel = %CellDetailPopupOutput
@onready var _player_card_popup: AcceptDialog = %PlayerCardPopup
@onready var _player_card_popup_output: RichTextLabel = %PlayerCardPopupOutput
var _player_card_view: PlayerCardView
var _match_center_view: MatchCenterView
var _program_view: NationalProgramView
@onready var _loading_overlay: Control = %LoadingOverlay
@onready var _loading_message: Label = %LoadingMessage
@onready var _loading_fraction: Label = %LoadingFraction
@onready var _loading_progress_bar: ProgressBar = %LoadingProgressBar

var _generator: PlayerGenerator = PlayerGeneratorScript.new()
var _game_sim: TestGameSimulator = TestGameSimulatorScript.new()
var _camp_sim: CampSimulator = CampSimulatorScript.new()
var _world_population_generator: WorldPopulationGenerator = WorldPopulationGeneratorScript.new()
var _country_database: CountryDatabase = CountryDatabaseScript.new()
var _save_game_manager: SaveGameManager = SaveGameManagerScript.new()
var _world_roster_seeder: WorldRosterSeeder = WorldRosterSeederScript.new()
var _world_cycle_sim: WorldCycleSimulator = WorldCycleSimulatorScript.new()
var _player_pool: Array = []
var _world_state: Dictionary = {}
var _filtered_player_indices: Array[int] = []
var _game_state: Dictionary = {}
var _game_history: Array[Dictionary] = []
var _future_game_history: Array[Dictionary] = []
var _grid_buttons: Array[Button] = []
var _selected_grid_location: String = ""
var _match_lab_popup: AcceptDialog
var _match_lab_results_popup: AcceptDialog
var _match_lab_results_output: RichTextLabel
var _match_lab_match_count: SpinBox
var _match_lab_home_inputs: Dictionary = {}
var _match_lab_away_inputs: Dictionary = {}
var _roster_picker_popup: AcceptDialog
var _roster_content_split: SplitContainer
var _roster_last_player_id := -1
var _roster_context_option: OptionButton
var _roster_sort_option: OptionButton
var _roster_view_option: OptionButton
var _roster_position_filter_option: OptionButton
var _roster_available_list: ItemList
var _roster_short_list: ItemList
var _roster_final_list: ItemList
var _roster_compare_titles: Array[Label] = []
var _roster_compare_outputs: Array[RichTextLabel] = []
var _roster_compare_player_ids: Array[int] = [-1, -1, -1]
var _roster_context_menu: PopupMenu
var _roster_context_menu_state: Dictionary = {}
var _roster_shortlist_ids: Array[int] = []
var _roster_final_ids: Array[int] = []
var _finalized_rosters: Dictionary = {}
var _pending_roster_contexts: Array[Dictionary] = []

func _ready() -> void:
	_apply_debug_theme()
	_populate_nations()
	_populate_country_filter()
	_populate_player_sort_options()
	_populate_camp_types()
	_build_ice_grid()
	_update_camp_quality_label()
	_status_label.text = "Ready. Generate a player or run a test game."
	_score_label.text = "No game run yet"
	_player_output.text = "Player details will appear here."
	_event_output.text = "Test game event log will appear here."
	_current_event_label.text = "No test game loaded"
	_back_event_button.disabled = true
	_advance_event_button.disabled = true
	_forward_event_button.disabled = true
	_game_controls.visible = false
	_ice_grid_panel.visible = false
	_score_label.visible = false
	_camp_popup.title = "Camp Results"
	_camp_popup_output.text = "Run a camp to see changes."
	_cell_detail_popup.title = "Cell Detail"
	_cell_detail_popup_output.text = "Click a grid cell to inspect it."
	_player_card_popup.title = "Player Card"
	_player_card_popup_output.text = "Select a player to inspect the full card."
	# Keep pixel portraits crisp when scaled.
	_player_card_popup_output.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_player_output.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Crusader Kings style character page replaces the old text card.
	_player_card_view = PlayerCardView.new()
	_player_card_popup.add_child(_player_card_view)
	_player_card_popup_output.visible = false
	_player_card_view.close_requested.connect(_player_card_popup.hide)
	_player_card_popup.dialog_close_on_escape = true
	_add_main_menu_button()
	_loading_overlay.visible = false
	_build_match_lab_popups()
	_build_roster_picker_popup()
	call_deferred("_boot_from_app_state")

func _apply_debug_theme() -> void:
	var ui_theme: Theme = Theme.new()

	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color("182535")
	panel_style.border_color = Color("4f7093")
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 10
	panel_style.content_margin_top = 10
	panel_style.content_margin_right = 10
	panel_style.content_margin_bottom = 10

	var button_normal: StyleBoxFlat = StyleBoxFlat.new()
	button_normal.bg_color = Color("24415d")
	button_normal.border_color = Color("6ea3d3")
	button_normal.set_border_width_all(1)
	button_normal.set_corner_radius_all(6)
	button_normal.content_margin_left = 8
	button_normal.content_margin_top = 6
	button_normal.content_margin_right = 8
	button_normal.content_margin_bottom = 6

	var button_hover: StyleBoxFlat = button_normal.duplicate()
	button_hover.bg_color = Color("31577c")

	var button_pressed: StyleBoxFlat = button_normal.duplicate()
	button_pressed.bg_color = Color("173149")

	ui_theme.set_stylebox("panel", "PanelContainer", panel_style)
	ui_theme.set_stylebox("normal", "Button", button_normal)
	ui_theme.set_stylebox("hover", "Button", button_hover)
	ui_theme.set_stylebox("pressed", "Button", button_pressed)
	ui_theme.set_color("font_color", "Button", Color("f3f7fb"))
	ui_theme.set_color("font_hover_color", "Button", Color("ffffff"))
	ui_theme.set_color("font_pressed_color", "Button", Color("ffffff"))
	ui_theme.set_color("font_color", "Label", Color("eef4fb"))
	ui_theme.set_color("default_color", "RichTextLabel", Color("eef4fb"))
	ui_theme.set_color("font_color", "OptionButton", Color("f3f7fb"))
	ui_theme.set_color("font_hover_color", "OptionButton", Color("ffffff"))
	ui_theme.set_color("font_pressed_color", "OptionButton", Color("ffffff"))
	ui_theme.set_stylebox("normal", "OptionButton", button_normal)
	ui_theme.set_stylebox("hover", "OptionButton", button_hover)
	ui_theme.set_stylebox("pressed", "OptionButton", button_pressed)

	self.theme = ui_theme

func _populate_nations() -> void:
	_nation_option.clear()
	for nation in ["Canada", "United States", "Sweden", "Finland", "Czechia"]:
		_nation_option.add_item(nation)
	if _nation_option.item_count > 0:
		_nation_option.select(0)

func _populate_country_filter() -> void:
	_country_filter_option.clear()
	_country_filter_option.add_item("All Countries")
	for nation in _country_database.list_countries():
		_country_filter_option.add_item(nation)
	_country_filter_option.select(0)

func _populate_player_sort_options() -> void:
	_player_sort_option.clear()
	for sort_id in PLAYER_SORT_OPTIONS.keys():
		_player_sort_option.add_item(String(PLAYER_SORT_OPTIONS[sort_id]))
		_player_sort_option.set_item_metadata(_player_sort_option.item_count - 1, sort_id)
	if _player_sort_option.item_count > 0:
		_player_sort_option.select(0)

func _populate_camp_types() -> void:
	for camp_type in CampSimulator.camp_types():
		_camp_type_option.add_item(camp_type)

func _update_camp_quality_label() -> void:
	_camp_quality_label.text = "Quality: %d%%" % int(round(_camp_quality_slider.value * 100.0))

func _on_generate_player_pressed() -> void:
	var nation: String = _nation_option.get_item_text(_nation_option.selected)
	var player = _generator.generate_player(nation, 16)
	_player_pool.append(player)
	_refresh_player_pool_list()
	var filtered_index: int = _find_filtered_index_for_player(_player_pool.size() - 1)
	if filtered_index != -1:
		_select_player(filtered_index)
	_status_label.text = "Generated %s from %s." % [player.get_full_name(), nation]

func _generate_new_world_batch() -> void:
	var countries: Array[String] = _country_database.list_countries()
	_player_pool = _world_population_generator.generate_flat_world_player_pool(countries)
	# Every nation starts with at least a full U18 team for its program.
	_world_cycle_sim.ensure_youth_teams(_player_pool, _country_database)
	_world_state = _world_cycle_sim.create_world_state(2026, 1)
	var contract_bootstrap: Dictionary = _world_cycle_sim.initialize_contracts_for_world(_player_pool, int(_world_state.get("year", 2026)), _country_database, _world_roster_seeder)
	var seeding_report: Dictionary = contract_bootstrap.get("seeding_report", {})
	_persist_debug_world_save()
	_refresh_pending_roster_contexts()
	_refresh_player_pool_list()
	if not _filtered_player_indices.is_empty():
		_select_player(0)
	_status_label.text = "Generated %d players across %d countries. Seeded %d players into leagues, %d left unassigned. Initialized %d contracts for %s %d." % [
		_player_pool.size(),
		countries.size(),
		int(seeding_report.get("assigned_player_count", 0)),
		int(seeding_report.get("unassigned_player_count", 0)),
		int(contract_bootstrap.get("signed_count", 0)),
		_world_cycle_sim.MONTH_NAMES[int(_world_state.get("month", 1))],
		int(_world_state.get("year", 2026))
	]

func _generate_new_world_batch_with_progress() -> void:
	_loading_overlay.visible = true
	var countries: Array[String] = _country_database.list_countries()
	var total_steps: int = countries.size() + 4
	var step: int = 0
	_set_loading_progress("Preparing country generation queue.", step, total_steps)
	await get_tree().process_frame

	_player_pool = []
	for nation in countries:
		step += 1
		var estimate: int = _world_population_generator.estimate_player_pool_size(nation)
		_set_loading_progress("Generating %d players for %s." % [estimate, nation], step, total_steps)
		await get_tree().process_frame
		_player_pool.append_array(_world_population_generator.generate_country_player_pool(nation))
		if step % 6 == 0:
			await get_tree().process_frame

	step += 1
	_set_loading_progress("Creating world calendar and baseline state.", step, total_steps)
	await get_tree().process_frame
	# Every nation starts with at least a full U18 team for its program.
	_world_cycle_sim.ensure_youth_teams(_player_pool, _country_database)
	_world_state = _world_cycle_sim.create_world_state(2026, 1)

	step += 1
	_set_loading_progress("Seeding leagues and initializing contracts.", step, total_steps)
	await get_tree().process_frame
	var contract_bootstrap: Dictionary = _world_cycle_sim.initialize_contracts_for_world(_player_pool, int(_world_state.get("year", 2026)), _country_database, _world_roster_seeder)
	var seeding_report: Dictionary = contract_bootstrap.get("seeding_report", {})

	step += 1
	_set_loading_progress("Refreshing player lists and roster tools.", step, total_steps)
	_refresh_pending_roster_contexts()
	_refresh_player_pool_list()
	if not _filtered_player_indices.is_empty():
		_select_player(0)
	await get_tree().process_frame

	step += 1
	_set_loading_progress("Writing initial save state.", step, total_steps)
	await get_tree().process_frame
	_persist_debug_world_save()
	_loading_overlay.visible = false

	_status_label.text = "Generated %d players across %d countries. Seeded %d players into leagues, %d left unassigned. Initialized %d contracts for %s %d." % [
		_player_pool.size(),
		countries.size(),
		int(seeding_report.get("assigned_player_count", 0)),
		int(seeding_report.get("unassigned_player_count", 0)),
		int(contract_bootstrap.get("signed_count", 0)),
		_world_cycle_sim.MONTH_NAMES[int(_world_state.get("month", 1))],
		int(_world_state.get("year", 2026))
	]

func _set_loading_progress(message: String, current_step: int, total_steps: int) -> void:
	var clamped_total: int = maxi(total_steps, 1)
	var clamped_current: int = clampi(current_step, 0, clamped_total)
	_loading_message.text = message
	_loading_fraction.text = "%d / %d" % [clamped_current, clamped_total]
	_loading_progress_bar.max_value = float(clamped_total)
	_loading_progress_bar.value = float(clamped_current)

func _on_advance_world_month_pressed() -> void:
	if _player_pool.is_empty():
		_status_label.text = "No active world is loaded."
		return
	if _world_state.is_empty():
		_world_state = _world_cycle_sim.create_world_state(2026, 1)
	var report: Dictionary = _world_cycle_sim.advance_world_month(_world_state, _player_pool, _country_database, _world_roster_seeder)
	_persist_debug_world_save()
	_refresh_pending_roster_contexts()
	_refresh_player_pool_list()
	var friendly_total: int = 0
	for age_report_variant in report.get("friendlies", []):
		var age_report: Dictionary = age_report_variant
		friendly_total += int(age_report.get("match_count", 0))
	var lines: Array[String] = []
	lines.append("[b]World Month Advanced[/b]")
	lines.append("%s %d completed. Next: %s %d" % [
		String(report.get("month_name", "")),
		int(report.get("year", 0)),
		_world_cycle_sim.MONTH_NAMES[int(_world_state.get("month", 1))],
		int(_world_state.get("year", 0))
	])
	lines.append("International friendlies: %d" % friendly_total)
	for age_report_variant in report.get("friendlies", []):
		var age_report: Dictionary = age_report_variant
		lines.append("%s: %d matches" % [String(age_report.get("age_group", "")), int(age_report.get("match_count", 0))])
		var finalized_nations: Array = age_report.get("finalized_roster_nations", [])
		if not finalized_nations.is_empty():
			lines.append("Using finalized rosters: %s" % ", ".join(finalized_nations))
	for match_group_variant in report.get("friendlies", []):
		var match_group: Dictionary = match_group_variant
		for match_variant in match_group.get("matches", []):
			var match: Dictionary = match_variant
			var source_suffix := ""
			if String(match.get("home_roster_source", "generated")) == "finalized" or String(match.get("away_roster_source", "generated")) == "finalized":
				source_suffix = " [rosters: %s/%s]" % [
					String(match.get("home_roster_source", "generated")),
					String(match.get("away_roster_source", "generated"))
				]
			lines.append("%s %s %d-%d %s%s" % [
				String(match.get("age_group", "")),
				String(match.get("home", "")),
				int(match.get("home_goals", 0)),
				int(match.get("away_goals", 0)),
				String(match.get("away", "")),
				source_suffix
			])
	if bool(report.get("year_end", false)):
		lines.append("")
		lines.append("[b]Year End[/b]")
		lines.append("Expiring contracts: %d" % int(report.get("expiring_contracts", 0)))
		lines.append("New deals signed: %d" % int(report.get("re_signed_contracts", 0)))
		var seeding_report: Dictionary = report.get("seeding_report", {})
		lines.append("League assignments: %d assigned, %d unassigned" % [
			int(seeding_report.get("assigned_player_count", 0)),
			int(seeding_report.get("unassigned_player_count", 0))
		])
	_event_output.text = "\n".join(lines)
	_status_label.text = "Advanced world through %s %d." % [String(report.get("month_name", "")), int(report.get("year", 0))]

func _on_open_roster_picker_pressed() -> void:
	if _player_pool.is_empty():
		_status_label.text = "No active world is loaded."
		return
	_refresh_pending_roster_contexts()
	_refresh_roster_picker_views()
	_roster_picker_popup.popup_centered_ratio(0.92)

func _on_save_state_pressed() -> void:
	if _world_state.is_empty() or _player_pool.is_empty():
		_status_label.text = "No active world is loaded."
		return
	_persist_debug_world_save()
	_status_label.text = "Saved %s." % _active_save_name()

func _on_run_test_game_pressed() -> void:
	_game_state = _game_sim.create_game_state("Canada", "United States")
	_game_history = []
	_future_game_history = []
	_selected_grid_location = ""
	_game_controls.visible = true
	_ice_grid_panel.visible = true
	_score_label.visible = true
	_event_output.text = _build_event_history_text()
	_status_label.text = "Generated 5 skaters and 1 goalie per side. Opening draw is set at center ice."
	_update_game_control_state()
	_refresh_game_preview()

func _on_run_match_lab_pressed() -> void:
	if _match_lab_popup == null:
		return
	_match_lab_popup.popup_centered_ratio(0.75)

func _on_clear_log_pressed() -> void:
	_event_output.text = "Test game event log cleared."
	_score_label.text = "No game run yet"
	_status_label.text = "Event log cleared."
	_current_event_label.text = "No test game loaded"
	_back_event_button.disabled = true
	_advance_event_button.disabled = true
	_forward_event_button.disabled = true
	_game_controls.visible = false
	_ice_grid_panel.visible = false
	_score_label.visible = false
	_game_state = {}
	_game_history = []
	_future_game_history = []
	_selected_grid_location = ""
	_cell_detail_popup.hide()
	for button in _grid_buttons:
		button.text = ""

func _on_player_pool_list_item_selected(index: int) -> void:
	_render_player(index)

func _on_player_pool_list_item_clicked(index: int, _at_position: Vector2, _mouse_button_index: int) -> void:
	_show_player_card(index)

func _on_nation_option_item_selected(_index: int) -> void:
	_refresh_pending_roster_contexts()
	if _roster_picker_popup != null and _roster_picker_popup.visible:
		_refresh_roster_picker_views()

func _on_country_filter_option_item_selected(_index: int) -> void:
	_refresh_player_pool_list()

func _on_player_sort_option_item_selected(_index: int) -> void:
	_refresh_player_pool_list()

func _on_camp_quality_slider_value_changed(_value: float) -> void:
	_update_camp_quality_label()

func _on_run_camp_pressed() -> void:
	var selected_indices := _player_pool_list.get_selected_items()
	if selected_indices.is_empty():
		_status_label.text = "Select one or more players in the camp pool first."
		return

	# Invitation camps are for U18 players only.
	var invited_players: Array = []
	var too_old := 0
	for index in selected_indices:
		var mapped_index := _map_list_index_to_pool_index(index)
		if mapped_index == -1:
			continue
		var candidate = _player_pool[mapped_index]
		if CampSimulator.is_camp_eligible(candidate):
			invited_players.append(candidate)
		else:
			too_old += 1
	if invited_players.is_empty():
		_status_label.text = "Invitation camps are U18 only (age %d or younger). None of the selected players qualify." % CampSimulator.MAX_CAMP_AGE
		return

	var camp_type := _camp_type_option.get_item_text(_camp_type_option.selected)
	var result: Dictionary = _camp_sim.run_camp(invited_players, camp_type, _camp_quality_slider.value)
	var lines: Array[String] = []
	lines.append("[b]%s Camp[/b] at %d%% quality" % [camp_type, int(round(float(result["quality"]) * 100.0))])
	lines.append("")
	for entry in result["results"]:
		lines.append(entry["summary"])

	_camp_popup_output.text = "\n".join(lines)
	_camp_popup.popup_centered_ratio(0.65)
	_refresh_player_pool_list()
	if selected_indices.size() > 0:
		_select_player(selected_indices[0])
	_status_label.text = "Camp complete for %d invited players." % invited_players.size()
	if too_old > 0:
		_status_label.text += " %d skipped (over U18)." % too_old

func _on_advance_event_pressed() -> void:
	if _game_state.is_empty():
		_status_label.text = "Initialize a test game first."
		return

	_push_game_snapshot()
	_future_game_history = []
	_game_sim.advance_game_state(_game_state)
	_event_output.text = _build_event_history_text()
	_status_label.text = "Advanced event %d." % int(_game_state["event_number"])
	_update_game_control_state()
	_refresh_game_preview()

func _on_back_event_pressed() -> void:
	if _game_history.is_empty():
		_status_label.text = "No earlier event state is available."
		_update_game_control_state()
		return

	_future_game_history.append(_game_state.duplicate(true))
	_game_state = _game_history.pop_back()
	_event_output.text = _build_event_history_text()
	_status_label.text = "Rolled back to event %d." % int(_game_state.get("event_number", 0))
	_update_game_control_state()
	_refresh_game_preview()

func _on_forward_event_pressed() -> void:
	if _future_game_history.is_empty():
		_status_label.text = "No later event state is available."
		_update_game_control_state()
		return

	_game_history.append(_game_state.duplicate(true))
	_game_state = _future_game_history.pop_back()
	_event_output.text = _build_event_history_text()
	_status_label.text = "Moved forward to event %d." % int(_game_state.get("event_number", 0))
	_update_game_control_state()
	_refresh_game_preview()

func _refresh_player_pool_list() -> void:
	_player_pool_list.clear()
	_filtered_player_indices = _build_filtered_player_indices()
	for pool_index in _filtered_player_indices:
		var player = _player_pool[pool_index]
		_player_pool_list.add_item("%s | %s | Age %d | Q %.1f | %s | %s" % [
			player.get_full_name(),
			player.position,
			player.age,
			player.current_ability,
			player.nation,
			BadgeLibrary.shorthand(player)
		])
	_player_count_label.text = "Showing %d players" % _filtered_player_indices.size()

func _select_player(index: int) -> void:
	if index < 0 or index >= _filtered_player_indices.size():
		return
	_player_pool_list.select(index)
	_render_player(index)

func _render_player(index: int) -> void:
	var pool_index := _map_list_index_to_pool_index(index)
	if pool_index == -1:
		_player_output.text = "Player details will appear here."
		return

	var player = _player_pool[pool_index]
	var lines: Array[String] = []
	lines.append("[b]%s[/b]" % player.get_full_name())
	lines.append("%s | %s | Age %d | Shoots %s" % [player.nation, player.position, player.age, player.handedness])
	lines.append("Current Tier: %s | Ability %.1f | Badge Capacity: %s" % [player.get_current_label(), player.current_ability, player.get_badge_slot_summary()])
	lines.append("League: %s | Team: %s" % [
		player.current_league_name if player.current_league_name != "" else "Unassigned",
		player.current_team_name if player.current_team_name != "" else "TBD"
	])
	lines.append("Contract: %d/%d years | AAV %.2f | Total %.2f" % [
		int(player.contract_years_remaining),
		int(player.contract_years_total),
		float(player.contract_value_aav),
		float(player.contract_value_total)
	])
	lines.append("Quality: %s | Chemistry: %s" % [
		"%d" % player.debug_quality if player.debug_quality >= 0 else "Generated",
		player.get_chemistry_summary()
	])
	lines.append("Traits: %s" % (", ".join(player.get_character_trait_names()) if not player.character_traits.is_empty() else "None"))
	lines.append("")
	lines.append("[b]Core Stats[/b]")
	for stat_name in PlayerScript.CORE_STATS:
		lines.append("%s: %.1f" % [stat_name.capitalize(), player.get_attribute(stat_name)])
	lines.append("")
	lines.append("[b]Badges[/b]")
	lines.append(player.get_trait_summary())
	_set_text_with_portrait(_player_output, player, "\n".join(lines), 1)

## Fills a RichTextLabel with the player's pixel portrait followed by the text.
## zoom 1 = 157x200, 2 = 314x400.
func _set_text_with_portrait(label: RichTextLabel, player, bbcode: String, zoom: int) -> void:
	label.clear()
	label.add_image(player.get_portrait(), 157 * zoom, 200 * zoom)
	label.append_text("\n" + bbcode)

func _open_player_card(player) -> void:
	# Not exclusive, so it can open on top of the roster picker.
	_player_card_popup.exclusive = false
	_player_card_popup.title = player.get_full_name()
	_player_card_view.show_player(player)
	# Fit inside the game window so the title bar and buttons stay reachable.
	var window_size := get_viewport_rect().size
	_player_card_popup.popup_centered(Vector2i(int(window_size.x * 0.94), int(window_size.y * 0.92)))

## A way back out of the debug hub.
func _add_main_menu_button() -> void:
	var toolbar := get_node_or_null("Margin/Root/ToolbarPanel/Toolbar")
	if toolbar == null:
		return
	var button := Button.new()
	button.text = "Main Menu"
	button.pressed.connect(_on_main_menu_pressed)
	toolbar.add_child(button)
	toolbar.move_child(button, 0)
	var match_button := Button.new()
	match_button.text = "Match Center"
	match_button.pressed.connect(_open_match_center)
	toolbar.add_child(match_button)
	toolbar.move_child(match_button, 1)
	var program_button := Button.new()
	program_button.text = "National Program"
	program_button.pressed.connect(_open_national_program)
	toolbar.add_child(program_button)
	toolbar.move_child(program_button, 2)

## Youth programs: ideal, camp calendar, invites, development plans.
func _open_national_program() -> void:
	if _player_pool.is_empty():
		_status_label.text = "Generate a world first."
		return
	if _program_view == null:
		var layer := CanvasLayer.new()
		layer.layer = 10
		add_child(layer)
		_program_view = NationalProgramView.new()
		layer.add_child(_program_view)
		_program_view.close_requested.connect(func() -> void: _program_view.visible = false)
	var nation := ""
	if _nation_option != null and _nation_option.selected >= 0:
		nation = _nation_option.get_item_text(_nation_option.selected)
	_program_view.open(_country_database, _player_pool, nation, int(_world_state.get("year", 2026)))
	_program_view.visible = true

## Full games between two nations: watch live, by period, or instant.
## Opens full screen over the hub; Close returns here.
func _open_match_center() -> void:
	if _match_center_view == null:
		var layer := CanvasLayer.new()
		layer.layer = 10
		add_child(layer)
		_match_center_view = MatchCenterView.new()
		layer.add_child(_match_center_view)
		_match_center_view.close_requested.connect(func() -> void: _match_center_view.visible = false)
	_match_center_view.use_player_pool(_player_pool)
	_match_center_view.visible = true

func _on_main_menu_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")

func _show_player_card(index: int) -> void:
	var pool_index := _map_list_index_to_pool_index(index)
	if pool_index == -1:
		return
	var player = _player_pool[pool_index]
	_open_player_card(player)

func _build_player_card_text(player) -> String:
	var lines: Array[String] = []
	lines.append("[b]%s[/b]" % player.get_full_name())
	lines.append("%s | %s | Age %d | Shoots %s" % [player.nation, player.position, player.age, player.handedness])
	lines.append("Ability %.1f | Tier %s | Quality %s" % [
		player.current_ability,
		player.get_current_label(),
		"%d" % player.debug_quality if player.debug_quality >= 0 else "Generated"
	])
	lines.append("League: %s" % (player.current_league_name if player.current_league_name != "" else "Unassigned"))
	lines.append("Team: %s" % (player.current_team_name if player.current_team_name != "" else "TBD"))
	lines.append("Contract: %d/%d years | AAV %.2f | Total %.2f | Signed %d" % [
		int(player.contract_years_remaining),
		int(player.contract_years_total),
		float(player.contract_value_aav),
		float(player.contract_value_total),
		int(player.contract_signed_year)
	])
	lines.append("")
	lines.append("[b]Base Stats[/b]")
	for stat_name in PlayerScript.CORE_STATS:
		lines.append("%s: %.1f" % [stat_name.capitalize(), player.get_attribute(stat_name)])
	lines.append("")
	lines.append("[b]Badges[/b]")
	lines.append(player.get_trait_summary())
	lines.append("")
	lines.append("[b]Personality[/b]")
	lines.append("Work Ethic %.2f | Leadership %.2f | Composure %.2f | Greed %.2f" % [
		float(player.trait_axis("work_ethic")),
		float(player.trait_axis("leadership")),
		float(player.trait_axis("composure")),
		float(player.trait_axis("greed"))
	])
	lines.append("")
	lines.append("[b]Career / History[/b]")
	if player.career_history.is_empty():
		lines.append("No recorded seasons yet")
	else:
		var sorted_history: Array[Dictionary] = []
		for record_variant in player.career_history:
			sorted_history.append(record_variant)
		sorted_history.sort_custom(func(a: Dictionary, b: Dictionary):
			return int(a.get("year", 0)) > int(b.get("year", 0))
		)
		for record_variant in sorted_history:
			var record: Dictionary = record_variant
			var season_stats: Dictionary = record.get("season_stats", {})
			lines.append("%s | %s | %s | GP %d | G %d | A %d | P %d" % [
				str(record.get("year", record.get("age", ""))),
				String(record.get("league_name", record.get("league_id", "Unknown League"))),
				String(record.get("team_name", "Unknown Team")),
				int(season_stats.get("games", 0)),
				int(season_stats.get("goals", 0)),
				int(season_stats.get("assists", 0)),
				int(season_stats.get("points", 0))
			])
	lines.append("")
	lines.append("[b]Development Context[/b]")
	lines.append("Character traits: %s | Consistency %.2f" % [
		", ".join(player.get_character_trait_names()) if not player.character_traits.is_empty() else "None",
		player.consistency
	])
	lines.append("Chemistry: %s" % player.get_chemistry_summary())
	return "\n".join(lines)

func _build_roster_picker_popup() -> void:
	_roster_picker_popup = AcceptDialog.new()
	_roster_picker_popup.title = "National Team Roster Picker"
	_roster_picker_popup.dialog_hide_on_ok = true
	add_child(_roster_picker_popup)

	var root := VBoxContainer.new()
	root.anchors_preset = Control.PRESET_FULL_RECT
	root.offset_left = 12
	root.offset_top = 12
	root.offset_right = -12
	root.offset_bottom = -54
	root.add_theme_constant_override("separation", 8)
	_roster_picker_popup.add_child(root)

	# Wraps onto several rows on a phone.
	var controls := HFlowContainer.new()
	controls.add_theme_constant_override("h_separation", 8)
	controls.add_theme_constant_override("v_separation", 6)
	root.add_child(controls)

	var context_label := Label.new()
	context_label.text = "Context"
	controls.add_child(context_label)

	_roster_context_option = OptionButton.new()
	_roster_context_option.custom_minimum_size = Vector2(260, 0)
	_roster_context_option.item_selected.connect(_on_roster_context_changed)
	controls.add_child(_roster_context_option)

	var sort_label := Label.new()
	sort_label.text = "Sort"
	controls.add_child(sort_label)

	_roster_sort_option = OptionButton.new()
	_roster_sort_option.custom_minimum_size = Vector2(180, 0)
	for sort_id in ROSTER_SORT_OPTIONS.keys():
		_roster_sort_option.add_item(String(ROSTER_SORT_OPTIONS[sort_id]))
		_roster_sort_option.set_item_metadata(_roster_sort_option.item_count - 1, sort_id)
	# Sort by any core stat (highest first) or by any badge (highest level first).
	for stat_name in PlayerScript.CORE_STATS:
		_roster_sort_option.add_item("Stat: %s" % String(stat_name).replace("_", "-").capitalize())
		_roster_sort_option.set_item_metadata(_roster_sort_option.item_count - 1, "stat:" + String(stat_name))
	for badge in BadgeLibrary.all_badges():
		_roster_sort_option.add_item("Badge: %s" % String(badge[1]))
		_roster_sort_option.set_item_metadata(_roster_sort_option.item_count - 1, "badge:" + String(badge[0]))
	if _roster_sort_option.item_count > 0:
		_roster_sort_option.select(0)
	_roster_sort_option.item_selected.connect(_on_roster_sort_changed)
	controls.add_child(_roster_sort_option)

	var view_label := Label.new()
	view_label.text = "View"
	controls.add_child(view_label)

	_roster_view_option = OptionButton.new()
	_roster_view_option.custom_minimum_size = Vector2(180, 0)
	for view_id in ROSTER_VIEW_OPTIONS.keys():
		_roster_view_option.add_item(String(ROSTER_VIEW_OPTIONS[view_id]))
		_roster_view_option.set_item_metadata(_roster_view_option.item_count - 1, view_id)
	if _roster_view_option.item_count > 0:
		_roster_view_option.select(0)
	_roster_view_option.item_selected.connect(_on_roster_view_changed)
	controls.add_child(_roster_view_option)

	var position_filter_label := Label.new()
	position_filter_label.text = "Position"
	controls.add_child(position_filter_label)

	_roster_position_filter_option = OptionButton.new()
	_roster_position_filter_option.custom_minimum_size = Vector2(160, 0)
	for filter_id in ROSTER_POSITION_FILTER_OPTIONS.keys():
		_roster_position_filter_option.add_item(String(ROSTER_POSITION_FILTER_OPTIONS[filter_id]))
		_roster_position_filter_option.set_item_metadata(_roster_position_filter_option.item_count - 1, filter_id)
	if _roster_position_filter_option.item_count > 0:
		_roster_position_filter_option.select(0)
	_roster_position_filter_option.item_selected.connect(_on_roster_position_filter_changed)
	controls.add_child(_roster_position_filter_option)

	# Pool on top, short list / roster below (phone portrait).
	_roster_content_split = VSplitContainer.new()
	_roster_content_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_roster_content_split.split_offset = 420
	root.add_child(_roster_content_split)

	_roster_content_split.add_child(_build_roster_list_panel("Nation Pool", "_roster_available_list"))

	var side_panel := VBoxContainer.new()
	side_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_panel.add_theme_constant_override("separation", 8)
	_roster_content_split.add_child(side_panel)

	var transfer_buttons := HBoxContainer.new()
	transfer_buttons.add_theme_constant_override("separation", 8)
	side_panel.add_child(transfer_buttons)

	var shortlist_button := Button.new()
	shortlist_button.text = "-> Short List"
	shortlist_button.pressed.connect(_on_add_selected_to_short_list_pressed)
	transfer_buttons.add_child(shortlist_button)

	var roster_add_button := Button.new()
	roster_add_button.text = "-> Roster"
	roster_add_button.pressed.connect(_on_add_selected_to_roster_pressed)
	transfer_buttons.add_child(roster_add_button)

	var roster_remove_button := Button.new()
	roster_remove_button.text = "<- Remove"
	roster_remove_button.pressed.connect(_on_remove_selected_roster_entry_pressed)
	transfer_buttons.add_child(roster_remove_button)

	var card_button := Button.new()
	card_button.text = "Player Card"
	card_button.pressed.connect(_on_roster_card_button_pressed)
	transfer_buttons.add_child(card_button)

	var right_tabs := TabContainer.new()
	right_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_panel.add_child(right_tabs)

	var short_list_panel := _build_roster_list_panel("Short List", "_roster_short_list")
	short_list_panel.name = "Short List"
	right_tabs.add_child(short_list_panel)

	var roster_panel := _build_roster_list_panel("Roster", "_roster_final_list")
	roster_panel.name = "Roster"
	right_tabs.add_child(roster_panel)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	root.add_child(actions)

	var finalize_button := Button.new()
	finalize_button.text = "Finalize Roster"
	finalize_button.pressed.connect(_on_finalize_roster_pressed)
	actions.add_child(finalize_button)

	var compare_row := HFlowContainer.new()
	compare_row.add_theme_constant_override("h_separation", 8)
	root.add_child(compare_row)

	_roster_compare_outputs.clear()
	for compare_slot_index in range(3):
		compare_row.add_child(_build_roster_compare_panel(compare_slot_index))

	_roster_context_menu = PopupMenu.new()
	_roster_context_menu.id_pressed.connect(_on_roster_context_menu_pressed)
	add_child(_roster_context_menu)

	_configure_roster_drag_and_drop()
	_refresh_pending_roster_contexts()
	_refresh_roster_picker_views()

func _build_roster_list_panel(title: String, target_property: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(vbox)
	var label := Label.new()
	label.text = title
	vbox.add_child(label)
	var list := ItemList.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.select_mode = ItemList.SELECT_SINGLE
	list.item_clicked.connect(_on_roster_list_item_clicked.bind(target_property))
	# Double-tap (or double-click) a player to open his card.
	list.item_activated.connect(_on_roster_list_item_activated.bind(target_property))
	vbox.add_child(list)
	set(target_property, list)
	return panel

func _build_roster_compare_panel(compare_slot_index: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(0, 130)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "Compare Slot %d" % (compare_slot_index + 1)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(title)
	_roster_compare_titles.append(title)

	var output := RichTextLabel.new()
	output.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	output.bbcode_enabled = true
	output.fit_content = false
	output.mouse_filter = Control.MOUSE_FILTER_IGNORE
	output.text = "Drag a player from the nation pool here."
	vbox.add_child(output)
	_roster_compare_outputs.append(output)

	panel.set_drag_forwarding(
		Callable(self, "_get_empty_drag_data"),
		Callable(self, "_can_drop_roster_compare_slot").bind(compare_slot_index),
		Callable(self, "_drop_roster_compare_slot").bind(compare_slot_index)
	)
	return panel

func _configure_roster_drag_and_drop() -> void:
	if _roster_available_list == null:
		return
	_roster_available_list.set_drag_forwarding(
		Callable(self, "_get_roster_pool_drag_data"),
		Callable(self, "_reject_drag_drop"),
		Callable(self, "_drop_roster_pool_drag_data")
	)

func _build_filtered_player_indices() -> Array[int]:
	var indices: Array[int] = []
	var selected_country := ""
	if _country_filter_option.selected > 0:
		selected_country = _country_filter_option.get_item_text(_country_filter_option.selected)
	for i in range(_player_pool.size()):
		var player = _player_pool[i]
		if selected_country != "" and player.nation != selected_country:
			continue
		indices.append(i)
	indices.sort_custom(func(a: int, b: int): return _player_sort_predicate(_player_pool[a], _player_pool[b]))
	return indices

func _player_sort_predicate(a, b) -> bool:
	var sort_id := _current_player_sort_id()
	match sort_id:
		"quality_desc":
			if not is_equal_approx(a.current_ability, b.current_ability):
				return a.current_ability > b.current_ability
		"quality_asc":
			if not is_equal_approx(a.current_ability, b.current_ability):
				return a.current_ability < b.current_ability
		"age_desc":
			if a.age != b.age:
				return a.age > b.age
		"age_asc":
			if a.age != b.age:
				return a.age < b.age
		"country_asc":
			if a.nation != b.nation:
				return a.nation < b.nation
		"country_desc":
			if a.nation != b.nation:
				return a.nation > b.nation
		_:
			pass
	return a.get_full_name() < b.get_full_name()

func _current_player_sort_id() -> String:
	if _player_sort_option.item_count == 0 or _player_sort_option.selected < 0:
		return "quality_desc"
	return String(_player_sort_option.get_item_metadata(_player_sort_option.selected))

func _map_list_index_to_pool_index(index: int) -> int:
	if index < 0 or index >= _filtered_player_indices.size():
		return -1
	return _filtered_player_indices[index]

func _find_filtered_index_for_player(pool_index: int) -> int:
	for i in range(_filtered_player_indices.size()):
		if _filtered_player_indices[i] == pool_index:
			return i
	return -1

func _refresh_pending_roster_contexts() -> void:
	var nation := _nation_option.get_item_text(_nation_option.selected) if _nation_option.item_count > 0 else ""
	_pending_roster_contexts = _build_roster_contexts_for_nation(nation)
	if _roster_context_option == null:
		return
	var previous_context_id := ""
	if _roster_context_option.item_count > 0 and _roster_context_option.selected >= 0:
		previous_context_id = String(_roster_context_option.get_item_metadata(_roster_context_option.selected))
	_roster_context_option.clear()
	var selected_index := -1
	for context in _pending_roster_contexts:
		_roster_context_option.add_item(String(context["label"]))
		_roster_context_option.set_item_metadata(_roster_context_option.item_count - 1, context["id"])
		if String(context["id"]) == previous_context_id:
			selected_index = _roster_context_option.item_count - 1
	if _roster_context_option.item_count == 0:
		_roster_shortlist_ids.clear()
		_roster_final_ids.clear()
		return
	if selected_index == -1:
		selected_index = 0
	_roster_context_option.select(selected_index)
	_load_roster_selection_for_context(_current_roster_context())

func _build_roster_contexts_for_nation(nation: String) -> Array[Dictionary]:
	if nation == "":
		return []
	var now := Time.get_datetime_dict_from_system()
	var contexts: Array[Dictionary] = []
	var year := int(_world_state.get("year", int(now.get("year", 2026))))
	var month := int(_world_state.get("month", int(now.get("month", 1))))
	for age_group_variant in WorldCycleSimulatorScript.AGE_GROUPS:
		var age_group: Dictionary = age_group_variant
		var group_id := String(age_group["id"])
		contexts.append({
			"id": "%s_friendly_%s_%04d_%02d" % [nation.to_lower().replace(" ", "_"), group_id, year, month],
			"label": "%s Friendly | %s %d | %s" % [String(age_group["label"]), _world_cycle_sim.MONTH_NAMES[month], year, nation],
			"type": "friendly",
			"age_group": group_id,
			"max_age": int(age_group["max_age"]),
			"year": year,
			"month": month,
			"roster_size": ROSTER_TARGET_SIZE,
			"nation": nation
		})

	var country: Dictionary = _country_database.get_country(nation)
	var assignments: Dictionary = country.get("tournament_assignments", {})
	for tournament_id in assignments.keys():
		var assignment: Dictionary = assignments[tournament_id]
		var age_group_id := _age_group_for_tournament_id(String(tournament_id))
		contexts.append({
			"id": "%s_tournament_%s" % [nation.to_lower().replace(" ", "_"), String(tournament_id)],
			"label": "%s | %s" % [String(assignment.get("tournament_name", tournament_id)), nation],
			"type": "tournament",
			"age_group": age_group_id,
			"max_age": _max_age_for_group(age_group_id),
			"year": year,
			"month": month,
			"roster_size": ROSTER_TARGET_SIZE,
			"nation": nation
		})
	return contexts

func _age_group_for_tournament_id(tournament_id: String) -> String:
	if tournament_id.contains("world_juniors"):
		return "u20"
	if tournament_id.contains("u18"):
		return "u18"
	return "senior"

func _max_age_for_group(age_group_id: String) -> int:
	for age_group_variant in WorldCycleSimulatorScript.AGE_GROUPS:
		var age_group: Dictionary = age_group_variant
		if String(age_group["id"]) == age_group_id:
			return int(age_group["max_age"])
	return 99

func _current_roster_context() -> Dictionary:
	if _pending_roster_contexts.is_empty() or _roster_context_option == null or _roster_context_option.selected < 0:
		return {}
	var context_id := String(_roster_context_option.get_item_metadata(_roster_context_option.selected))
	for context in _pending_roster_contexts:
		if String(context["id"]) == context_id:
			return context
	return {}

func _refresh_roster_picker_views() -> void:
	if _roster_picker_popup == null:
		return
	var context := _current_roster_context()
	var available_players := _build_roster_candidate_pool(context)
	_populate_roster_item_list(_roster_available_list, available_players)
	_populate_roster_item_list(_roster_short_list, _players_for_ids(_roster_shortlist_ids))
	_populate_roster_item_list(_roster_final_list, _players_for_ids(_roster_final_ids))
	_resize_roster_pool_width_to_content()
	_refresh_roster_compare_slots()
	_render_roster_summary(context)

func _build_roster_candidate_pool(context: Dictionary) -> Array:
	if context.is_empty():
		return []
	var players: Array = []
	var nation := String(context.get("nation", ""))
	var max_age := int(context.get("max_age", 99))
	for player in _player_pool:
		if player.nation != nation:
			continue
		if int(player.age) > max_age:
			continue
		if not _matches_roster_position_filter(player):
			continue
		players.append(player)
	players.sort_custom(func(a, b): return _roster_player_sort_predicate(a, b))
	return players

func _players_for_ids(ids: Array[int]) -> Array:
	var players: Array = []
	for player_id in ids:
		var player = _find_player_by_id(int(player_id))
		if player != null:
			players.append(player)
	players.sort_custom(func(a, b): return _roster_player_sort_predicate(a, b))
	return players

func _int_array_from_variant(value) -> Array[int]:
	var output: Array[int] = []
	if value is Array:
		for entry in value:
			output.append(int(entry))
	return output

func _load_roster_selection_for_context(context: Dictionary) -> void:
	var finalized: Dictionary = _finalized_rosters.get(String(context.get("id", "")), {})
	_roster_shortlist_ids = _int_array_from_variant(finalized.get("shortlist_ids", []))
	_roster_final_ids = _int_array_from_variant(finalized.get("roster_ids", []))

func _find_player_by_id(player_id: int):
	for player in _player_pool:
		if int(player.id) == player_id:
			return player
	return null

func _roster_player_sort_predicate(a, b) -> bool:
	var sort_id := _current_roster_sort_id()
	if sort_id.begins_with("stat:"):
		var stat_name := sort_id.substr(5)
		var va := float(a.get_attribute(stat_name))
		var vb := float(b.get_attribute(stat_name))
		if not is_equal_approx(va, vb):
			return va > vb
		return a.get_full_name() < b.get_full_name()
	if sort_id.begins_with("badge:"):
		var badge_id := sort_id.substr(6)
		var la := int(a.badge_levels.get(badge_id, 0))
		var lb := int(b.badge_levels.get(badge_id, 0))
		if la != lb:
			return la > lb
		if not is_equal_approx(float(a.current_ability), float(b.current_ability)):
			return float(a.current_ability) > float(b.current_ability)
		return a.get_full_name() < b.get_full_name()
	match sort_id:
		"position":
			if a.position != b.position:
				return a.position < b.position
		"ability_desc":
			if not is_equal_approx(float(a.current_ability), float(b.current_ability)):
				return float(a.current_ability) > float(b.current_ability)
		"badge_levels_desc":
			var badges_a := _total_badge_levels(a)
			var badges_b := _total_badge_levels(b)
			if badges_a != badges_b:
				return badges_a > badges_b
		_:
			pass
	return a.get_full_name() < b.get_full_name()

func _current_roster_sort_id() -> String:
	if _roster_sort_option == null or _roster_sort_option.selected < 0:
		return "name_asc"
	return String(_roster_sort_option.get_item_metadata(_roster_sort_option.selected))

func _current_roster_view_id() -> String:
	if _roster_view_option == null or _roster_view_option.selected < 0:
		return "badges"
	return String(_roster_view_option.get_item_metadata(_roster_view_option.selected))

func _current_roster_position_filter_id() -> String:
	if _roster_position_filter_option == null or _roster_position_filter_option.selected < 0:
		return "all"
	return String(_roster_position_filter_option.get_item_metadata(_roster_position_filter_option.selected))

func _matches_roster_position_filter(player) -> bool:
	var filter_id := _current_roster_position_filter_id()
	match filter_id:
		"all":
			return true
		"forward":
			return player.position in ["C", "LW", "RW"]
		"defense":
			return player.position in ["LD", "RD"]
		"goalie":
			return player.position == "G"
		_:
			return player.position == filter_id

func _total_badge_levels(player) -> int:
	var total := 0
	for badge_id in player.badge_levels.keys():
		total += int(player.badge_levels[badge_id])
	return total

func _latest_season_stats(player) -> Dictionary:
	if player.career_history.is_empty():
		return {}
	var latest: Dictionary = player.career_history[player.career_history.size() - 1]
	return {
		"year": latest.get("year", latest.get("age", "")),
		"league_name": latest.get("league_name", player.current_league_name),
		"games": latest.get("season_stats", {}).get("games", 0),
		"goals": latest.get("season_stats", {}).get("goals", 0),
		"assists": latest.get("season_stats", {}).get("assists", 0),
		"points": latest.get("season_stats", {}).get("points", 0)
	}

func _populate_roster_item_list(list: ItemList, players: Array) -> void:
	if list == null:
		return
	list.clear()
	var view_id := _current_roster_view_id()
	for player in players:
		var label := "%s | %s | Age %d" % [player.get_full_name(), player.position, player.age]
		if view_id == "year_stats":
			var latest := _latest_season_stats(player)
			label += " | %s | GP %d G %d A %d P %d" % [
				String(latest.get("league_name", player.current_league_name if player.current_league_name != "" else "No League")),
				int(latest.get("games", 0)),
				int(latest.get("goals", 0)),
				int(latest.get("assists", 0)),
				int(latest.get("points", 0))
			]
		else:
			var codes := BadgeLibrary.shorthand(player)
			label += " | Q %d | %s" % [int(round(float(player.current_ability))), codes if codes != "" else "no badges"]
		var sort_id := _current_roster_sort_id()
		if sort_id.begins_with("stat:"):
			label += " | %s %d" % [sort_id.substr(5).replace("_", "-").capitalize(), int(round(float(player.get_attribute(sort_id.substr(5)))))]
		list.add_item(label)
		list.set_item_metadata(list.item_count - 1, int(player.id))

func _resize_roster_pool_width_to_content() -> void:
	# Portrait layout stacks the lists vertically, so there is no width to fit.
	if _roster_content_split == null or _roster_available_list == null or _roster_content_split is VSplitContainer:
		return
	var longest_width := 0.0
	var item_font := _roster_available_list.get_theme_font("font")
	var item_font_size := _roster_available_list.get_theme_font_size("font_size")
	for item_index in range(_roster_available_list.item_count):
		var item_text := _roster_available_list.get_item_text(item_index)
		var text_width := 0.0
		if item_font != null:
			text_width = item_font.get_string_size(item_text, HORIZONTAL_ALIGNMENT_LEFT, -1, item_font_size).x
		else:
			text_width = float(item_text.length()) * 9.0
		longest_width = maxf(longest_width, text_width)
	var desired_width: int = int(ceil(longest_width + 72.0))
	_roster_content_split.split_offset = clampi(desired_width, 460, 920)

func _render_roster_summary(context: Dictionary) -> void:
	if context.is_empty():
		return
	var goalie_count := 0
	for player_id in _roster_final_ids:
		var player = _find_player_by_id(int(player_id))
		if player != null and player.position == "G":
			goalie_count += 1
	var finalized_key := String(context["id"])
	var finalized: Dictionary = _finalized_rosters.get(finalized_key, {})
	var lines: Array[String] = []
	lines.append("[b]%s[/b]" % String(context.get("label", "")))
	lines.append("Nation: %s | Age Group: %s" % [String(context.get("nation", "")), String(context.get("age_group", ""))])
	lines.append("Short List: %d | Roster: %d/%d | Goalies: %d/%d" % [
		_roster_shortlist_ids.size(),
		_roster_final_ids.size(),
		ROSTER_TARGET_SIZE,
		goalie_count,
		ROSTER_MIN_GOALIES
	])
	if finalized is Dictionary and not finalized.is_empty():
		lines.append("Finalized: Yes")
	else:
		lines.append("Finalized: No")
	_status_label.text = "Roster Picker | %s | Short List %d | Roster %d/%d | Goalies %d/%d" % [
		String(context.get("label", "")),
		_roster_shortlist_ids.size(),
		_roster_final_ids.size(),
		ROSTER_TARGET_SIZE,
		goalie_count,
		ROSTER_MIN_GOALIES
	]

func _on_roster_context_changed(_index: int) -> void:
	_load_roster_selection_for_context(_current_roster_context())
	_refresh_roster_picker_views()

func _on_roster_sort_changed(_index: int) -> void:
	_refresh_roster_picker_views()

func _on_roster_view_changed(_index: int) -> void:
	_refresh_roster_picker_views()

func _on_roster_position_filter_changed(_index: int) -> void:
	_refresh_roster_picker_views()

func _on_roster_list_item_activated(index: int, list_name: String) -> void:
	var list: ItemList = get(list_name) as ItemList
	if list == null or index < 0 or index >= list.item_count:
		return
	var player = _find_player_by_id(int(list.get_item_metadata(index)))
	if player != null:
		_open_player_card(player)

func _on_roster_card_button_pressed() -> void:
	var player = _find_player_by_id(_roster_last_player_id)
	if player == null:
		_status_label.text = "Tap a player first, then Player Card."
		return
	_open_player_card(player)

func _on_roster_list_item_clicked(index: int, _at_position: Vector2, mouse_button_index: int, list_name: String) -> void:
	var list: ItemList = get(list_name) as ItemList
	if list == null or index < 0 or index >= list.item_count:
		return
	var player_id := int(list.get_item_metadata(index))
	_roster_last_player_id = player_id
	if mouse_button_index == MOUSE_BUTTON_RIGHT:
		_roster_context_menu.clear()
		_roster_context_menu_state = {"list_name": list_name, "player_id": player_id}
		match list_name:
			"_roster_available_list":
				_roster_context_menu.add_item("Add To Short List", 1)
				_roster_context_menu.add_item("Add To Roster", 2)
			"_roster_short_list":
				_roster_context_menu.add_item("Add To Roster", 2)
				_roster_context_menu.add_item("Remove From Short List", 3)
			"_roster_final_list":
				_roster_context_menu.add_item("Remove From Roster", 4)
				_roster_context_menu.add_item("Add To Short List", 1)
		_roster_context_menu.add_separator()
		_roster_context_menu.add_item("Player Card", 5)
		_roster_context_menu.popup(Rect2(get_global_mouse_position(), Vector2(220, 10)))

func _get_roster_pool_drag_data(at_position: Vector2):
	if _roster_available_list == null:
		return null
	var item_index := _roster_available_list.get_item_at_position(at_position, true)
	if item_index < 0:
		return null
	_roster_available_list.select(item_index)
	var player_id := int(_roster_available_list.get_item_metadata(item_index))
	var player = _find_player_by_id(player_id)
	if player == null:
		return null
	var preview := Label.new()
	preview.text = "%s | %s" % [player.get_full_name(), player.position]
	_roster_available_list.set_drag_preview(preview)
	_status_label.text = "Dragging %s to a compare slot, shortlist, or roster." % player.get_full_name()
	return {
		"type": "roster_pool_player",
		"player_id": player_id
	}

func _get_empty_drag_data(_at_position: Vector2):
	return null

func _reject_drag_drop(_at_position: Vector2, _data) -> bool:
	return false

func _drop_roster_pool_drag_data(_at_position: Vector2, _data) -> void:
	pass

func _can_drop_roster_compare_slot(_at_position: Vector2, data, _compare_slot_index: int) -> bool:
	return data is Dictionary and String(data.get("type", "")) == "roster_pool_player"

func _drop_roster_compare_slot(_at_position: Vector2, data, compare_slot_index: int) -> void:
	if compare_slot_index < 0 or compare_slot_index >= _roster_compare_player_ids.size():
		return
	if not (data is Dictionary):
		return
	_roster_compare_player_ids[compare_slot_index] = int(data.get("player_id", -1))
	_refresh_roster_compare_slots()
	var player = _find_player_by_id(_roster_compare_player_ids[compare_slot_index])
	if player != null:
		_status_label.text = "Placed %s into compare slot %d." % [player.get_full_name(), compare_slot_index + 1]

func _refresh_roster_compare_slots() -> void:
	for compare_slot_index in range(min(_roster_compare_outputs.size(), _roster_compare_player_ids.size())):
		var title := _roster_compare_titles[compare_slot_index] if compare_slot_index < _roster_compare_titles.size() else null
		var output := _roster_compare_outputs[compare_slot_index]
		var player_id := _roster_compare_player_ids[compare_slot_index]
		if output == null:
			continue
		if player_id <= 0:
			if title != null:
				title.visible = true
			output.text = "Drag a player from the nation pool here."
			continue
		var player = _find_player_by_id(player_id)
		if player == null:
			if title != null:
				title.visible = true
			output.text = "Player no longer available."
			continue
		if title != null:
			title.visible = false
		var lines: Array[String] = []
		lines.append("[b]%s[/b]" % player.get_full_name())
		lines.append("%s | Age %d | %s" % [player.position, player.age, player.nation])
		lines.append("Ability %.1f | Badge Levels %d" % [float(player.current_ability), _total_badge_levels(player)])
		lines.append(player.get_trait_summary())
		output.text = "\n".join(lines)

func _on_roster_context_menu_pressed(action_id: int) -> void:
	var player_id := int(_roster_context_menu_state.get("player_id", -1))
	if player_id <= 0:
		return
	match action_id:
		1:
			_add_player_to_shortlist(player_id)
		2:
			_add_player_to_roster(player_id)
		3:
			_remove_player_from_shortlist(player_id)
		4:
			_remove_player_from_roster(player_id)
		5:
			var player = _find_player_by_id(player_id)
			if player != null:
				_open_player_card(player)
	_refresh_roster_picker_views()

func _add_player_to_shortlist(player_id: int) -> void:
	if not _roster_shortlist_ids.has(player_id):
		_roster_shortlist_ids.append(player_id)

func _add_player_to_roster(player_id: int) -> void:
	if not _roster_shortlist_ids.has(player_id):
		_roster_shortlist_ids.append(player_id)
	if not _roster_final_ids.has(player_id):
		_roster_final_ids.append(player_id)

func _remove_player_from_shortlist(player_id: int) -> void:
	_roster_shortlist_ids.erase(player_id)

func _remove_player_from_roster(player_id: int) -> void:
	_roster_final_ids.erase(player_id)

func _selected_player_id_from_list(list: ItemList) -> int:
	if list == null:
		return -1
	var selected := list.get_selected_items()
	if selected.is_empty():
		return -1
	return int(list.get_item_metadata(int(selected[0])))

func _on_add_selected_to_short_list_pressed() -> void:
	var player_id := _selected_player_id_from_list(_roster_available_list)
	if player_id > 0:
		_add_player_to_shortlist(player_id)
	_refresh_roster_picker_views()

func _on_add_selected_to_roster_pressed() -> void:
	var player_id := _selected_player_id_from_list(_roster_available_list)
	if player_id <= 0:
		player_id = _selected_player_id_from_list(_roster_short_list)
	if player_id > 0:
		_add_player_to_roster(player_id)
	_refresh_roster_picker_views()

func _on_remove_selected_roster_entry_pressed() -> void:
	var player_id := _selected_player_id_from_list(_roster_final_list)
	if player_id > 0:
		_remove_player_from_roster(player_id)
		_refresh_roster_picker_views()
		return
	player_id = _selected_player_id_from_list(_roster_short_list)
	if player_id > 0:
		_remove_player_from_shortlist(player_id)
	_refresh_roster_picker_views()

func _on_finalize_roster_pressed() -> void:
	var context := _current_roster_context()
	if context.is_empty():
		_status_label.text = "No roster context selected."
		return
	if _roster_final_ids.size() != ROSTER_TARGET_SIZE:
		_status_label.text = "Roster must have exactly %d players." % ROSTER_TARGET_SIZE
		return
	var goalie_count := 0
	for player_id in _roster_final_ids:
		var player = _find_player_by_id(int(player_id))
		if player != null and player.position == "G":
			goalie_count += 1
	if goalie_count < ROSTER_MIN_GOALIES:
		_status_label.text = "Roster needs at least %d goalies." % ROSTER_MIN_GOALIES
		return
	_finalized_rosters[String(context["id"])] = {
		"context": context.duplicate(true),
		"shortlist_ids": _roster_shortlist_ids.duplicate(),
		"roster_ids": _roster_final_ids.duplicate()
	}
	if not _world_state.is_empty():
		var finalized: Dictionary = _world_state.get("finalized_rosters", {}).duplicate(true)
		finalized[String(context["id"])] = _finalized_rosters[String(context["id"])].duplicate(true)
		_world_state["finalized_rosters"] = finalized
	_refresh_roster_picker_views()
	_status_label.text = "Finalized roster for %s." % String(context.get("label", "selected context"))

func _build_ice_grid() -> void:
	var locations := TestGameSimulatorScript.GRID_LOCATIONS
	for i in range(locations.size()):
		var button := Button.new()
		button.custom_minimum_size = Vector2(260, 180)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.clip_text = false
		button.text = "State Overview"
		button.pressed.connect(_on_grid_cell_pressed.bind(String(locations[i])))
		_ice_grid.add_child(button)
		_grid_buttons.append(button)

func _on_grid_cell_pressed(location: String) -> void:
	_selected_grid_location = location
	_render_selected_cell_detail()
	_cell_detail_popup.popup_centered_ratio(0.55)

func _refresh_game_preview() -> void:
	if _game_state.is_empty():
		return

	var pending := _game_sim.ensure_pending_event(_game_state)
	var cells := _game_sim.build_grid_snapshot(_game_state)
	var score: Dictionary = _game_state["score"]
	_score_label.text = "%s %d - %d %s" % [
		_game_state["home_nation"],
		int(score["home"]),
		int(score["away"]),
		_game_state["away_nation"]
	]
	var current_state := String(_game_state.get("current_state", "faceoff")).to_upper()
	var current_zone := String(_game_state.get("state_context", {}).get("zone", "neutral")).to_upper()
	_current_event_label.text = "%s | %s possession | Zone %s | Pending Event %d" % [
		current_state,
		String(pending["team_with_puck"]).to_upper(),
		current_zone,
		int(_game_state["event_number"]) + 1
	]
	_render_grid_from_cells(cells)
	if _selected_grid_location == "":
		_selected_grid_location = "state_overview"
	if _cell_detail_popup.visible:
		_render_selected_cell_detail()

func _push_game_snapshot() -> void:
	if _game_state.is_empty():
		return
	_game_history.append(_game_state.duplicate(true))

func _update_game_control_state() -> void:
	var has_game := not _game_state.is_empty()
	_advance_event_button.disabled = not has_game
	_back_event_button.disabled = not has_game or _game_history.is_empty()
	_forward_event_button.disabled = not has_game or _future_game_history.is_empty()

func _render_grid() -> void:
	_render_grid_from_cells(_game_sim.build_grid_snapshot(_game_state))

func _render_grid_from_cells(cells: Array[Dictionary]) -> void:
	for i in range(min(cells.size(), _grid_buttons.size())):
		var cell: Dictionary = cells[i]
		var button := _grid_buttons[i]
		var lines: Array[String] = []
		lines.append(_short_cell_label(String(cell["location"])))
		if bool(cell["has_puck"]):
			lines.append("[PUCK]")
		lines.append("H: %d" % cell["home_players"].size())
		lines.append("A: %d" % cell["away_players"].size())
		button.text = "\n".join(lines)
		button.disabled = false

func _short_cell_label(location: String) -> String:
	if location == "state_overview":
		return "State Overview"
	match location:
		"neutral_left":
			return "Neutral L"
		"neutral_center_left":
			return "N Mid L"
		"neutral_center_middle":
			return "N Mid M"
		"neutral_center_right":
			return "N Mid R"
		"neutral_away_left":
			return "N Away L"
		"neutral_away_middle":
			return "N Away M"
		"neutral_away_right":
			return "N Away R"
		"neutral_home_left":
			return "N Home L"
		"neutral_home_middle":
			return "N Home M"
		"neutral_home_right":
			return "N Home R"
		"away_high_left":
			return "Away High L"
		"away_high_middle":
			return "Away High M"
		"away_high_right":
			return "Away High R"
		"away_mid_left":
			return "Away Low L"
		"away_mid_slot":
			return "Away Slot"
		"away_mid_right":
			return "Away Low R"
		"away_behind_net_left":
			return "Away Net L"
		"away_behind_net_middle":
			return "Away Net M"
		"away_behind_net_right":
			return "Away Net R"
		"home_high_left":
			return "Home High L"
		"home_high_middle":
			return "Home High M"
		"home_high_right":
			return "Home High R"
		"home_mid_left":
			return "Home Low L"
		"home_mid_slot":
			return "Home Slot"
		"home_mid_right":
			return "Home Low R"
		"home_behind_net_left":
			return "Home Net L"
		"home_behind_net_middle":
			return "Home Net M"
		"home_behind_net_right":
			return "Home Net R"
		_:
			return location

func _display_location_label(location: String) -> String:
	return _short_cell_label(location).replace(" L", " Left").replace(" M", " Mid").replace(" R", " Right")

func _short_player_list(players: Array) -> String:
	if players.is_empty():
		return "-"
	var names: Array[String] = []
	for player_label in players.slice(0, 2):
		names.append(String(player_label))
	if players.size() > 2:
		names.append("+%d more" % (players.size() - 2))
	return ", ".join(names)

func _render_selected_cell_detail() -> void:
	if _game_state.is_empty() or _selected_grid_location == "":
		_cell_detail_popup_output.text = "Click a cell to inspect the pending event."
		return

	var cells := _game_sim.build_grid_snapshot(_game_state)
	for cell in cells:
		if String(cell["location"]) != _selected_grid_location:
			continue
		var lines: Array[String] = []
		lines.append("[b]%s[/b]" % _short_cell_label(String(cell["location"])))
		lines.append("State: %s" % String(_game_state.get("current_state", "faceoff")).capitalize())
		lines.append("Context: %s" % String(cell["defense_location"]))
		lines.append("Home: %s" % _short_player_list(cell["home_players"]))
		lines.append("Away: %s" % _short_player_list(cell["away_players"]))
		lines.append("")
		lines.append("[b]Resolved Event Log[/b]")
		var recent_events: Array = _game_state.get("log", [])
		if recent_events.is_empty():
			lines.append("No resolved events yet.")
		else:
			for event_text in recent_events.slice(max(recent_events.size() - 4, 0), recent_events.size()):
				lines.append(String(event_text))
				lines.append("")
		if bool(cell["active"]):
			lines.append("[b]Pending Event Preview[/b]")
			var analysis: Dictionary = cell["analysis"]
			lines.append("Carrier: %s" % String(analysis["carrier"]))
			lines.append("Primary Defender: %s" % String(analysis["defender"]))
			lines.append("")
			for row in analysis["rows"]:
				lines.append("[b]%s[/b] | Choice %.1f%% | Success est %.1f%%" % [
					String(row["label"]),
					float(row["action_probability"]),
					float(row["success_probability"])
				])
				lines.append("Weight %.1f | Off %.1f | Def %.1f" % [
					float(row["action_weight"]),
					float(row["offense_score"]),
					float(row["defense_score"])
				])
				lines.append(String(row["weight_formula"]))
				lines.append(String(row["offense_formula"]))
				lines.append(String(row["defense_formula"]))
				lines.append("")
		else:
			lines.append("No pending puck battle in this cell right now.")
		_cell_detail_popup_output.text = "\n".join(lines)
		return
	_cell_detail_popup_output.text = "Cell not found."

func _build_event_history_text() -> String:
	if _game_state.is_empty():
		return "Test game event log will appear here."

	var lines: Array[String] = []
	lines.append("[b]Resolved Events[/b]")
	lines.append("")
	if _game_state["log"].is_empty():
		lines.append("No events resolved yet.")
		lines.append("")
	else:
		for event_text in _game_state["log"]:
			lines.append(String(event_text))
			lines.append("")

	lines.append("[b]Opening Setup[/b]")
	lines.append("State-based sim active.")
	lines.append("Opening event is a center-ice faceoff.")
	lines.append("No puck-location or player-location grid is used by the simulator.")
	return "\n".join(lines)

func _build_match_lab_popups() -> void:
	_match_lab_popup = AcceptDialog.new()
	_match_lab_popup.title = "Match Lab Setup"
	_match_lab_popup.size = Vector2i(980, 720)
	_match_lab_popup.get_ok_button().text = "Run Series"
	_match_lab_popup.confirmed.connect(_on_match_lab_confirmed)
	add_child(_match_lab_popup)

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 16
	root.offset_top = 16
	root.offset_right = -16
	root.offset_bottom = -54
	root.add_theme_constant_override("separation", 10)
	_match_lab_popup.add_child(root)

	var intro := Label.new()
	intro.text = "Set a quality from 0-100 for each position. Higher quality raises stats and badge generation. Quality 100 gives max stats and max-level badges."
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(intro)

	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 8)
	root.add_child(controls)

	var match_label := Label.new()
	match_label.text = "Matches"
	controls.add_child(match_label)

	_match_lab_match_count = SpinBox.new()
	_match_lab_match_count.min_value = 1
	_match_lab_match_count.max_value = 500
	_match_lab_match_count.step = 1
	_match_lab_match_count.value = 50
	_match_lab_match_count.custom_minimum_size = Vector2(120, 0)
	controls.add_child(_match_lab_match_count)

	var teams_row := HBoxContainer.new()
	teams_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	teams_row.add_theme_constant_override("separation", 12)
	root.add_child(teams_row)

	teams_row.add_child(_build_match_lab_team_panel("Home Team", _match_lab_home_inputs))
	teams_row.add_child(_build_match_lab_team_panel("Away Team", _match_lab_away_inputs))

	_match_lab_results_popup = AcceptDialog.new()
	_match_lab_results_popup.title = "Match Lab Results"
	_match_lab_results_popup.size = Vector2i(1100, 760)
	add_child(_match_lab_results_popup)

	_match_lab_results_output = RichTextLabel.new()
	_match_lab_results_output.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_match_lab_results_output.offset_left = 16
	_match_lab_results_output.offset_top = 16
	_match_lab_results_output.offset_right = -16
	_match_lab_results_output.offset_bottom = -54
	_match_lab_results_output.bbcode_enabled = true
	_match_lab_results_output.text = "Run a series to see aggregate data."
	_match_lab_results_popup.add_child(_match_lab_results_output)

func _build_match_lab_team_panel(title: String, target_inputs: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	var title_label := Label.new()
	title_label.text = title
	title_label.add_theme_font_size_override("font_size", 18)
	vbox.add_child(title_label)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(grid)

	for match_lab_position in MATCH_LAB_POSITIONS:
		var pos_label := Label.new()
		pos_label.text = match_lab_position
		grid.add_child(pos_label)

		var spin := SpinBox.new()
		spin.min_value = 0
		spin.max_value = 100
		spin.step = 1
		spin.value = 50
		spin.custom_minimum_size = Vector2(120, 0)
		grid.add_child(spin)
		target_inputs[match_lab_position] = spin

	return panel

func _on_match_lab_confirmed() -> void:
	var home_quality := _read_match_lab_inputs(_match_lab_home_inputs)
	var away_quality := _read_match_lab_inputs(_match_lab_away_inputs)
	var match_count := int(_match_lab_match_count.value)
	var report := _game_sim.run_quality_debug_series(home_quality, away_quality, match_count)
	var report_text := _format_match_lab_report(report)
	var saved_path := _save_match_lab_report(report, report_text)
	if saved_path != "":
		report_text += "\n\n[b]Saved Report[/b]\n%s" % saved_path
	_match_lab_results_output.text = report_text
	_match_lab_results_popup.popup_centered_ratio(0.82)
	_status_label.text = "Match Lab complete. Ran %d matches.%s" % [
		match_count,
		"" if saved_path == "" else " Saved to %s." % saved_path
	]

func _read_match_lab_inputs(input_map: Dictionary) -> Dictionary:
	var values := {}
	for match_lab_position in MATCH_LAB_POSITIONS:
		values[match_lab_position] = int((input_map[match_lab_position] as SpinBox).value)
	return values

func _format_match_lab_report(report: Dictionary) -> String:
	var lines: Array[String] = []
	lines.append("[b]Match Lab Results[/b]")
	lines.append("Matches: %d | Events per match: %d" % [int(report["match_count"]), int(report["event_count"])])
	lines.append("Score Total: Home %d - %d Away | Goal Diff %+d" % [
		int(report["home_total_goals"]),
		int(report["away_total_goals"]),
		int(report["goal_differential"])
	])
	lines.append("")
	lines.append("[b]Goal Origins[/b]")
	var goal_origins: Dictionary = report["goal_origin_counts"]
	if goal_origins.is_empty():
		lines.append("No goals recorded.")
	else:
		for origin in goal_origins.keys():
			lines.append("%s: %d" % [String(origin), int(goal_origins[origin])])
	lines.append("")
	lines.append("[b]Home Team[/b]")
	lines.append_array(_format_match_lab_team(report["home_team"], report["home_player_totals"]))
	lines.append("")
	lines.append("[b]Away Team[/b]")
	lines.append_array(_format_match_lab_team(report["away_team"], report["away_player_totals"]))
	return "\n".join(lines)

func _save_match_lab_report(report: Dictionary, summary_text: String) -> String:
	var directory_path := "user://debug_reports"
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory_path)) != OK and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(directory_path)):
		return ""
	var stamp := Time.get_datetime_dict_from_system()
	var filename := "match_lab_%04d%02d%02d_%02d%02d%02d.txt" % [
		int(stamp["year"]),
		int(stamp["month"]),
		int(stamp["day"]),
		int(stamp["hour"]),
		int(stamp["minute"]),
		int(stamp["second"])
	]
	var file_path := "%s/%s" % [directory_path, filename]
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(_format_match_lab_report_file(report, summary_text))
	file.close()
	return ProjectSettings.globalize_path(file_path)

func _persist_debug_world_save() -> void:
	if _world_state.is_empty():
		return
	var save_path := _active_save_path()
	var save_name := _active_save_name()
	_save_game_manager.save_world(save_path, _world_state, _player_pool, _country_database, save_name)

func _boot_from_app_state() -> void:
	var boot_request: Dictionary = AppState.consume_boot_request()
	var mode := String(boot_request.get("mode", ""))
	match mode:
		"new_game":
			AppState.active_save_path = String(boot_request.get("save_path", _save_game_manager.create_new_save_path()))
			AppState.active_save_name = String(boot_request.get("save_name", "New Game"))
			await _generate_new_world_batch_with_progress()
		"load_save":
			var save_path := String(boot_request.get("save_path", ""))
			if save_path == "":
				_status_label.text = "No save path was provided."
				return
			var load_result: Dictionary = _save_game_manager.load_world(save_path, _country_database)
			if load_result.is_empty():
				_status_label.text = "Failed to load save from %s." % save_path
				return
			AppState.active_save_path = save_path
			var metadata: Dictionary = load_result.get("metadata", {})
			AppState.active_save_name = String(metadata.get("save_name", save_path.get_file().get_basename()))
			_world_state = load_result.get("world_state", {}).duplicate(true)
			_player_pool = load_result.get("player_pool", []).duplicate(true)
			_refresh_pending_roster_contexts()
			_refresh_player_pool_list()
			if not _filtered_player_indices.is_empty():
				_select_player(0)
			_status_label.text = "Loaded %s. World date: %s %d." % [
				AppState.active_save_name,
				_world_cycle_sim.MONTH_NAMES[int(_world_state.get("month", 1))],
				int(_world_state.get("year", 2026))
			]

func _active_save_path() -> String:
	if AppState.active_save_path != "":
		return AppState.active_save_path
	AppState.active_save_path = _save_game_manager.create_new_save_path()
	return AppState.active_save_path

func _active_save_name() -> String:
	if AppState.active_save_name != "":
		return AppState.active_save_name
	AppState.active_save_name = "Debug World Save"
	return AppState.active_save_name

func _format_match_lab_report_file(report: Dictionary, summary_text: String) -> String:
	var lines: Array[String] = []
	lines.append("MATCH LAB REPORT")
	lines.append(summary_text.replace("[b]", "").replace("[/b]", ""))
	lines.append("")
	lines.append("MATCH LOGS")
	lines.append("")
	for match_report in report.get("matches", []):
		lines.append("Match %02d | Home %d - %d Away" % [
			int(match_report.get("index", 0)),
			int(match_report.get("home_score", 0)),
			int(match_report.get("away_score", 0))
		])
		var match_origins: Dictionary = match_report.get("goal_origin_counts", {})
		if not match_origins.is_empty():
			lines.append("Goal Origins:")
			for origin in match_origins.keys():
				lines.append("- %s: %d" % [String(origin), int(match_origins[origin])])
		var goal_events: Array = match_report.get("goal_events", [])
		if not goal_events.is_empty():
			lines.append("Goal Events:")
			for event in goal_events:
				var assists_raw: Array = event.get("assists", [])
				var assist_names: Array[String] = []
				for assist in assists_raw:
					assist_names.append(String(assist))
				lines.append("- %s goal by %s | Assists: %s | Origin: %s" % [
					String(event.get("team", "")).capitalize(),
					String(event.get("scorer", "")),
					"None" if assist_names.is_empty() else ", ".join(assist_names),
					String(event.get("origin", ""))
				])
		lines.append("Resolved Events:")
		for entry in match_report.get("log", []):
			lines.append(String(entry))
		lines.append("")
	return "\n".join(lines)

func _format_match_lab_team(team: Array, totals: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	for player in team:
		var stats: Dictionary = totals.get(int(player.id), {})
		lines.append("%s | %s | Quality %d | G %d A %d | %s | %s" % [
			player.position,
			player.get_full_name(),
			int(player.debug_quality),
			int(stats.get("goals", 0)),
			int(stats.get("assists", 0)),
			player.get_badge_slot_summary(),
			player.get_trait_summary()
		])
		lines.append("Stats: %s" % player.get_stat_line())
		lines.append("")
	return lines
