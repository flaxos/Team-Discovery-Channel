extends SceneTree
## Sprint 56 2-process Listen Host + Guest verification over ENet:
## 1. Host & Guest start on Level 27 briefing route; Guest cannot authorize orders and premature dial is denied.
## 2. Host authorizes orders -> Guest immediately receives synced authorization on terminal, map wall, and HUD.
## 3. Independent prep: Guest uses Level 28 Armoury while Host dials Control Room; interrupted dial releases cleanly
##    for Guest takeover dialing.
## 4. Both deploy offworld -> complete objectives -> Host returns -> Guest goes down offworld -> DEBRIEF_READY
##    playable state -> Host files debrief at Level 27 -> synced debrief on both peers -> clean two-world retry.

const MISSION := SGCNetworkManager.MISSION_TRAVEL_INFILTRATION
const PORT := 19993
var child_pid: int = -1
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
		push_error("FAIL Sprint 56 listen: " + msg)
		if child_pid > 0 and OS.is_process_running(child_pid):
			OS.kill(child_pid)
		quit(1)


func frames(count: int) -> void:
	for _i: int in range(count):
		OS.delay_msec(1)
		await process_frame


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


func is_child() -> bool:
	return OS.get_cmdline_user_args().has("--sprint56-listen-child")


func _finalize() -> void:
	if child_pid > 0 and OS.is_process_running(child_pid):
		OS.kill(child_pid)


func worlds(previous_home: int = 0) -> void:
	for _i: int in range(2400):
		home = main.current_gate_room as GateRoom
		site = main.current_site as ModularMission
		if (
			home != null
			and home.get_instance_id() != previous_home
			and site != null
			and site.is_started
			and home.players_container.has_node(str(net.local_peer_id))
		):
			session = main.session
			return
		await frames(1)
	assert(false, "Two worlds did not launch")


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
	output_dir = args[args.find("--result-dir") + 1] if is_child() else log_dir.path_join("s56-listen-" + str(OS.get_process_id()))
	DirAccess.make_dir_recursive_absolute(output_dir)
	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	if is_child():
		await run_client()
	else:
		await run_host()
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if is_instance_valid(main):
		main.queue_free()
	await frames(3)
	net.disconnect_game()
	print("PASS sprint56 listen client" if is_child() else "PASS test_sprint56_sgc_expedition_multiplayer")
	quit(0)


func run_host() -> void:
	net.player_name = "Host O'Neill"
	net.selected_class_id = SGCNetworkManager.CLASS_ONEILL_RECON
	assert(net.host_game(PORT) == OK)
	assert(net.set_mission(MISSION))
	(main.current_lobby as LobbyUI)._on_start_game_pressed()
	await worlds()

	child_pid = OS.create_process(
		OS.get_executable_path(),
		[
			"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", output_dir.path_join("client.log"),
			"--script", "res://tests/test_sprint56_sgc_expedition_multiplayer.gd",
			"--", "--sprint56-listen-child", "--result-dir", output_dir
		]
	)
	assert(child_pid > 0)
	assert(await marked("guest_saw_pending_and_premature_denied"))

	var host_op: PlayerController3D = home.players_container.get_node("1") as PlayerController3D
	assert(host_op.global_position.y >= 5.0, "Host spawns on Level 27 briefing route")
	var terminal: SGCBriefingTerminal = home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	assert(terminal.authorize_orders(host_op))
	await frames(10)
	mark("orders_authorized")
	assert(await marked("guest_prepped_armoury"))

	# Interrupted dial handoff: host starts dialing & cancels -> guest takes over Control Room console
	var sgc_dialer: SGCDialingConsole = home.find_child("SGCDialingConsole", true, false) as SGCDialingConsole
	host_op.global_position = sgc_dialer.global_position + Vector3(0, 0, 1.0)
	sgc_dialer.start_dialing(host_op)
	assert(sgc_dialer.current_phase == DHDDialer.DialPhase.CHEVRONS)
	sgc_dialer.cancel_dialing()
	await frames(8)
	mark("host_cancelled_dial")

	for _i: int in range(600):
		await frames(1)
		if home.stargate_mesh.current_state == StargateRing.GateState.ACTIVE and home.stargate_mesh.extraction_authorized:
			break
	assert(home.stargate_mesh.current_state == StargateRing.GateState.ACTIVE)
	mark("gate_opened_by_guest")
	assert(await marked("guest_saw_gate_open"))

	home.stargate_mesh.kawoosh_duration_s = 0.08
	home.stargate_mesh._on_extraction_entered(host_op)
	for _i: int in range(300):
		await frames(1)
		if site.players_container.has_node("1"):
			break
	mark("host_traveled")
	assert(await marked("guest_traveled"))

	var client_id: int = 0
	for child: Node in site.players_container.get_children():
		var p: PlayerController3D = child as PlayerController3D
		if p != null and p.peer_id != 1:
			client_id = p.peer_id
			break
	assert(client_id > 0)
	var host_site: PlayerController3D = site.players_container.get_node("1") as PlayerController3D
	var guest_site: PlayerController3D = site.players_container.get_node(str(client_id)) as PlayerController3D
	for _w: int in range(120):
		if not host_site.is_emerging_from_wormhole:
			break
		await frames(1)
	host_site.health_component.current_health = 100000.0
	guest_site.health_component.current_health = 100000.0

	host_site.global_position = console_spot(&"generator")
	await frames(4)
	await use_console(&"generator", host_site)
	host_site.global_position = console_spot(&"cmd_command")
	await frames(4)
	await use_console(&"cmd_command", host_site)
	var extract_pos: Vector3 = site.objectives.position_of(site.objectives.current())
	host_site.global_position = extract_pos + Vector3(-0.5, 0.05, 0.0)
	mark("rally_offworld")
	check(await marked("guest_at_extract"), "Guest rallied at extraction zone")
	for _i: int in range(240):
		await frames(1)
		if site.objectives.is_complete():
			break
	check(site.objectives.is_complete(), "Offworld objectives complete (index=%d)" % site.objectives.index)

	site.stargate_mesh.kawoosh_duration_s = 0.08
	host_site.global_position = site.dialing_console.global_position + Vector3(0, 0, 1.0)
	site.dialing_console.start_dialing(host_site)
	for _g: int in range(7):
		site.dialing_console.input_glyph(site.dialing_console.chevron_sequence[site.dialing_console.current_chevron_index])
	for _b: int in range(4):
		site.dialing_console.input_glyph(site.dialing_console.gdo_sequence[site.dialing_console.gdo_index])
	for _i: int in range(120):
		await frames(1)
		if site.stargate_mesh.current_state == StargateRing.GateState.ACTIVE and site.stargate_mesh.extraction_authorized:
			break
	site.stargate_mesh._on_extraction_entered(host_site)
	for _i: int in range(120):
		await frames(1)
		if home.players_container.has_node("1"):
			break
	guest_site.health_component.current_health = 10.0
	guest_site.health_component.take_damage(500.0, null, "bullet")
	for _i: int in range(120):
		await frames(1)
		if session.expedition_phase == MissionSession.ExpeditionPhase.DEBRIEF_READY:
			break
	check(session.expedition_phase == MissionSession.ExpeditionPhase.DEBRIEF_READY and session.result == -1, "Entered DEBRIEF_READY")
	var host_returned: PlayerController3D = home.players_container.get_node("1") as PlayerController3D
	check(terminal.file_debrief(host_returned), "Host filed debrief")
	for _i: int in range(120):
		await frames(1)
		if session.result == 1:
			break
	check(session.result == 1, "Mission result became 1")
	mark("debrief_concluded")
	check(await marked("guest_saw_debrief"), "Guest saw debrief")

	var old_home: int = home.get_instance_id()
	check(net.request_restart_game(), "Restart requested")
	await worlds(old_home)
	for _i: int in range(1200):
		if home.players_container.get_child_count() >= 2:
			break
		await frames(1)
	check(session.expedition_phase == MissionSession.ExpeditionPhase.AWAITING_ORDERS and session.result == -1, "Restart reset expedition")
	mark("host_restarted")
	check(await marked("guest_restarted"), "Guest restarted")

	net.disconnect_game()
	assert(await marked("guest_done"))
	var log_text: String = FileAccess.get_file_as_string(output_dir.path_join("client.log"))
	check(not "ERROR:" in log_text and not "ObjectDB" in log_text and not "FAIL Sprint 56" in log_text, "Clean client log:\n" + log_text)


func run_client() -> void:
	net.player_name = "Guest Carter"
	net.selected_class_id = SGCNetworkManager.CLASS_CARTER_TECH
	assert(net.join_game("127.0.0.1", PORT) == OK)
	await worlds()
	await frames(15)

	var me: PlayerController3D = home.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	assert(me.global_position.y >= 5.0, "Guest starts on Level 27 briefing route")
	assert(not session.are_orders_authorized())
	assert(not session.can_authorize_orders(net.local_peer_id), "Guest cannot authorize orders")
	var sgc_dialer: SGCDialingConsole = home.find_child("SGCDialingConsole", true, false) as SGCDialingConsole
	me.global_position = sgc_dialer.global_position + Vector3(0, 0, 1.0)
	sgc_dialer.start_dialing(me)
	await frames(15)
	assert("LEVEL 27 BRIEFING" in sgc_dialer.denial_reason, "Guest saw premature dial denial: " + sgc_dialer.denial_reason)
	mark("guest_saw_pending_and_premature_denied")

	assert(await marked("orders_authorized"))
	for _i: int in range(300):
		await frames(1)
		if session.are_orders_authorized():
			break
	assert(session.are_orders_authorized(), "Guest synced orders_authorized")
	var wall_lbl: Label3D = home.find_child("MapWallLabel", true, false) as Label3D
	assert(wall_lbl != null and "AUTHORIZED" in wall_lbl.text, "Guest sees Map Wall updated: " + (wall_lbl.text if wall_lbl != null else ""))

	# Guest kits up in Level 28 Armoury independently
	var crate: ArmoryResupplyStation = home.get_node("Level28Complex/ArmorySector/AmmoCrate1") as ArmoryResupplyStation
	me.global_position = crate.global_position + Vector3(1.5, 0.0, 0.0)
	await frames(8)
	crate.interact(me)
	for _i: int in range(120):
		await frames(1)
		if session.armoury_readiness.has(net.local_peer_id):
			break
	check(session.armoury_readiness.has(net.local_peer_id), "Guest Armoury check synced")
	mark("guest_prepped_armoury")

	check(await marked("host_cancelled_dial"), "Host cancelled dial marker")
	me.global_position = sgc_dialer.global_position + Vector3(0, 0, 1.0)
	await frames(8)
	sgc_dialer.start_dialing(me)
	for _i: int in range(200):
		await frames(1)
		if sgc_dialer.current_phase == DHDDialer.DialPhase.CHEVRONS:
			break
	check(sgc_dialer.current_phase == DHDDialer.DialPhase.CHEVRONS, "Guest starts dialing cleanly after host cancel")
	for _g: int in range(7):
		sgc_dialer.input_glyph(sgc_dialer.chevron_sequence[sgc_dialer.current_chevron_index])
		await frames(4)
	assert(await marked("gate_opened_by_guest"))
	mark("guest_saw_gate_open")

	check(await marked("host_traveled"), "Host traveled marker")
	me.global_position = home.stargate_mesh.to_global(Vector3(0.0, -1.5, 0.0))
	for _i: int in range(600):
		await frames(1)
		if session.presented == site and site.players_container.has_node(str(net.local_peer_id)):
			break
	check(session.presented == site, "Guest arrived on offworld site")
	var me_site: PlayerController3D = site.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	for _w: int in range(120):
		if not me_site.is_emerging_from_wormhole:
			break
		await frames(1)
	mark("guest_traveled")

	check(await marked("rally_offworld"), "Rally offworld marker")
	for _i: int in range(240):
		if site.objectives.index >= 2:
			break
		await frames(1)
	me_site.global_position = site.objectives.position_of(site.objectives.current()) + Vector3(0.5, 0.05, 0.0)
	await frames(12)
	mark("guest_at_extract")

	check(await marked("debrief_concluded"), "Debrief concluded marker")
	for _i: int in range(600):
		await frames(1)
		if home.hud.is_mission_ended and session.presented == home:
			break
	check(home.hud.is_mission_ended and home.hud.debrief_title.text == "EXTRACTION SUCCESSFUL", "Guest sees Extraction Successful")
	check("EVIDENCE:" in home.hud.debrief_subtitle.text, "Guest sees evidence in subtitle: " + home.hud.debrief_subtitle.text)
	mark("guest_saw_debrief")

	var old_home: int = home.get_instance_id()
	assert(await marked("host_restarted"))
	await worlds(old_home)
	assert(home.mission_result == -1 and session.expedition_phase == MissionSession.ExpeditionPhase.AWAITING_ORDERS)
	mark("guest_restarted")

	net.disconnect_game()
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	mark("guest_done")
