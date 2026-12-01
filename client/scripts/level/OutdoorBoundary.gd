class_name OutdoorBoundary
extends Node3D
## Separate exterior terrain host joining a modular LevelAssembly strictly at a declared
## doorway socket (roadmap OW-0, decision D-006).
##
## Lifecycle:
## 1. `_enter_tree()` registers the exterior doorway portal and marker resolver on the sibling
##    `LevelAssembly` before its `_ready()` runs `validate_and_bake()`.
## 2. `LevelAssembly` still runs `LevelEnclosureValidator` on the fully sealed modular interior
##    first, then opens only the declared exterior portal(s) and bakes interior navigation.
## 3. `_ready()` awaits `level.navigation_ready`, bakes an independent `ExteriorNavigation`
##    `NavigationRegion3D` using `LevelNavigation.profile()`, joins it to `level.navigation_map`,
##    connects the doorway threshold with a bidirectional `NavigationLink3D`, and validates
##    round-trip outdoor <-> interior walkability.
##
## Intentionally never references its own `class_name` inside this script (avoids exit leaks).

signal navigation_ready
signal _step_tick

@export var level_path: NodePath = NodePath("../Level")
@export var doorway_instance: StringName = &"bunker_entry"
@export var doorway_socket: StringName = &"south"
@export var arrival_marker: StringName = &"gate_arrival"
@export var exterior_sector_id: String = "EXTERIOR_GATE_SITE"
@export var exterior_bounds: AABB = AABB(Vector3(-34.0, -4.0, 4.0), Vector3(68.0, 24.0, 44.0))
@export var doorway_mount_door: bool = true
@export var threshold_outward_offset: float = 1.6
## Multi-doorway list overriding legacy `doorway_instance`/`doorway_socket` when non-empty.
## Keys: "instance" (StringName), "socket" (StringName),
## optional "mount_door" (bool), optional "outward_offset" (float).
@export var doorways: Array[Dictionary] = []

var level: LevelAssembly = null
var navigation: NavigationRegion3D = null
var doorway_link: NavigationLink3D = null
var doorway_links: Array[NavigationLink3D] = []
var ready_for_navigation: bool = false
var bake_finished: bool = false
static var debug_fail_next_bake_mode: String = ""
var last_errors: PackedStringArray = PackedStringArray()
var _outside_snaps: Array[Vector3] = []
var _exiting: bool = false


func _is_tearing_down() -> bool:
	if _exiting or not is_inside_tree():
		return true
	var cur: Node = self
	while cur != null:
		if cur.is_queued_for_deletion():
			return true
		cur = cur.get_parent()
	return false


func configured_doorways() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not doorways.is_empty():
		for raw: Dictionary in doorways:
			var raw_inst: Variant = raw.get("instance", &"")
			var raw_sock: Variant = raw.get("socket", &"")
			var inst_ok := raw_inst is StringName or raw_inst is String
			var sock_ok := raw_sock is StringName or raw_sock is String
			var has_mount := raw.has("mount_door")
			var raw_mount: Variant = raw.get("mount_door", doorway_mount_door)
			var mount_ok := (not has_mount) or (raw_mount is bool)
			var has_offset := raw.has("outward_offset")
			var raw_offset: Variant = raw.get("outward_offset", threshold_outward_offset)
			var offset_ok := (not has_offset) or (raw_offset is float or raw_offset is int)
			var err := ""
			if not inst_ok or not sock_ok:
				err = "Exterior doorway instance and socket must be String or StringName"
			elif not mount_ok:
				err = "Exterior doorway mount_door must be bool"
			elif not offset_ok:
				err = "Exterior doorway outward_offset must be numeric"
			result.append({
				"instance": StringName(raw_inst) if inst_ok else &"",
				"socket": StringName(raw_sock) if sock_ok else &"",
				"mount_door": bool(raw_mount) if mount_ok else doorway_mount_door,
				"outward_offset": float(raw_offset) if offset_ok else -1.0,
				"invalid": not err.is_empty(),
				"error": err,
			})
	elif doorway_instance != &"" and doorway_socket != &"":
		result.append({
			"instance": doorway_instance,
			"socket": doorway_socket,
			"mount_door": doorway_mount_door,
			"outward_offset": threshold_outward_offset,
			"invalid": false,
			"error": "",
		})
	return result


func _enter_tree() -> void:
	_exiting = false
	set_physics_process(false)
	level = get_node_or_null(level_path) as LevelAssembly
	if level != null:
		for entry: Dictionary in configured_doorways():
			if bool(entry.get("invalid", false)):
				continue
			var inst: StringName = entry["instance"]
			var sock: StringName = entry["socket"]
			if inst != &"" and sock != &"":
				level.register_exterior_portal(inst, sock, bool(entry["mount_door"]))
		level.exterior_marker_resolver = Callable(self, &"marker_position")


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	attach_to_level()


func _physics_process(_delta: float) -> void:
	_step_tick.emit()


func _exit_tree() -> void:
	_exiting = true
	set_physics_process(false)
	_step_tick.emit()
	if not bake_finished:
		bake_finished = true
		navigation_ready.emit()


func _consume_debug_fail_mode(expected: String) -> bool:
	if debug_fail_next_bake_mode == expected:
		debug_fail_next_bake_mode = ""
		return true
	return false


func marker_node(marker_id: StringName) -> Node3D:
	return get_node_or_null("Markers/" + str(marker_id)) as Node3D


func has_marker(marker_id: StringName) -> bool:
	return marker_node(marker_id) != null


func marker_position(marker_id: StringName) -> Vector3:
	var node := marker_node(marker_id)
	return node.global_position if node != null else global_position


func exterior_door(
	instance_id: StringName = &"", socket_id: StringName = &""
) -> ModularDoor:
	if level == null:
		return null
	if instance_id == &"" and socket_id == &"":
		var entries := configured_doorways()
		if entries.is_empty():
			return null
		instance_id = entries[0]["instance"]
		socket_id = entries[0]["socket"]
	if instance_id == &"" or socket_id == &"":
		return null
	return level.get_node_or_null(
		"ExteriorDoor_%s_%s" % [instance_id, socket_id]
	) as ModularDoor


func exterior_doors() -> Array[ModularDoor]:
	var doors: Array[ModularDoor] = []
	for entry: Dictionary in configured_doorways():
		if bool(entry.get("invalid", false)) or entry["instance"] == &"" or entry["socket"] == &"":
			continue
		var door := exterior_door(entry["instance"], entry["socket"])
		if door != null:
			doors.append(door)
	return doors


func contains_point(world_pos: Vector3) -> bool:
	return exterior_bounds.has_point(to_local(world_pos))


func attach_to_level() -> PackedStringArray:
	ready_for_navigation = false
	bake_finished = false
	_outside_snaps.clear()
	var errors := PackedStringArray()
	if _consume_debug_fail_mode("sync"):
		errors.append("Simulated pre-existing exterior navigation bake failure")
		_finish(errors)
		return errors
	if level == null:
		level = get_node_or_null(level_path) as LevelAssembly
	if level == null or level.layout == null:
		errors.append("OutdoorBoundary requires a sibling LevelAssembly with a LevelLayout")
		_finish(errors)
		return errors
	if not level.bake_finished:
		await level.navigation_ready
		if _is_tearing_down():
			return errors
	if not is_instance_valid(level) or not level.ready_for_navigation:
		errors.append("Interior LevelAssembly failed navigation bake")
		if is_instance_valid(level):
			errors.append_array(level.last_errors)
		_finish(errors)
		return errors
	if _consume_debug_fail_mode("async"):
		errors.append("Simulated completion-signal exterior navigation bake failure")
		_finish(errors)
		return errors
	if not level.navigation_map.is_valid():
		errors.append("Interior LevelAssembly has no valid navigation_map")
		_finish(errors)
		return errors

	# Clean up any prior ExteriorNavigation and NavigationLink3D children without leaking ObjectDB.
	for old_link in doorway_links:
		if is_instance_valid(old_link):
			if old_link.get_parent() == self:
				remove_child(old_link)
			old_link.free()
	doorway_links.clear()
	doorway_link = null
	for child in get_children():
		if child is NavigationLink3D and (
			child.name == &"OutdoorDoorwayLink"
			or str(child.name).begins_with("OutdoorDoorwayLink_")
		):
			remove_child(child)
			child.free()
	var old_nav := get_node_or_null("ExteriorNavigation")
	if old_nav != null:
		remove_child(old_nav)
		old_nav.free()
	navigation = null

	var entries := configured_doorways()
	if entries.is_empty():
		errors.append("OutdoorBoundary requires at least one configured doorway")
		_finish(errors)
		return errors

	var connected_indoor := {}
	for edge in level.layout.connections:
		connected_indoor["%s/%s" % [edge.from_instance, edge.from_socket]] = true
		connected_indoor["%s/%s" % [edge.to_instance, edge.to_socket]] = true

	var seen_keys := {}
	var portal_specs: Array[Dictionary] = []
	var probe_points: Array[Vector3] = []
	for entry: Dictionary in entries:
		if bool(entry.get("invalid", false)):
			errors.append(str(entry.get("error", "Invalid exterior doorway configuration")))
			continue
		var inst: StringName = entry["instance"]
		var sock: StringName = entry["socket"]
		var mount_door: bool = bool(entry["mount_door"])
		var outward_offset: float = float(entry["outward_offset"])
		if inst == &"" or sock == &"":
			errors.append("Exterior doorway has empty instance or socket")
			continue
		var key := "%s/%s" % [inst, sock]
		if seen_keys.has(key):
			errors.append("Duplicate exterior doorway configuration: %s" % key)
			continue
		seen_keys[key] = true
		var item := level.layout.instance(inst)
		if item == null or item.module == null:
			errors.append("Unknown doorway interior instance: %s" % inst)
			continue
		var socket := item.module.socket(sock)
		if socket == null or not item.allows(sock):
			errors.append("Unknown or disabled doorway socket: %s" % key)
			continue
		if connected_indoor.has(key):
			errors.append("Exterior doorway socket is already connected indoors: %s" % key)
			continue
		if not level.exterior_portals.has(key):
			errors.append("Exterior doorway portal was not registered on LevelAssembly: %s" % key)
			continue
		var module := level.get_node_or_null(str(inst)) as LevelModule
		if module == null:
			errors.append("Missing built doorway module node: %s" % inst)
			continue
		if not is_finite(outward_offset) or outward_offset <= 0.0:
			errors.append("Invalid doorway outward_offset for %s" % key)
			continue
		if mount_door and exterior_door(inst, sock) == null:
			errors.append("Missing runtime exterior ModularDoor for %s" % key)
			continue

		var inside_target := module.to_global(socket.approach)
		var socket_world := module.global_transform * socket.local_transform
		var outward := socket_world.origin - inside_target
		outward.y = 0.0
		if outward.length_squared() < 0.0001:
			outward = -socket_world.basis.z
			outward.y = 0.0
		outward = outward.normalized()
		var outside_target := socket_world.origin + outward * outward_offset
		probe_points.append(outside_target)
		portal_specs.append({
			"key": key,
			"inst": inst,
			"sock": sock,
			"inside_target": inside_target,
			"outside_target": outside_target,
		})

	if not errors.is_empty():
		_finish(errors)
		return errors

	set_physics_process(true)
	await _step_tick
	if _is_tearing_down() or not is_instance_valid(level) or not level.navigation_map.is_valid():
		set_physics_process(false)
		return errors

	navigation = NavigationRegion3D.new()
	navigation.name = "ExteriorNavigation"
	navigation.navigation_mesh = LevelNavigation.bake(self)
	NavigationServer3D.map_set_use_async_iterations(level.navigation_map, false)
	navigation.set_navigation_map(level.navigation_map)
	var iter_before := NavigationServer3D.map_get_iteration_id(level.navigation_map)
	add_child(navigation)

	var region_rid: RID = navigation.get_rid()
	for _i: int in range(180):
		await _step_tick
		if _is_tearing_down() or not is_instance_valid(level) or not level.navigation_map.is_valid():
			set_physics_process(false)
			return errors
		if (
			NavigationServer3D.map_get_regions(level.navigation_map).has(region_rid)
			and NavigationServer3D.map_get_iteration_id(level.navigation_map) > iter_before
		):
			var all_snapped: bool = true
			for probe_point: Vector3 in probe_points:
				if NavigationServer3D.map_get_closest_point(level.navigation_map, probe_point).distance_to(probe_point) > 0.65:
					all_snapped = false
					break
			if all_snapped:
				break
	await _step_tick
	if _is_tearing_down() or not is_instance_valid(level) or not level.navigation_map.is_valid():
		set_physics_process(false)
		return errors

	for spec: Dictionary in portal_specs:
		var inside_target: Vector3 = spec["inside_target"]
		var outside_target: Vector3 = spec["outside_target"]
		var inside_snap := NavigationServer3D.map_get_closest_point(level.navigation_map, inside_target)
		var outside_snap := NavigationServer3D.map_get_closest_point(level.navigation_map, outside_target)
		if inside_snap.distance_to(inside_target) > 0.65:
			errors.append(
				"Interior doorway approach off navmesh (%s): %s -> %s"
				% [spec["key"], inside_target, inside_snap]
			)
		if outside_snap.distance_to(outside_target) > 0.65:
			errors.append(
				"Exterior doorway landing off navmesh (%s): %s -> %s"
				% [spec["key"], outside_target, outside_snap]
			)
		for inst_item in level.layout.instances:
			var mod := level.get_node_or_null(str(inst_item.id)) as Node3D
			if mod != null and inst_item.module != null and inst_item.module.occupied.has_point(mod.to_local(outside_snap)):
				errors.append(
					"Exterior doorway landing %s overlaps interior module %s"
					% [spec["key"], inst_item.id]
				)
		spec["inside_snap"] = inside_snap
		spec["outside_snap"] = outside_snap
		_outside_snaps.append(outside_snap)

	if errors.is_empty():
		var multi_named := not doorways.is_empty()
		for spec: Dictionary in portal_specs:
			var inside_snap: Vector3 = spec["inside_snap"]
			var outside_snap: Vector3 = spec["outside_snap"]
			var link := NavigationLink3D.new()
			link.name = (
				"OutdoorDoorwayLink_%s_%s" % [spec["inst"], spec["sock"]]
				if multi_named
				else "OutdoorDoorwayLink"
			)
			link.bidirectional = true
			link.enter_cost = 0.0
			link.travel_cost = 1.0
			link.navigation_layers = 1
			link.start_position = to_local(outside_snap)
			link.end_position = to_local(inside_snap)
			link.set_navigation_map(level.navigation_map)
			var iter_link := NavigationServer3D.map_get_iteration_id(level.navigation_map)
			add_child(link)
			doorway_links.append(link)
			var link_rid: RID = link.get_rid()
			for _i: int in range(180):
				await _step_tick
				if _is_tearing_down() or not is_instance_valid(level) or not level.navigation_map.is_valid():
					set_physics_process(false)
					return errors
				if (
					NavigationServer3D.map_get_links(level.navigation_map).has(link_rid)
					and NavigationServer3D.map_get_iteration_id(level.navigation_map) > iter_link
				):
					var path: PackedVector3Array = level.local_path(outside_snap, inside_snap)
					if not path.is_empty() and path[-1].distance_to(inside_snap) <= 0.65:
						break
			await _step_tick
			if _is_tearing_down() or not is_instance_valid(level) or not level.navigation_map.is_valid():
				set_physics_process(false)
				return errors
		doorway_link = doorway_links[0]
		errors.append_array(validate_boundary())
		if errors.is_empty() and level.has_exterior_portals():
			errors.append_array(LevelNavigation.validate_regions(level, true))
			errors.append_array(LevelRoomComposer.validate_world(level, true))

	set_physics_process(false)
	_finish(errors)
	return errors


func validate_boundary() -> PackedStringArray:
	var errors := PackedStringArray()
	if level == null or not level.navigation_map.is_valid():
		errors.append("OutdoorBoundary cannot validate without an active LevelAssembly navigation map")
		return errors
	var markers_root := get_node_or_null("Markers")
	if markers_root == null:
		errors.append("OutdoorBoundary missing Markers container")
		return errors
	var arrival := marker_node(arrival_marker)
	if arrival == null:
		errors.append("OutdoorBoundary missing arrival marker: %s" % arrival_marker)
		return errors

	for child: Node in markers_root.get_children():
		var marker_3d := child as Node3D
		if marker_3d == null:
			continue
		var pos := marker_3d.global_position
		var snapped := NavigationServer3D.map_get_closest_point(level.navigation_map, pos)
		if snapped.distance_to(pos) > 0.55:
			errors.append("Exterior marker off walkable terrain: %s" % marker_3d.name)
		for inst in level.layout.instances:
			var mod := level.get_node_or_null(str(inst.id)) as Node3D
			if mod != null and inst.module != null and inst.module.occupied.has_point(mod.to_local(pos)):
				errors.append(
					"Exterior marker %s overlaps interior module %s" % [marker_3d.name, inst.id]
				)

	var arrival_pos := arrival.global_position
	var interior_entry := level.marker(level.layout.entry_instance, level.layout.entry_marker)
	var interior_dest := level.marker(
		level.layout.destination_instance, level.layout.destination_marker
	)
	var to_entry := level.local_path(arrival_pos, interior_entry)
	if to_entry.is_empty() or to_entry[-1].distance_to(interior_entry) > 0.65:
		errors.append("No outdoor-to-interior path across doorway to %s" % level.layout.entry_instance)
	var to_dest := level.local_path(arrival_pos, interior_dest)
	if to_dest.is_empty() or to_dest[-1].distance_to(interior_dest) > 0.65:
		errors.append(
			"No outdoor-to-interior path across doorway to destination %s"
			% level.layout.destination_instance
		)
	var back_out := level.local_path(interior_dest, arrival_pos)
	if back_out.is_empty() or back_out[-1].distance_to(arrival_pos) > 0.65:
		errors.append("No interior-to-outdoor return path across doorway to %s" % arrival_marker)
	for inst in level.layout.instances:
		var room_entry := level.marker(inst.id, &"entry")
		var to_room := level.local_path(arrival_pos, room_entry)
		if to_room.is_empty() or to_room[-1].distance_to(room_entry) > 0.65:
			errors.append("No outdoor-to-interior path across doorway to %s" % inst.id)
		var from_room := level.local_path(room_entry, arrival_pos)
		if from_room.is_empty() or from_room[-1].distance_to(arrival_pos) > 0.65:
			errors.append("No interior-to-outdoor return path from %s to %s" % [inst.id, arrival_marker])
	var threshold_snaps: Array[Vector3] = _outside_snaps.duplicate()
	if threshold_snaps.is_empty():
		for entry: Dictionary in configured_doorways():
			var mod := level.get_node_or_null(str(entry["instance"])) as LevelModule
			var inst_item := level.layout.instance(entry["instance"])
			var sock := inst_item.module.socket(entry["socket"]) if inst_item != null and inst_item.module != null else null
			if mod != null and sock != null:
				var inside_t := mod.to_global(sock.approach)
				var sock_w := mod.global_transform * sock.local_transform
				var out_dir := sock_w.origin - inside_t
				out_dir.y = 0.0
				out_dir = (-sock_w.basis.z if out_dir.length_squared() < 0.0001 else out_dir)
				out_dir.y = 0.0
				var out_t := sock_w.origin + out_dir.normalized() * float(entry["outward_offset"])
				threshold_snaps.append(NavigationServer3D.map_get_closest_point(level.navigation_map, out_t))
	for i in range(threshold_snaps.size()):
		var snap := threshold_snaps[i]
		var to_thresh := level.local_path(arrival_pos, snap)
		if to_thresh.is_empty() or to_thresh[-1].distance_to(snap) > 0.65:
			errors.append("Unreachable exterior doorway landing #%d from %s" % [i, arrival_marker])
		var from_thresh := level.local_path(snap, arrival_pos)
		if from_thresh.is_empty() or from_thresh[-1].distance_to(arrival_pos) > 0.65:
			errors.append("No return path from exterior doorway landing #%d to %s" % [i, arrival_marker])
	return errors


func validate_mission_markers(required_markers: PackedStringArray) -> PackedStringArray:
	var errors := PackedStringArray()
	if level == null or not level.navigation_map.is_valid():
		return errors
	for name_str: String in required_markers:
		var marker_3d := marker_node(StringName(name_str))
		if marker_3d == null:
			errors.append("Missing exterior mission marker: " + name_str)
			continue
		var snapped := NavigationServer3D.map_get_closest_point(
			level.navigation_map, marker_3d.global_position
		)
		if snapped.distance_to(marker_3d.global_position) > 0.55:
			errors.append("Exterior mission marker off walkable terrain: " + name_str)
	return errors


func _finish(errors: PackedStringArray) -> void:
	last_errors = errors
	ready_for_navigation = errors.is_empty()
	bake_finished = true
	for err in errors:
		push_warning("OutdoorBoundary: " + err)
	navigation_ready.emit()
