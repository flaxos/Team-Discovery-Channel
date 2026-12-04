extends SceneTree
## GPU Forward+ visual verification capture script for Sprint 60 (Operation Ha'tak Strike Episode Pacing):
## 1. 01_stage2_compact_recap_with_optional_payoff.png
## 2. 02_stage2_hatak_cargo_manifest_and_rings.png
## 3. 03_stage3_bridge_and_hyperdrive_decision.png
## 4. 04_campaign_finale_debrief_and_terminal.png

var net: SGCNetworkManager
var campaign_mgr: SGCCampaignManager
var main: MainGameCoordinator


func _init() -> void:
	call_deferred(&"run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		await process_frame


func _capture(path: String) -> void:
	await _frames(6)
	var img: Image = root.get_texture().get_image()
	assert(img != null and not img.is_empty(), "Captured image valid for " + path)
	var abs_path: String = ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	assert(img.save_png(abs_path) == OK, "Saved PNG: " + abs_path)
	print("CAPTURED:", abs_path)


func _wait_worlds(previous_home_id: int = 0) -> Array:
	var deadline: int = Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < deadline:
		if is_instance_valid(main):
			var home := main.current_gate_room as GateRoom
			var site := main.current_site as ModularMission
			if home != null and site != null and home.get_instance_id() != previous_home_id and site.is_started and home.players_container.has_node("1"):
				return [home, site]
		await _frames(1)
	assert(false, "Timed out waiting for visual review worlds")
	return []


func _wait_emerge_and_hud(site: ModularMission, player: PlayerController3D) -> void:
	var dl: int = Time.get_ticks_msec() + 5000
	while player.is_emerging_from_wormhole and Time.get_ticks_msec() < dl:
		await _frames(1)
	for i: int in range(70):
		await _frames(1)
		if site.hud != null and not site.hud.is_wormhole_transit_active and i > 10:
			break


func _cleanup() -> void:
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if is_instance_valid(main):
		main.queue_free()
		main = null
	await _frames(4)
	campaign_mgr.reset_campaign()
	campaign_mgr.clear_records()
	net.disconnect_game(true)


func run() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	campaign_mgr = root.get_node("CampaignManager") as SGCCampaignManager
	var km := root.get_node_or_null("KeybindingManager")
	if km != null and km.has_method(&"reset_defaults"):
		km.call(&"reset_defaults", true)

	campaign_mgr.reset_campaign()
	campaign_mgr.clear_records()
	net.player_name = "SGC Lead"
	net.selected_class_id = SGCNetworkManager.CLASS_CARTER_TECH
	assert(net.set_mission(SGCNetworkManager.MISSION_CAMPAIGN_OPERATION))
	assert(net.set_mission_difficulty(SGCNetworkManager.DIFFICULTY_HARD))
	assert(net.set_run_variation(6042026, ["rapid_response"]))
	campaign_mgr.start_campaign(null, SGCNetworkManager.DIFFICULTY_HARD, 6042026, ["rapid_response"])

	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(2)
	net.host_game(0)
	net.request_start_game()

	var w0 := await _wait_worlds()
	var home0: GateRoom = w0[0] as GateRoom
	# Complete Stage 1 quickly and log optional Armoury ledger + carried state
	campaign_mgr.record_optional_discovery(
		"opt_outpost_armoury_ledger",
		"Outpost Supply Cache Manifest",
		"Reveals munitions reserve for Stage 2 (+1 Smoke & +1 Medkit on deployment)",
		0,
		true
	)
	var p0 := home0.players_container.get_node("1") as PlayerController3D
	var st0 := main.session.capture_state(p0)
	st0["c4_charges_remaining"] = maxi(0, int(st0.get("c4_charges_remaining", 2)) - 1)
	st0["health"] = 78.0
	st0["smoke_grenades_count"] = 0
	st0["medkit_charges"] = 0
	main.session.finish(true)
	campaign_mgr.squad_carryover = {1: st0}
	await _frames(4)
	assert(campaign_mgr.advance_to_next_stage())

	# Stage 2: Open Level 27 compact recap modal in SGC
	var old_home_id: int = home0.get_instance_id()
	assert(net.request_restart_game())
	var w1 := await _wait_worlds(old_home_id)
	var home1: GateRoom = w1[0] as GateRoom
	var site1: ModularMission = w1[1] as ModularMission
	var p1 := home1.players_container.get_node("1") as PlayerController3D
	p1.health_component.current_health = 100000.0
	var term1 := home1.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	home1.hud.open_expedition_briefing(main.session, term1, p1)
	await _capture("res://../build/sprint60/captures/01_stage2_compact_recap_with_optional_payoff.png")
	home1.hud.close_expedition_briefing()

	# Deploy to Ha'tak Stage 2 & frame cargo bay / transport rings objective view
	home1.stargate_mesh.kawoosh_duration_s = 0.08
	home1.stargate_mesh.reserve_connection(false)
	home1.stargate_mesh.current_state = StargateRing.GateState.ACTIVE
	home1.stargate_mesh.authorize_extraction()
	await main.session.travel_player(p1, home1)
	await _frames(4)
	var off1 := site1.players_container.get_node("1") as PlayerController3D
	off1.health_component.current_health = 100000.0
	await _wait_emerge_and_hud(site1, off1)
	campaign_mgr.record_optional_discovery(
		"opt_hatak_ramp_schematics",
		"Pel'tak Conduit Bypass Schematics",
		"Logs upper command shaft vulnerability for Stage 3 bridge assault",
		1,
		true
	)
	var cur_obj: MissionObjective = site1.objectives.current()
	if cur_obj != null:
		off1.global_position = site1.objectives.position_of(cur_obj) + Vector3(0.0, 0.0, 2.5)
	await _frames(8)
	await _capture("res://../build/sprint60/captures/02_stage2_hatak_cargo_manifest_and_rings.png")

	# Conclude Stage 2 -> Advance to Stage 3 Bridge & Hyperdrive Reactor
	main.session.finish(true)
	await _frames(4)
	assert(campaign_mgr.advance_to_next_stage())
	old_home_id = home1.get_instance_id()
	assert(net.request_restart_game())
	var w2 := await _wait_worlds(old_home_id)
	var home2: GateRoom = w2[0] as GateRoom
	var site2: ModularMission = w2[1] as ModularMission
	var p2 := home2.players_container.get_node("1") as PlayerController3D
	home2.stargate_mesh.kawoosh_duration_s = 0.08
	home2.stargate_mesh.reserve_connection(false)
	home2.stargate_mesh.current_state = StargateRing.GateState.ACTIVE
	home2.stargate_mesh.authorize_extraction()
	await main.session.travel_player(p2, home2)
	await _frames(4)
	var off2 := site2.players_container.get_node("1") as PlayerController3D
	off2.health_component.current_health = 100000.0
	await _wait_emerge_and_hud(site2, off2)
	off2.global_position = site2.level.marker(&"bridge", &"entry")
	await _frames(8)
	await _capture("res://../build/sprint60/captures/03_stage3_bridge_and_hyperdrive_decision.png")

	# Finish Stage 3 -> capture Campaign Finale Episode Debrief modal cleanly
	main.session.finish(true)
	await _frames(8)
	await _capture("res://../build/sprint60/captures/04_campaign_finale_debrief_and_terminal.png")

	await _cleanup()
	print("PASS: sprint60_visual_review captured 4 frames.")
	await preload("res://tests/support/finish.gd").success(self)
