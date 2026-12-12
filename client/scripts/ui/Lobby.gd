class_name LobbyUI
extends Control
## SGC Mission Briefing Terminal & Netcode Lobby UI.
## Handles Host/Join actions, operative class selection, and squad roster updates.

@onready var mission_option_button: OptionButton = %MissionOptionButton
@onready var campaign_hbox: Control = %CampaignHBox if has_node("%CampaignHBox") else null
@onready var campaign_option_button: OptionButton = %CampaignOptionButton if has_node("%CampaignOptionButton") else null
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
@onready var show_dev_missions_check: CheckBox = %ShowDevMissionsCheck if has_node("%ShowDevMissionsCheck") else null
@onready var variation_section: Control = %VariationSection if has_node("%VariationSection") else null
@onready var run_seed_edit: LineEdit = %RunSeedEdit if has_node("%RunSeedEdit") else null
@onready var roll_seed_button: Button = %RollSeedButton if has_node("%RollSeedButton") else null
@onready var clear_seed_button: Button = %ClearSeedButton if has_node("%ClearSeedButton") else null
@onready var keybindings_button: Button = %KeybindingsButton if has_node("%KeybindingsButton") else null
@onready var keybindings_modal: KeybindingsModal = $KeybindingsModal if has_node("KeybindingsModal") else null


var _network_manager: SGCNetworkManager = null
var _campaign_manager: Node = null
var _asset_credits: AssetCreditsDialog = null
var _modifier_checks: Dictionary = {}
var deployment_controller: Node

func _enter_tree() -> void:
	load("res://scripts/ui/DeploymentMenuBuilder.gd").build(self)



func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var initial_net := get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if initial_net != null:
		if not initial_net.player_name.strip_edges().is_empty():
			player_name_edit.text = initial_net.player_name.strip_edges()
		if not initial_net.auto_connect_address.strip_edges().is_empty():
			ip_address_edit.text = initial_net.auto_connect_address.strip_edges()
		if show_dev_missions_check != null:
			var init_meta: Dictionary = SGCNetworkManager.MISSIONS.get(initial_net.selected_mission_id, {}) as Dictionary
			if bool(init_meta.get("uat", false)):
				show_dev_missions_check.set_pressed_no_signal(true)
	_init_modifier_checks()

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
	if campaign_option_button != null:
		campaign_option_button.item_selected.connect(_on_campaign_selected)
	difficulty_option_button.item_selected.connect(_on_difficulty_selected)
	if show_dev_missions_check != null:
		show_dev_missions_check.toggled.connect(_on_show_dev_missions_toggled)
	if roll_seed_button != null:
		roll_seed_button.pressed.connect(_on_roll_seed_pressed)
	if clear_seed_button != null:
		clear_seed_button.pressed.connect(_on_clear_seed_pressed)
	if run_seed_edit != null:
		run_seed_edit.text_submitted.connect(func(_text: String) -> void: _commit_variation_from_ui())
		run_seed_edit.focus_exited.connect(_commit_variation_from_ui)
	player_name_edit.text_changed.connect(_on_name_changed)
	if keybindings_button != null:
		keybindings_button.pressed.connect(_on_keybindings_pressed)
	if keybindings_modal != null:
		keybindings_modal.visible = false
	_asset_credits = AssetCreditsDialog.new()
	_asset_credits.name = "AssetCreditsDialog"
	add_child(_asset_credits)
	%AssetCreditsButton.pressed.connect(_asset_credits.open)
	deployment_controller = load("res://scripts/ui/DeploymentMenuController.gd").new()
	add_child(deployment_controller)


func _init_modifier_checks() -> void:
	_modifier_checks.clear()
	var mapping := {
		"shielded_vanguard": "%ModShieldedVanguardCheck",
		"rapid_response": "%ModRapidResponseCheck",
		"heightened_watch": "%ModHeightenedWatchCheck",
		"tight_extraction": "%ModTightExtractionCheck",
		"iron_discipline": "%ModIronDisciplineCheck",
	}
	for mod_id: String in mapping:
		var node_path: String = mapping[mod_id]
		if has_node(node_path):
			var box := get_node(node_path) as CheckBox
			if box != null:
				_modifier_checks[mod_id] = box
				box.toggled.connect(_on_modifier_toggled)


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
	if _network_manager.has_signal(&"campaign_selection_changed"):
		_network_manager.campaign_selection_changed.connect(_on_campaign_selection_changed)
	_network_manager.mission_settings_changed.connect(_on_mission_settings_changed)
	_network_manager.run_variation_changed.connect(_on_run_variation_changed)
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
		{"signal": _network_manager.campaign_selection_changed, "callback": _on_campaign_selection_changed},
		{"signal": _network_manager.mission_settings_changed, "callback": _on_mission_settings_changed},
		{"signal": _network_manager.run_variation_changed, "callback": _on_run_variation_changed},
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
	net.is_dedicated_server = false
	var err: Error = net.host_squad_game(net.server_port if net.server_port != 0 else SGCNetworkManager.DEFAULT_PORT)
	if err != OK:
		status_label.text = "Failed to host on port %d (port busy or unavailable)." % net.server_port
		_update_ui_state()
		return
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
	status_label.text = "Establishing sub-space link to %s:%d..." % [ip, net.server_port]
	var err: Error = net.join_game(ip, net.server_port)
	if err != OK:
		status_label.text = "Failed to connect to %s:%d." % [ip, net.server_port]
		_update_ui_state()


func _on_class_selected(index: int) -> void:
	if deployment_controller != null: deployment_controller.replace_member(index)


func _on_name_changed(new_name: String) -> void:
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null:
		net.player_name = new_name


func _on_start_game_pressed() -> void:
	if not _net().is_in_active_session() and deployment_controller != null:
		deployment_controller._solo()
		return
	var problem := _squad().deployment_error()
	if not problem.is_empty():
		status_label.text = problem
		return
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and net.is_server:
		var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
		if _is_campaign_selected(net.selected_mission_id):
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


func _is_campaign_selected(mission_id: String) -> bool:
	return mission_id in [SGCNetworkManager.MISSION_CAMPAIGN_OPERATION, SGCNetworkManager.MISSION_DOMINION_CAMPAIGN]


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
	if _squad().active() and deployment_controller != null:
		deployment_controller.refresh()
		return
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
	var is_campaign_op: bool = _is_campaign_selected(mission_id)
	var supports_diff: bool = net == null or MissionDifficulty.supports_difficulty_selection(mission_id)
	var has_disk_save: bool = (
		is_campaign_op
		and (not is_connected or is_server)
		and campaign_mgr != null
		and campaign_mgr.has_method(&"has_saved_campaign")
		and bool(campaign_mgr.call(&"has_saved_campaign"))
	)
	var resuming_campaign: bool = (
		is_campaign_op
		and campaign_mgr != null
		and (
			(bool(campaign_mgr.get("is_campaign_active")) and not bool(campaign_mgr.get("campaign_completed")))
			or has_disk_save
		)
	)
	host_button.disabled = is_connected
	host_button.text = "HOST"
	host_button.tooltip_text = "Host this squad on port %d" % (net.server_port if net != null else SGCNetworkManager.DEFAULT_PORT)
	join_button.disabled = is_connected
	var launch_row: Control = start_game_button.get_parent() as Control
	if launch_row != null and launch_row.name == "LaunchHBox":
		launch_row.visible = is_server
	start_game_button.visible = not is_connected or is_server
	start_game_button.disabled = is_connected and not is_server
	if start_fresh_campaign_button != null:
		start_fresh_campaign_button.visible = is_server and resuming_campaign
		start_fresh_campaign_button.disabled = not is_server or (net != null and net.mission_started)
	mission_option_button.disabled = (is_connected and not is_server) or (net != null and net.mission_started)
	if campaign_option_button != null:
		campaign_option_button.disabled = (is_connected and not is_server) or (net != null and net.mission_started) or resuming_campaign
	difficulty_option_button.disabled = (
		(is_connected and not is_server)
		or (net != null and net.mission_started)
		or not supports_diff
		or resuming_campaign
	)
	_sync_mission_selection()
	_sync_difficulty_selection()
	_sync_variation_controls(resuming_campaign)


func _on_run_variation_changed(_seed_val: int, _mods: PackedStringArray) -> void:
	_update_ui_state()


func _parse_seed_text(raw: String) -> int:
	var trimmed: String = raw.strip_edges()
	if trimmed.is_empty():
		return 0
	if trimmed.is_valid_int():
		return maxi(0, mini(trimmed.to_int(), 2147483647))
	return maxi(1, int(abs(trimmed.hash()) & 0x7fffffff))


func _collect_selected_modifiers() -> Array[String]:
	var mods: Array[String] = []
	for mod_id: String in SGCNetworkManager.VALID_MODIFIER_IDS:
		var box := _modifier_checks.get(mod_id) as CheckBox
		if box != null and box.button_pressed:
			mods.append(mod_id)
	return mods


func _commit_variation_from_ui() -> void:
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net == null:
		return
	var seed_val: int = _parse_seed_text(run_seed_edit.text) if run_seed_edit != null else net.run_seed
	var mods: Array[String] = _collect_selected_modifiers()
	net.set_run_variation(seed_val, mods)
	_update_ui_state()


func _on_modifier_toggled(_pressed: bool) -> void:
	_commit_variation_from_ui()


func _on_roll_seed_pressed() -> void:
	if run_seed_edit != null:
		run_seed_edit.text = str(randi_range(100000, 999999))
	_commit_variation_from_ui()


func _on_clear_seed_pressed() -> void:
	if run_seed_edit != null:
		run_seed_edit.text = ""
	_commit_variation_from_ui()


func _sync_variation_controls(resuming_campaign: bool) -> void:
	if variation_section == null:
		return
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	var is_connected: bool = net != null and net.is_in_active_session()
	var is_server: bool = net != null and net.is_server
	var mission_id: String = net.selected_mission_id if net != null else SGCNetworkManager.MISSION_SGC_DEFENSE
	var show_variation: bool = (
		mission_id != SGCNetworkManager.MISSION_SGC_DEFENSE
		and MissionDifficulty.supports_difficulty_selection(mission_id)
	)
	variation_section.visible = show_variation
	if not show_variation:
		return
	var active_seed: int = net.run_seed if net != null else 0
	var active_mods: Array = net.selected_modifiers if net != null else []
	var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
	if resuming_campaign and campaign_mgr != null:
		if bool(campaign_mgr.get("is_campaign_active")):
			active_seed = int(campaign_mgr.get("run_seed"))
			var cm_mods: Variant = campaign_mgr.get("active_modifiers")
			if cm_mods is Array:
				active_mods = cm_mods as Array
		elif campaign_mgr.has_method(&"peek_saved_campaign"):
			var saved: Dictionary = campaign_mgr.call(&"peek_saved_campaign") as Dictionary
			if not saved.is_empty():
				active_seed = int(saved.get("run_seed", active_seed))
				if saved.get("modifiers") is Array:
					active_mods = saved.get("modifiers") as Array
	var locked: bool = (is_connected and not is_server) or (net != null and net.mission_started) or resuming_campaign
	if run_seed_edit != null:
		if not run_seed_edit.has_focus():
			run_seed_edit.text = str(active_seed) if active_seed > 0 else ""
		run_seed_edit.editable = not locked
	if roll_seed_button != null:
		roll_seed_button.disabled = locked
	if clear_seed_button != null:
		clear_seed_button.disabled = locked
	var clean_mods: Array[String] = MissionDifficulty.sanitize_modifiers(active_mods)
	for mod_id: String in _modifier_checks:
		var box := _modifier_checks[mod_id] as CheckBox
		if box != null:
			box.set_pressed_no_signal(clean_mods.has(mod_id))
			box.disabled = locked


func _on_show_dev_missions_toggled(pressed: bool) -> void:
	var net := get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if not pressed and net != null:
		var meta: Dictionary = SGCNetworkManager.MISSIONS.get(net.selected_mission_id, {}) as Dictionary
		if bool(meta.get("uat", false)):
			net.set_mission(SGCNetworkManager.MISSION_SGC_DEFENSE)
	_setup_mission_options()
	_update_ui_state()


func _setup_mission_options() -> void:
	mission_option_button.clear()
	var net := get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	var show_uat: bool = show_dev_missions_check != null and show_dev_missions_check.button_pressed
	for mission_id: String in SGCNetworkManager.MISSIONS:
		var meta: Dictionary = SGCNetworkManager.MISSIONS[mission_id] as Dictionary
		var is_selected: bool = net != null and net.selected_mission_id == mission_id
		# Hidden dev missions require --mission; UAT/dev maps sit behind the UAT toggle unless chosen.
		if bool(meta.get("hidden", false)) and not is_selected:
			continue
		if bool(meta.get("uat", false)) and not show_uat and not is_selected:
			continue
		mission_option_button.add_item(meta["name"])
		mission_option_button.set_item_metadata(mission_option_button.item_count - 1, mission_id)
	if campaign_option_button != null and campaign_option_button.item_count == 0:
		campaign_option_button.add_item("Operation Ha'tak Strike (3 Stages)")
		campaign_option_button.set_item_metadata(0, "operation_hatak_strike")
		campaign_option_button.add_item("Operation Goa'uld Dominion (5 Stages)")
		campaign_option_button.set_item_metadata(1, "operation_goauld_dominion")
	_sync_mission_selection()

func _sync_mission_selection() -> void:
	var net := get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	var mission_id := net.selected_mission_id if net != null else SGCNetworkManager.MISSION_SGC_DEFENSE
	var is_campaign_op: bool = _is_campaign_selected(mission_id)
	var chosen_cid: String = net.selected_campaign_id if net != null else "operation_hatak_strike"
	for i in range(mission_option_button.item_count):
		if mission_option_button.get_item_metadata(i) == mission_id: mission_option_button.select(i)
	if campaign_hbox != null:
		campaign_hbox.visible = is_campaign_op
	if campaign_option_button != null:
		for c_idx: int in range(campaign_option_button.item_count):
			if str(campaign_option_button.get_item_metadata(c_idx)) == chosen_cid:
				campaign_option_button.select(c_idx)
				break
	mission_description_label.text = SGCNetworkManager.MISSIONS[mission_id]["description"]
	if mission_id == SGCNetworkManager.MISSION_CAMPAIGN_OPERATION and chosen_cid == "operation_goauld_dominion":
		mission_description_label.text = SGCNetworkManager.MISSIONS[SGCNetworkManager.MISSION_DOMINION_CAMPAIGN]["description"]
	start_game_button.text = {
		SGCNetworkManager.MISSION_CAMPAIGN_OPERATION: "LAUNCH DOMINION CAMPAIGN" if chosen_cid == "operation_goauld_dominion" else "LAUNCH CAMPAIGN OPERATION",
		SGCNetworkManager.MISSION_DOMINION_CAMPAIGN: "LAUNCH DOMINION CAMPAIGN",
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
		SGCNetworkManager.MISSION_ALPHA_SITE_RESCUE: "LAUNCH ALPHA SITE RESCUE",
		SGCNetworkManager.MISSION_TRAVEL_ALPHA_SITE_RESCUE: "LAUNCH ALPHA SITE RESCUE",
		SGCNetworkManager.MISSION_QUALIFICATION_SURVEY: "LAUNCH QUALIFICATION EXERCISE",
		SGCNetworkManager.MISSION_TRAVEL_DOMINION_HATAK: "LAUNCH HA'TAK FLAGSHIP",
		SGCNetworkManager.MISSION_DOMINION_HATAK: "LAUNCH HA'TAK DIRECT",
		SGCNetworkManager.MISSION_TRAVEL_DOMINION_VILLAGE_RAID: "LAUNCH DOMINION ACT I",
		SGCNetworkManager.MISSION_TRAVEL_DOMINION_OUTPOST: "LAUNCH DOMINION ACT II",
		SGCNetworkManager.MISSION_TRAVEL_DOMINION_PYRAMID: "LAUNCH DOMINION ACT III",
		SGCNetworkManager.MISSION_TRAVEL_DOMINION_ESCAPE: "LAUNCH DOMINION ACT V"
	}.get(mission_id, "LAUNCH SGC DEFENSE")

	var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
	var saved_preview: Dictionary = {}
	var can_peek_disk: bool = (net == null or not net.is_in_active_session() or net.is_server)
	if is_campaign_op and campaign_mgr != null and not bool(campaign_mgr.get("is_campaign_active")) and can_peek_disk and campaign_mgr.has_method(&"peek_saved_campaign"):
		saved_preview = campaign_mgr.call(&"peek_saved_campaign") as Dictionary
	if is_campaign_op and campaign_mgr != null and bool(campaign_mgr.get("is_campaign_active")) and not bool(campaign_mgr.get("campaign_completed")):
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
	elif is_campaign_op and campaign_mgr != null and campaign_mgr.has_method(&"get_career_records"):
		var rec: Dictionary = campaign_mgr.call(&"get_career_records")
		var clears: int = int(rec.get("total_completions", 0))
		if clears > 0:
			mission_description_label.text += "\nCareer Record: %d cleared · Best %s (%s)" % [
				clears, str(rec.get("best_rating", "A")), str(rec.get("highest_difficulty_name", "Easy"))
			]

func select_mission_by_id(mission_id: String) -> bool:
	var meta: Dictionary = SGCNetworkManager.MISSIONS.get(mission_id, {}) as Dictionary
	if bool(meta.get("uat", false)) and show_dev_missions_check != null and not show_dev_missions_check.button_pressed:
		show_dev_missions_check.set_pressed_no_signal(true)
		_setup_mission_options()
	if bool(meta.get("hidden", false)) and _network_manager != null:
		_network_manager.set_mission(mission_id)
		_setup_mission_options()
	for i: int in range(mission_option_button.item_count):
		if str(mission_option_button.get_item_metadata(i)) == mission_id:
			mission_option_button.select(i)
			_on_mission_selected(i)
			return true
	return false


func _on_mission_selected(index: int) -> void:
	if _network_manager != null: _network_manager.set_mission(str(mission_option_button.get_item_metadata(index)))
	_update_ui_state()


func _on_campaign_selected(index: int) -> void:
	if _network_manager != null and campaign_option_button != null:
		_network_manager.set_campaign_id(str(campaign_option_button.get_item_metadata(index)))
	_update_ui_state()


func select_campaign_by_id(campaign_id: String) -> bool:
	if _network_manager == null or not _network_manager.set_campaign_id(campaign_id):
		return false
	if _is_campaign_selected(_network_manager.selected_mission_id) == false:
		_network_manager.set_mission(SGCNetworkManager.MISSION_CAMPAIGN_OPERATION)
	_update_ui_state()
	return true


func _on_campaign_selection_changed(_campaign_id: String) -> void:
	_update_ui_state()

func _on_mission_selection_changed(_mission_id: String) -> void:
	_setup_mission_options()
	_update_ui_state()


func _squad() -> SGCSquadManager:
	return (Engine.get_main_loop() as SceneTree).root.get_node("SquadManager") as SGCSquadManager


func _net() -> SGCNetworkManager:
	return (Engine.get_main_loop() as SceneTree).root.get_node("NetworkManager") as SGCNetworkManager


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventJoypadButton or not event.pressed: return
	if (keybindings_modal != null and keybindings_modal.visible) or (_asset_credits != null and _asset_credits.visible): return
	if event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		%DeploymentPreview.rotate_view(-0.25 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 0.25)
		get_viewport().set_input_as_handled()
