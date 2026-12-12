extends SceneTree
## Sprint 68 server AI & air-support 4-player stress benchmark across all 5 Operation Goa'uld Dominion acts:
##   - 4 active PlayerController3D operatives
##   - 24 active JaffaAI combatants
##   - 2 active DeathGliderAI aircraft executing orbit/dive/strafe loops
## Measures 600 settled physics frames per act and verifies p95 tick time <= 16.6 ms (60 Hz budget) with 0 orphans.

const JAFFA_SCENE: PackedScene = preload("res://scenes/entities/JaffaGuard.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/entities/Player.tscn")
const GLIDER_SCENE: PackedScene = preload("res://scenes/npc/DeathGlider.tscn")
const SHELL_SCENE: PackedScene = preload("res://scenes/mission/GoauldInfiltrationMission.tscn")

const ACTS: Array[Dictionary] = [
	{
		"label": "Act I (P3X-208 Village Raid)",
		"scene": "res://scenes/mission/GoauldDominionVillageRaidMission.tscn",
		"def": "",
		"mission_id": "travel_dominion_village_raid",
	},
	{
		"label": "Act II (P3X-403 Bastion)",
		"scene": "res://scenes/mission/GoauldInfiltrationMission.tscn",
		"def": "res://resources/missions/goauld_dominion_outpost.tres",
		"mission_id": "travel_dominion_outpost",
	},
	{
		"label": "Act III (P5C-353 Pyramid)",
		"scene": "res://scenes/mission/GoauldInfiltrationMission.tscn",
		"def": "res://resources/missions/goauld_dominion_pyramid.tres",
		"mission_id": "travel_dominion_pyramid",
	},
	{
		"label": "Act IV (OB-826 Ha'tak v2)",
		"scene": "res://scenes/mission/GoauldInfiltrationMission.tscn",
		"def": "res://resources/missions/goauld_dominion_hatak.tres",
		"mission_id": "travel_dominion_hatak",
	},
	{
		"label": "Act V (OB-826 Collapse Escape)",
		"scene": "res://scenes/mission/GoauldInfiltrationMission.tscn",
		"def": "res://resources/missions/goauld_dominion_escape.tres",
		"mission_id": "travel_dominion_escape",
	},
]

const TARGET_JAFFA_COUNT: int = 24
const TARGET_GLIDER_COUNT: int = 2
const TARGET_PLAYER_COUNT: int = 4
const WARMUP_FRAMES: int = 120
const SAMPLE_FRAMES: int = 600
const SCENARIO_SEED: int = 6800
const BUDGET_P95_MS: float = 16.6

var _failures: int = 0


func _init() -> void:
	call_deferred(&"_run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("FAIL test_sprint68_dominion_benchmark: " + msg)
		_failures += 1


func _collect_room_centers(mission: ModularMission) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	if mission.level != null:
		for child: Node in mission.level.get_children():
			var mod := child as Node3D
			if mod != null and not (child is ModularDoor):
				var pos := mod.global_position
				if pos.length_squared() > 0.1 or mod.name == "gate":
					pts.append(pos + Vector3(0.0, 0.25, 0.0))
	if pts.is_empty():
		pts.append(mission.global_position + Vector3(0.0, 0.25, 16.0))
	return pts


func _spawn_players(mission: ModularMission, anchors: Array[Vector3]) -> void:
	var base: Vector3 = mission.return_spawn_position(1) if mission.has_method(&"return_spawn_position") else anchors[0]
	for p_idx: int in range(TARGET_PLAYER_COUNT):
		var peer_id: int = p_idx + 1
		var p := mission.players_container.get_node_or_null(str(peer_id)) as PlayerController3D
		if p == null:
			p = PLAYER_SCENE.instantiate() as PlayerController3D
			p.name = str(peer_id)
			p.peer_id = peer_id
			mission.players_container.add_child(p)
			var anchor: Vector3 = anchors[p_idx % anchors.size()] if anchors.size() > 1 else (base + Vector3(float(p_idx) * 2.5 - 3.5, 0.1, 0.0))
			p.global_position = anchor
			p.velocity = Vector3.ZERO
		if p.health_component != null:
			p.health_component.max_health = 100000.0
			p.health_component.current_health = 100000.0


func _top_up_jaffa(mission: ModularMission, anchors: Array[Vector3]) -> void:
	var existing_jaffa: Array[JaffaAI] = []
	for child: Node in mission.enemies.get_children():
		var j := child as JaffaAI
		if j != null and is_instance_valid(j):
			existing_jaffa.append(j)
	for idx: int in range(existing_jaffa.size(), TARGET_JAFFA_COUNT):
		var j := JAFFA_SCENE.instantiate() as JaffaAI
		j.name = "BenchJaffa_%02d" % idx
		mission.enemies.add_child(j)
		var anchor: Vector3 = anchors[idx % anchors.size()]
		var angle: float = float(idx) * TAU / float(TARGET_JAFFA_COUNT)
		j.global_position = anchor + Vector3(cos(angle) * 4.5, 0.1, sin(angle) * 4.5)
		existing_jaffa.append(j)
	# Engage roughly half into active combat & alert states so AI LOS + movement ticks are hot.
	for i: int in range(existing_jaffa.size()):
		var j: JaffaAI = existing_jaffa[i]
		if j.health_component != null:
			j.health_component.max_health = 5000.0
			j.health_component.current_health = 5000.0
		if i % 2 == 0:
			j.awareness_level = JaffaPerception.Level.ALERTED
			j.current_state = JaffaAI.State.COMBAT


func _spawn_two_gliders(mission: ModularMission, anchors: Array[Vector3]) -> int:
	var spawned: Array[Node] = []
	if mission.has_method(&"spawn_air_raid"):
		spawned = mission.call(&"spawn_air_raid", TARGET_GLIDER_COUNT)
	if spawned.size() < TARGET_GLIDER_COUNT:
		var path := Path3D.new()
		path.name = "BenchFlightPath"
		var curve := Curve3D.new()
		var center: Vector3 = anchors[0] + Vector3(0.0, 48.0, 0.0)
		for k: int in range(8):
			var a: float = float(k) * TAU / 8.0
			curve.add_point(center + Vector3(cos(a) * 52.0, 0.0, sin(a) * 44.0))
		curve.closed = true
		path.curve = curve
		mission.add_child(path)
		for idx: int in range(spawned.size(), TARGET_GLIDER_COUNT):
			var dg := GLIDER_SCENE.instantiate() as DeathGliderAI
			dg.name = "BenchGlider_%d" % idx
			mission.enemies.add_child(dg)
			dg.set_flight_path(path)
			spawned.append(dg)
	for idx: int in range(spawned.size()):
		var dg := spawned[idx] as DeathGliderAI
		if dg != null:
			dg.orbit_duration_s = 0.45
			dg.telegraph_duration_s = 0.45
			dg.strafe_duration_s = 0.55
			dg._path_distance = float(idx) * 80.0
	return spawned.size()


func _bench_act(spec: Dictionary) -> void:
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	net.disconnect_game(true)
	net.parse_cli_arguments(PackedStringArray([]))
	net.set_mission(str(spec["mission_id"]))
	_check(_host_session(net) == OK, "Server started for %s" % str(spec["label"]))

	var mission: ModularMission
	var def_path: String = str(spec["def"])
	if def_path.is_empty():
		var scn := load(str(spec["scene"])) as PackedScene
		mission = scn.instantiate() as ModularMission
	else:
		mission = SHELL_SCENE.instantiate() as ModularMission
		mission.mission_id = str(spec["mission_id"])
		mission.definition = load(def_path) as MissionDefinition
	_check(mission != null, "Instantiated %s" % str(spec["label"]))
	root.add_child(mission)

	var boot_deadline: int = Time.get_ticks_msec() + 30000
	while not mission.is_started and Time.get_ticks_msec() < boot_deadline:
		await _frames(1)
	_check(mission.is_started and mission.setup_errors.is_empty(),
		"%s booted cleanly (errs=%s)" % [str(spec["label"]), str(mission.setup_errors)])

	var anchors: Array[Vector3] = _collect_room_centers(mission)
	_spawn_players(mission, anchors)
	# Protect the objective NPC as well: its death ends Act I and stops the AI,
	# which would silently turn the remaining sample into an idle-world benchmark.
	for survivor: Node in MissionWorld.in_group(mission, &"mission_survivor"):
		var health := survivor.get_node_or_null("HealthComponent") as HealthComponent
		if health != null:
			health.max_health = 100000.0
			health.current_health = 100000.0
	_top_up_jaffa(mission, anchors)
	var glider_count: int = _spawn_two_gliders(mission, anchors)

	var jaffa_count: int = 0
	for c: Node in mission.enemies.get_children():
		if c is JaffaAI and is_instance_valid(c):
			jaffa_count += 1
	var player_count: int = mission.players_container.get_child_count()
	_check(player_count >= TARGET_PLAYER_COUNT, "%s has %d operatives" % [str(spec["label"]), player_count])
	_check(jaffa_count >= TARGET_JAFFA_COUNT, "%s has %d Jaffa" % [str(spec["label"]), jaffa_count])
	_check(glider_count >= TARGET_GLIDER_COUNT, "%s has %d DeathGliders" % [str(spec["label"]), glider_count])

	# Settle actor/physics registration before measuring a ten-second combat window.
	await _frames(WARMUP_FRAMES)
	JaffaAI.perf_profile_enabled = true
	JaffaAI.reset_perf_counters()
	var tick_ms: Array[float] = []
	var phys_ms: Array[float] = []
	tick_ms.resize(SAMPLE_FRAMES)
	phys_ms.resize(SAMPLE_FRAMES)
	for f: int in range(SAMPLE_FRAMES):
		var t0: int = Time.get_ticks_usec()
		await physics_frame
		tick_ms[f] = float(Time.get_ticks_usec() - t0) / 1000.0
		phys_ms[f] = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var perf_summary := "cand=%d los_calls=%d los_rays=%d smoke=%d nearest_ms=%.1f" % [
		JaffaAI.perf_nearest_candidates,
		JaffaAI.perf_nearest_los_calls,
		JaffaAI.perf_los_rays_cast,
		JaffaAI.perf_smoke_checks,
		float(JaffaAI.perf_nearest_usec_total) / 1000.0,
	]
	JaffaAI.perf_profile_enabled = false
	var living_players := 0
	for operative: Node in mission.players_container.get_children():
		if operative is PlayerController3D and not operative.health_component.is_dead and not operative.health_component.is_downed:
			living_players += 1
	var living_jaffa := 0
	var living_gliders := 0
	for hostile: Node in mission.enemies.get_children():
		if hostile is JaffaAI and hostile.is_physics_processing() and not hostile.health_component.is_dead:
			living_jaffa += 1
	for aircraft: Node in MissionWorld.in_group(mission, &"aerial_hostiles"):
		if aircraft is DeathGliderAI and aircraft.health_component.current_health > 0.0 and not aircraft._combat_stopped:
			living_gliders += 1
	_check(mission.mission_result < 0, "%s stays active during sampling (%s)" % [str(spec["label"]), mission.failure_reason])
	_check(living_players >= TARGET_PLAYER_COUNT and living_jaffa >= TARGET_JAFFA_COUNT and living_gliders >= TARGET_GLIDER_COUNT,
		"%s retains the live stress workload after sampling (players=%d Jaffa=%d gliders=%d)" % [str(spec["label"]), living_players, living_jaffa, living_gliders])

	var sum_ms: float = 0.0
	for v: float in tick_ms:
		sum_ms += v
	var avg_ms: float = sum_ms / float(SAMPLE_FRAMES)
	var sorted_tick: Array[float] = tick_ms.duplicate()
	sorted_tick.sort()
	var p50_ms: float = sorted_tick[int(floor(float(SAMPLE_FRAMES) * 0.50))]
	var p95_ms: float = sorted_tick[int(floor(float(SAMPLE_FRAMES) * 0.95))]
	var max_ms: float = sorted_tick[SAMPLE_FRAMES - 1]

	var sorted_phys: Array[float] = phys_ms.duplicate()
	sorted_phys.sort()
	var phys_p95_ms: float = sorted_phys[int(floor(float(SAMPLE_FRAMES) * 0.95))]

	print("BENCH Sprint 68 %s: 4P=%d Jaffa=%d Gliders=%d live_end=%d/%d/%d avg=%.2fms p50=%.2fms p95=%.2fms max=%.2fms phys_p95=%.2fms [%s]" % [
		str(spec["label"]), player_count, jaffa_count, glider_count, living_players, living_jaffa, living_gliders, avg_ms, p50_ms, p95_ms, max_ms, phys_p95_ms, perf_summary
	])
	_check(p95_ms <= BUDGET_P95_MS,
		"%s p95 tick time %.2f ms exceeded %.1f ms budget" % [str(spec["label"]), p95_ms, BUDGET_P95_MS])

	for g: Node in mission.enemies.get_children():
		if g is DeathGliderAI:
			(g as DeathGliderAI).stand_down()
	mission.queue_free()
	await _frames(6)
	net.disconnect_game(true)
	await _frames(2)


func _run() -> void:
	print("BENCH protocol: warmup=%d samples=%d seed_base=%d budget=%.1fms" % [WARMUP_FRAMES, SAMPLE_FRAMES, SCENARIO_SEED, BUDGET_P95_MS])
	for index in range(ACTS.size()):
		seed(SCENARIO_SEED + index)
		await _bench_act(ACTS[index])
	await _frames(4)
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0,
		"Zero orphan nodes after all 5 Dominion act benchmarks (got %s)" % str(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)))
	if _failures > 0:
		quit(1)
		return
	print("test_sprint68_dominion_benchmark: PASS")
	await preload("res://tests/support/finish.gd").success(self)


## The normal regression retains its exact class-only workload. The deployment
## performance probe overrides this hook to exercise production vacancy bots too.
func _host_session(net: SGCNetworkManager) -> Error:
	return net.host_game(0)
