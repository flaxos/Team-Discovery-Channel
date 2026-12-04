extends SceneTree
## Exercise the real player synchronizer and shot RPC across two ENet peers.
const PLAYER := preload("res://scenes/entities/Player.tscn")
const PORT := 19972

var host_api := SceneMultiplayer.new()
var observer_api := SceneMultiplayer.new()
var host := ENetMultiplayerPeer.new()
var observer := ENetMultiplayerPeer.new()


func _init() -> void:
	call_deferred("run")


func frames(count: int) -> void:
	for i in range(count):
		await process_frame


func create_view(label: String, api: SceneMultiplayer) -> SubViewport:
	var view := SubViewport.new()
	view.name = label
	view.own_world_3d = true
	root.add_child(view)
	set_multiplayer(api, view.get_path())
	return view


func create_shooter(view: SubViewport) -> PlayerController3D:
	var shooter := PLAYER.instantiate() as PlayerController3D
	shooter.name = "1"
	shooter.class_id = SGCNetworkManager.CLASS_ONEILL_RECON
	view.add_child(shooter)
	shooter.set_physics_process(false)
	return shooter


func muzzle_pitch(shooter: PlayerController3D) -> float:
	var model := shooter.current_weapon.get_node(^"WeaponModel") as Node3D
	return asin(model.global_basis.z.y)


func run() -> void:
	var host_view := create_view("ReviewHost", host_api)
	var observer_view := create_view("ReviewObserver", observer_api)
	assert(host.create_server(PORT) == OK)
	host_api.multiplayer_peer = host
	assert(observer.create_client("127.0.0.1", PORT) == OK)
	observer_api.multiplayer_peer = observer
	for i in range(300):
		await process_frame
		if observer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			break
	assert(observer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED)
	var shooter := create_shooter(host_view)
	var replica := create_shooter(observer_view)
	var weapons := shooter.current_weapon
	var muzzle := weapons.muzzle_point.transform
	shooter.is_aiming_down_sights = true
	shooter.weapon_holder.rotation.x = 0.26
	shooter.current_aim_target = Vector3(0, 4, -12)
	await frames(25)
	assert(replica.presentation_ads and not replica.is_aiming_down_sights,
		"The guest receives visual ADS separately from combat aim")
	assert(is_zero_approx(replica.weapon_holder.rotation.x),
		"The visual pitch must leave the guest's gameplay weapon holder alone")
	assert(absf(muzzle_pitch(shooter) - muzzle_pitch(replica)) < 0.03,
		"The observer model settles to the shooter's aimed pitch in radians")
	assert(shooter.squad_rig.pose == &"aim_idle" and replica.squad_rig.pose == &"aim_idle")

	var starts: Array[StringName] = []
	shooter.squad_rig.animation.animation_started.connect(func(clip: StringName) -> void: starts.append(clip))
	replica.squad_rig.animation.animation_started.connect(func(clip: StringName) -> void: starts.append(clip))
	var initial_ammo := weapons.current_ammo
	for shot in range(5):
		assert(weapons.try_fire(0.0), "The real burst still fires at regular cooldown intervals")
		await frames(2)
		assert(shooter.squad_rig.recoil > 0 and replica.squad_rig.recoil > 0,
			"Every accepted shot cues bounded recoil on both peers")
		assert(shooter.squad_rig.pose == &"aim_idle" and replica.squad_rig.pose == &"aim_idle",
			"Firing keeps the underlying standing pose")
		await frames(5)
	assert(starts.is_empty(), "Burst shots cannot restart either base animation")
	assert(weapons.current_ammo == initial_ammo - 5 and weapons.muzzle_point.transform == muzzle)

	var old_origin := weapons.muzzle_point.global_position
	shooter.is_crouching = true
	shooter.is_aiming_down_sights = false
	await frames(16)
	assert(replica.is_crouching and not replica.presentation_ads)
	assert(replica.squad_rig.pose == &"aim_crouch_idle")
	var current_phase: float = replica.squad_rig.animation.current_animation_position
	shooter.play_shot_fx.rpc_id(observer.get_unique_id(), old_origin, Vector3(0, 4, -12), false, false)
	await frames(3)
	assert(replica.squad_rig.pose == &"aim_crouch_idle" and replica.squad_rig.recoil > 0,
		"A shot cue delivered after the stance update recoils in the current crouch")
	assert(replica.squad_rig.animation.current_animation_position > current_phase,
		"The late cue leaves the current animation advancing")
	await frames(12)
	assert(is_zero_approx(replica.squad_rig.recoil) and replica.squad_rig.pose == &"aim_crouch_idle")
	assert(is_zero_approx(replica.squad_rig.recoil_pitch) and is_zero_approx(replica.squad_rig.recoil_lift))

	# Standing hip-fire semi-auto M9: keeps aim_idle between shots without mid-blend snap
	shooter.is_crouching = false
	shooter.is_aiming_down_sights = false
	shooter.weapon_holder.rotation.x = 0.0
	shooter.current_aim_target = Vector3(0.0, 1.4, -12.0)
	shooter.switch_slot(2)
	await frames(20)
	var m9 := shooter.current_weapon
	var m9_muzzle := m9.muzzle_point.transform
	assert(m9.weapon_id == "m9" and replica.current_weapon.weapon_id == "m9")
	assert(shooter.squad_rig.pose == &"ready_idle" and replica.squad_rig.pose == &"ready_idle")
	var m9_base_pitch := muzzle_pitch(shooter)
	var hip_poses: Array[StringName] = []
	var rep_hip_poses: Array[StringName] = []
	for hip_shot in range(2):
		assert(m9.try_fire(0.0, Vector3.FORWARD))
		await frames(1)
		assert(shooter.squad_rig.recoil_pitch > 0.0 and muzzle_pitch(shooter) < m9_base_pitch - 0.03,
			"M9 hip shot tilts the visible muzzle upward")
		for _f in range(14):
			await frames(1)
			hip_poses.append(shooter.squad_rig.pose)
			rep_hip_poses.append(replica.squad_rig.pose)
	assert(not hip_poses.has(&"ready_idle") and not rep_hip_poses.has(&"ready_idle"),
		"Hip-fire cadence holds aim_idle across shots on both host and guest")
	for actor_check: PlayerController3D in [shooter, replica]:
		var model := actor_check.current_weapon.get_node(^"WeaponModel") as Node3D
		var rig := actor_check.squad_rig
		var grips: Array = rig.palm_grips("m9")
		var right_palm: Vector3 = rig.to_global(rig.hand_center(rig.grip_bones[0], rig.grip_bones[1]))
		var left_palm: Vector3 = rig.to_global(rig.hand_center(rig.grip_bones[2], rig.grip_bones[3]))
		assert(right_palm.distance_to(model.to_global(grips[0])) < 0.015)
		assert(left_palm.distance_to(model.to_global(grips[1])) < 0.015)
	assert(m9.muzzle_point.transform == m9_muzzle)
	await frames(50)
	assert(is_zero_approx(shooter.squad_rig.recoil) and is_zero_approx(shooter.squad_rig.recoil_pitch))
	assert(is_zero_approx(shooter.squad_rig.fire_aim_hold) and shooter.squad_rig.pose == &"ready_idle")
	assert(replica.squad_rig.pose == &"ready_idle")

	# SG-3 Heavy M249 recoil: kicks upward without dipping into chest, then settles to zero
	var local_view := create_view("HeavyLocalView", SceneMultiplayer.new())
	var heavy := PLAYER.instantiate() as PlayerController3D
	heavy.name = "HeavyLocal"
	heavy.class_id = SGCNetworkManager.CLASS_SG3_HEAVY
	local_view.add_child(heavy)
	heavy.set_physics_process(false)
	heavy.is_aiming_down_sights = true
	await frames(10)
	var m249 := heavy.current_weapon
	var m249_model := m249.get_node(^"WeaponModel") as Node3D
	var m249_muzzle := m249.muzzle_point.transform
	var pre_y := m249_model.to_global(m249.muzzle_point.position).y
	var pre_pitch := muzzle_pitch(heavy)
	assert(m249.try_fire(0.0, Vector3.FORWARD))
	await frames(1)
	var post_y := m249_model.to_global(m249.muzzle_point.position).y
	assert(post_y > pre_y and muzzle_pitch(heavy) < pre_pitch - 0.02,
		"M249 recoil kicks muzzle upward instead of dipping downward")
	var m249_grips: Array = heavy.squad_rig.palm_grips("m249")
	var h_rp: Vector3 = heavy.squad_rig.to_global(heavy.squad_rig.hand_center(heavy.squad_rig.grip_bones[0], heavy.squad_rig.grip_bones[1]))
	var h_lp: Vector3 = heavy.squad_rig.to_global(heavy.squad_rig.hand_center(heavy.squad_rig.grip_bones[2], heavy.squad_rig.grip_bones[3]))
	assert(h_rp.distance_to(m249_model.to_global(m249_grips[0])) < 0.015)
	assert(h_lp.distance_to(m249_model.to_global(m249_grips[1])) < 0.015)
	assert(m249.muzzle_point.transform == m249_muzzle)
	await frames(12)
	assert(is_zero_approx(heavy.squad_rig.recoil) and is_zero_approx(heavy.squad_rig.recoil_pitch))

	local_view.queue_free()
	host_view.queue_free()
	observer_view.queue_free()
	await frames(2)
	host.close()
	observer.close()
	print("PASS Sprint 55 firing presentation and delayed observer cue")
	quit()
