extends "res://scripts/entities/SGCHumanRig.gd"
## Shared production and planning rig appearance and grip fit.
# Palm centres in the existing WeaponModel's local space (right, then left).
const PALM_GRIPS := {
	"m249": [Vector3(0, -0.065, -0.13), Vector3(-0.022, -0.028, -0.34)],
	"mp5": [Vector3(0, -0.068, 0.084), Vector3(-0.028, -0.045, -0.17)],
	"p90": [Vector3(0, -0.055, -0.012), Vector3(-0.026, -0.045, -0.16)],
	"staff_weapon": [Vector3(0, 0, 0.12), Vector3(-0.018, 0, -0.24)],
	"m9": [Vector3(0, -0.052, 0.045), Vector3(-0.033, -0.060, 0.021)],
	"zat": [Vector3(0, -0.060, 0.022), Vector3(-0.032, -0.049, -0.021)],
}
const RECON_RADIO := preload("res://scenes/entities/SGCReconRadio.tscn")
const TECH_SCANNER := preload("res://scenes/entities/SGCTechScanner.tscn")
const JAFFA_ARMOUR := preload("res://scenes/entities/SGCJaffaArmour.tscn")
const HEAVY_CARRIER := preload("res://scenes/entities/SGCHeavyCarrier.tscn")
const RECON := SGCNetworkManager.CLASS_ONEILL_RECON
const TECH := SGCNetworkManager.CLASS_CARTER_TECH
const JAFFA := SGCNetworkManager.CLASS_TEALC_JAFFA
const HEAVY := SGCNetworkManager.CLASS_SG3_HEAVY
const STAFF_STANDING_CLEARANCE := 0.260
const STAFF_CROUCH_CLEARANCE := 0.228
const HEAVY_M249_SIDE_CLEARANCE := 0.260
const HEAVY_M9_FRONT_CLEARANCE := 0.320
const FIRE_AIM_HOLD_S := 0.60
const RECOIL_PROFILES := {
	"p90": {"kick": 0.018, "max_kick": 0.025, "pitch_deg": 2.8, "max_pitch_deg": 4.4, "lift": 0.22},
	"mp5": {"kick": 0.017, "max_kick": 0.024, "pitch_deg": 2.5, "max_pitch_deg": 4.0, "lift": 0.20},
	"m9": {"kick": 0.018, "max_kick": 0.024, "pitch_deg": 5.5, "max_pitch_deg": 7.5, "lift": 0.25},
	"m249": {"kick": 0.016, "max_kick": 0.024, "pitch_deg": 2.6, "max_pitch_deg": 4.2, "lift": 0.35},
	"staff_weapon": {"kick": 0.020, "max_kick": 0.024, "pitch_deg": 1.6, "max_pitch_deg": 2.4, "lift": 0.15},
	"zat": {"kick": 0.016, "max_kick": 0.022, "pitch_deg": 3.5, "max_pitch_deg": 5.0, "lift": 0.20},
}
const DEFAULT_RECOIL_PROFILE := {"kick": 0.018, "max_kick": 0.025, "pitch_deg": 2.8, "max_pitch_deg": 4.4, "lift": 0.20}
const ROLE_PALETTES := {
	RECON: {
		"Mil_Suit_R5": Color(0.76, 0.84, 0.68),
		"Mil_Suit_R5__Plate": Color(0.80, 0.82, 0.72),
		"Mil_Suit_R5_Puches": Color(0.78, 0.80, 0.68),
		"GreenCap": Color(0.70, 0.78, 0.64),
	},
	TECH: {
		"Mil_Suit_R5": Color(0.68, 0.74, 0.84),
		"Mil_Suit_R5__Plate": Color(0.62, 0.66, 0.72),
		"Mil_Suit_R5_Puches": Color(0.66, 0.70, 0.76),
		"GreenCap": Color(0.62, 0.68, 0.76),
	},
	JAFFA: {
		"Mil_Suit_R5": Color(0.64, 0.60, 0.58),
		"Mil_Suit_R5__Plate": Color(0.92, 0.76, 0.56),
		"Mil_Suit_R5_Puches": Color(0.72, 0.64, 0.56),
		"GreenCap": Color(0.60, 0.58, 0.56),
	},
	HEAVY: {
		"Mil_Suit_R5": Color(0.68, 0.76, 0.56),
		"Mil_Suit_R5__Plate": Color(0.76, 0.74, 0.60),
		"Mil_Suit_R5_Puches": Color(0.78, 0.75, 0.58),
		"GreenCap": Color(0.62, 0.70, 0.52),
	},
}
const ROLE_GRIPS := {
	RECON: {
		"p90": [Vector3(0.025, -0.060, -0.014), Vector3(-0.032, -0.048, -0.149)],
		"m9": [Vector3(0.014, -0.055, 0.033), Vector3(-0.022, -0.055, 0.028)],
	},
	TECH: {
		"mp5": [Vector3(0.014, -0.065, 0.084), Vector3(-0.019, -0.027, -0.158)],
		"zat": [Vector3(0.012, -0.059, 0.027), Vector3(-0.023, -0.045, -0.029)],
	},
	JAFFA: {
		"staff_weapon": [Vector3(0.020, -0.009, 0.040), Vector3(-0.019, -0.012, -0.263)],
		"zat": [Vector3(0.018, -0.063, 0.025), Vector3(-0.024, -0.047, -0.026)],
	},
	HEAVY: {
		"m249": [Vector3(0.025, -0.081, 0.069), Vector3(-0.034, -0.036, -0.218)],
		"m9": [Vector3(0.014, -0.066, 0.024), Vector3(-0.024, -0.058, 0.006)],
	},
}

var skin_meshes: Array[Node] = []
var recoil := 0.0
var recoil_pitch := 0.0
var recoil_lift := 0.0
var fire_aim_hold := 0.0
var recon_mount: BoneAttachment3D
var tech_mount: BoneAttachment3D
var jaffa_mount: BoneAttachment3D
var heavy_mount: BoneAttachment3D
var chest_fit_transform: Transform3D
var visual_role := ""
var reload_blend := 0.0
var staff_clearance := STAFF_STANDING_CLEARANCE
var original_materials: Dictionary[MeshInstance3D, Material] = {}
var role_materials: Dictionary[String, Dictionary] = {}

func initialize_appearance() -> bool:
	if not load_rig(global_rotation.y): return false
	activate(&"ready_idle")
	update_grounding(1.0)
	skin_meshes = skin_visual.find_children("*", "MeshInstance3D", true, false)
	var chest := skeleton.find_bone(BONE_MAP.get_skeleton_bone_name(&"UpperChest"))
	if chest >= 0:
		var chest_pose := skeleton.global_transform * skeleton.get_bone_global_pose(chest)
		chest_fit_transform = chest_pose.affine_inverse() * global_transform
	return true

func fit_model(model: Node3D, weapon_id: String, orientation: Basis, primary: Vector3, brace: bool) -> void:
	var grips := palm_grips(weapon_id)
	var rear_grip: Vector3 = grips[0]
	var support_offset: Vector3 = orientation * (grips[1] - rear_grip)
	var can_brace := brace and not arms.has(null)
	if can_brace and visual_role == JAFFA and weapon_id == "staff_weapon":
		var side := global_basis.x.normalized()
		var plane := side.dot(global_position + orientation * rear_grip) + staff_clearance
		primary = fit_palms_on_plane(primary, support_offset, side, plane)
	elif can_brace and visual_role == HEAVY:
		primary = clear_heavy_carrier(weapon_id, primary, support_offset, orientation * rear_grip)
	elif can_brace:
		primary = fit_held_palms(primary, support_offset)
	model.global_transform = Transform3D(orientation, primary - orientation * rear_grip)
	if can_brace:
		reach_palm(0, model.to_global(grips[1]), orientation * Vector3(-1.0, -0.8, 0.26))
		reach_palm(1, primary, orientation * Vector3(1.0, -0.8, 0.26))
	elif not arms.has(null) and recoil > 0.0:
		reach_palm(1, primary, orientation * Vector3(1.0, -0.8, 0.26))

func apply_class_appearance(role: String) -> void:
	if visual_role == role:
		return
	visual_role = role
	reload_blend = 0.0
	recoil = 0.0
	recoil_pitch = 0.0
	recoil_lift = 0.0
	fire_aim_hold = 0.0
	var palette: Dictionary = ROLE_PALETTES.get(role, {})
	var variants: Dictionary = role_materials.get_or_add(role, {})
	for part: MeshInstance3D in skin_meshes:
		if part.skin == null:
			continue
		if original_materials.has(part):
			part.set_surface_override_material(0, original_materials[part])
		var source := part.get_active_material(0) as StandardMaterial3D
		if source == null or not palette.has(source.resource_name):
			continue
		if not variants.has(source):
			var variant := source.duplicate() as StandardMaterial3D
			variant.albedo_color *= palette[source.resource_name]
			variants[source] = variant
		original_materials[part] = part.get_surface_override_material(0)
		part.set_surface_override_material(0, variants[source])
	if role == RECON and recon_mount == null:
		recon_mount = attach_chest_kit(RECON_RADIO, &"ReconKit")
	if role == TECH and tech_mount == null:
		tech_mount = attach_chest_kit(TECH_SCANNER, &"TechKit")
	if role == JAFFA and jaffa_mount == null:
		jaffa_mount = attach_chest_kit(JAFFA_ARMOUR, &"JaffaKit")
	if role == HEAVY and heavy_mount == null:
		heavy_mount = attach_chest_kit(HEAVY_CARRIER, &"HeavyKit")
	if recon_mount != null:
		recon_mount.visible = role == RECON
	if tech_mount != null:
		tech_mount.visible = role == TECH
	if jaffa_mount != null:
		jaffa_mount.visible = role == JAFFA
	if heavy_mount != null:
		heavy_mount.visible = role == HEAVY


func attach_chest_kit(scene: PackedScene, label: StringName) -> BoneAttachment3D:
	var chest_bone := BONE_MAP.get_skeleton_bone_name(&"UpperChest")
	if skeleton.find_bone(chest_bone) < 0:
		return null
	var mount := BoneAttachment3D.new()
	mount.name = label
	mount.bone_name = chest_bone
	skeleton.add_child(mount)
	var gear := scene.instantiate() as Node3D
	gear.transform = chest_fit_transform
	mount.add_child(gear)
	for mesh: MeshInstance3D in gear.find_children("*", "MeshInstance3D", true, false):
		mesh.transparency = (skin_meshes[0] as MeshInstance3D).transparency
		skin_meshes.append(mesh)
	return mount


func palm_grips(weapon_id: String) -> Array:
	var grips: Dictionary = ROLE_GRIPS.get(visual_role, {})
	return grips.get(weapon_id, PALM_GRIPS[weapon_id])


func fit_held_palms(preferred: Vector3, support_offset: Vector3) -> Vector3:
	# Move the visual grip pair as one unit where both arms can reach it.
	var right := palm_reach_envelope(1)
	var left := palm_reach_envelope(0)
	var right_center := Vector3(right.x, right.y, right.z)
	var left_center := Vector3(left.x, left.y, left.z) - support_offset
	if preferred.distance_squared_to(left_center) <= left.w * left.w \
			and preferred.distance_squared_to(right_center) <= right.w * right.w:
		return preferred
	var result := preferred
	for pass_index in range(6):
		result = left_center + (result - left_center).limit_length(left.w)
		result = right_center + (result - right_center).limit_length(right.w)
	return result


func clear_heavy_carrier(weapon_id: String, preferred: Vector3, support_offset: Vector3, grip_offset: Vector3) -> Vector3:
	var side := weapon_id == "m249"
	var axis := global_basis.x.normalized() if side else -global_basis.z.normalized()
	var contact := preferred
	if turning != null and turning.step_foot >= 0:
		# The torso is still catching up to the new heading during the turn.
		var torso := Basis(Vector3.UP, turning.heading)
		axis = axis.lerp(torso.x if side else -torso.z, 0.5).normalized()
		if side:
			var yaw_gap := absf(angle_difference(turning.heading, global_rotation.y))
			contact -= torso.z * minf(yaw_gap * 0.10, 0.10)
	var primary := fit_held_palms(contact, support_offset)
	var clearance := HEAVY_M249_SIDE_CLEARANCE if side else HEAVY_M9_FRONT_CLEARANCE
	var plane := axis.dot(global_position + grip_offset) + clearance
	if axis.dot(primary) >= plane:
		return primary
	var cleared := fit_palms_on_plane(primary, support_offset, axis, plane)
	# At the ends of a turn the clearance plane can be outside the shared reach.
	return fit_held_palms(cleared, support_offset)


func fit_palms_on_plane(preferred: Vector3, support_offset: Vector3, axis: Vector3, plane: float) -> Vector3:
	# The plane intersects each arm's reach sphere in a circle. Slide the pair
	# along that plane to preserve the aimed orientation and keep both contacts.
	var right := palm_reach_envelope(1)
	var left := palm_reach_envelope(0)
	var right_center := Vector3(right.x, right.y, right.z)
	var left_center := Vector3(left.x, left.y, left.z) - support_offset
	var right_offset := plane - axis.dot(right_center)
	var left_offset := plane - axis.dot(left_center)
	var right_radius := sqrt(maxf(0.0, right.w * right.w - right_offset * right_offset))
	var left_radius := sqrt(maxf(0.0, left.w * left.w - left_offset * left_offset))
	right_center += axis * right_offset
	left_center += axis * left_offset
	var result := preferred + axis * (plane - axis.dot(preferred))
	for pass_index in range(6):
		result = left_center + (result - left_center).limit_length(left_radius)
		result = right_center + (result - right_center).limit_length(right_radius)
	return result


func palm_reach_envelope(index: int) -> Vector4:
	var arm := arms[index]
	var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(arm.upper).origin)
	var elbow := skeleton.to_global(skeleton.get_bone_global_pose(arm.lower).origin)
	var wrist := arm.world_end().origin
	var grip := 2 if index == 0 else 0
	var palm := to_global(hand_center(grip_bones[grip], grip_bones[grip + 1]))
	var center := shoulder + (palm - wrist)
	var reach := maxf(0.001, shoulder.distance_to(elbow) + elbow.distance_to(wrist) - 0.004)
	return Vector4(center.x, center.y, center.z, reach)
