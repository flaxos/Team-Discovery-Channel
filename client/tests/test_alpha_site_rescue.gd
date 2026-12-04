extends SceneTree
## Sprints 46 & 47: Standalone Alpha Site Operative Rescue verification.
## Covers 2-route layout validation, MissionSurvivor contact & solo completion,
## extraction blocking until survivor arrives, leader down/disconnect handoff,
## blocked doorway alternate-route reroute + hard-block feedback, survivor loss rule,
## and clean retry reset without orphan leaks.

const MISSION := SGCNetworkManager.MISSION_ALPHA_SITE_RESCUE
const LAYOUT_PATH := "res://resources/levels/alpha_site_rescue.tres"
const DEF_PATH := "res://resources/missions/alpha_site_rescue.tres"


func _init() -> void:
	call_deferred(&"run")


func frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func _park_enemies(room: ModularMission) -> void:
	room.alert.set_physics_process(false)
	for enemy: JaffaAI in room.enemies.get_children():
		enemy.stand_down()


func _survivor_of(room: ModularMission) -> MissionSurvivor:
	return room.allies_container.get_node_or_null("Survivor1") as MissionSurvivor


func _security_doors_for(room: ModularMission, sec_id: StringName) -> Array[ModularDoor]:
	var found: Array[ModularDoor] = []
	for i: int in range(room.level.layout.connections.size()):
		var edge := room.level.layout.connections[i]
		if edge.security_id == sec_id:
			var door := room.level.get_node_or_null("Door_%03d" % i) as ModularDoor
			if door != null:
				found.append(door)
	return found


func run() -> void:
	# 1. Validate 2-route Alpha Site Rescue layout, enclosure, and MissionDefinition
	var layout: LevelLayout = load(LAYOUT_PATH) as LevelLayout
	assert(layout != null, "Alpha Site Rescue layout loads")
	assert(LevelLayoutValidator.validate(layout).is_empty(), "Alpha Site Rescue layout passes validator")
	var mission_def: MissionDefinition = load(DEF_PATH) as MissionDefinition
	assert(mission_def != null and mission_def.validate().is_empty(), "Alpha Site Rescue mission validates")
	assert(mission_def.has_rescue_survivor(), "MissionDefinition detects rescue_contact")

	var net := root.get_node("NetworkManager") as SGCNetworkManager
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(3)
	assert(net.set_mission(MISSION))
	assert(net.host_game(0) == OK)
	(main.current_lobby as LobbyUI)._on_start_game_pressed()
	await frames(3)
	var room := main.current_gate_room as ModularMission
	if not room.is_started:
		await room.started
	assert(room.setup_errors.is_empty(), str(room.setup_errors))
	assert(LevelEnclosureValidator.validate(room.level).is_empty(), "Enclosure validator passes")
	assert(LevelRoomComposer.validate_world(room.level).is_empty(), "World composer validates")
	assert(room.enemies.get_child_count() == 4, "3 patrols (2+1+1) spawned cleanly")
	var obs_vista := room.level.get_node_or_null(^"cmd_observation/Attachments/RoomContent/observation_vista") as Node3D
	assert(obs_vista != null)
	var exterior := obs_vista.get_node_or_null(^"ExteriorVista") as Node3D
	var backing := obs_vista.get_node_or_null(^"InteriorAperture/InteriorBacking") as MeshInstance3D
	assert(exterior != null and exterior.visible, "Outward-facing Alpha Site Rescue observation vista shows ExteriorVista canyon panorama")
	assert(backing != null and not backing.visible, "Outward-facing Alpha Site Rescue observation vista keeps InteriorBacking hidden")
	for child: Node in exterior.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or not mi.visible or mi.mesh == null:
			continue
		var m_aabb: AABB = mi.global_transform * mi.mesh.get_aabb()
		for item: LevelModuleInstance in room.level.layout.instances:
			if item.id == &"cmd_observation":
				continue
			var other_mod := room.level.get_node(str(item.id)) as Node3D
			var o_aabb := other_mod.global_transform * AABB(Vector3(-3.8, -0.1, -3.8), Vector3(7.6, 3.6, 7.6))
			assert(not o_aabb.intersects(m_aabb), "Visible vista %s must not clip room %s" % [mi.name, item.id])
	_park_enemies(room)

	var p1 := room.players_container.get_node("1") as PlayerController3D
	p1.health_component.current_health = 10000.0
	var survivor := _survivor_of(room)
	assert(survivor != null, "MissionSurvivor spawned in observation deck")
	assert(survivor.current_state == MissionSurvivor.State.WAITING_CONTACT and not survivor.is_contacted)
	assert(room.objectives.index == 0, "Mission starts on rescue_contact objective")

	# 2. Solo operative contacts survivor -> objective advances 0 -> 1, extraction waits for survivor
	var obs_pos := NavigationServer3D.map_get_closest_point(room.level.navigation_map, room.level.marker(&"cmd_observation", &"entry"))
	p1.global_position = survivor.global_position + Vector3(0.0, 0.05, 0.9)
	await frames(3)
	survivor.interact(p1)
	await frames(4)
	assert(survivor.is_contacted and survivor.leader_peer_id == 1)
	assert(survivor.current_state == MissionSurvivor.State.FOLLOWING)
	assert(room.objectives.index == 1, "Contact advances rescue_contact -> extract objective")
	assert("SURVIVOR: FOLLOWING" in room.hud.enemies_label.text, room.hud.enemies_label.text)

	var entry_pos := NavigationServer3D.map_get_closest_point(room.level.navigation_map, room.level.marker(&"entry", &"entry"))
	p1.global_position = entry_pos + Vector3(0.0, 0.05, 0.0)
	await frames(10)
	assert(room.mission_result == -1 and not room.objectives.is_complete(),
		"Standing operative alone in entry cannot extract while survivor is far behind")

	# 3. Leader down -> survivor waits -> second standing operative takes over lead
	room._spawn_player(2, SGCNetworkManager.CLASS_CARTER_TECH, obs_pos + Vector3(0.0, 0.05, 0.0))
	var p2 := room.players_container.get_node("2") as PlayerController3D
	p2.health_component.current_health = 10000.0
	p1.global_position = survivor.global_position + Vector3(0.0, 0.05, 1.0)
	await frames(3)
	p1.health_component.take_damage(99999.0, null, "bullet")
	assert(p1.health_component.is_downed)
	await frames(6)
	assert(survivor.current_state == MissionSurvivor.State.WAITING_LEADER and survivor.leader_peer_id == 0,
		"Survivor enters WAITING_LEADER when leader goes down")
	assert(not survivor.stopped_sector.is_empty(), "Survivor records explicit stopped sector")

	p2.global_position = survivor.global_position + Vector3(0.0, 0.05, 0.9)
	await frames(2)
	survivor.interact(p2)
	await frames(4)
	assert(survivor.leader_peer_id == 2 and survivor.current_state == MissionSurvivor.State.FOLLOWING,
		"Second standing operative takes over survivor lead")

	# 4. Blocked doorway handling:
	#    (a) Locking checkpoint_gate allows alternate route via barracks -> cargo_bay -> west_hall
	var cp_doors := _security_doors_for(room, &"checkpoint_gate")
	assert(cp_doors.size() == 1, "checkpoint_gate door present")
	cp_doors[0].locked = true
	var extract_hub_pos := NavigationServer3D.map_get_closest_point(room.level.navigation_map, room.level.marker(&"extract_hub", &"entry"))
	var inner_hub_pos := NavigationServer3D.map_get_closest_point(room.level.navigation_map, room.level.marker(&"inner_hub", &"entry"))
	p2.global_position = extract_hub_pos + Vector3(0.0, 0.05, 0.0)
	survivor.global_position = inner_hub_pos + Vector3(0.0, 0.05, 0.0)
	survivor.navigator.reset()
	assert(is_finite(LevelNavigator.reachable_path_length(room.level, survivor.global_position, p2.global_position)),
		"Alternate flank route stays reachable around locked checkpoint_gate")
	await frames(25)
	assert(survivor.current_state == MissionSurvivor.State.FOLLOWING,
		"Survivor detours around locked checkpoint_gate via storage wing rather than deadlocking")
	cp_doors[0].locked = false

	#    (b) Locking cmd_lock isolates survivor in cmd_command -> explicit BLOCKED state + sector, then resumes on unlock
	var cmd_doors := _security_doors_for(room, &"cmd_lock")
	assert(cmd_doors.size() == 1, "cmd_lock door present")
	cmd_doors[0].locked = true
	var cmd_pos := NavigationServer3D.map_get_closest_point(room.level.navigation_map, room.level.marker(&"cmd_command", &"entry"))
	survivor.global_position = cmd_pos + Vector3(0.0, 0.05, 0.0)
	survivor.navigator.reset()
	p2.global_position = inner_hub_pos + Vector3(0.0, 0.05, 0.0)
	for _i: int in range(60):
		await physics_frame
		if survivor.current_state == MissionSurvivor.State.BLOCKED:
			break
	assert(survivor.current_state == MissionSurvivor.State.BLOCKED and "LOCKED DOOR" in survivor.status_reason,
		"Survivor reports BLOCKED state when locked behind cmd_lock: " + survivor.status_reason)
	cmd_doors[0].locked = false
	for _i: int in range(120):
		await physics_frame
		if survivor.current_state == MissionSurvivor.State.FOLLOWING:
			break
	assert(survivor.current_state == MissionSurvivor.State.FOLLOWING,
		"Survivor resumes FOLLOWING automatically once cmd_lock unlocks")

	# 5. Leader disconnect -> survivor waits cleanly -> revived p1 takes lead & completes solo rescue
	p1.health_component.revive(p2)
	p2.queue_free()
	await frames(8)
	assert(survivor.current_state == MissionSurvivor.State.WAITING_LEADER and survivor.leader_peer_id == 0,
		"Survivor enters WAITING_LEADER cleanly if leader disconnects/leaves tree")

	p1.global_position = survivor.global_position + Vector3(0.0, 0.05, 0.9)
	await frames(2)
	survivor.interact(p1)
	await frames(3)
	assert(survivor.leader_peer_id == 1 and survivor.current_state == MissionSurvivor.State.FOLLOWING)

	p1.global_position = entry_pos + Vector3(0.0, 0.05, 0.0)
	survivor.global_position = entry_pos + Vector3(0.8, 0.05, 0.0)
	for _i: int in range(30):
		await physics_frame
		if room.mission_result >= 0:
			break
	assert(room.mission_result == 1 and room.objectives.is_complete(),
		"Rescue extraction succeeds once operative and survivor reach insertion together")
	assert(survivor.current_state == MissionSurvivor.State.EXTRACTED)
	assert(room.hud.debrief_title.text == "RESCUE SUCCESSFUL", room.hud.debrief_title.text)
	assert("LT. VANCE" in room.hud.debrief_subtitle.text, room.hud.debrief_subtitle.text)

	# 6. Retry resets cleanly, then survivor loss triggers single explicit failure
	var prev_id: int = room.get_instance_id()
	assert(net.request_restart_game())
	var deadline: int = Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < deadline:
		var cand := main.current_gate_room as ModularMission
		if cand != null and cand.get_instance_id() != prev_id and cand.is_started:
			room = cand
			break
		await frames(1)
	assert(room.get_instance_id() != prev_id and room.mission_result == -1 and room.failure_reason.is_empty())
	_park_enemies(room)
	survivor = _survivor_of(room)
	assert(survivor != null and survivor.current_state == MissionSurvivor.State.WAITING_CONTACT and room.objectives.index == 0)

	survivor.health_component.take_damage(9999.0, null, "plasma")
	await frames(5)
	assert(survivor.is_incapacitated and survivor.current_state == MissionSurvivor.State.INCAPACITATED)
	assert(room.mission_result == 0, "Incapacitating survivor fails rescue mission")
	assert(room.hud.debrief_title.text == "RESCUE FAILED", room.hud.debrief_title.text)
	assert("SURVIVOR LOST" in room.hud.debrief_subtitle.text, room.hud.debrief_subtitle.text)

	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	main.queue_free()
	await frames(5)
	net.disconnect_game(true)
	print("PASS Sprints 46-47 Alpha Site rescue prototype & mission rules")
	await preload("res://tests/support/finish.gd").success(self)
