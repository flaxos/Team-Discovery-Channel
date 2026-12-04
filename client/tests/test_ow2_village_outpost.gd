extends SceneTree
## Headless integration suite for OW-2 (Offworld Village Outpost):
## 1. Dual-offset (0,0,0) & (2000,0,0) boundary, 5 exterior doors, enclosed perimeter raycasts,
##    and round-trip navigation across exterior plaza and all 3 buildings / 6 rooms.
## 2. Exterior squad orders (EXTERIOR_VILLAGE cover, rally, and cross-doorway indoor orders).
## 3. Standalone village mission sequential 4-objective progression and victory.
## 4. Two-world SGC-to-offworld village gate travel, return extraction, and debrief.

const VILLAGE_SCENE := "res://scenes/mission/OffworldVillageMission.tscn"
const Wheel := preload("res://scripts/ui/RadialCommandWheel.gd")


func _init() -> void:
	call_deferred(&"_run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func _move_player(player: PlayerController3D, target: Vector3) -> void:
	player.global_position = target + Vector3(0.0, 0.1, 0.0)
	player.velocity = Vector3.ZERO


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


func _assert_round_trip(level: LevelAssembly, a: Vector3, b: Vector3, label: String) -> void:
	var to_b: PackedVector3Array = level.local_path(a, b)
	assert(not to_b.is_empty() and to_b[-1].distance_to(b) < 0.65, "Forward path failed: " + label)
	var to_a: PackedVector3Array = level.local_path(b, a)
	assert(not to_a.is_empty() and to_a[-1].distance_to(a) < 0.65, "Return path failed: " + label)


func _run() -> void:
	await _test_dual_offset_boundary_and_navigation()
	await _test_outdoor_squad_orders()
	await _test_standalone_village_mission()
	await _test_two_world_gate_travel()
	print("PASS test_ow2_village_outpost")
	await preload("res://tests/support/finish.gd").success(self)


func _test_dual_offset_boundary_and_navigation() -> void:
	var portal_specs: Array[Dictionary] = [
		{"inst": &"guardhouse_post", "sock": &"east"},
		{"inst": &"guardhouse_post", "sock": &"south"},
		{"inst": &"storehouse_cargo", "sock": &"west"},
		{"inst": &"outpost_command", "sock": &"south_00"},
		{"inst": &"outpost_command", "sock": &"south_01"},
	]
	for world_offset: Vector3 in [Vector3.ZERO, MainGameCoordinator.SITE_OFFSET]:
		var mission := (load(VILLAGE_SCENE) as PackedScene).instantiate() as ModularMission
		mission.position = world_offset
		root.add_child(mission)
		if not mission.is_started:
			await mission.started
		await _frames(4)

		assert(mission.setup_errors.is_empty(), "Zero setup errors at %s: %s" % [world_offset, mission.setup_errors])
		assert(mission.level.ready_for_navigation, "LevelAssembly navigation ready at %s" % world_offset)
		assert(mission.outdoor != null and mission.outdoor.ready_for_navigation, "OutdoorBoundary ready at %s" % world_offset)
		var boundary_errs: PackedStringArray = mission.outdoor.validate_boundary()
		assert(boundary_errs.is_empty(), "Boundary valid at %s: %s" % [world_offset, boundary_errs])

		assert(mission.outdoor.exterior_doors().size() == 5, "5 exterior doors present at %s" % world_offset)
		assert(mission.outdoor.doorway_links.size() == 5, "5 doorway NavigationLinks present at %s" % world_offset)
		for spec: Dictionary in portal_specs:
			var inst: StringName = spec["inst"]
			var sock: StringName = spec["sock"]
			var door: ModularDoor = mission.outdoor.exterior_door(inst, sock)
			assert(door != null, "Missing ExteriorDoor for %s/%s" % [inst, sock])
			assert(not door.locked, "ExteriorDoor %s/%s starts unlocked" % [inst, sock])
			var closure := mission.level.get_node_or_null("%s/Structure/PortalClosures/%s" % [inst, sock]) as StaticBody3D
			assert(closure != null and closure.collision_layer == 0, "Portal closure opened for %s/%s" % [inst, sock])

		# Enclosed perimeter raycast check across all 4 ridges + 4 corner diagonals
		var space_state: PhysicsDirectSpaceState3D = mission.get_world_3d().direct_space_state
		var origin: Vector3 = world_offset + Vector3(0.0, 1.0, 8.0)
		var clearing_origin: Vector3 = world_offset + Vector3(0.0, 1.0, 88.5)
		var perimeter_targets: Array[Dictionary] = [
			{"from": origin, "to": Vector3(0.0, 1.0, -58.0)},
			{"from": clearing_origin, "to": Vector3(0.0, 1.0, 112.0)},
			{"from": origin, "to": Vector3(-62.0, 1.0, 8.0)},
			{"from": origin, "to": Vector3(62.0, 1.0, 8.0)},
			{"from": origin, "to": Vector3(-62.0, 1.0, -58.0)},
			{"from": origin, "to": Vector3(62.0, 1.0, -58.0)},
			{"from": clearing_origin, "to": Vector3(-62.0, 1.0, 112.0)},
			{"from": clearing_origin, "to": Vector3(62.0, 1.0, 112.0)},
		]
		for item_ray: Dictionary in perimeter_targets:
			var local_target: Vector3 = item_ray["to"]
			var query := PhysicsRayQueryParameters3D.create(item_ray["from"], world_offset + local_target, 1)
			var hit: Dictionary = space_state.intersect_ray(query)
			assert(not hit.is_empty(), "Perimeter ray escaped without hitting ridge: %s" % local_target)
			assert(hit.get("collider") is StaticBody3D, "Perimeter collider must be StaticBody3D ridge")
			assert(mission.outdoor.contains_point(hit["position"] as Vector3), "Perimeter hit outside exterior_bounds")

		var arrival: Vector3 = mission.outdoor.marker_position(&"gate_arrival")
		var beyond_north: PackedVector3Array = mission.level.local_path(arrival, world_offset + Vector3(0.0, 0.0, -58.0))
		assert(beyond_north.is_empty() or beyond_north[-1].z >= world_offset.z - 52.0, "Navmesh stays inside north cliff ridge")

		# Round-trip navigation across plaza, all 5 thresholds, and all 3 buildings / 6 rooms
		var plaza: Vector3 = mission.outdoor.marker_position(&"village_plaza")
		_assert_round_trip(mission.level, arrival, plaza, "gate_arrival <-> village_plaza")
		for marker_id: StringName in [
			&"guardhouse_east_threshold",
			&"guardhouse_south_threshold",
			&"storehouse_threshold",
			&"outpost_west_threshold",
			&"outpost_east_threshold",
		]:
			_assert_round_trip(
				mission.level,
				plaza,
				mission.outdoor.marker_position(marker_id),
				"village_plaza <-> " + str(marker_id)
			)

		for room_id: StringName in [
			&"guardhouse_post",
			&"guardhouse_barracks",
			&"storehouse_cargo",
			&"storehouse_generator",
			&"outpost_command",
			&"outpost_armoury",
		]:
			_assert_round_trip(
				mission.level,
				arrival,
				mission.level.marker(room_id, &"entry"),
				"gate_arrival <-> " + str(room_id)
			)

		_assert_round_trip(
			mission.level,
			mission.level.marker(&"guardhouse_barracks", &"entry"),
			mission.level.marker(&"storehouse_generator", &"entry"),
			"guardhouse_barracks <-> storehouse_generator"
		)
		_assert_round_trip(
			mission.level,
			mission.level.marker(&"storehouse_generator", &"entry"),
			mission.level.marker(&"outpost_armoury", &"entry"),
			"storehouse_generator <-> outpost_armoury"
		)
		_assert_round_trip(
			mission.level,
			mission.level.marker(&"outpost_armoury", &"entry"),
			mission.level.marker(&"guardhouse_barracks", &"entry"),
			"outpost_armoury <-> guardhouse_barracks"
		)

		mission.queue_free()
		await _frames(5)
		assert(
			Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0,
			"Zero orphan nodes after OffworldVillageMission teardown at %s" % world_offset
		)


func _test_outdoor_squad_orders() -> void:
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	net.player_name = "Colonel"
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	assert(net.host_game(0) == OK)
	assert(net.set_mission(SGCNetworkManager.MISSION_OFFWORLD_VILLAGE))
	(main.current_lobby as LobbyUI)._on_start_game_pressed()

	var mission: ModularMission = null
	for _i: int in range(900):
		if main.current_gate_room is ModularMission:
			mission = main.current_gate_room as ModularMission
			break
		await _frames(1)
	assert(mission != null, "OffworldVillageMission launched for squad order test")
	if not mission.is_started:
		await mission.started
	await _frames(4)

	assert(mission.setup_errors.is_empty(), str(mission.setup_errors))
	assert(mission.allies_container != null and mission.allies_container.get_child_count() == 2)
	assert(mission.hostiles_alive() == 8)

	# Clear Jaffa patrols before testing deterministic Airman order states
	for enemy: Node in mission.enemies.get_children():
		enemy.queue_free()
	await _frames(3)

	var player := mission.players_container.get_node("1") as PlayerController3D
	var airman1 := mission.allies_container.get_node("Support1") as SGCAirmanAI
	var airman2 := mission.allies_container.get_node("Support2") as SGCAirmanAI
	assert(player != null and airman1 != null and airman2 != null)
	player.health_component.current_health = 1000000.0

	var ext_anchors: Array[Dictionary] = LevelNavigator.room_tactical_anchors(mission.level, &"exterior_village")
	assert(ext_anchors.any(func(a: Dictionary) -> bool: return str(a["type"]) == "cover"))
	assert(ext_anchors.any(func(a: Dictionary) -> bool: return str(a["type"]) == "doorway_jamb"))
	assert(ext_anchors.any(func(a: Dictionary) -> bool: return str(a["type"]) == "rally"))

	var plaza_open: Vector3 = Vector3(0.0, 0.0, 8.0)
	_move_player(player, Vector3(0.0, 0.0, 22.0))
	for a: SGCAirmanAI in [airman1, airman2]:
		a.global_position = Vector3(0.0, 0.05, 24.0)
	await _frames(3)
	var move_res: Dictionary = mission.apply_airman_order(player, Wheel.CMD_MOVE_TO_COVER, plaza_open, null)
	var move_msg: String = str(move_res.get("message", ""))
	assert("MOVE TO RALLY POINT" in move_msg and "EXTERIOR VILLAGE" in move_msg, "Unexpected plaza move order: " + move_msg)

	var boulder := mission.outdoor.get_node("Cover/BoulderLowWest") as StaticBody3D
	var hold_res: Dictionary = mission.apply_airman_order(player, Wheel.CMD_HOLD_CORNER, boulder.global_position, null)
	assert("HOLD COVER" in str(hold_res.get("message", "")), "Outdoor hold cover failed: %s" % [hold_res])

	var regroup_res: Dictionary = mission.apply_airman_order(player, Wheel.CMD_REGROUP_ON_ME, player.global_position, null)
	assert("SQUAD RALLY" in str(regroup_res.get("message", "")), "Squad rally failed: %s" % [regroup_res])
	assert(
		airman1.current_state == SGCAirmanAI.State.ORDER_MOVE and airman2.current_state == SGCAirmanAI.State.ORDER_MOVE,
		"Both Airmen must enter ORDER_MOVE on outdoor rally"
	)

	var indoor_pt: Vector3 = mission.level.marker(&"guardhouse_post", &"entry")
	var indoor_res: Dictionary = mission.apply_airman_order(player, Wheel.CMD_MOVE_TO_COVER, indoor_pt, null)
	assert("GUARDHOUSE POST" in str(indoor_res.get("message", "")), "Cross-doorway indoor order failed: %s" % [indoor_res])

	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if main.get_parent() != null:
		main.get_parent().remove_child(main)
	main.queue_free()
	await _frames(5)
	net.disconnect_game()
	assert(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0, "Orphan nodes after squad order teardown")


func _test_standalone_village_mission() -> void:
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	net.player_name = "Colonel"
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	assert(net.host_game(0) == OK)
	assert(net.set_mission(SGCNetworkManager.MISSION_OFFWORLD_VILLAGE))
	(main.current_lobby as LobbyUI)._on_start_game_pressed()

	var mission: ModularMission = null
	for _i: int in range(900):
		if main.current_gate_room is ModularMission:
			mission = main.current_gate_room as ModularMission
			break
		await _frames(1)
	assert(mission != null, "Standalone OffworldVillageMission launched")
	if not mission.is_started:
		await mission.started
	await _frames(4)

	assert(mission.setup_errors.is_empty(), "Zero setup errors: %s" % [mission.setup_errors])
	assert(mission.stargate_mesh != null, "Exterior Stargate wired into ModularMission")
	assert(mission.dhd_console != null, "Exterior DHD wired into ModularMission")
	assert(mission.dhd_console.target_stargate == mission.stargate_mesh, "Exterior DHD targets exterior Stargate")
	assert(mission.allies_container != null and mission.allies_container.get_child_count() == 2, "Airman fireteam spawned")
	assert(mission.hostiles_alive() == 8, "8 village Jaffa spawned (%d)" % mission.hostiles_alive())
	assert(LevelNavigator.cover_props(mission.level).size() >= 14, "14+ exterior cover props registered")

	var player := mission.players_container.get_node_or_null("1") as PlayerController3D
	assert(player != null, "Host operative spawned")
	player.health_component.current_health = 1000000.0
	var arrival: Vector3 = mission.outdoor.marker_position(&"gate_arrival")
	assert(player.global_position.distance_to(arrival) < 2.5, "Operative spawned at gate_arrival")
	assert(mission.get_current_sector(player.global_position) == "EXTERIOR_VILLAGE")

	# Objective 0: reach_plaza
	assert(mission.objectives.current().id == &"reach_plaza")
	_move_player(player, mission.outdoor.marker_position(&"village_plaza"))
	await _frames(6)
	assert(mission.objectives.current().id == &"sabotage_generator", "Reaching plaza advances to sabotage_generator")

	# Objective 1: sabotage_generator (room-scoped MissionInteract)
	_move_player(player, mission.level.marker(&"storehouse_generator", &"entry"))
	await _frames(4)
	assert(mission.get_current_sector(player.global_position) == "STOREHOUSE_GENERATOR")
	var gen_station := mission.level.get_node("storehouse_generator").find_child("MissionInteract", true, false) as MissionInteractable
	assert(gen_station != null)
	_move_player(player, _console_spot(mission.level, &"storehouse_generator"))
	await _frames(3)
	gen_station.interact(player)
	await _frames(4)
	assert(mission.objectives.current().id == &"download_outpost_intel", "Sabotaging generator advances to download_outpost_intel")

	# Objective 2: download_outpost_intel (room-scoped MissionInteract)
	_move_player(player, mission.level.marker(&"outpost_command", &"entry"))
	await _frames(4)
	assert(mission.get_current_sector(player.global_position) == "OUTPOST_COMMAND")
	var cmd_station := mission.level.get_node("outpost_command").find_child("MissionInteract", true, false) as MissionInteractable
	assert(cmd_station != null)
	_move_player(player, _console_spot(mission.level, &"outpost_command"))
	await _frames(3)
	cmd_station.interact(player)
	await _frames(4)
	assert(mission.objectives.current().id == &"extract_gate", "Downloading intel advances to extract_gate")

	# Objective 3: extract_gate
	_move_player(player, arrival)
	await _frames(6)
	assert(mission.objectives.is_complete(), "Returning to gate_arrival completes all 4 objectives")
	assert(mission.mission_result == 1, "Standalone village mission concludes with victory")

	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if main.get_parent() != null:
		main.get_parent().remove_child(main)
	main.queue_free()
	await _frames(5)
	net.disconnect_game()
	assert(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0, "Orphan nodes after standalone village teardown")


func _test_two_world_gate_travel() -> void:
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	net.player_name = "Major"
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	assert(net.host_game(0) == OK)
	assert(net.set_mission(SGCNetworkManager.MISSION_TRAVEL_OFFWORLD_VILLAGE))
	(main.current_lobby as LobbyUI)._on_start_game_pressed()

	var sgc: GateRoom = null
	for _i: int in range(900):
		if main.current_gate_room != null and main.current_site != null:
			sgc = main.current_gate_room as GateRoom
			break
		await _frames(1)
	assert(sgc != null, "SGC world loaded for village travel mission")
	var site := main.current_site as ModularMission
	var session: MissionSession = main.session
	assert(site != null and session != null, "Village site and MissionSession loaded")
	if not site.is_started:
		await site.started
	await _frames(5)

	assert(site.global_position.is_equal_approx(MainGameCoordinator.SITE_OFFSET), "Site positioned at SITE_OFFSET")
	assert(site.setup_errors.is_empty(), "Two-world village site starts cleanly: %s" % [site.setup_errors])
	assert(site.outdoor.validate_boundary().is_empty(), "Two-world boundary valid")
	assert(site.outdoor.exterior_doors().size() == 5, "Two-world site has 5 exterior doors")
	assert(sgc.hud != null and "LEVEL 27 BRIEFING TERMINAL" in sgc.hud.objective_label.text, sgc.hud.objective_label.text)

	var home_player := sgc.players_container.get_node_or_null("1") as PlayerController3D
	assert(home_player != null, "Operative starts at SGC")
	var terminal := sgc.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	assert(terminal != null and terminal.authorize_orders(home_player), "Host authorizes Village expedition orders")
	await _frames(2)

	# Outbound travel SGC -> Offworld Village
	await session.travel_player(home_player, sgc)
	await _frames(4)
	var offworld_player := site.players_container.get_node_or_null("1") as PlayerController3D
	assert(offworld_player != null, "Operative arrived at offworld village")
	for _emerge_i: int in range(60):
		if not offworld_player.is_emerging_from_wormhole:
			break
		await _frames(1)
	assert(session.presented == site, "Presentation switched to village site")
	var arrival: Vector3 = site.outdoor.marker_position(&"gate_arrival")
	assert(offworld_player.global_position.distance_to(arrival) < 2.5, "Arrived at village gate_arrival pad")

	offworld_player.health_component.current_health = 1000000.0
	site.stargate_mesh.kawoosh_duration_s = 0.08

	# Complete all 4 objectives offworld
	_move_player(offworld_player, site.outdoor.marker_position(&"village_plaza"))
	await _frames(6)
	assert(site.objectives.current().id == &"sabotage_generator")

	var gen_station := site.level.get_node("storehouse_generator").find_child("MissionInteract", true, false) as MissionInteractable
	_move_player(offworld_player, _console_spot(site.level, &"storehouse_generator"))
	await _frames(3)
	gen_station.interact(offworld_player)
	await _frames(4)
	assert(site.objectives.current().id == &"download_outpost_intel")

	var cmd_station := site.level.get_node("outpost_command").find_child("MissionInteract", true, false) as MissionInteractable
	_move_player(offworld_player, _console_spot(site.level, &"outpost_command"))
	await _frames(3)
	cmd_station.interact(offworld_player)
	await _frames(4)
	assert(site.objectives.current().id == &"extract_gate")

	_move_player(offworld_player, arrival)
	await _frames(6)
	assert(site.objectives.is_complete(), "Offworld village objectives completed")
	assert(site.dialing_console != null and site.dialing_console.is_offworld_dhd(), "Village uses offworld Earth DHD")
	site.stargate_mesh.kawoosh_duration_s = 0.08
	_move_player(offworld_player, site.dialing_console.global_position + Vector3(0.0, 0.0, 1.0))
	site.dialing_console.start_dialing(offworld_player)
	for _g: int in range(7):
		site.dialing_console.input_glyph(site.dialing_console.chevron_sequence[site.dialing_console.current_chevron_index])
	for _b: int in range(4):
		site.dialing_console.input_glyph(site.dialing_console.gdo_sequence[site.dialing_console.gdo_index])
	assert(
		site.stargate_mesh.current_state in [StargateRing.GateState.KAWOOSH, StargateRing.GateState.ACTIVE] and site.stargate_mesh.extraction_authorized,
		"Exterior Stargate opened with GDO IDC for return home"
	)

	# Return home through exterior Stargate -> Level 27 Debrief
	await session.travel_player(offworld_player, site)
	await _frames(5)
	assert(session.expedition_phase == MissionSession.ExpeditionPhase.DEBRIEF_READY, "Village return opens SGC debrief ready phase")
	assert(session.presented == sgc, "Presentation returned to SGC")
	var ret_op := sgc.players_container.get_node_or_null("1") as PlayerController3D
	assert(terminal != null and ret_op != null and terminal.file_debrief(ret_op))
	await _frames(4)
	assert(session.result == 1, "Filing Level 27 debrief concludes village travel mission with victory")
	assert(sgc.hud.is_mission_ended, "SGC debrief visible")
	assert(sgc.hud.debrief_title.text == "EXTRACTION SUCCESSFUL")
	assert(sgc.hud.stat_waves.text == "OBJECTIVES COMPLETE: 4 / 4", sgc.hud.stat_waves.text)

	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if main.get_parent() != null:
		main.get_parent().remove_child(main)
	main.queue_free()
	await _frames(5)
	net.disconnect_game()
	assert(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0, "Orphan nodes after two-world village teardown")
