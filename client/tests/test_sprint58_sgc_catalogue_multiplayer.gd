extends SceneTree
## Two-process ENet Sprint 58 multiplayer verification (listen host + guest, port 19995):
## 1. Travel Infiltration: variant switch sync (standard -> alarm_escape), split-team return debrief (returned vs home-only).
## 2. Travel Alpha Site Rescue: physical RescuedSurvivor1 replicated on SGC ramp + recovered survivor debrief on both peers.
## 3. SGC Defense: outbound evacuation debrief synced to guest with P4X-650 (ALPHA SITE) & both operative callsigns.

const PORT := 19995
var child_pid: int = -1
var output_dir: String
var net: SGCNetworkManager
var main: MainGameCoordinator
var home: GateRoom
var site: ModularMission
var session: MissionSession
var _checks: int = 0


func _init() -> void:
	call_deferred(&"run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		OS.delay_msec(1)
		await process_frame


func check(cond: bool, msg: String = "Assertion failed") -> void:
	_checks += 1
	if not cond:
		push_error("SPRINT58 MP FAIL (child=%s) [%d]: %s" % [is_child(), _checks, msg])
		if child_pid > 0 and OS.is_process_running(child_pid):
			OS.kill(child_pid)
		quit(1)
		assert(false, msg)


func is_child() -> bool:
	return OS.get_cmdline_user_args().has("--sprint58-mp-child")


func _finalize() -> void:
	if child_pid > 0 and OS.is_process_running(child_pid):
		OS.kill(child_pid)


func mark(label: String, text: String = "ok") -> void:
	FileAccess.open(output_dir.path_join(label), FileAccess.WRITE).store_string(text)


func marked(label: String, timeout_ms: int = 30000) -> bool:
	var deadline: int = Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if FileAccess.file_exists(output_dir.path_join(label)):
			return true
		OS.delay_msec(5)
		await process_frame
	if not is_child():
		print(FileAccess.get_file_as_string(output_dir.path_join("client.log")))
	return false


func _await_worlds(expect_site: bool, prev_home_id: int = 0) -> void:
	var deadline: int = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		home = main.current_gate_room as GateRoom
		site = main.current_site as ModularMission
		session = main.session
		var site_ok: bool = (not expect_site and site == null) or (expect_site and site != null and site.is_started)
		if (
			home != null
			and home.get_instance_id() != prev_home_id
			and site_ok
			and home.players_container.has_node(str(net.local_peer_id))
		):
			return
		await _frames(1)
	check(false, "Worlds failed to start (expect_site=%s)" % str(expect_site))


func _reset_for_next_phase() -> void:
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if is_instance_valid(main):
		main.queue_free()
		main = null
	home = null
	site = null
	session = null
	await _frames(4)
	net.disconnect_game(true)
	await _frames(3)
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(2)


func _spawn_child_process() -> void:
	child_pid = OS.create_process(
		OS.get_executable_path(),
		[
			"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", output_dir.path_join("client.log"),
			"--script", "res://tests/test_sprint58_sgc_catalogue_multiplayer.gd",
			"--", "--sprint58-mp-child", "--result-dir", output_dir,
		]
	)
	check(child_pid > 0, "Spawned guest process")


func _wait_peer_count(target: int) -> void:
	var deadline: int = Time.get_ticks_msec() + 30000
	while home.players_container.get_child_count() < target and Time.get_ticks_msec() < deadline:
		await _frames(1)
	check(home.players_container.get_child_count() == target, "Expected %d peers in SGC (got %d)" % [target, home.players_container.get_child_count()])


func _use_console(room_id: StringName, actor: PlayerController3D) -> void:
	var console := site.level.get_node(str(room_id)).find_child("MissionInteract", true, false) as MissionInteractable
	var before: int = site.objectives.index
	for _i: int in range(30):
		actor.global_position = console.global_position + Vector3(0.0, 0.0, 1.0)
		console.interact(actor)
		await _frames(2)
		if site.objectives.index > before:
			return
	check(false, "Console stalled: " + str(room_id))


func _run_host() -> void:
	# --- Phase 1: travel_infiltration variant switch + home-only vs returned debrief ---
	net.player_name = "Host O'Neill"
	net.selected_class_id = SGCNetworkManager.CLASS_ONEILL_RECON
	check(net.set_mission(SGCNetworkManager.MISSION_TRAVEL_INFILTRATION))
	check(net.host_game(PORT) == OK)
	net.request_start_game()
	await _await_worlds(true)
	_spawn_child_process()
	await _wait_peer_count(2)
	check(await marked("p1_ready"))

	check(session.request_set_withdrawal_variant("alarm_escape", 1))
	await _frames(4)
	check(site.definition.operation_id == &"op_outpost_alarm_escape")
	var term1 := home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	check(term1.authorize_orders(home.players_container.get_node("1") as PlayerController3D))
	await _frames(3)
	mark("p1_variant_synced")
	check(await marked("p1_client_saw_variant"))

	# Host deploys alone; client remains at SGC (home-only support!)
	home.stargate_mesh.kawoosh_duration_s = 0.08
	home.stargate_mesh.reserve_connection(false)
	home.stargate_mesh.current_state = StargateRing.GateState.ACTIVE
	home.stargate_mesh.authorize_extraction()
	await session.travel_player(home.players_container.get_node("1") as PlayerController3D, home)
	await _frames(6)
	var host_site := site.players_container.get_node("1") as PlayerController3D
	host_site.health_component.current_health = 100000.0
	var emerge_mp: int = Time.get_ticks_msec() + 5000
	while host_site.is_emerging_from_wormhole and Time.get_ticks_msec() < emerge_mp:
		await _frames(1)
	await _use_console(&"generator", host_site)
	await _use_console(&"cmd_command", host_site)
	host_site.global_position = site.level.marker(&"gate", &"entry")
	await _frames(6)
	site.stargate_mesh.kawoosh_duration_s = 0.08
	host_site.global_position = site.dialing_console.global_position + Vector3(0.0, 0.0, 1.0)
	site.dialing_console.start_dialing(host_site)
	for _c: int in range(7):
		site.dialing_console.input_glyph(site.dialing_console.chevron_sequence[site.dialing_console.current_chevron_index])
	for _b: int in range(4):
		site.dialing_console.input_glyph(site.dialing_console.gdo_sequence[site.dialing_console.gdo_index])
	await _frames(6)
	await session.travel_player(host_site, site)
	await _frames(4)
	check(session.expedition_phase == MissionSession.ExpeditionPhase.DEBRIEF_READY)
	check(term1.file_debrief(home.players_container.get_node("1") as PlayerController3D))
	await _frames(4)
	check("Guest Carter" in str(session.last_debrief.get("home_only_text", "")), "Guest logged as home-only operative")
	check((session.last_debrief.get("returned_operatives", []) as Array).has("Host O'Neill"), "Host logged as returned: %s" % str(session.last_debrief.get("returned_operatives", [])))
	mark("p1_done")
	check(await marked("p1_client_done"))

	# --- Phase 2: travel_alpha_site_rescue physical RescuedSurvivor1 replication ---
	await _reset_for_next_phase()
	check(net.set_mission(SGCNetworkManager.MISSION_TRAVEL_ALPHA_SITE_RESCUE))
	check(net.host_game(PORT) == OK)
	net.request_start_game()
	await _await_worlds(true)
	mark("p2_host_up")
	await _wait_peer_count(2)
	check(await marked("p2_client_ready"))

	var term2 := home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	check(term2.authorize_orders(home.players_container.get_node("1") as PlayerController3D))
	home.stargate_mesh.kawoosh_duration_s = 0.08
	home.stargate_mesh.reserve_connection(false)
	home.stargate_mesh.current_state = StargateRing.GateState.ACTIVE
	home.stargate_mesh.authorize_extraction()
	await session.travel_player(home.players_container.get_node("1") as PlayerController3D, home)
	await _frames(6)
	var op2 := site.players_container.get_node("1") as PlayerController3D
	op2.health_component.current_health = 100000.0
	var emerge_p2: int = Time.get_ticks_msec() + 5000
	while op2.is_emerging_from_wormhole and Time.get_ticks_msec() < emerge_p2:
		await _frames(1)
	var surv := site.allies_container.get_node("Survivor1") as MissionSurvivor
	op2.global_position = surv.global_position + Vector3(0.0, 0.0, 1.0)
	surv.interact(op2)
	await _frames(6)
	var ext_pos: Vector3 = site.level.marker(&"entry", &"entry")
	surv.global_position = ext_pos + Vector3(0.4, 0.0, 0.0)
	op2.global_position = ext_pos
	await _frames(10)
	var home_surv := home.allies_container.get_node_or_null("RescuedSurvivor1") as MissionSurvivor
	check(home_surv != null and home_surv.current_state == MissionSurvivor.State.EXTRACTED, "Host sees RescuedSurvivor1 on SGC ramp")
	check(term2.file_debrief(home.players_container.get_node("1") as PlayerController3D))
	await _frames(4)
	mark("p2_done")
	check(await marked("p2_client_done"))

	# --- Phase 3: sgc_defense synced evacuation debrief ---
	await _reset_for_next_phase()
	check(net.set_mission(SGCNetworkManager.MISSION_SGC_DEFENSE))
	check(net.host_game(PORT) == OK)
	net.request_start_game()
	await _await_worlds(false)
	mark("p3_host_up")
	await _wait_peer_count(2)
	check(await marked("p3_client_ready"))

	home.wave_manager.completed_incursions = 3
	home.wave_manager.is_wave_active = false
	home.wave_manager.is_wormhole_open = false
	home.wave_manager.sequence_active = false
	if home.stargate_mesh.current_state != StargateRing.GateState.INACTIVE:
		home.stargate_mesh.close_wormhole()
	await _frames(2)
	home.stargate_mesh.kawoosh_duration_s = 0.08
	check(home.stargate_mesh.reserve_connection(false), "Reserved outbound evacuation wormhole")
	home.stargate_mesh.current_state = StargateRing.GateState.ACTIVE
	home.stargate_mesh.authorize_extraction()
	home.stargate_mesh._on_extraction_entered(home.players_container.get_node("1") as PlayerController3D)
	await _frames(4)
	check(home.mission_result == 1 and home.hud.debrief_title.text == "EVACUATION TO ALPHA SITE SUCCESSFUL")
	check("Host O'Neill" in home.hud.stat_chevrons.text and "Guest Carter" in home.hud.stat_chevrons.text)
	mark("p3_done")
	check(await marked("p3_client_done"))

	var wait_end: int = Time.get_ticks_msec() + 15000
	while OS.is_process_running(child_pid) and Time.get_ticks_msec() < wait_end:
		await _frames(1)
	child_pid = -1
	var client_log := FileAccess.get_file_as_string(output_dir.path_join("client.log"))
	check("PASS Sprint 58 MP client" in client_log, "Guest completed cleanly:\n" + client_log)
	check(not ("ERROR:" in client_log) and not ("ObjectDB" in client_log), "Zero client log errors:\n" + client_log)


func _run_client() -> void:
	net.player_name = "Guest Carter"
	net.selected_class_id = SGCNetworkManager.CLASS_CARTER_TECH
	check(net.join_game("127.0.0.1", PORT) == OK)
	await _await_worlds(true)
	await _frames(5)
	mark("p1_ready")

	check(await marked("p1_variant_synced"))
	var deadline: int = Time.get_ticks_msec() + 15000
	while (not session.orders_authorized or session.selected_withdrawal_variant != "alarm_escape") and Time.get_ticks_msec() < deadline:
		await _frames(1)
	check(session.selected_withdrawal_variant == "alarm_escape" and site.definition.operation_id == &"op_outpost_alarm_escape", "Guest synced withdrawal variant definition")
	check(session.orders_authorized, "Guest synced authorization")
	mark("p1_client_saw_variant")

	check(await marked("p1_done"))
	deadline = Time.get_ticks_msec() + 15000
	while (session.result < 0 or not home.hud.is_mission_ended) and Time.get_ticks_msec() < deadline:
		await _frames(1)
	check("Guest Carter" in home.hud.debrief_subtitle.text, "Guest sees own home-only status")
	mark("p1_client_done")

	# Phase 2 client join
	check(await marked("p2_host_up"))
	await _reset_for_next_phase()
	check(net.join_game("127.0.0.1", PORT) == OK)
	await _await_worlds(true)
	await _frames(5)
	mark("p2_client_ready")

	check(await marked("p2_done"))
	deadline = Time.get_ticks_msec() + 15000
	while (not home.allies_container.has_node("RescuedSurvivor1") or not home.hud.is_mission_ended) and Time.get_ticks_msec() < deadline:
		await _frames(1)
	var c_surv := home.allies_container.get_node_or_null("RescuedSurvivor1") as MissionSurvivor
	check(c_surv != null, "Guest sees physical RescuedSurvivor1 replicated in SGC")
	check("RECOVERED ALIVE AT SGC" in home.hud.debrief_subtitle.text, "Guest sees recovered survivor in debrief")
	mark("p2_client_done")

	# Phase 3 client join
	check(await marked("p3_host_up"))
	await _reset_for_next_phase()
	check(net.join_game("127.0.0.1", PORT) == OK)
	await _await_worlds(false)
	await _frames(5)
	mark("p3_client_ready")

	check(await marked("p3_done"))
	deadline = Time.get_ticks_msec() + 15000
	while (not home.hud.is_mission_ended or home.defense_debrief.is_empty()) and Time.get_ticks_msec() < deadline:
		await _frames(1)
	check(home.hud.debrief_title.text == "EVACUATION TO ALPHA SITE SUCCESSFUL", "Guest sees SGC evacuation debrief title")
	check("P4X-650 (ALPHA SITE)" in home.hud.debrief_subtitle.text, "Guest sees Alpha Site destination")
	check("Guest Carter" in home.hud.stat_chevrons.text, "Guest sees own callsign evacuated")
	mark("p3_client_done")
	print("PASS Sprint 58 MP client")


func run() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	var engine_args := OS.get_cmdline_args()
	var user_args := OS.get_cmdline_user_args()
	var log_idx: int = engine_args.find("--log-file")
	var base_dir: String = engine_args[log_idx + 1].get_base_dir() if log_idx >= 0 else OS.get_user_data_dir()
	output_dir = user_args[user_args.find("--result-dir") + 1] if is_child() else base_dir.path_join("sprint58-mp-" + str(OS.get_process_id()))
	DirAccess.make_dir_recursive_absolute(output_dir)
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(2)
	if is_child():
		await _run_client()
	else:
		await _run_host()
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if is_instance_valid(main):
		main.queue_free()
	await _frames(4)
	net.disconnect_game(true)
	if not is_child():
		print("PASS Sprint 58 two-process multiplayer verification (%d checks)" % _checks)
	await preload("res://tests/support/finish.gd").success(self)
