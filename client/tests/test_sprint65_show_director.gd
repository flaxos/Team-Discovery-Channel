extends SceneTree
## Sprint 65 verification:
##   1. Existing .tres mission resources validate with 0 errors under extended Sprint 65 schemas.
##   2. MissionAuthoring inspect / apply / decode / encode round-trip preserves Sprint 65 fields.
##   3. Destructible objectives accept gunfire, Zat structural shots, and allow_c4_instant explosions cleanly.
##   4. Non-blocking HUD radio beats (D-011) queue sequentially without pausing tree or altering mouse mode.
##   5. stealth_preserved diverges cleanly between quiet completion and raised alarm.
##   6. hull_threshold at 50% restores System Lord GoauldPersonalShield and spawns boss escorts on navmesh.
##   7. toggle_hazard_lock flips & cyclically toggles named security doors cleanly with 0 orphan nodes on teardown.

const INFILTRATION_SCENE: PackedScene = preload("res://scenes/mission/GoauldInfiltrationMission.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/entities/Player.tscn")
const LORD_SCENE: PackedScene = preload("res://scenes/entities/GoauldSystemLord.tscn")
const Fixture = preload("res://tests/support/sprint65_director_fixture.gd")

var _failures: int = 0


func _init() -> void:
	call_deferred(&"_run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("FAIL test_sprint65_show_director: " + msg)
		_failures += 1


func _run() -> void:
	_test_backward_compatibility_and_authoring_round_trip()
	await _test_director_gameplay_flows()
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0, "Zero orphan nodes on Sprint 65 exit")
	if _failures > 0:
		quit(1)
		return
	print("PASS Sprint 65 Show Director, destructible objectives, stealth branch, radio queue, boss phase & hazard lock")
	await preload("res://tests/support/finish.gd").success(self)


func _test_backward_compatibility_and_authoring_round_trip() -> void:
	for tres_path: String in [
		"res://resources/missions/offworld_village.tres",
		"res://resources/missions/goauld_infiltration.tres",
		"res://resources/missions/alpha_site_rescue.tres",
		"res://resources/missions/sgc_qualification.tres",
		"res://resources/missions/hatak_cargo_hangar.tres",
	]:
		if not ResourceLoader.exists(tres_path):
			continue
		var res := load(tres_path) as MissionDefinition
		_check(res != null, "Loaded resource " + tres_path)
		if res != null:
			var errs: PackedStringArray = res.validate()
			_check(errs.is_empty(), "Backward-compatible validation clean on %s: %s" % [tres_path, ", ".join(errs)])

	var dir_def: MissionDefinition = Fixture.build_director_definition()
	var dir_errs: PackedStringArray = dir_def.validate()
	_check(dir_errs.is_empty(), "Director MissionDefinition validates cleanly: " + ", ".join(dir_errs))

	var inspected: Dictionary = MissionAuthoring.inspect_mission(dir_def, "res://virtual/director.tres", "test")
	var clone: MissionDefinition = MissionAuthoring._copy_mission(dir_def)
	var ops_result: Dictionary = MissionAuthoring.apply_mission(clone, {
		"version": 1,
		"operations": [
			{
				"op": "update_objective",
				"id": "sabotage_generator",
				"max_hull": 180.0,
				"allow_c4_instant": false,
			},
			{
				"op": "set_triggers",
				"triggers": inspected.get("triggers", []),
			},
		],
	})
	_check(bool(ops_result.get("ok", false)), "MissionAuthoring apply_mission round-trip ok: " + str(ops_result.get("errors", [])))
	var round_tripped := ops_result.get("mission") as MissionDefinition
	_check(round_tripped != null and is_equal_approx(round_tripped.objectives[0].max_hull, 180.0), "Updated max_hull persisted cleanly")
	_check(round_tripped.triggers.size() == dir_def.triggers.size(), "All Sprint 65 triggers round-tripped cleanly")
	var found_stealth_beat := false
	for tr: MissionTrigger in round_tripped.triggers:
		if tr.id == &"stealth_preserved_gen" and tr.radio_beat != null and tr.radio_beat.speaker == "GEN. HAMMOND":
			found_stealth_beat = true
	_check(found_stealth_beat, "MissionRadioBeat sub-resource round-tripped cleanly")


func _test_director_gameplay_flows() -> void:
	var mission := INFILTRATION_SCENE.instantiate() as ModularMission
	mission.definition = Fixture.build_director_definition()
	root.add_child(mission)

	var deadline: int = Time.get_ticks_msec() + 25000
	while not mission.is_started and Time.get_ticks_msec() < deadline:
		await _frames(1)
	_check(mission.is_started, "Infiltration director mission started cleanly")
	_check(mission.setup_errors.is_empty(), "No mission setup errors: " + ", ".join(mission.setup_errors))

	var player := PLAYER_SCENE.instantiate() as PlayerController3D
	player.name = "1"
	player.peer_id = 1
	mission.players_container.add_child(player)
	await _frames(2)
	if player.health_component != null:
		player.health_component.max_health = 50000.0
		player.health_component.current_health = 50000.0

	var gen_target := mission.objectives.destructible_target(&"sabotage_generator")
	var cmd_target := mission.objectives.destructible_target(&"download_records")
	_check(gen_target != null and cmd_target != null, "Both MissionDestructibleTarget colliders attached")
	_check(gen_target.collision_layer == 4, "Destructible collider sits on combat hit Layer 4")

	# 1. Damage core with bullets down to 60 HP (30% hull <= 50% threshold) -> hull_threshold triggers radio beat!
	gen_target.apply_hull_damage(140.0, player, "bullet")
	await _frames(8)
	_check(mission.events.fired.has("core_half_radio_beat"), "50%% hull_threshold fired core_half_radio_beat")
	_check(mission.hud != null and mission.hud.is_radio_beat_visible(), "Non-blocking HUD radio beat visible")
	_check(mission.hud.get_active_radio_speaker().contains("CARTER"), "HUD radio beat speaker matches CARTER")
	_check(not paused, "D-011: SceneTree never paused on radio beat")
	_check(mission.hud.radio_panel.mouse_filter == Control.MOUSE_FILTER_IGNORE, "D-011: Radio panel ignores mouse input")

	# 2. Zat shot on structural target reduces HP instead of bio-stun/2-shot kill
	var before_zat: float = gen_target.health_component.current_health
	gen_target.health_component.apply_zat_shot(player)
	await _frames(2)
	_check(not gen_target.is_destroyed and gen_target.health_component.current_health < before_zat, "Zat shot deals calibrated structural damage")

	# 3. Finish core cleanly while stealth is preserved (alarm NOT raised) -> stealth_preserved fires + queues Hammond beat!
	gen_target.apply_hull_damage(gen_target.health_component.current_health + 10.0, player, "bullet")
	await _frames(4)
	_check(gen_target.is_destroyed, "sabotage_generator destroyed cleanly")
	_check(mission.objectives.index == 1, "Mission advanced from destructible Obj 0 to Obj 1")
	_check(mission.events.fired.has("generator_releases_command"), "generator_releases_command fired")
	_check(mission.events.fired.has("stealth_preserved_gen"), "stealth_preserved fired when alarm stayed calm")
	_check(mission.hud.get_radio_queue_size() >= 1 or mission.hud.get_active_radio_speaker().contains("HAMMOND"), "Second radio beat queued behind Carter beat cleanly")

	# 4. Raise alarm BEFORE completing Obj 1 so stealth_preserved_cmd MUST NOT fire!
	mission.alert.last_known = player.global_position
	mission.alert._raise_alarm()
	await _frames(2)
	_check(mission.alert.is_raised(), "Alarm raised cleanly for loud branch test")

	# Destroy Obj 1 cleanly via allow_c4_instant = true (only 20 nominal dmg triggers full 250 HP instant breach!)
	cmd_target.apply_hull_damage(20.0, player, "c4_explosion")
	await _frames(4)
	_check(cmd_target.is_destroyed, "C4 explosion instantly breached allow_c4_instant destructible objective")
	_check(mission.objectives.index == 2, "Mission advanced to extract objective cleanly")
	_check(not mission.events.fired.has("stealth_preserved_cmd"), "stealth_preserved suppressed after alarm raised")

	# 5. toggle_hazard_lock toggles cmd_command door cyclically!
	_check(mission.events.fired.has("hazard_cycle_command"), "toggle_hazard_lock trigger fired")
	var cmd_door: ModularDoor = null
	for child: Node in mission.level.get_children():
		var d := child as ModularDoor
		if d != null and d.security_id == &"cmd_command":
			cmd_door = d
			break
	_check(cmd_door != null, "Located cmd_command security door")
	var lock_state_0: bool = cmd_door.locked if cmd_door != null else false
	await _frames(24)  # 0.4s > 0.25s cycle period
	var lock_state_1: bool = cmd_door.locked if cmd_door != null else lock_state_0
	_check(lock_state_1 != lock_state_0, "toggle_hazard_lock cyclically toggled door lock state")

	# 6. System Lord boss 50% HP -> spawn_boss_phase restores shield + spawns 2 escorts on navmesh!
	var lord := LORD_SCENE.instantiate() as JaffaAI
	lord.name = "BossApophis"
	lord.combat_role = JaffaAI.ROLE_GOAULD_LORD
	lord.boss_display_name = "Apophis Guard"
	mission.enemies.add_child(lord)
	var lord_spot: Vector3 = NavigationServer3D.map_get_closest_point(mission.level.navigation_map, mission.level.marker(&"cmd_command", &"entry"))
	lord.global_position = lord_spot
	await _frames(2)
	var shield := lord.get_node_or_null("PersonalShield") as GoauldPersonalShield
	_check(shield != null, "System Lord has GoauldPersonalShield")
	if shield != null:
		shield._trigger_overload(player, "c4_explosion")
		_check(not shield.is_active(), "Boss shield overloaded before phase 2 trigger")
	var enemies_before: int = mission.enemies.get_child_count()
	lord.health_component.take_damage(lord.health_component.max_health * 0.6, player, "plasma")
	await _frames(10)  # >= 0.08s hull poll interval
	_check(mission.events.fired.has("system_lord_phase_two"), "50%% boss hull_threshold triggered spawn_boss_phase")
	_check(shield != null and shield.is_active() and is_equal_approx(shield.energy, shield.max_energy), "Boss Phase 2 restored full GoauldPersonalShield")
	_check(mission.enemies.get_child_count() == enemies_before + 2, "Boss Phase 2 spawned 2 Horus/Shock escort guards")

	mission.queue_free()
	await _frames(6)
