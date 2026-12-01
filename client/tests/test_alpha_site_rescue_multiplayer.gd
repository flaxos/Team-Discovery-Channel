extends SceneTree
## ENet listen-server & late-join verification for Alpha Site Operative Rescue.
## Subclasses override `dedicated() -> bool` for dedicated-server coverage.

const MISSION := SGCNetworkManager.MISSION_ALPHA_SITE_RESCUE

var net: SGCNetworkManager
var main: MainGameCoordinator
var output_dir: String = ""
var is_dedicated: bool = false
var slot: int = 0
var is_late: bool = false
var children: Array[int] = []


func dedicated() -> bool:
	return false


func port() -> int:
	return 19992 if is_dedicated else 19991


func client_script() -> String:
	return "res://tests/test_alpha_site_rescue_multiplayer.gd"


func _init() -> void:
	call_deferred(&"run")


func _finalize() -> void:
	for pid: int in children:
		if pid > 0 and OS.is_process_running(pid):
			OS.kill(pid)


func frames(count: int) -> void:
	for _i: int in range(count):
		OS.delay_msec(4)
		await process_frame


func mark(label: String, payload: Variant = "ok") -> void:
	var file := FileAccess.open(output_dir.path_join(label), FileAccess.WRITE)
	file.store_string(JSON.stringify(payload))


func marked(label: String, timeout_s: float = 35.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout_s * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if FileAccess.file_exists(output_dir.path_join(label)):
			return true
		await frames(1)
	return false


func read_mark(label: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(output_dir.path_join(label)))


func spawn_child(child_slot: int, late_join: bool = false) -> void:
	var args: Array[String] = [
		"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
		"--log-file", output_dir.path_join("client_%d.log" % child_slot),
		"--script", client_script(),
		"--", "--rescue-child", str(child_slot), "--result-dir", output_dir,
	]
	if is_dedicated:
		args.append("--rescue-dedicated")
	if late_join:
		args.append("--rescue-late")
	var pid := OS.create_process(OS.get_executable_path(), args)
	assert(pid > 0, "Alpha Site rescue child process must start")
	children.append(pid)


func mission(previous: int = 0) -> ModularMission:
	for _i: int in range(3600):
		var room := main.current_gate_room as ModularMission
		if (
			room != null
			and room.get_instance_id() != previous
			and room.is_started
			and ((slot == 0 and is_dedicated) or room.players_container.has_node(str(net.local_peer_id)))
		):
			return room
		await frames(1)
	assert(false, "AlphaSiteRescueMission did not start")
	return null


func _park_enemies(room: ModularMission) -> void:
	room.alert.set_physics_process(false)
	for enemy: JaffaAI in room.enemies.get_children():
		enemy.stand_down()


func _survivor(room: ModularMission) -> MissionSurvivor:
	return room.allies_container.get_node_or_null("Survivor1") as MissionSurvivor


func run() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	var args := OS.get_cmdline_user_args()
	if args.has("--rescue-child"):
		slot = args[args.find("--rescue-child") + 1].to_int()
	is_dedicated = dedicated() or args.has("--rescue-dedicated")
	is_late = args.has("--rescue-late")
	var engine_args := OS.get_cmdline_args()
	var log_index := engine_args.find("--log-file")
	var log_dir := engine_args[log_index + 1].get_base_dir() if log_index >= 0 else ProjectSettings.globalize_path("res://../build/test-results")
	output_dir = args[args.find("--result-dir") + 1] if slot > 0 else log_dir.path_join("rescue-mp-" + str(OS.get_process_id()))
	DirAccess.make_dir_recursive_absolute(output_dir)

	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	if is_late:
		await run_late_client()
	elif slot > 0:
		await run_client()
	else:
		await run_host()

	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	main.queue_free()
	await frames(5)
	net.disconnect_game(true)
	if slot > 0:
		mark("exit_%d" % slot)
	print("PASS Alpha Site rescue ENet (dedicated=%s slot=%d late=%s)" % [str(is_dedicated), slot, str(is_late)])
	await preload("res://tests/support/finish.gd").success(self)


func run_host() -> void:
	net.is_dedicated_server = is_dedicated
	assert(net.host_game(port()) == OK)
	assert(net.set_mission(MISSION))
	(main.current_lobby as LobbyUI)._on_start_game_pressed()
	var room := await mission()
	_park_enemies(room)
	var survivor := _survivor(room)
	assert(survivor != null and survivor.current_state == MissionSurvivor.State.WAITING_CONTACT)

	var expected_initial: int = 2 if is_dedicated else 1
	for c: int in range(1, expected_initial + 1):
		spawn_child(c)
		assert(await marked("ready_%d" % c))

	var op1_id: int = int(read_mark("ready_1"))
	var handoff_id: int = int(read_mark("ready_2")) if is_dedicated else 1
	var deadline: int = Time.get_ticks_msec() + 15000
	while (not room.players_container.has_node(str(op1_id)) or not room.players_container.has_node(str(handoff_id))) and Time.get_ticks_msec() < deadline:
		await frames(1)
	var op1 := room.players_container.get_node(str(op1_id)) as PlayerController3D
	var op_handoff := room.players_container.get_node(str(handoff_id)) as PlayerController3D
	op1.health_component.current_health = 10000.0
	op_handoff.health_component.current_health = 10000.0

	# 1. Client 1 makes contact with LT. VANCE via RPC
	mark("make_contact")
	deadline = Time.get_ticks_msec() + 20000
	while (not survivor.is_contacted or room.objectives.index < 1) and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(survivor.is_contacted and survivor.leader_peer_id == op1_id and survivor.current_state == MissionSurvivor.State.FOLLOWING)
	assert(room.objectives.index == 1)
	mark("contact_synced", {"leader_id": op1_id, "leader_name": survivor.leader_callsign})
	for c: int in range(1, expected_initial + 1):
		assert(await marked("client_saw_contact_%d" % c))

	# 2. Down Client 1 -> survivor waits -> second operative takes over lead
	op1.health_component.take_damage(99999.0, null, "bullet")
	assert(op1.health_component.is_downed)
	deadline = Time.get_ticks_msec() + 15000
	while survivor.current_state != MissionSurvivor.State.WAITING_LEADER and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(survivor.current_state == MissionSurvivor.State.WAITING_LEADER and survivor.leader_peer_id == 0)
	if is_dedicated:
		mark("take_handoff_2")
	else:
		op_handoff.global_position = survivor.global_position + Vector3(0.0, 0.05, 0.9)
		await frames(2)
		survivor.interact(op_handoff)
	deadline = Time.get_ticks_msec() + 15000
	while survivor.leader_peer_id != handoff_id and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(survivor.leader_peer_id == handoff_id and survivor.current_state == MissionSurvivor.State.FOLLOWING)
	mark("handoff_synced", {"leader_id": handoff_id, "leader_name": survivor.leader_callsign})
	for c: int in range(1, expected_initial + 1):
		assert(await marked("client_saw_handoff_%d" % c))

	# 3. Late joiner connects mid-escort & agrees on survivor state + leader + objective index
	spawn_child(9, true)
	assert(await marked("late_synced"))

	# 4. Complete rescue extraction together -> all peers see RESCUE SUCCESSFUL
	op1.health_component.revive(op_handoff)
	var entry_pos := NavigationServer3D.map_get_closest_point(room.level.navigation_map, room.level.marker(&"entry", &"entry"))
	if not is_dedicated:
		op_handoff.global_position = entry_pos + Vector3(0.0, 0.05, 0.0)
	mark("move_to_extract", {"x": entry_pos.x, "y": entry_pos.y + 0.05, "z": entry_pos.z})
	for c: int in range(1, expected_initial + 1):
		assert(await marked("at_extract_%d" % c))
	assert(await marked("at_extract_9"))
	survivor.global_position = entry_pos + Vector3(0.7, 0.05, 0.0)
	deadline = Time.get_ticks_msec() + 20000
	while room.mission_result < 0 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(room.mission_result == 1 and room.objectives.is_complete())
	if not is_dedicated:
		assert(room.hud.debrief_title.text == "RESCUE SUCCESSFUL", room.hud.debrief_title.text)
	for c: int in range(1, expected_initial + 1):
		assert(await marked("win_ok_%d" % c))
	assert(await marked("win_ok_9"))

	# 5. Restart cleanup -> deliberate survivor incapacitation -> all peers agree on RESCUE FAILED
	var prev_id: int = room.get_instance_id()
	assert(net.request_restart_game())
	room = await mission(prev_id)
	_park_enemies(room)
	survivor = _survivor(room)
	assert(survivor != null and survivor.current_state == MissionSurvivor.State.WAITING_CONTACT and room.objectives.index == 0)
	for c: int in range(1, expected_initial + 1):
		assert(await marked("retry_ok_%d" % c))
	assert(await marked("retry_ok_9"))

	mark("trigger_fail")
	survivor.health_component.take_damage(9999.0, null, "plasma")
	deadline = Time.get_ticks_msec() + 15000
	while room.mission_result < 0 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(room.mission_result == 0 and survivor.is_incapacitated and "SURVIVOR LOST" in room.failure_reason)
	for c: int in range(1, expected_initial + 1):
		assert(await marked("fail_ok_%d" % c))
	assert(await marked("fail_ok_9"))

	mark("done")
	for c: int in range(1, expected_initial + 1):
		assert(await marked("exit_%d" % c))
	assert(await marked("exit_9"))
	await frames(15)
	for file: String in DirAccess.get_files_at(output_dir):
		if file.ends_with(".log"):
			var log_text := FileAccess.get_file_as_string(output_dir.path_join(file))
			assert("PASS Alpha Site rescue" in log_text and not "ERROR:" in log_text and not "ObjectDB" in log_text, log_text)


func run_client() -> void:
	net.player_name = "Rescue Op %d" % slot
	net.selected_class_id = SGCNetworkManager.CLASS_ONEILL_RECON if slot == 1 else SGCNetworkManager.CLASS_CARTER_TECH
	assert(net.join_game("127.0.0.1", port()) == OK)
	var room := await mission()
	_park_enemies(room)
	var mine := room.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	mark("ready_%d" % slot, net.local_peer_id)

	assert(await marked("make_contact"))
	var deadline: int = Time.get_ticks_msec() + 15000
	while _survivor(room) == null and Time.get_ticks_msec() < deadline:
		await frames(1)
	var survivor := _survivor(room)
	assert(survivor != null, "Client receives replicated Survivor1")
	if slot == 1:
		deadline = Time.get_ticks_msec() + 15000
		while not survivor.is_contacted and Time.get_ticks_msec() < deadline:
			mine.global_position = survivor.global_position + Vector3(0.0, 0.05, 0.9)
			await frames(10)
			survivor.interact(mine)
			await frames(5)

	assert(await marked("contact_synced"))
	var cinfo: Dictionary = read_mark("contact_synced")
	deadline = Time.get_ticks_msec() + 15000
	while (not survivor.is_contacted or survivor.leader_peer_id != int(cinfo["leader_id"]) or room.objectives.index < 1) and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(survivor.is_contacted and survivor.leader_peer_id == int(cinfo["leader_id"]))
	assert(survivor.leader_callsign == str(cinfo["leader_name"]) and room.objectives.index == 1)
	mark("client_saw_contact_%d" % slot)

	if is_dedicated and slot == 2:
		assert(await marked("take_handoff_2"))
		deadline = Time.get_ticks_msec() + 15000
		while survivor.leader_peer_id != net.local_peer_id and Time.get_ticks_msec() < deadline:
			mine.global_position = survivor.global_position + Vector3(0.0, 0.05, 0.9)
			await frames(10)
			survivor.interact(mine)
			await frames(5)

	assert(await marked("handoff_synced"))
	var hinfo: Dictionary = read_mark("handoff_synced")
	deadline = Time.get_ticks_msec() + 15000
	while survivor.leader_peer_id != int(hinfo["leader_id"]) and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(survivor.leader_peer_id == int(hinfo["leader_id"]) and survivor.leader_callsign == str(hinfo["leader_name"]))
	mark("client_saw_handoff_%d" % slot)

	assert(await marked("move_to_extract"))
	var ep: Dictionary = read_mark("move_to_extract")
	mine.global_position = Vector3(float(ep["x"]), float(ep["y"]), float(ep["z"]))
	await frames(10)
	mark("at_extract_%d" % slot)
	deadline = Time.get_ticks_msec() + 20000
	while room.mission_result < 0 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(room.mission_result == 1 and room.hud.debrief_title.text == "RESCUE SUCCESSFUL", room.hud.debrief_title.text)
	mark("win_ok_%d" % slot)

	var prev_id: int = room.get_instance_id()
	room = await mission(prev_id)
	_park_enemies(room)
	deadline = Time.get_ticks_msec() + 15000
	while _survivor(room) == null and Time.get_ticks_msec() < deadline:
		await frames(1)
	survivor = _survivor(room)
	assert(survivor != null and survivor.current_state == MissionSurvivor.State.WAITING_CONTACT and room.objectives.index == 0)
	mark("retry_ok_%d" % slot)

	assert(await marked("trigger_fail"))
	deadline = Time.get_ticks_msec() + 15000
	while room.mission_result < 0 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(room.mission_result == 0 and survivor.is_incapacitated)
	assert(room.hud.debrief_title.text == "RESCUE FAILED", room.hud.debrief_title.text)
	assert("SURVIVOR LOST" in room.hud.debrief_subtitle.text, room.hud.debrief_subtitle.text)
	mark("fail_ok_%d" % slot)
	assert(await marked("done"))


func run_late_client() -> void:
	net.player_name = "Late Rescue Op"
	net.selected_class_id = SGCNetworkManager.CLASS_TEALC_JAFFA
	assert(net.join_game("127.0.0.1", port()) == OK)
	var room := await mission()
	_park_enemies(room)
	var hinfo: Dictionary = read_mark("handoff_synced")
	var deadline: int = Time.get_ticks_msec() + 15000
	while (_survivor(room) == null or not _survivor(room).is_contacted or room.objectives.index < 1) and Time.get_ticks_msec() < deadline:
		await frames(1)
	var survivor := _survivor(room)
	assert(survivor != null and survivor.is_contacted and survivor.current_state == MissionSurvivor.State.FOLLOWING)
	assert(survivor.leader_peer_id == int(hinfo["leader_id"]) and survivor.leader_callsign == str(hinfo["leader_name"]))
	assert(room.objectives.index == 1, "Late joiner agrees on post-contact objective state")
	mark("late_synced")

	assert(await marked("move_to_extract"))
	var ep: Dictionary = read_mark("move_to_extract")
	var mine := room.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	mine.global_position = Vector3(float(ep["x"]), float(ep["y"]), float(ep["z"]))
	await frames(10)
	mark("at_extract_9")
	deadline = Time.get_ticks_msec() + 20000
	while room.mission_result < 0 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(room.mission_result == 1 and room.hud.debrief_title.text == "RESCUE SUCCESSFUL", room.hud.debrief_title.text)
	mark("win_ok_9")

	var prev_id: int = room.get_instance_id()
	room = await mission(prev_id)
	_park_enemies(room)
	deadline = Time.get_ticks_msec() + 15000
	while _survivor(room) == null and Time.get_ticks_msec() < deadline:
		await frames(1)
	survivor = _survivor(room)
	assert(survivor != null and survivor.current_state == MissionSurvivor.State.WAITING_CONTACT and room.objectives.index == 0)
	mark("retry_ok_9")

	assert(await marked("trigger_fail"))
	deadline = Time.get_ticks_msec() + 15000
	while room.mission_result < 0 and Time.get_ticks_msec() < deadline:
		await frames(1)
	assert(room.mission_result == 0 and survivor.is_incapacitated)
	assert(room.hud.debrief_title.text == "RESCUE FAILED", room.hud.debrief_title.text)
	assert("SURVIVOR LOST" in room.hud.debrief_subtitle.text, room.hud.debrief_subtitle.text)
	mark("fail_ok_9")
	assert(await marked("done"))
