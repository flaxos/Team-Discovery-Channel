extends SceneTree
var failed := false
func _init() -> void: call_deferred("run")
func check(value: bool, message: String) -> void:
	if not value:
		failed = true
		push_error(message)
func frames(count: int) -> void:
	for i in range(count): await physics_frame
func run() -> void:
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	var squad := root.get_node("SquadManager") as SGCSquadManager
	net.disconnect_game()
	var profile := SquadCatalog.default_profile()
	profile.slots[2] = SquadCatalog.member_slot("sg3_heavy_2", 2)
	squad.configure(profile)
	net.set_mission(SGCNetworkManager.MISSION_GOAULD_INFILTRATION)
	net.host_squad_game(0, true)
	var mission := (load("res://scenes/mission/GoauldInfiltrationMission.tscn") as PackedScene).instantiate() as ModularMission
	root.add_child(mission)
	while not mission.is_started: await frames(1)
	for actor: Node in mission.players_container.get_children(): actor.set_physics_process(false)
	for node: Node in mission.enemies.get_children():
		node.set_physics_process(false)
		node.position.y -= 100
	var carter := mission.players_container.get_node("-2") as PlayerController3D
	var heavy := mission.players_container.get_node("-3") as PlayerController3D
	check(heavy.current_weapon.weapon_id == "m249", "Marine AI uses production SAW")
	var target := (load("res://scenes/entities/JaffaGuard.tscn") as PackedScene).instantiate() as JaffaAI
	mission.enemies.add_child(target, true)
	target.set_physics_process(false)
	target.health_component.max_health = 1000.0
	target.health_component.current_health = 1000.0
	carter.global_position = Vector3(7.0, 0.05, 15.0)
	carter.rotation = Vector3.ZERO
	heavy.global_position = Vector3(20, 0.05, 15)
	mission.players_container.get_node("-1").position.x = 40
	mission.players_container.get_node("-4").position.x = 45
	target.global_position = carter.global_position + Vector3(0, 0, -4.0)
	await frames(2)
	var ammo := carter.current_weapon.current_ammo
	var hp := target.health_component.current_health
	carter.squad_brain.set("target", target)
	carter.squad_brain.call("_combat", 0.1)
	check(carter.current_weapon.current_ammo == ammo - 1, "AI firing consumes the selected real weapon magazine")
	check(target.health_component.current_health < hp, "AI production P90 shot actually damages enemy")
	carter.current_weapon.current_ammo = 0
	carter.squad_brain.call("_combat", 0.1)
	check(carter.current_weapon.is_reloading, "AI reload uses production weapon timer and reserves")
	carter.current_weapon.is_reloading = false
	carter.current_weapon.reserve_ammo = 0
	carter.squad_brain.call("_combat", 0.1)
	check(carter.active_slot == 2 and carter.current_weapon.weapon_id == "zat", "AI uses its actual selected sidearm when primary ammunition is exhausted")
	carter.health_component.current_health = 30.0
	var medkits := carter.medkit_charges
	carter.squad_brain.call("_use_gadget", 0)
	check(carter.medkit_charges == medkits - 1 and carter.health_component.current_health > 30.0, "AI field aid consumes equipped medkit and heals")
	var before := mission.get_node("FieldKitDeployments").get_child_count()
	carter._use_field_kit_on_server(PlayerController3D.FieldKitAction.SATCHEL, 0)
	check(mission.get_node("FieldKitDeployments").get_child_count() == before, "Unequipped explosives cannot be deployed by a direct action call")
	var leader := mission.players_container.get_node("-1") as PlayerController3D
	leader.global_position = heavy.global_position + Vector3(0.5, 0, 0.5)
	var result := squad.issue_order(leader, 6, heavy.global_position, 2)
	check(result.message.contains(heavy.player_callsign), "Order targets chosen roster member")
	heavy.squad_brain.call("tick", 0.016)
	check(heavy.turret_cooldown > 0.0 and is_instance_valid(heavy.active_turret), "Explicit heavy gadget order deploys real M2 and cooldown")
	check(carter.turret_cooldown == 0.0, "Heavy order does not grant other members portable M2")
	var mounted := heavy.active_turret
	carter.global_position = mounted.global_position + mounted.turret_head.global_basis.z * 1.2
	leader.global_position = mounted.global_position + Vector3(0.5, 0, 0.5)
	squad.issue_order(leader, 3, mounted.global_position, 1)
	carter.squad_brain.call("tick", 0.016)
	check(carter.mounted_turret == mounted, "A non-heavy can obey a world-mounted M2 order without gaining a portable M2")
	carter.squad_brain.call("command", "follow", Vector3.INF)
	check(carter.mounted_turret == null, "Regroup dismounts real weapon before following")
	var smoke := heavy.smoke_grenades_count
	heavy.squad_brain.call("_use_gadget", 1)
	check(heavy.smoke_grenades_count == smoke - 1, "Second gadget uses production smoke charge")
	var tealc := mission.players_container.get_node("-4") as PlayerController3D
	# Move clear of the just-deployed M2: production aid requires a clear handoff.
	carter.global_position = Vector3(7.0, 0.05, 15.0)
	tealc.global_position = carter.global_position + Vector3(0.5, 0, 0.5)
	tealc.health_component.current_health = 20.0
	carter.health_component.current_health = carter.health_component.max_health
	carter._next_field_aid_ms = 0
	await frames(2)
	check(float(carter.field_aid_offer(tealc).heal) > 0.0, "Wounded AI has a valid production aid offer")
	carter.squad_brain.call("tick", 0.016)
	check(tealc.health_component.current_health > 20.0, "Medic aids wounded AI squadmates as well as humans")
	carter.apply_external_impulse(Vector3(5, 0, 0))
	check(carter.external_impulse_velocity.x > 0.0, "AI receives the same physical boss knockback")
	carter.apply_disorientation(0.1, 0.5, 0.5)
	carter._step_player_physics(0.2)
	check(is_zero_approx(carter.disorientation_timer) and is_equal_approx(carter.disorientation_speed_scale, 1.0), "AI concussion expires instead of leaving a permanent slow")
	mission.queue_free()
	await frames(3)
	net.disconnect_game()
	squad.profile = {}
	if failed: quit(1)
	else:
		print("PASS real AI weapons, reload, aid, explicit heavy gadget and action restrictions")
		await preload("res://tests/support/finish.gd").success(self)
