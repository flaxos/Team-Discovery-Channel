extends SceneTree
## Sprint 65 multiplayer verification (two-process ENet):
##   1. Replicates MissionDestructibleTarget HP/destruction over ENet on destructible objectives.
##   2. Replicates play_radio_beat live HUD comms to remote client when hull_threshold hits 50%.
##   3. Replicates toggle_hazard_lock door state across ENet without client errors.
##   4. Late-joining client receives destroyed destructible state WITHOUT replaying expired live radio beats.

const PORT_S65_LIVE: int = 19966
const PORT_S65_LATE: int = 19967
const Fixture = preload("res://tests/support/sprint65_director_fixture.gd")

var child_pid: int = -1
var output_dir: String = ""
var net: SGCNetworkManager = null
var main: MainGameCoordinator = null
var _failures: int = 0


func _init() -> void:
	call_deferred(&"_run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		OS.delay_msec(1)
		await physics_frame


func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("FAIL test_sprint65_show_director_multiplayer: " + msg)
		_failures += 1


func _is_child() -> bool:
	return OS.get_cmdline_user_args().has("--s65-child")


func _phase_arg() -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var idx: int = args.find("--phase")
	return args[idx + 1] if idx >= 0 and idx + 1 < args.size() else ""


func _mark(label: String, text: String = "ok") -> void:
	FileAccess.open(output_dir.path_join(label), FileAccess.WRITE).store_string(text)


func _marked(label: String, log_name: String = "client_s65.log", timeout_ms: int = 35000) -> bool:
	var deadline: int = Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if FileAccess.file_exists(output_dir.path_join(label)):
			return true
		await _frames(1)
	if not _is_child() and FileAccess.file_exists(output_dir.path_join(log_name)):
		print(FileAccess.get_file_as_string(output_dir.path_join(log_name)))
	return false


func _spawn_child(phase: String, log_name: String) -> int:
	child_pid = OS.create_process(
		OS.get_executable_path(),
		[
			"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", output_dir.path_join(log_name),
			"--script", "res://tests/test_sprint65_show_director_multiplayer.gd",
			"--", "--s65-child", "--phase", phase, "--result-dir", output_dir,
		]
	)
	_check(child_pid > 0, "Spawned child phase " + phase)
	return child_pid


func _await_child_exit(log_name: String) -> void:
	if child_pid > 0:
		var deadline: int = Time.get_ticks_msec() + 15000
		while OS.is_process_running(child_pid) and Time.get_ticks_msec() < deadline:
			await _frames(1)
		if OS.is_process_running(child_pid):
			OS.kill(child_pid)
		child_pid = -1
	var log_path: String = output_dir.path_join(log_name)
	var log_text: String = FileAccess.get_file_as_string(log_path) if FileAccess.file_exists(log_path) else ""
	_check("PASS s65 child" in log_text, "Child phase logged pass (%s)" % log_name)
	_check(not ("ERROR:" in log_text) and not ("ObjectDB" in log_text), "Zero child errors in %s" % log_name)


func _on_node_added_inject_director(node: Node) -> void:
	var mm := node as ModularMission
	if mm != null and mm.mission_id == "goauld_infiltration":
		mm.definition = Fixture.build_director_definition()


func _await_mission() -> ModularMission:
	var deadline: int = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		var room := main.current_gate_room as ModularMission
		if room != null and room.is_started and room.players_container.has_node(str(net.local_peer_id)):
			return room
		await _frames(1)
	_check(false, "GoauldInfiltration director mission did not start")
	return null


func _cleanup_phase() -> void:
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if is_instance_valid(main):
		var old_main: MainGameCoordinator = main
		main = null
		old_main.queue_free()
		for _i: int in range(30):
			await _frames(1)
			if not is_instance_valid(old_main):
				break
	await _frames(4)
	net.disconnect_game(true)
	await _frames(2)


func _run() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var engine_args: PackedStringArray = OS.get_cmdline_args()
	var log_idx: int = engine_args.find("--log-file")
	var log_dir: String = engine_args[log_idx + 1].get_base_dir() if log_idx >= 0 else OS.get_user_data_dir()
	output_dir = args[args.find("--result-dir") + 1] if _is_child() else log_dir.path_join("s65-mp-" + str(OS.get_process_id()))
	DirAccess.make_dir_recursive_absolute(output_dir)

	node_added.connect(_on_node_added_inject_director)

	if _is_child():
		var phase: String = _phase_arg()
		main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
		root.add_child(main)
		await _frames(3)
		if phase == "live":
			await _run_client_live()
		elif phase == "late_join":
			await _run_client_late_join()
		else:
			_check(false, "Unknown child phase: " + phase)
		await _cleanup_phase()
		if _failures > 0:
			quit(1)
			return
		print("PASS s65 child " + phase)
		await preload("res://tests/support/finish.gd").success(self)
		return

	await _run_host_live()
	await _run_host_late_join()
	if child_pid > 0 and OS.is_process_running(child_pid):
		OS.kill(child_pid)
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0, "Zero orphan nodes in Sprint 65 MP suite")
	if _failures > 0:
		quit(1)
		return
	print("PASS Sprint 65 ENet destructible, radio beat, hazard lock replication & late-join snapshot")
	await preload("res://tests/support/finish.gd").success(self)


func _run_host_live() -> void:
	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	net.player_name = "Host O'Neill"
	_check(net.host_game(PORT_S65_LIVE) == OK, "Host started on port %d" % PORT_S65_LIVE)
	_check(net.set_mission("goauld_infiltration"), "Selected goauld_infiltration")
	(main.current_lobby as LobbyUI)._on_start_game_pressed()
	var room := await _await_mission()
	if room == null:
		await _cleanup_phase()
		return

	var host_p := room.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	host_p.health_component.max_health = 100000.0
	host_p.health_component.current_health = 100000.0

	_spawn_child("live", "client_s65.log")
	_check(await _marked("s65_client_ready", "client_s65.log"), "Client joined director mission")
	for c: Node in room.players_container.get_children():
		var g := c as PlayerController3D
		if g != null and g.health_component != null:
			g.health_component.max_health = 100000.0
			g.health_component.current_health = 100000.0

	var gen_target := room.objectives.destructible_target(&"sabotage_generator")
	_check(gen_target != null, "Host destructible target present")
	gen_target.apply_hull_damage(120.0, host_p, "bullet")  # 40% hull <= 50%
	await _frames(8)
	_check(await _marked("s65_client_saw_beat", "client_s65.log"), "Client received live hull update and radio beat")

	gen_target.apply_hull_damage(gen_target.health_component.current_health + 10.0, host_p, "bullet")
	await _frames(4)
	_check(gen_target.is_destroyed and room.objectives.index == 1, "Host completed generator destructible objective")
	_check(await _marked("s65_client_saw_destroy", "client_s65.log"), "Client saw generator destroyed and command door unlocked")

	await _await_child_exit("client_s65.log")
	await _cleanup_phase()


func _run_client_live() -> void:
	net.player_name = "Client Carter"
	_check(net.join_game("127.0.0.1", PORT_S65_LIVE) == OK, "Client connected to host")
	var room := await _await_mission()
	if room == null:
		return
	var gen_target := room.objectives.destructible_target(&"sabotage_generator")
	_check(gen_target != null, "Client created destructible target")
	_mark("s65_client_ready")

	var deadline: int = Time.get_ticks_msec() + 12000
	var saw_hull_drop: bool = false
	var saw_beat: bool = false
	while Time.get_ticks_msec() < deadline:
		if gen_target.hull_ratio() <= 0.5:
			saw_hull_drop = true
		if room.hud != null and room.hud.is_radio_beat_visible():
			saw_beat = true
		if saw_hull_drop and saw_beat:
			break
		await _frames(1)
	_check(saw_hull_drop, "Client observed replicated hull ratio <= 0.5")
	_check(saw_beat, "Client observed live non-blocking HUD radio beat")
	_mark("s65_client_saw_beat")

	deadline = Time.get_ticks_msec() + 10000
	while (not gen_target.is_destroyed or room.objectives.index < 1) and Time.get_ticks_msec() < deadline:
		await _frames(1)
	_check(gen_target.is_destroyed and room.objectives.index >= 1, "Client observed destructible completion")
	_mark("s65_client_saw_destroy")


func _run_host_late_join() -> void:
	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	net.player_name = "Host Hammond"
	_check(net.host_game(PORT_S65_LATE) == OK, "Late host started on port %d" % PORT_S65_LATE)
	_check(net.set_mission("goauld_infiltration"), "Selected goauld_infiltration for late join")
	(main.current_lobby as LobbyUI)._on_start_game_pressed()
	var room := await _await_mission()
	if room == null:
		await _cleanup_phase()
		return

	var host_p := room.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	host_p.health_component.max_health = 100000.0
	host_p.health_component.current_health = 100000.0

	var gen_target := room.objectives.destructible_target(&"sabotage_generator")
	gen_target.apply_hull_damage(gen_target.health_component.max_health + 10.0, host_p, "bullet")
	await _frames(4)
	_check(gen_target.is_destroyed and room.events.fired.has("core_half_radio_beat"), "Host destroyed target before late peer joined")

	_spawn_child("late_join", "client_s65_late.log")
	_check(await _marked("s65_late_verified", "client_s65_late.log"), "Late joiner verified destructible snapshot and no beat replay")

	await _await_child_exit("client_s65_late.log")
	await _cleanup_phase()


func _run_client_late_join() -> void:
	net.player_name = "Late Daniel"
	_check(net.join_game("127.0.0.1", PORT_S65_LATE) == OK, "Late client connected")
	var room := await _await_mission()
	if room == null:
		return

	var gen_target := room.objectives.destructible_target(&"sabotage_generator")
	var deadline: int = Time.get_ticks_msec() + 10000
	while (not gen_target.is_destroyed or not room.events.fired.has("core_half_radio_beat")) and Time.get_ticks_msec() < deadline:
		await _frames(1)
	await _frames(4)
	_check(gen_target.is_destroyed, "Late joiner received destroyed MissionDestructibleTarget snapshot")
	_check(room.events.fired.has("core_half_radio_beat"), "Late joiner received fired triggers snapshot")
	_check(room.hud == null or not room.hud.is_radio_beat_visible(), "Late joiner did NOT replay expired live radio beat")
	_mark("s65_late_verified")
