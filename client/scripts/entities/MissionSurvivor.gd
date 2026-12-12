class_name MissionSurvivor
extends CharacterBody3D
## Protected stranded Tau'ri survivor for rescue-and-escort missions.
## Starts awaiting direct contact, follows an active standing operative leader,
## waits for handoff when the leader goes down or disconnects, reports blocked doors/routes,
## and propagates incapacitation once as an explicit mission failure.

signal survivor_contacted(survivor: MissionSurvivor, leader: PlayerController3D)
signal survivor_state_changed(
	survivor: MissionSurvivor,
	state: int,
	leader_name: String,
	sector_label: String,
	reason: String
)
signal survivor_incapacitated(survivor: MissionSurvivor, reason: String)

enum State {
	WAITING_CONTACT,
	FOLLOWING,
	WAITING_LEADER,
	BLOCKED,
	EXTRACTED,
	INCAPACITATED,
}

const Interaction := preload("res://scripts/net/ServerInteraction.gd")
const INTERACT_REACH: float = 3.5
const FOLLOW_STOP_DIST: float = 2.1
const FOLLOW_RESUME_DIST: float = 2.7
const MOVE_SPEED: float = 5.4

@export var survivor_callsign: String = "LT. VANCE":
	set(value):
		survivor_callsign = value
		_refresh_nameplate()

var current_state: int = State.WAITING_CONTACT
var is_contacted: bool = false
var is_incapacitated: bool = false
var leader_peer_id: int = 0
var leader_callsign: String = ""
var stopped_sector: String = ""
var status_reason: String = "STRANDED — AWAITING CONTACT"
var contact_objective_id: StringName = &""

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var navigator: SGCNavigator

@onready var health_component: HealthComponent = $HealthComponent if has_node("HealthComponent") else null
@onready var body_mesh: Node3D = $Visuals/BodyMesh if has_node("Visuals/BodyMesh") else null
@onready var nameplate: Label3D = $Nameplate if has_node("Nameplate") else null


func _enter_tree() -> void:
	add_to_group(&"mission_survivor")
	add_to_group(&"allies")
	if not is_incapacitated and current_state != State.EXTRACTED:
		add_to_group(&"interactable")
	var net := get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and has_node("MultiplayerSynchronizer"):
		net.configure_mission_sync($MultiplayerSynchronizer)


func _exit_tree() -> void:
	if navigator != null:
		navigator.reset()


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 128
	navigator = SGCNavigator.new(self)
	add_to_group(&"mission_survivor")
	add_to_group(&"allies")
	add_to_group(&"interactable")
	if health_component != null:
		health_component.max_health = 120.0
		health_component.current_health = 120.0
		health_component.can_be_downed = false
		health_component.died.connect(_on_incapacitated)
		health_component.downed.connect(_on_incapacitated)
	_refresh_nameplate()
	var bindings := get_node_or_null("/root/KeybindingManager")
	if bindings != null and bindings.has_method(&"bind_waypoint_label") and nameplate != null:
		bindings.call(&"bind_waypoint_label", self, nameplate)
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_survivor_snapshot.rpc_id(1)


func mark_extracted_at_sgc() -> void:
	is_contacted = true
	is_incapacitated = false
	current_state = State.EXTRACTED
	leader_peer_id = 0
	leader_callsign = ""
	stopped_sector = "GATE ROOM"
	status_reason = "SAFE AT SGC"
	velocity = Vector3.ZERO
	if is_in_group(&"interactable"):
		remove_from_group(&"interactable")
	if health_component != null:
		health_component.frozen = true
	if navigator != null:
		navigator.reset()
	_refresh_nameplate()
	if _is_authoritative():
		_publish_survivor_state()


func interact(player: Node = null) -> void:
	var pc := player as PlayerController3D
	if pc == null:
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_interact.rpc_id(1, get_path_to(pc))
	else:
		_handle_interact(pc)


@rpc("any_peer", "call_remote", "reliable")
func request_interact(player_path: NodePath) -> void:
	_handle_interact(Interaction.resolve(self, player_path, INTERACT_REACH))


func _handle_interact(player: PlayerController3D) -> void:
	if not _is_authoritative():
		return
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return
	if player.health_component == null:
		return
	if player.health_component.is_dead or player.health_component.is_downed or player.health_component.is_stunned:
		return
	if current_state in [State.INCAPACITATED, State.EXTRACTED] or is_incapacitated:
		return
	if global_position.distance_to(player.global_position) > INTERACT_REACH:
		return

	var first_contact: bool = not is_contacted
	var next_leader_name: String = _resolve_player_callsign(player)
	var changed_leader: bool = leader_peer_id != player.peer_id or current_state != State.FOLLOWING
	is_contacted = true
	leader_peer_id = player.peer_id
	leader_callsign = next_leader_name
	stopped_sector = _current_sector_label()
	current_state = State.FOLLOWING
	status_reason = "FOLLOWING %s" % leader_callsign
	if navigator != null:
		navigator.reset()
	if first_contact or changed_leader:
		_publish_survivor_state()
	if first_contact:
		survivor_contacted.emit(self, player)


func _physics_process(delta: float) -> void:
	if not is_inside_tree() or not _is_authoritative():
		return
	if not is_on_floor():
		velocity.y -= gravity * delta

	if current_state in [State.INCAPACITATED, State.EXTRACTED, State.WAITING_CONTACT, State.WAITING_LEADER]:
		velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)
		move_and_slide()
		return

	var leader: PlayerController3D = _resolve_leader()
	if leader == null or not is_instance_valid(leader) or not leader.is_inside_tree():
		_enter_waiting_leader("LEADER DISCONNECTED — WAITING FOR HANDOFF")
		move_and_slide()
		return
	if leader.health_component == null or leader.health_component.is_downed or leader.health_component.is_dead:
		_enter_waiting_leader("LEADER DOWN — WAITING FOR HANDOFF")
		move_and_slide()
		return

	var dist: float = global_position.distance_to(leader.global_position)
	var flat_speed: float = Vector2(velocity.x, velocity.z).length()
	var hold_radius: float = FOLLOW_RESUME_DIST if flat_speed < 0.25 else FOLLOW_STOP_DIST
	if dist <= hold_radius:
		velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)
		if current_state != State.FOLLOWING:
			current_state = State.FOLLOWING
			stopped_sector = _current_sector_label()
			status_reason = "FOLLOWING %s" % leader_callsign
			_publish_survivor_state()
		move_and_slide()
		return

	var move_dest: Vector3 = navigator.next_position(leader.global_position, delta) if navigator != null else leader.global_position
	var route_status: String = ""
	if navigator != null and navigator.level_route != null:
		route_status = navigator.level_route.status
	elif navigator != null:
		route_status = navigator.status

	if route_status in ["blocked_door", "unreachable", "stuck"]:
		velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)
		var sector_label: String = _current_sector_label()
		var blocked_msg: String = (
			"STOPPED AT LOCKED DOOR (%s)" % sector_label
			if route_status == "blocked_door"
			else "PATH BLOCKED (%s)" % sector_label
		)
		if current_state != State.BLOCKED or status_reason != blocked_msg or stopped_sector != sector_label:
			current_state = State.BLOCKED
			stopped_sector = sector_label
			status_reason = blocked_msg
			_publish_survivor_state()
		move_and_slide()
		return

	var step: Vector3 = move_dest - global_position
	step.y = 0.0
	if step.length_squared() < 0.0064:
		velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)
	else:
		var dir: Vector3 = step.normalized()
		velocity.x = dir.x * MOVE_SPEED
		velocity.z = dir.z * MOVE_SPEED
		rotation.y = atan2(-dir.x, -dir.z)

	if current_state != State.FOLLOWING:
		current_state = State.FOLLOWING
		stopped_sector = _current_sector_label()
		status_reason = "FOLLOWING %s" % leader_callsign
		_publish_survivor_state()

	move_and_slide()


func stand_down() -> void:
	velocity = Vector3.ZERO
	if navigator != null:
		navigator.reset()
	if not is_incapacitated:
		var world := MissionWorld.of(self)
		var won := world != null and int(world.get(&"mission_result")) == 1
		if won:
			current_state = State.EXTRACTED
			status_reason = "EXTRACTED TO INSERTION"
	if is_in_group(&"interactable"):
		remove_from_group(&"interactable")
	set_physics_process(false)
	_refresh_nameplate()


func status_summary() -> String:
	match current_state:
		State.WAITING_CONTACT:
			return "STRANDED (%s)" % _current_sector_label()
		State.FOLLOWING:
			return "FOLLOWING %s" % leader_callsign
		State.WAITING_LEADER:
			return "WAITING IN %s (NEEDS NEW LEADER)" % (_sector_or_current())
		State.BLOCKED:
			return "%s" % status_reason
		State.EXTRACTED:
			return "EXTRACTED"
		State.INCAPACITATED:
			return "INCAPACITATED"
	return status_reason


func _enter_waiting_leader(reason: String) -> void:
	leader_peer_id = 0
	leader_callsign = ""
	stopped_sector = _current_sector_label()
	current_state = State.WAITING_LEADER
	status_reason = reason
	velocity.x = 0.0
	velocity.z = 0.0
	if navigator != null:
		navigator.reset()
	_publish_survivor_state()


func _on_incapacitated() -> void:
	if is_incapacitated:
		return
	is_incapacitated = true
	current_state = State.INCAPACITATED
	leader_peer_id = 0
	leader_callsign = ""
	stopped_sector = _current_sector_label()
	status_reason = "SURVIVOR LOST — %s INCAPACITATED" % survivor_callsign
	collision_layer = 0
	velocity = Vector3.ZERO
	if is_in_group(&"interactable"):
		remove_from_group(&"interactable")
	if navigator != null:
		navigator.reset()
	if body_mesh != null:
		body_mesh.scale.y = 0.4
		body_mesh.position.y = 0.35
	_publish_survivor_state()
	survivor_incapacitated.emit(self, status_reason)


func _is_authoritative() -> bool:
	return not multiplayer.has_multiplayer_peer() or multiplayer.is_server()


func _resolve_leader() -> PlayerController3D:
	if leader_peer_id == 0:
		return null
	var players_container: Node = MissionWorld.find(self, "Players")
	if players_container == null:
		return null
	var leader := players_container.get_node_or_null(str(leader_peer_id)) as PlayerController3D
	if leader != null:
		return leader
	for child: Node in players_container.get_children():
		var pc := child as PlayerController3D
		if pc != null and pc.peer_id == leader_peer_id:
			return pc
	return null


func _resolve_player_callsign(player: PlayerController3D) -> String:
	var net := get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and net.peers.has(player.peer_id):
		var p_name := str(net.peers[player.peer_id].get("name", "")).strip_edges()
		if not p_name.is_empty():
			return p_name.to_upper()
	if not player.player_callsign.strip_edges().is_empty():
		return player.player_callsign.strip_edges().to_upper()
	return str(player.name).to_upper()


func _current_sector_label() -> String:
	var world: Node = MissionWorld.of(self)
	if world != null and world.has_method(&"get_current_sector"):
		var raw_sector: String = str(world.call(&"get_current_sector", global_position))
		if world.has_method(&"get_sector_display_name"):
			return str(world.call(&"get_sector_display_name", raw_sector))
		return raw_sector
	return "ALPHA SITE"


func _sector_or_current() -> String:
	return stopped_sector if not stopped_sector.is_empty() else _current_sector_label()


func _refresh_nameplate() -> void:
	if nameplate == null:
		return
	match current_state:
		State.WAITING_CONTACT:
			nameplate.text = "[E] %s\nAWAITING CONTACT" % survivor_callsign
			nameplate.modulate = Color(1.0, 0.85, 0.30)
		State.FOLLOWING:
			nameplate.text = "%s\nFOLLOWING: %s" % [survivor_callsign, leader_callsign]
			nameplate.modulate = Color(0.35, 1.0, 0.55)
		State.WAITING_LEADER:
			nameplate.text = "[E] %s\nWAITING AT %s" % [survivor_callsign, _sector_or_current()]
			nameplate.modulate = Color(1.0, 0.65, 0.25)
		State.BLOCKED:
			nameplate.text = "[E] %s\n%s" % [survivor_callsign, status_reason]
			nameplate.modulate = Color(1.0, 0.45, 0.25)
		State.EXTRACTED:
			nameplate.text = "%s\nSAFE AT EXTRACTION" % survivor_callsign
			nameplate.modulate = Color(0.35, 1.0, 0.55)
		State.INCAPACITATED:
			nameplate.text = "%s\nINCAPACITATED" % survivor_callsign
			nameplate.modulate = Color(1.0, 0.25, 0.25)


func _publish_survivor_state() -> void:
	sync_survivor_state(
		current_state,
		is_contacted,
		is_incapacitated,
		leader_peer_id,
		leader_callsign,
		stopped_sector,
		status_reason
	)
	if is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		SGCNetworkManager.mission_rpc(
			self,
			&"sync_survivor_state",
			[
				current_state,
				is_contacted,
				is_incapacitated,
				leader_peer_id,
				leader_callsign,
				stopped_sector,
				status_reason,
			],
			health_component
		)


@rpc("any_peer", "call_remote", "reliable")
func request_survivor_snapshot() -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender in multiplayer.get_peers():
		sync_survivor_state.rpc_id(
			sender,
			current_state,
			is_contacted,
			is_incapacitated,
			leader_peer_id,
			leader_callsign,
			stopped_sector,
			status_reason
		)


@rpc("authority", "call_remote", "reliable")
func sync_survivor_state(
	p_state: int,
	p_contacted: bool,
	p_incap: bool,
	p_leader_id: int,
	p_leader_name: String,
	p_sector: String,
	p_reason: String
) -> void:
	current_state = p_state
	is_contacted = p_contacted
	is_incapacitated = p_incap
	leader_peer_id = p_leader_id
	leader_callsign = p_leader_name
	stopped_sector = p_sector
	status_reason = p_reason
	if is_incapacitated or current_state == State.EXTRACTED:
		if is_in_group(&"interactable"):
			remove_from_group(&"interactable")
		if is_incapacitated and body_mesh != null:
			body_mesh.scale.y = 0.4
			body_mesh.position.y = 0.35
	_refresh_nameplate()
	survivor_state_changed.emit(self, current_state, leader_callsign, stopped_sector, status_reason)
