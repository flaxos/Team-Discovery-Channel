extends SceneTree
## Sprint 56 solo & Level 27 architectural/expedition verification:
## 1. Real collider clearances (>= 1.2 m single-file aisle, >= 2.0 m main approach & briefing bay).
## 2. Independent stair landing / briefing / command office route + simultaneous 2-capsule passage.
## 3. Walk brief -> armoury -> control -> ramp -> brief (stairs + lift, shutters closed, alarm, camera sweep).
## 4. Full expedition loop: premature dial denied -> brief/recap -> orders -> order revision stale-dial recovery
##    -> armoury kit/GDO prep -> physical transit -> offworld infiltration -> DHD+GDO return
##    -> playable DEBRIEF_READY on SGC ramp -> Level 27 debrief & wall evidence -> abort follow-up -> retry.

const MISSION := SGCNetworkManager.MISSION_TRAVEL_INFILTRATION
const TICK := 1.0 / 60.0
const SOLID := 1 | 128

var net: SGCNetworkManager
var main: MainGameCoordinator
var home: GateRoom
var site: ModularMission
var session: MissionSession


func _init() -> void:
	call_deferred(&"run")


func frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("FAIL Sprint 56 solo: " + msg)
		quit(1)


func launch(previous_home: int = 0) -> void:
	home = null
	for _i: int in range(900):
		var cur: GateRoom = main.current_gate_room as GateRoom
		if cur != null and cur.get_instance_id() != previous_home and main.current_site != null:
			home = cur
			break
		await frames(1)
	check(home != null, "Both worlds loaded")
	site = main.current_site as ModularMission
	session = main.session
	check(site != null and session != null, "Site and MissionSession created")
	if not site.is_started:
		await site.started
	check(site.setup_errors.is_empty(), "Site setup errors: " + str(site.setup_errors))
	await frames(6)


func ray_between(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, SOLID)
	q.hit_from_inside = true
	return space.intersect_ray(q)


func view_blocker(player: PlayerController3D) -> String:
	var cam: Camera3D = player.camera
	var head: Vector3 = player.global_position + Vector3.UP * (1.05 if player.is_crouching else 1.44)
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	var q_center: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(head, cam.global_position, SOLID, [player.get_rid()])
	q_center.hit_from_inside = true
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q_center)
	if not hit.is_empty():
		return str(hit["collider"].name)
	for px: Vector2 in [size * 0.5, Vector2.ZERO, Vector2(size.x, 0), Vector2(0, size.y), size]:
		var q_px: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(head, cam.project_position(px, cam.near), SOLID, [player.get_rid()])
		q_px.hit_from_inside = true
		var px_hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q_px)
		if not px_hit.is_empty():
			return str(px_hit["collider"].name)
	return ""


func check_level27_clearances() -> void:
	var space: PhysicsDirectSpaceState3D = home.get_world_3d().direct_space_state
	var y: float = 5.9
	# West aisle at chair/railing height: SpiralHoleEastGuard (X ~ -2.05) to ChairWest1 (X ~ -0.75)
	var hit_west_l: Dictionary = ray_between(space, Vector3(-1.4, y, 13.5), Vector3(-3.0, y, 13.5))
	var hit_west_r: Dictionary = ray_between(space, Vector3(-1.4, y, 13.5), Vector3(0.0, y, 13.5))
	check(not hit_west_l.is_empty() and not hit_west_r.is_empty(), "West aisle colliders detected")
	var west_clear: float = float(hit_west_r["position"].x) - float(hit_west_l["position"].x)
	check(west_clear >= 1.20, "West aisle clear width >= 1.20 m (got %.3f m)" % west_clear)

	# East main approach at chair height: ChairEast3 (X ~ 3.05) to BRIEFING_ROOMWall3 (X ~ 6.85)
	var hit_east_l: Dictionary = ray_between(space, Vector3(4.8, y, 16.7), Vector3(0.0, y, 16.7))
	var hit_east_r: Dictionary = ray_between(space, Vector3(4.8, y, 16.7), Vector3(7.5, y, 16.7))
	check(not hit_east_l.is_empty() and not hit_east_r.is_empty(), "East approach colliders detected")
	var east_clear: float = float(hit_east_r["position"].x) - float(hit_east_l["position"].x)
	check(east_clear >= 2.00, "East main approach clear width >= 2.00 m (got %.3f m)" % east_clear)

	# North overlook strip: BriefingGateRoomOverlook/LowerRail (Z ~ 8.0) to ConferenceTable (Z ~ 12.25)
	var hit_north_n: Dictionary = ray_between(space, Vector3(1.15, y, 10.2), Vector3(1.15, y, 7.2))
	var hit_north_s: Dictionary = ray_between(space, Vector3(1.15, y, 10.2), Vector3(1.15, y, 13.0))
	check(not hit_north_n.is_empty() and not hit_north_s.is_empty(), "North overlook colliders detected")
	var north_clear: float = float(hit_north_s["position"].z) - float(hit_north_n["position"].z)
	check(north_clear >= 2.00, "North overlook clear width >= 2.00 m (got %.3f m)" % north_clear)

	# South gallery & standing bay: ConferenceTable south (Z = 17.75) to SGCBriefingTerminal (Z = 24.1)
	var hit_south_n: Dictionary = ray_between(space, Vector3(0.0, y, 20.5), Vector3(0.0, y, 16.5))
	var hit_south_s: Dictionary = ray_between(space, Vector3(0.0, y, 20.5), Vector3(0.0, y, 26.2))
	check(not hit_south_n.is_empty() and not hit_south_s.is_empty(), "South briefing bay colliders detected")
	var south_clear: float = float(hit_south_s["position"].z) - float(hit_south_n["position"].z)
	check(south_clear >= 2.00, "South gallery + standing bay clear depth >= 2.00 m (got %.3f m)" % south_clear)

	print("Level 27 Clearances verified: west=%.2fm east=%.2fm north=%.2fm south=%.2fm" % [
		west_clear, east_clear, north_clear, south_clear
	])


func check_routes_shutters_camera(op1: PlayerController3D) -> void:
	var map: SGCMap = home.get_node("SGCMap") as SGCMap
	# Independent stair -> office -> upper corridor while another operative stands at SGCBriefingTerminal
	home._spawn_player(77, SGCNetworkManager.CLASS_CARTER_TECH, Vector3(0.0, 5.55, 23.2))
	await frames(2)
	var bay_reader: PlayerController3D = home.players_container.get_node("77") as PlayerController3D
	bay_reader.set_multiplayer_authority(1)
	bay_reader.set_physics_process(false)

	var path_stair_to_office: PackedVector3Array = map.local_path(Vector3(-5.8, 5.52, 11.2), Vector3(13.0, 5.52, 15.0))
	check(path_stair_to_office.size() >= 2, "Spiral top landing reaches Command Office independently")
	for pt: Vector3 in path_stair_to_office:
		check(pt.distance_to(bay_reader.global_position) > 1.0, "Independent Command Office route stays clear of bay reader")

	# Simultaneous 2-capsule passage check in extended bay (Z = 20.5)
	var shape: CapsuleShape3D = CapsuleShape3D.new()
	shape.radius = 0.4
	shape.height = 1.8
	var space: PhysicsDirectSpaceState3D = home.get_world_3d().direct_space_state
	for x_pos: float in [-2.0, 2.0]:
		var qp: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
		qp.shape = shape
		qp.collision_mask = 1
		qp.transform = Transform3D(Basis(), Vector3(x_pos, 5.55 + 0.92, 20.5))
		check(space.intersect_shape(qp).is_empty(), "Two-capsule passing clearance clean at x=%.1f z=20.5" % x_pos)

	# Close shutters & enable alarm, verify nav route brief -> armory -> control -> ramp -> brief (lift & stairs)
	home.toggle_control_window()
	home.toggle_observation_shutters(true)
	home.set_emergency_lights(true)
	await frames(90)
	check(home.is_control_window_closed and home.is_observation_shutters_closed and home.is_emergency_active,
		"Shutters sealed and alarm active")

	check(map.local_path(Vector3(3.6, 5.52, 20.5), Vector3(23.0, 5.52, 15.0)).size() >= 2, "Briefing bay -> Upper Corridor")
	check(map.local_path(Vector3(23.0, 0.02, 29.0), Vector3(43.0, 0.02, 36.0)).size() >= 2, "Stairs base -> Armory")
	check(map.local_path(Vector3(43.0, 0.02, 36.0), Vector3(0.0, 1.52, 14.0)).size() >= 2, "Armory -> Control Room")
	check(map.local_path(Vector3(0.0, 0.02, 2.0), Vector3(0.0, 2.02, -11.5)).size() >= 2, "Gate Room -> Ramp")
	var lift: SGCElevator = home.get_node("SGCElevator") as SGCElevator
	lift.select_floor(28)
	for _i: int in range(400):
		await frames(1)
		if not lift.is_moving and lift.current_floor == 28:
			break
	check(lift.current_floor == 28, "Lift operates between Level 27 and Level 28")
	lift.select_floor(27)
	for _i: int in range(400):
		await frames(1)
		if not lift.is_moving and lift.current_floor == 27:
			break
	check(lift.current_floor == 27, "Lift returns from Level 28 to Level 27")

	# Sprint 54 near-plane camera sweep across the extended Level 27 Briefing Room
	op1.set_physics_process(false)
	op1.tps_zoom_distance = PlayerController3D.TPS_MAX_ZOOM
	var sweep_points: Array[Vector3] = [
		Vector3(3.6, 5.55, 20.5),
		Vector3(0.0, 5.55, 22.8),
		Vector3(-1.4, 5.55, 16.5),
		Vector3(4.5, 5.55, 14.0),
		Vector3(1.15, 5.55, 9.2),
	]
	for sp: Vector3 in sweep_points:
		op1.global_position = sp
		op1.rotation.y = 0.0
		op1.apply_transport_arrival(sp)
		op1._update_camera_and_occlusion(TICK)
		check(view_blocker(op1).is_empty(), "Camera containment clean at Level 27 extension %s" % str(sp))
	op1.set_physics_process(true)

	# Restore home bay reader cleanup
	home.players_container.remove_child(bay_reader)
	bay_reader.queue_free()
	home.toggle_control_window()
	home.toggle_observation_shutters(false)
	home.set_emergency_lights(false)
	await frames(80)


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
	for _i: int in range(30):
		console.interact(actor)
		await frames(2)
		if site.objectives.index > before:
			return
	check(false, "Console %s completed" % str(room_id))


func run() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	net.player_name = "Col O'Neill"
	net.parse_cli_arguments(PackedStringArray(["--mission", MISSION]))
	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	check(net.host_game(0) == OK, "Host game started")
	(main.current_lobby as LobbyUI)._on_start_game_pressed()
	await frames(3)
	await launch()

	# --- A. Level 27 clearances, routes, camera containment & spawn position
	var op1: PlayerController3D = home.players_container.get_node("1") as PlayerController3D
	check(op1.global_position.y >= 5.0 and home.get_current_sector(op1.global_position) == GateRoom.SECTOR_BRIEFING_ROOM,
		"New expedition starts on Level 27 briefing route (pos=%s)" % str(op1.global_position))
	check_level27_clearances()
	await check_routes_shutters_camera(op1)

	# --- B. Orders brief, [TAB] moving recap, premature dial guard, and stale-dial order revision
	var terminal: SGCBriefingTerminal = home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	var sgc_dialer: SGCDialingConsole = home.find_child("SGCDialingConsole", true, false) as SGCDialingConsole
	check(terminal != null and sgc_dialer != null, "Briefing terminal and dialing console present")

	op1.global_position = sgc_dialer.global_position + Vector3(0, 0, 1.0)
	sgc_dialer.start_dialing(op1)
	check(sgc_dialer.current_phase == DHDDialer.DialPhase.INACTIVE, "Premature dial denied before orders")
	check("LEVEL 27 BRIEFING" in sgc_dialer.denial_reason, "Actionable denial reason: " + sgc_dialer.denial_reason)
	check("LEVEL 27 BRIEFING TERMINAL" in home.hud.objective_label.text, home.hud.objective_label.text)

	op1.global_position = Vector3(0.0, 5.55, 23.2)
	terminal.interact(op1)
	await frames(2)
	check(home.hud.expedition_panel != null and home.hud.expedition_panel.visible, "Briefing modal opened")
	var body_txt: String = home.hud.expedition_body_label.text
	for required: String in ["WHAT HAPPENED", "MUST BRING BACK", "REMAINS UNKNOWN", "PRECAUTIONS", "HOW TO RETURN"]:
		check(required in body_txt, "Brief answers: " + required)
	home.hud.close_expedition_briefing()
	check(not home.hud.expedition_panel.visible, "Briefing modal closed cleanly")
	home.hud.toggle_brief_recap(1)
	check(home.hud.brief_recap_panel.visible and "P3X-421" in home.hud.brief_recap_label.text, "Compact recap visible while moving")
	home.hud.toggle_brief_recap(0)

	check(terminal.authorize_orders(op1), "Host authorizes expedition orders")
	await frames(2)
	check(session.are_orders_authorized(), "Orders authorized in MissionSession")
	check("ORDERS AUTHORIZED" in home.hud.objective_label.text, home.hud.objective_label.text)

	# Mid-dial order revision recovers cleanly without stranding console
	home.stargate_mesh.kawoosh_duration_s = 0.08
	op1.global_position = sgc_dialer.global_position + Vector3(0, 0, 1.0)
	sgc_dialer.start_dialing(op1)
	check(sgc_dialer.current_phase == DHDDialer.DialPhase.CHEVRONS, "Dialing started after authorization")
	sgc_dialer.input_glyph(sgc_dialer.chevron_sequence[0])
	sgc_dialer.input_glyph(sgc_dialer.chevron_sequence[1])
	check(terminal.revise_orders(op1), "Commander revises/holds orders")
	await frames(2)
	check(not session.are_orders_authorized() and sgc_dialer.current_phase == DHDDialer.DialPhase.INACTIVE,
		"Order change released stale dial cleanly")
	check(terminal.authorize_orders(op1), "Re-authorized orders")
	await frames(2)

	# --- C. Level 28 Armoury readiness check & kit choice
	var rack: ArmoryResupplyStation = home.get_node("Level28Complex/ArmorySector/WeaponRackNorth") as ArmoryResupplyStation
	var crate: ArmoryResupplyStation = home.get_node("Level28Complex/ArmorySector/AmmoCrate1") as ArmoryResupplyStation
	var armor_station: ArmoryArmorStation = home.get_node("Level28Complex/ArmorySector/ArmoryArmorStation") as ArmoryArmorStation
	op1.global_position = rack.global_position + Vector3(-1.5, -rack.position.y, 0.0)
	while op1.primary_weapon_id != "mp5":
		rack.interact(op1)
	op1.global_position = crate.global_position + Vector3(1.5, 0.0, 0.0)
	crate.interact(op1)
	op1.global_position = armor_station.global_position + Vector3(0.0, 0.0, 1.5)
	armor_station.interact(op1)
	await frames(2)
	check(session.armoury_readiness.has(1), "Armoury readiness logged for operative 1")
	check(str(session.armoury_readiness[1].get("kit_choice", "")) == "mp5", "Kit choice logged as mp5")
	check(bool(session.armoury_readiness[1].get("resupplied", false)) and bool(session.armoury_readiness[1].get("armor_checked", false)),
		"Ammo, GDO & armor checked")

	# --- D. Control Room dialing, duplicate operation rejection, and physical ramp transit
	op1.global_position = sgc_dialer.global_position + Vector3(0, 0, 1.0)
	sgc_dialer.start_dialing(op1)
	for _g: int in range(7):
		sgc_dialer.input_glyph(sgc_dialer.chevron_sequence[sgc_dialer.current_chevron_index])
	check(sgc_dialer.current_phase == DHDDialer.DialPhase.COMPLETE, "Outbound wormhole locked")
	sgc_dialer.start_dialing(op1)
	check("STEP THROUGH EVENT HORIZON" in sgc_dialer.denial_reason, "Second request cannot start second operation")
	for _f: int in range(40):
		await frames(1)
		if home.stargate_mesh.current_state == StargateRing.GateState.ACTIVE:
			break
	home.stargate_mesh._on_extraction_entered(op1)
	await frames(5)
	var op1_site: PlayerController3D = site.players_container.get_node_or_null("1") as PlayerController3D
	check(op1_site != null and op1_site.primary_weapon_id == "mp5" and session.presented == site,
		"Arrived offworld with MP5SD kit")
	for _w: int in range(60):
		if not op1_site.is_emerging_from_wormhole:
			break
		await frames(1)

	# --- E. Complete infiltration objectives & dial Earth via Offworld DHD + 4-beat GDO IDC
	op1_site.health_component.current_health = 100000.0
	op1_site.global_position = console_spot(&"generator")
	await use_console(&"generator", op1_site)
	op1_site.global_position = console_spot(&"cmd_command")
	await use_console(&"cmd_command", op1_site)
	op1_site.global_position = site.objectives.position_of(site.objectives.current())
	for _i: int in range(120):
		await frames(1)
		if site.objectives.is_complete():
			break
	check(site.objectives.is_complete(), "Offworld objectives complete")
	site.stargate_mesh.kawoosh_duration_s = 0.08
	op1_site.global_position = site.dialing_console.global_position + Vector3(0, 0, 1.0)
	site.dialing_console.start_dialing(op1_site)
	for _g: int in range(7):
		site.dialing_console.input_glyph(site.dialing_console.chevron_sequence[site.dialing_console.current_chevron_index])
	check(site.dialing_console.current_phase == DHDDialer.DialPhase.GDO_AUTH, "GDO IDC required returning to SGC")
	for _b: int in range(4):
		site.dialing_console.input_glyph(site.dialing_console.gdo_sequence[site.dialing_console.gdo_index])
	for _i: int in range(90):
		await frames(1)
		if site.stargate_mesh.current_state == StargateRing.GateState.ACTIVE and site.stargate_mesh.extraction_authorized:
			break
	site.stargate_mesh._on_extraction_entered(op1_site)
	await frames(8)

	# --- F. Playable SGC Debrief on ramp -> Level 27 wall & terminal -> file debrief
	var op1_home: PlayerController3D = home.players_container.get_node_or_null("1") as PlayerController3D
	check(op1_home != null and session.presented == home, "Returned to SGC presentation")
	check(session.expedition_phase == MissionSession.ExpeditionPhase.DEBRIEF_READY and session.result == -1,
		"Returnee stays playable in DEBRIEF_READY phase")
	check(op1_home.is_physics_processing(), "Returnee physics remains active so player can walk to Level 27")
	check("LEVEL 27 BRIEFING TERMINAL" in home.hud.objective_label.text, home.hud.objective_label.text)
	var intel_lbl: Label3D = home.find_child("IntelWallLabel", true, false) as Label3D
	check(intel_lbl != null and "EVIDENCE REACHED EARTH" in intel_lbl.text and "Naquadah Logistics" in intel_lbl.text,
		"Evidence wall updated with recovered intel: " + (intel_lbl.text if intel_lbl != null else ""))

	op1_home.global_position = Vector3(0.0, 5.55, 23.2)
	terminal.interact(op1_home)
	await frames(2)
	check(home.hud.expedition_panel.visible and "HOW NEXT ASSIGNMENT CHANGES" in home.hud.expedition_body_label.text,
		"Playable debrief modal states next-assignment impact")
	check(terminal.file_debrief(op1_home), "Debrief filed")
	await frames(3)
	check(session.result == 1 and home.mission_result == 1, "Mission concluded after debrief")
	check("EVIDENCE:" in home.hud.debrief_subtitle.text and "NEXT ASSIGNMENT:" in home.hud.debrief_subtitle.text,
		home.hud.debrief_subtitle.text)

	# --- G. Abort follow-up & clean retry verification
	var old_home: int = home.get_instance_id()
	check(net.request_restart_game(), "Retry requested")
	await launch(old_home)
	check(session.expedition_phase == MissionSession.ExpeditionPhase.AWAITING_ORDERS and session.result == -1,
		"Clean restart resets expedition state")
	session.abort_mission()
	await frames(3)
	check(session.result == 0 and session.was_aborted, "Abort ends mission with truthful follow-up")
	check("OPERATION ABORTED" in home.hud.debrief_title.text, home.hud.debrief_title.text)
	check("NONE" in home.hud.debrief_subtitle.text and "NEXT ASSIGNMENT:" in home.hud.debrief_subtitle.text,
		"Abort debrief shows none recovered & next assignment follow-up: " + home.hud.debrief_subtitle.text)

	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	main.queue_free()
	await frames(3)
	net.disconnect_game()
	print("PASS test_sprint56_sgc_expedition")
	await preload("res://tests/support/finish.gd").success(self)
