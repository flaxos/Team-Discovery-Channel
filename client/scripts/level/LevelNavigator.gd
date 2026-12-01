class_name LevelNavigator
extends RefCounted
## Route following on a LevelAssembly navigation map. Steers only: it never moves the
## actor, never edits door collision and never unlocks anything. Server-side use only.
signal status_changed(status: String)
const DOOR_REACH := 2.5
const STALL_SECONDS := 3.0
const MAX_REPLANS := 3
const EXTERIOR_ROOM := &"exterior"
const EXTERIOR_ROOM_STR := "exterior"
## idle, waiting_for_navigation, moving, waiting_for_door, arrived,
## unreachable, blocked_door, stuck
var status := "idle":
	set(value):
		if status != value:
			status = value
			status_changed.emit(value)
var actor: CharacterBody3D
var level: LevelAssembly
var destination := Vector3.INF
var points := PackedVector3Array()
var index := 0
## Doors the planned path crosses, in travel order: {door, segment}.
var doors: Array[Dictionary] = []
var blocked_door: ModularDoor
var last_position := Vector3.INF
var stall_time := 0.0
var retry_time := 0.0
var replans := 0
## A committed tactical route never replans through the direct approach it avoided.
var flank_rooms := PackedStringArray()
var _fixed_connections: Array[int] = []


func _init(body: CharacterBody3D, assembly: LevelAssembly) -> void:
	actor = body
	level = assembly


## Nearest assembly sharing an ancestor with the actor (the actor may be inside it).
static func find_level(body: Node) -> LevelAssembly:
	var parent := body.get_parent()
	while parent != null:
		if parent is LevelAssembly:
			return parent
		for child in parent.get_children():
			if child is LevelAssembly:
				return child
		parent = parent.get_parent()
	return null


static func _find_outdoor_boundary(assembly: LevelAssembly) -> Node:
	if assembly == null:
		return null
	var parent := assembly.get_parent()
	if parent == null:
		return null
	for child: Node in parent.get_children():
		if child != assembly and child.has_method(&"contains_point") and child.has_method(&"marker_node"):
			return child
	return null


static func _is_interior_occupied(assembly: LevelAssembly, world_pos: Vector3) -> bool:
	if assembly == null or assembly.layout == null:
		return false
	for item in assembly.layout.instances:
		var mod := assembly.get_node_or_null(str(item.id)) as Node3D
		if mod != null and item.module != null and item.module.occupied.grow(0.3).has_point(mod.to_local(world_pos)):
			return true
	return false


static func _is_exterior_point(assembly: LevelAssembly, pos: Vector3) -> bool:
	if assembly == null or assembly.layout == null or assembly.exterior_portals.is_empty():
		return false
	if _is_interior_occupied(assembly, pos):
		return false
	var outdoor := _find_outdoor_boundary(assembly)
	if outdoor != null and not bool(outdoor.call(&"contains_point", pos)):
		return false
	if not assembly.navigation_map.is_valid():
		return false
	return NavigationServer3D.map_get_closest_point(assembly.navigation_map, pos).distance_to(pos) <= 1.5


## Nearest reachable room `cover` marker on the actor's deck that keeps distance from the
## threat. The fallback when no cover prop qualifies (prop_cover). Vector3.INF when the level
## offers none; callers then hold their position.
static func cover_position(assembly: LevelAssembly, body: Node3D, threat: Vector3) -> Vector3:
	var best := Vector3.INF
	var here := body.global_position
	for item in assembly.layout.instances:
		var marker := assembly.get_node_or_null(str(item.id) + "/Markers/cover") as Node3D
		if marker == null:
			continue
		var spot := marker.global_position
		if (
			absf(spot.y - here.y) > 1.5
			or spot.distance_to(threat) < 4.0
			or spot.distance_to(here) > 24.0
			or spot.distance_to(here) >= best.distance_to(here)
		):
			continue
		var path := assembly.local_path(here, spot)
		if not path.is_empty() and path[-1].distance_to(spot) < 1.0:
			best = spot
	return best


## Height range of a solid room attachment that works as low cover: a crouched Jaffa is hidden
## behind it and can stand to fire over it.
const LOW_COVER_MIN := 0.9
const LOW_COVER_MAX := 1.3
## Height of the line a crouched actor must have blocked, and of a standing threat's torso.
const CROUCHED_TORSO := 0.8
const THREAT_TORSO := 1.0
## Closest a cover spot may be to the threat. Chambers are 7.6 m across, so more would leave
## most props unusable against an intruder inside the room; melee range is 2.2 m.
const PROP_COVER_MIN_RANGE := 3.0


## Solid low-cover attachments of the level: `cover` components, and `prop` or `equipment`
## pieces whose bounds are low cover (LOW_COVER_MIN..MAX high, at least 0.9 m deep each way).
static func cover_props(assembly: LevelAssembly) -> Array[Node3D]:
	var result: Array[Node3D] = []
	for item in assembly.layout.instances:
		var module := assembly.get_node_or_null(str(item.id))
		if module == null:
			continue
		for attachment in LevelRoomComposer.resolved(item):
			if LevelRoomComposer.is_low_cover_attachment(attachment):
				var node := module.get_node_or_null(LevelRoomComposer.node_path(attachment)) as Node3D
				if node != null:
					result.append(node)
	for node: Node in MissionWorld.in_group(assembly, &"deployable_shield"):
		if node is StaticBody3D and is_instance_valid(node) and (node as StaticBody3D).collision_layer != 0:
			result.append(node as Node3D)
	for node: Node in MissionWorld.in_group(assembly, &"exterior_cover"):
		if node is StaticBody3D and is_instance_valid(node) and (node as StaticBody3D).collision_layer != 0:
			result.append(node as Node3D)
	return result


static func _append_modular_anchor(
	anchors: Array[Dictionary],
	assembly: LevelAssembly,
	module: Node3D,
	item_id: StringName,
	has_bounds: bool,
	occupied: AABB,
	candidate: Vector3,
	facing: Vector3,
	anchor_type: String,
	priority: int
) -> void:
	var snapped := NavigationServer3D.map_get_closest_point(assembly.navigation_map, candidate)
	if snapped.distance_to(candidate) > 0.45:
		return
	if has_bounds and not occupied.grow(0.3).has_point(module.to_local(snapped)):
		return
	for existing: Dictionary in anchors:
		if (existing["pos"] as Vector3).distance_to(snapped) < 0.65:
			return
	var flat_dir := Vector3(facing.x, 0.0, facing.z)
	if flat_dir.length_squared() < 0.0001:
		flat_dir = -module.global_basis.z
		flat_dir.y = 0.0
	flat_dir = Vector3.FORWARD if flat_dir.length_squared() < 0.0001 else flat_dir.normalized()
	anchors.append({
		"pos": snapped,
		"dir": flat_dir,
		"sector": str(item_id).to_upper(),
		"room_id": item_id,
		"type": anchor_type,
		"priority": priority,
	})


static func _append_exterior_anchor(
	anchors: Array[Dictionary],
	assembly: LevelAssembly,
	outdoor: Node,
	room_id: StringName,
	sector_name: String,
	candidate: Vector3,
	facing: Vector3,
	anchor_type: String,
	priority: int,
	snap_limit: float = 0.55
) -> void:
	if not assembly.navigation_map.is_valid():
		return
	var snapped := NavigationServer3D.map_get_closest_point(assembly.navigation_map, candidate)
	if snapped.distance_to(candidate) > snap_limit:
		return
	if not bool(outdoor.call(&"contains_point", snapped)):
		return
	if _is_interior_occupied(assembly, snapped):
		return
	for existing: Dictionary in anchors:
		if (existing["pos"] as Vector3).distance_to(snapped) < 0.65:
			return
	var flat_dir := Vector3(facing.x, 0.0, facing.z)
	flat_dir = Vector3.FORWARD if flat_dir.length_squared() < 0.0001 else flat_dir.normalized()
	anchors.append({
		"pos": snapped,
		"dir": flat_dir,
		"sector": sector_name,
		"room_id": room_id,
		"type": anchor_type,
		"priority": priority,
	})


static func _exterior_cover_half_extents(prop: Node3D) -> Dictionary:
	var half_x := 1.1
	var half_y := 0.55
	var half_z := 1.1
	var center := prop.global_position
	for child: Node in prop.get_children():
		var cs := child as CollisionShape3D
		if cs == null or cs.disabled or cs.shape == null:
			continue
		center = cs.global_position
		if cs.shape is BoxShape3D:
			var s := (cs.shape as BoxShape3D).size
			half_x = s.x * 0.5
			half_y = s.y * 0.5
			half_z = s.z * 0.5
			break
		if cs.shape is CylinderShape3D:
			var cyl := cs.shape as CylinderShape3D
			half_x = cyl.radius
			half_z = cyl.radius
			half_y = cyl.height * 0.5
			break
	return {"base": Vector3(center.x, center.y - half_y, center.z), "hx": half_x, "hz": half_z}


static func _append_exterior_tactical_anchors(
	anchors: Array[Dictionary],
	assembly: LevelAssembly,
	outdoor: Node,
	room_id: StringName,
	sector_name: String,
	threat: Vector3
) -> void:
	var has_threat := threat.is_finite()
	for node: Node in MissionWorld.in_group(assembly, &"deployable_shield"):
		if not (node is StaticBody3D and is_instance_valid(node) and (node as StaticBody3D).collision_layer != 0):
			continue
		var shield := node as Node3D
		if not bool(outdoor.call(&"contains_point", shield.global_position)) or _is_interior_occupied(assembly, shield.global_position):
			continue
		var fwd := -shield.global_basis.z
		fwd.y = 0.0
		fwd = Vector3.FORWARD if fwd.length_squared() < 0.0001 else fwd.normalized()
		var side_a := shield.global_position - fwd * 0.75
		var side_b := shield.global_position + fwd * 0.75
		var spot := side_a
		var face := fwd
		if has_threat:
			if side_b.distance_squared_to(threat) > side_a.distance_squared_to(threat):
				spot = side_b
			face = Vector3(threat.x - spot.x, 0.0, threat.z - spot.z)
		_append_exterior_anchor(anchors, assembly, outdoor, room_id, sector_name, spot, face, "deployable_shield", 0, 0.55)

	for node: Node in MissionWorld.in_group(assembly, &"exterior_cover"):
		if not (node is StaticBody3D and is_instance_valid(node) and (node as StaticBody3D).collision_layer != 0):
			continue
		var prop := node as Node3D
		if not bool(outdoor.call(&"contains_point", prop.global_position)) or _is_interior_occupied(assembly, prop.global_position):
			continue
		var dims := _exterior_cover_half_extents(prop)
		var base_pt := dims["base"] as Vector3
		var hx := float(dims["hx"])
		var hz := float(dims["hz"])
		var emitted_threat := false
		if has_threat:
			var away := Vector3(base_pt.x - threat.x, 0.0, base_pt.z - threat.z)
			if away.length_squared() >= 0.001:
				away = away.normalized()
				var reach := maxf(hx, hz) + 0.75
				for angle: float in [0.0, 0.45, -0.45]:
					var wanted := base_pt + away.rotated(Vector3.UP, angle) * reach
					var face := Vector3(threat.x - wanted.x, 0.0, threat.z - wanted.z)
					_append_exterior_anchor(anchors, assembly, outdoor, room_id, sector_name, wanted, face, "cover", 0, 0.65)
				emitted_threat = true
		if not emitted_threat:
			var basis_x := Vector3(prop.global_basis.x.x, 0.0, prop.global_basis.x.z)
			basis_x = Vector3.RIGHT if basis_x.length_squared() < 0.0001 else basis_x.normalized()
			var basis_z := Vector3(prop.global_basis.z.x, 0.0, prop.global_basis.z.z)
			basis_z = Vector3.BACK if basis_z.length_squared() < 0.0001 else basis_z.normalized()
			for dir_step: Vector3 in [
				basis_x * (hx + 0.75),
				-basis_x * (hx + 0.75),
				basis_z * (hz + 0.75),
				-basis_z * (hz + 0.75),
			]:
				var wanted := base_pt + dir_step
				var face := Vector3(base_pt.x - wanted.x, 0.0, base_pt.z - wanted.z)
				_append_exterior_anchor(anchors, assembly, outdoor, room_id, sector_name, wanted, face, "cover", 0, 0.65)

	var default_offset := 1.6
	if outdoor.get("threshold_outward_offset") != null:
		default_offset = float(outdoor.get("threshold_outward_offset"))
	var doorway_offsets := {}
	if outdoor.has_method(&"configured_doorways"):
		for entry: Dictionary in outdoor.call(&"configured_doorways"):
			doorway_offsets["%s/%s" % [entry.get("instance", &""), entry.get("socket", &"")]] = float(entry.get("outward_offset", default_offset))
	for raw_key: String in assembly.exterior_portals:
		var parts := raw_key.split("/")
		if parts.size() != 2:
			continue
		var item := assembly.layout.instance(StringName(parts[0]))
		var mod := assembly.get_node_or_null(parts[0]) as Node3D
		if item == null or item.module == null or mod == null:
			continue
		var sock := item.module.socket(StringName(parts[1]))
		if sock == null:
			continue
		var inside_w := mod.to_global(sock.approach)
		var sock_w := mod.global_transform * sock.local_transform
		var outward := sock_w.origin - inside_w
		outward.y = 0.0
		if outward.length_squared() < 0.0001:
			outward = -sock_w.basis.z
			outward.y = 0.0
		outward = outward.normalized()
		var offset := float(doorway_offsets.get(raw_key, default_offset))
		var outside_w := sock_w.origin + outward * offset
		var right := Vector3(-outward.z, 0.0, outward.x)
		for side: float in [-1.1, 1.1]:
			_append_exterior_anchor(anchors, assembly, outdoor, room_id, sector_name, outside_w + right * side, outward, "doorway_jamb", 2, 0.55)

	var markers_root := outdoor.get_node_or_null("Markers")
	if markers_root != null:
		var arrival_name := str(outdoor.get("arrival_marker"))
		for child: Node in markers_root.get_children():
			var marker_3d := child as Node3D
			if marker_3d == null:
				continue
			if str(marker_3d.name) == arrival_name:
				for offset: Vector3 in [Vector3.ZERO, Vector3.LEFT * 1.3, Vector3.RIGHT * 1.3, Vector3.FORWARD * 1.3, Vector3.BACK * 1.3]:
					var pt := marker_3d.to_global(offset)
					var face := Vector3(threat.x - pt.x, 0.0, threat.z - pt.z) if has_threat else -marker_3d.global_basis.z
					_append_exterior_anchor(anchors, assembly, outdoor, room_id, sector_name, pt, face, "rally", 3, 0.55)
			else:
				var pt := marker_3d.global_position
				var face := Vector3(threat.x - pt.x, 0.0, threat.z - pt.z) if has_threat else -marker_3d.global_basis.z
				_append_exterior_anchor(anchors, assembly, outdoor, room_id, sector_name, pt, face, "rally", 3, 0.55)


## Derive tactical anchors from modular room cover attachments, live deployable shields,
## `Markers/cover`, lateral doorway/socket jambs, and entry/patrol/destination markers.
static func room_tactical_anchors(
	assembly: LevelAssembly, room_id: StringName = &"", threat: Vector3 = Vector3.INF
) -> Array[Dictionary]:
	var anchors: Array[Dictionary] = []
	if assembly == null or not assembly.ready_for_navigation or assembly.layout == null:
		return anchors
	var has_threat := threat.is_finite()
	for item in assembly.layout.instances:
		if room_id != &"" and item.id != room_id:
			continue
		var module := assembly.get_node_or_null(str(item.id)) as Node3D
		if module == null:
			continue
		var has_bounds := item.module != null
		var occupied := item.module.occupied if has_bounds else AABB()
		for attachment in LevelRoomComposer.resolved(item):
			if attachment.component != &"cover" or not attachment.reachable:
				continue
			var node := module.get_node_or_null(LevelRoomComposer.node_path(attachment)) as Node3D
			if node == null:
				continue
			var spot := node.global_transform * attachment.approach
			var face := Vector3(node.global_position.x - spot.x, 0.0, node.global_position.z - spot.z)
			if has_threat:
				face = Vector3(threat.x - spot.x, 0.0, threat.z - spot.z)
			_append_modular_anchor(anchors, assembly, module, item.id, has_bounds, occupied, spot, face, "cover", 0)
		for node: Node in MissionWorld.in_group(assembly, &"deployable_shield"):
			if not (node is StaticBody3D and is_instance_valid(node) and (node as StaticBody3D).collision_layer != 0):
				continue
			var shield := node as Node3D
			if has_bounds and not occupied.grow(0.3).has_point(module.to_local(shield.global_position)):
				continue
			var fwd := -shield.global_basis.z
			fwd.y = 0.0
			fwd = Vector3.FORWARD if fwd.length_squared() < 0.0001 else fwd.normalized()
			var side_a := shield.global_position - fwd * 0.75
			var side_b := shield.global_position + fwd * 0.75
			var spot := side_a
			var face := fwd
			if has_threat:
				if side_b.distance_squared_to(threat) > side_a.distance_squared_to(threat):
					spot = side_b
				face = Vector3(threat.x - spot.x, 0.0, threat.z - spot.z)
			_append_modular_anchor(anchors, assembly, module, item.id, has_bounds, occupied, spot, face, "deployable_shield", 0)
		var cover_marker := module.get_node_or_null("Markers/cover") as Node3D
		if cover_marker != null:
			var face := Vector3(threat.x - cover_marker.global_position.x, 0.0, threat.z - cover_marker.global_position.z) if has_threat else -cover_marker.global_basis.z
			_append_modular_anchor(anchors, assembly, module, item.id, has_bounds, occupied, cover_marker.global_position, face, "cover_marker", 1)
		for edge in assembly.layout.connections:
			if edge.from_instance != item.id and edge.to_instance != item.id:
				continue
			var sock_id := edge.from_socket if edge.from_instance == item.id else edge.to_socket
			var sock := item.module.socket(sock_id) if has_bounds else null
			if sock == null:
				continue
			var approach_w := module.to_global(sock.approach)
			var sock_w := module.to_global(sock.local_transform.origin)
			var outward := Vector3(sock_w.x - approach_w.x, 0.0, sock_w.z - approach_w.z)
			if outward.length_squared() > 0.001:
				outward = outward.normalized()
				var right := Vector3(-outward.z, 0.0, outward.x)
				for side: float in [-0.9, 0.9]:
					_append_modular_anchor(anchors, assembly, module, item.id, has_bounds, occupied, approach_w + right * side, outward, "doorway_jamb", 2)
		for id: String in ["entry", "patrol", "destination"]:
			var marker := module.get_node_or_null("Markers/" + id) as Node3D
			if marker == null:
				continue
			for offset: Vector3 in [Vector3.ZERO, Vector3.LEFT * 1.3, Vector3.RIGHT * 1.3, Vector3.FORWARD * 1.3, Vector3.BACK * 1.3]:
				var pt := marker.to_global(offset)
				var face := Vector3(threat.x - pt.x, 0.0, threat.z - pt.z) if has_threat else -marker.global_basis.z
				_append_modular_anchor(anchors, assembly, module, item.id, has_bounds, occupied, pt, face, "rally", 3)
	var outdoor := _find_outdoor_boundary(assembly)
	if outdoor != null:
		var sector_raw := str(outdoor.get("exterior_sector_id"))
		var ext_sector_id := sector_raw.to_lower()
		if room_id == &"" or room_id == EXTERIOR_ROOM or (not ext_sector_id.is_empty() and str(room_id) == ext_sector_id):
			var sector_upper := sector_raw.to_upper() if not sector_raw.is_empty() else "EXTERIOR"
			var ext_room_id := StringName(ext_sector_id) if not ext_sector_id.is_empty() else EXTERIOR_ROOM
			_append_exterior_tactical_anchors(anchors, assembly, outdoor, ext_room_id, sector_upper, threat)
	anchors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["priority"]) < int(b["priority"])
	)
	return anchors


## True when a baked path segment sequence crosses any locked ModularDoor belonging to `assembly`.
static func path_has_locked_door(assembly: LevelAssembly, path_points: PackedVector3Array) -> bool:
	if assembly == null or path_points.size() < 2:
		return false
	for node in MissionWorld.in_group(assembly, &"modular_door"):
		var door := node as ModularDoor
		if door == null or not door.locked or not assembly.is_ancestor_of(door):
			continue
		for seg: int in range(path_points.size() - 1):
			if _segment_crosses_static(door, path_points[seg], path_points[seg + 1]):
				return true
	return false


static func _polyline_length(path_points: PackedVector3Array) -> float:
	var total := 0.0
	for i: int in range(path_points.size() - 1):
		total += path_points[i].distance_to(path_points[i + 1])
	return total


static func _exterior_portal_parts_for(assembly: LevelAssembly, portal_idx: int) -> PackedStringArray:
	if assembly == null or portal_idx < 0 or portal_idx >= assembly.exterior_portals.size():
		return PackedStringArray()
	var parts := assembly.exterior_portals[portal_idx].split("/")
	if parts.size() != 2 or parts[0].is_empty() or parts[1].is_empty():
		return PackedStringArray()
	return parts


static func _exterior_portal_door_for(assembly: LevelAssembly, portal_idx: int) -> ModularDoor:
	var parts := _exterior_portal_parts_for(assembly, portal_idx)
	if parts.size() != 2:
		return null
	return assembly.get_node_or_null("ExteriorDoor_%s_%s" % [parts[0], parts[1]]) as ModularDoor


static func _exterior_portal_points_for(assembly: LevelAssembly, portal_idx: int) -> Array[Vector3]:
	var parts := _exterior_portal_parts_for(assembly, portal_idx)
	if parts.size() != 2 or assembly.layout == null:
		return []
	var inst_id := StringName(parts[0])
	var sock_id := StringName(parts[1])
	var item := assembly.layout.instance(inst_id)
	var mod := assembly.get_node_or_null(parts[0]) as Node3D
	if item == null or item.module == null or mod == null:
		return []
	var sock := item.module.socket(sock_id)
	if sock == null:
		return []
	var inside_world := mod.to_global(sock.approach)
	var socket_world := mod.global_transform * sock.local_transform
	var outward := socket_world.origin - inside_world
	outward.y = 0.0
	if outward.length_squared() < 0.0001:
		outward = -socket_world.basis.z
		outward.y = 0.0
	outward = outward.normalized()
	var outdoor := _find_outdoor_boundary(assembly)
	var offset := 1.6
	if outdoor != null:
		if outdoor.has_method(&"configured_doorways"):
			for entry: Dictionary in outdoor.call(&"configured_doorways"):
				if entry.get("instance", &"") == inst_id and entry.get("socket", &"") == sock_id:
					offset = float(entry.get("outward_offset", offset))
					break
		elif outdoor.get("threshold_outward_offset") != null:
			offset = float(outdoor.get("threshold_outward_offset"))
	var outside_world := socket_world.origin + outward * offset
	var inside_snap := NavigationServer3D.map_get_closest_point(assembly.navigation_map, inside_world)
	var outside_snap := NavigationServer3D.map_get_closest_point(assembly.navigation_map, outside_world)
	return [inside_snap, outside_snap]


static func _is_connection_locked_for(assembly: LevelAssembly, conn_index: int) -> bool:
	if assembly == null or assembly.layout == null:
		return false
	if conn_index >= assembly.layout.connections.size():
		var ext_door := _exterior_portal_door_for(assembly, conn_index - assembly.layout.connections.size())
		return ext_door != null and ext_door.locked
	var door := assembly.get_node_or_null("Door_%03d" % conn_index) as ModularDoor
	return door != null and door.locked


static func _walking_graph_for(assembly: LevelAssembly, excluded: int = -1) -> Dictionary:
	var links := {}
	if assembly == null or assembly.layout == null:
		return links
	for item in assembly.layout.instances:
		links[str(item.id)] = []
	for i in range(assembly.layout.connections.size()):
		if i == excluded or _is_connection_locked_for(assembly, i):
			continue
		var edge := assembly.layout.connections[i]
		var a := str(edge.from_instance)
		var b := str(edge.to_instance)
		links[a].append({"to": b, "connection": i})
		links[b].append({"to": a, "connection": i})
	if not assembly.exterior_portals.is_empty():
		links[EXTERIOR_ROOM_STR] = []
		var base := assembly.layout.connections.size()
		for p in range(assembly.exterior_portals.size()):
			var edge_id := base + p
			if edge_id == excluded or _is_connection_locked_for(assembly, edge_id):
				continue
			var parts := _exterior_portal_parts_for(assembly, p)
			if parts.size() != 2 or not links.has(parts[0]):
				continue
			links[parts[0]].append({"to": EXTERIOR_ROOM_STR, "connection": edge_id})
			links[EXTERIOR_ROOM_STR].append({"to": parts[0], "connection": edge_id})
	return links


static func _room_at_for(assembly: LevelAssembly, pos: Vector3) -> StringName:
	if assembly == null or assembly.layout == null:
		return &""
	var best_inside := &""
	var best_inside_dist := INF
	var best_near := &""
	var best_near_dist := INF
	for item in assembly.layout.instances:
		var mod := assembly.get_node_or_null(str(item.id)) as Node3D
		if mod == null or item.module == null:
			continue
		var local_pos := mod.to_local(pos)
		var box := item.module.occupied
		var center_dist := local_pos.distance_to(box.get_center())
		if box.grow(0.3).has_point(local_pos):
			if center_dist < best_inside_dist:
				best_inside_dist = center_dist
				best_inside = item.id
		elif absf(local_pos.y - box.get_center().y) <= box.size.y * 0.5 + 1.5:
			if center_dist < best_near_dist:
				best_near_dist = center_dist
				best_near = item.id
	if best_inside != &"":
		return best_inside
	if _is_exterior_point(assembly, pos):
		return EXTERIOR_ROOM
	return best_near


static func _room_waypoint_for(assembly: LevelAssembly, room_id: StringName, fallback: Vector3) -> Vector3:
	for marker_name: String in ["entry", "patrol", "destination"]:
		var marker := assembly.get_node_or_null(str(room_id) + "/Markers/" + marker_name) as Node3D
		if marker != null:
			return NavigationServer3D.map_get_closest_point(assembly.navigation_map, marker.global_position)
	var mod := assembly.get_node_or_null(str(room_id)) as Node3D
	if mod != null:
		return NavigationServer3D.map_get_closest_point(assembly.navigation_map, mod.global_position)
	return fallback


static func _connection_approach_points_for(assembly: LevelAssembly, conn_index: int, from_room: StringName) -> Array[Vector3]:
	if assembly == null or assembly.layout == null:
		return []
	if conn_index >= assembly.layout.connections.size():
		var pts := _exterior_portal_points_for(assembly, conn_index - assembly.layout.connections.size())
		var ext_pts: Array[Vector3] = []
		if pts.size() >= 2:
			if from_room == EXTERIOR_ROOM:
				ext_pts.append(pts[1])
				ext_pts.append(pts[0])
			else:
				ext_pts.append(pts[0])
				ext_pts.append(pts[1])
		return ext_pts
	var result: Array[Vector3] = []
	var edge := assembly.layout.connections[conn_index]
	var a_id := edge.from_instance if edge.from_instance == from_room else edge.to_instance
	var a_sock_id := edge.from_socket if edge.from_instance == from_room else edge.to_socket
	var b_id := edge.to_instance if edge.from_instance == from_room else edge.from_instance
	var b_sock_id := edge.to_socket if edge.from_instance == from_room else edge.from_socket
	for pair: Array in [[a_id, a_sock_id], [b_id, b_sock_id]]:
		var mod := assembly.get_node_or_null(str(pair[0])) as Node3D
		var item := assembly.layout.instance(pair[0])
		if mod != null and item != null and item.module != null:
			var sock := item.module.socket(pair[1])
			if sock != null:
				var world_pt := mod.to_global(sock.approach)
				result.append(NavigationServer3D.map_get_closest_point(assembly.navigation_map, world_pt))
	return result


static func _stitch_waypoints_for(assembly: LevelAssembly, waypoints: Array[Vector3]) -> PackedVector3Array:
	var stitched := PackedVector3Array()
	for i in range(waypoints.size() - 1):
		var a := waypoints[i] if stitched.is_empty() else stitched[-1]
		var b := waypoints[i + 1]
		if a.distance_to(b) < 0.2:
			continue
		var leg := assembly.local_path(a, b)
		if leg.is_empty() or leg[-1].distance_to(b) > 1.0:
			return PackedVector3Array()
		var start_idx := 0 if stitched.is_empty() else 1
		for j in range(start_idx, leg.size()):
			stitched.append(leg[j])
	return stitched


static func _detour_waypoint_sets_for(
	assembly: LevelAssembly, from_pos: Vector3, to_pos: Vector3, room_seq: PackedStringArray, links: Dictionary
) -> Array[Array]:
	var conn_seq: Array[int] = []
	for i in range(room_seq.size() - 1):
		for edge: Dictionary in links[room_seq[i]]:
			if edge.to == room_seq[i + 1]:
				conn_seq.append(edge.connection)
				break
	var room_waypoints: Array[Vector3] = [from_pos]
	for i in range(1, room_seq.size() - 1):
		if room_seq[i] == EXTERIOR_ROOM_STR:
			var out_pts := _connection_approach_points_for(assembly, conn_seq[i - 1], StringName(room_seq[i - 1]))
			if not out_pts.is_empty():
				room_waypoints.append(out_pts[-1])
			var in_pts := _connection_approach_points_for(assembly, conn_seq[i], EXTERIOR_ROOM)
			if not in_pts.is_empty():
				room_waypoints.append(in_pts[0])
		else:
			room_waypoints.append(_room_waypoint_for(assembly, StringName(room_seq[i]), from_pos))
	room_waypoints.append(to_pos)

	var detailed_waypoints: Array[Vector3] = [from_pos]
	for i in range(conn_seq.size()):
		for pt in _connection_approach_points_for(assembly, conn_seq[i], StringName(room_seq[i])):
			detailed_waypoints.append(pt)
		if i + 1 < room_seq.size() - 1 and room_seq[i + 1] != EXTERIOR_ROOM_STR:
			detailed_waypoints.append(_room_waypoint_for(assembly, StringName(room_seq[i + 1]), from_pos))
	detailed_waypoints.append(to_pos)
	return [room_waypoints, detailed_waypoints]


## Returns walkable path length between `from_pos` and `to_pos` without crossing locked doors,
## or INF when no unlocked walkable route exists. Pure read-only query (mutates no actor state).
static func reachable_path_length(assembly: LevelAssembly, from_pos: Vector3, to_pos: Vector3) -> float:
	if assembly == null or assembly.layout == null or not assembly.ready_for_navigation or not assembly.navigation_map.is_valid():
		return INF
	var direct := assembly.local_path(from_pos, to_pos)
	if direct.is_empty() or direct[-1].distance_to(to_pos) > 1.25:
		return INF
	if not path_has_locked_door(assembly, direct):
		return _polyline_length(direct)
	var from_room := _room_at_for(assembly, from_pos)
	var to_room := _room_at_for(assembly, to_pos)
	if from_room == &"" or to_room == &"" or from_room == to_room:
		return INF
	var links := _walking_graph_for(assembly)
	var room_seq := LevelTopology.path(links, str(from_room), str(to_room))
	if room_seq.is_empty():
		return INF
	for waypoints: Array in _detour_waypoint_sets_for(assembly, from_pos, to_pos, room_seq, links):
		var typed_wps: Array[Vector3] = []
		for wp: Variant in waypoints:
			typed_wps.append(wp as Vector3)
		var stitched := _stitch_waypoints_for(assembly, typed_wps)
		if not stitched.is_empty() and not path_has_locked_door(assembly, stitched):
			return _polyline_length(stitched)
	return INF


## True when `prop` blocks the line from a crouched actor at `spot` to a standing threat at
## `threat`: the first thing that line hits is part of the prop. Heights are measured from the
## floor the prop stands on, not from `spot`, which may be a navigation-mesh point above it.
static func prop_blocks(prop: Node3D, spot: Vector3, threat: Vector3) -> bool:
	var floor_y := prop.global_position.y
	var query := PhysicsRayQueryParameters3D.create(
		Vector3(spot.x, floor_y + CROUCHED_TORSO, spot.z), threat + Vector3(0, THREAT_TORSO, 0), 1
	)
	var hit := prop.get_world_3d().direct_space_state.intersect_ray(query)
	var collider := hit.get("collider") as Node
	return collider != null and (collider == prop or prop.is_ancestor_of(collider))


## The nearest reachable spot behind a cover prop, on the side away from `threat`, where the
## prop blocks the line to the threat at crouched height and the spot keeps
## PROP_COVER_MIN_RANGE from it. Only
## props on the actor's deck and within `max_walk` metres of walking count, and spots within
## 1 m of `taken` are skipped. Returns {"spot": Vector3, "prop": Node3D}, or {} if none.
static func prop_cover(
	assembly: LevelAssembly,
	body: Node3D,
	threat: Vector3,
	max_walk: float = 20.0,
	taken: Array[Vector3] = []
) -> Dictionary:
	var best := {}
	var best_walk := max_walk
	var here := body.global_position
	for prop in cover_props(assembly):
		var centre := prop.global_position
		if absf(centre.y - here.y) > 1.5 or Vector2(centre.x - here.x, centre.z - here.z).length() > max_walk:
			continue
		var away := Vector3(centre.x - threat.x, 0.0, centre.z - threat.z)
		if away.length() < 2.0:
			continue
		away = away.normalized()
		var bounds: AABB = prop.get_meta("attachment_bounds", AABB(Vector3(-0.5, 0, -0.5), Vector3.ONE))
		var reach := maxf(bounds.size.x, bounds.size.z) * 0.5 + 0.55
		for turn: float in [0.0, 0.45, -0.45, 0.9, -0.9]:
			var wanted := centre + away.rotated(Vector3.UP, turn) * reach
			var spot := NavigationServer3D.map_get_closest_point(assembly.navigation_map, wanted)
			if spot.distance_to(wanted) > 0.6 or spot.distance_to(threat) < PROP_COVER_MIN_RANGE:
				continue
			var free := true
			for other in taken:
				free = free and other.distance_to(spot) > 1.0
			if not free or not prop_blocks(prop, spot, threat):
				continue
			var path := assembly.local_path(here, spot)
			if path.is_empty() or path[-1].distance_to(spot) > 1.0:
				continue
			var walk := 0.0
			for i in range(1, path.size()):
				walk += path[i - 1].distance_to(path[i])
			if walk < best_walk:
				best_walk = walk
				best = {"spot": spot, "prop": prop}
			break
	return best


func reset() -> void:
	flank_rooms.clear()
	_fixed_connections.clear()
	points.clear()
	doors.clear()
	index = 0
	destination = Vector3.INF
	blocked_door = null
	replans = 0
	stall_time = 0.0
	status = "idle"


## Select another entrance to the last-seen threat room, using live locks and real navmesh
## legs. The endpoint is inside that entrance, not the unseen operative's current position.
## Empty means keep normal combat/cover. No geometry or door state is changed here.
func plan_flank(known: Vector3, max_walk: float = 80.0) -> PackedStringArray:
	reset()
	if not actor.multiplayer.is_server() or not is_instance_valid(level) or not level.ready_for_navigation or not known.is_finite():
		return flank_rooms
	var from_room := _room_at(actor.global_position)
	var to_room := _room_at(known)
	if from_room == to_room or not _inside_room(from_room, actor.global_position) or not _inside_room(to_room, known):
		return flank_rooms
	var links := _walking_graph()
	var direct := LevelTopology.path(links, str(from_room), str(to_room))
	if direct.size() < 2:
		return flank_rooms
	var avoided := _connection_between(StringName(direct[-2]), StringName(direct[-1]))
	if avoided == -1:
		return flank_rooms
	var alternate := LevelTopology.path(_walking_graph(avoided), str(from_room), str(to_room))
	if alternate.size() < 2:
		return flank_rooms
	var last := _connection_between(StringName(alternate[-2]), StringName(alternate[-1]), avoided)
	if last == -1 or last == avoided:
		return flank_rooms
	var last_pts := _connection_approach_points(last, StringName(alternate[-2]))
	var ord_pts := _connection_approach_points(avoided, StringName(direct[-2]))
	if last_pts.is_empty() or ord_pts.is_empty():
		return flank_rooms
	var approach := last_pts[-1]
	var ordinary := ord_pts[-1]
	var a := Vector2(approach.x - known.x, approach.z - known.z)
	var b := Vector2(ordinary.x - known.x, ordinary.z - known.z)
	if a.length() < 2.7 or b.length() < 0.5 or absf(a.angle_to(b)) < PI / 4.0:
		return flank_rooms
	var waypoints: Array[Vector3] = [actor.global_position]
	var connections: Array[int] = []
	for i in range(alternate.size() - 1):
		var edge := _connection_between(StringName(alternate[i]), StringName(alternate[i + 1]), avoided)
		if edge == -1:
			return flank_rooms
		connections.append(edge)
		waypoints.append_array(_connection_approach_points(edge, StringName(alternate[i])))
	var stitched := _stitch_waypoints(waypoints)
	var distance := 0.0
	var ext_base := level.layout.connections.size()
	for i in range(stitched.size() - 1):
		distance += stitched[i].distance_to(stitched[i + 1])
		for edge in range(ext_base):
			if edge not in connections and _crosses_connection(edge, stitched[i], stitched[i + 1]):
				return flank_rooms  # Reject shortcuts through a connection outside the chosen route.
		for p in range(level.exterior_portals.size()):
			if (ext_base + p) not in connections and _crosses_exterior_portal(p, stitched[i], stitched[i + 1]):
				return flank_rooms
	if stitched.is_empty() or distance > max_walk:
		return flank_rooms
	var candidates := MissionWorld.in_group(actor, &"modular_door")
	var crossed := _doors_along(stitched, candidates)
	if _has_locked_door(crossed):
		return flank_rooms
	points = stitched
	doors = crossed
	destination = approach
	_fixed_connections = connections
	flank_rooms = PackedStringArray(alternate)
	status = "moving"
	return flank_rooms


func _inside_room(id: StringName, pos: Vector3) -> bool:
	if id == EXTERIOR_ROOM:
		return _is_exterior_point(level, pos)
	var room := level.get_node_or_null(str(id)) as Node3D
	var item := level.layout.instance(id)
	return room != null and item != null and item.module.occupied.grow(0.3).has_point(room.to_local(pos))


func _exterior_portal_parts(portal_idx: int) -> PackedStringArray:
	return _exterior_portal_parts_for(level, portal_idx)


func _exterior_portal_door(portal_idx: int) -> ModularDoor:
	return _exterior_portal_door_for(level, portal_idx)


func _exterior_portal_points(portal_idx: int) -> Array[Vector3]:
	return _exterior_portal_points_for(level, portal_idx)


func _connection_between(a: StringName, b: StringName, excluded: int = -1) -> int:
	for i in range(level.layout.connections.size()):
		if i == excluded or _is_connection_locked(i):
			continue
		var edge := level.layout.connections[i]
		if (edge.from_instance == a and edge.to_instance == b) or (edge.from_instance == b and edge.to_instance == a):
			return i
	if a == EXTERIOR_ROOM or b == EXTERIOR_ROOM:
		var target_inst := str(b if a == EXTERIOR_ROOM else a)
		var base := level.layout.connections.size()
		for p in range(level.exterior_portals.size()):
			var edge_id := base + p
			if edge_id == excluded or _is_connection_locked(edge_id):
				continue
			var parts := _exterior_portal_parts(p)
			if parts.size() == 2 and parts[0] == target_inst:
				return edge_id
	return -1


func _walking_graph(excluded: int = -1) -> Dictionary:
	return _walking_graph_for(level, excluded)


func _crosses_exterior_portal(portal_idx: int, start: Vector3, end: Vector3) -> bool:
	var parts := _exterior_portal_parts(portal_idx)
	if parts.size() != 2:
		return false
	var room := level.get_node_or_null(parts[0]) as Node3D
	var item := level.layout.instance(StringName(parts[0]))
	if room == null or item == null or item.module == null:
		return false
	var socket := item.module.socket(StringName(parts[1]))
	if socket == null:
		return false
	var inverse := (room.global_transform * socket.local_transform).affine_inverse()
	var a := inverse * start
	var b := inverse * end
	if a.z * b.z > 0.0 or is_equal_approx(a.z, b.z):
		return false
	var hit := a.lerp(b, a.z / (a.z - b.z))
	return absf(hit.x) <= socket.width / 2 + 0.3 and hit.y > -1.0 and hit.y < socket.height + 1.0


## Native socket plane, including open passages without a runtime door node.
func _crosses_connection(index: int, start: Vector3, end: Vector3) -> bool:
	var edge := level.layout.connections[index]
	var room := level.get_node(str(edge.from_instance)) as Node3D
	var socket := level.layout.instance(edge.from_instance).module.socket(edge.from_socket)
	var inverse := (room.global_transform * socket.local_transform).affine_inverse()
	var a := inverse * start
	var b := inverse * end
	if a.z * b.z > 0.0 or is_equal_approx(a.z, b.z):
		return false
	var hit := a.lerp(b, a.z / (a.z - b.z))
	return absf(hit.x) <= socket.width / 2 + 0.3 and hit.y > -1.0 and hit.y < socket.height + 1.0


func _plan(goal: Vector3) -> void:
	destination = goal
	index = 0
	doors.clear()
	blocked_door = null
	last_position = Vector3.INF
	stall_time = 0.0
	points = level.local_path(actor.global_position, goal)
	if points.is_empty() or points[-1].distance_to(goal) > 1.0:
		points.clear()
		status = "unreachable"
		return
	var candidates := MissionWorld.in_group(actor, &"modular_door")
	doors = _doors_along(points, candidates)
	if _has_locked_door(doors):
		if _reroute_around_locked_doors(goal, candidates):
			return
		_locked_ahead()
		return
	status = "moving"


func _doors_along(path_points: PackedVector3Array, candidates: Array[Node]) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for segment in range(path_points.size() - 1):
		for node in candidates:
			var door := node as ModularDoor
			if door != null and level.is_ancestor_of(door) and _segment_crosses(door, path_points[segment], path_points[segment + 1]):
				if found.is_empty() or found[-1]["door"] != door:
					found.append({"door": door, "segment": segment})
	# A single navmesh leg can cross several doors; open the closest one first.
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.segment != b.segment:
			return a.segment < b.segment
		var origin := path_points[int(a.segment)]
		return origin.distance_squared_to(a.door.global_position) < origin.distance_squared_to(b.door.global_position)
	)
	return found


func _has_locked_door(door_list: Array[Dictionary]) -> bool:
	for entry in door_list:
		var door := entry["door"] as ModularDoor
		if is_instance_valid(door) and door.locked:
			return true
	return false


func _locked_ahead() -> bool:
	for entry in doors:
		var door := entry["door"] as ModularDoor
		if is_instance_valid(door) and door.locked:
			blocked_door = door
			status = "blocked_door"
			return true
	return false


static func _segment_crosses_static(door: ModularDoor, pt_a: Vector3, pt_b: Vector3) -> bool:
	var a := door.to_local(pt_a)
	var b := door.to_local(pt_b)
	if a.z * b.z > 0.0 or is_equal_approx(a.z, b.z):
		return false
	var hit := a.lerp(b, a.z / (a.z - b.z))
	return absf(hit.x) <= door.width / 2 + 0.3 and hit.y > -1.0 and hit.y < door.height + 1.0


func _segment_crosses(door: ModularDoor, pt_a: Vector3, pt_b: Vector3) -> bool:
	return _segment_crosses_static(door, pt_a, pt_b)


func _reroute_around_locked_doors(goal: Vector3, candidates: Array[Node]) -> bool:
	if level == null or level.layout == null:
		return false
	var from_room := _room_at(actor.global_position)
	var to_room := _room_at(goal)
	if from_room == &"" or to_room == &"" or from_room == to_room:
		return false
	# Use the authored walking graph with current door locks, never mutate the layout.
	var links := _walking_graph()
	var room_seq := LevelTopology.path(links, str(from_room), str(to_room))
	if room_seq.is_empty():
		return false
	for waypoints: Array in _detour_waypoint_sets_for(level, actor.global_position, goal, room_seq, links):
		var typed_wps: Array[Vector3] = []
		for wp: Variant in waypoints:
			typed_wps.append(wp as Vector3)
		if _try_apply_stitched_route(typed_wps, candidates):
			return true
	return false


func _try_apply_stitched_route(waypoints: Array[Vector3], candidates: Array[Node]) -> bool:
	if waypoints.size() < 2:
		return false
	var stitched := _stitch_waypoints(waypoints)
	if stitched.is_empty():
		return false
	var stitched_doors := _doors_along(stitched, candidates)
	if _has_locked_door(stitched_doors):
		return false
	points = stitched
	doors = stitched_doors
	index = 0
	blocked_door = null
	status = "moving"
	return true


func _stitch_waypoints(waypoints: Array[Vector3]) -> PackedVector3Array:
	return _stitch_waypoints_for(level, waypoints)


func _is_connection_locked(conn_index: int) -> bool:
	return _is_connection_locked_for(level, conn_index)


func _room_at(pos: Vector3) -> StringName:
	return _room_at_for(level, pos)


func _room_waypoint(room_id: StringName) -> Vector3:
	return _room_waypoint_for(level, room_id, actor.global_position)


func _connection_approach_points(conn_index: int, from_room: StringName) -> Array[Vector3]:
	return _connection_approach_points_for(level, conn_index, from_room)


static var perf_profile_enabled: bool = false
static var perf_nearby_calls: int = 0
static var perf_nearby_candidates_checked: int = 0
static var perf_nearby_usec_total: int = 0

const NEARBY_RADIUS := 3.2
const NEARBY_RADIUS_SQ := NEARBY_RADIUS * NEARBY_RADIUS
const NEARBY_CELL_SIZE := 4.0

## Shared per-physics-frame, world-scoped spatial grid for _nearby_npcs().
## Rebuilt at most once per physics frame per MissionWorld (or container fallback) so N moving
## NPCs perform O(N) container collection instead of O(N^2) container scans, while preserving
## strict split-world isolation.
static var _nearby_cache_frame: int = -1
static var _nearby_cache_by_scope: Dictionary = {}


static func reset_perf_counters() -> void:
	perf_nearby_calls = 0
	perf_nearby_candidates_checked = 0
	perf_nearby_usec_total = 0


static func invalidate_nearby_cache() -> void:
	_nearby_cache_frame = -1
	_nearby_cache_by_scope.clear()


static func _nearby_grid_for_actor(subject: CharacterBody3D) -> Dictionary:
	var frame: int = Engine.get_physics_frames()
	if frame != _nearby_cache_frame:
		_nearby_cache_frame = frame
		_nearby_cache_by_scope.clear()

	var world := MissionWorld.of(subject)
	var parent := subject.get_parent()
	var world_id: int = world.get_instance_id() if world != null else 0
	var parent_id: int = (
		parent.get_instance_id()
		if (parent != null and parent.name != "Enemies" and parent.name != "Allies")
		else 0
	)
	var scope_key := Vector2i(world_id, parent_id)
	if _nearby_cache_by_scope.has(scope_key):
		return _nearby_cache_by_scope[scope_key] as Dictionary

	var containers: Array[Node] = []
	if world != null and world.is_in_group(MissionWorld.GROUP):
		for group_name: String in ["Enemies", "Allies"]:
			var found := world.get_node_or_null(group_name)
			if found != null and not containers.has(found):
				containers.append(found)
	else:
		for group_name: String in ["Enemies", "Allies"]:
			var found := MissionWorld.find(subject, group_name)
			if found != null and not containers.has(found):
				containers.append(found)
	if parent != null and not containers.has(parent):
		containers.append(parent)

	var grid: Dictionary = {}
	var seen_ids: Dictionary = {}
	for container in containers:
		for child in container.get_children():
			var other := child as CharacterBody3D
			if (
				other == null
				or not is_instance_valid(other)
				or not other.is_inside_tree()
				or other.collision_layer == 0
			):
				continue
			var oid: int = other.get_instance_id()
			if seen_ids.has(oid):
				continue
			seen_ids[oid] = true
			var pos := other.global_position
			var cell := Vector2i(int(floor(pos.x / NEARBY_CELL_SIZE)), int(floor(pos.z / NEARBY_CELL_SIZE)))
			var bucket: Array
			if grid.has(cell):
				bucket = grid[cell] as Array
			else:
				bucket = []
				grid[cell] = bucket
			bucket.append(other)

	_nearby_cache_by_scope[scope_key] = grid
	return grid


func _nearby_npcs(here: Vector3) -> Array[CharacterBody3D]:
	var t0: int = Time.get_ticks_usec() if perf_profile_enabled else 0
	if perf_profile_enabled:
		perf_nearby_calls += 1
	var result: Array[CharacterBody3D] = []
	if actor == null or not is_instance_valid(actor) or not actor.is_inside_tree():
		if perf_profile_enabled:
			perf_nearby_usec_total += Time.get_ticks_usec() - t0
		return result
	var grid := _nearby_grid_for_actor(actor)
	var cx: int = int(floor(here.x / NEARBY_CELL_SIZE))
	var cz: int = int(floor(here.z / NEARBY_CELL_SIZE))
	for dx: int in range(-1, 2):
		for dz: int in range(-1, 2):
			var cell := Vector2i(cx + dx, cz + dz)
			if not grid.has(cell):
				continue
			var bucket: Array = grid[cell] as Array
			for item: Variant in bucket:
				if perf_profile_enabled:
					perf_nearby_candidates_checked += 1
				var other := item as CharacterBody3D
				if (
					other == null
					or other == actor
					or not is_instance_valid(other)
					or not other.is_inside_tree()
					or other.collision_layer == 0
				):
					continue
				var opos := other.global_position
				if absf(opos.y - here.y) > 1.0:
					continue
				var ddx: float = opos.x - here.x
				var ddz: float = opos.z - here.z
				if ddx * ddx + ddz * ddz <= NEARBY_RADIUS_SQ:
					result.append(other)
	if perf_profile_enabled:
		perf_nearby_usec_total += Time.get_ticks_usec() - t0
	return result


func _avoid_corridor_npc(here: Vector3, target: Vector3) -> Vector3:
	return _avoid_corridor_npc_with(here, target, _nearby_npcs(here))


func _avoid_corridor_npc_with(here: Vector3, target: Vector3, nearby: Array[CharacterBody3D]) -> Vector3:
	var to_next := Vector3(target.x - here.x, 0.0, target.z - here.z)
	if to_next.length_squared() < 0.0001:
		return target
	if nearby.is_empty():
		return target
	var dir := to_next.normalized()
	var right := dir.cross(Vector3.UP).normalized()
	for other in nearby:
		var rel := Vector3(other.global_position.x - here.x, 0.0, other.global_position.z - here.z)
		var dist := rel.length()
		if dist > 3.0:
			continue
		var forward_dist := dir.dot(rel)
		# Only yield to actors ahead of us along our travel heading
		if forward_dist <= 0.2:
			continue
		# Squadmates on the same patrol route do not pass each other head-on
		# unless moving in opposing directions (e.g. patrol loops or backtracking).
		if "patrol_points" in other and "patrol_points" in actor:
			var other_patrol: Array = other.get("patrol_points")
			var my_patrol: Array = actor.get("patrol_points")
			if not my_patrol.is_empty() and other_patrol == my_patrol:
				var opposing := false
				var other_vel_flat := Vector3(other.velocity.x, 0.0, other.velocity.z)
				if other_vel_flat.length_squared() > 0.05 and dir.dot(other_vel_flat.normalized()) < -0.2:
					opposing = true
				elif "navigator" in other and other.navigator != null and "level_route" in other.navigator:
					var route := other.navigator.get("level_route") as LevelNavigator
					if route != null and route.status == "moving" and route.points.size() > route.index:
						var other_target: Vector3 = route.points[route.index]
						var other_dir := Vector3(other_target.x - other.global_position.x, 0.0, other_target.z - other.global_position.z)
						if other_dir.length_squared() > 0.01 and dir.dot(other_dir.normalized()) < -0.2:
							opposing = true
				if not opposing:
					continue
		# Actors moving in our travel direction are marching ahead, not oncoming
		var other_vel := other.velocity
		other_vel.y = 0.0
		if other_vel.length_squared() > 0.05 and dir.dot(other_vel.normalized()) > 0.1:
			continue
		# Lateral offset: only pass if other is within the corridor width and not already to our right
		var lat_dist := right.dot(rel)
		if lat_dist > 0.35 or lat_dist < -1.5:
			continue
		var ahead := 0.5 if dist < 1.5 else 0.8
		var wanted := here + dir * ahead + right * 0.45
		var spot := NavigationServer3D.map_get_closest_point(level.navigation_map, wanted)
		if absf(spot.y - here.y) <= 1.0 and Vector2(spot.x - here.x, spot.z - here.z).length() > 0.1:
			return spot
	return target


func next_position(goal: Vector3, delta: float = 1.0 / 60.0) -> Vector3:
	var here := actor.global_position
	if not is_instance_valid(level) or not level.ready_for_navigation:
		status = "waiting_for_navigation"
		return here
	if not flank_rooms.is_empty():
		if destination.distance_to(goal) > 0.5:
			status = "unreachable"
			return here
		for connection in _fixed_connections:
			if _is_connection_locked(connection):
				status = "blocked_door"
				return here
		if status in ["unreachable", "blocked_door", "stuck"]:
			return here
	if destination == Vector3.INF or destination.distance_to(goal) > 0.5:
		replans = 0
		_plan(goal)
	if status in ["unreachable", "blocked_door", "stuck"]:
		# Hold in place and re-check; a door may be unlocked or an obstacle may clear.
		retry_time += delta
		if retry_time < 1.0:
			return here
		retry_time = 0.0
		var held := status
		_plan(goal)
		if status != "moving":
			return here
		if held == "stuck":
			replans = 0
	if here.distance_to(goal) < 0.5:
		status = "arrived"
		return here
	if status == "moving":
		if last_position == Vector3.INF or here.distance_to(last_position) > 0.15:
			last_position = here
			stall_time = 0.0
		else:
			stall_time += delta
		if stall_time > STALL_SECONDS:
			if not flank_rooms.is_empty():
				status = "stuck"
				return here
			replans += 1
			if replans > MAX_REPLANS:
				status = "stuck"
				return here
			_plan(goal)
			if status != "moving":
				return here
	var nearby := _nearby_npcs(here)
	var look_point := points[min(index + 1, points.size() - 1)] if index < points.size() - 1 and Vector2(points[index].x - here.x, points[index].z - here.z).length() < 0.9 else points[index]
	var look_avoided := _avoid_corridor_npc_with(here, look_point, nearby)
	var avoiding := look_avoided != look_point
	while index < points.size() - 1:
		var offset := points[index] - here
		var reach := 0.55 if avoiding else 0.25
		if Vector2(offset.x, offset.z).length() > reach or absf(offset.y) > 1.0:
			break
		index += 1
	while not doors.is_empty() and index > int(doors[0]["segment"]) + 1:
		doors.pop_front()
	if _locked_ahead():
		if not flank_rooms.is_empty():
			return here
		_plan(goal)
		if status != "moving":
			return here
	if not doors.is_empty():
		var door := doors[0]["door"] as ModularDoor
		if is_instance_valid(door) and here.distance_to(door.global_position) <= DOOR_REACH:
			if not door.open_for(actor):
				status = "waiting_for_door"
				return here
	status = "moving"
	if points[index] == look_point:
		return look_avoided
	return _avoid_corridor_npc_with(here, points[index], nearby)
