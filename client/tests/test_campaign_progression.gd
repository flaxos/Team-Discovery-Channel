extends SceneTree
## Full end-to-end integration test for Milestone CA-1 + Sprint 36: Campaign Progression & Linked Mission Chains.
## Validates:
## 1. Launching MISSION_CAMPAIGN_OPERATION through LobbyUI with CampaignManager active.
## 2. Real scene path and definition resolution across Stage 1 (Compound) -> Stage 2 (Cargo Bay) -> Stage 3 (Bridge & Engineering).
## 3. Advancing via HUD debrief "PROCEED TO NEXT STAGE", interacting with Stage 2 manifest console & Stage 3 reactor + helm consoles.
## 4. Retry staying on the current stage instead of reloading Stage 1 compound.
## 5. Level 27 Briefing Terminal live status, carried supplies, and chevron address alignment.

const MISSION := SGCNetworkManager.MISSION_CAMPAIGN_OPERATION
var net: SGCNetworkManager
var main: MainGameCoordinator
var home: GateRoom
var site: ModularMission
var session: MissionSession
var campaign_mgr: SGCCampaignManager


func _init() -> void:
	call_deferred("run")


func frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func launch(previous: int = 0) -> void:
	home = null
	for _i in range(900):
		var current := main.current_gate_room as GateRoom
		if current != null and current.get_instance_id() != previous and main.current_site != null:
			home = current
			break
		await frames(1)
	assert(home != null, "Both worlds load")
	site = main.current_site as ModularMission
	session = main.session
	assert(site != null and session != null)
	if not site.is_started:
		await site.started
	assert(site.setup_errors.is_empty(), str(site.setup_errors))
	assert(site.level.last_errors.is_empty(), str(site.level.last_errors))
	await frames(5)


func _place_and_step(actor: PlayerController3D, spot: Vector3) -> void:
	actor.global_position = spot + Vector3(0.0, 0.08, 0.0)
	actor.velocity = Vector3.ZERO
	await frames(3)


func _use_room_console(target_site: ModularMission, room_id: StringName, actor: PlayerController3D) -> void:
	var room_node: Node = target_site.level.get_node_or_null(str(room_id))
	assert(room_node != null, "Missing room node: " + str(room_id))
	var station: MissionInteractable = room_node.find_child("MissionInteract", true, false) as MissionInteractable
	assert(station != null, "Missing MissionInteract in room: " + str(room_id))
	var before: int = target_site.objectives.index
	for _i: int in range(30):
		await _place_and_step(actor, station.global_position + Vector3(0.0, 0.0, 1.0))
		station.interact(actor)
		await frames(3)
		if target_site.objectives.index > before:
			return
	assert(false, "Console in %s did not advance objective (idx=%d)" % [str(room_id), target_site.objectives.index])


func _complete_reach_to_index(target_site: ModularMission, actor: PlayerController3D, target_kind: String) -> void:
	var guard_iters: int = 0
	while target_site.objectives.index < target_site.definition.objectives.size() and guard_iters < 8:
		guard_iters += 1
		var obj: MissionObjective = target_site.definition.objectives[target_site.objectives.index]
		if obj.kind == target_kind:
			return
		assert(obj.kind == "reach", "Expected reach objective before %s, got %s (%s)" % [target_kind, obj.kind, str(obj.id)])
		var room_pos: Vector3 = target_site.level.marker(obj.room, obj.marker if obj.marker != &"" else &"entry")
		var before: int = target_site.objectives.index
		for _j: int in range(25):
			await _place_and_step(actor, room_pos)
			if target_site.objectives.index > before:
				break
		assert(target_site.objectives.index > before, "Reach objective %s did not complete" % str(obj.id))


func run() -> void:
	print("--- Running test_campaign_progression ---")
	net = root.get_node("NetworkManager") as SGCNetworkManager
	campaign_mgr = root.get_node("CampaignManager") as SGCCampaignManager
	assert(net != null and campaign_mgr != null, "Autoloads must be present")

	# Clean reset before test
	campaign_mgr.reset_campaign()

	assert(net.parse_cli_arguments(PackedStringArray(["--mission", MISSION])).get("mission") == MISSION)
	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)

	var lobby := main.current_lobby as LobbyUI
	assert(lobby != null, "Lobby loads")
	assert(net.host_game(0) == OK)

	# Verify lobby displays campaign
	assert(net.selected_mission_id == MISSION)
	lobby._on_start_game_pressed()
	await frames(3)
	await launch()

	# --- 1. Stage 0 (Stage 1 of 3: Infiltration & Intel Recovery)
	assert(campaign_mgr.is_campaign_active, "CampaignManager is active")
	assert(campaign_mgr.current_stage_index == 0)
	assert(net.selected_mission_id == MISSION, "Active campaign keeps MISSION_CAMPAIGN_OPERATION selected")
	assert(site.scene_file_path == "res://scenes/mission/GoauldInfiltrationMission.tscn",
		"Stage 1 must instantiate GoauldInfiltrationMission, got %s" % site.scene_file_path)
	assert(site.mission_id == SGCNetworkManager.MISSION_TRAVEL_INFILTRATION)
	var stage0 := campaign_mgr.get_current_stage()
	assert(stage0.get("stage_id") == "stage_1_intel")

	# Verify Briefing Terminal exists and reflects Stage 1
	var terminal: SGCBriefingTerminal = home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	assert(terminal != null, "Briefing Terminal must be present in SGC Level 27")
	assert("STAGE 1" in terminal.screen_label.text)
	assert("OPERATION HA'TAK STRIKE" in terminal.screen_label.text)

	# Verify SGC dialer uses Stage 0 chevron sequence
	var op1 := home.players_container.get_node("1") as PlayerController3D
	assert(op1 != null, "Host player spawned")
	var dialer := home.dhd_console
	assert(dialer != null)
	op1.global_position = dialer.global_position + Vector3(0, 0, 1.0)
	dialer.start_dialing(op1)
	assert(dialer.current_phase == DHDDialer.DialPhase.CHEVRONS)
	assert(dialer.chevron_sequence == stage0.get("chevron_sequence"), "Dialer sequence must match campaign stage address")
	dialer.cancel_dialing()

	# Simulate stage 0 victory through MissionSession with squad carryover
	op1.health_component.current_health = 95.0
	op1.switch_slot(1)
	if op1.current_weapon != null:
		op1.current_weapon.current_ammo = 42
		op1.current_weapon.reserve_ammo = 150
	op1.c4_charges_remaining = 1
	op1.claymore_charges = 2

	# Verify failure debrief wording before finishing Stage 0 with victory
	var fail_debrief: Dictionary = session._build_debrief(false)
	assert("RETRY REPLAYS STAGE 1" in fail_debrief["subtitle"] and "CARRYOVER PRESERVED" in fail_debrief["subtitle"],
		"Failure debrief must contrast retry vs advance: %s" % fail_debrief["subtitle"])

	session.finish(true)
	await frames(3)
	var debrief_dict: Dictionary = session.last_debrief
	assert("STAGE 1 SECURED" in debrief_dict["title"])
	assert("PROCEED TO NEXT STAGE (STAGE 2/3)" == debrief_dict["leave"])
	assert("Ring Codes" in debrief_dict["subtitle"] and "Stage 2: Mothership Cargo Bay" in debrief_dict["subtitle"],
		"Stage 1 debrief must connect ring codes to Stage 2 cargo bay: %s" % debrief_dict["subtitle"])
	assert("HP 95/" in debrief_dict["subtitle"] and "C4 1" in debrief_dict["subtitle"] and "CLAYMORE 2" in debrief_dict["subtitle"],
		"Stage 1 debrief must display recognizable carried state for preparation: %s" % debrief_dict["subtitle"])

	# --- 2. Advance to Stage 1 via real HUD debrief "Proceed to next stage" button
	var old_home := home.get_instance_id()
	assert(home.hud != null and home.hud.return_btn.text == "PROCEED TO NEXT STAGE (STAGE 2/3)")
	home.hud._on_return_pressed()
	await launch(old_home)
	assert(campaign_mgr.current_stage_index == 1)
	var stage1 := campaign_mgr.get_current_stage()
	assert(stage1.get("stage_id") == "stage_2_breach")
	assert(site.scene_file_path == "res://scenes/mission/GoauldMothershipBoardingMission.tscn",
		"Stage 2 MUST instantiate GoauldMothershipBoardingMission, got %s" % site.scene_file_path)
	assert(site.mission_id == SGCNetworkManager.MISSION_TRAVEL_MOTHERSHIP)
	assert("BOARDING" in site.definition.title, "Stage 2 definition must be Mothership Boarding: %s" % site.definition.title)

	# Verify operative spawned with Stage 0 carried inventory and health
	var op1_stage1 := home.players_container.get_node("1") as PlayerController3D
	assert(op1_stage1 != null)
	assert(op1_stage1.health_component.current_health == 95.0, "Carried health must be preserved across stages")
	assert(op1_stage1.c4_charges_remaining == 1, "Carried C4 charges preserved")
	assert(op1_stage1.claymore_charges == 2, "Carried claymores preserved")

	# Verify Briefing Terminal updated to Stage 2 with prior ring-code intel and carried squad state
	terminal = home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	assert(terminal != null)
	assert("STAGE 2" in terminal.screen_label.text)
	assert("PRIOR INTEL:" in terminal.screen_label.text and "Ring Codes" in terminal.screen_label.text,
		"Stage 2 briefing terminal must trace Stage 1 ring codes into cargo bay breach: %s" % terminal.screen_label.text)
	assert("CARRIED STATE:" in terminal.screen_label.text and "HP 95/" in terminal.screen_label.text and "C4 1" in terminal.screen_label.text,
		"Stage 2 briefing terminal must show carried squad supplies: %s" % terminal.screen_label.text)

	# Verify SGC dialer uses Stage 1 chevron sequence
	dialer = home.dhd_console
	op1_stage1.global_position = dialer.global_position + Vector3(0, 0, 1.0)
	dialer.start_dialing(op1_stage1)
	assert(dialer.chevron_sequence == stage1.get("chevron_sequence"), "Stage 2 dialer sequence matches campaign stage address")
	dialer.cancel_dialing()

	# Sprint 36 proof: Physically reach the Cargo Bay site and interact with its manifest console!
	for enemy: Node in site.enemies.get_children():
		enemy.set_physics_process(false)
	await session.travel_player(op1_stage1, home)
	await frames(3)
	var site_op_stage1 := site.players_container.get_node("1") as PlayerController3D
	assert(site_op_stage1 != null, "Operative traveled to Stage 2 Cargo Bay site")
	site_op_stage1.is_emerging_from_wormhole = false
	await _complete_reach_to_index(site, site_op_stage1, "interact")
	await _use_room_console(site, &"interior_checkpoint", site_op_stage1)
	assert(site.definition.objectives[site.objectives.index].kind == "extract",
		"Using Stage 2 manifest console must advance to extraction")

	# Sprint 36 proof: Retry stays on Stage 2 (Cargo Bay) and does NOT reload Stage 1 compound
	old_home = home.get_instance_id()
	assert(net.request_restart_game())
	await launch(old_home)
	assert(campaign_mgr.current_stage_index == 1, "Retry must stay on Stage 2")
	assert(site.scene_file_path == "res://scenes/mission/GoauldMothershipBoardingMission.tscn",
		"Stage 2 retry must stay on Cargo Bay scene, got %s" % site.scene_file_path)

	# --- 3. Finish Stage 2 and advance via real HUD debrief button to Stage 3 (Bridge & Engineering)
	session.finish(true)
	await frames(3)
	var stage1_debrief: Dictionary = session.last_debrief
	assert("Shipboard Manifest" in stage1_debrief["subtitle"] and "Bridge Blast Door" in stage1_debrief["subtitle"],
		"Stage 2 debrief must explain how manifest unlocks reactor & bridge: %s" % stage1_debrief["subtitle"])
	assert(home.hud.return_btn.text == "PROCEED TO NEXT STAGE (STAGE 3/3)")

	old_home = home.get_instance_id()
	home.hud._on_return_pressed()
	await launch(old_home)
	assert(campaign_mgr.current_stage_index == 2)
	var stage2 := campaign_mgr.get_current_stage()
	assert(stage2.get("stage_id") == "stage_3_objective")
	assert(site.scene_file_path == "res://scenes/mission/GoauldMothershipObjectiveMission.tscn",
		"Stage 3 MUST instantiate GoauldMothershipObjectiveMission, got %s" % site.scene_file_path)
	assert(site.mission_id == SGCNetworkManager.MISSION_MOTHERSHIP_OBJECTIVE)
	assert("BRIDGE & ENGINEERING" in site.definition.title)

	terminal = home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	assert(terminal != null and "STAGE 3" in terminal.screen_label.text)
	assert("Shipboard Manifest" in terminal.screen_label.text and "FIRST" in terminal.screen_label.text,
		"Stage 3 briefing terminal must explain why hyperdrive reactor comes before the Bridge: %s" % terminal.screen_label.text)

	# Sprint 36 proof: Physically reach Stage 3 Engineering reactor & Bridge helm and use both consoles!
	for enemy: Node in site.enemies.get_children():
		enemy.set_physics_process(false)
	var op1_stage2 := home.players_container.get_node("1") as PlayerController3D
	await session.travel_player(op1_stage2, home)
	await frames(3)
	var site_op_stage2 := site.players_container.get_node("1") as PlayerController3D
	assert(site_op_stage2 != null, "Operative traveled to Stage 3 Bridge & Engineering site")
	site_op_stage2.is_emerging_from_wormhole = false
	await _complete_reach_to_index(site, site_op_stage2, "interact")
	await _use_room_console(site, &"engineering", site_op_stage2)
	await _use_room_console(site, &"bridge", site_op_stage2)
	assert(site.definition.objectives[site.objectives.index].kind == "extract",
		"Using Stage 3 reactor + bridge helm consoles must advance to final extraction")

	# Complete final stage via MissionSession
	session.finish(true)
	await frames(3)
	assert(campaign_mgr.campaign_completed, "Campaign must be marked completed")

	# Verify final victory debrief
	var final_debrief: Dictionary = session.last_debrief
	assert("CAMPAIGN VICTORY — OPERATION COMPLETE" in final_debrief["title"])
	assert("FINALIZE CAMPAIGN" == final_debrief["leave"])

	# Briefing Terminal displays Campaign Victory
	terminal = home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	assert(terminal != null)
	assert("CAMPAIGN VICTORY" in terminal.screen_label.text)

	# Clean reset and teardown
	campaign_mgr.reset_campaign()
	campaign_mgr.clear_records()
	assert(not campaign_mgr.is_campaign_active)

	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	main.queue_free()
	await frames(3)
	net.disconnect_game()

	print("PASS: test_campaign_progression completed successfully.")
	await preload("res://tests/support/finish.gd").success(self)
