extends SceneTree
## Sprint 71 multiplayer ENet verification (two-process on port 19979):
##   1. Server->owner sync_combat_hit RPC drives remote client HUD across NORMAL, KILL, SHIELD_BLOCKED,
##      and SHIELD_OVERLOAD hit kinds without RPC authority errors.
##   2. Replicated Jaffa damage source_path triggers remote client directional HUD damage indicator.
##   3. Zero errors and zero orphan nodes across host and child processes.

const PORT_S71: int = 19979
const JAFFA_SCENE: PackedScene = preload("res://scenes/entities/JaffaGuard.tscn")

var child_pid: int = -1
var output_dir: String = ""
var net: SGCNetworkManager = null
var main: MainGameCoordinator = null
var _failures: int = 0
var _client_hits: Array[int] = []


func _init() -> void:
	call_deferred(&"_run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		OS.delay_msec(1)
		await physics_frame


func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("FAIL test_sprint71_combat_feedback_multiplayer: " + msg)
		_failures += 1


func _is_child() -> bool:
	return OS.get_cmdline_user_args().has("--s71-child")


func _mark(label: String, text: String = "ok") -> void:
	FileAccess.open(output_dir.path_join(label), FileAccess.WRITE).store_string(text)


func _marked(label: String, log_name: String = "client_s71.log", timeout_ms: int = 35000) -> bool:
	var deadline: int = Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if FileAccess.file_exists(output_dir.path_join(label)):
			return true
		await _frames(1)
	if not _is_child() and FileAccess.file_exists(output_dir.path_join(log_name)):
		print(FileAccess.get_file_as_string(output_dir.path_join(log_name)))
	return false


func _spawn_child() -> int:
	child_pid = OS.create_process(
		OS.get_executable_path(),
		[
			"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", output_dir.path_join("client_s71.log"),
			"--script", "res://tests/test_sprint71_combat_feedback_multiplayer.gd",
			"--", "--s71-child", "--result-dir", output_dir,
		]
	)
	_check(child_pid > 0, "Spawned child process")
	return child_pid


func _await_mission() -> ModularMission:
	var deadline: int = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		var room := main.current_gate_room as ModularMission
		if room != null and room.is_started and room.players_container.has_node(str(net.local_peer_id)):
			return room
		await _frames(1)
	_check(false, "Mission did not start")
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
	output_dir = args[args.find("--result-dir") + 1] if _is_child() else log_dir.path_join("s71-mp-" + str(OS.get_process_id()))
	DirAccess.make_dir_recursive_absolute(output_dir)

	if _is_child():
		await _run_client()
		await _cleanup_phase()
		if _failures > 0:
			quit(1)
			return
		print("PASS s71 child")
		await preload("res://tests/support/finish.gd").success(self)
		return

	await _run_host()
	if child_pid > 0 and OS.is_process_running(child_pid):
		OS.kill(child_pid)
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0, "Zero orphan nodes in Sprint 71 MP suite")
	if _failures > 0:
		quit(1)
		return
	print("PASS Sprint 71 ENet combat hitmarkers & directional damage replication")
	await preload("res://tests/support/finish.gd").success(self)


func _run_host() -> void:
	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	net.player_name = "Host O'Neill"
	_check(net.host_game(PORT_S71) == OK, "Host started on port %d" % PORT_S71)
	_check(net.set_mission(SGCNetworkManager.MISSION_GOAULD_INFILTRATION), "Selected goauld_infiltration")
	(main.current_lobby as LobbyUI)._on_start_game_pressed()
	var room := await _await_mission()
	if room == null:
		await _cleanup_phase()
		return

	for enemy: Node in room.enemies.get_children():
		enemy.set_physics_process(false)
		if enemy is JaffaAI:
			(enemy as JaffaAI).stand_down()

	var grunt := JAFFA_SCENE.instantiate() as JaffaAI
	grunt.name = "S71Grunt"
	room.enemies.add_child(grunt, true)
	grunt.set_physics_process(false)
	grunt.stand_down()
	grunt.global_position = Vector3(2.0, 0.1, -6.0)
	grunt.health_component.max_health = 100.0
	grunt.health_component.current_health = 100.0

	var lord := JAFFA_SCENE.instantiate() as JaffaAI
	lord.name = "S71Boss"
	lord.combat_role = JaffaAI.ROLE_GOAULD_LORD
	room.enemies.add_child(lord, true)
	lord.set_physics_process(false)
	if lord.perception != null:
		lord.perception.calm()
	lord.global_position = Vector3(-3.0, 0.1, -6.0)
	_check(lord.personal_shield != null and lord.personal_shield.is_active(), "S71Boss shield active on host")

	_spawn_child()
	_check(await _marked("s71_client_ready"), "Remote client joined mission")

	var client_id: int = 0
	var client_player: PlayerController3D = null
	for pid: int in net.peers:
		if pid != 1:
			client_id = pid
			client_player = room.players_container.get_node_or_null(str(pid)) as PlayerController3D
			break
	_check(client_id > 1 and client_player != null, "Found remote client PlayerController3D on host")

	var deadline: int = Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		if client_player.health_component.replica_peers.has(client_id) \
				and grunt.health_component.replica_peers.has(client_id) \
				and lord.health_component.replica_peers.has(client_id):
			break
		await _frames(1)
	_check(client_player.health_component.replica_peers.has(client_id), "Client player replica registered")

	# Authoritative combat hits credited to remote client
	grunt.health_component.take_damage(25.0, client_player, "bullet")
	await _frames(4)
	grunt.health_component.take_damage(250.0, client_player, "bullet")
	await _frames(4)
	lord.health_component.take_damage(25.0, client_player, "bullet")
	await _frames(4)
	lord.health_component.apply_zat_shot(client_player)
	await _frames(4)

	# Enemy damage back onto client_player to verify directional damage arc replication
	client_player.health_component.take_damage(20.0, lord, "plasma")
	await _frames(10)
	_mark("host_events_sent")

	_check(await _marked("client_verified"), "Client verified hitmarkers & directional damage")
	if child_pid > 0:
		var exit_deadline: int = Time.get_ticks_msec() + 15000
		while OS.is_process_running(child_pid) and Time.get_ticks_msec() < exit_deadline:
			await _frames(1)
		if OS.is_process_running(child_pid):
			OS.kill(child_pid)
		child_pid = -1
	var log_path: String = output_dir.path_join("client_s71.log")
	var log_text: String = FileAccess.get_file_as_string(log_path) if FileAccess.file_exists(log_path) else ""
	_check("PASS s71 child" in log_text, "Child phase logged PASS")
	_check(not ("ERROR:" in log_text) and not ("ObjectDB" in log_text), "Zero errors in client_s71.log")
	await _cleanup_phase()


func _run_client() -> void:
	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	net.player_name = "Client Carter"
	_check(net.join_game("127.0.0.1", PORT_S71) == OK, "Client joined host on port %d" % PORT_S71)
	var room := await _await_mission()
	if room == null:
		return

	var me := room.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	me.set_physics_process(false)
	me.combat_hit_confirmed.connect(func(kind: int) -> void: _client_hits.append(kind))
	_mark("s71_client_ready")

	_check(await _marked("host_events_sent"), "Host completed hit & damage dispatch")
	var hud := room.hud as TacticalHUD
	var saw_damage_arc: bool = false
	var deadline: int = Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		if hud != null and hud.get_damage_indicator_count() >= 1:
			saw_damage_arc = true
		if _client_hits.has(HealthComponent.HIT_KIND_NORMAL) \
				and _client_hits.has(HealthComponent.HIT_KIND_KILL) \
				and _client_hits.has(HealthComponent.HIT_KIND_SHIELD_BLOCKED) \
				and _client_hits.has(HealthComponent.HIT_KIND_SHIELD_OVERLOAD) \
				and saw_damage_arc:
			break
		await _frames(1)

	_check(_client_hits.has(HealthComponent.HIT_KIND_NORMAL), "Client received HIT_KIND_NORMAL RPC (%s)" % str(_client_hits))
	_check(_client_hits.has(HealthComponent.HIT_KIND_KILL), "Client received HIT_KIND_KILL RPC (%s)" % str(_client_hits))
	_check(_client_hits.has(HealthComponent.HIT_KIND_SHIELD_BLOCKED), "Client received HIT_KIND_SHIELD_BLOCKED RPC (%s)" % str(_client_hits))
	_check(_client_hits.has(HealthComponent.HIT_KIND_SHIELD_OVERLOAD), "Client received HIT_KIND_SHIELD_OVERLOAD RPC (%s)" % str(_client_hits))
	_check(saw_damage_arc, "Client HUD shows directional damage arc from replicated enemy source")
	_mark("client_verified")
