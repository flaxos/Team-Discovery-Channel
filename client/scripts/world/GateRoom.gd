class_name GateRoom
extends Node3D
## SGC Level 28 Gate Room Arena & Stargate Ramp.
## Coordinates player spawning via MultiplayerSpawner, dedicated server pawnless host,
## mid-mission operative joins, defensive sandbags, gate status, and emergency alert lighting.

const PLAYER_SCENE_PATH: String = "res://scenes/entities/Player.tscn"
const SGCAirmanAIScript = preload("res://scripts/entities/SGCAirmanAI.gd")
const IrisServoHousingScript = preload("res://scripts/props/IrisServoHousing.gd")
const LabDataPatchDriveScript = preload("res://scripts/props/LabDataPatchDrive.gd")

# Sector identifiers for SGC Sublevels 28 & 27
const SECTOR_GATE_ROOM: String = "GATE_ROOM"
const SECTOR_CONTROL_ROOM: String = "CONTROL_ROOM"
const SECTOR_FALLBACK_HALLWAY: String = "FALLBACK_HALLWAY"
const SECTOR_CONNECTOR_TUNNEL: String = "CONNECTOR_TUNNEL"
const SECTOR_ROUND_HALLWAY: String = "ROUND_HALLWAY"
const SECTOR_ARMORY: String = "ARMORY"
const SECTOR_LABORATORY: String = "LABORATORY"
const SECTOR_ELEVATOR_LOBBY: String = "ELEVATOR_LOBBY"
const SECTOR_EAST_CORRIDOR: String = "EAST_CORRIDOR"
const SECTOR_WEST_CORRIDOR: String = "WEST_CORRIDOR"

# Sublevel 27 Sectors
const SECTOR_BRIEFING_ROOM: String = "BRIEFING_ROOM"
const SECTOR_GENERALS_OFFICE: String = "GENERALS_OFFICE"
const SECTOR_SECURITY_STATION: String = "SECURITY_STATION"
const SECTOR_UPPER_CORRIDOR: String = "UPPER_CORRIDOR"
const SECTOR_UPPER_ELEVATOR_LOBBY: String = "UPPER_ELEVATOR_LOBBY"

const SECTOR_UNKNOWN: String = "UNKNOWN"

@onready var players_container: Node3D = $Players
@onready var spawns_container: Node3D = $Spawns
@onready var spawner: MultiplayerSpawner = $MultiplayerSpawner
@onready var stargate_mesh: StargateRing = $Stargate as StargateRing if has_node("Stargate") else null
@onready var event_horizon: MeshInstance3D = $Stargate/EventHorizon if has_node("Stargate/EventHorizon") else null
@onready var wave_manager: WaveManager = $WaveManager if has_node("WaveManager") else null
@onready var dialing_console: DHDDialer = _find_dialing_console()
@onready var hud: TacticalHUD = $TacticalHUD if has_node("TacticalHUD") else null
@onready var door_left: CSGBox3D = $BlastDoors/BlastDoorLeft if has_node("BlastDoors/BlastDoorLeft") else null
@onready var door_right: CSGBox3D = $BlastDoors/BlastDoorRight if has_node("BlastDoors/BlastDoorRight") else null
@onready var console_light: OmniLight3D = $BlastDoors/BlastDoorConsole/ConsoleLight if has_node("BlastDoors/BlastDoorConsole/ConsoleLight") else null
@onready var emergency_lights_container: Node3D = $EmergencyLights if has_node("EmergencyLights") else null
@onready var allies_container: Node3D = $Allies if has_node("Allies") else null

var dhd_console: DHDDialer:
	get:
		if dialing_console == null or not is_instance_valid(dialing_console):
			dialing_console = _find_dialing_console()
		return dialing_console
	set(v):
		dialing_console = v

var keybindings_modal: KeybindingsModal:
	get:
		if hud != null:
			return hud.keybindings_modal
		return null


func toggle_keybindings_modal() -> void:
	if hud != null:
		hud.toggle_keybindings_modal()

var is_blast_doors_closed: bool = false
var is_animating_doors: bool = false
var is_control_window_closed: bool = false
var is_control_window_animating: bool = false
var is_observation_shutters_closed: bool = false
var is_animating_observation_shutters: bool = false
var is_emergency_active: bool = false
var emergency_strobe_timer: float = 0.0
var player_sectors: Dictionary = {}
@export var mission_id: String = SGCNetworkManager.MISSION_SGC_DEFENSE
const SGC_DEFENSE_EVAC_TARGET_CODE: String = "P4X-650 (ALPHA SITE)"
var mission_result: int = -1
var _defense_staging_started := false
var evacuated_peers: Dictionary = {}
var defense_debrief: Dictionary = {}
var visited_sectors: Dictionary = {}
## Set when this world is one of several in a mission (MissionSession); null otherwise.
var session: MissionSession = null
## Whether this peer draws and hears this world. See set_presented.
var is_presented: bool = true

var neutralized_players: Dictionary = {}
var sector_shrouds: Dictionary = {}
var shroud_mat_opaque: StandardMaterial3D = null
var shroud_mat_adjacent: StandardMaterial3D = null
var shroud_mat_visited: StandardMaterial3D = null
var _sgc_map: SGCMap = null
var _lab_patch_drive: LabDataPatchDriveScript = null
var _enemies_container: Node3D = null
var _last_shroud_sector: String = ""
var _last_shroud_upstairs: bool = false
var _last_visited_count: int = -1
var _fow_poll_timer: float = 0.0

var sector_adjacency: Dictionary = {
	SECTOR_GATE_ROOM: [SECTOR_EAST_CORRIDOR, SECTOR_WEST_CORRIDOR, SECTOR_CONTROL_ROOM, SECTOR_BRIEFING_ROOM],
	SECTOR_CONTROL_ROOM: [SECTOR_GATE_ROOM, SECTOR_FALLBACK_HALLWAY, SECTOR_ELEVATOR_LOBBY],
	SECTOR_FALLBACK_HALLWAY: [SECTOR_CONTROL_ROOM, SECTOR_CONNECTOR_TUNNEL],
	SECTOR_CONNECTOR_TUNNEL: [SECTOR_FALLBACK_HALLWAY, SECTOR_ROUND_HALLWAY],
	SECTOR_ROUND_HALLWAY: [SECTOR_ARMORY, SECTOR_CONNECTOR_TUNNEL, SECTOR_ELEVATOR_LOBBY, SECTOR_LABORATORY],
	SECTOR_ARMORY: [SECTOR_ROUND_HALLWAY],
	SECTOR_ELEVATOR_LOBBY: [SECTOR_EAST_CORRIDOR, SECTOR_ROUND_HALLWAY, SECTOR_CONTROL_ROOM, SECTOR_UPPER_ELEVATOR_LOBBY],
	SECTOR_EAST_CORRIDOR: [SECTOR_GATE_ROOM, SECTOR_ELEVATOR_LOBBY],
	SECTOR_WEST_CORRIDOR: [SECTOR_GATE_ROOM],
	SECTOR_LABORATORY: [SECTOR_ROUND_HALLWAY],
	SECTOR_BRIEFING_ROOM: [SECTOR_GATE_ROOM, SECTOR_GENERALS_OFFICE, SECTOR_SECURITY_STATION, SECTOR_UPPER_CORRIDOR],
	SECTOR_GENERALS_OFFICE: [SECTOR_BRIEFING_ROOM],
	SECTOR_SECURITY_STATION: [SECTOR_BRIEFING_ROOM],
	SECTOR_UPPER_CORRIDOR: [SECTOR_BRIEFING_ROOM, SECTOR_UPPER_ELEVATOR_LOBBY],
	SECTOR_UPPER_ELEVATOR_LOBBY: [SECTOR_UPPER_CORRIDOR, SECTOR_ELEVATOR_LOBBY]
}

var _poll_waiters: int = 0
var _gate_exiting: bool = false
var bake_failure_world: String = ""
var bake_failure_component: String = ""
var bake_failure_errors: PackedStringArray = PackedStringArray()

signal blast_doors_toggled(closed: bool)
signal observation_shutters_toggled(closed: bool)
signal control_window_toggled(closed: bool)
signal sector_changed(player_id: int, old_sector: String, new_sector: String)
signal world_bake_failed(world_label: String, component: String, errors: PackedStringArray)
signal _poll_tick


func _init() -> void:
	# Actors find their own world through this group (MissionWorld.of).
	add_to_group(MissionWorld.GROUP)


func _enter_tree() -> void:
	_gate_exiting = false
	_poll_waiters = 0
	set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_poll_tick.emit()


var _campaign_manager: Node = null


func _exit_tree() -> void:
	_gate_exiting = true
	set_physics_process(false)
	_poll_tick.emit()
	if is_instance_valid(_campaign_manager):
		if _campaign_manager.has_signal(&"campaign_state_synced") and _campaign_manager.is_connected(&"campaign_state_synced", _update_home_briefing_hud):
			_campaign_manager.disconnect(&"campaign_state_synced", _update_home_briefing_hud)
		if _campaign_manager.has_signal(&"campaign_reset_event") and _campaign_manager.is_connected(&"campaign_reset_event", _update_home_briefing_hud):
			_campaign_manager.disconnect(&"campaign_reset_event", _update_home_briefing_hud)
	_campaign_manager = null


func _find_dialing_console() -> DHDDialer:
	var console := find_child("SGCDialingConsole", true, false) as DHDDialer
	if console == null:
		console = find_child("DHDConsole", true, false) as DHDDialer
	if console == null:
		console = find_child("DHD", true, false) as DHDDialer
	return console


func _ready() -> void:
	if stargate_mesh == null:
		stargate_mesh = find_child("Stargate", true, false) as StargateRing
	if event_horizon == null and stargate_mesh != null:
		event_horizon = stargate_mesh.get_node_or_null("EventHorizon") as MeshInstance3D
	if dialing_console == null:
		dialing_console = _find_dialing_console()

	# Configure spawner
	if spawner != null:
		spawner.spawn_path = NodePath("../Players")
		if spawner.get_spawnable_scene_count() == 0:
			spawner.add_spawnable_scene(PLAYER_SCENE_PATH)

	# Deployed turrets have server-owned state and use the same readiness gate as the roster.
	var deployments := Node3D.new()
	deployments.name = "TurretDeployments"
	add_child(deployments)
	var turret_spawner := MultiplayerSpawner.new()
	turret_spawner.name = "TurretSpawner"
	turret_spawner.spawn_path = NodePath("../TurretDeployments")
	turret_spawner.add_spawnable_scene("res://scenes/props/DeployableTurret.tscn")
	add_child(turret_spawner)

	var field_kit := Node3D.new()
	field_kit.name = "FieldKitDeployments"
	add_child(field_kit)
	var gadget_spawner := MultiplayerSpawner.new()
	gadget_spawner.name = "GadgetSpawner"
	gadget_spawner.spawn_path = NodePath("../FieldKitDeployments")
	for gadget_scene: String in [
		"res://scenes/props/C4Satchel.tscn", "res://scenes/props/ClaymoreMine.tscn",
		"res://scenes/weapons/SmokeGrenade.tscn", "res://scenes/props/DeployableShield.tscn",
		"res://scenes/weapons/ThrownKnife.tscn", "res://scenes/weapons/GoauldShockGrenade.tscn",
	]:
		gadget_spawner.add_spawnable_scene(gadget_scene)
	add_child(gadget_spawner)

	if allies_container != null and not has_node("AllySpawner") and not has_node("HomeSurvivorSpawner"):
		var home_surv_spawner := MultiplayerSpawner.new()
		home_surv_spawner.name = "HomeSurvivorSpawner"
		home_surv_spawner.spawn_path = NodePath("../Allies")
		home_surv_spawner.add_spawnable_scene("res://scenes/entities/MissionSurvivor.tscn")
		add_child(home_surv_spawner)
	_prepare_spawn_teardown()

	# Connect players container to bind HUD
	if players_container != null:
		players_container.child_entered_tree.connect(_on_player_child_entered)
		for existing_p: Node in players_container.get_children():
			_on_player_child_entered(existing_p)
	for container: Node in [players_container, get_node_or_null("Enemies"), allies_container]:
		if container != null:
			container.child_entered_tree.connect(_on_combatant_entered)

	# Connect WaveManager and DHD to HUD and emergency lighting
	if wave_manager != null:
		wave_manager.wave_started.connect(func(w: int, c: int) -> void:
			if hud != null:
				hud.on_wave_started(w, c)
			set_emergency_lights(true)
		)
		wave_manager.jaffa_count_changed.connect(func(rem: int, cur: int) -> void:
			if hud != null:
				hud.on_jaffa_count_changed(rem, cur)
		)
		wave_manager.wave_cleared.connect(func(w: int) -> void:
			if hud != null:
				hud.on_wave_cleared(w, wave_manager.inter_gate_recharge_s)
		)
		wave_manager.all_waves_defeated.connect(func() -> void:
			if hud != null:
				hud.on_all_waves_defeated()
			set_emergency_lights(false)
		)
		wave_manager.wormhole_timer_tick.connect(func(left: float, total: float) -> void:
			if hud != null:
				hud.on_wormhole_timer_tick(left, total)
		)
		wave_manager.intermission_tick.connect(func(sec: int) -> void:
			if hud != null:
				hud.on_intermission_tick(sec)
		)
		wave_manager.iris_malfunction_declared.connect(func() -> void:
			if hud != null:
				hud.on_iris_malfunction()
		)
		wave_manager.objective_status_changed.connect(func(text: String) -> void:
			if hud == null or _gate_exiting or not is_inside_tree():
				return
			if mission_id == SGCNetworkManager.MISSION_SGC_UAT:
				if (is_instance_valid(_campaign_manager) and bool(_campaign_manager.get("is_campaign_active"))) or _is_travel_mission_selected():
					if text.is_empty() or text.begins_with("UAT BASE:"):
						_update_home_briefing_hud()
						return
			hud.update_objective(text)
		)
		wave_manager.lab_patch_objective_started.connect(func() -> void:
			if hud != null:
				hud.on_lab_patch_objective_started()
		)
		wave_manager.base_compromise_changed.connect(func(progress: float, sectors: PackedStringArray, ctrl: bool) -> void:
			if hud != null:
				hud.on_base_compromise_changed(progress, sectors, ctrl)
		)

	if dialing_console != null and hud != null:
		hud.bind_dhd(dialing_console)
	var iris_console := find_child("DialingConsole3", true, false) as SGCIrisConsole
	if iris_console != null and hud != null:
		hud.bind_iris_console(iris_console)

	var iris_servo := find_child("IrisServoHousing", true, false) as IrisServoHousingScript
	if iris_servo != null and hud != null:
		iris_servo.stage_completed.connect(func(stg: int, sname: String) -> void:
			hud.update_iris_repair_stage(stg, sname, float(stg) / 3.0)
		)

	if stargate_mesh != null:
		stargate_mesh.player_extracted.connect(_on_player_extracted)
		stargate_mesh.travel_blocked.connect(_on_gate_travel_blocked)
		stargate_mesh.iris_state_changed.connect(_on_gate_iris_state_changed)

	var map := get_node_or_null("SGCMap") as SGCMap
	_sgc_map = map
	_enemies_container = get_node_or_null("Enemies") as Node3D
	_lab_patch_drive = find_child("LabDataPatchDrive", true, false) as LabDataPatchDriveScript
	if emergency_lights_container != null:
		for light in emergency_lights_container.get_children():
			var omni := light as OmniLight3D
			if omni != null:
				omni.distance_fade_enabled = true
				omni.distance_fade_begin = 22.0
				omni.distance_fade_length = 8.0
				omni.visible = is_emergency_active
	if map != null:
		sector_adjacency.clear()
		for c in map.definition.connections:
			if not sector_adjacency.has(str(c.from_region)): sector_adjacency[str(c.from_region)] = []
			if not sector_adjacency.has(str(c.to_region)): sector_adjacency[str(c.to_region)] = []
			sector_adjacency[str(c.from_region)].append(str(c.to_region))
			sector_adjacency[str(c.to_region)].append(str(c.from_region))
	_setup_sector_shrouds()
	_setup_ambience()
	if mission_id == SGCNetworkManager.MISSION_SGC_UAT:
		_campaign_manager = get_node_or_null("/root/CampaignManager")
		if _campaign_manager != null:
			if _campaign_manager.has_signal(&"campaign_state_synced") and not _campaign_manager.is_connected(&"campaign_state_synced", _update_home_briefing_hud):
				_campaign_manager.connect(&"campaign_state_synced", _update_home_briefing_hud)
			if _campaign_manager.has_signal(&"campaign_reset_event") and not _campaign_manager.is_connected(&"campaign_reset_event", _update_home_briefing_hud):
				_campaign_manager.connect(&"campaign_reset_event", _update_home_briefing_hud)
		_update_home_briefing_hud()
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_room_snapshot.rpc_id(1)

	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and net.is_in_active_session() and not net.is_server:
		if session == null or session.home() == self:
			_await_worlds_baked_and_report.call_deferred(net.get_mission_epoch())
	# If host / server in an active game session, spawn all registered players and start waves
	if net != null and net.is_server:
		multiplayer.peer_disconnected.connect(_on_peer_disconnected, CONNECT_DEFERRED)
		net.mission_peer_ready.connect(_on_peer_connected_during_mission)
		_spawn_all_players()

		# If dedicated server without clients yet, wait for first client before starting foothold defense
		if not net.is_dedicated_server:
			_start_foothold_defense()


func _describe_world_for_error(world: Node) -> String:
	if world == null:
		return "Unknown World"
	var def_v: Variant = world.get(&"definition")
	if def_v != null:
		var def_title: String = str(def_v.get(&"title")).strip_edges()
		if not def_title.is_empty():
			return def_title
	var world_mid: String = str(world.get(&"mission_id"))
	if SGCNetworkManager.MISSIONS.has(world_mid):
		return str(SGCNetworkManager.MISSIONS[world_mid].get("name", world_mid))
	return str(world.name)


func _await_worlds_baked_and_report(epoch: int) -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if (
		net == null
		or not net.is_in_active_session()
		or net.is_server
		or net.get_mission_epoch() != epoch
		or multiplayer == null
		or not multiplayer.has_multiplayer_peer()
		or multiplayer.is_server()
	):
		return
	var world_list: Array[Node] = []
	if session != null:
		for w: Node in session.worlds:
			world_list.append(w)
	else:
		world_list.append(self)
	_poll_waiters += 1
	set_physics_process(true)
	for world: Node in world_list:
		if not is_instance_valid(world) or not world.is_inside_tree() or world.is_queued_for_deletion():
			world_list.clear()
			_poll_waiters = maxi(0, _poll_waiters - 1)
			if _poll_waiters == 0:
				set_physics_process(false)
			return
		for sub_name: String in ["Level", "Exterior"]:
			var sub: Node = world.get_node_or_null(sub_name)
			if sub == null:
				continue
			while not bool(sub.get(&"bake_finished")) and not bool(sub.get(&"ready_for_navigation")):
				var pre_errs: Variant = sub.get(&"last_errors")
				var has_pre_errs: bool = pre_errs is PackedStringArray and not (pre_errs as PackedStringArray).is_empty()
				var tracks_bake_finished: bool = sub.get(&"bake_finished") != null
				if (not tracks_bake_finished and has_pre_errs) or not sub.has_signal(&"navigation_ready"):
					break
				await _poll_tick
				if (
					_gate_exiting
					or not is_inside_tree()
					or is_queued_for_deletion()
					or not is_instance_valid(net)
					or not net.is_in_active_session()
					or net.is_server
					or net.get_mission_epoch() != epoch
					or multiplayer == null
					or not multiplayer.has_multiplayer_peer()
					or multiplayer.is_server()
					or not is_instance_valid(world)
					or not world.is_inside_tree()
					or world.is_queued_for_deletion()
					or not is_instance_valid(sub)
					or not sub.is_inside_tree()
					or sub.is_queued_for_deletion()
				):
					world_list.clear()
					_poll_waiters = maxi(0, _poll_waiters - 1)
					if _poll_waiters == 0:
						set_physics_process(false)
					return
			var errs_v: Variant = sub.get(&"last_errors")
			var errs: PackedStringArray = errs_v as PackedStringArray if errs_v is PackedStringArray else PackedStringArray()
			var ready_ok: bool = bool(sub.get(&"ready_for_navigation")) and errs.is_empty()
			if not ready_ok:
				if errs.is_empty():
					errs = PackedStringArray(["%s navigation bake did not succeed" % sub_name])
				var world_label: String = _describe_world_for_error(world)
				bake_failure_world = world_label
				bake_failure_component = sub_name
				bake_failure_errors = errs
				world_list.clear()
				_poll_waiters = maxi(0, _poll_waiters - 1)
				if _poll_waiters == 0:
					set_physics_process(false)
				push_warning("GateRoom: World bake failed in %s (%s): %s" % [world_label, sub_name, "; ".join(errs)])
				world_bake_failed.emit(world_label, sub_name, errs)
				net.report_world_bake_failed.rpc_id(1, world_label, errs[0])
				var hud_host: Node = session.presented if (session != null and is_instance_valid(session.presented)) else self
				var target_hud: Variant = hud_host.get(&"hud") if hud_host != null else hud
				var can_retry: bool = net.peers.get(1, {}).get("class_id", "") == "dedicated_server"
				if target_hud != null and target_hud.has_method(&"show_world_bake_failure"):
					target_hud.call(&"show_world_bake_failure", world_label, sub_name, errs, can_retry)
				return
	_poll_waiters = maxi(0, _poll_waiters - 1)
	if _poll_waiters == 0:
		set_physics_process(false)
	for world: Node in world_list:
		if not is_instance_valid(world) or not world.is_inside_tree():
			continue
		for sync_name: String in ["Objectives", "Alert", "Events"]:
			var sync_node: Node = world.get_node_or_null(sync_name)
			if sync_node != null and sync_node.has_method(&"request_snapshot"):
				sync_node.rpc_id(1, &"request_snapshot")
	world_list.clear()
	net.report_world_baked.rpc_id(1)


func _process(delta: float) -> void:
	if is_emergency_active and emergency_lights_container != null:
		emergency_strobe_timer += delta * 4.5
		var strobe_energy: float = (sin(emergency_strobe_timer) * 0.5 + 0.5) * 2.5 + 0.4
		for light in emergency_lights_container.get_children():
			var omni := light as OmniLight3D
			if omni != null:
				omni.light_energy = strobe_energy

	# Operative sector tracking
	if players_container != null:
		for p in players_container.get_children():
			var player := p as PlayerController3D
			if player != null:
				var pid: int = player.name.to_int()
				if pid == 0 and player.name == "1":
					pid = 1
				var cur_sec: String = get_current_sector(player.global_position)
				var prev_sec: String = player_sectors.get(pid, "")
				if cur_sec != prev_sec:
					player_sectors[pid] = cur_sec
					if cur_sec != SECTOR_UNKNOWN:
						visited_sectors[cur_sec] = true
					sector_changed.emit(pid, prev_sec, cur_sec)
					print("GateRoom: Operative %s entered sector: %s" % [player.name, cur_sec])
					if hud != null:
						var local_id := 1
						if multiplayer != null and multiplayer.has_multiplayer_peer():
							local_id = multiplayer.get_unique_id()
						if (hud.local_player != null and player == hud.local_player) or player.name == str(local_id) or (local_id == 1 and player.name == "1"):
							hud.update_sector_display(cur_sec)

	# Update sector shrouds and fog-of-war culling for local operative
	var local_pid := 1
	if multiplayer != null and multiplayer.has_multiplayer_peer():
		local_pid = multiplayer.get_unique_id()
	var local_sector: String = player_sectors.get(local_pid, "")
	if local_sector.is_empty():
		if players_container != null and players_container.get_child_count() > 0:
			var local_player := players_container.get_child(0) as CharacterBody3D
			if local_player != null:
				local_sector = get_current_sector(local_player.global_position)
		if local_sector.is_empty():
			local_sector = SECTOR_GATE_ROOM
	if is_presented:
		_update_sector_shrouding(local_sector, delta)


func _setup_sector_shrouds() -> void:
	var shroud_container := Node3D.new()
	shroud_container.name = "SectorShrouds"
	add_child(shroud_container)

	# 1. Fully occluded / deep fog of war material for unvisited distant rooms (Alpha 1.0)
	shroud_mat_opaque = StandardMaterial3D.new()
	shroud_mat_opaque.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	shroud_mat_opaque.albedo_color = Color(0.04, 0.05, 0.06, 1.0)
	shroud_mat_opaque.roughness = 0.95
	shroud_mat_opaque.metallic = 0.2
	shroud_mat_opaque.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL

	# 2. Known / previously visited room material: shows opaque hallway / room structure but conceals contents (Alpha 1.0)
	shroud_mat_visited = StandardMaterial3D.new()
	shroud_mat_visited.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	shroud_mat_visited.albedo_color = Color(0.12, 0.13, 0.16, 1.0)
	shroud_mat_visited.roughness = 0.85
	shroud_mat_visited.metallic = 0.25
	shroud_mat_visited.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL

	# 3. Adjacent room material: subtle ambient lighting with low-opacity structural silhouette (Alpha 0.90)
	shroud_mat_adjacent = StandardMaterial3D.new()
	shroud_mat_adjacent.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shroud_mat_adjacent.albedo_color = Color(0.11, 0.13, 0.17, 0.90)
	shroud_mat_adjacent.roughness = 0.85
	shroud_mat_adjacent.metallic = 0.2
	shroud_mat_adjacent.emission_enabled = true
	shroud_mat_adjacent.emission = Color(0.03, 0.05, 0.08)
	shroud_mat_adjacent.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL

	# Level 28 sector bounding shroud caps at ceiling height Y = 5.8m
	var shroud_defs: Dictionary = {
		SECTOR_GATE_ROOM: {"pos": Vector3(0.0, 5.8, -7.0), "size": Vector3(37.0, 0.2, 30.0)},
		SECTOR_CONTROL_ROOM: {"pos": Vector3(0.0, 5.8, 15.0), "size": Vector3(14.0, 0.2, 14.0)},
		SECTOR_ARMORY: {"pos": Vector3(44.0, 5.8, 36.0), "size": Vector3(18.0, 0.2, 16.0)},
		SECTOR_LABORATORY: {"pos": Vector3(26.0, 5.8, 55.0), "size": Vector3(18.0, 0.2, 20.0)},
		SECTOR_ELEVATOR_LOBBY: {"pos": Vector3(26.0, 5.8, 18.75), "size": Vector3(18.0, 0.2, 17.5)},
		SECTOR_ROUND_HALLWAY: {"pos": Vector3(26.0, 5.8, 36.0), "size": Vector3(18.0, 0.2, 18.0)},
		SECTOR_CONNECTOR_TUNNEL: {"pos": Vector3(11.5, 5.8, 36.0), "size": Vector3(13.0, 0.2, 6.0)},
		SECTOR_FALLBACK_HALLWAY: {"pos": Vector3(0.0, 5.8, 32.0), "size": Vector3(10.0, 0.2, 20.0)},
		SECTOR_EAST_CORRIDOR: {"pos": Vector3(22.5, 5.8, 6.0), "size": Vector3(9.0, 0.2, 12.0)},
		SECTOR_WEST_CORRIDOR: {"pos": Vector3(-23.0, 5.8, 4.0), "size": Vector3(10.0, 0.2, 12.0)}
	}

	for sec_id: String in shroud_defs:
		var data: Dictionary = shroud_defs[sec_id]
		var shroud := MeshInstance3D.new()
		shroud.name = "Shroud_" + sec_id
		var box := BoxMesh.new()
		box.size = data["size"]
		shroud.mesh = box
		shroud.material_override = shroud_mat_opaque
		shroud.position = data["pos"]
		shroud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shroud_container.add_child(shroud)
		sector_shrouds[sec_id] = shroud

		# Control room has an attached connector corridor to Elevator Lobby (X: 7 to 17, Z: 12 to 18)
		if sec_id == SECTOR_CONTROL_ROOM:
			var sub_shroud := MeshInstance3D.new()
			sub_shroud.name = "SubShroud_ControlConnector"
			var sub_box := BoxMesh.new()
			sub_box.size = Vector3(10.0, 0.2, 6.0)
			sub_shroud.mesh = sub_box
			sub_shroud.material_override = shroud_mat_opaque
			sub_shroud.position = Vector3(12.0, 0.0, 0.0) # Relative to shroud (0, 5.8, 15) -> world (12, 5.8, 15)
			sub_shroud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shroud.add_child(sub_shroud)


func _has_visual_sightline_to_entity(local_player: CharacterBody3D, entity: Node3D) -> bool:
	var world_3d := get_world_3d()
	if world_3d == null:
		return false
	var space_state := world_3d.direct_space_state
	if space_state == null:
		return false
	var exclude: Array[RID] = [local_player.get_rid()]
	if entity is CollisionObject3D:
		exclude.append((entity as CollisionObject3D).get_rid())
	var vantages: Array[Vector3] = []
	var vp := get_viewport()
	if vp != null:
		var cam := vp.get_camera_3d()
		if (
			cam != null
			and is_instance_valid(cam)
			and cam.is_inside_tree()
			and cam.global_position.distance_squared_to(local_player.global_position) <= 64.0
		):
			vantages.append(cam.global_position)
	vantages.append(local_player.global_position + Vector3(0.0, 1.55, 0.0))
	var targets: Array[Vector3] = [
		entity.global_position + Vector3(0.0, 1.05, 0.0),
		entity.global_position + Vector3(0.0, 1.65, 0.0),
	]
	for origin: Vector3 in vantages:
		for target_pos: Vector3 in targets:
			if origin.distance_squared_to(target_pos) < 0.01:
				return true
			var query := PhysicsRayQueryParameters3D.create(origin, target_pos)
			query.collision_mask = 1
			query.exclude = exclude
			if space_state.intersect_ray(query).is_empty():
				return true
	return false


func _update_sector_shrouding(local_sec: String, delta: float = 0.0) -> void:
	if sector_shrouds.is_empty():
		return

	if local_sec != SECTOR_UNKNOWN and not visited_sectors.has(local_sec):
		visited_sectors[local_sec] = true

	var adj: Array = sector_adjacency.get(local_sec, [])
	var upstairs: bool = false
	if players_container != null:
		for body: Node in players_container.get_children():
			var operative := body as PlayerController3D
			if operative != null and operative.is_local_authority and operative.global_position.y >= 4.5:
				upstairs = true
				break

	var shroud_dirty: bool = (
		local_sec != _last_shroud_sector
		or upstairs != _last_shroud_upstairs
		or visited_sectors.size() != _last_visited_count
	)
	if shroud_dirty:
		_last_shroud_sector = local_sec
		_last_shroud_upstairs = upstairs
		_last_visited_count = visited_sectors.size()
		if _sgc_map != null and is_instance_valid(_sgc_map):
			_sgc_map.set_shadow_sector(local_sec)

		# Shroud management:
		# - Current room: shroud hidden (fully clear and visible to operative).
		# - Adjacent rooms: visible shroud with subtle structural silhouette (alpha ~0.90) and ambient emission.
		# - Other rooms: visible shroud, fully opaque (alpha 1.0) showing structure of known hallways, hiding contents.
		for sec_id: String in sector_shrouds:
			var shroud := sector_shrouds[sec_id] as MeshInstance3D
			if shroud == null:
				continue

			# Lower-level fog caps sit at Y=5.8; hide them from upstairs without revealing enemy entities.
			if upstairs or sec_id == local_sec:
				shroud.visible = false
			elif sec_id in adj:
				shroud.visible = true
				shroud.material_override = shroud_mat_adjacent
			elif visited_sectors.has(sec_id):
				shroud.visible = true
				shroud.material_override = shroud_mat_visited
			else:
				shroud.visible = true
				shroud.material_override = shroud_mat_opaque

			for child in shroud.get_children():
				var sub_shroud := child as MeshInstance3D
				if sub_shroud != null:
					sub_shroud.material_override = shroud.material_override

	_fow_poll_timer -= delta
	if not shroud_dirty and delta > 0.0 and _fow_poll_timer > 0.0:
		return
	_fow_poll_timer = 0.065

	# Dynamic Fog of War: cull enemies and pickups in non-current / non-visited sectors
	var local_pid := 1
	if multiplayer != null and multiplayer.has_multiplayer_peer():
		local_pid = multiplayer.get_unique_id()

	var local_player: CharacterBody3D = null
	if players_container != null:
		var target_node := players_container.get_node_or_null(str(_squad().operative_for_peer(local_pid))) as CharacterBody3D
		if target_node != null:
			local_player = target_node
		elif players_container.get_child_count() > 0:
			local_player = players_container.get_child(0) as CharacterBody3D

	var enemies := _enemies_container if is_instance_valid(_enemies_container) else get_node_or_null("Enemies") as Node3D
	_enemies_container = enemies
	if enemies != null:
		for child in enemies.get_children():
			var jaffa := child as JaffaAI
			if jaffa != null and is_instance_valid(jaffa):
				var jaffa_sec := get_current_sector(jaffa.global_position)
				if jaffa_sec == local_sec:
					jaffa.visible = true
				elif local_player != null:
					# Show any hostile with an unobstructed TPS camera or operative sightline across open doorways/corridors
					jaffa.visible = _has_visual_sightline_to_entity(local_player, jaffa)
				else:
					jaffa.visible = false
			elif child is Node3D and is_instance_valid(child):
				var enemy_node := child as Node3D
				var e_sec := get_current_sector(enemy_node.global_position)
				if e_sec == local_sec:
					enemy_node.visible = true
				elif local_player != null:
					enemy_node.visible = _has_visual_sightline_to_entity(local_player, enemy_node)
				else:
					enemy_node.visible = false

	# Dynamic Fog of War: cull objective pickups in shrouded / unvisited sectors
	var lab_patch := _lab_patch_drive if is_instance_valid(_lab_patch_drive) else null
	if lab_patch != null and not lab_patch.is_retrieved:
		var patch_sec := get_current_sector(lab_patch.global_position)
		if patch_sec == local_sec:
			lab_patch.visible = true
		elif patch_sec in adj and local_player != null:
			var space_state := get_world_3d().direct_space_state if get_world_3d() != null else null
			if space_state != null:
				var query := PhysicsRayQueryParameters3D.create(local_player.global_position + Vector3(0, 1.2, 0), lab_patch.global_position + Vector3(0, 0.5, 0))
				query.collision_mask = 1
				var hit := space_state.intersect_ray(query)
				lab_patch.visible = hit.is_empty()
			else:
				lab_patch.visible = false
		else:
			lab_patch.visible = false

	# Cull generic pickup items in non-current sectors
	var tree := get_tree()
	if tree != null:
		for p_item in MissionWorld.in_group(self, &"pickups"):
			var p_node := p_item as Node3D
			if p_node != null and is_instance_valid(p_node):
				var p_sec := get_current_sector(p_node.global_position)
				p_node.visible = (p_sec == local_sec)


func get_current_sector(pos: Vector3) -> String:
	var map := _sgc_map if is_instance_valid(_sgc_map) else get_node_or_null("SGCMap") as SGCMap
	if map != null:
		_sgc_map = map
		var sector := map.definition.region_at(pos)
		if sector != &"": return str(sector)
	# ==========================================
	# SUBLEVEL 27 SECTORS (Y >= 4.5m)
	# ==========================================
	if pos.y >= 4.5:
		# General Hammond's Office (X: 7.0 to 19.5, Z: 7.5 to 22.5)
		if pos.x >= 7.0 and pos.x <= 19.5 and pos.z >= 7.5 and pos.z <= 22.5:
			return SECTOR_GENERALS_OFFICE

		# Briefing Room & Gate Overlook (X: -7.5 to 7.0, Z: 7.5 to 26.5)
		if pos.x >= -7.5 and pos.x <= 7.0 and pos.z >= 7.5 and pos.z <= 26.5:
			return SECTOR_BRIEFING_ROOM

		# Security Operations Station (X: -19.5 to -7.5, Z: 7.5 to 22.5)
		if pos.x >= -19.5 and pos.x <= -7.5 and pos.z >= 7.5 and pos.z <= 22.5:
			return SECTOR_SECURITY_STATION

		# Upper Secure Corridor (X: 19.5 to 27.0, Z: 10.0 to 20.0)
		if pos.x >= 19.5 and pos.x <= 27.0 and pos.z >= 10.0 and pos.z <= 20.0:
			return SECTOR_UPPER_CORRIDOR

		# Level 27 Upper Elevator Lobby (X: 26.0 to 39.0, Z: 9.0 to 27.0)
		if pos.x >= 26.0 and pos.x <= 39.0 and pos.z >= 9.0 and pos.z <= 27.0:
			return SECTOR_UPPER_ELEVATOR_LOBBY

		return "LEVEL_27_MEZZANINE"

	# ==========================================
	# SUBLEVEL 28 SECTORS (Y < 4.5m)
	# ==========================================
	# Priority 1: Control Room (directly facing gate, Sublevel 28)
	if pos.x >= -7.5 and pos.x <= 7.5 and pos.z >= 7.8 and pos.z <= 22.0:
		return SECTOR_CONTROL_ROOM

	# Priority 2: Armory (X: 35 to 55, Z: 24 to 45)
	if pos.x >= 35.0 and pos.x <= 55.0 and pos.z >= 24.0 and pos.z <= 45.0:
		return SECTOR_ARMORY

	# Priority 3: Laboratory (X: 17 to 40, Z: 45 to 66)
	if pos.x >= 17.0 and pos.x <= 40.0 and pos.z >= 45.0 and pos.z <= 66.0:
		return SECTOR_LABORATORY

	# Priority 4: East Defense Corridor (X: 17.5 to 27.5, Z: 0.0 to 10.0)
	if pos.x >= 17.5 and pos.x <= 27.5 and pos.z >= 0.0 and pos.z <= 10.0:
		return SECTOR_EAST_CORRIDOR

	# Priority 4b: West Defense Corridor (X: -28.5 to -17.5, Z: -2.0 to 10.0)
	if pos.x >= -28.5 and pos.x <= -17.5 and pos.z >= -2.0 and pos.z <= 10.0:
		return SECTOR_WEST_CORRIDOR

	# Priority 5: Elevator Lobby (X: 17 to 39, Z: 9.5 to 24.0)
	if pos.x >= 17.0 and pos.x <= 39.0 and pos.z >= 9.5 and pos.z <= 24.0:
		return SECTOR_ELEVATOR_LOBBY

	# Priority 5b: Control-Elevator Connector Corridor
	if pos.x >= 7.0 and pos.x <= 17.0 and pos.z >= 12.0 and pos.z <= 18.0:
		return SECTOR_CONTROL_ROOM

	# Priority 6: Round Hallway Rotunda (X: 17 to 37, Z: 24.0 to 45.0)
	if pos.x >= 17.0 and pos.x <= 37.0 and pos.z >= 24.0 and pos.z <= 45.0:
		return SECTOR_ROUND_HALLWAY

	# Priority 6: East Connector Tunnel (X: 5.0 to 18.0, Z: 32.0 to 40.0)
	if pos.x >= 5.0 and pos.x <= 18.0 and pos.z >= 32.0 and pos.z <= 40.0:
		return SECTOR_CONNECTOR_TUNNEL

	# Priority 7: Fallback Defensive Hallway (X: -6.0 to 6.0, Z: 22.0 to 42.5)
	if pos.x >= -6.0 and pos.x <= 6.0 and pos.z >= 22.0 and pos.z <= 42.5:
		return SECTOR_FALLBACK_HALLWAY

	# Priority 8: Main Gate Room Arena (X: -18.5 to 18.5, Z: -22.5 to 8.0)
	if pos.x >= -18.5 and pos.x <= 18.5 and pos.z >= -22.5 and pos.z <= 8.0:
		return SECTOR_GATE_ROOM

	return SECTOR_UNKNOWN


func get_sector_display_name(sector_id: String) -> String:
	match sector_id:
		SECTOR_GATE_ROOM:
			return "GATE ROOM [LVL 28]"
		SECTOR_CONTROL_ROOM:
			return "GATE CONTROL MEZZANINE [LVL 28]"
		SECTOR_FALLBACK_HALLWAY:
			return "DEFENSIVE CHOKE CORRIDOR"
		SECTOR_CONNECTOR_TUNNEL:
			return "EAST CONNECTOR TUNNEL"
		SECTOR_ROUND_HALLWAY:
			return "ROUND HALLWAY ROTUNDA [LVL 28]"
		SECTOR_ARMORY:
			return "SGC ARMORY & MUNITIONS [LVL 28]"
		SECTOR_LABORATORY:
			return "NAQUADAH RESEARCH LAB [LVL 28]"
		SECTOR_ELEVATOR_LOBBY:
			return "ELEVATOR ACCESS LOBBY [LVL 28]"
		SECTOR_EAST_CORRIDOR:
			return "EAST DEFENSE CORRIDOR [LVL 28]"
		SECTOR_WEST_CORRIDOR:
			return "WEST DEFENSE CORRIDOR [LVL 28]"
		SECTOR_BRIEFING_ROOM:
			return "SGC BRIEFING ROOM [LVL 27]"
		SECTOR_GENERALS_OFFICE:
			return "GENERAL'S OFFICE [LVL 27]"
		SECTOR_SECURITY_STATION:
			return "SECURITY OPERATIONS [LVL 27]"
		SECTOR_UPPER_CORRIDOR:
			return "ADMINISTRATIVE CORRIDOR [LVL 27]"
		SECTOR_UPPER_ELEVATOR_LOBBY:
			return "UPPER ELEVATOR LOBBY [LVL 27]"
		_:
			var map := get_node_or_null("SGCMap") as SGCMap
			var region := map.definition.region(StringName(sector_id)) if map != null else null
			if region != null:
				return sector_id.replace("_", " ") + " [LVL %d]" % region.floor_number
			return "SGC CHEYENNE MOUNTAIN COMPLEX"


func set_emergency_lights(enabled: bool) -> void:
	is_emergency_active = enabled
	if emergency_lights_container != null:
		for light in emergency_lights_container.get_children():
			var omni := light as OmniLight3D
			if omni != null:
				omni.visible = enabled
				if not enabled:
					omni.light_energy = 0.0
	print("GateRoom: SGC Emergency alert lighting %s." % ("ACTIVATED" if enabled else "STANDBY"))


func _on_player_child_entered(node: Node) -> void:
	var player := node as PlayerController3D
	if player != null:
		player.player_died.connect(_check_squad_status)
		player.player_downed.connect(_check_squad_status)
		player.player_revived.connect(_check_squad_status)

		if hud != null:
			# Check if local player
			var local_id := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
			if player.controller_peer() > 0 and player.controller_peer() == local_id:
				hud.bind_local_player(player)
				# This peer's operative is here, so this is the world it shows.
				if session != null:
					session.present(self)


func _check_squad_status(id: int = 0) -> void:
	# The host may have gone, or this world may be on its way out: there is nobody to tell.
	if not is_inside_tree() or not multiplayer.has_multiplayer_peer():
		return
	if not multiplayer.is_server():
		var local_id: int = multiplayer.get_unique_id()
		var local: PlayerController3D = players_container.get_node_or_null(str(_squad().operative_for_peer(local_id))) as PlayerController3D
		if local != null and local.health_component != null:
			report_squad_status.rpc_id(1, local.peer_id, local.health_component.is_dead or local.health_component.is_downed)
		return
	if id != 0:
		var operative: PlayerController3D = players_container.get_node_or_null(str(id)) as PlayerController3D
		if operative != null and operative.health_component != null:
			neutralized_players[id] = operative.health_component.is_dead or operative.health_component.is_downed
	_evaluate_squad_status()


@rpc("any_peer", "call_local", "reliable")
func report_squad_status(id: int, neutralized: bool) -> void:
	if not multiplayer.is_server() or multiplayer.get_remote_sender_id() != _squad().peer_for_operative(id):
		return
	if players_container.get_node_or_null(str(id)) == null:
		return
	neutralized_players[id] = neutralized
	_evaluate_squad_status()


## Operatives in this world (x) and how many of them are standing (y).
func squad_state() -> Vector2i:
	var state := Vector2i.ZERO
	if players_container == null:
		return state
	for body: Node in players_container.get_children():
		var operative := body as PlayerController3D
		if operative == null or operative.health_component == null:
			continue
		state.x += 1
		if not neutralized_players.get(operative.peer_id, false) and not operative.health_component.is_dead and not operative.health_component.is_downed:
			state.y += 1
	return state


## Whether this world should create an operative for the peer. With several worlds the
## session says where each peer is; alone, a world takes everyone.
func hosts_peer(peer_id: int) -> bool:
	return session == null or session.world_of(peer_id) == self


## Ends the mission from inside this world. With several worlds the result is the session's.
func conclude(victory: bool) -> void:
	if session != null:
		session.finish(victory)
	else:
		_finish_mission(victory)


func _evaluate_squad_status() -> void:
	if mission_result >= 0:
		return
	if session != null:
		# The mission is lost only when every world's operatives are down (D-017).
		session.squad_changed()
		return
	if players_container == null or players_container.get_child_count() == 0:
		return
	for body: Node in players_container.get_children():
		var operative := body as PlayerController3D
		if operative != null and operative.health_component != null:
			if not neutralized_players.get(operative.peer_id, false) and not operative.health_component.is_dead and not operative.health_component.is_downed:
				return
	_finish_mission(false)


## Whether this peer draws and hears this world. A world that is not presented is hidden,
## silent and has no HUD or active environment, but keeps simulating: physics, navigation,
## AI and replication are untouched. The host runs both worlds and presents one.
func set_presented(on: bool) -> void:
	is_presented = on
	visible = on
	if hud != null:
		hud.visible = on
		hud.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	# Only one environment can apply to the view: a hidden world gives its own up.
	for node in find_children("*", "WorldEnvironment", true, false):
		var holder := node as WorldEnvironment
		if on and holder.has_meta(&"presented_environment"):
			holder.environment = holder.get_meta(&"presented_environment") as Environment
			holder.remove_meta(&"presented_environment")
		elif not on and holder.environment != null:
			holder.set_meta(&"presented_environment", holder.environment)
			holder.environment = null


func _on_player_extracted(player: Node) -> void:
	if not multiplayer.is_server():
		return
	if session != null and session.has_method(&"travel_player") and session.worlds.size() > 1:
		session.travel_player(player as PlayerController3D, self)
		return
	var operative := player as PlayerController3D
	if operative != null and mission_id == SGCNetworkManager.MISSION_SGC_DEFENSE:
		evacuated_peers[operative.peer_id] = true
	conclude(true)


func get_defense_emergency_brief() -> Dictionary:
	var diff_idx: int = int(wave_manager.difficulty) if wave_manager != null else 0
	var target_waves: int = wave_manager.target_activations if wave_manager != null else 3
	var cleared_waves: int = wave_manager.completed_incursions if wave_manager != null else 0
	var rom_done: bool = wave_manager.computer_upgraded if wave_manager != null else false
	var iris_done: bool = wave_manager.iris_repaired_under_fire if wave_manager != null else false
	var tier_label: String = MissionDifficulty.tier_name(diff_idx)
	var bring_back: String = "Hold Cheyenne Mountain against escalating endless Jaffa breaches (%d/%d min waves cleared for evac) — keep hostiles out of the Control Room and corridors, or evacuate to %s." % [
		cleared_waves, target_waves, SGC_DEFENSE_EVAC_TARGET_CODE
	]
	if diff_idx == 1:
		bring_back = "Hold %d+ escalating waves (%d/%d), keep Control Room secure, install clean Lab ROM into the dialing computer (%s), and evacuate to %s (or keep fighting)." % [
			target_waves, cleared_waves, target_waves, "DONE" if rom_done else "REQUIRED", SGC_DEFENSE_EVAC_TARGET_CODE
		]
	elif diff_idx >= 2:
		bring_back = "Hold %d+ escalating waves (%d/%d), prevent base takeover, install Lab ROM (%s), repair Gate Room Trinium Iris under fire (%s), and evacuate to %s (or hold endless)." % [
			target_waves, cleared_waves, target_waves, "DONE" if rom_done else "REQUIRED", "DONE" if iris_done else "REQUIRED", SGC_DEFENSE_EVAC_TARGET_CODE
		]
	return {
		"title": "SGC EMERGENCY DIRECTIVE — ENDLESS FOOTHOLD DEFENSE (%s)" % tier_label.to_upper(),
		"target_code": SGC_DEFENSE_EVAC_TARGET_CODE,
		"what_happened": "Continuous unscheduled inbound Stargate breaches detected on Sublevel 28; Jaffa strike waves are pushing to overtake the Gate Room, Control Room, and SGC corridors.",
		"must_bring_back": bring_back,
		"unknowns": "How deep endless assault waves (Officers, Grenadiers, Shock Heavies, System Lords) will push before Control Room and Sublevel 28 are overrun.",
		"precautions": "Gear up immediately at Level 28 Armoury. Airmen provide suppressive bursts and revives, but operatives must hold the main line and reclaim any breached sectors.",
		"how_to_return": "Once %d incursions are repelled%s and the Control Room is clear of hostiles, dial Alpha Site (%s) to evacuate (or hold endless waves for total eliminations)." % [
			target_waves,
			" and Tier systems restored" if diff_idx > 0 else "",
			SGC_DEFENSE_EVAC_TARGET_CODE
		],
		"completed_incursions": cleared_waves,
		"target_incursions": target_waves,
		"computer_upgraded": rom_done,
		"iris_repaired_under_fire": iris_done,
		"difficulty": diff_idx,
		"route_cue": "Armoury ready | Repel waves (%d/%d) | Evacuate -> %s" % [cleared_waves, target_waves, SGC_DEFENSE_EVAC_TARGET_CODE],
	}


func _build_defense_debrief(victory: bool) -> Dictionary:
	var evac_names: Array[String] = []
	var lost_names: Array[String] = []
	if players_container != null:
		var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
		for body: Node in players_container.get_children():
			var op := body as PlayerController3D
			if op == null:
				continue
			var callsign: String = op.player_callsign.strip_edges()
			if net != null and net.peers.has(op.peer_id):
				var p_name: String = str((net.peers[op.peer_id] as Dictionary).get("name", "")).strip_edges()
				if not p_name.is_empty():
					callsign = p_name
			if callsign.is_empty():
				callsign = "OPERATIVE %d" % op.peer_id
			var hc: HealthComponent = op.health_component
			var standing: bool = hc != null and not hc.is_dead and not hc.is_downed and not bool(neutralized_players.get(op.peer_id, false))
			if victory and standing:
				evac_names.append(callsign)
			else:
				lost_names.append(callsign)
	var evac_str: String = "NONE" if evac_names.is_empty() else "%d (%s)" % [evac_names.size(), ", ".join(evac_names)]
	var lost_str: String = "NONE" if lost_names.is_empty() else "%d (%s)" % [lost_names.size(), ", ".join(lost_names)]
	var cleared: int = wave_manager.completed_incursions if wave_manager != null else 0
	var target_w: int = wave_manager.target_activations if wave_manager != null else 3
	var rom_done: bool = wave_manager.computer_upgraded if wave_manager != null else false
	var iris_done: bool = wave_manager.iris_repaired_under_fire if wave_manager != null else false
	var overrun_fail: bool = wave_manager.base_overrun_failed if wave_manager != null else false
	var peak_comp_pct: int = int(round((wave_manager.peak_base_compromise if wave_manager != null else 0.0) * 100.0))
	var kills_val: int = hud.total_kills if hud != null else 0
	if wave_manager != null:
		kills_val = maxi(kills_val, wave_manager.total_hostiles_eliminated)
		kills_val = maxi(kills_val, wave_manager.counted_deaths.size())
	var obj_line: String = "INCURSIONS REPELLED: %d / %d" % [cleared, target_w]
	if cleared > target_w:
		obj_line += " (ENDLESS)"
	if peak_comp_pct > 0:
		obj_line += " | PEAK COMPROMISE: %d%%" % peak_comp_pct
	if rom_done:
		obj_line += " | LAB ROM: UPGRADED"
	if iris_done:
		obj_line += " | IRIS: REPAIRED"
	var evidence: Array[String] = []
	if victory:
		evidence.append("Outbound Evacuation Confirmed -> %s" % SGC_DEFENSE_EVAC_TARGET_CODE)
		evidence.append("Foothold Endless Breach Survived (%d Waves / %d Hostiles)" % [cleared, kills_val])
		if rom_done:
			evidence.append("Clean Lab Dialing ROM Installed Under Fire")
		if iris_done:
			evidence.append("Trinium Iris Servo Control Restored")
	else:
		evidence.append("NONE — SGC Sublevel 28 overrun (%d%% compromise) before evacuation" % peak_comp_pct)
	var impact: String = (
		"Standing squad evacuated safely to %s; SGC Counter-Breach & Base Recovery authorized as follow-up once Sublevel 28 clears." % SGC_DEFENSE_EVAC_TARGET_CODE
		if victory
		else "SGC Sublevel 28 compromised before evacuation to %s; re-brief emergency foothold defense and retry." % SGC_DEFENSE_EVAC_TARGET_CODE
	)
	return {
		"is_defense_evacuation": true,
		"title": (
			"EVACUATION TO ALPHA SITE SUCCESSFUL"
			if victory
			else ("MISSION FAILED - SGC OVERRUN (BASE COMPROMISED)" if overrun_fail else "MISSION FAILED - SGC OVERRUN")
		),
		"subtitle": (
			"AUTHORIZED OUTBOUND EVACUATION COMPLETE — DESTINATION: %s" % SGC_DEFENSE_EVAC_TARGET_CODE
			if victory
			else (
				"CONTROL ROOM & SUBLEVEL 28 OVERRUN (%d%% COMPROMISE) — WAVES CLEARED: %d" % [peak_comp_pct, cleared]
				if overrun_fail
				else "SGC LEVEL 28 OVERRUN — OUTBOUND EVACUATION TO %s FAILED" % SGC_DEFENSE_EVAC_TARGET_CODE
			)
		),
		"evacuation_destination": SGC_DEFENSE_EVAC_TARGET_CODE,
		"evacuated_operatives": evac_names,
		"lost_operatives": lost_names,
		"objectives": obj_line,
		"squad": "EVACUATED TO P4X-650: %s | LOST AT SGC: %s" % [evac_str, lost_str],
		"status": (
			"STATUS: EVACUATED TO %s — ALL SURVIVORS CLEAR" % SGC_DEFENSE_EVAC_TARGET_CODE
			if victory
			else "STATUS: SGC LEVEL 28 OVERRUN — EVACUATION FAILED"
		),
		"evidence_recovered": evidence,
		"next_assignment_impact": impact,
		"kill_count": kills_val,
		"leave": "RETURN TO SGC BRIEFING",
	}


@rpc("authority", "call_local", "reliable")
func sync_defense_debrief(debrief: Dictionary) -> void:
	defense_debrief = debrief.duplicate(true)
	if hud != null and mission_result >= 0 and not defense_debrief.is_empty():
		hud.set_debrief(defense_debrief)


func _on_gate_travel_blocked(player: Node, reason: String) -> void:
	if not multiplayer.is_server():
		return
	var operative := player as PlayerController3D
	if operative == null:
		return
	if multiplayer.has_multiplayer_peer() and operative.controller_peer() != multiplayer.get_unique_id() and multiplayer.get_peers().has(operative.controller_peer()):
		sync_gate_travel_blocked.rpc_id(operative.controller_peer(), reason)
	else:
		sync_gate_travel_blocked(reason)


@rpc("authority", "call_remote", "reliable")
func sync_gate_travel_blocked(reason: String) -> void:
	if hud != null and not hud.is_mission_ended and not reason.is_empty():
		hud.show_squad_order_toast(reason, 3.0)


func _on_gate_iris_state_changed(closed: bool) -> void:
	if hud != null and not hud.is_mission_ended and is_presented:
		hud.show_squad_order_toast(
			"SGC TRINIUM IRIS CLOSED" if closed else "SGC TRINIUM IRIS OPENED",
			2.5
		)


func return_spawn_position(peer_id: int) -> Vector3:
	if has_node("BunkerGeometry/StargatePlatform"):
		var lane: float = float(posmod(peer_id, 3) - 1) * 0.8
		return global_transform * Vector3(lane, 2.05, -9.5)
	if spawns_container != null and spawns_container.get_child_count() > 0:
		var points: Array[Node] = spawns_container.get_children()
		return (points[posmod(peer_id, points.size())] as Node3D).global_position
	return global_position


func _finish_mission(victory: bool) -> void:
	if mission_result >= 0:
		return
	if session == null and mission_id == SGCNetworkManager.MISSION_SGC_DEFENSE and multiplayer.is_server():
		defense_debrief = _build_defense_debrief(victory)
		SGCNetworkManager.mission_rpc(self, &"sync_defense_debrief", [defense_debrief])
	sync_mission_result(victory)
	if session == null and mission_id == SGCNetworkManager.MISSION_SGC_DEFENSE and not defense_debrief.is_empty():
		sync_defense_debrief(defense_debrief)
	if wave_manager != null:
		wave_manager.end_mission()
	elif stargate_mesh != null and multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		stargate_mesh.close_wormhole()
	# A peer that is still loading receives the result in its room snapshot instead.
	SGCNetworkManager.mission_rpc(self, &"sync_mission_result", [victory])


@rpc("authority", "call_local", "reliable")
func sync_mission_result(victory: bool) -> void:
	if mission_result >= 0:
		return
	mission_result = 1 if victory else 0
	if wave_manager != null:
		wave_manager.mission_ended = true
	_stop_world_combat()
	if hud != null:
		if victory:
			hud.show_victory()
		else:
			hud.show_defeat()
		if session != null:
			var existing_debrief: Variant = session.get(&"last_debrief")
			if existing_debrief is Dictionary and not (existing_debrief as Dictionary).is_empty():
				var debrief_dict: Dictionary = existing_debrief as Dictionary
				if debrief_dict.has("kill_count"):
					hud.total_kills = int(debrief_dict["kill_count"])
				if debrief_dict.has("duration_seconds"):
					hud.mission_seconds = float(debrief_dict["duration_seconds"])
				hud.set_debrief(debrief_dict)
		elif not defense_debrief.is_empty():
			if defense_debrief.has("kill_count"):
				hud.total_kills = int(defense_debrief["kill_count"])
			hud.set_debrief(defense_debrief)


func _stop_world_combat() -> void:
	for container: Node in [players_container, get_node_or_null("Enemies"), allies_container]:
		if container != null:
			for actor: Node in container.get_children():
				_stop_combatant(actor)
	for node: Node in MissionWorld.in_group(self, &"turret"):
		if node is DeployableTurret and MissionWorld.of(node) == self:
			node.stand_down()
	for node: Node in MissionWorld.in_group(self, &"plasma_bolt"):
		if node is PlasmaBolt and node.mission_world == self:
			node.stand_down()
	for node: Node in MissionWorld.in_group(self, &"aerial_hostiles"):
		if MissionWorld.of(node) == self and node.has_method(&"stand_down"):
			node.call(&"stand_down")
	for node: Node in MissionWorld.in_group(self, &"glider_transponder"):
		if MissionWorld.of(node) == self and node.has_method(&"stand_down"):
			node.call(&"stand_down")
	for node: Node in MissionWorld.in_group(self, &"shock_grenade"):
		if node.has_method(&"stand_down") and MissionWorld.of(node) == self:
			node.call(&"stand_down")
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		for item: Node in $FieldKitDeployments.get_children():
			if item is C4Satchel or item is ClaymoreMine or item is ThrownKnife or item is GoauldShockGrenade:
				item.queue_free()


func _on_combatant_entered(actor: Node) -> void:
	if mission_result >= 0:
		# Freeze health and physics immediately so same-frame post-result checks see both
		# frozen=true and physics stopped before deferred stand_down() cleans up weapons/turrets.
		if actor is JaffaAI or actor is SGCAirmanAIScript or actor is PlayerController3D or actor.is_in_group(&"mission_survivor"):
			var health := actor.get_node_or_null("HealthComponent") as HealthComponent
			if health != null:
				health.frozen = true
			actor.set_physics_process(false)
		# The spawner can deliver the actor after the result snapshot. Its child health
		# and visuals are initialized before the deferred stop runs.
		_stop_combatant.call_deferred(actor)


func _stop_combatant(actor: Node) -> void:
	if not is_instance_valid(actor) or not actor.is_inside_tree():
		return
	if actor is JaffaAI or actor is SGCAirmanAIScript or actor is PlayerController3D or actor.is_in_group(&"mission_survivor"):
		var health := actor.get_node_or_null("HealthComponent") as HealthComponent
		if health != null:
			health.frozen = true
		if actor.has_method(&"stand_down"):
			actor.call(&"stand_down")


func toggle_blast_doors() -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.has_multiplayer_peer():
		sync_blast_doors.rpc(not is_blast_doors_closed)
	else:
		sync_blast_doors(not is_blast_doors_closed)


@rpc("authority", "call_local", "reliable")
func sync_blast_doors(closed: bool) -> void:
	if is_animating_doors:
		return
	is_blast_doors_closed = closed
	is_animating_doors = true
	blast_doors_toggled.emit(is_blast_doors_closed)

	var target_lx := -1.5 if is_blast_doors_closed else -4.8
	var target_rx := 1.5 if is_blast_doors_closed else 4.8

	# Side doors (West & East) target X relative to their local door frames:
	# Retracted (open): -2.8 and 2.8; Closed (sealed): -0.9 and 0.9
	var side_lx := -0.9 if is_blast_doors_closed else -2.8
	var side_rx := 0.9 if is_blast_doors_closed else 2.8

	if console_light != null:
		console_light.light_color = Color(1.0, 0.2, 0.2) if is_blast_doors_closed else Color(0.2, 0.9, 0.3)

	var tween := create_tween()
	if door_left != null and door_right != null:
		tween.tween_property(door_left, "position:x", target_lx, 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		tween.parallel().tween_property(door_right, "position:x", target_rx, 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)

	# Animate West Blast Door
	var west_door_n := get_node_or_null("BlastDoorsWest/BlastDoorNorth") as CSGBox3D
	var west_door_s := get_node_or_null("BlastDoorsWest/BlastDoorSouth") as CSGBox3D
	var west_light := get_node_or_null("BlastDoorsWest/BlastDoorConsole/ConsoleLight") as OmniLight3D
	if west_door_n != null and west_door_s != null:
		tween.parallel().tween_property(west_door_n, "position:x", side_lx, 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		tween.parallel().tween_property(west_door_s, "position:x", side_rx, 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	if west_light != null:
		west_light.light_color = Color(1.0, 0.2, 0.2) if is_blast_doors_closed else Color(0.2, 0.9, 0.3)

	# Animate East Blast Door
	var east_door_n := get_node_or_null("BlastDoorsEast/BlastDoorNorth") as CSGBox3D
	var east_door_s := get_node_or_null("BlastDoorsEast/BlastDoorSouth") as CSGBox3D
	var east_light := get_node_or_null("BlastDoorsEast/BlastDoorConsole/ConsoleLight") as OmniLight3D
	if east_door_n != null and east_door_s != null:
		tween.parallel().tween_property(east_door_n, "position:x", side_lx, 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		tween.parallel().tween_property(east_door_s, "position:x", side_rx, 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	if east_light != null:
		east_light.light_color = Color(1.0, 0.2, 0.2) if is_blast_doors_closed else Color(0.2, 0.9, 0.3)

	_play_door_sfx()

	tween.tween_callback(func() -> void:
		is_animating_doors = false
		print("GateRoom: All SGC Blast doors %s." % ("SEALED" if is_blast_doors_closed else "OPENED"))
	)


func _play_door_sfx() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if ResourceLoader.exists("res://audio/sfx_door_hydraulic.wav"):
		var audio := AudioStreamPlayer3D.new()
		audio.bus = &"SFX"
		audio.stream = load("res://audio/sfx_door_hydraulic.wav")
		audio.max_distance = 60.0
		audio.unit_size = 14.0
		add_child(audio)
		audio.global_position = Vector3(0, 2.5, 22.0)
		audio.finished.connect(audio.queue_free)
		audio.play()


func toggle_observation_shutters(force_closed: Variant = null) -> void:
	if not multiplayer.is_server():
		return
	var closed: bool = force_closed if force_closed is bool else not is_observation_shutters_closed
	if multiplayer.has_multiplayer_peer():
		sync_observation_shutters.rpc(closed)
	else:
		sync_observation_shutters(closed)


@rpc("authority", "call_local", "reliable")
func sync_observation_shutters(force_closed: bool) -> void:
	if is_animating_observation_shutters:
		return

	var target_state: bool = not is_observation_shutters_closed
	if force_closed != null and force_closed is bool:
		if is_observation_shutters_closed == (force_closed as bool):
			return
		target_state = force_closed as bool

	is_observation_shutters_closed = target_state
	is_animating_observation_shutters = true
	observation_shutters_toggled.emit(is_observation_shutters_closed)

	# Target Y: 7.35m when lowered (closed over glass), 10.75m when retracted (open above ceiling)
	var target_y: float = 7.4 if is_observation_shutters_closed else 10.1

	var shutters: CSGBox3D = find_child("BriefingBlastShutters", true, false) as CSGBox3D
	var tween: Tween = create_tween()
	if shutters != null:
		tween.tween_property(shutters, "position:y", target_y, 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)

	_play_door_sfx()

	tween.tween_callback(func() -> void:
		is_animating_observation_shutters = false
		print("GateRoom: Observation Lounge blast shutters %s." % ("LOWERED (SEALED)" if is_observation_shutters_closed else "RAISED (OPEN)"))
	)


func _is_sgc_expedition_active() -> bool:
	if session != null and session.has_method(&"is_sgc_expedition_enabled"):
		return bool(session.call(&"is_sgc_expedition_enabled"))
	var net_chk: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net_chk == null or net_chk.selected_mission_id not in [
		SGCNetworkManager.MISSION_TRAVEL_INFILTRATION,
		SGCNetworkManager.MISSION_TRAVEL_OFFWORLD_VILLAGE,
		SGCNetworkManager.MISSION_TRAVEL_ALPHA_SITE_RESCUE,
		SGCNetworkManager.MISSION_TRAVEL_MOTHERSHIP,
		SGCNetworkManager.MISSION_MOTHERSHIP_OBJECTIVE,
		SGCNetworkManager.MISSION_TRAVEL_DOMINION_HATAK,
		SGCNetworkManager.MISSION_DRAFT_OPERATION,
	]:
		return false
	var campaign_mgr: Node = _campaign_manager if is_instance_valid(_campaign_manager) else get_node_or_null("/root/CampaignManager")
	if campaign_mgr != null and bool(campaign_mgr.get("is_campaign_active")):
		return false
	return mission_id == SGCNetworkManager.MISSION_SGC_UAT


func _active_spawn_points() -> Array[Node]:
	var campaign_mgr: Node = _campaign_manager if is_instance_valid(_campaign_manager) else get_node_or_null("/root/CampaignManager")
	var in_campaign_sgc: bool = (
		mission_id == SGCNetworkManager.MISSION_SGC_UAT
		and campaign_mgr != null
		and bool(campaign_mgr.get("is_campaign_active"))
	)
	if _is_sgc_expedition_active() or in_campaign_sgc:
		var brief_spawns := find_child("BriefingSpawns", true, false)
		if brief_spawns != null and brief_spawns.get_child_count() > 0:
			return brief_spawns.get_children()
	return spawns_container.get_children() if spawns_container != null else []


func _is_travel_mission_selected() -> bool:
	var net_chk: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net_chk == null or net_chk.selected_mission_id == SGCNetworkManager.MISSION_TWO_WORLDS_DEV:
		return false
	var entry: Dictionary = SGCNetworkManager.MISSIONS.get(net_chk.selected_mission_id, {}) as Dictionary
	return entry.has("site")


func _update_home_briefing_hud() -> void:
	if hud == null or _gate_exiting or not is_inside_tree() or mission_id != SGCNetworkManager.MISSION_SGC_UAT or mission_result >= 0:
		return
	var campaign_mgr: Node = _campaign_manager if is_instance_valid(_campaign_manager) else get_node_or_null("/root/CampaignManager")
	if campaign_mgr != null and bool(campaign_mgr.get("is_campaign_active")):
		var stage_idx: int = int(campaign_mgr.get("current_stage_index"))
		var camp_res: Variant = campaign_mgr.get("active_campaign")
		var stage_total: int = int(camp_res.stage_count()) if camp_res != null else 3
		var camp_title: String = str(camp_res.title).to_upper() if camp_res != null else "OPERATION HA'TAK STRIKE"
		var stage_data: Dictionary = campaign_mgr.call(&"get_current_stage") as Dictionary
		var stage_title: String = str(stage_data.get("stage_title", "Stage %d" % (stage_idx + 1)))
		var deploy_brief: String = str(stage_data.get("hud_deployment_brief", ""))
		if deploy_brief.is_empty():
			var intel_desc: String = str(stage_data.get("intel_unlocked_description", "OBJECTIVE INTEL"))
			deploy_brief = "STAGE %d/%d %s: %s — DIAL AT CONTROL ROOM (BRIEFING: LVL 27)" % [
				stage_idx + 1, stage_total, stage_title.to_upper(), intel_desc.to_upper()
			]
		hud.set_mission_banner(
			"%s — STAGE %d/%d" % [camp_title, stage_idx + 1, stage_total],
			"%s | BRIEFING TERMINAL: LVL 27" % stage_title.to_upper()
		)
		hud.update_objective(deploy_brief, Color(0.4, 0.9, 1.0))
		return
	if _is_sgc_expedition_active():
		var phase: int = int(session.get(&"expedition_phase")) if session != null else 0
		var brief_info: Dictionary = session.call(&"get_expedition_brief") as Dictionary if session != null and session.has_method(&"get_expedition_brief") else {}
		var is_draft: bool = bool(brief_info.get("draft_only", false))
		var op_title: String = str(brief_info.get("title", "OPERATION OUTPOST RECON")).to_upper()
		var op_prefix: String = "SGC DRAFT EXPEDITION" if is_draft else "SGC EXPEDITION"
		match phase:
			0: # AWAITING_ORDERS
				hud.set_mission_banner("%s — %s" % [op_prefix, op_title], "ORDERS PENDING | LEVEL 27 BRIEFING ROOM")
				hud.update_objective("LEVEL 27 BRIEFING TERMINAL: REVIEW BRIEF & AUTHORIZE ORDERS ([TAB] RECAP)", Color(1.0, 0.82, 0.25))
			1: # ORDERS_AUTHORIZED
				hud.set_mission_banner("%s — ORDERS AUTHORIZED" % op_prefix, "ARMOURY PREP & CONTROL ROOM DIAL | LVL 28")
				hud.update_objective("ORDERS AUTHORIZED: KIT UP AT LVL 28 ARMOURY & DIAL STARGATE AT CONTROL ROOM ([TAB] RECAP)", Color(0.4, 0.9, 1.0))
			2: # DEPLOYED
				hud.set_mission_banner("%s — AWAY TEAM DEPLOYED" % op_prefix, "STARGATE OPERATIONS ACTIVE")
				hud.update_objective("AWAY TEAM OFFWORLD — SUPPORT FROM SGC OR CROSS RAMP TO JOIN ([TAB] RECAP)", Color(0.35, 0.95, 0.65))
			3: # DEBRIEF_READY
				hud.set_mission_banner("%s — RETURNED TO EARTH" % op_prefix, "DEBRIEF READY | LEVEL 27 BRIEFING ROOM")
				hud.update_objective("RETURNED TO SGC — WALK TO LEVEL 27 BRIEFING TERMINAL FOR DEBRIEF ([TAB] RECAP)", Color(0.3, 1.0, 0.5))
		return
	if _is_travel_mission_selected():
		var net_chk: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
		var target_id: String = net_chk.selected_mission_id if net_chk != null else mission_id
		var m_title: String = str(SGCNetworkManager.MISSIONS.get(target_id, {}).get("name", "OFFWORLD DEPLOYMENT")).to_upper()
		hud.set_mission_banner("SGC EMBARKATION — %s" % m_title, "STARGATE STANDBY | CONTROL ROOM: MEZZANINE")
		hud.update_objective("TRAVEL MISSION: DIAL STARGATE AT CONTROL ROOM TO DEPLOY AWAY TEAM", Color(0.4, 0.9, 1.0))
	else:
		hud.set_mission_banner("SGC FREE ROAM — SUBLEVELS 28 / 27 / 26", "NO HOSTILE ACTIVATION")
		hud.update_objective("UAT BASE: EXPLORE SUBLEVELS 28 / 27 / 26 — NO HOSTILE ACTIVATION", Color(0.4, 0.9, 1.0))


func _start_foothold_defense() -> void:
	if mission_result >= 0 or _defense_staging_started:
		return
	if mission_id == SGCNetworkManager.MISSION_SGC_UAT:
		_update_home_briefing_hud()
		return
	if wave_manager == null or wave_manager.mission_ended or wave_manager.defense_started:
		return
	_defense_staging_started = true
	print("GateRoom: STAGING PHASE: Operatives resupply at Armory before incursion...")
	if hud != null:
		hud.set_mission_banner("SGC EMERGENCY — FOOTHOLD STAGING", "INCURSIONS: 0 / %d | ARMOURY OPEN | EVAC -> %s" % [wave_manager.target_activations, SGC_DEFENSE_EVAC_TARGET_CODE])
		hud.update_objective("EMERGENCY BRIEFING ([TAB]): GEAR UP AT LVL 28 ARMOURY — REPEL %d INCURSIONS & EVACUATE TO ALPHA SITE" % wave_manager.target_activations, Color(0.4, 0.9, 1.0))

	# Fair staging period for operatives to gather munitions in Armory before Red Alert
	var staging_s: float = 10.0 if (wave_manager != null and wave_manager.difficulty == WaveManager.DifficultyTier.EASY) else 7.5
	var timer := get_tree().create_timer(staging_s)
	timer.timeout.connect(func() -> void:
		if not is_instance_valid(self):
			return
		_trigger_base_scramble()
	)


func _trigger_base_scramble() -> void:
	if not is_inside_tree() or is_queued_for_deletion() or mission_result >= 0:
		return
	if mission_id == SGCNetworkManager.MISSION_SGC_UAT or wave_manager == null or wave_manager.mission_ended or wave_manager.defense_started:
		return
	print("GateRoom: KLAXON SOUNDS! RED ALERT! UNSCHEDULED OFFWORLD ACTIVATION!")
	set_emergency_lights(true)

	# Automatically seal observation lounge blast shutters on red alert klaxon
	if not is_observation_shutters_closed:
		toggle_observation_shutters(true)

	# Scramble Airmen to Gate Room
	if allies_container != null:
		for child in allies_container.get_children():
			var airman := child as SGCAirmanAIScript
			if airman != null:
				airman.scramble_to_gate_room()

	if wave_manager != null and is_instance_valid(wave_manager):
		wave_manager.start_wave_defense()


func _spawn_all_players() -> void:
	if _squad().active():
		var points := _active_spawn_points()
		for index in range(4):
			var id := -index - 1
			if not hosts_peer(id): continue
			var spot := points[index % points.size()] as Node3D
			_spawn_player(id, SquadCatalog.member(str(_squad().slot(index).member_id)).archetype, spot.global_position, spot.global_rotation.y if _is_sgc_expedition_active() else 0.0)
		return
	var spawn_points: Array[Node] = _active_spawn_points()
	var spawn_index: int = 0
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager

	# Spawn host player first (if not dedicated server)
	if (net == null or not net.is_dedicated_server) and hosts_peer(1):
		var host_class: String = SGCNetworkManager.CLASS_SG3_HEAVY
		if net != null and net.peers.has(1):
			host_class = net.peers[1].get("class_id", net.selected_class_id)
		var host_sp: Node3D = spawn_points[spawn_index % spawn_points.size()] as Node3D
		_spawn_player(1, host_class, host_sp.global_position, host_sp.global_rotation.y if _is_sgc_expedition_active() else 0.0)
		spawn_index += 1

	# Spawn connected client peers
	if net != null:
		for peer_id: int in net.peers:
			if peer_id == 1 or not net.mission_ready_peers.has(peer_id) or not hosts_peer(peer_id):
				continue
			var peer_data: Dictionary = net.peers[peer_id]
			var p_class: String = peer_data.get("class_id", SGCNetworkManager.CLASS_SG3_HEAVY)
			var peer_sp: Node3D = spawn_points[spawn_index % spawn_points.size()] as Node3D
			_spawn_player(peer_id, p_class, peer_sp.global_position, peer_sp.global_rotation.y if _is_sgc_expedition_active() else 0.0)
			if session != null and session.has_method(&"on_peer_joined_expedition"):
				session.call(&"on_peer_joined_expedition", peer_id)
			spawn_index += 1


func _spawn_player(peer_id: int, p_class_id: String, spawn_pos: Vector3, spawn_yaw: float = 0.0) -> void:
	if players_container.has_node(str(peer_id)):
		return
	var player_scene := load(PLAYER_SCENE_PATH) as PackedScene
	if player_scene == null:
		push_error("GateRoom: Failed to load player scene at %s" % PLAYER_SCENE_PATH)
		return

	var player_instance := player_scene.instantiate() as PlayerController3D
	player_instance.name = str(peer_id)
	player_instance.position = MissionWorld.local(players_container, spawn_pos)
	if absf(spawn_yaw) > 0.001:
		player_instance.rotation.y = spawn_yaw
	player_instance.class_id = p_class_id

	players_container.add_child(player_instance, true)
	var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
	if campaign_mgr != null and bool(campaign_mgr.get("is_campaign_active")):
		var has_carried: bool = (
			bool(campaign_mgr.call(&"has_carryover_for_player", player_instance))
			if campaign_mgr.has_method(&"has_carryover_for_player")
			else (campaign_mgr.has_method(&"has_carryover") and bool(campaign_mgr.call(&"has_carryover", peer_id)))
		)
		if has_carried:
			campaign_mgr.call(&"apply_carryover", player_instance)
	if session != null and session.has_method(&"record_participant"):
		var label: String = player_instance.player_callsign
		if label == "OPERATIVE" and peer_id != 1:
			label = "OPERATIVE %d" % peer_id
		session.call(&"record_participant", peer_id, p_class_id, label)
	print("GateRoom: Spawned player %d (%s) at %s" % [peer_id, p_class_id, str(spawn_pos)])


func _on_peer_connected_during_mission(peer_id: int) -> void:
	if not multiplayer.is_server() or players_container.has_node(str(peer_id)) or not multiplayer.get_peers().has(peer_id):
		return
	if not hosts_peer(peer_id):
		return
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net == null or not net.peers.has(peer_id):
		# Registration and scene-ready messages may cross on the first connection.
		return
	# Let existing operatives across all session worlds replicate and drain their snapshot
	# requests before spawning the new operative (whose arrival signals client readiness).
	var worlds_to_check: Array[Node] = []
	if session != null:
		for w: Node in session.worlds:
			worlds_to_check.append(w)
	else:
		worlds_to_check.append(self)
	var had_existing_players: bool = false
	_poll_waiters += 1
	set_physics_process(true)
	# Ensure server worlds have finished baking (and created ExteriorDoor_* nodes) before
	# pushing authoritative door snapshots to the already-baked joining peer.
	for world: Node in worlds_to_check:
		if not is_instance_valid(world) or not world.is_inside_tree():
			continue
		for sub_name: String in ["Level", "Exterior"]:
			var sub_node: Node = world.get_node_or_null(sub_name)
			if sub_node == null:
				continue
			while not bool(sub_node.get(&"bake_finished")) and not bool(sub_node.get(&"ready_for_navigation")):
				var errs: Variant = sub_node.get(&"last_errors")
				var has_errs: bool = errs is PackedStringArray and not (errs as PackedStringArray).is_empty()
				var tracks_bake_finished: bool = sub_node.get(&"bake_finished") != null
				if (not tracks_bake_finished and has_errs) or not sub_node.has_signal(&"navigation_ready"):
					break
				await _poll_tick
				if (
					_gate_exiting
					or not is_inside_tree()
					or is_queued_for_deletion()
					or multiplayer == null
					or not multiplayer.has_multiplayer_peer()
					or not multiplayer.is_server()
					or not is_instance_valid(net)
					or not net.is_in_active_session()
					or not net.mission_started
					or net.restart_pending
					or not net.mission_ready_peers.has(peer_id)
					or not net.peers.has(peer_id)
					or not multiplayer.get_peers().has(peer_id)
					or players_container.has_node(str(peer_id))
					or not hosts_peer(peer_id)
					or not is_instance_valid(world)
					or not world.is_inside_tree()
					or not is_instance_valid(sub_node)
					or not sub_node.is_inside_tree()
				):
					worlds_to_check.clear()
					_poll_waiters = maxi(0, _poll_waiters - 1)
					if _poll_waiters == 0:
						set_physics_process(false)
					return
		var level_node: Node = world.get_node_or_null("Level")
		if level_node == null:
			continue
		var door_stack: Array[Node] = level_node.get_children()
		while not door_stack.is_empty():
			var cur: Node = door_stack.pop_back()
			if cur is ModularDoor:
				var door := cur as ModularDoor
				door.sync_security_state.rpc_id(peer_id, door.is_open, door.locked)
			for child: Node in cur.get_children():
				door_stack.append(child)
	for _frame: int in range(30):
		var waiting_replica: bool = false
		for world: Node in worlds_to_check:
			if not is_instance_valid(world) or not world.is_inside_tree():
				continue
			var world_players: Node = world.get(&"players_container") as Node
			if world_players == null:
				world_players = world.get_node_or_null("Players")
			if world_players == null:
				continue
			for child: Node in world_players.get_children():
				if not is_instance_valid(child) or child.is_queued_for_deletion():
					continue
				var hc: Node = child.get_node_or_null("HealthComponent")
				if hc == null:
					continue
				had_existing_players = true
				var replicas: Variant = hc.get(&"replica_peers")
				if replicas is Dictionary and not (replicas as Dictionary).has(peer_id):
					waiting_replica = true
					break
			if waiting_replica:
				break
		if not waiting_replica:
			break
		await _poll_tick
		if (
			_gate_exiting
			or not is_inside_tree()
			or is_queued_for_deletion()
			or multiplayer == null
			or not multiplayer.has_multiplayer_peer()
			or not multiplayer.is_server()
		):
			worlds_to_check.clear()
			_poll_waiters = maxi(0, _poll_waiters - 1)
			if _poll_waiters == 0:
				set_physics_process(false)
			return
		if (
			not is_instance_valid(net)
			or not net.is_in_active_session()
			or not net.mission_started
			or net.restart_pending
			or not net.mission_ready_peers.has(peer_id)
			or not net.peers.has(peer_id)
			or not multiplayer.get_peers().has(peer_id)
			or players_container.has_node(str(peer_id))
			or not hosts_peer(peer_id)
		):
			worlds_to_check.clear()
			_poll_waiters = maxi(0, _poll_waiters - 1)
			if _poll_waiters == 0:
				set_physics_process(false)
			return
	worlds_to_check.clear()
	if had_existing_players:
		for _extra: int in range(2):
			await _poll_tick
			if (
				_gate_exiting
				or not is_inside_tree()
				or is_queued_for_deletion()
				or multiplayer == null
				or not multiplayer.has_multiplayer_peer()
				or not multiplayer.is_server()
			):
				_poll_waiters = maxi(0, _poll_waiters - 1)
				if _poll_waiters == 0:
					set_physics_process(false)
				return
			if (
				not is_instance_valid(net)
				or not net.is_in_active_session()
				or not net.mission_started
				or net.restart_pending
				or not net.mission_ready_peers.has(peer_id)
				or not net.peers.has(peer_id)
				or not multiplayer.get_peers().has(peer_id)
				or players_container.has_node(str(peer_id))
				or not hosts_peer(peer_id)
			):
				_poll_waiters = maxi(0, _poll_waiters - 1)
				if _poll_waiters == 0:
					set_physics_process(false)
				return
	_poll_waiters = maxi(0, _poll_waiters - 1)
	if _poll_waiters == 0:
		set_physics_process(false)
	var points: Array[Node] = _active_spawn_points()
	var profile: String = net.peers[peer_id].get("class_id", SGCNetworkManager.CLASS_SG3_HEAVY)
	var chosen_sp: Node3D = points[peer_id % points.size()] as Node3D
	if _squad().active():
		_squad()._apply_live_ownership()
		if session != null:
			session.sync_presentation_change.rpc_id(peer_id, session.worlds.find(self))
	else:
		_spawn_player(peer_id, profile, chosen_sp.global_position, chosen_sp.global_rotation.y if _is_sgc_expedition_active() else 0.0)
	if session != null:
		if session.has_method(&"on_peer_joined_expedition"):
			session.call(&"on_peer_joined_expedition", peer_id)
		if session.has_method(&"sync_expedition_to_peer"):
			session.call(&"sync_expedition_to_peer", peer_id)
		if session.has_method(&"sync_withdrawal_to_peer"):
			session.call(&"sync_withdrawal_to_peer", peer_id)
	if net.is_dedicated_server and wave_manager != null and not wave_manager.defense_started:
		_start_foothold_defense()


func _on_peer_disconnected(peer_id: int) -> void:
	var player_node := players_container.get_node_or_null(str(peer_id))
	if player_node != null:
		print("GateRoom: Removing disconnected player %d" % peer_id)
		players_container.remove_child(player_node)
		player_node.queue_free()
	call_deferred("_check_squad_status")


@rpc("authority", "call_remote", "unreliable")
func play_turret_fx(origin: Vector3, hit_point: Vector3, operator_id: int) -> void:
	DeployableTurret.show_turret_fx(self, origin, hit_point)
	if not multiplayer.is_server() and _squad().peer_for_operative(operator_id) == multiplayer.get_unique_id():
		var actor := players_container.get_node_or_null(str(operator_id)) as PlayerController3D
		if actor != null:
			actor.add_screen_shake(0.20)


@rpc("authority", "call_remote", "reliable")
func play_field_kit_burst(origin: Vector3, satchel: bool) -> void:
	if satchel:
		C4Satchel.show_burst(self, origin)
	else:
		ClaymoreMine.show_burst(self, origin)


@rpc("any_peer", "call_remote", "reliable")
func request_room_snapshot() -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if session != null:
		if session.has_method(&"on_peer_joined_expedition"):
			session.call(&"on_peer_joined_expedition", sender_id)
		if session.has_method(&"is_sgc_expedition_enabled") and bool(session.call(&"is_sgc_expedition_enabled")):
			session.rpc_id(sender_id, &"sync_expedition_state", session.call(&"export_expedition_payload"))
	if mission_result >= 0 and not defense_debrief.is_empty():
		sync_defense_debrief.rpc_id(sender_id, defense_debrief)
	sync_room_snapshot.rpc_id(
		sender_id,
		is_blast_doors_closed,
		is_observation_shutters_closed,
		is_emergency_active,
		mission_result,
		is_control_window_closed
	)


@rpc("authority", "call_remote", "reliable")
func sync_room_snapshot(
	doors: bool, shutters: bool, alarm: bool, result: int, control_closed: bool = false
) -> void:
	sync_control_window(control_closed)
	is_animating_doors = false
	is_animating_observation_shutters = false
	sync_blast_doors(doors)
	sync_observation_shutters(shutters)
	set_emergency_lights(alarm)
	if result >= 0:
		sync_mission_result(result == 1)


func toggle_control_window() -> void:
	if not multiplayer.is_server() or is_control_window_animating:
		return
	if multiplayer.has_multiplayer_peer():
		sync_control_window.rpc(not is_control_window_closed)
	else:
		sync_control_window(not is_control_window_closed)


@rpc("authority", "call_local", "reliable")
func sync_control_window(closed: bool) -> void:
	if is_control_window_animating or closed == is_control_window_closed:
		return
	is_control_window_closed = closed
	is_control_window_animating = true
	control_window_toggled.emit(closed)
	var shutter := find_child("ControlBlastShutters", true, false) as Node3D
	var tween := create_tween()
	if shutter != null:
		tween.tween_property(shutter, "position:y", 1.9 if closed else -0.8, 1.2)
	tween.tween_callback(func() -> void: is_control_window_animating = false)


func _setup_ambience() -> void:
	if DisplayServer.get_name() == "headless" or not ResourceLoader.exists("res://audio/amb_sgc_hum.wav"):
		return
	var stream := load("res://audio/amb_sgc_hum.wav") as AudioStreamWAV
	if stream == null:
		return
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = maxi(1, int(roundi(stream.get_length() * float(stream.mix_rate))))
	var amb := AudioStreamPlayer.new()
	amb.name = "SGCAmbience"
	amb.stream = stream
	amb.volume_db = -10.0
	if AudioServer.get_bus_index("Ambience") != -1:
		amb.bus = &"Ambience"
	amb.autoplay = true
	add_child(amb)


func _squad() -> SGCSquadManager:
	return (Engine.get_main_loop() as SceneTree).root.get_node("SquadManager") as SGCSquadManager


## Exit children in an order that keeps spawners alive until actors unregister.
## Reinsert the guard after late-created air/ally spawners: Godot 4.4.1 exits
## children by insertion order, so move_child() alone cannot establish this.
func _prepare_spawn_teardown() -> void:
	var guard := get_node_or_null("SpawnedActorTeardown")
	if guard == null:
		guard = preload("res://scripts/world/SpawnedActorTeardown.gd").new()
		guard.name = "SpawnedActorTeardown"
	else:
		guard.set("armed", false)
		remove_child(guard)
	add_child(guard)
	guard.set("armed", true)
