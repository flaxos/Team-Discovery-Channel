extends SceneTree
var failed := false
func _init() -> void: call_deferred("run")
func frames(count: int) -> void:
	for i in range(count): await physics_frame
func check(value: bool, message: String) -> void:
	if not value:
		failed = true
		push_error(message)
func run() -> void:
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	var squad := root.get_node("SquadManager") as SGCSquadManager
	var cm := root.get_node("CampaignManager")
	cm.reset_campaign()
	net.disconnect_game()
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	squad.configure(SquadCatalog.default_profile())
	net.host_squad_game(0, true)
	net.set_mission(SGCNetworkManager.MISSION_TRAVEL_INFILTRATION)
	(main.current_lobby as LobbyUI)._on_start_game_pressed()
	var deadline := Time.get_ticks_msec() + 40000
	while Time.get_ticks_msec() < deadline:
		if main.current_site is ModularMission and (main.current_site as ModularMission).is_started and main.current_gate_room.get_node("Players").get_child_count() == 4: break
		await frames(1)
	var home := main.current_gate_room as GateRoom
	var site := main.current_site as ModularMission
	var session := main.session
	check(home != null and site != null and site.is_started, "Production two-world squad mission loads")
	if home == null or site == null: quit(1); return
	check(home.players_container.get_child_count() == 4 and site.players_container.get_child_count() == 0, "All four begin at SGC briefing")
	for world: Node in [home, site]:
		for actor: Node in world.get_node("Players").get_children(): actor.set_physics_process(false)
		for actor: Node in world.get_node("Enemies").get_children(): actor.set_physics_process(false)
	var leader := home.players_container.get_node("-1") as PlayerController3D
	check(home.hud.local_player == leader, "SGC HUD recognizes stable actor identity")
	var terminal := home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	check(not terminal.authorize_orders(home.players_container.get_node("-2") as PlayerController3D), "AI vacancy cannot authorize human mission orders")
	check(terminal.authorize_orders(leader), "Selected human can authorize briefing through unchanged SGC terminal")
	var carter := home.players_container.get_node("-2") as PlayerController3D
	carter.health_component.current_health = 63.0
	carter.current_weapon.current_ammo = 11
	carter.medkit_charges = 1
	carter.turret_cooldown = 14.0
	home.stargate_mesh.reserve_connection(false)
	home.stargate_mesh.current_state = StargateRing.GateState.ACTIVE
	home.stargate_mesh.authorize_extraction()
	home.stargate_mesh._on_extraction_entered(carter)
	await frames(3)
	var away := site.players_container.get_node_or_null("-2") as PlayerController3D
	check(away != null and not home.players_container.has_node("-2"), "Bot travels as same stable slot without duplication")
	if away == null: net.disconnect_game(); main.queue_free(); await frames(3); quit(1); return
	away.set_physics_process(false)
	check(away.squad_member_id == "carter" and away.current_weapon.current_ammo == 11 and away.medkit_charges == 1 and away.health_component.current_health == 63.0, "AI transfer retains kit, used ammo and health")
	check(session.world_of(-2) == site and session.world_of(1) == home, "Actor placement and human lookup are independent")
	check(session.capture_state(away).player_identity == "squad:carter", "Campaign key remains member-specific across worlds")
	var survivor := (load("res://scenes/entities/MissionSurvivor.tscn") as PackedScene).instantiate() as MissionSurvivor
	site.allies_container.add_child(survivor)
	survivor.set_physics_process(false)
	survivor.leader_peer_id = away.peer_id
	check(survivor._resolve_leader() == away, "Rescued survivor follows stable squad actor IDs in the correct world")
	# Human travel changes presentation and gives following bots a physical gate goal.
	home.stargate_mesh._on_extraction_entered(leader)
	await frames(3)
	var human := site.players_container.get_node_or_null("-1") as PlayerController3D
	check(human != null and session.presented == site and site.hud.local_player == human, "Human travel switches correct camera/HUD and world")
	if human != null: human.set_physics_process(false)
	var follower := home.players_container.get_node("-3") as PlayerController3D
	check((follower.squad_brain.get("transit_goal") as Vector3).is_finite(), "Vacancy follows through actual gate rather than auto-dialing or teleporting")
	away.health_component.is_downed = true
	session.evaluate_outcome()
	check(session.result < 0, "Downed AI does not fail surviving split squad")
	for world: Node in [home, site]:
		for node: Node in world.get_node("Players").get_children():
			var actor := node as PlayerController3D
			actor.health_component.is_downed = true
	session.evaluate_outcome()
	check(session.result == 0, "All four downed, across worlds, ends mission in defeat")
	net.disconnect_game()
	main.queue_free()
	await frames(5)
	if failed: quit(1)
	else:
		print("PASS four-slot gate travel, carried state, human briefing/HUD and split-squad outcomes")
		await preload("res://tests/support/finish.gd").success(self)
