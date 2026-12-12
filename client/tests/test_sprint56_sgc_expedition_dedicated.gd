extends SceneTree
## Sprint 56 3-process Dedicated Server + 2 ENet Clients verification:
## 1. Dedicated server (--server --mission travel_infiltration) launches pawnless SGC + P3X-421 worlds.
## 2. Client A connects first (assigned commander_peer_id); premature dial denied; Client A authorizes orders.
## 3. Client B connects mid-briefing (late joiner), receives synced orders/wall state immediately, and
##    preps at Level 28 Armoury while Client A dials Level 28 Control Room.
## 4. Both deploy offworld -> complete infiltration -> dial Earth + GDO IDC -> BOTH return to SGC ramp
##    -> DEBRIEF_READY playable state with 2 returned, 0 lost -> Client A files debrief at Level 27 -> clean retry.

const MISSION := SGCNetworkManager.MISSION_TRAVEL_INFILTRATION
const PORT := 19994
var server_pid: int = -1
var peer_b_pid: int = -1
var output_dir: String
var net: SGCNetworkManager
var main: MainGameCoordinator
var home: GateRoom
var site: ModularMission
var session: MissionSession


func _init() -> void:
	call_deferred(&"run_test")


func check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("FAIL Sprint 56 dedicated: " + msg)
		if server_pid > 0 and OS.is_process_running(server_pid):
			OS.kill(server_pid)
		if peer_b_pid > 0 and OS.is_process_running(peer_b_pid):
			OS.kill(peer_b_pid)
		quit(1)


func frames(count: int) -> void:
	for _i: int in range(count):
		OS.delay_msec(1)
		await process_frame


func mark(label: String, text: String = "ok") -> void:
	FileAccess.open(output_dir.path_join(label), FileAccess.WRITE).store_string(text)


func marked(label: String, timeout_ms: int = 35000) -> bool:
	var deadline: int = Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if FileAccess.file_exists(output_dir.path_join(label)):
			return true
		OS.delay_msec(5)
		await process_frame
	if not is_server_child() and not is_peer_b():
		print("--- SERVER LOG ---\n", FileAccess.get_file_as_string(output_dir.path_join("server.log")))
		print("--- PEER B LOG ---\n", FileAccess.get_file_as_string(output_dir.path_join("peer_b.log")))
	return false


func is_server_child() -> bool:
	return OS.get_cmdline_user_args().has("--sprint56-dedi-server")


func is_peer_b() -> bool:
	return OS.get_cmdline_user_args().has("--sprint56-dedi-peer-b")


func _finalize() -> void:
	if server_pid > 0 and OS.is_process_running(server_pid):
		OS.kill(server_pid)
	if peer_b_pid > 0 and OS.is_process_running(peer_b_pid):
		OS.kill(peer_b_pid)


func worlds(expect_local_player: bool = true, previous_home: int = 0) -> void:
	for _i: int in range(2400):
		home = main.current_gate_room as GateRoom
		site = main.current_site as ModularMission
		var has_local: bool = true if not expect_local_player else (home != null and home.players_container.has_node(str(net.local_peer_id)))
		if home != null and home.get_instance_id() != previous_home and site != null and site.is_started and has_local:
			session = main.session
			return
		await frames(1)
	assert(false, "Dedicated worlds did not initialize")


func console_spot(room_id: StringName) -> Vector3:
	var console: Node3D = site.level.get_node(str(room_id)).find_child("MissionInteract", true, false) as Node3D
	var best: Vector3 = Vector3.INF
	for offset: Vector3 in [Vector3(0, 0, 1.5), Vector3(0, 0, -1.5), Vector3(1.5, 0, 0), Vector3(-1.5, 0, 0)]:
		var spot: Vector3 = NavigationServer3D.map_get_closest_point(site.level.navigation_map, console.global_position + offset)
		if spot.distance_to(console.global_position) < MissionInteractable.REACH - 0.3:
			if best == Vector3.INF or spot.distance_to(console.global_position) < best.distance_to(console.global_position):
				best = spot
	return best


func use_console(room_id: StringName, actor: PlayerController3D) -> void:
	var console: MissionInteractable = site.level.get_node(str(room_id)).find_child("MissionInteract", true, false) as MissionInteractable
	var before: int = site.objectives.index
	for _i: int in range(40):
		console.interact(actor)
		await frames(2)
		if site.objectives.index > before:
			return
	assert(false, "Console %s did not complete" % str(room_id))


func run_test() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var engine_args: PackedStringArray = OS.get_cmdline_args()
	var log_index: int = engine_args.find("--log-file")
	var log_dir: String = engine_args[log_index + 1].get_base_dir() if log_index >= 0 else OS.get_user_data_dir()
	output_dir = args[args.find("--result-dir") + 1] if (is_server_child() or is_peer_b()) else log_dir.path_join("s56-dedi-" + str(OS.get_process_id()))
	DirAccess.make_dir_recursive_absolute(output_dir)

	if is_server_child():
		await run_server()
	elif is_peer_b():
		await run_peer_b()
	else:
		await run_peer_a()

	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if is_instance_valid(main):
		main.queue_free()
	await frames(3)
	net.disconnect_game()
	print("PASS sprint56 dedicated server" if is_server_child() else ("PASS sprint56 dedicated peer B" if is_peer_b() else "PASS test_sprint56_sgc_expedition_dedicated"))
	quit(0)


func run_server() -> void:
	assert(net.is_dedicated_server and net.is_server and net.selected_mission_id == MISSION)
	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await worlds(false)
	assert(home.players_container.get_child_count() == 0 and site.players_container.get_child_count() == 0)
	mark("server_ready")

	assert(await marked("peer_a_authorized"))
	assert(session.are_orders_authorized() and session.commander_peer_id() > 1)
	mark("server_orders_ok")

	# Wait for both peers to enter Control Room / Armory and dial
	assert(await marked("peer_b_armoury_done"))
	mark("server_armoury_ok")

	# Server detects both objectives & Earth return via physics triggers automatically
	for _i: int in range(3600):
		await frames(1)
		if session.result == 1:
			break
	assert(session.result == 1 and home.mission_result == 1)
	mark("server_debrief_concluded")
	assert(await marked("test_done"))


func run_peer_a() -> void:
	server_pid = OS.create_process(
		OS.get_executable_path(),
		[
			"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", output_dir.path_join("server.log"),
			"--script", "res://tests/test_sprint56_sgc_expedition_dedicated.gd",
			"--", "--server", "--legacy-class-session", "--mission", MISSION, "--port", str(PORT), "--sprint56-dedi-server", "--result-dir", output_dir
		]
	)
	assert(server_pid > 0)
	assert(await marked("server_ready"))

	net.player_name = "Commander O'Neill"
	net.selected_class_id = SGCNetworkManager.CLASS_ONEILL_RECON
	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	check(net.join_game("127.0.0.1", PORT) == OK, "Peer A joined dedicated server")
	await worlds(true)
	await frames(15)
	var op_a: PlayerController3D = home.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	check(op_a.global_position.y >= 5.0 and session.can_authorize_orders(net.local_peer_id),
		"First dedicated peer A assigned expedition commander on Level 27")

	# Premature dial denied -> authorize at terminal
	var dialer: SGCDialingConsole = home.find_child("SGCDialingConsole", true, false) as SGCDialingConsole
	op_a.global_position = dialer.global_position + Vector3(0, 0, 1.0)
	await frames(8)
	dialer.start_dialing(op_a)
	for _i: int in range(120):
		await frames(1)
		if "LEVEL 27 BRIEFING" in dialer.denial_reason:
			break
	check("LEVEL 27 BRIEFING" in dialer.denial_reason, "Premature dial denial: " + dialer.denial_reason)

	var terminal: SGCBriefingTerminal = home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	assert(terminal.authorize_orders(op_a))
	for _i: int in range(300):
		await frames(1)
		if session.are_orders_authorized():
			break
	assert(session.are_orders_authorized())
	mark("peer_a_authorized")
	assert(await marked("server_orders_ok"))

	# Spawn late-joining Peer B mid-briefing
	peer_b_pid = OS.create_process(
		OS.get_executable_path(),
		[
			"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", output_dir.path_join("peer_b.log"),
			"--script", "res://tests/test_sprint56_sgc_expedition_dedicated.gd",
			"--", "--sprint56-dedi-peer-b", "--result-dir", output_dir
		]
	)
	assert(peer_b_pid > 0)
	assert(await marked("peer_b_ready_and_synced"))
	assert(await marked("server_armoury_ok"))

	# Dial outbound at Control Room and step through Stargate ramp
	home.stargate_mesh.kawoosh_duration_s = 0.08
	op_a.global_position = dialer.global_position + Vector3(0, 0, 1.0)
	await frames(8)
	dialer.start_dialing(op_a)
	for _i: int in range(200):
		await frames(1)
		if dialer.current_phase == DHDDialer.DialPhase.CHEVRONS:
			break
	check(dialer.current_phase == DHDDialer.DialPhase.CHEVRONS, "Dialer entered CHEVRONS on dedicated")
	for _g: int in range(7):
		dialer.input_glyph(dialer.chevron_sequence[dialer.current_chevron_index])
		await frames(4)
	for _i: int in range(300):
		await frames(1)
		if home.stargate_mesh.current_state == StargateRing.GateState.ACTIVE and home.stargate_mesh.extraction_authorized:
			break
	check(home.stargate_mesh.current_state == StargateRing.GateState.ACTIVE, "SGC Stargate active on Peer A")
	op_a.global_position = home.stargate_mesh.to_global(Vector3(0.0, -1.5, 0.0))
	for _i: int in range(600):
		await frames(1)
		if session.presented == site and site.players_container.has_node(str(net.local_peer_id)):
			break
	check(session.presented == site, "Peer A presented at site")
	var op_a_site: PlayerController3D = site.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	for _w: int in range(120):
		if not op_a_site.is_emerging_from_wormhole:
			break
		await frames(1)
	mark("peer_a_offworld")
	check(await marked("peer_b_offworld"), "Peer B offworld")

	# Complete offworld objectives, dial Earth + GDO IDC, return BOTH to SGC
	op_a_site.health_component.current_health = 100000.0
	op_a_site.global_position = console_spot(&"generator")
	await frames(10)
	await use_console(&"generator", op_a_site)
	op_a_site.global_position = console_spot(&"cmd_command")
	await frames(10)
	await use_console(&"cmd_command", op_a_site)
	op_a_site.global_position = site.objectives.position_of(site.objectives.current())
	await frames(8)
	mark("peer_a_objectives_console_done")
	check(await marked("peer_b_at_extract"), "Peer B at extraction zone")

	for _i: int in range(360):
		await frames(1)
		if site.objectives.is_complete():
			break
	check(site.objectives.is_complete(), "Offworld objectives complete on dedicated")
	site.stargate_mesh.kawoosh_duration_s = 0.08
	op_a_site.global_position = site.dialing_console.global_position + Vector3(0, 0, 1.0)
	await frames(8)
	site.dialing_console.start_dialing(op_a_site)
	for _i: int in range(200):
		await frames(1)
		if site.dialing_console.current_phase == DHDDialer.DialPhase.CHEVRONS:
			break
	for _g: int in range(7):
		site.dialing_console.input_glyph(site.dialing_console.chevron_sequence[site.dialing_console.current_chevron_index])
		await frames(3)
	for _b: int in range(4):
		site.dialing_console.input_glyph(site.dialing_console.gdo_sequence[site.dialing_console.gdo_index])
		await frames(3)
	for _i: int in range(300):
		await frames(1)
		if site.stargate_mesh.current_state == StargateRing.GateState.ACTIVE and site.stargate_mesh.extraction_authorized:
			break
	check(site.stargate_mesh.current_state == StargateRing.GateState.ACTIVE, "Site return Stargate active")
	op_a_site.global_position = site.stargate_mesh.to_global(Vector3(0.0, -1.5, 0.0))
	for _i: int in range(600):
		await frames(1)
		if session.presented == home and home.players_container.has_node(str(net.local_peer_id)):
			break
	check(session.presented == home, "Peer A returned to SGC")
	mark("peer_a_returned")
	assert(await marked("peer_b_returned"))

	for _i: int in range(300):
		await frames(1)
		if session.expedition_phase == MissionSession.ExpeditionPhase.DEBRIEF_READY:
			break
	assert(session.expedition_phase == MissionSession.ExpeditionPhase.DEBRIEF_READY and session.result == -1)
	var op_a_home: PlayerController3D = home.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	assert(terminal.file_debrief(op_a_home))
	assert(await marked("server_debrief_concluded"))
	for _i: int in range(300):
		await frames(1)
		if home.hud.is_mission_ended:
			break
	assert(home.hud.debrief_title.text == "EXTRACTION SUCCESSFUL")
	assert("LOST: NONE" in home.hud.stat_chevrons.text, home.hud.stat_chevrons.text)
	mark("peer_a_saw_debrief")
	assert(await marked("peer_b_saw_debrief"))

	mark("test_done")
	await frames(15)
	var s_log: String = FileAccess.get_file_as_string(output_dir.path_join("server.log"))
	var b_log: String = FileAccess.get_file_as_string(output_dir.path_join("peer_b.log"))
	assert(not "ERROR:" in s_log and not "ObjectDB" in s_log, s_log)
	assert(not "ERROR:" in b_log and not "ObjectDB" in b_log, b_log)


func run_peer_b() -> void:
	net.player_name = "Late Carter"
	net.selected_class_id = SGCNetworkManager.CLASS_CARTER_TECH
	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	check(net.join_game("127.0.0.1", PORT) == OK, "Peer B joined dedicated server")
	await worlds(true)
	await frames(20)

	var me: PlayerController3D = home.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	check(me.global_position.y >= 5.0, "Late joiner spawns on Level 27 briefing route")
	check(session.are_orders_authorized(), "Late joiner receives authorized orders immediately")
	check(not session.can_authorize_orders(net.local_peer_id), "Late joiner is read-only for order changes")
	mark("peer_b_ready_and_synced")

	# Level 28 Armoury prep independently
	var crate: ArmoryResupplyStation = home.get_node("Level28Complex/ArmorySector/AmmoCrate1") as ArmoryResupplyStation
	me.global_position = crate.global_position + Vector3(1.5, 0.0, 0.0)
	await frames(8)
	crate.interact(me)
	for _i: int in range(120):
		await frames(1)
		if session.armoury_readiness.has(net.local_peer_id):
			break
	check(session.armoury_readiness.has(net.local_peer_id), "Peer B armoury readiness synced")
	mark("peer_b_armoury_done")

	check(await marked("peer_a_offworld"), "Peer A offworld")
	home.stargate_mesh.kawoosh_duration_s = 0.08
	me.global_position = home.stargate_mesh.to_global(Vector3(0.0, -1.5, 0.0))
	for _i: int in range(600):
		await frames(1)
		if session.presented == site and site.players_container.has_node(str(net.local_peer_id)):
			break
	check(session.presented == site, "Peer B arrived on offworld site")
	var me_site: PlayerController3D = site.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	for _w: int in range(120):
		if not me_site.is_emerging_from_wormhole:
			break
		await frames(1)
	mark("peer_b_offworld")

	check(await marked("peer_a_objectives_console_done"), "Peer A objectives done")
	me_site.health_component.current_health = 100000.0
	me_site.global_position = site.objectives.position_of(site.objectives.current())
	await frames(10)
	mark("peer_b_at_extract")

	check(await marked("peer_a_returned"), "Peer A returned")
	site.stargate_mesh.kawoosh_duration_s = 0.08
	me_site.global_position = site.stargate_mesh.to_global(Vector3(0.0, -1.5, 0.0))
	for _i: int in range(600):
		await frames(1)
		if session.presented == home and home.players_container.has_node(str(net.local_peer_id)):
			break
	check(session.presented == home, "Peer B returned to SGC")
	mark("peer_b_returned")

	assert(await marked("peer_a_saw_debrief"))
	for _i: int in range(300):
		await frames(1)
		if home.hud.is_mission_ended:
			break
	assert(home.hud.debrief_title.text == "EXTRACTION SUCCESSFUL")
	assert("LOST: NONE" in home.hud.stat_chevrons.text, home.hud.stat_chevrons.text)
	mark("peer_b_saw_debrief")
	assert(await marked("test_done"))
