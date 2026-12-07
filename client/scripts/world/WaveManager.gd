class_name WaveManager
extends Node
## SGC Foothold Defense Wave Coordinator.
## Manages 38-second wormhole incursions, sequential chevron locking, Kawoosh event horizons,
## Iris malfunctions, inter-gate recharge windows, tiered difficulty, and Hard Mode Lab ROM objectives.

const SGCDialingConsoleScript = preload("res://scripts/props/SGCDialingConsole.gd")
const IrisServoHousingScript = preload("res://scripts/props/IrisServoHousing.gd")

signal wave_started(wave_number: int, enemy_count: int)
signal wave_cleared(wave_number: int)
signal jaffa_count_changed(remaining: int, current_wave: int)
signal intermission_tick(seconds_left: int)
signal all_waves_defeated()
signal multi_sector_incursion_started(sectors: Array[String])
signal wormhole_timer_tick(seconds_left: float, total_duration: float)
signal wormhole_state_changed(is_open: bool, state_name: String)
signal chevron_sequence_started()
signal iris_malfunction_declared()
signal lab_patch_objective_started()
signal iris_repaired_event()

enum DifficultyTier { EASY, MEDIUM, HARD }

const JAFFA_SCENE_PATH: String = "res://scenes/entities/JaffaGuard.tscn"
const SHOCK_GUARD_SCENE_PATH: String = "res://scenes/entities/JaffaShockGuard.tscn"
const GOAULD_LORD_SCENE_PATH: String = "res://scenes/entities/GoauldSystemLord.tscn"

@export var difficulty: DifficultyTier = DifficultyTier.EASY
@export var wormhole_duration_s: float = 38.0
@export var inter_gate_recharge_s: float = 20.0
@export var max_waves: int = 3

var current_wave: int = 0
var enemies_alive: int = 0
var is_wave_active: bool = false
var is_intermission: bool = false
var intermission_timer: float = 0.0
var klaxon_loop_timer: float = 0.0

var inbound_wormhole_timer: float = 0.0
var is_wormhole_open: bool = false
var stream_spawn_timer: float = 0.0
var stream_spawn_interval: float = 5.0
var is_iris_repaired: bool = false
var target_activations: int = 3
var completed_incursions: int = 0
var incursion_established: bool = false
var computer_upgraded: bool = false
var iris_repaired_under_fire: bool = false
var defense_started: bool = false
var outbound_reserved: bool = false
var mission_ended: bool = false
var total_hostiles_eliminated: int = 0
var endless_mode_active: bool = false
var base_compromise_progress: float = 0.0
var peak_base_compromise: float = 0.0
var control_room_contested: bool = false
var contested_sectors: PackedStringArray = PackedStringArray()
var base_overrun_failed: bool = false
@export var base_compromise_rate_per_weight: float = 0.015
@export var base_compromise_recovery_rate: float = 0.025
@export var inbound_chevron_interval_s: float = 0.95
var sequence_token: int = 0
var sequence_active: bool = false
var sequence_run_token: int = 0
var sequence_chevron: int = 0
var sequence_wait: float = 0.0
var completion_announced: bool = false
var snapshot_timer: float = 0.0
var counted_deaths: Dictionary = {}
var _sector_poll_timer: float = 0.0
var _active_rank_interval: float = 1.45
var _active_stream_interval: float = 5.0
var _active_reinforcement_batch: int = 2
var _active_max_concurrent: int = 18
var _wave_boss_spawned: bool = false
var _flank_ring_wave_done: bool = false
var _last_reported_compromise: float = -1.0
var _last_reported_control_room: bool = false
var _last_reported_sectors: PackedStringArray = PackedStringArray()
signal objective_status_changed(text: String)
signal base_compromise_changed(progress: float, contested_sectors: PackedStringArray, control_room_contested: bool)
signal base_overrun(wave_number: int, total_kills: int)


@export var rank_spawn_interval: float = 1.45
var pending_column_spawns: int = 0
var column_stream_timer: float = 0.0
var current_rank_index: int = 0

@onready var enemies_container: Node3D = get_node_or_null("../Enemies")
@onready var gate_spawn_marker: Marker3D = get_node_or_null("../GateSpawnMarker")
@onready var transport_rings: TransportRings = get_node_or_null("../TransportRings") as TransportRings


var hostile_gate_activation_enabled: bool = true

func _ready() -> void:
	hostile_gate_activation_enabled = get_parent().get("mission_id") != SGCNetworkManager.MISSION_SGC_UAT
	var net: Node = get_node_or_null("/root/NetworkManager")
	if net != null and net.get("mission_difficulty") != null:
		difficulty = clampi(int(net.get("mission_difficulty")), 0, 2) as DifficultyTier
	_configure_difficulty()
	var gate: StargateRing = _gate()
	if gate != null:
		gate.wormhole_closed.connect(_on_gate_closed)

	# Connect Iris Servo Housing if present in Gate Room
	var iris_servo := get_node_or_null("../IrisServoHousing") as IrisServoHousingScript
	if iris_servo != null:
		iris_servo.iris_repaired.connect(_on_iris_servo_repaired)

	# Connect Dialing Console patch upload signal
	var dialer := _dialer()
	if dialer != null:
		dialer.patch_upload_completed.connect(_on_patch_upload_completed)
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_mission_snapshot.rpc_id(1)


func set_difficulty(tier: DifficultyTier) -> void:
	difficulty = tier
	_configure_difficulty()


func _configure_difficulty() -> void:
	# All tiers require three complete incursions; objectives add pressure, not a wave-one shortcut.
	target_activations = 3
	max_waves = 3
	var dialer := _dialer()
	if dialer != null:
		dialer.set_buffer_corrupted(hostile_gate_activation_enabled and difficulty != DifficultyTier.EASY and not computer_upgraded)


func _is_travel_home() -> bool:
	return get_parent() != null and get_parent().get("session") != null


func _gate() -> StargateRing:
	return get_node_or_null("../Stargate") as StargateRing


func _dialer() -> SGCDialingConsoleScript:
	return get_parent().find_child("SGCDialingConsole", true, false) as SGCDialingConsoleScript


func get_active_player_count() -> int:
	var players_container := get_node_or_null("../Players")
	if players_container == null:
		return 1
	var standing: int = 0
	var total: int = 0
	for child: Node in players_container.get_children():
		var p := child as PlayerController3D
		if p == null:
			continue
		total += 1
		if p.health_component == null or not p.health_component.is_dead:
			standing += 1
	return maxi(1, standing if standing > 0 else total)


func get_wave_profile(wave_num: int, player_count: int = -1, tier: int = -1) -> Dictionary:
	var w: int = maxi(1, wave_num)
	var p: int = maxi(1, player_count if player_count > 0 else get_active_player_count())
	var d: int = clampi(tier if tier >= 0 else int(difficulty), 0, 2)
	var initial_count: int = mini(24, 6 + (w - 1) * 2 + (p - 1) * 2 + d)
	var r_interval: float = (
		rank_spawn_interval
		if (rank_spawn_interval >= 50.0 or rank_spawn_interval <= 0.25)
		else maxf(0.85, rank_spawn_interval - float(w - 1) * 0.12 - float(p - 1) * 0.05)
	)
	var s_interval: float = (
		stream_spawn_interval
		if stream_spawn_interval >= 50.0
		else maxf(2.6, stream_spawn_interval - float(w - 1) * 0.45 - float(p - 1) * 0.30)
	)
	var batch: int = (2 if w <= 2 else (3 if w <= 4 else 4)) + (1 if p >= 3 else 0)
	var max_conc: int = mini(32, 16 + (w - 1) * 2 + (p - 1) * 4 + d * 2)
	var inter_s: float = inter_gate_recharge_s
	if inter_gate_recharge_s >= 5.0:
		if w == 1:
			inter_s = inter_gate_recharge_s
		elif w == 2:
			inter_s = maxf(9.0, inter_gate_recharge_s - 4.0)
		elif w == 3:
			inter_s = maxf(9.0, inter_gate_recharge_s - 7.0)
		else:
			inter_s = maxf(8.0, inter_gate_recharge_s - 9.0 - float(w - 4))
	return {
		"initial_count": initial_count,
		"rank_interval": r_interval,
		"stream_interval": s_interval,
		"reinforcement_batch": batch,
		"max_concurrent": max_conc,
		"intermission_s": inter_s,
		"include_system_lord": w >= 4 and (w - 4) % 3 == 0,
		"flank_ring_spawns": w >= 4,
	}


func requirements_met() -> bool:
	return completed_incursions >= target_activations and (difficulty == DifficultyTier.EASY or computer_upgraded) and (difficulty != DifficultyTier.HARD or iris_repaired_under_fire)


func dialing_block_reason() -> String:
	if mission_ended:
		return "MISSION ENDED"
	if not hostile_gate_activation_enabled:
		if _is_travel_home():
			var travel_gate: StargateRing = _gate()
			if travel_gate != null and travel_gate.current_state != StargateRing.GateState.INACTIVE:
				return "STARGATE ALREADY OPEN TO OFFWORLD SITE"
			return ""
		return "UAT BASE: EXPLORE SUBLEVELS 28 / 27 / 26 — NO HOSTILE ACTIVATION"
	if control_room_contested:
		return "CONTROL ROOM BREACHED: CLEAR HOSTILES TO ACCESS DIALING COMPUTER"
	if completed_incursions < target_activations:
		return "SURVIVE INCURSIONS: %d / %d CLEARED" % [completed_incursions, target_activations]
	if difficulty != DifficultyTier.EASY and not computer_upgraded:
		return "UPGRADE DIALING COMPUTER: RETRIEVE LAB ROM AND UPLOAD AT CONTROL ROOM"
	if difficulty == DifficultyTier.HARD and not iris_repaired_under_fire:
		return "HARD MODE: REPAIR IRIS DURING AN ACTIVE INCOMING BREACH"
	var gate: StargateRing = _gate()
	if is_wave_active or is_wormhole_open or (gate != null and gate.current_state != StargateRing.GateState.INACTIVE):
		return "GATE BUSY: CLEAR THE CURRENT INCOMING INCURSION"
	return ""


func request_outbound() -> bool:
	if not hostile_gate_activation_enabled and not _is_travel_home(): return false
	if not multiplayer.is_server() or not dialing_block_reason().is_empty():
		objective_status_changed.emit(dialing_block_reason())
		return false
	var gate: StargateRing = _gate()
	if gate == null or not gate.reserve_connection(false):
		return false
	sequence_token += 1
	outbound_reserved = true
	is_intermission = false
	pending_column_spawns = 0
	return true


func release_outbound() -> void:
	if not is_inside_tree() or multiplayer == null or not multiplayer.has_multiplayer_peer() or not multiplayer.is_server() or not outbound_reserved:
		return
	outbound_reserved = false
	if not mission_ended:
		is_intermission = true
		intermission_timer = inter_gate_recharge_s


func end_mission() -> void:
	mission_ended = true
	sequence_active = false
	sequence_token += 1
	pending_column_spawns = 0
	is_wave_active = false
	is_wormhole_open = false
	is_intermission = false
	# A client whose host has gone ends its mission on the way back to the lobby. It has no
	# peer by then, and asking whether it is the server without one logs an engine error.
	if not multiplayer.has_multiplayer_peer():
		return
	var gate: StargateRing = _gate()
	if gate != null and multiplayer.is_server():
		gate.set_iris_safety_lock(false)
		gate.close_wormhole()
	_broadcast_mission_snapshot()


func _sync_gate_iris_safety_lock() -> void:
	if not hostile_gate_activation_enabled or (multiplayer.has_multiplayer_peer() and not multiplayer.is_server()):
		return
	var gate: StargateRing = _gate()
	if gate == null:
		return
	if mission_ended:
		gate.set_iris_safety_lock(false)
		return
	if is_wave_active and not is_iris_repaired and (sequence_active or is_wormhole_open or enemies_alive > 0):
		var reason: String = "IRIS SERVO MALFUNCTION — FOOTHOLD BREACH" if is_wormhole_open else "INCOMING HOSTILE WORMHOLE"
		gate.set_iris_safety_lock(true, reason)
	elif not is_wave_active and not is_wormhole_open and enemies_alive == 0:
		gate.set_iris_safety_lock(false)
	elif is_iris_repaired and enemies_alive == 0:
		gate.set_iris_safety_lock(false)


func start_wave_defense() -> void:
	if not hostile_gate_activation_enabled or MissionWorld.combat_ended(self):
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	current_wave = 0
	counted_deaths.clear()
	total_hostiles_eliminated = 0
	completed_incursions = 0
	endless_mode_active = false
	base_compromise_progress = 0.0
	peak_base_compromise = 0.0
	control_room_contested = false
	contested_sectors = PackedStringArray()
	base_overrun_failed = false
	defense_started = true
	mission_ended = false
	_configure_difficulty()
	start_next_wave()


func _physics_process(delta: float) -> void:
	if not hostile_gate_activation_enabled: return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return

	if mission_ended:
		return
	if defense_started:
		_sector_poll_timer += delta
		if _sector_poll_timer >= 0.5:
			var poll_dt: float = _sector_poll_timer
			_sector_poll_timer = 0.0
			_poll_base_sector_contestation(poll_dt)
			if mission_ended:
				return
	snapshot_timer -= delta
	if snapshot_timer <= 0.0:
		snapshot_timer = 0.25
		_broadcast_mission_snapshot()
	if mission_ended or outbound_reserved:
		return

	_advance_inbound_sequence(delta)

	# Inbound Wormhole 38-second Countdown Engine
	if is_wormhole_open:
		if not _inbound_gate_active():
			_collapse_inbound_wormhole()
			return
		inbound_wormhole_timer -= delta
		wormhole_timer_tick.emit(maxf(0.0, inbound_wormhole_timer), wormhole_duration_s)

		if inbound_wormhole_timer <= 0.0:
			_collapse_inbound_wormhole()
			return

		# Hostile reinforcement streaming down the ramp while wormhole is open
		if not is_iris_repaired:
			# Cadenced 2-by-2 column stream spawner
			if pending_column_spawns > 0:
				column_stream_timer -= delta
				if column_stream_timer <= 0.0:
					column_stream_timer = _effective_rank_interval()
					_spawn_next_column_rank()

			# Continuous reinforcements while gate is active
			stream_spawn_timer -= delta
			if stream_spawn_timer <= 0.0 and inbound_wormhole_timer > 5.0:
				stream_spawn_timer = _effective_stream_interval()
				if enemies_alive < _active_max_concurrent:
					_spawn_ramp_reinforcements(mini(_active_reinforcement_batch, _active_max_concurrent - enemies_alive))

			# Endless Wave 4+: mid-wave side corridor shock flanking sweep
			if current_wave >= 4 and not _flank_ring_wave_done and inbound_wormhole_timer <= wormhole_duration_s * 0.55:
				_flank_ring_wave_done = true
				if enemies_alive < _active_max_concurrent:
					_spawn_endless_flank_squad()

		if inbound_wormhole_timer <= 0.0:
			_collapse_inbound_wormhole()

	# Inter-gate Recharge Window / Intermission
	if is_intermission:
		intermission_timer -= delta
		intermission_tick.emit(int(ceil(intermission_timer)))
		if intermission_timer <= 0.0:
			is_intermission = false
			start_next_wave()

	# Klaxon alarm pulse during active breaches
	if is_wave_active and is_wormhole_open:
		klaxon_loop_timer -= delta
		if klaxon_loop_timer <= 0.0:
			klaxon_loop_timer = 4.0
			_play_klaxon()


func start_next_wave() -> void:
	if not hostile_gate_activation_enabled: return
	if not multiplayer.is_server() or mission_ended or outbound_reserved or is_wave_active:
		return
	var gate: StargateRing = _gate()
	if gate == null or not gate.reserve_connection(true):
		return
	current_wave += 1
	incursion_established = false
	is_iris_repaired = false
	var servo: Node = get_node_or_null("../IrisServoHousing")
	if servo != null and servo.has_method("reset_for_breach"):
		servo.reset_for_breach()
	var profile := get_wave_profile(current_wave)
	_active_rank_interval = float(profile["rank_interval"])
	_active_stream_interval = float(profile["stream_interval"])
	_active_reinforcement_batch = int(profile["reinforcement_batch"])
	_active_max_concurrent = int(profile["max_concurrent"])
	_wave_boss_spawned = false
	_flank_ring_wave_done = false
	is_wave_active = true
	is_intermission = false
	stream_spawn_timer = _active_stream_interval
	column_stream_timer = 0.0
	current_rank_index = 0
	pending_column_spawns = 0
	enemies_alive = 0
	wave_started.emit(current_wave, int(profile["initial_count"]))
	_play_klaxon()
	sequence_token += 1
	_execute_inbound_gate_sequence(sequence_token)
	_sync_gate_iris_safety_lock()


func _execute_inbound_gate_sequence(token: int = -1) -> void:
	sequence_run_token = sequence_token if token < 0 else token
	sequence_active = true
	sequence_chevron = 0
	sequence_wait = inbound_chevron_interval_s
	var gate: StargateRing = _gate()
	if gate != null:
		gate.begin_chevron_encode(1, inbound_chevron_interval_s)
	chevron_sequence_started.emit()


func _advance_inbound_sequence(delta: float) -> void:
	if not sequence_active:
		return
	if not _sequence_valid(sequence_run_token):
		sequence_active = false
		return
	var gate: StargateRing = _gate()
	if sequence_chevron < 7:
		sequence_wait -= delta
		if sequence_wait <= 0.0:
			sequence_chevron += 1
			sequence_wait = inbound_chevron_interval_s
			gate.lock_chevron(sequence_chevron)
			if sequence_chevron < 7:
				gate.begin_chevron_encode(sequence_chevron + 1, inbound_chevron_interval_s)
		return
	if gate.current_state != StargateRing.GateState.ACTIVE:
		return
	sequence_active = false
	if not is_iris_repaired:
		iris_malfunction_declared.emit()
	is_wormhole_open = true
	incursion_established = true
	inbound_wormhole_timer = wormhole_duration_s
	wormhole_state_changed.emit(true, "INBOUND_ACTIVE")
	_sync_gate_iris_safety_lock()
	if is_iris_repaired:
		jaffa_count_changed.emit(enemies_alive, current_wave)
		return
	var profile := get_wave_profile(current_wave)
	var count: int = int(profile["initial_count"])
	enemies_alive += count
	_spawn_wave_jaffa(count)
	jaffa_count_changed.emit(enemies_alive, current_wave)


func _sequence_valid(token: int) -> bool:
	var gate: StargateRing = _gate()
	return token == sequence_token and not mission_ended and not outbound_reserved and is_wave_active and gate != null and gate.direction == StargateRing.GateDirection.INBOUND


func _inbound_gate_active() -> bool:
	var gate: StargateRing = _gate()
	return not mission_ended and not outbound_reserved and gate != null and gate.direction == StargateRing.GateDirection.INBOUND and gate.current_state == StargateRing.GateState.ACTIVE


func _on_gate_closed() -> void:
	if is_wave_active:
		sequence_token += 1
		is_wormhole_open = false
		_clear_pending_spawns()
		if enemies_alive == 0:
			_on_all_incursion_enemies_cleared()


func _clear_pending_spawns() -> void:
	if pending_column_spawns > 0:
		enemies_alive = maxi(0, enemies_alive - pending_column_spawns)
		pending_column_spawns = 0
		jaffa_count_changed.emit(enemies_alive, current_wave)


func _collapse_inbound_wormhole() -> void:
	if not multiplayer.is_server():
		return
	sequence_token += 1
	is_wormhole_open = false
	wormhole_state_changed.emit(false, "DISENGAGED")
	_clear_pending_spawns()
	var gate: StargateRing = _gate()
	if gate != null and gate.direction == StargateRing.GateDirection.INBOUND:
		gate.close_wormhole()
	_sync_gate_iris_safety_lock()
	if enemies_alive == 0 and is_wave_active:
		_on_all_incursion_enemies_cleared()


func _spawn_ramp_reinforcements(count: int) -> void:
	if not is_wave_active or not is_wormhole_open or not _inbound_gate_active() or is_iris_repaired:
		return
	enemies_alive += count
	jaffa_count_changed.emit(enemies_alive, current_wave)
	print("WaveManager: Reinforcements streaming through event horizon (+%d Jaffa)!" % count)
	_spawn_wave_jaffa(count)


func _effective_rank_interval() -> float:
	if not defense_started or rank_spawn_interval >= 50.0 or rank_spawn_interval <= 0.25:
		return rank_spawn_interval
	return _active_rank_interval


func _effective_stream_interval() -> float:
	if not defense_started or stream_spawn_interval >= 50.0:
		return stream_spawn_interval
	return _active_stream_interval


func _spawn_wave_jaffa(ramp_count: int) -> void:
	if not is_wormhole_open or not _inbound_gate_active() or is_iris_repaired:
		return
	pending_column_spawns += ramp_count
	# Immediately spawn the first rank upon event horizon activation
	if column_stream_timer <= 0.0:
		_spawn_next_column_rank()
		column_stream_timer = _effective_rank_interval()


func _spawn_next_column_rank() -> void:
	if pending_column_spawns <= 0 or not is_wormhole_open or not _inbound_gate_active() or is_iris_repaired:
		return

	var profile := get_wave_profile(current_wave)
	var is_shock_wave: bool = (current_wave >= 3) or (current_wave == 2 and current_rank_index % 3 == 2)
	var scene_path: String = SHOCK_GUARD_SCENE_PATH if is_shock_wave else JAFFA_SCENE_PATH
	var jaffa_scene: PackedScene = load(scene_path) as PackedScene
	var lord_scene: PackedScene = load(GOAULD_LORD_SCENE_PATH) as PackedScene if (bool(profile["include_system_lord"]) and not _wave_boss_spawned) else null
	if jaffa_scene == null or enemies_container == null:
		push_error("WaveManager: Missing Jaffa scene or Enemies container.")
		return

	var spawn_origin: Vector3 = Vector3(0.0, 2.2, -13.5)
	if gate_spawn_marker != null:
		spawn_origin = gate_spawn_marker.global_position

	var count_this_rank: int = mini(2, pending_column_spawns)
	pending_column_spawns -= count_this_rank

	var offsets: Array[float] = [-0.8, 0.8]
	if count_this_rank == 1:
		offsets = [-0.8]

	for i: int in range(count_this_rank):
		var x_offset: float = offsets[i]
		var spawn_boss: bool = (lord_scene != null and i == 0 and current_rank_index == 0 and not _wave_boss_spawned)
		var jaffa: JaffaAI = (lord_scene.instantiate() if spawn_boss else jaffa_scene.instantiate()) as JaffaAI
		if jaffa == null:
			continue
		jaffa.name = "%s_W%d_R%d_%d" % [
			"GoauldLord" if spawn_boss else ("Shock" if is_shock_wave else "Jaffa"),
			current_wave,
			current_rank_index,
			randi() % 10000
		]
		jaffa.position = Vector3(spawn_origin.x + x_offset, spawn_origin.y, spawn_origin.z)
		jaffa.formation_rank = current_rank_index
		jaffa.is_front_rank = (current_rank_index == 0)
		jaffa.column_x_lane = spawn_origin.x + x_offset
		jaffa.overrun_destination_index = 0
		if (current_rank_index + i) % 2 == 0:
			jaffa.overrun_route_id = 0
		else:
			jaffa.overrun_route_id = 1 if x_offset > 0.0 else 2

		if spawn_boss:
			_wave_boss_spawned = true
			jaffa.combat_role = JaffaAI.ROLE_GOAULD_LORD
			jaffa.has_personal_shield = true
			jaffa.overrun_route_id = 0
		elif current_wave == 1 and (difficulty != DifficultyTier.EASY or get_active_player_count() >= 2):
			if current_rank_index == 0 and i == 0:
				jaffa.combat_role = JaffaAI.ROLE_OFFICER
		elif current_wave == 2 and difficulty != DifficultyTier.EASY:
			if current_rank_index == 0 and i == 0:
				jaffa.combat_role = JaffaAI.ROLE_OFFICER
			elif current_rank_index == 1 and i == 0:
				jaffa.combat_role = JaffaAI.ROLE_GRENADIER
		elif current_wave >= 3:
			if current_rank_index == 0 and i == 0:
				jaffa.combat_role = JaffaAI.ROLE_OFFICER
				if difficulty != DifficultyTier.EASY or current_wave >= 4:
					jaffa.has_personal_shield = true
			elif current_rank_index == 1 and i == 0:
				jaffa.combat_role = JaffaAI.ROLE_HEAVY
			elif current_rank_index % 3 == 2 and i == 1:
				jaffa.combat_role = JaffaAI.ROLE_GRENADIER

		enemies_container.add_child(jaffa, true)
		jaffa.jaffa_died.connect(_on_jaffa_killed.bind(jaffa))

		# Symmetrically march down the ramp toward Gate Room center (Z = 0.0)
		var march_target_pos: Vector3 = Vector3(spawn_origin.x + x_offset, 0.0, 0.0)
		jaffa.start_column_march(march_target_pos)

	current_rank_index += 1


func _on_jaffa_killed(_killer: Node, _jaffa: JaffaAI) -> void:
	if not multiplayer.is_server() or _jaffa == null or counted_deaths.has(_jaffa.get_instance_id()):
		return
	counted_deaths[_jaffa.get_instance_id()] = true
	total_hostiles_eliminated = counted_deaths.size()
	enemies_alive = maxi(0, enemies_alive - 1)
	jaffa_count_changed.emit(enemies_alive, current_wave)
	print("WaveManager: Enemy eliminated! %d remaining in Incursion %d." % [enemies_alive, current_wave])

	if enemies_alive == 0 and not is_wormhole_open and is_wave_active:
		_on_all_incursion_enemies_cleared()


func _on_all_incursion_enemies_cleared() -> void:
	if not is_wave_active:
		return
	is_wave_active = false
	if incursion_established:
		completed_incursions += 1
	wave_cleared.emit(current_wave)
	_sync_gate_iris_safety_lock()
	_evaluate_mission_completion()
	# Incoming gates keep competing during resupply, escalating seamlessly into endless waves.
	is_intermission = true
	intermission_timer = float(get_wave_profile(current_wave)["intermission_s"])


func _evaluate_mission_completion() -> void:
	if requirements_met():
		endless_mode_active = true
		if not completion_announced:
			completion_announced = true
			all_waves_defeated.emit()
		objective_status_changed.emit("OUTBOUND READY: DIAL BEFORE THE NEXT INCOMING ACTIVATION (OR HOLD FOR ENDLESS BONUS)")
	else:
		objective_status_changed.emit(dialing_block_reason())


func _trigger_hard_mode_buffer_lockout() -> void:
	var dialer := _dialer()
	if dialer != null:
		dialer.set_buffer_corrupted(true)
	lab_patch_objective_started.emit()


func _on_patch_upload_completed() -> void:
	if not multiplayer.is_server():
		return
	computer_upgraded = true
	_evaluate_mission_completion()


func _on_iris_servo_repaired() -> void:
	if not multiplayer.is_server():
		return
	iris_repaired_under_fire = iris_repaired_under_fire or (is_wormhole_open and _inbound_gate_active())
	is_iris_repaired = true
	iris_repaired_event.emit()
	print("WaveManager: Iris manually engaged! Inbound matter transmission blocked!")
	if pending_column_spawns > 0:
		enemies_alive = maxi(0, enemies_alive - pending_column_spawns)
		pending_column_spawns = 0
		jaffa_count_changed.emit(enemies_alive, current_wave)
	_play_sfx("res://audio/sfx_iris_open.wav", 60.0)
	_sync_gate_iris_safety_lock()
	_evaluate_mission_completion()


func _play_klaxon() -> void:
	if DisplayServer.get_name() == "headless" or not MissionWorld.presented(self):
		return
	if ResourceLoader.exists("res://audio/sfx_klaxon.wav"):
		var audio := AudioStreamPlayer.new()
		audio.stream = load("res://audio/sfx_klaxon.wav")
		if AudioServer.get_bus_index("Klaxons / Ambience") != -1:
			audio.bus = &"Klaxons / Ambience"
		elif AudioServer.get_bus_index("Ambience") != -1:
			audio.bus = &"Ambience"
		else:
			audio.bus = &"Master"
		add_child(audio)
		audio.finished.connect(audio.queue_free)
		audio.play()


func _play_sfx(path: String, max_dist: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if ResourceLoader.exists(path):
		var audio := AudioStreamPlayer3D.new()
		audio.stream = load(path)
		audio.max_distance = max_dist
		audio.unit_size = 15.0
		add_child(audio)
		audio.finished.connect(audio.queue_free)
		audio.play()


## Initiates Sprint 9 Foothold Climax Multi-Sector Incursion.
func trigger_climax_incursion() -> void:
	if not multiplayer.is_server() or mission_ended:
		return
	current_wave = 4
	target_activations = 4
	is_wave_active = true
	var total_count := 8
	enemies_alive = total_count
	wave_started.emit(current_wave, total_count)
	var sectors: Array[String] = ["GATE_ROOM", "ARMORY_HALLWAY", "LEVEL_27_CORRIDOR"]
	multi_sector_incursion_started.emit(sectors)
	print("WaveManager: MULTI-SECTOR CLIMAX INCURSION ENGAGED! Breaches across Gate Room and Level 27!")

	# This multi-sector breach must not depend on an already-open inbound gate.
	_spawn_sector_jaffa(Vector3(0.0, 0.0, -6.0), 4, true, true)
	_spawn_sector_jaffa(Vector3(3.0, 0.0, 39.0), 2, true, false)
	_spawn_sector_jaffa(Vector3(26.0, 5.5, 18.0), 2, true, false)


func _spawn_sector_jaffa(spawn_pos: Vector3, count: int, is_shock: bool = false, include_lord_boss: bool = false) -> void:
	var scene_path: String = SHOCK_GUARD_SCENE_PATH if is_shock else JAFFA_SCENE_PATH
	var jaffa_scene := load(scene_path) as PackedScene
	var lord_scene := load(GOAULD_LORD_SCENE_PATH) as PackedScene if include_lord_boss else null
	if jaffa_scene == null or enemies_container == null:
		return

	for i in range(count):
		var offset := Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.0, 1.0))
		var spawn_boss: bool = include_lord_boss and i == 0 and lord_scene != null
		var jaffa := (lord_scene.instantiate() if spawn_boss else jaffa_scene.instantiate()) as JaffaAI
		jaffa.name = "%s_Sector_%d" % [
			"GoauldLord" if spawn_boss else ("Shock" if is_shock else "Jaffa"),
			randi() % 10000
		]
		if spawn_boss:
			jaffa.combat_role = JaffaAI.ROLE_GOAULD_LORD
			jaffa.has_personal_shield = true
		elif is_shock and i == 1:
			jaffa.combat_role = JaffaAI.ROLE_HEAVY
		jaffa.position = spawn_pos + offset
		enemies_container.add_child(jaffa, true)
		jaffa.jaffa_died.connect(_on_jaffa_killed.bind(jaffa))


func _spawn_endless_flank_squad() -> void:
	if enemies_container == null or mission_ended:
		return
	var jaffa_scene := load(SHOCK_GUARD_SCENE_PATH) as PackedScene
	if jaffa_scene == null:
		return
	var spots: Array[Dictionary] = [
		{"pos": Vector3(-19.5, 0.2, 4.0), "route": 2, "x": -0.8},
		{"pos": Vector3(19.5, 0.2, 4.0), "route": 1, "x": 0.8},
	]
	var added: int = 0
	for spot: Dictionary in spots:
		if enemies_alive >= _active_max_concurrent:
			break
		var jaffa := jaffa_scene.instantiate() as JaffaAI
		if jaffa == null:
			continue
		jaffa.name = "ShockFlank_W%d_%d" % [current_wave, randi() % 10000]
		jaffa.position = spot["pos"] as Vector3
		jaffa.overrun_route_id = int(spot["route"])
		jaffa.overrun_destination_index = 0
		jaffa.column_x_lane = float(spot["x"])
		jaffa.current_state = JaffaAI.State.ADVANCE
		enemies_container.add_child(jaffa, true)
		jaffa.jaffa_died.connect(_on_jaffa_killed.bind(jaffa))
		added += 1
		enemies_alive += 1
	if added > 0:
		jaffa_count_changed.emit(enemies_alive, current_wave)


func _poll_base_sector_contestation(step_dt: float) -> void:
	if not hostile_gate_activation_enabled or mission_ended or base_overrun_failed:
		return
	var world := get_parent() as GateRoom
	if world == null or enemies_container == null:
		return

	var sector_counts: Dictionary = {}
	var total_weight: int = 0
	var ctrl_contested: bool = false

	for child: Node in enemies_container.get_children():
		var jaffa := child as JaffaAI
		if jaffa == null or not is_instance_valid(jaffa) or jaffa.health_component == null or jaffa.health_component.is_dead:
			continue
		if jaffa.current_state in [JaffaAI.State.DEAD, JaffaAI.State.STUNNED, JaffaAI.State.DOWNED]:
			continue
		var sec: String = world.get_current_sector(jaffa.global_position)
		if sec == GateRoom.SECTOR_CONTROL_ROOM:
			ctrl_contested = true
			total_weight += 2
			sector_counts[sec] = int(sector_counts.get(sec, 0)) + 1
		elif sec in [
			GateRoom.SECTOR_FALLBACK_HALLWAY,
			GateRoom.SECTOR_CONNECTOR_TUNNEL,
			GateRoom.SECTOR_ROUND_HALLWAY,
			GateRoom.SECTOR_ARMORY,
			GateRoom.SECTOR_EAST_CORRIDOR,
			GateRoom.SECTOR_WEST_CORRIDOR,
			GateRoom.SECTOR_ELEVATOR_LOBBY,
			GateRoom.SECTOR_BRIEFING_ROOM,
			GateRoom.SECTOR_UPPER_CORRIDOR,
			GateRoom.SECTOR_SECURITY_STATION,
			GateRoom.SECTOR_LABORATORY,
		]:
			total_weight += 1
			sector_counts[sec] = int(sector_counts.get(sec, 0)) + 1

	control_room_contested = ctrl_contested
	var sectors := PackedStringArray()
	for key: Variant in sector_counts.keys():
		sectors.append(str(key))
	sectors.sort()
	contested_sectors = sectors

	if total_weight > 0:
		var max_gain_rate: float = (
			0.032 if difficulty == DifficultyTier.EASY
			else (0.048 if difficulty == DifficultyTier.MEDIUM else 0.065)
		)
		var gain_rate: float = minf(max_gain_rate, float(total_weight) * base_compromise_rate_per_weight)
		base_compromise_progress = minf(1.0, base_compromise_progress + gain_rate * step_dt)
	elif base_compromise_progress > 0.0:
		base_compromise_progress = maxf(0.0, base_compromise_progress - base_compromise_recovery_rate * step_dt)

	peak_base_compromise = maxf(peak_base_compromise, base_compromise_progress)

	if (
		absf(base_compromise_progress - _last_reported_compromise) >= 0.01
		or control_room_contested != _last_reported_control_room
		or contested_sectors != _last_reported_sectors
	):
		_last_reported_compromise = base_compromise_progress
		_last_reported_control_room = control_room_contested
		_last_reported_sectors = contested_sectors.duplicate()
		base_compromise_changed.emit(base_compromise_progress, contested_sectors, control_room_contested)

	if base_compromise_progress >= 1.0 and not base_overrun_failed:
		base_overrun_failed = true
		base_overrun.emit(current_wave, total_hostiles_eliminated)
		if world.mission_result < 0:
			world.conclude(false)


func _broadcast_mission_snapshot(peer: int = 0) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	var values: Array = [
		current_wave,
		completed_incursions,
		enemies_alive,
		is_wave_active,
		is_wormhole_open,
		is_intermission,
		intermission_timer,
		inbound_wormhole_timer,
		computer_upgraded,
		iris_repaired_under_fire,
		outbound_reserved,
		mission_ended,
		is_iris_repaired,
		total_hostiles_eliminated,
		base_compromise_progress,
		control_room_contested,
		Array(contested_sectors),
	]
	if peer > 0:
		sync_mission_snapshot.rpc_id(peer, values)
	else:
		sync_mission_snapshot.rpc(values)


@rpc("any_peer", "call_remote", "reliable")
func request_mission_snapshot() -> void:
	if multiplayer.is_server():
		_broadcast_mission_snapshot(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func sync_mission_snapshot(values: Array) -> void:
	if values.size() < 13:
		return
	var previous_wave: int = current_wave
	var previous_count: int = enemies_alive
	var previous_completed: int = completed_incursions
	var previous_compromise: float = base_compromise_progress
	var previous_ctrl: bool = control_room_contested
	var previous_sectors: PackedStringArray = contested_sectors.duplicate()
	current_wave = values[0]
	completed_incursions = values[1]
	enemies_alive = values[2]
	is_wave_active = values[3]
	is_wormhole_open = values[4]
	is_intermission = values[5]
	intermission_timer = values[6]
	inbound_wormhole_timer = values[7]
	computer_upgraded = values[8]
	iris_repaired_under_fire = values[9]
	outbound_reserved = values[10]
	mission_ended = values[11]
	is_iris_repaired = values[12]
	if values.size() >= 17:
		total_hostiles_eliminated = int(values[13])
		base_compromise_progress = float(values[14])
		control_room_contested = bool(values[15])
		var synced_sectors := PackedStringArray()
		for item: Variant in (values[16] as Array):
			synced_sectors.append(str(item))
		contested_sectors = synced_sectors
		peak_base_compromise = maxf(peak_base_compromise, base_compromise_progress)
	endless_mode_active = completed_incursions >= target_activations
	if current_wave != previous_wave:
		wave_started.emit(current_wave, enemies_alive)
	if enemies_alive != previous_count:
		jaffa_count_changed.emit(enemies_alive, current_wave)
	if completed_incursions > previous_completed:
		wave_cleared.emit(current_wave)
	if absf(base_compromise_progress - previous_compromise) >= 0.01 or control_room_contested != previous_ctrl or contested_sectors != previous_sectors:
		base_compromise_changed.emit(base_compromise_progress, contested_sectors, control_room_contested)
	if is_wormhole_open:
		wormhole_timer_tick.emit(inbound_wormhole_timer, wormhole_duration_s)
	elif is_intermission:
		intermission_tick.emit(int(ceil(intermission_timer)))
	else:
		objective_status_changed.emit(dialing_block_reason())
