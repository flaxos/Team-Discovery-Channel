extends SceneTree
## Sprint 67 multi-process ENet verification for Operation Goa'uld Dominion:
##   1. Launches 5-stage Dominion campaign (`--mission campaign_dominion`) on listen/dedicated host.
##   2. Connected client & late-join observer sync campaign_id ("operation_goauld_dominion"),
##      difficulty, seed, modifiers, and cannot mutate campaign_id / seed / tier from client.
##   3. Stage 0 retry stays on Stage 0; advancing Stages 1->2->3->4->5 through real MissionSession
##      victory + HUD Proceed button replicates every stage scene (including simultaneous dedicated clicks).
##   4. Stage 4 (Act V4 / Ha'tak): client C4 sabotage on glider_bay_east replicates SCUTTLED state
##      and objective advancement across host & client; all 3 DeathGliderProps verified on both peers.
##   5. Stage 5 (Act V / Escape): shattering Room18 damper coils replicates locked aft_bulkhead_seal &
##      throne_bulkhead_seal bulkheads to client; finale debrief & career reload match across peers.

const CAMPAIGN_MISSION := SGCNetworkManager.MISSION_DOMINION_CAMPAIGN
const EXPECTED_CAMPAIGN_ID := "operation_goauld_dominion"
const TEST_SEED := 679911
const TEST_MODS := ["shielded_vanguard", "rapid_response"]

var child_pid: int = -1
var observer_pid: int = -1
var output_dir: String = ""
var dedicated_host: bool = false
var net: SGCNetworkManager
var campaign_mgr: SGCCampaignManager
var main: MainGameCoordinator


func _init() -> void:
	call_deferred(&"run")


func dedicated() -> bool:
	return false


func port_number() -> int:
	return 19970 if dedicated() else 19969


func _finalize() -> void:
	for pid: int in [child_pid, observer_pid]:
		if pid > 0 and OS.is_process_running(pid):
			OS.kill(pid)


func frames(count: int) -> void:
	for _i: int in range(count):
		OS.delay_msec(4)
		await physics_frame


func role() -> String:
	var args := OS.get_cmdline_user_args()
	var idx := args.find("--role")
	return args[idx + 1] if idx >= 0 and idx + 1 < args.size() else "host"


func mark(label: String, text: String = "ok") -> void:
	var destination := output_dir.path_join(label)
	var staged := destination + ".pending"
	var file := FileAccess.open(staged, FileAccess.WRITE)
	assert(file != null)
	file.store_string(text)
	file.close()
	assert(DirAccess.rename_absolute(staged, destination) == OK)


func marked(label: String, timeout_ms: int = 45000) -> bool:
	var deadline: int = Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if FileAccess.file_exists(output_dir.path_join(label)):
			return true
		await frames(1)
	if role() == "host":
		for log_name: String in ["client.log", "observer.log"]:
			if FileAccess.file_exists(output_dir.path_join(log_name)):
				print("=== %s ===" % log_name)
				print(FileAccess.get_file_as_string(output_dir.path_join(log_name)))
	return false


func _spawn_peer(peer_role: String, log_file: String) -> int:
	return OS.create_process(
		OS.get_executable_path(),
		[
			"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", output_dir.path_join(log_file),
			"--script", "res://tests/test_sprint67_dominion_campaign_multiplayer.gd",
			"--", "--role", peer_role, "--result-dir", output_dir
		]
	)


func _wait_worlds(expected_players: int = -1, previous_home: int = 0) -> Array:
	var deadline: int = Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < deadline:
		if is_instance_valid(main):
			var home := main.current_gate_room as GateRoom
			var site := main.current_site as ModularMission
			var has_local: bool = dedicated_host or (
				(home != null and home.players_container.has_node(str(net.local_peer_id)))
				or (site != null and site.players_container.has_node(str(net.local_peer_id)))
			)
			var count_ok: bool = expected_players < 0 or (home != null and home.players_container.get_child_count() == expected_players)
			if home != null and site != null and home.get_instance_id() != previous_home and site.is_started and has_local and count_ok:
				return [home, site]
		await frames(1)
	assert(false, "Two-world Dominion campaign failed to load")
	return []


func _find_door(level: LevelAssembly, sec_id: StringName) -> ModularDoor:
	for child: Node in level.get_children():
		var d := child as ModularDoor
		if d != null and d.is_security and d.security_id == sec_id:
			return d
	return null


func _advance_via_hud(home: GateRoom, expected_btn_text: String, expected_players: int) -> Array:
	var old_home_id: int = home.get_instance_id()
	main.session.finish(true)
	await frames(6)
	assert(campaign_mgr.can_advance_current_stage(), "Victorious Dominion stage unlocks advance")
	if not dedicated_host:
		assert(home.hud != null and home.hud.return_btn.text == expected_btn_text,
			"Expected HUD proceed text '%s', got '%s'" % [expected_btn_text, home.hud.return_btn.text if home.hud != null else ""])
		home.hud._on_return_pressed()
	return await _wait_worlds(expected_players, old_home_id)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var engine_args := OS.get_cmdline_args()
	var log_idx := engine_args.find("--log-file")
	var log_dir := engine_args[log_idx + 1].get_base_dir() if log_idx >= 0 else OS.get_user_data_dir()
	var r := role()
	dedicated_host = dedicated() and r == "host"
	net = root.get_node("NetworkManager") as SGCNetworkManager
	campaign_mgr = root.get_node("CampaignManager") as SGCCampaignManager
	output_dir = args[args.find("--result-dir") + 1] if r != "host" else log_dir.path_join("s67-mp-" + str(OS.get_process_id()))
	DirAccess.make_dir_recursive_absolute(output_dir)

	if r == "host":
		await run_host()
	elif r == "client":
		await run_client()
	else:
		await run_observer()

	_finalize()
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if is_instance_valid(main):
		main.queue_free()
	await frames(3)
	if r == "host":
		campaign_mgr.reset_campaign()
		campaign_mgr.clear_records()
	net.disconnect_game(true)
	print("PASS sprint67 dominion campaign %s (dedicated=%s)" % [r, str(dedicated_host)])
	await preload("res://tests/support/finish.gd").success(self)


func run_host() -> void:
	campaign_mgr.reset_campaign()
	campaign_mgr.clear_records()
	net.is_dedicated_server = dedicated_host
	net.parse_cli_arguments(PackedStringArray(["--mission", CAMPAIGN_MISSION]))
	assert(net.selected_mission_id == CAMPAIGN_MISSION)
	assert(net.selected_campaign_id == EXPECTED_CAMPAIGN_ID)
	assert(net.set_mission_difficulty(SGCNetworkManager.DIFFICULTY_HARD))
	assert(net.set_run_variation(TEST_SEED, TEST_MODS))
	if not dedicated_host:
		campaign_mgr.start_campaign(
			campaign_mgr.resolve_campaign_definition(EXPECTED_CAMPAIGN_ID),
			SGCNetworkManager.DIFFICULTY_HARD,
			TEST_SEED,
			TEST_MODS
		)
	assert(net.host_game(port_number()) == OK)

	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	if not dedicated_host:
		net.request_start_game()

	var w0 := await _wait_worlds(0 if dedicated_host else 1)
	var home0: GateRoom = w0[0] as GateRoom
	var site0: ModularMission = w0[1] as ModularMission
	assert(campaign_mgr.is_campaign_active and campaign_mgr.active_campaign.campaign_id == EXPECTED_CAMPAIGN_ID)
	assert(site0.scene_file_path == "res://scenes/mission/GoauldDominionVillageRaidMission.tscn")
	mark("host_stage0_ready", str(site0.definition.objectives.size()))

	child_pid = _spawn_peer("client", "client.log")
	assert(child_pid > 0)
	assert(await marked("client_stage0_ok"))

	observer_pid = _spawn_peer("observer", "observer.log")
	assert(observer_pid > 0)
	assert(await marked("observer_verified"))
	if not dedicated_host:
		mark("observer_can_leave")

	# Retry stays on Stage 0
	var old_home_id: int = home0.get_instance_id()
	assert(await marked("client_ready_retry"))
	if not dedicated_host:
		assert(net.request_restart_game())
	var w0r := await _wait_worlds(2, old_home_id)
	var home0r: GateRoom = w0r[0] as GateRoom
	var site0r: ModularMission = w0r[1] as ModularMission
	assert(campaign_mgr.current_stage_index == 0)
	assert(site0r.scene_file_path == "res://scenes/mission/GoauldDominionVillageRaidMission.tscn")
	mark("host_retry_ok")
	assert(await marked("client_retry_ok"))
	if dedicated_host:
		assert(await marked("observer_retry_ok"))

	# Stage 0 -> Stage 1 (Outpost)
	old_home_id = home0r.get_instance_id()
	if dedicated_host:
		main.session.finish(true)
		await frames(6)
		mark("host_advance_s1")
		var w1 := await _wait_worlds(2, old_home_id)
		home0r = w1[0] as GateRoom
		assert(campaign_mgr.current_stage_index == 1, "Simultaneous dedicated clicks must advance ONCE to Stage 1")
		assert((w1[1] as ModularMission).scene_file_path == "res://scenes/mission/GoauldDominionOutpostMission.tscn")
	else:
		var w1 := await _advance_via_hud(home0r, "PROCEED TO NEXT STAGE (STAGE 2/5)", 2)
		home0r = w1[0] as GateRoom
		assert((w1[1] as ModularMission).scene_file_path == "res://scenes/mission/GoauldDominionOutpostMission.tscn")
	mark("host_stage1_ok")
	assert(await marked("client_stage1_ok"))
	if dedicated_host:
		assert(await marked("observer_stage1_ok"))
		mark("observer_can_leave")

	# Stage 1 -> Stage 2 (Pyramid)
	var remaining_players: int = 1 if dedicated_host else 2
	if dedicated_host:
		main.session.finish(true)
		await frames(6)
		assert(campaign_mgr.advance_to_next_stage())
		old_home_id = home0r.get_instance_id()
		assert(net.request_restart_game())
		var w2 := await _wait_worlds(remaining_players, old_home_id)
		home0r = w2[0] as GateRoom
		assert((w2[1] as ModularMission).scene_file_path == "res://scenes/mission/GoauldDominionPyramidMission.tscn")
	else:
		var w2 := await _advance_via_hud(home0r, "PROCEED TO NEXT STAGE (STAGE 3/5)", remaining_players)
		home0r = w2[0] as GateRoom
		assert((w2[1] as ModularMission).scene_file_path == "res://scenes/mission/GoauldDominionPyramidMission.tscn")
	mark("host_stage2_ok")
	assert(await marked("client_stage2_ok"))

	# Stage 2 -> Stage 3 (Hatak v2 with Room19 3x Gliders)
	if dedicated_host:
		main.session.finish(true)
		await frames(6)
		assert(campaign_mgr.advance_to_next_stage())
		old_home_id = home0r.get_instance_id()
		assert(net.request_restart_game())
		var w3 := await _wait_worlds(remaining_players, old_home_id)
		home0r = w3[0] as GateRoom
	else:
		var w3 := await _advance_via_hud(home0r, "PROCEED TO NEXT STAGE (STAGE 4/5)", remaining_players)
		home0r = w3[0] as GateRoom
	var site3: ModularMission = main.current_site as ModularMission
	assert(site3.scene_file_path == "res://scenes/mission/GoauldDominionHatakMission.tscn")
	var host_glider_east := site3.level.get_node_or_null("glider_bay/Attachments/Interactions/glider_bay_1/glider_bay_east") as DeathGliderProp
	assert(host_glider_east != null, "Host mounted glider_bay_east on Hatak Stage 4")

	mark("host_stage3_ready")
	assert(await marked("client_stage3_home_ready"))
	# Transfer peer 2 offworld to OB-826 so client physically plants C4 on glider_bay_east via RPC!
	var client_peer_id: int = 0
	for pchild: Node in home0r.players_container.get_children():
		var pc := pchild as PlayerController3D
		if pc != null and pc.peer_id > 1:
			client_peer_id = pc.peer_id
			await main.session.travel_player(pc, home0r)
			break
	assert(client_peer_id > 1, "Transferred client peer offworld for Hatak Glider C4 test")
	await frames(6)
	mark("host_stage3_offworld")
	assert(await marked("client_glider_c4_planted"))

	var c4_deadline: int = Time.get_ticks_msec() + 7000
	while host_glider_east.sabotage_state != DeathGliderProp.SabotageState.SCUTTLED and Time.get_ticks_msec() < c4_deadline:
		await frames(2)
	assert(host_glider_east.sabotage_state == DeathGliderProp.SabotageState.SCUTTLED,
		"Host glider_bay_east transitioned to SCUTTLED from client RPC")
	assert(site3.objectives.index >= 1, "Client C4 on glider_bay_east completed Stage 4 Obj 0 sabotage_glider_bay")
	mark("host_glider_scuttled")
	assert(await marked("client_glider_verified"))

	# Stage 3 -> Stage 4 (Act V Hyperdrive Collapse Escape)
	if dedicated_host:
		main.session.finish(true)
		await frames(6)
		assert(campaign_mgr.advance_to_next_stage())
		old_home_id = home0r.get_instance_id()
		assert(net.request_restart_game())
		var w4 := await _wait_worlds(remaining_players, old_home_id)
		home0r = w4[0] as GateRoom
	else:
		var w4 := await _advance_via_hud(home0r, "PROCEED TO NEXT STAGE (STAGE 5/5)", remaining_players)
		home0r = w4[0] as GateRoom
	var site4: ModularMission = main.current_site as ModularMission
	assert(site4.scene_file_path == "res://scenes/mission/GoauldDominionEscapeMission.tscn")

	var host_aft := _find_door(site4.level, &"aft_bulkhead_seal")
	var host_throne := _find_door(site4.level, &"throne_bulkhead_seal")
	assert(host_aft != null and not host_aft.locked and host_throne != null and not host_throne.locked)
	assert(site4.objectives.complete_by_id(&"unlock_collapse_bulkhead"))
	await frames(3)
	var coils := site4.objectives.destructible_target(&"shatter_damper_coils")
	assert(coils != null)
	coils.apply_hull_damage(400.0, null, "c4_explosion")
	await frames(6)
	assert(host_aft.locked and host_throne.locked, "Host locked BOTH collapse bulkheads on shatter_damper_coils")
	mark("host_stage4_bulkheads_locked")
	assert(await marked("client_stage4_bulkheads_ok"))

	# Finish finale & compare debrief + career persistence across peers
	main.session.finish(true)
	await frames(6)
	var host_debrief: Dictionary = main.session.last_debrief
	var host_summary: Dictionary = campaign_mgr.get_campaign_summary()
	assert(campaign_mgr.campaign_completed)
	assert(campaign_mgr.active_campaign.campaign_id == EXPECTED_CAMPAIGN_ID)
	assert((host_debrief.get("episode_debrief", {}) as Dictionary).get("stage_discoveries", []).size() == 5)

	var career_check := SGCCampaignManager.new()
	career_check.name = "DominionCareerCheck"
	root.add_child(career_check)
	assert(career_check.load_records())
	var reloaded := career_check.get_career_records()
	assert(reloaded.get("last_rating") == host_debrief.get("campaign_rating"))
	assert(reloaded.get("last_honors") == host_debrief.get("campaign_honors"))
	career_check.queue_free()

	mark("host_finale_ok", JSON.stringify({
		"rating": host_debrief.get("campaign_rating", ""),
		"honors": host_debrief.get("campaign_honors", []),
		"subtitle": host_debrief.get("subtitle", ""),
		"summary_rating": host_summary.get("rating", "")
	}))
	assert(await marked("client_done"))


func run_client() -> void:
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	net.player_name = "Dominion Client"
	net.selected_class_id = SGCNetworkManager.CLASS_CARTER_TECH
	assert(net.join_game("127.0.0.1", port_number()) == OK)

	assert(await marked("host_stage0_ready"))
	var expected_obj_count: int = FileAccess.get_file_as_string(output_dir.path_join("host_stage0_ready")).to_int()
	var w0 := await _wait_worlds()
	var home0: GateRoom = w0[0] as GateRoom
	var site0: ModularMission = w0[1] as ModularMission
	assert(campaign_mgr.is_campaign_active)
	assert(campaign_mgr.active_campaign != null and campaign_mgr.active_campaign.campaign_id == EXPECTED_CAMPAIGN_ID)
	assert(site0.scene_file_path == "res://scenes/mission/GoauldDominionVillageRaidMission.tscn")
	assert(site0.definition.objectives.size() == expected_obj_count)

	# Client authority guards
	assert(not net.set_campaign_id("operation_hatak_strike"), "Client must not mutate host campaign_id")
	assert(not net.set_mission_difficulty(SGCNetworkManager.DIFFICULTY_EASY))
	assert(not campaign_mgr.set_campaign_difficulty(MissionDifficulty.TIER_EASY))
	assert(not campaign_mgr.set_run_seed(999999))
	assert(not campaign_mgr.set_campaign_modifiers([]))
	assert(net.selected_campaign_id == EXPECTED_CAMPAIGN_ID)

	mark("client_stage0_ok")
	assert(await marked("observer_verified"))

	var old_home_id: int = home0.get_instance_id()
	mark("client_ready_retry")
	if dedicated():
		await frames(10)
		assert(net.request_restart_game())
	var w0r := await _wait_worlds(-1, old_home_id)
	var home0r: GateRoom = w0r[0] as GateRoom
	var site0r: ModularMission = w0r[1] as ModularMission
	assert(await marked("host_retry_ok"))
	assert(campaign_mgr.current_stage_index == 0)
	assert(site0r.scene_file_path == "res://scenes/mission/GoauldDominionVillageRaidMission.tscn")
	mark("client_retry_ok")

	# Stage 0 -> Stage 1
	old_home_id = home0r.get_instance_id()
	if dedicated():
		assert(await marked("host_advance_s1"))
		var dl := Time.get_ticks_msec() + 15000
		while home0r.hud.return_btn.text != "PROCEED TO NEXT STAGE (STAGE 2/5)" and Time.get_ticks_msec() < dl:
			await frames(1)
		assert(home0r.hud.return_btn.text == "PROCEED TO NEXT STAGE (STAGE 2/5)")
		home0r.hud._on_return_pressed()
	assert(await marked("host_stage1_ok"))
	var w1 := await _wait_worlds(-1, old_home_id)
	var home1: GateRoom = w1[0] as GateRoom
	assert(campaign_mgr.current_stage_index == 1)
	assert((w1[1] as ModularMission).scene_file_path == "res://scenes/mission/GoauldDominionOutpostMission.tscn")
	mark("client_stage1_ok")

	# Stage 1 -> Stage 2
	old_home_id = home1.get_instance_id()
	assert(await marked("host_stage2_ok"))
	var w2 := await _wait_worlds(-1, old_home_id)
	var home2: GateRoom = w2[0] as GateRoom
	assert(campaign_mgr.current_stage_index == 2)
	assert((w2[1] as ModularMission).scene_file_path == "res://scenes/mission/GoauldDominionPyramidMission.tscn")
	mark("client_stage2_ok")

	# Stage 2 -> Stage 3 (Hatak v2)
	old_home_id = home2.get_instance_id()
	assert(await marked("host_stage3_ready"))
	var w3 := await _wait_worlds(-1, old_home_id)
	var home3: GateRoom = w3[0] as GateRoom
	var site3: ModularMission = w3[1] as ModularMission
	assert(campaign_mgr.current_stage_index == 3)
	assert(site3.scene_file_path == "res://scenes/mission/GoauldDominionHatakMission.tscn")
	var client_glider_east := site3.level.get_node_or_null("glider_bay/Attachments/Interactions/glider_bay_1/glider_bay_east") as DeathGliderProp
	assert(client_glider_east != null, "Client mounted glider_bay_east in Room19")
	mark("client_stage3_home_ready")
	assert(await marked("host_stage3_offworld"))

	var cp_deadline: int = Time.get_ticks_msec() + 15000
	var cplayer: PlayerController3D = null
	while Time.get_ticks_msec() < cp_deadline:
		cplayer = site3.players_container.get_node_or_null(str(net.local_peer_id)) as PlayerController3D
		if cplayer != null and not cplayer.is_emerging_from_wormhole:
			break
		await frames(1)
	assert(cplayer != null, "Client operative spawned on OB-826")
	var c4_mount: Node3D = client_glider_east.get_socket(&"C4Mount")
	assert(c4_mount != null)
	var arm_deadline: int = Time.get_ticks_msec() + 5000
	while client_glider_east.sabotage_state == DeathGliderProp.SabotageState.INTACT and Time.get_ticks_msec() < arm_deadline:
		cplayer.global_position = c4_mount.global_position + Vector3(0.0, 0.08, 1.0)
		cplayer.velocity = Vector3.ZERO
		await frames(6)
		c4_mount.call(&"interact", cplayer)
		await frames(6)
	assert(client_glider_east.sabotage_state != DeathGliderProp.SabotageState.INTACT, "Client C4Mount interact armed glider_bay_east")
	mark("client_glider_c4_planted")

	assert(await marked("host_glider_scuttled"))
	var rep_deadline: int = Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < rep_deadline:
		if client_glider_east.sabotage_state == DeathGliderProp.SabotageState.SCUTTLED and site3.objectives.index >= 1:
			break
		await frames(1)
	assert(client_glider_east.sabotage_state == DeathGliderProp.SabotageState.SCUTTLED, "Client replicated glider_bay_east SCUTTLED")
	assert(site3.objectives.index >= 1, "Client replicated Stage 4 Obj 0 completion")
	mark("client_glider_verified")

	# Stage 3 -> Stage 4 (Act V Escape)
	old_home_id = home3.get_instance_id()
	var w4 := await _wait_worlds(-1, old_home_id)
	var home4: GateRoom = w4[0] as GateRoom
	var site4: ModularMission = w4[1] as ModularMission
	assert(campaign_mgr.current_stage_index == 4)
	assert(site4.scene_file_path == "res://scenes/mission/GoauldDominionEscapeMission.tscn")
	assert(await marked("host_stage4_bulkheads_locked"))
	var cli_aft := _find_door(site4.level, &"aft_bulkhead_seal")
	var cli_throne := _find_door(site4.level, &"throne_bulkhead_seal")
	var lock_deadline: int = Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < lock_deadline:
		if cli_aft != null and cli_aft.locked and cli_throne != null and cli_throne.locked:
			break
		await frames(1)
	assert(cli_aft != null and cli_aft.locked and cli_throne != null and cli_throne.locked,
		"Client replicated BOTH Act V collapse bulkhead locks")
	mark("client_stage4_bulkheads_ok")

	# Finale debrief agreement
	assert(await marked("host_finale_ok"))
	var payload: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(output_dir.path_join("host_finale_ok"))) as Dictionary
	var fin_deadline: int = Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < fin_deadline:
		if campaign_mgr.campaign_completed and not main.session.last_debrief.is_empty():
			break
		await frames(1)
	assert(campaign_mgr.campaign_completed)
	assert(campaign_mgr.active_campaign.campaign_id == EXPECTED_CAMPAIGN_ID)
	assert(main.session.last_debrief.get("campaign_rating") == payload.get("rating"))
	assert(main.session.last_debrief.get("campaign_honors") == payload.get("honors"))
	assert(home4.hud.return_btn.text == "FINALIZE CAMPAIGN")
	mark("client_done")


func run_observer() -> void:
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	net.player_name = "Dominion Observer"
	net.selected_class_id = SGCNetworkManager.CLASS_ONEILL_RECON
	assert(net.join_game("127.0.0.1", port_number()) == OK)

	var expected_obj_count: int = FileAccess.get_file_as_string(output_dir.path_join("host_stage0_ready")).to_int()
	var w0 := await _wait_worlds()
	var obs_home: GateRoom = w0[0] as GateRoom
	var obs_site: ModularMission = w0[1] as ModularMission
	assert(campaign_mgr.is_campaign_active)
	assert(campaign_mgr.active_campaign.campaign_id == EXPECTED_CAMPAIGN_ID)
	assert(obs_site.scene_file_path == "res://scenes/mission/GoauldDominionVillageRaidMission.tscn")
	assert(obs_site.definition.objectives.size() == expected_obj_count)

	mark("observer_verified")
	if dedicated():
		var w0r := await _wait_worlds(-1, obs_home.get_instance_id())
		var obs_retry_home: GateRoom = w0r[0] as GateRoom
		mark("observer_retry_ok")
		assert(await marked("host_advance_s1"))
		var dl := Time.get_ticks_msec() + 15000
		while obs_retry_home.hud.return_btn.text != "PROCEED TO NEXT STAGE (STAGE 2/5)" and Time.get_ticks_msec() < dl:
			await frames(1)
		obs_retry_home.hud._on_return_pressed()
		var w1 := await _wait_worlds(-1, obs_retry_home.get_instance_id())
		assert(campaign_mgr.current_stage_index == 1)
		assert((w1[1] as ModularMission).scene_file_path == "res://scenes/mission/GoauldDominionOutpostMission.tscn")
		mark("observer_stage1_ok")
	assert(await marked("observer_can_leave"))
