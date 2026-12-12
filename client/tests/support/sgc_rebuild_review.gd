extends SceneTree
## Fixed comparison evidence. Static views are explicitly not a player walk.

var room: GateRoom
var camera: Camera3D
var output: String
var manifest: Dictionary = {}

func _init() -> void:
	call_deferred("run")

func option(key: String, fallback: String) -> String:
	var args := OS.get_cmdline_user_args()
	var i := args.find(key)
	return args[i + 1] if i >= 0 and i + 1 < args.size() else fallback

func frames(count: int) -> void:
	for i in range(count):
		await process_frame

func vector(v: Vector3) -> Array:
	return [v.x, v.y, v.z]

func write_json(path: String, data: Variant) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert(file != null, "Cannot write " + path)
	file.store_string(JSON.stringify(data, "\t") + "\n")

func run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Graphical Forward+ display required")
		quit(1)
		return
	output = option("--output", ProjectSettings.globalize_path("res://../build/sgc-rebuild/baseline"))
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(1440, 900)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var begun := Time.get_ticks_usec()
	room = load("res://scenes/main/SGCUATBase.tscn").instantiate() as GateRoom
	root.add_child(room)
	var map := room.get_node("SGCMap") as SGCMap
	await map.navigation_ready
	var cold_ms := float(Time.get_ticks_usec() - begun) / 1000.0
	room.set_process(false)
	room.get_node("TacticalHUD").hide()
	for shroud: Node in room.get_node("SectorShrouds").get_children():
		shroud.queue_free()
	room.sector_shrouds.clear()
	for actor: Node in room.find_children("*", "CharacterBody3D", true, false):
		actor.set_physics_process(false)
		actor.set_process(false)
		(actor as Node3D).hide()
	camera = Camera3D.new()
	room.add_child(camera)
	camera.current = true
	camera.fov = 75.0
	manifest = {
		"version": 1, "revision": option("--revision", "unrecorded"),
		"mission": "sgc_uat", "camera_kind": "fixed free camera; not player traversal",
		"engine": Engine.get_version_info(), "adapter": RenderingServer.get_video_adapter_name(),
		"renderer": ProjectSettings.get_setting("rendering/renderer/rendering_method"),
		"resolution": [1440, 900], "fov": camera.fov, "vsync": "disabled",
		"settle_frames": 90, "sample_frames": 90, "cold_scene_to_navigation_ms": cold_ms,
		"map_sha256": FileAccess.get_sha256("res://resources/maps/sgc.tres"),
		"navigation_sha256": FileAccess.get_sha256("res://resources/maps/sgc_navigation.res"),
		"views": [], "slots": [], "regions": [], "connections": []
	}
	for body: Node in map.get_children():
		if not body.has_meta("asset_slot"):
			continue
		var slot := body.get_meta("asset_slot") as SGCAssetSlot
		var row := {"id": str(slot.id), "dimensions": vector(slot.dimensions),
			"world_position": vector((body as Node3D).global_position),
			"world_transform": str((body as Node3D).global_transform),
			"style": str(slot.style_id), "status": slot.replacement_status,
			"visual": slot.visual_scene.resource_path if slot.visual_scene != null else "",
			"material": slot.pbr_material.resource_path if slot.pbr_material != null else ""}
		manifest.slots.append(row)
	for region in map.definition.regions:
		manifest.regions.append({"id": str(region.id), "floor": region.floor_number,
			"floor_y": map.definition.floor_y(region), "anchor": vector(region.anchor),
			"footprint": [region.footprint.position.x, region.footprint.position.y,
				region.footprint.size.x, region.footprint.size.y], "height": region.ceiling_height})
	for edge in map.definition.connections:
		manifest.connections.append({"id": str(edge.id), "from": str(edge.from_region),
			"to": str(edge.to_region), "kind": edge.kind})
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var views: Array[Dictionary] = [
		{"id": "gate-toward-ops", "at": Vector3(6, 2, -12), "to": Vector3(0, 5, 8)},
		{"id": "gate-wide", "at": Vector3(7, 2.0, 5.5), "to": Vector3(0, 4.3, -15)},
		{"id": "control", "at": Vector3(0, 3.1, 13), "to": Vector3(0, 4.3, -15)},
		{"id": "console-aisle", "at": Vector3(0, 3.15, 18), "to": Vector3(-2.2, 2.65, 14)},
		{"id": "briefing-reverse", "at": Vector3(4.8, 7.2, 23), "to": Vector3(0, 6.8, 10)},
		{"id": "office", "at": Vector3(10, 7.1, 19), "to": Vector3(15, 6.9, 14)},
		{"id": "spiral", "at": Vector3(-1, 8.8, 16), "to": Vector3(-4.5, 3.5, 11)},
		{"id": "east-corridor", "at": Vector3(23, 2.3, 5), "to": Vector3(23, 1.4, 18)},
		{"id": "west-join", "at": Vector3(-25, 1.7, 33), "to": Vector3(-10, 1.7, 33)},
		{"id": "connector-join", "at": Vector3(10, 1.7, 36), "to": Vector3(22, 1.7, 36)},
		{"id": "lift-28", "at": Vector3(29, 1.7, 18), "to": Vector3(37, 1.7, 18)},
		{"id": "lift-27", "at": Vector3(29, 7.2, 18), "to": Vector3(37, 7.2, 18)},
		{"id": "lift-26", "at": Vector3(29, 12.7, 18), "to": Vector3(37, 12.7, 18)},
		{"id": "support", "at": Vector3(17, 13.0, 23), "to": Vector3(12, 12.2, 15)},
		{"id": "storage", "at": Vector3(22, 12.7, 35), "to": Vector3(9, 12.3, 29)},
		{"id": "service-stair", "at": Vector3(32, 7.2, 26.2), "to": Vector3(32, 11.7, 36)},
		{"id": "service-room", "at": Vector3(28.5, 12.7, 36.5), "to": Vector3(28, 12.2, 28.5)},
		{"id": "briefing-board", "at": Vector3(1, 7.2, 20.5), "to": Vector3(0, 7.72, 25.7)},
		{"id": "armory", "at": Vector3(41, 1.7, 33), "to": Vector3(48, 1.6, 37)},
		{"id": "diagnostics", "at": Vector3(22, 1.7, 48), "to": Vector3(31, 1.5, 51)},
		{"id": "watch", "at": Vector3(-10, 7.2, 19), "to": Vector3(-18, 7.0, 15)}
	]
	var requested := option("--views", "")
	if not requested.is_empty():
		views = views.filter(func(view: Dictionary) -> bool: return view.id in requested.split(","))
	for alert: bool in [false, true]:
		room.set_emergency_lights(alert)
		room._process(0.2)
		for view in views:
			await capture(view, alert)
	room.toggle_control_window()
	room.toggle_observation_shutters(true)
	for i in range(100):
		await physics_frame
	room.set_emergency_lights(false)
	room._process(0.2)
	await capture(views[0].merged({"id": "both-shutters-sealed"}, true), false)
	room.set_emergency_lights(true)
	room._process(0.2)
	await capture(views[0].merged({"id": "both-shutters-sealed"}, true), true)
	room.toggle_control_window()
	room.toggle_observation_shutters(false)
	for i in range(100):
		await physics_frame
	room.set_emergency_lights(false)
	room._process(0.2)
	room.stargate_mesh.sync_gate_snapshot(
		StargateRing.GateState.ACTIVE, StargateRing.GateDirection.INBOUND, 7, false)
	for view in views:
		if view.id in ["gate-wide", "control", "briefing-reverse"]:
			await capture(view.merged({"id": view.id + "-gate-active"}, true), false)
	write_json(output.path_join("manifest.json"), manifest)
	print("SGC_REBUILD_REVIEW ", output)
	await preload("res://tests/support/finish.gd").success(self)

func capture(view: Dictionary, alert: bool) -> void:
	camera.position = view.at
	camera.look_at(view.to)
	await frames(90)
	var durations: Array[float] = []
	var gpu := 0.0
	var cpu := 0.0
	var previous := Time.get_ticks_usec()
	for i in range(90):
		await process_frame
		var now := Time.get_ticks_usec()
		durations.append(float(now - previous) / 1000.0)
		previous = now
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
	durations.sort()
	await RenderingServer.frame_post_draw
	var id: String = view.id + ("-alert" if alert else "-normal")
	assert(root.get_texture().get_image().save_png(output.path_join(id + ".png")) == OK)
	manifest.views.append({"id": id, "camera": vector(view.at), "target": vector(view.to),
		"p95_process_frame_ms": durations[85], "mean_render_gpu_ms": gpu / 90.0,
		"mean_render_cpu_ms": cpu / 90.0,
		"draws": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"visible_primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"texture_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)})
	print("CAPTURE ", id, " p95_ms=", durations[85])
