extends SceneTree
## Two-process ENet listen-server + client verification for OW-2 (Offworld Village Outpost):
## Phase 1 (standalone, port 19946): Late-join snapshot sync (objective progress, open exterior door,
##   disabled alarm console, SEARCHING alert), multi-building client/host traversal, client door
##   replication, room-scoped MissionInteract across storehouse_generator & outpost_command, and
##   synchronized extraction victory.
## Phase 2 (travel, port 19947): Two-world SGC-to-OffworldVillage travel for both operatives,
##   4-objective progression, staggered gate return (host returns while client remains offworld,
##   then client returns), and synchronized SGC debrief.
## Phase 3 (site_late_join, port 19948): Host already offworld in Site with return gate open;
##   late-joining client spawns in Home and host immediately returns through Site Stargate without
##   dangling RPC or ObjectDB leak errors.

const PORT_STANDALONE := 19946
const PORT_TRAVEL := 19947
const PORT_SITE_LATE_JOIN := 19948
const PORT_BAKE_FAIL_STANDALONE := 19950
const PORT_BAKE_FAIL_TRAVEL := 19951

var child_pid: int = -1
var output_dir: String = ""
var net: SGCNetworkManager = null
var main: MainGameCoordinator = null
var home: GateRoom = null
var site: ModularMission = null
var session: MissionSession = null


func _init() -> void:
	call_deferred(&"run_test")


func frames(count: int) -> void:
	for _i: int in range(count):
		OS.delay_msec(1)
		await physics_frame


func mark(label: String, text: String = "ok") -> void:
	FileAccess.open(output_dir.path_join(label), FileAccess.WRITE).store_string(text)


func marked(label: String, log_name: String = "client_standalone.log", timeout_ms: int = 35000) -> bool:
	var deadline: int = Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if FileAccess.file_exists(output_dir.path_join(label)):
			return true
		await frames(1)
	if not is_child():
		print(FileAccess.get_file_as_string(output_dir.path_join(log_name)))
	return false


func is_child() -> bool:
	return OS.get_cmdline_user_args().has("--ow2-child")


func _phase_arg() -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var idx: int = args.find("--phase")
	return args[idx + 1] if idx >= 0 and idx + 1 < args.size() else ""


func _finalize() -> void:
	if child_pid > 0 and OS.is_process_running(child_pid):
		OS.kill(child_pid)


func place(actor: CharacterBody3D, spot: Vector3) -> void:
	actor.global_position = spot + Vector3(0.0, 0.08, 0.0)
	actor.velocity = Vector3.ZERO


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


func _await_standalone_mission() -> ModularMission:
	var deadline: int = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		var room := main.current_gate_room as ModularMission
		if room != null and room.is_started and room.players_container.has_node(str(net.local_peer_id)):
			return room
		await frames(1)
	assert(false, "OffworldVillageMission did not start")
	return null


func _await_two_worlds() -> void:
	var deadline: int = Time.get_ticks_msec() + 35000
	while Time.get_ticks_msec() < deadline:
		home = main.current_gate_room as GateRoom
		site = main.current_site as ModularMission
		if (
			home != null
			and site != null
			and site.is_started
			and home.players_container.has_node(str(net.local_peer_id))
		):
			session = main.session
			return
		await frames(1)
	assert(false, "Two-world village mission did not start")


func _spawn_child(phase: String, log_name: String) -> int:
	child_pid = OS.create_process(
		OS.get_executable_path(),
		[
			"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", output_dir.path_join(log_name),
			"--script", "res://tests/test_ow2_village_outpost_multiplayer.gd",
			"--", "--ow2-child", "--phase", phase, "--result-dir", output_dir,
		]
	)
	assert(child_pid > 0, "Failed to launch child process for phase: " + phase)
	return child_pid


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
		place(actor, spot)
		await frames(3)
		station.interact(actor)
		await frames(3)
		if objectives.index > before:
			return
	assert(false, "Console %s did not complete objective" % room_id)


func _cleanup_phase() -> void:
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if is_instance_valid(main):
		var old_main: MainGameCoordinator = main
		main = null
		old_main.queue_free()
		for _i: int in range(30):
			await frames(1)
			if not is_instance_valid(old_main):
				break
	home = null
	site = null
	session = null
	await frames(2)
	net.disconnect_game(true)


func run_test() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var engine_args: PackedStringArray = OS.get_cmdline_args()
	var log_index: int = engine_args.find("--log-file")
	var log_dir: String = (
		engine_args[log_index + 1].get_base_dir() if log_index >= 0 else OS.get_user_data_dir()
	)
	output_dir = (
		args[args.find("--result-dir") + 1]
		if is_child()
		else log_dir.path_join("ow2-multi-" + str(OS.get_process_id()))
	)
	DirAccess.make_dir_recursive_absolute(output_dir)

	if is_child():
		var phase: String = _phase_arg()
		main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
		root.add_child(main)
		await frames(3)
		if phase == "standalone":
			await _run_client_standalone()
		elif phase == "travel":
			await _run_client_travel()
		elif phase == "site_late_join":
			await _run_client_site_late_join()
		elif phase == "bake_fail_standalone":
			await _run_client_bake_fail_standalone()
		elif phase == "bake_fail_standalone_late":
			await _run_client_bake_fail_standalone_late()
		elif phase == "bake_fail_travel":
			await _run_client_bake_fail_travel()
		elif phase == "bake_fail_travel_late":
			await _run_client_bake_fail_travel_late()
		else:
			assert(false, "Unknown child phase: " + phase)
		await _cleanup_phase()
		print("PASS ow2 client " + phase)
		quit(0)
		return

	await _run_host_standalone()
	await _run_host_travel()
	await _run_host_site_late_join()
	await _run_host_bake_fail_standalone()
	await _run_host_bake_fail_travel()
	assert(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0, "Orphan nodes leaked in multiplayer suite")
	print("PASS ow2 village outpost multiplayer")
	quit(0)


func _run_host_standalone() -> void:
	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	net.player_name = "Host O'Neill"
	assert(net.host_game(PORT_STANDALONE) == OK)
	assert(net.set_mission(SGCNetworkManager.MISSION_OFFWORLD_VILLAGE))
	(main.current_lobby as LobbyUI)._on_start_game_pressed()

	var room: ModularMission = await _await_standalone_mission()
	assert(room.setup_errors.is_empty(), str(room.setup_errors))
	assert(room.outdoor != null and room.outdoor.ready_for_navigation)
	assert(room.outdoor.exterior_doors().size() == 5)
	assert(room.enemies.get_child_count() == 8)

	var me := room.players_container.get_node("1") as PlayerController3D
	me.health_component.current_health = 1000000.0
	var arrival: Vector3 = room.outdoor.marker_position(&"gate_arrival")
	assert(me.global_position.distance_to(arrival) < 2.5, "Host spawned at gate_arrival")

	# Objective 0: reach_plaza
	place(me, room.outdoor.marker_position(&"village_plaza"))
	var deadline: int = Time.get_ticks_msec() + 15000
	while room.objectives.index < 1 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(room.objectives.index == 1, "Host reaching plaza advances to index 1")

	# Open guardhouse exterior door, disable alarm console 0, and trigger SEARCHING alert
	var guard_door: ModularDoor = room.outdoor.exterior_door(&"guardhouse_post", &"south")
	assert(guard_door != null)
	assert(not guard_door.is_open, "Guardhouse south door starts closed")
	place(me, NavigationServer3D.map_get_closest_point(room.level.navigation_map, guard_door.global_position))
	await frames(4)
	guard_door.interact(me)
	await frames(3)
	assert(guard_door.is_open, "Host opened ExteriorDoor_guardhouse_post_south")

	place(me, room.alert.console_spot(0))
	await frames(4)
	room.alert.consoles[0].interact(me)
	await frames(3)
	assert(room.alert.is_disabled(0), "Host disabled guardhouse alarm console 0")

	room.alert.report_body_discovered(room.outdoor.marker_position(&"village_plaza"))
	await frames(3)
	assert(room.alert.alert_level == MissionAlert.Level.SEARCHING)

	_spawn_child("standalone", "client_standalone.log")
	var guest: PlayerController3D = null
	deadline = Time.get_ticks_msec() + 25000
	while guest == null and Time.get_ticks_msec() < deadline:
		for child: Node in room.players_container.get_children():
			var p := child as PlayerController3D
			if p != null and p.peer_id != 1:
				guest = p
				break
		await frames(1)
	assert(guest != null, "Server spawned late-joining client")
	guest.health_component.current_health = 1000000.0
	assert(guest.global_position.distance_to(arrival) < 3.0, "Late client spawned at gate_arrival")
	assert(guard_door.is_open, "Host guardhouse door stayed open for late join")
	assert(await marked("standalone_client_joined", "client_standalone.log"), "Late client joined standalone village")
	mark("standalone_host_ready")

	# Client opens storehouse exterior door -> host verifies replication
	assert(await marked("standalone_client_opened_door", "client_standalone.log"))
	var storehouse_door: ModularDoor = room.outdoor.exterior_door(&"storehouse_cargo", &"west")
	deadline = Time.get_ticks_msec() + 15000
	while not storehouse_door.is_open and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(storehouse_door.is_open, "Client opening storehouse door replicated to host")
	mark("standalone_door_confirmed")

	# Client completes sabotage_generator in storehouse_generator
	assert(await marked("standalone_client_sabotaged", "client_standalone.log"))
	deadline = Time.get_ticks_msec() + 15000
	while room.objectives.index < 2 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(room.objectives.index == 2, "Host accepted client storehouse_generator sabotage")
	mark("standalone_sabotage_confirmed")

	# Host traverses guardhouse_barracks -> outpost_command and completes download_outpost_intel
	place(me, room.level.marker(&"guardhouse_barracks", &"entry"))
	await frames(3)
	place(me, _console_spot(room.level, &"outpost_command"))
	await frames(4)
	var cmd_station := room.level.get_node("outpost_command").find_child("MissionInteract", true, false) as MissionInteractable
	cmd_station.interact(me)
	deadline = Time.get_ticks_msec() + 15000
	while room.objectives.index < 3 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(room.objectives.index == 3, "Host completed download_outpost_intel")
	mark("standalone_intel_confirmed")

	# Both extract at gate_arrival
	place(me, arrival)
	assert(await marked("standalone_client_at_gate", "client_standalone.log"))
	deadline = Time.get_ticks_msec() + 20000
	while room.mission_result < 0 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(room.objectives.is_complete() and room.mission_result == 1, "Standalone multiplayer victory")
	mark("standalone_victory")
	assert(await marked("standalone_client_done", "client_standalone.log"))

	deadline = Time.get_ticks_msec() + 15000
	while OS.is_process_running(child_pid) and Time.get_ticks_msec() < deadline:
		await frames(1)
	child_pid = -1
	var log_text: String = FileAccess.get_file_as_string(output_dir.path_join("client_standalone.log"))
	assert("PASS ow2 client standalone" in log_text, log_text)
	assert(not "ERROR:" in log_text and not "ObjectDB" in log_text, log_text)
	await _cleanup_phase()


func _run_client_standalone() -> void:
	net.player_name = "Remote Teal'c"
	net.selected_class_id = SGCNetworkManager.CLASS_TEALC_JAFFA
	assert(net.join_game("127.0.0.1", PORT_STANDALONE) == OK)
	var room: ModularMission = await _await_standalone_mission()
	assert(room.outdoor != null and room.outdoor.ready_for_navigation)
	assert(room.outdoor.exterior_doors().size() == 5)

	var me := room.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	me.health_component.current_health = 1000000.0
	var guard_door: ModularDoor = room.outdoor.exterior_door(&"guardhouse_post", &"south")
	var deadline: int = Time.get_ticks_msec() + 15000
	while (
		(
			room.objectives.index < 1
			or not guard_door.is_open
			or room.alert.alert_level == MissionAlert.Level.CALM
			or not room.alert.is_disabled(0)
		)
		and Time.get_ticks_msec() < deadline
	):
		await frames(1)
	assert(room.objectives.index == 1, "Late client synced objectives.index == 1 (got %d)" % room.objectives.index)
	assert(guard_door.is_open, "Late client synced open guardhouse exterior door (open=%s, locked=%s, waiting=%s, pending_open=%s)" % [guard_door.is_open, guard_door.locked, guard_door._waiting_navigation, guard_door._pending_open])
	assert(room.alert.alert_level >= MissionAlert.Level.SEARCHING and room.alert.spotted, "Late client synced active alert state (got %d)" % room.alert.alert_level)
	assert(room.alert.is_disabled(0), "Late client synced disabled alarm console 0")

	var arrival: Vector3 = room.outdoor.marker_position(&"gate_arrival")
	assert(me.global_position.distance_to(arrival) < 3.0)
	mark("standalone_client_joined")
	assert(await marked("standalone_host_ready", "client_standalone.log"))

	# Client opens storehouse exterior door
	var storehouse_door: ModularDoor = room.outdoor.exterior_door(&"storehouse_cargo", &"west")
	var door_spot: Vector3 = NavigationServer3D.map_get_closest_point(room.level.navigation_map, storehouse_door.global_position)
	for _i: int in range(30):
		place(me, door_spot)
		await frames(3)
		storehouse_door.interact(me)
		await frames(3)
		if storehouse_door.is_open:
			break
	assert(storehouse_door.is_open, "Client failed to open storehouse door")
	mark("standalone_client_opened_door")
	assert(await marked("standalone_door_confirmed", "client_standalone.log"))

	# Client traverses storehouse_cargo -> storehouse_generator and sabotages relay
	place(me, room.level.marker(&"storehouse_cargo", &"entry"))
	await frames(4)
	await _use_console(room.level, room.objectives, &"storehouse_generator", me)
	mark("standalone_client_sabotaged")
	assert(await marked("standalone_sabotage_confirmed", "client_standalone.log"))

	# Client visits outpost_armoury and waits for host intel download
	place(me, room.level.marker(&"outpost_armoury", &"entry"))
	assert(await marked("standalone_intel_confirmed", "client_standalone.log"))
	deadline = Time.get_ticks_msec() + 15000
	while room.objectives.index < 3 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(room.objectives.index == 3)

	place(me, arrival)
	await frames(25)
	mark("standalone_client_at_gate")
	assert(await marked("standalone_victory", "client_standalone.log"))

	deadline = Time.get_ticks_msec() + 15000
	while room.mission_result < 0 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(room.mission_result == 1 and room.hud.is_mission_ended)
	mark("standalone_client_done")


func _run_host_travel() -> void:
	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	net.player_name = "Host O'Neill"
	assert(net.host_game(PORT_TRAVEL) == OK)
	assert(net.set_mission(SGCNetworkManager.MISSION_TRAVEL_OFFWORLD_VILLAGE))
	(main.current_lobby as LobbyUI)._on_start_game_pressed()
	await _await_two_worlds()
	assert(site.setup_errors.is_empty(), str(site.setup_errors))
	assert(home.hud != null and "LEVEL 27 BRIEFING TERMINAL" in home.hud.objective_label.text, home.hud.objective_label.text)
	var travel_term := home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	assert(travel_term != null and travel_term.authorize_orders(home.players_container.get_node("1") as PlayerController3D))
	await frames(2)

	var site_storehouse_door: ModularDoor = site.outdoor.exterior_door(&"storehouse_cargo", &"west")
	assert(site_storehouse_door != null, "Site missing ExteriorDoor_storehouse_cargo_west")
	var patrol_jaffa := site.enemies.get_node_or_null("Jaffa_P2_0") as JaffaAI
	assert(patrol_jaffa != null, "Site missing storehouse patrol Jaffa_P2_0")
	var site_guard_door: ModularDoor = site.outdoor.exterior_door(&"guardhouse_post", &"south")
	assert(site_guard_door != null, "Site missing ExteriorDoor_guardhouse_post_south")
	if not site_guard_door.is_open:
		site_guard_door._toggle()
	site_guard_door._ai_auto_close_timer = 0.0
	assert(site_guard_door.is_open, "Host failed to open Site guardhouse_post/south before late join")

	_spawn_child("travel", "client_travel.log")
	var deadline: int = Time.get_ticks_msec() + 25000
	var toggle_tick: int = 0
	var post_ready_frames: int = -1
	while Time.get_ticks_msec() < deadline:
		if toggle_tick % 2 == 0:
			site_storehouse_door._toggle()
		toggle_tick += 1
		if FileAccess.file_exists(output_dir.path_join("travel_client_ready")):
			if post_ready_frames < 0:
				post_ready_frames = 15
			elif post_ready_frames == 0:
				break
			else:
				post_ready_frames -= 1
		await frames(1)
	assert(home.players_container.get_child_count() == 2)
	assert(await marked("travel_client_ready", "client_travel.log"))
	for _i: int in range(5):
		if not site_storehouse_door.is_open:
			break
		if site_storehouse_door._can_close():
			site_storehouse_door._toggle()
			break
		await frames(1)
	await frames(2)
	if not site_storehouse_door.is_open:
		site_storehouse_door._toggle()
	site_storehouse_door._ai_auto_close_timer = 0.0
	assert(site_storehouse_door.is_open, "Host failed to settle Site storehouse_cargo/west open")
	mark("travel_storehouse_settled", "1" if site_storehouse_door.is_open else "0")
	assert(await marked("travel_client_door_parity", "client_travel.log"))

	var sgc_gate: StargateRing = home.stargate_mesh
	sgc_gate.kawoosh_duration_s = 0.08
	sgc_gate.reserve_connection(false)
	sgc_gate.current_state = StargateRing.GateState.ACTIVE
	sgc_gate.authorize_extraction()

	var host_home := home.players_container.get_node("1") as PlayerController3D
	var client_home: PlayerController3D = null
	for child: Node in home.players_container.get_children():
		var p := child as PlayerController3D
		if p != null and p.peer_id != 1:
			client_home = p
			break
	assert(client_home != null)
	var client_id: int = client_home.peer_id

	sgc_gate._on_extraction_entered(host_home)
	await frames(10)
	sgc_gate._on_extraction_entered(client_home)
	deadline = Time.get_ticks_msec() + 20000
	while not site.players_container.has_node(str(client_id)) and Time.get_ticks_msec() < deadline:
		await frames(1)

	var host_site := site.players_container.get_node_or_null("1") as PlayerController3D
	var client_site := site.players_container.get_node_or_null(str(client_id)) as PlayerController3D
	assert(host_site != null and client_site != null)
	host_site.health_component.current_health = 1000000.0
	client_site.health_component.current_health = 1000000.0
	site.stargate_mesh.kawoosh_duration_s = 0.08
	mark("travel_both_offworld")
	assert(await marked("travel_client_offworld", "client_travel.log"))

	# Complete objectives 0 and 1 on host
	place(host_site, site.outdoor.marker_position(&"village_plaza"))
	deadline = Time.get_ticks_msec() + 15000
	while site.objectives.index < 1 and Time.get_ticks_msec() < deadline:
		await frames(1)
	place(host_site, _console_spot(site.level, &"storehouse_generator"))
	await frames(4)
	var gen_station := site.level.get_node("storehouse_generator").find_child("MissionInteract", true, false) as MissionInteractable
	gen_station.interact(host_site)
	deadline = Time.get_ticks_msec() + 15000
	while site.objectives.index < 2 and Time.get_ticks_msec() < deadline:
		await frames(1)
	mark("travel_generator_done")

	# Client completes objective 2
	assert(await marked("travel_client_intel", "client_travel.log"))
	deadline = Time.get_ticks_msec() + 15000
	while site.objectives.index < 3 and Time.get_ticks_msec() < deadline:
		await frames(1)

	var arrival: Vector3 = site.outdoor.marker_position(&"gate_arrival")
	place(host_site, arrival)
	mark("travel_host_at_gate")
	assert(await marked("travel_client_at_gate", "client_travel.log"))
	deadline = Time.get_ticks_msec() + 20000
	while not site.objectives.is_complete() and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(site.objectives.is_complete())
	site.stargate_mesh.kawoosh_duration_s = 0.08
	place(host_site, site.dialing_console.global_position + Vector3(0.0, 0.0, 1.0))
	site.dialing_console.start_dialing(host_site)
	for _g: int in range(7):
		site.dialing_console.input_glyph(site.dialing_console.chevron_sequence[site.dialing_console.current_chevron_index])
	for _b: int in range(4):
		site.dialing_console.input_glyph(site.dialing_console.gdo_sequence[site.dialing_console.gdo_index])
	deadline = Time.get_ticks_msec() + 10000
	while (site.stargate_mesh.current_state != StargateRing.GateState.ACTIVE or not site.stargate_mesh.extraction_authorized) and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(site.objectives.is_complete() and site.stargate_mesh.current_state == StargateRing.GateState.ACTIVE)
	assert(site.stargate_mesh.extraction_authorized)
	mark("travel_site_gate_open")
	assert(await marked("travel_client_saw_gate", "client_travel.log"))

	# Staggered return: host returns first while client remains offworld
	site.stargate_mesh._on_extraction_entered(host_site)
	await frames(10)
	assert(home.players_container.has_node("1"))
	assert(session.presented == home)
	assert(session.result == -1, "Mission waits while client stands offworld")
	mark("travel_host_returned")
	assert(await marked("travel_client_saw_host_return", "client_travel.log"))

	# Client returns through offworld Stargate -> Level 27 Debrief Ready -> SGC Debrief
	site.stargate_mesh._on_extraction_entered(client_site)
	deadline = Time.get_ticks_msec() + 15000
	while session.expedition_phase < MissionSession.ExpeditionPhase.DEBRIEF_READY and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(session.expedition_phase == MissionSession.ExpeditionPhase.DEBRIEF_READY)
	assert(travel_term.file_debrief(home.players_container.get_node("1") as PlayerController3D))
	deadline = Time.get_ticks_msec() + 15000
	while (session.result < 0 or session.last_debrief.is_empty() or not ("OBJECTIVES COMPLETE:" in home.hud.stat_waves.text)) and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(session.result == 1 and home.mission_result == 1 and site.mission_result == 1)
	assert(home.hud.is_mission_ended and home.hud.debrief_title.text == "EXTRACTION SUCCESSFUL")
	assert(home.hud.stat_waves.text == "OBJECTIVES COMPLETE: 4 / 4", home.hud.stat_waves.text)
	assert(
		"Host O'Neill" in home.hud.stat_chevrons.text and "Remote Teal'c" in home.hud.stat_chevrons.text,
		home.hud.stat_chevrons.text
	)
	mark("travel_mission_finished")
	assert(await marked("travel_client_done", "client_travel.log"))

	deadline = Time.get_ticks_msec() + 15000
	while OS.is_process_running(child_pid) and Time.get_ticks_msec() < deadline:
		await frames(1)
	child_pid = -1
	var log_text: String = FileAccess.get_file_as_string(output_dir.path_join("client_travel.log"))
	assert("PASS ow2 client travel" in log_text, log_text)
	assert(
		not "ERROR:" in log_text
		and not "ObjectDB" in log_text
		and not "Node not found" in log_text
		and not "Failed to get path from RPC" in log_text,
		log_text
	)
	await _cleanup_phase()


func _run_client_travel() -> void:
	net.player_name = "Remote Teal'c"
	net.selected_class_id = SGCNetworkManager.CLASS_TEALC_JAFFA
	assert(net.join_game("127.0.0.1", PORT_TRAVEL) == OK)
	await _await_two_worlds()
	assert(site.outdoor != null and site.outdoor.ready_for_navigation, "Client Site outdoor not ready")
	assert(site.outdoor.exterior_doors().size() == 5, "Client Site missing exterior doors")
	assert(session.presented == home, "Late-joining client should start presented in SGC")
	var site_guard_door: ModularDoor = site.outdoor.exterior_door(&"guardhouse_post", &"south")
	var site_storehouse_door: ModularDoor = site.outdoor.exterior_door(&"storehouse_cargo", &"west")
	assert(site_guard_door != null and site_storehouse_door != null)
	var door_deadline: int = Time.get_ticks_msec() + 15000
	while not site_guard_door.is_open and Time.get_ticks_msec() < door_deadline:
		await frames(1)
	assert(session.presented == home, "Client remained in SGC during Site snapshot verification")
	assert(site_guard_door.is_open, "Late-joining client synced open Site ExteriorDoor_guardhouse_post_south while in SGC")
	await frames(10)
	mark("travel_client_ready")

	assert(await marked("travel_storehouse_settled", "client_travel.log"))
	var expected_open: bool = FileAccess.get_file_as_string(output_dir.path_join("travel_storehouse_settled")) == "1"
	door_deadline = Time.get_ticks_msec() + 15000
	while site_storehouse_door.is_open != expected_open and Time.get_ticks_msec() < door_deadline:
		await frames(1)
	assert(site_storehouse_door.is_open == expected_open, "Client Site storehouse door state mismatch with host")
	mark("travel_client_door_parity")

	assert(await marked("travel_both_offworld", "client_travel.log"))
	var deadline: int = Time.get_ticks_msec() + 20000
	while (
		(session.presented != site or not site.players_container.has_node(str(net.local_peer_id)))
		and Time.get_ticks_msec() < deadline
	):
		await frames(1)
	assert(session.presented == site)
	var me := site.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	me.health_component.current_health = 1000000.0
	var arrival: Vector3 = site.outdoor.marker_position(&"gate_arrival")
	var emerge_deadline: int = Time.get_ticks_msec() + 5000
	while (me.is_emerging_from_wormhole or me.global_position.distance_to(arrival) >= 3.0) and Time.get_ticks_msec() < emerge_deadline:
		await frames(1)
	assert(me.global_position.distance_to(arrival) < 3.0)
	mark("travel_client_offworld")

	assert(await marked("travel_generator_done", "client_travel.log"))
	deadline = Time.get_ticks_msec() + 15000
	while site.objectives.index < 2 and Time.get_ticks_msec() < deadline:
		await frames(1)
	await _use_console(site.level, site.objectives, &"outpost_command", me)
	mark("travel_client_intel")

	assert(await marked("travel_host_at_gate", "client_travel.log"))
	place(me, arrival)
	await frames(25)
	mark("travel_client_at_gate")

	assert(await marked("travel_site_gate_open", "client_travel.log"))
	deadline = Time.get_ticks_msec() + 15000
	while (
		(site.stargate_mesh.current_state != StargateRing.GateState.ACTIVE or not site.stargate_mesh.extraction_authorized)
		and Time.get_ticks_msec() < deadline
	):
		await frames(1)
	assert(site.stargate_mesh.current_state == StargateRing.GateState.ACTIVE)
	assert(site.stargate_mesh.extraction_authorized)
	mark("travel_client_saw_gate")

	assert(await marked("travel_host_returned", "client_travel.log"))
	await frames(10)
	assert(session.presented == site, "Client stays presented offworld while standing there")
	assert(site.mission_result == -1)
	assert(home.players_container.has_node("1"))
	mark("travel_client_saw_host_return")

	assert(await marked("travel_mission_finished", "client_travel.log"))
	deadline = Time.get_ticks_msec() + 15000
	while (not home.hud.is_mission_ended or session.presented != home or session.last_debrief.is_empty() or not ("OBJECTIVES COMPLETE:" in home.hud.stat_waves.text)) and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(session.presented == home and home.hud.is_mission_ended)
	assert(home.hud.debrief_title.text == "EXTRACTION SUCCESSFUL")
	assert(home.hud.stat_waves.text == "OBJECTIVES COMPLETE: 4 / 4", home.hud.stat_waves.text)
	assert(
		"Host O'Neill" in home.hud.stat_chevrons.text and "Remote Teal'c" in home.hud.stat_chevrons.text,
		home.hud.stat_chevrons.text
	)
	mark("travel_client_done")


func _run_host_site_late_join() -> void:
	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	net.player_name = "Host O'Neill"
	assert(net.host_game(PORT_SITE_LATE_JOIN) == OK)
	assert(net.set_mission(SGCNetworkManager.MISSION_TRAVEL_OFFWORLD_VILLAGE))
	(main.current_lobby as LobbyUI)._on_start_game_pressed()
	await _await_two_worlds()
	assert(site.setup_errors.is_empty(), str(site.setup_errors))

	var sgc_gate: StargateRing = home.stargate_mesh
	sgc_gate.kawoosh_duration_s = 0.08
	sgc_gate.reserve_connection(false)
	sgc_gate.current_state = StargateRing.GateState.ACTIVE
	sgc_gate.authorize_extraction()
	var host_home := home.players_container.get_node("1") as PlayerController3D
	sgc_gate._on_extraction_entered(host_home)
	var deadline: int = Time.get_ticks_msec() + 20000
	while (home.players_container.get_child_count() > 0 or not site.players_container.has_node("1")) and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(home.players_container.get_child_count() == 0, "Host still in home Players before late join")
	assert(site.players_container.has_node("1"), "Host did not arrive in site")

	var host_site := site.players_container.get_node("1") as PlayerController3D
	host_site.health_component.current_health = 1000000.0
	site.stargate_mesh.kawoosh_duration_s = 0.08

	# Complete all 4 Site objectives so the return gate is ACTIVE and authorized.
	place(host_site, site.outdoor.marker_position(&"village_plaza"))
	deadline = Time.get_ticks_msec() + 15000
	while site.objectives.index < 1 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(site.objectives.index == 1, "Host did not advance Site objective 0")

	await _use_console(site.level, site.objectives, &"storehouse_generator", host_site)
	assert(site.objectives.index == 2, "Host did not advance Site objective 1")

	await _use_console(site.level, site.objectives, &"outpost_command", host_site)
	assert(site.objectives.index == 3, "Host did not advance Site objective 2")

	var arrival: Vector3 = site.outdoor.marker_position(&"gate_arrival")
	place(host_site, arrival)
	deadline = Time.get_ticks_msec() + 20000
	while not site.objectives.is_complete() and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(site.objectives.is_complete(), "Site objectives did not complete")
	site.stargate_mesh.kawoosh_duration_s = 0.08
	place(host_site, site.dialing_console.global_position + Vector3(0.0, 0.0, 1.0))
	site.dialing_console.start_dialing(host_site)
	for _g: int in range(7):
		site.dialing_console.input_glyph(site.dialing_console.chevron_sequence[site.dialing_console.current_chevron_index])
	for _b: int in range(4):
		site.dialing_console.input_glyph(site.dialing_console.gdo_sequence[site.dialing_console.gdo_index])
	deadline = Time.get_ticks_msec() + 10000
	while (site.stargate_mesh.current_state != StargateRing.GateState.ACTIVE or not site.stargate_mesh.extraction_authorized) and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(site.stargate_mesh.current_state == StargateRing.GateState.ACTIVE and site.stargate_mesh.extraction_authorized, "Site return gate not ACTIVE & authorized")

	_spawn_child("site_late_join", "client_site_late_join.log")
	assert(await marked("site_late_client_spawned", "client_site_late_join.log"), "Late client did not spawn in home")

	# Immediately return host through Site Stargate upon late client arrival.
	site.stargate_mesh._on_extraction_entered(host_site)
	deadline = Time.get_ticks_msec() + 20000
	while (not home.players_container.has_node("1") or site.players_container.has_node("1")) and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(home.players_container.has_node("1"), "Host did not return to home Players")
	assert(not site.players_container.has_node("1"), "Host remained in site Players")
	mark("site_late_host_returned")

	deadline = Time.get_ticks_msec() + 15000
	while OS.is_process_running(child_pid) and Time.get_ticks_msec() < deadline:
		await frames(1)
	child_pid = -1
	var log_text: String = FileAccess.get_file_as_string(output_dir.path_join("client_site_late_join.log"))
	assert("PASS ow2 client site_late_join" in log_text, log_text)
	assert(
		not "ERROR:" in log_text
		and not "Node not found" in log_text
		and not "Failed to get path from RPC" in log_text
		and not "Attempt to call an RPC" in log_text
		and not "ObjectDB" in log_text,
		log_text
	)
	await _cleanup_phase()


func _run_client_site_late_join() -> void:
	net.player_name = "Remote Teal'c"
	net.selected_class_id = SGCNetworkManager.CLASS_TEALC_JAFFA
	assert(net.join_game("127.0.0.1", PORT_SITE_LATE_JOIN) == OK)
	await _await_two_worlds()
	assert(site.outdoor != null and site.outdoor.ready_for_navigation, "Client Site outdoor not ready")
	assert(home.players_container.has_node(str(net.local_peer_id)), "Late client not spawned in home")
	mark("site_late_client_spawned")
	assert(await marked("site_late_host_returned", "client_site_late_join.log"), "Host did not confirm return")
	var deadline: int = Time.get_ticks_msec() + 15000
	while (not home.players_container.has_node("1") or site.players_container.has_node("1")) and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(home.players_container.has_node("1"), "Client did not see host in home")
	assert(not site.players_container.has_node("1"), "Client still saw host in site")
	await frames(5)


func _run_host_bake_fail_standalone() -> void:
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
	await frames(3)
	net.player_name = "Host O'Neill"
	assert(net.host_game(PORT_BAKE_FAIL_STANDALONE) == OK)
	assert(net.set_mission(SGCNetworkManager.MISSION_OFFWORLD_VILLAGE))
	(main.current_lobby as LobbyUI)._on_start_game_pressed()

	var room: ModularMission = await _await_standalone_mission()
	assert(room.outdoor != null and room.outdoor.ready_for_navigation)
	var me := room.players_container.get_node("1") as PlayerController3D
	me.health_component.current_health = 1000000.0

	var p1: int = _spawn_child("bake_fail_standalone", "client_bake_fail_standalone.log")
	# Case A: Pre-existing exterior bake error when entering readiness check
	assert(await marked("bf_standalone_sync_failed", "client_bake_fail_standalone.log"), "Client did not report Case A sync bake failure")
	var c_pid: int = FileAccess.get_file_as_string(output_dir.path_join("bf_standalone_sync_failed")).to_int()
	assert(c_pid > 1)
	var rpc_deadline: int = Time.get_ticks_msec() + 3000
	while int(fail_counts.get(c_pid, 0)) < 1 and Time.get_ticks_msec() < rpc_deadline:
		await frames(1)
	assert(int(fail_counts.get(c_pid, 0)) == 1, "Host did not receive Case A bake failure")
	assert(int(ready_counts.get(c_pid, 0)) == 0 and not net.mission_ready_peers.has(c_pid), "Case A failed peer must stay out of ready set")
	assert(not room.players_container.has_node(str(c_pid)), "Failed peer must not spawn into mission")

	# Case B: Signal-delivered exterior bake error on first retry
	mark("bf_standalone_prepare_async")
	assert(await marked("bf_standalone_async_armed", "client_bake_fail_standalone.log"))
	var old_room_id: int = room.get_instance_id()
	assert(net.request_restart_game())
	var deadline: int = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		var cand := main.current_gate_room as ModularMission
		if cand != null and cand.get_instance_id() != old_room_id and cand.is_started and cand.players_container.has_node("1"):
			room = cand
			break
		await frames(1)
	assert(room.get_instance_id() != old_room_id)
	assert(await marked("bf_standalone_async_failed", "client_bake_fail_standalone.log"), "Client did not report Case B async bake failure")
	rpc_deadline = Time.get_ticks_msec() + 3000
	while int(fail_counts.get(c_pid, 0)) < 2 and Time.get_ticks_msec() < rpc_deadline:
		await frames(1)
	assert(int(fail_counts.get(c_pid, 0)) == 2, "Host did not receive Case B bake failure")
	assert(int(ready_counts.get(c_pid, 0)) == 0 and not net.mission_ready_peers.has(c_pid), "Case B failed peer must stay out of ready set")
	assert(not room.players_container.has_node(str(c_pid)), "Case B failed peer must not spawn")

	# Valid retry -> admits client ONCE with usable gate/objectives
	mark("bf_standalone_prepare_valid")
	assert(await marked("bf_standalone_valid_armed", "client_bake_fail_standalone.log"))
	old_room_id = room.get_instance_id()
	assert(net.request_restart_game())
	deadline = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		var cand := main.current_gate_room as ModularMission
		if cand != null and cand.get_instance_id() != old_room_id and cand.is_started and cand.players_container.has_node("1"):
			room = cand
			break
		await frames(1)
	assert(room.get_instance_id() != old_room_id and room.outdoor.ready_for_navigation)
	assert(await marked("bf_standalone_valid_ok", "client_bake_fail_standalone.log"), "Client did not succeed after valid retry")
	rpc_deadline = Time.get_ticks_msec() + 3000
	while (int(ready_counts.get(c_pid, 0)) < 1 or not net.mission_ready_peers.has(c_pid)) and Time.get_ticks_msec() < rpc_deadline:
		await frames(1)
	assert(int(ready_counts.get(c_pid, 0)) == 1 and net.mission_ready_peers.has(c_pid), "Valid retry must admit peer once")
	assert(room.players_container.has_node(str(c_pid)), "Recovered client spawned into valid mission")
	await frames(5)
	assert(int(ready_counts.get(c_pid, 0)) == 1, "Peer readiness count must remain exactly 1")

	# Advance objective 0 & open guardhouse exterior door, then test late join parity
	me = room.players_container.get_node("1") as PlayerController3D
	me.health_component.current_health = 1000000.0
	deadline = Time.get_ticks_msec() + 15000
	while room.objectives.index < 1 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(room.objectives.index == 1, "Recovered client plaza advance synced to host")
	var guard_door: ModularDoor = room.outdoor.exterior_door(&"guardhouse_post", &"south")
	assert(guard_door != null and not guard_door.is_open)
	place(me, NavigationServer3D.map_get_closest_point(room.level.navigation_map, guard_door.global_position))
	await frames(4)
	guard_door.interact(me)
	await frames(3)
	assert(guard_door.is_open)

	var p2: int = _spawn_child("bake_fail_standalone_late", "client_bake_fail_standalone_late.log")
	assert(await marked("bf_standalone_late_ok", "client_bake_fail_standalone_late.log"), "Late joiner after retry did not sync village state")
	mark("bf_standalone_done")

	for pid: int in [p1, p2]:
		deadline = Time.get_ticks_msec() + 15000
		while OS.is_process_running(pid) and Time.get_ticks_msec() < deadline:
			await frames(1)
		if OS.is_process_running(pid):
			OS.kill(pid)
	child_pid = -1
	net.mission_peer_ready.disconnect(on_ready)
	net.mission_peer_bake_failed.disconnect(on_fail)
	var log1 := FileAccess.get_file_as_string(output_dir.path_join("client_bake_fail_standalone.log"))
	var log2 := FileAccess.get_file_as_string(output_dir.path_join("client_bake_fail_standalone_late.log"))
	assert("PASS ow2 client bake_fail_standalone" in log1, log1)
	assert("PASS ow2 client bake_fail_standalone_late" in log2, log2)
	await _cleanup_phase()


func _run_client_bake_fail_standalone() -> void:
	net.player_name = "Retry Carter"
	net.selected_class_id = SGCNetworkManager.CLASS_CARTER_TECH
	OutdoorBoundary.debug_fail_next_bake_mode = "sync"
	assert(net.join_game("127.0.0.1", PORT_BAKE_FAIL_STANDALONE) == OK)

	# Case A: Pre-existing exterior bake error when entering readiness check
	var deadline: int = Time.get_ticks_msec() + 25000
	var room: ModularMission = null
	while Time.get_ticks_msec() < deadline:
		var cand := main.current_gate_room as ModularMission
		if cand != null and not cand.bake_failure_world.is_empty() and cand.hud != null and cand.hud.victory_modal.visible:
			room = cand
			break
		await frames(1)
	assert(room != null, "Client must show world bake failure modal on Case A")
	assert(not room.outdoor.ready_for_navigation)
	assert("OFFWORLD VILLAGE" in room.hud.debrief_title.text, room.hud.debrief_title.text)
	assert("Exterior" in room.hud.debrief_subtitle.text, room.hud.debrief_subtitle.text)
	assert("HOW TO RETRY" in room.hud.stat_chevrons.text, room.hud.stat_chevrons.text)
	assert(room.players_container.get_child_count() == 0, "Failed-bake client must not spawn into Players")
	mark("bf_standalone_sync_failed", str(net.local_peer_id))

	# Case B: Completion-signal exterior bake error
	assert(await marked("bf_standalone_prepare_async", "client_bake_fail_standalone.log"))
	var old_room_id: int = room.get_instance_id()
	OutdoorBoundary.debug_fail_next_bake_mode = "async"
	mark("bf_standalone_async_armed")
	deadline = Time.get_ticks_msec() + 25000
	room = null
	while Time.get_ticks_msec() < deadline:
		var cand := main.current_gate_room as ModularMission
		if cand != null and cand.get_instance_id() != old_room_id and not cand.bake_failure_world.is_empty() and cand.hud != null and cand.hud.victory_modal.visible:
			room = cand
			break
		await frames(1)
	assert(room != null, "Client must show world bake failure modal on Case B async failure")
	assert("OFFWORLD VILLAGE" in room.hud.debrief_title.text)
	assert("HOW TO RETRY" in room.hud.stat_chevrons.text)
	assert(room.players_container.get_child_count() == 0)
	mark("bf_standalone_async_failed")

	# Valid retry -> clean admission and playable village mission
	assert(await marked("bf_standalone_prepare_valid", "client_bake_fail_standalone.log"))
	old_room_id = room.get_instance_id()
	OutdoorBoundary.debug_fail_next_bake_mode = ""
	mark("bf_standalone_valid_armed")
	deadline = Time.get_ticks_msec() + 30000
	room = null
	while Time.get_ticks_msec() < deadline:
		var cand := main.current_gate_room as ModularMission
		if cand != null and cand.get_instance_id() != old_room_id and cand.is_started and cand.players_container.has_node(str(net.local_peer_id)):
			room = cand
			break
		await frames(1)
	assert(room != null and room.outdoor.ready_for_navigation)
	assert(not room.hud.victory_modal.visible)
	mark("bf_standalone_valid_ok")

	var me := room.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	me.health_component.current_health = 1000000.0
	place(me, room.outdoor.marker_position(&"village_plaza"))
	deadline = Time.get_ticks_msec() + 15000
	while room.objectives.index < 1 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(room.objectives.index == 1)
	assert(await marked("bf_standalone_done", "client_bake_fail_standalone.log"))


func _run_client_bake_fail_standalone_late() -> void:
	net.player_name = "Late Jackson"
	net.selected_class_id = SGCNetworkManager.CLASS_CARTER_TECH
	assert(net.join_game("127.0.0.1", PORT_BAKE_FAIL_STANDALONE) == OK)
	var room: ModularMission = await _await_standalone_mission()
	assert(room.outdoor.ready_for_navigation)
	var guard_door: ModularDoor = room.outdoor.exterior_door(&"guardhouse_post", &"south")
	var deadline: int = Time.get_ticks_msec() + 15000
	while (room.objectives.index < 1 or not guard_door.is_open) and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(room.objectives.index == 1 and guard_door.is_open, "Late joiner sees consistent village objectives and door state")
	mark("bf_standalone_late_ok")
	assert(await marked("bf_standalone_done", "client_bake_fail_standalone_late.log"))


func _run_host_bake_fail_travel() -> void:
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
	await frames(3)
	net.player_name = "Host O'Neill"
	assert(net.host_game(PORT_BAKE_FAIL_TRAVEL) == OK)
	assert(net.set_mission(SGCNetworkManager.MISSION_TRAVEL_OFFWORLD_VILLAGE))
	(main.current_lobby as LobbyUI)._on_start_game_pressed()
	await _await_two_worlds()
	assert(site.outdoor != null and site.outdoor.ready_for_navigation)

	var p1: int = _spawn_child("bake_fail_travel", "client_bake_fail_travel.log")
	assert(await marked("bf_travel_async_failed", "client_bake_fail_travel.log"))
	var c_pid: int = FileAccess.get_file_as_string(output_dir.path_join("bf_travel_async_failed")).to_int()
	var rpc_deadline: int = Time.get_ticks_msec() + 3000
	while int(fail_counts.get(c_pid, 0)) < 1 and Time.get_ticks_msec() < rpc_deadline:
		await frames(1)
	assert(int(fail_counts.get(c_pid, 0)) == 1 and int(ready_counts.get(c_pid, 0)) == 0 and not net.mission_ready_peers.has(c_pid))
	assert(not home.players_container.has_node(str(c_pid)))

	mark("bf_travel_prepare_valid")
	assert(await marked("bf_travel_valid_armed", "client_bake_fail_travel.log"))
	var old_home_id: int = home.get_instance_id()
	assert(net.request_restart_game())
	var deadline: int = Time.get_ticks_msec() + 35000
	while Time.get_ticks_msec() < deadline:
		var cand_home := main.current_gate_room as GateRoom
		var cand_site := main.current_site as ModularMission
		if cand_home != null and cand_site != null and cand_home.get_instance_id() != old_home_id and cand_site.is_started and cand_home.players_container.has_node("1"):
			home = cand_home
			site = cand_site
			session = main.session
			break
		await frames(1)
	assert(home.get_instance_id() != old_home_id and site.outdoor.ready_for_navigation)
	assert(await marked("bf_travel_valid_ok", "client_bake_fail_travel.log"))
	rpc_deadline = Time.get_ticks_msec() + 3000
	while (int(ready_counts.get(c_pid, 0)) < 1 or not net.mission_ready_peers.has(c_pid)) and Time.get_ticks_msec() < rpc_deadline:
		await frames(1)
	assert(int(ready_counts.get(c_pid, 0)) == 1 and net.mission_ready_peers.has(c_pid))

	# Usable SGC -> Village Stargate travel & objective progression
	home.stargate_mesh.kawoosh_duration_s = 0.08
	home.stargate_mesh.reserve_connection(false)
	home.stargate_mesh.current_state = StargateRing.GateState.ACTIVE
	home.stargate_mesh.authorize_extraction()
	var host_home := home.players_container.get_node("1") as PlayerController3D
	var guest_home := home.players_container.get_node(str(c_pid)) as PlayerController3D
	host_home.health_component.current_health = 1000000.0
	guest_home.health_component.current_health = 1000000.0
	home.stargate_mesh._on_extraction_entered(host_home)
	home.stargate_mesh._on_extraction_entered(guest_home)
	deadline = Time.get_ticks_msec() + 20000
	while (not site.players_container.has_node("1") or not site.players_container.has_node(str(c_pid))) and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(site.players_container.has_node("1") and site.players_container.has_node(str(c_pid)), "Usable Stargate delivered both operatives to Village")
	(site.players_container.get_node("1") as PlayerController3D).health_component.current_health = 1000000.0
	(site.players_container.get_node(str(c_pid)) as PlayerController3D).health_component.current_health = 1000000.0
	mark("bf_travel_both_offworld")
	assert(await marked("bf_travel_plaza_done", "client_bake_fail_travel.log"))
	deadline = Time.get_ticks_msec() + 15000
	while site.objectives.index < 1 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(site.objectives.index == 1)

	# Late joiner sees consistent home spawn & site objective index
	var p2: int = _spawn_child("bake_fail_travel_late", "client_bake_fail_travel_late.log")
	assert(await marked("bf_travel_late_ok", "client_bake_fail_travel_late.log"))
	mark("bf_travel_done")

	for pid: int in [p1, p2]:
		deadline = Time.get_ticks_msec() + 15000
		while OS.is_process_running(pid) and Time.get_ticks_msec() < deadline:
			await frames(1)
		if OS.is_process_running(pid):
			OS.kill(pid)
	child_pid = -1
	net.mission_peer_ready.disconnect(on_ready)
	net.mission_peer_bake_failed.disconnect(on_fail)
	var log1 := FileAccess.get_file_as_string(output_dir.path_join("client_bake_fail_travel.log"))
	var log2 := FileAccess.get_file_as_string(output_dir.path_join("client_bake_fail_travel_late.log"))
	assert("PASS ow2 client bake_fail_travel" in log1, log1)
	assert("PASS ow2 client bake_fail_travel_late" in log2, log2)
	await _cleanup_phase()


func _run_client_bake_fail_travel() -> void:
	net.player_name = "Retry Teal'c"
	net.selected_class_id = SGCNetworkManager.CLASS_TEALC_JAFFA
	OutdoorBoundary.debug_fail_next_bake_mode = "async"
	assert(net.join_game("127.0.0.1", PORT_BAKE_FAIL_TRAVEL) == OK)

	var deadline: int = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		home = main.current_gate_room as GateRoom
		site = main.current_site as ModularMission
		if home != null and not home.bake_failure_world.is_empty() and home.hud != null and home.hud.victory_modal.visible:
			break
		await frames(1)
	assert(home != null and not home.bake_failure_world.is_empty())
	assert("OFFWORLD VILLAGE" in home.hud.debrief_title.text, home.hud.debrief_title.text)
	assert("Exterior" in home.hud.debrief_subtitle.text, home.hud.debrief_subtitle.text)
	assert("HOW TO RETRY" in home.hud.stat_chevrons.text)
	assert(home.players_container.get_child_count() == 0)
	mark("bf_travel_async_failed", str(net.local_peer_id))

	assert(await marked("bf_travel_prepare_valid", "client_bake_fail_travel.log"))
	var old_home_id: int = home.get_instance_id()
	OutdoorBoundary.debug_fail_next_bake_mode = ""
	mark("bf_travel_valid_armed")
	deadline = Time.get_ticks_msec() + 35000
	while Time.get_ticks_msec() < deadline:
		var cand_home := main.current_gate_room as GateRoom
		var cand_site := main.current_site as ModularMission
		if cand_home != null and cand_site != null and cand_home.get_instance_id() != old_home_id and cand_site.is_started and cand_home.players_container.has_node(str(net.local_peer_id)):
			home = cand_home
			site = cand_site
			session = main.session
			break
		await frames(1)
	assert(site != null and site.outdoor.ready_for_navigation and not home.hud.victory_modal.visible)
	mark("bf_travel_valid_ok")

	assert(await marked("bf_travel_both_offworld", "client_bake_fail_travel.log"))
	deadline = Time.get_ticks_msec() + 20000
	while (session.presented != site or not site.players_container.has_node(str(net.local_peer_id))) and Time.get_ticks_msec() < deadline:
		await frames(1)
	var me := site.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	me.health_component.current_health = 1000000.0
	var plaza: Vector3 = site.outdoor.marker_position(&"village_plaza")
	me.is_emerging_from_wormhole = false
	place(me, plaza)
	deadline = Time.get_ticks_msec() + 15000
	while site.objectives.index < 1 and Time.get_ticks_msec() < deadline:
		if me.is_emerging_from_wormhole or me.global_position.distance_to(plaza) > 1.0:
			me.is_emerging_from_wormhole = false
			place(me, plaza)
		await frames(1)
	assert(site.objectives.index == 1)
	mark("bf_travel_plaza_done")
	assert(await marked("bf_travel_done", "client_bake_fail_travel.log"))


func _run_client_bake_fail_travel_late() -> void:
	net.player_name = "Late Jonas"
	net.selected_class_id = SGCNetworkManager.CLASS_CARTER_TECH
	assert(net.join_game("127.0.0.1", PORT_BAKE_FAIL_TRAVEL) == OK)
	await _await_two_worlds()
	assert(site.outdoor.ready_for_navigation)
	var deadline: int = Time.get_ticks_msec() + 15000
	while site.objectives.index < 1 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(site.objectives.index == 1, "Late joiner in travel mission syncs offworld village objective")
	mark("bf_travel_late_ok")
	assert(await marked("bf_travel_done", "client_bake_fail_travel_late.log"))
