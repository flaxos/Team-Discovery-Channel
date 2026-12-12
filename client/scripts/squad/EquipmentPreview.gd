class_name EquipmentPreview
extends RefCounted
## Copies authored meshes/transforms, never instantiates a gameplay scene or script.
const SCENES := {
	"c4": "res://scenes/props/C4Satchel.tscn",
	"claymore": "res://scenes/props/ClaymoreMine.tscn",
	"smoke": "res://scenes/weapons/SmokeGrenade.tscn",
	"shield": "res://scenes/props/DeployableShield.tscn",
	"knife": "res://scenes/weapons/ThrownKnife.tscn",
	"turret": "res://scenes/props/DeployableTurret.tscn",
}

static func create(id: String) -> Node3D:
	if not SCENES.has(id):
		var pouch := Node3D.new()
		var body := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.18, 0.22, 0.08)
		body.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("5e7062")
		mat.roughness = 0.9
		body.material_override = mat
		pouch.add_child(body)
		var label := Label3D.new()
		label.text = "FIELD AID"
		label.font_size = 16
		label.pixel_size = 0.001
		label.position = Vector3(0, 0, -0.043)
		label.rotation.y = PI
		pouch.add_child(label)
		return pouch
	var result := from_scene(load(str(SCENES[id])) as PackedScene)
	if id == "c4":
		load("res://scripts/assets/FieldKitVisual.gd").fit(result.get_node_or_null("MeshInstance3D"), "res://assets/props/field_kit_c4.glb")
	elif id == "smoke":
		load("res://scripts/assets/FieldKitVisual.gd").fit(result.get_node_or_null("CanisterMesh"), "res://assets/props/field_kit_smoke.glb")
	elif id == "turret" and load("res://scripts/assets/M2TurretVisual.gd").attach(result, result.get_node("TurretHead")):
		for path: String in ["TripodBase", "TurretHead/ReceiverMesh", "TurretHead/GunShieldMesh"]:
			var mesh := result.get_node_or_null(path) as Node3D
			if mesh != null: mesh.hide()
		var shield := result.get_node_or_null("TurretHead/FittedGunShield") as Node3D
		if shield != null: shield.show()
	return result

static func from_scene(scene: PackedScene) -> Node3D:
	var state := scene.get_state()
	var root := Node3D.new()
	var nodes := {".": root}
	for i in range(state.get_node_count()):
		var node: Node3D = root
		if i > 0:
			node = MeshInstance3D.new() if state.get_node_type(i) == &"MeshInstance3D" else Node3D.new()
			node.name = state.get_node_name(i)
			var path := str(state.get_node_path(i))
			var parent_path := path.get_base_dir()
			(nodes.get(parent_path, root) as Node3D).add_child(node)
			nodes[path] = node
		for j in range(state.get_node_property_count(i)):
			var property := str(state.get_node_property_name(i, j))
			if property in ["transform", "position", "rotation", "scale", "visible"] or (node is MeshInstance3D and property in ["mesh", "material_override", "cast_shadow"]):
				node.set(property, state.get_node_property_value(i, j))
		var instance := state.get_node_instance(i)
		if instance != null: node.add_child(from_scene(instance))
	return root
