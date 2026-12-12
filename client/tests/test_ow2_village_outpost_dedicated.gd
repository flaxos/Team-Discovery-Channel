extends SceneTree
## Dedicated server verification for OW-2 (`--server --mission offworld_village`):
## Covers pawnless server launch on the offworld village outpost, 5 exterior doors,
## live outdoor & building-crossing patrols (Jaffa_P0_0 & Jaffa_P1_0), client join at
## exterior gate_arrival, multi-building traversal & objective sync, and clean client-requested
## retry without ObjectDB leaks or orphan nodes.

const MISSION := SGCNetworkManager.MISSION_OFFWORLD_VILLAGE
const MISSION_TRAVEL := SGCNetworkManager.MISSION_TRAVEL_OFFWORLD_VILLAGE
const PORT := 19949
const PORT_TRAVEL := 19952

var child_pid: int = -1
var output_dir: String = ""
var net: SGCNetworkManager = null
var main: MainGameCoordinator = null


func _init() -> void:
	call_deferred(&"run_test")


func frames(count: int) -> void:
	for _i: int in range(count):
		OS.delay_msec(1)
		await physics_frame


func mark(label: String) -> void:
	FileAccess.open(output_dir.path_join(label), FileAccess.WRITE).store_string("ok")


func marked(label: String, timeout_ms: int = 35000) -> bool:
	var deadline: int = Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if FileAccess.file_exists(output_dir.path_join(label)):
			return true
		await frames(1)
	if not is_server_child() and not _is_late_client():
		print(FileAccess.get_file_as_string(output_dir.path_join("server.log")))
	return false


func is_server_child() -> bool:
	return OS.get_cmdline_user_args().has("--ow2-dedicated-child")


func _child_phase() -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var idx: int = args.find("--phase")
	return args[idx + 1] if idx >= 0 and idx + 1 < args.size() else "standalone"


func _is_late_client() -> bool:
	return OS.get_cmdline_user_args().has("--ow2-dedicated-late")


func _finalize() -> void:
	if child_pid > 0 and OS.is_process_running(child_pid):
		OS.kill(child_pid)


func _console_spot(level: LevelAssembly, room_id: StringName) -> Vector3:
	var room_node: Node = level.get_node_or_null(str(room_id))
	assert(room_node != null, "Missing room node: " + str(room_id))
	var station := room_node.find_child("MissionInteract", true, false) as MissionInteractable
	assert(station != null, "Missing MissionInteract in room: " + str(room_id))
	var best: Vector3 = Vector3.INF
	for offset: Vector3 in [
		Vector3(0.0, 0.0, 1.5),
		Vector3(0.0, 0.0, -1.5),
		Vector3(1.5, 0.0, 0.0),
		Vector3(-1.5, 0.0, 0.0),
	]:
		var spot: Vector3 = NavigationServer3D.map_get_closest_point(
			level.navigation_map, station.global_position + offset
		)
		if spot.distance_to(station.global_position) < MissionInteractable.REACH - 0.3:
			if best == Vector3.INF or spot.distance_to(station.global_position) < best.distance_to(station.global_position):
				best = spot
	assert(best != Vector3.INF, "No reachable console spot in room: " + str(room_id))
	return best


func _use_console(
	level: LevelAssembly, objectives: MissionObjectives, room_id: StringName, actor: PlayerController3D
) -> void:
	var room_node: Node = level.get_node_or_null(str(room_id))
	assert(room_node != null, "Missing room node: " + str(room_id))
	var station := room_node.find_child("MissionInteract", true, false) as MissionInteractable
	assert(station != null, "Missing MissionInteract in room: " + str(room_id))
	var spot: Vector3 = _console_spot(level, room_id)
	var before: int = objectives.index
	for _i: int in range(40):
		actor.global_position = spot + Vector3(0.0, 0.08, 0.0)
		actor.velocity = Vector3.ZERO
		await frames(3)
		station.interact(actor)
		await frames(3)
		if objectives.index > before:
			return
	assert(false, "Console %s did not complete objective" % room_id)


func mission(players: int, previous: int = 0) -> ModularMission:
	var deadline: int = Time.get_ticks_msec() + 35000
	while Time.get_ticks_msec() < deadline:
		var room := main.current_gate_room as ModularMission
		if (
			room != null
			and room.get_instance_id() != previous
			and room.is_started
			and room.players_container.get_child_count() == players
		):
			return room
		await frames(1)
	assert(false, "OffworldVillageMission with %d player(s) did not appear" % players)
	return null


func run_test() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	var args: PackedStringArray = OS.get_cmdline_user_args()
	output_dir = (
		args[args.find("--result-dir") + 1]
		if (is_server_child() or _is_late_client())
		else OS.get_user_data_dir().path_join("ow2-dedi-" + str(OS.get_process_id()))
	)
	DirAccess.make_dir_recursive_absolute(output_dir)
	if _is_late_client():
		await run_travel_late_client()
		if main == null:
			quit(1)
			return
		net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		main.queue_free()
		await frames(5)
		net.disconnect_game(true)
		print("PASS ow2 dedicated travel late client")
		quit(0)
		return
	if is_server_child():
		if _child_phase() == "travel":
			await run_travel_server()
		else:
			await run_server()
	else:
		await run_client()
		await run_travel_client()
	if main == null:
		quit(1)
		return
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	main.queue_free()
	main = null
	await frames(5)
	net.disconnect_game(true)
	assert(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0, "Orphan nodes after dedicated teardown")
	print("PASS ow2 dedicated server" if is_server_child() else "PASS ow2 village outpost dedicated")
	quit(0)


func run_server() -> void:
	assert(net.is_dedicated_server and net.is_server and net.selected_mission_id == MISSION)
	var ready_counts: Dictionary = {}
	var fail_counts: Dictionary = {}
	var on_ready := func(pid: int) -> void:
		ready_counts[pid] = int(ready_counts.get(pid, 0)) + 1
	var on_fail := func(pid: int, _world: String, _reason: String) -> void:
		fail_counts[pid] = int(fail_counts.get(pid, 0)) + 1
	net.mission_peer_ready.connect(on_ready)
	net.mission_peer_bake_failed.connect(on_fail)

	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)

	var room: ModularMission = await mission(0)
	assert(room.setup_errors.is_empty(), str(room.setup_errors))
	assert(room.outdoor != null and room.outdoor.ready_for_navigation)
	assert(room.outdoor.exterior_doors().size() == 5)
	assert(room.enemies.get_child_count() == 8 and room.objectives.index == 0)

	var plaza_guard := room.enemies.get_node("Jaffa_P0_0") as JaffaAI
	var guardhouse_guard := room.enemies.get_node("Jaffa_P1_0") as JaffaAI
	var start_p0: Vector3 = plaza_guard.global_position
	var start_p1: Vector3 = guardhouse_guard.global_position
	await frames(120)
	assert(plaza_guard.global_position.distance_to(start_p0) > 0.8, "Outdoor patrol moves on pawnless dedicated server")
	assert(guardhouse_guard.global_position.distance_to(start_p1) > 0.8, "Building-crossing patrol moves on pawnless dedicated server")
	mark("server_ready")

	# Sprint 37: Client fails Case A (sync) then Case B (async) before valid retry!
	assert(await marked("dedi_sync_failed"))
	var c_pid: int = FileAccess.get_file_as_string(output_dir.path_join("dedi_sync_failed")).to_int()
	assert(int(fail_counts.get(c_pid, 0)) == 1 and int(ready_counts.get(c_pid, 0)) == 0 and not net.mission_ready_peers.has(c_pid))
	assert(room.players_container.get_child_count() == 0, "Failed-bake peer kept out of dedicated server Players")
	mark("dedi_sync_confirmed")

	var old_room_id: int = room.get_instance_id()
	room = await mission(0, old_room_id)
	assert(await marked("dedi_async_failed"))
	assert(int(fail_counts.get(c_pid, 0)) == 2 and int(ready_counts.get(c_pid, 0)) == 0 and not net.mission_ready_peers.has(c_pid))
	assert(room.players_container.get_child_count() == 0)
	mark("dedi_async_confirmed")

	old_room_id = room.get_instance_id()
	room = await mission(1, old_room_id)
	assert(int(ready_counts.get(c_pid, 0)) == 1 and net.mission_ready_peers.has(c_pid), "Valid retry admits dedicated client once")
	var guest := room.players_container.get_child(0) as PlayerController3D
	guest.health_component.current_health = 1000000.0
	var arrival: Vector3 = room.outdoor.marker_position(&"gate_arrival")
	assert(guest.global_position.distance_to(arrival) < 3.0, "Dedicated server spawned client at gate_arrival")
	mark("client_spawned")

	assert(await marked("client_at_plaza"))
	var deadline: int = Time.get_ticks_msec() + 15000
	while room.objectives.index < 1 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(room.objectives.index == 1, "Dedicated server synced objective 0 -> 1")
	mark("plaza_synced")

	assert(await marked("client_sabotaged"))
	deadline = Time.get_ticks_msec() + 15000
	while room.objectives.index < 2 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(room.objectives.index == 2, "Dedicated server synced objective 1 -> 2")
	mark("sabotage_synced")

	assert(await marked("client_downloaded_intel"))
	deadline = Time.get_ticks_msec() + 15000
	while room.objectives.index < 3 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(room.objectives.index == 3, "Dedicated server synced objective 2 -> 3")
	mark("intel_synced")

	# Client requests restart -> old mission frees cleanly and fresh state restarts
	var old_room: int = room.get_instance_id()
	room = await mission(1, old_room)
	assert(not is_instance_id_valid(old_room), "Previous offworld village freed on retry")
	assert(room.setup_errors.is_empty() and room.outdoor.ready_for_navigation)
	assert(room.outdoor.exterior_doors().size() == 5)
	assert(room.objectives.index == 0 and room.enemies.get_child_count() == 8)
	mark("server_retried")
	assert(await marked("client_done"))
	net.mission_peer_ready.disconnect(on_ready)
	net.mission_peer_bake_failed.disconnect(on_fail)


func run_client() -> void:
	child_pid = OS.create_process(
		OS.get_executable_path(),
		[
			"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", output_dir.path_join("server.log"),
			"--script", "res://tests/test_ow2_village_outpost_dedicated.gd",
			"--", "--ow2-dedicated-child", "--result-dir", output_dir,
			"--server", "--legacy-class-session", "--port", str(PORT), "--mission", MISSION,
		]
	)
	assert(child_pid > 0)
	assert(await marked("server_ready"), "Dedicated village server started")

	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	net.player_name = "Remote Carter"
	net.selected_class_id = SGCNetworkManager.CLASS_CARTER_TECH
	OutdoorBoundary.debug_fail_next_bake_mode = "sync"
	assert(net.join_game("127.0.0.1", PORT) == OK)

	# 1. Case A sync failure on initial dedicated join
	var deadline: int = Time.get_ticks_msec() + 25000
	var room: ModularMission = null
	while Time.get_ticks_msec() < deadline:
		var cand := main.current_gate_room as ModularMission
		if cand != null and not cand.bake_failure_world.is_empty() and cand.hud != null and cand.hud.victory_modal.visible:
			room = cand
			break
		await frames(1)
	assert(room != null and "OFFWORLD VILLAGE" in room.hud.debrief_title.text)
	assert("RETRY MISSION" in room.hud.stat_chevrons.text, room.hud.stat_chevrons.text)
	assert(room.players_container.get_child_count() == 0)
	var sync_file := FileAccess.open(output_dir.path_join("dedi_sync_failed"), FileAccess.WRITE)
	sync_file.store_string(str(net.local_peer_id))
	sync_file.close()

	# 2. Failed-bake client requests retry while injecting Case B (async) failure
	assert(await marked("dedi_sync_confirmed"))
	var old_room_id: int = room.get_instance_id()
	OutdoorBoundary.debug_fail_next_bake_mode = "async"
	room.hud._on_restart_pressed()
	deadline = Time.get_ticks_msec() + 25000
	room = null
	while Time.get_ticks_msec() < deadline:
		var cand := main.current_gate_room as ModularMission
		if cand != null and cand.get_instance_id() != old_room_id and not cand.bake_failure_world.is_empty() and cand.hud != null and cand.hud.victory_modal.visible:
			room = cand
			break
		await frames(1)
	assert(room != null and "OFFWORLD VILLAGE" in room.hud.debrief_title.text)
	assert("Exterior" in room.hud.debrief_subtitle.text)
	assert(room.players_container.get_child_count() == 0)
	mark("dedi_async_failed")

	# 3. Failed-bake client requests valid retry -> admitted once & full traversal succeeds
	assert(await marked("dedi_async_confirmed"))
	old_room_id = room.get_instance_id()
	OutdoorBoundary.debug_fail_next_bake_mode = ""
	room.hud._on_restart_pressed()
	room = await mission(1, old_room_id)
	assert(room.outdoor != null and room.outdoor.ready_for_navigation and not room.hud.victory_modal.visible)
	assert(room.outdoor.exterior_doors().size() == 5)
	assert(await marked("client_spawned"))

	var me := room.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	me.health_component.current_health = 1000000.0
	assert(me.global_position.distance_to(room.outdoor.marker_position(&"gate_arrival")) < 3.0)

	# Objective 0: reach_plaza
	me.global_position = room.outdoor.marker_position(&"village_plaza") + Vector3(0.0, 0.08, 0.0)
	me.velocity = Vector3.ZERO
	await frames(25)
	mark("client_at_plaza")
	assert(await marked("plaza_synced"))
	deadline = Time.get_ticks_msec() + 15000
	while room.objectives.index < 1 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(room.objectives.index == 1)

	# Objective 1: sabotage_generator
	await _use_console(room.level, room.objectives, &"storehouse_generator", me)
	mark("client_sabotaged")
	assert(await marked("sabotage_synced"))
	assert(room.objectives.index == 2)

	# Objective 2: download_outpost_intel
	await _use_console(room.level, room.objectives, &"outpost_command", me)
	mark("client_downloaded_intel")
	assert(await marked("intel_synced"))
	assert(room.objectives.index == 3)

	# Client requests retry
	var old_room: int = room.get_instance_id()
	assert(net.request_restart_game(), "Client requested OW-2 dedicated retry")
	room = await mission(1, old_room)
	assert(await marked("server_retried"))
	assert(room.objectives.index == 0 and room.outdoor.ready_for_navigation)
	mark("client_done")

	deadline = Time.get_ticks_msec() + 15000
	while OS.is_process_running(child_pid) and Time.get_ticks_msec() < deadline:
		await frames(1)
	child_pid = -1
	var log_text: String = FileAccess.get_file_as_string(output_dir.path_join("server.log"))
	assert("PASS ow2 dedicated server" in log_text, log_text)
	assert(not "ERROR:" in log_text and not "ObjectDB" in log_text, log_text)

	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	main.queue_free()
	main = null
	await frames(5)
	net.disconnect_game(true)


func _two_world_mission(expected_home_players: int, previous_home: int = 0) -> Array:
	var deadline: int = Time.get_ticks_msec() + 35000
	while Time.get_ticks_msec() < deadline:
		var h := main.current_gate_room as GateRoom
		var s := main.current_site as ModularMission
		if (
			h != null and s != null
			and h.get_instance_id() != previous_home
			and s.is_started
			and (expected_home_players < 0 or h.players_container.get_child_count() == expected_home_players)
		):
			return [h, s]
		await frames(1)
	assert(false, "Two-world dedicated village mission did not appear")
	return []


func run_travel_server() -> void:
	assert(net.is_dedicated_server and net.is_server and net.selected_mission_id == MISSION_TRAVEL)
	var ready_counts: Dictionary = {}
	var fail_counts: Dictionary = {}
	var on_ready := func(pid: int) -> void:
		ready_counts[pid] = int(ready_counts.get(pid, 0)) + 1
	var on_fail := func(pid: int, _world: String, _reason: String) -> void:
		fail_counts[pid] = int(fail_counts.get(pid, 0)) + 1
	net.mission_peer_ready.connect(on_ready)
	net.mission_peer_bake_failed.connect(on_fail)

	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	var worlds0 := await _two_world_mission(0)
	var home: GateRoom = worlds0[0] as GateRoom
	var site: ModularMission = worlds0[1] as ModularMission
	assert(site.outdoor != null and site.outdoor.ready_for_navigation)
	mark("travel_server_ready")

	assert(await marked("travel_dedi_sync_failed"))
	var c_pid: int = FileAccess.get_file_as_string(output_dir.path_join("travel_dedi_sync_failed")).to_int()
	assert(int(fail_counts.get(c_pid, 0)) == 1 and int(ready_counts.get(c_pid, 0)) == 0 and not net.mission_ready_peers.has(c_pid))
	assert(home.players_container.get_child_count() == 0)
	mark("travel_sync_confirmed")

	var worlds1 := await _two_world_mission(1, home.get_instance_id())
	home = worlds1[0] as GateRoom
	site = worlds1[1] as ModularMission
	assert(int(ready_counts.get(c_pid, 0)) == 1 and net.mission_ready_peers.has(c_pid), "Dedicated two-world retry admits client once")
	home.stargate_mesh.kawoosh_duration_s = 0.08
	home.stargate_mesh.reserve_connection(false)
	home.stargate_mesh.current_state = StargateRing.GateState.ACTIVE
	home.stargate_mesh.authorize_extraction()
	var guest_home := home.players_container.get_node(str(c_pid)) as PlayerController3D
	guest_home.health_component.current_health = 1000000.0
	home.stargate_mesh._on_extraction_entered(guest_home)
	var deadline: int = Time.get_ticks_msec() + 20000
	while not site.players_container.has_node(str(c_pid)) and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(site.players_container.has_node(str(c_pid)), "Dedicated travel delivered client to Village")
	(site.players_container.get_node(str(c_pid)) as PlayerController3D).health_component.current_health = 1000000.0
	mark("travel_client_arrived_offworld")

	assert(await marked("travel_client_plaza"))
	deadline = Time.get_ticks_msec() + 15000
	while site.objectives.index < 1 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(site.objectives.index == 1)
	mark("travel_plaza_synced")

	assert(await marked("travel_late_ok"))
	mark("travel_server_done")
	net.mission_peer_ready.disconnect(on_ready)
	net.mission_peer_bake_failed.disconnect(on_fail)


func run_travel_client() -> void:
	child_pid = OS.create_process(
		OS.get_executable_path(),
		[
			"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", output_dir.path_join("travel_server.log"),
			"--script", "res://tests/test_ow2_village_outpost_dedicated.gd",
			"--", "--ow2-dedicated-child", "--phase", "travel", "--result-dir", output_dir,
			"--server", "--legacy-class-session", "--port", str(PORT_TRAVEL), "--mission", MISSION_TRAVEL,
		]
	)
	assert(child_pid > 0)
	assert(await marked("travel_server_ready"))

	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	net.player_name = "Travel O'Neill"
	net.selected_class_id = SGCNetworkManager.CLASS_ONEILL_RECON
	OutdoorBoundary.debug_fail_next_bake_mode = "sync"
	assert(net.join_game("127.0.0.1", PORT_TRAVEL) == OK)

	var deadline: int = Time.get_ticks_msec() + 25000
	var home: GateRoom = null
	while Time.get_ticks_msec() < deadline:
		var cand := main.current_gate_room as GateRoom
		if cand != null and not cand.bake_failure_world.is_empty() and cand.hud != null and cand.hud.victory_modal.visible:
			home = cand
			break
		await frames(1)
	assert(home != null and "OFFWORLD VILLAGE" in home.hud.debrief_title.text)
	assert(home.players_container.get_child_count() == 0)
	var f := FileAccess.open(output_dir.path_join("travel_dedi_sync_failed"), FileAccess.WRITE)
	f.store_string(str(net.local_peer_id))
	f.close()

	assert(await marked("travel_sync_confirmed"))
	var old_home_id: int = home.get_instance_id()
	OutdoorBoundary.debug_fail_next_bake_mode = ""
	home.hud._on_restart_pressed()
	var worlds1 := await _two_world_mission(1, old_home_id)
	home = worlds1[0] as GateRoom
	var site := worlds1[1] as ModularMission
	assert(site.outdoor.ready_for_navigation and not home.hud.victory_modal.visible)

	assert(await marked("travel_client_arrived_offworld"))
	deadline = Time.get_ticks_msec() + 20000
	while (main.session.presented != site or not site.players_container.has_node(str(net.local_peer_id))) and Time.get_ticks_msec() < deadline:
		await frames(1)
	var me := site.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	me.health_component.current_health = 1000000.0
	me.is_emerging_from_wormhole = false
	me.global_position = site.outdoor.marker_position(&"village_plaza") + Vector3(0.0, 0.08, 0.0)
	me.velocity = Vector3.ZERO
	await frames(20)
	mark("travel_client_plaza")
	assert(await marked("travel_plaza_synced"))

	var late_pid: int = OS.create_process(
		OS.get_executable_path(),
		[
			"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", output_dir.path_join("travel_late.log"),
			"--script", "res://tests/test_ow2_village_outpost_dedicated.gd",
			"--", "--ow2-dedicated-late", "--result-dir", output_dir,
		]
	)
	assert(late_pid > 0)
	assert(await marked("travel_server_done"))
	deadline = Time.get_ticks_msec() + 15000
	while OS.is_process_running(child_pid) and Time.get_ticks_msec() < deadline:
		await frames(1)
	while OS.is_process_running(late_pid) and Time.get_ticks_msec() < deadline:
		await frames(1)
	if OS.is_process_running(late_pid):
		OS.kill(late_pid)
	child_pid = -1
	var srv_log: String = FileAccess.get_file_as_string(output_dir.path_join("travel_server.log"))
	var late_log: String = FileAccess.get_file_as_string(output_dir.path_join("travel_late.log"))
	assert("PASS ow2 dedicated server" in srv_log, srv_log)
	assert("PASS ow2 dedicated travel late client" in late_log, late_log)
	assert(not "ERROR:" in srv_log and not "ObjectDB" in srv_log, srv_log)
	assert(not "ERROR:" in late_log and not "ObjectDB" in late_log, late_log)


func run_travel_late_client() -> void:
	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	net.player_name = "Late Dedicated Teal'c"
	net.selected_class_id = SGCNetworkManager.CLASS_TEALC_JAFFA
	assert(net.join_game("127.0.0.1", PORT_TRAVEL) == OK)
	var worlds := await _two_world_mission(-1)
	var home := worlds[0] as GateRoom
	var site := worlds[1] as ModularMission
	var deadline: int = Time.get_ticks_msec() + 15000
	while (not home.players_container.has_node(str(net.local_peer_id)) or not site.outdoor.ready_for_navigation) and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(home.players_container.has_node(str(net.local_peer_id)), "Late client spawned at SGC home")
	assert(site.outdoor.ready_for_navigation)
	deadline = Time.get_ticks_msec() + 15000
	while site.objectives.index < 1 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(site.objectives.index == 1, "Dedicated late joiner synced village objective state")
	mark("travel_late_ok")
	assert(await marked("travel_server_done"))
