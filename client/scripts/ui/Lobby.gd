class_name LobbyUI
extends Control
## SGC Mission Briefing Terminal & Netcode Lobby UI.
## Handles Host/Join actions, operative class selection, and squad roster updates.

@onready var mission_option_button: OptionButton = %MissionOptionButton
@onready var mission_description_label: Label = %MissionDescriptionLabel

@onready var player_name_edit: LineEdit = %PlayerNameEdit
@onready var class_option_button: OptionButton = %ClassOptionButton
@onready var class_desc_label: Label = %ClassDescLabel
@onready var host_button: Button = %HostButton
@onready var join_button: Button = %JoinButton
@onready var ip_address_edit: LineEdit = %IpAddressEdit
@onready var start_game_button: Button = %StartGameButton
@onready var start_fresh_campaign_button: Button = %StartFreshCampaignButton if has_node("%StartFreshCampaignButton") else null
@onready var status_label: Label = %StatusLabel
@onready var roster_list: ItemList = %RosterList
@onready var difficulty_option_button: OptionButton = %DifficultyOptionButton
@onready var difficulty_description_label: Label = %DifficultyDescriptionLabel
@onready var keybindings_button: Button = %KeybindingsButton if has_node("%KeybindingsButton") else null
@onready var keybindings_modal: KeybindingsModal = $KeybindingsModal if has_node("KeybindingsModal") else null


var _network_manager: SGCNetworkManager = null
var _campaign_manager: Node = null
var _asset_credits: AssetCreditsDialog = null


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_setup_class_options()
	_setup_difficulty_options()
	_setup_mission_options()
	_connect_network_signals()
	_update_ui_state()

	# Button handlers
	host_button.pressed.connect(_on_host_pressed)
	join_button.pressed.connect(_on_join_pressed)
	start_game_button.pressed.connect(_on_start_game_pressed)
	if start_fresh_campaign_button != null:
		start_fresh_campaign_button.pressed.connect(_on_start_fresh_campaign_pressed)
	class_option_button.item_selected.connect(_on_class_selected)
	mission_option_button.item_selected.connect(_on_mission_selected)
	difficulty_option_button.item_selected.connect(_on_difficulty_selected)
	player_name_edit.text_changed.connect(_on_name_changed)
	if keybindings_button != null:
		keybindings_button.pressed.connect(_on_keybindings_pressed)
	if keybindings_modal != null:
		keybindings_modal.visible = false
	_asset_credits = AssetCreditsDialog.new()
	_asset_credits.name = "AssetCreditsDialog"
	add_child(_asset_credits)
	%AssetCreditsButton.pressed.connect(_asset_credits.open)


func _setup_class_options() -> void:
	class_option_button.clear()
	var net := get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	var classes := [
		SGCNetworkManager.CLASS_SG3_HEAVY,
		SGCNetworkManager.CLASS_CARTER_TECH,
		SGCNetworkManager.CLASS_ONEILL_RECON,
		SGCNetworkManager.CLASS_TEALC_JAFFA
	]

	for i in range(classes.size()):
		var c_id: String = classes[i]
		var info: Dictionary = SGCNetworkManager.CLASS_PROFILES[c_id]
		class_option_button.add_item(info["name"], i)
		class_option_button.set_item_metadata(i, c_id)

	var saved_index := classes.find(net.selected_class_id) if net != null else -1
	var selected_index := maxi(0, saved_index)
	class_option_button.select(selected_index)
	_update_class_description(classes[selected_index])


func _setup_difficulty_options() -> void:
	difficulty_option_button.clear()
	for tier: int in range(SGCNetworkManager.DIFFICULTY_NAMES.size()):
		difficulty_option_button.add_item(SGCNetworkManager.DIFFICULTY_NAMES[tier], tier)
	_sync_difficulty_selection()


func _sync_difficulty_selection() -> void:
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	var tier: int = net.mission_difficulty if net != null else SGCNetworkManager.DIFFICULTY_EASY
	var mission_id: String = net.selected_mission_id if net != null else SGCNetworkManager.MISSION_SGC_DEFENSE
	difficulty_option_button.select(tier)
	difficulty_option_button.get_parent().visible = net == null or mission_id not in [SGCNetworkManager.MISSION_SGC_UAT, SGCNetworkManager.MISSION_TIMED_EXTRACTION, SGCNetworkManager.MISSION_ALARM_ESCAPE]
	if mission_id != SGCNetworkManager.MISSION_SGC_DEFENSE and MissionDifficulty.supports_difficulty_selection(mission_id):
		difficulty_description_label.text = MissionDifficulty.offworld_description(tier)
	else:
		difficulty_description_label.text = SGCNetworkManager.DIFFICULTY_DESCRIPTIONS[tier]
	if net != null and net.is_in_active_session() and not net.is_server:
		difficulty_description_label.text += "\nMission mode is selected by the host."


func _on_difficulty_selected(index: int) -> void:
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null:
		net.set_mission_difficulty(difficulty_option_button.get_item_id(index))
	_sync_difficulty_selection()


func _on_mission_settings_changed(_tier: int) -> void:
	_sync_difficulty_selection()
	_update_ui_state()


func _update_class_description(c_id: String) -> void:
	var info: Dictionary = SGCNetworkManager.CLASS_PROFILES[c_id]
	class_desc_label.text = "Primary  %s\nSidearm  %s\n%.0f HP  ·  %.1f m/s base speed\n%s\nShared kit  %d claymores, %d smoke grenades, %d deployable shield" % [
		WeaponBase.DISPLAY_NAMES[info.primary],
		WeaponBase.DISPLAY_NAMES[info.secondary],
		info.health,
		info.speed,
		info.desc,
		PlayerController3D.MAX_CLAYMORE_CHARGES,
		PlayerController3D.MAX_SMOKE_GRENADES,
		PlayerController3D.MAX_DEPLOYABLE_SHIELDS,
	]


func _connect_network_signals() -> void:
	_network_manager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if _network_manager == null:
		return
	_network_manager.mission_selection_changed.connect(_on_mission_selection_changed)
	_network_manager.mission_settings_changed.connect(_on_mission_settings_changed)
	_network_manager.server_started.connect(_on_server_started)
	_network_manager.connection_succeeded.connect(_on_connection_succeeded)
	_network_manager.connection_failed.connect(_on_connection_failed)
	_network_manager.server_disconnected.connect(_on_server_disconnected)
	_network_manager.player_list_updated.connect(_refresh_roster)
	_campaign_manager = get_node_or_null("/root/CampaignManager")
	if _campaign_manager != null:
		if _campaign_manager.has_signal(&"campaign_state_synced") and not _campaign_manager.is_connected(&"campaign_state_synced", _on_campaign_state_changed):
			_campaign_manager.connect(&"campaign_state_synced", _on_campaign_state_changed)
		if _campaign_manager.has_signal(&"campaign_reset_event") and not _campaign_manager.is_connected(&"campaign_reset_event", _on_campaign_state_changed):
			_campaign_manager.connect(&"campaign_reset_event", _on_campaign_state_changed)


func _on_campaign_state_changed() -> void:
	if not is_inside_tree():
		return
	_update_ui_state()


func _exit_tree() -> void:
	if is_instance_valid(_campaign_manager):
		if _campaign_manager.has_signal(&"campaign_state_synced") and _campaign_manager.is_connected(&"campaign_state_synced", _on_campaign_state_changed):
			_campaign_manager.disconnect(&"campaign_state_synced", _on_campaign_state_changed)
		if _campaign_manager.has_signal(&"campaign_reset_event") and _campaign_manager.is_connected(&"campaign_reset_event", _on_campaign_state_changed):
			_campaign_manager.disconnect(&"campaign_reset_event", _on_campaign_state_changed)
	_campaign_manager = null
	if not is_instance_valid(_network_manager):
		return
	var connections: Array[Dictionary] = [
		{"signal": _network_manager.mission_selection_changed, "callback": _on_mission_selection_changed},
		{"signal": _network_manager.mission_settings_changed, "callback": _on_mission_settings_changed},
		{"signal": _network_manager.server_started, "callback": _on_server_started},
		{"signal": _network_manager.connection_succeeded, "callback": _on_connection_succeeded},
		{"signal": _network_manager.connection_failed, "callback": _on_connection_failed},
		{"signal": _network_manager.server_disconnected, "callback": _on_server_disconnected},
		{"signal": _network_manager.player_list_updated, "callback": _refresh_roster}
	]
	for connection: Dictionary in connections:
		var source: Signal = connection.signal
		var callback: Callable = connection.callback
		if source.is_connected(callback):
			source.disconnect(callback)
	_network_manager = null


func _on_server_started() -> void:
	status_label.text = "SGC Command Base active on port %d. Waiting for squad..." % _network_manager.server_port
	_update_ui_state()


func _on_connection_succeeded() -> void:
	status_label.text = "Connected to SGC Command Base. Awaiting mission dispatch..."
	_update_ui_state()


func _on_connection_failed() -> void:
	status_label.text = "Connection failed. Check target IP and firewall."
	_update_ui_state()


func _on_server_disconnected() -> void:
	status_label.text = "Disconnected from command base."
	_update_ui_state()


func _on_host_pressed() -> void:
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net == null:
		return
	net.player_name = player_name_edit.text.strip_edges()
	if net.player_name.is_empty():
		net.player_name = "O'Neill"
	net.host_game()
	_refresh_roster()


func _on_join_pressed() -> void:
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net == null:
		return
	var ip := ip_address_edit.text.strip_edges()
	if ip.is_empty():
		ip = "127.0.0.1"
	net.player_name = player_name_edit.text.strip_edges()
	if net.player_name.is_empty():
		net.player_name = "Scotty"
	status_label.text = "Establishing sub-space link to %s..." % ip
	net.join_game(ip)


func _on_class_selected(index: int) -> void:
	var c_id: String = class_option_button.get_item_metadata(index) as String
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null:
		net.selected_class_id = c_id
	_update_class_description(c_id)


func _on_name_changed(new_name: String) -> void:
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null:
		net.player_name = new_name


func _on_start_game_pressed() -> void:
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and net.is_server:
		var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
		if net.selected_mission_id == SGCNetworkManager.MISSION_CAMPAIGN_OPERATION:
			if campaign_mgr != null:
				var active_unfinished: bool = bool(campaign_mgr.get("is_campaign_active")) and not bool(campaign_mgr.get("campaign_completed"))
				if not active_unfinished:
					if campaign_mgr.has_method(&"has_saved_campaign") and bool(campaign_mgr.call(&"has_saved_campaign")):
						campaign_mgr.call(&"resume_saved_campaign")
					else:
						campaign_mgr.call(&"start_campaign", null, net.mission_difficulty, net.run_seed, net.selected_modifiers)
		elif campaign_mgr != null and bool(campaign_mgr.get("is_campaign_active")) and campaign_mgr.has_method(&"deactivate_without_deleting_save"):
			campaign_mgr.call(&"deactivate_without_deleting_save")
		net.request_start_game()


func _on_start_fresh_campaign_pressed() -> void:
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and net.is_in_active_session() and not net.is_server:
		return
	var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
	if campaign_mgr != null and campaign_mgr.has_method(&"reset_campaign"):
		campaign_mgr.call(&"reset_campaign")
	status_label.text = "Saved campaign cleared (career records kept). Choose difficulty and launch."
	_update_ui_state()


func open_keybindings() -> void:
	if keybindings_modal != null:
		keybindings_modal.open_modal()


func _on_keybindings_pressed() -> void:
	open_keybindings()


func _refresh_roster() -> void:
	roster_list.clear()
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net == null:
		return

	for peer_id: int in net.peers:
		var p_info: Dictionary = net.peers[peer_id]
		var c_name: String = SGCNetworkManager.CLASS_PROFILES.get(p_info.get("class_id", ""), {}).get("name", "Operative")
		var entry := "Operative %s [ID %d] - %s" % [p_info.get("name", "Soldier"), peer_id, c_name]
		if peer_id == 1:
			entry += " (Host / Commander)"
		roster_list.add_item(entry)

	_update_ui_state()


func _update_ui_state() -> void:
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	var is_connected: bool = (net != null and net.is_in_active_session())
	var is_server: bool = (net != null and net.is_server)

	var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
	var mission_id: String = net.selected_mission_id if net != null else SGCNetworkManager.MISSION_SGC_DEFENSE
	var supports_diff: bool = net == null or MissionDifficulty.supports_difficulty_selection(mission_id)
	var has_disk_save: bool = (
		mission_id == SGCNetworkManager.MISSION_CAMPAIGN_OPERATION
		and (not is_connected or is_server)
		and campaign_mgr != null
		and campaign_mgr.has_method(&"has_saved_campaign")
		and bool(campaign_mgr.call(&"has_saved_campaign"))
	)
	var resuming_campaign: bool = (
		mission_id == SGCNetworkManager.MISSION_CAMPAIGN_OPERATION
		and campaign_mgr != null
		and (
			(bool(campaign_mgr.get("is_campaign_active")) and not bool(campaign_mgr.get("campaign_completed")))
			or has_disk_save
		)
	)
	host_button.disabled = is_connected
	join_button.disabled = is_connected
	var launch_row: Control = start_game_button.get_parent() as Control
	if launch_row != null and launch_row.name == "LaunchHBox":
		launch_row.visible = is_server
	start_game_button.visible = is_server
	start_game_button.disabled = not is_server
	if start_fresh_campaign_button != null:
		start_fresh_campaign_button.visible = is_server and resuming_campaign
		start_fresh_campaign_button.disabled = not is_server or (net != null and net.mission_started)
	mission_option_button.disabled = (is_connected and not is_server) or (net != null and net.mission_started)
	difficulty_option_button.disabled = (
		(is_connected and not is_server)
		or (net != null and net.mission_started)
		or not supports_diff
		or resuming_campaign
	)
	_sync_mission_selection()
	_sync_difficulty_selection()


func _setup_mission_options() -> void:
	mission_option_button.clear()
	var net := get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	for mission_id: String in SGCNetworkManager.MISSIONS:
		# A development mission is offered only when it was chosen with --mission.
		if SGCNetworkManager.MISSIONS[mission_id].get("hidden", false) and (net == null or net.selected_mission_id != mission_id):
			continue
		mission_option_button.add_item(SGCNetworkManager.MISSIONS[mission_id]["name"])
		mission_option_button.set_item_metadata(mission_option_button.item_count - 1, mission_id)
	_sync_mission_selection()

func _sync_mission_selection() -> void:
	var net := get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	var mission_id := net.selected_mission_id if net != null else SGCNetworkManager.MISSION_SGC_DEFENSE
	for i in range(mission_option_button.item_count):
		if mission_option_button.get_item_metadata(i) == mission_id: mission_option_button.select(i)
	mission_description_label.text = SGCNetworkManager.MISSIONS[mission_id]["description"]
	start_game_button.text = {
		SGCNetworkManager.MISSION_CAMPAIGN_OPERATION: "LAUNCH CAMPAIGN OPERATION",
		SGCNetworkManager.MISSION_SGC_UAT: "LAUNCH UAT BASE",
		SGCNetworkManager.MISSION_MODULAR_EXTRACTION: "LAUNCH EXTRACTION UAT",
		SGCNetworkManager.MISSION_GOAULD_INFILTRATION: "LAUNCH INFILTRATION",
		SGCNetworkManager.MISSION_TWO_WORLDS_DEV: "LAUNCH TWO WORLDS (DEV)",
		SGCNetworkManager.MISSION_TRAVEL_INFILTRATION: "LAUNCH TRAVEL MISSION",
		SGCNetworkManager.MISSION_TIMED_EXTRACTION: "LAUNCH TIMED EXTRACTION",
		SGCNetworkManager.MISSION_ALARM_ESCAPE: "LAUNCH ALARM ESCAPE",
		SGCNetworkManager.MISSION_TAURI_ALPHA_SITE: "LAUNCH ALPHA SITE",
		SGCNetworkManager.MISSION_TRAVEL_MOTHERSHIP: "LAUNCH MOTHERSHIP MISSION",
		SGCNetworkManager.MISSION_MOTHERSHIP_OBJECTIVE: "LAUNCH MOTHERSHIP OBJECTIVE",
		SGCNetworkManager.MISSION_OFFWORLD_VILLAGE: "LAUNCH OFFWORLD VILLAGE",
		SGCNetworkManager.MISSION_TRAVEL_OFFWORLD_VILLAGE: "LAUNCH VILLAGE TRAVEL MISSION",
		SGCNetworkManager.MISSION_ALPHA_SITE_RESCUE: "LAUNCH ALPHA SITE RESCUE"
	}.get(mission_id, "LAUNCH SGC DEFENSE")

	var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
	var saved_preview: Dictionary = {}
	var can_peek_disk: bool = (net == null or not net.is_in_active_session() or net.is_server)
	if mission_id == SGCNetworkManager.MISSION_CAMPAIGN_OPERATION and campaign_mgr != null and not bool(campaign_mgr.get("is_campaign_active")) and can_peek_disk and campaign_mgr.has_method(&"peek_saved_campaign"):
		saved_preview = campaign_mgr.call(&"peek_saved_campaign") as Dictionary
	if mission_id == SGCNetworkManager.MISSION_CAMPAIGN_OPERATION and campaign_mgr != null and bool(campaign_mgr.get("is_campaign_active")) and not bool(campaign_mgr.get("campaign_completed")):
		var stage_idx: int = int(campaign_mgr.get("current_stage_index"))
		var stage_data: Dictionary = campaign_mgr.call(&"get_current_stage")
		var total: int = int(campaign_mgr.get("active_campaign").stage_count()) if campaign_mgr.get("active_campaign") != null else 3
		var tier_label: String = MissionDifficulty.tier_name(int(campaign_mgr.get("campaign_difficulty")))
		var seed_val: int = int(campaign_mgr.get("run_seed"))
		var stage_summary: String = str(stage_data.get("hud_deployment_brief", ""))
		if stage_summary.is_empty():
			stage_summary = str(stage_data.get("briefing", ""))
		mission_description_label.text = "[ACTIVE: Stage %d/%d — %s | %s · #%d]\n%s" % [
			stage_idx + 1, total, stage_data.get("stage_title", ""), tier_label, seed_val, stage_summary
		]
		start_game_button.text = "RESUME CAMPAIGN (STAGE %d/%d)" % [stage_idx + 1, total]
	elif not saved_preview.is_empty():
		var stage_idx: int = int(saved_preview.get("current_stage_index", 0))
		var total: int = int(saved_preview.get("stage_count", 3))
		var tier_label: String = MissionDifficulty.tier_name(int(saved_preview.get("difficulty", 0)))
		var seed_val: int = int(saved_preview.get("run_seed", 0))
		var stage_summary: String = str(saved_preview.get("hud_deployment_brief", ""))
		if stage_summary.is_empty():
			stage_summary = str(saved_preview.get("briefing", ""))
		mission_description_label.text = "[SAVED: Stage %d/%d — %s | %s · #%d]\n%s" % [
			stage_idx + 1, total, str(saved_preview.get("stage_title", "")), tier_label, seed_val, stage_summary
		]
		start_game_button.text = "RESUME CAMPAIGN (STAGE %d/%d)" % [stage_idx + 1, total]
	elif mission_id == SGCNetworkManager.MISSION_CAMPAIGN_OPERATION and campaign_mgr != null and campaign_mgr.has_method(&"get_career_records"):
		var rec: Dictionary = campaign_mgr.call(&"get_career_records")
		var clears: int = int(rec.get("total_completions", 0))
		if clears > 0:
			mission_description_label.text += "\nCareer Record: %d cleared · Best %s (%s)" % [
				clears, str(rec.get("best_rating", "A")), str(rec.get("highest_difficulty_name", "Easy"))
			]

func _on_mission_selected(index: int) -> void:
	if _network_manager != null: _network_manager.set_mission(str(mission_option_button.get_item_metadata(index)))
	_update_ui_state()

func _on_mission_selection_changed(_mission_id: String) -> void:
	_update_ui_state()
