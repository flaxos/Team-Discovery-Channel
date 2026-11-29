extends SceneTree
## Headless contract proof for OW-0 (decision D-006):
## Separate exterior terrain scene joins an enclosed modular LevelLayout strictly at declared
## doorways without relaxing interior enclosure validation, sharing one NavigationServer3D map
## for bidirectional outdoor <-> interior traversal (including 2 km two-world offset).

const MISSION_SCENE := "res://scenes/mission/OutdoorGateSiteMission.tscn"
const BUNKER_LAYOUT := "res://resources/levels/outdoor_gate_site_bunker.tres"
const MISSION_DEF := "res://resources/missions/outdoor_gate_site.tres"
const ROOM04_DEF := "res://resources/level_modules/Room04Chamber.tres"
const Wheel := preload("res://scripts/ui/RadialCommandWheel.gd")


func _init() -> void:
	call_deferred(&"_run")


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _run() -> void:
	# 1. Interior layout remains a 100% pure, sealed modular LevelLayout.
	var layout := load(BUNKER_LAYOUT) as LevelLayout
	assert(layout != null, "Bunker layout loads")
	assert(LevelLayoutValidator.validate(layout).is_empty(), "Bunker layout passes pure interior validation")

	var sealed := LevelAssembly.new()
	sealed.layout = layout
	root.add_child(sealed)
	if not sealed.ready_for_navigation:
		await sealed.navigation_ready
	assert(sealed.ready_for_navigation and sealed.last_errors.is_empty(), "Sealed bunker bakes with zero errors: %s" % [sealed.last_errors])
	var south_cap := sealed.get_node("bunker_entry/Structure/PortalClosures/south") as StaticBody3D
	assert(south_cap != null and south_cap.collision_layer == 1, "Unopened bunker_entry/south remains sealed in pure interior mode")
	sealed.queue_free()
	await _frames(3)

	# 2. Invalid exterior portal declarations are rejected cleanly.
	var bad_portal := LevelAssembly.new()
	bad_portal.layout = layout
	bad_portal.register_exterior_portal(&"bunker_entry", &"north", true)  # already connected indoors
	root.add_child(bad_portal)
	await _frames(8)
	assert(not bad_portal.ready_for_navigation, "Already-connected interior socket cannot be declared exterior")
	assert(not bad_portal.last_errors.is_empty(), "Reports exterior portal error")
	bad_portal.queue_free()
	await _frames(3)

	# 3. MissionDefinition rejects exterior objectives/patrols when exterior_markers is empty.
	var bad_def := (load(MISSION_DEF) as MissionDefinition).duplicate(true) as MissionDefinition
	bad_def.exterior_markers = PackedStringArray()
	var def_errors := bad_def.validate()
	assert(not def_errors.is_empty(), "MissionDefinition rejects undeclared exterior markers")

	# 4. Verify live OW-0 boundary contract at origin AND at 2 km world offset (D-002 / GT-1).
	for world_offset: Vector3 in [Vector3.ZERO, Vector3(2000.0, 0.0, 0.0)]:
		var mission := (load(MISSION_SCENE) as PackedScene).instantiate() as ModularMission
		mission.position = world_offset
		root.add_child(mission)
		if not mission.is_started:
			await mission.started
		await _frames(4)

		assert(mission.setup_errors.is_empty(), "Outdoor mission starts with zero setup errors at %s: %s" % [world_offset, mission.setup_errors])
		assert(mission.level.ready_for_navigation, "Interior LevelAssembly ready")
		assert(mission.outdoor != null and mission.outdoor.ready_for_navigation, "OutdoorBoundary ready")
		assert(mission.outdoor.last_errors.is_empty(), "OutdoorBoundary zero errors: %s" % [mission.outdoor.last_errors])
		assert(mission.outdoor.navigation != null and mission.outdoor.navigation.get_navigation_map() == mission.level.navigation_map, "Exterior NavigationRegion3D shares LevelAssembly navigation_map")
		assert(mission.outdoor.doorway_link != null and mission.outdoor.doorway_link.get_navigation_map() == mission.level.navigation_map, "OutdoorDoorwayLink shares navigation_map")

		# Declared doorway is open with a runtime ModularDoor; other unconnected sockets stay sealed.
		var open_cap := mission.level.get_node("bunker_entry/Structure/PortalClosures/south") as StaticBody3D
		var sealed_east_cap := mission.level.get_node("bunker_entry/Structure/PortalClosures/east") as StaticBody3D
		assert(open_cap.collision_layer == 0, "Declared exterior doorway portal closure opened")
		assert(sealed_east_cap.collision_layer == 1, "Undeclared exterior socket stays sealed")
		var ext_door := mission.outdoor.exterior_door()
		assert(ext_door != null and not ext_door.locked, "Exterior doorway mounts unlocked ModularDoor")

		# Round-trip navigation across the doorway boundary.
		var arrival := mission.outdoor.marker_position(&"gate_arrival")
		var bunker_entry := mission.level.marker(&"bunker_entry", &"entry")
		var bunker_cmd := mission.level.marker(&"bunker_command", &"entry")
		var path_in := mission.level.local_path(arrival, bunker_cmd)
		var path_out := mission.level.local_path(bunker_cmd, arrival)
		assert(not path_in.is_empty() and path_in[-1].distance_to(bunker_cmd) < 0.65, "Continuous outdoor -> interior path reaches bunker_command")
		assert(not path_out.is_empty() and path_out[-1].distance_to(arrival) < 0.65, "Continuous interior -> outdoor path returns to gate_arrival")

		# Live NPC steering (LevelNavigator) crosses doorway, triggers ModularDoor, and returns outside.
		var mover := (load("res://scenes/entities/JaffaGuard.tscn") as PackedScene).instantiate() as JaffaAI
		mover.name = "OW0NavProbe"
		mover.profile = JaffaAI.Profile.SENTRY
		mover.position = mission.enemies.to_local(mission.outdoor.marker_position(&"bunker_threshold") + Vector3(0.0, 0.05, 0.0))
		mission.enemies.add_child(mover)
		await _frames(3)
		var nav := LevelNavigator.new(mover, mission.level)
		var reached_inside := false
		for _step in range(360):
			var next_pt := nav.next_position(bunker_entry, 1.0 / 60.0)
			var delta_v := next_pt - mover.global_position
			delta_v.y = 0.0
			if delta_v.length_squared() > 0.001:
				mover.velocity = delta_v.normalized() * 5.0
				mover.move_and_slide()
			await physics_frame
			if mover.global_position.distance_to(bunker_entry) < 1.1:
				reached_inside = true
				break
		assert(reached_inside, "AI steered by LevelNavigator crosses outdoor threshold through exterior ModularDoor into bunker_entry")
		assert(ext_door.is_open, "Crossing doorway opened ExteriorDoor ModularDoor")

		nav.reset()
		var returned_outside := false
		var threshold := mission.outdoor.marker_position(&"bunker_threshold")
		for _step in range(360):
			var next_pt := nav.next_position(threshold, 1.0 / 60.0)
			var delta_v := next_pt - mover.global_position
			delta_v.y = 0.0
			if delta_v.length_squared() > 0.001:
				mover.velocity = delta_v.normalized() * 5.0
				mover.move_and_slide()
			await physics_frame
			if mover.global_position.distance_to(threshold) < 1.1:
				returned_outside = true
				break
		assert(returned_outside, "AI steered by LevelNavigator returns from bunker_entry back out to exterior terrain")

		mission.queue_free()
		await _frames(5)

	await _test_multi_building_validation_and_enclosure()
	await _test_async_failure_emits_navigation_ready()
	await _test_mission_definition_multi_building()
	await _test_multi_building_traversal_and_ai_reroute()
	await _test_outdoor_squad_orders()

	print("PASS test_ow0_outdoor_boundary")
	quit(0)


func _make_instance(id_val: StringName, mod_def: LevelModuleDefinition, pos: Vector2) -> LevelModuleInstance:
	var inst := LevelModuleInstance.new()
	inst.id = id_val
	inst.module = mod_def
	inst.deck = &"deck0"
	inst.position = pos
	inst.quarter_turn = 0
	return inst


func _make_connection(
	from_inst: StringName,
	from_sock: StringName,
	to_inst: StringName,
	to_sock: StringName,
	state_val: String = "door",
	sec_id: StringName = &""
) -> LevelModuleConnection:
	var conn := LevelModuleConnection.new()
	conn.from_instance = from_inst
	conn.from_socket = from_sock
	conn.to_instance = to_inst
	conn.to_socket = to_sock
	conn.state = state_val
	conn.security_id = sec_id
	return conn


func _build_multi_building_layout(with_security: bool = false) -> LevelLayout:
	var room04 := load(ROOM04_DEF) as LevelModuleDefinition
	assert(room04 != null, "Room04Chamber definition loads")
	var layout := LevelLayout.new()
	layout.schema_version = 1
	layout.decks = {"deck0": 0.0}
	layout.instances = [
		_make_instance(&"bldg_a_entry", room04, Vector2(0.0, 0.0)),
		_make_instance(&"bldg_a_back", room04, Vector2(0.0, -8.0)),
		_make_instance(&"bldg_b_entry", room04, Vector2(16.0, 0.0)),
		_make_instance(&"bldg_b_vault", room04, Vector2(16.0, -8.0)),
	]
	layout.connections = [
		_make_connection(&"bldg_a_entry", &"north", &"bldg_a_back", &"south"),
		_make_connection(
			&"bldg_b_entry",
			&"north",
			&"bldg_b_vault",
			&"south",
			"security_door" if with_security else "door",
			&"vault_lock" if with_security else &""
		),
	]
	layout.entry_instance = &"bldg_a_entry"
	layout.entry_marker = &"entry"
	layout.destination_instance = &"bldg_b_vault"
	layout.destination_marker = &"entry"
	return layout


func _add_box_body(parent: Node3D, body_name: String, pos: Vector3, box_size: Vector3, groups: Array[StringName] = []) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	for grp: StringName in groups:
		body.add_to_group(grp)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = box_size
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)
	return body


func _build_multi_building_rig(
	layout: LevelLayout,
	doorways_cfg: Array[Dictionary],
	world_offset: Vector3 = Vector3.ZERO,
	block_east_landing: bool = false
) -> Dictionary:
	var host := Node3D.new()
	host.name = "MultiBuildingRig"
	host.position = world_offset

	var level := LevelAssembly.new()
	level.name = "Level"
	level.layout = layout
	host.add_child(level)

	var outdoor := OutdoorBoundary.new()
	outdoor.name = "Exterior"
	outdoor.level_path = NodePath("../Level")
	outdoor.doorway_instance = &""
	outdoor.doorway_socket = &""
	outdoor.arrival_marker = &"gate_arrival"
	outdoor.exterior_sector_id = "EXTERIOR_VILLAGE"
	outdoor.exterior_bounds = AABB(Vector3(-12.0, -4.0, -9.0), Vector3(40.0, 24.0, 30.0))
	outdoor.doorways = doorways_cfg

	var terrain := Node3D.new()
	terrain.name = "Terrain"
	outdoor.add_child(terrain)
	_add_box_body(terrain, "SouthPlaza", Vector3(8.0, -0.2, 12.0), Vector3(36.0, 0.4, 16.0))
	_add_box_body(terrain, "Breezeway", Vector3(8.0, -0.2, -2.0), Vector3(8.0, 0.4, 12.0))

	if block_east_landing:
		_add_box_body(terrain, "BlockingWall", Vector3(5.6, 0.7, 0.0), Vector3(2.2, 1.4, 2.2))

	var cover_root := Node3D.new()
	cover_root.name = "Cover"
	outdoor.add_child(cover_root)
	_add_box_body(cover_root, "PlazaBarricade", Vector3(8.0, 0.55, 8.0), Vector3(2.4, 1.1, 1.2), [&"cover", &"exterior_cover"])

	var markers := Node3D.new()
	markers.name = "Markers"
	outdoor.add_child(markers)
	var arrival := Marker3D.new()
	arrival.name = "gate_arrival"
	arrival.position = Vector3(8.0, 0.0, 12.0)
	markers.add_child(arrival)
	var plaza_mid := Marker3D.new()
	plaza_mid.name = "plaza_mid"
	plaza_mid.position = Vector3(8.0, 0.0, 6.0)
	markers.add_child(plaza_mid)

	host.add_child(outdoor)
	return {"host": host, "level": level, "outdoor": outdoor}


func _test_multi_building_validation_and_enclosure() -> void:
	var layout := _build_multi_building_layout()
	# 1. Pure-interior validator rejects disconnected buildings by default.
	var strict_errs := LevelLayoutValidator.validate(layout)
	assert(str(strict_errs).contains("Disconnected instance"), "Pure-interior validation strictly rejects multi-building layout: %s" % [strict_errs])

	# 2. Partial exterior_portals still rejects orphaned Building B.
	var partial_portals := PackedStringArray(["bldg_a_entry/south"])
	var partial_errs := LevelLayoutValidator.validate(layout, true, partial_portals)
	assert(str(partial_errs).contains("Disconnected instance: bldg_b_entry"), "Partial exterior_portals rejects orphaned Building B: %s" % [partial_errs])

	# 3. Full exterior_portals passes LevelLayoutValidator.
	var full_portals := PackedStringArray(["bldg_a_entry/south", "bldg_a_entry/east", "bldg_b_entry/south"])
	var valid_errs := LevelLayoutValidator.validate(layout, true, full_portals)
	assert(valid_errs.is_empty(), "Multi-building layout with valid exterior portals validates: %s" % [valid_errs])

	# 4. Bare LevelAssembly without OutdoorBoundary fails validate_and_bake().
	var bare_level := LevelAssembly.new()
	bare_level.layout = layout
	root.add_child(bare_level)
	await _frames(6)
	assert(not bare_level.ready_for_navigation and not bare_level.last_errors.is_empty(), "Bare multi-building LevelAssembly rejects missing exterior portals")
	bare_level.queue_free()
	await _frames(3)

	# 5. LevelEnclosureValidator runs strictly sealed BEFORE _open_exterior_portals().
	var tampered_level := LevelAssembly.new()
	tampered_level.layout = layout
	LevelAssembler.assemble(layout, tampered_level)
	tampered_level.register_exterior_portal(&"bldg_a_entry", &"south", true)
	tampered_level.register_exterior_portal(&"bldg_a_entry", &"east", true)
	tampered_level.register_exterior_portal(&"bldg_b_entry", &"south", true)
	root.add_child(tampered_level)
	await physics_frame
	var undeclared_cap := tampered_level.get_node("bldg_b_vault/Structure/PortalClosures/east") as StaticBody3D
	undeclared_cap.collision_layer = 0
	await _frames(8)
	assert(not tampered_level.ready_for_navigation, "Tampered undeclared cap fails LevelEnclosureValidator before opening exterior portals")
	assert(tampered_level.exterior_door(&"bldg_a_entry", &"south") == null, "Exterior doors are not spawned when enclosure validation fails")
	tampered_level.queue_free()
	await _frames(3)

	# 6. OutdoorBoundary rejects orphaned Building B when bldg_b_entry/south is omitted.
	var orphan_rig := _build_multi_building_rig(
		layout,
		[{"instance": &"bldg_a_entry", "socket": &"south"}]
	)
	var orphan_host := orphan_rig["host"] as Node3D
	var orphan_outdoor := orphan_rig["outdoor"] as OutdoorBoundary
	root.add_child(orphan_host)
	await _frames(15)
	assert(not orphan_outdoor.ready_for_navigation and not orphan_outdoor.last_errors.is_empty(), "OutdoorBoundary rejects orphaned Building B")
	orphan_host.queue_free()
	await _frames(4)

	# 7. OutdoorBoundary rejects blocked secondary doorway landing.
	var blocked_rig := _build_multi_building_rig(
		layout,
		[
			{"instance": &"bldg_a_entry", "socket": &"south"},
			{"instance": &"bldg_a_entry", "socket": &"east"},
			{"instance": &"bldg_b_entry", "socket": &"south"},
		],
		Vector3.ZERO,
		true
	)
	var blocked_host := blocked_rig["host"] as Node3D
	var blocked_outdoor := blocked_rig["outdoor"] as OutdoorBoundary
	root.add_child(blocked_host)
	if blocked_outdoor.last_errors.is_empty() and not blocked_outdoor.ready_for_navigation:
		await blocked_outdoor.navigation_ready
	assert(not blocked_outdoor.ready_for_navigation and not blocked_outdoor.last_errors.is_empty(), "OutdoorBoundary rejects blocked secondary doorway threshold")
	blocked_host.queue_free()
	await _frames(4)


func _connect_outdoor_signal(outdoor: OutdoorBoundary) -> Array:
	var signaled := [false]
	outdoor.navigation_ready.connect(func() -> void: signaled[0] = true, CONNECT_ONE_SHOT)
	return signaled


func _wait_signal_flag(signaled: Array, max_frames: int = 180) -> bool:
	for _i in range(max_frames):
		if signaled[0]:
			return true
		await physics_frame
	return signaled[0]


func _test_async_failure_emits_navigation_ready() -> void:
	# (a) Disabled exterior socket (allows(sock) == false) fails asynchronously in _open_exterior_portals()
	#     with OutdoorBoundary attached; must emit navigation_ready without hanging or leaking ObjectDB.
	var disabled_layout := _build_multi_building_layout()
	disabled_layout.instance(&"bldg_a_entry").available_sockets = [&"north", &"east"]
	var disabled_rig := _build_multi_building_rig(
		disabled_layout,
		[
			{"instance": &"bldg_a_entry", "socket": &"south"},
			{"instance": &"bldg_a_entry", "socket": &"east"},
			{"instance": &"bldg_b_entry", "socket": &"south"},
		]
	)
	var disabled_host := disabled_rig["host"] as Node3D
	var disabled_level := disabled_rig["level"] as LevelAssembly
	var disabled_outdoor := disabled_rig["outdoor"] as OutdoorBoundary
	var disabled_sig := _connect_outdoor_signal(disabled_outdoor)
	root.add_child(disabled_host)
	assert(await _wait_signal_flag(disabled_sig), "OutdoorBoundary emits navigation_ready promptly on disabled exterior socket")
	assert(not disabled_level.ready_for_navigation and not disabled_level.last_errors.is_empty(), "LevelAssembly records error on disabled exterior socket: %s" % [disabled_level.last_errors])
	assert(not disabled_outdoor.ready_for_navigation and not disabled_outdoor.last_errors.is_empty(), "OutdoorBoundary fails cleanly with errors on disabled exterior socket: %s" % [disabled_outdoor.last_errors])
	disabled_host.queue_free()
	await _frames(4)

	# (b) Malformed doorways dictionary types ({"instance": 123, "socket": null}) both alongside
	#     valid portals and standalone must fail promptly with descriptive errors and zero leaks.
	for raw_list: Array in [
		[
			{"instance": &"bldg_a_entry", "socket": &"south"},
			{"instance": &"bldg_b_entry", "socket": &"south"},
			{"instance": 123, "socket": null},
		],
		[
			{"instance": 123, "socket": null},
		],
	]:
		var bad_doorways: Array[Dictionary] = []
		bad_doorways.assign(raw_list)
		var malformed_layout := _build_multi_building_layout()
		var malformed_rig := _build_multi_building_rig(malformed_layout, bad_doorways)
		var malformed_host := malformed_rig["host"] as Node3D
		var malformed_outdoor := malformed_rig["outdoor"] as OutdoorBoundary
		var malformed_sig := _connect_outdoor_signal(malformed_outdoor)
		root.add_child(malformed_host)
		assert(await _wait_signal_flag(malformed_sig), "OutdoorBoundary emits navigation_ready promptly on malformed doorways dict: %s" % [bad_doorways])
		assert(not malformed_outdoor.ready_for_navigation and not malformed_outdoor.last_errors.is_empty(), "OutdoorBoundary rejects malformed doorways dict with descriptive errors: %s" % [malformed_outdoor.last_errors])
		malformed_host.queue_free()
		await _frames(4)

	# (c) Tampered undeclared interior cap causes async LevelEnclosureValidator failure while
	#     OutdoorBoundary is attached; both LevelAssembly and OutdoorBoundary must resume and fail cleanly.
	var enc_layout := _build_multi_building_layout()
	var enc_rig := _build_multi_building_rig(
		enc_layout,
		[
			{"instance": &"bldg_a_entry", "socket": &"south"},
			{"instance": &"bldg_b_entry", "socket": &"south"},
		]
	)
	var enc_host := enc_rig["host"] as Node3D
	var enc_level := enc_rig["level"] as LevelAssembly
	var enc_outdoor := enc_rig["outdoor"] as OutdoorBoundary
	var enc_sig := _connect_outdoor_signal(enc_outdoor)
	root.add_child(enc_host)
	await physics_frame
	var enc_undeclared_cap := enc_level.get_node("bldg_b_vault/Structure/PortalClosures/east") as StaticBody3D
	enc_undeclared_cap.collision_layer = 0
	assert(await _wait_signal_flag(enc_sig), "OutdoorBoundary emits navigation_ready promptly on async LevelEnclosureValidator failure")
	assert(not enc_level.ready_for_navigation and not enc_level.last_errors.is_empty(), "LevelAssembly records enclosure failure: %s" % [enc_level.last_errors])
	assert(not enc_outdoor.ready_for_navigation and not enc_outdoor.last_errors.is_empty(), "OutdoorBoundary fails cleanly on async enclosure failure: %s" % [enc_outdoor.last_errors])
	assert(enc_level.exterior_door(&"bldg_a_entry", &"south") == null, "Exterior doors are not spawned when attached enclosure validation fails")
	enc_host.queue_free()
	await _frames(4)

	# (d) OutdoorBoundary ordered before LevelAssembly in child order still wakes on async failure.
	var reordered_layout := _build_multi_building_layout()
	reordered_layout.instance(&"bldg_a_entry").available_sockets = [&"north", &"east"]
	var reordered_rig := _build_multi_building_rig(
		reordered_layout,
		[
			{"instance": &"bldg_a_entry", "socket": &"south"},
			{"instance": &"bldg_a_entry", "socket": &"east"},
			{"instance": &"bldg_b_entry", "socket": &"south"},
		]
	)
	var reordered_host := reordered_rig["host"] as Node3D
	var reordered_outdoor := reordered_rig["outdoor"] as OutdoorBoundary
	reordered_host.move_child(reordered_outdoor, 0)
	var reordered_sig := _connect_outdoor_signal(reordered_outdoor)
	root.add_child(reordered_host)
	assert(await _wait_signal_flag(reordered_sig), "Reordered OutdoorBoundary before LevelAssembly emits navigation_ready promptly on failure")
	assert(not reordered_outdoor.ready_for_navigation and not reordered_outdoor.last_errors.is_empty(), "Reordered OutdoorBoundary reports errors cleanly: %s" % [reordered_outdoor.last_errors])
	reordered_host.queue_free()
	await _frames(4)


func _test_mission_definition_multi_building() -> void:
	var layout := _build_multi_building_layout(true)
	var def := MissionDefinition.new()
	def.title = "Multi-Building Outpost"
	def.layout = layout
	def.exterior_markers = PackedStringArray(["gate_arrival"])

	var obj_a := MissionObjective.new()
	obj_a.id = &"recon_a"
	obj_a.kind = "reach"
	obj_a.room = &"bldg_a_back"
	obj_a.marker = &"entry"
	var obj_b := MissionObjective.new()
	obj_b.id = &"recon_b"
	obj_b.kind = "reach"
	obj_b.room = &"bldg_b_vault"
	obj_b.marker = &"entry"
	var obj_ext := MissionObjective.new()
	obj_ext.id = &"extract"
	obj_ext.kind = "extract"
	obj_ext.room = &"exterior"
	obj_ext.marker = &"gate_arrival"
	def.objectives = [obj_a, obj_b, obj_ext]

	var release_trig := MissionTrigger.new()
	release_trig.id = &"unlock_vault"
	release_trig.condition = "objective_completed"
	release_trig.objective_id = &"recon_a"
	release_trig.action = "release_door"
	release_trig.security_id = &"vault_lock"
	def.triggers = [release_trig]

	assert(not def.validate().is_empty(), "MissionDefinition rejects multi-building layout without exterior_portals")

	def.exterior_portals = PackedStringArray(["bldg_a_entry/south"])
	assert(not def.validate().is_empty(), "MissionDefinition rejects orphaned Building B with partial exterior_portals")

	def.exterior_portals = PackedStringArray(["bldg_a_entry/south", "bldg_a_entry/east", "bldg_b_entry/south"])
	var ok_errs := def.validate()
	assert(ok_errs.is_empty(), "MissionDefinition validates multi-building layout + triggers when bridged: %s" % [ok_errs])

	var bad_lock := def.duplicate(true) as MissionDefinition
	bad_lock.triggers = []
	var lock_trig := MissionTrigger.new()
	lock_trig.id = &"lock_vault"
	lock_trig.condition = "objective_completed"
	lock_trig.objective_id = &"recon_a"
	lock_trig.action = "lock_door"
	lock_trig.security_id = &"vault_lock"
	bad_lock.triggers = [lock_trig]
	assert(str(bad_lock.validate()).contains("Lock trigger permanently blocks objective"), "MissionDefinition detects lock_door permanently blocking multi-building objective")


func _test_multi_building_traversal_and_ai_reroute() -> void:
	var doorways_cfg: Array[Dictionary] = [
		{"instance": &"bldg_a_entry", "socket": &"south"},
		{"instance": &"bldg_a_entry", "socket": &"east"},
		{"instance": &"bldg_b_entry", "socket": &"south"},
	]
	for world_offset: Vector3 in [Vector3.ZERO, Vector3(2000.0, 0.0, 0.0)]:
		var layout := _build_multi_building_layout()
		var rig := _build_multi_building_rig(layout, doorways_cfg, world_offset)
		var host := rig["host"] as Node3D
		var level := rig["level"] as LevelAssembly
		var outdoor := rig["outdoor"] as OutdoorBoundary
		root.add_child(host)
		if not outdoor.ready_for_navigation:
			await outdoor.navigation_ready
		await _frames(3)

		assert(level.ready_for_navigation and level.last_errors.is_empty(), "Multi-building level ready at %s: %s" % [world_offset, level.last_errors])
		assert(outdoor.ready_for_navigation and outdoor.last_errors.is_empty(), "Multi-building OutdoorBoundary ready at %s: %s" % [world_offset, outdoor.last_errors])
		assert(outdoor.doorway_links.size() == 3, "Three NavigationLink3D bridges created")
		assert(outdoor.doorway_link == outdoor.doorway_links[0], "Primary doorway_link points to first link")
		assert(outdoor.exterior_doors().size() == 3 and outdoor.exterior_door() != null, "Three ModularDoor nodes mounted and OW-1 exterior_door() preserved")

		# Verify only the 3 declared portals opened; undeclared caps remain sealed.
		assert((level.get_node("bldg_a_entry/Structure/PortalClosures/south") as StaticBody3D).collision_layer == 0)
		assert((level.get_node("bldg_a_entry/Structure/PortalClosures/east") as StaticBody3D).collision_layer == 0)
		assert((level.get_node("bldg_b_entry/Structure/PortalClosures/south") as StaticBody3D).collision_layer == 0)
		assert((level.get_node("bldg_a_entry/Structure/PortalClosures/west") as StaticBody3D).collision_layer == 1)
		assert((level.get_node("bldg_b_entry/Structure/PortalClosures/east") as StaticBody3D).collision_layer == 1)
		assert((level.get_node("bldg_b_vault/Structure/PortalClosures/east") as StaticBody3D).collision_layer == 1)

		var arrival := outdoor.marker_position(&"gate_arrival")
		var a_back := level.marker(&"bldg_a_back", &"entry")
		var b_vault := level.marker(&"bldg_b_vault", &"entry")
		for pair: Array in [[arrival, a_back], [a_back, b_vault], [b_vault, arrival], [b_vault, a_back]]:
			var p := level.local_path(pair[0], pair[1])
			assert(not p.is_empty() and p[-1].distance_to(pair[1]) < 0.65, "Round-trip path succeeds at %s: %s -> %s" % [world_offset, pair[0], pair[1]])

		if world_offset == Vector3.ZERO:
			var door_south := outdoor.exterior_door(&"bldg_a_entry", &"south")
			var door_east := outdoor.exterior_door(&"bldg_a_entry", &"east")
			door_south.is_security = true
			door_south.set_locked(true)

			var mover := (load("res://scenes/entities/JaffaGuard.tscn") as PackedScene).instantiate() as JaffaAI
			mover.name = "OW2RerouteProbe"
			mover.profile = JaffaAI.Profile.SENTRY
			mover.position = level.marker(&"bldg_a_entry", &"entry") + Vector3(0.0, 0.05, 2.5)
			host.add_child(mover)
			await _frames(3)
			mover.set_physics_process(false)

			# Locked south door forces _reroute_around_locked_doors() out unlocked east door to gate_arrival.
			var nav := LevelNavigator.new(mover, level)
			var reached_arrival := false
			for _step in range(720):
				var next_pt := nav.next_position(arrival, 1.0 / 60.0)
				assert(nav.status != "blocked_door", "LevelNavigator reroutes via east exterior door instead of failing on locked south door")
				var dv := next_pt - mover.global_position
				dv.y = 0.0
				if dv.length_squared() > 0.001:
					mover.velocity = dv.normalized() * 5.0
					mover.move_and_slide()
				await physics_frame
				if mover.global_position.distance_to(arrival) < 1.2:
					reached_arrival = true
					break
			assert(reached_arrival, "AI steered by LevelNavigator reroutes out unlocked east door to exterior gate_arrival (status=%s, pos=%s)" % [nav.status, mover.global_position])
			assert(not door_south.is_open, "Locked south door stayed closed during reroute")

			# Continue across exterior into Building B vault.
			nav.reset()
			var reached_b_vault := false
			for _step in range(720):
				var next_pt := nav.next_position(b_vault, 1.0 / 60.0)
				assert(nav.status != "blocked_door")
				var dv := next_pt - mover.global_position
				dv.y = 0.0
				if dv.length_squared() > 0.001:
					mover.velocity = dv.normalized() * 5.0
					mover.move_and_slide()
				await physics_frame
				if mover.global_position.distance_to(b_vault) < 1.2:
					reached_b_vault = true
					break
			assert(reached_b_vault, "AI steered by LevelNavigator crosses exterior into Building B vault (status=%s, pos=%s)" % [nav.status, mover.global_position])

			# Locking both doors on Building A reports blocked_door when targeting exterior.
			door_east.is_security = true
			door_east.set_locked(true)
			mover.global_position = level.marker(&"bldg_a_entry", &"entry") + Vector3(0.0, 0.05, 0.0)
			await _frames(2)
			nav.reset()
			nav.next_position(arrival, 1.0 / 60.0)
			assert(nav.status == "blocked_door" and nav.blocked_door != null, "Locking all exits reports blocked_door")

			# Flanking from Building B into Building A with south unlocked chooses alternate exterior doorway (east).
			door_south.set_locked(false)
			door_east.set_locked(false)
			mover.global_position = level.marker(&"bldg_b_entry", &"entry") + Vector3(0.0, 0.05, 0.0)
			await _frames(2)
			nav.reset()
			var flank_route := nav.plan_flank(level.marker(&"bldg_a_entry", &"entry"))
			assert(not flank_route.is_empty() and "exterior" in flank_route, "LevelNavigator.plan_flank() routes across exterior using alternate Building A doorway: %s" % [flank_route])

		host.queue_free()
		await _frames(5)


func _test_outdoor_squad_orders() -> void:
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	net.player_name = "Colonel"
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	assert(net.host_game(0) == OK)
	assert(net.set_mission(SGCNetworkManager.MISSION_OUTDOOR_GATE_SITE))
	(main.current_lobby as LobbyUI)._on_start_game_pressed()

	var mission: ModularMission = null
	for _i in range(900):
		if main.current_gate_room is ModularMission:
			mission = main.current_gate_room as ModularMission
			break
		await _frames(1)
	assert(mission != null, "OutdoorGateSiteMission launched for squad order test")
	if not mission.is_started:
		await mission.started
	await _frames(4)
	for enemy in mission.enemies.get_children():
		enemy.queue_free()
	await _frames(3)

	var player := mission.players_container.get_node("1") as PlayerController3D
	var airman1 := mission.allies_container.get_node("Support1") as SGCAirmanAI
	var airman2 := mission.allies_container.get_node("Support2") as SGCAirmanAI
	assert(player != null and airman1 != null and airman2 != null, "Player and Airmen active outdoors")
	player.health_component.current_health = 1000000.0

	var ext_anchors := LevelNavigator.room_tactical_anchors(mission.level, &"exterior_gate_site")
	assert(ext_anchors.any(func(a: Dictionary) -> bool: return str(a.type) == "cover"), "Exterior tactical anchors include exterior_cover")
	assert(ext_anchors.any(func(a: Dictionary) -> bool: return str(a.type) == "doorway_jamb"), "Exterior tactical anchors include doorway_jamb")
	assert(ext_anchors.any(func(a: Dictionary) -> bool: return str(a.type) == "rally"), "Exterior tactical anchors include markers/rally")

	# 1. Outdoor Move To open ground (away from cover > 4.5 m -> rally point near clicked spot)
	var plaza_open := Vector3(0.0, 0.0, 23.5)
	var move_res := mission.apply_airman_order(player, Wheel.CMD_MOVE_TO_COVER, plaza_open, null)
	assert("MOVE TO RALLY POINT" in str(move_res.get("message", "")), "Outdoor open-ground CMD_MOVE_TO_COVER succeeds: %s" % [move_res])
	assert((move_res["point"] as Vector3).distance_to(plaza_open) < 2.0, "Outdoor CMD_MOVE_TO_COVER targets clicked plaza spot")

	# 2. Outdoor Hold Corner behind exterior_cover boulder
	var boulder := mission.outdoor.get_node("Cover/BoulderLowWest") as StaticBody3D
	var hold_res := mission.apply_airman_order(player, Wheel.CMD_HOLD_CORNER, boulder.global_position, null)
	assert("HOLD COVER" in str(hold_res.get("message", "")), "Outdoor CMD_HOLD_CORNER behind exterior_cover succeeds: %s" % [hold_res])

	# 3. Outdoor Regroup On Me
	var regroup_res := mission.apply_airman_order(player, Wheel.CMD_REGROUP_ON_ME, player.global_position, null)
	assert("SQUAD RALLY" in str(regroup_res.get("message", "")), "Outdoor CMD_REGROUP_ON_ME succeeds: %s" % [regroup_res])
	assert(airman1.current_state == SGCAirmanAI.State.ORDER_MOVE and airman2.current_state == SGCAirmanAI.State.ORDER_MOVE, "Both Airmen move to outdoor rally points")

	# 4. Indoor Move To still works across exterior doorway
	var indoor_pt := mission.level.marker(&"bunker_entry", &"entry")
	var indoor_res := mission.apply_airman_order(player, Wheel.CMD_MOVE_TO_COVER, indoor_pt, null)
	assert("BUNKER ENTRY" in str(indoor_res.get("message", "")), "Indoor CMD_MOVE_TO_COVER remains intact from outdoors: %s" % [indoor_res])

	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	main.queue_free()
	await _frames(5)
	net.disconnect_game()
