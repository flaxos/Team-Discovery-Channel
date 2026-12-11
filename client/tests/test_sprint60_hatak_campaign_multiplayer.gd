extends SceneTree
## Sprint 60 2-Player Multiplayer Verification (port 19997):
## Verifies across all 3 stages of Operation Ha'tak Strike:
## 1) Client offworld exploration triggers Stage 1 optional Armoury discovery & syncs to both peers.
## 2) Host Stage 2 compact recap confirmation + optional payoff sync to Client HUD & Terminal.
## 3) Stage 2 ramp schematics optional discovery & Stage 3 with 1 operative lost syncs
##    identical Finale Episode Debrief (threat resolution, 3 discoveries, 2 optional payoffs, 1 loss).

const PORT := 19997
const CAMPAIGN_MISSION := SGCNetworkManager.MISSION_CAMPAIGN_OPERATION
const TEST_SEED := 60997
const TEST_MODIFIERS := ["rapid_response"]

var child_pid: int = -1
var output_dir: String = ""
var net: SGCNetworkManager
var campaign_mgr: SGCCampaignManager
var main: MainGameCoordinator


func _init() -> void:
	call_deferred("run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		OS.delay_msec(4)
		await physics_frame


func _role() -> String:
	var args := OS.get_cmdline_user_args()
	var idx := args.find("--role")
	return args[idx + 1] if idx >= 0 and idx + 1 < args.size() else "host"


func _mark(label: String, text: String = "ok") -> void:
	var dst := output_dir.path_join(label)
	var tmp := dst + ".pending"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	assert(f != null)
	f.store_string(text)
	f.close()
	assert(DirAccess.rename_absolute(tmp, dst) == OK)


func _marked(label: String, timeout_ms: int = 45000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if FileAccess.file_exists(output_dir.path_join(label)):
			return true
		await _frames(1)
	if _role() == "host" and FileAccess.file_exists(output_dir.path_join("client.log")):
		print("=== client.log ===\n%s" % FileAccess.get_file_as_string(output_dir.path_join("client.log")))
	return false


func _spawn_client() -> int:
	return OS.create_process(
		OS.get_executable_path(),
		[
			"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", output_dir.path_join("client.log"),
			"--script", "res://tests/test_sprint60_hatak_campaign_multiplayer.gd",
			"--", "--role", "client", "--result-dir", output_dir
		]
	)


func _wait_worlds(expected_home_players: int = -1, previous_home_id: int = 0) -> Array:
	var deadline := Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < deadline:
		if is_instance_valid(main):
			var home := main.current_gate_room as GateRoom
			var site := main.current_site as ModularMission
			var has_local := home != null and home.players_container.has_node(str(net.local_peer_id))
			var count_ok := expected_home_players < 0 or (home != null and home.players_container.get_child_count() == expected_home_players)
			if home != null and site != null and home.get_instance_id() != previous_home_id and site.is_started and has_local and count_ok:
				return [home, site]
		await _frames(1)
	assert(false, "Timed out waiting for MP two-world campaign stage")
	return []


func _wait_player_in_world(world: Node, peer_id: int, timeout_ms: int = 20000) -> PlayerController3D:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		var pc := world.get(&"players_container") as Node
		if pc != null:
			var p := pc.get_node_or_null(str(peer_id)) as PlayerController3D
			if p != null:
				return p
		await _frames(1)
	assert(false, "Timed out waiting for peer %d in world %s" % [peer_id, str(world.name)])
	return null


func _move_local_into_room(site: ModularMission, player: PlayerController3D, room_id: StringName) -> void:
	var emerge_dl: int = Time.get_ticks_msec() + 5000
	while player.is_emerging_from_wormhole and Time.get_ticks_msec() < emerge_dl:
		await _frames(1)
	var mod := site.level.get_node_or_null(str(room_id)) as Node3D
	var item := site.level.layout.instance(room_id)
	assert(mod != null and item != null and item.module != null)
	var occ: AABB = item.module.occupied
	var center: Vector3 = occ.get_center()
	var local_spot := Vector3(center.x, occ.position.y + 0.35, center.z)
	var target_world: Vector3 = mod.to_global(local_spot)
	for _k: int in range(18):
		player.global_position = target_world
		player.velocity = Vector3.ZERO
		await _frames(1)


func _deploy_all_standing_to_site(home: GateRoom, site: ModularMission, peer_ids: Array[int]) -> void:
	var dialer: SGCDialingConsole = home.dialing_console as SGCDialingConsole
	assert(dialer != null)
	var leader := home.players_container.get_node_or_null("1") as PlayerController3D
	assert(leader != null)
	leader.global_position = dialer.global_position + Vector3(0.0, 0.0, 0.9)
	leader.velocity = Vector3.ZERO
	await _frames(3)
	dialer.start_dialing(leader)
	await _frames(2)
	for g: String in dialer.chevron_sequence.duplicate():
		assert(dialer.input_glyph(g))
	await _frames(3)
	var cur_site: ModularMission = main.current_site as ModularMission
	for pid: int in peer_ids:
		var p := home.players_container.get_node_or_null(str(pid)) as PlayerController3D
		if p != null:
			await main.session.travel_player(p, home)
			await _frames(6)
	# Ensure every server-side wormhole emergence lerp (0.42 s) completes before client room-move markers fire.
	if cur_site != null:
		var emerge_dl: int = Time.get_ticks_msec() + 5000
		for pid: int in peer_ids:
			var arrived_p := cur_site.players_container.get_node_or_null(str(pid)) as PlayerController3D
			while arrived_p != null and arrived_p.is_emerging_from_wormhole and Time.get_ticks_msec() < emerge_dl:
				await _frames(1)


func _complete_objectives_and_dial_home(site: ModularMission, home: GateRoom, peer_ids: Array[int]) -> void:
	var safety: int = 0
	while not site.objectives.is_complete() and safety < 24:
		safety += 1
		var obj: MissionObjective = site.objectives.current()
		assert(obj != null)
		var spot: Vector3 = site.objectives.position_of(obj)
		var lead_p: PlayerController3D = null
		for pid: int in peer_ids:
			var p := site.players_container.get_node_or_null(str(pid)) as PlayerController3D
			if p != null and p.health_component != null and not p.health_component.is_dead and not p.health_component.is_downed:
				p.global_position = spot
				p.velocity = Vector3.ZERO
				if lead_p == null:
					lead_p = p
		assert(lead_p != null)
		await _frames(5)
		if obj.kind == "interact":
			var att := site.objectives._attachment_node(obj)
			var station := att.get_node_or_null("MissionInteract") as MissionInteractable if att != null else null
			assert(station != null)
			station.interact(lead_p)
			await _frames(4)
		else:
			await _frames(5)
	assert(site.objectives.is_complete(), "MP site objectives failed to complete")

	var off_dhd := site.dialing_console as DHDDialer
	assert(off_dhd != null)
	var host_p := site.players_container.get_node_or_null("1") as PlayerController3D
	assert(host_p != null)
	host_p.global_position = off_dhd.global_position + Vector3(0.0, 0.0, 1.2)
	host_p.velocity = Vector3.ZERO
	await _frames(3)
	off_dhd.start_dialing(host_p)
	await _frames(2)
	for g: String in off_dhd.chevron_sequence.duplicate():
		assert(off_dhd.input_glyph(g))
	await _frames(2)
	if off_dhd.require_gdo_auth:
		for b: String in off_dhd.gdo_sequence.duplicate():
			assert(off_dhd.input_glyph(b))
		await _frames(2)
	for pid: int in peer_ids:
		var p := site.players_container.get_node_or_null(str(pid)) as PlayerController3D
		if p != null and p.health_component != null and not p.health_component.is_dead and not p.health_component.is_downed:
			await main.session.travel_player(p, site)
			await _frames(6)


func _finalize() -> void:
	if child_pid > 0 and OS.is_process_running(child_pid):
		OS.kill(child_pid)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var engine_args := OS.get_cmdline_args()
	var log_idx := engine_args.find("--log-file")
	var log_dir := engine_args[log_idx + 1].get_base_dir() if log_idx >= 0 else OS.get_user_data_dir()
	var r := _role()
	net = root.get_node("NetworkManager") as SGCNetworkManager
	campaign_mgr = root.get_node("CampaignManager") as SGCCampaignManager
	output_dir = args[args.find("--result-dir") + 1] if r != "host" else log_dir.path_join("s60-mp-" + str(OS.get_process_id()))
	DirAccess.make_dir_recursive_absolute(output_dir)

	if r == "host":
		await _run_host()
	else:
		await _run_client()

	_finalize()
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if is_instance_valid(main):
		main.queue_free()
	await _frames(3)
	if r == "host":
		campaign_mgr.reset_campaign()
		campaign_mgr.clear_records()
	net.disconnect_game(true)
	print("PASS: test_sprint60_hatak_campaign_multiplayer %s" % r)
	await preload("res://tests/support/finish.gd").success(self)


func _run_host() -> void:
	campaign_mgr.reset_campaign()
	campaign_mgr.clear_records()
	net.player_name = "Host O'Neill"
	net.selected_class_id = SGCNetworkManager.CLASS_SG3_HEAVY
	assert(net.set_mission(CAMPAIGN_MISSION))
	assert(net.set_mission_difficulty(SGCNetworkManager.DIFFICULTY_MEDIUM))
	assert(net.set_run_variation(TEST_SEED, TEST_MODIFIERS))
	campaign_mgr.start_campaign(null, SGCNetworkManager.DIFFICULTY_MEDIUM, TEST_SEED, TEST_MODIFIERS)
	assert(net.host_game(PORT) == OK)

	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	net.request_start_game()

	var w0 := await _wait_worlds(1)
	var home0: GateRoom = w0[0] as GateRoom
	var site0: ModularMission = w0[1] as ModularMission
	child_pid = _spawn_client()
	assert(child_pid > 0)

	# Wait for client to join SGC home0
	var deadline := Time.get_ticks_msec() + 20000
	var client_id: int = -1
	while client_id <= 1 and Time.get_ticks_msec() < deadline:
		for pid: int in net.peers.keys():
			if pid != 1 and home0.players_container.has_node(str(pid)):
				client_id = pid
				break
		await _frames(2)
	assert(client_id > 1, "Client operative did not spawn at SGC")

	_mark("host_s1_ready", str(client_id))
	assert(await _marked("client_s1_ready"))

	# Deploy both peers to Stage 1 site0
	await _deploy_all_standing_to_site(home0, site0, [1, client_id])
	_mark("s1_deployed")

	# Client enters Armoury offworld -> Server fires optional discovery & syncs to both peers
	var opt_deadline := Time.get_ticks_msec() + 15000
	while not campaign_mgr.has_discovered_fact("opt_outpost_armoury_ledger") and Time.get_ticks_msec() < opt_deadline:
		await _frames(2)
	assert(campaign_mgr.has_discovered_fact("opt_outpost_armoury_ledger"), "Client entering Armoury must sync Stage 1 optional fact to host")
	assert(await _marked("client_s1_opt_ok"))

	await _complete_objectives_and_dial_home(site0, home0, [1, client_id])
	await _frames(6)
	assert(main.session.result == 1, "MP Stage 1 must finish in victory")
	assert(await _marked("client_s1_victory_ok"))

	# Advance to Stage 2
	var old_home_id: int = home0.get_instance_id()
	home0.hud._on_return_pressed()
	var w1 := await _wait_worlds(2, old_home_id)
	var home1: GateRoom = w1[0] as GateRoom
	var site1: ModularMission = w1[1] as ModularMission
	assert(campaign_mgr.current_stage_index == 1)

	# Host confirms Stage 2 compact recap -> syncs to Client
	assert(main.session.request_confirm_compact_recap(1))
	await _frames(8)
	var term1 := home1.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	assert(term1 != null and "RECAP: CONFIRMED" in term1.screen_label.text and "OPTIONAL PAYOFF:" in term1.screen_label.text)
	_mark("s2_recap_confirmed")
	assert(await _marked("client_s2_recap_ok"))

	await _deploy_all_standing_to_site(home1, site1, [1, client_id])
	_mark("s2_deployed")
	var s2_opt_deadline := Time.get_ticks_msec() + 15000
	while not campaign_mgr.has_discovered_fact("opt_hatak_ramp_schematics") and Time.get_ticks_msec() < s2_opt_deadline:
		await _frames(2)
	assert(campaign_mgr.has_discovered_fact("opt_hatak_ramp_schematics"), "Stage 2 ramp schematics discovery must record in MP")
	assert(await _marked("client_s2_opt_ok"))

	await _complete_objectives_and_dial_home(site1, home1, [1, client_id])
	await _frames(6)
	assert(main.session.result == 1)

	# Advance to Stage 3
	old_home_id = home1.get_instance_id()
	home1.hud._on_return_pressed()
	var w2 := await _wait_worlds(2, old_home_id)
	var home2: GateRoom = w2[0] as GateRoom
	var site2: ModularMission = w2[1] as ModularMission
	assert(campaign_mgr.current_stage_index == 2)
	await _deploy_all_standing_to_site(home2, site2, [1, client_id])

	# Guest operative is killed offworld -> Host completes Stage 3 and extracts with 1 loss
	var guest_off := site2.players_container.get_node_or_null(str(client_id)) as PlayerController3D
	assert(guest_off != null)
	guest_off.health_component.current_health = 0.0
	guest_off.health_component.is_downed = true
	guest_off.health_component.is_dead = true
	await _frames(4)

	await _complete_objectives_and_dial_home(site2, home2, [1])
	await _frames(8)
	assert(main.session.result == 1 and campaign_mgr.campaign_completed)
	var finale: Dictionary = main.session.last_debrief
	var ep: Dictionary = finale.get("episode_debrief", {}) as Dictionary
	assert(int(ep.get("total_losses", 0)) == 1, "MP finale must log 1 operative loss")
	assert((ep.get("stage_discoveries", []) as Array).size() == 3)
	assert((ep.get("optional_payoffs", []) as Array).size() == 2)
	assert(not str(ep.get("threat_resolution", "")).is_empty())
	assert("THREAT RESOLUTION:" in home2.hud.stat_status.text)

	_mark("host_finale_ready", JSON.stringify({
		"subtitle": str(finale.get("subtitle", "")),
		"total_losses": int(ep.get("total_losses", -1)),
		"opt_count": (ep.get("optional_payoffs", []) as Array).size()
	}))
	assert(await _marked("client_done"))


func _run_client() -> void:
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	net.player_name = "Guest Carter"
	net.selected_class_id = SGCNetworkManager.CLASS_CARTER_TECH
	assert(net.join_game("127.0.0.1", PORT) == OK)

	assert(await _marked("host_s1_ready"))
	var my_id: int = FileAccess.get_file_as_string(output_dir.path_join("host_s1_ready")).to_int()
	assert(my_id == net.local_peer_id)
	var w0 := await _wait_worlds()
	var home0: GateRoom = w0[0] as GateRoom
	var site0: ModularMission = w0[1] as ModularMission
	_mark("client_s1_ready")

	assert(await _marked("s1_deployed"))
	var off_c0 := await _wait_player_in_world(site0, my_id)
	await _move_local_into_room(site0, off_c0, &"armoury")
	var opt_deadline := Time.get_ticks_msec() + 15000
	while not campaign_mgr.has_discovered_fact("opt_outpost_armoury_ledger") and Time.get_ticks_msec() < opt_deadline:
		await _frames(2)
	assert(campaign_mgr.has_discovered_fact("opt_outpost_armoury_ledger"), "Client must sync Stage 1 optional Armoury fact")
	_mark("client_s1_opt_ok")

	var v_deadline := Time.get_ticks_msec() + 20000
	while main.session.result != 1 and Time.get_ticks_msec() < v_deadline:
		await _frames(2)
	assert(main.session.result == 1)
	_mark("client_s1_victory_ok")

	var old_home_id: int = home0.get_instance_id()
	var w1 := await _wait_worlds(-1, old_home_id)
	var home1: GateRoom = w1[0] as GateRoom
	var site1: ModularMission = w1[1] as ModularMission
	assert(await _marked("s2_recap_confirmed"))
	var sync_deadline := Time.get_ticks_msec() + 10000
	while not campaign_mgr.compact_recap_confirmed and Time.get_ticks_msec() < sync_deadline:
		await _frames(2)
	assert(campaign_mgr.compact_recap_confirmed, "Client must sync compact_recap_confirmed")
	var term1 := home1.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	assert(term1 != null and "RECAP: CONFIRMED" in term1.screen_label.text)
	_mark("client_s2_recap_ok")

	assert(await _marked("s2_deployed"))
	var off_c1 := await _wait_player_in_world(site1, my_id)
	await _move_local_into_room(site1, off_c1, &"ramp")
	var s2_opt_deadline := Time.get_ticks_msec() + 15000
	while not campaign_mgr.has_discovered_fact("opt_hatak_ramp_schematics") and Time.get_ticks_msec() < s2_opt_deadline:
		await _frames(2)
	assert(campaign_mgr.has_discovered_fact("opt_hatak_ramp_schematics"), "Client must sync Stage 2 optional ramp schematics")
	_mark("client_s2_opt_ok")

	old_home_id = home1.get_instance_id()
	var w2 := await _wait_worlds(-1, old_home_id)
	var home2: GateRoom = w2[0] as GateRoom
	assert(await _marked("host_finale_ready"))
	var f_deadline := Time.get_ticks_msec() + 15000
	while main.session.result != 1 and Time.get_ticks_msec() < f_deadline:
		await _frames(2)
	assert(main.session.result == 1 and campaign_mgr.campaign_completed)
	var payload: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(output_dir.path_join("host_finale_ready"))) as Dictionary
	var client_ep: Dictionary = main.session.last_debrief.get("episode_debrief", {}) as Dictionary
	assert(int(client_ep.get("total_losses", -1)) == int(payload.get("total_losses", -2)))
	assert((client_ep.get("optional_payoffs", []) as Array).size() == int(payload.get("opt_count", -1)))
	assert(home2.hud.debrief_subtitle.text == str(payload.get("subtitle", "")), "Client debrief_subtitle must match host")
	assert("THREAT RESOLUTION:" in home2.hud.stat_status.text, "Client HUD must render Episode Finale Debrief")
	_mark("client_done")
