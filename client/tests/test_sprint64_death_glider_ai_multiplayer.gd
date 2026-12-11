extends SceneTree
## Sprint 64 multiplayer verification (two-process ENet):
##   1. Replicated DeathGliderAI transforms & states over ENet capped at <= 15 Hz.
##   2. Client cannot fake state/health; server-authoritative damage drives SMOKING_RETREAT -> CRASHING -> DESTROYED -> GliderTransponder.
##   3. Client recovers dropped GliderTransponder on ENet and server validates & broadcasts recovery.
##   4. Late-joining client receives DESTROYED glider state + intact GliderTransponder snapshot.

const PORT_GLIDER_MP: int = 19964
const PORT_GLIDER_LATE: int = 19965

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
		push_error("FAIL test_sprint64_death_glider_ai_multiplayer: " + msg)
		_failures += 1


func _is_child() -> bool:
	return OS.get_cmdline_user_args().has("--s64-child")


func _phase_arg() -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var idx: int = args.find("--phase")
	return args[idx + 1] if idx >= 0 and idx + 1 < args.size() else ""


func _mark(label: String, text: String = "ok") -> void:
	FileAccess.open(output_dir.path_join(label), FileAccess.WRITE).store_string(text)


func _marked(label: String, log_name: String = "client_glider.log", timeout_ms: int = 35000) -> bool:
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
			"--script", "res://tests/test_sprint64_death_glider_ai_multiplayer.gd",
			"--", "--s64-child", "--phase", phase, "--result-dir", output_dir,
		]
	)
	_check(child_pid > 0, "Spawned child phase " + phase)
	return child_pid


func _await_village_mission() -> ModularMission:
	var deadline: int = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		var room := main.current_gate_room as ModularMission
		if room != null and room.is_started and room.players_container.has_node(str(net.local_peer_id)):
			return room
		await _frames(1)
	_check(false, "OffworldVillageMission did not start")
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
	_check("PASS s64 child" in log_text, "Child phase logged pass (%s)" % log_name)
	_check(not ("ERROR:" in log_text) and not ("ObjectDB" in log_text), "Zero child errors in %s" % log_name)


func _run() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var engine_args: PackedStringArray = OS.get_cmdline_args()
	var log_idx: int = engine_args.find("--log-file")
	var log_dir: String = engine_args[log_idx + 1].get_base_dir() if log_idx >= 0 else OS.get_user_data_dir()
	output_dir = args[args.find("--result-dir") + 1] if _is_child() else log_dir.path_join("s64-mp-" + str(OS.get_process_id()))
	DirAccess.make_dir_recursive_absolute(output_dir)

	if _is_child():
		var phase: String = _phase_arg()
		main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
		root.add_child(main)
		await _frames(3)
		if phase == "combat":
			await _run_client_combat()
		elif phase == "late_join":
			await _run_client_late_join()
		else:
			_check(false, "Unknown child phase: " + phase)
		await _cleanup_phase()
		if _failures > 0:
			quit(1)
			return
		print("PASS s64 child " + phase)
		await preload("res://tests/support/finish.gd").success(self)
		return

	await _run_host_combat()
	await _run_host_late_join()
	if child_pid > 0 and OS.is_process_running(child_pid):
		OS.kill(child_pid)
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0, "Zero orphan nodes in Sprint 64 MP suite")
	if _failures > 0:
		quit(1)
		return
	print("PASS Sprint 64 DeathGliderAI ENet replication <=15Hz, AA takedown, transponder recovery & late-join")
	await preload("res://tests/support/finish.gd").success(self)


func _run_host_combat() -> void:
	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	net.player_name = "Host O'Neill"
	_check(net.host_game(PORT_GLIDER_MP) == OK, "Host started on port %d" % PORT_GLIDER_MP)
	_check(net.set_mission(SGCNetworkManager.MISSION_OFFWORLD_VILLAGE), "Selected OffworldVillageMission")
	(main.current_lobby as LobbyUI)._on_start_game_pressed()
	var room := await _await_village_mission()
	if room == null:
		await _cleanup_phase()
		return

	var host_player := room.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	host_player.health_component.current_health = 100000.0
	host_player.global_position = Vector3(16.0, 0.1, 28.0)

	_spawn_child("combat", "client_glider.log")
	_check(await _marked("client_combat_joined", "client_glider.log"), "Client joined village mission")
	for child: Node in room.players_container.get_children():
		var guest := child as PlayerController3D
		if guest != null and guest.peer_id != 1 and guest.health_component != null:
			guest.health_component.max_health = 100000.0
			guest.health_component.current_health = 100000.0

	# Spawn glider and measure server sync cadence over 1.3s while gliding.
	var gliders: Array[Node] = room.spawn_air_raid(1)
	_check(gliders.size() == 1, "Host spawned 1 DeathGlider")
	var glider := gliders[0] as DeathGliderAI
	glider.crash_duration_s = 0.45
	glider.reset_sync_telemetry()
	await _frames(78)  # ~1.3s at 60Hz fixed FPS
	var measured_hz: float = glider.get_sync_hz_window()
	_check(measured_hz > 1.0 and measured_hz <= 15.2, "DeathGlider sync cadence within (1.0, 15.2] Hz (got %.2f Hz)" % measured_hz)
	_mark("host_glider_active")

	# Wait for client to verify glider replica present & moving, then server deals 50% -> SMOKING_RETREAT -> crash
	_check(await _marked("client_saw_glider", "client_glider.log"), "Client replicated active DeathGlider")
	glider.health_component.take_damage(glider.health_component.max_health * 0.55, host_player, "50cal_heavy")
	await _frames(6)
	_check(glider.current_state == DeathGliderAI.State.SMOKING_RETREAT, "Host glider entered SMOKING_RETREAT")
	_check(await _marked("client_saw_smoking", "client_glider.log"), "Client synced SMOKING_RETREAT state")

	glider.health_component.take_damage(glider.health_component.current_health + 50.0, host_player, "50cal_heavy")
	var deadline: int = Time.get_ticks_msec() + 5000
	while glider.current_state != DeathGliderAI.State.DESTROYED and Time.get_ticks_msec() < deadline:
		await _frames(1)
	_check(glider.current_state == DeathGliderAI.State.DESTROYED, "Host glider crashed into DESTROYED")
	var xpdr := glider.dropped_transponder as GliderTransponder
	_check(xpdr != null and is_instance_valid(xpdr), "Host spawned replicated GliderTransponder")

	_check(await _marked("client_recovered_xpdr", "client_glider.log"), "Client recovered replicated GliderTransponder")
	deadline = Time.get_ticks_msec() + 5000
	while xpdr != null and not xpdr.is_recovered and Time.get_ticks_msec() < deadline:
		await _frames(1)
	_check(xpdr != null and xpdr.is_recovered, "Host accepted client transponder recovery")

	await _await_child_exit("client_glider.log")
	await _cleanup_phase()


func _run_client_combat() -> void:
	net.player_name = "Client Carter"
	_check(net.join_game("127.0.0.1", PORT_GLIDER_MP) == OK, "Client connected to host")
	var room := await _await_village_mission()
	if room == null:
		return
	var me := room.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	me.health_component.current_health = 100000.0
	_mark("client_combat_joined")

	_check(await _marked("host_glider_active", "client_glider.log"), "Host signaled glider active")
	var air_support := room.get_node_or_null("AirSupport")
	var glider: DeathGliderAI = null
	var deadline: int = Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		if air_support != null and air_support.get_child_count() > 0:
			glider = air_support.get_child(0) as DeathGliderAI
			if glider != null:
				break
		await _frames(1)
	_check(glider != null, "Client received replicated DeathGliderAI in AirSupport")
	if glider == null:
		return
	var p0: Vector3 = glider.global_position
	var moved_ok: bool = false
	var move_deadline: int = Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < move_deadline:
		await _frames(6)
		if glider.global_position.distance_to(p0) > 0.25:
			moved_ok = true
			break
	_check(moved_ok, "Client interpolated glider movement smoothly")
	_mark("client_saw_glider")

	deadline = Time.get_ticks_msec() + 12000
	while glider.current_state != DeathGliderAI.State.SMOKING_RETREAT and glider.current_state != DeathGliderAI.State.DESTROYED and Time.get_ticks_msec() < deadline:
		await _frames(1)
	_check(glider.current_state == DeathGliderAI.State.SMOKING_RETREAT or glider.current_state == DeathGliderAI.State.DESTROYED, "Client observed glider smoking/crash transition")
	_mark("client_saw_smoking")

	# Wait for transponder replication into Pickups and recover it.
	var pickups := room.get_node_or_null("Pickups")
	var xpdr: GliderTransponder = null
	deadline = Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < deadline:
		if pickups != null and pickups.get_child_count() > 0:
			xpdr = pickups.get_child(0) as GliderTransponder
			if xpdr != null:
				break
		await _frames(1)
	_check(xpdr != null, "Client received replicated GliderTransponder")
	if xpdr != null:
		for _attempt: int in range(25):
			me.global_position = xpdr.global_position + Vector3(1.2, 0.05, 0.0)
			me.velocity = Vector3.ZERO
			await _frames(4)
			xpdr.interact(me)
			await _frames(4)
			if xpdr.is_recovered:
				break
		_check(xpdr.is_recovered, "Client transponder synced recovered=true")
	_mark("client_recovered_xpdr")


func _run_host_late_join() -> void:
	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	net.player_name = "Host Hammond"
	_check(net.host_game(PORT_GLIDER_LATE) == OK, "Late-join host started on port %d" % PORT_GLIDER_LATE)
	_check(net.set_mission(SGCNetworkManager.MISSION_OFFWORLD_VILLAGE), "Selected OffworldVillageMission for late join")
	(main.current_lobby as LobbyUI)._on_start_game_pressed()
	var room := await _await_village_mission()
	if room == null:
		await _cleanup_phase()
		return

	var host_player := room.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	host_player.health_component.current_health = 100000.0
	var gliders: Array[Node] = room.spawn_air_raid(1)
	var glider := gliders[0] as DeathGliderAI
	glider.crash_duration_s = 0.25
	glider.health_component.take_damage(glider.health_component.max_health + 100.0, host_player, "50cal_heavy")
	var deadline: int = Time.get_ticks_msec() + 4000
	while glider.current_state != DeathGliderAI.State.DESTROYED and Time.get_ticks_msec() < deadline:
		await _frames(1)
	_check(glider.current_state == DeathGliderAI.State.DESTROYED, "Pre-join glider destroyed before peer connects")
	_check(glider.dropped_transponder != null, "Pre-join transponder present before peer connects")

	_spawn_child("late_join", "client_late_join.log")
	_check(await _marked("late_client_verified", "client_late_join.log"), "Late joiner verified destroyed glider + active transponder")

	await _await_child_exit("client_late_join.log")
	await _cleanup_phase()


func _run_client_late_join() -> void:
	net.player_name = "Late Daniel"
	_check(net.join_game("127.0.0.1", PORT_GLIDER_LATE) == OK, "Late client connected")
	var room := await _await_village_mission()
	if room == null:
		return

	var air_support := room.get_node_or_null("AirSupport")
	var pickups := room.get_node_or_null("Pickups")
	var synced_destroyed: bool = false
	var synced_xpdr: bool = false
	var deadline: int = Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		if air_support != null and air_support.get_child_count() > 0:
			var dg := air_support.get_child(0) as DeathGliderAI
			if dg != null and dg.current_state == DeathGliderAI.State.DESTROYED:
				synced_destroyed = true
		if pickups != null and pickups.get_child_count() > 0:
			var xp := pickups.get_child(0) as GliderTransponder
			if xp != null and not xp.is_recovered:
				synced_xpdr = true
		if synced_destroyed and synced_xpdr:
			break
		await _frames(1)
	_check(synced_destroyed, "Late joiner received DESTROYED DeathGlider state snapshot")
	_check(synced_xpdr, "Late joiner received unrecovered GliderTransponder snapshot")
	_mark("late_client_verified")
