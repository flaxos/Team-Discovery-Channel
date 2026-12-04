extends SceneTree
## Sprint 53 regression suite covering all 4 owner UAT feedback items:
## 1. SGC & Tau'ri lighting calibration (ambient >= 0.85, regions >= 3.0, tauri_sgc >= 0.70/2.0)
## 2. Offworld Village spread-out layout, pine forest trail, >= 50 m gate separation, zero spawn LOS
## 3. Goa'uld Mothership front-of-gate spawn & DHD extraction checkpoint (not behind gate)
## 4. Alpha Site Rescue zero alarms/reinforcements & stationary Jaffa hostage guards (don't shoot uncontacted hostage)


func _frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func _init() -> void:
	call_deferred(&"run")


func run() -> void:
	await _test_sgc_and_tauri_lighting()
	await _test_offworld_village_forest_and_spawn_safety()
	await _test_mothership_spawn_and_dhd_extraction()
	await _test_alpha_site_no_alarm_and_hostage_guards()
	print("PASS Sprint 53 UAT feedback remediation suite")
	await preload("res://tests/support/finish.gd").success(self)


func _test_sgc_and_tauri_lighting() -> void:
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	assert(net.host_game(0) == OK)
	var gate_room := (load("res://scenes/main/GateRoom.tscn") as PackedScene).instantiate() as GateRoom
	root.add_child(gate_room)
	var map := gate_room.get_node("SGCMap") as SGCMap
	if not map.ready_for_navigation:
		await map.navigation_ready
	await _frames(2)

	var env := (gate_room.get_node("WorldEnvironment") as WorldEnvironment).environment
	assert(env.ambient_light_energy >= 0.85, "SGC ambient light must be boosted (got %.2f)" % env.ambient_light_energy)
	var ramp_spot := gate_room.get_node("CeilingFloodlights/RampWorkLight") as SpotLight3D
	assert(ramp_spot != null and ramp_spot.light_energy >= 3.5, "RampWorkLight must be boosted")
	for fill_name: String in ["GateAtriumFill", "ControlRoomWorkLight", "BriefingRoomFill"]:
		var fill := gate_room.get_node_or_null("CeilingFloodlights/" + fill_name) as OmniLight3D
		assert(fill != null and fill.light_energy >= 2.5, "Missing SGC fill light: " + fill_name)
	for region: SGCRegion in map.definition.regions:
		var omni := map.region_lights.get(str(region.id)) as OmniLight3D
		assert(omni != null and omni.light_energy >= 3.0, "Region %s light too dim: %.2f" % [region.id, omni.light_energy if omni else 0.0])
		assert(omni.omni_range >= (30.0 if region.id == &"GATE_ROOM" else 16.0), "Region %s omni_range too short" % region.id)

	var tauri_pal := load("res://resources/level_themes/tauri_sgc_lighting.tres") as LevelLightingPalette
	assert(tauri_pal != null and tauri_pal.ambient_energy >= 0.70 and tauri_pal.fixture_energy >= 2.0,
		"Tau'ri lighting palette must be boosted")

	gate_room.queue_free()
	await _frames(4)
	net.disconnect_game(true)


func _test_offworld_village_forest_and_spawn_safety() -> void:
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	assert(net.set_mission(SGCNetworkManager.MISSION_OFFWORLD_VILLAGE))
	assert(net.host_game(0) == OK)
	(main.current_lobby as LobbyUI)._on_start_game_pressed()
	var mission: ModularMission = null
	for _i: int in range(900):
		mission = main.current_gate_room as ModularMission
		if mission != null and mission.is_started:
			break
		await _frames(1)
	assert(mission != null and mission.is_started and mission.setup_errors.is_empty(), "Village started cleanly")
	await _frames(4)

	var arrival: Vector3 = mission.outdoor.marker_position(&"gate_arrival")
	for m_id: StringName in [&"clearing_west", &"clearing_east", &"village_plaza", &"plaza_north"]:
		var d: float = arrival.distance_to(mission.outdoor.marker_position(m_id))
		assert(d >= 50.0, "Village marker %s too close to Stargate arrival (%.1fm < 50m)" % [m_id, d])

	var west_trees := 0
	var east_trees := 0
	var foliage := mission.outdoor.get_node("Foliage")
	for child: Node in foliage.get_children():
		if "scenes/props/AlphaPineTree.scn" in child.scene_file_path:
			var p: Vector3 = (child as Node3D).position
			if p.z >= 30.0 and p.z <= 104.0:
				if p.x < -5.0:
					west_trees += 1
				elif p.x > 5.0:
					east_trees += 1
	assert(west_trees >= 15 and east_trees >= 15,
		"Expected >= 15 AlphaPineTrees flanking BOTH west (%d) & east (%d) sides of forest path" % [west_trees, east_trees])

	# Step 6 seconds (360 frames) with live village patrols: operatives at gate clearing must never be seen or fired upon!
	var player := mission.players_container.get_node("1") as PlayerController3D
	player.health_component.current_health = 100000.0
	var probe := Node3D.new()
	mission.add_child(probe)
	for _tick: int in range(360):
		await physics_frame
		for jaffa_node: Node in mission.enemies.get_children():
			var jaffa := jaffa_node as JaffaAI
			if jaffa == null:
				continue
			assert(jaffa.awareness_level != JaffaPerception.Level.ALERTED,
				"Village Jaffa alerted on spawning squad at gate clearing: " + jaffa.name)
			for sp: Node in mission.spawns_container.get_children():
				probe.global_position = (sp as Node3D).global_position
				assert(not jaffa.perception.can_see(probe), "Jaffa %s can see %s at gate clearing" % [jaffa.name, sp.name])

	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	main.queue_free()
	await _frames(5)
	net.disconnect_game(true)


func _test_mothership_spawn_and_dhd_extraction() -> void:
	for scene_path: String in [
		"res://scenes/mission/GoauldMothershipBoardingMission.tscn",
		"res://scenes/mission/GoauldMothershipObjectiveMission.tscn",
	]:
		var net := root.get_node("NetworkManager") as SGCNetworkManager
		assert(net.host_game(0) == OK)
		var m := (load(scene_path) as PackedScene).instantiate() as ModularMission
		root.add_child(m)
		if not m.is_started:
			await m.started
		await _frames(3)
		assert(m.setup_errors.is_empty(), "%s setup errors: %s" % [scene_path, m.setup_errors])

		var gate_mod := m.level.get_node(^"gate") as LevelModule
		var gate_node := gate_mod.get_node(^"Attachments/Interactions/gate") as Node3D
		var dhd_node := gate_mod.get_node(^"Attachments/RoomContent/DHD") as Node3D
		var spawn1 := m.spawns_container.get_node(^"Spawn1") as Node3D
		assert(spawn1.global_position.z > gate_node.global_position.z + 4.0,
			"%s Spawn1 must be in front of Stargate (+Z), got z=%.2f vs gate z=%.2f" % [scene_path, spawn1.global_position.z, gate_node.global_position.z])

		var extract_obj: MissionObjective = m.definition.objectives[-1]
		assert(extract_obj.kind == "extract")
		var extract_pos := m.objectives.position_of(extract_obj)
		assert(extract_pos.distance_to(dhd_node.global_position) < 2.5,
			"%s extraction checkpoint must sit at DHD (dist=%.2f)" % [scene_path, extract_pos.distance_to(dhd_node.global_position)])
		var behind_gate_probe := Node3D.new()
		m.add_child(behind_gate_probe)
		behind_gate_probe.global_position = gate_mod.global_position
		assert(not m.objectives.inside(behind_gate_probe, extract_obj),
			"%s position behind gate (0,0,0) must NOT count as extraction" % scene_path)

		m.queue_free()
		await _frames(4)
		net.disconnect_game(true)


func _test_alpha_site_no_alarm_and_hostage_guards() -> void:
	# Non-Alpha missions MUST retain their alarm systems
	for mission_path: String in [
		"res://resources/missions/goauld_infiltration.tres",
		"res://resources/missions/goauld_mothership_boarding.tres",
		"res://resources/missions/goauld_mothership_objective.tres",
		"res://resources/missions/offworld_village.tres",
	]:
		var md := load(mission_path) as MissionDefinition
		assert(md != null and not md.alarms.is_empty(), "Expected alarms preserved on " + mission_path)

	var net := root.get_node("NetworkManager") as SGCNetworkManager
	assert(net.host_game(0) == OK)
	var rescue := (load("res://scenes/mission/AlphaSiteRescueMission.tscn") as PackedScene).instantiate() as ModularMission
	root.add_child(rescue)
	if not rescue.is_started:
		await rescue.started
	await _frames(3)
	assert(rescue.setup_errors.is_empty(), str(rescue.setup_errors))
	assert(rescue.definition.alarms.is_empty() and rescue.definition.reinforcements.is_empty(),
		"Alpha Site Rescue must have no SGC alarms or Jaffa reinforcements triggered by alarms")
	assert(rescue.level.find_children("AlarmConsole*", "", true, false).is_empty(),
		"No alarm console interactables spawned on Alpha Site Rescue")
	assert("HOSTILE CAPTORS HOLDING SITE" in rescue.hud.enemies_label.text, rescue.hud.enemies_label.text)

	var survivor := rescue.allies_container.get_node_or_null("Survivor1") as MissionSurvivor
	assert(survivor != null and not survivor.is_contacted)
	var initial_hp: float = survivor.health_component.current_health
	assert(rescue.enemies.get_child_count() == 4)

	var officer: JaffaAI = null
	for child: Node in rescue.enemies.get_children():
		var jaffa := child as JaffaAI
		assert(jaffa != null and jaffa.patrol_points.size() == 1,
			"Alpha Site Jaffa %s must hold a stationary guard post (got %d pts)" % [jaffa.name, jaffa.patrol_points.size()])
		if jaffa.combat_role == JaffaAI.ROLE_OFFICER:
			officer = jaffa
	assert(officer != null, "Observation Deck hostage-guarding Officer spawned")
	assert(officer.global_position.distance_to(survivor.global_position) >= 1.5,
		"Officer guard post must not overlap Lt. Vance")

	# Step 3 seconds (180 frames) of live AI: hostage must NOT be shot or alerted on while uncontacted!
	for _i: int in range(180):
		await physics_frame
	assert(not survivor.is_incapacitated and is_equal_approx(survivor.health_component.current_health, initial_hp),
		"Jaffa holding hostage must NOT shoot Lt. Vance prior to SG contact")
	assert(officer.current_target == null and officer.awareness_level == JaffaPerception.Level.UNAWARE)

	# Once contacted, Lt. Vance becomes a rescued combat target for nearby Jaffa
	survivor.is_contacted = true
	officer.global_position = survivor.global_position + Vector3(0.0, 0.0, 2.0)
	officer.look_at(survivor.global_position, Vector3.UP)
	assert(officer.perception.visible_target() == survivor,
		"Rescued (contacted) survivor must be recognized as an active ally target by Jaffa")

	rescue.queue_free()
	await _frames(4)
	net.disconnect_game(true)
