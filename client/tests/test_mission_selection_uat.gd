extends SceneTree


func _init() -> void:
	call_deferred("run")


func frames(count: int) -> void:
	for i in range(count):
		await physics_frame


func run() -> void:
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	var cm := root.get_node_or_null("CampaignManager")
	if cm != null and cm.has_method(&"reset_campaign"):
		cm.call(&"reset_campaign")
	assert(
		(
			net.parse_cli_arguments(PackedStringArray(["--mission", "sgc_uat"])).get("mission")
			== SGCNetworkManager.MISSION_SGC_UAT
		)
	)
	net.parse_cli_arguments(PackedStringArray(["--mission", "unknown"]))
	assert(net.selected_mission_id == SGCNetworkManager.MISSION_SGC_UAT)
	var main := load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	var lobby := main.current_lobby as LobbyUI
	assert(lobby.show_dev_missions_check != null and lobby.show_dev_missions_check.button_pressed, "CLI --mission sgc_uat enables UAT map filter")
	assert(lobby.mission_option_button.item_count == 9, "Lobby with UAT enabled lists 7 SGC operations + 2 UAT items (got %d)" % lobby.mission_option_button.item_count)
	var idx_village_travel: int = -1
	var idx_rescue_travel: int = -1
	var idx_sgc_defense: int = -1
	for idx: int in range(lobby.mission_option_button.item_count):
		var meta_id: String = str(lobby.mission_option_button.get_item_metadata(idx))
		if meta_id == SGCNetworkManager.MISSION_TRAVEL_OFFWORLD_VILLAGE:
			idx_village_travel = idx
		elif meta_id == SGCNetworkManager.MISSION_TRAVEL_ALPHA_SITE_RESCUE:
			idx_rescue_travel = idx
		elif meta_id == SGCNetworkManager.MISSION_SGC_DEFENSE:
			idx_sgc_defense = idx
	assert(idx_village_travel >= 0 and idx_rescue_travel >= 0 and idx_sgc_defense >= 0)
	for ow2_check: Dictionary in [
		{
			"index": idx_sgc_defense,
			"mission_id": SGCNetworkManager.MISSION_SGC_DEFENSE,
			"button": "LAUNCH SGC DEFENSE",
		},
		{
			"index": idx_village_travel,
			"mission_id": SGCNetworkManager.MISSION_TRAVEL_OFFWORLD_VILLAGE,
			"button": "LAUNCH VILLAGE TRAVEL MISSION",
		},
		{
			"index": idx_rescue_travel,
			"mission_id": SGCNetworkManager.MISSION_TRAVEL_ALPHA_SITE_RESCUE,
			"button": "LAUNCH ALPHA SITE RESCUE",
		},
	]:
		lobby._on_mission_selected(int(ow2_check["index"]))
		await frames(1)
		assert(net.selected_mission_id == String(ow2_check["mission_id"]))
		assert(lobby.start_game_button.text == String(ow2_check["button"]))
		assert(not lobby.difficulty_option_button.disabled)
		for ctrl: Control in [
			lobby.mission_option_button,
			lobby.mission_description_label,
			lobby.difficulty_option_button,
			lobby.difficulty_description_label,
			lobby.start_game_button,
			lobby.host_button,
			lobby.roster_list,
			lobby.keybindings_button
		]:
			assert(
				await preload("res://tests/support/deployment_layout.gd").reveal(self, ctrl),
				"OW-2 Lobby controls must fit viewport: " + str(ctrl.name)
			)
		assert(
			preload("res://tests/support/deployment_layout.gd").clipped_above(lobby.difficulty_description_label, lobby.roster_list),
			"Difficulty description must not overlap roster for " + String(ow2_check["mission_id"])
		)
	# Sprint 41/58: Fresh campaign lobby description names Stage 1 target, intel wanted, and deployment point
	# without overflowing 1280x720, while standalone Goa'uld Infiltration keeps its own standalone fiction.
	assert(lobby.select_mission_by_id(SGCNetworkManager.MISSION_MODULAR_EXTRACTION), "Modular Extraction UAT remains selectable")
	assert(lobby.select_mission_by_id(SGCNetworkManager.MISSION_CAMPAIGN_OPERATION), "Campaign remains selectable")
	await frames(1)
	var camp_desc: String = lobby.mission_description_label.text
	assert("Goa'uld outpost" in camp_desc and "ring access codes" in camp_desc and "Control Room" in camp_desc,
		"Fresh campaign lobby briefing must name target, intel wanted, and deployment point: %s" % camp_desc)
	assert(await preload("res://tests/support/deployment_layout.gd").reveal(self, lobby.mission_description_label), "Campaign description must fit viewport")
	assert(
		preload("res://tests/support/deployment_layout.gd").clipped_above(lobby.difficulty_description_label, lobby.roster_list),
		"Campaign lobby description must not push difficulty text into roster"
	)
	assert(lobby.select_mission_by_id(SGCNetworkManager.MISSION_GOAULD_INFILTRATION))
	await frames(1)
	assert(not ("Ha'tak" in lobby.mission_description_label.text), "Standalone infiltration must stay accurate to its own fiction")
	assert(lobby.select_mission_by_id(SGCNetworkManager.MISSION_SGC_UAT))
	await frames(1)
	assert(net.selected_mission_id == SGCNetworkManager.MISSION_SGC_UAT)
	assert(lobby.difficulty_option_button.disabled)
	assert("No automatic hostile" in lobby.mission_description_label.text)
	for control: Control in [
		lobby.mission_option_button,
		lobby.mission_description_label,
		lobby.host_button,
		lobby.roster_list,
		lobby.keybindings_button
	]:
		assert(
			await preload("res://tests/support/deployment_layout.gd").reveal(self, control),
			"Mission controls must fit lobby viewport: " + str(control.name)
		)
	assert(not net.set_mission("unknown"))
	assert(net.host_game(0) == OK)
	lobby._on_start_game_pressed()
	await frames(3)
	var room := main.current_gate_room as GateRoom
	assert(room.mission_id == SGCNetworkManager.MISSION_SGC_UAT)
	assert(room.scene_file_path == "res://scenes/main/SGCUATBase.tscn")
	var map := room.get_node("SGCMap") as SGCMap
	if not map.ready_for_navigation:
		await map.navigation_ready
	assert(map.definition.region(&"STAGING").floor_number == 26)
	assert(room.get_node("Players").get_child_count() == 1)
	room._trigger_base_scramble()
	room.wave_manager.start_wave_defense()
	room.wave_manager.start_next_wave()
	await frames(1800)
	assert(room.get_node("Enemies").get_child_count() == 0)
	assert(not room.wave_manager.defense_started and not room.wave_manager.is_wave_active)
	assert(room.stargate_mesh.current_state == StargateRing.GateState.INACTIVE)
	assert(not room.is_emergency_active)
	assert(net.request_restart_game())
	await frames(5)
	room = main.current_gate_room as GateRoom
	assert(room.mission_id == SGCNetworkManager.MISSION_SGC_UAT)
	assert(not room.wave_manager.hostile_gate_activation_enabled)
	# Switch to a fresh defense session and prove its activation path remains enabled.
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	main._clear_gate_room()
	net.disconnect_game()
	assert(net.set_mission(SGCNetworkManager.MISSION_SGC_DEFENSE))
	assert(net.host_game(0) == OK)
	net.mission_started = true
	main._load_gate_room()
	room = main.current_gate_room as GateRoom
	assert(room.wave_manager.hostile_gate_activation_enabled)
	room._trigger_base_scramble()
	assert(room.wave_manager.defense_started)
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	main.queue_free()
	await frames(3)
	net.disconnect_game()
	print("PASS mission menu, real UAT dispatch, 30s quiet gate, retry and defense activation")
	await preload("res://tests/support/finish.gd").success(self)
