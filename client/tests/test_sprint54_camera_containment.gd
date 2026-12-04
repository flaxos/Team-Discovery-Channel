extends SceneTree
## Drives the production player camera through live SGC and offworld collision.
const TICK := 1.0 / 60.0
const SOLID := 1 | 128
const MISSION := SGCNetworkManager.MISSION_TRAVEL_INFILTRATION

var player: PlayerController3D
var capture_dir := ""
var baseline := false
var failures := 0


func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--baseline":
			baseline = true
		elif arg.begins_with("--capture="):
			capture_dir = arg.trim_prefix("--capture=")
	call_deferred("run")


func frames(count: int) -> void:
	for i in range(count):
		await physics_frame


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func face(yaw: float, feet: Vector3) -> void:
	player.global_position = feet
	player.rotation.y = yaw


func segment_hit(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, SOLID, [player.get_rid()])
	query.hit_from_inside = true
	return player.get_world_3d().direct_space_state.intersect_ray(query)


func view_blocker() -> String:
	var camera := player.camera
	var head := player.global_position + Vector3.UP * (1.05 if player.is_crouching else 1.44)
	var size := camera.get_viewport().get_visible_rect().size
	var samples: Array[Vector2] = [
		size * 0.5, Vector2.ZERO, Vector2(size.x, 0), Vector2(0, size.y), size
	]
	var hit := segment_hit(head, camera.global_position)
	if not hit.is_empty():
		return str(hit.collider.name)
	for pixel in samples:
		hit = segment_hit(head, camera.project_position(pixel, camera.near))
		if not hit.is_empty():
			return str(hit.collider.name)
	return ""


func record_frame(label: String, index: int) -> void:
	if capture_dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png(capture_dir.path_join("%s-%03d.png" % [label, index])) == OK,
		"write camera capture")


func sweep(label: String, start: Vector3, end: Vector3, yaw: float, turn: float) -> Dictionary:
	var hits := {}
	for i in range(32):
		var progress := float(i) / 31.0
		face(yaw + sin(progress * TAU) * turn, start.lerp(end, progress))
		player._update_camera_and_occlusion(TICK)
		var blocker := view_blocker()
		if not blocker.is_empty():
			hits[blocker] = int(hits.get(blocker, 0)) + 1
		if not capture_dir.is_empty():
			await record_frame(label, i)
		else:
			await frames(1)
	print("%s: obstructed camera samples %s; final camera %s" % [
		label, hits, player.camera.global_position
	])
	check(hits.is_empty() != baseline, "%s near-plane containment" % label)
	return hits


func require_clear(label: String) -> void:
	var blocker := view_blocker()
	check(blocker.is_empty(), "%s: camera crosses %s" % [label, blocker])


func box(parent: Node3D, label: String, position: Vector3, size: Vector3, layer: int = 1) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = layer
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	parent.add_child(body)
	body.global_position = position
	return body


func check_close_camera(home: GateRoom) -> void:
	var feet := Vector3(100, 0, -100)
	face(0.0, feet)
	player.apply_transport_arrival(feet)
	var camera := player.camera
	var wide_view := camera.global_position
	var size := camera.get_viewport().get_visible_rect().size
	var corner := camera.project_position(Vector2(size.x, 0), camera.near)
	var probe := box(home, "NearPlaneCorner", corner, Vector3.ONE * 0.018, 128)
	await frames(2)
	check(segment_hit(feet + Vector3.UP * 1.44, wide_view).is_empty(),
		"Near-plane corner fixture leaves the center path clear")
	check(view_blocker() == str(probe.name), "Near-plane corner fixture crosses only the edge of the view")
	player._update_camera_and_occlusion(TICK)
	require_clear("near plane edge")
	check(camera.global_position.z < wide_view.z - 0.025, "Near-plane-sized sweep sees an edge-only blocker")
	probe.queue_free()
	await frames(2)

	var target := box(home, "AimBackdrop", feet + Vector3(0, 0, -20), Vector3(12, 10, 0.1))
	var blocker := box(home, "RearWall", feet + Vector3(0, 1.5, 0.65), Vector3(6, 4, 0.2), 0)
	var actor := box(home, "ActorLayerFixture", feet + Vector3(0.4, 1.5, 2), Vector3(1, 2, 0.4), 4)
	var area := Area3D.new()
	area.collision_layer = 1
	var sensor_shape := CollisionShape3D.new()
	var sensor := BoxShape3D.new()
	sensor.size = Vector3(3, 3, 0.5)
	sensor_shape.shape = sensor
	area.add_child(sensor_shape)
	home.add_child(area)
	area.global_position = feet + Vector3(0, 1.5, 2.5)
	await frames(2)
	player.apply_transport_arrival(feet)
	check(camera.global_position.is_equal_approx(wide_view), "World triggers and actor layers leave the shoulder view clear")
	actor.queue_free()
	area.queue_free()
	await frames(2)
	var wide_aim := player._calculate_auto_y_aim_target()
	var wide_basis := camera.global_basis
	blocker.collision_layer = 1
	await frames(1)
	player._update_camera_and_occlusion(TICK)
	require_clear("first tick after rear wall closes")
	check(camera.global_position.z - feet.z < 0.55, "Camera retracts immediately to the playable side")
	var close_aim := player._calculate_auto_y_aim_target()
	var aim_shift := wide_aim.distance_to(close_aim)
	check(camera.global_basis.is_equal_approx(wide_basis) and aim_shift < 1.2,
		"Camera translation preserves aim direction with bounded 20 m reticle parallax")
	print("20 m fixed-direction aim shift: %.3f m" % aim_shift)

	check(player.current_player_alpha < 0.2, "Close fallback clears the reticle on the retraction tick")
	player.switch_slot(2)
	player._process_aim()
	var weapon := player.current_weapon
	var muzzle := weapon.muzzle_point.global_position
	var cover_pos := muzzle.move_toward(player.current_aim_target, 0.75)
	var cover := box(home, "MuzzleCover", cover_pos, Vector3(0.40, 0.26, 0.30))
	await frames(2)
	player._process_aim()
	check(player.current_aim_target.is_equal_approx(close_aim), "Camera reticle clears low cover")
	var shot_hit: Array[Node] = []
	weapon.fired.connect(func(_origin: Vector3, _dir: Vector3, _point: Vector3, hit: Node) -> void:
		shot_hit.append(hit), CONNECT_ONE_SHOT)
	check(weapon.try_fire(0.0) and shot_hit == [cover], "The real muzzle trace hits intervening low cover")

	var recovery: Array[float] = []
	for rate: int in [30, 60, 120]:
		blocker.collision_layer = 1
		await frames(1)
		player.apply_transport_arrival(feet)
		var retracted := camera.global_position.z
		blocker.collision_layer = 0
		await frames(1)
		player._update_camera_and_occlusion(1.0 / rate)
		check(camera.global_position.z > retracted and camera.global_position.z < wide_view.z,
			"First recovery tick eases at %d updates/s" % rate)
		for i in range(floori(rate * 0.2) - 1):
			player._update_camera_and_occlusion(1.0 / rate)
		recovery.append(camera.global_position.z - feet.z)
	check(recovery.max() - recovery.min() < 0.015, "Camera recovery agrees after 200 ms at 30, 60 and 120 updates/s")
	print("Camera boom after 200 ms recovery at 30/60/120 updates/s: %s m" % [recovery])

	blocker.collision_layer = 1
	await frames(1)
	player.apply_transport_arrival(feet)
	var tight_view := camera.global_position
	player.set_cctv_camera(feet + Vector3(20, 10, 20), feet, 50.0)
	player._update_camera_and_occlusion(TICK)
	check(camera.global_position.is_equal_approx(feet + Vector3(20, 10, 20)), "CCTV still uses its authored feed")
	player.clear_cctv_camera()
	require_clear("first frame after CCTV exit")
	check(camera.global_position.is_equal_approx(tight_view), "CCTV exit resets the gameplay pose immediately")
	player.add_screen_shake(1.0)
	player.apply_transport_arrival(feet + Vector3(15, 0, 0))
	require_clear("first frame after rings arrival")
	check(is_zero_approx(player.trauma) and is_equal_approx(camera.global_position.z, wide_view.z),
		"Rings arrival clears shake and obstruction history")
	for node: Node3D in [cover, target, blocker]:
		node.queue_free()
	await frames(2)


func check_sgc_geometry(home: GateRoom) -> void:
	var stairs := home.get_node("SGCMap/SpiralStairs") as Node3D
	check(stairs.has_method("path_point"), "production spiral stair exists")
	var stair_start: Vector3 = stairs.call("path_point", 0.15)
	face(0.0, stair_start + Vector3.UP * 0.05)
	player.apply_transport_arrival(player.global_position)
	for i in range(48):
		var t := lerpf(0.15, 0.85, float(i) / 47.0)
		var step: Vector3 = stairs.call("path_point", t)
		face(t * TAU * 2.0, step + Vector3.UP * 0.05)
		player._update_camera_and_occlusion(TICK)
		require_clear("SGC spiral step %d" % i)
	await frames(1)

	var feet := Vector3(1.7, 5.52, 8.29)
	face(PI, feet)
	player.is_crouch_toggled = true
	player._process_cover_and_peeking(0.1, Vector3.ZERO)
	player.is_aiming_down_sights = true
	player.ads_zoom_distance = PlayerController3D.ADS_MAX_ZOOM
	player.apply_transport_arrival(feet)
	home.toggle_observation_shutters(true)
	seed(54)
	for i in range(85):
		face(PI + sin(i * 0.62) * 0.48, feet + Vector3(0.06 * sin(i * 0.16), 0, 0))
		player.ads_pitch_rad = sin(i * 0.41) * deg_to_rad(35.0)
		player.add_screen_shake(1.0)
		player._update_camera_and_occlusion(TICK)
		require_clear("SGC crouched ADS, fast turns and closing shutter tick %d" % i)
		await frames(1)
	check(home.is_observation_shutters_closed and not home.is_animating_observation_shutters,
		"Real observation shutters completed closure")
	player.ads_pitch_rad = 0.0
	player.ads_blend = 0.0
	player.is_aiming_down_sights = false
	player.is_crouch_toggled = false
	player._process_cover_and_peeking(0.1, Vector3.ZERO)

	var lift := home.get_node("SGCElevator") as SGCElevator
	face(PI, lift.cabin.global_position)
	player.apply_transport_arrival(lift.cabin.global_position)
	lift.sync_move_elevator(27)
	for i in range(350):
		face(PI, lift.cabin.global_position + Vector3.UP * 0.05)
		player._update_camera_and_occlusion(TICK)
		require_clear("SGC lift and moving doors tick %d" % i)
		if not lift.is_moving:
			break
		await frames(1)
	check(lift.current_floor == 27, "Real elevator completed Level 28 to Level 27 travel")
	print("SGC spiral, closing shutter, moving lift, crouched ADS and maximum trauma checked")


func check_door(door: ModularDoor, inward: Vector3, yaw: float) -> void:
	var feet := door.global_position + inward * 1.05 + Vector3.UP * 0.025
	face(yaw, feet)
	door._apply_open(true)
	await frames(1)
	player.apply_transport_arrival(feet)
	var open_view := player.camera.global_position
	require_clear("open Goa'uld doorway")
	door._apply_open(false)
	await frames(1)
	player._update_camera_and_occlusion(TICK)
	require_clear("first tick after Goa'uld door closes")
	check((player.camera.global_position - open_view).dot(inward) > 0.25,
		"Closing the real door retracts the camera through the previously open portal")
	for i in range(18):
		face(yaw + i * PI / 17.0, feet)
		player._update_camera_and_occlusion(TICK)
		require_clear("Goa'uld corridor corner turn %d" % i)
	face(yaw + PI, feet)
	player.ads_blend = 1.0
	player.is_aiming_down_sights = true
	player.apply_transport_arrival(feet)
	check(player.aimed_interactable() == door, "The resolved ADS sightline selects the real door")
	player._try_interact()
	check(door.is_open, "Player interaction opens the targeted Goa'uld door")
	player.is_aiming_down_sights = false
	print("Goa'uld portal, immediate door retraction, corridor corner and targeted interaction checked")


func check_arrival(destination: GateRoom, label: String) -> void:
	await frames(2)
	player = destination.players_container.get_node("1") as PlayerController3D
	var blockers := {}
	var samples := 0
	while player.is_emerging_from_wormhole:
		var blocker := view_blocker()
		if not blocker.is_empty():
			blockers[blocker] = true
		samples += 1
		await frames(1)
	print("%s gate arrival: %d samples, obstructed by %s" % [label, samples, blockers])
	if not baseline:
		check(samples > 0 and blockers.is_empty(), "%s gate arrival near plane" % label)
	player.set_physics_process(false)


func check_outdoor(net: SGCNetworkManager, main: MainGameCoordinator) -> void:
	net.disconnect_game()
	await frames(3)
	check(net.host_game(0) == OK, "Outdoor fixture local host")
	check(net.set_mission(SGCNetworkManager.MISSION_TRAVEL_OUTDOOR_SITE), "Select outdoor gate site")
	(main.current_lobby as LobbyUI)._on_start_game_pressed()
	await frames(5)
	var home := main.current_gate_room as GateRoom
	var site := main.current_site as ModularMission
	if not site.is_started:
		await site.started
	await frames(5)
	var session := main.session
	await session.travel_player(home.players_container.get_node("1") as PlayerController3D, home)
	await check_arrival(site, "outdoor offworld")

	var clearing := site.to_global(Vector3(0, 0.06, 24.0))
	face(0.0, clearing)
	player.tps_zoom_distance = PlayerController3D.TPS_MAX_ZOOM
	player.apply_transport_arrival(clearing)
	require_clear("open outdoor clearing")
	check(is_equal_approx(player.camera.position.z, PlayerController3D.TPS_MAX_ZOOM),
		"Outdoor clearing permits the full wide view")
	var entry := site.level.marker(&"bunker_entry", &"entry")
	player.apply_transport_arrival(entry)
	require_clear("outdoor-to-bunker entry")
	await frames(5)
	var station := site.level.find_child("MissionInteract", true, false) as MissionInteractable
	player.apply_transport_arrival(station.global_position + Vector3(0, 0, -1.1))
	await frames(2)
	station.interact(player)
	await frames(2)
	player.apply_transport_arrival(site.outdoor.marker_position(&"gate_arrival"))
	await frames(6)
	check(site.objectives.is_complete(), "Outdoor bunker objectives unlock the return gate")
	# Keep the mission live long enough to sample the arriving camera before debrief freeze.
	session.place(42, site)
	site._spawn_player(42, SGCNetworkManager.CLASS_CARTER_TECH, entry)
	await session.travel_player(player, site)
	await check_arrival(home, "return to SGC")
	check(session.presented == home, "Returning camera belongs to the SGC presentation")
	print("Outdoor clearing, bunker entry, low-cover muzzle trace and return to SGC checked")


func run() -> void:
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	net.parse_cli_arguments(PackedStringArray(["--mission", MISSION]))
	var main := load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	if net.host_game(0) != OK:
		push_error("Could not start an isolated local host")
		quit(1)
		return
	(main.current_lobby as LobbyUI)._on_start_game_pressed()
	await frames(5)
	var home := main.current_gate_room as GateRoom
	var site := main.current_site as ModularMission
	if not site.is_started:
		await site.started
	await frames(5)
	player = home.players_container.get_node("1") as PlayerController3D
	player.set_physics_process(false)
	player.tps_zoom_distance = PlayerController3D.TPS_MAX_ZOOM
	face(PI, Vector3(-1.15, 5.52, 9.1))
	for i in range(20):
		player._update_camera_and_occlusion(TICK)
	await sweep("sgc-briefing-glass", Vector3(-1.15, 5.52, 9.1), Vector3(1.15, 5.52, 8.24), PI, 0.15)
	if not baseline and capture_dir.is_empty():
		await check_close_camera(home)
		await check_sgc_geometry(home)

	var gate: StargateRing = home.stargate_mesh
	gate.reserve_connection(false)
	gate.current_state = StargateRing.GateState.ACTIVE
	gate.authorize_extraction()
	gate._on_extraction_entered(player)
	await check_arrival(site, "offworld")
	player.tps_zoom_distance = PlayerController3D.TPS_MAX_ZOOM
	var door: ModularDoor
	var door_distance := INF
	for node in MissionWorld.in_group(site, &"modular_door"):
		var candidate := node as ModularDoor
		var distance := player.global_position.distance_squared_to(candidate.global_position)
		if distance < door_distance:
			door = candidate
			door_distance = distance
	check(door != null, "offworld door exists")
	var inward := door.global_basis.z
	var side := door.global_basis.x
	var yaw := atan2(-inward.x, -inward.z)
	var start := door.global_position + inward * 1.4 + Vector3.UP * 0.025
	face(yaw, start)
	for i in range(24):
		player._update_camera_and_occlusion(TICK)
	await sweep("offworld-door", start - side * 0.4, start + side * 0.4 - inward * 0.65, yaw, 0.16)
	if not baseline and capture_dir.is_empty():
		await check_door(door, inward, yaw)
		await check_outdoor(net, main)
	if failures == 0:
		print("PASS Sprint 54 camera containment" if not baseline else "REPRODUCED Sprint 54 camera clipping")
	quit(1 if failures > 0 else 0)
