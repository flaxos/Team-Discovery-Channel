extends SceneTree
## Two Godot processes run the production autoload, lobby start and mission host for the
## compound alert (roadmap EV-1): a listen host raises the alarm, a client joins after the first
## reinforcements arrived, the host retries, the client disables a console through the server,
## and the client sees the next runner's tell.
const MISSION := SGCNetworkManager.MISSION_GOAULD_INFILTRATION
const PORT := 19876
const Level := MissionAlert.Level
var child_pid: int = -1
var output_dir: String
var net: SGCNetworkManager
var main: MainGameCoordinator


func _init() -> void:
	call_deferred("run_test")


func frames(count: int) -> void:
	for _i: int in range(count):
		OS.delay_msec(1)
		await process_frame


func mark(label: String, text: String = "ok") -> void:
	# Another process can observe file_exists between open() and store_string(). Publish
	# only a closed, complete value; the runner marker carries data, not just a signal.
	var destination := output_dir.path_join(label)
	var staged := destination + ".pending"
	var file := FileAccess.open(staged, FileAccess.WRITE)
	assert(file != null)
	file.store_string(text)
	file.close()
	assert(DirAccess.rename_absolute(staged, destination) == OK)


func marked(label: String, timeout_ms: int = 25000) -> bool:
	var deadline: int = Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if FileAccess.file_exists(output_dir.path_join(label)):
			return true
		OS.delay_msec(5)
		await process_frame
	if not is_child():
		print(FileAccess.get_file_as_string(output_dir.path_join("client.log")))
	return false


func is_child() -> bool:
	return OS.get_cmdline_user_args().has("--alert-child")


func _finalize() -> void:
	if child_pid > 0 and OS.is_process_running(child_pid):
		OS.kill(child_pid)


## The mission world once started with this peer's operative in it; not `previous`.
func mission(previous: int = 0) -> ModularMission:
	for _i: int in range(3600):
		var room := main.current_gate_room as ModularMission
		if (
			room != null
			and room.get_instance_id() != previous
			and room.is_started
			and room.players_container.has_node(str(net.local_peer_id))
		):
			return room
		await frames(1)
	assert(false, "Mission did not start")
	return null


func place(actor: CharacterBody3D, spot: Vector3) -> void:
	actor.global_position = spot + Vector3(0, 0.05, 0)
	actor.velocity = Vector3.ZERO


func entry_of(room: ModularMission) -> Vector3:
	return room.level.marker(room.level.layout.entry_instance, room.level.layout.entry_marker)


func run_test() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	var args := OS.get_cmdline_user_args()
	var engine_args := OS.get_cmdline_args()
	var log_index: int = engine_args.find("--log-file")
	var log_dir: String = (
		engine_args[log_index + 1].get_base_dir() if log_index >= 0 else OS.get_user_data_dir()
	)
	output_dir = (
		args[args.find("--result-dir") + 1]
		if is_child()
		else log_dir.path_join("alert-" + str(OS.get_process_id()))
	)
	DirAccess.make_dir_recursive_absolute(output_dir)
	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	if is_child():
		await run_client()
	else:
		await run_host()
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	main.queue_free()
	await frames(2)
	net.disconnect_game()
	print("PASS alert client" if is_child() else "PASS two-peer mission alert: late join during an alarm, client console disable, runner tell and retry")
	quit(0)


func run_host() -> void:
	assert(net.host_game(PORT) == OK)
	assert(net.set_mission(MISSION))
	(main.current_lobby as LobbyUI)._on_start_game_pressed()
	var room := await mission()
	var me := room.players_container.get_node("1") as PlayerController3D
	me.health_component.current_health = 1000000.0
	# Seen at the checkpoint: the guards run for its console and raise the alarm.
	place(me, room.level.marker(&"checkpoint", &"patrol"))
	for _i: int in range(60 * 40):
		await frames(1)
		if room.alert.is_raised():
			break
	assert(room.alert.is_raised(), "The host raises the alarm")
	place(me, entry_of(room))
	for _i: int in range(60 * 12):
		await frames(1)
		if room.alert.reinforcements_spawned == 2:
			break
	assert(room.alert.reinforcements_spawned == 2, "First reinforcements arrived")

	var child_args: PackedStringArray = [
		"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
		"--log-file", output_dir.path_join("client.log"),
		"--script", "res://tests/test_mission_alert_multiplayer.gd",
		"--", "--alert-child", "--result-dir", output_dir
	]
	for argument in OS.get_cmdline_user_args():
		if argument == "--expect-jaffa-fallback" or argument.begins_with("--serpent-helmet="):
			child_args.append(argument)
	child_pid = OS.create_process(OS.get_executable_path(), child_args)
	assert(child_pid > 0)
	assert(await marked("late"), "The late client sees the alarm")

	var old_room := room.get_instance_id()
	assert(net.request_restart_game())
	room = await mission(old_room)
	me = room.players_container.get_node("1") as PlayerController3D
	me.health_component.current_health = 1000000.0
	assert(room.alert.alert_level == Level.CALM and room.alert.reinforcements_spawned == 0)
	assert(await marked("disabled"), "The client disables a console")
	assert(room.alert.is_disabled(0), "The server accepted the console in reach")
	assert(not room.alert.is_disabled(1), "The server refused the console out of reach")

	# The next escalation can only use the upper console; the client watches the runner.
	place(me, room.level.marker(&"checkpoint", &"patrol"))
	for _i: int in range(60 * 30):
		await frames(1)
		if room.alert.runner != null:
			break
	assert(room.alert.runner != null and room.alert.runner_console == 1)
	mark("runner", str(room.alert.runner.name))
	place(me, entry_of(room))
	assert(await marked("client_runner"), "The client sees the runner")

	# Sprint 43: Interrupt the runner (and clear the alerted checkpoint responders) before the
	# alarm sounds; both peers must confirm the alarm stayed prevented (SPOTTED, NO ALARM)
	# with zero reinforcements spawned and untimed infiltration preserved.
	for enemy in room.enemies.get_children():
		var jaffa := enemy as JaffaAI
		if jaffa != null and (jaffa == room.alert.runner or jaffa.awareness_level == JaffaPerception.Level.ALERTED):
			jaffa.health_component.take_damage(99999.0, me, "test")
	for _i: int in range(60 * 5):
		await frames(1)
		if room.alert.runner_name.is_empty():
			break
	assert(room.alert.runner_name.is_empty() and not room.alert.is_raised(), "Intercepting runner prevents alarm")
	assert(room.alert_summary() == "SPOTTED, NO ALARM", "Interrupted runner leaves debrief state SPOTTED, NO ALARM")
	assert(room.alert.reinforcements_spawned == 0, "Interrupted alarm spawns zero reinforcements")
	assert(room.events.timer_state == MissionEvents.TimerState.IDLE, "Ordinary infiltration remains untimed")
	mark("runner_stopped")
	assert(await marked("client_runner_stopped"), "The client confirmed runner interruption")
	await frames(20)
	var log_text := FileAccess.get_file_as_string(output_dir.path_join("client.log"))
	assert(not "ERROR:" in log_text and not "ObjectDB" in log_text, log_text)


func run_client() -> void:
	net.player_name = "Late Teal'c"
	net.selected_class_id = SGCNetworkManager.CLASS_CARTER_TECH
	assert(net.join_game("127.0.0.1", PORT) == OK)
	var room := await mission()
	var me := room.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	for _i: int in range(2400):
		await frames(1)
		if room.enemies.has_node("Jaffa_R0_1") and room.alert.is_raised():
			break
	await frames(30)
	# The snapshot: alarm raised, consoles dead, the arrived reinforcements, the banner.
	var alert := room.alert
	assert(alert.is_raised() and alert.spotted, "Late join receives the alarm")
	# The second group may also have arrived while a slow client was loading.
	var arrived := 0
	for enemy in room.enemies.get_children():
		if str(enemy.name).begins_with("Jaffa_R"):
			arrived += 1
	assert(arrived >= 2 and alert.reinforcements_spawned == arrived and room.enemies.has_node("Jaffa_R0_0"))
	for station in alert.consoles:
		assert(station.prompt.text == "ALARM ACTIVE" and not station.is_in_group("interactable"))
	assert(room.hud.enemies_label.text.begins_with("ALARM RAISED"), room.hud.enemies_label.text)
	for enemy in room.enemies.get_children():
		assert(not (enemy as JaffaAI).raising_alarm, "Nobody is running once the alarm is up")
	check_serpent_replicas(room)
	mark("late")

	var old_room := room.get_instance_id()
	room = await mission(old_room)
	me = room.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	alert = room.alert
	for _i: int in range(600):
		await frames(1)
		if room.enemies.get_child_count() == 6:
			break
	assert(alert.alert_level == Level.CALM and not alert.spotted and not alert.disabled.has(true))
	check_serpent_replicas(room)
	assert(alert.consoles[0].is_in_group("interactable"))
	# Out of reach (the client spawns at the gate): the server refuses.
	alert.consoles[1].interact(me)
	# In reach: the client sends its identity; the server checks reach and disables.
	place(me, alert.console_spot(0))
	for _i: int in range(60):
		await frames(10)
		if alert.is_disabled(0):
			break
		alert.consoles[0].interact(me)
	place(me, entry_of(room))
	assert(alert.is_disabled(0) and alert.consoles[0].prompt.text == "ALARM DISABLED")
	assert(not alert.consoles[0].is_in_group("interactable"))
	await frames(30)
	assert(not alert.is_disabled(1) and alert.consoles[1].prompt.text.ends_with("DISABLE ALARM"))
	mark("disabled")

	assert(await marked("runner"))
	var runner_name := FileAccess.get_file_as_string(output_dir.path_join("runner"))
	for _i: int in range(600):
		await frames(1)
		if alert.runner_name == runner_name:
			break
	var mirror := room.enemies.get_node(runner_name) as JaffaAI
	assert(alert.alert_level == Level.SEARCHING and mirror.raising_alarm)
	for enemy in room.enemies.get_children():
		assert((enemy as JaffaAI).raising_alarm == (enemy == mirror))
	await frames(2)
	assert(mirror._tell.visible and mirror._tell.text == "!!")
	assert(alert.synced_runner_console == 1 and alert.is_console_targeted(1), "Client syncs targeted alarm console index")
	assert("RUNNER TARGET" in alert.consoles[1].prompt.text and alert.consoles[1].prompt.text.ends_with("DISABLE ALARM"),
		"Targeted console prompt highlights runner target: %s" % alert.consoles[1].prompt.text)
	assert(alert.consoles[1].prompt.visibility_range_end > MissionAlarmConsole.PROMPT_RANGE,
		"Targeted console expands visibility range for muted/partner readability")
	assert(room.hud.enemies_label.text.begins_with("COMPOUND ALERTED"), room.hud.enemies_label.text)
	assert("RUNNER ->" in room.hud.enemies_label.text and "OBSERVATION" in room.hud.enemies_label.text,
		"Persistent HUD banner names runner target console for muted readability: %s" % room.hud.enemies_label.text)
	mark("client_runner")

	assert(await marked("runner_stopped"))
	for _i: int in range(60 * 5):
		await frames(1)
		if alert.runner_name.is_empty():
			break
	assert(alert.runner_name.is_empty() and not alert.is_raised(), "Client syncs interrupted runner cleanly")
	assert(not alert.is_console_targeted(1) and is_equal_approx(alert.consoles[1].prompt.visibility_range_end, MissionAlarmConsole.PROMPT_RANGE))
	assert(room.alert_summary() == "SPOTTED, NO ALARM")
	mark("client_runner_stopped")
	await frames(20)


func check_serpent_replicas(room: ModularMission) -> void:
	if "--expect-jaffa-fallback" in OS.get_cmdline_user_args():
		return
	var community_helmet := false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--serpent-helmet="):
			community_helmet = true
			break
	var fitted := 0
	var shared_helmet: Mesh
	for enemy: JaffaAI in room.enemies.get_children():
		var rig := enemy.get_node_or_null(^"SerpentRig") as Node3D
		if rig == null:
			continue
		assert(rig.is_processing() and rig.skeleton.has_node(^"SerpentHelmet"))
		assert(not enemy.body_mesh.visible and enemy.muzzle_point.position == Vector3(0, 0, -1.1))
		if community_helmet:
			var eyes := rig.skeleton.get_node(^"SerpentHelmet").find_child("eyes_lp", true, false) as MeshInstance3D
			assert(eyes != null, "A late join or retry fits the same staged helmet")
			if shared_helmet == null:
				shared_helmet = eyes.mesh
			assert(eyes.mesh == shared_helmet, "Guards share the staged helmet mesh resources")
		fitted += 1
	assert(fitted > 0, "The remote offworld scene displays a standard Serpent guard")
