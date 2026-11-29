@tool
class_name LevelNavigation
extends RefCounted


static func profile() -> NavigationMesh:
	var mesh := NavigationMesh.new()
	mesh.agent_radius = 0.6
	mesh.agent_height = 1.9
	mesh.agent_max_climb = 0.2
	mesh.agent_max_slope = 42
	mesh.cell_size = 0.15
	mesh.cell_height = 0.1
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 1
	return mesh


static func bake(root: Node3D) -> NavigationMesh:
	var mesh := profile()
	var doors: Dictionary = {}
	for door in root.get_tree().get_nodes_in_group("modular_door"):
		if root.is_ancestor_of(door) and not (door.is_security and door.locked):
			doors[door] = door.collision_layer
			door.collision_layer = 0
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, root)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	for door: StaticBody3D in doors:
		door.collision_layer = doors[door]
	return mesh


static func component_anchors(root: LevelAssembly) -> Dictionary:
	var anchors := {}
	if root == null or root.layout == null:
		return anchors
	var graph := {}
	for item in root.layout.instances:
		graph[item.id] = []
	for edge in root.layout.connections:
		if graph.has(edge.from_instance) and graph.has(edge.to_instance):
			graph[edge.from_instance].append(edge.to_instance)
			graph[edge.to_instance].append(edge.from_instance)
	var assigned := {}
	for item in root.layout.instances:
		if assigned.has(item.id):
			continue
		var component: Array[StringName] = []
		var queue: Array[StringName] = [item.id]
		while not queue.is_empty():
			var id: StringName = queue.pop_front()
			if assigned.has(id):
				continue
			assigned[id] = true
			component.append(id)
			for other: StringName in graph.get(id, []):
				if not assigned.has(other):
					queue.append(other)
		var anchor_pos: Vector3
		if root.layout.entry_instance in component:
			anchor_pos = root.marker(root.layout.entry_instance, root.layout.entry_marker)
		else:
			anchor_pos = root.marker(component[0], &"entry")
		for member_id: StringName in component:
			anchors[member_id] = anchor_pos
	return anchors


static func validate_regions(
	root: LevelAssembly, check_cross_component: bool = true
) -> PackedStringArray:
	var errors := PackedStringArray()
	var default_start := root.marker(root.layout.entry_instance, root.layout.entry_marker)
	var anchors := {} if check_cross_component else component_anchors(root)
	var locked := PackedStringArray()
	for i in range(root.layout.connections.size()):
		var door := root.get_node_or_null("Door_%03d" % i) as ModularDoor
		if door != null and door.is_security and door.locked:
			locked.append(str(door.security_id))
	if check_cross_component:
		for door: ModularDoor in root.exterior_door_nodes():
			if door.is_security and door.locked:
				locked.append(str(door.security_id))
	for item in root.layout.instances:
		var start: Vector3 = (
			default_start
			if check_cross_component
			else anchors.get(item.id, root.marker(item.id, &"entry"))
		)
		var goal := root.marker(item.id, &"entry")
		var path := root.local_path(start, goal)
		if path.is_empty() or path[-1].distance_to(goal) > .5:
			errors.append(
				(
					"Blocked navigation region: %s (locked connections: %s)"
					% [item.id, ", ".join(locked)]
				)
			)
	return errors
