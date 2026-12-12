class_name ModularDoor
extends StaticBody3D
signal access_changed(access_id: StringName, is_locked: bool)
@export var security_id: StringName
@export var is_security := false
@export var locked := false
@export var visual_theme: StringName = &""
@export var width: float = 3.0
@export var height: float = 2.8
## Seconds after an AI clears the door; zero leaves AI-opened doors open.
@export var auto_close_delay: float = 2.5
var is_open := false
var prompt: Label3D
var _status_strips: Array[MeshInstance3D] = []
var _locked_status_mat: StandardMaterial3D
var _unlocked_status_mat: StandardMaterial3D
var _ai_auto_close_timer: float = 0.0
var _last_ai_actor: Node3D = null
var _waiting_navigation := false
var _pending_open := false
var _pending_locked := false
var _audio_player: AudioStreamPlayer3D = null
var _audio_ready: bool = false


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("modular_door")
	var shape := BoxShape3D.new()
	shape.size = Vector3(width - 0.08, height - 0.05, 0.16)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = height / 2
	add_child(collision)
	var visual := _build_panel_visuals(_resolve_visual_theme())
	add_child(visual)
	prompt = Label3D.new()
	prompt.position = Vector3(0, height + 0.25, 0)
	prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	prompt.font_size = 20
	add_child(prompt)
	_apply_open(false)
	if DisplayServer.get_name() != "headless" and ResourceLoader.exists("res://audio/sfx_modular_door.wav"):
		_audio_player = AudioStreamPlayer3D.new()
		_audio_player.name = "DoorSlideAudio"
		_audio_player.stream = load("res://audio/sfx_modular_door.wav")
		if AudioServer.get_bus_index("SFX") != -1:
			_audio_player.bus = &"SFX"
		_audio_player.max_distance = 22.0
		_audio_player.unit_size = 5.0
		_audio_player.volume_db = -3.0
		add_child(_audio_player)
	_audio_ready = true
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		# In full NetworkManager sessions, GateRoom pushes door snapshots from the server once
		# both sides have finished baking (avoiding premature RPCs before ExteriorDoor_* exist).
		var net: Node = get_node_or_null("/root/NetworkManager")
		if net == null or not bool(net.call(&"is_in_active_session")):
			request_snapshot.rpc_id(1)


func _physics_process(delta: float) -> void:
	if not is_inside_tree() or multiplayer.multiplayer_peer == null or not multiplayer.is_server():
		return
	if _ai_auto_close_timer <= 0.0:
		return
	if not is_open or locked or auto_close_delay <= 0.0:
		_ai_auto_close_timer = 0.0
		return
	if _has_nearby_npc(2.5):
		_ai_auto_close_timer = auto_close_delay
		return
	_ai_auto_close_timer -= delta
	if _ai_auto_close_timer <= 0.0:
		if _can_close():
			_toggle()
			_ai_auto_close_timer = 0.0
		else:
			_ai_auto_close_timer = 0.2


func _has_nearby_npc(radius: float) -> bool:
	if (
		is_instance_valid(_last_ai_actor)
		and _last_ai_actor.is_inside_tree()
		and global_position.distance_to(_last_ai_actor.global_position) <= radius
	):
		return true
	var world := MissionWorld.of(self)
	for group_name: String in ["Enemies", "Allies"]:
		var container := world.get_node_or_null(group_name) if (world != null and world.is_in_group(MissionWorld.GROUP)) else MissionWorld.find(self, group_name)
		if container == null:
			continue
		for child in container.get_children():
			var npc := child as CharacterBody3D
			if npc != null and npc.collision_layer != 0 and global_position.distance_to(npc.global_position) <= radius:
				var npc_health := npc.get_node_or_null("HealthComponent") as HealthComponent
				if npc_health != null and npc_health.is_dead:
					continue
				return true
	return false


func interact(player: Node = null) -> void:
	if (
		player == null
		or not player is Node3D
		or global_position.distance_to(player.global_position) > 3.2
	):
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_toggle.rpc_id(1, player.get_path())
	else:
		_toggle()


func _toggle() -> void:
	if multiplayer.multiplayer_peer == null or not multiplayer.is_server():
		return
	if locked or (is_open and not _can_close()):
		return
	var open := not is_open
	sync_open(open)
	SGCNetworkManager.mission_rpc(self, &"sync_open", [open])


## Authorised opening for server-owned AI: same reach and lock rules as a player request.
## Never unlocks. Doors opened by AI close later when clear; manually opened doors stay open.
func open_for(actor: Node3D) -> bool:
	if (
		multiplayer.multiplayer_peer == null
		or not multiplayer.is_server()
		or actor == null
		or actor.get_multiplayer_authority() != 1
		or global_position.distance_to(actor.global_position) > 3.2
	):
		return false
	var opened_by_ai := not is_open or _ai_auto_close_timer > 0.0
	if not is_open:
		_toggle()
	if is_open and opened_by_ai and auto_close_delay > 0.0:
		_last_ai_actor = actor
		_ai_auto_close_timer = auto_close_delay
	return is_open


func _can_close() -> bool:
	var shape := BoxShape3D.new()
	shape.size = Vector3(width - 0.08, height - 0.05, 0.3)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = global_transform * Transform3D(Basis.IDENTITY, Vector3(0, height / 2, 0))
	query.collision_mask = 6
	var exclude_dead: Array[RID] = []
	var world := MissionWorld.of(self)
	for group_name: String in ["Enemies", "Allies"]:
		var container := world.get_node_or_null(group_name) if (world != null and world.is_in_group(MissionWorld.GROUP)) else MissionWorld.find(self, group_name)
		if container == null:
			continue
		for child in container.get_children():
			var npc := child as CollisionObject3D
			if npc != null:
				var npc_health := npc.get_node_or_null("HealthComponent") as HealthComponent
				if npc_health != null and npc_health.is_dead:
					exclude_dead.append(npc.get_rid())
	if not exclude_dead.is_empty():
		query.exclude = exclude_dead
	return get_world_3d().direct_space_state.intersect_shape(query).is_empty()


func set_locked(value: bool) -> bool:
	if not multiplayer.is_server() or not is_security or (value and is_open and not _can_close()):
		return false
	var open := is_open and not value
	sync_security_state(open, value)
	SGCNetworkManager.mission_rpc(self, &"sync_security_state", [open, value])
	return true


@rpc("authority", "call_local", "reliable")
func sync_security_state(open: bool, value: bool) -> void:
	if _defer_security_state(open, value):
		return
	var changed := locked != value
	locked = value
	_apply_open(open)
	if changed:
		access_changed.emit(security_id, locked)


@rpc("any_peer", "call_remote", "reliable")
func request_toggle(player_path: NodePath) -> void:
	if not multiplayer.is_server():
		return
	var player := get_node_or_null(player_path) as CharacterBody3D
	if (
		player == null
		or player.get_multiplayer_authority() != multiplayer.get_remote_sender_id()
		or player.global_position.distance_to(global_position) > 3.2
	):
		return
	_toggle()


@rpc("any_peer", "call_remote", "reliable")
func request_snapshot() -> void:
	if multiplayer.is_server():
		sync_security_state.rpc_id(multiplayer.get_remote_sender_id(), is_open, locked)


@rpc("authority", "call_local", "reliable")
func sync_open(open: bool) -> void:
	if _defer_security_state(open, _pending_locked if _waiting_navigation else locked):
		return
	_apply_open(open)


## A late peer validates the authored layout before adopting live mission locks. Keep
## only the newest authoritative state until its LevelAssembly finishes the bake.
## Use the assembly's signal protocol here to avoid a circular script dependency.
func _defer_security_state(open: bool, value: bool) -> bool:
	if not is_inside_tree() or multiplayer.is_server():
		return false
	var assembly := get_parent()
	if not assembly.has_signal("navigation_ready") or bool(assembly.get("ready_for_navigation")):
		return false
	_pending_open = open
	_pending_locked = value
	if not _waiting_navigation:
		_waiting_navigation = true
		assembly.connect("navigation_ready", _apply_pending_security, CONNECT_ONE_SHOT)
	return true


func _apply_pending_security() -> void:
	_waiting_navigation = false
	sync_security_state(_pending_open, _pending_locked)


func _apply_open(open: bool) -> void:
	if locked and open:
		return
	var state_changed := open != is_open
	is_open = open
	if _audio_ready and state_changed and _audio_player != null:
		_audio_player.pitch_scale = 1.05 if open else 0.90
		_audio_player.play()
	if not open:
		_ai_auto_close_timer = 0.0
		_last_ai_actor = null
	collision_layer = 0 if open else 1
	if has_node("Panel"):
		get_node("Panel").visible = not open
	_update_security_visuals()
	if prompt != null:
		var label := (
			"Locked security door" if locked else ("[E] Close door" if open else "[E] Open door")
		)
		var bindings := get_node_or_null("/root/KeybindingManager")
		prompt.text = bindings.format_prompt(label) if bindings != null else label


func _resolve_visual_theme() -> StringName:
	if visual_theme != &"":
		return visual_theme
	var parent := get_parent()
	if parent != null and parent.get("layout") is LevelLayout:
		var layout := parent.get("layout") as LevelLayout
		if layout.default_theme != &"":
			return layout.default_theme
	return &"neutral"


func _make_box_part(
	part_name: String, size: Vector3, pos: Vector3, mat: Material
) -> MeshInstance3D:
	var mesh_node := MeshInstance3D.new()
	mesh_node.name = part_name
	var box := BoxMesh.new()
	box.size = size
	box.material = mat
	mesh_node.mesh = box
	mesh_node.position = pos
	return mesh_node


func _make_textured_door_mat(
	tex_prefix: String, tint: Color, normal_scale: float, roughness_fallback: float
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.metallic = 0.0
	mat.roughness = roughness_fallback
	var base := "res://assets/materials/goauld/%s_" % tex_prefix
	if ResourceLoader.exists(base + "albedo.png"):
		mat.albedo_texture = load(base + "albedo.png") as Texture2D
		mat.uv1_scale = Vector3(0.45, 0.45, 0.45)
		mat.uv1_triplanar = true
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if ResourceLoader.exists(base + "normal.png"):
		mat.normal_enabled = true
		mat.normal_scale = normal_scale
		mat.normal_texture = load(base + "normal.png") as Texture2D
	if ResourceLoader.exists(base + "orm.png"):
		var orm := load(base + "orm.png") as Texture2D
		mat.roughness = 1.0
		mat.roughness_texture = orm
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		mat.ao_enabled = true
		mat.ao_texture = orm
		mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	return mat


func _build_panel_visuals(theme_id: StringName) -> MeshInstance3D:
	var panel := MeshInstance3D.new()
	panel.name = "Panel"
	var panel_h := height + 0.04
	var box := BoxMesh.new()
	# Oversize visual panel slightly so closed doors seal jambs, lintel, and threshold without distant slits.
	box.size = Vector3(width + 0.06, panel_h, 0.22)
	panel.mesh = box
	panel.position = Vector3(0.0, height * 0.5 + 0.01, 0.0)

	var is_goauld := theme_id == &"goauld"
	var seam_mat: StandardMaterial3D
	var leaf_mat: StandardMaterial3D
	var trim_mat: StandardMaterial3D
	if is_goauld:
		seam_mat = _make_textured_door_mat("basalt", Color(0.55, 0.50, 0.46), 0.7, 0.85)
		var leaf_tint := Color(0.76, 0.62, 0.48) if is_security else Color(0.68, 0.58, 0.46)
		leaf_mat = _make_textured_door_mat("bronze", leaf_tint, 0.62, 0.65)
		trim_mat = _make_textured_door_mat("basalt", Color(0.78, 0.72, 0.66), 0.75, 0.82)
	else:
		seam_mat = StandardMaterial3D.new()
		seam_mat.albedo_color = Color(0.16, 0.19, 0.22)
		seam_mat.roughness = 0.78
		leaf_mat = StandardMaterial3D.new()
		leaf_mat.albedo_color = Color(0.38, 0.30, 0.22) if is_security else Color(0.27, 0.34, 0.39)
		leaf_mat.metallic = 0.25
		leaf_mat.roughness = 0.58
		trim_mat = StandardMaterial3D.new()
		trim_mat.albedo_color = Color(0.20, 0.24, 0.28)
		trim_mat.metallic = 0.20
		trim_mat.roughness = 0.65
	panel.material_override = seam_mat

	var leaf_w := maxf((width - 0.14) * 0.5, 0.42)
	var leaf_x := leaf_w * 0.5 + 0.045
	var leaf_h := maxf(height - 0.12, 1.0)
	panel.add_child(_make_box_part("LeafL", Vector3(leaf_w, leaf_h, 0.248), Vector3(-leaf_x, 0.0, 0.0), leaf_mat))
	panel.add_child(_make_box_part("LeafR", Vector3(leaf_w, leaf_h, 0.248), Vector3(leaf_x, 0.0, 0.0), leaf_mat))
	panel.add_child(_make_box_part("PlinthBeam", Vector3(width - 0.04, 0.52, 0.264), Vector3(0.0, -panel_h * 0.5 + 0.27, 0.0), trim_mat))
	panel.add_child(_make_box_part("MidCrossbar", Vector3(width - 0.10, 0.14, 0.258), Vector3(0.0, -0.06, 0.0), trim_mat))
	panel.add_child(_make_box_part("HeaderBeam", Vector3(width - 0.04, 0.24, 0.264), Vector3(0.0, panel_h * 0.5 - 0.16, 0.0), trim_mat))

	_locked_status_mat = StandardMaterial3D.new()
	_locked_status_mat.albedo_color = Color(0.92, 0.24, 0.12)
	_locked_status_mat.emission_enabled = true
	_locked_status_mat.emission = Color(1.0, 0.28, 0.14)
	_locked_status_mat.emission_energy_multiplier = 1.4

	_unlocked_status_mat = StandardMaterial3D.new()
	if is_security:
		_unlocked_status_mat.albedo_color = Color(0.16, 0.80, 0.58)
		_unlocked_status_mat.emission_enabled = true
		_unlocked_status_mat.emission = Color(0.20, 0.88, 0.64)
		_unlocked_status_mat.emission_energy_multiplier = 1.1
	else:
		_unlocked_status_mat.albedo_color = Color(0.42, 0.34, 0.20) if is_goauld else Color(0.32, 0.56, 0.64)
		_unlocked_status_mat.emission_enabled = true
		_unlocked_status_mat.emission = Color(0.76, 0.56, 0.22) if is_goauld else Color(0.24, 0.62, 0.72)
		_unlocked_status_mat.emission_energy_multiplier = 0.45

	_status_strips.clear()
	for face_idx: int in range(2):
		var z_sign := -1.0 if face_idx == 0 else 1.0
		panel.add_child(_make_box_part("LockHousing_%d" % face_idx, Vector3(0.20, 0.52, 0.022), Vector3(0.0, -0.04, z_sign * 0.132), trim_mat))
		var strip := _make_box_part("StatusStrip_%d" % face_idx, Vector3(0.075, 0.36, 0.024), Vector3(0.0, -0.04, z_sign * 0.138), _unlocked_status_mat)
		_status_strips.append(strip)
		panel.add_child(strip)
	return panel


func _update_security_visuals() -> void:
	if _status_strips.is_empty():
		return
	var active_mat := _locked_status_mat if (is_security and locked) else _unlocked_status_mat
	for strip: MeshInstance3D in _status_strips:
		if is_instance_valid(strip):
			strip.material_override = active_mat
