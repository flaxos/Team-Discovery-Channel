extends SceneTree
## Multi-process ENet verification for Milestone CA-2:
## Host/dedicated server chooses campaign difficulty tier, deterministic run seed & mutators,
## connected client & late-join observer synchronize identical stage variants and objective counts,
## clients cannot mutate difficulty/seed/mutators, and retry + stage advancement stay synchronized.

const CAMPAIGN_MISSION := SGCNetworkManager.MISSION_CAMPAIGN_OPERATION
const TEST_SEED := 733101
const TEST_MODIFIERS := ["shielded_vanguard", "rapid_response"]

var child_pid: int = -1
var observer_pid: int = -1
var output_dir: String = ""
var dedicated_host: bool = false
var net: SGCNetworkManager
var campaign_mgr: SGCCampaignManager
var main: MainGameCoordinator


func _init() -> void:
	call_deferred("run")


func dedicated() -> bool:
	return false


func port_number() -> int:
	return 19896 if dedicated() else 19895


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
	var deadline := Time.get_ticks_msec() + timeout_ms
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
			"--script", "res://tests/test_campaign_variation_multiplayer.gd",
			"--", "--role", peer_role, "--result-dir", output_dir
		]
	)


func wait_worlds(expected_players: int = -1, previous_home: int = 0) -> Array:
	var deadline := Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < deadline:
		var home := main.current_gate_room as GateRoom
		var site := main.current_site as ModularMission
		var has_local := dedicated_host or (home != null and home.players_container.has_node(str(net.local_peer_id)))
		var count_ok := expected_players < 0 or (home != null and home.players_container.get_child_count() == expected_players)
		if home != null and site != null and home.get_instance_id() != previous_home and site.is_started and has_local and count_ok:
			return [home, site]
		await frames(1)
	assert(false, "Two-world campaign failed to load")
	return []


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var engine_args := OS.get_cmdline_args()
	var log_idx := engine_args.find("--log-file")
	var log_dir := engine_args[log_idx + 1].get_base_dir() if log_idx >= 0 else OS.get_user_data_dir()
	var r := role()
	dedicated_host = dedicated() and r == "host"
	net = root.get_node("NetworkManager") as SGCNetworkManager
	campaign_mgr = root.get_node("CampaignManager") as SGCCampaignManager
	output_dir = args[args.find("--result-dir") + 1] if r != "host" else log_dir.path_join("ca2-mp-" + str(OS.get_process_id()))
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
	print("PASS ca2 variation %s (dedicated=%s)" % [r, str(dedicated_host)])
	await preload("res://tests/support/finish.gd").success(self)


func run_host() -> void:
	campaign_mgr.reset_campaign()
	net.is_dedicated_server = dedicated_host
	assert(net.set_mission(CAMPAIGN_MISSION))
	assert(net.set_mission_difficulty(SGCNetworkManager.DIFFICULTY_HARD))
	assert(net.set_run_variation(TEST_SEED, TEST_MODIFIERS))
	if not dedicated_host:
		campaign_mgr.start_campaign(null, SGCNetworkManager.DIFFICULTY_HARD, TEST_SEED, TEST_MODIFIERS)
	assert(net.host_game(port_number()) == OK)

	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	if not dedicated_host:
		net.request_start_game()

	var stage0_worlds := await wait_worlds(0 if dedicated_host else 1)
	var home: GateRoom = stage0_worlds[0] as GateRoom
	var site: ModularMission = stage0_worlds[1] as ModularMission
	assert(campaign_mgr.is_campaign_active, "CampaignManager must initialize automatically on dedicated launch too")
	assert(net.selected_mission_id == CAMPAIGN_MISSION, "Campaign session keeps MISSION_CAMPAIGN_OPERATION selected")
	assert(site.scene_file_path == "res://scenes/mission/GoauldInfiltrationMission.tscn",
		"Stage 0 must load GoauldInfiltrationMission, got %s" % site.scene_file_path)
	assert(site.active_difficulty == SGCNetworkManager.DIFFICULTY_HARD)
	assert(site.active_run_seed == TEST_SEED)
	var expected_obj_count: int = site.definition.objectives.size()
	mark("host_stage0_ready", str(expected_obj_count))

	child_pid = _spawn_peer("client", "client.log")
	assert(child_pid > 0)
	assert(await marked("client_stage0_ok"), "Main client verified Stage 0 variation & authority guards")

	observer_pid = _spawn_peer("observer", "observer.log")
	assert(observer_pid > 0)
	assert(await marked("observer_verified"), "Late-join observer synced CA-2 tier/seed/modifiers")
	if not dedicated_host:
		mark("observer_can_leave")

	var old_home_id: int = home.get_instance_id()
	assert(await marked("client_ready_retry"))
	if not dedicated_host:
		assert(net.request_restart_game())
	var retry_worlds := await wait_worlds(2 if dedicated_host else 2, old_home_id)
	var retry_home: GateRoom = retry_worlds[0] as GateRoom
	var retry_site: ModularMission = retry_worlds[1] as ModularMission
	assert(retry_site.scene_file_path == "res://scenes/mission/GoauldInfiltrationMission.tscn",
		"Stage 0 retry must stay on GoauldInfiltrationMission, got %s" % retry_site.scene_file_path)
	assert(retry_site.active_run_seed == TEST_SEED)
	assert(retry_site.definition.objectives.size() == expected_obj_count)
	mark("host_retry_ok")
	assert(await marked("client_retry_ok"), "Client verified Stage 0 retry before Stage 1 advance")

	# Sprint 36: Advance campaign to Stage 1 (Mothership Cargo Bay) through the real MissionSession victory +
	# HUD Proceed path! On dedicated server, BOTH clients press Proceed concurrently and produce ONE transition.
	old_home_id = retry_home.get_instance_id()
	# First prove a failed stage cannot be advanced via request_advance_campaign_stage
	campaign_mgr.record_stage_completion({"kill_count": 2, "duration_seconds": 30, "stealth": "ALARM RAISED", "lost_count": 1}, false, {})
	assert(not campaign_mgr.can_advance_current_stage(), "Failed stage must not unlock campaign advance")
	assert(not net.request_advance_campaign_stage(), "Server must reject advance before stage victory")

	main.session.finish(true)
	await frames(6)
	assert(campaign_mgr.can_advance_current_stage(), "Victorious stage 0 unlocks advance")
	if dedicated_host:
		mark("host_advance_ready")
	else:
		assert(retry_home.hud != null and retry_home.hud.return_btn.text == "PROCEED TO NEXT STAGE (STAGE 2/3)")
		retry_home.hud._on_return_pressed()

	var stage1_worlds := await wait_worlds(2, old_home_id)
	var stage1_site: ModularMission = stage1_worlds[1] as ModularMission
	assert(campaign_mgr.current_stage_index == 1, "Two simultaneous dedicated Proceed requests must produce exactly ONE advance (got stage %d)" % campaign_mgr.current_stage_index)
	assert(stage1_site.scene_file_path == "res://scenes/mission/GoauldMothershipBoardingMission.tscn",
		"Stage 1 MUST load GoauldMothershipBoardingMission on server, got %s" % stage1_site.scene_file_path)
	assert("BOARDING" in stage1_site.definition.title, "Stage 1 definition must be Mothership Boarding: %s" % stage1_site.definition.title)
	assert(stage1_site.active_difficulty == SGCNetworkManager.DIFFICULTY_HARD)
	assert(stage1_site.active_run_seed == TEST_SEED)
	mark("host_stage1_ok", str(stage1_site.definition.objectives.size()))

	assert(await marked("client_stage1_ok"))
	if dedicated_host:
		assert(await marked("observer_stage1_ok"), "Second dedicated client also transitioned cleanly to Stage 2 Cargo Bay")
		mark("observer_can_leave")

	# Sprint 39: Complete Stage 1 cleanly, advance to Stage 2 finale, trigger bridge alarm
	# (with boss untouched / zero kills on stage 2) and finish via MissionSession so host,
	# guest, and reloaded career history all agree on the exact same post-finale grade & honors.
	campaign_mgr.clear_records()
	campaign_mgr.record_stage_completion({"kill_count": 8, "duration_seconds": 100, "stealth": "UNDETECTED", "lost_count": 0}, true, {})
	assert(campaign_mgr.advance_to_next_stage())
	assert(campaign_mgr.current_stage_index == 2)
	await frames(6)
	stage1_site.alert.alert_level = MissionAlert.Level.ALARM
	stage1_site.alert.spotted = true
	main.session.finish(true)
	await frames(6)

	var host_debrief: Dictionary = main.session.last_debrief
	var host_summary: Dictionary = campaign_mgr.get_campaign_summary()
	assert(campaign_mgr.campaign_completed, "Host campaign must be completed after finale")
	assert(host_debrief.get("campaign_rating") == "A", "Finale alarm must drop host debrief grade from S to A (got %s)" % str(host_debrief.get("campaign_rating")))
	assert(host_summary.get("rating") == "A")
	var host_honors: Array = host_debrief.get("campaign_honors", [])
	assert(not host_honors.has(MissionDifficulty.HONOR_GHOST_SQUAD), "Bridge alarm must strip GHOST SQUAD")
	assert(host_honors.has(MissionDifficulty.HONOR_HARD_COMPLETION), "Hard finale must earn HARD MODE CLEAR")
	assert(not host_honors.has("SYSTEM LORD SLAYER"))
	assert(host_summary.get("honors") == host_honors)

	# Verify persisted career record reloads identically from disk
	var career_check := SGCCampaignManager.new()
	career_check.name = "CareerReloadVerifier"
	root.add_child(career_check)
	assert(career_check.load_records(), "Host persisted career records must load cleanly")
	var reloaded := career_check.get_career_records()
	assert(reloaded.get("last_rating") == host_debrief.get("campaign_rating"), "Reloaded career rating must match host debrief")
	assert(reloaded.get("last_honors") == host_honors, "Reloaded career honors must match host debrief")
	career_check.queue_free()

	mark("host_finale_ok", JSON.stringify({
		"rating": host_debrief.get("campaign_rating", ""),
		"honors": host_honors,
		"subtitle": host_debrief.get("subtitle", "")
	}))
	assert(await marked("client_done"))


func run_client() -> void:
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	net.player_name = "CA2 Carter"
	net.selected_class_id = SGCNetworkManager.CLASS_CARTER_TECH
	assert(net.join_game("127.0.0.1", port_number()) == OK)

	assert(await marked("host_stage0_ready"))
	var expected_obj_count: int = FileAccess.get_file_as_string(output_dir.path_join("host_stage0_ready")).to_int()
	var worlds0 := await wait_worlds()
	var home0: GateRoom = worlds0[0] as GateRoom
	var site0: ModularMission = worlds0[1] as ModularMission

	assert(campaign_mgr.is_campaign_active)
	assert(campaign_mgr.campaign_difficulty == SGCNetworkManager.DIFFICULTY_HARD)
	assert(campaign_mgr.run_seed == TEST_SEED)
	assert(campaign_mgr.active_modifiers == TEST_MODIFIERS)
	assert(site0.active_difficulty == SGCNetworkManager.DIFFICULTY_HARD)
	assert(site0.active_run_seed == TEST_SEED)
	assert(site0.definition.objectives.size() == expected_obj_count, "Client objective count must match host variant")

	var terminal := home0.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	assert(terminal != null and "HARD" in terminal.screen_label.text and str(TEST_SEED) in terminal.screen_label.text)

	# Client cannot mutate host difficulty, seed, or modifiers
	assert(not net.set_mission_difficulty(SGCNetworkManager.DIFFICULTY_EASY))
	assert(not campaign_mgr.set_campaign_difficulty(MissionDifficulty.TIER_EASY))
	assert(not campaign_mgr.set_run_seed(999999))
	assert(not campaign_mgr.set_campaign_modifiers([]))
	assert(campaign_mgr.campaign_difficulty == SGCNetworkManager.DIFFICULTY_HARD)
	assert(campaign_mgr.run_seed == TEST_SEED)
	assert(campaign_mgr.active_modifiers == TEST_MODIFIERS)

	mark("client_stage0_ok")
	assert(await marked("observer_verified"))

	var old_home_id: int = home0.get_instance_id()
	mark("client_ready_retry")
	if dedicated():
		# Give dedicated host one beat to observe client_ready_retry before client requests restart
		await frames(10)
		assert(net.request_restart_game())
	var retry_worlds := await wait_worlds(-1, old_home_id)
	var retry_home: GateRoom = retry_worlds[0] as GateRoom
	var retry_site: ModularMission = retry_worlds[1] as ModularMission
	assert(await marked("host_retry_ok"))
	assert(retry_site.active_run_seed == TEST_SEED)
	assert(retry_site.definition.objectives.size() == expected_obj_count)
	mark("client_retry_ok")

	old_home_id = retry_home.get_instance_id()
	if dedicated():
		assert(await marked("host_advance_ready"))
		var proceed_deadline := Time.get_ticks_msec() + 15000
		while retry_home.hud.return_btn.text != "PROCEED TO NEXT STAGE (STAGE 2/3)" and Time.get_ticks_msec() < proceed_deadline:
			await frames(1)
		assert(retry_home.hud.return_btn.text == "PROCEED TO NEXT STAGE (STAGE 2/3)")
		retry_home.hud._on_return_pressed()
	assert(await marked("host_stage1_ok"))
	var stage1_objs: int = FileAccess.get_file_as_string(output_dir.path_join("host_stage1_ok")).to_int()
	var stage1_worlds := await wait_worlds(-1, old_home_id)
	var stage1_home: GateRoom = stage1_worlds[0] as GateRoom
	var stage1_site: ModularMission = stage1_worlds[1] as ModularMission
	assert(campaign_mgr.current_stage_index == 1)
	assert(stage1_site.scene_file_path == "res://scenes/mission/GoauldMothershipBoardingMission.tscn",
		"Client Stage 1 MUST load GoauldMothershipBoardingMission, got %s" % stage1_site.scene_file_path)
	assert("BOARDING" in stage1_site.definition.title)
	assert(stage1_site.active_difficulty == SGCNetworkManager.DIFFICULTY_HARD)
	assert(stage1_site.definition.objectives.size() == stage1_objs)
	mark("client_stage1_ok")

	# Sprint 39: Verify guest HUD debrief, session debrief, and synced CampaignManager summary match host finale
	assert(await marked("host_finale_ok"))
	var host_payload: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(output_dir.path_join("host_finale_ok"))) as Dictionary
	var finale_deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < finale_deadline:
		if campaign_mgr.campaign_completed and not main.session.last_debrief.is_empty():
			break
		await frames(1)
	assert(campaign_mgr.campaign_completed, "Client must sync campaign_completed after finale")
	var guest_debrief: Dictionary = main.session.last_debrief
	var guest_summary: Dictionary = campaign_mgr.get_campaign_summary()
	assert(guest_debrief.get("campaign_rating") == host_payload.get("rating"), "Guest debrief rating must match host")
	assert(guest_summary.get("rating") == host_payload.get("rating"), "Guest campaign summary rating must match host")
	assert(guest_debrief.get("campaign_honors") == host_payload.get("honors"), "Guest debrief honors must match host")
	assert(guest_summary.get("honors") == host_payload.get("honors"), "Guest summary honors must match host")
	assert(guest_debrief.get("subtitle") == host_payload.get("subtitle"), "Guest debrief subtitle must match host")
	assert(stage1_home.hud.debrief_subtitle.text == str(host_payload.get("subtitle", "")), "Guest HUD debrief text must match host")

	mark("client_done")


func run_observer() -> void:
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	net.player_name = "CA2 LateJoiner"
	net.selected_class_id = SGCNetworkManager.CLASS_ONEILL_RECON
	assert(net.join_game("127.0.0.1", port_number()) == OK)

	var expected_obj_count: int = FileAccess.get_file_as_string(output_dir.path_join("host_stage0_ready")).to_int()
	var obs_worlds := await wait_worlds()
	var obs_home: GateRoom = obs_worlds[0] as GateRoom
	var obs_site: ModularMission = obs_worlds[1] as ModularMission
	assert(campaign_mgr.is_campaign_active)
	assert(obs_site.scene_file_path == "res://scenes/mission/GoauldInfiltrationMission.tscn")
	assert(campaign_mgr.campaign_difficulty == SGCNetworkManager.DIFFICULTY_HARD)
	assert(campaign_mgr.run_seed == TEST_SEED)
	assert(campaign_mgr.active_modifiers == TEST_MODIFIERS)
	assert(obs_site.active_difficulty == SGCNetworkManager.DIFFICULTY_HARD)
	assert(obs_site.definition.objectives.size() == expected_obj_count)

	mark("observer_verified")
	if dedicated():
		# Wait through Stage 0 retry, then also press Proceed concurrently with client 1 on dedicated server
		var obs_retry_worlds := await wait_worlds(-1, obs_home.get_instance_id())
		var obs_retry_home: GateRoom = obs_retry_worlds[0] as GateRoom
		assert(await marked("host_advance_ready"))
		var obs_proceed_deadline := Time.get_ticks_msec() + 15000
		while obs_retry_home.hud.return_btn.text != "PROCEED TO NEXT STAGE (STAGE 2/3)" and Time.get_ticks_msec() < obs_proceed_deadline:
			await frames(1)
		obs_retry_home.hud._on_return_pressed()
		var obs_stage1_worlds := await wait_worlds(-1, obs_retry_home.get_instance_id())
		var obs_stage1_site: ModularMission = obs_stage1_worlds[1] as ModularMission
		assert(campaign_mgr.current_stage_index == 1, "Second client sees single advance to Stage 1")
		assert(obs_stage1_site.scene_file_path == "res://scenes/mission/GoauldMothershipBoardingMission.tscn")
		mark("observer_stage1_ok")
	assert(await marked("observer_can_leave"))
