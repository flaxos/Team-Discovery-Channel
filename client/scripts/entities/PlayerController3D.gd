class_name PlayerController3D
extends CharacterBody3D
## Tactical SGC Operative Controller (Twin-stick Isometric / Top-Down 3D).
## Handles WASD movement, mouse-plane aiming, weapon discharging,
## HealthComponent integration, and Godot 4 multiplayer synchronization.

const SGCDialingConsoleScript = preload("res://scripts/props/SGCDialingConsole.gd")
const SGCIrisConsoleScript = preload("res://scripts/props/SGCIrisConsole.gd")
const LabDataPatchDriveScript = preload("res://scripts/props/LabDataPatchDrive.gd")
const IrisServoHousingScript = preload("res://scripts/props/IrisServoHousing.gd")
const DEPLOYABLE_SHIELD_PATH: String = "res://scenes/props/DeployableShield.tscn"
const DeployableShieldScript = preload("res://scripts/props/DeployableShield.gd")
const SMOKE_GRENADE_PATH: String = "res://scenes/weapons/SmokeGrenade.tscn"
const SmokeGrenadeScript = preload("res://scripts/weapons/SmokeGrenade.gd")
const THROWN_KNIFE_PATH: String = "res://scenes/weapons/ThrownKnife.tscn"
const ThrownKnifeScript = preload("res://scripts/weapons/ThrownKnife.gd")
const SGCAirmanAIScript = preload("res://scripts/entities/SGCAirmanAI.gd")
const RadialCommandWheelScript = preload("res://scripts/ui/RadialCommandWheel.gd")
const RingScan := preload("res://scripts/props/ring_transport_scan.gdshader")

signal player_died(peer_id: int)
signal player_downed(peer_id: int)
signal player_revived(peer_id: int)
signal revive_progress_changed(progress: float)
signal weapon_ammo_changed(current: int, reserve: int)
signal class_configured(class_id: String)
signal melee_struck(target: Node, damage: float, is_flank: bool)
signal combat_hit_confirmed(hit_kind: int)

@export var class_id: String = "sg3_heavy":
	set(val):
		if class_id == val and current_weapon != null:
			return
		if is_inside_tree() and multiplayer.has_multiplayer_peer() and multiplayer.is_server() and not _server_class_id.is_empty() and val != _server_class_id:
			return
		class_id = val
		if is_inside_tree() and weapon_holder != null:
			_apply_class_profile(val)
@export var player_callsign: String = "OPERATIVE"
@export var ammo_share_incarnation: String = ""
@export var base_speed: float = 6.0
@export var sprint_multiplier: float = 1.35
@export var crouch_multiplier: float = 0.55
@export var acceleration: float = 30.0
@export var friction: float = 25.0

# Legacy actor key; squad actors use stable -1..-4, never transport IDs.
var peer_id: int = 1
var control_peer_id: int = 1
var squad_slot_id: int = -1
var squad_member_id: String = ""
var squad_loadout: Dictionary = {}
var squad_brain: RefCounted
var order_member_slot := -1

func controller_peer() -> int:
	return control_peer_id if squad_slot_id >= 0 else peer_id

func set_control_peer(owner_peer: int) -> void:
	if control_peer_id == owner_peer: return
	_last_shot_request = 0
	_shot_request_id = 0
	_last_ammo_share_sequence = 0
	_ammo_share_sequence = 0
	_last_field_aid_sequence = 0
	_field_aid_sequence = 0
	_server_revive_target = NodePath()
	_server_revive_time = 0.0
	control_peer_id = owner_peer
	if owner_peer == 0 and squad_brain != null and is_instance_valid(mounted_turret):
		squad_brain.set("order", "mount")
		squad_brain.set("mount_target", mounted_turret)
	var authority := maxi(1, owner_peer)
	set_multiplayer_authority(authority, false)
	if has_node("MultiplayerSynchronizer"):
		$MultiplayerSynchronizer.set_multiplayer_authority(1 if squad_slot_id >= 0 else authority)
	if has_node("MovementRelay"):
		_net().configure_player_relay($MovementRelay, owner_peer)
	var was_local := is_local_authority
	is_local_authority = owner_peer > 0 and owner_peer == (multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1)
	if is_node_ready() and was_local != is_local_authority:
		if camera != null:
			camera.current = is_local_authority
		if is_local_authority:
			camera_rig.top_level = true
			_reset_camera_follow()
			_update_mouse_mode(true)
			var hud := _get_tactical_hud()
			if hud != null: hud.bind_local_player(self)
		if nameplate != null:
			nameplate.setup(self, is_local_authority)
		if multiplayer.is_server():
			_broadcast_weapon_state()
			_send_field_kit_inventory()

func has_squad_item(item: String) -> bool:
	if squad_slot_id < 0:
		return true
	if not SquadCatalog.lock_reason(squad_member_id, item).is_empty():
		return false
	return item == str(squad_loadout.get("primary", "")) or item == str(squad_loadout.get("secondary", "")) or item in squad_loadout.get("gadgets", [])

func restrict_field_inventory() -> void:
	if squad_slot_id < 0:
		return
	if not has_squad_item("c4"): c4_charges_remaining = 0
	if not has_squad_item("claymore"): claymore_charges = 0
	if not has_squad_item("smoke"): smoke_grenades_count = 0
	if not has_squad_item("shield"): deployable_shields_count = 0
	if not has_squad_item("knife"): throwing_knives_count = 0
	if not has_squad_item("medkit"): medkit_charges = 0

func use_squad_gadget(index: int) -> void:
	if squad_slot_id < 0 or index not in [0, 1] or not _field_action_available():
		return
	var item := str(squad_loadout.gadgets[index])
	match item:
		"turret":
			if multiplayer.is_server(): _deploy_turret_on_server()
			elif is_local_authority: _request_turret_deployment.rpc_id(1)
		"medkit": request_field_aid(aimed_aid_recipient())
		_:
			var actions := {"c4": FieldKitAction.SATCHEL, "claymore": FieldKitAction.CLAYMORE, "smoke": FieldKitAction.SMOKE, "shield": FieldKitAction.SHIELD, "knife": FieldKitAction.THROW_KNIFE}
			if actions.has(item): _use_field_kit(int(actions[item]), active_c4_timer_mode if item == "c4" else 0)

var is_local_authority: bool = false
var is_crouching: bool = false
var is_sprinting: bool = false
var is_firing: bool = false
# The movement relay carries these for observer rigs. Combat uses the local input
# and the existing server fire request.
var presentation_ads := false:
	get:
		return is_aiming_down_sights if is_local_authority else presentation_ads
var presentation_aim_pitch := 0.0:
	get:
		return weapon_holder.rotation.x if is_local_authority and weapon_holder != null else presentation_aim_pitch
	set(value):
		presentation_aim_pitch = clampf(value, -PI / 4.0, PI / 4.0) if is_finite(value) else 0.0
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

var current_weapon: WeaponBase = null
var _weapon_inventory: Dictionary = {}
var _server_class_id: String = ""
var _applying_weapon_state: bool = false
var _shot_request_id: int = 0
var _last_shot_request: int = 0
var melee_cooldown: float = 0.0
var _server_melee_cooldown: float = 0.0
const MELEE_RANGE: float = 2.2
const MELEE_MAX_DY: float = 1.2
const MELEE_ARC_DOT: float = 0.25
const MELEE_COOLDOWN_S: float = 0.85
const MELEE_DAMAGE_FRONT: float = 65.0
const MELEE_DAMAGE_FLANK: float = 150.0
const MELEE_NOISE_RADIUS: float = 2.5
const AMMO_SHARE_REACH: float = 3.0
const AMMO_SHARE_COOLDOWN_MS: int = 500
const MEDIC_REVIVE_DURATION_S: float = 1.25
const MAX_MEDKIT_CHARGES: int = 2
const MEDKIT_HEAL_AMOUNT: float = 50.0
const MEDKIT_REACH: float = 3.0
const MEDKIT_COOLDOWN_MS: int = 1000
var _ammo_share_sequence: int = 0
var _last_ammo_share_sequence: int = 0
var _next_ammo_share_ms: int = 0
var medkit_charges: int = 0
var _field_aid_sequence: int = 0
var _last_field_aid_sequence: int = 0
var _next_field_aid_ms: int = 0
var _revive_lease: float = 0.0
var _server_revive_target: NodePath = NodePath()
var _server_revive_time: float = 0.0
var _revive_send_timer: float = 0.0
var _sending_revive_hold: bool = false
var current_aim_target: Vector3 = Vector3.ZERO
var primary_weapon_id: String = "m249"
var secondary_weapon_id: String = "m9"
var active_slot: int = 1
var active_c4: C4Satchel = null
var c4_charges_remaining: int = 2
const MAX_C4_CHARGES: int = 2
var claymore_charges: int = 2
const MAX_CLAYMORE_CHARGES: int = 2
var active_turret: DeployableTurret = null
var mounted_turret: DeployableTurret = null:
	set(value):
		mounted_turret = value
		if weapon_holder != null:
			weapon_holder.visible = value == null
		if value == null and visuals != null:
			visuals.rotation.y = 0.0
var turret_cooldown: float = 0.0
const TURRET_COOLDOWN_S: float = 30.0
var active_revive_target: CharacterBody3D = null
var current_revive_time: float = 0.0
const REVIVE_DURATION_S: float = 2.5

var trauma: float = 0.0
var max_shake_offset: float = 0.65
var max_shake_yaw_deg: float = 1.5
var max_aim_lead_dist: float = 2.8
var occluded_nodes: Dictionary = {}
var is_in_cctv_mode: bool = false
signal wormhole_emerge_finished
var is_emerging_from_wormhole: bool = false
var _emerge_start: Vector3 = Vector3.ZERO
var _emerge_end: Vector3 = Vector3.ZERO
var _emerge_elapsed: float = 0.0
var _emerge_duration: float = 0.0
var is_aiming_down_sights: bool = false
var ads_blend: float = 0.0
var current_iso_pan_yaw: float = 0.0
@export var ads_cam_offset: Vector3 = Vector3(0.55, 1.55, 1.65)
@export var ads_cam_pitch_deg: float = -1.5
var ads_pitch_rad: float = 0.0
var current_locked_aim_y: float = 0.0

# Third-Person Shooter (TPS) Camera & Zoom System
@export var tps_zoom_distance: float = 4.2 # Default zoomed-out third person distance (1.2m to 6.5m)
const TPS_MIN_ZOOM: float = 1.2 # Close over-shoulder view
const TPS_MAX_ZOOM: float = 6.5 # Wide tactical third person view
const TPS_ZOOM_STEP: float = 0.35 # Distance step per mouse wheel notch

# Right-Click ADS Extra Zoom (Wildlands close sightline to Near-FPS)
@export var ads_zoom_distance: float = 0.85 # Extra tight ADS sightline (0.35m to 1.65m)
const ADS_MIN_ZOOM: float = 0.35 # Near-FPS sightline
const ADS_MAX_ZOOM: float = 1.65 # Over-shoulder sightline
const ADS_ZOOM_STEP: float = 0.15 # Distance step per mouse wheel notch in ADS

const CAMERA_SOLID_MASK := 1 | 128  # World and ceilings.
const CAMERA_CLEARANCE := 0.025
const CAMERA_RECOVERY_RATE := 7.0
var _camera_arm_fraction := 1.0
var _camera_boom_distance := INF
var _camera_probe: PhysicsShapeQueryParameters3D

## Dev Console runtime test cheats (host / solo authority only).
var dev_god_mode: bool = false
var dev_noclip: bool = false
var dev_invisible_to_ai: bool = false
var _saved_collision_layer: int = 2
var _saved_collision_mask: int = 129

# Sprint 19: Dynamic Proximity Transparency / Fade on Player Model
var original_visual_materials: Dictionary = {}
var current_player_alpha: float = 1.0
var _player_fade_active: bool = false
var _fade_material_cache: Dictionary = {}
var _last_occlusion_cam_pos: Vector3 = Vector3.INF
var _last_occlusion_target_pos: Vector3 = Vector3.INF
var _occlusion_poll_timer: float = 0.0
var _last_cover_check_pos: Vector3 = Vector3.INF
var _last_cover_check_yaw: float = INF
var _cover_check_timer: float = 0.0
var _cached_near_cover: bool = false

# Windowed Mode Mouse Cursor Confinement (Captured in gameplay)
var is_window_focused: bool = true
var current_mouse_mode: int = Input.MOUSE_MODE_CAPTURED
var _received_captured_motion: bool = false
var _capture_regrab_attempts: int = 0
const MAX_CAPTURE_REGRAB_ATTEMPTS: int = 2
@export var auto_y_aim_enabled: bool = true
var is_crouch_toggled: bool = false
var active_c4_timer_mode: int = 0  # 0: Remote, 1: 5s, 2: 10s, 3: 30s
var is_carrying_patch_rom: bool = false
var auto_cover_enabled: bool = true
var is_in_cover: bool = false
var is_peeking: bool = false
var cover_detection_distance: float = 1.35
const SPREAD_MULT_CROUCH_ADS: float = 0.20
var is_dragging_body: bool = false
var dragged_body: CharacterBody3D = null
const DRAG_SPEED: float = 3.2
var deployable_shields_count: int = 1
const MAX_DEPLOYABLE_SHIELDS: int = 1
var smoke_grenades_count: int = 2
const MAX_SMOKE_GRENADES: int = 2
var throwing_knives_count: int = 2
const MAX_THROWING_KNIVES: int = 2
var knife_throw_cooldown: float = 0.0
const KNIFE_THROW_COOLDOWN_S: float = 0.55
var disorientation_timer: float = 0.0
var disorientation_speed_scale: float = 1.0
var external_impulse_velocity: Vector3 = Vector3.ZERO
var last_external_impulse: Vector3 = Vector3.ZERO
var q_press_time_ms: int = 0
var command_press_time_ms: int = 0
var is_holding_command_input: bool = false
var is_command_wheel_open: bool = false
var command_press_start_pos: Vector2 = Vector2.ZERO
var locked_target_world_pos: Vector3 = Vector3.ZERO
var _ring_scan_tween: Tween
var _ring_scan_parts: Dictionary = {}
var _footstep_timer: float = 0.0
var _footstep_player: AudioStreamPlayer3D = null
var _footstep_concrete: AudioStream = null
var _footstep_dirt: AudioStream = null

@onready var synchronizer: MultiplayerSynchronizer = $MultiplayerSynchronizer if has_node("MultiplayerSynchronizer") else null
@onready var health_component: HealthComponent = $HealthComponent if has_node("HealthComponent") else null
@onready var weapon_holder: Node3D = $WeaponHolder if has_node("WeaponHolder") else null
@onready var camera_rig: Node3D = $CameraRig if has_node("CameraRig") else null
@onready var camera: Camera3D = $CameraRig/Camera3D if has_node("CameraRig/Camera3D") else null
@onready var laser_sight: Node3D = $WeaponHolder/LaserSight if has_node("WeaponHolder/LaserSight") else null
@onready var visuals := get_node_or_null(^"Visuals") as Node3D
@onready var body_mesh: Node3D = $Visuals/BodyMesh if has_node("Visuals/BodyMesh") else null
@onready var visor_mesh: MeshInstance3D = $Visuals/VisorMesh if has_node("Visuals/VisorMesh") else null
@onready var class_gear: Node3D = $Visuals/ClassGear if has_node("Visuals/ClassGear") else null
@onready var squad_rig := get_node_or_null(^"Visuals/SquadRig")
@onready var nameplate: Node3D = $Nameplate3D if has_node("Nameplate3D") else null


func _enter_tree() -> void:
	if multiplayer.is_server():
		ammo_share_incarnation = str(get_instance_id())
	# Parse peer ID from node name (Godot Multiplayer convention: node name is string of peer_id)
	if name.is_valid_int():
		peer_id = name.to_int()
	squad_slot_id = _squad().slot_for_operative(peer_id)
	if squad_slot_id >= 0:
		squad_loadout = _squad().slot(squad_slot_id)
		squad_member_id = str(squad_loadout.member_id)
		var person := SquadCatalog.member(squad_member_id)
		class_id = person.archetype
		player_callsign = person.label
		_squad().register_actor(self)
		add_to_group("squad_operatives")
		add_to_group("allies")
		control_peer_id = _squad().peer_for_operative(peer_id)
	else:
		control_peer_id = peer_id
	set_multiplayer_authority(maxi(1, control_peer_id), squad_slot_id < 0)
	is_local_authority = ((multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1) == control_peer_id)
	if has_node("MultiplayerSynchronizer"):
		$MultiplayerSynchronizer.set_multiplayer_authority(1 if squad_slot_id >= 0 else maxi(1, control_peer_id))
		var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
		if net != null:
			net.configure_player_movement($MultiplayerSynchronizer)
	# The spawner belongs to the host. Godot ignores client-owned synchronizers when
	# that host computes spawn visibility, so movement authority cannot gate spawns.
	if has_node("SpawnVisibility"):
		$SpawnVisibility.set_multiplayer_authority(1)
		var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
		if net != null:
			net.configure_mission_sync($SpawnVisibility)
	if has_node("MovementRelay"):
		$MovementRelay.set_multiplayer_authority(1)
		var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
		if net != null:
			net.configure_player_relay($MovementRelay, control_peer_id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		is_window_focused = false
		_received_captured_motion = false
		if is_inside_tree():
			close_squad_command_wheel()
		if is_local_authority:
			if is_inside_tree():
				_bindings().release_all()
			current_mouse_mode = Input.MOUSE_MODE_VISIBLE
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		is_window_focused = true
		_capture_regrab_attempts = 0
		_received_captured_motion = false
		if is_local_authority and not _is_ui_modal_open():
			_update_mouse_mode(true)


func _exit_tree() -> void:
	var squad := get_node_or_null("/root/SquadManager") as SGCSquadManager
	if squad != null and squad_slot_id >= 0: squad.unregister_actor(self)
	if is_instance_valid(lift_floor_dialog):
		lift_floor_dialog.queue_free()
	close_squad_command_wheel()
	_restore_all_occluded_nodes()
	_restore_visual_materials()
	_fade_material_cache.clear()


func _ready() -> void:
	set_process(false)
	collision_mask |= 128
	floor_snap_length = 0.4
	platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and net.peers.has(peer_id):
		class_id = net.peers[peer_id].get("class_id", class_id)
		player_callsign = net.peers[peer_id].get("name", "OPERATIVE")
	elif net != null and peer_id == 1:
		player_callsign = net.player_name

	if multiplayer.is_server():
		_server_class_id = class_id
	_setup_replication()
	_apply_class_profile(class_id)
	if squad_slot_id >= 0:
		squad_brain = load("res://scripts/squad/SquadBotBrain.gd").new(self)
	_setup_visual_materials()
	if DisplayServer.get_name() == "headless":
		_update_mouse_mode()
	elif is_local_authority:
		is_window_focused = DisplayServer.window_is_focused()
		current_mouse_mode = Input.MOUSE_MODE_CAPTURED if (is_window_focused and not _is_ui_modal_open()) else Input.MOUSE_MODE_VISIBLE
		_deferred_capture_mouse_after_spawn.call_deferred()
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_weapon_snapshot.rpc_id(1)

	if nameplate != null:
		nameplate.setup(self, is_local_authority)

	if health_component != null:
		health_component.can_be_downed = true
		health_component.died.connect(_on_died)
		health_component.downed.connect(_on_downed)
		health_component.revived.connect(_on_revived)
		health_component.stunned.connect(_on_stunned)
		health_component.recovered_from_stun.connect(_on_recovered_from_stun)
		health_component.vaporized.connect(_on_vaporized)
		health_component.damage_taken.connect(_on_damage_taken)

	# Configure Camera and input authority
	if is_local_authority:
		if camera_rig != null:
			camera_rig.top_level = true
			# Interpolating resolved poses can cut across a corner between physics ticks.
			camera_rig.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_reset_camera_follow()
		if camera != null:
			camera.current = true
		if laser_sight != null:
			laser_sight.visible = true
	else:
		if camera != null:
			camera.current = false


var lift_floor_dialog: AcceptDialog


func _is_ui_modal_open() -> bool:
	if is_instance_valid(lift_floor_dialog) and lift_floor_dialog.visible:
		return true
	if not is_inside_tree() or get_tree() == null:
		return false
	var hud := MissionWorld.find(self, "TacticalHUD")
	if hud != null:
		if hud.get("is_mission_ended") == true:
			return true
		var vm: Control = hud.get("victory_modal") as Control
		if vm != null and vm.visible:
			return true
		var pm: Control = hud.get("pause_menu") as Control
		if pm != null and pm.visible:
			return true
		var km: Control = hud.get("keybindings_modal") as Control
		if km != null and km.visible:
			return true
		var ep: Control = hud.get("expedition_panel") as Control
		if ep != null and ep.visible:
			return true
		var dc: Control = hud.get("dev_console") as Control
		if dc != null and dc.visible:
			return true
		return false
	var world := MissionWorld.of(self)
	var standalone_km := world.get_node_or_null("KeybindingsModal") as Control if world != null else null
	if standalone_km == null:
		standalone_km = MissionWorld.find(self, "KeybindingsModal") as Control
	if standalone_km != null and standalone_km.visible:
		return true
	return false


func set_dev_god_mode(enabled: bool) -> void:
	dev_god_mode = enabled
	if enabled and health_component != null:
		health_component.dev_restore_full_health()


func set_dev_noclip(enabled: bool) -> void:
	if dev_noclip == enabled:
		return
	dev_noclip = enabled
	if enabled:
		_saved_collision_layer = collision_layer
		_saved_collision_mask = collision_mask
		collision_layer = 0
		collision_mask = 0
		velocity = Vector3.ZERO
	else:
		collision_layer = _saved_collision_layer if _saved_collision_layer != 0 else 2
		collision_mask = _saved_collision_mask if _saved_collision_mask != 0 else 131
		velocity = Vector3.ZERO


func set_dev_invisible_to_ai(enabled: bool) -> void:
	dev_invisible_to_ai = enabled
	if enabled:
		var enemies: Node = MissionWorld.find(self, "Enemies")
		if enemies != null:
			for child: Node in enemies.get_children():
				var jaffa := child as JaffaAI
				if jaffa != null and is_instance_valid(jaffa):
					if jaffa.current_target == self:
						jaffa.current_target = null
					if jaffa.perception != null and jaffa.perception.target == self:
						jaffa.perception.calm()


func _unhandled_input(event: InputEvent) -> void:
	if not is_local_authority or is_in_cctv_mode or _is_ui_modal_open():
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		if not is_window_focused:
			is_window_focused = true
			_capture_regrab_attempts = 0
			_update_mouse_mode(true)
		elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			_update_mouse_mode(true)
		elif DisplayServer.get_name() != "headless" and not _received_captured_motion and _capture_regrab_attempts < MAX_CAPTURE_REGRAB_ATTEMPTS:
			_capture_regrab_attempts += 1
			_update_mouse_mode(true)
	if not is_window_focused:
		return
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if motion.relative.length_squared() > 0.0 and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_received_captured_motion = true
		if is_command_wheel_open:
			var hud := _get_tactical_hud()
			if hud != null:
				hud.update_radial_command_wheel_rel(motion.relative)
			get_viewport().set_input_as_handled()
			return

		# Unified Third-Person Shooter Look: mouse pitch and yaw control always active
		# Sensitivity scaling: scale down during ADS for precision tracking
		var sens_mult: float = lerpf(1.0, 0.55, ads_blend)
		rotation.y -= motion.relative.x * 0.0028 * sens_mult
		ads_pitch_rad = clampf(ads_pitch_rad - motion.relative.y * 0.0022 * sens_mult, deg_to_rad(-35.0), deg_to_rad(35.0))
		current_iso_pan_yaw = rotation.y
		return
	if event is InputEventKey and event.echo:
		return
	if health_component != null and (health_component.is_dead or health_component.is_stunned or health_component.is_downed):
		if health_component.is_downed and event.is_action_pressed("reload") and current_weapon != null:
			current_weapon.reload()
		return
	if squad_slot_id >= 0 and event.is_action_pressed("gadget_two"):
		use_squad_gadget(1)
	if is_command_wheel_open and squad_slot_id >= 0 and event is InputEventKey and event.pressed and event.physical_keycode in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_0]:
		order_member_slot = -1 if event.physical_keycode == KEY_0 else event.physical_keycode - KEY_1
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("squad_command"):
		_on_command_input_pressed()
	elif event.is_action_released("squad_command"):
		# Releasing an alternate binding must not close a still-held command.
		if not Input.is_action_pressed("squad_command"):
			_on_command_input_released()
	elif event.is_action_pressed("squad_ping"):
		_try_issue_squad_ping()
	elif event.is_action_pressed("share_ammo"):
		request_ammo_share(aimed_ammo_recipient())
	elif event.is_action_pressed("crouch"):
		is_crouch_toggled = not is_crouch_toggled
	elif event.is_action_pressed("c4_mode"):
		active_c4_timer_mode = (active_c4_timer_mode + 1) % 4
	elif event.is_action_pressed("deploy_shield"):
		deploy_shield()
	elif event.is_action_pressed("throw_smoke"):
		throw_smoke_grenade()
	elif event.is_action_pressed("drag_body"):
		_toggle_drag_body()
	elif event.is_action_pressed("gadget"):
		if is_dragging_body or _find_nearby_drag_target() != null:
			_toggle_drag_body()
		else:
			_deploy_tactical_gadget()
	elif event.is_action_pressed("weapon_primary"):
		switch_slot(1)
	elif event.is_action_pressed("weapon_secondary"):
		switch_slot(2)
	elif event.is_action_pressed("plant_claymore"):
		_plant_claymore()
	elif event.is_action_pressed("melee"):
		try_melee_strike()
	elif event.is_action_pressed("throw_knife"):
		try_throw_knife()
	elif event.is_action_pressed("reload") and current_weapon != null:
		current_weapon.reload()
	elif event.is_action_pressed("zoom_in") or event.is_action_pressed("zoom_out"):
		var direction: float = -1.0 if event.is_action_pressed("zoom_in") else 1.0
		if is_aiming_down_sights:
			ads_zoom_distance = clampf(ads_zoom_distance + direction * ADS_ZOOM_STEP, ADS_MIN_ZOOM, ADS_MAX_ZOOM)
		else:
			tps_zoom_distance = clampf(tps_zoom_distance + direction * TPS_ZOOM_STEP, TPS_MIN_ZOOM, TPS_MAX_ZOOM)
		get_viewport().set_input_as_handled()


func _setup_replication() -> void:
	if synchronizer == null and has_node("MultiplayerSynchronizer"):
		synchronizer = $MultiplayerSynchronizer
	if synchronizer != null:
		synchronizer.set_multiplayer_authority(1 if squad_slot_id >= 0 else maxi(1, controller_peer()))


func _apply_class_profile(target_class_id: String) -> void:
	if class_id != target_class_id:
		class_id = target_class_id
	var profile: Dictionary = SGCNetworkManager.CLASS_PROFILES.get(target_class_id, SGCNetworkManager.CLASS_PROFILES[SGCNetworkManager.CLASS_SG3_HEAVY])
	base_speed = profile.get("speed", 6.0)
	medkit_charges = MAX_MEDKIT_CHARGES if target_class_id == SGCNetworkManager.CLASS_CARTER_TECH else 0

	if health_component != null:
		health_component.max_health = profile.get("health", 120.0)
		if not multiplayer.has_multiplayer_peer() or multiplayer.is_server() or health_component._last_revision < 0:
			health_component.current_health = health_component.max_health

	primary_weapon_id = profile.get("primary", "m249")
	secondary_weapon_id = profile.get("secondary", "m9")
	if squad_slot_id >= 0:
		primary_weapon_id = str(squad_loadout.primary)
		secondary_weapon_id = str(squad_loadout.secondary)
		medkit_charges = MAX_MEDKIT_CHARGES if has_squad_item("medkit") else 0
		restrict_field_inventory()
	active_slot = 1
	_equip_weapon_by_id(primary_weapon_id)
	_apply_class_visuals(target_class_id)
	class_configured.emit(class_id)


func _apply_class_visuals(target_class_id: String) -> void:
	if body_mesh == null or not is_inside_tree():
		return

	if class_gear != null:
		for child in class_gear.get_children():
			child.queue_free()

	var body_inst := body_mesh as MeshInstance3D
	var body_mat := StandardMaterial3D.new()

	match target_class_id:
		SGCNetworkManager.CLASS_SG3_HEAVY:
			body_mat.albedo_color = Color(0.20, 0.28, 0.16)
			body_mat.roughness = 0.8
			body_mesh.scale = Vector3(1.15, 1.0, 1.15)
			if visor_mesh != null:
				var vm := StandardMaterial3D.new()
				vm.albedo_color = Color(0.08, 0.08, 0.08)
				visor_mesh.material_override = vm

			if class_gear != null:
				var backpack := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.42, 0.55, 0.26)
				backpack.mesh = bm
				var bmat := StandardMaterial3D.new()
				bmat.albedo_color = Color(0.18, 0.24, 0.15)
				backpack.material_override = bmat
				backpack.position = Vector3(0, 1.0, 0.32)
				class_gear.add_child(backpack)

		SGCNetworkManager.CLASS_CARTER_TECH:
			body_mat.albedo_color = Color(0.16, 0.21, 0.33)
			body_mat.roughness = 0.65
			body_mesh.scale = Vector3(0.96, 0.98, 0.96)
			if visor_mesh != null:
				var vm := StandardMaterial3D.new()
				vm.albedo_color = Color(0.15, 0.85, 1.0)
				vm.emission_enabled = true
				vm.emission = Color(0.15, 0.85, 1.0)
				vm.emission_energy_multiplier = 0.8
				visor_mesh.material_override = vm

			if class_gear != null:
				var scanner := MeshInstance3D.new()
				var sm := BoxMesh.new()
				sm.size = Vector3(0.32, 0.38, 0.18)
				scanner.mesh = sm
				var smat := StandardMaterial3D.new()
				smat.albedo_color = Color(0.22, 0.24, 0.28)
				scanner.material_override = smat
				scanner.position = Vector3(0, 1.0, 0.28)
				class_gear.add_child(scanner)

				var antenna := MeshInstance3D.new()
				var am := CylinderMesh.new()
				am.top_radius = 0.015
				am.bottom_radius = 0.015
				am.height = 0.6
				antenna.mesh = am
				var amat := StandardMaterial3D.new()
				amat.albedo_color = Color(0.8, 0.8, 0.8)
				amat.metallic = 0.9
				antenna.material_override = amat
				antenna.position = Vector3(0.12, 1.35, 0.28)
				class_gear.add_child(antenna)

		SGCNetworkManager.CLASS_ONEILL_RECON:
			body_mat.albedo_color = Color(0.50, 0.43, 0.32)
			body_mat.roughness = 0.75
			body_mesh.scale = Vector3(0.96, 1.0, 0.96)
			if visor_mesh != null:
				var vm := StandardMaterial3D.new()
				vm.albedo_color = Color(0.1, 0.9, 0.25)
				vm.emission_enabled = true
				vm.emission = Color(0.1, 0.9, 0.25)
				vm.emission_energy_multiplier = 0.9
				visor_mesh.material_override = vm

			if class_gear != null:
				var pouch := MeshInstance3D.new()
				var pm := BoxMesh.new()
				pm.size = Vector3(0.15, 0.20, 0.12)
				pouch.mesh = pm
				var pmat := StandardMaterial3D.new()
				pmat.albedo_color = Color(0.35, 0.30, 0.22)
				pouch.material_override = pmat
				pouch.position = Vector3(0.35, 0.7, 0.0)
				class_gear.add_child(pouch)

		SGCNetworkManager.CLASS_TEALC_JAFFA:
			body_mat.albedo_color = Color(0.68, 0.50, 0.20)
			body_mat.metallic = 0.85
			body_mat.roughness = 0.28
			body_mesh.scale = Vector3(1.06, 1.10, 1.06)
			if visor_mesh != null:
				var vm := StandardMaterial3D.new()
				vm.albedo_color = Color(0.9, 0.15, 0.15)
				vm.emission_enabled = true
				vm.emission = Color(0.9, 0.15, 0.15)
				visor_mesh.material_override = vm

			if class_gear != null:
				var crest := MeshInstance3D.new()
				var cm := BoxMesh.new()
				cm.size = Vector3(0.16, 0.16, 0.08)
				crest.mesh = cm
				var cmat := StandardMaterial3D.new()
				cmat.albedo_color = Color(1.0, 0.84, 0.1)
				cmat.metallic = 0.95
				cmat.roughness = 0.15
				crest.material_override = cmat
				crest.position = Vector3(0, 1.62, -0.28)
				class_gear.add_child(crest)

	if body_inst != null:
		body_inst.material_override = body_mat

	if nameplate != null:
		var profile: Dictionary = SGCNetworkManager.CLASS_PROFILES.get(target_class_id, {})
		nameplate.set_callsign(player_callsign, profile.get("name", "OPERATIVE").to_upper())

	_setup_visual_materials()


func switch_slot(slot: int) -> void:
	if slot not in [1, 2]:
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server() and not _applying_weapon_state:
		if is_local_authority:
			_equip_slot_local(slot)
			server_request_slot.rpc_id(1, slot)
		return
	_equip_slot_local(slot)
	if multiplayer.is_server():
		_broadcast_weapon_state()


func _equip_slot_local(slot: int) -> void:
	if active_slot == slot and current_weapon != null and current_weapon.weapon_id == (primary_weapon_id if slot == 1 else secondary_weapon_id):
		return
	active_slot = slot
	_equip_weapon_by_id(primary_weapon_id if slot == 1 else secondary_weapon_id)


func _equip_weapon_by_id(weapon_id: String) -> void:
	if weapon_holder == null:
		return

	for child: Node in weapon_holder.get_children():
		if child is WeaponBase:
			child.hide()
	if _weapon_inventory.has(weapon_id) and is_instance_valid(_weapon_inventory[weapon_id]):
		current_weapon = _weapon_inventory[weapon_id]
		current_weapon.show()
		weapon_ammo_changed.emit(current_weapon.current_ammo, current_weapon.reserve_ammo)
		return

	var new_weapon: WeaponBase = null
	match weapon_id:
		"p90":
			new_weapon = WeaponP90.new()
		"m249":
			new_weapon = WeaponM249.new()
		"mp5":
			new_weapon = WeaponMP5.new()
		"staff_weapon":
			new_weapon = WeaponStaff.new()
		"zat":
			new_weapon = WeaponZat.new()
		"m9":
			new_weapon = WeaponM9.new()
		_:
			new_weapon = WeaponP90.new()

	weapon_holder.add_child(new_weapon)
	current_weapon = new_weapon
	_weapon_inventory[weapon_id] = new_weapon
	current_weapon.position = Vector3(0.3, 0.9, -0.4)

	# Connect weapon signals
	new_weapon.ammo_changed.connect(func(cur: int, res: int) -> void:
		if current_weapon == new_weapon:
			weapon_ammo_changed.emit(cur, res)
	)
	current_weapon.fired.connect(_on_weapon_fired)


func stand_down() -> void:
	is_emerging_from_wormhole = false
	velocity = Vector3.ZERO
	stop_dragging_body()
	close_squad_command_wheel()
	active_revive_target = null
	_server_revive_target = NodePath()
	set_process_unhandled_input(false)
	set_physics_process(false)


func begin_wormhole_emerge(start_world: Vector3, end_world: Vector3, duration_s: float = 0.42) -> void:
	_emerge_start = start_world
	_emerge_end = end_world
	_emerge_elapsed = 0.0
	_emerge_duration = maxf(0.05, duration_s)
	is_emerging_from_wormhole = true
	velocity = Vector3.ZERO
	if is_inside_tree():
		global_position = start_world
		var forward: Vector3 = end_world - start_world
		forward.y = 0.0
		if forward.length_squared() > 0.001:
			rotation.y = atan2(-forward.x, -forward.z)
		_reset_camera_follow()


func _step_wormhole_emerge(delta: float) -> void:
	if not is_inside_tree():
		is_emerging_from_wormhole = false
		return
	_emerge_elapsed += delta
	var t: float = clampf(_emerge_elapsed / maxf(0.05, _emerge_duration), 0.0, 1.0)
	var eased: float = 1.0 - pow(1.0 - t, 2.0)
	global_position = _emerge_start.lerp(_emerge_end, eased)
	velocity = Vector3.ZERO
	if t >= 1.0:
		global_position = _emerge_end
		is_emerging_from_wormhole = false
		wormhole_emerge_finished.emit()


var _next_squad_motion := 0.0
var _last_squad_motion_ms := 0

func _physics_process(delta: float) -> void:
	_step_player_physics(delta)
	if squad_slot_id >= 0 and is_local_authority and not multiplayer.is_server():
		_next_squad_motion -= delta
		if _next_squad_motion <= 0.0:
			_next_squad_motion = 0.033
			server_squad_motion.rpc_id(1, position, rotation, is_crouching, is_sprinting, is_firing, presentation_ads, presentation_aim_pitch)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func server_squad_motion(point: Vector3, facing: Vector3, crouched: bool, sprinting: bool, firing: bool, ads: bool, pitch: float) -> void:
	if squad_slot_id < 0 or not _valid_combat_sender() or _net().is_player_paused_for_transfer(self) or is_emerging_from_wormhole: return
	if not point.is_finite() or not facing.is_finite() or not is_finite(pitch): return
	var now := Time.get_ticks_msec()
	var seconds := clampf(float(now - _last_squad_motion_ms) / 1000.0, 0.033, 0.5)
	if position.distance_to(point) > maxf(4.0, base_speed * sprint_multiplier * seconds + 2.0): return
	_last_squad_motion_ms = now
	position = point
	rotation = Vector3(0, facing.y, 0)
	is_crouching = crouched
	is_sprinting = sprinting
	is_firing = firing
	presentation_ads = ads
	presentation_aim_pitch = pitch


func _step_player_physics(delta: float) -> void:
	if multiplayer.is_server():
		_server_revive_tick(delta)
		_server_melee_cooldown = maxf(0.0, _server_melee_cooldown - delta)
	if is_emerging_from_wormhole:
		_step_wormhole_emerge(delta)
		if is_local_authority:
			_update_camera_and_occlusion(delta)
		return
	if squad_slot_id >= 0 and control_peer_id == 0 and multiplayer.is_server() and squad_brain != null:
		turret_cooldown = maxf(0.0, turret_cooldown - delta)
		knife_throw_cooldown = maxf(0.0, knife_throw_cooldown - delta)
		if disorientation_timer > 0.0:
			disorientation_timer = maxf(0.0, disorientation_timer - delta)
			if disorientation_timer <= 0.0: disorientation_speed_scale = 1.0
		squad_brain.call("tick", delta)
		return
	# Non-authorities rely on MultiplayerSynchronizer replication for position/rotation
	if not is_local_authority:
		if multiplayer.is_server() and disorientation_timer > 0.0:
			disorientation_timer = maxf(0.0, disorientation_timer - delta)
			if disorientation_timer <= 0.0:
				disorientation_speed_scale = 1.0
		if multiplayer.is_server() and turret_cooldown > 0.0 and not is_instance_valid(mounted_turret):
			turret_cooldown = maxf(0.0, turret_cooldown - delta)
		if not is_instance_valid(mounted_turret):
			move_and_slide()
		return
	melee_cooldown = maxf(0.0, melee_cooldown - delta)
	knife_throw_cooldown = maxf(0.0, knife_throw_cooldown - delta)
	if disorientation_timer > 0.0:
		disorientation_timer = maxf(0.0, disorientation_timer - delta)
		if disorientation_timer <= 0.0:
			disorientation_speed_scale = 1.0

	# If victory / defeat / pause UI modal is open, ensure mouse is visible and suppress movement & firing
	if DisplayServer.get_name() != "headless" and not is_window_focused and DisplayServer.window_is_focused():
		is_window_focused = true
		_capture_regrab_attempts = 0
		_update_mouse_mode(true)
	if not is_window_focused or _is_ui_modal_open():
		close_squad_command_wheel()
		is_aiming_down_sights = false
		_update_mouse_mode()
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		velocity.z = move_toward(velocity.z, 0.0, friction * delta)
		if not dev_noclip:
			if not is_on_floor():
				velocity.y -= gravity * delta
			move_and_slide()
		else:
			velocity = Vector3.ZERO
		_update_camera_and_occlusion(delta)
		return

	if dev_noclip:
		var raw_fly := Input.get_vector("move_left", "move_right", "move_up", "move_down")
		var fly_basis: Basis = camera.global_basis if camera != null else global_basis
		var wish := Vector3.ZERO
		wish += fly_basis.x * raw_fly.x
		wish += (-fly_basis.z) * (-raw_fly.y)
		if Input.is_key_pressed(KEY_SPACE):
			wish.y += 1.0
		if Input.is_key_pressed(KEY_CTRL) or Input.is_action_pressed("crouch"):
			wish.y -= 1.0
		var fly_speed: float = base_speed * 2.5 if Input.is_action_pressed("sprint") else base_speed * 1.4
		if wish.length_squared() > 0.001:
			global_position += wish.normalized() * fly_speed * delta
		velocity = Vector3.ZERO
		_update_camera_and_occlusion(delta)
		_process_aim()
		return

	# Handle dead state
	if health_component != null and health_component.is_dead:
		is_aiming_down_sights = false
		_update_mouse_mode()
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		velocity.z = move_toward(velocity.z, 0.0, friction * delta)
		if not is_on_floor():
			velocity.y -= gravity * delta
		move_and_slide()
		_update_camera_and_occlusion(delta)
		return

	# Handle downed / bleedout state
	if health_component != null and health_component.is_downed:
		is_aiming_down_sights = false
		_update_mouse_mode()
		if mounted_turret != null:
			mounted_turret.dismount()
			mounted_turret = null
		_process_downed_crawl(delta)
		_update_camera_and_occlusion(delta)
		_process_aim()
		return

	# Handle stunned state
	if health_component != null and health_component.is_stunned:
		is_aiming_down_sights = false
		_update_mouse_mode()
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		velocity.z = move_toward(velocity.z, 0.0, friction * delta)
		if not is_on_floor():
			velocity.y -= gravity * delta
		move_and_slide()
		_update_camera_and_occlusion(delta)
		return

	# Check Right-Click Aim Down Sights (ADS)
	var wants_ads: bool = Input.is_action_pressed("aim") and not is_in_cctv_mode
	var ads_state_changed: bool = (is_aiming_down_sights != wants_ads)
	is_aiming_down_sights = wants_ads

	if is_local_authority and ads_state_changed:
		_update_mouse_mode()
		if not wants_ads:
			current_iso_pan_yaw = rotation.y

	# Radial Squad Command Wheel hold threshold (>= 200ms)
	if is_holding_command_input and not is_command_wheel_open:
		var elapsed_hold: int = Time.get_ticks_msec() - command_press_time_ms
		if elapsed_hold >= 200:
			open_squad_command_wheel()

	if Input.is_action_just_pressed("interact"):
		_try_interact()

	# Process reviving nearby downed teammates while holding interact
	_process_revive(delta)

	# Process Iris servo repair channeling (direct child of GateRoom when present; O(1) when absent offworld)
	var active_world := MissionWorld.of(self)
	var in_world := active_world != null and active_world.is_in_group(MissionWorld.GROUP)
	var iris_servo := (
		active_world.get_node_or_null("IrisServoHousing")
		if in_world
		else MissionWorld.find(self, "IrisServoHousing")
	) as IrisServoHousingScript
	if iris_servo != null and iris_servo.is_repairing and iris_servo.repairer_player == self:
		iris_servo.update_repair(delta)

	var dhd: DHDDialer = _find_world_dialer(active_world if in_world else null)
	var sgc_console := dhd as SGCDialingConsoleScript
	if sgc_console != null and sgc_console.is_uploading_patch and sgc_console.uploader_player == self:
		if sgc_console.update_upload(delta):
			is_carrying_patch_rom = false

	# If mounted on .50 cal tripod, lock position behind gun and process manual fire
	if mounted_turret != null and is_instance_valid(mounted_turret):
		_update_camera_and_occlusion(delta)
		_process_aim()
		if mounted_turret.receive_player_input(current_aim_target, Input.is_action_pressed("fire")):
			add_screen_shake(0.20)
		return

	# If actively dialing SGC console or DHD console, route directional inputs to glyph entries
	if dhd != null and dhd.active_dialer == self:
		var glyph_dir := ""
		if Input.is_action_just_pressed("move_up"):
			glyph_dir = "UP"
		elif Input.is_action_just_pressed("move_down"):
			glyph_dir = "DOWN"
		elif Input.is_action_just_pressed("move_left"):
			glyph_dir = "LEFT"
		elif Input.is_action_just_pressed("move_right"):
			glyph_dir = "RIGHT"
		if not glyph_dir.is_empty():
			if sgc_console != null:
				sgc_console.input_glyph_paced(glyph_dir)
			else:
				dhd.input_glyph(glyph_dir)

		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		velocity.z = move_toward(velocity.z, 0.0, friction * delta)
		move_and_slide()
		_update_camera_and_occlusion(delta)
		_process_aim()
		return

	# If actively entering SGC Iris Override code, route directional inputs to glyph entries
	var active_iris_console: SGCIrisConsoleScript = _find_active_iris_console()
	if active_iris_console != null:
		var iris_dir: String = ""
		if Input.is_action_just_pressed("move_up"):
			iris_dir = "UP"
		elif Input.is_action_just_pressed("move_down"):
			iris_dir = "DOWN"
		elif Input.is_action_just_pressed("move_left"):
			iris_dir = "LEFT"
		elif Input.is_action_just_pressed("move_right"):
			iris_dir = "RIGHT"
		if not iris_dir.is_empty():
			active_iris_console.input_code_glyph(iris_dir)

		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		velocity.z = move_toward(velocity.z, 0.0, friction * delta)
		move_and_slide()
		_update_camera_and_occlusion(delta)
		_process_aim()
		return

	# Movement vector from input actions: Camera / Sightline relative
	var raw_input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var move_dir := Vector3.ZERO
	if raw_input.length_squared() > 0.001:
		var cam_yaw: float = 0.0
		if is_aiming_down_sights or ads_blend > 0.2:
			# In ADS: move forward in player's facing direction, strafe left/right
			cam_yaw = rotation.y
		elif camera_rig != null:
			# In tactical isometric: move relative to camera rig yaw
			cam_yaw = camera_rig.rotation.y

		var cam_forward := -Vector3(sin(cam_yaw), 0.0, cos(cam_yaw))
		var cam_right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))
		move_dir = (cam_right * raw_input.x + cam_forward * (-raw_input.y)).normalized()

	# Stances (Cover / Sprint / Crouch / Peek-to-Shoot)
	_process_cover_and_peeking(delta, move_dir)

	var speed := base_speed
	if is_dragging_body:
		speed = DRAG_SPEED
	elif is_crouching:
		speed *= crouch_multiplier
	elif is_sprinting:
		speed *= sprint_multiplier
	if disorientation_timer > 0.0:
		speed *= disorientation_speed_scale

	# Body Dragging Physics follow
	if is_dragging_body:
		var dragged_health := dragged_body.get_node_or_null("HealthComponent") as HealthComponent if is_instance_valid(dragged_body) else null
		var can_keep_dragging := (
			is_instance_valid(dragged_body)
			and not health_component.is_dead
			and not health_component.is_downed
			and (dragged_health == null or dragged_health.is_dead or dragged_health.is_downed or dragged_health.is_stunned)
		)
		if can_keep_dragging:
			var pull_target := global_position - global_transform.basis.z * 1.1
			dragged_body.global_position = dragged_body.global_position.lerp(pull_target, 12.0 * delta)
			dragged_body.rotation.y = lerp_angle(dragged_body.rotation.y, rotation.y, 8.0 * delta)
		else:
			stop_dragging_body()

	if move_dir.length_squared() > 0.001:
		velocity.x = move_toward(velocity.x, move_dir.x * speed, acceleration * delta)
		velocity.z = move_toward(velocity.z, move_dir.z * speed, acceleration * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		velocity.z = move_toward(velocity.z, 0.0, friction * delta)

	if external_impulse_velocity.length_squared() > 0.01:
		velocity.x += external_impulse_velocity.x
		velocity.z += external_impulse_velocity.z
		external_impulse_velocity = external_impulse_velocity.move_toward(Vector3.ZERO, 24.0 * delta)
	else:
		external_impulse_velocity = Vector3.ZERO

	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	move_and_slide()
	_process_footsteps(delta)

	# Void boundary containment safety recovery
	if global_position.y < -4.0:
		print("PlayerController3D: Operative %s recovered from void boundary (Y=%.2f)." % [name, global_position.y])
		global_position = Vector3(0.0, 0.5, 0.0)
		velocity = Vector3.ZERO
		_reset_camera_follow()

	if turret_cooldown > 0.0:
		turret_cooldown = maxf(0.0, turret_cooldown - delta)

	# Update tactical dynamic camera (aim-lead, screenshake, and occlusion transparency)
	_update_camera_and_occlusion(delta)

	# Resolve the reticle from this tick's camera before firing from the muzzle.
	_process_aim()
	_process_combat()


func _update_camera_and_occlusion(delta: float) -> void:
	if not is_local_authority or camera_rig == null:
		return

	if is_in_cctv_mode:
		return

	# Level 27 Complex remains visible so Observation Lounge overlooks the Gate Room
	var l27_world := MissionWorld.of(self)
	var l27_node: Node3D = l27_world.get_node_or_null("Level27Complex") as Node3D if l27_world != null else null
	if l27_node == null and get_tree() != null and get_tree().current_scene != null:
		l27_node = get_tree().current_scene.get_node_or_null("Level27Complex") as Node3D
	if l27_node != null and not l27_node.visible:
		l27_node.visible = true

	# Smooth ADS transition weight (0.0 = TPS default, 1.0 = ADS extra zoom & precision)
	var target_ads := 1.0 if is_aiming_down_sights else 0.0
	ads_blend = move_toward(ads_blend, target_ads, 8.0 * delta)

	# Camera rig tracks player operative center
	var desired_cam_pos := global_position
	var target_cam_pos := camera_rig.global_position.lerp(desired_cam_pos, minf(15.0 * delta, 1.0))

	# Procedural trauma screen shake
	var off_yaw: float = 0.0
	if trauma > 0.0:
		trauma = maxf(0.0, trauma - 1.8 * delta)
		var shake_p := trauma * trauma
		var off_x := (randf() * 2.0 - 1.0) * max_shake_offset * shake_p
		var off_z := (randf() * 2.0 - 1.0) * max_shake_offset * shake_p
		off_yaw = deg_to_rad((randf() * 2.0 - 1.0) * max_shake_yaw_deg * shake_p)
		target_cam_pos += Vector3(off_x, 0, off_z)

	camera_rig.global_position = target_cam_pos
	camera_rig.rotation.y = rotation.y + off_yaw

	if camera != null:
		# Effective distance blending between TPS default and tight ADS
		var eff_dist: float = lerpf(tps_zoom_distance, ads_zoom_distance, ads_blend)

		# Lateral shoulder offset X (0.28m at tight sightline up to 0.75m at wide third-person)
		var dist_ratio: float = clampf((eff_dist - ADS_MIN_ZOOM) / (TPS_MAX_ZOOM - ADS_MIN_ZOOM), 0.0, 1.0)
		var target_x: float = lerpf(0.28, 0.75, dist_ratio)

		# Elevation height Y (1.55m eye-level at close sightline up to 2.10m at wide view)
		var target_y: float = lerpf(1.55, 2.10, dist_ratio)

		# Pitch angle: slightly downward base pitch when zoomed out, leveling to -1.5 deg in tight sightline, plus mouse pitch
		var base_pitch: float = lerpf(deg_to_rad(-8.0), deg_to_rad(ads_cam_pitch_deg), ads_blend)
		camera.rotation.x = base_pitch + ads_pitch_rad
		camera.rotation.y = 0.0
		camera.rotation.z = 0.0

		# FOV: 60 deg in wide third person, tightening to 46 deg in ADS (or 44 deg at min zoom)
		var wide_fov: float = lerpf(55.0, 62.0, dist_ratio)
		var ads_fov: float = lerpf(44.0, 50.0, clampf((ads_zoom_distance - ADS_MIN_ZOOM) / (ADS_MAX_ZOOM - ADS_MIN_ZOOM), 0.0, 1.0))
		camera.fov = lerpf(wide_fov, ads_fov, ads_blend)
		var desired := camera_rig.to_global(Vector3(target_x, target_y, eff_dist))
		camera.global_position = _resolve_camera_position(desired, delta)
		var offset := camera.global_position - global_position
		_camera_boom_distance = Vector2(offset.x, offset.z).length()

	if health_component == null or not health_component.is_dead:
		_update_proximity_fade(delta)
		_update_wall_occlusion(delta)


func _reset_camera_follow() -> void:
	if not is_local_authority or camera_rig == null or is_in_cctv_mode:
		return
	_camera_arm_fraction = 1.0
	trauma = 0.0
	camera_rig.global_position = global_position
	_restore_all_occluded_nodes()
	_update_camera_and_occlusion(0.0)


func _resolve_camera_position(desired: Vector3, delta: float) -> Vector3:
	var space := get_world_3d().direct_space_state
	if _camera_probe == null:
		_camera_probe = PhysicsShapeQueryParameters3D.new()
		_camera_probe.shape = SphereShape3D.new()
		_camera_probe.collision_mask = CAMERA_SOLID_MASK
		_camera_probe.exclude = [get_rid()]

	# Enclose the lens and all four corners of the pitched near plane at any aspect ratio.
	var half_extents := camera.get_camera_projection().get_viewport_half_extents()
	var probe_shape := _camera_probe.shape as SphereShape3D
	probe_shape.radius = Vector3(half_extents.x, half_extents.y, camera.near).length() + CAMERA_CLEARANCE

	# Anchor to the current body before applying follow lag, shake or shoulder offset.
	var shoulder_height := body_mesh.position.y + 0.54 if body_mesh != null else 1.44
	var pivot := global_position + Vector3.UP * shoulder_height
	_camera_probe.transform = Transform3D(Basis.IDENTITY, pivot)
	_camera_probe.motion = Vector3.ZERO
	if not space.intersect_shape(_camera_probe, 1).is_empty():
		# Cast motion ignores bodies already intersecting the query at its origin.
		pivot = global_position + Vector3.UP * 0.9
		_camera_probe.transform.origin = pivot
		if not space.intersect_shape(_camera_probe, 1).is_empty():
			_camera_arm_fraction = 0.0
			return pivot

	var motion := desired - pivot
	_camera_probe.motion = motion
	var safe_fraction: float = space.cast_motion(_camera_probe)[0]
	var recovered := lerpf(_camera_arm_fraction, 1.0, 1.0 - exp(-CAMERA_RECOVERY_RATE * delta))
	_camera_arm_fraction = minf(safe_fraction, recovered)
	if _camera_arm_fraction > 0.999 and safe_fraction == 1.0:
		_camera_arm_fraction = 1.0
	var resolved := pivot + motion * _camera_arm_fraction
	_camera_probe.transform.origin = resolved
	_camera_probe.motion = Vector3.ZERO
	if not space.intersect_shape(_camera_probe, 1).is_empty():
		_camera_arm_fraction = 0.0
		return pivot
	return resolved


func _update_wall_occlusion(delta: float = 0.0) -> void:
	if camera == null or not is_inside_tree():
		return

	var world_3d := get_world_3d()
	if world_3d == null:
		return
	var space_state := world_3d.direct_space_state
	if space_state == null:
		return

	var cam_pos := camera.global_position
	var sight_target := global_position + Vector3(0, 1.2, 0)
	if is_crouching and body_mesh != null:
		sight_target.y = body_mesh.global_position.y
	_occlusion_poll_timer -= delta
	if (
		delta > 0.0
		and _occlusion_poll_timer > 0.0
		and cam_pos.distance_squared_to(_last_occlusion_cam_pos) < 0.0004
		and sight_target.distance_squared_to(_last_occlusion_target_pos) < 0.0004
	):
		return
	_last_occlusion_cam_pos = cam_pos
	_last_occlusion_target_pos = sight_target
	_occlusion_poll_timer = 0.12
	var newly_hit: Dictionary = {}

	# Cast 3 ray passes (center, left flank, right flank) to detect wide occluding structures
	var ray_targets: Array[Vector3] = [
		sight_target,
		sight_target + Vector3(-0.6, 0, 0),
		sight_target + Vector3(0.6, 0, 0)
	]

	var exclude: Array[RID] = [get_rid()]

	for target_pt in ray_targets:
		var cur_exclude := exclude.duplicate()
		for iter in range(3):
			var query := PhysicsRayQueryParameters3D.create(cam_pos, target_pt)
			query.collision_mask = 129
			query.exclude = cur_exclude
			var res := space_state.intersect_ray(query)
			if res.is_empty():
				break

			var col: Object = res.get("collider")
			cur_exclude.append(res.get("rid"))
			if col is Node:
				var node: Node = col as Node
				# Only authored props may fade. Solid room boundaries end this sightline.
				if not (node.is_in_group("camera_fade_prop") or node is ArmoryResupplyStation):
					break
				var replacement := node.get_node_or_null(^"ReplacementVisual") as MeshInstance3D
				if node.has_meta("asset_slot") and node.get_child_count() > 0:
					node = replacement if replacement != null else node.get_child(0)
				elif replacement != null and replacement.mesh != null:
					node = replacement
				elif node is ArmoryResupplyStation and is_instance_valid(node.occlusion_visual):
					node = node.occlusion_visual
				newly_hit[node] = true
				if node == replacement:
					for visual: Node in replacement.find_children("*", "MeshInstance3D", true, false):
						newly_hit[visual] = true

	# Fade newly occluded nodes
	for node: Node in newly_hit.keys():
		if not occluded_nodes.has(node):
			var orig_mat: Material = null
			if "material" in node and node.get("material") is Material:
				orig_mat = node.get("material") as Material
			elif "material_override" in node and node.get("material_override") is Material:
				orig_mat = node.get("material_override") as Material

			if orig_mat is StandardMaterial3D:
				occluded_nodes[node] = orig_mat
				var fade_mat := _fade_material_cache.get(orig_mat) as StandardMaterial3D
				if fade_mat == null:
					fade_mat = (orig_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					fade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					fade_mat.albedo_color.a = 0.22
					_fade_material_cache[orig_mat] = fade_mat
				if "material" in node:
					node.set("material", fade_mat)
				elif "material_override" in node:
					node.set("material_override", fade_mat)

	# Restore nodes that are no longer occluding
	var to_remove: Array[Variant] = []
	@warning_ignore("untyped_declaration") # Freed object keys must be checked before casting.
	for node: Variant in occluded_nodes.keys():
		if not newly_hit.has(node):
			if is_instance_valid(node):
				var orig_mat: Material = occluded_nodes[node]
				if "material" in node:
					node.set("material", orig_mat)
				elif "material_override" in node:
					node.set("material_override", orig_mat)
			to_remove.append(node)

	@warning_ignore("untyped_declaration")
	for node in to_remove:
		occluded_nodes.erase(node)


func _restore_all_occluded_nodes() -> void:
	@warning_ignore("untyped_declaration") # Freed object keys must be checked before casting.
	for node: Variant in occluded_nodes.keys():
		if is_instance_valid(node):
			var orig_mat: Material = occluded_nodes[node]
			if "material" in node:
				node.set("material", orig_mat)
			elif "material_override" in node:
				node.set("material_override", orig_mat)
	occluded_nodes.clear()


func _deferred_capture_mouse_after_spawn() -> void:
	for _i: int in range(2):
		if not is_inside_tree() or get_tree() == null:
			return
		await get_tree().process_frame
	if not is_inside_tree() or not is_local_authority:
		return
	is_window_focused = DisplayServer.window_is_focused()
	_capture_regrab_attempts = 0
	if is_window_focused and not _is_ui_modal_open():
		_update_mouse_mode(true)
	else:
		_update_mouse_mode(false)


func _update_mouse_mode(force_regrab: bool = false) -> void:
	if not is_local_authority:
		return

	var target_mode: int = Input.MOUSE_MODE_CAPTURED
	if not is_window_focused or _is_ui_modal_open():
		target_mode = Input.MOUSE_MODE_VISIBLE
	elif health_component != null and (health_component.is_dead or health_component.is_downed or health_component.is_stunned):
		target_mode = Input.MOUSE_MODE_VISIBLE
	elif is_in_cctv_mode:
		target_mode = Input.MOUSE_MODE_VISIBLE
	else:
		target_mode = Input.MOUSE_MODE_CAPTURED

	if target_mode != Input.MOUSE_MODE_CAPTURED:
		_received_captured_motion = false
	elif force_regrab and DisplayServer.get_name() != "headless" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	current_mouse_mode = target_mode
	Input.mouse_mode = target_mode


func _setup_visual_materials() -> void:
	original_visual_materials.clear()
	if visuals == null:
		return
	_collect_mesh_instances(visuals)


func _collect_mesh_instances(parent: Node) -> void:
	for child: Node in parent.get_children():
		if child == squad_rig:
			continue
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			var orig: Material = null
			if mi.material_override != null and not mi.material_override.has_meta("is_proximity_fade_mat"):
				orig = mi.material_override
			elif mi.get_surface_override_material(0) != null:
				orig = mi.get_surface_override_material(0)
			elif mi.mesh != null and mi.mesh.surface_get_material(0) != null:
				orig = mi.mesh.surface_get_material(0)
			original_visual_materials[mi] = orig
		if child.get_child_count() > 0:
			_collect_mesh_instances(child)


func _update_proximity_fade(delta: float = 1.0) -> void:
	if original_visual_materials.is_empty():
		_setup_visual_materials()

	var eff_dist := minf(_camera_boom_distance, lerpf(tps_zoom_distance, ads_zoom_distance, ads_blend))
	var target_alpha: float = 1.0
	if eff_dist < 1.60:
		var t_fade: float = clampf((eff_dist - ADS_MIN_ZOOM) / (1.60 - ADS_MIN_ZOOM), 0.0, 1.0)
		target_alpha = lerpf(0.15, 1.0, t_fade)

	if _camera_arm_fraction < 1.0:
		target_alpha *= smoothstep(0.3, 1.15, _camera_boom_distance)
		# The boom retracts immediately, so clear the avatar from the reticle on that tick.
		current_player_alpha = minf(current_player_alpha, target_alpha)
	current_player_alpha = move_toward(current_player_alpha, target_alpha, 8.0 * delta)
	if squad_rig != null:
		squad_rig.set_camera_alpha(current_player_alpha)

	if current_player_alpha >= 0.999:
		if not _player_fade_active:
			return
		_player_fade_active = false
		var mesh_keys: Array = original_visual_materials.keys()
		for mi_obj: Variant in mesh_keys:
			if not is_instance_valid(mi_obj):
				original_visual_materials.erase(mi_obj)
				continue
			var mi := mi_obj as MeshInstance3D
			if mi != null and is_instance_valid(mi):
				if mi.material_override != null and mi.material_override.has_meta("is_proximity_fade_mat"):
					mi.material_override = original_visual_materials.get(mi, null) as Material
		return

	_player_fade_active = true
	var mesh_keys: Array = original_visual_materials.keys()

	for mi_obj: Variant in mesh_keys:
		if not is_instance_valid(mi_obj):
			original_visual_materials.erase(mi_obj)
			continue
		var mi := mi_obj as MeshInstance3D
		if mi != null and is_instance_valid(mi):
			var base_mat: Material = original_visual_materials.get(mi, null) as Material
			var fade_mat: StandardMaterial3D = null

			if mi.material_override != null and mi.material_override.has_meta("is_proximity_fade_mat"):
				fade_mat = mi.material_override as StandardMaterial3D
			else:
				if base_mat is StandardMaterial3D:
					fade_mat = (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				else:
					fade_mat = StandardMaterial3D.new()
					if base_mat != null and "albedo_color" in base_mat:
						fade_mat.albedo_color = base_mat.get("albedo_color") as Color
				fade_mat.set_meta("is_proximity_fade_mat", true)
				fade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mi.material_override = fade_mat

			if fade_mat != null:
				fade_mat.albedo_color.a = current_player_alpha


func _restore_visual_materials() -> void:
	var mesh_keys: Array = original_visual_materials.keys()
	for mi_obj: Variant in mesh_keys:
		if not is_instance_valid(mi_obj):
			original_visual_materials.erase(mi_obj)
			continue
		var mi := mi_obj as MeshInstance3D
		if mi != null and is_instance_valid(mi):
			var orig_mat: Material = original_visual_materials.get(mi, null) as Material
			mi.material_override = orig_mat
	current_player_alpha = 1.0
	_player_fade_active = false
	if is_instance_valid(squad_rig):
		squad_rig.set_camera_alpha(1.0)


func add_screen_shake(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


func _calculate_auto_y_aim_target(_mouse_pos: Vector2 = Vector2.ZERO) -> Vector3:
	if camera == null:
		return Vector3.ZERO

	# Third-Person Shooter Sightline 3D raycast
	var cam_forward := -camera.global_transform.basis.z
	var ray_start := camera.global_position
	var ray_end := ray_start + cam_forward * 140.0
	if is_inside_tree():
		var space_state := get_world_3d().direct_space_state
		if space_state != null:
			var query := PhysicsRayQueryParameters3D.create(ray_start, ray_end)
			query.collision_mask = CAMERA_SOLID_MASK | 4  # World geometry and enemies.
			query.exclude = [get_rid()]
			var res := space_state.intersect_ray(query)
			if not res.is_empty():
				return res["position"] as Vector3
	return ray_end


func _process_aim() -> void:
	if camera == null:
		return

	if is_command_wheel_open:
		current_aim_target = locked_target_world_pos
		return

	var hit := _calculate_auto_y_aim_target()
	current_aim_target = hit

	# 3D Weapon visual pitch alignment towards aim target
	if weapon_holder != null and hit != Vector3.ZERO:
		var local_target := to_local(hit) - weapon_holder.position
		var pitch_rad := atan2(local_target.y, -local_target.z)
		weapon_holder.rotation.x = clampf(pitch_rad, deg_to_rad(-45.0), deg_to_rad(45.0))


func _process_combat() -> void:
	if current_weapon == null:
		return


	is_firing = Input.is_action_pressed("fire") and not is_command_wheel_open
	if is_firing:
		var spread_mult: float = 1.0
		if is_aiming_down_sights and is_crouching:
			spread_mult = SPREAD_MULT_CROUCH_ADS  # Tightened braced ADS without collapsing to turret laser
		elif is_aiming_down_sights:
			spread_mult *= 0.35  # ADS tight precision
		elif is_crouching:
			spread_mult *= 0.40  # Crouched bipod stabilization
		elif velocity.length() > 2.0:
			spread_mult *= 1.8  # Running penalty

		current_weapon.try_fire(spread_mult)


@rpc("authority", "call_remote", "reliable")
func _request_turret_deployment() -> void:
	if multiplayer.is_server() and ((_server_class_id == SGCNetworkManager.CLASS_SG3_HEAVY and squad_slot_id < 0) or (squad_slot_id >= 0 and has_squad_item("turret"))):
		_deploy_turret_on_server()


func _deploy_turret_on_server() -> void:
	if squad_slot_id >= 0 and not has_squad_item("turret"):
		return
	if MissionWorld.combat_ended(self):
		return
	if turret_cooldown > 0.0 or health_component == null or health_component.is_dead \
			or health_component.is_downed or health_component.is_stunned:
		return
	var world := MissionWorld.of(self) as GateRoom
	if world == null or world.mission_result >= 0:
		return
	var parent := world.get_node("TurretDeployments") as Node3D
	if is_instance_valid(active_turret):
		active_turret.queue_free()
	var turret := (load("res://scenes/props/DeployableTurret.tscn") as PackedScene).instantiate() as DeployableTurret
	turret.name = "DeployedM2_" + str(peer_id)
	turret.position = MissionWorld.local(parent, global_position - global_basis.z * 1.6)
	parent.add_child(turret, true)
	active_turret = turret
	turret_cooldown = TURRET_COOLDOWN_S
	if not is_local_authority and controller_peer() > 1:
		_confirm_turret_deployment.rpc_id(controller_peer())
	print("Player %d deployed .50 Cal Tripod Turret! Cooldown started (%.0fs)." % [peer_id, TURRET_COOLDOWN_S])


@rpc("any_peer", "call_remote", "reliable")
func _confirm_turret_deployment() -> void:
	if is_local_authority and multiplayer.get_remote_sender_id() == 1:
		turret_cooldown = TURRET_COOLDOWN_S


enum FieldKitAction { SATCHEL, CLAYMORE, SMOKE, SHIELD, THROW_KNIFE }


func _field_kit_parent() -> Node:
	var world := MissionWorld.of(self)
	var deployments := world.get_node_or_null("FieldKitDeployments") if world != null else null
	if deployments != null:
		return deployments
	return get_parent() if get_parent() != null else get_tree().root


func _use_field_kit(action: FieldKitAction, mode: int = 0) -> void:
	if multiplayer.is_server():
		_use_field_kit_on_server(action, mode)
	elif is_local_authority:
		_request_field_kit.rpc_id(1, action, mode)


@rpc("authority", "call_remote", "reliable")
func _request_field_kit(action: int, mode: int) -> void:
	var world := MissionWorld.of(self) as GateRoom
	if not multiplayer.is_server() or world == null or world.mission_result >= 0 \
			or health_component == null or health_component.is_dead or health_component.is_downed \
			or health_component.is_stunned or mode < 0 or mode > 3:
		return
	var net := get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and (net.restart_pending or net.is_player_paused_for_transfer(self)):
		return
	_use_field_kit_on_server(action, mode)
	_send_field_kit_inventory()


func _authoritative_class_id() -> String:
	return _server_class_id if is_inside_tree() and multiplayer != null and multiplayer.is_server() and not _server_class_id.is_empty() else class_id


func is_field_medic() -> bool:
	return "field_aid" in SquadCatalog.member(squad_member_id).qualifications if squad_slot_id >= 0 else _authoritative_class_id() == SGCNetworkManager.CLASS_CARTER_TECH


func max_medkit_charges() -> int:
	return MAX_MEDKIT_CHARGES if is_field_medic() and has_squad_item("medkit") else 0


func revive_duration_s() -> float:
	return MEDIC_REVIVE_DURATION_S if is_field_medic() else REVIVE_DURATION_S


func revive_health_ratio() -> float:
	return HealthComponent.MEDIC_REVIVE_HEALTH_RATIO if is_field_medic() else HealthComponent.DEFAULT_REVIVE_HEALTH_RATIO


func _send_field_kit_inventory() -> void:
	if is_inside_tree() and multiplayer != null and multiplayer.has_multiplayer_peer() and multiplayer.is_server() and controller_peer() in multiplayer.get_peers():
		var net: Node = get_node_or_null("/root/NetworkManager")
		if net != null and net.is_in_active_session() and multiplayer == net.multiplayer:
			if not (net.get("mission_ready_peers") as Dictionary).has(controller_peer()):
				return
		_send_squad_inventory()
		_confirm_field_kit.rpc_id(controller_peer(), claymore_charges, c4_charges_remaining, smoke_grenades_count, deployable_shields_count, medkit_charges, throwing_knives_count)


@rpc("any_peer", "call_remote", "reliable")
func _confirm_field_kit(claymore: int, satchel: int, smoke: int, shield: int, medkit: int = 0, knives: int = MAX_THROWING_KNIVES) -> void:
	if is_local_authority and multiplayer.get_remote_sender_id() == 1:
		claymore_charges = claymore
		c4_charges_remaining = satchel
		smoke_grenades_count = smoke
		deployable_shields_count = shield
		medkit_charges = medkit
		throwing_knives_count = knives


func _use_field_kit_on_server(action: int, mode: int) -> void:
	if squad_slot_id >= 0:
		var ids := ["c4", "claymore", "smoke", "shield", "knife"]
		if action not in range(ids.size()) or not has_squad_item(str(ids[action])):
			return
	if MissionWorld.combat_ended(self):
		return
	match action:
		FieldKitAction.SATCHEL:
			if class_id == SGCNetworkManager.CLASS_ONEILL_RECON or (squad_slot_id >= 0 and has_squad_item("c4")):
				_use_satchel(mode)
		FieldKitAction.CLAYMORE:
			_place_claymore()
		FieldKitAction.SMOKE:
			_spawn_smoke_grenade()
		FieldKitAction.SHIELD:
			_spawn_shield()
		FieldKitAction.THROW_KNIFE:
			_spawn_thrown_knife()


func _deploy_tactical_gadget() -> void:
	if squad_slot_id >= 0:
		use_squad_gadget(0)
		return
	var active_class: String = _authoritative_class_id()
	if active_class == SGCNetworkManager.CLASS_SG3_HEAVY:
		if multiplayer.is_server():
			_deploy_turret_on_server()
		elif turret_cooldown <= 0.0:
			_request_turret_deployment.rpc_id(1)
	elif active_class == SGCNetworkManager.CLASS_ONEILL_RECON:
		_use_field_kit(FieldKitAction.SATCHEL, active_c4_timer_mode)
	elif active_class == SGCNetworkManager.CLASS_CARTER_TECH:
		request_field_aid(aimed_aid_recipient())


func _use_satchel(mode: int) -> void:
	if not has_squad_item("c4"):
		return
	if is_instance_valid(active_c4) and active_c4.is_armed and active_c4.mode == C4Satchel.C4Mode.REMOTE:
		active_c4.detonate()
		active_c4 = null
		return
	if c4_charges_remaining <= 0:
		return
	var c4 := (load("res://scenes/props/C4Satchel.tscn") as PackedScene).instantiate() as C4Satchel
	var parent := _field_kit_parent()
	c4.position = MissionWorld.local(parent, global_position + Vector3.UP)
	c4.planter = self
	if mode > 0:
		c4.set_timer_mode(float([0.0, 5.0, 10.0, 30.0][mode]))
	parent.add_child(c4, true)
	c4.apply_central_impulse(-global_basis.z * 10.0 + Vector3.UP * 3.0)
	if c4.mode == C4Satchel.C4Mode.REMOTE:
		active_c4 = c4
	c4_charges_remaining -= 1


func _plant_claymore() -> void:
	_use_field_kit(FieldKitAction.CLAYMORE)


func _place_claymore() -> void:
	if not has_squad_item("claymore"):
		return
	if claymore_charges <= 0:
		print("Player %d: Out of M18A1 Claymore mines!" % peer_id)
		return

	var claymore_scene := load("res://scenes/props/ClaymoreMine.tscn") as PackedScene
	if claymore_scene != null:
		var claymore := claymore_scene.instantiate() as Node3D
		var parent := _field_kit_parent()
		claymore.position = MissionWorld.local(parent, global_position - global_transform.basis.z * 1.2 + Vector3(0, 0.05, 0))
		claymore.rotation.y = rotation.y
		claymore.set("planter", self)
		parent.add_child(claymore, true)
		claymore_charges -= 1
		print("Player %d planted M18A1 Claymore! (%d charges left)" % [peer_id, claymore_charges])


func _on_weapon_fired(origin: Vector3, _dir: Vector3, hit_point: Vector3, _hit_node: Node) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var zat: bool = current_weapon != null and current_weapon.is_zat
	var plasma: bool = current_weapon != null and current_weapon.is_plasma
	play_shot_fx(origin, hit_point, plasma, zat)
	SGCNetworkManager.mission_rpc(self, &"play_shot_fx", [origin, hit_point, plasma, zat], health_component)
	_broadcast_weapon_state()


@rpc("any_peer", "call_local", "unreliable")
func play_shot_fx(from: Vector3, to: Vector3, is_plasma: bool, is_zat: bool = false) -> void:
	var sender: int = multiplayer.get_remote_sender_id()
	if multiplayer.has_multiplayer_peer() and sender != 0 and sender != 1:
		return
	if sender == 1 and is_local_authority:
		return # The firing client already rendered its responsive prediction.
	_render_shot_fx(from, to, is_plasma, is_zat)


func _render_shot_fx(from: Vector3, to: Vector3, is_plasma: bool, is_zat: bool = false) -> void:
	if squad_rig != null and squad_rig.skin_visual != null:
		from = squad_rig.show_shot(from, is_plasma, is_zat)
	if DisplayServer.get_name() == "headless":
		return
	# Render lightweight tracer beam
	var tracer := MeshInstance3D.new()
	var imm := ImmediateMesh.new()
	tracer.mesh = imm

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if is_zat:
		mat.albedo_color = Color(0.25, 0.85, 1.0, 1.0)  # Zat'nik'tel electric cyan lightning
	elif is_plasma:
		mat.albedo_color = Color(1.0, 0.5, 0.0, 1.0)  # Goa'uld golden plasma
	else:
		mat.albedo_color = Color(1.0, 0.9, 0.4, 0.8)  # Bullet tracer

	tracer.material_override = mat
	var fx_host := MissionWorld.fx_parent(self)
	if fx_host == null:
		tracer.free()
		return
	tracer.top_level = true
	fx_host.add_child(tracer)

	imm.clear_surfaces()
	imm.surface_begin(Mesh.PRIMITIVE_LINES)
	# 1. Straight core line
	imm.surface_add_vertex(from)
	imm.surface_add_vertex(to)

	# 2. Spikey + jagged electric lightning discharge arcs for Zat'nik'tel
	if is_zat:
		var dist := from.distance_to(to)
		var segments := maxi(4, int(dist * 0.8))
		var dir := (to - from).normalized()
		var perp := dir.cross(Vector3.UP).normalized()
		if perp.length_squared() < 0.01:
			perp = dir.cross(Vector3.RIGHT).normalized()
		var perp_up := dir.cross(perp).normalized()

		var prev_pt := from
		for i in range(1, segments):
			var t := float(i) / float(segments)
			var base_pt := from.lerp(to, t)
			var spike_offset := perp * randf_range(-0.25, 0.25) + perp_up * randf_range(-0.25, 0.25)
			var cur_pt := base_pt + spike_offset
			imm.surface_add_vertex(prev_pt)
			imm.surface_add_vertex(cur_pt)
			prev_pt = cur_pt

			# 3. Spikey lateral branch tendrils
			if i % 2 == 0:
				var branch_end := cur_pt + (perp * randf_range(-0.4, 0.4) + perp_up * randf_range(-0.35, 0.35) + dir * 0.2)
				imm.surface_add_vertex(cur_pt)
				imm.surface_add_vertex(branch_end)

		imm.surface_add_vertex(prev_pt)
		imm.surface_add_vertex(to)

		# Electric discharge impact flash
		var flash := OmniLight3D.new()
		flash.light_color = Color(0.2, 0.8, 1.0)
		flash.light_energy = 4.0
		flash.omni_range = 3.5
		fx_host.add_child(flash)
		flash.global_position = to
		var flash_tween := flash.create_tween()
		flash_tween.tween_property(flash, "light_energy", 0.0, 0.12)
		flash_tween.tween_callback(flash.queue_free)

	imm.surface_end()

	# Fade out and clean up after 0.12s
	var tween := tracer.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.12 if is_zat else 0.08)
	tween.tween_callback(tracer.queue_free)


func _process_downed_crawl(delta: float) -> void:
	is_crouching = true
	is_sprinting = false
	if body_mesh != null:
		body_mesh.scale.y = 0.45
		body_mesh.position.y = 0.25

	var crawl_speed: float = 1.2
	var raw_input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var move_dir := Vector3(raw_input.x, 0.0, raw_input.y).normalized()

	if move_dir.length_squared() > 0.001:
		velocity.x = move_toward(velocity.x, move_dir.x * crawl_speed, acceleration * delta)
		velocity.z = move_toward(velocity.z, move_dir.z * crawl_speed, acceleration * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		velocity.z = move_toward(velocity.z, 0.0, friction * delta)

	if not is_on_floor():
		velocity.y -= gravity * delta

	move_and_slide()

	# Downed operative can only use secondary sidearm (Beretta M9)
	if active_slot != 2:
		switch_slot(2)

	is_firing = Input.is_action_pressed("fire")
	if is_firing and current_weapon != null:
		current_weapon.try_fire(1.8)



func _process_revive(delta: float) -> void:
	_revive_send_timer -= delta
	if not Input.is_action_pressed("interact"):
		if current_revive_time > 0.0:
			current_revive_time = 0.0
			active_revive_target = null
			revive_progress_changed.emit(0.0)
		_send_revive_hold(null)
		return

	# Find closest downed squadmate or allied SGC Airman within 2.4m
	var closest_downed: CharacterBody3D = null
	var min_d: float = 2.4
	var players_container := MissionWorld.find(self, "Players")
	if players_container != null:
		for p in players_container.get_children():
			var teammate := p as CharacterBody3D
			if teammate != null and teammate != self:
				var health := teammate.get_node_or_null("HealthComponent") as HealthComponent
				if health != null and health.is_downed and not health.is_dead:
					var d := global_position.distance_to(teammate.global_position)
					if d < min_d:
						min_d = d
						closest_downed = teammate

	var allies_container := MissionWorld.find(self, "Allies")
	if allies_container != null:
		for a in allies_container.get_children():
			var ally := a as CharacterBody3D
			if ally != null and ally != self:
				var health := ally.get_node_or_null("HealthComponent") as HealthComponent
				if health != null and health.is_downed and not health.is_dead:
					var d := global_position.distance_to(ally.global_position)
					if d < min_d:
						min_d = d
						closest_downed = ally

	if closest_downed != null:
		var duration: float = revive_duration_s()
		active_revive_target = closest_downed
		_send_revive_hold(closest_downed)
		current_revive_time += delta
		var prog := clampf(current_revive_time / duration, 0.0, 1.0)
		revive_progress_changed.emit(prog)
		if current_revive_time >= duration:
			var target_health := active_revive_target.get_node_or_null("HealthComponent") as HealthComponent
			if target_health != null and not multiplayer.has_multiplayer_peer():
				target_health.revive(self)
			active_revive_target = null
			current_revive_time = 0.0
			revive_progress_changed.emit(0.0)
			print("Player %d REVIVED squadmate/ally %s!" % [peer_id, closest_downed.name])
	else:
		_send_revive_hold(null)
		if current_revive_time > 0.0:
			current_revive_time = 0.0
			active_revive_target = null
			revive_progress_changed.emit(0.0)


func _process_cover_and_peeking(delta: float, _move_dir: Vector3) -> void:
	# Check cover proximity when auto-cover is enabled
	var near_cover := false
	if auto_cover_enabled:
		_cover_check_timer -= delta
		if (
			_cover_check_timer <= 0.0
			or global_position.distance_squared_to(_last_cover_check_pos) > 0.0025
			or absf(angle_difference(rotation.y, _last_cover_check_yaw)) > 0.05
		):
			_last_cover_check_pos = global_position
			_last_cover_check_yaw = rotation.y
			_cover_check_timer = 0.12
			_cached_near_cover = _check_near_cover()
		near_cover = _cached_near_cover

	is_in_cover = near_cover
	if is_in_cover:
		# In cover: Peeking is triggered by Aiming (ADS) or Firing
		var wants_peek := is_aiming_down_sights or Input.is_action_pressed("fire")
		is_peeking = wants_peek
		is_crouching = not is_peeking
		is_sprinting = false
	else:
		is_peeking = false
		is_crouching = is_crouch_toggled
		is_sprinting = Input.is_action_pressed("sprint") and not is_crouching and not is_dragging_body

	if body_mesh != null:
		var target_scale_y: float = 1.0
		var target_pos_y: float = 0.9
		if is_in_cover:
			if is_peeking:
				target_scale_y = 0.85
				target_pos_y = 0.75
			else:
				target_scale_y = 0.55
				target_pos_y = 0.50
		elif is_crouching:
			target_scale_y = 0.65
			target_pos_y = 0.60

		body_mesh.scale.y = move_toward(body_mesh.scale.y, target_scale_y, 6.0 * delta)
		body_mesh.position.y = move_toward(body_mesh.position.y, target_pos_y, 6.0 * delta)


func _find_cover_vector() -> Vector3:
	if not is_inside_tree():
		return Vector3.ZERO
	var best_vec := Vector3.ZERO
	var best_dist := INF
	for node in MissionWorld.in_group(self, &"cover"):
		if node is Node3D and is_instance_valid(node):
			if node is StaticBody3D and (node as StaticBody3D).collision_layer == 0:
				continue
			var n3d := node as Node3D
			var delta_v := n3d.global_position - global_position
			delta_v.y = 0.0
			var d := delta_v.length()
			if d <= cover_detection_distance + 1.2 and d < best_dist:
				best_dist = d
				best_vec = delta_v
	var cover_world := MissionWorld.of(self)
	var barricades: Node = (
		cover_world.get_node_or_null("BunkerGeometry/Barricades")
		if (cover_world != null and cover_world.is_in_group(MissionWorld.GROUP))
		else MissionWorld.find(self, "Barricades")
	)
	if barricades != null:
		for child in barricades.get_children():
			if child is Node3D:
				var delta_v := (child as Node3D).global_position - global_position
				delta_v.y = 0.0
				var d := delta_v.length()
				if d <= cover_detection_distance + 1.2 and d < best_dist:
					best_dist = d
					best_vec = delta_v
	if best_dist < INF and best_vec.length_squared() > 0.0001:
		return best_vec.normalized()
	var world3d := get_world_3d()
	if world3d != null and world3d.direct_space_state != null:
		var space := world3d.direct_space_state
		var origin := global_position + Vector3(0, 0.5, 0)
		var dirs: Array[Vector3] = [
			-global_transform.basis.z,
			global_transform.basis.z,
			-global_transform.basis.x,
			global_transform.basis.x,
			(-global_transform.basis.z + global_transform.basis.x).normalized(),
			(-global_transform.basis.z - global_transform.basis.x).normalized()
		]
		for d: Vector3 in dirs:
			var query := PhysicsRayQueryParameters3D.create(origin, origin + d * cover_detection_distance)
			query.collision_mask = 1
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				var col: Node = hit.get("collider") as Node
				var cur: Node = col
				var hops: int = 0
				while cur != null and hops < 4:
					var lname: String = cur.name.to_lower()
					if cur.is_in_group("cover") or lname.contains("sandbag") or lname.contains("barricade") or lname.contains("crate"):
						var flat := Vector3(d.x, 0.0, d.z)
						return flat.normalized() if flat.length_squared() > 0.0001 else Vector3.ZERO
					cur = cur.get_parent()
					hops += 1
	return Vector3.ZERO


func _check_near_cover() -> bool:
	return _find_cover_vector() != Vector3.ZERO


func is_protected_by_cover(source: Node = null) -> bool:
	if not is_crouching:
		return false
	var cover_vec := _find_cover_vector()
	if cover_vec == Vector3.ZERO:
		if not is_in_cover:
			return false
	if source is Node3D and is_instance_valid(source):
		var to_attacker: Vector3 = (source as Node3D).global_position - global_position
		to_attacker.y = 0.0
		if to_attacker.length_squared() > 0.001:
			var dir_to_attacker: Vector3 = to_attacker.normalized()
			var shield_dir: Vector3 = cover_vec if cover_vec != Vector3.ZERO else -global_transform.basis.z
			shield_dir.y = 0.0
			if shield_dir.length_squared() > 0.001 and shield_dir.normalized().dot(dir_to_attacker) <= 0.25:
				return false
	return true if is_in_cover or cover_vec != Vector3.ZERO else false
	if auto_cover_enabled and global_position.distance_squared_to(_last_cover_check_pos) > 0.0025:
		return _check_near_cover()
	return false


func _toggle_drag_body() -> void:
	if is_dragging_body:
		stop_dragging_body()
	else:
		var target := _find_nearby_drag_target()
		if target != null:
			start_dragging_body(target)


func start_dragging_body(body: CharacterBody3D) -> void:
	if body == null or not is_instance_valid(body) or body == self:
		return
	is_dragging_body = true
	dragged_body = body
	print("Player %d started dragging %s into cover." % [peer_id, body.name])


func stop_dragging_body() -> void:
	if is_dragging_body:
		print("Player %d released dragged body." % peer_id)
	is_dragging_body = false
	dragged_body = null


func find_takedown_target() -> JaffaAI:
	if not is_inside_tree():
		return null
	var enemies_container := MissionWorld.find(self, "Enemies")
	if enemies_container == null:
		return null
	var best_jaffa: JaffaAI = null
	var min_d: float = JaffaAI.TAKEDOWN_RANGE + 0.01
	for e in enemies_container.get_children():
		var jaffa := e as JaffaAI
		if jaffa != null and jaffa.can_be_taken_down_by(self):
			var d := Vector2(global_position.x - jaffa.global_position.x, global_position.z - jaffa.global_position.z).length()
			if d < min_d:
				min_d = d
				best_jaffa = jaffa
	return best_jaffa


func try_stealth_takedown() -> bool:
	if not _can_use_weapon(1) or health_component.is_downed:
		return false
	var target := find_takedown_target()
	if target == null:
		return false
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		return target.perform_stealth_takedown(self)
	server_request_takedown.rpc_id(1, target.get_path())
	return true


@rpc("any_peer", "call_remote", "reliable")
func server_request_takedown(target_path: NodePath) -> void:
	if not _valid_combat_sender() or not _can_use_weapon(1) or health_component.is_downed:
		return
	var target := get_node_or_null(target_path) as JaffaAI
	if target == null or MissionWorld.of(target) != MissionWorld.of(self):
		return
	target.perform_stealth_takedown(self)


func is_flanking_target(target: Node3D) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var target_forward := -target.global_transform.basis.z
	target_forward.y = 0.0
	if target_forward.length_squared() < 0.0001:
		return false
	target_forward = target_forward.normalized()
	var to_self := global_position - target.global_position
	to_self.y = 0.0
	if to_self.length_squared() < 0.0001:
		return true
	return target_forward.dot(to_self.normalized()) <= 0.15


func find_melee_target() -> JaffaAI:
	if not is_inside_tree():
		return null
	var enemies_container := MissionWorld.find(self, "Enemies")
	if enemies_container == null:
		return null
	var self_forward := -global_transform.basis.z
	self_forward.y = 0.0
	if self_forward.length_squared() > 0.0001:
		self_forward = self_forward.normalized()
	var space := get_world_3d().direct_space_state if get_world_3d() != null else null
	var best_jaffa: JaffaAI = null
	var min_d: float = MELEE_RANGE + 0.01
	for child: Node in enemies_container.get_children():
		var jaffa := child as JaffaAI
		if jaffa == null or not is_instance_valid(jaffa) or jaffa.health_component == null:
			continue
		if jaffa.health_component.is_dead or jaffa.current_state == JaffaAI.State.DEAD:
			continue
		var offset := jaffa.global_position - global_position
		if absf(offset.y) > MELEE_MAX_DY:
			continue
		var flat := Vector2(offset.x, offset.z)
		var flat_dist := flat.length()
		if flat_dist > MELEE_RANGE or flat_dist >= min_d:
			continue
		if flat_dist >= 0.9 and self_forward.length_squared() > 0.0001:
			var dir := Vector3(offset.x, 0.0, offset.z).normalized()
			if self_forward.dot(dir) < MELEE_ARC_DOT:
				continue
		if space != null:
			var query := PhysicsRayQueryParameters3D.create(
				global_position + Vector3(0.0, 1.1, 0.0),
				jaffa.global_position + Vector3(0.0, 1.1, 0.0),
				1 | 128,
				[get_rid(), jaffa.get_rid()]
			)
			if not space.intersect_ray(query).is_empty():
				continue
		min_d = flat_dist
		best_jaffa = jaffa
	return best_jaffa


func try_melee_strike() -> bool:
	if not _can_use_weapon(1) or health_component.is_downed or is_dragging_body or is_instance_valid(mounted_turret) or melee_cooldown > 0.0:
		return false
	melee_cooldown = MELEE_COOLDOWN_S
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		return _perform_melee_on_server()
	if is_local_authority:
		_render_melee_fx()
		server_request_melee.rpc_id(1)
		return true
	return false


@rpc("any_peer", "call_remote", "reliable")
func server_request_melee() -> void:
	if not _valid_combat_sender() or not _can_use_weapon(1) or health_component.is_downed or is_dragging_body or is_instance_valid(mounted_turret):
		return
	_perform_melee_on_server()


func _perform_melee_on_server() -> bool:
	if MissionWorld.combat_ended(self) or _server_melee_cooldown > 0.0:
		return false
	_server_melee_cooldown = MELEE_COOLDOWN_S
	play_melee_fx()
	SGCNetworkManager.mission_rpc(self, &"play_melee_fx", [], health_component)
	var target := find_melee_target()
	if target == null:
		return false
	if target.can_be_taken_down_by(self):
		var max_hp := target.health_component.max_health
		var ok := target.perform_stealth_takedown(self)
		if ok:
			melee_struck.emit(target, max_hp, true)
		return ok
	var flank := is_flanking_target(target)
	var dmg := MELEE_DAMAGE_FLANK if flank else MELEE_DAMAGE_FRONT
	var dmg_type := "melee_slow_flank" if flank else "melee_slow"
	target.health_component.take_damage(dmg, self, dmg_type)
	var silent_kill := flank and target.health_component.is_dead and target.awareness_level != JaffaPerception.Level.ALERTED
	if not silent_kill and is_inside_tree():
		get_tree().call_group(&"noise_listeners", &"hear", global_position, MELEE_NOISE_RADIUS, self)
	melee_struck.emit(target, dmg, flank)
	return true


@rpc("any_peer", "call_local", "unreliable")
func play_melee_fx() -> void:
	var sender: int = multiplayer.get_remote_sender_id()
	if multiplayer.has_multiplayer_peer() and sender != 0 and sender != 1:
		return
	if sender == 1 and is_local_authority:
		return
	_render_melee_fx()


func _render_melee_fx() -> void:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	var pivot := Node3D.new()
	pivot.position = Vector3(0.0, 1.15, -0.55)
	pivot.rotation_degrees = Vector3(0.0, 34.0, -14.0)
	add_child(pivot)

	var blade := MeshInstance3D.new()
	var blade_mesh := BoxMesh.new()
	blade_mesh.size = Vector3(0.03, 0.06, 0.36)
	blade.mesh = blade_mesh
	var blade_mat := StandardMaterial3D.new()
	blade_mat.albedo_color = Color(0.75, 0.79, 0.84, 1.0)
	blade_mat.roughness = 0.28
	blade.material_override = blade_mat
	blade.position = Vector3(0.0, 0.0, -0.45)
	pivot.add_child(blade)

	var arc := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.75, 0.05, 0.14)
	arc.mesh = box
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.95, 0.88, 0.65, 0.82)
	arc.material_override = mat
	arc.position = Vector3(0.0, 0.0, -0.35)
	pivot.add_child(arc)

	var tween := pivot.create_tween()
	tween.tween_property(pivot, "rotation_degrees:y", -42.0, 0.14)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.14)
	tween.tween_callback(pivot.queue_free)


func find_recoverable_knife() -> Node3D:
	if not is_inside_tree() or throwing_knives_count >= MAX_THROWING_KNIVES:
		return null
	var best: Node3D = null
	var min_d := ThrownKnifeScript.INTERACT_RECOVER_RADIUS
	for node in MissionWorld.in_group(self, &"thrown_knife"):
		var knife := node as Node3D
		if knife == null or not is_instance_valid(knife) or not bool(knife.get(&"lodged")) or bool(knife.get(&"retrieved")):
			continue
		var d := global_position.distance_to(knife.global_position)
		if d <= min_d:
			min_d = d
			best = knife
	return best


func close_quarters_prompt() -> String:
	if is_window_focused == false or _is_ui_modal_open() or is_command_wheel_open or is_in_cctv_mode:
		return ""
	if not _can_use_weapon(1) or health_component.is_downed or is_dragging_body or is_instance_valid(mounted_turret):
		return ""
	if find_takedown_target() != null:
		return "[%s] STEALTH TAKEDOWN" % _bindings().binding_text("interact")
	var melee_target := find_melee_target()
	if melee_target != null:
		if melee_target.has_active_shield():
			var action := "FLANK MELEE (BYPASS SHIELD)" if is_flanking_target(melee_target) else "SLOW MELEE (BYPASS SHIELD)"
			return "[%s] %s" % [_bindings().binding_text("melee"), action]
		var knife_action := "FLANK KNIFE" if is_flanking_target(melee_target) else "COMBAT KNIFE"
		return "[%s] %s" % [_bindings().binding_text("melee"), knife_action]
	if find_recoverable_knife() != null:
		return "[%s] RECOVER KNIFE" % _bindings().binding_text("interact")
	return ""


func _find_nearby_drag_target() -> CharacterBody3D:
	if not is_inside_tree():
		return null
	var min_d: float = 2.4
	var best_target: CharacterBody3D = null

	# 1. Downed players
	var players_container := MissionWorld.find(self, "Players")
	if players_container != null:
		for p in players_container.get_children():
			var body := p as CharacterBody3D
			if body != null and body != self:
				var health := body.get_node_or_null("HealthComponent") as HealthComponent
				if health != null and health.is_downed and not health.is_dead:
					var d := global_position.distance_to(body.global_position)
					if d < min_d:
						min_d = d
						best_target = body

	# 2. Downed allies
	var allies_container := MissionWorld.find(self, "Allies")
	if allies_container != null:
		for a in allies_container.get_children():
			var body := a as CharacterBody3D
			if body != null and body != self:
				var health := body.get_node_or_null("HealthComponent") as HealthComponent
				if health != null and health.is_downed and not health.is_dead:
					var d := global_position.distance_to(body.global_position)
					if d < min_d:
						min_d = d
						best_target = body

	# 3. Dead or Zat-stunned enemies (Jaffa corpses / unconscious bodies)
	var enemies_container := MissionWorld.find(self, "Enemies")
	if enemies_container != null:
		for e in enemies_container.get_children():
			var body := e as CharacterBody3D
			if body != null:
				var health := body.get_node_or_null("HealthComponent") as HealthComponent
				if health != null and (health.is_dead or health.is_stunned):
					var d := global_position.distance_to(body.global_position)
					if d < min_d:
						min_d = d
						best_target = body

	return best_target


func _try_issue_squad_ping() -> void:
	if not is_inside_tree() or get_viewport() == null:
		return
	var mouse_pos := get_viewport().get_visible_rect().size * 0.5
	var cam := camera if (camera != null and camera.current) else get_viewport().get_camera_3d()
	if cam == null:
		var forward_pos := global_position - global_transform.basis.z * 6.0
		issue_squad_command(forward_pos)
		return

	var from := cam.project_ray_origin(mouse_pos)
	var dir := cam.project_ray_normal(mouse_pos)
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 100.0)
	query.collision_mask = 1 | 2 | 4  # World, players/allies, enemies
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		var hit_pos: Vector3 = hit["position"]
		var collider: Node = hit.get("collider") as Node
		issue_squad_command(hit_pos, collider)
	else:
		var plane := Plane(Vector3.UP, 0.0)
		var hit_pt: Variant = plane.intersects_ray(from, dir)
		if hit_pt != null:
			issue_squad_command(hit_pt as Vector3, null)


func _on_command_input_pressed() -> void:
	if is_holding_command_input:
		return
	is_holding_command_input = true
	command_press_time_ms = Time.get_ticks_msec()
	q_press_time_ms = command_press_time_ms
	var vp: Viewport = get_viewport()
	command_press_start_pos = vp.get_visible_rect().size * 0.5 if vp != null else Vector2(640.0, 360.0)
	locked_target_world_pos = _calculate_auto_y_aim_target(command_press_start_pos)
	if locked_target_world_pos == Vector3.ZERO:
		locked_target_world_pos = global_position - global_transform.basis.z * 5.0


func _on_command_input_released() -> void:
	if not is_holding_command_input and not is_command_wheel_open:
		return
	var elapsed: int = Time.get_ticks_msec() - command_press_time_ms
	is_holding_command_input = false

	if is_command_wheel_open or elapsed >= 200:
		var cmd: int = RadialCommandWheel.CMD_CANCEL
		var hud := _get_tactical_hud()
		if hud != null:
			cmd = hud.get_radial_selected_command()
			hud.close_radial_command_wheel()
		is_command_wheel_open = false
		if cmd >= 0:
			execute_squad_radial_command(cmd, locked_target_world_pos)
		else:
			print("Player %d cancelled squad radial command wheel." % peer_id)
	else:
		# Quick tap (< 200ms): fire contextual squad quick ping
		is_command_wheel_open = false
		var hud := _get_tactical_hud()
		if hud != null and hud.is_radial_wheel_open():
			hud.close_radial_command_wheel()
		_try_issue_squad_ping()


func open_squad_command_wheel() -> void:
	is_command_wheel_open = true
	var hud := _get_tactical_hud()
	if hud != null:
		hud.open_radial_command_wheel(command_press_start_pos, locked_target_world_pos)


func close_squad_command_wheel() -> void:
	is_command_wheel_open = false
	is_holding_command_input = false
	var hud := _get_tactical_hud() if is_local_authority else null
	if hud != null:
		hud.close_radial_command_wheel()


func execute_squad_radial_command(cmd_index: int, target_world_pos: Vector3) -> void:
	close_squad_command_wheel()
	if _request_modular_order(cmd_index, target_world_pos):
		return
	var hud := _get_tactical_hud()
	var sector_name: String = _get_sector_name_for_pos(target_world_pos)

	if cmd_index == RadialCommandWheel.CMD_REGROUP_ON_ME:
		issue_squad_regroup()
		return

	var airman: SGCAirmanAIScript = _find_nearest_active_airman()
	if airman == null:
		if hud != null:
			hud.show_squad_order_toast("[SQUAD WARNING: NO ACTIVE AIRMEN AVAILABLE]")
		print("Player %d: [SQUAD WARNING: NO ACTIVE AIRMEN AVAILABLE]" % peer_id)
		return

	match cmd_index:
		RadialCommandWheel.CMD_MOVE_TO_COVER:
			airman.order_move_to(target_world_pos)
			_spawn_command_waypoint_fx(target_world_pos, cmd_index)
			_play_command_radio_sound()
			if hud != null:
				hud.show_squad_order_toast("[TACTICAL ORDER: %s -> MOVE TO COVER (SECTOR: %s)]" % [airman.airman_callsign, sector_name])
			print("[RADIO SQUAWK] %s: 'Moving to position! Covering the lane!'" % airman.airman_callsign)

		RadialCommandWheel.CMD_HOLD_CORNER:
			var facing: Vector3 = (target_world_pos - global_position).normalized()
			facing.y = 0.0
			if facing.length_squared() < 0.01:
				facing = Vector3(0.0, 0.0, -1.0)
			airman.hold_corner(target_world_pos, facing, "corner")
			_spawn_command_waypoint_fx(target_world_pos, cmd_index)
			_play_command_radio_sound()
			if hud != null:
				hud.show_squad_order_toast("[TACTICAL ORDER: %s -> HOLD CORNER (SECTOR: %s)]" % [airman.airman_callsign, sector_name])
			print("[RADIO SQUAWK] %s: 'Acknowledged! Holding corner! Watching hallway!'" % airman.airman_callsign)

		RadialCommandWheel.CMD_SUPPRESS_HALLWAY:
			var suppress_dir: Vector3 = (target_world_pos - airman.global_position).normalized()
			suppress_dir.y = 0.0
			if suppress_dir.length_squared() < 0.01:
				suppress_dir = (target_world_pos - global_position).normalized()
				suppress_dir.y = 0.0
			if suppress_dir.length_squared() < 0.01:
				suppress_dir = Vector3(0.0, 0.0, -1.0)
			airman.suppress_hallway(suppress_dir, 3.0)
			_spawn_command_waypoint_fx(target_world_pos, cmd_index)
			_play_command_radio_sound()
			if hud != null:
				hud.show_squad_order_toast("[TACTICAL ORDER: %s -> SUPPRESS HALLWAY (SECTOR: %s)]" % [airman.airman_callsign, sector_name])
			print("[RADIO SQUAWK] %s: 'Laying down suppressive fire! Keep your heads down!'" % airman.airman_callsign)

		RadialCommandWheel.CMD_MAN_50_CAL:
			var turret: DeployableTurret = _find_nearest_turret(target_world_pos)
			if turret != null:
				airman.order_mount_turret(turret)
				_spawn_command_waypoint_fx(turret.global_position, cmd_index)
			else:
				airman.order_move_to(target_world_pos)
				_spawn_command_waypoint_fx(target_world_pos, cmd_index)
			_play_command_radio_sound()
			if hud != null:
				hud.show_squad_order_toast("[TACTICAL ORDER: %s -> MAN .50 CAL (SECTOR: %s)]" % [airman.airman_callsign, sector_name])
			print("[RADIO SQUAWK] %s: 'Manning the .50 Cal Browning! Gun ready!'" % airman.airman_callsign)


func _spawn_command_waypoint_fx(pos: Vector3, command_type: int) -> void:
	if not is_inside_tree():
		return
	var col := Color(0.2, 0.85, 1.0, 0.9)
	match command_type:
		RadialCommandWheel.CMD_MOVE_TO_COVER:
			col = Color(0.2, 0.85, 1.0, 0.9) # Cyan
		RadialCommandWheel.CMD_HOLD_CORNER:
			col = Color(0.25, 0.45, 1.0, 0.9) # Blue
		RadialCommandWheel.CMD_SUPPRESS_HALLWAY:
			col = Color(1.0, 0.55, 0.1, 0.9) # Orange
		RadialCommandWheel.CMD_MAN_50_CAL:
			col = Color(1.0, 0.82, 0.2, 0.9) # Gold
		RadialCommandWheel.CMD_REGROUP_ON_ME:
			col = Color(0.2, 0.95, 0.4, 0.9) # Green

	var waypoint := Node3D.new()
	waypoint.name = "CommandWaypointFX"
	waypoint.add_to_group("squad_waypoint")

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.65
	torus.outer_radius = 0.85
	ring.mesh = torus

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.0
	ring.material_override = mat

	var beacon := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.04
	cyl.bottom_radius = 0.08
	cyl.height = 2.2
	beacon.mesh = cyl
	beacon.position.y = 1.1
	var b_mat := StandardMaterial3D.new()
	b_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	b_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	b_mat.albedo_color = Color(col.r, col.g, col.b, 0.5)
	beacon.material_override = b_mat

	waypoint.add_child(ring)
	waypoint.add_child(beacon)
	ring.position.y = 0.05
	ring.scale = Vector3(0.2, 0.2, 0.2)

	get_tree().root.add_child(waypoint)
	waypoint.global_position = pos

	var tween := waypoint.create_tween()
	tween.tween_property(ring, "scale", Vector3(1.3, 1.0, 1.3), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(ring, "scale", Vector3(1.1, 1.0, 1.1), 0.25)
	tween.tween_property(ring, "scale", Vector3(1.4, 1.0, 1.4), 0.35)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.9)
	tween.parallel().tween_property(b_mat, "albedo_color:a", 0.0, 0.9)
	tween.tween_callback(waypoint.queue_free)


func _play_command_radio_sound() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not is_inside_tree():
		return
	var asp := AudioStreamPlayer.new()
	asp.name = "RadioSquawkPlayer"
	var sfx: AudioStream = load("res://audio/sfx_gdo_beep.wav") as AudioStream
	if sfx == null:
		sfx = load("res://audio/sfx_chevron.wav") as AudioStream
	if sfx != null:
		asp.stream = sfx
		asp.volume_db = -3.0
		var bus_idx: int = AudioServer.get_bus_index("SFX")
		if bus_idx != -1:
			asp.bus = "SFX"
		get_tree().root.add_child(asp)
		asp.play()
		asp.finished.connect(asp.queue_free)
	else:
		asp.queue_free()


func _get_tactical_hud() -> TacticalHUD:
	if not is_inside_tree():
		return null
	return MissionWorld.find(self, "TacticalHUD") as TacticalHUD


func _get_all_active_airmen() -> Array[SGCAirmanAIScript]:
	var result: Array[SGCAirmanAIScript] = []
	var allies := MissionWorld.find(self, "Allies")
	if allies != null:
		for child: Node in allies.get_children():
			var a := child as SGCAirmanAIScript
			if a != null and a.health_component != null and not a.health_component.is_dead and not a.health_component.is_downed:
				result.append(a)
	return result


func _find_nearest_turret(pos: Vector3) -> DeployableTurret:
	var turrets := MissionWorld.in_group(self, &"turret")
	var best_turret: DeployableTurret = null
	var min_d: float = 999999.0
	for t: Node in turrets:
		var dt := t as DeployableTurret
		if dt != null:
			var d: float = pos.distance_to(dt.global_position)
			if d < min_d:
				min_d = d
				best_turret = dt
	return best_turret


func _get_sector_name_for_pos(pos: Vector3) -> String:
	var gateroom := MissionWorld.find(self, "GateRoom")
	if gateroom != null and gateroom.has_method("get_current_sector"):
		var sec: String = gateroom.call("get_current_sector", pos) as String
		if not sec.is_empty() and sec != "UNKNOWN":
			return sec.replace("_", " ")
	var hud := _get_tactical_hud()
	if hud != null and not hud.current_sector_id.is_empty() and hud.current_sector_id != "UNKNOWN":
		return hud.current_sector_id.replace("_", " ")
	return "GATE ROOM"


func issue_squad_command(hit_pos: Vector3, target_node: Node = null) -> void:
	if _request_modular_order(RadialCommandWheel.CMD_CONTEXT_ORDER, hit_pos, target_node):
		return
	var airman := _find_nearest_active_airman()
	if airman == null:
		var hud := _get_tactical_hud()
		if hud != null:
			hud.show_squad_order_toast("[SQUAD WARNING: NO ACTIVE AIRMEN AVAILABLE]")
		print("Player %d: [SQUAD WARNING: NO ACTIVE AIRMEN AVAILABLE]" % peer_id)
		return

	var sector_name: String = _get_sector_name_for_pos(hit_pos)

	if target_node != null:
		# Check if target is a DeployableTurret
		var turret := target_node as DeployableTurret
		if turret == null and target_node.has_node("DeployableTurret"):
			turret = target_node.get_node("DeployableTurret") as DeployableTurret
		if turret != null:
			airman.order_mount_turret(turret)
			_spawn_command_waypoint_fx(turret.global_position, RadialCommandWheel.CMD_MAN_50_CAL)
			_play_command_radio_sound()
			var hud := _get_tactical_hud()
			if hud != null:
				hud.show_squad_order_toast("[TACTICAL ORDER: %s -> MAN .50 CAL (SECTOR: %s)]" % [airman.airman_callsign, sector_name])
			print("[RADIO SQUAWK] %s: 'Manning the .50 Cal Browning! Gun ready!'" % airman.airman_callsign)
			return

		# Check if target is a downed ally or squadmate
		var body := target_node as CharacterBody3D
		if body != null:
			var hc := body.get_node_or_null("HealthComponent") as HealthComponent
			if hc != null and hc.is_downed:
				airman.order_revive(body)
				_spawn_command_ping_fx(body.global_position, Color(0.2, 1.0, 0.4))
				_play_command_radio_sound()
				var hud := _get_tactical_hud()
				if hud != null:
					hud.show_squad_order_toast("[TACTICAL ORDER: %s -> REVIVE SQUADMATE (SECTOR: %s)]" % [airman.airman_callsign, sector_name])
				print("[RADIO SQUAWK] %s: 'Squadmate down! Moving to revive!'" % airman.airman_callsign)
				return

	# Move / Take cover at pinged position
	airman.order_move_to(hit_pos)
	_spawn_command_waypoint_fx(hit_pos, RadialCommandWheel.CMD_MOVE_TO_COVER)
	_play_command_radio_sound()
	var hud := _get_tactical_hud()
	if hud != null:
		hud.show_squad_order_toast("[TACTICAL ORDER: %s -> MOVE TO COVER (SECTOR: %s)]" % [airman.airman_callsign, sector_name])
	print("[RADIO SQUAWK] %s: 'Moving to position! Covering the lane!'" % airman.airman_callsign)


func issue_squad_regroup() -> void:
	if _request_modular_order(RadialCommandWheel.CMD_REGROUP_ON_ME, global_position):
		return
	var hud := _get_tactical_hud()
	var active_airmen := _get_all_active_airmen()
	if active_airmen.is_empty():
		if hud != null:
			hud.show_squad_order_toast("[SQUAD WARNING: NO ACTIVE AIRMEN AVAILABLE]")
		print("Player %d: [SQUAD WARNING: NO ACTIVE AIRMEN AVAILABLE]" % peer_id)
		return

	for airman: SGCAirmanAIScript in active_airmen:
		airman.order_regroup(self)

	var sector_name: String = _get_sector_name_for_pos(global_position)
	_spawn_command_waypoint_fx(global_position, RadialCommandWheel.CMD_REGROUP_ON_ME)
	_play_command_radio_sound()
	if hud != null:
		hud.show_squad_order_toast("[TACTICAL ORDER: SQUAD -> REGROUP ON ME (SECTOR: %s)]" % sector_name)
	print("[RADIO SQUAWK] %s: 'Roger that, regrouping on your six!'" % active_airmen[0].airman_callsign)
	print("Player %d ordered ALL SGC Airmen to REGROUP!" % peer_id)


func _request_modular_order(command: int, point: Vector3, target: Node = null) -> bool:
	var world := MissionWorld.of(self)
	if world == null or (squad_slot_id < 0 and not world.has_method(&"apply_airman_order")):
		return false
	var path := NodePath()
	if is_instance_valid(target) and target.is_inside_tree() and MissionWorld.of(target) == world:
		path = get_path_to(target)
	if multiplayer.is_server():
		server_request_airman_order(command, point, path, order_member_slot)
	elif is_local_authority:
		server_request_airman_order.rpc_id(1, command, point, path, order_member_slot)
	return true


@rpc("any_peer", "call_remote", "reliable")
func server_request_airman_order(command: int, point: Vector3, target_path: NodePath, member_slot: int = -1) -> void:
	if not _valid_combat_sender() or command < 0 or command > (7 if squad_slot_id >= 0 else RadialCommandWheel.CMD_CONTEXT_ORDER):
		return
	var world := MissionWorld.of(self)
	var net := get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if world == null or (squad_slot_id < 0 and not world.has_method(&"apply_airman_order")):
		return
	if net != null and (net.restart_pending or net.is_player_paused_for_transfer(self)):
		return
	var target := get_node_or_null(target_path) if not target_path.is_empty() else null
	var result: Dictionary = _squad().issue_order(self, command, point, member_slot) if squad_slot_id >= 0 else world.apply_airman_order(self, command, point, target)
	if result.is_empty():
		return
	var location: Vector3 = result.get("point", Vector3.INF)
	if controller_peer() == 1:
		_show_airman_order_feedback(command, location, result.message)
	else:
		receive_airman_order_feedback.rpc_id(controller_peer(), command, location, result.message)


@rpc("any_peer", "call_remote", "reliable")
func receive_airman_order_feedback(command: int, point: Vector3, message: String) -> void:
	if multiplayer.get_remote_sender_id() == 1 and is_local_authority:
		_show_airman_order_feedback(command, point, message)


func _show_airman_order_feedback(command: int, point: Vector3, message: String) -> void:
	var hud := _get_tactical_hud()
	if hud != null:
		hud.show_squad_order_toast(message)
	if point.is_finite():
		var marker_style := command if command < RadialCommandWheel.CMD_CONTEXT_ORDER else RadialCommandWheel.CMD_MOVE_TO_COVER
		_spawn_command_waypoint_fx(point, marker_style)
		_play_command_radio_sound()


func _find_nearest_active_airman() -> SGCAirmanAIScript:
	var allies := MissionWorld.find(self, "Allies")
	if allies == null:
		return null
	var best_airman: SGCAirmanAIScript = null
	var min_d: float = 999999.0
	for child in allies.get_children():
		var a := child as SGCAirmanAIScript
		if a != null and a.health_component != null and not a.health_component.is_dead and not a.health_component.is_downed:
			var d := global_position.distance_to(a.global_position)
			if d < min_d:
				min_d = d
				best_airman = a
	return best_airman


func _spawn_command_ping_fx(pos: Vector3, color: Color) -> void:
	if not is_inside_tree():
		return
	var ping := Node3D.new()
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.5
	torus.outer_radius = 0.65
	ring.mesh = torus

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	ring.material_override = mat

	ping.add_child(ring)
	ring.position.y = 0.05
	ring.scale = Vector3(0.2, 0.2, 0.2)
	get_tree().root.add_child(ping)
	ping.global_position = pos

	var tween := ping.create_tween()
	tween.tween_property(ring, "scale", Vector3(1.5, 1.0, 1.5), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.75)
	tween.tween_callback(ping.queue_free)


func deploy_shield() -> void:
	_use_field_kit(FieldKitAction.SHIELD)


func validate_shield_placement() -> Dictionary:
	var forward: Vector3 = -global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	else:
		forward = forward.normalized()
	var right: Vector3 = Vector3(-forward.z, 0.0, forward.x)
	var spawn_pos: Vector3 = global_position + forward * 1.3
	spawn_pos.y = global_position.y
	var world := MissionWorld.of(self)
	var level_node := world.get_node_or_null("Level") as LevelAssembly if world != null else null
	var space := get_world_3d().direct_space_state if is_inside_tree() and get_world_3d() != null else null
	if space != null:
		var chest_origin: Vector3 = global_position + Vector3(0.0, 0.55, 0.0)
		var forward_query := PhysicsRayQueryParameters3D.create(chest_origin, chest_origin + forward * 1.35, 1 | 128, [get_rid()])
		var forward_hit := space.intersect_ray(forward_query)
		if not forward_hit.is_empty():
			var hit_dist: float = chest_origin.distance_to(forward_hit["position"] as Vector3)
			if hit_dist < 0.80:
				return {"valid": false, "position": spawn_pos, "reason": "NO CLEARANCE FOR BALLISTIC SHIELD"}
			spawn_pos = global_position + forward * maxf(0.68, hit_dist - 0.25)
			spawn_pos.y = global_position.y
		var center_probe: Vector3 = spawn_pos + Vector3(0.0, 0.55, 0.0)
		var left_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(center_probe, center_probe - right * 0.95, 1 | 128, [get_rid()]))
		var right_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(center_probe, center_probe + right * 0.95, 1 | 128, [get_rid()]))
		if not left_hit.is_empty() and not right_hit.is_empty():
			var span: float = (left_hit["position"] as Vector3).distance_to(right_hit["position"] as Vector3)
			if span < 1.2:
				return {"valid": false, "position": spawn_pos, "reason": "NO CLEARANCE FOR BALLISTIC SHIELD"}
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(spawn_pos + Vector3(0.0, 1.0, 0.0), spawn_pos + Vector3(0.0, -1.6, 0.0), 1, [get_rid()]))
		if floor_hit.is_empty():
			if level_node != null:
				return {"valid": false, "position": spawn_pos, "reason": "SOLID FLOOR REQUIRED FOR SHIELD"}
		else:
			var floor_y: float = (floor_hit["position"] as Vector3).y
			if absf(floor_y - global_position.y) > 0.08:
				spawn_pos.y = floor_y
	if level_node != null and level_node.ready_for_navigation:
		var nav_pt: Vector3 = NavigationServer3D.map_get_closest_point(level_node.navigation_map, spawn_pos)
		var flat_nav_err: float = Vector2(nav_pt.x - spawn_pos.x, nav_pt.z - spawn_pos.z).length()
		if flat_nav_err > 1.25 or absf(nav_pt.y - spawn_pos.y) > 0.75:
			return {"valid": false, "position": spawn_pos, "reason": "DEPLOY SHIELD ON WALKABLE FLOOR"}
	for existing: Node in MissionWorld.in_group(self, &"deployable_shield"):
		if existing is StaticBody3D and (existing as StaticBody3D).collision_layer != 0 and (existing as Node3D).global_position.distance_to(spawn_pos) < 0.8:
			return {"valid": false, "position": spawn_pos, "reason": "SHIELD ALREADY DEPLOYED HERE"}
	return {"valid": true, "position": spawn_pos, "reason": ""}


func _spawn_shield() -> void:
	if not has_squad_item("shield"):
		return
	if deployable_shields_count <= 0:
		_ammo_share_feedback("NO BALLISTIC SHIELDS REMAINING")
		print("Player %d: No Deployable Ballistic Shields remaining!" % peer_id)
		return
	var placement: Dictionary = validate_shield_placement()
	if not bool(placement.get("valid", false)):
		_ammo_share_feedback(str(placement.get("reason", "CANNOT DEPLOY SHIELD HERE")))
		return
	deployable_shields_count -= 1

	var parent := _field_kit_parent()
	var shield := (load(DEPLOYABLE_SHIELD_PATH) as PackedScene).instantiate() as DeployableShieldScript
	var spawn_pos: Vector3 = placement.get("position", global_position - global_transform.basis.z * 1.3)
	shield.position = MissionWorld.local(parent, spawn_pos)
	shield.rotation.y = rotation.y

	parent.add_child(shield, true)

	print("Player %d deployed Ballistic Shield at %s (Remaining: %d)" % [peer_id, str(spawn_pos), deployable_shields_count])


func throw_smoke_grenade() -> void:
	_use_field_kit(FieldKitAction.SMOKE)


func _spawn_smoke_grenade() -> void:
	if not has_squad_item("smoke"):
		return
	if smoke_grenades_count <= 0:
		print("Player %d: No M18 Smoke Grenades remaining!" % peer_id)
		return
	smoke_grenades_count -= 1

	var parent := _field_kit_parent()
	var grenade := (load(SMOKE_GRENADE_PATH) as PackedScene).instantiate() as SmokeGrenadeScript
	var spawn_pos := global_position + Vector3(0, 1.4, 0) - global_transform.basis.z * 0.8
	grenade.position = MissionWorld.local(parent, spawn_pos)
	var throw_vel := (-global_transform.basis.z * 12.0) + Vector3(0, 3.5, 0)
	grenade.linear_velocity = throw_vel

	parent.add_child(grenade, true)

	print("Player %d threw M18 Smoke Grenade! (Remaining: %d)" % [peer_id, smoke_grenades_count])


func try_throw_knife() -> bool:
	if not _can_use_weapon(1) or health_component.is_downed or is_dragging_body or is_instance_valid(mounted_turret):
		return false
	if knife_throw_cooldown > 0.0 or throwing_knives_count <= 0:
		return false
	knife_throw_cooldown = KNIFE_THROW_COOLDOWN_S
	_use_field_kit(FieldKitAction.THROW_KNIFE)
	return true


func _spawn_thrown_knife() -> void:
	if not has_squad_item("knife"):
		return
	if throwing_knives_count <= 0:
		return
	throwing_knives_count -= 1
	var parent := _field_kit_parent()
	var knife := (load(THROWN_KNIFE_PATH) as PackedScene).instantiate() as ThrownKnifeScript
	var spawn_pos := global_position + Vector3(0.0, 1.35, 0.0) - global_transform.basis.z * 0.75
	var dir := -global_transform.basis.z
	if current_aim_target != Vector3.ZERO:
		var aim_vec := (current_aim_target + Vector3(0.0, 1.1, 0.0)) - spawn_pos
		if aim_vec.length_squared() > 0.25:
			dir = aim_vec.normalized()
	knife.position = MissionWorld.local(parent, spawn_pos)
	parent.add_child(knife, true)
	knife.launch(dir, self)
	_send_field_kit_inventory()
	print("Player %d threw Combat Knife! (Remaining: %d)" % [peer_id, throwing_knives_count])


func _on_downed() -> void:
	close_squad_command_wheel()
	stop_dragging_body()
	if mounted_turret != null:
		mounted_turret.dismount()
		mounted_turret = null
	if body_mesh != null:
		body_mesh.scale.y = 0.45
		body_mesh.position.y = 0.25
	switch_slot(2)
	player_downed.emit(peer_id)
	print("Player %d is DOWNED! Bleeding out..." % peer_id)


func _on_revived() -> void:
	if body_mesh != null:
		body_mesh.scale.y = 1.0
		body_mesh.position.y = 0.9
	switch_slot(1)
	player_revived.emit(peer_id)
	print("Player %d REVIVED back into the fight!" % peer_id)


func _on_damage_taken(amount: float, _source: Node, _type: String) -> void:
	if is_local_authority:
		add_screen_shake(clampf(amount * 0.015, 0.15, 0.6))


func _on_died() -> void:
	close_squad_command_wheel()
	stop_dragging_body()
	_restore_all_occluded_nodes()
	_restore_visual_materials()
	is_aiming_down_sights = false
	_update_mouse_mode()
	player_died.emit(peer_id)
	print("Player %d has fallen in combat." % peer_id)


func _on_stunned(duration: float) -> void:
	close_squad_command_wheel()
	stop_dragging_body()
	print("Player %d stunned by Zat'nik'tel for %.1f seconds." % [peer_id, duration])


func _on_recovered_from_stun() -> void:
	print("Player %d recovered from stun." % peer_id)


func _on_vaporized() -> void:
	close_squad_command_wheel()
	print("Player %d disintegrated by Zat'nik'tel!" % peer_id)
	stop_dragging_body()
	_restore_all_occluded_nodes()
	_restore_visual_materials()
	is_aiming_down_sights = false
	_update_mouse_mode()
	player_died.emit(peer_id)
	var flash := OmniLight3D.new()
	flash.light_color = Color(0.2, 0.6, 1.0)
	flash.light_energy = 8.0
	flash.omni_range = 6.0
	get_tree().root.add_child(flash)
	flash.global_position = global_position + Vector3(0, 0.5, 0)

	var tween := create_tween()
	if squad_rig != null and squad_rig.skin_visual != null:
		squad_rig.vaporize(tween)
	elif body_mesh != null:
		tween.tween_property(body_mesh, "scale", Vector3(0.01, 0.01, 0.01), 0.25)
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		tween.tween_callback(queue_free)
	var flash_tween := flash.create_tween()
	flash_tween.tween_property(flash, "light_energy", 0.0, 0.25)
	flash_tween.tween_callback(flash.queue_free)


func apply_transport_arrival(destination: Vector3) -> void:
	global_position = destination
	velocity = Vector3.ZERO
	_reset_camera_follow()
	reset_physics_interpolation()


func show_ring_transport_scan(point: Vector3, sending: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	# A reliable effect event can precede the observer's movement relay.
	var deadline := Time.get_ticks_msec() + 450
	while not sending and global_position.distance_squared_to(point) > 3.0:
		if Time.get_ticks_msec() > deadline:
			return
		await get_tree().process_frame
		if not is_inside_tree():
			return
	if _ring_scan_tween != null:
		_ring_scan_tween.kill()
	_restore_ring_scan()
	var material := ShaderMaterial.new()
	material.shader = RingScan
	material.set_shader_parameter(&"floor_level", point.y)
	for branch: Node in [visuals, weapon_holder]:
		if branch == null:
			continue
		for part: GeometryInstance3D in branch.find_children("*", "GeometryInstance3D", true, false):
			if part.is_visible_in_tree():
				_ring_scan_parts[part] = [part.material_overlay, part.transparency]
				part.material_overlay = material
	var update_scan := func(progress: float) -> void:
		var height := lerpf(-0.12, 1.95, progress if sending else 1.0 - progress)
		material.set_shader_parameter(&"frontier", height)
		var fade := smoothstep(0.20, 1.0, progress) if sending else 1.0 - smoothstep(0.03, 0.93, progress)
		for part: GeometryInstance3D in _ring_scan_parts:
			if is_instance_valid(part):
				part.transparency = maxf(_ring_scan_parts[part][1], 0.91 * fade)
	update_scan.call(0.0)
	_ring_scan_tween = create_tween()
	_ring_scan_tween.tween_method(update_scan, 0.0, 1.0, 0.22 if sending else 0.46)
	if sending:
		_ring_scan_tween.tween_interval(0.10)
	_ring_scan_tween.tween_callback(_restore_ring_scan)


func _restore_ring_scan() -> void:
	for part: GeometryInstance3D in _ring_scan_parts:
		if is_instance_valid(part):
			var original: Array = _ring_scan_parts[part]
			part.material_overlay = original[0]
			part.transparency = original[1]
	_ring_scan_parts.clear()


func _try_interact() -> void:
	# 0. If currently dragging a body, dropping it takes precedence
	if is_dragging_body:
		stop_dragging_body()
		return

	# 1. If currently mounted on a .50 cal turret, dismount
	if mounted_turret != null:
		mounted_turret.dismount()
		return

	# 1b. Stealth takedown from behind on an unalerted Jaffa within reach
	if try_stealth_takedown():
		return

	# 1c. Cancel any active dialing or Iris code sequence owned by this operative before probing neighbors
	var active_dhd := _find_world_dialer()
	if active_dhd != null and active_dhd.active_dialer == self and active_dhd.current_phase in [DHDDialer.DialPhase.CHEVRONS, DHDDialer.DialPhase.GDO_AUTH]:
		active_dhd.cancel_dialing()
		return
	var active_iris := _find_active_iris_console()
	if active_iris != null:
		active_iris.cancel_iris_auth()
		return

	# 2. Check for nearby DeployableTurret to mount
	var nearest_turret: DeployableTurret = null
	var min_turret_dist := DeployableTurret.MOUNT_REACH
	for node in MissionWorld.of(self).find_children("", "DeployableTurret", true, false):
		var t := node as DeployableTurret
		if t != null and t.mounted_player == null:
			var d := global_position.distance_to(t.global_position)
			if d < min_turret_dist:
				min_turret_dist = d
				nearest_turret = t

	if nearest_turret != null:
		nearest_turret.request_mount(self)
		return

	# Aim at a specific control before using the proximity fallback.
	var aimed := aimed_interactable()
	if aimed != null:
		aimed.interact(self)
		return

	# 3. Check for nearby interactable stations (Armory, Defense Terminal, Security Console, etc.)
	var nearest_interactable: Node = null
	var min_interact_dist: float = 3.2
	for node in MissionWorld.in_group(self, &"interactable"):
		if is_instance_valid(node) and node is Node3D:
			var d := global_position.distance_to((node as Node3D).global_position)
			if d < min_interact_dist:
				min_interact_dist = d
				nearest_interactable = node

	if nearest_interactable != null and nearest_interactable.has_method("interact"):
		nearest_interactable.interact(self)
		return

	# 4. Check for SGC Blast Door console (any console in complex)
	for console_node in MissionWorld.in_group(self, &"blast_door_console"):
		var c := console_node as Node3D
		if c != null and global_position.distance_to(c.global_position) <= 3.0:
			if c.has_method("interact"):
				c.interact(self)
			else:
				var gateroom := MissionWorld.find(self, "GateRoom")
				if gateroom != null and gateroom.has_method("toggle_blast_doors"):
					gateroom.toggle_blast_doors()
			return

	# 5. Check for Lab Data Patch Drive (Research Lab)
	var patch_drive := MissionWorld.find(self, "LabDataPatchDrive") as LabDataPatchDriveScript
	if patch_drive != null and not patch_drive.is_retrieved and global_position.distance_to(patch_drive.global_position) <= 3.2:
		patch_drive.pickup_patch(self)
		is_carrying_patch_rom = true
		return

	# 6. Check for Iris Servo Housing (Gate Room ramp)
	var iris_servo := MissionWorld.find(self, "IrisServoHousing") as IrisServoHousingScript
	if iris_servo != null and not iris_servo.is_repaired and global_position.distance_to(iris_servo.global_position) <= 3.2:
		if not iris_servo.is_repairing:
			iris_servo.start_repair(self)
		else:
			iris_servo.cancel_repair()
		return

	# 6b & 7. Choose the closest reachable console between SGC Iris Console and Dialing/DHD Console
	var iris_console: Node3D = null
	var iris_dist: float = 3.51
	for node: Node in MissionWorld.in_group(self, &"sgc_iris_console"):
		var candidate := node as Node3D
		if candidate != null:
			var dist: float = global_position.distance_to(candidate.global_position)
			if dist < iris_dist:
				iris_dist = dist
				iris_console = candidate

	var dialer: DHDDialer = _find_world_dialer()
	var dialer_dist: float = global_position.distance_to(dialer.global_position) if dialer != null else INF
	var dialer_ready: bool = dialer != null and dialer_dist <= 3.5

	if iris_console != null and (not dialer_ready or iris_dist < dialer_dist):
		if iris_console.has_method(&"interact") and bool(iris_console.call(&"interact", self)):
			return

	if dialer_ready:
		var interact_world := MissionWorld.of(self)
		if interact_world != null and interact_world.is_in_group(MissionWorld.GROUP):
			interact_world.set(&"dialing_console", dialer)
		var sgc := dialer as SGCDialingConsoleScript
		if sgc != null and is_carrying_patch_rom and sgc.is_buffer_corrupted:
			if not sgc.is_uploading_patch:
				sgc.start_patch_upload(self)
			else:
				sgc.cancel_patch_upload()
			return

		if dialer.current_phase == DHDDialer.DialPhase.INACTIVE:
			dialer.start_dialing(self)
		elif dialer.current_phase == DHDDialer.DialPhase.COMPLETE:
			var world: Node = MissionWorld.of(self)
			if world != null and world.get("session") != null and sgc != null:
				sgc.request_or_confirm_abort_mission(self)
				return
			dialer.start_dialing(self)
		else:
			dialer.cancel_dialing()
		return

	# 8. Check for nearby downed ally/squadmate or dead enemy corpse to drag
	var drag_target := _find_nearby_drag_target()
	if drag_target != null:
		start_dragging_body(drag_target)
		return


func _find_world_dialer(cached_world: Node = null) -> DHDDialer:
	if cached_world != null:
		var cached := cached_world.get(&"dialing_console") as DHDDialer
		if cached != null:
			return cached
	var dialer := MissionWorld.find(self, "SGCDialingConsole") as DHDDialer
	if dialer == null:
		dialer = MissionWorld.find(self, "DHDConsole") as DHDDialer
	if dialer == null:
		dialer = MissionWorld.find(self, "DHD") as DHDDialer
	return dialer


func _find_active_iris_console() -> SGCIrisConsoleScript:
	for node: Node in MissionWorld.in_group(self, &"sgc_iris_console"):
		var candidate := node as SGCIrisConsoleScript
		if candidate != null and candidate.active_operator == self:
			return candidate
	return null


func set_cctv_camera(cam_pos: Vector3, cam_target: Vector3, cam_fov: float) -> void:
	is_in_cctv_mode = true
	_restore_all_occluded_nodes()
	if camera_rig != null:
		camera_rig.global_position = cam_pos
		camera_rig.rotation = Vector3.ZERO
	if camera != null:
		camera.position = Vector3.ZERO
		camera.look_at(cam_target, Vector3.UP)
		camera.fov = cam_fov


func clear_cctv_camera() -> void:
	is_in_cctv_mode = false
	is_aiming_down_sights = false
	ads_blend = 0.0
	current_iso_pan_yaw = 0.0
	_restore_visual_materials()
	_update_mouse_mode()
	_reset_camera_follow()


func _bindings() -> Node:
	return get_node("/root/KeybindingManager")


## Sharing uses active reserves only, so normal weapon snapshots and travel capture suffice.
func _field_action_available() -> bool:
	if not is_inside_tree() or is_queued_for_deletion() or health_component == null:
		return false
	if health_component.is_dead or health_component.is_downed or health_component.is_stunned or health_component.frozen:
		return false
	var world := MissionWorld.of(self) as GateRoom
	if world == null or world.mission_result >= 0:
		return false
	if world.session != null and (world.session.result >= 0 or world.session._traveling.has(peer_id)):
		return false
	var net := get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	return net == null or (not net.restart_pending and not net.is_player_paused_for_transfer(self))


func _ammo_share_available() -> bool:
	return _field_action_available()


func _aid_target_label(target: Node3D) -> String:
	if target == self:
		return "SELF"
	var callsign: Variant = target.get(&"player_callsign")
	if callsign != null and not str(callsign).is_empty():
		return str(callsign)
	var airman_name: Variant = target.get(&"airman_callsign")
	if airman_name != null and not str(airman_name).is_empty():
		return str(airman_name)
	return str(target.name)


func aimed_aid_recipient() -> CharacterBody3D:
	if camera == null or not is_inside_tree():
		return null
	var from := camera.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from - camera.global_basis.z * 80.0, 1 | 2 | 128, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var target := hit.get("collider") as CharacterBody3D
	if target == null or target == self:
		return null
	var same_team: bool = target.get_parent() == get_parent() or target is SGCAirmanAIScript
	if not same_team or MissionWorld.of(target) != MissionWorld.of(self):
		return null
	return target if global_position.distance_to(target.global_position) <= MEDKIT_REACH + 1.0 else null


func field_aid_offer(target: Node3D) -> Dictionary:
	if not is_field_medic():
		return {"heal": 0.0, "reason": "FIELD MEDKIT REQUIRES TECH SPECIALIST", "target_name": ""}
	if not _field_action_available():
		return {"heal": 0.0, "reason": "FIELD AID UNAVAILABLE", "target_name": ""}
	if medkit_charges <= 0:
		return {"heal": 0.0, "reason": "NO MEDKITS REMAINING", "target_name": ""}
	var recipient: Node3D = target if target != null else self
	var is_squad_member: bool = recipient == self or (
		recipient is CharacterBody3D
		and (recipient.get_parent() == get_parent() or recipient is SGCAirmanAIScript)
		and MissionWorld.of(recipient) == MissionWorld.of(self)
	)
	if not is_squad_member:
		return {"heal": 0.0, "reason": "TEAMMATE UNAVAILABLE", "target_name": ""}
	var label: String = _aid_target_label(recipient)
	var target_health := recipient.get_node_or_null("HealthComponent") as HealthComponent
	if target_health == null or target_health.is_dead or target_health.frozen:
		return {"heal": 0.0, "reason": "TEAMMATE UNAVAILABLE", "target_name": label}
	if target_health.is_downed:
		return {"heal": 0.0, "reason": "USE [%s] TO REVIVE" % _bindings().binding_text("interact"), "target_name": label}
	if target_health.is_stunned:
		return {"heal": 0.0, "reason": "TEAMMATE UNAVAILABLE", "target_name": label}
	if recipient != self:
		if global_position.distance_to(recipient.global_position) > MEDKIT_REACH:
			return {"heal": 0.0, "reason": "MOVE CLOSER (3 m)", "target_name": label}
		var exclude_rids: Array[RID] = [get_rid()]
		if recipient is CollisionObject3D:
			exclude_rids.append((recipient as CollisionObject3D).get_rid())
		var los_query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP, recipient.global_position + Vector3.UP, 1 | 128, exclude_rids)
		if not get_world_3d().direct_space_state.intersect_ray(los_query).is_empty():
			return {"heal": 0.0, "reason": "PATH BLOCKED", "target_name": label}
		if recipient.has_method(&"_field_action_available") and not bool(recipient.call(&"_field_action_available")):
			return {"heal": 0.0, "reason": "TEAMMATE UNAVAILABLE", "target_name": label}
	var missing: float = maxf(0.0, target_health.max_health - target_health.current_health)
	if missing <= 0.05:
		return {"heal": 0.0, "reason": "HEALTH ALREADY FULL" if recipient == self else "TEAMMATE AT FULL HEALTH", "target_name": label}
	return {"heal": minf(MEDKIT_HEAL_AMOUNT, missing), "reason": "", "target_name": label}


func field_aid_prompt() -> String:
	if not is_field_medic() or not is_window_focused or _is_ui_modal_open() or is_command_wheel_open or is_in_cctv_mode or not _field_action_available():
		return ""
	var target := aimed_aid_recipient()
	if target == null:
		return ""
	var offer := field_aid_offer(target)
	if float(offer.heal) > 0.0:
		return "[%s] FIELD AID +%d HP TO %s (%d LEFT)" % [_bindings().binding_text("gadget"), int(round(float(offer.heal))), str(offer.target_name), medkit_charges]
	var target_health := target.get_node_or_null("HealthComponent") as HealthComponent
	if target_health != null and (target_health.is_downed or target_health.current_health < target_health.max_health - 0.05):
		return "%s — %s" % [str(offer.target_name), str(offer.reason)]
	return ""


func request_field_aid(target: Node3D = null) -> void:
	if not is_local_authority or is_command_wheel_open or is_in_cctv_mode or not is_window_focused or _is_ui_modal_open() or not _field_action_available() or not is_field_medic():
		return
	var recipient: Node3D = target if target != null else self
	var target_path: NodePath = NodePath() if recipient == self else get_parent().get_path_to(recipient)
	var inc: Variant = recipient.get(&"ammo_share_incarnation")
	var target_incarnation: String = str(inc) if inc != null else ""
	_field_aid_sequence += 1
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		server_request_field_aid(_field_aid_sequence, ammo_share_incarnation, target_path, target_incarnation)
	else:
		server_request_field_aid.rpc_id(1, _field_aid_sequence, ammo_share_incarnation, target_path, target_incarnation)


@rpc("any_peer", "call_remote", "reliable")
func server_request_field_aid(sequence: int, incarnation: String, target_path: NodePath, target_incarnation: String) -> void:
	if multiplayer.has_multiplayer_peer():
		if not _valid_combat_sender():
			return
	elif MissionWorld.combat_ended(self):
		return
	if incarnation != ammo_share_incarnation or sequence <= _last_field_aid_sequence or not is_field_medic() or not has_squad_item("medkit"):
		return
	_last_field_aid_sequence = sequence
	if Time.get_ticks_msec() < _next_field_aid_ms:
		return
	var recipient: Node3D = self if target_path.is_empty() else get_parent().get_node_or_null(target_path) as Node3D
	if recipient == null:
		return
	if recipient != self and recipient.get_parent() == get_parent():
		if str(recipient.get(&"ammo_share_incarnation")) != target_incarnation:
			return
	var offer := field_aid_offer(recipient)
	var heal_amount: float = float(offer.heal)
	if heal_amount <= 0.0:
		_ammo_share_feedback(str(offer.reason))
		_send_field_kit_inventory()
		return
	var target_health := recipient.get_node_or_null("HealthComponent") as HealthComponent
	if target_health == null:
		return
	medkit_charges -= 1
	_next_field_aid_ms = Time.get_ticks_msec() + MEDKIT_COOLDOWN_MS
	target_health.heal(heal_amount)
	_send_field_kit_inventory()
	if recipient == self:
		_ammo_share_feedback("FIELD AID APPLIED (+%d HP, %d LEFT)" % [int(round(heal_amount)), medkit_charges])
	else:
		_ammo_share_feedback("TREATED %s (+%d HP, %d LEFT)" % [str(offer.target_name), int(round(heal_amount)), medkit_charges])
		if recipient.has_method(&"_ammo_share_feedback"):
			recipient.call(&"_ammo_share_feedback", "FIELD AID +%d HP FROM %s" % [int(round(heal_amount)), player_callsign])


func ammo_share_offer(target: PlayerController3D) -> Dictionary:
	var unavailable := {"amount": 0, "reason": "TEAMMATE UNAVAILABLE"}
	if target == null or target == self or not _ammo_share_available() or not target._ammo_share_available():
		return unavailable
	if get_parent() != target.get_parent() or MissionWorld.of(self) != MissionWorld.of(target):
		return unavailable
	if global_position.distance_to(target.global_position) > AMMO_SHARE_REACH:
		return {"amount": 0, "reason": "MOVE CLOSER (3 m)"}
	# Layer 128 contains SGC ceiling/shaft caps, which also block a handoff.
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP, target.global_position + Vector3.UP, 1 | 128, [get_rid(), target.get_rid()])
	if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		return {"amount": 0, "reason": "PATH BLOCKED"}
	var donor := current_weapon
	var receiver := target.current_weapon
	if donor == null or receiver == null or donor.uses_heat or receiver.uses_heat or donor.ammo_type.is_empty() or receiver.ammo_type.is_empty():
		return {"amount": 0, "reason": "ENERGY WEAPONS CANNOT SHARE"}
	if donor.ammo_type != receiver.ammo_type:
		return {"amount": 0, "reason": "INCOMPATIBLE AMMUNITION"}
	if donor.is_reloading or receiver.is_reloading:
		return {"amount": 0, "reason": "WAIT FOR RELOAD"}
	if donor.reserve_ammo <= 0:
		return {"amount": 0, "reason": "NO RESERVE AMMUNITION"}
	var capacity := maxi(0, receiver.reserve_capacity - receiver.reserve_ammo)
	if capacity == 0:
		return {"amount": 0, "reason": "TEAMMATE RESERVE FULL"}
	return {"amount": mini(donor.reserve_ammo, mini(receiver.mag_capacity, capacity)), "reason": "", "type": donor.ammo_type}


func aimed_ammo_recipient() -> PlayerController3D:
	if camera == null:
		return null
	var from := camera.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from - camera.global_basis.z * 80.0, 1 | 2 | 128, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var target := hit.get("collider") as PlayerController3D
	return target if target != null and global_position.distance_to(target.global_position) <= AMMO_SHARE_REACH + 1.0 else null


func ammo_share_prompt() -> String:
	if not is_window_focused or _is_ui_modal_open() or is_command_wheel_open or is_in_cctv_mode or not _ammo_share_available():
		return ""
	var target := aimed_ammo_recipient()
	if target == null:
		return ""
	var offer := ammo_share_offer(target)
	if int(offer.amount) == 0:
		return "%s — %s" % [target.player_callsign, offer.reason]
	return "[%s] GIVE %d × %s mm TO %s" % [_bindings().binding_text("share_ammo"), int(offer.amount), offer.type, target.player_callsign]


func request_ammo_share(target: PlayerController3D) -> void:
	if not is_local_authority or target == null or is_command_wheel_open or is_in_cctv_mode or not is_window_focused or _is_ui_modal_open() or not _ammo_share_available():
		return
	if current_weapon == null or target.current_weapon == null:
		return
	_ammo_share_sequence += 1
	if multiplayer.is_server():
		server_request_ammo_share(_ammo_share_sequence, ammo_share_incarnation, str(target.name), target.ammo_share_incarnation, current_weapon.weapon_id, target.current_weapon.weapon_id)
	else:
		server_request_ammo_share.rpc_id(1, _ammo_share_sequence, ammo_share_incarnation, str(target.name), target.ammo_share_incarnation, current_weapon.weapon_id, target.current_weapon.weapon_id)


@rpc("any_peer", "call_remote", "reliable")
func server_request_ammo_share(sequence: int, incarnation: String, recipient: String, recipient_incarnation: String, donor_weapon: String, receiver_weapon: String) -> void:
	if not _valid_combat_sender() or incarnation != ammo_share_incarnation or sequence <= _last_ammo_share_sequence:
		return
	_last_ammo_share_sequence = sequence
	if Time.get_ticks_msec() < _next_ammo_share_ms or not recipient.is_valid_int():
		return
	var target := get_parent().get_node_or_null(NodePath(recipient)) as PlayerController3D
	if target == null or target.ammo_share_incarnation != recipient_incarnation or current_weapon == null or target.current_weapon == null:
		return
	if current_weapon.weapon_id != donor_weapon or target.current_weapon.weapon_id != receiver_weapon:
		return
	var offer := ammo_share_offer(target)
	var amount: int = int(offer.amount)
	if amount <= 0:
		_ammo_share_feedback(str(offer.reason))
		return
	# No signals, RPCs or awaits between the two writes: observers always see a conserved total.
	current_weapon.reserve_ammo -= amount
	target.current_weapon.reserve_ammo += amount
	_next_ammo_share_ms = Time.get_ticks_msec() + AMMO_SHARE_COOLDOWN_MS
	current_weapon.ammo_changed.emit(current_weapon.current_ammo, current_weapon.reserve_ammo)
	target.current_weapon.ammo_changed.emit(target.current_weapon.current_ammo, target.current_weapon.reserve_ammo)
	_broadcast_weapon_state()
	target._broadcast_weapon_state()
	_ammo_share_feedback("GAVE %d × %s mm TO %s" % [amount, offer.type, target.player_callsign])
	target._ammo_share_feedback("RECEIVED %d × %s mm FROM %s" % [amount, offer.type, player_callsign])


func _ammo_share_feedback(message: String) -> void:
	if is_local_authority:
		_show_ammo_share_feedback(message)
	elif multiplayer.has_multiplayer_peer() and controller_peer() in multiplayer.get_peers():
		sync_ammo_share_feedback.rpc_id(controller_peer(), message)


@rpc("any_peer", "call_remote", "reliable")
func sync_ammo_share_feedback(message: String) -> void:
	if multiplayer.get_remote_sender_id() == 1 and is_local_authority:
		_show_ammo_share_feedback(message)


func _show_ammo_share_feedback(message: String) -> void:
	var hud := _get_tactical_hud()
	if hud != null:
		hud.show_squad_order_toast(message)


# Combat requests carry intent only. The server chooses weapon statistics, spread, ray hits and damage.
func _valid_combat_sender() -> bool:
	return multiplayer.is_server() and not MissionWorld.combat_ended(self) and _combat_peer_allowed(multiplayer.get_remote_sender_id())


func _combat_peer_allowed(sender: int) -> bool:
	return sender == 0 or (sender == controller_peer() and sender in multiplayer.get_peers())


func _can_use_weapon(slot: int) -> bool:
	return has_squad_item(primary_weapon_id if slot == 1 else secondary_weapon_id) and health_component != null and not health_component.is_dead and not health_component.is_stunned and (not health_component.is_downed or slot == 2)


func request_weapon_fire() -> bool:
	if current_weapon == null or not is_local_authority or not _can_use_weapon(active_slot):
		return false
	if not current_weapon.consume_shot():
		return false
	var origin: Vector3 = current_weapon.muzzle_point.global_position
	var direction: Vector3 = (current_aim_target - origin).normalized() if current_aim_target != Vector3.ZERO else -global_transform.basis.z
	_shot_request_id += 1
	server_request_fire.rpc_id(1, _shot_request_id, active_slot, current_weapon.weapon_id, origin, direction, is_aiming_down_sights)
	if current_weapon.audio_player != null:
		current_weapon.audio_player.play()
	_render_shot_fx(origin, origin + direction * current_weapon.max_range_m, current_weapon.is_plasma, current_weapon.is_zat)
	return true


@rpc("any_peer", "call_remote", "reliable")
func server_request_fire(sequence: int, slot: int, weapon_id: String, origin: Vector3, direction: Vector3, aiming: bool) -> void:
	if not _valid_combat_sender() or sequence <= _last_shot_request or slot not in [1, 2] or not _can_use_weapon(slot):
		return
	_last_shot_request = sequence
	# These IDs are chosen by the server class profile or an authenticated armory interaction.
	var allowed: String = primary_weapon_id if slot == 1 else secondary_weapon_id
	if weapon_id != allowed or not origin.is_finite() or not direction.is_finite() or absf(direction.length() - 1.0) > 0.02:
		return
	_equip_slot_local(slot)
	var muzzle: Vector3 = current_weapon.muzzle_point.global_position
	if origin.distance_to(muzzle) > 1.5 or absf(direction.y) > 0.9:
		return
	var flat := Vector3(direction.x, 0, direction.z).normalized()
	if flat.dot(-global_transform.basis.z) < -0.1:
		return
	is_aiming_down_sights = aiming
	var spread: float = SPREAD_MULT_CROUCH_ADS if aiming and is_crouching else (0.35 if aiming else (0.40 if is_crouching else (1.8 if velocity.length() > 2.0 else 1.0)))
	current_weapon.try_fire(spread, direction)
	_broadcast_weapon_state()


@rpc("any_peer", "call_remote", "reliable")
func server_request_slot(slot: int) -> void:
	if not _valid_combat_sender() or slot not in [1, 2] or not _can_use_weapon(slot):
		return
	_equip_slot_local(slot)
	_broadcast_weapon_state()


func request_weapon_reload() -> void:
	server_request_reload.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func server_request_reload() -> void:
	if _valid_combat_sender() and current_weapon != null and _can_use_weapon(active_slot):
		current_weapon.reload()
		_broadcast_weapon_state()


@rpc("any_peer", "call_remote", "reliable")
func request_weapon_snapshot() -> void:
	if not is_inside_tree() or multiplayer == null or not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender in multiplayer.get_peers():
		var net: Node = get_node_or_null("/root/NetworkManager")
		if net != null and net.is_in_active_session() and multiplayer == net.multiplayer:
			if not (net.get("mission_ready_peers") as Dictionary).has(sender):
				return
		_broadcast_weapon_state(sender)
		if sender == controller_peer():
			_send_field_kit_inventory()


func _broadcast_weapon_state(peer: int = 0) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server() or current_weapon == null:
		return
	var weapon: WeaponBase = current_weapon
	if peer > 0:
		sync_weapon_state.rpc_id(peer, active_slot, weapon.weapon_id, weapon.current_ammo, weapon.reserve_ammo, weapon.current_heat, weapon.is_overheated, weapon.is_reloading)
	else:
		SGCNetworkManager.mission_rpc(self, &"sync_weapon_state", [active_slot, weapon.weapon_id, weapon.current_ammo, weapon.reserve_ammo, weapon.current_heat, weapon.is_overheated, weapon.is_reloading], health_component)


@rpc("any_peer", "call_remote", "reliable")
func sync_weapon_state(slot: int, weapon_id: String, ammo: int, reserve: int, heat: float, overheated: bool, reloading: bool) -> void:
	if multiplayer.get_remote_sender_id() != 1 or slot not in [1, 2]:
		return
	if squad_slot_id >= 0:
		if not SquadCatalog.lock_reason(squad_member_id, weapon_id, EquipmentDefinition.Slot.PRIMARY if slot == 1 else EquipmentDefinition.Slot.SIDEARM).is_empty(): return
		if slot == 1: squad_loadout.primary = weapon_id
		else: squad_loadout.secondary = weapon_id
	if slot == 1: primary_weapon_id = weapon_id
	else: secondary_weapon_id = weapon_id
	_applying_weapon_state = true
	_equip_slot_local(slot)
	_applying_weapon_state = false
	if current_weapon == null or current_weapon.weapon_id != weapon_id:
		return
	var was_reloading: bool = current_weapon.is_reloading
	current_weapon.current_ammo = ammo
	current_weapon.reserve_ammo = reserve
	current_weapon.current_heat = heat
	current_weapon.is_overheated = overheated
	current_weapon.is_reloading = reloading
	if not was_reloading and reloading:
		current_weapon.play_reload_sfx()
	weapon_ammo_changed.emit(ammo, reserve)
	current_weapon.heat_changed.emit(heat, overheated)


func notify_combat_hit(hit_kind: int) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	if is_local_authority:
		combat_hit_confirmed.emit(hit_kind)
		return
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server() and controller_peer() > 1:
		var net: Node = get_node_or_null("/root/NetworkManager")
		if net != null and bool(net.call(&"is_in_active_session")) and multiplayer == net.multiplayer:
			if not bool(net.call(&"is_peer_transport_connected", controller_peer())):
				return
			if health_component != null and not health_component.replica_peers.has(controller_peer()):
				return
		sync_combat_hit.rpc_id(controller_peer(), hit_kind)


@rpc("any_peer", "call_remote", "reliable")
func sync_combat_hit(hit_kind: int) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not is_local_authority:
		return
	combat_hit_confirmed.emit(hit_kind)


func _send_revive_hold(target: Node) -> void:
	if not multiplayer.has_multiplayer_peer():
		return
	var holding: bool = is_instance_valid(target)
	if not holding:
		if not _sending_revive_hold:
			return
		_sending_revive_hold = false
	else:
		if _sending_revive_hold and _revive_send_timer > 0.0:
			return
		_sending_revive_hold = true
	_revive_send_timer = 0.1
	var path: NodePath = get_parent().get_path_to(target) if holding else NodePath()
	if multiplayer.is_server():
		server_revive_hold(path)
	else:
		server_revive_hold.rpc_id(1, path)


@rpc("any_peer", "call_local", "reliable")
func server_revive_hold(target_path: NodePath) -> void:
	if not _valid_combat_sender() or not _can_use_weapon(1):
		return
	if target_path.is_empty():
		_server_revive_target = NodePath()
		_server_revive_time = 0.0
		return
	if target_path != _server_revive_target:
		_server_revive_time = 0.0
	_server_revive_target = target_path
	_revive_lease = 0.35


func _server_revive_tick(delta: float) -> void:
	if _server_revive_target.is_empty():
		return
	_revive_lease -= delta
	var target: Node3D = get_parent().get_node_or_null(_server_revive_target) as Node3D
	var health: HealthComponent = target.get_node_or_null("HealthComponent") as HealthComponent if target != null else null
	if _revive_lease <= 0.0 or not _can_use_weapon(1) or target == self or target == null or global_position.distance_to(target.global_position) > 2.4 or health == null or not health.is_downed or health.is_dead:
		_server_revive_target = NodePath()
		_server_revive_time = 0.0
		return
	_server_revive_time += delta
	if _server_revive_time >= revive_duration_s():
		health.revive(self)
		_server_revive_target = NodePath()
		_server_revive_time = 0.0


func aimed_interactable() -> Node:
	if camera == null:
		return null
	var from := camera.global_position
	var end := from - camera.global_basis.z * 8.0
	var query := PhysicsRayQueryParameters3D.create(from, end, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null
	var node := hit["collider"] as Node
	while node != null:
		if (
			node.is_in_group("interactable")
			and node.has_method("interact")
			and node is Node3D
			and global_position.distance_to(node.global_position) < 3.2
		):
			return node
		node = node.get_parent()
	return null


func open_lift_selector(lift: SGCElevator) -> void:
	if is_instance_valid(lift_floor_dialog):
		lift_floor_dialog.queue_free()
	lift_floor_dialog = AcceptDialog.new()
	lift_floor_dialog.title = "Select SGC sublevel"
	lift_floor_dialog.ok_button_text = "Cancel"
	var list := VBoxContainer.new()
	for floor_number: int in lift.SUPPORTED_FLOORS:
		var button := Button.new()
		button.text = (
			"Level %d%s"
			% [floor_number, " — current floor" if floor_number == lift.current_floor else ""]
		)
		button.custom_minimum_size = Vector2(300, 48)
		button.disabled = floor_number == lift.current_floor or lift.is_moving
		button.pressed.connect(
			func() -> void:
				lift.select_floor(floor_number)
				lift_floor_dialog.hide()
				_update_mouse_mode()
		)
		list.add_child(button)
	lift_floor_dialog.add_child(list)
	get_tree().root.add_child(lift_floor_dialog)
	lift_floor_dialog.canceled.connect(_update_mouse_mode)
	lift_floor_dialog.confirmed.connect(_update_mouse_mode)
	lift_floor_dialog.popup_centered(Vector2i(340, 220))
	_update_mouse_mode()


## Server-callable knockback impulse (e.g. Goa'uld Kara Kesh telekinetic shockwave push).
## Applies immediately on local/host operative and relays reliably to remote owning peer.
func apply_external_impulse(impulse: Vector3) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var flat_impulse := Vector3(impulse.x, 0.0, impulse.z)
	last_external_impulse = flat_impulse
	if mounted_turret != null and is_instance_valid(mounted_turret):
		mounted_turret.dismount()
		mounted_turret = null
	if squad_slot_id >= 0 and controller_peer() == 0:
		external_impulse_velocity = flat_impulse
		velocity.x += flat_impulse.x * 0.5
		velocity.z += flat_impulse.z * 0.5
		if squad_brain != null: squad_brain.call("command", "hold", global_position)
	elif is_local_authority or not multiplayer.has_multiplayer_peer():
		_apply_local_external_impulse(flat_impulse)
	elif controller_peer() in multiplayer.get_peers():
		receive_external_impulse.rpc_id(controller_peer(), flat_impulse)


@rpc("any_peer", "call_remote", "reliable")
func receive_external_impulse(impulse: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	last_external_impulse = impulse
	if mounted_turret != null and is_instance_valid(mounted_turret):
		mounted_turret.dismount()
		mounted_turret = null
	_apply_local_external_impulse(impulse)


func _apply_local_external_impulse(impulse: Vector3) -> void:
	external_impulse_velocity = Vector3(impulse.x, 0.0, impulse.z)
	velocity.x += external_impulse_velocity.x * 0.5
	velocity.z += external_impulse_velocity.z * 0.5
	add_screen_shake(0.55)
	var hud := _get_tactical_hud()
	if hud != null and hud.has_method(&"flash_shock_overlay"):
		hud.call(&"flash_shock_overlay", 0.55, 0.45)


## Server-callable concussive/neural disorientation (Goa'uld Shock Grenade & Kara Kesh beam).
func apply_disorientation(duration: float, flash_intensity: float = 0.75, speed_scale: float = 0.55) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var clamped_dur := clampf(duration, 0.1, 6.0)
	var clamped_scale := clampf(speed_scale, 0.25, 1.0)
	var clamped_flash := clampf(flash_intensity, 0.0, 1.0)
	disorientation_timer = maxf(disorientation_timer, clamped_dur)
	disorientation_speed_scale = minf(disorientation_speed_scale, clamped_scale)
	if is_local_authority or not multiplayer.has_multiplayer_peer():
		_apply_local_disorientation(clamped_dur, clamped_flash, clamped_scale)
	elif controller_peer() in multiplayer.get_peers():
		receive_disorientation.rpc_id(controller_peer(), clamped_dur, clamped_flash, clamped_scale)


@rpc("any_peer", "call_remote", "reliable")
func receive_disorientation(duration: float, flash_intensity: float, speed_scale: float) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	_apply_local_disorientation(duration, flash_intensity, speed_scale)


func _apply_local_disorientation(duration: float, flash_intensity: float, speed_scale: float) -> void:
	disorientation_timer = maxf(disorientation_timer, duration)
	disorientation_speed_scale = minf(disorientation_speed_scale, speed_scale)
	add_screen_shake(clampf(flash_intensity * 0.65, 0.15, 0.65))
	var hud := _get_tactical_hud()
	if hud != null and hud.has_method(&"flash_shock_overlay"):
		hud.call(&"flash_shock_overlay", flash_intensity, duration)


func _process_footsteps(delta: float) -> void:
	if not is_local_authority or DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if not is_on_floor() or horiz_speed < 1.1:
		_footstep_timer = minf(_footstep_timer, 0.08)
		return
	_footstep_timer -= delta
	if _footstep_timer > 0.0:
		return
	if _footstep_player == null:
		_footstep_player = AudioStreamPlayer3D.new()
		_footstep_player.name = "FootstepAudio"
		_footstep_player.max_distance = 18.0
		_footstep_player.volume_db = -8.0
		if AudioServer.get_bus_index("SFX") != -1:
			_footstep_player.bus = &"SFX"
		add_child(_footstep_player)
		if ResourceLoader.exists("res://audio/sfx_footstep_concrete.wav"):
			_footstep_concrete = load("res://audio/sfx_footstep_concrete.wav") as AudioStream
		if ResourceLoader.exists("res://audio/sfx_footstep_dirt.wav"):
			_footstep_dirt = load("res://audio/sfx_footstep_dirt.wav") as AudioStream
	var world := MissionWorld.of(self)
	var is_outdoor := world != null and world.get_node_or_null("Outdoor") != null
	var clip := _footstep_dirt if (is_outdoor and _footstep_dirt != null) else _footstep_concrete
	if clip != null:
		_footstep_player.stream = clip
		_footstep_player.pitch_scale = randf_range(0.93, 1.07)
		_footstep_player.play()
	_footstep_timer = 0.48 if is_crouching else (0.27 if is_sprinting else 0.36)


func _squad() -> SGCSquadManager:
	return (Engine.get_main_loop() as SceneTree).root.get_node("SquadManager") as SGCSquadManager


func _net() -> SGCNetworkManager:
	return (Engine.get_main_loop() as SceneTree).root.get_node("NetworkManager") as SGCNetworkManager


func _send_squad_inventory() -> void:
	if squad_slot_id < 0 or controller_peer() <= 1 or controller_peer() not in multiplayer.get_peers(): return
	sync_squad_inventory.rpc_id(controller_peer(), squad_loadout, turret_cooldown, knife_throw_cooldown, melee_cooldown, {
		"disorientation": disorientation_timer, "speed": disorientation_speed_scale, "impulse": external_impulse_velocity,
		"aid_ms": maxi(0, _next_field_aid_ms - Time.get_ticks_msec()), "share_ms": maxi(0, _next_ammo_share_ms - Time.get_ticks_msec())})


@rpc("any_peer", "call_remote", "reliable")
func sync_squad_inventory(accepted: Dictionary, turret_timer: float, knife_timer: float, melee_timer: float, effects: Dictionary = {}) -> void:
	if multiplayer.is_server() or multiplayer.get_remote_sender_id() != 1 or squad_slot_id < 0: return
	if str(accepted.get("member_id", "")) != squad_member_id or not SquadCatalog.validate_slot(accepted).is_empty(): return
	squad_loadout = accepted.duplicate(true)
	primary_weapon_id = str(accepted.primary)
	secondary_weapon_id = str(accepted.secondary)
	turret_cooldown = turret_timer
	knife_throw_cooldown = knife_timer
	melee_cooldown = melee_timer
	disorientation_timer = float(effects.get("disorientation", 0.0))
	disorientation_speed_scale = float(effects.get("speed", 1.0))
	external_impulse_velocity = effects.get("impulse", Vector3.ZERO)
	_next_field_aid_ms = Time.get_ticks_msec() + int(effects.get("aid_ms", 0))
	_next_ammo_share_ms = Time.get_ticks_msec() + int(effects.get("share_ms", 0))
