class_name MissionObjectives
extends Node
## Host-owned sequential objective progression for a modular level. The server decides
## every completion; clients receive the index of the active objective and a snapshot on
## joining. Objectives before `index` are complete; `index == size` means all are.
signal objective_changed(index: int)
signal objective_enabled(objective_id: StringName)
signal completed
var definition: MissionDefinition
var level: LevelAssembly
var players: Node
var index := 0
var enabled: Array[bool] = []
var completed_mask := 0
var beacon: MeshInstance3D
var beacon_label: Label3D
## Optional mission-owned admission check, evaluated before accepting a completion.
var advancement_allowed: Callable
## Optional mission-owned gate for extract completion (e.g. protected survivor arrival).
var extraction_allowed: Callable
var _destructibles: Dictionary = {}


func setup(mission: MissionDefinition, assembly: LevelAssembly, players_container: Node) -> void:
	definition = mission
	level = assembly
	players = players_container
	enabled.clear()
	completed_mask = 0
	_destructibles.clear()
	for objective in definition.objectives:
		enabled.append(objective != null and objective.initially_enabled)
		if objective.kind == "interact" and objective.attachment != &"":
			var station := MissionInteractable.new()
			station.name = "MissionInteract"
			station.objectives = self
			station.objective = objective
			_attachment_node(objective).add_child(station)
		elif objective.kind == "destructible":
			var target := MissionDestructibleTarget.new()
			target.name = "MissionDestructible"
			target.objectives = self
			target.objective = objective
			_attachment_node(objective).add_child(target)
			_destructibles[objective.id] = target
	index = _resolve_active_index()
	_build_beacon()
	_show()
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_snapshot.rpc_id(1)


func rebind_definition(mission: MissionDefinition) -> void:
	definition = mission
	enabled.clear()
	completed_mask = 0
	if definition != null:
		for objective: MissionObjective in definition.objectives:
			enabled.append(objective != null and objective.initially_enabled)
			if objective != null and objective.kind == "interact" and objective.attachment != &"":
				var att_node: Node3D = _attachment_node(objective)
				var station := att_node.get_node_or_null("MissionInteract") as MissionInteractable if att_node != null else null
				if station != null:
					station.objective = objective
			elif objective != null and objective.kind == "destructible":
				var att_dest: Node3D = _attachment_node(objective)
				var dtarget := att_dest.get_node_or_null("MissionDestructible") as MissionDestructibleTarget if att_dest != null else null
				if dtarget != null:
					dtarget.objective = objective
					dtarget.refresh()
	index = _resolve_active_index()
	_show()


func is_objective_enabled(idx: int) -> bool:
	return idx >= 0 and idx < enabled.size() and enabled[idx]


func is_objective_completed(idx: int) -> bool:
	return idx >= 0 and idx < definition.objectives.size() and (completed_mask & (1 << idx)) != 0


func enabled_count() -> int:
	return enabled.count(true)


func completed_count() -> int:
	if definition == null:
		return 0
	var done := 0
	for i in range(definition.objectives.size()):
		if is_objective_enabled(i) and is_objective_completed(i):
			done += 1
	return done


func _valid_mask() -> int:
	return (1 << definition.objectives.size()) - 1 if definition != null else 0


func _enabled_mask() -> int:
	var bits := 0
	for i in range(enabled.size()):
		if enabled[i]:
			bits |= 1 << i
	return bits


func _resolve_active_index_for(enabled_bits: int, completed_bits: int) -> int:
	if definition == null:
		return 0
	for i in range(definition.objectives.size()):
		var bit := 1 << i
		if (enabled_bits & bit) != 0 and (completed_bits & bit) == 0:
			return i
	return definition.objectives.size()


func _resolve_active_index() -> int:
	return _resolve_active_index_for(_enabled_mask(), completed_mask)


func enable_objective(objective_id: StringName) -> bool:
	if not multiplayer.is_server() or definition == null or is_complete():
		return false
	for i in range(definition.objectives.size()):
		var obj := definition.objectives[i]
		if obj != null and obj.id == objective_id:
			if enabled[i] or is_objective_completed(i):
				return false
			var next_enabled := _enabled_mask() | (1 << i)
			var next_index := _resolve_active_index_for(next_enabled, completed_mask)
			SGCNetworkManager.mission_rpc(self, &"sync_state", [next_index, next_enabled, completed_mask])
			sync_state(next_index, next_enabled, completed_mask)
			return true
	return false


func current() -> MissionObjective:
	return definition.objectives[index] if index < definition.objectives.size() else null


func is_complete() -> bool:
	return definition != null and index >= definition.objectives.size()


func position_of(objective: MissionObjective) -> Vector3:
	if objective.attachment != &"":
		return _attachment_node(objective).global_position
	if objective.id == &"recover_transponder":
		var mission := MissionWorld.of(self)
		var pickups: Node = mission.get_node_or_null("Pickups") if mission != null else null
		if pickups != null:
			for child: Node in pickups.get_children():
				var xpdr := child as Node3D
				if xpdr != null and not bool(xpdr.get(&"is_recovered")):
					return xpdr.global_position
	if objective.marker == &"":
		return (level.get_node(str(objective.room)) as Node3D).global_position
	return level.marker(objective.room, objective.marker)


func _attachment_node(objective: MissionObjective) -> Node3D:
	return (
		level
		. get_node(str(objective.room))
		. get_node(LevelRoomComposer.node_path(definition.attachment(objective)))
	)


## Operatives able to act: alive and not downed.
func standing() -> Array[PlayerController3D]:
	var result: Array[PlayerController3D] = []
	for child in players.get_children():
		var player := child as PlayerController3D
		if player != null and player.health_component != null:
			if not player.health_component.is_dead and not player.health_component.is_downed:
				result.append(player)
	return result


func inside(player: Node3D, objective: MissionObjective) -> bool:
	if objective.marker == &"" and objective.attachment == &"":
		var module := level.get_node(str(objective.room)) as Node3D
		var bounds := level.layout.instance(objective.room).module.occupied
		return bounds.has_point(module.to_local(player.global_position))
	var offset := player.global_position - position_of(objective)
	return Vector2(offset.x, offset.z).length() <= objective.radius and absf(offset.y) < 2.0


func _physics_process(_delta: float) -> void:
	if definition == null or not multiplayer.is_server() or is_complete():
		return
	var objective := current()
	var present := 0
	var human_present := 0
	var squad := standing()
	for player in squad:
		if inside(player, objective):
			present += 1
			if player.squad_slot_id < 0 or player.controller_peer() > 0: human_present += 1
	if objective.kind == "reach" and human_present > 0:
		_advance(index)
	elif objective.kind == "extract" and human_present > 0 and present == squad.size():
		if not extraction_allowed.is_valid() or bool(extraction_allowed.call(objective)):
			_advance(index)


## Called by the objective's station after the server validated the operative.
func complete_interaction(objective: MissionObjective) -> bool:
	return objective != null and objective == current() and _advance(index)


## Called on server when a destructible target reaches 0 hull.
func complete_destructible(objective: MissionObjective) -> bool:
	return objective != null and objective == current() and _advance(index)


func destructible_target(objective_id: StringName) -> MissionDestructibleTarget:
	return _destructibles.get(objective_id, null) as MissionDestructibleTarget


func complete_by_id(objective_id: StringName) -> bool:
	if not multiplayer.is_server() or definition == null or is_complete() or objective_id == &"":
		return false
	for i: int in range(definition.objectives.size()):
		var obj := definition.objectives[i]
		if obj == null or obj.id != objective_id or obj.kind == "extract":
			continue
		if not is_objective_enabled(i) or is_objective_completed(i):
			return false
		if advancement_allowed.is_valid() and not advancement_allowed.call():
			return false
		var next_completed := completed_mask | (1 << i)
		var enabled_bits := _enabled_mask()
		var next := _resolve_active_index_for(enabled_bits, next_completed)
		SGCNetworkManager.mission_rpc(self, &"sync_state", [next, enabled_bits, next_completed])
		sync_state(next, enabled_bits, next_completed)
		return true
	return false


## Called on server when an operative establishes contact with a rescue target.
func complete_rescue_contact(objective_id: StringName = &"") -> bool:
	var objective := current()
	if objective == null or objective.kind != "rescue_contact":
		return false
	if objective_id != &"" and objective.id != objective_id:
		return false
	return _advance(index)


func _advance(expected: int) -> bool:
	if not multiplayer.is_server() or expected != index or is_complete():
		return false
	if not is_objective_enabled(expected) or is_objective_completed(expected):
		return false
	if advancement_allowed.is_valid() and not advancement_allowed.call():
		return false
	var next_completed := completed_mask | (1 << expected)
	var enabled_bits := _enabled_mask()
	var next := _resolve_active_index_for(enabled_bits, next_completed)
	SGCNetworkManager.mission_rpc(self, &"sync_state", [next, enabled_bits, next_completed])
	sync_state(next, enabled_bits, next_completed)
	return true


@rpc("authority", "call_local", "reliable")
func sync_state(value: int, enabled_bits: int = -1, completed_bits: int = -1) -> void:
	# Monotonic: a snapshot crossing a live update, or a repeat, cannot undo completed/enabled bits.
	if definition == null:
		return
	if enabled_bits < 0:
		if value <= index or value > definition.objectives.size():
			return
		var prev_done := is_complete()
		for i in range(value):
			if is_objective_enabled(i):
				completed_mask |= 1 << i
		index = maxi(value, _resolve_active_index())
		_show()
		objective_changed.emit(index)
		if is_complete() and not prev_done:
			completed.emit()
		return
	var valid := _valid_mask()
	var incoming_enabled := enabled_bits & valid
	var incoming_completed := completed_bits & valid
	var prev_enabled := _enabled_mask()
	var prev_completed := completed_mask
	var prev_index := index
	var prev_complete := is_complete()
	var newly_enabled: Array[StringName] = []
	for i in range(definition.objectives.size()):
		var bit := 1 << i
		if (incoming_enabled & bit) != 0 and not enabled[i]:
			enabled[i] = true
			newly_enabled.append(definition.objectives[i].id)
	completed_mask |= incoming_completed
	var next_index := _resolve_active_index()
	if _enabled_mask() == prev_enabled and completed_mask == prev_completed and next_index == prev_index:
		return
	index = next_index
	_show()
	for obj_id: StringName in newly_enabled:
		objective_enabled.emit(obj_id)
	objective_changed.emit(index)
	if is_complete() and not prev_complete:
		completed.emit()


@rpc("any_peer", "call_remote", "reliable")
func request_snapshot() -> void:
	if multiplayer.is_server():
		sync_state.rpc_id(multiplayer.get_remote_sender_id(), index, _enabled_mask(), completed_mask)


func _build_beacon() -> void:
	beacon = MeshInstance3D.new()
	beacon.name = "ObjectiveBeacon"
	var mesh := CylinderMesh.new()
	mesh.height = 0.06
	beacon.mesh = mesh
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beacon.material_override = material
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	level.add_child(beacon)
	beacon_label = Label3D.new()
	beacon_label.position = Vector3(0, 2.4, 0)
	beacon_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	beacon_label.font_size = 28
	beacon_label.outline_size = 6
	beacon_label.no_depth_test = false
	beacon.add_child(beacon_label)
	var bindings := get_node_or_null("/root/KeybindingManager")
	if bindings != null and bindings.has_method(&"bind_waypoint_label"):
		bindings.call(&"bind_waypoint_label", self, beacon_label)


## Floor ring + through-wall label on the active objective (interact, destructible, reach, or extract).
func _show() -> void:
	for dt: Variant in _destructibles.values():
		if is_instance_valid(dt) and dt is MissionDestructibleTarget:
			(dt as MissionDestructibleTarget).refresh()
	var objective := current()
	beacon.visible = objective != null
	if not beacon.visible:
		return
	var extraction := objective.kind == "extract"
	var interaction := objective.kind == "interact"
	var destructible := objective.kind == "destructible"
	var rescue := objective.kind == "rescue_contact"
	var mesh := beacon.mesh as CylinderMesh
	var radius: float = 1.35 if (interaction or destructible) else objective.radius
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	var colour := (
		Color(0.2, 1.0, 0.4)
		if extraction
		else (
			Color(1.0, 0.36, 0.18)
			if destructible
			else (
				Color(1.0, 0.78, 0.25)
				if (interaction or rescue)
				else Color(0.3, 0.8, 1.0)
			)
		)
	)
	(beacon.material_override as StandardMaterial3D).albedo_color = Color(colour, 0.3)
	# Destructible targets already render a unified HullLabel above the active prop.
	beacon_label.visible = not destructible
	if extraction:
		beacon_label.text = "EXTRACTION — DHD" if objective.attachment == &"dialling" else "EXTRACTION"
	elif destructible:
		beacon_label.text = objective.prompt.to_upper() if not objective.prompt.is_empty() else "DESTROY TARGET"
	elif rescue:
		beacon_label.text = "RESCUE CONTACT"
	elif interaction:
		beacon_label.text = objective.prompt.to_upper() if not objective.prompt.is_empty() else "OBJECTIVE"
	else:
		beacon_label.text = "OBJECTIVE"
	beacon_label.modulate = colour
	var pos := position_of(objective)
	beacon.global_position = Vector3(pos.x, pos.y + (0.05 if not (interaction or destructible) else 0.0), pos.z)
