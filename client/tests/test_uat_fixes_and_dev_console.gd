extends SceneTree
## Regression & acceptance tests for:
## 1. Closed door visual overlap (ModularDoor, SGCElevator, MothershipInteriorDoor)
## 2. SGC Jaffa sightline visibility across non-adjacent open sightlines vs walled occlusion
## 3. Closed Iris suppressing forward Kawoosh VFX & damage while keeping rear blue reflection
## 4. Iris confirmation screen auto-dismissal after opening/closing while DHD phase == COMPLETE
## 5. Dev Console (`god`, `noclip`, `invis`, `heal`, `ammo`, `pois`, `tp <poi/room_id>`)
## 6. Published `travel_dominion_hatak` Mission in public Lobby + Glider Bay DevConsole teleport


const DevConsoleScript = preload("res://scripts/ui/DevConsole.gd")


func _init() -> void:
	call_deferred(&"run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("FAIL test_uat_fixes_and_dev_console: " + msg)
		quit(1)


func run() -> void:
	await _test_door_seals()
	await _test_sgc_jaffa_sightlines_and_iris_kawoosh_and_hud()
	await _test_dev_console_on_hatak_and_lobby_publish()
	await _test_cross_world_dev_teleport_from_sgc()
	await _test_handoff_lobby_retry_and_debrief_fixes()
	print("PASS UAT fixes, DevConsole, Iris Kawoosh suppression & Ha'tak publish")
	await preload("res://tests/support/finish.gd").success(self)


func _test_door_seals() -> void:
	var md := (load("res://scenes/level/ModularDoor.tscn") as PackedScene).instantiate() as ModularDoor
	md.width = 3.0
	md.height = 2.8
	root.add_child(md)
	await _frames(2)
	var panel := md.get_node_or_null("Panel") as MeshInstance3D
	check(panel != null and panel.mesh is BoxMesh, "ModularDoor creates BoxMesh Panel")
	var panel_box := panel.mesh as BoxMesh
	check(panel_box.size.x >= md.width + 0.04, "ModularDoor visual overlaps jamb width cleanly")
	check(panel_box.size.y >= md.height + 0.02, "ModularDoor visual overlaps lintel/threshold cleanly")
	var bottom_y: float = panel.position.y - panel_box.size.y * 0.5
	check(bottom_y <= 0.0, "ModularDoor visual extends flush/below threshold (y=%.3f)" % bottom_y)
	md.queue_free()

	var elev := (load("res://scenes/props/SGCElevator.tscn") as PackedScene).instantiate() as Node3D
	root.add_child(elev)
	await _frames(2)
	var d_left := elev.get_node_or_null("Cabin/DoorLeft") as CSGBox3D
	var d_right := elev.get_node_or_null("Cabin/DoorRight") as CSGBox3D
	check(d_left != null and d_right != null, "SGCElevator doors present")
	var d_left_bottom: float = d_left.position.y - d_left.size.y * 0.5
	var d_right_bottom: float = d_right.position.y - d_right.size.y * 0.5
	check(is_zero_approx(d_left_bottom) and is_zero_approx(d_right_bottom),
		"SGCElevator doors sit flush at cabin floor y=0 (got %.3f, %.3f)" % [d_left_bottom, d_right_bottom])
	elev.queue_free()

	var mothership_door := (load("res://scenes/props/MothershipInteriorDoor.tscn") as PackedScene).instantiate() as Node3D
	root.add_child(mothership_door)
	await _frames(2)
	var leaf_l := mothership_door.get_node_or_null("DoorLeafLeft") as MeshInstance3D
	var leaf_r := mothership_door.get_node_or_null("DoorLeafRight") as MeshInstance3D
	check(leaf_l != null and leaf_r != null, "MothershipInteriorDoor leaves exist")
	var box_l := leaf_l.mesh as BoxMesh
	var box_r := leaf_r.mesh as BoxMesh
	var right_edge_l: float = leaf_l.position.x + box_l.size.x * 0.5
	var left_edge_r: float = leaf_r.position.x - box_r.size.x * 0.5
	check(right_edge_l >= left_edge_r, "MothershipInteriorDoor leaves meet without center gap")
	mothership_door.queue_free()
	await _frames(2)


func _test_sgc_jaffa_sightlines_and_iris_kawoosh_and_hud() -> void:
	var gr := (load("res://scenes/main/GateRoom.tscn") as PackedScene).instantiate() as GateRoom
	root.add_child(gr)
	var waves := gr.get_node_or_null("WaveManager") as WaveManager
	if waves != null:
		waves.set_physics_process(false)
	var map := gr.get_node_or_null("SGCMap") as SGCMap
	if map != null and not map.ready_for_navigation:
		await map.navigation_ready
	await _frames(3)

	var player := (load("res://scenes/entities/Player.tscn") as PackedScene).instantiate() as PlayerController3D
	player.name = "1"
	gr.players_container.add_child(player)
	player.set_physics_process(false)
	player.global_position = Vector3(0.0, 0.2, 2.0) # GATE_ROOM

	var jaffa := (load("res://scenes/entities/JaffaGuard.tscn") as PackedScene).instantiate() as JaffaAI
	gr.get_node("Enemies").add_child(jaffa)
	jaffa.set_physics_process(false)
	jaffa.global_position = Vector3(22.0, 0.2, 4.0) # EAST_CORRIDOR (non-adjacent to GATE_ROOM when blast doors open!)
	await _frames(2)

	gr._update_sector_shrouding(gr.SECTOR_GATE_ROOM, 0.1)
	check(jaffa.visible, "Jaffa down open East Corridor (non-adjacent sector) is visible when sightline is clear")

	# Walled Armory must still keep Gate Room Jaffa hidden
	player.global_position = Vector3(44.0, 0.2, 36.0) # ARMORY
	jaffa.global_position = Vector3(0.0, 0.2, -2.0) # GATE_ROOM
	gr._update_sector_shrouding(gr.SECTOR_ARMORY, 0.1)
	check(not jaffa.visible, "Jaffa behind solid bunker walls in Armory stays culled (visible=false)")

	# Reset player to Gate Room in front of Stargate for closed-Iris Kawoosh test
	player.global_position = Vector3(0.0, 0.2, 1.8)
	var gate := gr.stargate_mesh as StargateRing
	check(gate != null, "GateRoom StargateRing exists")
	check(gate.rear_gate_light != null, "Stargate has RearGateLight for behind-gate blue spill")

	var start_hp: float = player.health_component.current_health
	gate.set_iris_closed(true)
	gate.reserve_connection(true)
	gate.sync_trigger_kawoosh()
	await _frames(2)
	check(not gate.kawoosh_mesh.visible, "Closed Iris hides Kawoosh VortexMesh in front of gate")
	check(gate.kawoosh_area != null and not gate.kawoosh_area.monitoring, "Closed Iris disables forward Kawoosh hitbox")
	check(gate.event_horizon_mesh.visible, "Closed Iris keeps EventHorizon visible behind iris blades")
	check(gate.rear_gate_light.light_energy > 2.0, "Closed Iris retains strong rear blue reflection light")
	check(gate.gate_light.light_energy < 1.0, "Closed Iris dims front gate light leak")
	check(is_equal_approx(player.health_component.current_health, start_hp), "Operative standing in front of closed Iris takes zero Kawoosh damage")
	gate._finish_kawoosh(gate.activation_id)
	await _frames(1)

	# Verify HUD Iris confirmation auto-dismissal even after DHD reached DialPhase.COMPLETE
	var hud := gr.get_node_or_null("TacticalHUD") as TacticalHUD
	var dialer := gr.dhd_console as SGCDialingConsole
	var iris_console := gr.find_child("DialingConsole3", true, false) as SGCIrisConsole
	check(hud != null and dialer != null and iris_console != null, "HUD, dialing console, and iris console exist")
	if waves != null:
		waves.hostile_gate_activation_enabled = false
	dialer.active_dialer = player
	dialer.current_phase = DHDDialer.DialPhase.COMPLETE
	iris_console.global_position = player.global_position + Vector3(0.0, 0.0, -1.0)
	player.global_position = iris_console.global_position + Vector3(0.0, 0.0, 1.0)
	iris_console.start_iris_auth(player)
	check(iris_console.current_phase == SGCIrisConsole.IrisAuthPhase.ENTERING_CODE, "Iris console entered code phase")
	check(hud.dhd_panel.visible, "Iris prompt panel opened")
	for step_dir: String in iris_console.code_sequence.duplicate():
		iris_console.input_code_glyph(step_dir)
	check(iris_console.current_phase == SGCIrisConsole.IrisAuthPhase.IDLE, "Iris code completed back to IDLE")
	check("IRIS" in hud.dhd_title.text, "HUD displays Iris confirmation message")
	await create_timer(2.25).timeout
	check(not hud.dhd_panel.visible, "Iris confirmation screen auto-dismisses after 2.0s even when DHD phase is COMPLETE")

	gr.queue_free()
	await _frames(3)


func _test_dev_console_on_hatak_and_lobby_publish() -> void:
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	net.disconnect_game(true)
	net.parse_cli_arguments(PackedStringArray([]))
	net.set_mission(SGCNetworkManager.MISSION_SGC_DEFENSE)

	# 1. Verify published Ha'tak Flagship appears cleanly in public Lobby
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	var lobby := main.current_lobby as LobbyUI
	check(lobby != null, "Lobby loaded")
	check(lobby.select_mission_by_id(SGCNetworkManager.MISSION_TRAVEL_DOMINION_HATAK),
		"Published travel_dominion_hatak selectable in public Lobby without dev toggles")
	check(lobby.start_game_button.text == "LAUNCH HA'TAK FLAGSHIP",
		"Lobby launch button updated for Ha'tak Flagship (got %s)" % lobby.start_game_button.text)
	main.queue_free()
	await _frames(3)
	net.disconnect_game(true)

	# 2. Launch GoauldDominionHatakMission directly & test DevConsole features
	var hatak := (load("res://scenes/mission/GoauldDominionHatakMission.tscn") as PackedScene).instantiate() as ModularMission
	hatak.name = "GateRoom"
	root.add_child(hatak)
	if hatak.level != null and not hatak.level.bake_finished:
		await hatak.level.navigation_ready
	await _frames(4)

	var op := (load("res://scenes/entities/Player.tscn") as PackedScene).instantiate() as PlayerController3D
	op.name = "1"
	hatak.players_container.add_child(op)
	await _frames(4)

	var hud := hatak.get_node_or_null("TacticalHUD") as TacticalHUD
	check(hud != null and hud.dev_console != null, "HUD instantiates DevConsole")
	hud.bind_local_player(op)
	var console: DevConsoleScript = hud.dev_console
	console.open_console()
	check(console.visible and op._is_ui_modal_open(), "Opening DevConsole marks UI modal open")

	# God mode blocks bullet damage and Zat stun
	console.execute_command("god on")
	check(op.dev_god_mode, "DevConsole god on enables dev_god_mode")
	var full_hp: float = op.health_component.current_health
	op.health_component.take_damage(999.0, null, "bullet")
	op.health_component.apply_zat_shot(null)
	check(is_equal_approx(op.health_component.current_health, full_hp) and not op.health_component.is_stunned,
		"God mode prevents damage and Zat stun")

	# NoClip toggles physics collision cleanly
	var orig_layer: int = op.collision_layer
	console.execute_command("noclip on")
	check(op.dev_noclip and op.collision_layer == 0 and op.collision_mask == 0,
		"NoClip clears collision layer/mask")
	console.execute_command("noclip off")
	check(not op.dev_noclip and op.collision_layer == orig_layer, "NoClip off restores collision layer")

	# Invis hides operative from JaffaPerception & JaffaAI targeting
	console.execute_command("invis on")
	check(op.dev_invisible_to_ai, "DevConsole invis on enables dev_invisible_to_ai")
	var enemies_node := hatak.get_node_or_null("Enemies") as Node
	check(enemies_node != null and enemies_node.get_child_count() > 0, "Ha'tak Flagship spawns Jaffa patrols for invisibility check")
	var jaffa_list: Array[Node] = enemies_node.get_children()
	if not jaffa_list.is_empty():
		var guard := jaffa_list[0] as JaffaAI
		if guard != null and guard.perception != null:
			op.global_position = guard.global_position + (-guard.global_basis.z * 2.0)
			check(guard.perception.visible_target() != op, "JaffaPerception ignores invisible operative at 2m")
			guard._find_nearest_target()
			check(guard.current_target != op, "JaffaAI combat target search ignores invisible operative")

	# Ammo / Heal commands
	op.current_weapon.current_ammo = 1
	op.current_weapon.reserve_ammo = 0
	console.execute_command("ammo")
	check(op.current_weapon.current_ammo == op.current_weapon.mag_capacity and op.current_weapon.reserve_ammo == op.current_weapon.reserve_capacity,
		"DevConsole ammo command refills mag and reserve")

	# POIs and Teleports (Stargate, Rings, Death Glider Bay room_id)
	var pois_out: String = console.execute_command("pois")
	check("stargate" in pois_out and "glider_bay" in pois_out and "rings" in pois_out,
		"DevConsole discovers stargate, rings, and glider_bay POIs: " + pois_out)

	var glider_nodes: Array[Node] = hatak.find_children("*", "DeathGliderProp", true, false)
	check(not glider_nodes.is_empty(), "Published Ha'tak Flagship spawns DeathGliderProp inside glider_bay")

	var tp_glider_bay: String = console.execute_command("tp glider_bay")
	check("Teleported to 'glider_bay'" in tp_glider_bay, "Teleport by room_id works: " + tp_glider_bay)
	var glider_node := glider_nodes[0] as Node3D
	check(op.global_position.distance_to(glider_node.global_position) < 28.0,
		"Teleporting to glider_bay places player inside Glider Bay near DeathGliderProp")

	var tp_rings: String = console.execute_command("tp rings")
	check("Teleported to" in tp_rings, "Teleport to rings POI works: " + tp_rings)

	var tp_gate: String = console.execute_command("tp stargate")
	check("Teleported to 'stargate'" in tp_gate, "Teleport to stargate POI works: " + tp_gate)

	console.close_console()
	check(not console.visible, "DevConsole closes cleanly")

	hatak.queue_free()
	await _frames(3)
	net.disconnect_game(true)


func _test_cross_world_dev_teleport_from_sgc() -> void:
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	net.disconnect_game(true)
	net.parse_cli_arguments(PackedStringArray([]))
	net.set_mission(SGCNetworkManager.MISSION_SGC_DEFENSE)

	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	var lobby := main.current_lobby as LobbyUI
	check(lobby != null, "Cross-world test: Lobby loaded")
	check(lobby.select_mission_by_id(SGCNetworkManager.MISSION_TRAVEL_DOMINION_HATAK),
		"Cross-world test: travel_dominion_hatak selectable")
	check(net.host_game(0) == OK, "Cross-world test: host_game(0) succeeded")
	lobby._on_start_game_pressed()

	for _i: int in range(900):
		if main.current_gate_room != null and main.current_site != null:
			break
		await _frames(1)
	var home := main.current_gate_room as GateRoom
	var site := main.current_site as ModularMission
	var sess: MissionSession = main.session
	check(home != null and site != null and sess != null, "Cross-world test: home, site, and session ready")
	if not site.is_started:
		await site.started
	if site.level != null and not site.level.bake_finished:
		await site.level.navigation_ready
	await _frames(4)

	check(sess.presented == home and home.is_presented and not site.is_presented,
		"Cross-world test: operative starts in SGC hub")
	var op_home := home.players_container.get_node_or_null("1") as PlayerController3D
	check(op_home != null and home.hud != null and home.hud.dev_console != null,
		"Cross-world test: host operative and SGC DevConsole present")

	var console: DevConsoleScript = home.hud.dev_console
	console.open_console()
	var pois_out: String = console.execute_command("pois")
	check("glider_bay" in pois_out and "site_stargate" in pois_out and "site" in pois_out,
		"SGC DevConsole lists offworld POIs across MissionSession: " + pois_out)

	console.execute_command("god on")
	console.execute_command("invis on")
	check(op_home.dev_god_mode and op_home.dev_invisible_to_ai,
		"SGC DevConsole toggles god/invis before cross-world teleport")

	var tp_res: String = console.execute_command("tp glider_bay")
	check("Teleported to 'glider_bay'" in tp_res, "Cross-world tp glider_bay succeeded from SGC: " + tp_res)
	await _frames(2)

	check(not console.visible, "Old SGC DevConsole closed during cross-world teleport")
	check(sess.world_of(1) == site and sess.presented == site and site.is_presented and not home.is_presented,
		"Presentation and placement transferred cleanly to offworld site")
	var op_site := site.players_container.get_node_or_null("1") as PlayerController3D
	check(op_site != null, "Operative spawned in offworld site players container")
	check(op_site.dev_god_mode and op_site.dev_invisible_to_ai,
		"DevConsole god/invis flags preserved across cross-world transfer")
	var gliders: Array[Node] = site.find_children("*", "DeathGliderProp", true, false)
	check(not gliders.is_empty(), "Offworld site has DeathGliderProp in glider_bay")
	var glider := gliders[0] as Node3D
	check(op_site.global_position.distance_to(glider.global_position) < 28.0,
		"Cross-world tp glider_bay landed near DeathGliderProp (dist=%.2f)" % op_site.global_position.distance_to(glider.global_position))

	var site_console := site.hud.dev_console as DevConsoleScript
	var tp_back: String = site_console.execute_command("tp gate_room")
	check("Teleported to 'gate_room'" in tp_back, "Cross-world tp gate_room returns from site to SGC: " + tp_back)
	await _frames(2)
	check(sess.world_of(1) == home and sess.presented == home and home.is_presented,
		"Presentation and placement returned to SGC hub")
	var op_back := home.players_container.get_node_or_null("1") as PlayerController3D
	check(op_back != null and op_back.dev_god_mode and op_back.dev_invisible_to_ai,
		"Operative returned to SGC with dev flags preserved")

	main.queue_free()
	await _frames(3)
	net.disconnect_game(true)


func _test_handoff_lobby_retry_and_debrief_fixes() -> void:
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	net.disconnect_game(true)
	net.parse_cli_arguments(PackedStringArray(["--name", "Carter", "--port", "7788", "--connect", "127.0.0.1"]))

	var lobby_scene := load("res://scenes/main/Lobby.tscn") as PackedScene
	var lobby := lobby_scene.instantiate() as LobbyUI
	root.add_child(lobby)
	await _frames(2)

	check(lobby.player_name_edit.text == "Carter",
		"Lobby syncs --name CLI callsign (got '%s')" % lobby.player_name_edit.text)
	check(lobby.host_button.text == "HOST" and lobby.host_button.tooltip_text.contains("7788"),
		"Lobby exposes configured server_port on Host control (got '%s')" % lobby.host_button.text)
	check(lobby.ip_address_edit.text == "127.0.0.1",
		"Lobby syncs auto_connect_address (got '%s')" % lobby.ip_address_edit.text)

	# Failed host_game() must not leak _peer / active session or leave Host/Join disabled
	net.server_port = -1
	lobby._on_host_pressed()
	await _frames(1)
	check(not net.is_in_active_session(),
		"Failed host_game does not leak active session state")
	check(not lobby.host_button.disabled and not lobby.join_button.disabled,
		"Failed host_game keeps Host/Join buttons enabled for recovery")
	check("Failed to host on port -1" in lobby.status_label.text,
		"Lobby displays clear host failure feedback (got '%s')" % lobby.status_label.text)

	net.server_port = 7788
	lobby._on_host_pressed()
	await _frames(1)
	check(net.is_in_active_session() and net.is_server and net.server_port == 7788,
		"Host recovers and succeeds cleanly on configured port 7788")

	lobby.queue_free()
	await _frames(2)
	net.disconnect_game(true)
	net.is_auto_connect = false
	net.auto_connect_address = ""
	net.auto_start_mission = false
	net.parse_cli_arguments(PackedStringArray(["--name", "O'Neill", "--port", "7777"]))

	# Local RETRY MISSION inside Main.tscn reloads GateRoom directly (not Lobby) + overrun debrief counts 0 evacuated
	net.set_mission(SGCNetworkManager.MISSION_SGC_DEFENSE)
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	net.mission_started = true
	main._load_gate_room()
	await _frames(4)
	check(main.current_gate_room != null and main.current_lobby == null,
		"MainGameCoordinator loaded GateRoom for local retry test")
	var first_gate_id: int = main.current_gate_room.get_instance_id()
	var first_hud := main.current_gate_room.get_node_or_null("TacticalHUD") as TacticalHUD
	check(first_hud != null, "GateRoom TacticalHUD present before retry")
	first_hud._on_restart_pressed()
	await _frames(4)
	check(main.current_lobby == null and is_instance_valid(main.current_gate_room),
		"Offline/local RETRY MISSION keeps player in restarted GateRoom instead of returning to Lobby")
	check(main.current_gate_room.get_instance_id() != first_gate_id,
		"Local RETRY MISSION instantiates a fresh GateRoom instance")

	var gr := main.current_gate_room as GateRoom
	if gr.players_container.get_child_count() == 0:
		gr._spawn_player(1, SGCNetworkManager.CLASS_SG3_HEAVY, Vector3(42.0, 0.1, 34.0))
		await _frames(2)
	gr.wave_manager.base_overrun_failed = true
	gr.conclude(false)
	await _frames(3)
	check(gr.hud != null and gr.hud.debrief_title.text == "MISSION FAILED - SGC OVERRUN (BASE COMPROMISED)",
		"Base Overrun sets expected defeat header")
	check("EVACUATED TO P4X-650: NONE" in gr.hud.stat_chevrons.text and "LOST AT SGC: 1" in gr.hud.stat_chevrons.text,
		"Defeat debrief must not list standing players as EVACUATED (got '%s')" % gr.hud.stat_chevrons.text)

	main.queue_free()
	await _frames(3)
	net.disconnect_game(true)
