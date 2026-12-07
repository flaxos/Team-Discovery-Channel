extends SceneTree
## Verifies all five Goa'uld Dominion layouts & MissionDefinitions (published, draft_only == false):
##   1. goauld_dominion_village_raid (village rescue + air raid)
##   2. goauld_dominion_outpost      (P3X-403, >=27 rooms, >=5 loops, Room18 reactor)
##   3. goauld_dominion_pyramid      (P5C-353, >=27 rooms, >=4 loops, Room20 + Room17)
##   4. goauld_dominion_hatak        (OB-826,  >=26 rooms, >=6 loops, Room19 3-glider + Room18 + Room17)
##   5. goauld_dominion_escape       (OB-826 Escape, >=26 rooms, >=6 loops, collapse bulkheads)


const MAPS := [
	{
		"name": "outpost",
		"layout": "res://resources/levels/goauld_dominion_outpost.tres",
		"mission": "res://resources/missions/goauld_dominion_outpost.tres",
		"min_rooms": 27,
		"min_loops": 5,
		"min_patrols": 6,
		"security_id": "outpost_command_seal",
	},
	{
		"name": "pyramid",
		"layout": "res://resources/levels/goauld_dominion_pyramid.tres",
		"mission": "res://resources/missions/goauld_dominion_pyramid.tres",
		"min_rooms": 27,
		"min_loops": 4,
		"min_patrols": 6,
		"security_id": "throne_seal",
	},
	{
		"name": "hatak",
		"layout": "res://resources/levels/goauld_dominion_hatak.tres",
		"mission": "res://resources/missions/goauld_dominion_hatak.tres",
		"min_rooms": 26,
		"min_loops": 6,
		"min_patrols": 7,
		"security_id": "bridge_blast_door",
	},
	{
		"name": "escape",
		"layout": "res://resources/levels/goauld_dominion_escape.tres",
		"mission": "res://resources/missions/goauld_dominion_escape.tres",
		"min_rooms": 26,
		"min_loops": 6,
		"min_patrols": 7,
		"min_objectives": 4,
		"security_id": "bridge_blast_door",
	},
]


func _init() -> void:
	call_deferred(&"run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("FAIL test_goauld_dominion_maps: " + msg)
		quit(1)


func run() -> void:
	for spec: Dictionary in MAPS:
		var map_name: String = str(spec.name)
		var layout: LevelLayout = load(str(spec.layout)) as LevelLayout
		check(layout != null, "Loaded layout: " + map_name)
		check(layout.default_theme == &"goauld", "Goa'uld theme active on " + map_name)
		check(layout.instances.size() >= int(spec.min_rooms),
			"%s instance count >= %d (got %d)" % [map_name, int(spec.min_rooms), layout.instances.size()])

		var topo: Dictionary = LevelTopology.summary(layout)
		check(int(topo.get("separate_areas", 0)) == 1, "%s single connected component" % map_name)
		check(int(topo.get("loops", 0)) >= int(spec.min_loops),
			"%s loops >= %d (got %d)" % [map_name, int(spec.min_loops), int(topo.get("loops", 0))])

		for item: LevelModuleInstance in layout.instances:
			var theme_info: Dictionary = LevelThemeResolver.describe(layout, item)
			check(str(theme_info.get("visual_source", "")) == "goauld",
				"%s/%s uses goauld theme visual source" % [map_name, str(item.id)])
			check(str(theme_info.get("coverage", "")) == "pieces",
				"%s/%s uses goauld structural pieces (got %s)" % [map_name, str(item.id), str(theme_info.get("coverage", ""))])

		var ring_lower := layout.instance(&"ring_lower")
		var ring_upper := layout.instance(&"ring_upper")
		check(ring_lower != null and ring_upper != null, "%s has paired transport rings" % map_name)
		check(not ring_lower.transport_endpoints.is_empty() and not ring_upper.transport_endpoints.is_empty(),
			"%s transport endpoints registered on both rings" % map_name)

		var assembly := LevelAssembly.new()
		assembly.layout = layout
		root.add_child(assembly)
		if not assembly.bake_finished:
			await assembly.navigation_ready
		check(assembly.last_errors.is_empty(),
			"%s LevelAssembly validate_and_bake clean: %s" % [map_name, str(assembly.last_errors)])
		check(assembly.ready_for_navigation, "%s ready_for_navigation true" % map_name)
		if map_name in ["hatak", "escape"]:
			for slot_path: String in [
				"glider_bay/Attachments/Interactions/cargo/vehicle_clearance",
				"glider_bay/Attachments/Interactions/glider_bay_0/glider_bay_west",
				"glider_bay/Attachments/Interactions/glider_bay_1/glider_bay_east",
			]:
				var prop := assembly.get_node_or_null(slot_path) as DeathGliderProp
				check(prop != null, "%s mounts DeathGliderProp at %s" % [map_name, slot_path])
		assembly.queue_free()
		assembly = null
		await _frames(3)

		var mission: MissionDefinition = load(str(spec.mission)) as MissionDefinition
		check(mission != null, "Loaded mission: " + map_name)
		check(not mission.draft_only, "%s mission published (draft_only == false)" % map_name)
		if map_name == "outpost":
			check(layout.instance(&"power_generator").module.id == &"room18", "outpost power_generator upgraded to room18")
		elif map_name == "pyramid":
			check(layout.instance(&"gate").module.id == &"room20", "pyramid gate upgraded to room20")
			check(layout.instance(&"upper_e2").module.id == &"room09", "pyramid upper_e2 upgraded to room09 adapter")
			check(layout.instance(&"throne_room").module.id == &"room17", "pyramid throne_room upgraded to room17")
		elif map_name in ["hatak", "escape"]:
			check(layout.instance(&"glider_bay").module.id == &"room19", "%s glider_bay upgraded to room19" % map_name)
			check(layout.instance(&"reactor_core").module.id == &"room18", "%s reactor_core upgraded to room18" % map_name)
			check(layout.instance(&"flagship_throne").module.id == &"room17", "%s flagship_throne upgraded to room17" % map_name)
		check(mission.has_operation_brief(), "%s has SGC operation brief" % map_name)
		check(mission.return_mode == "stargate_dhd", "%s return_mode is stargate_dhd" % map_name)
		check(mission.objectives.size() >= int(spec.get("min_objectives", 5)), "%s has >= %d objectives" % [map_name, int(spec.get("min_objectives", 5))])
		check(mission.patrols.size() >= int(spec.min_patrols), "%s patrols count met" % map_name)
		check(mission.triggers.size() >= 3, "%s triggers count >= 3" % map_name)
		check(mission.alarms.size() >= 3, "%s alarms count >= 3" % map_name)
		check(mission.reinforcements.size() >= 2, "%s reinforcements count >= 2" % map_name)
		check(not mission.objective_variants.is_empty(), "%s has mission variant" % map_name)

		var found_release := false
		for trig: MissionTrigger in mission.triggers:
			if trig != null and trig.action == "release_door" and str(trig.security_id) == str(spec.security_id):
				found_release = true
		check(found_release, "%s release_door trigger references %s" % [map_name, str(spec.security_id)])

		var found_boss := false
		for p: MissionPatrol in mission.patrols:
			if p != null and p.combat_role == "goauld_lord" and p.personal_shield:
				found_boss = true
		check(found_boss, "%s includes shielded goauld_lord boss patrol" % map_name)

		var issues: Array[Dictionary] = mission.validate_issues()
		check(issues.is_empty(), "%s mission validate_issues clean: %s" % [map_name, str(issues)])

		var rt: Dictionary = await MissionAuthoring.validate_runtime(mission, root)
		check(bool(rt.get("ok", false)), "%s validate_runtime clean: %s" % [map_name, str(rt)])
		var checks: Dictionary = rt.get("checks", {})
		for key: String in ["definition", "navigation", "operation", "return_contract", "spawn_safety", "vista_clearance"]:
			check(bool(checks.get(key, false)), "%s runtime check %s passed" % [map_name, key])

	var act1 := load("res://resources/missions/goauld_dominion_village_raid.tres") as MissionDefinition
	check(act1 != null, "Loaded Act I mission goauld_dominion_village_raid.tres")
	if act1 != null:
		check(not act1.draft_only, "Act I village_raid published (draft_only == false)")
		check(act1.air_raid_gliders >= 1, "Act I spawns DeathGlider air raid")
		check(act1.has_rescue_survivor(), "Act I includes village rescue survivor objective")
		var act1_issues: Array[Dictionary] = act1.validate_issues()
		check(act1_issues.is_empty(), "Act I validate_issues clean: %s" % str(act1_issues))
		var act1_rt: Dictionary = await MissionAuthoring.validate_runtime(act1, root)
		check(bool(act1_rt.get("ok", false)), "Act I validate_runtime clean: %s" % str(act1_rt))

	print("PASS Goa'uld Dominion large maps & missions validated cleanly (village_raid, outpost, pyramid, hatak, escape)")
	await preload("res://tests/support/finish.gd").success(self)
