extends SceneTree
## GPU Forward+ visual verification capture script for Sprint 58:
## 1. 01_fresh_sgc_lobby_5_ops.png (Clean 5-operation SGC Lobby)
## 2. 02_outpost_level27_variant_modal.png (Level 27 Briefing Modal with Withdrawal Variant selector)
## 3. 03_alpha_site_recovered_vance_sgc.png (SGC Gate Room with physically recovered Lt. Vance & debrief banner)
## 4. 04_sgc_defense_evac_debrief.png (SGC Defense outbound evacuation debrief modal showing P4X-650)

var net: SGCNetworkManager
var main: MainGameCoordinator


func _init() -> void:
	call_deferred(&"run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		await process_frame


func _capture(path: String) -> void:
	await _frames(4)
	var img: Image = root.get_texture().get_image()
	assert(img != null and not img.is_empty(), "Captured image valid for " + path)
	var abs_path: String = ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	assert(img.save_png(abs_path) == OK, "Saved PNG: " + abs_path)
	print("CAPTURED:", abs_path)


func _cleanup() -> void:
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if is_instance_valid(main):
		main.queue_free()
		main = null
	await _frames(4)
	net.disconnect_game(true)


func run() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	var cm := root.get_node_or_null("CampaignManager")
	if cm != null and cm.has_method(&"reset_campaign"):
		cm.call(&"reset_campaign")

	# 1. Clean 5-operation Lobby
	net.set_mission(SGCNetworkManager.MISSION_TRAVEL_ALPHA_SITE_RESCUE)
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(4)
	var lobby := main.current_lobby as LobbyUI
	lobby.mission_option_button.show_popup()
	await _capture("res://../build/sprint58/captures/01_fresh_sgc_lobby_5_ops.png")
	lobby.mission_option_button.get_popup().hide()
	await _cleanup()

	# 2. Outpost Recon Level 27 modal with Withdrawal Variant dropdown
	net.set_mission(SGCNetworkManager.MISSION_TRAVEL_INFILTRATION)
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(2)
	net.host_game(0)
	net.request_start_game()
	while main.current_gate_room == null or main.current_site == null or not (main.current_site as ModularMission).is_started:
		await _frames(1)
	var home2 := main.current_gate_room as GateRoom
	var op2 := home2.players_container.get_node("1") as PlayerController3D
	var term2 := home2.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	main.session.request_set_withdrawal_variant("timed_extraction", 1)
	home2.hud.open_expedition_briefing(main.session, term2, op2)
	await _capture("res://../build/sprint58/captures/02_outpost_level27_variant_modal.png")
	await _cleanup()

	# 3. Alpha Site Rescue physical Lt. Vance recovered on SGC Gate Room ramp
	net.set_mission(SGCNetworkManager.MISSION_TRAVEL_ALPHA_SITE_RESCUE)
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(2)
	net.host_game(0)
	net.request_start_game()
	while main.current_gate_room == null or main.current_site == null or not (main.current_site as ModularMission).is_started:
		await _frames(1)
	var home3 := main.current_gate_room as GateRoom
	var site3 := main.current_site as ModularMission
	var op3 := home3.players_container.get_node("1") as PlayerController3D
	var term3 := home3.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	term3.authorize_orders(op3)
	home3.stargate_mesh.kawoosh_duration_s = 0.08
	home3.stargate_mesh.reserve_connection(false)
	home3.stargate_mesh.current_state = StargateRing.GateState.ACTIVE
	home3.stargate_mesh.authorize_extraction()
	await main.session.travel_player(op3, home3)
	await _frames(2)
	var op_site3 := site3.players_container.get_node("1") as PlayerController3D
	var surv3 := site3.allies_container.get_node("Survivor1") as MissionSurvivor
	op_site3.global_position = surv3.global_position + Vector3(0.0, 0.0, 1.0)
	surv3.interact(op_site3)
	await _frames(2)
	var ext3: Vector3 = site3.level.marker(&"entry", &"entry")
	surv3.global_position = ext3 + Vector3(0.4, 0.0, 0.0)
	op_site3.global_position = ext3
	for _w: int in range(70):
		await _frames(1)
		if home3.hud != null and home3.hud.wormhole_transit_rect != null and not home3.hud.is_wormhole_transit_active:
			if _w > 12:
				break
	await _capture("res://../build/sprint58/captures/03_alpha_site_recovered_vance_sgc.png")
	await _cleanup()

	# 4. SGC Defense evacuation debrief modal
	net.set_mission(SGCNetworkManager.MISSION_SGC_DEFENSE)
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(2)
	net.host_game(0)
	net.request_start_game()
	while main.current_gate_room == null:
		await _frames(1)
	var home4 := main.current_gate_room as GateRoom
	await _frames(4)
	home4.wave_manager.completed_incursions = 3
	home4.wave_manager.computer_upgraded = true
	home4.stargate_mesh.kawoosh_duration_s = 0.08
	home4.stargate_mesh.reserve_connection(false)
	home4.stargate_mesh.current_state = StargateRing.GateState.ACTIVE
	home4.stargate_mesh.authorize_extraction()
	home4.stargate_mesh._on_extraction_entered(home4.players_container.get_node("1") as PlayerController3D)
	await _capture("res://../build/sprint58/captures/04_sgc_defense_evac_debrief.png")
	await _cleanup()
	print("PASS Sprint 58 GPU visual review captures")
	await preload("res://tests/support/finish.gd").success(self)
