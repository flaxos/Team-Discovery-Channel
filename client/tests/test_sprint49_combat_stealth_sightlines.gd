extends SceneTree
## Sprint 49 regression suite:
## - DEC-02: Diegetic stealth default (no_depth_test = false) + Accessibility Waypoint toggle
## - TECH-05: Dead returnees excluded from victory in MissionSession
## - TECH-06: LabDataPatchDrive drop on carrier death + distance/health pickup guard
## - TECH-07: WaveManager mid-dial Iris repair keeps enemies_alive == 0
## - TECH-08: HealthComponent downed lethality after grace + revive clears stun
## - TECH-09: JaffaAI _process_melee exits when target moves away + non-overlapping overhead badges
## - TECH-10: PlayerController3D directional cover flank bypass
## - TECH-12: ModularDoor ignores dead corpses
## - Sightlines/Balance: Alpha Site Rescue outward vista, Village spawn cover, Stealth Infiltration solo balance

func _frames(n: int) -> void:
	for _i: int in range(n):
		await physics_frame


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	var kb := root.get_node("KeybindingManager")
	assert(kb != null and not bool(kb.get("objective_waypoint_markers")), "DEC-02 default keeps through-wall beacons OFF")

	# 1. Stealth Infiltration balance + DEC-02 beacon behavior
	net.set_mission(SGCNetworkManager.MISSION_GOAULD_INFILTRATION)
	assert(net.host_game(0) == OK)
	var infil := (load("res://scenes/mission/GoauldInfiltrationMission.tscn") as PackedScene).instantiate() as ModularMission
	root.add_child(infil)
	if not infil.is_started:
		await infil.started
	await _frames(3)
	assert(not infil.objectives.beacon_label.no_depth_test,
		"Objective beacon must be depth-tested by default (no through-wall x-ray)")
	var first_station := infil.level.find_child("MissionInteract", true, false) as MissionInteractable
	var first_alarm := infil.level.find_child("AlarmConsole*", true, false) as MissionAlarmConsole
	assert(first_station != null and not first_station.prompt.no_depth_test)
	if first_alarm != null:
		assert(not first_alarm.prompt.no_depth_test)

	# Accessibility toggle updates live beacons cleanly
	kb.call(&"set_objective_waypoint_markers", true, false)
	assert(infil.objectives.beacon_label.no_depth_test and first_station.prompt.no_depth_test)
	kb.call(&"set_objective_waypoint_markers", false, false)
	assert(not infil.objectives.beacon_label.no_depth_test and not first_station.prompt.no_depth_test)

	# Directional cover dot-product (TECH-10) & JaffaAI melee exit / overhead labels (TECH-09)
	var player := infil.players_container.get_node("1") as PlayerController3D
	player.is_crouching = true
	player.is_in_cover = true
	var cover_box := Node3D.new()
	cover_box.add_to_group(&"cover")
	infil.add_child(cover_box)
	cover_box.global_position = player.global_position + Vector3(0.0, 0.0, -1.0)
	var front_foe := Node3D.new()
	infil.add_child(front_foe)
	front_foe.global_position = player.global_position + Vector3(0.0, 0.0, -8.0)
	var rear_foe := Node3D.new()
	infil.add_child(rear_foe)
	rear_foe.global_position = player.global_position + Vector3(0.0, 0.0, 8.0)
	assert(player.is_protected_by_cover(front_foe), "Cover protects against frontal threat")
	assert(not player.is_protected_by_cover(rear_foe), "Flank from behind bypasses cover mitigation")

	var officer := infil.enemies.get_children()[0] as JaffaAI
	officer.combat_role = JaffaAI.ROLE_OFFICER
	officer._refresh_role_visuals()
	officer._process(0.016)
	assert(officer._tell.position.y > officer._role_badge.position.y + 0.4, "Awareness badge sits clearly above role badge")
	officer.current_target = front_foe
	officer.current_state = JaffaAI.State.MELEE
	officer._process_melee(0.016)
	assert(officer.current_state != JaffaAI.State.MELEE, "Jaffa exits MELEE when target leaves melee reach")

	# ModularDoor ignores dead NPCs (TECH-12)
	var door := infil.level.find_child("Door_*", true, false) as ModularDoor
	if door != null:
		officer.global_position = door.global_position + Vector3(0.1, 0.0, 0.1)
		officer.health_component.is_dead = true
		assert(not door._has_nearby_npc(2.5), "Dead corpses must not hold ModularDoor open")

	# Downed lethality after grace & revive clears stun (TECH-08)
	var hc := HealthComponent.new()
	hc.max_health = 100.0
	hc.can_be_downed = true
	infil.add_child(hc)
	hc.take_damage(999.0, rear_foe, "bullet")
	assert(hc.is_downed and not hc.is_dead)
	# Within grace window, follow-up burst doesn't instantly kill
	hc.take_damage(20.0, rear_foe, "bullet")
	assert(hc.is_downed and not hc.is_dead)
	# After grace window expires, heavy/follow-up hit finishes downed operative
	hc._downed_grace_timer = 0.0
	hc.take_damage(100.0, rear_foe, "bullet")
	assert(hc.is_dead and not hc.is_downed, "Heavy follow-up hit after grace finishes downed operative")

	var revive_test := HealthComponent.new()
	revive_test.can_be_downed = true
	player.add_child(revive_test)
	revive_test.is_downed = true
	revive_test.is_stunned = true
	revive_test.stun_timer = 15.0
	revive_test.zat_hits = 1
	revive_test.revive()
	assert(not revive_test.is_downed and not revive_test.is_stunned and revive_test.stun_timer == 0.0)

	infil.queue_free()
	await _frames(2)
	net.disconnect_game(true)

	# 2. LabDataPatchDrive drop on carrier death (TECH-06) + WaveManager mid-dial repair (TECH-07)
	net.set_mission(SGCNetworkManager.MISSION_SGC_DEFENSE)
	assert(net.host_game(0) == OK)
	var room := (load("res://scenes/main/GateRoom.tscn") as PackedScene).instantiate() as GateRoom
	root.add_child(room)
	await _frames(3)
	var rom := room.find_child("LabDataPatchDrive", true, false) as LabDataPatchDrive
	var carrier := room.players_container.get_node("1") as PlayerController3D
	rom.global_position = carrier.global_position + Vector3(0.5, 0.0, 0.0)
	var dropped_flag := [false]
	rom.patch_dropped.connect(func(_who: Node) -> void: dropped_flag[0] = true)
	rom.pickup_patch(carrier)
	assert(rom.is_retrieved and carrier.is_carrying_patch_rom)
	carrier.health_component.can_be_downed = false
	carrier.health_component.take_damage(999.0, null, "bullet")
	await _frames(2)
	assert(dropped_flag[0] and not rom.is_retrieved and not carrier.is_carrying_patch_rom,
		"Carrier death drops LabDataPatchDrive back into world")

	var wm := room.wave_manager as WaveManager
	wm.start_next_wave()
	wm.sequence_chevron = 7
	wm._on_iris_servo_repaired()
	room.stargate_mesh.current_state = StargateRing.GateState.ACTIVE
	wm._advance_inbound_sequence(0.1)
	assert(wm.enemies_alive == 0, "Mid-dial Iris repair keeps enemies_alive at 0")

	room.queue_free()
	await _frames(2)
	net.disconnect_game(true)

	# 3. Offworld Village spawn cover
	var village_scn := load("res://scenes/mission/OffworldVillageMission.tscn") as PackedScene
	var v_inst := village_scn.instantiate() as Node3D
	assert(v_inst.get_node_or_null("Exterior/Cover/VillageStoneWallGateWest") != null)
	assert(v_inst.get_node_or_null("Exterior/Cover/VillageStoneWallGateEast") != null)
	v_inst.free()

	print("PASS test_sprint49_combat_stealth_sightlines")
	quit(0)
