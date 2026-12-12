class_name ModularMission
extends GateRoom
## Hosts a modular level as a selectable mission. Player spawning, late joins, squad-down
## failure, the shared mission result and retry all come from GateRoom; this adds the
## level, data-driven objectives, room-marker patrols and the compound's alert state
## (MissionAlert: alarm consoles and reinforcements). SGC-only nodes are simply absent.
signal started
const JAFFA := "res://scenes/entities/JaffaGuard.tscn"
const SHOCK_JAFFA := "res://scenes/entities/JaffaShockGuard.tscn"
const GOAULD_LORD := "res://scenes/entities/GoauldSystemLord.tscn"
const NEAR_MISS_RADIUS := 1.15
const AIRMAN := "res://scenes/entities/SGCAirman.tscn"
const SURVIVOR := "res://scenes/entities/MissionSurvivor.tscn"
const DEATH_GLIDER_SCENE_PATH := "res://scenes/npc/DeathGlider.tscn"
const GLIDER_TRANSPONDER_SCENE_PATH := "res://scenes/props/GliderTransponder.tscn"
const SquadOrders := preload("res://scripts/mission/ModularSquadOrders.gd")
@export var definition: MissionDefinition
var base_definition: MissionDefinition
var is_started := false
var setup_errors := PackedStringArray()
var active_difficulty: int = SGCNetworkManager.DIFFICULTY_EASY
var active_run_seed: int = 0
var active_modifiers: Array[String] = []
var active_variant: Dictionary = {}
var active_patrol_plans: Array[Dictionary] = []
var _patrols_spawned: int = 0
var _air_raid_spawned: bool = false
var _exiting: bool = false
var _had_active_runner: bool = false
var failure_reason: String = ""
var _waiting_survivor_toast_key: String = ""
var wayfinding_signs: Dictionary = {}
@onready var level: LevelAssembly = $Level
@onready var outdoor: OutdoorBoundary = get_node_or_null("Exterior") as OutdoorBoundary
@onready var objectives: MissionObjectives = $Objectives
@onready var enemies: Node3D = $Enemies
@onready var air_support: Node3D = get_node_or_null("AirSupport") as Node3D
@onready var pickups_container: Node3D = get_node_or_null("Pickups") as Node3D
@onready var alert: MissionAlert = $Alert
@onready var events: MissionEvents = $Events


func apply_runtime_orders_definition(new_def: MissionDefinition) -> void:
	if new_def == null or mission_result >= 0 or players_container.get_child_count() > 0:
		return
	base_definition = new_def
	_resolve_variation_context()
	if objectives != null:
		objectives.rebind_definition(definition)
	if alert != null:
		alert.definition = definition
	if events != null:
		events.reset_for_orders(definition)
		events.configure_difficulty(active_difficulty, active_modifiers)
		if is_started:
			events.start()
	_show_objective(objectives.index)
	_show_hostiles()


func _enter_tree() -> void:
	super._enter_tree()
	_exiting = false
	# The level builds in its own _ready, before this node's.
	($Level as LevelAssembly).layout = definition.layout


func _exit_tree() -> void:
	_exiting = true
	super._exit_tree()


func _is_tearing_down() -> bool:
	if _exiting or not is_inside_tree():
		return true
	if level == null or not is_instance_valid(level) or not level.is_inside_tree():
		return true
	if outdoor != null and (not is_instance_valid(outdoor) or not outdoor.is_inside_tree()):
		return true
	var cur: Node = self
	while cur != null:
		if cur.is_queued_for_deletion():
			return true
		cur = cur.get_parent()
	return false


func _resolve_variation_context() -> void:
	if definition == null:
		return
	if base_definition == null:
		base_definition = definition
	active_difficulty = SGCNetworkManager.DIFFICULTY_EASY
	active_run_seed = 0
	active_modifiers.clear()
	active_variant.clear()

	var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if campaign_mgr != null and campaign_mgr.get("is_campaign_active"):
		active_difficulty = MissionDifficulty.clamp_tier(int(campaign_mgr.get("campaign_difficulty")))
		active_run_seed = int(campaign_mgr.get("run_seed"))
		active_modifiers = MissionDifficulty.sanitize_modifiers(campaign_mgr.get("active_modifiers"))
		var stage_var: Variant = campaign_mgr.call(&"get_stage_variant")
		if stage_var is Dictionary and not (stage_var as Dictionary).is_empty():
			active_variant = (stage_var as Dictionary).duplicate(true)
		elif active_run_seed > 0:
			var stage_idx: int = int(campaign_mgr.get("current_stage_index"))
			active_variant = MissionDifficulty.build_stage_variant(
				active_run_seed, stage_idx, active_difficulty, base_definition.objective_variant_entries()
			)
	elif net != null and MissionDifficulty.supports_difficulty_selection(net.selected_mission_id):
		active_difficulty = MissionDifficulty.clamp_tier(net.mission_difficulty)
		active_run_seed = net.run_seed
		active_modifiers = MissionDifficulty.sanitize_modifiers(net.selected_modifiers)
		if active_run_seed > 0:
			active_variant = MissionDifficulty.build_stage_variant(
				active_run_seed, 0, active_difficulty, base_definition.objective_variant_entries()
			)

	var variant_id: String = str(active_variant.get("objective_variant_id", ""))
	if not variant_id.is_empty():
		definition = base_definition.with_variant(StringName(variant_id)) as MissionDefinition
	else:
		definition = base_definition


func _ready() -> void:
	_resolve_variation_context()
	setup_errors = definition.validate()
	var entry: Node3D = null
	if outdoor != null and outdoor.has_marker(outdoor.arrival_marker):
		entry = outdoor.marker_node(outdoor.arrival_marker)
	else:
		var layout := level.layout
		entry = (
			level.get_node("%s/Markers/%s" % [layout.entry_instance, layout.entry_marker]) as Node3D
		)
		layout = null
	for i in range(SGCNetworkManager.MAX_PLAYERS):
		var point := Marker3D.new()
		point.name = "Spawn%d" % (i + 1)
		spawns_container.add_child(point)
		point.global_position = (
			entry.global_transform * Vector3((i % 2 - 0.5) * 1.2, 0.05, (i / 2 - 0.5) * 1.6)
		)
	enemies.child_entered_tree.connect(_on_hostile_entered)
	enemies.child_exiting_tree.connect(func(_node: Node) -> void: _show_hostiles.call_deferred())
	objectives.setup(definition, level, players_container)
	objectives.extraction_allowed = _can_extract_objective
	objectives.objective_changed.connect(_show_objective)
	objectives.objective_changed.connect(_record_objective_timeline)
	objectives.completed.connect(_on_objectives_completed)
	_show_objective(objectives.index)
	_show_hostiles()
	alert.setup(definition, level, enemies)
	alert.configure_difficulty(active_difficulty, active_modifiers)
	alert.level_changed.connect(_on_alert_changed)
	alert.runner_changed.connect(_on_alarm_runner)
	alert.console_disabled.connect(_on_alarm_disabled)
	alert.body_discovered.connect(_on_body_discovered)
	if setup_errors.is_empty():
		events.setup(definition, level, objectives, alert)
		events.configure_difficulty(active_difficulty, active_modifiers)
		events.notice_shown.connect(_on_event_notice)
		events.radio_beat_played.connect(_on_event_radio_beat)
		events.trigger_fired.connect(_on_event_trigger_fired)
		events.countdown_changed.connect(_on_countdown_changed)
		events.timer_expired.connect(_on_timer_expired)
		objectives.advancement_allowed = events.allow_progress
	super._ready()
	_build_junction_wayfinding()
	if definition.airman_support or definition.has_rescue_survivor():
		_setup_airman_spawner()
	if (definition.air_raid_gliders > 0 or definition.air_raid_on_alarm or has_node("AirSupport")):
		_ensure_air_support_spawners()
	for rings: TransportRings in level.find_children("*", "TransportRings", true, false):
		rings.enable_player_transport()
	if DisplayServer.get_name() != "headless":
		_add_presentation()
	_await_navigation_and_start(entry)


func _await_navigation_and_start(entry: Node3D) -> void:
	if _is_tearing_down():
		return
	if not level.bake_finished:
		await level.navigation_ready
		if _is_tearing_down():
			return
	if not level.ready_for_navigation and not level.last_errors.is_empty():
		setup_errors.append_array(level.last_errors)
	if outdoor != null:
		if not outdoor.bake_finished:
			await outdoor.navigation_ready
			if _is_tearing_down():
				return
		setup_errors.append_array(outdoor.last_errors)
		setup_errors.append_array(outdoor.validate_mission_markers(definition.exterior_markers))
	if setup_errors.is_empty() and mission_result < 0:
		setup_errors.append_array(events.start())
	if multiplayer.is_server():
		if setup_errors.is_empty() and level.ready_for_navigation and level.navigation_map.is_valid():
			for point: Node3D in spawns_container.get_children():
				var floor_point := NavigationServer3D.map_get_closest_point(
					level.navigation_map, point.global_position
				)
				if floor_point.distance_to(point.global_position) > 0.5:
					setup_errors.append("Spawn point off the walkable floor: " + str(point.name))
		if setup_errors.is_empty() and definition.airman_support and mission_result < 0 and level.navigation_map.is_valid():
			_spawn_airman_support(entry)
		if setup_errors.is_empty() and definition.has_rescue_survivor() and mission_result < 0 and level.navigation_map.is_valid():
			_spawn_rescue_survivor()
		for error in setup_errors:
			push_error("ModularMission: " + error)
		if setup_errors.is_empty():
			_spawn_patrols()
			if definition.air_raid_gliders > 0 and not definition.air_raid_on_alarm and not _air_raid_spawned:
				spawn_air_raid(definition.air_raid_gliders)
	_bind_dialing_and_gate()
	is_started = true
	started.emit()


func _bind_dialing_and_gate() -> void:
	if stargate_mesh == null:
		stargate_mesh = find_child("Stargate", true, false) as StargateRing
	if stargate_mesh != null:
		if event_horizon == null:
			event_horizon = stargate_mesh.get_node_or_null("EventHorizon") as MeshInstance3D
		if not stargate_mesh.player_extracted.is_connected(_on_player_extracted):
			stargate_mesh.player_extracted.connect(_on_player_extracted)
		if not stargate_mesh.travel_blocked.is_connected(_on_gate_travel_blocked):
			stargate_mesh.travel_blocked.connect(_on_gate_travel_blocked)
		if not stargate_mesh.iris_state_changed.is_connected(_on_gate_iris_state_changed):
			stargate_mesh.iris_state_changed.connect(_on_gate_iris_state_changed)
		if not stargate_mesh.wormhole_opened.is_connected(_on_site_dialer_or_gate_updated):
			stargate_mesh.wormhole_opened.connect(_on_site_dialer_or_gate_updated)
	if dialing_console == null or not is_instance_valid(dialing_console):
		dialing_console = _find_dialing_console()
	if dialing_console != null:
		if hud != null:
			hud.bind_dhd(dialing_console)
		if not dialing_console.phase_changed.is_connected(_on_site_dialer_phase_changed):
			dialing_console.phase_changed.connect(_on_site_dialer_phase_changed)
		if not dialing_console.sequence_completed.is_connected(_on_site_dialer_or_gate_updated):
			dialing_console.sequence_completed.connect(_on_site_dialer_or_gate_updated)
		if not dialing_console.dialing_cancelled.is_connected(_on_site_dialer_or_gate_updated):
			dialing_console.dialing_cancelled.connect(_on_site_dialer_or_gate_updated)


func _on_site_dialer_phase_changed(_new_phase: DHDDialer.DialPhase) -> void:
	_on_site_dialer_or_gate_updated()


func _on_site_dialer_or_gate_updated() -> void:
	if session != null and multiplayer.has_multiplayer_peer() and multiplayer.is_server() and session.has_method(&"publish_withdrawal_status"):
		session.call(&"publish_withdrawal_status")


func _setup_airman_spawner() -> void:
	allies_container = Node3D.new()
	allies_container.name = "Allies"
	add_child(allies_container)
	allies_container.child_entered_tree.connect(_on_ally_entered)
	var spawner := MultiplayerSpawner.new()
	spawner.name = "AllySpawner"
	spawner.spawn_path = NodePath("../Allies")
	spawner.add_spawnable_scene(AIRMAN)
	spawner.add_spawnable_scene(SURVIVOR)
	add_child(spawner)
	_prepare_spawn_teardown()


func _ensure_air_support_spawners() -> void:
	if air_support == null:
		air_support = get_node_or_null("AirSupport") as Node3D
	if air_support == null:
		air_support = Node3D.new()
		air_support.name = "AirSupport"
		add_child(air_support)
	if get_node_or_null("AirSpawner") == null:
		var air_spawner := MultiplayerSpawner.new()
		air_spawner.name = "AirSpawner"
		air_spawner.spawn_path = NodePath("../AirSupport")
		air_spawner.add_spawnable_scene(DEATH_GLIDER_SCENE_PATH)
		add_child(air_spawner)
	if pickups_container == null:
		pickups_container = get_node_or_null("Pickups") as Node3D
	if pickups_container == null:
		pickups_container = Node3D.new()
		pickups_container.name = "Pickups"
		add_child(pickups_container)
	if get_node_or_null("PickupSpawner") == null:
		var pickup_spawner := MultiplayerSpawner.new()
		pickup_spawner.name = "PickupSpawner"
		pickup_spawner.spawn_path = NodePath("../Pickups")
		pickup_spawner.add_spawnable_scene(GLIDER_TRANSPONDER_SCENE_PATH)
		add_child(pickup_spawner)
	_prepare_spawn_teardown()


func spawn_air_raid(count: int = 1) -> Array[Node]:
	var spawned: Array[Node] = []
	if not multiplayer.is_server() or count <= 0:
		return spawned
	_ensure_air_support_spawners()
	if air_support == null or not ResourceLoader.exists(DEATH_GLIDER_SCENE_PATH):
		return spawned
	var glider_scene := load(DEATH_GLIDER_SCENE_PATH) as PackedScene
	if glider_scene == null:
		return spawned
	var loop_node := get_node_or_null("Exterior/AirRaidLoop") as Path3D
	_air_raid_spawned = true
	for i: int in range(count):
		var glider := glider_scene.instantiate() as DeathGliderAI
		if glider == null:
			continue
		glider.name = "DeathGlider_%d" % (air_support.get_child_count() + 1)
		air_support.add_child(glider, true)
		if loop_node != null:
			glider.set_flight_path(loop_node)
		if i > 0 and glider.has_method(&"set"):
			glider.set(&"_path_distance", float(i) * 95.0)
			glider.set(&"_state_timer", 2.0 + float(i) * 2.5)
		spawned.append(glider)
	if not spawned.is_empty():
		show_tactical_notice("GOA'ULD DEATH GLIDER INBOUND — MAN .50 CAL OR SEEK COVER!")
	return spawned


func show_tactical_notice(text: String) -> void:
	if hud == null or hud.is_mission_ended or text.is_empty():
		return
	hud.show_squad_order_toast(text, 3.6)


func notify_transponder_recovered(transponder: Node, _operative: Node) -> void:
	show_tactical_notice("GLIDER FLIGHT TRANSPONDER RECOVERED")
	if objectives == null or transponder == null:
		return
	var target_id: StringName = StringName(str(transponder.get("objective_id")))
	if target_id != &"":
		objectives.complete_by_id(target_id)


func notify_transponder_dropped(_transponder: Node) -> void:
	if objectives != null:
		objectives._show()


func _on_ally_entered(node: Node) -> void:
	_on_combatant_entered(node)
	if node != null and (node.is_in_group(&"mission_survivor") or node.has_signal(&"survivor_contacted")):
		var on_contacted := Callable(self, &"_on_survivor_contacted")
		if node.has_signal(&"survivor_contacted") and not node.is_connected(&"survivor_contacted", on_contacted):
			node.connect(&"survivor_contacted", on_contacted)
		var on_changed := Callable(self, &"_on_survivor_state_changed")
		if node.has_signal(&"survivor_state_changed") and not node.is_connected(&"survivor_state_changed", on_changed):
			node.connect(&"survivor_state_changed", on_changed)
		var on_incap := Callable(self, &"_on_survivor_incapacitated")
		if node.has_signal(&"survivor_incapacitated") and not node.is_connected(&"survivor_incapacitated", on_incap):
			node.connect(&"survivor_incapacitated", on_incap)
		_show_hostiles()


func _spawn_rescue_survivor() -> void:
	var rescue_obj: MissionObjective = null
	for obj: MissionObjective in definition.objectives:
		if obj != null and obj.kind == "rescue_contact":
			rescue_obj = obj
			break
	if rescue_obj == null or allies_container == null:
		return
	var target_spot: Vector3 = (
		level.marker(rescue_obj.room, rescue_obj.marker)
		if rescue_obj.marker != &""
		else (level.get_node(str(rescue_obj.room)) as Node3D).global_position
	)
	var floor_pt: Vector3 = NavigationServer3D.map_get_closest_point(level.navigation_map, target_spot)
	if floor_pt.distance_to(target_spot) > 1.25:
		setup_errors.append("Survivor spawn point off the walkable floor: " + str(rescue_obj.room))
		return
	var scene := load(SURVIVOR) as PackedScene
	var survivor := scene.instantiate() as CharacterBody3D
	survivor.name = "Survivor1"
	survivor.set(&"contact_objective_id", rescue_obj.id)
	survivor.position = allies_container.to_local(floor_pt + Vector3.UP * 0.05)
	allies_container.add_child(survivor, true)


func _on_survivor_contacted(survivor: Node, _leader: Node) -> void:
	_waiting_survivor_toast_key = ""
	if multiplayer.is_server() and survivor != null:
		var obj_id: StringName = survivor.get(&"contact_objective_id") as StringName
		objectives.complete_rescue_contact(obj_id)
	_show_hostiles()


func _on_survivor_state_changed(_survivor: Node, _state: int, _leader_name: String, _sector: String, _reason: String) -> void:
	_waiting_survivor_toast_key = ""
	_show_hostiles()


func _on_survivor_incapacitated(_survivor: Node, reason: String) -> void:
	if not multiplayer.is_server() or mission_result >= 0:
		return
	failure_reason = reason
	SGCNetworkManager.mission_rpc(self, &"sync_failure_reason", [reason])
	conclude(false)


func _can_extract_objective(objective: MissionObjective) -> bool:
	if objective == null or not objective.require_survivor:
		return true
	var survivors: Array[Node] = MissionWorld.in_group(self, &"mission_survivor")
	if survivors.is_empty():
		return false
	for s: Node in survivors:
		if not is_instance_valid(s) or bool(s.get(&"is_incapacitated")):
			return false
		if not bool(s.get(&"is_contacted")) or not objectives.inside(s as Node3D, objective):
			var summary: String = str(s.call(&"status_summary")) if s.has_method(&"status_summary") else "AWAITING ARRIVAL"
			var toast_key: String = "%s|%s" % [str(s.name), summary]
			if hud != null and not hud.is_mission_ended and _waiting_survivor_toast_key != toast_key:
				_waiting_survivor_toast_key = toast_key
				hud.show_squad_order_toast("HOLD EXTRACTION — WAITING FOR SURVIVOR (%s)" % summary, 3.5)
			return false
	return true


func _spawn_airman_support(entry: Node3D) -> void:
	if _squad().active(): return
	var positions: Array[Vector3] = []
	for offset: float in [-2.0, 2.0]:
		var point := entry.to_global(Vector3(offset, 0.0, 0.0))
		var floor_point := NavigationServer3D.map_get_closest_point(level.navigation_map, point)
		if floor_point.distance_to(point) > 0.45:
			setup_errors.append("Airman rally position off the walkable floor")
			return
		positions.append(floor_point + Vector3.UP * 0.05)
	var scene := load(AIRMAN) as PackedScene
	for i in range(positions.size()):
		var airman := scene.instantiate() as SGCAirmanAI
		airman.name = "Support%d" % (i + 1)
		airman.airman_callsign = ["AIRMAN REYES", "AIRMAN CHEN"][i]
		airman.position = allies_container.to_local(positions[i])
		airman.rotation.y = entry.global_rotation.y - global_rotation.y
		allies_container.add_child(airman, true)


func apply_airman_order(issuer: PlayerController3D, command: int, point: Vector3, target: Node) -> Dictionary:
	if not multiplayer.is_server() or not is_started or mission_result >= 0 or issuer.get_parent() != players_container:
		return {}
	var health := issuer.health_component
	if command < 0 or command > RadialCommandWheel.CMD_CONTEXT_ORDER or health == null:
		return {}
	if health.is_dead or health.is_downed or health.is_stunned or health.frozen:
		return {}
	var aim := issuer.global_position if command == RadialCommandWheel.CMD_REGROUP_ON_ME else point
	return SquadOrders.apply(self, level, issuer, command, aim, target)


func _on_event_notice(text: String) -> void:
	if hud != null and not hud.is_mission_ended and not text.is_empty():
		hud.show_squad_order_toast(text, 5.0)


func _on_event_radio_beat(speaker: String, text: String, duration_seconds: float) -> void:
	if hud != null and not hud.is_mission_ended and not text.is_empty():
		hud.show_radio_beat(speaker, text, duration_seconds)


func _on_event_trigger_fired(id: StringName) -> void:
	if multiplayer.is_server() and session != null and session.has_method(&"on_mission_trigger_fired"):
		session.call(&"on_mission_trigger_fired", id)
	if id == &"generator_releases_command" and wayfinding_signs.has("inner->ramp"):
		var sign_label := wayfinding_signs["inner->ramp"] as Label3D
		if is_instance_valid(sign_label):
			sign_label.text = "▲ RAMP TO UPPER COMMAND\n(SECURITY RELEASED)"
			sign_label.modulate = Color(0.3, 1.0, 0.45)


func _build_junction_wayfinding() -> void:
	wayfinding_signs.clear()
	if level == null or level.layout == null:
		return
	var specs: Dictionary = {
		"gate->approach": {"text": "CHECKPOINT ROUTE\n(GUARDED)", "color": Color(1.0, 0.72, 0.25)},
		"gate->service": {"text": "SERVICE ROUTE\n(QUIET)", "color": Color(0.35, 0.92, 1.0)},
		"stores->maint": {"text": "MAINTENANCE ->\nGENERATOR", "color": Color(0.35, 0.92, 1.0)},
		"stores->ring_lower": {"text": "LOWER RINGS\n(SIDE CHAMBER)", "color": Color(0.85, 0.82, 0.65)},
		"generator->inner": {"text": "INNER JUNCTION ->\nUPPER DECK RAMP", "color": Color(1.0, 0.88, 0.35)},
		"generator->maint": {"text": "MAINTENANCE ->\nSERVICE EXIT", "color": Color(0.35, 0.92, 1.0)},
		"inner->ramp": {"text": "▲ RAMP TO UPPER COMMAND\n(SECURITY LOCKED)", "color": Color(1.0, 0.62, 0.22)}
	}
	var container := Node3D.new()
	container.name = "WayfindingSignage"
	add_child(container)
	for edge in level.layout.connections:
		for pair: Array in [
			[edge.from_instance, edge.from_socket, edge.to_instance],
			[edge.to_instance, edge.to_socket, edge.from_instance]
		]:
			var from_id: StringName = pair[0] as StringName
			var sock_id: StringName = pair[1] as StringName
			var to_id: StringName = pair[2] as StringName
			var key := "%s->%s" % [str(from_id), str(to_id)]
			if not specs.has(key) or wayfinding_signs.has(key):
				continue
			var mod := level.get_node_or_null(str(from_id)) as Node3D
			var item := level.layout.instance(from_id)
			if mod == null or item == null or item.module == null:
				continue
			var sock := item.module.socket(sock_id)
			if sock == null:
				continue
			var spec: Dictionary = specs[key] as Dictionary
			var label := Label3D.new()
			label.name = "Sign_%s_%s" % [str(from_id), str(to_id)]
			label.text = str(spec["text"])
			label.modulate = spec["color"] as Color
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.font_size = 24
			label.outline_size = 5
			label.pixel_size = 0.0065
			container.add_child(label)
			var approach_world := mod.to_global(sock.approach)
			var sock_world := mod.to_global(sock.local_transform.origin)
			var place_world := approach_world.lerp(sock_world, 0.45)
			label.global_position = Vector3(place_world.x, place_world.y + 2.45, place_world.z)
			wayfinding_signs[key] = label
	if wayfinding_signs.is_empty():
		container.queue_free()


func _on_timer_expired(_id: StringName) -> void:
	if multiplayer.is_server() and mission_result < 0:
		conclude(false)


func _on_countdown_changed(label: String, seconds: float, running: bool) -> void:
	if hud != null:
		hud.update_mission_countdown(label, seconds, running)
		if mission_result >= 0:
			_show_debrief(mission_result == 1)


func _on_hostile_entered(node: Node) -> void:
	if str(node.name).begins_with("Jaffa_P"):
		_patrols_spawned += 1
	var health := node.get_node_or_null("HealthComponent") as HealthComponent
	if health != null:
		health.died.connect(_show_hostiles)
	_show_hostiles()
	_show_hostiles.call_deferred()


func hostiles_alive() -> int:
	var alive := 0
	for enemy in enemies.get_children():
		var health := enemy.get_node_or_null("HealthComponent") as HealthComponent
		if health != null and not health.is_dead:
			alive += 1
	return alive


## The authoritative ballistic trace already stops at its first blocking hit.
func register_operative_shot(origin: Vector3, hit: Vector3, impact: Node) -> void:
	if not multiplayer.is_server() or not is_started or mission_result >= 0:
		return
	var travel := hit - origin
	if travel.length_squared() < 0.04:
		return
	# Start the occlusion check just before the impact surface so that its far side
	# cannot pick up pressure through the wall.
	var end := hit - travel.normalized() * 0.035
	var space := get_world_3d().direct_space_state
	for child: Node in enemies.get_children():
		var guard := child as JaffaAI
		if guard == null or not guard.can_be_suppressed():
			continue
		if impact != guard:
			var centre := guard.global_position + Vector3.UP * (0.72 if guard.is_crouching else 1.05)
			var closest := Geometry3D.get_closest_point_to_segment(centre, origin, end)
			if centre.distance_squared_to(closest) > NEAR_MISS_RADIUS * NEAR_MISS_RADIUS:
				continue
			var query := PhysicsRayQueryParameters3D.create(closest, centre, 1 | 128)
			if not space.intersect_ray(query).is_empty():
				continue
		guard.register_incoming_fire(origin)


## The banner changes only when a hostile arrives, dies or leaves, or the alert level
## changes, not every frame.
func _show_hostiles() -> void:
	if hud != null and not hud.is_mission_ended:
		var state := (
			"HOSTILE CAPTORS HOLDING SITE"
			if (definition != null and definition.has_rescue_survivor() and definition.alarms.is_empty())
			else "HOSTILE PATROLS ACTIVE"
		)
		if alert.alert_level == MissionAlert.Level.SEARCHING:
			if not alert.runner_name.is_empty():
				var room_id: String = alert.runner_console_room_name()
				var room_label: String = get_sector_display_name(room_id.to_upper()) if not room_id.is_empty() else "ALARM CONSOLE"
				state = "COMPOUND ALERTED — RUNNER -> %s" % room_label
			else:
				state = "COMPOUND ALERTED"
		elif alert.alert_level == MissionAlert.Level.ALARM:
			var budget: int = alert.reinforcement_budget()
			if budget > 0 and alert.reinforcements_spawned < budget:
				state = "ALARM RAISED — REINFORCEMENTS %d/%d" % [alert.reinforcements_spawned, budget]
			else:
				state = "ALARM RAISED — COMPOUND HUNTING"
		var survivor_note: String = ""
		var survivors: Array[Node] = MissionWorld.in_group(self, &"mission_survivor")
		for s: Node in survivors:
			if is_instance_valid(s) and s.has_method(&"status_summary"):
				survivor_note = " | SURVIVOR: %s" % str(s.call(&"status_summary"))
				break
		hud.set_mission_banner(definition.title, "%s: %d JAFFA%s" % [state, hostiles_alive(), survivor_note])


func _on_alert_changed(value: int) -> void:
	if value == MissionAlert.Level.ALARM:
		_had_active_runner = false
		if multiplayer.is_server() and definition != null and definition.air_raid_on_alarm and not _air_raid_spawned:
			spawn_air_raid(maxi(1, definition.air_raid_gliders))
	if value > MissionAlert.Level.CALM and multiplayer.is_server() and session != null and session.has_method(&"mark_first_contact"):
		session.call(&"mark_first_contact")
	if multiplayer.is_server() and session != null and session.has_method(&"record_timeline_event"):
		session.call(&"record_timeline_event", "alarm_changed", {"level": value, "summary": alert_summary()})
	_show_hostiles()
	if hud == null or hud.is_mission_ended:
		return
	match value:
		MissionAlert.Level.SEARCHING:
			hud.show_squad_order_toast("YOU HAVE BEEN SPOTTED — HOSTILES ALERTED", 4.0)
		MissionAlert.Level.ALARM:
			hud.show_squad_order_toast(
				"ALARM RAISED — REINFORCEMENTS INBOUND"
				if not definition.reinforcements.is_empty()
				else "ALARM RAISED",
				5.0
			)
		MissionAlert.Level.CALM:
			hud.show_squad_order_toast("ALERT OVER — PATROLS RESUMING", 3.5)


func _on_alarm_runner(runner_name: String) -> void:
	_show_hostiles()
	if hud == null or hud.is_mission_ended:
		return
	if runner_name != "" and not alert.is_raised():
		_had_active_runner = true
		var room_id: String = alert.runner_console_room_name()
		var room_label: String = get_sector_display_name(room_id.to_upper()) if not room_id.is_empty() else "ALARM"
		hud.show_squad_order_toast("ALARM RUNNER -> %s CONSOLE — STOP HIM OR DISABLE CONSOLE" % room_label, 4.5)
	elif runner_name == "" and _had_active_runner and not alert.is_raised():
		_had_active_runner = false
		hud.show_squad_order_toast("ALARM RUNNER STOPPED — ALARM PREVENTED", 4.0)


func _on_body_discovered(_at: Vector3) -> void:
	if hud != null and not hud.is_mission_ended:
		hud.show_squad_order_toast("FALLEN JAFFA DISCOVERED — COMPOUND ALERTED", 4.0)


func _on_alarm_disabled(_index: int) -> void:
	if hud == null or hud.is_mission_ended:
		return
	var remaining := alert.disabled.count(false)
	hud.show_squad_order_toast(
		"ALARM CONSOLE DISABLED — %s" % (
			"NO ALARM CAN BE RAISED" if remaining == 0 else "%d STILL ACTIVE" % remaining
		),
		3.5
	)


func _resolve_hostage_guard_post(base_spot: Vector3, hostage_spots: Array[Vector3]) -> Vector3:
	for h_pos: Vector3 in hostage_spots:
		var flat := Vector2(base_spot.x - h_pos.x, base_spot.z - h_pos.z)
		if flat.length() >= 1.8:
			continue
		for off: Vector3 in [
			Vector3(2.2, 0.0, 1.0),
			Vector3(-2.2, 0.0, 1.0),
			Vector3(0.0, 0.0, 2.2),
			Vector3(0.0, 0.0, -2.2),
			Vector3(2.2, 0.0, 0.0),
			Vector3(-2.2, 0.0, 0.0),
		]:
			var cand := base_spot + off
			var snap := NavigationServer3D.map_get_closest_point(level.navigation_map, cand)
			if snap.distance_to(cand) <= 0.55 and Vector2(snap.x - h_pos.x, snap.z - h_pos.z).length() >= 1.6:
				return snap
	return base_spot


func _spawn_patrols() -> void:
	var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
	var stage_idx: int = int(campaign_mgr.get("current_stage_index")) if (campaign_mgr != null and campaign_mgr.get("is_campaign_active")) else 0
	active_patrol_plans = MissionDifficulty.resolve_patrol_plans(
		definition, active_difficulty, active_run_seed, stage_idx, active_modifiers
	)
	var hostage_spots: Array[Vector3] = []
	for obj: MissionObjective in definition.objectives:
		if obj != null and obj.kind == "rescue_contact":
			hostage_spots.append(objectives.position_of(obj))
	var notice_scale: float = MissionDifficulty.sight_notice_scale(active_difficulty, active_modifiers)
	for p: int in range(active_patrol_plans.size()):
		var plan: Dictionary = active_patrol_plans[p]
		var rooms: PackedStringArray = plan["rooms"] as PackedStringArray
		var marker_name: StringName = plan["marker"] as StringName
		var route: Array[Vector3] = []
		var home: Node3D = null
		for room: String in rooms:
			if room.begins_with("exterior:"):
				var ext_marker := StringName(room.substr(9))
				route.append(level.marker(&"exterior", ext_marker))
				if home == null and outdoor != null:
					home = outdoor.marker_node(ext_marker)
			else:
				route.append(level.marker(StringName(room), marker_name))
				if home == null:
					home = level.get_node(room) as Node3D
		if home == null:
			home = self
		var is_guard_post: bool = route.size() == 1
		if is_guard_post and not hostage_spots.is_empty():
			route[0] = _resolve_hostage_guard_post(route[0], hostage_spots)
		var p_size: int = int(plan["size"])
		var base_size: int = int(plan["base_size"])
		var use_shock_all: bool = bool(plan["shock_guard"])
		var base_shield: bool = bool(plan["personal_shield"])
		var promoted_shield: bool = bool(plan["promoted_lead_shield"])
		var base_role: String = str(plan.get("combat_role", JaffaAI.ROLE_TROOPER))
		var lead_role: String = str(plan.get("lead_role", ""))
		var boss_name_text: String = str(plan.get("boss_name", ""))
		for n: int in range(p_size):
			var assigned_role: String = lead_role if (n == 0 and not lead_role.is_empty()) else base_role
			var is_boss_unit: bool = assigned_role == JaffaAI.ROLE_GOAULD_LORD
			var use_shock: bool = use_shock_all or (promoted_shield and n == 0)
			var scene_path := GOAULD_LORD if is_boss_unit else (SHOCK_JAFFA if use_shock else JAFFA)
			var jaffa := load(scene_path).instantiate() as JaffaAI
			jaffa.name = "Jaffa_P%d_%d" % [p, n]
			# Rank 0 leads and suppresses; later ranks take marker cover when engaged.
			jaffa.formation_rank = n
			jaffa.combat_role = assigned_role
			if is_boss_unit and not boss_name_text.is_empty():
				jaffa.boss_display_name = boss_name_text
			if is_boss_unit or ((base_shield or promoted_shield) and n == 0):
				jaffa.has_personal_shield = true
			if notice_scale != 1.0:
				jaffa.notice_time_near *= notice_scale
				jaffa.notice_time_far *= notice_scale
			var world_spot: Vector3
			if is_guard_post:
				var lateral := (float(n) - float(p_size - 1) * 0.5) * 1.9 if p_size > 1 else 0.0
				var cand := route[0] + home.global_basis.x * lateral
				var snap := NavigationServer3D.map_get_closest_point(level.navigation_map, cand)
				world_spot = snap if snap.distance_to(cand) <= 0.6 else route[0]
			elif n < base_size:
				world_spot = route[0] + home.global_basis.z * -1.2 * n
			else:
				var candidate := route[0] + home.global_basis.x * (1.15 if n % 2 == 0 else -1.15) + home.global_basis.z * -0.9
				world_spot = NavigationServer3D.map_get_closest_point(level.navigation_map, candidate)
			jaffa.position = enemies.to_local(world_spot)
			jaffa.position.y += 0.05
			if is_guard_post:
				var watch_dir := -home.global_basis.z
				watch_dir.y = 0.0
				if watch_dir.length_squared() > 0.01:
					jaffa.rotation.y = atan2(-watch_dir.x, -watch_dir.z) - global_rotation.y
			enemies.add_child(jaffa, true)
			var guard_route: Array[Vector3] = []
			if is_guard_post:
				guard_route.append(world_spot)
			else:
				guard_route = route
			jaffa.start_patrol(guard_route)


func _show_objective(_index: int) -> void:
	if hud == null:
		return
	var objective := objectives.current()
	if objective == null:
		hud.update_objective("ALL OBJECTIVES COMPLETE", Color(0.3, 1.0, 0.5))
	else:
		var total := maxi(1, objectives.enabled_count())
		var current_num := mini(total, objectives.completed_count() + 1)
		var text: String = objective.text
		if objective.kind == "extract":
			if session != null:
				text = "RALLY AT SITE STARGATE DHD TO UNLOCK RETURN DIAL (ALL STANDING OFFWORLD)"
			else:
				text = "%s (STANDALONE — RALLY ENDS MISSION)" % objective.text
		hud.update_objective(
			"OBJECTIVE %d/%d: %s" % [current_num, total, text],
			Color(0.3, 1.0, 0.5) if objective.kind == "extract" else Color(0.4, 0.9, 1.0)
		)


func _record_objective_timeline(new_index: int) -> void:
	if multiplayer.is_server() and session != null:
		if new_index > 0 and session.has_method(&"mark_discovery_beat"):
			session.call(&"mark_discovery_beat", "objective_%d" % new_index)
		if session.has_method(&"record_timeline_event"):
			session.call(&"record_timeline_event", "objective_progress", {
				"index": new_index,
				"completed": objectives.completed_count(),
				"total": objectives.enabled_count()
			})


func _on_objectives_completed() -> void:
	if mission_result >= 0:
		return
	if session != null:
		if multiplayer.is_server():
			if session.has_method(&"mark_discovery_beat"):
				session.call(&"mark_discovery_beat", "objectives_completed")
			if session.has_method(&"mark_extraction_started"):
				session.call(&"mark_extraction_started")
			if session.has_method(&"record_timeline_event"):
				session.call(&"record_timeline_event", "objectives_completed", {
					"completed": objectives.completed_count(),
					"total": objectives.enabled_count()
				})
		_bind_dialing_and_gate()
		if dialing_console != null:
			if hud != null:
				hud.update_objective(
					"OBJECTIVES COMPLETE — DIAL EARTH AT OFFWORLD DHD & TRANSMIT GDO IDC",
					Color(0.3, 1.0, 0.5)
				)
			if multiplayer.is_server() and session.has_method(&"publish_withdrawal_status"):
				session.call(&"publish_withdrawal_status", true)
			return
		if stargate_mesh == null and definition != null and definition.return_mode == "direct_extract":
			if hud != null:
				hud.update_objective(
					"OBJECTIVES & EXTRACTION COMPLETE — RETURNING TO SGC DEBRIEF",
					Color(0.3, 1.0, 0.5)
				)
			if multiplayer.is_server() and session.has_method(&"complete_direct_extract_return"):
				session.call(&"complete_direct_extract_return", self)
			return
		if hud != null:
			hud.update_objective(
				"STARGATE OPEN FOR HOME — STEP THROUGH EVENT HORIZON",
				Color(0.3, 1.0, 0.5)
			)
		if multiplayer.is_server():
			_open_return_gate()
			if session.has_method(&"publish_withdrawal_status"):
				session.call(&"publish_withdrawal_status")
		return
	if multiplayer.is_server():
		conclude(true)


func _open_return_gate() -> void:
	if stargate_mesh == null or not multiplayer.is_server():
		return
	if stargate_mesh.current_state == StargateRing.GateState.ACTIVE and stargate_mesh.direction == StargateRing.GateDirection.INBOUND:
		stargate_mesh.close_wormhole()
	if stargate_mesh.current_state == StargateRing.GateState.INACTIVE:
		stargate_mesh.reserve_connection(false)
	stargate_mesh.authorize_extraction()
	if stargate_mesh.current_state == StargateRing.GateState.DIALING:
		for i in range(stargate_mesh.locked_chevrons_count + 1, stargate_mesh.max_chevrons + 1):
			stargate_mesh.lock_chevron(i)


func hostiles_eliminated_count() -> int:
	var hostiles := alert.reinforcements_spawned if alert != null else 0
	if _patrols_spawned > 0:
		hostiles += _patrols_spawned
	elif definition != null:
		for patrol in definition.patrols:
			hostiles += patrol.size
	return maxi(0, hostiles - hostiles_alive())


func alert_summary() -> String:
	if alert == null:
		return "UNDETECTED"
	if alert.is_raised():
		return "ALARM RAISED"
	if alert.spotted:
		return "SPOTTED, NO ALARM"
	return "UNDETECTED"


@rpc("authority", "call_local", "reliable")
func sync_mission_result(victory: bool) -> void:
	if mission_result >= 0:
		return
	if hud != null:
		hud.total_kills = hostiles_eliminated_count()
	super.sync_mission_result(victory)
	objectives.set_physics_process(false)
	alert.set_physics_process(false)
	events.stop()
	_show_debrief(victory)


func _show_debrief(victory: bool) -> void:
	var expired := events.timer_state == MissionEvents.TimerState.EXPIRED
	if expired:
		get_tree().paused = false
	if hud != null:
		var is_rescue: bool = definition != null and definition.has_rescue_survivor()
		var title_text: String = (
			("RESCUE SUCCESSFUL" if is_rescue else "EXTRACTION SUCCESSFUL")
			if victory
			else ("RESCUE FAILED" if is_rescue else "MISSION FAILED")
		)
		var subtitle_text: String
		var status_detail: String
		if victory:
			subtitle_text = (
				"SURVIVOR RECOVERED — STANDING OPERATIVES AND LT. VANCE EXTRACTED"
				if is_rescue
				else "OBJECTIVE COMPLETE — STANDING OPERATIVES EXTRACTED"
			)
			status_detail = "SURVIVOR SAFE AT EXTRACTION" if is_rescue else "STANDING OPERATIVES EXTRACTED"
		elif not failure_reason.is_empty():
			subtitle_text = failure_reason
			status_detail = failure_reason
		elif expired:
			subtitle_text = "EXTRACTION WINDOW EXPIRED"
			status_detail = "EXTRACTION WINDOW EXPIRED"
		else:
			subtitle_text = "ALL OPERATIVES DOWN — MISSION ABORTED"
			status_detail = "SQUAD COMPROMISED"
		hud.set_debrief(
			{
				"title": title_text,
				"subtitle": subtitle_text,
				"objectives": "OBJECTIVES COMPLETE: %d / %d" % [
					objectives.completed_count(), objectives.enabled_count()
				],
				"squad": "OPERATIVES STANDING: %d" % objectives.standing().size(),
				"status": "STATUS: %s — %s" % [status_detail, alert_summary()],
				"leave": "LEAVE MISSION"
			}
		)


@rpc("authority", "call_local", "reliable")
func sync_failure_reason(reason: String) -> void:
	failure_reason = reason


@rpc("any_peer", "call_remote", "reliable")
func request_room_snapshot() -> void:
	if multiplayer.is_server() and not failure_reason.is_empty():
		sync_failure_reason.rpc_id(multiplayer.get_remote_sender_id(), failure_reason)
	super.request_room_snapshot()


## Late joiners only need the result here; doors and objectives send their own snapshots.
@rpc("authority", "call_remote", "reliable")
func sync_room_snapshot(
	_doors: bool, _shutters: bool, _alarm: bool, result: int, _control_closed: bool = false
) -> void:
	if result >= 0:
		sync_mission_result(result == 1)


func _setup_sector_shrouds() -> void:
	pass


func get_current_sector(pos: Vector3) -> String:
	for item in level.layout.instances:
		var module := level.get_node_or_null(str(item.id)) as Node3D
		if module != null and item.module.occupied.has_point(module.to_local(pos)):
			return str(item.id).to_upper()
	if outdoor != null and outdoor.contains_point(pos):
		return outdoor.exterior_sector_id
	return SECTOR_UNKNOWN


const SECTOR_DISPLAY_NAMES: Dictionary = {
	"GATE": "STARGATE ARRIVAL CHAMBER",
	"APPROACH": "CHECKPOINT APPROACH (GUARDED)",
	"APPROACH2": "CHECKPOINT APPROACH (GUARDED)",
	"CHECKPOINT": "SECURITY CHECKPOINT",
	"SERVICE": "SERVICE CORRIDOR (QUIET)",
	"SERVICE2": "SERVICE CORRIDOR (QUIET)",
	"SVC_ADAPTER": "SERVICE PASSAGE (QUIET)",
	"STORES": "STORES JUNCTION",
	"MAINT": "MAINTENANCE -> GENERATOR",
	"GENERATOR": "NAQUADAH GENERATOR ROOM",
	"INNER": "INNER JUNCTION (RAMP TO UPPER DECK)",
	"RAMP": "ASCENT RAMP -> UPPER COMMAND",
	"UP_HALL": "UPPER COMMAND HALL",
	"CMD_ANTECHAMBER": "COMMAND ANTECHAMBER",
	"CMD_COMMAND": "UPPER COMMAND ROOM",
	"CMD_OBSERVATION": "OBSERVATION DECK",
	"RING_LOWER": "LOWER RING CHAMBER",
	"RING_UPPER": "UPPER RING CHAMBER",
	"EXTRACT_HUB": "EXTRACTION HUB",
	"WEST_HALL": "STORAGE APPROACH CORRIDOR",
	"CARGO_BAY": "ALPHA SITE CARGO BAY",
	"BARRACKS": "PERSONNEL QUARTERS",
	"INNER_HUB": "INNER JUNCTION",
	"GATE_CHECK": "GATE CHECKPOINT",
	"HUB": "CENTRAL HUB",
	"EAST_HALL": "EAST CORRIDOR",
	"SOUTH_HALL": "SOUTH CORRIDOR"
}


func get_sector_display_name(sector_id: String) -> String:
	if SECTOR_DISPLAY_NAMES.has(sector_id):
		return str(SECTOR_DISPLAY_NAMES[sector_id])
	return sector_id.replace("_", " ")


## View-only: the level preview's ambient light. Roofs stay on for the operative camera.
func _add_presentation() -> void:
	var settings := Environment.new()
	if outdoor != null:
		var sky := Sky.new()
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.24, 0.44, 0.68)
		sky_mat.sky_horizon_color = Color(0.68, 0.77, 0.84)
		sky_mat.ground_horizon_color = Color(0.36, 0.34, 0.28)
		sky_mat.ground_bottom_color = Color(0.20, 0.22, 0.16)
		sky.sky_material = sky_mat
		settings.background_mode = Environment.BG_SKY
		settings.sky = sky
		settings.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		settings.ambient_light_energy = 0.75
	else:
		settings.background_mode = Environment.BG_COLOR
		settings.background_color = Color(0.05, 0.06, 0.08)
		settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		settings.ambient_light_color = Color.WHITE
		settings.ambient_light_energy = 0.8
		var palette := LevelThemeResolver.lighting(level.layout)
		if palette != null:
			settings.ambient_light_color = palette.ambient_color
			settings.ambient_light_energy = palette.ambient_energy
	settings.tonemap_mode = Environment.TONE_MAPPER_ACES
	settings.tonemap_white = 4.0
	settings.glow_enabled = true
	settings.glow_hdr_threshold = 2.2 if level.find_child("Rings", true, false) is TransportRings else 1.45
	settings.glow_intensity = 0.38
	var environment := WorldEnvironment.new()
	environment.environment = settings
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -25, 0)
	if outdoor != null:
		sun.shadow_enabled = true
		sun.light_energy = 1.05
	else:
		sun.light_energy = 0.36
		var sun_palette := LevelThemeResolver.lighting(level.layout)
		if sun_palette != null and level.layout.default_theme == &"goauld":
			sun.light_color = Color(0.95, 0.84, 0.68)
	add_child(sun)
	_spawn_v3_lights_and_probes()
	_setup_ambience()


func _spawn_v3_lights_and_probes() -> void:
	if level == null or level.layout == null or level.layout.instances.is_empty():
		return
	var lights_root := Node3D.new()
	lights_root.name = "PresentationLights"
	add_child(lights_root)
	var min_pt := Vector3(INF, INF, INF)
	var max_pt := Vector3(-INF, -INF, -INF)
	var shadow_count := 0
	var probe_origin := Vector3.ZERO
	var has_probe_origin := false
	for item: LevelModuleInstance in level.layout.instances:
		if item == null or item.module == null or not level.layout.decks.has(str(item.deck)):
			continue
		var deck_y := float(level.layout.decks[str(item.deck)])
		var xform := item.placement(deck_y)
		var size := item.module.occupied.size
		var world_aabb := xform * item.module.occupied
		var light_y := deck_y + clampf(size.y * 0.55, 2.72, 5.2)
		var center := Vector3(world_aabb.get_center().x, light_y, world_aabb.get_center().z)
		min_pt = min_pt.min(world_aabb.position)
		max_pt = max_pt.max(world_aabb.end)
		var palette := LevelThemeResolver.lighting(level.layout, item)
		var base_color: Color = palette.fixture_color if palette != null else Color(0.95, 0.94, 0.90)
		var base_energy: float = palette.fixture_energy if palette != null else 1.25
		var is_hero_span := maxf(size.x, size.z) >= 15.0 or size.y >= 6.0
		var fixture := OmniLight3D.new()
		fixture.name = "Fixture_%s" % str(item.id)
		fixture.position = center
		fixture.light_color = base_color
		fixture.light_energy = base_energy * (1.25 if is_hero_span else 1.0)
		fixture.omni_range = clampf(maxf(size.x, size.z) * 0.95 + 3.5, 9.0, 26.0)
		fixture.omni_attenuation = 1.25
		var is_chamber := ("chamber" in item.module.tags) or maxf(size.x, size.z) >= 7.5
		if is_chamber and not has_probe_origin:
			probe_origin = Vector3(world_aabb.get_center().x, deck_y + 1.8, world_aabb.get_center().z)
			has_probe_origin = true
		if is_chamber and shadow_count < 4:
			fixture.shadow_enabled = true
			fixture.shadow_bias = 0.08
			shadow_count += 1
		lights_root.add_child(fixture)
		if maxf(world_aabb.size.x, world_aabb.size.z) >= 20.0:
			var long_axis := (
				Vector3(world_aabb.size.x * 0.28, 0.0, 0.0)
				if world_aabb.size.x >= world_aabb.size.z
				else Vector3(0.0, 0.0, world_aabb.size.z * 0.28)
			)
			for fill_idx: int in range(2):
				var sign_f := -1.0 if fill_idx == 0 else 1.0
				var fill := OmniLight3D.new()
				fill.name = "Fixture_%s_Fill%d" % [str(item.id), fill_idx]
				fill.position = center + long_axis * sign_f
				fill.light_color = base_color
				fill.light_energy = base_energy * 0.85
				fill.omni_range = 18.0
				fill.omni_attenuation = 1.35
				lights_root.add_child(fill)
	if not is_finite(min_pt.x):
		return
	var span := max_pt - min_pt
	var probe := ReflectionProbe.new()
	probe.name = "MissionReflectionProbe"
	probe.position = probe_origin if has_probe_origin else (min_pt + max_pt) * 0.5
	probe.size = Vector3(maxf(span.x + 12.0, 28.0), maxf(span.y + 8.0, 14.0), maxf(span.z + 12.0, 28.0))
	probe.interior = outdoor == null
	probe.box_projection = outdoor == null
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	if outdoor == null:
		probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		probe.ambient_color = Color(0.22, 0.19, 0.16)
		probe.ambient_color_energy = 0.45
	else:
		probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	probe.intensity = 0.95
	add_child(probe)


func _setup_ambience() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var amb_path := "res://audio/amb_sgc_hum.wav"
	if outdoor != null:
		amb_path = "res://audio/amb_offworld_wind.wav"
	elif level != null and level.layout != null and level.layout.default_theme == &"goauld":
		amb_path = "res://audio/amb_goauld_drone.wav"
	if not ResourceLoader.exists(amb_path):
		return
	var stream := load(amb_path) as AudioStreamWAV
	if stream == null:
		return
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = maxi(1, int(roundi(stream.get_length() * float(stream.mix_rate))))
	var amb := AudioStreamPlayer.new()
	amb.name = "MissionAmbience"
	amb.stream = stream
	amb.volume_db = -10.0
	if AudioServer.get_bus_index("Ambience") != -1:
		amb.bus = &"Ambience"
	amb.autoplay = true
	add_child(amb)


func _squad() -> SGCSquadManager:
	return (Engine.get_main_loop() as SceneTree).root.get_node("SquadManager") as SGCSquadManager
