extends SceneTree
## Verifies SGC PBR base style textures, scene surface textures, procedural decals,
## zero collision impact, and zero exit ObjectDB leaks.

const SGC_SCENE := preload("res://scenes/main/SGCUATBase.tscn")


func _init() -> void:
	call_deferred("run")


func run() -> void:
	var room := SGC_SCENE.instantiate() as GateRoom
	root.add_child(room)
	var map := room.get_node("SGCMap") as SGCMap
	await map.navigation_ready

	# 1. All 6 base SGC style materials use PBR textures & normal maps
	for style_id: StringName in [&"bunker", &"floor", &"steel", &"ceiling", &"briefing", &"office"]:
		var mat := map.materials.get(style_id) as StandardMaterial3D
		assert(mat != null, "Missing SGCMap material for style: " + str(style_id))
		assert(mat.albedo_texture != null, "Expected PBR albedo texture for style: " + str(style_id))
		assert(mat.normal_enabled and mat.normal_texture != null, "Expected normal map for style: " + str(style_id))

	# 2. Scene-level GateRoom / Level27Complex structural materials also use PBR textures
	var bench := room.get_node("Level28Complex/LaboratorySector/ResearchBenchWest") as CSGBox3D
	var bench_mat := bench.material as StandardMaterial3D
	assert(bench_mat != null and bench_mat.albedo_texture != null and bench_mat.normal_enabled)
	var wall27 := room.get_node("Level27Complex/BriefingRoom/WallNorthWest") as CSGBox3D
	var wall27_mat := wall27.material as StandardMaterial3D
	assert(wall27_mat != null and wall27_mat.albedo_texture != null and wall27_mat.normal_enabled)

	# 3. Procedural SGC decals mounted with valid albedo textures and zero colliders
	var decals := map.get_node_or_null("SGCDecals") as SGCDecals
	assert(decals != null, "SGCMap must mount SGCDecals child")
	var decal_nodes: Array[Node] = decals.find_children("*", "Decal", true, false)
	assert(decal_nodes.size() >= 15, "Expected >= 15 SGC decals, got %d" % decal_nodes.size())
	assert(decals.find_children("*", "CollisionShape3D", true, false).is_empty(), "SGCDecals must be non-colliding")
	assert(decals.find_children("*", "CollisionObject3D", true, false).is_empty(), "SGCDecals must have no physics bodies")
	for node: Node in decal_nodes:
		var decal := node as Decal
		assert(decal.texture_albedo != null, "Decal missing albedo texture: " + str(decal.name))

	print("PASS SGC PBR styles, scene surface polish, and %d zero-collision decals" % decal_nodes.size())
	await preload("res://tests/support/finish.gd").success(self)
