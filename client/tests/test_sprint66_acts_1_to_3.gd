extends SceneTree
## Sprint 66 Acts I-III integration & stealth/loud playthrough soak tests:
##   Act I   (GoauldDominionVillageRaidMission): Survivor + DeathGliderAI air raid + destructible relay +
##           GliderTransponder out-of-order recovery + stealth vs loud radio beats.
##   Act II  (goauld_dominion_outpost v2): Room18ReactorShaft + dual destructible cooling pylons + stealth
##           OB-826/P5C-353 nav link beat + Underlord Moloc 50% Phase 2 + cyclic bastion self-destruct seal.
##   Act III (goauld_dominion_pyramid v2): Room20PyramidVestibule + room09 adapter + Room17ThroneHall +
##           destructible vault reactor + stealth/loud OB-826 codex beats + Osiris 50% Phase 2 + collapse seal.

const ACT1_SCENE: PackedScene = preload("res://scenes/mission/GoauldDominionVillageRaidMission.tscn")
const SHELL_SCENE: PackedScene = preload("res://scenes/mission/GoauldInfiltrationMission.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/entities/Player.tscn")

const ACT2_DEF_PATH := "res://resources/missions/goauld_dominion_outpost.tres"
const ACT3_DEF_PATH := "res://resources/missions/goauld_dominion_pyramid.tres"

var _failures: int = 0


func _init() -> void:
	call_deferred(&"_run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("FAIL test_sprint66_acts_1_to_3: " + msg)
		_failures += 1


func _spawn_player(mission: ModularMission, pos: Vector3) -> PlayerController3D:
	var player := PLAYER_SCENE.instantiate() as PlayerController3D
	player.name = "1"
	player.peer_id = 1
	mission.players_container.add_child(player)
	player.global_position = pos
	player.velocity = Vector3.ZERO
	await _frames(2)
	if player.health_component != null:
		player.health_component.max_health = 100000.0
		player.health_component.current_health = 100000.0
	return player


func _boot_shell(mission_def_path: String, mission_key: String) -> ModularMission:
	var def := load(mission_def_path) as MissionDefinition
	_check(def != null, "Loaded mission definition " + mission_def_path)
	var mission := SHELL_SCENE.instantiate() as ModularMission
	mission.mission_id = mission_key
	mission.definition = def
	root.add_child(mission)
	var deadline: int = Time.get_ticks_msec() + 30000
	while not mission.is_started and Time.get_ticks_msec() < deadline:
		await _frames(1)
	_check(mission.is_started, "Mission started cleanly: " + mission_key)
	_check(mission.setup_errors.is_empty(), "%s setup_errors empty: %s" % [mission_key, ", ".join(mission.setup_errors)])
	return mission


func _find_door(level: LevelAssembly, sec_id: StringName) -> ModularDoor:
	for child: Node in level.get_children():
		var d := child as ModularDoor
		if d != null and d.is_security and d.security_id == sec_id:
			return d
	return null


func _find_boss(mission: ModularMission) -> JaffaAI:
	for child: Node in mission.enemies.get_children():
		var j := child as JaffaAI
		if j != null and j.combat_role == JaffaAI.ROLE_GOAULD_LORD:
			return j
	return null


func _run() -> void:
	await _test_act1_village_raid_stealth_and_loud()
	await _test_act2_outpost_bastion_flow()
	await _test_act3_pyramid_sanctuary_flow()
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0, "Zero orphan nodes after Sprint 66 Acts I-III soak")
	if _failures > 0:
		quit(1)
		return
	print("PASS Sprint 66 Acts I-III upgrades, stealth/loud flows, Death Gliders, destructible pylons & boss phases")
	await preload("res://tests/support/finish.gd").success(self)


func _test_act1_village_raid_stealth_and_loud() -> void:
	var mission := ACT1_SCENE.instantiate() as ModularMission
	root.add_child(mission)
	var deadline: int = Time.get_ticks_msec() + 30000
	while not mission.is_started and Time.get_ticks_msec() < deadline:
		await _frames(1)
	_check(mission.is_started, "Act I Village Raid started")
	_check(mission.setup_errors.is_empty(), "Act I setup_errors empty: " + ", ".join(mission.setup_errors))
	_check(mission.air_support != null and mission.air_support.get_child_count() == 1, "Act I auto-spawned 1 orbiting DeathGliderAI")
	_check(mission.events.fired.has("act1_opening_beat"), "Act I opening radio beat fired")

	var player := await _spawn_player(mission, Vector3(0.0, 0.1, 86.0))
	var survivor: Node = null
	var survivors: Array[Node] = MissionWorld.in_group(mission, &"mission_survivor")
	if not survivors.is_empty():
		survivor = survivors[0]
	_check(survivor != null, "Act I spawned MissionSurvivor in guardhouse_barracks")
	if survivor is Node3D:
		player.global_position = (survivor as Node3D).global_position + Vector3(1.2, 0.05, 0.0)
		await _frames(2)
		if survivor.has_method(&"interact"):
			survivor.call(&"interact", player)
		await _frames(2)
	_check(mission.objectives.index >= 1, "Act I Obj 0 rescue_elder completed")

	# Obj 1: destructible jammer while alarm stays calm -> fires both 50% threshold beat & stealth beat
	var jammer := mission.objectives.destructible_target(&"destroy_jammer")
	_check(jammer != null, "Act I destroy_jammer destructible target present")
	if jammer != null:
		jammer.apply_hull_damage(110.0, player, "bullet")
		await _frames(8)
		_check(mission.events.fired.has("act1_jammer_threshold"), "Act I jammer 50%% hull beat fired")
		jammer.apply_hull_damage(jammer.health_component.current_health + 10.0, player, "bullet")
		await _frames(3)
		_check(mission.events.fired.has("act1_stealth_relay_beat"), "Act I stealth beat fired on quiet jammer destruction")
	_check(mission.objectives.index >= 2, "Act I Obj 1 destroy_jammer completed")

	# Obj 2: Shoot down DeathGliderAI and recover GliderTransponder cleanly
	var glider := mission.air_support.get_child(0) as DeathGliderAI
	_check(glider != null, "Act I DeathGliderAI active")
	if glider != null:
		glider.crash_duration_s = 0.25
		glider.health_component.take_damage(glider.health_component.max_health + 50.0, player, "50cal_heavy")
		deadline = Time.get_ticks_msec() + 4000
		while glider.current_state != DeathGliderAI.State.DESTROYED and Time.get_ticks_msec() < deadline:
			await _frames(1)
		var xpdr := glider.dropped_transponder as GliderTransponder
		_check(xpdr != null and is_instance_valid(xpdr), "Act I downed Glider dropped transponder")
		if xpdr != null:
			player.global_position = xpdr.global_position + Vector3(1.1, 0.05, 0.0)
			await _frames(2)
			xpdr.interact(player)
			await _frames(2)
			_check(xpdr.is_recovered, "Act I player recovered GliderTransponder")
	_check(mission.objectives.index >= 3, "Act I Obj 2 recover_transponder completed")

	# Obj 3: outpost_command intel interaction -> final extract ready
	var cmd_station := mission.level.get_node("outpost_command").find_child("MissionInteract", true, false) as MissionInteractable
	_check(cmd_station != null, "Act I outpost_command console present")
	if cmd_station != null:
		player.global_position = cmd_station.global_position + Vector3(0.0, 0.05, 1.2)
		await _frames(2)
		cmd_station.interact(player)
		await _frames(2)
	_check(mission.objectives.index == 4 and mission.objectives.current().id == &"extract_gate", "Act I reached final extraction objective cleanly")

	# Raise alarm & verify loud radio beat triggers cleanly without errors
	mission.alert.last_known = player.global_position
	mission.alert._raise_alarm()
	await _frames(3)
	_check(mission.events.fired.has("act1_alarm_beat"), "Act I alarm_raised fired raid warning beat")

	mission.queue_free()
	await _frames(6)
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0, "Zero orphan nodes after Act I teardown")


func _test_act2_outpost_bastion_flow() -> void:
	var mission := await _boot_shell(ACT2_DEF_PATH, "goauld_dominion_outpost")
	var player := await _spawn_player(mission, mission.level.marker(&"gate", &"entry"))
	_check(mission.level.layout.instance(&"power_generator").module.id == &"room18", "Act II Reactor Shaft uses room18")

	var p1 := mission.objectives.destructible_target(&"disable_power")
	var p2 := mission.objectives.destructible_target(&"destroy_cooling_manifold")
	_check(p1 != null and p2 != null, "Act II both Room18 destructible pylons present")
	if p1 != null:
		p1.apply_hull_damage(160.0, player, "bullet")
		await _frames(8)
		_check(mission.events.fired.has("pylon_half_radio"), "Act II pylon 50%% beat fired")
		p1.apply_hull_damage(20.0, player, "c4_explosion")
		await _frames(3)
		_check(p1.is_destroyed, "Act II primary cooling pylon destroyed via C4")
	if p2 != null:
		p2.apply_hull_damage(p2.health_component.max_health + 10.0, player, "bullet")
		await _frames(3)
		_check(p2.is_destroyed, "Act II secondary cooling manifold destroyed via gunfire")
	_check(mission.objectives.index == 2, "Act II advanced cleanly past both cooling pylons")

	# Complete Comms download quietly -> stealth_nav_radio fires
	var nav_station := mission.level.get_node("comms_array").find_child("MissionInteract", true, false) as MissionInteractable
	_check(nav_station != null, "Act II comms_array MissionInteract present")
	if nav_station != null:
		player.global_position = nav_station.global_position + Vector3(0.0, 0.05, 1.0)
		await _frames(2)
		nav_station.interact(player)
		await _frames(2)
	_check(mission.events.fired.has("stealth_nav_radio"), "Act II stealth_nav_radio fired linking Act III coordinates")

	# Unlock outpost_command_seal
	var sec_station := mission.level.get_node("upper_east").find_child("MissionInteract", true, false) as MissionInteractable
	if sec_station != null:
		player.global_position = sec_station.global_position + Vector3(0.0, 0.05, 1.0)
		await _frames(2)
		sec_station.interact(player)
		await _frames(2)
	_check(mission.events.fired.has("unlock_outpost_command"), "Act II outpost_command_seal unlocked")

	# Test Underlord Moloc 50% Phase 2
	var moloc := _find_boss(mission)
	_check(moloc != null, "Act II Underlord Moloc boss spawned")
	if moloc != null:
		var shield := moloc.get_node_or_null("PersonalShield") as GoauldPersonalShield
		_check(shield != null, "Moloc has GoauldPersonalShield")
		if shield != null:
			shield._trigger_overload(player, "c4_explosion")
		var count_before: int = mission.enemies.get_child_count()
		moloc.health_component.take_damage(moloc.health_component.max_health * 0.6, player, "plasma")
		await _frames(10)
		_check(mission.events.fired.has("moloc_phase_two"), "Act II Moloc 50%% hull triggered spawn_boss_phase")
		_check(shield != null and shield.is_active(), "Act II Moloc shield recharged cleanly")
		_check(mission.enemies.get_child_count() == count_before + 2, "Act II Moloc Phase 2 spawned 2 escorts")

	# Trigger Upper Bridge self-destruct + cyclic hazard seal
	var bridge_station := mission.level.get_node("command_bridge").find_child("MissionInteract", true, false) as MissionInteractable
	if bridge_station != null:
		player.global_position = bridge_station.global_position + Vector3(0.0, 0.05, 1.0)
		await _frames(2)
		bridge_station.interact(player)
		await _frames(3)
	_check(mission.events.fired.has("start_outpost_escape"), "Act II 150s bastion collapse timer started")
	_check(mission.events.fired.has("hazard_command_seal_cycle"), "Act II cyclic command seal hazard active")
	var seal_door := _find_door(mission.level, &"outpost_command_seal")
	_check(seal_door != null and seal_door.locked, "Act II command seal latched by initial hazard toggle")

	mission.queue_free()
	await _frames(6)
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0, "Zero orphan nodes after Act II teardown")


func _test_act3_pyramid_sanctuary_flow() -> void:
	var mission := await _boot_shell(ACT3_DEF_PATH, "goauld_dominion_pyramid")
	var player := await _spawn_player(mission, mission.level.marker(&"gate", &"entry"))
	_check(mission.level.layout.instance(&"gate").module.id == &"room20", "Act III gate uses room20")
	_check(mission.level.layout.instance(&"throne_room").module.id == &"room17", "Act III throne_room uses room17")
	_check(mission.events.fired.has("pyramid_opening_beat"), "Act III opening radio beat fired")

	var sub_reactor := mission.objectives.destructible_target(&"cripple_sub_reactor")
	_check(sub_reactor != null, "Act III vault_generator destructible target present")
	if sub_reactor != null:
		sub_reactor.apply_hull_damage(150.0, player, "bullet")
		await _frames(8)
		_check(mission.events.fired.has("vault_half_radio"), "Act III vault 50%% radio beat fired")
		sub_reactor.apply_hull_damage(20.0, player, "c4_explosion")
		await _frames(3)
		_check(sub_reactor.is_destroyed, "Act III vault generator destroyed")

	# Raise alarm BEFORE downloading codex -> stealth codex beat suppressed cleanly; loud alert beat fires!
	mission.alert.last_known = player.global_position
	mission.alert._raise_alarm()
	await _frames(3)
	_check(mission.events.fired.has("alert_pyramid_notice"), "Act III alarm raised loud radio beat")

	var codex_station := mission.level.get_node("pyramid_archive").find_child("MissionInteract", true, false) as MissionInteractable
	if codex_station != null:
		player.global_position = codex_station.global_position + Vector3(0.0, 0.05, 1.0)
		await _frames(2)
		codex_station.interact(player)
		await _frames(2)
	_check(not mission.events.fired.has("codex_stealth_radio"), "Act III stealth codex beat suppressed when alarm was raised")

	# Release throne seal + trigger System Lord Osiris 50% Phase 2
	var cloister_station := mission.level.get_node("east_cloister_s").find_child("MissionInteract", true, false) as MissionInteractable
	if cloister_station != null:
		player.global_position = cloister_station.global_position + Vector3(0.0, 0.05, 1.0)
		await _frames(2)
		cloister_station.interact(player)
		await _frames(2)
	_check(mission.events.fired.has("unlock_throne_sanctuary"), "Act III throne seal opened")

	var osiris := _find_boss(mission)
	_check(osiris != null, "Act III System Lord Osiris boss spawned")
	if osiris != null:
		var shield := osiris.get_node_or_null("PersonalShield") as GoauldPersonalShield
		if shield != null:
			shield._trigger_overload(player, "c4_explosion")
		var before_count: int = mission.enemies.get_child_count()
		osiris.health_component.take_damage(osiris.health_component.max_health * 0.6, player, "plasma")
		await _frames(10)
		_check(mission.events.fired.has("osiris_phase_two"), "Act III Osiris 50%% hull triggered spawn_boss_phase")
		_check(shield != null and shield.is_active(), "Act III Osiris shield restored")
		_check(mission.enemies.get_child_count() == before_count + 2, "Act III Osiris Phase 2 spawned 2 Horus escorts in Room17ThroneHall")

	# Plant charge on Throne Dais -> Sanctuary Collapse timer + cyclic throne_seal hazard lock
	var dais_station := mission.level.get_node("throne_room").find_child("MissionInteract", true, false) as MissionInteractable
	if dais_station != null:
		player.global_position = dais_station.global_position + Vector3(0.0, 0.05, 1.0)
		await _frames(2)
		dais_station.interact(player)
		await _frames(3)
	_check(mission.events.fired.has("start_pyramid_escape"), "Act III 160s sanctuary collapse timer started")
	_check(mission.events.fired.has("hazard_throne_seal_cycle"), "Act III cyclic throne seal hazard started")

	mission.queue_free()
	await _frames(6)
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0, "Zero orphan nodes after Act III teardown")
