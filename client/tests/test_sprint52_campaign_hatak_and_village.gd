extends SceneTree


func _init() -> void:
	call_deferred("run")


func _require_textured_materials(scene_path: String, min_textured: int, required_tex_prefix: String) -> void:
	var packed := load(scene_path) as PackedScene
	assert(packed != null, "Failed to load scene: " + scene_path)
	var instance := packed.instantiate() as Node3D
	assert(instance != null)
	root.add_child(instance)
	await process_frame
	var textured_count := 0
	var matched_prefix := false
	for node: Node in instance.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for surf in range(mi.mesh.get_surface_count()):
			var mat := mi.get_active_material(surf) as StandardMaterial3D
			if mat != null and mat.albedo_texture != null:
				textured_count += 1
				if mat.albedo_texture.resource_path.contains(required_tex_prefix) or mat.resource_path.contains(required_tex_prefix):
					matched_prefix = true
	instance.queue_free()
	await process_frame
	assert(textured_count >= min_textured, "%s expected >= %d textured surfaces, got %d" % [scene_path, min_textured, textured_count])
	assert(matched_prefix, "%s expected material matching %s" % [scene_path, required_tex_prefix])


func run() -> void:
	# 1. Verify GEN-05 Space/Ha'tak PBR scenes and ACQ-03 Offworld Village PBR materials load cleanly.
	await _require_textured_materials("res://scenes/props/MothershipHangarVista.tscn", 1, "space")
	await _require_textured_materials("res://scenes/props/MothershipViewportFrame.tscn", 1, "space")
	await _require_textured_materials("res://scenes/props/MothershipExteriorSilhouette.tscn", 8, "hatak_hull")
	await _require_textured_materials("res://scenes/level/village/VillageWell.tscn", 2, "slate_roof")
	await _require_textured_materials("res://scenes/level/village/VillageSupplyCart.tscn", 5, "timber_planks")
	await _require_textured_materials("res://scenes/level/village/VillageMarketStall.tscn", 1, "terracotta_cloth")

	# Verify OffworldVillageMission exterior terrain & buildings carry PBR maps while keeping nav/cover intact.
	var village_packed := load("res://scenes/mission/OffworldVillageMission.tscn") as PackedScene
	assert(village_packed != null)
	var village := village_packed.instantiate() as ModularMission
	root.add_child(village)
	while not village.is_started:
		await process_frame
	assert(village.setup_errors.is_empty(), "OffworldVillageMission setup errors: " + str(village.setup_errors))
	var village_pbr := 0
	for mi: Node in village.outdoor.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := mi as MeshInstance3D
		if mesh_inst != null and mesh_inst.mesh != null and mesh_inst.mesh.get_surface_count() > 0:
			var m := mesh_inst.get_active_material(0) as StandardMaterial3D
			if m != null and m.albedo_texture != null and m.resource_path.contains("/village/"):
				village_pbr += 1
	assert(village_pbr >= 20, "Expected >= 20 village exterior PBR surfaces, got %d" % village_pbr)
	village._stop_world_combat()
	village.queue_free()
	await process_frame
	await process_frame

	# 2. Verify Operation Ha'tak Strike Stages 2 & 3 encounter density, alarms, reinforcements & 180s escape timer.
	var boarding_def := load("res://resources/missions/goauld_mothership_boarding.tres") as MissionDefinition
	assert(boarding_def != null and boarding_def.validate().is_empty(), str(boarding_def.validate()))
	var s2_count := 0
	for p: MissionPatrol in boarding_def.patrols:
		s2_count += p.size
	assert(s2_count >= 8 and s2_count <= 10, "Stage 2 patrol total should be 8-10 Jaffa, got %d" % s2_count)
	assert(boarding_def.alarms.size() >= 2 and boarding_def.reinforcements.size() >= 2)

	var obj_def := load("res://resources/missions/goauld_mothership_objective.tres") as MissionDefinition
	assert(obj_def != null and obj_def.validate().is_empty(), str(obj_def.validate()))
	var s3_count := 0
	var has_lord := false
	var has_shock := false
	for p: MissionPatrol in obj_def.patrols:
		s3_count += p.size
		if p.lead_role == "goauld_lord":
			has_lord = true
		if p.shock_guard:
			has_shock = true
	assert(s3_count >= 12 and has_lord and has_shock, "Stage 3 requires 12+ Jaffa, Horus shock guards & System Lord")
	assert(obj_def.alarms.size() >= 2 and obj_def.reinforcements.size() >= 2)

	# Verify Stage 3 180s shipboard alarm escape trigger starts countdown cleanly upon alarm_raised.
	var ms3 := (load("res://scenes/mission/GoauldMothershipObjectiveMission.tscn") as PackedScene).instantiate() as ModularMission
	root.add_child(ms3)
	while not ms3.is_started:
		await process_frame
	assert(ms3.setup_errors.is_empty(), str(ms3.setup_errors))
	assert(ms3.events.timer_state == MissionEvents.TimerState.IDLE)
	ms3.alert.alert_level = MissionAlert.Level.ALARM
	ms3.alert.level_changed.emit(MissionAlert.Level.ALARM)
	await process_frame
	assert(ms3.events.timer_state == MissionEvents.TimerState.RUNNING, "Stage 3 alarm must start 180s escape countdown")
	assert(ms3.events.timer_id == &"shipboard_alarm_escape")
	assert(ms3.events.remaining_seconds() > 170.0 and ms3.events.remaining_seconds() <= 180.5)
	ms3._stop_world_combat()
	ms3.queue_free()
	await process_frame
	await process_frame

	# 3. Verify TECH-11 full multi-stage carryover (knives, C4, claymores, smoke, shields, medkits, weapon ammo/heat).
	var cm: Node = root.get_node_or_null("/root/CampaignManager")
	assert(cm != null)
	var camp_def := load("res://resources/campaigns/operation_hatak_strike.tres") as CampaignDefinition
	cm.call(&"start_campaign", camp_def, SGCNetworkManager.DIFFICULTY_MEDIUM, 5201, [])
	var fake_state := {
		"peer_id": 1,
		"player_identity": "host_1",
		"class_id": SGCNetworkManager.CLASS_CARTER_TECH,
		"player_callsign": "CARTER",
		"health": 72.0,
		"max_health": 100.0,
		"throwing_knives_count": 1,
		"claymore_charges": 1,
		"c4_charges_remaining": 1,
		"smoke_grenades_count": 1,
		"deployable_shields_count": 0,
		"medkit_charges": 1,
		"is_carrying_patch_rom": true,
		"weapons": {
			"mp5_sd": {"current_ammo": 18, "reserve_ammo": 75, "current_heat": 0.0, "is_overheated": false}
		}
	}
	cm.call(&"record_stage_completion", {"kill_count": 5, "duration_seconds": 95, "stealth": "UNDETECTED", "lost_count": 0}, true, {1: fake_state})
	assert("KNIVES 1" in str(cm.call(&"format_carryover_summary", 1)))
	assert(cm.call(&"advance_to_next_stage"))
	var player := (load("res://scenes/entities/Player.tscn") as PackedScene).instantiate() as PlayerController3D
	player.name = "1"
	player.peer_id = 1
	player.class_id = SGCNetworkManager.CLASS_CARTER_TECH
	root.add_child(player)
	await process_frame
	assert(cm.call(&"apply_carryover", player))
	assert(player.throwing_knives_count == 1, "TECH-11 must carry over throwing knives")
	assert(player.medkit_charges == 1 and player.smoke_grenades_count == 1 and player.c4_charges_remaining == 1)
	assert(is_equal_approx(player.health_component.current_health, 72.0))
	assert(player.is_carrying_patch_rom)
	var carried_mp5 := player._weapon_inventory.get("mp5_sd") as WeaponBase
	assert(carried_mp5 != null and carried_mp5.current_ammo == 18 and carried_mp5.reserve_ammo == 75)
	player.queue_free()
	cm.call(&"reset_campaign")

	print("PASS Sprint 52 Ha'tak Stage 2-3 overhaul, TECH-11 carryover, GEN-05 hull/starfield & ACQ-03 village PBR")
	await preload("res://tests/support/finish.gd").success(self)
