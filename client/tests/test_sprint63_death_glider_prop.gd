extends SceneTree
## Sprint 63 verification:
##   1. Canonical death_glider.glb inspection (LOD0/LOD1 tris, 6 sockets, 8.5x2.35x5.2m bounds, D-015 matte, mipmaps, shared cache, fallback).
##   2. Room19GliderBay + cargo_hangar assembly & nav bake + all 3 glider_bay_0..2 cradle clearances + under-wing "cover" colliders.
##   3. Local C4 sabotage state progression (INTACT -> ARMED -> SCUTTLED), C4Mount proxy interaction reach, & reset.
##   4. Live ENet multiplayer (port 19998): security rejections, authorized client C4 plant -> countdown -> scuttled, and late-joiner state snapshot.

const GLIDER_GLB := "res://assets/vehicles/death_glider.glb"
const GLIDER_SCENE := preload("res://scenes/props/DeathGliderProp.tscn")
const ENET_PORT := 19998

var _failures := 0


func _init() -> void:
	call_deferred(&"run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("FAIL test_sprint63_death_glider_prop: " + msg)
		_failures += 1


func run() -> void:
	await _test_glb_contract_and_fallback()
	await _test_hangar_integration_and_cover()
	await _test_local_sabotage_and_reset()
	await _test_multiplayer_sabotage_and_late_join()
	if _failures > 0:
		quit(1)
		return
	print("PASS Sprint 63 Death Glider GLB, Room19GliderBay prop & cover, C4 sabotage replication and late-join")
	await preload("res://tests/support/finish.gd").success(self)


func _test_glb_contract_and_fallback() -> void:
	var scene := RuntimeGLB.load_scene(GLIDER_GLB)
	check(scene != null, "RuntimeGLB loads death_glider.glb")
	if scene == null:
		return

	var lod0 := scene.find_child("GliderHull_LOD0", true, false) as MeshInstance3D
	var lod1 := scene.find_child("GliderHull_LOD1", true, false) as MeshInstance3D
	check(lod0 != null and lod0.mesh is ArrayMesh, "GliderHull_LOD0 exists as ArrayMesh")
	check(lod1 != null and lod1.mesh is ArrayMesh, "GliderHull_LOD1 exists as ArrayMesh")

	var tris0 := _tri_count(lod0.mesh as ArrayMesh) if lod0 != null else 0
	var tris1 := _tri_count(lod1.mesh as ArrayMesh) if lod1 != null else 0
	check(tris0 > 500 and tris0 <= 18000, "LOD0 tris (%d) within (500, 18000]" % tris0)
	check(tris1 > 100 and tris1 <= 5500 and tris1 < tris0, "LOD1 tris (%d) < LOD0 (%d) and <= 5500" % [tris1, tris0])

	var expected_sockets := {
		&"CanopyCore": Vector3(0.0, 1.55, -0.35),
		&"MuzzleLeft": Vector3(-1.35, 0.42, -2.25),
		&"MuzzleRight": Vector3(1.35, 0.42, -2.25),
		&"ThrusterLeft": Vector3(-0.95, 0.78, 2.35),
		&"ThrusterRight": Vector3(0.95, 0.78, 2.35),
		&"C4Mount": Vector3(0.0, 0.72, -1.55),
	}
	for sock: StringName in expected_sockets:
		var node := scene.find_child(str(sock), true, false) as Node3D
		check(node != null, "GLB contains socket " + str(sock))
		if node != null:
			check(node.position.distance_to(expected_sockets[sock]) < 0.05,
				"Socket %s position %s == %s" % [str(sock), str(node.position), str(expected_sockets[sock])])
	scene.free()

	# Measure cold load vs cached reuse across docked DeathGliderProp instances
	var t0 := Time.get_ticks_usec()
	var g1 := GLIDER_SCENE.instantiate() as DeathGliderProp
	root.add_child(g1)
	var cold_us := Time.get_ticks_usec() - t0

	var t1 := Time.get_ticks_usec()
	var g2 := GLIDER_SCENE.instantiate() as DeathGliderProp
	root.add_child(g2)
	var cached_us := Time.get_ticks_usec() - t1

	check(g1.using_glb and g2.using_glb, "DeathGliderProp loads GLB")
	check(g1.lod0_mesh != null and g2.lod0_mesh != null, "Both props build GliderHull_LOD0")
	check(g1.lod0_mesh.mesh == g2.lod0_mesh.mesh, "ArrayMesh resource is shared via session cache")
	check(g1.lod1_mesh != null and g1.lod1_mesh.mesh == g2.lod1_mesh.mesh, "LOD1 ArrayMesh is also shared")

	var sm := g1.lod0_mesh.mesh.surface_get_material(0) as StandardMaterial3D
	check(sm != null, "GLB hull material is StandardMaterial3D")
	if sm != null:
		check(is_zero_approx(sm.metallic), "D-015 metallic is clamped to 0.0")
		var alb := sm.albedo_texture as ImageTexture
		check(alb != null and alb.get_image() != null and alb.get_image().has_mipmaps(),
			"Runtime albedo texture has generated mipmaps")

	var aabb := g1.get_visual_aabb()
	check(absf(aabb.size.x - 8.5) < 0.15 and absf(aabb.size.y - 2.35) < 0.15 and absf(aabb.size.z - 5.2) < 0.15,
		"Measured bounds %s match 8.5x2.35x5.2m contract" % str(aabb.size))

	check(g1.lod0_mesh.visible and not g1.lod1_mesh.visible, "Default mode displays LOD0")
	g1.set_lod_mode(false)
	check(not g1.lod0_mesh.visible and g1.lod1_mesh.visible, "set_lod_mode(false) switches cleanly to LOD1")
	g1.set_lod_mode(true)
	check(g1.lod0_mesh.visible and not g1.lod1_mesh.visible, "set_lod_mode(true) restores LOD0")

	var fb := GLIDER_SCENE.instantiate() as DeathGliderProp
	fb.model_path = "res://assets/vehicles/does_not_exist.glb"
	root.add_child(fb)
	check(not fb.using_glb and fb.fallback_visual.visible, "Missing GLB exercises FallbackVisual cleanly")

	print("GLIDER_METRICS lod0_tris=%d lod1_tris=%d cold_ms=%.2f cached_ms=%.2f size=%s" % [
		tris0, tris1, cold_us / 1000.0, cached_us / 1000.0, str(aabb.size),
	])
	g1.queue_free()
	g2.queue_free()
	fb.queue_free()
	await _frames(2)


func _test_hangar_integration_and_cover() -> void:
	var req := {
		"version": 1,
		"create": {"theme_id": "goauld", "decks": {"deck0": 0}},
		"operations": [
			{"op": "place", "id": "hangar", "module_id": "room19", "preset_id": "cargo_hangar", "at": [0, 0]},
			{"op": "endpoint", "kind": "entry", "id": "hangar"},
			{"op": "endpoint", "kind": "destination", "id": "hangar"},
		],
	}
	var res := LevelAuthoring.transact(null, req)
	check(bool(res.get("ok", false)), "Room19+cargo_hangar transact ok: %s" % str(res.get("errors")))
	var layout := res.layout as LevelLayout

	var assembly := LevelAssembly.new()
	assembly.layout = layout
	root.add_child(assembly)
	if not assembly.bake_finished:
		await assembly.navigation_ready
	check(assembly.last_errors.is_empty(), "Room19+cargo_hangar assemble cleanly: %s" % str(assembly.last_errors))
	check(assembly.ready_for_navigation, "Room19+cargo_hangar ready_for_navigation true")

	var glider := assembly.get_node_or_null("hangar/Attachments/Interactions/cargo/vehicle_clearance") as DeathGliderProp
	check(glider != null, "cargo_hangar mounts DeathGliderProp at cargo/vehicle_clearance")
	if glider != null:
		var cover_bodies: Array[String] = []
		for child: Node in glider.find_children("*", "StaticBody3D", true, false):
			if child.is_in_group(&"cover"):
				cover_bodies.append(child.name)
		check("HullCollision" in cover_bodies and "WingCoverLeft" in cover_bodies and "WingCoverRight" in cover_bodies,
			"DeathGliderProp exposes hull & under-wing cover colliders: %s" % str(cover_bodies))
		var c4_proxy := glider.get_socket(&"C4Mount")
		check(c4_proxy != null and c4_proxy.is_in_group(&"interactable"),
			"C4Mount proxy joins interactable group when intact")

	# Verify DeathGliderProp envelope (8.5x2.35x5.2m) fits every Room19 glider_bay_0..2 clearance
	var room19_def := LevelCatalogue.module_by_id(&"room19")
	for bay_id: String in ["glider_bay_0", "glider_bay_1", "glider_bay_2"]:
		var clearance: AABB = room19_def.equipment_clearances.get(bay_id, AABB())
		check(clearance.size.x >= 8.5 and clearance.size.y >= 2.35 and clearance.size.z >= 5.2,
			"Room19 %s clearance %s encloses DeathGliderProp (8.5x2.35x5.2)" % [bay_id, str(clearance.size)])

	assembly.queue_free()
	await _frames(2)


func _test_local_sabotage_and_reset() -> void:
	var glider := GLIDER_SCENE.instantiate() as DeathGliderProp
	glider.fuse_seconds = 0.2
	root.add_child(glider)
	var actor := Node3D.new()
	actor.name = "LocalOperative"
	actor.position = Vector3(0.0, 0.0, -3.5)
	root.add_child(actor)

	check(glider.sabotage_state == DeathGliderProp.SabotageState.INTACT, "Starts INTACT")
	check(glider.is_in_group(&"interactable"), "Starts in interactable group")
	# Player at -3.5m uses C4Mount proxy or interact() seamlessly within 4.5m reach
	glider.get_socket(&"C4Mount").call(&"interact", actor)
	check(glider.sabotage_state == DeathGliderProp.SabotageState.ARMED, "Planting C4 via C4Mount proxy arms glider")
	check(glider.planted_c4_visual.visible, "PlantedC4Visual becomes visible on arming")
	check(not glider.is_in_group(&"interactable"), "Armed glider leaves interactable group")

	for _i: int in range(30):
		await physics_frame
		if glider.sabotage_state == DeathGliderProp.SabotageState.SCUTTLED:
			break
	check(glider.sabotage_state == DeathGliderProp.SabotageState.SCUTTLED, "Fuse expiration transitions to SCUTTLED")
	check(not glider.planted_c4_visual.visible and glider.damage_visual.visible,
		"SCUTTLED swaps C4 visual for DamageVisual")
	check(glider.lod0_mesh.material_override != null, "SCUTTLED applies charred hull override")

	glider.reset_sabotage()
	check(glider.sabotage_state == DeathGliderProp.SabotageState.INTACT and not glider.damage_visual.visible,
		"reset_sabotage restores INTACT cleanly")
	check(glider.lod0_mesh.material_override == null and glider.is_in_group(&"interactable"),
		"reset_sabotage clears charred override and restores interactable group")

	actor.queue_free()
	glider.queue_free()
	await _frames(2)


func _test_multiplayer_sabotage_and_late_join() -> void:
	var host_root := Node3D.new()
	host_root.name = "GliderHost"
	root.add_child(host_root)
	var client_root := Node3D.new()
	client_root.name = "GliderClient"
	root.add_child(client_root)

	var host_api := SceneMultiplayer.new()
	var client_api := SceneMultiplayer.new()
	set_multiplayer(host_api, host_root.get_path())
	set_multiplayer(client_api, client_root.get_path())

	var host_peer := ENetMultiplayerPeer.new()
	check(host_peer.create_server(ENET_PORT) == OK, "Create ENet test server on %d" % ENET_PORT)
	host_api.multiplayer_peer = host_peer
	var client_peer := ENetMultiplayerPeer.new()
	check(client_peer.create_client("127.0.0.1", ENET_PORT) == OK, "Create ENet test client")
	client_api.multiplayer_peer = client_peer

	for _i: int in range(600):
		await process_frame
		if client_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			break
	check(client_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED, "ENet peer connects")

	var host_glider := GLIDER_SCENE.instantiate() as DeathGliderProp
	host_glider.name = "Glider"
	host_glider.fuse_seconds = 0.25
	host_root.add_child(host_glider)

	var client_glider := GLIDER_SCENE.instantiate() as DeathGliderProp
	client_glider.name = "Glider"
	client_glider.fuse_seconds = 0.25
	client_root.add_child(client_glider)
	await _frames(25)

	# Out-of-reach & imposter rejections
	var remote_actor := Node3D.new()
	remote_actor.name = "ClientOperative"
	remote_actor.set_multiplayer_authority(client_peer.get_unique_id())
	remote_actor.position = Vector3(0.0, 0.0, -3.5)
	host_root.add_child(remote_actor)

	var mirror_actor := Node3D.new()
	mirror_actor.name = "ClientOperative"
	mirror_actor.position = Vector3(0.0, 0.0, -3.5)
	client_root.add_child(mirror_actor)

	var imposter := Node3D.new()
	imposter.name = "Imposter"
	imposter.position = Vector3(0.0, 0.0, -3.5)
	host_root.add_child(imposter)

	client_glider.request_plant_c4.rpc_id(1, NodePath("../Imposter"))
	await _frames(20)
	check(host_glider.sabotage_state == DeathGliderProp.SabotageState.INTACT,
		"Imposter actor plant RPC rejected by server")

	remote_actor.position = Vector3(0.0, 0.0, -18.0)
	client_glider.request_plant_c4.rpc_id(1, NodePath("../ClientOperative"))
	await _frames(20)
	check(host_glider.sabotage_state == DeathGliderProp.SabotageState.INTACT,
		"Out-of-reach plant RPC rejected by server")

	# Valid authorized client sabotage
	remote_actor.position = Vector3(0.0, 0.0, -3.5)
	client_glider.interact(mirror_actor)
	await _frames(15)
	check(host_glider.sabotage_state == DeathGliderProp.SabotageState.ARMED and client_glider.sabotage_state == DeathGliderProp.SabotageState.ARMED,
		"Valid client interact arms C4 on host & client replica")

	for _i: int in range(60):
		await physics_frame
		if host_glider.sabotage_state == DeathGliderProp.SabotageState.SCUTTLED and client_glider.sabotage_state == DeathGliderProp.SabotageState.SCUTTLED:
			break
	check(host_glider.sabotage_state == DeathGliderProp.SabotageState.SCUTTLED and client_glider.sabotage_state == DeathGliderProp.SabotageState.SCUTTLED,
		"Host & client both transition to SCUTTLED")

	# Late-joiner / reloaded client snapshot test
	client_glider.queue_free()
	await _frames(5)
	client_glider = GLIDER_SCENE.instantiate() as DeathGliderProp
	client_glider.name = "Glider"
	client_root.add_child(client_glider)
	await _frames(25)
	check(client_glider.sabotage_state == DeathGliderProp.SabotageState.SCUTTLED and client_glider.damage_visual.visible,
		"Newly joined/reloaded client receives SCUTTLED snapshot & DamageVisual")

	host_api.multiplayer_peer = null
	client_api.multiplayer_peer = null
	host_peer.close()
	client_peer.close()
	host_root.queue_free()
	client_root.queue_free()
	await _frames(5)


static func _tri_count(mesh: ArrayMesh) -> int:
	if mesh == null:
		return 0
	var total := 0
	for s: int in range(mesh.get_surface_count()):
		var arr := mesh.surface_get_arrays(s)
		var idx := arr[Mesh.ARRAY_INDEX] as PackedInt32Array
		if not idx.is_empty():
			total += idx.size() / 3
		else:
			var verts := arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
			total += verts.size() / 3
	return total
