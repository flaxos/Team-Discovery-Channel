class_name MissionDestructibleTarget
extends StaticBody3D
## Server-authoritative destructible objective collider attached at room props/machinery.

signal hull_changed(current_hp: float, max_hp: float)
signal destroyed

const DEFAULT_EXTENTS := Vector3(1.6, 1.8, 1.6)

var objectives: MissionObjectives
var objective: MissionObjective
var health_component: HealthComponent
var label: Label3D
var is_destroyed: bool = false
var _handling_c4_bonus: bool = false
var _has_applied_wreck: bool = false
var _had_live_state: bool = false


func _ready() -> void:
	add_to_group(&"destructible_objective")
	var extents: Vector3 = _resolve_extents()
	var shape_node := CollisionShape3D.new()
	shape_node.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = extents
	shape_node.shape = box
	shape_node.position = Vector3(0.0, extents.y * 0.5, 0.0)
	add_child(shape_node)

	health_component = HealthComponent.new()
	health_component.name = "HealthComponent"
	health_component.is_structural = true
	var hp_cap: float = maxf(10.0, objective.max_hull if objective != null else 250.0)
	health_component.max_health = hp_cap
	health_component.current_health = hp_cap
	add_child(health_component)
	health_component.damage_taken.connect(_on_damage_taken)
	health_component.health_changed.connect(_on_health_changed)
	health_component.died.connect(_on_died)

	label = Label3D.new()
	label.name = "HullLabel"
	label.position = Vector3(0.0, extents.y + 0.50, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = false
	label.font_size = 34
	label.pixel_size = 0.0036
	label.outline_size = 7
	label.modulate = Color(1.0, 0.72, 0.28)
	add_child(label)
	var bindings := get_node_or_null("/root/KeybindingManager")
	if bindings != null and bindings.has_method(&"bind_waypoint_label"):
		bindings.call(&"bind_waypoint_label", self, label)

	collision_mask = 0
	refresh()
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		call_deferred(&"_request_late_join_snapshot")


func _exit_tree() -> void:
	if is_in_group(&"destructible_objective"):
		remove_from_group(&"destructible_objective")


func hull_ratio() -> float:
	if health_component == null or health_component.max_health <= 0.0:
		return 0.0 if is_destroyed else 1.0
	return clampf(health_component.current_health / health_component.max_health, 0.0, 1.0)


func refresh() -> void:
	var enabled_now: bool = _is_objective_enabled()
	collision_layer = 4 if (enabled_now and not is_destroyed) else 0
	if label == null:
		return
	var active_now: bool = objectives != null and objective == objectives.current() and enabled_now
	label.visible = active_now and not is_destroyed
	if label.visible and health_component != null:
		var pct: int = int(round(hull_ratio() * 100.0))
		var action_hint: String = objective.prompt if objective != null and not objective.prompt.is_empty() else "DESTROY TARGET"
		label.text = "%s (%d%% HULL)" % [action_hint, pct]


func apply_hull_damage(amount: float, source: Node = null, damage_type: String = "bullet") -> void:
	if is_destroyed or health_component == null:
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	if not _is_objective_enabled():
		return
	health_component.take_damage(amount, source, damage_type)


func _is_objective_enabled() -> bool:
	if objectives == null or objective == null or objectives.definition == null:
		return true
	var idx: int = objectives.definition.objectives.find(objective)
	if idx < 0:
		return true
	return objectives.is_objective_enabled(idx)


func _on_damage_taken(_amount: float, source: Node, damage_type: String) -> void:
	if is_destroyed or health_component == null or _handling_c4_bonus:
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	if objective != null and objective.allow_c4_instant and damage_type == "c4_explosion" and health_component.current_health > 0.0:
		_handling_c4_bonus = true
		health_component.take_damage(health_component.current_health + 10.0, source, "c4_sabotage")
		_handling_c4_bonus = false


func _on_health_changed(current_hp: float, max_hp: float) -> void:
	refresh()
	hull_changed.emit(current_hp, max_hp)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		SGCNetworkManager.mission_rpc(self, &"sync_state", [current_hp, max_hp, is_destroyed])


func _on_died() -> void:
	if is_destroyed:
		return
	is_destroyed = true
	collision_layer = 0
	refresh()
	_apply_destroyed_visuals(true)
	destroyed.emit()
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		if objectives != null and objective != null:
			objectives.complete_destructible(objective)
		if multiplayer.has_multiplayer_peer():
			var max_hp: float = health_component.max_health if health_component != null else 250.0
			SGCNetworkManager.mission_rpc(self, &"sync_state", [0.0, max_hp, true])


func _request_late_join_snapshot() -> void:
	if not is_inside_tree() or not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		return
	if multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		request_snapshot.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func request_snapshot() -> void:
	if not multiplayer.is_server() or health_component == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id > 0:
		sync_state.rpc_id(sender_id, health_component.current_health, health_component.max_health, is_destroyed)


@rpc("authority", "call_remote", "reliable")
func sync_state(p_hp: float, p_max_hp: float, p_destroyed: bool) -> void:
	var was_destroyed: bool = is_destroyed
	if not p_destroyed:
		_had_live_state = true
	is_destroyed = p_destroyed
	if health_component != null:
		health_component.max_health = maxf(1.0, p_max_hp)
		health_component.current_health = clampf(p_hp, 0.0, health_component.max_health)
		health_component.is_dead = p_destroyed
	refresh()
	hull_changed.emit(p_hp, p_max_hp)
	if is_destroyed:
		var animate_blast: bool = (not was_destroyed) and _had_live_state
		_apply_destroyed_visuals(animate_blast)
		destroyed.emit()


func _apply_destroyed_visuals(animate_blast: bool) -> void:
	if _has_applied_wreck:
		return
	_has_applied_wreck = true
	var host := get_parent() as Node3D
	if host == null:
		return
	var target_node: Node3D = _resolve_wreck_visual_node(host)
	if target_node == null:
		return
	var visuals := target_node.get_node_or_null("Visuals") as Node3D
	var scan_root: Node = visuals if visuals != null else target_node
	for node: Node in scan_root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or not mi.visible or mi == label:
			continue
		if mi.name == "HullLabel" or mi.name == "ObjectiveBeacon":
			continue
		var src_mat: Material = mi.material_override if mi.material_override != null else (mi.mesh.surface_get_material(0) if mi.mesh != null and mi.mesh.get_surface_count() > 0 else null)
		if src_mat is StandardMaterial3D:
			var charred := (src_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			charred.emission_enabled = false
			charred.albedo_color = Color(
				charred.albedo_color.r * 0.34,
				charred.albedo_color.g * 0.32,
				charred.albedo_color.b * 0.30,
				charred.albedo_color.a
			)
			charred.metallic = minf(charred.metallic, 0.15)
			charred.roughness = maxf(charred.roughness, 0.90)
			mi.material_override = charred
	if visuals != null:
		visuals.rotation += Vector3(0.05, 0.0, -0.07)
	if animate_blast and DisplayServer.get_name() != "headless" and is_inside_tree():
		var fx_pos: Vector3 = target_node.global_position + Vector3(0.0, 0.9, 0.0)
		_spawn_blast_flash(fx_pos)
		if ResourceLoader.exists("res://audio/sfx_explosion.wav"):
			var audio := AudioStreamPlayer3D.new()
			audio.stream = load("res://audio/sfx_explosion.wav")
			audio.bus = &"SFX"
			audio.max_distance = 75.0
			audio.unit_size = 16.0
			var fx_parent: Node = MissionWorld.fx_parent(self)
			if fx_parent == null:
				fx_parent = get_parent()
			if fx_parent != null:
				fx_parent.add_child(audio)
				audio.global_position = fx_pos
				audio.finished.connect(audio.queue_free)
				audio.play()
			else:
				audio.free()


func _resolve_wreck_visual_node(host: Node3D) -> Node3D:
	for node: Node in host.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null and mi.visible and mi != label and mi.name != "ObjectiveBeacon":
			return host
	# Some objectives attach to an empty Marker3D (`system_objective`); char the nearest sibling room prop.
	var module_node := host.get_parent()
	while module_node != null and not (module_node is LevelModule):
		module_node = module_node.get_parent()
	if module_node == null:
		return null
	var room_content := module_node.get_node_or_null("Attachments/RoomContent")
	if room_content == null:
		return null
	var best_prop: Node3D = null
	var best_dist: float = 4.5
	for sibling: Node in room_content.get_children():
		var s3 := sibling as Node3D
		if s3 == null or s3 == host:
			continue
		if s3.get_node_or_null("Visuals") == null:
			continue
		var d := s3.global_position.distance_to(host.global_position)
		if d < best_dist:
			best_dist = d
			best_prop = s3
	return best_prop


func _spawn_blast_flash(world_pos: Vector3) -> void:
	var flash := MeshInstance3D.new()
	flash.name = "SabotageFlash"
	var sphere := SphereMesh.new()
	sphere.radius = 1.65
	sphere.height = 3.3
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.56, 0.18, 0.85)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.52, 0.15)
	mat.emission_energy_multiplier = 2.6
	sphere.material = mat
	flash.mesh = sphere
	var flash_parent: Node = MissionWorld.fx_parent(self)
	if flash_parent == null:
		flash_parent = get_parent()
	if flash_parent == null:
		flash.free()
		return
	flash.top_level = true
	flash_parent.add_child(flash)
	flash.global_position = world_pos
	var tw := flash.create_tween()
	tw.set_parallel(true)
	tw.tween_property(flash, "scale", Vector3.ONE * 1.9, 0.42)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.42)
	tw.set_parallel(false)
	tw.tween_callback(flash.queue_free)


func _resolve_extents() -> Vector3:
	var host := get_parent() as Node
	if host != null and host.has_meta(&"attachment_bounds"):
		var raw: Variant = host.get_meta(&"attachment_bounds")
		if raw is AABB:
			var aabb: AABB = raw as AABB
			return Vector3(maxf(1.0, aabb.size.x), maxf(1.2, aabb.size.y), maxf(1.0, aabb.size.z))
	return DEFAULT_EXTENTS
