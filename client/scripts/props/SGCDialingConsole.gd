class_name SGCDialingConsole
extends DHDDialer
## Canonical SGC Sublevel 28 Gate Control & Dialing Supercomputer.
## Positioned in the Control Room Mezzanine overlooking the Gate Room.
## Operatives input 7-chevron sequences and GDO Iris codes here rather than an offworld DHD.
## Supports Goa'uld buffer encryption lockout, lab patch uploads, and Walter Harriman tannoy cues.

signal buffer_lockout_triggered()
signal buffer_restored()
signal patch_upload_progress(progress: float)
signal patch_upload_completed()
signal chevron_encoding_changed(encoding: bool, chevron_index: int, progress: float)

@export var is_buffer_corrupted: bool = false
@export var upload_time_required: float = 10.0
## Slower per-chevron engagement cadence as the SGC dialing computer sequences and locks each glyph.
@export var chevron_encode_duration_s: float = 1.25

var current_upload_time: float = 0.0
var is_uploading_patch: bool = false
var uploader_player: PlayerController3D = null
var is_encoding_chevron: bool = false
var encoding_chevron_index: int = 0
var encoding_elapsed_s: float = 0.0
var _abort_arm_until_msec: int = 0

@onready var status_readout := get_node_or_null("CRTScreenCenter/StatusReadout") as Label3D
@onready var status_light: OmniLight3D = get_node_or_null("StatusLight")


func _init() -> void:
	require_gdo_auth = false


func _ready() -> void:
	super._ready()
	dialing_engaged.connect(func(_player: Node) -> void: _update_screen_visuals())
	dialing_cancelled.connect(_update_screen_visuals)
	dialing_denied.connect(func(_reason: String) -> void: _update_screen_visuals())
	phase_changed.connect(func(_phase: DialPhase) -> void: _update_screen_visuals())
	chevron_advanced.connect(func(_locked: int, _total: int) -> void: _update_screen_visuals())
	gdo_beat_advanced.connect(func(_entered: int, _total: int) -> void: _update_screen_visuals())
	_update_screen_visuals()


func start_dialing(player: PlayerController3D) -> void:
	if multiplayer.is_server() and is_buffer_corrupted:
		_trigger_error_feedback()
		print("SGCDialingConsole: [ALERT] DIALING BUFFER CORRUPTED! Clean ROM patch required from Level 28 Lab!")
		buffer_lockout_triggered.emit()
		return

	super.start_dialing(player)


func set_buffer_corrupted(corrupted: bool) -> void:
	is_buffer_corrupted = corrupted
	if is_buffer_corrupted:
		if active_dialer != null:
			cancel_dialing()
		buffer_lockout_triggered.emit()
	else:
		buffer_restored.emit()
	_update_screen_visuals()


func start_patch_upload(player: PlayerController3D) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_patch_upload.rpc_id(1, _player_path(player))
		return
	_begin_patch_upload(player)


@rpc("any_peer", "call_local", "reliable")
func request_patch_upload(player_path: NodePath) -> void:
	if not multiplayer.is_server():
		return
	var player: PlayerController3D = _request_player(player_path)
	if player != null:
		_begin_patch_upload(player)


func _begin_patch_upload(player: PlayerController3D) -> void:
	if not is_buffer_corrupted or not player.is_carrying_patch_rom or is_uploading_patch:
		return
	uploader_player = player
	is_uploading_patch = true
	current_upload_time = 0.0
	print("SGCDialingConsole: Dialing patch upload initiated by %s (10.0s defense required)..." % player.name)
	_update_screen_visuals()
	_broadcast_upload()


func cancel_patch_upload() -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_cancel_upload.rpc_id(1)
		return
	_cancel_upload()


@rpc("any_peer", "call_local", "reliable")
func request_cancel_upload() -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender == 0 or (uploader_player != null and uploader_player.get_multiplayer_authority() == sender):
		_cancel_upload()


func _cancel_upload() -> void:
	if is_uploading_patch:
		print("SGCDialingConsole: Patch upload aborted!")
		is_uploading_patch = false
		current_upload_time = 0.0
		uploader_player = null
		_update_screen_visuals()
		_broadcast_upload()


func update_upload(delta: float) -> bool:
	if not multiplayer.is_server() or not is_uploading_patch:
		return false

	current_upload_time += delta
	var progress: float = clampf(current_upload_time / upload_time_required, 0.0, 1.0)
	patch_upload_progress.emit(progress)
	_broadcast_upload()

	if current_upload_time >= upload_time_required:
		complete_patch_upload()
		return true
	return false


func complete_patch_upload() -> void:
	if not multiplayer.is_server():
		return
	if is_instance_valid(uploader_player):
		uploader_player.is_carrying_patch_rom = false
	is_uploading_patch = false
	is_buffer_corrupted = false
	current_upload_time = 0.0
	uploader_player = null
	buffer_restored.emit()
	patch_upload_completed.emit()
	print("SGCDialingConsole: Dialing ROM patch applied! Goa'uld buffer lockout purged. System READY!")
	_play_sfx("res://audio/sfx_gdo_beep.wav", 30.0)
	_update_screen_visuals()
	_broadcast_upload()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if is_encoding_chevron:
		encoding_elapsed_s = minf(encoding_elapsed_s + delta, maxf(0.01, chevron_encode_duration_s))
		var encode_prog: float = clampf(encoding_elapsed_s / maxf(0.01, chevron_encode_duration_s), 0.0, 1.0)
		chevron_encoding_changed.emit(true, encoding_chevron_index, encode_prog)
		if multiplayer.is_server():
			if current_phase != DialPhase.CHEVRONS or not is_instance_valid(active_dialer):
				_clear_chevron_encoding()
			elif encoding_elapsed_s >= chevron_encode_duration_s:
				_complete_encoded_chevron()
	if not multiplayer.is_server() or not is_uploading_patch:
		return
	if not is_instance_valid(uploader_player):
		_cancel_upload()
		return
	var health: HealthComponent = uploader_player.health_component
	if health != null and (health.is_dead or health.is_downed or health.is_stunned):
		_cancel_upload()
		return
	if uploader_player.global_position.distance_to(global_position) > 4.5:
		_cancel_upload()
		return
	# Host controller drives its own channel; remote channels advance on the server.
	if not uploader_player.is_local_authority:
		update_upload(delta)


## Paced SGC dialing input used by live player controls: each chevron takes chevron_encode_duration_s
## to sequence and lock before accepting the next glyph.
func input_glyph_paced(direction: String) -> bool:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_input_glyph_paced.rpc_id(1, direction)
		return false
	var accepted: bool = _apply_glyph_paced(direction)
	_broadcast_state()
	return accepted


@rpc("any_peer", "call_local", "reliable")
func request_input_glyph_paced(direction: String) -> void:
	if not multiplayer.is_server() or not is_instance_valid(active_dialer):
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender != 0 and active_dialer.get_multiplayer_authority() != sender:
		return
	_apply_glyph_paced(direction)
	_broadcast_state()


func _apply_glyph_paced(direction: String) -> bool:
	if current_phase == DialPhase.CHEVRONS:
		if is_encoding_chevron:
			return false
		if current_chevron_index >= chevron_sequence.size():
			return false
		var expected := chevron_sequence[current_chevron_index]
		if direction == expected:
			if chevron_encode_duration_s <= 0.0:
				return _apply_glyph(direction)
			is_encoding_chevron = true
			encoding_chevron_index = current_chevron_index + 1
			encoding_elapsed_s = 0.0
			if target_stargate != null:
				target_stargate.begin_chevron_encode(encoding_chevron_index, chevron_encode_duration_s)
			_broadcast_chevron_encoding(true, encoding_chevron_index, 0.0)
			_update_screen_visuals()
			chevron_encoding_changed.emit(true, encoding_chevron_index, 0.0)
			print("SGCDialingConsole: Encoding Chevron %d/%d (%.2fs)..." % [encoding_chevron_index, TOTAL_CHEVRONS, chevron_encode_duration_s])
			return true
		_clear_chevron_encoding()
		return _apply_glyph(direction)
	return _apply_glyph(direction)


func _complete_encoded_chevron() -> void:
	var target_idx: int = encoding_chevron_index
	is_encoding_chevron = false
	encoding_chevron_index = 0
	encoding_elapsed_s = 0.0
	_broadcast_chevron_encoding(false, 0, 1.0)
	chevron_encoding_changed.emit(false, target_idx, 1.0)
	if current_phase != DialPhase.CHEVRONS or current_chevron_index >= chevron_sequence.size():
		_update_screen_visuals()
		return
	_apply_glyph(chevron_sequence[current_chevron_index])
	_broadcast_state()
	_update_screen_visuals()


func _clear_chevron_encoding() -> void:
	if not is_encoding_chevron:
		return
	is_encoding_chevron = false
	encoding_chevron_index = 0
	encoding_elapsed_s = 0.0
	_broadcast_chevron_encoding(false, 0, 0.0)
	chevron_encoding_changed.emit(false, 0, 0.0)
	_update_screen_visuals()


func _broadcast_chevron_encoding(encoding: bool, chevron_idx: int, elapsed: float) -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		sync_chevron_encode_state.rpc(encoding, chevron_idx, elapsed, chevron_encode_duration_s)


@rpc("authority", "call_remote", "reliable")
func sync_chevron_encode_state(encoding: bool, chevron_idx: int, elapsed: float, duration_s: float) -> void:
	is_encoding_chevron = encoding
	encoding_chevron_index = chevron_idx
	encoding_elapsed_s = elapsed
	if duration_s > 0.0:
		chevron_encode_duration_s = duration_s
	var prog: float = clampf(elapsed / maxf(0.01, chevron_encode_duration_s), 0.0, 1.0) if encoding else 0.0
	chevron_encoding_changed.emit(encoding, chevron_idx, prog)
	_update_screen_visuals()


func cancel_dialing() -> void:
	_clear_chevron_encoding()
	super.cancel_dialing()


## Server-side recovery for order revisions, gate closure, or interrupted dialers.
func release_stale_dial(reason: String = "") -> void:
	_clear_chevron_encoding()
	if current_phase in [DialPhase.CHEVRONS, DialPhase.GDO_AUTH]:
		_cancel_authoritative()
	elif target_stargate != null and target_stargate.current_state == StargateRing.GateState.DIALING:
		target_stargate.close_wormhole()
	if not reason.is_empty():
		_send_denial(reason)
	_update_screen_visuals()


## Non-defense SGC iris manual control (UAT, travel, campaign).
func can_toggle_manual_iris() -> bool:
	if target_stargate == null:
		return false
	var manager: Node = _wave_manager()
	return manager == null or not bool(manager.get(&"hostile_gate_activation_enabled"))


func request_toggle_iris(player: PlayerController3D) -> bool:
	if player == null or not can_toggle_manual_iris():
		return false
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		server_toggle_iris.rpc_id(1, _player_path(player))
		return true
	return _execute_toggle_iris(player)


@rpc("any_peer", "call_local", "reliable")
func server_toggle_iris(player_path: NodePath) -> void:
	if not multiplayer.is_server():
		return
	var player: PlayerController3D = _request_player(player_path)
	if player != null:
		_execute_toggle_iris(player)


func _execute_toggle_iris(player: PlayerController3D) -> bool:
	if not can_toggle_manual_iris() or target_stargate == null:
		return false
	if player.global_position.distance_to(global_position) > 6.5:
		return false
	var ok: bool = target_stargate.toggle_iris()
	_update_screen_visuals()
	return ok


func _broadcast_upload() -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		var path: NodePath = _player_path(uploader_player) if is_instance_valid(uploader_player) else NodePath()
		sync_upload.rpc(path, is_uploading_patch, current_upload_time, is_buffer_corrupted)


@rpc("authority", "call_remote", "reliable")
func sync_upload(player_path: NodePath, uploading: bool, elapsed: float, corrupted: bool) -> void:
	var was_corrupted: bool = is_buffer_corrupted
	uploader_player = _player_node(player_path) if not player_path.is_empty() else null
	is_uploading_patch = uploading
	current_upload_time = elapsed
	is_buffer_corrupted = corrupted
	patch_upload_progress.emit(clampf(elapsed / upload_time_required, 0.0, 1.0))
	if was_corrupted and not corrupted:
		buffer_restored.emit()
		patch_upload_completed.emit()
	_update_screen_visuals()


func _update_screen_visuals() -> void:
	if status_light == null:
		return

	var message := "GATE STANDBY"
	if is_buffer_corrupted:
		message = "BUFFER LOCKED"
		status_light.light_color = Color(1.0, 0.15, 0.1)
		status_light.light_energy = 3.5
	elif is_uploading_patch:
		message = "ROM UPLOAD"
		status_light.light_color = Color(0.2, 0.6, 1.0)
		status_light.light_energy = 4.0
	elif current_phase == DialPhase.CHEVRONS:
		if is_encoding_chevron:
			message = "ENCODING %d/%d" % [encoding_chevron_index, TOTAL_CHEVRONS]
			status_light.light_color = Color(1.0, 0.72, 0.15)
			status_light.light_energy = 3.6
		else:
			message = "CHEVRONS %d/%d" % [current_chevron_index, TOTAL_CHEVRONS]
			status_light.light_color = Color(1.0, 0.6, 0.1)
			status_light.light_energy = 3.0
	elif current_phase == DialPhase.GDO_AUTH:
		message = "GDO %d/%d" % [gdo_index, GDO_CODE_LENGTH]
		status_light.light_color = Color(0.2, 0.65, 1.0)
		status_light.light_energy = 1.2
	elif current_phase == DialPhase.COMPLETE:
		if Time.get_ticks_msec() <= _abort_arm_until_msec:
			message = "CONFIRM ABORT [E]"
			status_light.light_color = Color(1.0, 0.25, 0.15)
			status_light.light_energy = 3.2
		else:
			message = "OUTBOUND READY"
			status_light.light_color = Color(0.1, 0.9, 0.3)
			status_light.light_energy = 2.5
	else:
		var world: Node = MissionWorld.of(self)
		var sess: Variant = world.get(&"session") if world != null else null
		if sess != null and sess.has_method(&"is_sgc_expedition_enabled") and bool(sess.call(&"is_sgc_expedition_enabled")):
			if int(sess.get(&"expedition_phase")) >= 3:
				message = "DEBRIEF — LVL 27"
				status_light.light_color = Color(0.35, 1.0, 0.55)
				status_light.light_energy = 1.6
			elif not bool(sess.call(&"are_orders_authorized")):
				message = "ORDERS REQ — LVL 27"
				status_light.light_color = Color(1.0, 0.72, 0.2)
				status_light.light_energy = 1.8
			else:
				status_light.light_color = Color(0.3, 0.8, 0.4)
				status_light.light_energy = 1.2
		else:
			status_light.light_color = Color(0.3, 0.8, 0.4)
			status_light.light_energy = 1.2
	if status_readout != null:
		status_readout.text = message
		status_readout.modulate = status_light.light_color.lerp(Color.WHITE, 0.45)


## Requires two [E] presses within 3.5s so operatives leaving an open outbound wormhole do not abort accidentally.
func request_or_confirm_abort_mission(player: PlayerController3D) -> bool:
	if player == null or current_phase != DialPhase.COMPLETE:
		return false
	var now_ms: int = Time.get_ticks_msec()
	if now_ms > _abort_arm_until_msec:
		_abort_arm_until_msec = now_ms + 3500
		_update_screen_visuals()
		dialing_denied.emit("PRESS [E] AGAIN WITHIN 3.5s TO CONFIRM MISSION ABORT")
		return false
	_abort_arm_until_msec = 0
	request_abort_mission()
	return true


func request_abort_mission() -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		server_abort_mission.rpc_id(1)
		return
	_execute_abort()


@rpc("any_peer", "call_local", "reliable")
func server_abort_mission() -> void:
	if multiplayer.is_server():
		_execute_abort()


func _execute_abort() -> void:
	var world: Node = MissionWorld.of(self)
	if world != null:
		var sess: Variant = world.get("session")
		if sess != null and sess.has_method("abort_mission"):
			print("SGCDialingConsole: [ABORT] Mission aborted by SGC Control Mezzanine!")
			sess.call(&"abort_mission")
