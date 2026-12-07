extends SceneTree

const GATE_ROOM_SCENE: String = "res://scenes/main/GateRoom.tscn"
const AIRMAN_SCENE: String = "res://scenes/entities/SGCAirman.tscn"
const JAFFA_SCENE: String = "res://scenes/entities/JaffaGuard.tscn"
const TURRET_SCENE: String = "res://scenes/props/DeployableTurret.tscn"
const PLAYER_SCENE: String = "res://scenes/entities/Player.tscn"


func _init() -> void:
	call_deferred(&"_run_tests")


func _run_tests() -> void:
	print("\n==================================================================")
	print("  TEST: FOOTHOLD ENDLESS BREACH & SUPPORTIVE AIRMEN BALANCE")
	print("==================================================================")

	await _test_1_airman_support_spread_reload_and_turret()
	await _test_2_airmen_alone_cannot_solo_wipe_foothold()
	await _test_3_wave_over_wave_and_coop_scaling()
	await _test_4_control_room_contestation_and_base_overrun()
	await _test_5_snapshot_replication()
	await _test_6_airman_turret_hysteresis_prevents_thrashing()

	print("\n==================================================================")
	print("  ALL FOOTHOLD ENDLESS & AIRMAN BALANCE TESTS PASSED!")
	print("==================================================================\n")
	quit(0)


func _test_1_airman_support_spread_reload_and_turret() -> void:
	print("[TEST 1/5] Verifying Airman MP5 spread, burst reload, and slowed AI turret...")
	var holder := Node3D.new()
	root.add_child(holder)

	var airman := (load(AIRMAN_SCENE) as PackedScene).instantiate() as SGCAirmanAI
	holder.add_child(airman)
	await process_frame

	assert(is_equal_approx(airman.weapon_damage, 9.0), "Airman MP5 damage should be 9.0 (got %.2f)" % airman.weapon_damage)

	var dirs: Array[Vector3] = []
	for _i: int in range(12):
		dirs.append(airman._apply_cone_spread(Vector3.FORWARD, airman.mp5_spread_deg))
	var max_diff := 0.0
	for d: Vector3 in dirs:
		max_diff = maxf(max_diff, dirs[0].angle_to(d))
	assert(max_diff > deg_to_rad(0.4), "MP5 spread must vary ray directions (max angle %.4f rad)" % max_diff)

	# Firing through a magazine transitions Airman to reloading
	airman.mp5_ammo_in_mag = 2
	airman.fire_cooldown = 0.0
	airman._burst_pause_timer = 0.0
	assert(airman._try_fire_mp5_burst(Vector3.FORWARD), "First burst round must fire")
	airman.fire_cooldown = 0.0
	airman._burst_pause_timer = 0.0
	assert(airman._try_fire_mp5_burst(Vector3.FORWARD), "Last round in mag must fire and trigger reload")
	assert(airman.is_reloading_mp5 and airman.mp5_ammo_in_mag == 0, "Empty mag must enter reload")
	assert(not airman._try_fire_mp5_burst(Vector3.FORWARD), "Cannot fire while reloading MP5")

	# AI turret slewing must not instant-snap 90 degrees in one physics step, and applies scaled AI damage
	var turret := (load(TURRET_SCENE) as PackedScene).instantiate() as DeployableTurret
	holder.add_child(turret)
	await process_frame
	airman._turret_aim_dir = Vector3.FORWARD
	var slewed := airman._slew_direction_toward(Vector3.FORWARD, Vector3.RIGHT, deg_to_rad(airman.turret_aim_slew_deg_per_s) * (1.0 / 60.0))
	assert(slewed.angle_to(Vector3.RIGHT) > deg_to_rad(80.0), "AI turret must slew gradually instead of instant snapping")

	var player_turret_target := (load(JAFFA_SCENE) as PackedScene).instantiate() as JaffaAI
	holder.add_child(player_turret_target)
	player_turret_target.global_position = Vector3(0.0, 0.0, -5.0)
	player_turret_target.set_physics_process(false)
	var hp_before: float = player_turret_target.health_component.current_health
	player_turret_target.health_component.take_damage(turret.damage * airman.turret_ai_damage_scale, turret, "50cal_heavy")
	var ai_dmg: float = hp_before - player_turret_target.health_component.current_health
	assert(ai_dmg < turret.damage * 0.6 and turret.damage >= 50.0, "AI turret damage scale must reduce per-hit turret damage while keeping player turret damage %.1f" % turret.damage)

	holder.queue_free()
	await process_frame
	print("[TEST 1/5] PASS: Supportive MP5 damage (9.0), cone spread, reload cycle & AI turret slew verified.")


func _test_2_airmen_alone_cannot_solo_wipe_foothold() -> void:
	print("[TEST 2/5] Simulating Airmen alone vs Wave 1 Foothold (passive player in Armory)...")
	var world := (load(GATE_ROOM_SCENE) as PackedScene).instantiate() as GateRoom
	root.add_child(world)

	var player := (load(PLAYER_SCENE) as PackedScene).instantiate() as PlayerController3D
	player.name = "1"
	player.position = Vector3(43.0, 0.5, 36.0)
	world.players_container.add_child(player)
	player.set_physics_process(false)

	var waves: WaveManager = world.wave_manager
	var gate: StargateRing = world.stargate_mesh
	gate.kawoosh_duration_s = 0.05
	waves.inbound_chevron_interval_s = 0.05
	waves.wormhole_duration_s = 38.0
	waves.inter_gate_recharge_s = 20.0
	waves.set_difficulty(WaveManager.DifficultyTier.EASY)

	# Trigger Red Alert so Airmen scramble as they do in live gameplay
	world._trigger_base_scramble()
	await physics_frame

	for _i: int in range(180):
		await physics_frame
		if waves.is_wormhole_open:
			break
	assert(waves.is_wormhole_open, "Wave 1 inbound wormhole must open")

	var peak_z: float = -20.0
	var max_compromise: float = 0.0
	var min_airman_hp_seen: float = 100.0
	var any_airman_downed_or_fell_back := false
	var any_past_gate_room := false

	# Run up to 1500 physics frames (~25 simulated seconds) at full Airmen vs Jaffa combat
	for step_idx: int in range(1500):
		await physics_frame
		max_compromise = maxf(max_compromise, waves.base_compromise_progress)
		for child: Node in world.get_node("Enemies").get_children():
			var j := child as JaffaAI
			if j != null and j.health_component != null and not j.health_component.is_dead:
				peak_z = maxf(peak_z, j.global_position.z)
				if j.global_position.z > 8.0:
					any_past_gate_room = true
		if world.allies_container != null:
			for ally: Node in world.allies_container.get_children():
				var a := ally as SGCAirmanAI
				if a != null and a.health_component != null:
					min_airman_hp_seen = minf(min_airman_hp_seen, a.health_component.current_health)
					if a.health_component.is_downed or a.health_component.is_dead or a._get_current_sector() != "GATE_ROOM":
						any_airman_downed_or_fell_back = true
		if step_idx >= 900 and any_past_gate_room and max_compromise > 0.0 and (min_airman_hp_seen < 100.0 or any_airman_downed_or_fell_back):
			break

	print("  Telemetry: airman_kills=%d, enemies_alive=%d, peak_z=%.1f, max_compromise=%.3f, min_airman_hp=%.1f, fell_back_or_downed=%s" % [
		waves.total_hostiles_eliminated, waves.enemies_alive, peak_z, max_compromise, min_airman_hp_seen, str(any_airman_downed_or_fell_back)
	])
	assert(waves.enemies_alive > 0, "Airmen alone must NOT insta-wipe Wave 1 Jaffa on the ramp (enemies_alive=%d)" % waves.enemies_alive)
	assert(any_past_gate_room and max_compromise > 0.0,
		"Without player resistance, Jaffa must breach past Gate Room (peak_z=%.1f, max_compromise=%.3f)" % [peak_z, max_compromise])
	assert(min_airman_hp_seen < 100.0 or any_airman_downed_or_fell_back,
		"Airmen must take real pressure/damage or fall back (min_hp=%.1f, fell_back_or_downed=%s)" % [min_airman_hp_seen, str(any_airman_downed_or_fell_back)])

	waves.end_mission()
	world.queue_free()
	await process_frame
	print("[TEST 2/5] PASS: Wave 1 pushed past Gate Room (peak_z=%.1fm, compromise=%.1f%%, min_airman_hp=%.0f)." % [
		peak_z, max_compromise * 100.0, min_airman_hp_seen
	])


func _test_3_wave_over_wave_and_coop_scaling() -> void:
	print("[TEST 3/5] Verifying endless wave escalation & co-op scaling profiles...")
	var waves := WaveManager.new()
	root.add_child(waves)

	var w1_solo := waves.get_wave_profile(1, 1, WaveManager.DifficultyTier.EASY)
	var w2_solo := waves.get_wave_profile(2, 1, WaveManager.DifficultyTier.EASY)
	var w4_solo := waves.get_wave_profile(4, 1, WaveManager.DifficultyTier.EASY)
	var w7_solo := waves.get_wave_profile(7, 1, WaveManager.DifficultyTier.EASY)
	var w2_quad := waves.get_wave_profile(2, 4, WaveManager.DifficultyTier.HARD)

	assert(int(w2_solo["initial_count"]) > int(w1_solo["initial_count"]), "Wave 2 initial hostiles must exceed Wave 1")
	assert(int(w4_solo["initial_count"]) > int(w2_solo["initial_count"]), "Wave 4 initial hostiles must exceed Wave 2")
	assert(float(w4_solo["rank_interval"]) < float(w1_solo["rank_interval"]), "Rank spawn interval must tighten across waves")
	assert(float(w4_solo["stream_interval"]) < float(w1_solo["stream_interval"]), "Reinforcement interval must tighten across waves")
	assert(int(w4_solo["reinforcement_batch"]) > int(w1_solo["reinforcement_batch"]), "Reinforcement batch size must grow by Wave 4+")
	assert(is_equal_approx(float(w1_solo["intermission_s"]), waves.inter_gate_recharge_s), "Wave 1 clear preserves base 20s recharge")
	assert(float(w4_solo["intermission_s"]) < float(w1_solo["intermission_s"]), "Higher endless waves shorten intermission")
	assert(bool(w4_solo["include_system_lord"]) and bool(w7_solo["include_system_lord"]), "Endless milestone Waves 4 and 7 deploy System Lord")
	assert(int(w2_quad["initial_count"]) > int(w2_solo["initial_count"]) and int(w2_quad["max_concurrent"]) > int(w2_solo["max_concurrent"]),
		"Co-op 4-player squads must scale incoming hostile counts & concurrency")

	waves.queue_free()
	await process_frame
	print("[TEST 3/5] PASS: Wave-over-wave & co-op scaling verified.")


func _test_4_control_room_contestation_and_base_overrun() -> void:
	print("[TEST 4/5] Verifying Control Room dialing lockout, compromise recovery & Base Overrun defeat...")
	var world := (load(GATE_ROOM_SCENE) as PackedScene).instantiate() as GateRoom
	root.add_child(world)
	var waves: WaveManager = world.wave_manager
	waves.set_difficulty(WaveManager.DifficultyTier.EASY)
	waves.defense_started = true
	waves.completed_incursions = 3
	waves.current_wave = 3

	var intruder := (load(JAFFA_SCENE) as PackedScene).instantiate() as JaffaAI
	intruder.name = "Intruder_ControlRoom"
	intruder.position = Vector3(0.0, 1.5, 14.0)
	world.get_node("Enemies").add_child(intruder)
	intruder.set_physics_process(false)

	waves._poll_base_sector_contestation(2.0)
	assert(waves.control_room_contested, "Jaffa inside Control Room must flag control_room_contested")
	assert(waves.contested_sectors.has(GateRoom.SECTOR_CONTROL_ROOM), "Contested sectors list must include CONTROL_ROOM")
	assert("CONTROL ROOM" in waves.dialing_block_reason(), "Control Room breach must lock outbound dialing until cleared")
	var risen: float = waves.base_compromise_progress
	assert(risen > 0.05, "Contested Control Room must advance base compromise progress (got %.3f)" % risen)

	# Clearing the Control Room allows outbound dialing and slowly recovers base stability
	intruder.health_component.take_damage(99999.0, null, "test")
	waves._poll_base_sector_contestation(1.0)
	assert(not waves.control_room_contested, "Clearing Control Room hostiles must restore dialing access")
	assert(waves.base_compromise_progress < risen, "Clearing inner sectors must begin recovering base compromise")

	# Re-breach to 100% triggers Base Overrun mission defeat
	var second_intruder := (load(JAFFA_SCENE) as PackedScene).instantiate() as JaffaAI
	second_intruder.name = "Intruder_Overrun"
	second_intruder.position = Vector3(0.0, 1.5, 14.0)
	world.get_node("Enemies").add_child(second_intruder)
	second_intruder.set_physics_process(false)
	waves.base_compromise_progress = 0.98
	waves._poll_base_sector_contestation(2.0)
	assert(waves.base_overrun_failed, "Reaching 100% base compromise must declare base_overrun_failed")
	assert(world.mission_result == 0, "Base Overrun must conclude mission in defeat (got %d)" % world.mission_result)
	assert("BASE COMPROMISED" in str(world.defense_debrief.get("title", "")), "Defeat debrief must identify Base Overrun cause")

	waves.end_mission()
	world.queue_free()
	await process_frame
	print("[TEST 4/5] PASS: Control Room lockout, recovery & Base Overrun defeat verified.")


func _test_5_snapshot_replication() -> void:
	print("[TEST 5/5] Verifying endless & breach snapshot replication onto client WaveManager...")
	var client_waves := WaveManager.new()
	client_waves.hostile_gate_activation_enabled = false
	root.add_child(client_waves)
	var seen_sig := {"ok": false}
	client_waves.base_compromise_changed.connect(func(p: float, s: PackedStringArray, c: bool) -> void:
		if is_equal_approx(p, 0.42) and c and s.has("CONTROL_ROOM"):
			seen_sig["ok"] = true
	)
	client_waves.sync_mission_snapshot([4, 3, 9, true, true, false, 0.0, 22.0, true, false, false, false, false, 31, 0.42, true, ["CONTROL_ROOM", "EAST_CORRIDOR"]])
	assert(seen_sig["ok"], "Client WaveManager must emit base_compromise_changed from snapshot")
	assert(client_waves.total_hostiles_eliminated == 31 and client_waves.endless_mode_active, "Snapshot must sync kills and endless_mode_active")

	client_waves.queue_free()
	await process_frame
	print("[TEST 5/5] PASS: Snapshot replication verified.")


func _test_6_airman_turret_hysteresis_prevents_thrashing() -> void:
	print("[TEST 6/6] Verifying Airman .50 cal turret mount/dismount hysteresis (zero 60Hz thrash)...")
	var world := (load(GATE_ROOM_SCENE) as PackedScene).instantiate() as GateRoom
	root.add_child(world)
	await process_frame

	var allies_node: Node = world.get_node_or_null("Allies")
	var enemies_node: Node = world.get_node_or_null("Enemies")
	assert(allies_node != null and enemies_node != null, "GateRoom Allies/Enemies nodes must exist")
	for child: Node in allies_node.get_children():
		child.queue_free()
	await process_frame

	var turret := (load(TURRET_SCENE) as PackedScene).instantiate() as DeployableTurret
	turret.position = Vector3(0.0, 0.05, 8.0)
	world.add_child(turret)

	var airman := (load(AIRMAN_SCENE) as PackedScene).instantiate() as SGCAirmanAI
	airman.position = Vector3(0.5, 0.05, 8.8)
	allies_node.add_child(airman)
	airman._modular_tactics = false

	var counts := {"mounted": 0, "dismounted": 0}
	airman.turret_mounted.connect(func(_t: DeployableTurret) -> void: counts["mounted"] += 1)
	airman.turret_dismounted.connect(func(_t: DeployableTurret) -> void: counts["dismounted"] += 1)

	for _i: int in range(10):
		await physics_frame
	assert(counts["mounted"] == 1 and airman.mounted_turret == turret,
		"Airman should mount adjacent uncrewed turret once (mounted=%d)" % counts["mounted"])

	# Spawn 2 Jaffa within close-quarters dismount range (4.5 m)
	for j_idx: int in range(2):
		var j := (load(JAFFA_SCENE) as PackedScene).instantiate() as JaffaAI
		j.name = "TurretPressure_%d" % j_idx
		j.position = Vector3(-1.5 + float(j_idx) * 3.0, 0.05, 5.0)
		enemies_node.add_child(j)
		j.set_physics_process(false)

	for _i: int in range(35):
		await physics_frame
	assert(counts["dismounted"] == 1 and counts["mounted"] == 1,
		"Airman must dismount cleanly without thrashing (mounted=%d, dismounted=%d)" % [counts["mounted"], counts["dismounted"]])

	# Clear pressure, let cooldown expire, remount, then verify yielding to player also avoids immediate re-mount
	for child: Node in enemies_node.get_children():
		child.queue_free()
	airman._turret_remount_cooldown = 0.0
	airman.global_position = turret.global_position + Vector3(0.0, 0.0, 1.0)
	for _i: int in range(10):
		await physics_frame
	assert(counts["mounted"] == 2 and airman.mounted_turret == turret,
		"Airman remounts after threat clears and cooldown expires (mounted=%d)" % counts["mounted"])

	var player := (load(PLAYER_SCENE) as PackedScene).instantiate() as PlayerController3D
	player.name = "1"
	player.position = turret.global_position + Vector3(1.8, 0.0, 0.0)
	world.players_container.add_child(player)
	player.set_physics_process(false)

	for _i: int in range(25):
		await physics_frame
	assert(counts["dismounted"] == 2 and counts["mounted"] == 2,
		"Yielding turret to nearby player must not bounce/re-mount (mounted=%d, dismounted=%d)" % [counts["mounted"], counts["dismounted"]])

	world.queue_free()
	await process_frame
	print("[TEST 6/6] PASS: Zero turret mount/dismount thrashing under threat or player yield.")
