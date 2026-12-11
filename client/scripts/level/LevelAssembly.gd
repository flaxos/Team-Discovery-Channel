@tool
class_name LevelAssembly
extends Node3D
signal navigation_ready
signal _step_tick
@export var layout: LevelLayout
@export var moving_instance: StringName
@export var moving_socket: StringName
@export var target_instance: StringName
@export var target_socket: StringName
@export var capture_destination: String = ""
@export var discard_uncaptured_edits: bool = false
## Optional exterior doorway declarations ("<instance_id>/<socket_id>"), registered by a sibling
## OutdoorBoundary before baking. Interior enclosure validation still runs on the sealed interior
## first; declared exterior portals are opened only after enclosure checks pass.
@export var exterior_portals: PackedStringArray = PackedStringArray()
@export_tool_button("Snap sockets (capture to save)") var snap_action: Callable = snap_selected
@export_tool_button("Capture placed modules") var capture_action: Callable = capture
@export_tool_button("Rebuild from layout") var rebuild_action: Callable = rebuild
@export_tool_button("Validate and bake") var validate_action: Callable = validate_and_bake
var navigation_map: RID
var navigation: NavigationRegion3D
var ready_for_navigation := false
var bake_finished := false
var last_errors := PackedStringArray()
## Optional exterior marker resolver registered by a sibling OutdoorBoundary (`marker_id -> Vector3`).
var exterior_marker_resolver: Callable
var _exterior_portal_doors: Dictionary = {}
var _exiting: bool = false


func _enter_tree() -> void:
	_exiting = false
	set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_step_tick.emit()


func _is_tearing_down() -> bool:
	if _exiting or not is_inside_tree():
		return true
	var cur: Node = self
	while cur != null:
		if cur.is_queued_for_deletion():
			return true
		cur = cur.get_parent()
	return false


func register_exterior_portal(
	instance_id: StringName, socket_id: StringName, mount_door: bool = true
) -> void:
	var key := "%s/%s" % [instance_id, socket_id]
	if not exterior_portals.has(key):
		exterior_portals.append(key)
	_exterior_portal_doors[key] = mount_door


func has_exterior_portals() -> bool:
	return not exterior_portals.is_empty()


func exterior_door(instance_id: StringName, socket_id: StringName) -> ModularDoor:
	return get_node_or_null("ExteriorDoor_%s_%s" % [instance_id, socket_id]) as ModularDoor


func exterior_door_nodes() -> Array[ModularDoor]:
	var doors: Array[ModularDoor] = []
	for raw_key: String in exterior_portals:
		var parts := raw_key.split("/")
		if parts.size() != 2 or parts[0].is_empty() or parts[1].is_empty():
			continue
		var door := exterior_door(StringName(parts[0]), StringName(parts[1]))
		if door != null:
			doors.append(door)
	return doors


func _ready() -> void:
	# Portal caps are derived from saved connections, not editable scene internals.
	if layout != null and LevelLayoutValidator.validate(layout, false).is_empty():
		for item in layout.instances:
			var module := get_node_or_null(str(item.id)) as LevelModule
			if module != null:
				for socket in item.module.sockets:
					module.set_portal(socket.id, false)
		for connection in layout.connections:
			var a := get_node_or_null(str(connection.from_instance)) as LevelModule
			var b := get_node_or_null(str(connection.to_instance)) as LevelModule
			if a != null:
				a.set_portal(connection.from_socket, true)
			if b != null:
				b.set_portal(connection.to_socket, true)
	if not Engine.is_editor_hint():
		if layout != null:
			validate_and_bake()
		else:
			ready_for_navigation = false
			report(PackedStringArray(["LevelAssembly has no LevelLayout"]))
			bake_finished = true
			navigation_ready.emit()


func report(errors: PackedStringArray) -> void:
	last_errors = errors
	for error in errors:
		push_warning(error)


func rebuild() -> void:
	if get_child_count() > 0 and not discard_uncaptured_edits:
		report(
			PackedStringArray(
				["Capture edits first, or explicitly enable discard_uncaptured_edits"]
			)
		)
		return
	var errors := LevelLayoutValidator.validate(layout, false)
	if not errors.is_empty():
		report(errors)
		return
	for child in get_children():
		remove_child(child)
		child.free()
	navigation = null
	ready_for_navigation = false
	bake_finished = false
	LevelAssembler.assemble(layout, self)
	discard_uncaptured_edits = false


func capture() -> void:
	if capture_destination.is_empty():
		report(PackedStringArray(["Set explicit capture_destination .tres path"]))
		return
	var candidate := layout.duplicate(true) as LevelLayout if layout != null else LevelLayout.new()
	candidate.instances.clear()
	for child in get_children():
		if not child is LevelModule:
			continue
		var node := child as LevelModule
		var previous := layout.instance(node.instance_id) if layout != null else null
		var item := (
			previous.duplicate() as LevelModuleInstance
			if previous != null
			else LevelModuleInstance.new()
		)
		item.id = node.instance_id
		item.module = node.definition
		item.deck = node.deck
		item.position = Vector2(node.position.x, node.position.z)
		item.quarter_turn = posmod(roundi(node.rotation.y / (PI / 2)), 4)
		if (
			not candidate.decks.has(str(item.deck))
			or absf(node.position.y - float(candidate.decks[str(item.deck)])) > 0.001
			or node.scale.distance_to(Vector3.ONE) > 0.001
			or absf(node.rotation.x) > 0.001
			or absf(node.rotation.z) > 0.001
			or absf(angle_difference(node.rotation.y, item.quarter_turn * PI / 2)) > 0.001
		):
			report(PackedStringArray(["Unsupported manual transform: " + str(item.id)]))
			return
		item.available_sockets = node.available_sockets.duplicate()
		item.socket_decks = node.socket_decks.duplicate()
		candidate.instances.append(item)
	var errors := LevelLayoutValidator.validate(candidate, false)
	if not errors.is_empty():
		report(errors)
		return
	if ResourceSaver.save(candidate, capture_destination) != OK:
		report(PackedStringArray(["Could not save capture"]))
		return
	layout = candidate
	for child in get_children():
		if child is LevelModule:
			child.name = str(child.instance_id)
	report(PackedStringArray())


func snap_selected() -> void:
	# Capture new manual modules first; snapping updates the layout and its scene view.
	var errors := LevelAssembler.snap(
		layout, moving_instance, moving_socket, target_instance, target_socket
	)
	if not errors.is_empty():
		report(errors)
		return
	var node := get_node_or_null(str(moving_instance)) as LevelModule
	if node != null:
		node.transform = layout.instance(moving_instance).placement(
			float(layout.decks[str(node.deck)])
		)
	for c in layout.connections:
		var a := get_node_or_null(str(c.from_instance)) as LevelModule
		var b := get_node_or_null(str(c.to_instance)) as LevelModule
		if a != null:
			a.set_portal(c.from_socket, true)
		if b != null:
			b.set_portal(c.to_socket, true)
	report(errors)


func validate_and_bake() -> void:
	ready_for_navigation = false
	bake_finished = false
	if _is_tearing_down():
		return
	var errors := LevelLayoutValidator.validate(layout, true, exterior_portals)
	if not errors.is_empty():
		report(errors)
		bake_finished = true
		navigation_ready.emit()
		return
	if get_child_count() == 0:
		LevelAssembler.assemble(layout, self)
	else:
		LevelAssembler.add_doors(layout, self)
	errors = LevelRoomComposer.populate(layout, self)
	if not errors.is_empty():
		report(errors)
		bake_finished = true
		navigation_ready.emit()
		return
	set_physics_process(true)
	await _step_tick
	if _is_tearing_down():
		set_physics_process(false)
		return
	await _step_tick
	if _is_tearing_down():
		set_physics_process(false)
		return
	errors = LevelEnclosureValidator.validate(self)
	if not errors.is_empty():
		set_physics_process(false)
		report(errors)
		bake_finished = true
		navigation_ready.emit()
		return
	if not exterior_portals.is_empty():
		errors = _open_exterior_portals()
		if not errors.is_empty():
			set_physics_process(false)
			report(errors)
			bake_finished = true
			navigation_ready.emit()
			return
		await _step_tick
		if _is_tearing_down():
			set_physics_process(false)
			return
	navigation = get_node_or_null("Navigation") as NavigationRegion3D
	if navigation != null:
		navigation.free()
	navigation = NavigationRegion3D.new()
	navigation.name = "Navigation"
	navigation.navigation_mesh = LevelNavigation.bake(self)
	if not navigation_map.is_valid():
		navigation_map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_use_async_iterations(navigation_map, false)
	NavigationServer3D.map_set_active(navigation_map, true)
	NavigationServer3D.map_set_cell_size(navigation_map, 0.15)
	NavigationServer3D.map_set_cell_height(navigation_map, 0.1)
	NavigationServer3D.map_set_merge_rasterizer_cell_scale(navigation_map, 0.01)
	navigation.set_navigation_map(navigation_map)
	add_child(navigation)
	await _step_tick
	if _is_tearing_down():
		set_physics_process(false)
		return
	await _step_tick
	if _is_tearing_down():
		set_physics_process(false)
		return
	await _step_tick
	if _is_tearing_down():
		set_physics_process(false)
		return
	while navigation_map.is_valid() and NavigationServer3D.map_get_iteration_id(navigation_map) == 0:
		await _step_tick
		if _is_tearing_down():
			set_physics_process(false)
			return
	set_physics_process(false)
	if _is_tearing_down() or not navigation_map.is_valid():
		return
	var check_cross_component := exterior_portals.is_empty()
	errors = LevelNavigation.validate_regions(self, check_cross_component)
	errors.append_array(LevelRoomComposer.validate_world(self, check_cross_component))
	if not Engine.is_editor_hint():
		LevelRoomComposer.tag_runtime_cover(layout, self)
	if not errors.is_empty():
		report(errors)
		bake_finished = true
		navigation_ready.emit()
		return
	ready_for_navigation = true
	report(PackedStringArray())
	bake_finished = true
	navigation_ready.emit()


func local_path(start: Vector3, goal: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(navigation_map, start, goal, true)


func marker(instance_id: StringName, marker_id: StringName) -> Vector3:
	if instance_id == &"exterior" and exterior_marker_resolver.is_valid():
		return exterior_marker_resolver.call(marker_id) as Vector3
	return (get_node(str(instance_id) + "/Markers/" + str(marker_id)) as Node3D).global_position


func _open_exterior_portals() -> PackedStringArray:
	var errors := PackedStringArray()
	var connected := {}
	for edge in layout.connections:
		connected["%s/%s" % [edge.from_instance, edge.from_socket]] = true
		connected["%s/%s" % [edge.to_instance, edge.to_socket]] = true
	var seen := {}
	for raw_key: String in exterior_portals:
		var parts := raw_key.split("/")
		if parts.size() != 2 or parts[0].is_empty() or parts[1].is_empty():
			errors.append("Malformed exterior portal declaration: " + raw_key)
			continue
		if seen.has(raw_key):
			errors.append("Duplicate exterior portal declaration: " + raw_key)
			continue
		seen[raw_key] = true
		if connected.has(raw_key):
			errors.append("Exterior portal is already connected indoors: " + raw_key)
			continue
		var inst_id := StringName(parts[0])
		var sock_id := StringName(parts[1])
		var item := layout.instance(inst_id)
		var mod := get_node_or_null(parts[0]) as LevelModule
		if item == null or item.module == null or mod == null:
			errors.append("Unknown exterior portal instance: " + raw_key)
			continue
		var socket := item.module.socket(sock_id)
		if socket == null or not item.allows(sock_id):
			errors.append("Unknown exterior portal socket: " + raw_key)
			continue
		mod.set_portal(sock_id, true)
		var mount_door: bool = bool(_exterior_portal_doors.get(raw_key, true))
		var door_name := "ExteriorDoor_%s_%s" % [parts[0], parts[1]]
		if mount_door and not has_node(door_name):
			var door := load("res://scenes/level/ModularDoor.tscn").instantiate() as Node3D
			door.name = door_name
			door.transform = (
				item.placement(float(layout.decks[str(item.deck)])) * socket.local_transform
			)
			door.set("width", socket.width)
			door.set("height", socket.height)
			door.set("visual_theme", layout.default_theme)
			door.set("is_security", false)
			door.set("security_id", StringName("exterior/%s/%s" % [parts[0], parts[1]]))
			door.set("locked", false)
			add_child(door)
			door.owner = owner if owner != null else self
	return errors


func _exit_tree() -> void:
	_exiting = true
	set_physics_process(false)
	_step_tick.emit()
	if navigation_map.is_valid():
		NavigationServer3D.free_rid(navigation_map)
		navigation_map = RID()
	if not bake_finished:
		bake_finished = true
		navigation_ready.emit()
