extends SceneTree
## Sprint 71 verification:
##   1. Synthesized WAV contracts (sfx_glider_shriek, sfx_radio_chirp, sfx_hitmarker, sfx_hitmarker_kill,
##      sfx_shield_deflect, sfx_reload), DeathGliderAI SFX_SHRIEK_PATH, and UI bus routing.
##   2. Authoritative server->owner hitmarkers across NORMAL, SHIELD_BLOCKED, SHIELD_OVERLOAD, KILL,
##      DeployableTurret mounted_player forwarding, MissionDestructibleTarget kill, and self-damage suppression.
##   3. Directional HUD damage indicators: ahead (~0), right (+PI/2), behind (+/-PI), dedup, and 1.3s decay.
##   4. MissionDestructibleTarget _had_live_state late-join vs live sync semantics.
##   5. D-015 indoor matte material properties across SGCJaffaArmour, TransportRings, LabDataPatchDrive, DHDConsole.

const INFIL_SCENE: PackedScene = preload("res://scenes/mission/GoauldInfiltrationMission.tscn")
const JAFFA_SCENE: PackedScene = preload("res://scenes/entities/JaffaGuard.tscn")
const GLIDER_SCRIPT = preload("res://scripts/npc/DeathGliderAI.gd")

var _failures: int = 0


func _init() -> void:
	call_deferred(&"_run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("FAIL test_sprint71_combat_feedback_and_audio: " + msg)
		_failures += 1


func _check_wav(path: String, min_len: float, max_len: float) -> void:
	var wav := load(path) as AudioStreamWAV
	_check(wav != null and wav.get_length() >= min_len and wav.get_length() <= max_len,
		"%s length within [%.2f, %.2f]s (got %s)" % [path, min_len, max_len, str(wav.get_length() if wav else 0.0)])


func _run() -> void:
	# 1. Audio contracts & DeathGlider shriek path
	_check_wav("res://audio/sfx_glider_shriek.wav", 1.0, 1.8)
	_check_wav("res://audio/sfx_radio_chirp.wav", 0.1, 0.5)
	_check_wav("res://audio/sfx_hitmarker.wav", 0.03, 0.25)
	_check_wav("res://audio/sfx_hitmarker_kill.wav", 0.08, 0.35)
	_check_wav("res://audio/sfx_shield_deflect.wav", 0.12, 0.5)
	_check_wav("res://audio/sfx_reload.wav", 0.2, 0.8)
	_check(GLIDER_SCRIPT.SFX_SHRIEK_PATH == "res://audio/sfx_glider_shriek.wav",
		"DeathGliderAI uses dedicated sfx_glider_shriek.wav")
	_check(AudioServer.get_bus_index(&"UI") != -1, "AudioServer exposes UI bus")

	# 2. D-015 matte material checks on 4 prop/armour scenes
	var armour := (load("res://scenes/entities/SGCJaffaArmour.tscn") as PackedScene).instantiate() as Node3D
	var backing_plate := armour.get_node("FrontPlates/UpperPlate") as MeshInstance3D
	var bronze_mat := backing_plate.mesh.surface_get_material(0) as StandardMaterial3D
	var edge_mat := (armour.get_node("FrontPlates/TopEdge") as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
	_check(bronze_mat != null and is_zero_approx(bronze_mat.metallic) and bronze_mat.roughness >= 0.65,
		"SGCJaffaArmour bronze is matte D-015")
	_check(edge_mat != null and is_zero_approx(edge_mat.metallic) and edge_mat.roughness >= 0.55,
		"SGCJaffaArmour trim is matte D-015")
	armour.free()

	var rings := (load("res://scenes/props/TransportRings.tscn") as PackedScene).instantiate() as Node3D
	var floor_mat := (rings.get_node("FloorPlate") as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
	var ring_mat := (rings.get_node("RingsStack/Ring1") as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
	_check(floor_mat != null and is_zero_approx(floor_mat.metallic) and floor_mat.roughness >= 0.65,
		"TransportRings FloorPlate is matte dielectric")
	_check(ring_mat != null and ring_mat.metallic <= 0.25 and ring_mat.roughness >= 0.35,
		"TransportRings gold bands softened below harsh indoor metallic cap")
	rings.free()

	var patch := (load("res://scenes/props/LabDataPatchDrive.tscn") as PackedScene).instantiate() as Node3D
	var rom_mat := (patch.get_node("ROMMesh") as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
	_check(rom_mat != null and rom_mat.metallic <= 0.2 and rom_mat.emission_enabled,
		"LabDataPatchDrive reduces unmapped metallic while keeping emission")
	patch.free()

	var dhd := (load("res://scenes/props/DHDConsole.tscn") as PackedScene).instantiate() as Node3D
	var dhd_mat := (dhd.get_node("BaseMesh") as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
	_check(dhd_mat != null and is_zero_approx(dhd_mat.metallic) and dhd_mat.roughness >= 0.65,
		"DHDConsole housing steel is matte dielectric")
	dhd.free()

	# 3. Authoritative Hitmarkers & Directional Damage Indicators in a mission world
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	net.disconnect_game(true)
	net.parse_cli_arguments(PackedStringArray([]))
	net.set_mission(SGCNetworkManager.MISSION_GOAULD_INFILTRATION)
	_check(net.host_game(0) == OK, "Started offline host mission cleanly")
	var mission := INFIL_SCENE.instantiate() as ModularMission
	root.add_child(mission)
	while not mission.is_started:
		await _frames(1)

	var player := mission.players_container.get_node("1") as PlayerController3D
	player.set_physics_process(false)
	player.global_position = Vector3.ZERO
	player.rotation = Vector3.ZERO
	if player.camera != null:
		player.camera.global_basis = Basis.IDENTITY
	var hud := mission.hud as TacticalHUD
	_check(hud != null, "ModularMission has TacticalHUD")

	# Normal hit + kill hit on standard Jaffa
	var foe := JAFFA_SCENE.instantiate() as JaffaAI
	mission.enemies.add_child(foe)
	foe.set_physics_process(false)
	foe.global_position = Vector3(0.0, 0.0, -8.0)
	foe.health_component.max_health = 100.0
	foe.health_component.current_health = 100.0

	foe.health_component.take_damage(25.0, player, "bullet")
	_check(hud.get_hitmarker_kind() == HealthComponent.HIT_KIND_NORMAL and hud.get_hitmarker_timer() > 0.1,
		"Bullet hit triggers NORMAL hitmarker")
	foe.health_component.take_damage(200.0, player, "bullet")
	_check(hud.get_hitmarker_kind() == HealthComponent.HIT_KIND_KILL and hud.get_hitmarker_timer() > 0.18,
		"Fatal hit triggers KILL hitmarker")

	# Turret hitmarker routing via mounted_player
	var foe_turret := JAFFA_SCENE.instantiate() as JaffaAI
	foe_turret.name = "TurretTargetJaffa"
	mission.enemies.add_child(foe_turret, true)
	foe_turret.set_physics_process(false)
	var turret := DeployableTurret.new()
	mission.add_child(turret)
	turret.mounted_player = player
	hud._update_hitmarker_and_indicators(1.0)
	_check(is_zero_approx(hud.get_hitmarker_timer()), "Hitmarker expires cleanly after duration")
	foe_turret.health_component.take_damage(25.0, turret, "50cal_heavy")
	_check(hud.get_hitmarker_kind() == HealthComponent.HIT_KIND_NORMAL and hud.get_hitmarker_timer() > 0.1,
		"Mounted turret routes hitmarker to mounted_player")

	# Shield blocked vs Zat shield overload on Goa'uld Lord
	var boss := JAFFA_SCENE.instantiate() as JaffaAI
	boss.name = "ShieldedLord"
	boss.combat_role = JaffaAI.ROLE_GOAULD_LORD
	mission.enemies.add_child(boss, true)
	boss.set_physics_process(false)
	boss.health_component.take_damage(30.0, player, "bullet")
	_check(hud.get_hitmarker_kind() == HealthComponent.HIT_KIND_SHIELD_BLOCKED and hud.get_hitmarker_timer() > 0.1,
		"Deflected bullet triggers SHIELD_BLOCKED hitmarker")
	boss.health_component.apply_zat_shot(player)
	_check(hud.get_hitmarker_kind() == HealthComponent.HIT_KIND_SHIELD_OVERLOAD and hud.get_hitmarker_timer() > 0.18,
		"Zat shield overload triggers SHIELD_OVERLOAD hitmarker")

	# Self-damage must never trigger hitmarker
	hud._update_hitmarker_and_indicators(1.0)
	player.health_component.take_damage(10.0, player, "bullet")
	_check(is_zero_approx(hud.get_hitmarker_timer()), "Self-damage suppresses offensive hitmarker")

	# Destructible kill hitmarker + late-join vs live blast semantics
	var target_obj := MissionObjective.new()
	target_obj.id = &"test_dest"
	target_obj.kind = "destructible"
	target_obj.max_hull = 150.0
	target_obj.allow_c4_instant = true
	var dest_host := Node3D.new()
	dest_host.position = Vector3(5.0, 0.0, 5.0)
	mission.add_child(dest_host)
	var dt := MissionDestructibleTarget.new()
	dt.objective = target_obj
	dest_host.add_child(dt)
	dt.apply_hull_damage(10.0, player, "c4_explosion")
	_check(hud.get_hitmarker_kind() == HealthComponent.HIT_KIND_KILL and hud.get_hitmarker_timer() > 0.18,
		"C4 destruction triggers KILL hitmarker")

	var late_host := Node3D.new()
	mission.add_child(late_host)
	var dt_late := MissionDestructibleTarget.new()
	dt_late.objective = target_obj
	late_host.add_child(dt_late)
	dt_late.sync_state(0.0, 150.0, true)
	_check(not dt_late._had_live_state and dt_late.is_destroyed, "Late-join destructible snapshot stays non-animated")

	# Directional damage indicators: ahead (~0), right (~+PI/2), behind (~PI), dedup, and expiry
	hud._update_hitmarker_and_indicators(5.0)
	var src_ahead := Node3D.new()
	src_ahead.position = Vector3(0.0, 0.0, -10.0)
	mission.add_child(src_ahead)
	var src_right := Node3D.new()
	src_right.position = Vector3(10.0, 0.0, 0.0)
	mission.add_child(src_right)
	var src_behind := Node3D.new()
	src_behind.position = Vector3(0.0, 0.0, 10.0)
	mission.add_child(src_behind)
	player.health_component.take_damage(10.0, src_ahead, "plasma")
	player.health_component.take_damage(12.0, src_ahead, "plasma")  # dedups within ~18 deg
	player.health_component.take_damage(15.0, src_right, "plasma")
	player.health_component.take_damage(35.0, src_behind, "plasma")
	await _frames(1)
	_check(hud.get_damage_indicator_count() == 3, "Three distinct bearings tracked after ahead dedup (got %d)" % hud.get_damage_indicator_count())
	var angles: Array[float] = hud.get_damage_indicator_angles()
	_check(angles.size() == 3 and absf(angles[0]) < 0.15, "Ahead threat near 0 rad (%s)" % str(angles))
	_check(angles.size() == 3 and absf(angles[1] - PI * 0.5) < 0.15, "Right threat near +PI/2 rad (%s)" % str(angles))
	_check(angles.size() == 3 and absf(absf(angles[2]) - PI) < 0.15, "Behind threat near +/-PI rad (%s)" % str(angles))
	hud._update_hitmarker_and_indicators(1.3)
	_check(hud.get_damage_indicator_count() == 0, "Directional damage indicators decay cleanly after 1.3s")

	# Weapon reload SFX call & cleanup zero-orphan check
	if player.current_weapon != null:
		player.current_weapon.play_reload_sfx()
	mission.queue_free()
	await _frames(4)
	net.disconnect_game(true)
	await _frames(2)

	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0, "Zero orphan nodes in Sprint 71 unit suite")
	if _failures > 0:
		quit(1)
		return
	print("test_sprint71_combat_feedback_and_audio: PASS")
	await preload("res://tests/support/finish.gd").success(self)
