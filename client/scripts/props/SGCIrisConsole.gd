class_name SGCIrisConsole
extends CSGBox3D
## SGC Control Room Mezzanine Iris Control Console.
## Requires a 4-beat directional override code to open or close the Stargate Trinium Iris
## in non-defense modes (UAT, travel, campaign) with server-authoritative replicated state.

const SGCDialingConsoleScript = preload("res://scripts/props/SGCDialingConsole.gd")

signal auth_engaged(player: Node, target_closed: bool)
signal code_beat_advanced(current_beat: int, total_beats: int)
signal code_error()
signal auth_completed(closed: bool)
signal auth_cancelled()

const IRIS_CODE_LENGTH: int = 4

enum IrisAuthPhase { IDLE, ENTERING_CODE }

@export var gate_path: NodePath = NodePath("../../../Stargate")
@export var dialing_console_path: NodePath = NodePath("../SGCDialingConsole")

var target_stargate: StargateRing = null
var dialing_console: SGCDialingConsoleScript = null
var prompt_label: Label3D = null
var indicator_light: OmniLight3D = null
var status_bezel_mat: StandardMaterial3D = null
var current_phase: IrisAuthPhase = IrisAuthPhase.IDLE
var active_operator: PlayerController3D = null
var pending_target_closed: bool = true
var code_sequence: Array[String] = []
var code_index: int = 0
var _last_closed: bool = false
var _last_manual_allowed: bool = false
var _last_phase: IrisAuthPhase = IrisAuthPhase.IDLE
var _last_code_index: int = -1


func _ready() -> void:
	add_to_group(&"interactable")
	add_to_group(&"sgc_iris_console")
	target_stargate = get_node_or_null(gate_path) as StargateRing
	if target_stargate == null:
		target_stargate = MissionWorld.find(self, "Stargate") as StargateRing
	dialing_console = get_node_or_null(dialing_console_path) as SGCDialingConsoleScript
	if dialing_console == null:
		dialing_console = MissionWorld.find(self, "SGCDialingConsole") as SGCDialingConsoleScript

	var bezel := MeshInstance3D.new()
	bezel.name = "IrisStatusBezel"
	bezel.position = Vector3(0.0, 0.54, 0.08)
	var bezel_mesh := BoxMesh.new()
	bezel_mesh.size = Vector3(1.15, 0.08, 0.36)
	status_bezel_mat = StandardMaterial3D.new()
	status_bezel_mat.albedo_color = Color(0.14, 0.20, 0.24, 1.0)
	status_bezel_mat.roughness = 0.38
	status_bezel_mat.metallic = 0.45
	status_bezel_mat.emission_enabled = true
	status_bezel_mat.emission = Color(0.2, 0.85, 0.45, 1.0)
	status_bezel_mat.emission_energy_multiplier = 0.75
	bezel_mesh.material = status_bezel_mat
	bezel.mesh = bezel_mesh
	add_child(bezel)

	prompt_label = Label3D.new()
	prompt_label.name = "IrisPromptLabel"
	prompt_label.position = Vector3(0.0, 1.15, 0.0)
	prompt_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	prompt_label.font_size = 20
	prompt_label.outline_size = 4
	add_child(prompt_label)

	indicator_light = OmniLight3D.new()
	indicator_light.name = "IrisIndicatorLight"
	indicator_light.position = Vector3(0.0, 0.85, 0.0)
	indicator_light.omni_range = 3.5
	indicator_light.light_energy = 1.2
	add_child(indicator_light)

	if target_stargate != null and not target_stargate.iris_state_changed.is_connected(_on_iris_state_changed):
		target_stargate.iris_state_changed.connect(_on_iris_state_changed)
	_refresh_visuals()


func _process(_delta: float) -> void:
	var allowed: bool = can_operate_iris()
	var closed: bool = target_stargate != null and target_stargate.is_iris_closed
	if (
		allowed != _last_manual_allowed
		or closed != _last_closed
		or current_phase != _last_phase
		or code_index != _last_code_index
	):
		_refresh_visuals()


func _physics_process(_delta: float) -> void:
	if not multiplayer.is_server() or current_phase != IrisAuthPhase.ENTERING_CODE:
		return
	if not is_instance_valid(active_operator) or not can_operate_iris():
		_cancel_authoritative()
		return
	var health: HealthComponent = active_operator.health_component
	if (health != null and (health.is_dead or health.is_downed or health.is_stunned)) or active_operator.global_position.distance_to(global_position) > 4.5:
		_cancel_authoritative()


func can_operate_iris() -> bool:
	if target_stargate == null:
		return false
	if dialing_console != null:
		return dialing_console.can_toggle_manual_iris()
	var world: Node = MissionWorld.of(self)
	var manager: Node = world.get_node_or_null("WaveManager") if world != null else null
	return manager == null or not bool(manager.get(&"hostile_gate_activation_enabled"))


func _world_root() -> Node:
	var world: Node = MissionWorld.of(self)
	if world != null:
		return world
	return target_stargate.get_parent() if target_stargate != null else self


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


func interact(player: Node = null) -> bool:
	var operative := player as PlayerController3D
	if operative == null:
		return false
	if global_position.distance_to(operative.global_position) > 3.6:
		return false
	if not can_operate_iris():
		return false
	if current_phase == IrisAuthPhase.ENTERING_CODE:
		if active_operator == operative:
			cancel_iris_auth()
			return true
		return false
	start_iris_auth(operative)
	return true


func start_iris_auth(player: PlayerController3D) -> void:
	if player == null:
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_start_iris_auth.rpc_id(1, _player_path(player))
	else:
		request_start_iris_auth(_player_path(player))


@rpc("any_peer", "call_local", "reliable")
func request_start_iris_auth(player_path: NodePath) -> void:
	if not multiplayer.is_server() or current_phase != IrisAuthPhase.IDLE or not can_operate_iris():
		return
	var operative: PlayerController3D = _request_player(player_path)
	if operative == null or operative.global_position.distance_to(global_position) > 3.6:
		return
	active_operator = operative
	pending_target_closed = not target_stargate.is_iris_closed
	var glyphs: Array[String] = ["UP", "DOWN", "LEFT", "RIGHT"]
	code_sequence.clear()
	for _i: int in range(IRIS_CODE_LENGTH):
		code_sequence.append(glyphs[randi() % glyphs.size()])
	code_index = 0
	current_phase = IrisAuthPhase.ENTERING_CODE
	auth_engaged.emit(operative, pending_target_closed)
	_refresh_visuals()
	_broadcast_auth_state(false, false, false)


func input_code_glyph(direction: String) -> bool:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_input_code_glyph.rpc_id(1, direction)
		return false
	return _apply_code_glyph(direction)


@rpc("any_peer", "call_local", "reliable")
func request_input_code_glyph(direction: String) -> void:
	if not multiplayer.is_server() or current_phase != IrisAuthPhase.ENTERING_CODE or not is_instance_valid(active_operator):
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender != 0 and active_operator.get_multiplayer_authority() != sender:
		return
	_apply_code_glyph(direction)


func _apply_code_glyph(direction: String) -> bool:
	if current_phase != IrisAuthPhase.ENTERING_CODE or code_index >= code_sequence.size():
		return false
	if not can_operate_iris():
		_cancel_authoritative()
		return false
	var expected: String = code_sequence[code_index]
	if direction == expected:
		code_index += 1
		_play_sfx("res://audio/sfx_gdo_beep.wav", 25.0)
		code_beat_advanced.emit(code_index, IRIS_CODE_LENGTH)
		if code_index >= IRIS_CODE_LENGTH:
			var target_closed: bool = pending_target_closed
			target_stargate.set_iris_closed(target_closed)
			current_phase = IrisAuthPhase.IDLE
			active_operator = null
			code_index = 0
			auth_completed.emit(target_closed)
			_refresh_visuals()
			_broadcast_auth_state(false, true, false)
			return true
		_refresh_visuals()
		_broadcast_auth_state(false, false, false)
		return true
	code_index = 0
	_trigger_error_feedback()
	code_error.emit()
	code_beat_advanced.emit(0, IRIS_CODE_LENGTH)
	_refresh_visuals()
	_broadcast_auth_state(true, false, false)
	return false


func cancel_iris_auth() -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_cancel_iris_auth.rpc_id(1)
		return
	_cancel_authoritative()


@rpc("any_peer", "call_local", "reliable")
func request_cancel_iris_auth() -> void:
	if not multiplayer.is_server() or current_phase != IrisAuthPhase.ENTERING_CODE:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender != 0 and (active_operator == null or active_operator.get_multiplayer_authority() != sender):
		return
	_cancel_authoritative()


func _cancel_authoritative() -> void:
	if current_phase == IrisAuthPhase.IDLE and active_operator == null:
		return
	current_phase = IrisAuthPhase.IDLE
	active_operator = null
	code_index = 0
	auth_cancelled.emit()
	_refresh_visuals()
	_broadcast_auth_state(false, false, true)


func _broadcast_auth_state(was_error: bool, was_completed: bool, was_cancelled: bool) -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		var path: NodePath = _player_path(active_operator) if is_instance_valid(active_operator) else NodePath()
		sync_iris_auth_state.rpc(
			path,
			current_phase,
			code_index,
			pending_target_closed,
			code_sequence,
			was_error,
			was_completed,
			was_cancelled
		)


@rpc("authority", "call_remote", "reliable")
func sync_iris_auth_state(
	player_path: NodePath,
	phase: int,
	beat: int,
	target_closed: bool,
	sequence: Array[String],
	was_error: bool,
	was_completed: bool,
	was_cancelled: bool
) -> void:
	var previous: IrisAuthPhase = current_phase
	active_operator = _player_node(player_path) if not player_path.is_empty() else null
	current_phase = phase as IrisAuthPhase
	code_index = beat
	pending_target_closed = target_closed
	code_sequence = sequence
	if previous == IrisAuthPhase.IDLE and current_phase == IrisAuthPhase.ENTERING_CODE:
		auth_engaged.emit(active_operator, target_closed)
	if was_error:
		_trigger_error_feedback()
		code_error.emit()
	code_beat_advanced.emit(beat, IRIS_CODE_LENGTH)
	if was_completed:
		auth_completed.emit(target_closed)
	if was_cancelled or (previous == IrisAuthPhase.ENTERING_CODE and current_phase == IrisAuthPhase.IDLE and not was_completed):
		auth_cancelled.emit()
	_refresh_visuals()


func _trigger_error_feedback() -> void:
	if indicator_light != null:
		indicator_light.light_color = Color(1.0, 0.1, 0.1)
		indicator_light.light_energy = 3.2
	_play_sfx("res://audio/sfx_error_buzz.wav", 30.0)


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


func _on_iris_state_changed(_closed: bool) -> void:
	_refresh_visuals()


func _refresh_visuals() -> void:
	var allowed: bool = can_operate_iris()
	var closed: bool = target_stargate != null and target_stargate.is_iris_closed
	_last_manual_allowed = allowed
	_last_closed = closed
	_last_phase = current_phase
	_last_code_index = code_index
	if prompt_label != null:
		var bindings: Node = get_node_or_null("/root/KeybindingManager")
		if not allowed:
			prompt_label.text = "IRIS CONTROL: DEFENSE OVERRIDE LOCKED"
			prompt_label.modulate = Color(1.0, 0.45, 0.35)
		elif current_phase == IrisAuthPhase.ENTERING_CODE:
			var verb: String = "CLOSE" if pending_target_closed else "OPEN"
			prompt_label.text = "IRIS %s CODE %d/%d — WASD/ARROWS ([E] CANCEL)" % [verb, code_index, IRIS_CODE_LENGTH]
			prompt_label.modulate = Color(0.35, 0.92, 1.0)
		elif closed:
			var label := "[E] ENTER IRIS OPEN CODE (CLOSED)"
			prompt_label.text = bindings.format_prompt(label) if bindings != null else label
			prompt_label.modulate = Color(1.0, 0.72, 0.25)
		else:
			var label := "[E] ENTER IRIS CLOSE CODE (OPEN)"
			prompt_label.text = bindings.format_prompt(label) if bindings != null else label
			prompt_label.modulate = Color(0.35, 0.95, 0.55)
	var state_color := Color(0.2, 0.9, 0.45)
	if not allowed:
		state_color = Color(1.0, 0.25, 0.15)
	elif current_phase == IrisAuthPhase.ENTERING_CODE:
		state_color = Color(0.2, 0.85, 1.0)
	elif closed:
		state_color = Color(1.0, 0.55, 0.1)
	if indicator_light != null:
		indicator_light.light_color = state_color
		indicator_light.light_energy = 1.6 if current_phase == IrisAuthPhase.ENTERING_CODE else 1.2
	if status_bezel_mat != null:
		status_bezel_mat.emission = state_color
		status_bezel_mat.emission_energy_multiplier = 1.4 if current_phase == IrisAuthPhase.ENTERING_CODE else 0.75
