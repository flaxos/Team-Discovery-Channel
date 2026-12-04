extends SceneTree

const MISSION_SCENE_PATH := "res://scenes/mission/OffworldVillageMission.tscn"
const OUTPUT_DIR := "res://../build/ow2/captures"


func _init() -> void:
	call_deferred("run")


func _freeze_subtree(container: Node) -> void:
	if container == null:
		return
	for child: Node in container.get_children():
		child.set_process(false)
		child.set_physics_process(false)
		if child is CharacterBody3D:
			(child as CharacterBody3D).velocity = Vector3.ZERO


func _capture_view(
	camera: Camera3D,
	out_dir: String,
	filename: String,
	cam_pos: Vector3,
	look_target: Vector3,
	fov_deg: float = 70.0
) -> bool:
	camera.fov = fov_deg
	camera.global_position = cam_pos
	camera.look_at(look_target, Vector3.UP)
	for _i: int in range(6):
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img == null:
		push_error("ow2_capture: null viewport image for " + filename)
		return false
	var path: String = out_dir.path_join(filename)
	var err: Error = img.save_png(path)
	if err != OK:
		push_error("ow2_capture: failed saving %s (%s)" % [path, error_string(err)])
		return false
	print("Saved capture: " + path)
	return true


func _interior_shot_spec(instance_id: StringName) -> Dictionary:
	match instance_id:
		&"guardhouse_post":
			return {"cam": Vector3(-3.2, 1.9, 3.2), "target": Vector3(1.5, 0.9, -1.5)}
		&"guardhouse_barracks":
			return {"cam": Vector3(0.0, 2.0, 3.2), "target": Vector3(-0.8, 0.9, -1.5)}
		&"storehouse_cargo":
			return {"cam": Vector3(3.2, 1.9, 3.2), "target": Vector3(-1.5, 0.9, -1.5)}
		&"storehouse_generator":
			return {"cam": Vector3(-3.2, 2.0, 10.8), "target": Vector3(1.0, 1.0, 0.5)}
		&"outpost_command":
			return {"cam": Vector3(-2.8, 2.1, 10.6), "target": Vector3(5.5, 1.0, 1.0)}
		&"outpost_armoury":
			return {"cam": Vector3(-3.2, 2.0, 0.0), "target": Vector3(2.4, 0.9, 0.0)}
		_:
			return {"cam": Vector3(-3.0, 1.9, 3.0), "target": Vector3(1.5, 0.9, -1.5)}


func run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("ow2_capture.gd requires a graphical display (DISPLAY=:0.0), not --headless.")
		quit(1)
		return

	root.size = Vector2i(1440, 900)
	var output_dir: String = ProjectSettings.globalize_path(OUTPUT_DIR)
	var mkdir_err: Error = DirAccess.make_dir_recursive_absolute(output_dir)
	if mkdir_err != OK:
		push_error("ow2_capture: failed to create output dir %s: %s" % [output_dir, error_string(mkdir_err)])
		quit(1)
		return

	var packed: PackedScene = load(MISSION_SCENE_PATH) as PackedScene
	if packed == null:
		push_error("ow2_capture: failed to load " + MISSION_SCENE_PATH)
		quit(1)
		return

	var mission: ModularMission = packed.instantiate() as ModularMission
	if mission == null:
		push_error("ow2_capture: root is not ModularMission")
		quit(1)
		return
	root.add_child(mission)

	if mission.level == null or mission.outdoor == null:
		push_error("ow2_capture: missing Level or Exterior node")
		quit(1)
		return

	if not mission.level.ready_for_navigation and mission.level.last_errors.is_empty():
		await mission.level.navigation_ready
	if not mission.outdoor.ready_for_navigation and mission.outdoor.last_errors.is_empty():
		await mission.outdoor.navigation_ready
	if not mission.is_started and mission.setup_errors.is_empty():
		await mission.started

	if not mission.level.ready_for_navigation or not mission.level.last_errors.is_empty():
		push_error("ow2_capture: level assembly errors: " + str(mission.level.last_errors))
		quit(1)
		return
	if not mission.outdoor.ready_for_navigation or not mission.outdoor.last_errors.is_empty():
		push_error("ow2_capture: outdoor boundary errors: " + str(mission.outdoor.last_errors))
		quit(1)
		return
	if not mission.setup_errors.is_empty():
		push_error("ow2_capture: mission setup errors: " + str(mission.setup_errors))
		quit(1)
		return

	var hud: Node = mission.get_node_or_null("TacticalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	elif hud is CanvasItem:
		(hud as CanvasItem).visible = false
	var beacon: Node = mission.level.get_node_or_null("ObjectiveBeacon")
	if beacon is Node3D:
		(beacon as Node3D).visible = false

	mission.set_process(false)
	_freeze_subtree(mission.enemies)
	_freeze_subtree(mission.allies_container)

	var camera := Camera3D.new()
	camera.name = "CaptureCamera"
	camera.far = 300.0
	mission.add_child(camera)
	camera.current = true

	var ok := true

	# (a) Aerial overview shots
	ok = ok and await _capture_view(
		camera,
		output_dir,
		"01_aerial_village_overview.png",
		Vector3(-42.0, 46.0, 102.0),
		Vector3(0.0, 1.0, 32.0),
		68.0
	)
	ok = ok and await _capture_view(
		camera,
		output_dir,
		"02_aerial_plaza_reverse.png",
		Vector3(38.0, 38.0, -42.0),
		Vector3(0.0, 1.0, 10.0),
		65.0
	)

	# (b) gate_arrival sightline, forest trail corridor & Stargate/DHD clearing
	var arrival: Node3D = mission.outdoor.marker_node(&"gate_arrival")
	var arrival_pos: Vector3 = arrival.global_position if arrival != null else Vector3(0.0, 0.0, 88.5)
	ok = ok and await _capture_view(
		camera,
		output_dir,
		"03_gate_arrival_sightline.png",
		arrival_pos + Vector3(0.0, 1.65, 0.0),
		Vector3(-3.0, 2.0, 56.0),
		70.0
	)
	ok = ok and await _capture_view(
		camera,
		output_dir,
		"04_stargate_dhd_pad.png",
		Vector3(10.5, 4.4, 80.5),
		Vector3(1.0, 2.0, 94.0),
		70.0
	)
	ok = ok and await _capture_view(
		camera,
		output_dir,
		"04b_forest_trail_corridor.png",
		Vector3(-7.0, 2.4, 66.0),
		Vector3(4.0, 1.6, 36.0),
		70.0
	)

	# (c) Plaza props/cover + every configured exterior doorway threshold
	ok = ok and await _capture_view(
		camera,
		output_dir,
		"05_plaza_props_and_cover.png",
		Vector3(12.0, 3.8, 22.0),
		Vector3(-3.0, 1.2, 6.0),
		70.0
	)

	for dw: Dictionary in mission.outdoor.configured_doorways():
		var inst_id: StringName = dw["instance"]
		var sock_id: StringName = dw["socket"]
		var mod: LevelModule = mission.level.get_node_or_null(str(inst_id)) as LevelModule
		if mod == null:
			push_error("ow2_capture: missing module " + str(inst_id))
			ok = false
			continue
		var sock_meta: LevelSocketDefinition = mod.definition.socket(sock_id) if mod.definition != null else null
		if sock_meta == null:
			push_error("ow2_capture: missing socket %s/%s" % [inst_id, sock_id])
			ok = false
			continue
		var sock_world: Transform3D = mod.global_transform * sock_meta.local_transform
		var outward: Vector3 = -sock_world.basis.z
		outward.y = 0.0
		outward = outward.normalized()
		var side: Vector3 = Vector3(-outward.z, 0.0, outward.x)
		var cam_pos: Vector3 = sock_world.origin + outward * 4.8 + side * 2.1 + Vector3(0.0, 2.1, 0.0)
		var look_pos: Vector3 = sock_world.origin + Vector3(0.0, 1.25, 0.0)
		var fname: String = "06_doorway_%s_%s.png" % [inst_id, sock_id]
		ok = ok and await _capture_view(camera, output_dir, fname, cam_pos, look_pos, 70.0)

	# (d) Interiors across all 6 rooms
	if mission.level.layout != null:
		for item: LevelModuleInstance in mission.level.layout.instances:
			var mod: LevelModule = mission.level.get_node_or_null(str(item.id)) as LevelModule
			if mod == null:
				push_error("ow2_capture: missing interior module " + str(item.id))
				ok = false
				continue
			var spec: Dictionary = _interior_shot_spec(item.id)
			var cam_local: Vector3 = spec["cam"]
			var tgt_local: Vector3 = spec["target"]
			var cam_world: Vector3 = mod.global_transform * cam_local
			var tgt_world: Vector3 = mod.global_transform * tgt_local
			ok = ok and await _capture_view(
				camera,
				output_dir,
				"07_interior_%s.png" % [item.id],
				cam_world,
				tgt_world,
				75.0
			)

	# (e) Perimeter boundary corners
	ok = ok and await _capture_view(
		camera,
		output_dir,
		"08_perimeter_nw_corner.png",
		Vector3(-34.0, 16.0, -30.0),
		Vector3(-56.0, 3.0, -52.0),
		70.0
	)
	ok = ok and await _capture_view(
		camera,
		output_dir,
		"09_perimeter_ne_corner.png",
		Vector3(34.0, 16.0, -30.0),
		Vector3(56.0, 3.0, -52.0),
		70.0
	)
	ok = ok and await _capture_view(
		camera,
		output_dir,
		"10_perimeter_sw_corner.png",
		Vector3(-34.0, 16.0, 86.0),
		Vector3(-56.0, 3.0, 106.0),
		70.0
	)
	ok = ok and await _capture_view(
		camera,
		output_dir,
		"11_perimeter_se_corner.png",
		Vector3(34.0, 16.0, 86.0),
		Vector3(56.0, 3.0, 106.0),
		70.0
	)

	if not ok:
		push_error("ow2_capture: one or more captures failed")
		quit(1)
		return

	print("PASS OW-2 captures written to " + output_dir)
	await preload("res://tests/support/finish.gd").success(self)
