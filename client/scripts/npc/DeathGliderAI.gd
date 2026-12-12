class_name DeathGliderAI
extends CharacterBody3D
## Server-authoritative flying Goa'uld Death Glider patrol, telegraph dive, strafing run, breakoff, smoking retreat, and hillside crash controller.

enum State {
	ORBIT_RECON,
	TELEGRAPH_DIVE,
	STRAFE_RUN,
	CLIMB_BREAKOFF,
	SMOKING_RETREAT,
	CRASHING,
	DESTROYED,
	FORCED_WITHDRAWAL,
}

signal state_changed(new_state: int, old_state: int)
signal telegraph_started(target_pos: Vector3)
signal strafe_fired(origin: Vector3, target_pos: Vector3)
signal smoking_retreat_started
signal crashed(drop_pos: Vector3, transponder: Node)
signal withdrawn(drop_pos: Vector3, transponder: Node)

const MODEL_PATH: String = "res://assets/vehicles/death_glider.glb"
const PLASMA_BOLT_PATH: String = "res://scenes/entities/PlasmaBolt.tscn"
const TRANSPONDER_SCENE_PATH: String = "res://scenes/props/GliderTransponder.tscn"
const SFX_SHRIEK_PATH: String = "res://audio/sfx_glider_shriek.wav"
const SFX_EXPLOSION_PATH: String = "res://audio/sfx_explosion.wav"
const SFX_GLIDER_PLASMA_PATH: String = "res://audio/sfx_glider_plasma.wav"
const SYNC_INTERVAL_S: float = 0.068  # ~14.7 Hz (strictly <= 15 Hz sync cap).

@export var flight_path_override: NodePath = NodePath("")
@export var crash_marker_name: String = "GliderCrashSite"
@export var cruise_altitude_agl: float = 52.0
@export var dive_altitude_agl: float = 24.0
@export var breakoff_altitude_agl: float = 64.0
@export var cruise_speed_mps: float = 24.0
@export var strafe_speed_mps: float = 30.0
@export var orbit_duration_s: float = 3.2
@export var telegraph_duration_s: float = 1.8
@export var strafe_duration_s: float = 2.6
@export var breakoff_duration_s: float = 4.0
@export var retreat_duration_s: float = 10.0
@export var crash_duration_s: float = 2.0
@export var strafe_fire_interval_s: float = 0.24
@export var plasma_bolt_speed_mps: float = 72.0
@export var plasma_bolt_damage: float = 14.0
@export var smoking_threshold_ratio: float = 0.50
@export var breakoff_vulnerability_mult: float = 1.35

var current_state: State = State.ORBIT_RECON
var last_telegraph_target: Vector3 = Vector3.ZERO
var dropped_transponder: Node = null

var _state_timer: float = 0.0
var _fire_timer: float = 0.0
var _muzzle_toggle: bool = false
var _path_distance: float = 0.0
var _flight_path: Path3D = null
var _fallback_curve: Curve3D = null
var _strafe_start_pos: Vector3 = Vector3.ZERO
var _strafe_end_pos: Vector3 = Vector3.ZERO
var _crash_start_pos: Vector3 = Vector3.ZERO
var _crash_target_pos: Vector3 = Vector3.ZERO
var _retreat_heading: Vector3 = Vector3(0.7, 0.25, -0.7).normalized()
var _bank_rad: float = 0.0
var _combat_stopped: bool = false
var _transponder_dropped: bool = false
var _applying_bonus_damage: bool = false
var _smoking_triggered: bool = false
var _laser_beam_length: float = 1.0

var _sync_timer: float = 0.0
var _sync_packets_sent: int = 0
var _sync_window_sim_s: float = 0.0
var _net_target_pos: Vector3 = Vector3.ZERO
var _net_target_rot: Vector3 = Vector3.ZERO
var _has_net_pose: bool = false

var _plasma_bolt_scene: PackedScene = null
var _transponder_scene: PackedScene = null
var _thruster_mat: StandardMaterial3D = null
var _telegraph_ground_ring: MeshInstance3D = null
var _telegraph_ring_mat: StandardMaterial3D = null

@onready var health_component: HealthComponent = $HealthComponent if has_node("HealthComponent") else null
@onready var _collision_shape: CollisionShape3D = $CollisionShape3D if has_node("CollisionShape3D") else null
@onready var _visuals: Node3D = $Visuals if has_node("Visuals") else null
@onready var _hull_mesh: MeshInstance3D = $Visuals/HullMesh if has_node("Visuals/HullMesh") else null
@onready var _fallback_visual: Node3D = $Visuals/FallbackVisual if has_node("Visuals/FallbackVisual") else null
@onready var _canopy_core: Marker3D = $Visuals/CanopyCore if has_node("Visuals/CanopyCore") else null
@onready var _muzzle_left: Marker3D = $Visuals/MuzzleLeft if has_node("Visuals/MuzzleLeft") else null
@onready var _muzzle_right: Marker3D = $Visuals/MuzzleRight if has_node("Visuals/MuzzleRight") else null
@onready var _thruster_left: Marker3D = $Visuals/ThrusterLeft if has_node("Visuals/ThrusterLeft") else null
@onready var _thruster_right: Marker3D = $Visuals/ThrusterRight if has_node("Visuals/ThrusterRight") else null
@onready var _thruster_glow_l: MeshInstance3D = $Visuals/ThrusterLeft/ThrusterGlowLeft if has_node("Visuals/ThrusterLeft/ThrusterGlowLeft") else null
@onready var _thruster_glow_r: MeshInstance3D = $Visuals/ThrusterRight/ThrusterGlowRight if has_node("Visuals/ThrusterRight/ThrusterGlowRight") else null
@onready var _smoke_left: MeshInstance3D = $Visuals/ThrusterLeft/SmokeLeft if has_node("Visuals/ThrusterLeft/SmokeLeft") else null
@onready var _smoke_right: MeshInstance3D = $Visuals/ThrusterRight/SmokeRight if has_node("Visuals/ThrusterRight/SmokeRight") else null
@onready var _telegraph_laser: MeshInstance3D = $Visuals/TelegraphLaser if has_node("Visuals/TelegraphLaser") else null


func _enter_tree() -> void:
	var net := get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and has_node("SpawnVisibility"):
		net.configure_mission_sync($SpawnVisibility)


func _ready() -> void:
	collision_layer = 4
	collision_mask = 0
	add_to_group(&"aerial_hostiles")
	_apply_glb_visual()
	_cache_scenes()
	_ensure_telegraph_ground_ring()
	if _telegraph_laser != null:
		_telegraph_laser.visible = false
	if _smoke_left != null:
		_smoke_left.visible = false
	if _smoke_right != null:
		_smoke_right.visible = false
	if _thruster_glow_l != null and _thruster_glow_l.material_override is StandardMaterial3D:
		_thruster_mat = (_thruster_glow_l.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		_thruster_glow_l.material_override = _thruster_mat
		if _thruster_glow_r != null:
			_thruster_glow_r.material_override = _thruster_mat

	if health_component != null:
		health_component.max_health = maxf(health_component.max_health, 720.0)
		health_component.current_health = health_component.max_health
		health_component.damage_taken.connect(_on_damage_taken)
		health_component.died.connect(_on_died)

	var is_srv: bool = not multiplayer.has_multiplayer_peer() or multiplayer.is_server()
	var net: Node = get_node_or_null("/root/NetworkManager")
	if net != null and net.has_signal(&"mission_restart_preparing"):
		var on_restarting := Callable(self, &"_on_mission_restart_preparing")
		if not net.is_connected(&"mission_restart_preparing", on_restarting):
			net.connect(&"mission_restart_preparing", on_restarting)
	if is_srv:
		_resolve_flight_path()
		_state_timer = orbit_duration_s
		_snap_to_curve(0.0, 0.016)
		_sync_window_sim_s = 0.0
	else:
		_net_target_pos = position
		_net_target_rot = rotation
		call_deferred(&"_request_late_join_snapshot")


func _exit_tree() -> void:
	_combat_stopped = true
	var net: Node = get_node_or_null("/root/NetworkManager")
	if net != null and net.has_signal(&"mission_restart_preparing"):
		var on_restarting := Callable(self, &"_on_mission_restart_preparing")
		if net.is_connected(&"mission_restart_preparing", on_restarting):
			net.disconnect(&"mission_restart_preparing", on_restarting)
	if _telegraph_laser != null and is_instance_valid(_telegraph_laser):
		_telegraph_laser.visible = false
	if _telegraph_ground_ring != null and is_instance_valid(_telegraph_ground_ring):
		_telegraph_ground_ring.visible = false


func _physics_process(delta: float) -> void:
	if _combat_stopped:
		return
	var is_srv: bool = not multiplayer.has_multiplayer_peer() or multiplayer.is_server()
	if not is_srv:
		return

	match current_state:
		State.ORBIT_RECON:
			_step_orbit(delta)
		State.TELEGRAPH_DIVE:
			_step_telegraph_dive(delta)
		State.STRAFE_RUN:
			_step_strafe_run(delta)
		State.CLIMB_BREAKOFF:
			_step_climb_breakoff(delta)
		State.SMOKING_RETREAT:
			_step_smoking_retreat(delta)
		State.CRASHING:
			_step_crashing(delta)
		State.DESTROYED, State.FORCED_WITHDRAWAL:
			pass

	_update_visual_effects(delta)
	_step_network_sync(delta)


func _process(delta: float) -> void:
	if _combat_stopped:
		return
	var is_srv: bool = not multiplayer.has_multiplayer_peer() or multiplayer.is_server()
	if not is_srv:
		if _has_net_pose:
			var blend: float = minf(1.0, delta * 14.0)
			position = position.lerp(_net_target_pos, blend)
			var cur_q: Quaternion = Quaternion.from_euler(rotation)
			var dst_q: Quaternion = Quaternion.from_euler(_net_target_rot)
			rotation = cur_q.slerp(dst_q, blend).get_euler()
		_update_visual_effects(delta)


func state_name() -> String:
	match current_state:
		State.ORBIT_RECON:
			return "ORBIT_RECON"
		State.TELEGRAPH_DIVE:
			return "TELEGRAPH_DIVE"
		State.STRAFE_RUN:
			return "STRAFE_RUN"
		State.CLIMB_BREAKOFF:
			return "CLIMB_BREAKOFF"
		State.SMOKING_RETREAT:
			return "SMOKING_RETREAT"
		State.CRASHING:
			return "CRASHING"
		State.DESTROYED:
			return "DESTROYED"
		State.FORCED_WITHDRAWAL:
			return "FORCED_WITHDRAWAL"
	return "UNKNOWN"


func health_ratio() -> float:
	if health_component == null or health_component.max_health <= 0.0:
		return 0.0
	return clampf(health_component.current_health / health_component.max_health, 0.0, 1.0)


func is_vulnerable_window() -> bool:
	return current_state == State.CLIMB_BREAKOFF or current_state == State.SMOKING_RETREAT


func get_sync_packet_count() -> int:
	return _sync_packets_sent


func get_sync_hz_window() -> float:
	if _sync_window_sim_s <= 0.001:
		return 0.0
	return float(_sync_packets_sent) / _sync_window_sim_s


func reset_sync_telemetry() -> void:
	_sync_packets_sent = 0
	_sync_window_sim_s = 0.0


func set_flight_path(path_node: Path3D) -> void:
	_flight_path = path_node
	_path_distance = 0.0
	if is_inside_tree() and (not multiplayer.has_multiplayer_peer() or multiplayer.is_server()):
		_snap_to_curve(0.0, 0.016)


func stand_down() -> void:
	_combat_stopped = true
	if _telegraph_laser != null:
		_telegraph_laser.visible = false
	if _telegraph_ground_ring != null:
		_telegraph_ground_ring.visible = false
	if is_in_group(&"aerial_hostiles"):
		remove_from_group(&"aerial_hostiles")


func _step_orbit(delta: float) -> void:
	_advance_along_curve(cruise_speed_mps, cruise_altitude_agl, delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_begin_telegraph_dive()


func _begin_telegraph_dive() -> void:
	_transition_state(State.TELEGRAPH_DIVE)
	_state_timer = telegraph_duration_s
	last_telegraph_target = _select_strafe_target()
	var right_vec: Vector3 = global_basis.x
	if right_vec.length_squared() < 0.01:
		right_vec = Vector3.RIGHT
	var sweep_dir: Vector3 = (-global_basis.z * Vector3(1, 0, 1)).normalized()
	if sweep_dir.length_squared() < 0.01:
		sweep_dir = Vector3.FORWARD
	_strafe_start_pos = last_telegraph_target - sweep_dir * 38.0 + Vector3(0.0, dive_altitude_agl + 8.0, 0.0)
	_strafe_end_pos = last_telegraph_target + sweep_dir * 38.0 + Vector3(0.0, dive_altitude_agl + 12.0, 0.0)
	telegraph_started.emit(last_telegraph_target)
	_notify_hud_telegraph()
	_play_shriek_on_all()


func _step_telegraph_dive(delta: float) -> void:
	var progress: float = 1.0 - clampf(_state_timer / maxf(0.1, telegraph_duration_s), 0.0, 1.0)
	var sweep_focus: Vector3 = last_telegraph_target.lerp(_select_strafe_target(), 0.25 * progress)
	last_telegraph_target = sweep_focus
	var desired_pos: Vector3 = global_position.lerp(_strafe_start_pos, minf(1.0, delta * 1.4))
	_fly_towards(desired_pos, delta, 0.35)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_begin_strafe_run()


func _begin_strafe_run() -> void:
	_transition_state(State.STRAFE_RUN)
	_state_timer = strafe_duration_s
	_fire_timer = 0.05


func _step_strafe_run(delta: float) -> void:
	var t: float = 1.0 - clampf(_state_timer / maxf(0.1, strafe_duration_s), 0.0, 1.0)
	var desired_pos: Vector3 = _strafe_start_pos.lerp(_strafe_end_pos, t)
	var dive_dip: float = sin(t * PI) * 6.0
	desired_pos.y = maxf(dive_altitude_agl - dive_dip, 16.0)
	_fly_towards(desired_pos, delta, 0.22)

	_fire_timer -= delta
	if _fire_timer <= 0.0:
		_fire_timer = strafe_fire_interval_s
		_fire_wing_bolt()

	_state_timer -= delta
	if _state_timer <= 0.0:
		_begin_climb_breakoff()


func _begin_climb_breakoff() -> void:
	_transition_state(State.CLIMB_BREAKOFF)
	_state_timer = breakoff_duration_s
	if _telegraph_laser != null:
		_telegraph_laser.visible = false


func _step_climb_breakoff(delta: float) -> void:
	_advance_along_curve(cruise_speed_mps * 0.9, breakoff_altitude_agl, delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_transition_state(State.ORBIT_RECON)
		_state_timer = orbit_duration_s


func _begin_smoking_retreat() -> void:
	if _smoking_triggered:
		return
	_smoking_triggered = true
	_transition_state(State.SMOKING_RETREAT)
	_state_timer = retreat_duration_s
	if _telegraph_laser != null:
		_telegraph_laser.visible = false
	var mission := MissionWorld.of(self)
	var anchor: Vector3 = mission.global_position if mission != null else Vector3.ZERO
	var away: Vector3 = (global_position - anchor) * Vector3(1, 0, 1)
	if away.length_squared() < 1.0:
		away = Vector3(1.0, 0.0, -1.0)
	_retreat_heading = (away.normalized() + Vector3(0.0, 0.28, 0.0)).normalized()
	smoking_retreat_started.emit()
	_notify_hud_status("DEATH GLIDER SMOKING — FINISH IT BEFORE IT ESCAPES!")


func _step_smoking_retreat(delta: float) -> void:
	var desired_pos: Vector3 = global_position + _retreat_heading * (cruise_speed_mps * 0.72) * delta
	_fly_towards(desired_pos, delta, 0.45)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_complete_forced_withdrawal()


func _complete_forced_withdrawal() -> void:
	if current_state == State.DESTROYED or current_state == State.FORCED_WITHDRAWAL:
		return
	collision_layer = 0
	var drop_pos: Vector3 = _resolve_drop_position(last_telegraph_target if last_telegraph_target != Vector3.ZERO else global_position)
	var xpdr: Node = _spawn_transponder(drop_pos)
	_transition_state(State.FORCED_WITHDRAWAL)
	if _visuals != null:
		_visuals.visible = false
	if is_in_group(&"aerial_hostiles"):
		remove_from_group(&"aerial_hostiles")
	withdrawn.emit(drop_pos, xpdr)
	_notify_hud_status("DEATH GLIDER FORCED TO WITHDRAW — RECOVER DROPPED TRANSPONDER!")


func _step_crashing(delta: float) -> void:
	var t: float = 1.0 - clampf(_state_timer / maxf(0.1, crash_duration_s), 0.0, 1.0)
	var arc_pos: Vector3 = _crash_start_pos.lerp(_crash_target_pos, t)
	arc_pos.y += sin(t * PI) * 6.0
	var next_dir: Vector3 = (arc_pos - global_position)
	if next_dir.length_squared() > 0.001:
		var fwd: Vector3 = next_dir.normalized()
		var up_axis: Vector3 = Vector3.FORWARD if absf(fwd.dot(Vector3.UP)) > 0.98 else Vector3.UP
		var target_basis: Basis = Basis.looking_at(fwd, up_axis)
		global_basis = global_basis.orthonormalized().slerp(target_basis, minf(1.0, delta * 6.0))
	global_position = arc_pos
	if _visuals != null:
		_visuals.rotate_z(delta * 4.2)

	_state_timer -= delta
	if _state_timer <= 0.0:
		_finish_crash()


func _finish_crash() -> void:
	if current_state == State.DESTROYED:
		return
	collision_layer = 0
	_play_crash_explosion_all(_crash_target_pos)
	var drop_pos: Vector3 = _resolve_drop_position(_crash_target_pos)
	var xpdr: Node = _spawn_transponder(drop_pos)
	_transition_state(State.DESTROYED)
	if _telegraph_laser != null:
		_telegraph_laser.visible = false
	if is_in_group(&"aerial_hostiles"):
		remove_from_group(&"aerial_hostiles")
	crashed.emit(drop_pos, xpdr)
	_notify_hud_status("DEATH GLIDER DOWN! RECOVER FLIGHT TRANSPONDER AT THE CRASH PERIMETER.")


func _on_damage_taken(amount: float, source: Node, _damage_type: String = "") -> void:
	if _combat_stopped or health_component == null:
		return
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		if current_state == State.CLIMB_BREAKOFF and not _applying_bonus_damage and health_component.current_health > 0.0:
			var bonus: float = amount * maxf(0.0, breakoff_vulnerability_mult - 1.0)
			if bonus > 0.05:
				_applying_bonus_damage = true
				health_component.take_damage(bonus, source, "weakspot")
				_applying_bonus_damage = false
				if health_component.current_health <= 0.0:
					return

		if health_component.current_health > 0.0 \
				and health_component.current_health <= health_component.max_health * smoking_threshold_ratio \
				and current_state in [State.ORBIT_RECON, State.TELEGRAPH_DIVE, State.STRAFE_RUN, State.CLIMB_BREAKOFF]:
			_begin_smoking_retreat()


func _on_died() -> void:
	if _combat_stopped or current_state == State.CRASHING or current_state == State.DESTROYED or current_state == State.FORCED_WITHDRAWAL:
		return
	collision_layer = 0
	if _telegraph_laser != null:
		_telegraph_laser.visible = false
	_crash_start_pos = global_position
	_crash_target_pos = _select_crash_site()
	_state_timer = crash_duration_s
	_transition_state(State.CRASHING)


func _select_crash_site() -> Vector3:
	var mission := MissionWorld.of(self)
	if mission != null:
		var marker: Node3D = mission.get_node_or_null("Exterior/" + crash_marker_name) as Node3D
		if marker == null:
			marker = mission.get_node_or_null(crash_marker_name) as Node3D
		if marker != null:
			return marker.global_position
		return mission.to_global(Vector3(-36.0, 0.35, -18.0))
	return Vector3(-36.0, 0.35, -18.0)


func _resolve_drop_position(around_pos: Vector3) -> Vector3:
	var mission := MissionWorld.of(self)
	var base: Vector3 = around_pos
	base.y = 0.0
	if mission != null:
		var clearing: Node3D = mission.get_node_or_null("Exterior/ClearingFocus") as Node3D
		var center: Vector3 = clearing.global_position if clearing != null else mission.to_global(Vector3(0.0, 0.0, 22.0))
		var offset: Vector3 = Vector3(base.x - center.x, 0.0, base.z - center.z)
		if offset.length() > 38.0:
			offset = offset.normalized() * 34.0
		base = Vector3(center.x + offset.x, center.y + 4.0, center.z + offset.z)
	else:
		base = Vector3(clampf(base.x, -42.0, 42.0), 4.0, clampf(base.z, -24.0, 64.0))

	if is_inside_tree() and get_world_3d() != null and get_world_3d().direct_space_state != null:
		var query := PhysicsRayQueryParameters3D.create(base, base + Vector3.DOWN * 16.0, 1)
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			var hit_p: Vector3 = hit["position"]
			return Vector3(hit_p.x, hit_p.y + 0.05, hit_p.z)
	return Vector3(base.x, 0.05, base.z)


func _spawn_transponder(drop_pos: Vector3) -> Node:
	if _transponder_dropped and is_instance_valid(dropped_transponder):
		return dropped_transponder
	if _transponder_scene == null:
		return null
	_transponder_dropped = true
	var mission := MissionWorld.of(self)
	var container: Node = null
	if mission != null:
		container = mission.get_node_or_null("Pickups")
		if container == null:
			container = mission
	else:
		container = get_parent()
	if container == null:
		return null
	var xpdr := _transponder_scene.instantiate() as Node3D
	if xpdr == null:
		return null
	xpdr.name = "GliderTransponder_%s" % name
	if container is Node3D:
		xpdr.position = (container as Node3D).to_local(drop_pos)
	else:
		xpdr.position = drop_pos
	container.add_child(xpdr, true)
	dropped_transponder = xpdr
	if mission != null and mission.has_method(&"notify_transponder_dropped"):
		mission.call(&"notify_transponder_dropped", xpdr)
	return xpdr


func _select_strafe_target() -> Vector3:
	var mission := MissionWorld.of(self)
	var best_pos: Vector3 = Vector3(0.0, 0.25, 22.0)
	if mission != null:
		var clearing: Node3D = mission.get_node_or_null("Exterior/ClearingFocus") as Node3D
		if clearing != null:
			best_pos = Vector3(clearing.global_position.x, clearing.global_position.y + 0.25, clearing.global_position.z)
		elif mission is Node3D:
			best_pos = (mission as Node3D).to_global(Vector3(0.0, 0.25, 22.0))

	for p: Node in MissionWorld.in_group(self, &"players"):
		var op := p as PlayerController3D
		if op == null or not is_instance_valid(op) or op.health_component == null:
			continue
		if op.health_component.is_dead or op.health_component.is_downed:
			continue
		return Vector3(op.global_position.x, op.global_position.y + 0.2, op.global_position.z)
	return best_pos


func _fire_wing_bolt() -> void:
	if _plasma_bolt_scene == null or not is_inside_tree():
		return
	var parent: Node = MissionWorld.fx_parent(self)
	if parent == null:
		return
	var muzzle: Marker3D = _muzzle_left if not _muzzle_toggle else _muzzle_right
	_muzzle_toggle = not _muzzle_toggle
	var origin: Vector3 = muzzle.global_position if muzzle != null else global_position + (-global_basis.z * 2.2)

	var progress: float = 1.0 - clampf(_state_timer / maxf(0.1, strafe_duration_s), 0.0, 1.0)
	var sweep_offset: Vector3 = (-global_basis.z * Vector3(1, 0, 1)).normalized() * ((progress - 0.5) * 14.0)
	var aim_point: Vector3 = last_telegraph_target + sweep_offset
	var dir: Vector3 = (aim_point - origin).normalized()
	if dir.length_squared() < 0.01:
		dir = -global_basis.z

	var bolt := _plasma_bolt_scene.instantiate() as PlasmaBolt
	if bolt == null:
		return
	parent.add_child(bolt)
	bolt.speed = plasma_bolt_speed_mps
	bolt.damage = plasma_bolt_damage
	bolt.max_lifetime_s = 3.0
	bolt.fire_sound_path = SFX_GLIDER_PLASMA_PATH
	bolt.fire_volume_db = -3.0
	bolt.fire_pitch_jitter = 0.06
	bolt.fire_max_distance = 120.0
	bolt.initialize(origin, dir, self, true)
	strafe_fired.emit(origin, aim_point)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		SGCNetworkManager.mission_rpc(self, &"sync_strafe_bolt_fx", [origin, dir], health_component)


func _advance_along_curve(speed_mps: float, target_altitude: float, delta: float) -> void:
	var curve: Curve3D = _get_curve()
	if curve == null or curve.get_baked_length() <= 1.0:
		return
	var total_len: float = curve.get_baked_length()
	_path_distance = fmod(_path_distance + speed_mps * delta, total_len)
	_snap_to_curve(target_altitude, delta)


func _snap_to_curve(altitude_override: float, delta: float) -> void:
	var curve: Curve3D = _get_curve()
	if curve == null or curve.get_baked_length() <= 1.0:
		return
	var total_len: float = curve.get_baked_length()
	var local_sample: Vector3 = curve.sample_baked(_path_distance)
	var ahead_sample: Vector3 = curve.sample_baked(fmod(_path_distance + 2.5, total_len))
	var world_base: Vector3 = _flight_path.to_global(local_sample) if _flight_path != null else local_sample
	var world_ahead: Vector3 = _flight_path.to_global(ahead_sample) if _flight_path != null else ahead_sample
	if altitude_override > 1.0:
		world_base.y = lerpf(global_position.y if _path_distance > 0.01 else world_base.y, altitude_override, minf(1.0, delta * 2.2))
		world_ahead.y = world_base.y

	var fwd: Vector3 = world_ahead - world_base
	if fwd.length_squared() > 0.001:
		var look_dir: Vector3 = fwd.normalized()
		var ahead2_local: Vector3 = curve.sample_baked(fmod(_path_distance + 6.5, total_len))
		var world_ahead2: Vector3 = _flight_path.to_global(ahead2_local) if _flight_path != null else ahead2_local
		var next_fwd: Vector3 = (world_ahead2 - world_ahead)
		var turn_sign: float = 0.0
		if next_fwd.length_squared() > 0.001:
			turn_sign = look_dir.cross(next_fwd.normalized()).y
		var target_bank: float = clampf(turn_sign * 4.5, -0.72, 0.72)
		_bank_rad = lerpf(_bank_rad, target_bank, minf(1.0, delta * 4.0))
		var up_axis: Vector3 = Vector3.FORWARD if absf(look_dir.dot(Vector3.UP)) > 0.98 else Vector3.UP
		var target_basis: Basis = Basis.looking_at(look_dir, up_axis).rotated(Vector3.FORWARD, _bank_rad)
		global_basis = target_basis
	global_position = world_base


func _fly_towards(desired_pos: Vector3, delta: float, bank_hint: float) -> void:
	var diff: Vector3 = desired_pos - global_position
	if diff.length_squared() > 0.002:
		var fwd: Vector3 = diff.normalized()
		_bank_rad = lerpf(_bank_rad, bank_hint, minf(1.0, delta * 3.0))
		var up_axis: Vector3 = Vector3.FORWARD if absf(fwd.dot(Vector3.UP)) > 0.98 else Vector3.UP
		var target_basis: Basis = Basis.looking_at(fwd, up_axis).rotated(Vector3.FORWARD, _bank_rad)
		global_basis = global_basis.orthonormalized().slerp(target_basis, minf(1.0, delta * 5.0))
	global_position = desired_pos


func _get_curve() -> Curve3D:
	if _flight_path != null and is_instance_valid(_flight_path) and _flight_path.curve != null:
		return _flight_path.curve
	if _fallback_curve == null:
		_fallback_curve = Curve3D.new()
		var mission := MissionWorld.of(self)
		var center: Vector3 = (mission as Node3D).to_global(Vector3(0.0, cruise_altitude_agl, 22.0)) if mission is Node3D else Vector3(0.0, cruise_altitude_agl, 22.0)
		var rx: float = 54.0
		var rz: float = 46.0
		for i: int in range(8):
			var angle: float = float(i) * TAU / 8.0
			_fallback_curve.add_point(center + Vector3(cos(angle) * rx, 0.0, sin(angle) * rz))
		_fallback_curve.closed = true
	return _fallback_curve


func _resolve_flight_path() -> void:
	if not flight_path_override.is_empty():
		var override_node := get_node_or_null(flight_path_override) as Path3D
		if override_node != null:
			_flight_path = override_node
			return
	var mission := MissionWorld.of(self)
	if mission != null:
		var path_node := mission.get_node_or_null("Exterior/AirRaidLoop") as Path3D
		if path_node == null:
			path_node = mission.get_node_or_null("AirRaidLoop") as Path3D
		if path_node != null:
			_flight_path = path_node


func _apply_glb_visual() -> void:
	var cached: Dictionary = DeathGliderProp.get_or_load_cached_assets(get_tree() if is_inside_tree() else null, MODEL_PATH)
	if cached.is_empty():
		if _fallback_visual != null:
			_fallback_visual.visible = true
		return
	var mesh_lod1: ArrayMesh = cached.get("lod1_mesh") as ArrayMesh
	var mesh_lod0: ArrayMesh = cached.get("lod0_mesh") as ArrayMesh
	var chosen: ArrayMesh = mesh_lod1 if mesh_lod1 != null else mesh_lod0
	if _hull_mesh != null and chosen != null:
		_hull_mesh.mesh = chosen
		if _fallback_visual != null:
			_fallback_visual.visible = false
	var sockets: Dictionary = cached.get("sockets", {})
	var socket_map: Dictionary = {
		&"CanopyCore": _canopy_core,
		&"MuzzleLeft": _muzzle_left,
		&"MuzzleRight": _muzzle_right,
		&"ThrusterLeft": _thruster_left,
		&"ThrusterRight": _thruster_right,
	}
	for sname: StringName in socket_map.keys():
		var marker: Marker3D = socket_map[sname] as Marker3D
		if marker != null and sockets.has(sname) and sockets[sname] is Transform3D:
			marker.transform = sockets[sname] as Transform3D


func _cache_scenes() -> void:
	if ResourceLoader.exists(PLASMA_BOLT_PATH):
		_plasma_bolt_scene = load(PLASMA_BOLT_PATH) as PackedScene
	if ResourceLoader.exists(TRANSPONDER_SCENE_PATH):
		_transponder_scene = load(TRANSPONDER_SCENE_PATH) as PackedScene


func _update_visual_effects(_delta: float) -> void:
	if _smoke_left != null:
		var smoking: bool = current_state == State.SMOKING_RETREAT or current_state == State.CRASHING
		_smoke_left.visible = smoking
		if _smoke_right != null:
			_smoke_right.visible = smoking
	if _thruster_mat != null:
		if current_state == State.CLIMB_BREAKOFF:
			_thruster_mat.albedo_color = Color(1.0, 0.85, 0.35, 1.0)
			if _thruster_glow_l != null:
				_thruster_glow_l.scale = Vector3.ONE * 1.85
			if _thruster_glow_r != null:
				_thruster_glow_r.scale = Vector3.ONE * 1.85
		elif current_state == State.SMOKING_RETREAT or current_state == State.CRASHING:
			_thruster_mat.albedo_color = Color(1.0, 0.32, 0.08, 1.0)
			if _thruster_glow_l != null:
				_thruster_glow_l.scale = Vector3.ONE * 1.3
			if _thruster_glow_r != null:
				_thruster_glow_r.scale = Vector3.ONE * 0.7
		else:
			_thruster_mat.albedo_color = Color(0.95, 0.58, 0.16, 1.0)
			if _thruster_glow_l != null:
				_thruster_glow_l.scale = Vector3.ONE
			if _thruster_glow_r != null:
				_thruster_glow_r.scale = Vector3.ONE

	if _telegraph_laser != null:
		var show_laser: bool = (current_state == State.TELEGRAPH_DIVE or current_state == State.STRAFE_RUN) \
				and last_telegraph_target != Vector3.ZERO \
				and DisplayServer.get_name() != "headless"
		_telegraph_laser.visible = show_laser
		if show_laser and _canopy_core != null and is_inside_tree():
			var start_w: Vector3 = _canopy_core.global_position
			var diff_w: Vector3 = last_telegraph_target - start_w
			var dist: float = diff_w.length()
			if dist > 0.5:
				_telegraph_laser.global_position = start_w + diff_w * 0.5
				var up_axis: Vector3 = Vector3.FORWARD if absf(diff_w.normalized().dot(Vector3.UP)) > 0.98 else Vector3.UP
				_telegraph_laser.look_at(last_telegraph_target, up_axis)
				_telegraph_laser.scale = Vector3(1.0, 1.0, dist)
		if _telegraph_ground_ring != null:
			_telegraph_ground_ring.visible = show_laser
			if show_laser and is_inside_tree():
				_telegraph_ground_ring.global_position = last_telegraph_target + Vector3(0.0, 0.14, 0.0)
				_telegraph_ground_ring.global_rotation = Vector3.ZERO
				var pulse_t: float = 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.014)
				var r_scale: float = 0.85 + pulse_t * 0.30
				_telegraph_ground_ring.scale = Vector3(r_scale, 1.0, r_scale)
				if _telegraph_ring_mat != null:
					_telegraph_ring_mat.albedo_color = Color(1.0, 0.25 + 0.35 * pulse_t, 0.10, 0.55 + 0.35 * pulse_t)


func _ensure_telegraph_ground_ring() -> void:
	if _visuals == null or _telegraph_ground_ring != null:
		return
	var ring := MeshInstance3D.new()
	ring.name = "GroundTelegraphRing"
	ring.top_level = true
	ring.visible = false
	var torus := TorusMesh.new()
	torus.inner_radius = 2.6
	torus.outer_radius = 3.25
	torus.rings = 32
	torus.ring_segments = 8
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 0.30, 0.12, 0.82)
	ring.material_override = mat
	_visuals.add_child(ring)
	_telegraph_ground_ring = ring
	_telegraph_ring_mat = mat


func _transition_state(next_state: State) -> void:
	var prev: State = current_state
	if prev == next_state:
		return
	current_state = next_state
	state_changed.emit(int(next_state), int(prev))
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		var hp_now: float = health_component.current_health if health_component != null else 0.0
		_broadcast_state(int(next_state), last_telegraph_target, hp_now)


func _step_network_sync(delta: float) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	if current_state == State.DESTROYED or current_state == State.FORCED_WITHDRAWAL:
		return
	_sync_window_sim_s += delta
	_sync_timer += delta
	if _sync_timer < SYNC_INTERVAL_S:
		return
	_sync_timer -= SYNC_INTERVAL_S
	var hp_now: float = health_component.current_health if health_component != null else 0.0
	SGCNetworkManager.mission_rpc(
		self,
		&"sync_glider_pose",
		[position, rotation, int(current_state), last_telegraph_target, hp_now],
		health_component
	)
	_sync_packets_sent += 1


func _broadcast_state(p_state: int, p_target: Vector3, p_hp: float) -> void:
	SGCNetworkManager.mission_rpc(
		self,
		&"sync_glider_state",
		[position, rotation, p_state, p_target, p_hp],
		health_component
	)
	_sync_packets_sent += 1


func _on_mission_restart_preparing() -> void:
	_combat_stopped = true
	set_physics_process(false)


func _request_late_join_snapshot() -> void:
	if _combat_stopped or is_queued_for_deletion() or not is_inside_tree():
		return
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		return
	var net: Node = get_node_or_null("/root/NetworkManager")
	if net != null and bool(net.call(&"is_in_active_session")) and multiplayer == net.multiplayer:
		if not bool(net.get("mission_started")) or bool(net.get("restart_pending")):
			return
	if multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		request_glider_snapshot.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func request_glider_snapshot() -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		return
	var net: Node = get_node_or_null("/root/NetworkManager")
	if net != null and net.is_in_active_session() and multiplayer == net.multiplayer:
		if not (net.get("mission_ready_peers") as Dictionary).has(sender_id):
			return
	var hp_now: float = health_component.current_health if health_component != null else 0.0
	sync_glider_state.rpc_id(sender_id, position, rotation, int(current_state), last_telegraph_target, hp_now)


@rpc("authority", "call_remote", "unreliable_ordered")
func sync_glider_pose(p_pos: Vector3, p_rot: Vector3, p_state: int, p_target: Vector3, p_hp: float) -> void:
	if multiplayer.is_server():
		return
	_net_target_pos = p_pos
	_net_target_rot = p_rot
	_has_net_pose = true
	last_telegraph_target = p_target
	if health_component != null:
		health_component.current_health = clampf(p_hp, 0.0, health_component.max_health)
	if int(current_state) != p_state:
		var prev: State = current_state
		current_state = p_state as State
		state_changed.emit(p_state, int(prev))


@rpc("authority", "call_remote", "reliable")
func sync_glider_state(p_pos: Vector3, p_rot: Vector3, p_state: int, p_target: Vector3, p_hp: float) -> void:
	if multiplayer.is_server():
		return
	_net_target_pos = p_pos
	_net_target_rot = p_rot
	position = p_pos
	rotation = p_rot
	_has_net_pose = true
	last_telegraph_target = p_target
	if health_component != null:
		health_component.current_health = clampf(p_hp, 0.0, health_component.max_health)
	var prev: State = current_state
	current_state = p_state as State
	if current_state == State.DESTROYED or current_state == State.FORCED_WITHDRAWAL:
		collision_layer = 0
		if _telegraph_laser != null:
			_telegraph_laser.visible = false
		if _telegraph_ground_ring != null:
			_telegraph_ground_ring.visible = false
	if current_state == State.FORCED_WITHDRAWAL and _visuals != null:
		_visuals.visible = false
	if int(prev) != p_state:
		state_changed.emit(p_state, int(prev))


@rpc("authority", "call_remote", "unreliable")
func sync_strafe_bolt_fx(p_origin: Vector3, p_dir: Vector3) -> void:
	if multiplayer.is_server() or DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	if _plasma_bolt_scene == null:
		return
	var parent: Node = MissionWorld.fx_parent(self)
	if parent == null:
		return
	var bolt := _plasma_bolt_scene.instantiate() as PlasmaBolt
	if bolt == null:
		return
	parent.add_child(bolt)
	bolt.speed = plasma_bolt_speed_mps
	bolt.damage = 0.0  # Visual client copy; server runs authoritative bolt hit.
	bolt.max_lifetime_s = 2.0
	bolt.fire_sound_path = SFX_GLIDER_PLASMA_PATH
	bolt.fire_volume_db = -3.0
	bolt.fire_pitch_jitter = 0.06
	bolt.fire_max_distance = 120.0
	bolt.initialize(p_origin, p_dir, self, true)
	bolt.collision_mask = 1  # Stop on world only visually.


@rpc("authority", "call_local", "reliable")
func play_dive_shriek_fx(p_pos: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	if not ResourceLoader.exists(SFX_SHRIEK_PATH):
		return
	var ctx: Node = MissionWorld.fx_parent(self)
	if ctx == null:
		return
	var audio := AudioStreamPlayer3D.new()
	audio.stream = load(SFX_SHRIEK_PATH)
	audio.bus = &"SFX"
	audio.pitch_scale = randf_range(0.96, 1.04)
	audio.max_distance = 140.0
	audio.unit_size = 24.0
	ctx.add_child(audio)
	audio.global_position = p_pos
	audio.finished.connect(audio.queue_free)
	audio.play()


@rpc("authority", "call_local", "reliable")
func play_crash_explosion_fx(p_pos: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	var ctx: Node = MissionWorld.fx_parent(self)
	if ctx == null:
		return
	var blast := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 3.2
	sphere.height = 6.4
	blast.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.52, 0.12, 0.92)
	blast.material_override = mat
	ctx.add_child(blast)
	blast.global_position = p_pos
	var tw := blast.create_tween()
	tw.tween_property(blast, "scale", Vector3.ONE * 3.5, 0.35)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tw.tween_callback(blast.queue_free)
	if ResourceLoader.exists(SFX_EXPLOSION_PATH):
		var audio := AudioStreamPlayer3D.new()
		audio.stream = load(SFX_EXPLOSION_PATH)
		audio.bus = &"SFX"
		audio.max_distance = 160.0
		audio.unit_size = 30.0
		ctx.add_child(audio)
		audio.global_position = p_pos
		audio.finished.connect(audio.queue_free)
		audio.play()


func _play_shriek_on_all() -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		SGCNetworkManager.mission_rpc(self, &"play_dive_shriek_fx", [global_position], health_component)
	play_dive_shriek_fx(global_position)


func _play_crash_explosion_all(crash_pos: Vector3) -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		SGCNetworkManager.mission_rpc(self, &"play_crash_explosion_fx", [crash_pos], health_component)
	play_crash_explosion_fx(crash_pos)


func _notify_hud_telegraph() -> void:
	_notify_hud_status("INCOMING DEATH GLIDER STRAFE — TAKE COVER!")


func _notify_hud_status(msg: String) -> void:
	var mission := MissionWorld.of(self)
	if mission != null and mission.has_method(&"show_tactical_notice"):
		mission.call(&"show_tactical_notice", msg)
	else:
		var hud_node: Variant = mission.get(&"hud") if mission != null else MissionWorld.find(self, "HUD")
		var hud := hud_node as Node
		if hud == null:
			hud = MissionWorld.find(self, "TacticalHUD")
		if hud != null and hud.has_method(&"show_squad_order_toast"):
			hud.call(&"show_squad_order_toast", msg, 3.2)
