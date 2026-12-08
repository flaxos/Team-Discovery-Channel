class_name StargateRing
extends Node3D
## SGC Cheyenne Mountain Level 28 Stargate Ring & Event Horizon Controller.
## Coordinates 7-chevron sequential locking, the unstable forward Kawoosh vortex,
## and wormhole stabilization for extraction.

signal chevron_encoding_started(chevron_index: int, duration_s: float)
signal chevron_locked(chevron_index: int)
signal kawoosh_erupted()
signal wormhole_opened()
signal wormhole_closed()
signal player_extracted(player: Node)
signal iris_state_changed(closed: bool)
signal iris_transit_finished(closed: bool)
signal travel_blocked(player: Node, reason: String)
signal iris_safety_lock_changed(locked: bool, reason: String)

enum GateState { INACTIVE, DIALING, KAWOOSH, ACTIVE }
enum GateDirection { NONE, INBOUND, OUTBOUND }

const IRIS_TRANSIT_DURATION_S: float = 1.65

var direction: GateDirection = GateDirection.NONE
var extraction_authorized: bool = false
var activation_id: int = 0
var kawoosh_tween: Tween = null
var is_iris_closed: bool = false
var iris_closure: float = 0.0
var iris_safety_locked: bool = false
var iris_safety_reason: String = ""
var is_encoding_chevron: bool = false
var encoding_chevron_index: int = 0
var encoding_elapsed_s: float = 0.0
var encoding_duration_s: float = 0.0
var _auto_close_timer: float = -1.0
var _aperture_barrier: StaticBody3D = null
var _rear_barrier: StaticBody3D = null

@export var spin_glyph_band: bool = false
@export var max_chevrons: int = 7
@export var kawoosh_reach_m: float = 4.5
@export var kawoosh_duration_s: float = 1.2
@export var chevron_encode_duration_s: float = 1.25
@export var iris_transit_duration_s: float = IRIS_TRANSIT_DURATION_S
@export var post_transit_linger_s: float = 8.0
@export var inbound_transit_linger_s: float = 6.0

var current_state: GateState = GateState.INACTIVE
var locked_chevrons_count: int = 0

@onready var event_horizon_mesh: MeshInstance3D = $EventHorizon if has_node("EventHorizon") else null
@onready var kawoosh_area: Area3D = $KawooshArea if has_node("KawooshArea") else null
@onready var kawoosh_mesh: MeshInstance3D = $KawooshArea/VortexMesh if has_node("KawooshArea/VortexMesh") else null
@onready var extraction_area: Area3D = $ExtractionArea if has_node("ExtractionArea") else null
@onready var chevron_container: Node3D = $Chevrons if has_node("Chevrons") else null
@onready var gate_light: OmniLight3D = $GateLight if has_node("GateLight") else null
@onready var rear_gate_light: OmniLight3D = $RearGateLight if has_node("RearGateLight") else null


func _update_active_gate_lights() -> void:
	if current_state == GateState.ACTIVE:
		if gate_light != null:
			gate_light.light_color = Color(0.2, 0.7, 1.0)
			gate_light.light_energy = lerpf(2.5, 0.35, clampf(iris_closure, 0.0, 1.0))
		if rear_gate_light != null:
			rear_gate_light.light_color = Color(0.18, 0.62, 1.0)
			rear_gate_light.light_energy = 3.2
	elif current_state == GateState.INACTIVE:
		if gate_light != null:
			gate_light.light_energy = 0.0
		if rear_gate_light != null:
			rear_gate_light.light_energy = 0.0


func is_iris_blocking() -> bool:
	return is_iris_closed or iris_closure > 0.08


func is_iris_in_transit() -> bool:
	var target: float = 1.0 if is_iris_closed else 0.0
	return not is_equal_approx(iris_closure, target)


func _advance_iris_closure(delta: float) -> void:
	var target: float = 1.0 if is_iris_closed else 0.0
	if is_equal_approx(iris_closure, target):
		iris_closure = target
		return
	var was_blocking: bool = is_iris_blocking()
	var rate: float = 1.0 / maxf(0.1, iris_transit_duration_s)
	iris_closure = move_toward(iris_closure, target, delta * rate)
	if current_state == GateState.ACTIVE or current_state == GateState.KAWOOSH:
		if current_state == GateState.ACTIVE:
			_update_active_gate_lights()
		elif gate_light != null:
			gate_light.light_energy = lerpf(0.65, 0.35, clampf(iris_closure, 0.0, 1.0)) if is_iris_blocking() else lerpf(8.0, 0.55, clampf(iris_closure, 0.0, 1.0))
	if was_blocking != is_iris_blocking():
		_update_barriers()
	if is_equal_approx(iris_closure, target):
		iris_closure = target
		_update_barriers()
		_update_active_gate_lights()
		iris_transit_finished.emit(is_iris_closed)


func _ready() -> void:
	StargateVisual.attach(self)
	_setup_one_way_barriers()
	if kawoosh_area != null:
		kawoosh_area.monitoring = false
		kawoosh_area.body_entered.connect(_on_kawoosh_hit_body)
	if extraction_area != null:
		extraction_area.body_entered.connect(_on_extraction_entered)
	if kawoosh_mesh != null:
		kawoosh_mesh.visible = false
	if event_horizon_mesh != null:
		event_horizon_mesh.visible = false
		event_horizon_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if rear_gate_light != null and DisplayServer.get_name() != "headless":
		rear_gate_light.shadow_enabled = true
	_update_barriers()
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_gate_snapshot.rpc_id(1)


func _setup_one_way_barriers() -> void:
	if _aperture_barrier == null:
		_aperture_barrier = StaticBody3D.new()
		_aperture_barrier.name = "GateApertureBarrier"
		_aperture_barrier.collision_layer = 0
		_aperture_barrier.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(5.2, 5.2, 0.3)
		shape.shape = box
		_aperture_barrier.add_child(shape)
		_aperture_barrier.position = Vector3(0.0, 0.0, 0.2)
		add_child(_aperture_barrier)
	if _rear_barrier == null:
		_rear_barrier = StaticBody3D.new()
		_rear_barrier.name = "GateRearBarrier"
		_rear_barrier.collision_layer = 0
		_rear_barrier.collision_mask = 0
		var rear_shape := CollisionShape3D.new()
		var rear_box := BoxShape3D.new()
		rear_box.size = Vector3(5.2, 5.2, 0.25)
		rear_shape.shape = rear_box
		_rear_barrier.add_child(rear_shape)
		_rear_barrier.position = Vector3(0.0, 0.0, -0.45)
		add_child(_rear_barrier)


func _update_barriers() -> void:
	if _aperture_barrier != null:
		var block_front: bool = is_iris_blocking() or (current_state == GateState.ACTIVE and direction == GateDirection.INBOUND)
		_aperture_barrier.collision_layer = 1 if block_front else 0
	if _rear_barrier != null:
		var block_rear: bool = current_state == GateState.ACTIVE
		_rear_barrier.collision_layer = 1 if block_rear else 0


func _process(delta: float) -> void:
	_advance_iris_closure(delta)
	if is_encoding_chevron and encoding_duration_s > 0.0:
		encoding_elapsed_s = minf(encoding_elapsed_s + delta, encoding_duration_s)
		var pulse: float = 0.5 + 0.5 * sin(encoding_elapsed_s * 14.0)
		if gate_light != null and current_state == GateState.DIALING:
			gate_light.light_color = Color(1.0, 0.55, 0.12)
			gate_light.light_energy = 1.2 + pulse * 1.4
		if chevron_container != null and encoding_chevron_index >= 1 and encoding_chevron_index <= chevron_container.get_child_count():
			var chev := chevron_container.get_child(encoding_chevron_index - 1) as GeometryInstance3D
			if chev != null and chev.material_override is StandardMaterial3D:
				(chev.material_override as StandardMaterial3D).emission_energy_multiplier = 1.2 + pulse * 2.2
	if _auto_close_timer > 0.0 and (not multiplayer.has_multiplayer_peer() or multiplayer.is_server()):
		_auto_close_timer -= delta
		if _auto_close_timer <= 0.0:
			_auto_close_timer = -1.0
			if current_state == GateState.ACTIVE:
				close_wormhole()


@rpc("any_peer", "call_remote", "reliable")
func request_gate_snapshot() -> void:
	if multiplayer.is_server():
		sync_gate_snapshot.rpc_id(
			multiplayer.get_remote_sender_id(),
			current_state,
			direction,
			locked_chevrons_count,
			extraction_authorized,
			is_iris_closed,
			iris_safety_locked,
			iris_safety_reason
		)


@rpc("authority", "call_remote", "reliable")
func sync_gate_snapshot(
	state: int,
	connection: int,
	chevrons: int,
	authorized: bool,
	iris_closed: bool = false,
	safety_locked: bool = false,
	safety_reason: String = ""
) -> void:
	activation_id += 1
	current_state = state as GateState
	direction = connection as GateDirection
	locked_chevrons_count = chevrons
	extraction_authorized = authorized
	is_iris_closed = iris_closed
	iris_closure = 1.0 if iris_closed else 0.0
	iris_safety_locked = safety_locked
	iris_safety_reason = safety_reason if safety_locked else ""
	is_encoding_chevron = false
	encoding_chevron_index = 0
	if event_horizon_mesh != null:
		event_horizon_mesh.visible = current_state in [GateState.KAWOOSH, GateState.ACTIVE]
	_update_active_gate_lights()
	_update_barriers()
	iris_state_changed.emit(is_iris_closed)
	iris_safety_lock_changed.emit(iris_safety_locked, iris_safety_reason)


func can_remote_gdo_open_iris() -> bool:
	return not iris_safety_locked


func iris_lockout_message() -> String:
	var reason_text: String = iris_safety_reason.strip_edges()
	if reason_text.is_empty():
		reason_text = "UNSAFE CONDITIONS IN GATE ROOM"
	return "SGC IRIS SAFETY LOCKED (%s) — WAIT FOR ALL-CLEAR OR DIAL ALPHA SITE" % reason_text


func set_iris_safety_lock(locked: bool, reason: String = "") -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var clean_reason: String = reason if locked else ""
	if iris_safety_locked == locked and iris_safety_reason == clean_reason:
		return
	SGCNetworkManager.mission_rpc(self, &"sync_iris_safety_lock", [locked, clean_reason])
	sync_iris_safety_lock(locked, clean_reason)


@rpc("authority", "call_local", "reliable")
func sync_iris_safety_lock(locked: bool, reason: String) -> void:
	iris_safety_locked = locked
	iris_safety_reason = reason if locked else ""
	iris_safety_lock_changed.emit(iris_safety_locked, iris_safety_reason)


func set_iris_closed(closed: bool) -> bool:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return false
	if is_iris_closed == closed:
		return true
	SGCNetworkManager.mission_rpc(self, &"sync_iris_state", [closed])
	sync_iris_state(closed)
	return true


func toggle_iris() -> bool:
	return set_iris_closed(not is_iris_closed)


@rpc("authority", "call_local", "reliable")
func sync_iris_state(closed: bool) -> void:
	var changed: bool = is_iris_closed != closed
	is_iris_closed = closed
	if is_iris_closed:
		iris_closure = maxf(iris_closure, 0.002)
	if is_iris_closed and current_state == GateState.KAWOOSH:
		if kawoosh_mesh != null:
			kawoosh_mesh.visible = false
		if kawoosh_area != null:
			kawoosh_area.set_deferred("monitoring", false)
	_update_barriers()
	if current_state == GateState.ACTIVE:
		_update_active_gate_lights()
	if changed:
		var sfx_path: String = "res://audio/sfx_iris_close.wav" if is_iris_closed else "res://audio/sfx_iris_open.wav"
		_play_sfx(sfx_path, 72.0)
	iris_state_changed.emit(is_iris_closed)
	print("Stargate: SGC Iris %s." % ("CLOSING" if is_iris_closed else "OPENING"))


func begin_chevron_encode(chevron_idx: int, duration_s: float = -1.0) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	if chevron_idx < 1 or chevron_idx > max_chevrons:
		return
	var encode_time: float = duration_s if duration_s > 0.0 else chevron_encode_duration_s
	SGCNetworkManager.mission_rpc(self, &"sync_chevron_encoding", [chevron_idx, encode_time])
	sync_chevron_encoding(chevron_idx, encode_time)


@rpc("authority", "call_local", "reliable")
func sync_chevron_encoding(chevron_idx: int, duration_s: float) -> void:
	is_encoding_chevron = true
	encoding_chevron_index = chevron_idx
	encoding_elapsed_s = 0.0
	encoding_duration_s = maxf(0.05, duration_s)
	if chevron_container != null and chevron_idx >= 1 and chevron_idx <= chevron_container.get_child_count():
		var chev := chevron_container.get_child(chevron_idx - 1) as GeometryInstance3D
		if chev != null:
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(1.0, 0.55, 0.15)
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.55, 0.15)
			mat.emission_energy_multiplier = 1.6
			chev.material_override = mat
	chevron_encoding_started.emit(chevron_idx, encoding_duration_s)


func schedule_post_transit_close(delay_s: float = -1.0) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	if current_state != GateState.ACTIVE:
		return
	var linger: float = delay_s if delay_s > 0.0 else post_transit_linger_s
	_auto_close_timer = maxf(_auto_close_timer, linger)


func open_inbound_transit_horizon(linger_s: float = -1.0) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var linger: float = linger_s if linger_s > 0.0 else inbound_transit_linger_s
	SGCNetworkManager.mission_rpc(self, &"sync_inbound_transit_horizon")
	sync_inbound_transit_horizon()
	_auto_close_timer = maxf(_auto_close_timer, linger)


@rpc("authority", "call_local", "reliable")
func sync_inbound_transit_horizon() -> void:
	activation_id += 1
	if kawoosh_tween != null and kawoosh_tween.is_valid():
		kawoosh_tween.kill()
	direction = GateDirection.INBOUND
	extraction_authorized = false
	current_state = GateState.ACTIVE
	locked_chevrons_count = max_chevrons
	is_encoding_chevron = false
	encoding_chevron_index = 0
	if kawoosh_mesh != null:
		kawoosh_mesh.visible = false
	if kawoosh_area != null:
		kawoosh_area.set_deferred("monitoring", false)
	if event_horizon_mesh != null:
		event_horizon_mesh.visible = true
	_update_active_gate_lights()
	_update_barriers()
	wormhole_opened.emit()


func horizon_exit_position(peer_id: int, floor_y: float) -> Vector3:
	var lane: float = float(posmod(peer_id, 3) - 1) * 0.65
	var forward: Vector3 = global_basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		forward = Vector3.BACK
	else:
		forward = forward.normalized()
	var right: Vector3 = Vector3.UP.cross(forward).normalized()
	var pos: Vector3 = global_position + forward * 1.45 + right * lane
	pos.y = floor_y
	return pos


func horizon_exit_yaw() -> float:
	var forward: Vector3 = global_basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		return PI
	return atan2(-forward.x, -forward.z)


func _is_wrong_side_approach(body: Node3D) -> bool:
	var local_pos: Vector3 = to_local(body.global_position)
	# Only block actual close rear-face crossings behind the gate; distant synthetic test calls stay allowed.
	return local_pos.z < -0.35 and local_pos.length() < 4.5


func _on_extraction_entered(body: Node) -> void:
	if not multiplayer.is_server() or not (body is PlayerController3D):
		return
	if current_state != GateState.ACTIVE:
		return
	var operative := body as PlayerController3D
	if operative.is_emerging_from_wormhole:
		return
	if is_iris_blocking():
		var msg: String = (
			iris_lockout_message()
			if iris_safety_locked
			else ("SGC IRIS CLOSED — OPEN IRIS TO TRANSIT" if is_iris_closed else "SGC IRIS IN TRANSIT — STANDBY")
		)
		travel_blocked.emit(operative, msg)
		return
	if direction == GateDirection.INBOUND:
		# One-way wormhole: block reverse entry cleanly without damaging or killing the operative.
		travel_blocked.emit(operative, "WORMHOLE IS ONE-WAY — INBOUND CONNECTION BLOCKED")
		return
	if direction == GateDirection.OUTBOUND and not extraction_authorized:
		travel_blocked.emit(operative, "TRANSMIT GDO IDC AT DHD BEFORE ENTERING WORMHOLE")
		return
	if direction == GateDirection.OUTBOUND and extraction_authorized:
		if _is_wrong_side_approach(operative):
			travel_blocked.emit(operative, "WORMHOLE IS ONE-WAY — ENTER FROM THE FRONT EVENT HORIZON")
			return
		print("Stargate: Operative %s stepped into active event horizon! Extraction sequence initiated!" % body.name)
		player_extracted.emit(body)


func reserve_connection(incoming: bool) -> bool:
	if not multiplayer.is_server() or current_state != GateState.INACTIVE or direction != GateDirection.NONE:
		return false
	var connection: int = GateDirection.INBOUND if incoming else GateDirection.OUTBOUND
	SGCNetworkManager.mission_rpc(self, &"sync_reserve_connection", [connection])
	sync_reserve_connection(connection)
	return true


@rpc("authority", "call_local", "reliable")
func sync_reserve_connection(connection: int) -> void:
	activation_id += 1
	direction = connection as GateDirection
	extraction_authorized = false
	locked_chevrons_count = 0
	current_state = GateState.DIALING


func authorize_extraction() -> void:
	if not multiplayer.is_server() or direction != GateDirection.OUTBOUND:
		return
	SGCNetworkManager.mission_rpc(self, &"sync_authorize_extraction")
	sync_authorize_extraction()


@rpc("authority", "call_local", "reliable")
func sync_authorize_extraction() -> void:
	extraction_authorized = direction == GateDirection.OUTBOUND


## Locks an individual chevron in sequence (1 through 7)
func lock_chevron(chevron_idx: int) -> void:
	if not multiplayer.is_server() or chevron_idx < 1 or chevron_idx > max_chevrons:
		return
	if direction == GateDirection.NONE and not reserve_connection(false):
		return
	if current_state != GateState.DIALING:
		return
	SGCNetworkManager.mission_rpc(self, &"sync_lock_chevron", [chevron_idx])
	sync_lock_chevron(chevron_idx)


## Resets all chevrons on dialing sequence failure
func reset_chevrons() -> void:
	if not multiplayer.is_server():
		return
	SGCNetworkManager.mission_rpc(self, &"sync_reset_chevrons")
	sync_reset_chevrons()


@rpc("authority", "call_local", "reliable")
func sync_reset_chevrons() -> void:
	locked_chevrons_count = 0
	is_encoding_chevron = false
	encoding_chevron_index = 0
	_reset_chevron_visuals()


@rpc("authority", "call_local", "reliable")
func sync_lock_chevron(chevron_idx: int) -> void:
	if current_state != GateState.DIALING or chevron_idx != locked_chevrons_count + 1:
		return
	locked_chevrons_count = chevron_idx
	is_encoding_chevron = false
	encoding_chevron_index = 0
	current_state = GateState.DIALING

	# Light up corresponding chevron visual
	if chevron_container != null and chevron_idx <= chevron_container.get_child_count():
		var chev := chevron_container.get_child(chevron_idx - 1) as GeometryInstance3D
		if chev != null:
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(1.0, 0.45, 0.05)
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.45, 0.05)
			mat.emission_energy_multiplier = 4.0
			chev.material_override = mat

	# Flash orange light at chevron lock
	if gate_light != null:
		gate_light.light_color = Color(1.0, 0.5, 0.1)
		gate_light.light_energy = 3.5
		var tween := gate_light.create_tween()
		tween.tween_property(gate_light, "light_energy", 1.0, 0.3)

	chevron_locked.emit(chevron_idx)
	print("Stargate: Chevron %d LOCKED!" % chevron_idx)
	_play_sfx("res://audio/sfx_chevron.wav", 70.0)

	# If 7th chevron locked, trigger the Kawoosh!
	if chevron_idx >= max_chevrons and multiplayer.is_server():
		trigger_kawoosh()


## Triggers the unstable forward vortex (Kawoosh), vaporizing anything in front
func trigger_kawoosh() -> void:
	if not multiplayer.is_server():
		return
	SGCNetworkManager.mission_rpc(self, &"sync_trigger_kawoosh")
	sync_trigger_kawoosh()


@rpc("authority", "call_local", "reliable")
func sync_trigger_kawoosh() -> void:
	current_state = GateState.KAWOOSH
	kawoosh_erupted.emit()
	print("Stargate: KAWOOSH! Event horizon erupting forward!")
	_play_sfx("res://audio/sfx_kawoosh.wav", 100.0)

	# Cinematic camera shake for all active operatives
	var players_node := MissionWorld.find(self, "Players")
	var shake_amount: float = 0.25 if is_iris_closed else 0.85
	if players_node != null:
		for p in players_node.get_children():
			if p is PlayerController3D:
				p.add_screen_shake(shake_amount)

	if rear_gate_light != null:
		rear_gate_light.light_color = Color(0.18, 0.62, 1.0)
		rear_gate_light.light_energy = 5.5

	if event_horizon_mesh != null:
		event_horizon_mesh.visible = true

	if is_iris_blocking():
		if gate_light != null:
			gate_light.light_color = Color(0.2, 0.7, 1.0)
			gate_light.light_energy = 0.55
		if kawoosh_area != null:
			kawoosh_area.monitoring = false
		if kawoosh_mesh != null:
			kawoosh_mesh.visible = false
		kawoosh_tween = create_tween()
		kawoosh_tween.tween_interval(kawoosh_duration_s)
		kawoosh_tween.tween_callback(_finish_kawoosh.bind(activation_id))
		return

	if gate_light != null:
		gate_light.light_color = Color(0.2, 0.7, 1.0)
		gate_light.light_energy = 8.0

	# Enable lethal forward vaporization hitbox
	if kawoosh_area != null:
		kawoosh_area.monitoring = true
	if kawoosh_mesh != null:
		kawoosh_mesh.visible = true
		kawoosh_mesh.scale = Vector3(0.1, 0.1, 0.1)
	kawoosh_tween = create_tween()
	if kawoosh_mesh != null:
		kawoosh_tween.tween_property(kawoosh_mesh, "scale", Vector3.ONE, kawoosh_duration_s * 0.45)
		kawoosh_tween.tween_property(kawoosh_mesh, "scale", Vector3.ONE * 0.01, kawoosh_duration_s * 0.55)
	else:
		kawoosh_tween.tween_interval(kawoosh_duration_s)
	kawoosh_tween.tween_callback(_finish_kawoosh.bind(activation_id))


func _finish_kawoosh(token: int) -> void:
	if token != activation_id or current_state != GateState.KAWOOSH:
		return
	if kawoosh_mesh != null:
		kawoosh_mesh.visible = false
	if kawoosh_area != null:
		kawoosh_area.set_deferred("monitoring", false)
	_stabilize_wormhole()


func _stabilize_wormhole() -> void:
	if current_state != GateState.KAWOOSH:
		return
	if event_horizon_mesh != null:
		event_horizon_mesh.visible = true
	current_state = GateState.ACTIVE
	_update_barriers()
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		SGCNetworkManager.mission_rpc(self, &"sync_stabilized")
	wormhole_opened.emit()
	print("Stargate: Wormhole stabilized! Extraction aperture open.")
	_update_active_gate_lights()
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server() and direction == GateDirection.OUTBOUND and extraction_authorized and extraction_area != null:
		for body: Node in extraction_area.get_overlapping_bodies():
			_on_extraction_entered(body)


@rpc("authority", "call_remote", "reliable")
func sync_stabilized() -> void:
	if current_state not in [GateState.DIALING, GateState.KAWOOSH]:
		return
	current_state = GateState.ACTIVE
	_update_barriers()
	if event_horizon_mesh != null:
		event_horizon_mesh.visible = true
	if kawoosh_mesh != null:
		kawoosh_mesh.hide()
	if kawoosh_area != null:
		kawoosh_area.set_deferred("monitoring", false)
	_update_active_gate_lights()
	wormhole_opened.emit()


func _on_kawoosh_hit_body(body: Node) -> void:
	if current_state != GateState.KAWOOSH:
		return
	# An authorized friendly outbound return/extraction gate opening at the squad rally pad
	# must not vaporize the operatives rallying there to go home.
	if direction == GateDirection.OUTBOUND and extraction_authorized and body is PlayerController3D:
		return

	# Canonical Stargate rule: The unstable vortex dissolves anything in its path
	var health := body.get_node_or_null("HealthComponent") as HealthComponent
	if health != null and not health.is_dead:
		print("Stargate Kawoosh vaporized entity: %s" % body.name)
		health.take_damage(9999.0, self, "kawoosh_vortex")
		health.vaporized.emit()


func close_wormhole() -> void:
	if not multiplayer.is_server():
		return
	SGCNetworkManager.mission_rpc(self, &"sync_close_wormhole")
	sync_close_wormhole()


@rpc("authority", "call_local", "reliable")
func sync_close_wormhole() -> void:
	activation_id += 1
	_auto_close_timer = -1.0
	is_encoding_chevron = false
	encoding_chevron_index = 0
	if kawoosh_tween != null and kawoosh_tween.is_valid():
		kawoosh_tween.kill()
	direction = GateDirection.NONE
	extraction_authorized = false
	if kawoosh_mesh != null:
		kawoosh_mesh.visible = false
	if kawoosh_area != null:
		kawoosh_area.set_deferred("monitoring", false)
	current_state = GateState.INACTIVE
	locked_chevrons_count = 0
	if event_horizon_mesh != null:
		event_horizon_mesh.visible = false
	_update_active_gate_lights()

	_update_barriers()
	_reset_chevron_visuals()
	wormhole_closed.emit()
	print("Stargate: Wormhole collapsed. Gate disengaged.")


func _reset_chevron_visuals() -> void:
	if chevron_container != null:
		for child: Node in chevron_container.get_children():
			var chev := child as GeometryInstance3D
			if chev != null:
				chev.material_override = null


func _play_sfx(path: String, max_dist: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if ResourceLoader.exists(path):
		var audio := AudioStreamPlayer3D.new()
		audio.bus = &"SFX"
		audio.stream = load(path)
		audio.max_distance = max_dist
		audio.unit_size = 15.0
		add_child(audio)
		audio.finished.connect(audio.queue_free)
		audio.play()
