extends SceneTree
## Two-process ENet Sprint 59 Qualification multiplayer verification (host + guest, port 19996):
## 1. Host authorizes Level 27 orders & dials SGC gate while Guest independently checks Armoury & stance drill
##    (confirming companion actions do NOT complete or lock out Guest's local coach/recap).
## 2. Both cross to P2X-119, observe synced junction & sabotage discovery triggers, and read [TAB] recap.
## 3. Guest dials P2X-119 DHD -> intentional wrong GDO IDC beat -> recoverable retry -> clean return to SGC debrief.
## 4. Verify practice qualification leaves CampaignManager career records untouched on host.

const PORT := 19996
var child_pid: int = -1
var output_dir: String
var net: SGCNetworkManager
var cm: SGCCampaignManager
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
		await physics_frame


func check(cond: bool, msg: String = "Assertion failed") -> void:
	_checks += 1
	if not cond:
		push_error("SPRINT59 MP FAIL (child=%s) [%d]: %s" % [is_child(), _checks, msg])
		if child_pid > 0 and OS.is_process_running(child_pid):
			OS.kill(child_pid)
		quit(1)
		assert(false, msg)


func is_child() -> bool:
	return OS.get_cmdline_user_args().has("--sprint59-mp-child")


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


func _await_worlds() -> void:
	var deadline: int = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		home = main.current_gate_room as GateRoom
		site = main.current_site as ModularMission
		session = main.session
		if (
			home != null
			and site != null
			and site.is_started
			and home.players_container.has_node(str(net.local_peer_id))
		):
			return
		await _frames(1)
	check(false, "Worlds failed to start")


func _spawn_child_process() -> void:
	child_pid = OS.create_process(
		OS.get_executable_path(),
		[
			"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", output_dir.path_join("client.log"),
			"--script", "res://tests/test_sprint59_qualification_multiplayer.gd",
			"--", "--sprint59-mp-child", "--result-dir", output_dir,
		]
	)
	check(child_pid > 0, "Spawned guest process")


func _wait_peer_count(target: int) -> void:
	var deadline: int = Time.get_ticks_msec() + 30000
	while home.players_container.get_child_count() < target and Time.get_ticks_msec() < deadline:
		await _frames(1)
	check(home.players_container.get_child_count() == target, "Expected %d peers in SGC (got %d)" % [target, home.players_container.get_child_count()])


func _run_host() -> void:
	cm.reset_campaign()
	cm.career_records = {"total_completions": 1, "best_rating": "B"}
	var records_before: String = JSON.stringify(cm.get_career_records())

	net.player_name = "Host O'Neill"
	net.selected_class_id = SGCNetworkManager.CLASS_ONEILL_RECON
	check(net.set_mission(SGCNetworkManager.MISSION_QUALIFICATION_SURVEY))
	check(net.host_game(PORT) == OK)
	net.request_start_game()
	await _await_worlds()
	_spawn_child_process()
	await _wait_peer_count(2)
	check(await marked("p1_guest_joined"))

	# Host completes armoury + orders + dials Control Room concurrently while Guest checks Armoury & drills
	var host_op := home.players_container.get_node("1") as PlayerController3D
	host_op.health_component.current_health = 100000.0
	var term := home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	check(term != null and term.authorize_orders(host_op), "Host authorized orders at Level 27")
	await _frames(3)
	mark("p1_orders_auth")
	check(await marked("p1_guest_drilled"))

	var guest_id: int = 0
	for child: Node in home.players_container.get_children():
		var p: PlayerController3D = child as PlayerController3D
		if p != null and p.peer_id != 1:
			guest_id = p.peer_id
			break
	check(guest_id > 1, "Found connected guest peer in SGC: %d" % guest_id)

	home.stargate_mesh.kawoosh_duration_s = 0.08
	home.dhd_console.chevron_encode_duration_s = 0.0
	host_op.global_position = home.dhd_console.global_position + Vector3(0.0, 0.0, 1.0)
	host_op.velocity = Vector3.ZERO
	home.dhd_console.start_dialing(host_op)
	for _c: int in range(7):
		home.dhd_console.input_glyph(home.dhd_console.chevron_sequence[home.dhd_console.current_chevron_index])
	await _frames(4)
	check(home.stargate_mesh.current_state in [StargateRing.GateState.KAWOOSH, StargateRing.GateState.ACTIVE])
	await session.travel_player(host_op, home)
	await _frames(6)
	var guest_home_srv := home.players_container.get_node(str(guest_id)) as PlayerController3D
	await session.travel_player(guest_home_srv, home)
	await _frames(6)
	check(site.players_container.has_node(str(guest_id)), "Server transferred Guest through SGC gate to P2X-119")

	var host_site := site.players_container.get_node("1") as PlayerController3D
	host_site.health_component.current_health = 100000.0
	var emerge_h: int = Time.get_ticks_msec() + 5000
	while host_site.is_emerging_from_wormhole and Time.get_ticks_msec() < emerge_h:
		await _frames(1)

	mark("p1_host_offworld")
	check(await marked("p1_guest_offworld"))

	# Move to junction -> syncs route notice; Guest handles relay -> host assists at gate
	host_site.global_position = site.level.marker(&"entry_junction", &"entry")
	await _frames(8)
	check("junction_route_cue" in site.events.fired, "Host observed junction_route_cue")
	mark("p1_junction_reached")
	check(await marked("p1_guest_relay_done"))
	check(site.objectives.index == 1 and "sabotage_discovery_cue" in site.events.fired, "Relay discovery synced on Host")
	# Rally Host to Stargate DHD zone so full offworld squad completes the extract rally before Guest dials
	host_site.global_position = site.dialing_console.global_position + Vector3(1.5, 0.0, 1.0)
	host_site.velocity = Vector3.ZERO
	await _frames(6)
	mark("p1_host_at_dhd")

	# Guest performs Earth DHD dial + recoverable GDO IDC wrong beat retry + open Earth gate
	check(await marked("p1_guest_dhd_open"))
	await _frames(4)
	check(site.dialing_console.gdo_error_count == 1 and site.stargate_mesh.extraction_authorized, "Host synced Guest's recoverable IDC retry & open gate")

	# Both cross home via server transfer
	await session.travel_player(host_site, site)
	await _frames(6)
	var guest_site_srv := site.players_container.get_node(str(guest_id)) as PlayerController3D
	await session.travel_player(guest_site_srv, site)
	await _frames(6)
	check(home.players_container.has_node(str(guest_id)), "Server returned Guest from P2X-119 to SGC")
	mark("p1_host_returned")
	check(await marked("p1_guest_returned"))
	await _frames(4)
	check(session.expedition_phase == MissionSession.ExpeditionPhase.DEBRIEF_READY, "Both returned to SGC DEBRIEF_READY")
	check(term.file_debrief(home.players_container.get_node("1") as PlayerController3D), "Host filed debrief")
	await _frames(4)
	check(JSON.stringify(cm.get_career_records()) == records_before, "MP Qualification left career records untouched")
	mark("p1_debrief_done")
	check(await marked("p1_guest_done"))

	var wait_end: int = Time.get_ticks_msec() + 15000
	while OS.is_process_running(child_pid) and Time.get_ticks_msec() < wait_end:
		await _frames(1)
	child_pid = -1
	var client_log := FileAccess.get_file_as_string(output_dir.path_join("client.log"))
	check("PASS Sprint 59 MP client" in client_log, "Guest completed cleanly:\n" + client_log)
	check(not ("ERROR:" in client_log) and not ("ObjectDB" in client_log), "Zero client log errors:\n" + client_log)


func _run_client() -> void:
	net.player_name = "Guest Carter"
	net.selected_class_id = SGCNetworkManager.CLASS_CARTER_TECH
	net.join_game("127.0.0.1", PORT)
	await _await_worlds()
	var g_id: int = net.local_peer_id
	await _frames(4)
	mark("p1_guest_joined")
	check(await marked("p1_orders_auth"))

	# Even though Host already authorized orders, Guest's local coach still tracks Guest's OWN safe drill & Armoury check!
	var g_home := home.players_container.get_node(str(g_id)) as PlayerController3D
	g_home.health_component.current_health = 100000.0
	var g_state0: Dictionary = home.hud.get_qualification_state()
	check(not bool(g_state0["drill_armoury"]), "Companion authorization did NOT auto-complete Guest's Armoury drill")

	g_home.is_crouch_toggled = true
	Input.action_press("aim")
	await _frames(12)
	var arm := home.get_node_or_null("Level28Complex/ArmorySector/AmmoCrate1") as ArmoryResupplyStation
	if arm == null:
		for c: Node in home.find_children("*", "Node3D", true, false):
			if c.has_method(&"_perform_ammo_resupply"):
				arm = c as ArmoryResupplyStation
				break
	check(arm != null, "Guest finds Armoury station")
	g_home.global_position = (arm as Node3D).global_position + Vector3(1.5, 0.0, 0.0)
	g_home.velocity = Vector3.ZERO
	await _frames(15)
	for _i: int in range(180):
		if _i % 10 == 0:
			arm.interact(g_home)
		await _frames(1)
		if bool(home.hud.get_qualification_state().get("drill_armoury", false)):
			break
	var g_state1: Dictionary = home.hud.get_qualification_state()
	check(bool(g_state1["drill_crouch"]) and bool(g_state1["drill_ads"]) and bool(g_state1["drill_armoury"]), "Guest completed own drill cleanly: " + str(g_state1))
	Input.action_release("aim")
	g_home.is_crouch_toggled = false
	mark("p1_guest_drilled")

	check(await marked("p1_host_offworld"))
	var site_dl: int = Time.get_ticks_msec() + 15000
	while not site.players_container.has_node(str(g_id)) and Time.get_ticks_msec() < site_dl:
		await _frames(1)
	check(site.players_container.has_node(str(g_id)), "Guest crossed into P2X-119")
	var g_site := site.players_container.get_node(str(g_id)) as PlayerController3D
	g_site.health_component.current_health = 100000.0
	var emerge_g: int = Time.get_ticks_msec() + 5000
	while g_site.is_emerging_from_wormhole and Time.get_ticks_msec() < emerge_g:
		await _frames(1)
	mark("p1_guest_offworld")

	check(await marked("p1_junction_reached"))
	site.hud.toggle_brief_recap(1)
	check("PRACTICE MODE" in site.hud.brief_recap_label.text, "Guest sees Qualification [TAB] recap offworld")
	site.hud.toggle_brief_recap(0)

	# Guest recovers relay telemetry
	var console_node := site.level.get_node("relay_room").find_child("MissionInteract", true, false) as MissionInteractable
	var before_idx: int = site.objectives.index
	for _t: int in range(30):
		g_site.global_position = console_node.global_position + Vector3(0.0, 0.0, 0.9)
		g_site.velocity = Vector3.ZERO
		await _frames(4)
		console_node.interact(g_site)
		await _frames(3)
		if site.objectives.index > before_idx:
			break
	check(site.objectives.index == 1, "Guest recovered relay telemetry")
	mark("p1_guest_relay_done")

	# Guest dials Earth DHD & executes recoverable GDO IDC wrong beat retry after full squad rallies
	check(await marked("p1_host_at_dhd"))
	await _frames(4)
	site.stargate_mesh.kawoosh_duration_s = 0.08
	g_site.global_position = site.dialing_console.global_position + Vector3(0.0, 0.0, 1.0)
	g_site.velocity = Vector3.ZERO
	await _frames(15)
	var d_dl: int = Time.get_ticks_msec() + 10000
	var dial_tries: int = 0
	while site.dialing_console.current_phase != DHDDialer.DialPhase.CHEVRONS and Time.get_ticks_msec() < d_dl:
		if dial_tries % 10 == 0:
			site.dialing_console.start_dialing(g_site)
		dial_tries += 1
		await _frames(1)
	check(site.dialing_console.current_phase == DHDDialer.DialPhase.CHEVRONS)
	for _c: int in range(7):
		var c_idx: int = site.dialing_console.current_chevron_index
		site.dialing_console.input_glyph(site.dialing_console.chevron_sequence[c_idx])
		var c_dl: int = Time.get_ticks_msec() + 4000
		while site.dialing_console.current_chevron_index == c_idx and site.dialing_console.current_phase == DHDDialer.DialPhase.CHEVRONS and Time.get_ticks_msec() < c_dl:
			await _frames(1)
	var g_dl: int = Time.get_ticks_msec() + 8000
	while site.dialing_console.current_phase != DHDDialer.DialPhase.GDO_AUTH and Time.get_ticks_msec() < g_dl:
		await _frames(1)

	# Wrong IDC beat first -> verify chevrons stay locked + error message synced
	var wrong: String = "DOWN" if site.dialing_console.gdo_sequence[0] != "DOWN" else "UP"
	site.dialing_console.input_glyph(wrong)
	var e_dl: int = Time.get_ticks_msec() + 4000
	while site.dialing_console.gdo_error_count < 1 and Time.get_ticks_msec() < e_dl:
		await _frames(1)
	check(site.dialing_console.current_phase == DHDDialer.DialPhase.GDO_AUTH and site.dialing_console.gdo_index == 0 and site.dialing_console.gdo_error_count == 1, "Guest IDC mismatch reset 0/4 with 7 chevrons intact")
	for _b: int in range(4):
		var b_idx: int = site.dialing_console.gdo_index
		site.dialing_console.input_glyph(site.dialing_console.gdo_sequence[b_idx])
		var b_dl: int = Time.get_ticks_msec() + 4000
		while site.dialing_console.gdo_index == b_idx and site.dialing_console.current_phase == DHDDialer.DialPhase.GDO_AUTH and Time.get_ticks_msec() < b_dl:
			await _frames(1)
	var o_dl: int = Time.get_ticks_msec() + 8000
	while site.dialing_console.current_phase != DHDDialer.DialPhase.COMPLETE and Time.get_ticks_msec() < o_dl:
		await _frames(1)
	check(site.dialing_console.current_phase == DHDDialer.DialPhase.COMPLETE, "Guest opened Earth wormhole after IDC recovery")
	mark("p1_guest_dhd_open")

	check(await marked("p1_host_returned"))
	var back_dl: int = Time.get_ticks_msec() + 15000
	while not home.players_container.has_node(str(g_id)) and Time.get_ticks_msec() < back_dl:
		await _frames(1)
	mark("p1_guest_returned")

	check(await marked("p1_debrief_done"))
	await _frames(4)
	check(home.mission_result == 1 and bool(home.hud.is_mission_ended), "Guest saw Qualification SGC Victory Debrief")
	mark("p1_guest_done")


func run() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	cm = root.get_node_or_null("CampaignManager") as SGCCampaignManager
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(2)

	var args: PackedStringArray = OS.get_cmdline_user_args()
	for idx: int in range(args.size() - 1):
		if args[idx] == "--result-dir":
			output_dir = args[idx + 1]
	if is_child():
		await _run_client()
		net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		main.queue_free()
		main = null
		await _frames(4)
		net.disconnect_game(true)
		print("PASS Sprint 59 MP client (%d checks)" % _checks)
		quit(0)
		return

	output_dir = ProjectSettings.globalize_path("res://../build/sprint59/mp_tmp")
	DirAccess.make_dir_recursive_absolute(output_dir)
	for entry: String in DirAccess.get_files_at(output_dir):
		DirAccess.remove_absolute(output_dir.path_join(entry))
	await _run_host()
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	main.queue_free()
	main = null
	await _frames(4)
	net.disconnect_game(true)
	print("PASS Sprint 59 MP host (%d checks)" % _checks)
	quit(0)
