extends "res://scripts/entities/SGCHumanRig.gd"
## Presents the Alpha Site / rescue survivor (Lt. Vance) on the shared SGC rig with human head.

const HEAD_PATH := "res://assets/characters/sgc_civilian_head.glb"
const HEAD_CACHE := &"sgc_civilian_head_cache"
const HEAD_HOME := Vector3(0.027, 1.378, -0.081)
const HIDDEN_SUIT_PARTS: Array[StringName] = [&"Object_97", &"Object_99", &"Object_109"]
const UNIFORM_TINTS := {
	"Mil_Suit_R5": Color(0.68, 0.78, 0.62),
	"Mil_Suit_R5__Plate": Color(0.60, 0.64, 0.68),
	"Mil_Suit_R5_Puches": Color(0.64, 0.68, 0.64),
	"Mil_Suit_Pads__R5": Color(0.62, 0.64, 0.66),
}

var survivor: MissionSurvivor
var head: Node3D
var head_attachment: BoneAttachment3D


func _ready() -> void:
	set_process(false)
	if "--expect-airman-fallback" in OS.get_cmdline_user_args():
		return
	survivor = get_parent().get_parent() as MissionSurvivor
	if survivor == null:
		return
	head = _build_head()
	if not load_rig(survivor.global_rotation.y):
		if head != null:
			head.queue_free()
			head = null
		return
	activate(&"idle")
	update_grounding(1.0)
	_apply_uniform_and_hide_balaclava()
	_attach_head_to_bone()
	var visuals := get_parent()
	for node_name: String in ["BodyMesh", "HelmetMesh"]:
		var fallback := visuals.get_node_or_null(node_name) as Node3D
		if fallback != null:
			fallback.hide()
	set_process(true)


func _process(delta: float) -> void:
	if survivor == null or not is_visible_in_tree():
		return
	var shifting_vertically := sample_motion(delta, MissionSurvivor.MOVE_SPEED)
	var next_pose: StringName = &"idle"
	if survivor.is_incapacitated or survivor.current_state == MissionSurvivor.State.INCAPACITATED:
		if pose != &"downed":
			snap_to_end(&"downed")
	else:
		if ground_speed > 0.22:
			next_pose = &"run" if ground_speed >= 3.2 else &"walk"
		update_pose(next_pose, false, delta)
	if turning != null and not survivor.is_incapacitated:
		var can_step := ground_speed < 0.22 and not shifting_vertically and pose == &"idle"
		turning.update(survivor.global_position, survivor.global_rotation.y, skin_visual, SOURCE_FORWARD_TO_GAME, can_step, delta)
	if head != null and not survivor.is_incapacitated:
		head.global_basis = survivor.global_basis.orthonormalized() * Basis(Vector3.RIGHT, -0.05)


func _apply_uniform_and_hide_balaclava() -> void:
	for part: MeshInstance3D in skin_visual.find_children("*", "MeshInstance3D", true, false):
		if part.name in HIDDEN_SUIT_PARTS:
			part.visible = false
			continue
		var mat := part.get_active_material(0) as StandardMaterial3D
		if mat == null or not UNIFORM_TINTS.has(mat.resource_name):
			continue
		var override := mat.duplicate() as StandardMaterial3D
		override.albedo_color *= UNIFORM_TINTS[mat.resource_name]
		part.set_surface_override_material(0, override)


func _build_head() -> Node3D:
	var root := get_tree().root
	var parts_key := &"sgc_civilian_head_mesh_parts"
	if not root.has_meta(parts_key):
		var parts: Array[Dictionary] = []
		var model := RuntimeGLB.load_scene(HEAD_PATH)
		if model != null:
			for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
				if mesh.mesh == null:
					continue
				for s in range(mesh.mesh.get_surface_count()):
					var mat := mesh.get_active_material(s) as StandardMaterial3D
					if mat != null:
						RuntimeGLB.add_mipmaps(mat)
						mesh.mesh.surface_set_material(s, mat)
				parts.append({
					"name": String(mesh.name),
					"mesh": mesh.mesh,
					"transform": mesh.transform,
				})
			model.free()
		root.set_meta(parts_key, parts)
	var holder := Node3D.new()
	holder.name = "SurvivorHead"
	add_child(holder)
	holder.position = HEAD_HOME
	var cached_parts: Variant = root.get_meta(parts_key)
	if cached_parts is Array:
		for spec_v: Variant in cached_parts:
			if spec_v is Dictionary:
				var spec: Dictionary = spec_v
				var mi := MeshInstance3D.new()
				mi.name = str(spec.get("name", "HeadPart"))
				mi.mesh = spec.get("mesh") as Mesh
				mi.transform = spec.get("transform", Transform3D.IDENTITY) as Transform3D
				holder.add_child(mi)
	return holder


func _attach_head_to_bone() -> void:
	if head == null or skeleton == null:
		return
	var bone_name := BONE_MAP.get_skeleton_bone_name(&"Head")
	var index := skeleton.find_bone(bone_name)
	if index < 0:
		return
	head_attachment = BoneAttachment3D.new()
	head_attachment.name = "HeadAttachment"
	head_attachment.bone_name = bone_name
	skeleton.add_child(head_attachment)
	head_attachment.transform = skeleton.get_bone_global_pose(index)
	head.reparent(head_attachment)
