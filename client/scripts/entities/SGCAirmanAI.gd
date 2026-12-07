class_name SGCAirmanAI
extends CharacterBody3D
## SGC Airman AI Base Defender Fireteam.
## Spawns in Armory / Staging corridors on Sublevel 28, scrambles to the Gate Room upon Red Alert,
## returns fire with MP5 bursts, mounts unmanned .50 Cal turrets, holds tactical corners & sandbag lines,
## peeks to lay down suppressive hallway fire, and coordinates player-led leapfrog bounding overwatch.

signal airman_downed(airman: SGCAirmanAI)
signal airman_revived(airman: SGCAirmanAI)
signal airman_died(airman: SGCAirmanAI)
signal turret_mounted(turret: DeployableTurret)
signal turret_dismounted(turret: DeployableTurret)
signal order_acknowledged(airman: SGCAirmanAI, order_type: String)
signal corner_held(airman: SGCAirmanAI, anchor_pos: Vector3)
signal leapfrog_started(airman: SGCAirmanAI, target_pos: Vector3)
signal leapfrog_completed(airman: SGCAirmanAI, anchor_pos: Vector3)
signal hallway_suppressed(airman: SGCAirmanAI, hallway_dir: Vector3)
signal mp5_visual_fired

enum State {
	STAGING,
	SCRAMBLE,
	COMBAT,
	MAN_TURRET,
	REVIVE_PLAYER,
	MOVE_TO_TURRET,
	ORDER_MOVE,
	ORDER_REGROUP,
	DOWNED,
	DEAD,
	HOLD_CORNER,
	LEAPFROG_ADVANCE,
	COVER_FIRE
}

@export var airman_callsign: String = "AIRMAN DAVIS":
	set(value):
		airman_callsign = value
		if nameplate != null:
			nameplate.text = value
@export var move_speed: float = 5.2
@export var weapon_damage: float = 9.0
@export var fire_rate_rpm: float = 600.0
@export var combat_range: float = 22.0
@export var tactical_reach_turret_dist: float = 8.0
@export var peeking_burst_duration: float = 1.2
@export var peeking_cooldown_duration: float = 0.8
@export var mp5_spread_deg: float = 4.8
@export var mp5_moving_spread_bonus_deg: float = 2.2
@export var mp5_suppressive_spread_bonus_deg: float = 1.8
@export var burst_rounds_min: int = 3
@export var burst_rounds_max: int = 5
@export var burst_pause_min_s: float = 0.75
@export var burst_pause_max_s: float = 1.25
@export var mp5_magazine_size: int = 24
@export var mp5_reload_duration_s: float = 2.4
@export var turret_aim_slew_deg_per_s: float = 52.0
@export var turret_spread_deg: float = 6.5
@export var turret_burst_min_s: float = 0.7
@export var turret_burst_max_s: float = 1.1
@export var turret_cooldown_min_s: float = 1.6
@export var turret_cooldown_max_s: float = 2.4
@export var turret_ai_damage_scale: float = 0.42

var current_state: State = State.STAGING
var fire_cooldown: float = 0.0
var revive_channel_time: float = 0.0
const REVIVE_DURATION_S: float = 2.5
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var mp5_ammo_in_mag: int = 24
var is_reloading_mp5: bool = false
var _reload_timer: float = 0.0
var _burst_shots_left: int = 0
var _burst_pause_timer: float = 0.0
var _turret_burst_timer: float = 0.0
var _turret_cooldown_timer: float = 0.0
var _turret_aim_dir: Vector3 = Vector3.ZERO
var _fallback_cooldown: float = 0.0
var _turret_remount_cooldown: float = 0.0

var is_in_cover: bool = false
var is_crouching: bool = false
var is_peeking: bool = false
var peek_timer: float = 0.0
var is_suppressing: bool = false
var suppress_timer: float = 0.0
var current_aim_target: Vector3 = Vector3.ZERO

var current_anchor_position: Vector3 = Vector3.ZERO
var current_anchor_facing: Vector3 = Vector3(0.0, 0.0, -1.0)
var current_anchor_type: String = "corner"

var target_advance_position: Vector3 = Vector3.ZERO
var target_advance_facing: Vector3 = Vector3(0.0, 0.0, -1.0)
var target_advance_type: String = "corner"
var is_leapfrogging_advancing: bool = false
var is_providing_cover_fire: bool = false
var is_hallway_secured: bool = false

var current_scramble_waypoint_index: int = 0
var navigator: SGCNavigator
var _modular_tactics := false
var _explicit_hold_order: bool = false

const TACTICAL_ANCHORS: Array[Dictionary] = [
	# Gate Room Arena & Sandbags
	{"pos": Vector3(-5.0, 0.1, 5.8), "dir": Vector3(0.0, 0.0, -1.0), "sector": "GATE_ROOM", "type": "sandbag"},
	{"pos": Vector3(2.5, 0.1, 5.8), "dir": Vector3(0.0, 0.0, -1.0), "sector": "GATE_ROOM", "type": "sandbag"},
	{"pos": Vector3(0.0, 0.1, 1.8), "dir": Vector3(0.0, 0.0, -1.0), "sector": "GATE_ROOM", "type": "sandbag"},
	{"pos": Vector3(3.8, 0.1, 7.8), "dir": Vector3(0.0, 0.0, 1.0), "sector": "GATE_ROOM", "type": "doorway_jamb"},
	{"pos": Vector3(6.2, 0.1, 7.8), "dir": Vector3(0.0, 0.0, 1.0), "sector": "GATE_ROOM", "type": "doorway_jamb"},
	{"pos": Vector3(18.0, 0.1, 4.0), "dir": Vector3(1.0, 0.0, 0.0), "sector": "GATE_ROOM", "type": "doorway_jamb"},
	{"pos": Vector3(-18.0, 0.1, 4.0), "dir": Vector3(-1.0, 0.0, 0.0), "sector": "GATE_ROOM", "type": "doorway_jamb"},
	# Control Room
	{"pos": Vector3(5.0, 0.1, 8.5), "dir": Vector3(0.0, 0.0, -1.0), "sector": "CONTROL_ROOM", "type": "corner"},
	{"pos": Vector3(5.0, 0.1, 14.0), "dir": Vector3(0.0, 0.0, 1.0), "sector": "CONTROL_ROOM", "type": "corner"},
	{"pos": Vector3(12.0, 0.1, 15.0), "dir": Vector3(1.0, 0.0, 0.0), "sector": "CONTROL_ROOM", "type": "doorway_jamb"},
	{"pos": Vector3(0.0, 0.1, 21.0), "dir": Vector3(0.0, 0.0, 1.0), "sector": "CONTROL_ROOM", "type": "doorway_jamb"},
	# Fallback Hallway
	{"pos": Vector3(0.0, 0.1, 23.0), "dir": Vector3(0.0, 0.0, -1.0), "sector": "FALLBACK_HALLWAY", "type": "doorway_jamb"},
	{"pos": Vector3(2.5, 0.1, 28.0), "dir": Vector3(0.0, 0.0, 1.0), "sector": "FALLBACK_HALLWAY", "type": "corner"},
	{"pos": Vector3(-1.5, 0.1, 35.8), "dir": Vector3(0.0, 0.0, -1.0), "sector": "FALLBACK_HALLWAY", "type": "sandbag"},
	{"pos": Vector3(2.5, 0.1, 35.5), "dir": Vector3(1.0, 0.0, 0.0), "sector": "FALLBACK_HALLWAY", "type": "corner"},
	# Connector Tunnel
	{"pos": Vector3(5.0, 0.1, 36.0), "dir": Vector3(1.0, 0.0, 0.0), "sector": "CONNECTOR_TUNNEL", "type": "doorway_jamb"},
	{"pos": Vector3(11.5, 0.1, 36.0), "dir": Vector3(1.0, 0.0, 0.0), "sector": "CONNECTOR_TUNNEL", "type": "corner"},
	{"pos": Vector3(17.5, 0.1, 36.0), "dir": Vector3(1.0, 0.0, 0.0), "sector": "CONNECTOR_TUNNEL", "type": "doorway_jamb"},
	# Round Hallway
	{"pos": Vector3(20.0, 0.1, 36.0), "dir": Vector3(-1.0, 0.0, 0.0), "sector": "ROUND_HALLWAY", "type": "corner"},
	{"pos": Vector3(26.0, 0.1, 36.0), "dir": Vector3(1.0, 0.0, 0.0), "sector": "ROUND_HALLWAY", "type": "corner"},
	{"pos": Vector3(24.0, 0.1, 22.0), "dir": Vector3(0.0, 0.0, -1.0), "sector": "ROUND_HALLWAY", "type": "doorway_jamb"},
	{"pos": Vector3(34.0, 0.1, 36.0), "dir": Vector3(1.0, 0.0, 0.0), "sector": "ROUND_HALLWAY", "type": "doorway_jamb"},
	# East Corridor
	{"pos": Vector3(18.5, 0.1, 4.0), "dir": Vector3(-1.0, 0.0, 0.0), "sector": "EAST_CORRIDOR", "type": "doorway_jamb"},
	{"pos": Vector3(22.5, 0.1, 6.0), "dir": Vector3(0.0, 0.0, 1.0), "sector": "EAST_CORRIDOR", "type": "corner"},
	{"pos": Vector3(22.5, 0.1, 9.6), "dir": Vector3(0.0, 0.0, 1.0), "sector": "EAST_CORRIDOR", "type": "doorway_jamb"},
	# Elevator Lobby
	{"pos": Vector3(22.5, 0.1, 10.5), "dir": Vector3(0.0, 0.0, -1.0), "sector": "ELEVATOR_LOBBY", "type": "corner"},
	{"pos": Vector3(24.0, 0.1, 18.0), "dir": Vector3(0.0, 0.0, 1.0), "sector": "ELEVATOR_LOBBY", "type": "corner"},
	# Armory
	{"pos": Vector3(36.0, 0.1, 36.0), "dir": Vector3(-1.0, 0.0, 0.0), "sector": "ARMORY", "type": "doorway_jamb"},
	{"pos": Vector3(42.0, 0.1, 34.0), "dir": Vector3(-1.0, 0.0, 0.0), "sector": "ARMORY", "type": "corner"}
]

var mounted_turret: DeployableTurret = null
var current_target_jaffa: JaffaAI = null
var target_player_to_revive: CharacterBody3D = null
var target_turret_to_mount: DeployableTurret = null
var ordered_position: Vector3 = Vector3.ZERO
var order_leader: CharacterBody3D = null
var current_sector: String = "GATE_ROOM"

@onready var health_component: HealthComponent = $HealthComponent if has_node("HealthComponent") else null
@onready var body_mesh: Node3D = $Visuals/BodyMesh if has_node("Visuals/BodyMesh") else null
@onready var nameplate: Label3D = $Nameplate if has_node("Nameplate") else null


func _enter_tree() -> void:
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and has_node("MultiplayerSynchronizer"):
		net.configure_mission_sync($MultiplayerSynchronizer)


func _ready() -> void:
	collision_mask |= 128
	navigator = SGCNavigator.new(self)
	_modular_tactics = LevelNavigator.find_level(self) != null
	add_to_group("sgc_airmen")
	add_to_group("allies")
	add_to_group("airmen")

	if health_component != null:
		health_component.max_health = 100.0
		health_component.current_health = 100.0
		health_component.can_be_downed = true
		health_component.downed.connect(_on_downed)
		health_component.revived.connect(_on_revived)
		health_component.died.connect(_on_died)

	if nameplate != null:
		nameplate.text = airman_callsign

	current_sector = _get_current_sector()


func scramble_to_gate_room() -> void:
	if current_state == State.DEAD or current_state == State.DOWNED:
		return
	current_scramble_waypoint_index = 0
	current_state = State.SCRAMBLE
	print("SGCAirmanAI [%s]: Scrambling to Gate Room! Engaging hostiles!" % airman_callsign)


func _physics_process(delta: float) -> void:
	if not is_inside_tree():
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	if not is_on_floor():
		velocity.y -= gravity * delta

	if fire_cooldown > 0.0:
		fire_cooldown -= delta
	if _reload_timer > 0.0:
		_reload_timer = maxf(0.0, _reload_timer - delta)
		if _reload_timer <= 0.0:
			is_reloading_mp5 = false
			mp5_ammo_in_mag = mp5_magazine_size
	if _burst_pause_timer > 0.0:
		_burst_pause_timer = maxf(0.0, _burst_pause_timer - delta)
	if _turret_burst_timer > 0.0:
		_turret_burst_timer = maxf(0.0, _turret_burst_timer - delta)
	if _turret_cooldown_timer > 0.0:
		_turret_cooldown_timer = maxf(0.0, _turret_cooldown_timer - delta)
	if _fallback_cooldown > 0.0:
		_fallback_cooldown = maxf(0.0, _fallback_cooldown - delta)
	if _turret_remount_cooldown > 0.0:
		_turret_remount_cooldown = maxf(0.0, _turret_remount_cooldown - delta)
	if suppress_timer > 0.0:
		suppress_timer -= delta
		if suppress_timer <= 0.0:
			is_suppressing = false

	current_sector = _get_current_sector()

	# Universal priority 1: Coordinated rescue — nearest reachable Airman revives, partner covers
	if current_state != State.DOWNED and current_state != State.DEAD and current_state != State.REVIVE_PLAYER:
		var my_best: Dictionary = _find_best_downed_player_from(global_position)
		var downed_player: PlayerController3D = my_best["player"] as PlayerController3D
		var my_dist: float = float(my_best["dist"])
		if downed_player != null:
			var partner: SGCAirmanAI = _find_fireteam_partner()
			var partner_reviving: bool = (
				partner != null
				and partner.current_state == State.REVIVE_PLAYER
				and is_instance_valid(partner.target_player_to_revive)
			)
			var partner_reach: float = (
				partner._casualty_reach_distance(partner.global_position, downed_player)
				if (partner != null and partner.current_state not in [State.DEAD, State.DOWNED])
				else INF
			)
			var partner_closer: bool = is_finite(partner_reach) and (
				partner_reach < my_dist - 0.05
				or (absf(partner_reach - my_dist) <= 0.05 and String(partner.name) < String(name))
			)
			if partner_reviving or partner_closer:
				if not _explicit_hold_order and current_state not in [State.COVER_FIRE, State.ORDER_MOVE, State.MAN_TURRET, State.LEAPFROG_ADVANCE]:
					var cover_target: CharacterBody3D = (
						partner.target_player_to_revive
						if partner_reviving
						else downed_player
					)
					_enter_rescue_cover_fire(cover_target)
			else:
				_explicit_hold_order = false
				target_player_to_revive = downed_player
				if mounted_turret != null:
					dismount_turret()
				current_state = State.REVIVE_PLAYER
				revive_channel_time = 0.0
				is_leapfrogging_advancing = false
				is_providing_cover_fire = false
				print("SGCAirmanAI [%s]: Squadmate down! Moving to revive!" % airman_callsign)

	# Universal priority 2: Check for uncrewed .50 Cal turret within tactical reach (~8.0m)
	if not _modular_tactics and mounted_turret == null and current_state != State.DOWNED and current_state != State.DEAD and current_state != State.REVIVE_PLAYER and current_state != State.ORDER_MOVE and current_state != State.ORDER_REGROUP and current_state != State.LEAPFROG_ADVANCE:
		var available_turret: DeployableTurret = _find_available_turret()
		if available_turret != null and _is_turret_safe_to_mount(available_turret):
			var d_tur: float = global_position.distance_to(available_turret.global_position)
			if d_tur <= tactical_reach_turret_dist:
				if d_tur <= 2.0:
					mount_turret(available_turret)
				elif current_state != State.MOVE_TO_TURRET:
					target_turret_to_mount = available_turret
					current_state = State.MOVE_TO_TURRET

	match current_state:
		State.STAGING:
			velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)
		State.SCRAMBLE:
			_process_scramble(delta)
		State.COMBAT:
			_process_combat(delta)
		State.MAN_TURRET:
			_process_turret(delta)
		State.REVIVE_PLAYER:
			_process_revive(delta)
		State.MOVE_TO_TURRET:
			_process_move_to_turret(delta)
		State.ORDER_MOVE:
			_process_order_move(delta)
		State.ORDER_REGROUP:
			_process_order_regroup(delta)
		State.DOWNED:
			_process_downed_crawl(delta)
		State.DEAD:
			velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)
		State.HOLD_CORNER:
			_process_hold_corner(delta)
		State.LEAPFROG_ADVANCE:
			_process_leapfrog_advance(delta)
		State.COVER_FIRE:
			_process_cover_fire(delta)

	move_and_slide()


func _process_scramble(_delta: float) -> void:
	var goal := Vector3(5.0,0.0,4.0)
	if global_position.distance_to(goal)<1.0:
		current_state=State.COMBAT
		return
	var to_wp := _get_hallway_destination(goal)-global_position
	to_wp.y=0
	var dir:=to_wp.normalized()
	velocity.x=dir.x*move_speed;velocity.z=dir.z*move_speed
	if dir.length_squared()>0.01: rotation.y=atan2(-dir.x,-dir.z)


func _is_target_obscured_by_smoke(target_pos: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var seg_start: Vector3 = global_position + Vector3(0.0, 1.3, 0.0)
	var seg_end: Vector3 = target_pos + Vector3(0.0, 1.0, 0.0)
	var seg_dir: Vector3 = (seg_end - seg_start)
	var seg_len_sq: float = seg_dir.length_squared()
	if seg_len_sq < 0.001:
		return false

	var smoke_nodes: Array[Node] = MissionWorld.in_group(self, &"smoke_cloud")
	for node: Node in smoke_nodes:
		var cloud: Area3D = node as Area3D
		if cloud != null and is_instance_valid(cloud):
			var cloud_pos: Vector3 = cloud.global_position
			var t: float = clampf((cloud_pos - seg_start).dot(seg_dir) / seg_len_sq, 0.0, 1.0)
			var closest_pt: Vector3 = seg_start + seg_dir * t
			if closest_pt.distance_to(cloud_pos) <= 4.5:
				return true
	return false


func _has_line_of_sight(target: Node3D) -> bool:
	if target == null or not is_inside_tree() or not target.is_inside_tree():
		return false
	if _is_target_obscured_by_smoke(target.global_position):
		return false

	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return false

	var from: Vector3 = global_position + Vector3(0.0, 1.4, 0.0)
	if mounted_turret != null and is_instance_valid(mounted_turret):
		from = mounted_turret.global_position + Vector3(0.0, 1.0, 0.0)

	var exclude_list: Array[RID] = [get_rid()]
	if target is CollisionObject3D:
		exclude_list.append((target as CollisionObject3D).get_rid())

	# Test both head and torso for clear unoccluded LOS
	var test_points: Array[Vector3] = [
		target.global_position + Vector3(0.0, 1.5, 0.0),  # Head
		target.global_position + Vector3(0.0, 1.0, 0.0)   # Torso
	]
	var health: HealthComponent = target.get_node_or_null("HealthComponent") as HealthComponent
	if health != null and health.is_downed:
		test_points.append(target.global_position + Vector3(0.0, 0.35, 0.0))

	for to: Vector3 in test_points:
		if _cast_los_ray(space, from, to, exclude_list.duplicate()):
			return true

	return false


func _cast_los_ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, exclude_list: Array[RID]) -> bool:
	for iter: int in range(3):
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
		query.collision_mask = 1  # Blocked only by World walls/doors
		query.exclude = exclude_list
		var result: Dictionary = space.intersect_ray(query)
		if result.is_empty():
			return true
		var col: Node = result.get("collider") as Node
		if col != null and (col.name.contains("Glass") or col.name.contains("Overlook")):
			if result.has("rid"):
				exclude_list.append(result["rid"] as RID)
			continue
		return false
	return false


func _step_towards(goal: Vector3, delta: float) -> Vector3:
	return navigator.next_position(goal, delta) if navigator != null else goal


func _get_hallway_destination(target_pos: Vector3) -> Vector3:
	return navigator.next_position(target_pos) if navigator != null else global_position


func _enter_rescue_cover_fire(downed_player: CharacterBody3D) -> void:
	if mounted_turret != null:
		dismount_turret()
	current_state = State.COVER_FIRE
	is_providing_cover_fire = true
	is_leapfrogging_advancing = false
	is_peeking = true
	is_crouching = false
	if current_anchor_position == Vector3.ZERO or global_position.distance_to(current_anchor_position) > 6.0:
		current_anchor_position = global_position
	var dir_to_threat := Vector3(downed_player.global_position.x - global_position.x, 0.0, downed_player.global_position.z - global_position.z)
	if not dir_to_threat.is_zero_approx():
		current_anchor_facing = dir_to_threat.normalized()
	if body_mesh != null:
		body_mesh.scale.y = 1.0
		body_mesh.position.y = 0.0


func _process_combat(delta: float) -> void:
	# Check if an anchor point is available nearby to hold
	var best_anchor: Dictionary = find_best_tactical_anchor()
	if not best_anchor.is_empty():
		var anchor_pos: Vector3 = best_anchor["pos"] as Vector3
		var d_anchor: float = global_position.distance_to(anchor_pos)
		if d_anchor <= 14.0:
			if d_anchor <= 0.8:
				hold_corner(anchor_pos, best_anchor["dir"] as Vector3, str(best_anchor.get("type", "corner")))
				return
			else:
				var move_dest: Vector3 = _step_towards(anchor_pos, delta)
				var to_dest: Vector3 = (move_dest - global_position)
				to_dest.y = 0.0
				var dir: Vector3 = to_dest.normalized()
				velocity.x = dir.x * (move_speed * 0.8)
				velocity.z = dir.z * (move_speed * 0.8)
				if not dir.is_zero_approx():
					rotation.y = atan2(-dir.x, -dir.z)
				return

	# Modular fireteams advance when the human pointman leads into a cleared forward room
	if _modular_tactics and not _explicit_hold_order:
		_check_player_led_progression()
	if current_state != State.COMBAT:
		return

	if _maybe_fall_back_under_pressure():
		return

	# Acquire target Jaffa (filtered by line of sight)
	_find_nearest_jaffa()
	if current_target_jaffa == null or not _has_line_of_sight(current_target_jaffa):
		# Hold tactical line without aiming or shooting into walls
		if velocity.length_squared() > 0.05:
			rotation.y = atan2(-velocity.x, -velocity.z)
		velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 12.0 * delta)
		return

	var dist: float = global_position.distance_to(current_target_jaffa.global_position)
	var aim_dir: Vector3 = (current_target_jaffa.global_position - global_position)
	aim_dir.y = 0.0
	if _has_line_of_sight(current_target_jaffa):
		if aim_dir.length_squared() > 0.01:
			rotation.y = atan2(-aim_dir.x, -aim_dir.z)
	elif velocity.length_squared() > 0.05:
		rotation.y = atan2(-velocity.x, -velocity.z)

	if dist > 8.0:
		# Advance toward sandbag line
		var move_dir := _get_hallway_destination(current_target_jaffa.global_position) - global_position
		move_dir.y = 0
		velocity.x = move_dir.normalized().x * (move_speed * 0.7)
		velocity.z = move_dir.normalized().z * (move_speed * 0.7)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)

	# Fire supportive MP5 bursts with realistic spread and reloads
	if dist <= combat_range and _has_line_of_sight(current_target_jaffa) and aim_dir.length_squared() > 0.01:
		_try_fire_mp5_burst(aim_dir.normalized())


func _apply_cone_spread(dir: Vector3, spread_deg: float) -> Vector3:
	var forward: Vector3 = dir.normalized()
	if forward.is_zero_approx():
		forward = Vector3.FORWARD
	if spread_deg <= 0.0:
		return forward
	var ref_up: Vector3 = Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var right: Vector3 = forward.cross(ref_up).normalized()
	var up: Vector3 = right.cross(forward).normalized()
	var angle: float = randf_range(0.0, TAU)
	var radius: float = tan(deg_to_rad(spread_deg)) * sqrt(randf())
	return (forward + right * (cos(angle) * radius) + up * (sin(angle) * radius)).normalized()


func _try_fire_mp5_burst(aim_dir: Vector3, suppressive_blind: bool = false) -> bool:
	if is_reloading_mp5 or _burst_pause_timer > 0.0 or fire_cooldown > 0.0 or aim_dir.is_zero_approx():
		return false
	if mp5_ammo_in_mag <= 0:
		is_reloading_mp5 = true
		_reload_timer = mp5_reload_duration_s
		_burst_shots_left = 0
		return false
	if _burst_shots_left <= 0:
		_burst_shots_left = randi_range(burst_rounds_min, maxi(burst_rounds_min, burst_rounds_max))

	var effective_spread: float = mp5_spread_deg
	if Vector2(velocity.x, velocity.z).length() > 0.5:
		effective_spread += mp5_moving_spread_bonus_deg
	if suppressive_blind:
		effective_spread += mp5_suppressive_spread_bonus_deg

	_fire_mp5(aim_dir.normalized(), effective_spread)
	fire_cooldown = 60.0 / fire_rate_rpm
	mp5_ammo_in_mag = maxi(0, mp5_ammo_in_mag - 1)
	_burst_shots_left = maxi(0, _burst_shots_left - 1)

	if mp5_ammo_in_mag <= 0:
		is_reloading_mp5 = true
		_reload_timer = mp5_reload_duration_s
		_burst_shots_left = 0
	elif _burst_shots_left <= 0:
		_burst_pause_timer = randf_range(burst_pause_min_s, maxf(burst_pause_min_s, burst_pause_max_s))
	return true


func _fire_mp5(dir: Vector3, spread_deg: float = -1.0) -> void:
	var origin: Vector3 = global_position + Vector3(0.0, 1.2, 0.0)
	var effective_spread: float = mp5_spread_deg if spread_deg < 0.0 else spread_deg
	var shot_dir: Vector3 = _apply_cone_spread(dir, effective_spread)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + shot_dir * combat_range)
	query.collision_mask = 1 | 4  # World and Jaffa
	query.exclude = [get_rid()]

	var result: Dictionary = space.intersect_ray(query)
	var hit_pos: Vector3 = origin + shot_dir * combat_range
	if not result.is_empty():
		hit_pos = result["position"] as Vector3
		var col: Node = result["collider"] as Node
		if col != null:
			var health: HealthComponent = col.get_node_or_null("HealthComponent") as HealthComponent
			if health != null:
				health.take_damage(weapon_damage, self, "bullet")
			if col.has_method(&"apply_defensive_suppression"):
				col.call(&"apply_defensive_suppression", 0.9)
	elif current_target_jaffa != null and is_instance_valid(current_target_jaffa) and current_target_jaffa.is_inside_tree():
		var seg := hit_pos - origin
		var seg_len_sq := seg.length_squared()
		if seg_len_sq > 0.01:
			var target_center := current_target_jaffa.global_position + Vector3(0.0, 1.0, 0.0)
			var t := clampf((target_center - origin).dot(seg) / seg_len_sq, 0.0, 1.0)
			if (origin + seg * t).distance_to(target_center) <= 2.2 and current_target_jaffa.has_method(&"apply_defensive_suppression"):
				current_target_jaffa.call(&"apply_defensive_suppression", 0.75)

	play_mp5_fx(origin, hit_pos)
	SGCNetworkManager.mission_rpc(self, &"play_mp5_fx", [origin, hit_pos], health_component)
	if _modular_tactics and not multiplayer.has_multiplayer_peer() or (_modular_tactics and multiplayer.is_server()):
		var world: Node = MissionWorld.of(self)
		if world != null and world.has_method(&"register_operative_shot"):
			world.call(&"register_operative_shot", origin, hit_pos, result.get("collider") as Node)


@rpc("call_local", "unreliable")
func play_mp5_fx(from: Vector3, to: Vector3) -> void:
	mp5_visual_fired.emit()
	var tracer: MeshInstance3D = MeshInstance3D.new()
	var imm: ImmediateMesh = ImmediateMesh.new()
	tracer.mesh = imm

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.95, 0.4, 0.9)
	tracer.material_override = mat
	var fx_host := MissionWorld.fx_parent(self)
	if fx_host == null:
		tracer.free()
		return
	tracer.top_level = true
	fx_host.add_child(tracer)

	imm.clear_surfaces()
	imm.surface_begin(Mesh.PRIMITIVE_LINES)
	imm.surface_add_vertex(from)
	imm.surface_add_vertex(to)
	imm.surface_end()

	var tween: Tween = tracer.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.06)
	tween.tween_callback(tracer.queue_free)


func _process_turret(delta: float) -> void:
	if mounted_turret == null or not is_instance_valid(mounted_turret):
		current_state = State.COMBAT
		return

	# If a player approaches within 2.2m of turret, politely dismount so player can use it
	var players_container: Node = MissionWorld.find(self, "Players")
	if players_container != null:
		for child: Node in players_container.get_children():
			var p: PlayerController3D = child as PlayerController3D
			if p != null and not p.health_component.is_dead:
				var dist_to_turret: float = mounted_turret.global_position.distance_to(p.global_position)
				var dist_to_airman: float = global_position.distance_to(p.global_position)
				if dist_to_turret <= 2.2 or dist_to_airman <= 2.2:
					print("SGCAirmanAI [%s]: Yielding .50 Cal to operative %s!" % [airman_callsign, p.name])
					dismount_turret(5.0)
					return

	# Dismount if overwhelmed in close quarters (>= 2 Jaffa within 4.5m)
	if not _modular_tactics and _count_nearby_hostiles(mounted_turret.global_position, 4.5) >= 2:
		dismount_turret(5.0)
		_maybe_fall_back_under_pressure()
		return

	var base_forward: Vector3 = -mounted_turret.global_transform.basis.z
	if mounted_turret.turret_head != null:
		base_forward = -mounted_turret.turret_head.global_basis.z
	if _turret_aim_dir.length_squared() < 0.01:
		_turret_aim_dir = base_forward.normalized()

	# Acquire target down the ramp or corridor with slew limit and suppressive bursts
	_find_nearest_jaffa()
	if current_target_jaffa != null and _has_line_of_sight(current_target_jaffa):
		var target_pos: Vector3 = current_target_jaffa.global_position + Vector3(0.0, 1.0, 0.0)
		var head_origin: Vector3 = mounted_turret.turret_head.global_position if mounted_turret.turret_head != null else mounted_turret.global_position
		var desired_dir: Vector3 = (target_pos - head_origin).normalized()
		current_aim_target = target_pos
		_turret_aim_dir = _slew_direction_toward(_turret_aim_dir, desired_dir, deg_to_rad(turret_aim_slew_deg_per_s) * delta)
		if mounted_turret.turret_head != null:
			mounted_turret.turret_head.look_at(head_origin + _turret_aim_dir * 10.0, Vector3.UP)
		if _try_fire_turret_burst(_turret_aim_dir):
			hallway_suppressed.emit(self, _turret_aim_dir)
	elif is_suppressing and suppress_timer > 0.0:
		var sup_dir: Vector3 = -mounted_turret.global_transform.basis.z
		current_aim_target = mounted_turret.global_position + sup_dir * 20.0
		_turret_aim_dir = _slew_direction_toward(_turret_aim_dir, sup_dir, deg_to_rad(turret_aim_slew_deg_per_s) * delta)
		if mounted_turret.turret_head != null:
			mounted_turret.turret_head.look_at(mounted_turret.turret_head.global_position + _turret_aim_dir * 10.0, Vector3.UP)
		if _try_fire_turret_burst(_turret_aim_dir):
			hallway_suppressed.emit(self, _turret_aim_dir)


func _slew_direction_toward(from_dir: Vector3, to_dir: Vector3, max_rad: float) -> Vector3:
	var a: Vector3 = from_dir.normalized()
	var b: Vector3 = to_dir.normalized()
	if a.is_zero_approx():
		return b
	if b.is_zero_approx():
		return a
	var angle: float = a.angle_to(b)
	if angle <= max_rad or angle < 0.0001:
		return b
	var axis: Vector3 = a.cross(b)
	if axis.length_squared() < 0.00001:
		axis = Vector3.UP
	return a.rotated(axis.normalized(), max_rad).normalized()


func _try_fire_turret_burst(aim_dir: Vector3) -> bool:
	if mounted_turret == null or not is_instance_valid(mounted_turret) or _turret_cooldown_timer > 0.0:
		return false
	if _turret_burst_timer <= 0.0:
		_turret_burst_timer = randf_range(turret_burst_min_s, maxf(turret_burst_min_s, turret_burst_max_s))
	var shot_dir: Vector3 = _apply_cone_spread(aim_dir, turret_spread_deg)
	var fired: bool = mounted_turret.try_manual_fire(shot_dir, turret_ai_damage_scale)
	if _turret_burst_timer <= 0.03:
		_turret_cooldown_timer = randf_range(turret_cooldown_min_s, maxf(turret_cooldown_min_s, turret_cooldown_max_s))
	return fired


func _count_nearby_hostiles(origin: Vector3, radius: float) -> int:
	var count: int = 0
	var enemies_container: Node = MissionWorld.find(self, "Enemies")
	if enemies_container == null:
		return 0
	for child: Node in enemies_container.get_children():
		var jaffa: JaffaAI = child as JaffaAI
		if jaffa != null and jaffa.health_component != null and not jaffa.health_component.is_dead:
			if jaffa.global_position.distance_to(origin) <= radius:
				count += 1
	return count


func _maybe_fall_back_under_pressure() -> bool:
	if _modular_tactics or _explicit_hold_order or _fallback_cooldown > 0.0:
		return false
	if current_state in [State.DEAD, State.DOWNED, State.REVIVE_PLAYER, State.ORDER_MOVE, State.ORDER_REGROUP]:
		return false
	var sec: String = _get_current_sector()
	if sec != "GATE_ROOM":
		return false
	var low_hp: bool = health_component != null and health_component.current_health < 45.0
	var swarmed: bool = _count_nearby_hostiles(global_position, 5.5) >= 2
	if not low_hp and not swarmed:
		return false
	var fallback_anchor: Dictionary = find_best_tactical_anchor("CONTROL_ROOM")
	if fallback_anchor.is_empty():
		fallback_anchor = find_best_tactical_anchor("FALLBACK_HALLWAY")
	if fallback_anchor.is_empty():
		return false
	_fallback_cooldown = 8.0
	if mounted_turret != null:
		dismount_turret(5.0)
	target_advance_position = fallback_anchor["pos"] as Vector3
	target_advance_facing = fallback_anchor["dir"] as Vector3
	target_advance_type = str(fallback_anchor.get("type", "corner"))
	current_state = State.LEAPFROG_ADVANCE
	is_leapfrogging_advancing = true
	is_in_cover = false
	is_crouching = false
	return true


func _is_turret_safe_to_mount(turret: DeployableTurret) -> bool:
	if _turret_remount_cooldown > 0.0 or turret == null or not is_instance_valid(turret):
		return false
	if turret.mounted_player != null and turret.mounted_player != self:
		return false
	if not _modular_tactics and _count_nearby_hostiles(turret.global_position, 6.0) >= 2:
		return false
	var players_container: Node = MissionWorld.find(self, "Players")
	if players_container != null:
		for child: Node in players_container.get_children():
			var p := child as PlayerController3D
			if p != null and not p.health_component.is_dead:
				if turret.global_position.distance_to(p.global_position) <= 3.0:
					return false
	return true


func mount_turret(turret: DeployableTurret) -> void:
	if not _is_turret_safe_to_mount(turret) or is_instance_valid(mounted_turret):
		return
	turret.mount_airman(self)
	if mounted_turret != turret:
		return
	_turret_aim_dir = -turret.turret_head.global_basis.z if turret.turret_head != null else -turret.global_transform.basis.z
	_turret_burst_timer = 0.0
	_turret_cooldown_timer = 0.0
	current_state = State.MAN_TURRET
	is_in_cover = true
	is_crouching = false
	is_peeking = true
	turret_mounted.emit(turret)
	print("SGCAirmanAI [%s]: Manning .50 Cal Browning emplacement!" % airman_callsign)


func dismount_turret(remount_cooldown: float = 4.0) -> void:
	_turret_remount_cooldown = maxf(_turret_remount_cooldown, remount_cooldown)
	if mounted_turret != null:
		var t: DeployableTurret = mounted_turret
		mounted_turret.dismount()
		mounted_turret = null
		current_state = State.COMBAT
		is_in_cover = false
		is_peeking = false
		turret_dismounted.emit(t)


func _process_revive(delta: float) -> void:
	if target_player_to_revive == null or not is_instance_valid(target_player_to_revive) or not target_player_to_revive.is_inside_tree():
		target_player_to_revive = null
		current_state = State.COMBAT
		return

	var target_health: HealthComponent = target_player_to_revive.get_node_or_null("HealthComponent") as HealthComponent
	if target_health == null or not target_health.is_downed:
		target_player_to_revive = null
		current_state = State.COMBAT
		return

	var dist: float = global_position.distance_to(target_player_to_revive.global_position)
	if dist > 1.8:
		var casualty_pc: PlayerController3D = target_player_to_revive as PlayerController3D
		if casualty_pc != null and is_inf(_casualty_reach_distance(global_position, casualty_pc)):
			var rerouted_target: PlayerController3D = _find_nearest_downed_player()
			if rerouted_target != null and rerouted_target != target_player_to_revive:
				target_player_to_revive = rerouted_target
				revive_channel_time = 0.0
				return
			target_player_to_revive = null
			current_state = State.COMBAT
			return
		# Sprint to downed squadmate via hallway pathfinding
		var move_dest: Vector3 = _step_towards(target_player_to_revive.global_position, delta)
		var to_dest: Vector3 = (move_dest - global_position)
		to_dest.y = 0.0
		var dir: Vector3 = to_dest.normalized()
		velocity.x = dir.x * move_speed
		velocity.z = dir.z * move_speed
		if not dir.is_zero_approx():
			rotation.y = atan2(-dir.x, -dir.z)
	else:
		# In range: channel revive
		velocity = Vector3.ZERO
		revive_channel_time += delta
		if revive_channel_time >= REVIVE_DURATION_S:
			target_health.revive(self)
			print("SGCAirmanAI [%s]: Operative %s successfully REVIVED!" % [airman_callsign, target_player_to_revive.name])
			target_player_to_revive = null
			current_state = State.COMBAT


func order_move_to(pos: Vector3) -> void:
	if current_state == State.DEAD or current_state == State.DOWNED:
		return
	if mounted_turret != null:
		dismount_turret()
	_explicit_hold_order = false
	ordered_position = pos
	is_leapfrogging_advancing = false
	is_providing_cover_fire = false
	if _modular_tactics:
		_clear_modular_posture()
	current_state = State.ORDER_MOVE
	order_acknowledged.emit(self, "MOVE")
	print("SGCAirmanAI [%s]: Moving to position %s! Taking cover!" % [airman_callsign, str(pos)])


func order_mount_turret(turret: DeployableTurret) -> void:
	if current_state == State.DEAD or current_state == State.DOWNED or turret == null:
		return
	if mounted_turret != null and mounted_turret != turret:
		dismount_turret()
	_explicit_hold_order = false
	if _modular_tactics:
		_clear_modular_posture()
	target_turret_to_mount = turret
	is_leapfrogging_advancing = false
	is_providing_cover_fire = false
	var d: float = global_position.distance_to(turret.global_position)
	if d <= 2.2:
		mount_turret(turret)
	else:
		current_state = State.MOVE_TO_TURRET
	order_acknowledged.emit(self, "TURRET")
	print("SGCAirmanAI [%s]: Acknowledged, manning .50 Cal Browning!" % airman_callsign)


func order_revive(target: CharacterBody3D) -> void:
	if current_state == State.DEAD or current_state == State.DOWNED or target == null:
		return
	if mounted_turret != null:
		dismount_turret()
	_explicit_hold_order = false
	if _modular_tactics:
		_clear_modular_posture()
	target_player_to_revive = target
	is_leapfrogging_advancing = false
	is_providing_cover_fire = false
	current_state = State.REVIVE_PLAYER
	revive_channel_time = 0.0
	order_acknowledged.emit(self, "REVIVE")
	print("SGCAirmanAI [%s]: Squadmate down! Moving to revive!" % airman_callsign)


func order_regroup(leader: CharacterBody3D) -> void:
	if current_state == State.DEAD or current_state == State.DOWNED:
		return
	if mounted_turret != null:
		dismount_turret()
	_explicit_hold_order = false
	order_leader = leader
	is_leapfrogging_advancing = false
	is_providing_cover_fire = false
	current_state = State.ORDER_REGROUP
	order_acknowledged.emit(self, "REGROUP")
	print("SGCAirmanAI [%s]: Regrouping on your six!" % airman_callsign)


func _process_move_to_turret(delta: float) -> void:
	if not _is_turret_safe_to_mount(target_turret_to_mount):
		target_turret_to_mount = null
		current_state = State.COMBAT
		return

	var dist: float = global_position.distance_to(target_turret_to_mount.global_position)
	if dist > 2.0:
		var move_dest: Vector3 = _get_hallway_destination(target_turret_to_mount.global_position)
		var to_dest: Vector3 = (move_dest - global_position)
		to_dest.y = 0.0
		var dir: Vector3 = to_dest.normalized()
		velocity.x = dir.x * move_speed
		velocity.z = dir.z * move_speed
		rotation.y = atan2(-dir.x, -dir.z)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
		mount_turret(target_turret_to_mount)


func _process_order_move(delta: float) -> void:
	var dist: float = global_position.distance_to(ordered_position)
	var arrival_radius := 0.6 if _modular_tactics else 1.2
	var move_dest: Vector3 = _step_towards(ordered_position, delta)
	var to_dest: Vector3 = (move_dest - global_position)
	to_dest.y = 0.0

	if dist > arrival_radius:
		var dir: Vector3 = to_dest.normalized()
		velocity.x = dir.x * move_speed
		velocity.z = dir.z * move_speed
		if not dir.is_zero_approx():
			rotation.y = atan2(-dir.x, -dir.z)
		if body_mesh != null:
			body_mesh.scale.y = 1.0
			body_mesh.position.y = 0.0
	else:
		velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)
		if body_mesh != null:
			body_mesh.scale.y = 0.65
			body_mesh.position.y = 0.15

	# While moving or holding, return fire at any Jaffa in range only with clear line of sight
	_find_nearest_jaffa()
	if current_target_jaffa != null and _has_line_of_sight(current_target_jaffa):
		var jaffa_dist: float = global_position.distance_to(current_target_jaffa.global_position)
		if jaffa_dist <= combat_range:
			var aim_dir: Vector3 = (current_target_jaffa.global_position - global_position)
			aim_dir.y = 0.0
			if aim_dir.length_squared() > 0.01 and dist <= arrival_radius:
				rotation.y = atan2(-aim_dir.x, -aim_dir.z)
			if aim_dir.length_squared() > 0.01:
				_try_fire_mp5_burst(aim_dir.normalized())
	elif velocity.length_squared() > 0.05:
		rotation.y = atan2(-velocity.x, -velocity.z)


func _process_order_regroup(delta: float) -> void:
	if order_leader == null or not is_instance_valid(order_leader):
		current_state = State.COMBAT
		return

	var dist: float = global_position.distance_to(order_leader.global_position)
	var move_dest: Vector3 = _step_towards(order_leader.global_position, delta)
	var to_dest: Vector3 = (move_dest - global_position)
	to_dest.y = 0.0

	if dist > 2.5:
		var dir: Vector3 = to_dest.normalized()
		velocity.x = dir.x * move_speed
		velocity.z = dir.z * move_speed
		rotation.y = atan2(-dir.x, -dir.z)
		if body_mesh != null:
			body_mesh.scale.y = 1.0
			body_mesh.position.y = 0.0
	else:
		velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)
		rotation.y = lerp_angle(rotation.y, order_leader.rotation.y, 8.0 * delta)

	# Cover fire only when clear line of sight is confirmed
	_find_nearest_jaffa()
	if current_target_jaffa != null and _has_line_of_sight(current_target_jaffa):
		var jaffa_dist: float = global_position.distance_to(current_target_jaffa.global_position)
		if jaffa_dist <= combat_range:
			var aim_dir: Vector3 = (current_target_jaffa.global_position - global_position)
			aim_dir.y = 0.0
			if dist <= 2.5 and aim_dir.length_squared() > 0.01:
				rotation.y = atan2(-aim_dir.x, -aim_dir.z)
			if aim_dir.length_squared() > 0.01:
				_try_fire_mp5_burst(aim_dir.normalized())


func _process_downed_crawl(delta: float) -> void:
	if body_mesh != null:
		body_mesh.scale.y = 0.45
		body_mesh.position.y = 0.2

	# Slow crawl toward nearest cover / sandbags
	velocity.x = move_toward(velocity.x, 0.0, 5.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 5.0 * delta)


func _is_cover_anchor_type(anchor_type: String) -> bool:
	return anchor_type in ["cover", "deployable_shield", "cover_marker", "doorway_jamb", "sandbag", "corner"]


func _process_hold_corner(delta: float) -> void:
	if _modular_tactics:
		if global_position.distance_to(current_anchor_position) > 0.7:
			var step := _step_towards(current_anchor_position, delta) - global_position
			step.y = 0.0
			var heading := step.normalized()
			velocity.x = heading.x * move_speed
			velocity.z = heading.z * move_speed
			if not heading.is_zero_approx():
				rotation.y = atan2(-heading.x, -heading.z)
			return
		is_in_cover = _is_cover_anchor_type(current_anchor_type)
	# Keep anchor position clamped
	var to_anchor: Vector3 = (current_anchor_position - global_position)
	to_anchor.y = 0.0
	if not _modular_tactics and to_anchor.length() > 0.6:
		var dir: Vector3 = to_anchor.normalized()
		velocity.x = dir.x * (move_speed * 0.6)
		velocity.z = dir.z * (move_speed * 0.6)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)

	# Check player-led progression: Human pointman must advance into forward room first!
	if not _modular_tactics or not _explicit_hold_order:
		_check_player_led_progression()
	if current_state != State.HOLD_CORNER:
		return

	if _maybe_fall_back_under_pressure():
		return

	# Duck behind cover while reloading MP5
	if is_reloading_mp5:
		is_peeking = false
		is_crouching = true
		if body_mesh != null:
			body_mesh.scale.y = 0.65
			body_mesh.position.y = 0.15
		rotation.y = atan2(-current_anchor_facing.x, -current_anchor_facing.z)
		return

	# Scan for Jaffa
	_find_nearest_jaffa()
	if current_target_jaffa != null and _has_line_of_sight(current_target_jaffa):
		var dist: float = global_position.distance_to(current_target_jaffa.global_position)
		var aim_dir: Vector3 = (current_target_jaffa.global_position - global_position)
		aim_dir.y = 0.0
		aim_dir = aim_dir.normalized()
		current_aim_target = current_target_jaffa.global_position

		peek_timer += delta
		if peek_timer < peeking_burst_duration:
			# PEEKING STANCE: Elevated, firing suppressive bursts down hallway
			is_peeking = true
			is_crouching = false
			if body_mesh != null:
				body_mesh.scale.y = 1.0
				body_mesh.position.y = 0.0
			rotation.y = atan2(-aim_dir.x, -aim_dir.z)
			if dist <= combat_range and _try_fire_mp5_burst(aim_dir):
				hallway_suppressed.emit(self, aim_dir)
		elif peek_timer < peeking_burst_duration + peeking_cooldown_duration:
			# DUCKED BEHIND CORNER / BARRICADE: Protected crouch
			is_peeking = false
			is_crouching = true
			if body_mesh != null:
				body_mesh.scale.y = 0.65
				body_mesh.position.y = 0.15
			rotation.y = atan2(-current_anchor_facing.x, -current_anchor_facing.z)
		else:
			peek_timer = 0.0
	elif is_suppressing and suppress_timer > 0.0:
		# Active hallway suppressive fire order
		is_peeking = true
		is_crouching = false
		if body_mesh != null:
			body_mesh.scale.y = 1.0
			body_mesh.position.y = 0.0
		rotation.y = atan2(-current_anchor_facing.x, -current_anchor_facing.z)
		if _try_fire_mp5_burst(current_anchor_facing, true):
			hallway_suppressed.emit(self, current_anchor_facing)
	else:
		# Resting crouched behind corner, holding hallway angle
		peek_timer = 0.0
		is_peeking = false
		is_crouching = true
		if body_mesh != null:
			body_mesh.scale.y = 0.65
			body_mesh.position.y = 0.15
		rotation.y = atan2(-current_anchor_facing.x, -current_anchor_facing.z)


func _process_leapfrog_advance(delta: float) -> void:
	var move_dest: Vector3 = _step_towards(target_advance_position, delta)
	var to_dest: Vector3 = (move_dest - global_position)
	to_dest.y = 0.0
	var dist_to_target: float = global_position.distance_to(target_advance_position)
	var arrive_dist: float = 0.75 if _modular_tactics else 1.0

	if dist_to_target > arrive_dist:
		var dir: Vector3 = to_dest.normalized()
		velocity.x = dir.x * move_speed
		velocity.z = dir.z * move_speed
		if not dir.is_zero_approx():
			rotation.y = atan2(-dir.x, -dir.z)
		if body_mesh != null:
			body_mesh.scale.y = 1.0
			body_mesh.position.y = 0.0
	else:
		# Reached forward anchor position!
		velocity.x = 0.0
		velocity.z = 0.0
		current_anchor_position = target_advance_position
		current_anchor_facing = target_advance_facing
		current_anchor_type = target_advance_type
		is_leapfrogging_advancing = false
		is_in_cover = _is_cover_anchor_type(current_anchor_type) if _modular_tactics else true
		is_crouching = true
		is_peeking = false
		if body_mesh != null:
			body_mesh.scale.y = 0.65
			body_mesh.position.y = 0.15
		current_state = State.HOLD_CORNER
		leapfrog_completed.emit(self, current_anchor_position)
		print("SGCAirmanAI [%s]: Set! In position holding forward corner! Covering fireteam!" % airman_callsign)
		_notify_partner_to_advance()
		return

	# Return fire if hostiles engage during sprint
	_find_nearest_jaffa()
	if current_target_jaffa != null and _has_line_of_sight(current_target_jaffa):
		var aim_dir: Vector3 = (current_target_jaffa.global_position - global_position).normalized()
		_try_fire_mp5_burst(aim_dir)


func _process_cover_fire(delta: float) -> void:
	# Maintain cover anchor and lay down continuous covering/suppressive fire down hallway
	var to_anchor: Vector3 = (current_anchor_position - global_position)
	to_anchor.y = 0.0
	if current_anchor_position != Vector3.ZERO and to_anchor.length() > (0.7 if _modular_tactics else 0.6):
		var move_step := _step_towards(current_anchor_position, delta) - global_position
		move_step.y = 0.0
		var dir: Vector3 = move_step.normalized() if not _modular_tactics else to_anchor.normalized()
		if _modular_tactics and not move_step.is_zero_approx():
			dir = move_step.normalized()
		velocity.x = dir.x * (move_speed * 0.6)
		velocity.z = dir.z * (move_speed * 0.6)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)

	# Elevated peeking stance to suppress hallway
	is_peeking = true
	is_crouching = false
	if body_mesh != null:
		body_mesh.scale.y = 1.0
		body_mesh.position.y = 0.0

	_find_nearest_jaffa()
	if current_target_jaffa != null and _has_line_of_sight(current_target_jaffa):
		var aim_dir: Vector3 = (current_target_jaffa.global_position - global_position).normalized()
		aim_dir.y = 0.0
		if not aim_dir.is_zero_approx():
			rotation.y = atan2(-aim_dir.x, -aim_dir.z)
		if _try_fire_mp5_burst(aim_dir):
			hallway_suppressed.emit(self, aim_dir)
	else:
		# Train weapon down the hallway facing direction
		if not current_anchor_facing.is_zero_approx():
			rotation.y = atan2(-current_anchor_facing.x, -current_anchor_facing.z)
		if fire_cooldown <= 0.0 and randf() < 0.15:
			if _try_fire_mp5_burst(current_anchor_facing, true):
				hallway_suppressed.emit(self, current_anchor_facing)

	# Coordinate with partner: stay in cover fire while partner revives, otherwise follow leapfrog or stand down
	var partner: SGCAirmanAI = _find_fireteam_partner()
	var downed_op: PlayerController3D = _find_nearest_downed_player()
	if partner != null and partner.current_state == State.REVIVE_PLAYER and downed_op != null:
		return
	if partner != null and not partner.is_leapfrogging_advancing and partner.current_state == State.HOLD_CORNER:
		var forward_sec: String = _get_sector_for_pos(partner.global_position)
		if not _modular_tactics or forward_sec != _get_current_sector():
			_initiate_leapfrog_advance(forward_sec)
			return
	if _modular_tactics and (partner == null or (not partner.is_leapfrogging_advancing and partner.current_state != State.REVIVE_PLAYER)):
		is_providing_cover_fire = false
		is_peeking = false
		current_state = State.HOLD_CORNER if current_anchor_position != Vector3.ZERO else State.COMBAT


func hold_corner(anchor_pos: Vector3, facing_dir: Vector3 = Vector3(0.0, 0.0, -1.0), anchor_type: String = "corner") -> void:
	if current_state == State.DEAD or current_state == State.DOWNED:
		return
	if mounted_turret != null:
		dismount_turret()
	if _modular_tactics:
		_clear_modular_posture()
	current_anchor_position = anchor_pos
	current_anchor_facing = facing_dir
	current_anchor_type = anchor_type
	is_in_cover = not _modular_tactics or _is_cover_anchor_type(anchor_type)
	is_crouching = true
	is_peeking = false
	is_leapfrogging_advancing = false
	is_providing_cover_fire = false
	current_state = State.HOLD_CORNER
	if _modular_tactics and global_position.distance_to(anchor_pos) > 0.7:
		is_crouching = false
		is_in_cover = false
		return
	if not _modular_tactics:
		global_position = anchor_pos
	if body_mesh != null:
		body_mesh.scale.y = 0.65
		body_mesh.position.y = 0.15
	corner_held.emit(self, anchor_pos)
	print("SGCAirmanAI [%s]: Holding corner at %s! Watching hallway %s!" % [airman_callsign, str(anchor_pos), str(facing_dir)])


func _clear_modular_posture() -> void:
	is_in_cover = false
	is_peeking = false
	is_crouching = false
	is_suppressing = false
	suppress_timer = 0.0
	if body_mesh != null:
		body_mesh.scale.y = 1.0
		body_mesh.position.y = 0.0


func stand_down() -> void:
	if is_instance_valid(mounted_turret):
		dismount_turret()
	_explicit_hold_order = false
	_clear_modular_posture()
	velocity = Vector3.ZERO
	if current_state not in [State.DEAD, State.DOWNED]:
		current_state = State.STAGING
	health_component.frozen = true
	set_physics_process(false)


func advance_to_next_cover(target_pos: Vector3, facing_dir: Vector3 = Vector3(0.0, 0.0, -1.0)) -> void:
	if current_state == State.DEAD or current_state == State.DOWNED:
		return
	if mounted_turret != null:
		dismount_turret()
	_explicit_hold_order = false
	target_advance_position = target_pos
	target_advance_facing = facing_dir
	target_advance_type = "corner"
	current_state = State.LEAPFROG_ADVANCE
	is_leapfrogging_advancing = true
	is_in_cover = false
	is_crouching = false
	if body_mesh != null:
		body_mesh.scale.y = 1.0
		body_mesh.position.y = 0.0
	leapfrog_started.emit(self, target_pos)
	print("SGCAirmanAI [%s]: Advancing to next cover at %s!" % [airman_callsign, str(target_pos)])


func suppress_hallway(hallway_dir: Vector3, duration: float = 2.0) -> void:
	if current_state == State.DEAD or current_state == State.DOWNED:
		return
	is_suppressing = true
	suppress_timer = duration
	is_peeking = true
	is_crouching = false
	if body_mesh != null:
		body_mesh.scale.y = 1.0
		body_mesh.position.y = 0.0
	rotation.y = atan2(-hallway_dir.x, -hallway_dir.z)
	hallway_suppressed.emit(self, hallway_dir)
	if mounted_turret != null:
		_try_fire_turret_burst(hallway_dir)
	else:
		_try_fire_mp5_burst(hallway_dir, true)


func on_player_secured_hallway(secured_sector: String = "") -> void:
	_on_player_secured_hallway(secured_sector)


func _on_player_secured_hallway(secured_sector: String = "") -> void:
	if current_state == State.DEAD or current_state == State.DOWNED or current_state == State.REVIVE_PLAYER:
		return
	var sec: String = secured_sector
	if sec.is_empty():
		sec = _get_current_sector()
	is_hallway_secured = true
	print("SGCAirmanAI [%s]: Hallway in sector %s SECURED! Preparing tactical leapfrog advance!" % [airman_callsign, sec])

	var pointman: PlayerController3D = _get_human_pointman()
	var target_sec: String = sec
	if pointman != null:
		target_sec = _get_sector_for_pos(pointman.global_position)

	_coordinate_squad_leapfrog(target_sec)


func _check_player_led_progression() -> void:
	if current_state != State.HOLD_CORNER and current_state != State.COMBAT:
		return
	if mounted_turret != null:
		return

	var pointman: PlayerController3D = _get_human_pointman()
	if pointman == null:
		return

	var player_sec: String = _get_sector_for_pos(pointman.global_position)
	var airman_sec: String = _get_current_sector()

	# Airmen do NOT recklessly charge forward into uncleared rooms alone.
	# The human player must lead and advance into forward sector.
	if player_sec != airman_sec and player_sec != "UNKNOWN" and not player_sec.is_empty():
		var hostiles_in_sec: int = _count_hostiles_in_sector(airman_sec)
		if hostiles_in_sec == 0:
			if _modular_tactics and _find_best_forward_anchor(player_sec).is_empty():
				return
			_coordinate_squad_leapfrog(player_sec)


func _coordinate_squad_leapfrog(target_sec: String) -> void:
	var airmen: Array[SGCAirmanAI] = _get_allied_airmen()
	for a: SGCAirmanAI in airmen:
		if a != self and a.is_leapfrogging_advancing:
			# Partner is already advancing forward; provide covering fire!
			current_state = State.COVER_FIRE
			is_providing_cover_fire = true
			is_peeking = true
			is_crouching = false
			if current_anchor_position == Vector3.ZERO:
				current_anchor_position = global_position
			if body_mesh != null:
				body_mesh.scale.y = 1.0
				body_mesh.position.y = 0.0
			print("SGCAirmanAI [%s]: Covering partner's leapfrog advance!" % airman_callsign)
			return

	_initiate_leapfrog_advance(target_sec)


func _initiate_leapfrog_advance(target_sec: String) -> void:
	var anchor: Dictionary = _find_best_forward_anchor(target_sec)
	if anchor.is_empty():
		return

	_explicit_hold_order = false
	target_advance_position = anchor["pos"] as Vector3
	target_advance_facing = anchor["dir"] as Vector3
	target_advance_type = str(anchor.get("type", "corner"))
	current_state = State.LEAPFROG_ADVANCE
	is_leapfrogging_advancing = true
	is_in_cover = false
	is_crouching = false
	if body_mesh != null:
		body_mesh.scale.y = 1.0
		body_mesh.position.y = 0.0

	var partner: SGCAirmanAI = _find_fireteam_partner()
	if partner != null and partner.current_state not in [State.DEAD, State.DOWNED, State.REVIVE_PLAYER, State.MAN_TURRET] and not partner._explicit_hold_order:
		if not (partner.current_state == State.HOLD_CORNER and _get_sector_for_pos(partner.global_position) == target_sec):
			partner.current_state = State.COVER_FIRE
		if partner.current_anchor_position == Vector3.ZERO:
			partner.current_anchor_position = partner.global_position
		partner.is_providing_cover_fire = true
		partner.is_peeking = true
		partner.is_crouching = false
		if partner.body_mesh != null:
			partner.body_mesh.scale.y = 1.0
			partner.body_mesh.position.y = 0.0

	leapfrog_started.emit(self, target_advance_position)
	print("SGCAirmanAI [%s]: Bounding forward to %s (%s)! Cover me!" % [
		airman_callsign, str(target_advance_position), str(anchor.get("type", "corner"))
	])


func _notify_partner_to_advance() -> void:
	var partner: SGCAirmanAI = _find_fireteam_partner()
	if partner != null:
		print("SGCAirmanAI [%s]: Set in position! Fireteam partner %s cleared to leapfrog!" % [airman_callsign, partner.airman_callsign])


func advance_leapfrog(forward_sector: String) -> void:
	if current_state == State.DEAD or current_state == State.DOWNED or current_state == State.REVIVE_PLAYER:
		return
	if mounted_turret != null:
		dismount_turret()
	_initiate_leapfrog_advance(forward_sector)


func _pick_modular_anchor(target_sec: String, require_walk_min: float, max_straight_dist: float) -> Dictionary:
	var level := LevelNavigator.find_level(self)
	if level == null or not level.ready_for_navigation:
		return {}
	var room_id: StringName = StringName(target_sec.to_lower()) if not target_sec.is_empty() else &""
	var threat := current_target_jaffa.global_position if (is_instance_valid(current_target_jaffa) and current_target_jaffa.is_inside_tree()) else Vector3.INF
	var candidates := LevelNavigator.room_tactical_anchors(level, room_id, threat)
	var best := {}
	var best_priority := 999
	var best_dist := INF
	for anchor: Dictionary in candidates:
		var pos: Vector3 = anchor["pos"] as Vector3
		var straight_d := global_position.distance_to(pos)
		if straight_d <= require_walk_min or straight_d > max_straight_dist or _is_anchor_occupied(pos):
			continue
		var path := level.local_path(global_position, pos)
		if path.is_empty() or path[-1].distance_to(pos) > 0.8 or LevelNavigator.path_has_locked_door(level, path):
			continue
		var prio := int(anchor.get("priority", 3))
		if prio < best_priority or (prio == best_priority and straight_d < best_dist):
			best_priority = prio
			best_dist = straight_d
			best = anchor
	return best


func _find_best_forward_anchor(target_sec: String) -> Dictionary:
	if _modular_tactics:
		return _pick_modular_anchor(target_sec, 1.5, 45.0)
	var best_anchor: Dictionary = {}
	var min_dist: float = 999999.0

	for anchor: Dictionary in TACTICAL_ANCHORS:
		var a_sec: String = str(anchor.get("sector", ""))
		if a_sec == target_sec or target_sec.is_empty():
			var pos: Vector3 = anchor["pos"] as Vector3
			if pos.distance_to(global_position) <= 1.5:
				continue
			if not _is_anchor_occupied(pos):
				var d: float = global_position.distance_to(pos)
				if d < min_dist:
					min_dist = d
					best_anchor = anchor

	# Fallback if sector fully occupied
	if best_anchor.is_empty():
		for anchor: Dictionary in TACTICAL_ANCHORS:
			var pos: Vector3 = anchor["pos"] as Vector3
			if pos.distance_to(global_position) <= 1.5:
				continue
			if not _is_anchor_occupied(pos):
				var d: float = global_position.distance_to(pos)
				if d < min_dist:
					min_dist = d
					best_anchor = anchor

	return best_anchor


func _is_anchor_occupied(anchor_pos: Vector3) -> bool:
	var allies: Array[SGCAirmanAI] = _get_allied_airmen()
	for a: SGCAirmanAI in allies:
		if a != self and a.health_component != null and not a.health_component.is_dead and not a.health_component.is_downed:
			if a.global_position.distance_to(anchor_pos) <= 1.5:
				return true
			if a.is_leapfrogging_advancing and a.target_advance_position.distance_to(anchor_pos) <= 1.5:
				return true
	return false


func find_best_tactical_anchor(preferred_sector: String = "") -> Dictionary:
	if _modular_tactics:
		var sec_mod := preferred_sector if not preferred_sector.is_empty() else _get_current_sector()
		return _pick_modular_anchor(sec_mod, 0.0, 14.0)
	var sec: String = preferred_sector
	if sec.is_empty():
		sec = _get_current_sector()

	var best_anchor: Dictionary = {}
	var min_dist: float = 999999.0

	# 1. Dynamic cover checks (DeployableShield / barricades in 'cover' group)
	var cover_nodes: Array[Node] = MissionWorld.in_group(self, &"cover")
	for node: Node in cover_nodes:
		if node is Node3D and is_instance_valid(node):
			var n3d: Node3D = node as Node3D
			var cover_pos: Vector3 = n3d.global_position + n3d.global_transform.basis.z * 0.7
			cover_pos.y = global_position.y
			if not _is_anchor_occupied(cover_pos):
				var d: float = global_position.distance_to(cover_pos)
				if d < min_dist and d <= 12.0:
					min_dist = d
					best_anchor = {
						"pos": cover_pos,
						"dir": -n3d.global_transform.basis.z,
						"sector": sec,
						"type": "deployable_shield"
					}

	# 2. Static pre-mapped anchors
	for anchor: Dictionary in TACTICAL_ANCHORS:
		var a_sec: String = str(anchor.get("sector", ""))
		if a_sec == sec or sec.is_empty():
			var pos: Vector3 = anchor["pos"] as Vector3
			if not _is_anchor_occupied(pos):
				var d: float = global_position.distance_to(pos)
				if d < min_dist:
					min_dist = d
					best_anchor = anchor

	return best_anchor


func _find_fireteam_partner() -> SGCAirmanAI:
	var allies: Array[SGCAirmanAI] = _get_allied_airmen()
	for a: SGCAirmanAI in allies:
		if a != self and a.health_component != null and not a.health_component.is_dead and not a.health_component.is_downed:
			return a
	return null


func _get_allied_airmen() -> Array[SGCAirmanAI]:
	var result: Array[SGCAirmanAI] = []
	var allies_node: Node = MissionWorld.find(self, "Allies")
	if allies_node != null:
		for child: Node in allies_node.get_children():
			var a: SGCAirmanAI = child as SGCAirmanAI
			if a != null and is_instance_valid(a):
				result.append(a)
	else:
		var airmen_nodes: Array[Node] = MissionWorld.in_group(self, &"airmen")
		for node: Node in airmen_nodes:
			var a: SGCAirmanAI = node as SGCAirmanAI
			if a != null and is_instance_valid(a):
				result.append(a)
	return result


func _get_human_pointman() -> PlayerController3D:
	var players_container: Node = MissionWorld.find(self, "Players")
	if players_container != null:
		for child: Node in players_container.get_children():
			var p: PlayerController3D = child as PlayerController3D
			if p != null and p.health_component != null and not p.health_component.is_dead and not p.health_component.is_downed:
				return p
	return null


func _count_hostiles_in_sector(sec: String) -> int:
	var count: int = 0
	var enemies_container: Node = MissionWorld.find(self, "Enemies")
	if enemies_container != null:
		for child: Node in enemies_container.get_children():
			var jaffa: JaffaAI = child as JaffaAI
			if jaffa != null and jaffa.health_component != null and not jaffa.health_component.is_dead:
				var j_sec: String = _get_sector_for_pos(jaffa.global_position)
				if j_sec == sec:
					count += 1
	return count


func _get_sector_for_pos(pos: Vector3) -> String:
	var gr: GateRoom = MissionWorld.of(self) as GateRoom
	if gr == null:
		gr = MissionWorld.find(self, "GateRoom") as GateRoom
	if gr != null:
		return gr.get_current_sector(pos)
	if pos.x >= -7.5 and pos.x <= 7.5 and pos.z >= 7.8 and pos.z <= 22.0:
		return "CONTROL_ROOM"
	elif pos.z <= 8.0 and absf(pos.x) <= 18.5:
		return "GATE_ROOM"
	elif pos.z >= 22.0 and absf(pos.x) <= 6.0:
		return "FALLBACK_HALLWAY"
	elif pos.x >= 35.0:
		return "ARMORY"
	return "GATE_ROOM"


func _get_current_sector() -> String:
	return _get_sector_for_pos(global_position)


func _find_nearest_jaffa() -> void:
	var enemies_container: Node = MissionWorld.find(self, "Enemies")
	if enemies_container == null:
		current_target_jaffa = null
		return

	var nearest: JaffaAI = null
	var min_dist: float = combat_range
	for child: Node in enemies_container.get_children():
		var jaffa: JaffaAI = child as JaffaAI
		if jaffa != null and jaffa.health_component != null and not jaffa.health_component.is_dead:
			var d: float = global_position.distance_to(jaffa.global_position)
			if d < min_dist and _has_line_of_sight(jaffa):
				min_dist = d
				nearest = jaffa
	current_target_jaffa = nearest


func _casualty_reach_distance(from_pos: Vector3, casualty: PlayerController3D) -> float:
	if casualty == null or not is_instance_valid(casualty) or not casualty.is_inside_tree():
		return INF
	if _modular_tactics:
		var level: LevelAssembly = LevelNavigator.find_level(self)
		if level != null:
			return LevelNavigator.reachable_path_length(level, from_pos, casualty.global_position)
	if navigator != null and navigator._find_map():
		var map_def: SGCMapDefinition = navigator.map.definition
		var here: StringName = map_def.region_at(from_pos)
		var there: StringName = map_def.region_at(casualty.global_position)
		if here == &"" or there == &"":
			return INF
		if here == there:
			return from_pos.distance_to(casualty.global_position)
		var route: Array[SGCConnection] = map_def.route(here, there, navigator.blocked)
		if route.is_empty():
			return INF
		var total: float = 0.0
		var cursor_pos: Vector3 = from_pos
		var cursor_region: StringName = here
		for conn: SGCConnection in route:
			var pts: PackedVector3Array = conn.oriented_points(cursor_region)
			for pt: Vector3 in pts:
				total += cursor_pos.distance_to(pt)
				cursor_pos = pt
			cursor_region = conn.other(cursor_region)
		total += cursor_pos.distance_to(casualty.global_position)
		return total
	return from_pos.distance_to(casualty.global_position)


func _find_best_downed_player_from(origin: Vector3) -> Dictionary:
	var players_container: Node = MissionWorld.find(self, "Players")
	if players_container == null:
		return {"player": null, "dist": INF}

	var best_player: PlayerController3D = null
	var best_dist: float = INF
	for child: Node in players_container.get_children():
		var p: PlayerController3D = child as PlayerController3D
		if p == null or not is_instance_valid(p) or not p.is_inside_tree():
			continue
		if p.health_component == null or not p.health_component.is_downed or p.health_component.is_dead:
			continue
		var reach: float = _casualty_reach_distance(origin, p)
		if is_inf(reach):
			continue
		var better: bool = false
		if best_player == null or reach < best_dist - 0.05:
			better = true
		elif absf(reach - best_dist) <= 0.05:
			if p.peer_id != best_player.peer_id:
				better = p.peer_id < best_player.peer_id
			else:
				better = String(p.name) < String(best_player.name)
		if better:
			best_dist = reach
			best_player = p
	return {"player": best_player, "dist": best_dist}


func _find_nearest_downed_player() -> PlayerController3D:
	return _find_best_downed_player_from(global_position)["player"] as PlayerController3D


func _find_available_turret() -> DeployableTurret:
	var candidates: Array[DeployableTurret] = []
	var mounted_turret_nodes: Array[Node] = MissionWorld.in_group(self, &"mounted_turret")
	for node: Node in mounted_turret_nodes:
		var t: DeployableTurret = node as DeployableTurret
		if t != null and is_instance_valid(t) and t.mounted_player == null:
			if not candidates.has(t):
				candidates.append(t)

	var turret_nodes: Array[Node] = MissionWorld.in_group(self, &"turret")
	for node: Node in turret_nodes:
		var t: DeployableTurret = node as DeployableTurret
		if t != null and is_instance_valid(t) and t.mounted_player == null:
			if not candidates.has(t):
				candidates.append(t)

	# Named bunker geometry turrets (O(1) direct paths inside SGC world)
	var world: Node = MissionWorld.of(self)
	if world != null and world.is_in_group(MissionWorld.GROUP):
		for rel_path: String in ["BunkerGeometry/TurretWest", "BunkerGeometry/TurretEast", "FallbackHallway/FixedTurretHallway"]:
			var named_turret := world.get_node_or_null(rel_path) as DeployableTurret
			if named_turret != null and is_instance_valid(named_turret) and named_turret.mounted_player == null and not candidates.has(named_turret):
				candidates.append(named_turret)
	else:
		for t_name: String in ["TurretWest", "TurretEast", "FixedTurretHallway"]:
			var named_turret := MissionWorld.find(self, t_name) as DeployableTurret
			if named_turret != null and is_instance_valid(named_turret) and named_turret.mounted_player == null and not candidates.has(named_turret):
				candidates.append(named_turret)

	var nearest: DeployableTurret = null
	var min_d: float = 999999.0
	for t: DeployableTurret in candidates:
		var d: float = global_position.distance_to(t.global_position)
		if d < min_d:
			min_d = d
			nearest = t

	return nearest


func _on_downed() -> void:
	current_state = State.DOWNED
	_explicit_hold_order = false
	if mounted_turret != null:
		dismount_turret()
	is_in_cover = false
	is_peeking = false
	is_crouching = false
	is_leapfrogging_advancing = false
	is_providing_cover_fire = false
	airman_downed.emit(self)
	print("SGCAirmanAI [%s]: MAN DOWN! Airman is bleeding out!" % airman_callsign)


func _on_revived() -> void:
	current_state = State.COMBAT
	is_in_cover = false
	is_peeking = false
	is_crouching = false
	is_leapfrogging_advancing = false
	is_providing_cover_fire = false
	if body_mesh != null:
		body_mesh.scale.y = 1.0
		body_mesh.position.y = 0.0
	airman_revived.emit(self)
	print("SGCAirmanAI [%s]: Back on my feet! Resuming fire!" % airman_callsign)


func _on_died() -> void:
	if navigator != null: navigator.reset()
	current_state = State.DEAD
	_explicit_hold_order = false
	if mounted_turret != null:
		dismount_turret()
	is_in_cover = false
	is_peeking = false
	is_crouching = false
	is_leapfrogging_advancing = false
	is_providing_cover_fire = false
	collision_layer = 0
	airman_died.emit(self)
	print("SGCAirmanAI [%s]: KIA." % airman_callsign)
