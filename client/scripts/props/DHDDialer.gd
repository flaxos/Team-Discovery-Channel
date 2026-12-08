class_name DHDDialer
extends Node3D
## SGC Dialing Computer & DHD Pedestal.
## Handles Helldivers-style 7-Chevron directional glyph combos under fire,
## Tech Specialist perks, GDO Iris authorization, and Stargate network dispatch.

signal dialing_engaged(player: Node)
signal chevron_advanced(current_index: int, total_chevrons: int)
signal phase_changed(new_phase: DialPhase)
signal gdo_beat_advanced(current_beat: int, total_beats: int)
signal glyph_error()
signal gdo_verified()
signal sequence_completed()
signal dialing_cancelled()

const TOTAL_CHEVRONS: int = 7
const GDO_CODE_LENGTH: int = 4
const EARTH_CHEVRON_SEQUENCE: Array[String] = ["UP", "RIGHT", "DOWN", "LEFT", "UP", "LEFT", "UP"]

enum DialPhase { INACTIVE, CHEVRONS, GDO_AUTH, COMPLETE }

## Offworld DHDs require a 4-beat GDO Iris IDC transmission after dialing Earth's 7-chevron address.
## SGC's outbound dialing computer sets this to false so squads leave base without entering an IDC.
@export var require_gdo_auth: bool = true

var current_phase: DialPhase = DialPhase.INACTIVE
var active_dialer: PlayerController3D = null
var current_chevron_index: int = 0
var gdo_index: int = 0

var chevron_sequence: Array[String] = []
var gdo_sequence: Array[String] = []

@export var stargate_path: NodePath = NodePath("../Stargate")
var target_stargate: StargateRing = null
var denial_reason: String = ""
var gdo_error_count: int = 0
var last_error_message: String = ""
signal dialing_denied(reason: String)

@onready var interact_area: Area3D = $InteractArea if has_node("InteractArea") else null
@onready var console_light: OmniLight3D = $ConsoleLight if has_node("ConsoleLight") else null
var _prompt_label: Label3D = null
var _last_prompt_text: String = ""
var _last_prompt_color: Color = Color.WHITE


func is_offworld_dhd() -> bool:
	return require_gdo_auth


func _ready() -> void:
	if has_node(stargate_path):
		target_stargate = get_node(stargate_path) as StargateRing
	if target_stargate == null:
		target_stargate = MissionWorld.find(self, "Stargate") as StargateRing
	if target_stargate != null and not target_stargate.wormhole_closed.is_connected(_on_stargate_closed):
		target_stargate.wormhole_closed.connect(_on_stargate_closed)
	if target_stargate != null and not target_stargate.wormhole_opened.is_connected(_refresh_prompt):
		target_stargate.wormhole_opened.connect(_refresh_prompt)

	if interact_area != null:
		interact_area.body_entered.connect(_on_body_entered)
		interact_area.body_exited.connect(_on_body_exited)

	if require_gdo_auth and _prompt_label == null:
		_prompt_label = Label3D.new()
		_prompt_label.name = "DHDPromptLabel"
		_prompt_label.position = Vector3(0.0, 1.55, 0.0)
		_prompt_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_prompt_label.font_size = 18
		_prompt_label.outline_size = 4
		_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_prompt_label.width = 520.0
		add_child(_prompt_label)
		phase_changed.connect(func(_phase: DialPhase) -> void: _refresh_prompt())
		chevron_advanced.connect(func(_cur: int, _total: int) -> void: _refresh_prompt())
		gdo_beat_advanced.connect(func(_cur: int, _total: int) -> void: _refresh_prompt())
		dialing_cancelled.connect(_refresh_prompt)
		_refresh_prompt()


func _on_stargate_closed() -> void:
	if current_phase in [DialPhase.COMPLETE, DialPhase.GDO_AUTH]:
		current_phase = DialPhase.INACTIVE
		current_chevron_index = 0
		gdo_index = 0
		last_error_message = ""
		active_dialer = null
		phase_changed.emit(current_phase)
	_refresh_prompt()


func _process(_delta: float) -> void:
	if _prompt_label != null:
		_refresh_prompt()


func _refresh_prompt() -> void:
	if _prompt_label == null:
		return
	var local_dialing: bool = (
		active_dialer != null
		and active_dialer.is_local_authority
		and current_phase in [DialPhase.CHEVRONS, DialPhase.GDO_AUTH]
	)
	_prompt_label.visible = not local_dialing
	if local_dialing:
		return
	var next_text: String = ""
	var next_color: Color = Color(0.85, 0.92, 1.0)
	var gate_open_home: bool = (
		target_stargate != null
		and target_stargate.direction == StargateRing.GateDirection.OUTBOUND
		and target_stargate.extraction_authorized
		and target_stargate.current_state in [StargateRing.GateState.KAWOOSH, StargateRing.GateState.ACTIVE]
	)
	if not last_error_message.is_empty() and current_phase in [DialPhase.CHEVRONS, DialPhase.GDO_AUTH]:
		next_text = (
			"GDO IDC MISMATCH — RESET (0/4)\nRE-ENTER 4-BEAT IDC (CHEVRONS LOCKED)"
			if current_phase == DialPhase.GDO_AUTH
			else "CHEVRON MISMATCH — RESET (0/7)\nRE-ENTER SEQUENCE"
		)
		next_color = Color(1.0, 0.42, 0.25)
	elif current_phase == DialPhase.CHEVRONS:
		next_text = "DIALING EARTH %d/%d — WASD/ARROWS ([E] CANCEL)" % [current_chevron_index, TOTAL_CHEVRONS]
		next_color = Color(0.35, 0.92, 1.0)
	elif current_phase == DialPhase.GDO_AUTH:
		next_text = "TRANSMIT GDO IDC %d/%d — WASD/ARROWS ([E] CANCEL)" % [gdo_index, GDO_CODE_LENGTH]
		next_color = Color(1.0, 0.82, 0.25)
	elif current_phase == DialPhase.COMPLETE or gate_open_home:
		next_text = "EARTH WORMHOLE OPEN — STEP THROUGH"
		next_color = Color(0.28, 0.95, 0.45)
	else:
		var world: Node = MissionWorld.of(self)
		var objectives: Variant = world.get(&"objectives") if world != null else null
		if objectives != null and not bool(objectives.call(&"is_complete")):
			next_text = "COMPLETE OBJECTIVES TO DIAL EARTH"
			next_color = Color(1.0, 0.68, 0.25)
		else:
			var bindings: Node = get_node_or_null("/root/KeybindingManager")
			var base_prompt := "[E] DIAL EARTH (DHD)"
			next_text = str(bindings.call(&"format_prompt", base_prompt)) if bindings != null else base_prompt
			next_color = Color(0.35, 0.95, 0.65)
	if next_text != _last_prompt_text:
		_last_prompt_text = next_text
		_prompt_label.text = next_text
	if not next_color.is_equal_approx(_last_prompt_color):
		_last_prompt_color = next_color
		_prompt_label.modulate = next_color


func _physics_process(_delta: float) -> void:
	if not multiplayer.is_server() or current_phase not in [DialPhase.CHEVRONS, DialPhase.GDO_AUTH]:
		return
	if not is_instance_valid(active_dialer) or not active_dialer.is_inside_tree():
		_cancel_authoritative()
		return
	var health: HealthComponent = active_dialer.health_component
	if (health != null and (health.is_dead or health.is_downed or health.is_stunned)) or active_dialer.global_position.distance_to(global_position) > 5.0:
		_cancel_authoritative()


func _generate_sequences() -> void:
	var glyphs: Array[String] = ["UP", "DOWN", "LEFT", "RIGHT"]
	chevron_sequence.clear()
	gdo_sequence.clear()

	if require_gdo_auth:
		chevron_sequence = EARTH_CHEVRON_SEQUENCE.duplicate()
		for _i: int in range(GDO_CODE_LENGTH):
			gdo_sequence.append(glyphs[randi() % glyphs.size()])
		return

	var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
	var stage_chevrons: Array = []
	if campaign_mgr != null and campaign_mgr.get("is_campaign_active"):
		stage_chevrons = campaign_mgr.call(&"get_current_chevron_sequence")

	if stage_chevrons.size() == TOTAL_CHEVRONS:
		for g: Variant in stage_chevrons:
			chevron_sequence.append(str(g))
	else:
		for _i: int in range(TOTAL_CHEVRONS):
			chevron_sequence.append(glyphs[randi() % glyphs.size()])


func _wave_manager() -> Node:
	var gate: StargateRing = target_stargate
	return gate.get_parent().get_node_or_null("WaveManager") if gate != null else null


func _world_root() -> Node:
	var world: Node = MissionWorld.of(self)
	if world != null:
		return world
	return target_stargate.get_parent() if target_stargate != null else self


func start_dialing(player: PlayerController3D) -> void:
	if player == null:
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_start_dialing.rpc_id(1, _player_path(player))
	else:
		request_start_dialing(_player_path(player))


func _player_path(player: PlayerController3D) -> NodePath:
	return _world_root().get_path_to(player)


func _player_node(path: NodePath) -> PlayerController3D:
	return _world_root().get_node_or_null(path) as PlayerController3D


func _request_player(path: NodePath) -> PlayerController3D:
	var player: PlayerController3D = _player_node(path)
	var sender: int = multiplayer.get_remote_sender_id()
	if player == null or (sender != 0 and player.get_multiplayer_authority() != sender):
		return null
	return player


func _send_denial(reason: String) -> void:
	denial_reason = reason
	SGCNetworkManager.mission_rpc(self, &"sync_denial", [denial_reason])
	sync_denial(denial_reason)


@rpc("any_peer", "call_local", "reliable")
func request_start_dialing(player_path: NodePath) -> void:
	if not multiplayer.is_server():
		return
	if current_phase == DialPhase.COMPLETE:
		_send_denial("STARGATE OPEN FOR HOME — STEP THROUGH EVENT HORIZON")
		return
	if current_phase != DialPhase.INACTIVE:
		return
	var player: PlayerController3D = _request_player(player_path)
	if player == null:
		return
	var world: Node = MissionWorld.of(self)
	if world != null and world.get(&"mission_result") is int and int(world.get(&"mission_result")) >= 0:
		_send_denial("MISSION ENDED")
		return
	if not require_gdo_auth and world != null and world.get(&"session") != null:
		var sess: Variant = world.get(&"session")
		if sess != null and sess.has_method(&"is_sgc_expedition_enabled") and bool(sess.call(&"is_sgc_expedition_enabled")):
			if int(sess.get(&"expedition_phase")) >= 3:
				_trigger_error_feedback()
				_send_denial("EXPEDITION RETURNED — REPORT TO LEVEL 27 BRIEFING TERMINAL FOR DEBRIEF")
				return
			if not bool(sess.call(&"are_orders_authorized")):
				_trigger_error_feedback()
				_send_denial("ORDERS NOT AUTHORIZED — AUTHORIZE EXPEDITION AT LEVEL 27 BRIEFING TERMINAL FIRST")
				return
	if (
		target_stargate != null
		and target_stargate.direction == StargateRing.GateDirection.OUTBOUND
		and target_stargate.extraction_authorized
		and target_stargate.current_state in [StargateRing.GateState.KAWOOSH, StargateRing.GateState.ACTIVE]
	):
		_send_denial("STARGATE ALREADY ACTIVE — STEP THROUGH EVENT HORIZON")
		return
	var objectives: Variant = world.get(&"objectives") if world != null else null
	if objectives != null and not bool(objectives.call(&"is_complete")):
		_send_denial("COMPLETE OBJECTIVES BEFORE DIALING HOME")
		return
	var manager: Node = _wave_manager()
	if manager != null and not manager.request_outbound():
		_send_denial(manager.dialing_block_reason())
		return
	if manager == null and target_stargate != null:
		if target_stargate.current_state == StargateRing.GateState.ACTIVE and target_stargate.direction == StargateRing.GateDirection.INBOUND:
			target_stargate.close_wormhole()
		if not target_stargate.reserve_connection(false):
			if objectives != null and bool(objectives.call(&"is_complete")) and target_stargate.direction == StargateRing.GateDirection.OUTBOUND and target_stargate.extraction_authorized:
				_send_denial("STARGATE OPEN FOR HOME — STEP THROUGH EVENT HORIZON")
			else:
				_send_denial("GATE BUSY")
			return
	active_dialer = player
	_generate_sequences()
	current_phase = DialPhase.CHEVRONS
	current_chevron_index = 0
	gdo_index = 0
	gdo_error_count = 0
	last_error_message = ""

	if console_light != null:
		console_light.light_energy = 3.0
		console_light.light_color = Color(1.0, 0.6, 0.1)

	dialing_engaged.emit(player)
	print("DHD: Operative %s engaged SGC Dialing Console!" % player.name)


	_broadcast_state()


@rpc("authority", "call_remote", "reliable")
func sync_denial(reason: String) -> void:
	denial_reason = reason
	dialing_denied.emit(reason)


@rpc("authority", "call_remote", "reliable")
func sync_glyph_error() -> void:
	_trigger_error_feedback()
	glyph_error.emit()


func _broadcast_glyph_error() -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server() and not multiplayer.get_peers().is_empty():
		sync_glyph_error.rpc()


func _home_stargate() -> StargateRing:
	var world: Node = MissionWorld.of(self)
	var session: Variant = world.get(&"session") if world != null else null
	if session == null or not session.has_method(&"home"):
		return null
	var home_world: Node = session.call(&"home") as Node
	if home_world == null:
		return null
	return home_world.get(&"stargate_mesh") as StargateRing


func _broadcast_state() -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		var path: NodePath = _player_path(active_dialer) if is_instance_valid(active_dialer) else NodePath()
		sync_dial_state.rpc(path, current_phase, current_chevron_index, gdo_index, chevron_sequence, gdo_sequence, gdo_error_count, last_error_message)


@rpc("authority", "call_remote", "reliable")
func sync_dial_state(player_path: NodePath, phase: int, chevron: int, beat: int, glyphs: Array[String], code: Array[String], err_count: int = 0, err_msg: String = "") -> void:
	var previous: DialPhase = current_phase
	active_dialer = _player_node(player_path) if not player_path.is_empty() else null
	current_phase = phase as DialPhase
	current_chevron_index = chevron
	gdo_index = beat
	chevron_sequence = glyphs
	gdo_sequence = code
	gdo_error_count = err_count
	last_error_message = err_msg
	if previous == DialPhase.INACTIVE and current_phase == DialPhase.CHEVRONS:
		dialing_engaged.emit(active_dialer)
	if current_phase == DialPhase.INACTIVE:
		dialing_cancelled.emit()
	phase_changed.emit(current_phase)
	chevron_advanced.emit(chevron, TOTAL_CHEVRONS)
	gdo_beat_advanced.emit(beat, GDO_CODE_LENGTH)
	if current_phase == DialPhase.COMPLETE and previous != DialPhase.COMPLETE:
		if require_gdo_auth and previous == DialPhase.GDO_AUTH:
			gdo_verified.emit()
		sequence_completed.emit()


func input_glyph(direction: String) -> bool:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_input_glyph.rpc_id(1, direction)
		return false
	var accepted: bool = _apply_glyph(direction)
	_broadcast_state()
	return accepted


@rpc("any_peer", "call_local", "reliable")
func request_input_glyph(direction: String) -> void:
	if not multiplayer.is_server() or not is_instance_valid(active_dialer):
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender != 0 and active_dialer.get_multiplayer_authority() != sender:
		return
	_apply_glyph(direction)
	_broadcast_state()


func _apply_glyph(direction: String) -> bool:
	if current_phase == DialPhase.CHEVRONS:
		var expected := chevron_sequence[current_chevron_index]
		if direction == expected:
			last_error_message = ""
			current_chevron_index += 1
			print("DHD: Glyph '%s' accepted. Chevron %d locked." % [direction, current_chevron_index])

			# Inform target Stargate
			if target_stargate != null:
				target_stargate.lock_chevron(current_chevron_index)

			chevron_advanced.emit(current_chevron_index, TOTAL_CHEVRONS)

			if current_chevron_index >= TOTAL_CHEVRONS:
				if require_gdo_auth:
					current_phase = DialPhase.GDO_AUTH
					phase_changed.emit(current_phase)
					print("DHD: 7 Chevrons locked! Awaiting 4-beat GDO Iris IDC code...")
				else:
					_complete_dial_sequence()

			return true
		else:
			print("DHD: Incorrect glyph '%s' (expected '%s')! SEQUENCE RESET!" % [direction, expected])
			current_chevron_index = 0
			last_error_message = "CHEVRON MISMATCH — DIALING RESET (0/7) · RE-ENTER SEQUENCE"
			if target_stargate != null:
				target_stargate.reset_chevrons()
			_refresh_prompt()
			_trigger_error_feedback()
			_broadcast_glyph_error()
			glyph_error.emit()
			chevron_advanced.emit(0, TOTAL_CHEVRONS)
			return false

	elif current_phase == DialPhase.GDO_AUTH:
		var expected_gdo := gdo_sequence[gdo_index]
		if direction == expected_gdo:
			last_error_message = ""
			gdo_index += 1
			print("DHD: GDO Beat %d/%d accepted." % [gdo_index, GDO_CODE_LENGTH])
			_play_sfx("res://audio/sfx_gdo_beep.wav", 25.0)
			gdo_beat_advanced.emit(gdo_index, GDO_CODE_LENGTH)

			if gdo_index >= GDO_CODE_LENGTH:
				var home_gate: StargateRing = _home_stargate()
				if home_gate != null and not home_gate.can_remote_gdo_open_iris():
					var lockout_msg: String = home_gate.iris_lockout_message()
					print("DHD: GDO IDC received but %s" % lockout_msg)
					gdo_index = 0
					gdo_error_count += 1
					last_error_message = lockout_msg
					_refresh_prompt()
					_trigger_error_feedback()
					_broadcast_glyph_error()
					glyph_error.emit()
					gdo_beat_advanced.emit(0, GDO_CODE_LENGTH)
					_send_denial(lockout_msg)
					return false
				gdo_verified.emit()
				_complete_dial_sequence()
			return true
		else:
			print("DHD: GDO code mismatch! (expected '%s')! RESETTING GDO CODE!" % expected_gdo)
			gdo_index = 0
			gdo_error_count += 1
			last_error_message = "GDO IDC MISMATCH — CODE RESET (0/4) · RE-ENTER 4-BEAT IDC (CHEVRONS STILL LOCKED)"
			_refresh_prompt()
			_trigger_error_feedback()
			_broadcast_glyph_error()
			glyph_error.emit()
			gdo_beat_advanced.emit(0, GDO_CODE_LENGTH)
			return false

	return false


func _complete_dial_sequence() -> void:
	if require_gdo_auth and (not multiplayer.has_multiplayer_peer() or multiplayer.is_server()):
		var home_gate: StargateRing = _home_stargate()
		if home_gate != null:
			if not home_gate.can_remote_gdo_open_iris():
				var lockout_msg: String = home_gate.iris_lockout_message()
				gdo_index = 0
				_trigger_error_feedback()
				_broadcast_glyph_error()
				glyph_error.emit()
				gdo_beat_advanced.emit(0, GDO_CODE_LENGTH)
				_send_denial(lockout_msg)
				return
			if home_gate.is_iris_closed:
				home_gate.set_iris_closed(false)
	if target_stargate != null:
		target_stargate.authorize_extraction()
	current_phase = DialPhase.COMPLETE
	last_error_message = ""
	active_dialer = null
	if console_light != null:
		console_light.light_color = Color(0.1, 0.85, 0.4)
	phase_changed.emit(current_phase)
	sequence_completed.emit()
	if require_gdo_auth:
		print("DHD: SGC IRIS OPENED! WORMHOLE STABILIZED FOR EXTRACTION!")
		_play_sfx("res://audio/sfx_iris_open.wav", 40.0)
	else:
		print("DHD: 7 Chevrons locked! Outbound wormhole stabilized for deployment!")
		_play_sfx("res://audio/sfx_gdo_beep.wav", 40.0)


func _play_sfx(path: String, max_dist: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if ResourceLoader.exists(path):
		var audio := AudioStreamPlayer3D.new()
		audio.bus = &"SFX"
		audio.stream = load(path)
		audio.max_distance = max_dist
		audio.unit_size = 10.0
		add_child(audio)
		audio.finished.connect(audio.queue_free)
		audio.play()


func _trigger_error_feedback() -> void:
	if console_light != null:
		console_light.light_color = Color(1.0, 0.1, 0.1)
		console_light.light_energy = 4.0
		var tween := console_light.create_tween()
		tween.tween_property(console_light, "light_color", Color(1.0, 0.6, 0.1), 0.35)

	if DisplayServer.get_name() != "headless" and ResourceLoader.exists("res://audio/sfx_error_buzz.wav"):
		var audio := AudioStreamPlayer3D.new()
		audio.bus = &"SFX"
		audio.stream = load("res://audio/sfx_error_buzz.wav")
		audio.max_distance = 35.0
		audio.unit_size = 10.0
		add_child(audio)
		audio.finished.connect(audio.queue_free)
		audio.play()


func cancel_dialing() -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_cancel_dialing.rpc_id(1)
		return
	_cancel_authoritative()


@rpc("any_peer", "call_local", "reliable")
func request_cancel_dialing() -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender != 0 and (active_dialer == null or active_dialer.get_multiplayer_authority() != sender):
		return
	_cancel_authoritative()


func _cancel_authoritative() -> void:
	if current_phase == DialPhase.COMPLETE:
		return
	if target_stargate != null and target_stargate.direction == StargateRing.GateDirection.OUTBOUND:
		target_stargate.close_wormhole()
	var manager: Node = _wave_manager()
	if manager != null:
		manager.release_outbound()
	current_phase = DialPhase.INACTIVE
	current_chevron_index = 0
	gdo_index = 0
	last_error_message = ""
	active_dialer = null
	if console_light != null:
		console_light.light_energy = 0.5
		console_light.light_color = Color(0.7, 0.7, 0.7)
	dialing_cancelled.emit()
	_broadcast_state()


func _on_body_entered(body: Node) -> void:
	var player := body as PlayerController3D
	if player != null and player.is_local_authority:
		print("DHD: Operative in range. Press [E] to dial Stargate.")


func _on_body_exited(body: Node) -> void:
	if body == active_dialer:
		cancel_dialing()
