class_name DeathGliderProp
extends Node3D
## Sprint 63 dual-use Death Glider hangar prop: renders res://assets/vehicles/death_glider.glb
## with shared session mesh/material caching, D-015 matte enforcement, LOD0/LOD1 switching,
## six named tactical sockets, under-wing tactical "cover" colliders, and server-authoritative
## C4 sabotage state synced to all peers and late joiners.

signal sabotage_state_changed(new_state: int)
signal c4_planted(planter_name: String)
signal scuttled

enum SabotageState { INTACT = 0, ARMED = 1, SCUTTLED = 2 }

const MODEL_PATH := "res://assets/vehicles/death_glider.glb"
const CACHE_META := &"death_glider_visual_cache"
const INTERACT_REACH := 4.5
const SOCKET_NAMES: Array[StringName] = [
	&"CanopyCore",
	&"MuzzleLeft",
	&"MuzzleRight",
	&"ThrusterLeft",
	&"ThrusterRight",
	&"C4Mount",
]

@export var model_path: String = MODEL_PATH
@export var sabotage_enabled: bool = true
@export var fuse_seconds: float = 3.0
@export var use_lod1: bool = false
@export var linked_event_id: StringName = &"sabotage_glider_bay"
@export var linked_objective_id: StringName = &""

var sabotage_state: SabotageState = SabotageState.INTACT
var fuse_remaining: float = 0.0
var using_glb: bool = false
var lod0_mesh: MeshInstance3D = null
var lod1_mesh: MeshInstance3D = null

var _sockets: Dictionary = {}
var _scuttled_material: StandardMaterial3D = null
var _blink_accum: float = 0.0

@onready var visual_root: Node3D = $VisualRoot
@onready var fallback_visual: Node3D = $FallbackVisual
@onready var planted_c4_visual: Node3D = $PlantedC4Visual
@onready var damage_visual: Node3D = $DamageVisual
@onready var prompt_label: Label3D = $PromptLabel
@onready var c4_led: OmniLight3D = $PlantedC4Visual/LEDLight


func _ready() -> void:
	for socket_name: StringName in SOCKET_NAMES:
		var marker := get_node_or_null(NodePath(socket_name)) as Marker3D
		if marker != null:
			_sockets[socket_name] = marker
	_build_scuttled_material()
	_load_visual()
	var bindings := get_node_or_null("/root/KeybindingManager")
	if bindings != null and bindings.has_method(&"bind_waypoint_label") and prompt_label != null:
		bindings.call(&"bind_waypoint_label", self, prompt_label)
	_refresh_visuals()
	_bind_mission.call_deferred()
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_snapshot.rpc_id(1)


func _build_scuttled_material() -> void:
	_scuttled_material = StandardMaterial3D.new()
	_scuttled_material.albedo_color = Color(0.11, 0.10, 0.095, 1.0)
	_scuttled_material.roughness = 0.92
	_scuttled_material.metallic = 0.0
	_scuttled_material.emission_enabled = false


func _load_visual() -> void:
	using_glb = false
	lod0_mesh = null
	lod1_mesh = null
	if visual_root == null:
		return
	for child: Node in visual_root.get_children():
		child.queue_free()

	var cached := _get_or_load_cached_assets(model_path)
	if cached.is_empty():
		if fallback_visual != null:
			fallback_visual.visible = true
		return

	var mesh0 := cached.get("lod0_mesh") as ArrayMesh
	var mesh1 := cached.get("lod1_mesh") as ArrayMesh
	var socket_positions: Dictionary = cached.get("sockets", {})
	if mesh0 == null:
		if fallback_visual != null:
			fallback_visual.visible = true
		return

	lod0_mesh = MeshInstance3D.new()
	lod0_mesh.name = "GliderHull_LOD0"
	lod0_mesh.mesh = mesh0
	visual_root.add_child(lod0_mesh)

	if mesh1 != null:
		lod1_mesh = MeshInstance3D.new()
		lod1_mesh.name = "GliderHull_LOD1"
		lod1_mesh.mesh = mesh1
		visual_root.add_child(lod1_mesh)

	for socket_name: StringName in SOCKET_NAMES:
		var marker := _sockets.get(socket_name) as Marker3D
		if marker != null and socket_positions.has(socket_name):
			marker.transform = socket_positions[socket_name] as Transform3D

	if planted_c4_visual != null:
		var c4_marker := _sockets.get(&"C4Mount") as Marker3D
		if c4_marker != null:
			planted_c4_visual.position = c4_marker.position

	using_glb = true
	if fallback_visual != null:
		fallback_visual.visible = false
	set_lod_mode(not use_lod1)


func _get_or_load_cached_assets(path: String) -> Dictionary:
	return get_or_load_cached_assets(get_tree() if is_inside_tree() else null, path)


static func get_or_load_cached_assets(tree: SceneTree, path: String) -> Dictionary:
	if path.is_empty():
		return {}
	var tree_root: Node = tree.root if tree != null else null
	var cache: Dictionary = tree_root.get_meta(CACHE_META, {}) if tree_root != null else {}
	if cache.has(path):
		var entry: Dictionary = cache[path]
		var lod0_ref := entry.get("lod0_ref") as WeakRef
		var cached_lod0 := lod0_ref.get_ref() as ArrayMesh if lod0_ref != null else null
		if cached_lod0 != null:
			var lod1_ref := entry.get("lod1_ref") as WeakRef
			var cached_lod1 := lod1_ref.get_ref() as ArrayMesh if lod1_ref != null else null
			return {
				"lod0_mesh": cached_lod0,
				"lod1_mesh": cached_lod1,
				"sockets": entry.get("sockets", {}),
			}

	var scene := RuntimeGLB.load_scene(path)
	if scene == null:
		return {}

	var extracted_lod0 := _extract_prepared_mesh(scene, "GliderHull_LOD0")
	var extracted_lod1 := _extract_prepared_mesh(scene, "GliderHull_LOD1")
	var socket_xforms := {}
	for socket_name: StringName in SOCKET_NAMES:
		var node := scene.find_child(str(socket_name), true, false) as Node3D
		if node != null:
			socket_xforms[socket_name] = node.transform
	scene.free()

	if extracted_lod0 == null:
		return {}

	if tree_root != null:
		cache[path] = {
			"lod0_ref": weakref(extracted_lod0),
			"lod1_ref": weakref(extracted_lod1) if extracted_lod1 != null else null,
			"sockets": socket_xforms,
		}
		tree_root.set_meta(CACHE_META, cache)

	return {
		"lod0_mesh": extracted_lod0,
		"lod1_mesh": extracted_lod1,
		"sockets": socket_xforms,
	}


static func _extract_prepared_mesh(scene: Node, node_name: String) -> ArrayMesh:
	var mi := scene.find_child(node_name, true, false) as MeshInstance3D
	if mi == null or not (mi.mesh is ArrayMesh):
		return null
	var src := mi.mesh as ArrayMesh
	var prepared := src.duplicate() as ArrayMesh
	for surf_idx in range(prepared.get_surface_count()):
		var mat := prepared.surface_get_material(surf_idx)
		if mat is StandardMaterial3D:
			var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			# Decision D-015: imported PBR surfaces stay matte under mission lighting without reflection probes.
			sm.metallic = 0.0
			sm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			sm.cull_mode = BaseMaterial3D.CULL_BACK
			RuntimeGLB.add_mipmaps(sm)
			prepared.surface_set_material(surf_idx, sm)
	return prepared


func set_lod_mode(high_detail: bool) -> void:
	use_lod1 = not high_detail
	if lod0_mesh != null:
		lod0_mesh.visible = high_detail or lod1_mesh == null
	if lod1_mesh != null:
		lod1_mesh.visible = (not high_detail) and lod1_mesh != null


func get_socket(socket_name: StringName) -> Marker3D:
	return _sockets.get(socket_name) as Marker3D


func get_socket_global_position(socket_name: StringName) -> Vector3:
	var marker := get_socket(socket_name)
	return marker.global_position if marker != null else global_position


func get_visual_aabb() -> AABB:
	var target: MeshInstance3D = lod0_mesh if lod0_mesh != null and lod0_mesh.visible else lod1_mesh
	if target != null and target.mesh != null:
		return target.mesh.get_aabb()
	return AABB(Vector3(-4.25, 0.0, -2.6), Vector3(8.5, 2.35, 5.2))


func _bind_mission() -> void:
	var world := MissionWorld.of(self)
	if world == null:
		return
	var events := world.get_node_or_null(^"Events") as MissionEvents
	if events == null:
		return
	if not events.trigger_fired.is_connected(_on_mission_trigger_fired):
		events.trigger_fired.connect(_on_mission_trigger_fired)
	if linked_event_id != &"" and events.fired.has(str(linked_event_id)):
		_on_mission_trigger_fired(linked_event_id)


func _on_mission_trigger_fired(id: StringName) -> void:
	if id != linked_event_id or sabotage_state == SabotageState.SCUTTLED:
		return
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		scuttle()


func interact(player: Node = null) -> void:
	if not player is Node3D:
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_plant_c4.rpc_id(1, get_path_to(player))
	else:
		_try_plant_c4(player as Node3D, 0)


@rpc("any_peer", "call_remote", "reliable")
func request_plant_c4(player_path: NodePath) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id() if multiplayer.has_multiplayer_peer() else 0
	var actor := get_node_or_null(player_path) as Node3D
	_try_plant_c4(actor, sender)


func _try_plant_c4(actor: Node3D, sender_peer: int) -> void:
	if not sabotage_enabled or sabotage_state != SabotageState.INTACT or actor == null:
		return
	if sender_peer != 0 and actor.get_multiplayer_authority() != sender_peer:
		return
	var health := actor.get_node_or_null("HealthComponent") as HealthComponent
	if health != null and (health.is_dead or health.is_downed or health.is_stunned):
		return
	var anchor_pos := get_socket_global_position(&"C4Mount")
	var dist := minf(
		actor.global_position.distance_to(anchor_pos),
		actor.global_position.distance_to(global_position)
	)
	if dist > INTERACT_REACH:
		return
	_arm_c4(str(actor.name))


func _arm_c4(planter_name: String) -> void:
	if sabotage_state != SabotageState.INTACT:
		return
	var next_fuse := maxf(0.05, fuse_seconds)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		sync_sabotage_state.rpc(int(SabotageState.ARMED), next_fuse)
	sync_sabotage_state(int(SabotageState.ARMED), next_fuse)
	c4_planted.emit(planter_name)


func _physics_process(delta: float) -> void:
	if sabotage_state != SabotageState.ARMED:
		return
	fuse_remaining = maxf(0.0, fuse_remaining - delta)
	_blink_accum += delta
	if c4_led != null:
		c4_led.light_energy = 3.2 if fmod(_blink_accum, 0.35) < 0.18 else 0.35
	_update_prompt()
	var is_host := (not multiplayer.has_multiplayer_peer()) or multiplayer.is_server()
	if is_host and fuse_remaining <= 0.0:
		scuttle()


func scuttle() -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	if sabotage_state == SabotageState.SCUTTLED:
		return
	if multiplayer.has_multiplayer_peer():
		sync_sabotage_state.rpc(int(SabotageState.SCUTTLED), 0.0)
	sync_sabotage_state(int(SabotageState.SCUTTLED), 0.0)
	var origin := get_socket_global_position(&"C4Mount")
	if is_inside_tree():
		C4Satchel.show_burst(self, origin)
		get_tree().call_group(&"noise_listeners", &"hear", origin, C4Satchel.NOISE_RADIUS, self)
	_complete_linked_objective()


func _complete_linked_objective() -> void:
	var world := MissionWorld.of(self)
	if world == null:
		return
	var objs := world.get_node_or_null(^"Objectives") as MissionObjectives
	if objs == null:
		return
	if linked_objective_id != &"":
		objs.complete_by_id(linked_objective_id)
		return
	var active_obj := objs.current()
	if active_obj == null:
		return
	if linked_event_id != &"" and objs.complete_by_id(linked_event_id):
		return
	if active_obj.kind == "interact":
		objs.complete_interaction(active_obj)


@rpc("authority", "call_local", "reliable")
func sync_sabotage_state(new_state: int, remaining: float) -> void:
	var clamped := clampi(new_state, int(SabotageState.INTACT), int(SabotageState.SCUTTLED)) as SabotageState
	# Monotonic guard during active sabotage so late/out-of-order packets cannot regress SCUTTLED.
	if int(clamped) < int(sabotage_state):
		return
	var changed := clamped != sabotage_state
	sabotage_state = clamped
	fuse_remaining = maxf(0.0, remaining)
	_refresh_visuals()
	if changed:
		sabotage_state_changed.emit(int(sabotage_state))
		if sabotage_state == SabotageState.SCUTTLED:
			scuttled.emit()


@rpc("any_peer", "call_remote", "reliable")
func request_snapshot() -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		var sender := multiplayer.get_remote_sender_id()
		sync_sabotage_state.rpc_id(sender, int(sabotage_state), fuse_remaining)


func reset_sabotage() -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	if multiplayer.has_multiplayer_peer():
		_apply_reset.rpc()
	_apply_reset()


@rpc("authority", "call_local", "reliable")
func _apply_reset() -> void:
	sabotage_state = SabotageState.INTACT
	fuse_remaining = 0.0
	_blink_accum = 0.0
	_refresh_visuals()
	sabotage_state_changed.emit(int(sabotage_state))


func _refresh_visuals() -> void:
	var is_intact := sabotage_state == SabotageState.INTACT
	var is_armed := sabotage_state == SabotageState.ARMED
	var is_scuttled := sabotage_state == SabotageState.SCUTTLED

	var can_interact := sabotage_enabled and is_intact
	if can_interact and not is_in_group(&"interactable"):
		add_to_group(&"interactable")
	elif not can_interact and is_in_group(&"interactable"):
		remove_from_group(&"interactable")
	var c4_marker := _sockets.get(&"C4Mount") as Marker3D
	if c4_marker != null:
		if can_interact and not c4_marker.is_in_group(&"interactable"):
			c4_marker.add_to_group(&"interactable")
		elif not can_interact and c4_marker.is_in_group(&"interactable"):
			c4_marker.remove_from_group(&"interactable")

	if planted_c4_visual != null:
		planted_c4_visual.visible = is_armed
	if damage_visual != null:
		damage_visual.visible = is_scuttled

	var hull_override: Material = _scuttled_material if is_scuttled else null
	if lod0_mesh != null:
		lod0_mesh.material_override = hull_override
	if lod1_mesh != null:
		lod1_mesh.material_override = hull_override
	if fallback_visual != null:
		for child: Node in fallback_visual.find_children("*", "MeshInstance3D", true, false):
			(child as MeshInstance3D).material_override = hull_override
	_update_prompt()


func _update_prompt() -> void:
	if prompt_label == null:
		return
	if not sabotage_enabled:
		prompt_label.visible = false
		return
	prompt_label.visible = true
	var bindings := get_node_or_null("/root/KeybindingManager")
	match sabotage_state:
		SabotageState.INTACT:
			var label := "[E] PLANT C4 ON DEATH GLIDER"
			prompt_label.text = bindings.format_prompt(label) if bindings != null else label
			prompt_label.modulate = Color(0.95, 0.78, 0.25, 1.0)
		SabotageState.ARMED:
			prompt_label.text = "C4 ARMED (%.1fs)" % fuse_remaining
			prompt_label.modulate = Color(1.0, 0.35, 0.2, 1.0)
		SabotageState.SCUTTLED:
			prompt_label.text = "DEATH GLIDER SCUTTLED"
			prompt_label.modulate = Color(0.55, 0.85, 0.55, 1.0)
