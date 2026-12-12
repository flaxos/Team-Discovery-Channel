extends "res://scripts/entities/SGCSquadAppearance.gd"
## Presents the replicated operative on the shared SGC rig.


var player: PlayerController3D
var was_downed := false
var observer_aim_pitch := 0.0
var iris_servo: IrisServoHousing
var previous_weapon: WeaponBase


func _ready() -> void:
	set_process(false)
	player = get_parent().get_parent() as PlayerController3D
	if player == null or not initialize_appearance():
		return
	_resolve_iris_servo()
	player.class_configured.connect(apply_class_appearance)
	apply_class_appearance(player.class_id)
	if player.health_component != null and player.health_component.is_dead:
		snap_to_end(&"death")
	for path: NodePath in [^"BodyMesh", ^"VisorMesh", ^"ClassGear"]:
		(get_parent().get_node(path) as Node3D).hide()
	set_process(true)






func _process(delta: float) -> void:
	var health := player.health_component
	if health == null or health.is_vaporized or (not is_visible_in_tree() and not is_instance_valid(player.mounted_turret)):
		return
	var shifting_vertically := sample_motion(delta, player.base_speed * player.sprint_multiplier)
	var moving := ground_speed > 0.22
	var turret := player.mounted_turret
	var mounted := is_instance_valid(turret)
	var fitted_grips := has_fitted_grips(turret)
	var next_pose := select_pose(moving, mounted, fitted_grips)
	was_downed = health.is_downed
	if next_pose == &"death" and pose != &"death" and health.snapped_from_snapshot:
		snap_to_end(&"death")
	else:
		update_pose(next_pose, false, delta)
	if turning != null:
		var can_step := not moving and not shifting_vertically and not mounted and pose in [
			&"ready_idle", &"aim_idle", &"aim_crouch_idle"
		]
		turning.update(global_position, global_rotation.y, skin_visual, SOURCE_FORWARD_TO_GAME, can_step, delta)
	if fitted_grips and not health.is_dead and not health.is_downed:
		pose_mounted_hands(turret)
	if visual_role == JAFFA:
		var clearance := STAFF_CROUCH_CLEARANCE if player.is_crouching else STAFF_STANDING_CLEARANCE
		staff_clearance = move_toward(staff_clearance, clearance, delta * 0.28)
	if not mounted:
		update_held_weapon(delta)
	else:
		reload_blend = 0.0
	recoil = move_toward(recoil, 0.0, delta * maxf(0.16, recoil * 14.0))
	recoil_pitch = move_toward(recoil_pitch, 0.0, delta * maxf(deg_to_rad(38.0), recoil_pitch * 13.0))
	recoil_lift = move_toward(recoil_lift, 0.0, delta * maxf(0.06, recoil_lift * 14.0))
	if player.is_crouching or player.is_sprinting or mounted or health.is_dead or health.is_downed or health.is_stunned or player.is_dragging_body:
		fire_aim_hold = 0.0
	elif player.is_firing:
		fire_aim_hold = FIRE_AIM_HOLD_S
	else:
		fire_aim_hold = maxf(0.0, fire_aim_hold - delta)


func select_pose(moving: bool, mounted: bool, fitted_grips: bool) -> StringName:
	var health := player.health_component
	if health.is_dead:
		return &"death"
	if health.is_downed:
		return &"prone_crawl" if moving else &"downed"
	if mounted:
		return &"aim_crouch_idle" if fitted_grips else &"aim_idle"
	if health.is_stunned:
		return &"downed"
	if was_downed or (pose == &"revived" and animation.is_playing()):
		return &"revived"
	if is_instance_valid(player.active_revive_target) and not moving:
		return &"revive_kneel"
	if player.is_dragging_body:
		return &"crouch_walk" if moving else &"crouch_idle"
	if player.is_crouching:
		return &"aim_crouch_walk" if moving else &"aim_crouch_idle"
	if player.presentation_ads or player.is_firing or recoil > 0.0 or (fire_aim_hold > 0.0 and not player.is_sprinting):
		return &"aim_walk" if moving else &"aim_idle"
	if moving:
		return &"ready_run" if player.is_sprinting else &"ready_walk"
	return &"ready_idle"




func update_held_weapon(delta: float) -> void:
	var weapon := player.current_weapon
	if weapon == null or grip_bones.has(-1):
		return
	var model := weapon.get_node_or_null(^"WeaponModel") as Node3D
	if model == null:
		return
	model.visible = pose not in [&"death", &"revived", &"revive_kneel", &"crouch_idle", &"crouch_walk"] and not player.health_component.is_stunned and not player.is_dragging_body
	if not model.visible:
		return
	if visual_role == TECH and pose_iris_repair():
		model.hide()
		return
	if previous_weapon != weapon:
		reload_blend = 0.0
		recoil = 0.0
		recoil_pitch = 0.0
		recoil_lift = 0.0
		fire_aim_hold = 0.0
		previous_weapon = weapon
	var primary := to_global(hand_center(grip_bones[0], grip_bones[1]))
	var orientation := weapon.global_basis.orthonormalized()
	if not player.is_local_authority:
		observer_aim_pitch = lerpf(
			observer_aim_pitch, player.presentation_aim_pitch, 1.0 - exp(-22.0 * delta)
		)
		orientation = orientation.rotated(orientation.x, observer_aim_pitch - player.weapon_holder.rotation.x)
	var brace := pose not in [&"downed", &"prone_crawl"]
	var reload_target := 1.0 if weapon.is_reloading else 0.0
	reload_blend = move_toward(reload_blend, reload_target, delta * 5.0) if brace else 0.0
	var pitch_offset := -deg_to_rad(22.0) * reload_blend + (recoil_pitch if brace else recoil_pitch * 0.5)
	orientation = orientation.rotated(orientation.x, pitch_offset)
	primary += orientation.z * recoil + orientation.y * recoil_lift
	fit_model(model, weapon.weapon_id, orientation, primary, brace)








func _resolve_iris_servo() -> IrisServoHousing:
	var world := MissionWorld.of(player)
	if world == null:
		iris_servo = null
		return null
	if not is_instance_valid(iris_servo) or MissionWorld.of(iris_servo) != world:
		iris_servo = world.get_node_or_null(^"IrisServoHousing") as IrisServoHousing
	return iris_servo


func pose_iris_repair() -> bool:
	var servo := _resolve_iris_servo()
	if not is_instance_valid(servo) or not servo.is_repairing or servo.repairer_player != player:
		return false
	if pose not in [&"ready_idle", &"aim_crouch_idle"] or arms.has(null):
		return false
	if player.presentation_ads or player.is_firing or recoil > 0.0 or fire_aim_hold > 0.0:
		return false
	var lever := servo.get_node_or_null(^"LeverMesh/RepairLeverPalm") as Marker3D
	var brace := servo.get_node_or_null(^"RepairBracePalm") as Marker3D
	if lever == null or brace == null:
		return false
	var heading := (lever.global_position - global_position).slide(Vector3.UP).normalized()
	if -global_basis.z.dot(heading) < 0.65 or not palm_can_reach(1, lever) or not palm_can_reach(0, brace):
		return false
	reach_palm(1, lever.global_position, global_basis * Vector3(1, -0.8, 0.2))
	reach_palm(0, brace.global_position, global_basis * Vector3(-1, -0.8, 0.2))
	return true


func palm_can_reach(index: int, target: Marker3D) -> bool:
	var envelope := palm_reach_envelope(index)
	var center := Vector3(envelope.x, envelope.y, envelope.z)
	return center.distance_to(target.global_position) <= envelope.w + 0.025




func show_shot(origin: Vector3, plasma: bool, zat: bool) -> Vector3:
	var weapon := player.current_weapon
	var weapon_id := weapon.weapon_id if weapon != null else ""
	var profile: Dictionary = RECOIL_PROFILES.get(weapon_id, DEFAULT_RECOIL_PROFILE)
	recoil = minf(recoil * 0.40 + float(profile["kick"]), float(profile["max_kick"]))
	recoil_pitch = minf(
		recoil_pitch * 0.45 + deg_to_rad(float(profile["pitch_deg"])),
		deg_to_rad(float(profile["max_pitch_deg"]))
	)
	recoil_lift = recoil * float(profile["lift"])
	if not player.is_crouching and not player.is_sprinting:
		fire_aim_hold = FIRE_AIM_HOLD_S
	if weapon != null and weapon.is_plasma == plasma and weapon.is_zat == zat and weapon.muzzle_point != null:
		var model := weapon.get_node_or_null(^"WeaponModel") as Node3D
		if model != null and model.is_visible_in_tree():
			return model.to_global(weapon.muzzle_point.position)
	return origin


func set_camera_alpha(alpha: float) -> void:
	for mesh: MeshInstance3D in skin_meshes:
		mesh.transparency = 1.0 - alpha


func vaporize(tween: Tween) -> void:
	var weapon := player.current_weapon
	if weapon != null:
		weapon.hide()
	tween.tween_property(skin_visual, "scale", Vector3.ONE * 0.01, 0.25)
