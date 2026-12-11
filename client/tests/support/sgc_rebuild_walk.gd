extends SceneTree
## Automated continuous collision traversal using the real operative camera.
## One initial placement only. Not human solo or co-op acceptance.

var room: GateRoom
var pawn: PlayerController3D
var nav: SGCNavigator
var output: String
var tick := 0
var image_count := 0
var trace: Array[Dictionary] = []
var last_position := Vector3.ZERO
var frame_times: Array[float] = []
var render_cpu_ms := 0.0
var render_gpu_ms := 0.0
var sample_started_usec := 0

func _init() -> void:
	call_deferred("run")

func option(key: String, fallback: String) -> String:
	var args := OS.get_cmdline_user_args()
	var i := args.find(key)
	return args[i + 1] if i >= 0 and i + 1 < args.size() else fallback

func run() -> void:
	output = option("--output", ProjectSettings.globalize_path("res://../build/sgc-rebuild/walk"))
	DirAccess.make_dir_recursive_absolute(output.path_join("frames"))
	root.size = Vector2i(1440, 900)
	var measure := "--measure-cost" in OS.get_cmdline_user_args()
	assert(not measure or "--no-frames" in OS.get_cmdline_user_args(), "Cost runs must exclude screenshot IO")
	if measure:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	net.selected_mission_id = SGCNetworkManager.MISSION_SGC_UAT
	var main := load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await process_frame
	assert(net.host_game(0) == OK)
	net.request_start_game()
	for i in range(1800):
		await process_frame
		if main.worlds().is_empty():
			continue
		room = main.worlds()[0] as GateRoom
		if room != null and room.players_container.has_node("1"):
			break
	assert(room != null and room.mission_id == "sgc_uat", "Lobby must dispatch non-hostile UAT")
	var map := room.get_node("SGCMap") as SGCMap
	if not map.ready_for_navigation:
		await map.navigation_ready
	pawn = room.players_container.get_node("1") as PlayerController3D
	pawn.set_physics_process(false)
	pawn.global_position = map.definition.region(&"STAGING").anchor + Vector3(0, 0.03, 0)
	pawn.velocity = Vector3.ZERO
	last_position = pawn.global_position
	sample_started_usec = Time.get_ticks_usec()
	pawn._reset_camera_follow()
	pawn.camera.current = true
	room.hud.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	nav = SGCNavigator.new(pawn)
	var alarm := "--alarm" in OS.get_cmdline_user_args()
	room.set_emergency_lights(alarm)
	await hold(60)
	await walk_to(map.definition.region(&"SUPPORT_LOBBY").anchor)
	await walk_to(Vector3(33, 11, 18))
	var lift := room.get_node("SGCElevator") as SGCElevator
	lift.call_elevator(26)
	await wait_lift(lift, 26)
	await walk_to(Vector3(37, 11, 18), true)
	lift.select_floor(27)
	await wait_lift(lift, 27)
	await walk_to(Vector3(33, 5.5, 17.5), true)
	for id: StringName in [&"UPPER_CORRIDOR", &"GENERALS_OFFICE", &"BRIEFING_ROOM", &"CONTROL_ROOM"]:
		await walk_to(map.definition.region(id).anchor)
		await hold(90)
	# The side connector enters the chamber; the sealed observation glass is never crossed.
	for id: StringName in [&"CONTROL_CONNECTOR", &"ELEVATOR_LOBBY", &"EAST_CORRIDOR", &"GATE_EAST_ACCESS", &"GATE_ROOM"]:
		await walk_to(map.definition.region(id).anchor)
		await hold(30)
	await walk_to(Vector3(0, 2, -11))
	await hold(120)
	for id: StringName in [&"GATE_WEST_ACCESS", &"WEST_CORRIDOR", &"WEST_SERVICE", &"WEST_FALLBACK", &"FALLBACK_HALLWAY", &"CONNECTOR_TUNNEL", &"ROUND_HALLWAY", &"ELEVATOR_LOBBY"]:
		await walk_to(map.definition.region(id).anchor)
		await hold(30)
	await walk_to(Vector3(33, 0, 18))
	lift.call_elevator(28)
	await wait_lift(lift, 28)
	await walk_to(Vector3(37, 0, 18), true)
	lift.select_floor(26)
	await wait_lift(lift, 26)
	await walk_to(Vector3(33, 11, 17.5), true)
	await walk_to(map.definition.region(&"STAGING").anchor)
	await hold(90)
	frame_times.sort()
	var cost := {}
	if measure and not frame_times.is_empty():
		cost = {"samples": frame_times.size(), "discarded_startup_ticks": 180,
			"p95_frame_ms": frame_times[ceili(frame_times.size() * 0.95) - 1],
			"mean_render_cpu_ms": render_cpu_ms / frame_times.size(),
			"mean_render_gpu_ms": render_gpu_ms / frame_times.size(),
			"texture_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),
			"vsync": "disabled", "screenshot_io": false}
	var file := FileAccess.open(output.path_join("walk.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"revision": option("--revision", "unrecorded"),
		"mission": "sgc_uat", "alarm": alarm, "camera": "production operative TPS with collision and fade",
		"movement": "automated navigator and move_and_slide; not human input acceptance",
		"initial_placements": 1, "physics_hz": 60, "video_fps": 15, "frames": image_count,
		"resolution": [1440, 900], "adapter": RenderingServer.get_video_adapter_name(), "cost": cost, "trace": trace}, "\t") + "\n")
	file.close()
	nav.reset()
	print("PASS SGC continuous player-camera walk ", output, " ticks=", tick, " images=", image_count)
	await preload("res://tests/support/finish.gd").success(self)

func walk_to(goal: Vector3, direct: bool = false) -> void:
	for i in range(3600):
		if pawn.global_position.distance_to(goal) < (0.15 if direct else 0.65):
			nav.reset()
			print("WALK arrived ", goal)
			return
		var target := goal if direct else nav.next_position(goal)
		var direction := target - pawn.global_position
		direction.y = 0
		await step(direction.normalized() if direction.length() > 0.01 else Vector3.ZERO)
	push_error("Continuous walk stuck at %s toward %s (%s)" % [pawn.global_position, goal, nav.status])
	quit(1)

func hold(count: int) -> void:
	for i in range(count):
		await step(Vector3.ZERO)

func wait_lift(lift: SGCElevator, floor_number: int) -> void:
	for i in range(1200):
		await step(Vector3.ZERO)
		if lift.current_floor == floor_number and not lift.is_moving:
			await hold(30)
			return
	push_error("Lift did not reach " + str(floor_number))
	quit(1)

func step(direction: Vector3) -> void:
	pawn.velocity.x = direction.x * 3.0
	pawn.velocity.z = direction.z * 3.0
	pawn.velocity.y = pawn.velocity.y - 9.8 / 60.0 if not pawn.is_on_floor() else 0.0
	if direction.length_squared() > 0.01:
		pawn.rotation.y = lerp_angle(pawn.rotation.y, atan2(-direction.x, -direction.z), 0.15)
	pawn.move_and_slide()
	assert(pawn.global_position.distance_to(last_position) < 0.3, "No mid-route placement or movement shortcut")
	last_position = pawn.global_position
	pawn._update_camera_and_occlusion(1.0 / 60.0)
	await physics_frame
	tick += 1
	var now := Time.get_ticks_usec()
	if tick > 180 and "--measure-cost" in OS.get_cmdline_user_args():
		frame_times.append(float(now - sample_started_usec) / 1000.0)
		render_cpu_ms += RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
		render_gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
	sample_started_usec = now
	if tick % 4 == 0 and "--no-frames" not in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		assert(image.save_jpg(output.path_join("frames/%06d.jpg" % image_count), 0.82) == OK)
		image_count += 1
	if tick % 60 == 0:
		var p := pawn.global_position
		var c := pawn.camera.global_position
		var rotation := pawn.camera.global_rotation
		trace.append({"tick": tick, "operative": [p.x, p.y, p.z], "camera": [c.x, c.y, c.z],
			"operative_yaw": pawn.rotation.y, "camera_rotation": [rotation.x, rotation.y, rotation.z], "fov": pawn.camera.fov,
			"region": str((room.get_node("SGCMap") as SGCMap).definition.region_at(p))})
