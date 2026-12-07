class_name GliderTransponder
extends StaticBody3D
## Recoverable Goa'uld Death Glider flight transponder dropped upon crash or forced withdrawal.

signal recovered(player: Node)

const Interaction := preload("res://scripts/net/ServerInteraction.gd")
const INTERACT_REACH: float = 4.6

@export var objective_id: StringName = &"recover_transponder"
@export var prompt_text: String = "RECOVER GLIDER TRANSPONDER [E]"

var is_recovered: bool = false
var _pulse_time: float = 0.0

@onready var _visual_root: Node3D = $Visuals if has_node("Visuals") else null
@onready var _beacon_light: OmniLight3D = $Visuals/BeaconLight if has_node("Visuals/BeaconLight") else null


func _enter_tree() -> void:
	var net := get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and has_node("SpawnVisibility"):
		net.configure_mission_sync($SpawnVisibility)


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	if not is_recovered:
		add_to_group(&"interactable")
	add_to_group(&"glider_transponder")
	_apply_visual_state()
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		call_deferred(&"_request_late_join_snapshot")


func _process(delta: float) -> void:
	if is_recovered or DisplayServer.get_name() == "headless":
		return
	_pulse_time += delta
	if _beacon_light != null and is_instance_valid(_beacon_light):
		_beacon_light.light_energy = 1.8 + 1.1 * sin(_pulse_time * 5.0)


func get_interaction_prompt() -> String:
	return "" if is_recovered else prompt_text


func interact(player: Node = null) -> void:
	if is_recovered:
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		if player != null and player.is_inside_tree():
			request_recover.rpc_id(1, player.get_path())
		return
	var operative: PlayerController3D = player as PlayerController3D
	if operative != null:
		if not _can_recover(operative):
			return
	_complete_recovery(operative)


@rpc("any_peer", "call_remote", "reliable")
func request_recover(player_path: NodePath) -> void:
	if not multiplayer.is_server() or is_recovered:
		return
	var operative: PlayerController3D = Interaction.resolve(self, player_path, INTERACT_REACH)
	if operative == null or not _can_recover(operative):
		return
	_complete_recovery(operative)


@rpc("any_peer", "call_remote", "reliable")
func request_snapshot() -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id > 0:
		sync_state.rpc_id(sender_id, is_recovered)


@rpc("authority", "call_remote", "reliable")
func sync_state(p_recovered: bool) -> void:
	is_recovered = p_recovered
	_apply_visual_state()


func stand_down() -> void:
	set_process(false)
	if is_in_group(&"interactable"):
		remove_from_group(&"interactable")


func _request_late_join_snapshot() -> void:
	if not is_inside_tree() or not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		return
	if multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		request_snapshot.rpc_id(1)


func _can_recover(operative: PlayerController3D) -> bool:
	if operative == null or not is_instance_valid(operative) or operative.health_component == null:
		return false
	var hp := operative.health_component
	if hp.is_dead or hp.is_downed or hp.is_stunned:
		return false
	return global_position.distance_to(operative.global_position) <= INTERACT_REACH


func _complete_recovery(operative: Node) -> void:
	if is_recovered:
		return
	is_recovered = true
	_apply_visual_state()
	if is_in_group(&"interactable"):
		remove_from_group(&"interactable")
	recovered.emit(operative)

	var mission := MissionWorld.of(self)
	if mission != null:
		if mission.has_method(&"notify_transponder_recovered"):
			mission.call(&"notify_transponder_recovered", self, operative)
		SGCNetworkManager.mission_rpc(self, &"sync_state", [true])
	elif multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		for pid: int in multiplayer.get_peers():
			sync_state.rpc_id(pid, true)


func _apply_visual_state() -> void:
	if is_recovered:
		collision_layer = 0
		if is_in_group(&"interactable"):
			remove_from_group(&"interactable")
		if _visual_root != null:
			_visual_root.visible = false
	else:
		collision_layer = 1
		if not is_in_group(&"interactable"):
			add_to_group(&"interactable")
		if _visual_root != null:
			_visual_root.visible = true
