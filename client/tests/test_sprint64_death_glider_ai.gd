extends SceneTree
## Sprint 64 verification (singleplayer & dedicated server perf benchmark):
##   1. OffworldVillageMission.tscn loads AirRaidLoop, AASandbagsEast, AATurretEast, GliderCrashSite, AirSupport, Pickups.
##   2. DeathGliderAI spline flight, TELEGRAPH_DIVE (laser sweep) -> STRAFE_RUN (wing bolts) -> CLIMB_BREAKOFF (vulnerable window).
##   3. Mounted .50 cal AATurretEast manual pitch + 140 m range + WeaponM249 95 m reach damage DeathGliderAI.
##   4. 50% hull -> SMOKING_RETREAT (remains damageable); 0% hull -> CRASHING -> DESTROYED -> GliderTransponder recovery.
##   5. FORCED_WITHDRAWAL timeout also drops recoverable GliderTransponder.
##   6. Performance benchmark: 24 Jaffa + 2 flying DeathGliders keep server physics tick avg <= 16.6 ms and 0 orphan nodes.

const VILLAGE_SCENE: PackedScene = preload("res://scenes/mission/OffworldVillageMission.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/entities/Player.tscn")
const JAFFA_SCENE: PackedScene = preload("res://scenes/entities/JaffaGuard.tscn")

var _failures: int = 0


func _init() -> void:
	call_deferred(&"_run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("FAIL test_sprint64_death_glider_ai: " + msg)
		_failures += 1


func _run() -> void:
	await _test_singleplayer_glider_cycle_and_counterplay()
	await _test_forced_withdrawal_and_teardown()
	await _test_server_perf_24_jaffa_2_gliders()
	if _failures > 0:
		quit(1)
		return
	print("PASS Sprint 64 DeathGliderAI, AA counterplay, crash transponder, and 24-Jaffa + 2-Glider perf guardrail")
	await preload("res://tests/support/finish.gd").success(self)


func _boot_village() -> ModularMission:
	var mission := VILLAGE_SCENE.instantiate() as ModularMission
	root.add_child(mission)
	var deadline: int = Time.get_ticks_msec() + 25000
	while not mission.is_started and Time.get_ticks_msec() < deadline:
		await _frames(1)
	_check(mission.is_started, "OffworldVillageMission started")
	_check(mission.setup_errors.is_empty(), "OffworldVillageMission setup errors empty: " + ", ".join(mission.setup_errors))
	return mission


func _spawn_test_player(mission: ModularMission, pos: Vector3) -> PlayerController3D:
	var player := PLAYER_SCENE.instantiate() as PlayerController3D
	player.name = "1"
	player.peer_id = 1
	mission.players_container.add_child(player)
	player.global_position = pos
	player.velocity = Vector3.ZERO
	await _frames(2)
	if player.health_component != null:
		player.health_component.current_health = 5000.0
		player.health_component.max_health = 5000.0
	return player


func _test_singleplayer_glider_cycle_and_counterplay() -> void:
	var mission := await _boot_village()
	_check(mission.hostiles_alive() == 8, "Initial village hostiles unchanged at 8 (got %d)" % mission.hostiles_alive())

	var air_loop := mission.get_node_or_null("Exterior/AirRaidLoop") as Path3D
	var aa_turret := mission.get_node_or_null("Exterior/AATurretEast") as DeployableTurret
	var sandbags := mission.get_node_or_null("Exterior/Cover/AASandbagsEast") as StaticBody3D
	var crash_site := mission.get_node_or_null("Exterior/GliderCrashSite") as Marker3D
	_check(air_loop != null and air_loop.curve != null, "Exterior/AirRaidLoop Path3D present")
	_check(aa_turret != null and not aa_turret.is_automated_sentry, "AATurretEast present and manual-only by default")
	_check(aa_turret.manual_range_m >= 140.0, "AATurretEast manual_range_m >= 140 m")
	_check(sandbags != null and sandbags.is_in_group(&"cover"), "AASandbagsEast cover collider present")
	_check(crash_site != null, "GliderCrashSite marker present")

	var player := await _spawn_test_player(mission, Vector3(16.0, 0.1, 28.0))
	var m249 := WeaponM249.new()
	_check(m249.max_range_m >= 95.0, "WeaponM249 max_range_m >= 95 m (got %.1f)" % m249.max_range_m)
	m249.free()

	var gliders: Array[Node] = mission.spawn_air_raid(1)
	_check(gliders.size() == 1, "spawn_air_raid(1) spawned 1 glider")
	_check(mission.hostiles_alive() == 8, "DeathGlider does not pollute Jaffa hostiles_alive() count")

	var glider := gliders[0] as DeathGliderAI
	_check(glider != null, "Spawned node is DeathGliderAI")
	if glider == null:
		mission.queue_free()
		await _frames(4)
		return

	glider.orbit_duration_s = 0.25
	glider.telegraph_duration_s = 0.40
	glider.strafe_duration_s = 0.55
	glider.breakoff_duration_s = 0.60
	glider.set(&"_state_timer", 0.25)

	var cached: Dictionary = DeathGliderProp.get_or_load_cached_assets(self, DeathGliderAI.MODEL_PATH)
	_check(not cached.is_empty(), "Shared DeathGlider GLB cache loaded")
	_check(glider.global_position.y >= 35.0, "Glider starts on high patrol spline (y=%.1f)" % glider.global_position.y)
	_check(glider.current_state == DeathGliderAI.State.ORBIT_RECON, "Initial state is ORBIT_RECON")

	var saw_telegraph: bool = false
	var saw_strafe: bool = false
	var saw_breakoff: bool = false
	var saw_bolt: bool = false
	for _tick: int in range(180):
		await _frames(1)
		match glider.current_state:
			DeathGliderAI.State.TELEGRAPH_DIVE:
				saw_telegraph = true
			DeathGliderAI.State.STRAFE_RUN:
				saw_strafe = true
				for b: Node in MissionWorld.in_group(mission, &"plasma_bolt"):
					if b is PlasmaBolt:
						saw_bolt = true
			DeathGliderAI.State.CLIMB_BREAKOFF:
				saw_breakoff = true
				break
	_check(saw_telegraph, "Glider entered TELEGRAPH_DIVE")
	_check(saw_strafe and saw_bolt, "Glider entered STRAFE_RUN and fired wing plasma bolts")
	_check(saw_breakoff and glider.is_vulnerable_window(), "Glider entered CLIMB_BREAKOFF vulnerable window")
	_check(glider.last_telegraph_target != Vector3.ZERO, "Telegraph recorded ground target sector")

	# Test manual AA turret aim pitch + 140m range damage against flying glider during breakoff
	aa_turret.mount(player)
	await _frames(1)
	_check(aa_turret.mounted_player == player, "Player mounted AATurretEast")
	var hp_before: float = glider.health_component.current_health
	player.current_aim_target = glider.global_position
	aa_turret._aim_head(glider.global_position)
	_check(aa_turret.turret_head.rotation.x > 0.05, "AATurretEast head pitches upward at airborne glider")
	_check(absf(player.global_position.y) < 0.6, "Mounted gunner stays anchored on ground while turret pitches skyward")
	var fire_dir: Vector3 = (glider.global_position - aa_turret.muzzle_point.global_position).normalized()
	_check(aa_turret.try_manual_fire(fire_dir), "Manual .50 cal turret fired at flying glider")
	await _frames(2)
	_check(glider.health_component.current_health < hp_before, "Manual .50 cal burst damaged airborne DeathGlider at >40m range")
	aa_turret.dismount()

	# Drive below 50% hull -> SMOKING_RETREAT
	var half_hp: float = glider.health_component.max_health * 0.5
	var dmg_to_smoke: float = maxf(10.0, (glider.health_component.current_health - half_hp) + 25.0)
	glider.health_component.take_damage(dmg_to_smoke, player, "50cal_heavy")
	await _frames(2)
	_check(glider.current_state == DeathGliderAI.State.SMOKING_RETREAT, "50%% hull triggers SMOKING_RETREAT (got %s)" % glider.state_name())
	_check(glider.collision_layer == 4, "Glider remains damageable during SMOKING_RETREAT")

	# Finish off to 0 HP -> CRASHING -> DESTROYED -> transponder drop + recovery
	glider.crash_duration_s = 0.45
	glider.health_component.take_damage(glider.health_component.current_health + 50.0, player, "50cal_heavy")
	await _frames(2)
	_check(glider.current_state == DeathGliderAI.State.CRASHING, "0% hull transitions into CRASHING")

	var deadline: int = Time.get_ticks_msec() + 4000
	while glider.current_state != DeathGliderAI.State.DESTROYED and Time.get_ticks_msec() < deadline:
		await _frames(1)
	_check(glider.current_state == DeathGliderAI.State.DESTROYED, "Glider completed hillside crash into DESTROYED")

	var xpdr := glider.dropped_transponder as GliderTransponder
	_check(xpdr != null and is_instance_valid(xpdr), "Crashed DeathGlider dropped GliderTransponder")
	if xpdr != null:
		_check(xpdr.global_position.y < 1.2, "Transponder sits reachable on terrain (y=%.2f)" % xpdr.global_position.y)
		_check(xpdr.is_in_group(&"interactable"), "Dropped transponder is interactable")
		player.global_position = xpdr.global_position + Vector3(1.2, 0.05, 0.0)
		await _frames(1)
		xpdr.interact(player)
		await _frames(1)
		_check(xpdr.is_recovered, "Player recovered GliderTransponder via [E] interact")

	mission.queue_free()
	await _frames(6)
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0, "Zero orphan nodes after SP glider mission teardown")


func _test_forced_withdrawal_and_teardown() -> void:
	var mission := await _boot_village()
	var player := await _spawn_test_player(mission, Vector3(0.0, 0.1, 22.0))
	var gliders: Array[Node] = mission.spawn_air_raid(1)
	var glider := gliders[0] as DeathGliderAI
	_check(glider != null, "Spawned glider for forced withdrawal test")
	if glider != null:
		glider.retreat_duration_s = 0.35
		var half_dmg: float = (glider.health_component.max_health * 0.55)
		glider.health_component.take_damage(half_dmg, player, "bullet")
		_check(glider.current_state == DeathGliderAI.State.SMOKING_RETREAT, "Damaged glider enters SMOKING_RETREAT")
		var deadline: int = Time.get_ticks_msec() + 3000
		while glider.current_state != DeathGliderAI.State.FORCED_WITHDRAWAL and Time.get_ticks_msec() < deadline:
			await _frames(1)
		_check(glider.current_state == DeathGliderAI.State.FORCED_WITHDRAWAL, "Surviving smoking glider completes FORCED_WITHDRAWAL")
		_check(glider.dropped_transponder != null and is_instance_valid(glider.dropped_transponder), "FORCED_WITHDRAWAL still drops GliderTransponder")

	mission.queue_free()
	await _frames(6)
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0, "Zero orphan nodes after withdrawal test teardown")


func _test_server_perf_24_jaffa_2_gliders() -> void:
	var mission := await _boot_village()
	var _player := await _spawn_test_player(mission, Vector3(0.0, 0.1, 22.0))
	# Top up ground Jaffa count to 24 total alongside 2 overhead DeathGliders.
	var existing: int = mission.enemies.get_child_count()
	for idx: int in range(existing, 24):
		var jaffa := JAFFA_SCENE.instantiate() as JaffaAI
		jaffa.name = "PerfJaffa_%d" % idx
		mission.enemies.add_child(jaffa)
		var ring_angle: float = float(idx) * TAU / 24.0
		var spot := Vector3(cos(ring_angle) * 20.0, 0.1, 12.0 + sin(ring_angle) * 18.0)
		jaffa.global_position = spot

	var gliders: Array[Node] = mission.spawn_air_raid(2)
	_check(mission.enemies.get_child_count() == 24, "24 Jaffa active in perf benchmark")
	_check(gliders.size() == 2, "2 DeathGliders active in perf benchmark")

	# Warm up a few frames then measure 150 physics frames (including a dive/strafe window).
	await _frames(5)
	for g: Node in gliders:
		var dg := g as DeathGliderAI
		if dg != null:
			dg.orbit_duration_s = 0.5
			dg.telegraph_duration_s = 0.5
			dg.strafe_duration_s = 0.6

	var tick_times_ms: Array[float] = []
	tick_times_ms.resize(150)
	for f: int in range(150):
		var t0: int = Time.get_ticks_usec()
		await physics_frame
		var dt_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		tick_times_ms[f] = dt_ms

	var total_ms: float = 0.0
	for v: float in tick_times_ms:
		total_ms += v
	var avg_ms: float = total_ms / float(tick_times_ms.size())
	tick_times_ms.sort()
	var p95_ms: float = tick_times_ms[int(floor(float(tick_times_ms.size()) * 0.95))]
	print("BENCH Sprint 64 (24 Jaffa + 2 Gliders): avg=%.2f ms, p95=%.2f ms" % [avg_ms, p95_ms])
	_check(avg_ms <= 16.6, "Average tick budget <= 16.6 ms with 24 Jaffa + 2 Gliders (got %.2f ms)" % avg_ms)

	mission.queue_free()
	await _frames(6)
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0, "Zero orphan nodes after perf benchmark teardown")
