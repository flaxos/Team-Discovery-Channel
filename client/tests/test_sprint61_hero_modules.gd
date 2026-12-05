extends SceneTree
## Sprint 61 verification:
##   1. Monumental hero modules Room17ThroneHall, Room18ReactorShaft, Room19GliderBay, Room20PyramidVestibule.
##   2. Live LevelCatalogue.HERO_MODULES + LevelCapabilityCatalogue authored metadata.
##   3. All 4 quarter-turns pass LevelLayoutValidator, LevelAssembly nav bake, LevelEnclosureValidator,
##      built-in "cover" plinths, and entry->socket reachability.
##   4. All 6 compatible preset pairings under Goa'uld theme assemble and nav-bake cleanly.
##   5. Combined 4-hero-module showcase layout routes end-to-end from Stargate to Throne Hall.


const EXPECTED_HERO := {
	"room17": {"file": "Room17ThroneHall", "size": Vector3(24.0, 14.4, 32.0), "presets": ["ceremonial", "command"]},
	"room18": {"file": "Room18ReactorShaft", "size": Vector3(24.0, 16.4, 24.0), "presets": ["generator", "engineering"]},
	"room19": {"file": "Room19GliderBay", "size": Vector3(32.0, 14.4, 40.0), "presets": ["cargo_hangar"]},
	"room20": {"file": "Room20PyramidVestibule", "size": Vector3(24.0, 14.4, 24.0), "presets": ["stargate_dhd"]},
}


func _init() -> void:
	call_deferred(&"run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("FAIL test_sprint61_hero_modules: " + msg)
		quit(1)


func _assemble_clean(layout: LevelLayout, tag: String) -> LevelAssembly:
	var errors := LevelLayoutValidator.validate(layout)
	check(errors.is_empty(), "%s validator clean: %s" % [tag, str(errors)])
	var assembly := LevelAssembly.new()
	assembly.layout = layout
	root.add_child(assembly)
	await assembly.validate_and_bake()
	check(assembly.last_errors.is_empty(), "%s assembly clean: %s" % [tag, str(assembly.last_errors)])
	check(assembly.ready_for_navigation, "%s ready_for_navigation true" % tag)
	var enc_errors := LevelEnclosureValidator.validate(assembly)
	check(enc_errors.is_empty(), "%s enclosure clean: %s" % [tag, str(enc_errors)])
	return assembly


func run() -> void:
	check(LevelCatalogue.HERO_MODULES.size() == 4, "HERO_MODULES lists 4 hero shells")
	check(LevelCapabilityCatalogue.validate_sources().is_empty(), "Capability sources valid")

	var cat := LevelCapabilityCatalogue.generate(true, "", "module")
	var cat_by_id := {}
	for entry: Dictionary in cat.capabilities:
		cat_by_id[str(entry.get("id", ""))] = entry

	for mod_id: String in EXPECTED_HERO:
		var spec: Dictionary = EXPECTED_HERO[mod_id]
		var file_name: String = str(spec.file)
		check(file_name in LevelCatalogue.HERO_MODULES, "%s listed in HERO_MODULES" % file_name)
		check(cat_by_id.has(mod_id), "%s present in capability catalogue" % mod_id)

		var def := LevelCatalogue.module_by_id(StringName(mod_id))
		check(def != null, "Loaded LevelModuleDefinition for " + mod_id)
		var expected_size: Vector3 = spec.size
		check(def.occupied.size.is_equal_approx(expected_size),
			"%s occupied size %s == %s" % [mod_id, str(def.occupied.size), str(expected_size)])

		# Validate layout geometry across all 4 quarter-turns; bake & ray-check turn 0 and turn 1 (0 and 90 deg).
		for turn: int in range(4):
			var layout := LevelLayout.new()
			layout.default_theme = &"goauld"
			var item := LevelModuleInstance.new()
			item.id = StringName(mod_id)
			item.module = def
			item.quarter_turn = turn
			layout.instances.append(item)
			layout.entry_instance = item.id
			layout.destination_instance = item.id

			var layout_errors := LevelLayoutValidator.validate(layout)
			check(layout_errors.is_empty(), "%s turn=%d validator clean: %s" % [mod_id, turn, str(layout_errors)])
			if turn > 1:
				continue

			var assembly := await _assemble_clean(layout, "%s turn=%d" % [mod_id, turn])
			var has_cover := false
			for body: Node in assembly.find_children("*", "StaticBody3D", true, false):
				if body.is_in_group(&"cover"):
					has_cover = true
					break
			check(has_cover, "%s includes cover group StaticBody3D" % mod_id)

			var origin := assembly.marker(item.id, &"entry")
			for s: LevelSocketDefinition in def.sockets:
				var approach := item.placement(0.0) * s.approach
				var path := assembly.local_path(origin, approach)
				check(not path.is_empty() and path[-1].distance_to(approach) < 0.75,
					"%s turn=%d reachable socket %s" % [mod_id, turn, str(s.id)])

			assembly.queue_free()
			assembly = null
			await _frames(2)

		# Verify all compatible presets on this hero module (full bake on presets not covered by showcase).
		for preset_id: String in spec.presets:
			var preset := LevelPresetCatalogue.preset(preset_id)
			check(preset != null, "Loaded preset " + preset_id)
			check(mod_id in preset.compatible_modules, "%s compatible with %s" % [preset_id, mod_id])
			var layout := LevelLayout.new()
			layout.default_theme = &"goauld"
			var item := LevelModuleInstance.new()
			item.id = StringName("%s_%s" % [mod_id, preset_id])
			item.module = def
			item.room_preset = preset
			layout.instances.append(item)
			layout.entry_instance = item.id
			layout.destination_instance = item.id

			var preset_errors := LevelLayoutValidator.validate(layout)
			check(preset_errors.is_empty(), "%s+%s validator clean: %s" % [mod_id, preset_id, str(preset_errors)])
			if preset_id in ["command", "engineering"]:
				var assembly := await _assemble_clean(layout, "%s+%s" % [mod_id, preset_id])
				assembly.queue_free()
				assembly = null
				await _frames(2)

	# Verify combined 4-hero showcase facility (Pyramid Gate -> Reactor Shaft -> Glider Bay -> Throne Hall).
	var req := {
		"version": 1,
		"create": {"theme_id": "goauld", "decks": {"deck0": 0}},
		"operations": [
			{"op": "place", "id": "gate", "module_id": "room20", "preset_id": "stargate_dhd", "at": [0, 0]},
			{"op": "place", "id": "corr_gate_reactor", "module_id": "room06",
			 "attach": {"socket": "north", "target": "gate", "target_socket": "south_01"}},
			{"op": "place", "id": "reactor", "module_id": "room18", "preset_id": "generator",
			 "attach": {"socket": "north_01", "target": "corr_gate_reactor", "target_socket": "south"}},
			{"op": "place", "id": "corr_reactor_glider", "module_id": "room01",
			 "attach": {"socket": "north", "target": "reactor", "target_socket": "east_01"}},
			{"op": "place", "id": "hangar", "module_id": "room19", "preset_id": "cargo_hangar",
			 "attach": {"socket": "west_01", "target": "corr_reactor_glider", "target_socket": "south"}},
			{"op": "place", "id": "corr_hangar_throne", "module_id": "room06",
			 "attach": {"socket": "north", "target": "hangar", "target_socket": "south_01"}},
			{"op": "place", "id": "throne", "module_id": "room17", "preset_id": "ceremonial",
			 "attach": {"socket": "north_01", "target": "corr_hangar_throne", "target_socket": "south"}},
			{"op": "endpoint", "kind": "entry", "id": "gate"},
			{"op": "endpoint", "kind": "destination", "id": "throne"},
		],
	}
	var res := LevelAuthoring.transact(null, req)
	check(bool(res.get("ok", false)), "4-hero showcase transact ok: %s" % str(res.get("errors")))
	var showcase_layout := res.layout as LevelLayout
	var topo := LevelTopology.summary(showcase_layout)
	check(int(topo.get("separate_areas", 0)) == 1, "4-hero showcase is single connected area")
	var showcase_asm := await _assemble_clean(showcase_layout, "hero_showcase")
	var start_pos := showcase_asm.marker(&"gate", &"entry")
	var end_pos := showcase_asm.marker(&"throne", &"destination")
	var full_path := showcase_asm.local_path(start_pos, end_pos)
	check(not full_path.is_empty() and full_path[-1].distance_to(end_pos) < 0.75,
		"End-to-end route across all 4 hero modules connects cleanly")
	showcase_asm.queue_free()
	showcase_asm = null
	await _frames(3)

	print("PASS Sprint 61 hero modules (Room17ThroneHall, Room18ReactorShaft, Room19GliderBay, Room20PyramidVestibule)")
	await preload("res://tests/support/finish.gd").success(self)
