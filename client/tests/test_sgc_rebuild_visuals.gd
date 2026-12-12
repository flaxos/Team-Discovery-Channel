extends SceneTree
## Rebuild integration: real replacements, punctuation, fallback and live controls.

const RELIEF := preload("res://scenes/props/SGCWallRelief.tscn")
const HOUSING := preload("res://scripts/props/SGCOperatorHousing.gd")
var failed := false

func _init() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func run() -> void:
	var room := load("res://scenes/main/SGCUATBase.tscn").instantiate() as GateRoom
	root.add_child(room)
	var map := room.get_node("SGCMap") as SGCMap
	await map.navigation_ready
	await process_frame
	check(map.definition.validate().is_empty(), "Native three-floor map remains valid")
	check(map.definition.regions.size() == 26 and map.definition.connections.size() == 31,
		"The rebuild must retain the complete three-floor graph")
	check(FileAccess.get_sha256("res://resources/maps/sgc_navigation.res") ==
		"d157c07fc61400ac67e32a48fb8e4402849898adab12a94665a07a407284493c",
		"Cosmetic rebuild must not change the checked-in navigation artifact")
	var count := 0
	var triangles := 0
	for slot in map.definition.asset_slots:
		if slot.visual_scene != RELIEF:
			continue
		var body := map.get_node(str(slot.id).validate_node_name()) as StaticBody3D
		var visual := body.get_node_or_null("ReplacementVisual") as MeshInstance3D
		check(visual != null and visual.visible, "Assigned relief must actually install: " + str(slot.id))
		if visual == null:
			await finish()
			return
		check(not (body.get_child(0) as MeshInstance3D).visible, "Only the accepted replacement is drawn")
		check(AABB(-slot.dimensions / 2, slot.dimensions).grow(0.002).encloses(visual.get_aabb()),
			"Relief must fit both faces of its authoritative envelope: " + str(slot.id))
		check(visual.find_children("*", "CollisionObject3D", true, false).is_empty(), "Relief is cosmetic")
		var collision := body.get_child(1) as CollisionShape3D
		check(collision != null and (collision.shape as BoxShape3D).size.is_equal_approx(slot.dimensions),
			"Original body must still own the exact solid envelope")
		var arrays := visual.mesh.surface_get_arrays(0)
		var faces: int = arrays[Mesh.ARRAY_INDEX].size() / 3
		check(faces < 5000, "Repeated architecture stays within its per-instance budget")
		triangles += faces
		count += 1
	check(count == 188, "All 188 selected wall/header slots must install, including decimal IDs")
	var dotted_id := &"GATE_ROOMWall0_-12.0_0.0"
	var dotted := map.get_node(str(dotted_id).validate_node_name()) as StaticBody3D
	check((dotted.get_meta("asset_slot") as SGCAssetSlot).id == dotted_id, "Saved slot IDs are not migrated")
	var accepted := dotted.get_node("ReplacementVisual")
	var original_shape := (dotted.get_child(1) as CollisionShape3D).shape
	var bad := MeshInstance3D.new()
	var oversize := BoxMesh.new()
	oversize.size = Vector3.ONE * 100
	bad.mesh = oversize
	var packed := PackedScene.new()
	packed.pack(bad)
	bad.free()
	check(not map.replace_asset_visual(dotted_id, packed), "Out-of-bounds dotted-ID replacement is rejected")
	check(dotted.get_node("ReplacementVisual") == accepted and
		(dotted.get_child(1) as CollisionShape3D).shape == original_shape,
		"Rejected art must retain the accepted visual and original physics")
	# A small root cannot hide an oversized child from the envelope check.
	var composite := MeshInstance3D.new()
	composite.mesh = BoxMesh.new()
	var child := MeshInstance3D.new()
	child.mesh = oversize
	composite.add_child(child)
	child.owner = composite
	packed = PackedScene.new()
	packed.pack(composite)
	composite.free()
	check(not map.replace_asset_visual(dotted_id, packed), "All descendant mesh bounds must be included")
	check(dotted.get_node("ReplacementVisual") == accepted, "Nested oversize rejection retains the accepted art")
	var console := room.get_node("Level28Complex/ControlRoomMezzanine/SGCDialingConsole") as SGCDialingConsole
	check(console.position == Vector3(-2.2, 0, 14), "Console anchor stays on the raised Ops parent")
	var desk := console.get_node("DeskMesh") as MeshInstance3D
	check(desk.mesh is ArrayMesh and desk.position == Vector3(0, 0.45, 0), "Fitted housing replaces only the render mesh")
	check(AABB(Vector3(-1.3, -0.45, -0.6), Vector3(2.6, 0.9, 1.2)).grow(0.01).encloses(desk.get_aabb()),
		"Operator housing stays shallow and inside its original desk")
	var area := console.get_node("InteractArea/CollisionShape3D") as CollisionShape3D
	check(is_equal_approx((area.shape as CylinderShape3D).radius, 2.8) and is_equal_approx((area.shape as CylinderShape3D).height, 2),
		"Dialing trigger shape remains unchanged")
	check(console.find_children("*", "StaticBody3D", true, false).is_empty(), "No console collision was introduced")
	for id: String in ["CRTScreenLeft", "CRTScreenCenter", "CRTScreenRight"]:
		var shell := console.get_node(id + "/Bezel") as MeshInstance3D
		check(shell.mesh is ArrayMesh, "Every CRT gets its shallow fitted case")
	console.set_buffer_corrupted(true)
	check(console.status_readout.text == "BUFFER LOCKED", "Existing status display still follows real lockout state")
	console.set_buffer_corrupted(false)
	check(console.status_readout.text != "BUFFER LOCKED", "Existing display recovers without a new interaction")
	# Deliberately give the housing script an incompatible envelope: preserve stock.
	var fallback := MeshInstance3D.new()
	var small := BoxMesh.new()
	small.size = Vector3.ONE * 0.1
	fallback.mesh = small
	fallback.set_script(HOUSING)
	room.add_child(fallback)
	check(fallback.mesh == small, "Failed console fit keeps the original render instead of hiding it")
	fallback.queue_free()
	var carpet := preload("res://resources/materials/sgc/command_carpet.tres")
	var atlas := preload("res://assets/materials/sgc/rebuild_trim.svg").get_image()
	if atlas.is_compressed():
		check(atlas.decompress() == OK, "Native trim must decode in the packaged runtime")
	var paint := atlas.get_pixel(20, 20)
	var paper := atlas.get_pixel(20, 150)
	check(paint.r > 0.2 and paint.g > 0.25 and paint.b > 0.25,
		"Godot must render the actual paint SVG band, not an unsupported black fill")
	check(paper.r > 0.65 and paper.g > 0.6 and paper.b > 0.4,
		"Godot must retain the original paper band colour through import/export")
	check(map.materials[&"briefing"] == carpet and map.materials[&"office"] == carpet,
		"Both command rooms share one carpet; furniture keeps its wood")
	check(carpet.metallic == 0 and carpet.roughness == 1 and carpet.roughness_texture == carpet.ao_texture,
		"Command floor cannot inherit glossy wood roughness")
	check(carpet.normal_enabled and carpet.roughness_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		and carpet.ao_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_RED, "Carpet uses the actual GL normal and ORM channels")
	for texture: Texture2D in [carpet.albedo_texture, carpet.normal_texture, carpet.ao_texture]:
		check(texture.get_image().get_size() == Vector2i(1024, 1024) and texture.get_image().has_mipmaps(),
			"Community carpet uses shared 1K maps with mipmaps in the real runtime")
	var orm_image := carpet.ao_texture.get_image()
	if orm_image.is_compressed():
		check(orm_image.decompress() == OK, "Exported carpet channel data must be readable")
	var swatch := orm_image.get_pixel(123, 456)
	check(swatch.r > 0.99 and swatch.b < 0.001, "Actual runtime ORM retains the explicit AO=255 and metal=0 constants")
	check(room.get_node("SGCRebuildDetails").find_children("*", "CollisionObject3D", true, false).is_empty(),
		"Signs and local room dressing add no physics or interaction areas")
	var table := room.get_node("Level27Complex/BriefingRoom/ConferenceTable/ReplacementVisual")
	var papers := table.get_node_or_null("BriefingPapers") as MeshInstance3D
	check(papers != null and papers.material_override == preload("res://resources/materials/sgc/rebuild_trim.tres"),
		"Table details live below the existing camera-faded visual and share the trim")
	check(room.get_node("Level27Complex/GeneralsOffice/HammondsDesk/ReplacementVisual").has_node("CommandTaskLamp"),
		"Office task-light silhouette is present on the retained desk")
	var cover := room.get_node("BunkerGeometry/Barricades/SandbagsCenter") as CSGBox3D
	var cases := cover.get_node_or_null("ReplacementVisual") as MeshInstance3D
	check(cases != null and cover.use_collision and cover.size == Vector3(4, 1.2, 0.8),
		"Staging cases dress the existing cover rather than adding a new obstruction")
	if cases != null:
		check(AABB(-cover.size / 2, cover.size).grow(0.002).encloses(cases.get_aabb()),
			"Visible staging cases must not imply a taller or wider cover hull")
	if not failed:
		print("PASS SGC rebuild: %d bounded wall replacements (%d triangles), dotted IDs, rejected art, stock housing fallback, live dialing and room dressing" % [count, triangles])
	await finish()

func finish() -> void:
	await preload("res://tests/support/finish.gd").success(self)
	if failed:
		quit(1)
