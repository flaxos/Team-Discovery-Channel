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
	var campaign := root.get_node("CampaignManager")
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	var missions: Array[String] = []
	var lobby := main.current_lobby as LobbyUI
	for i in range(lobby.mission_option_button.item_count): missions.append(str(lobby.mission_option_button.get_item_metadata(i)))
	check(missions.size() == 7, "The public catalogue is preserved")
	for id: String in missions:
		campaign.reset_campaign()
		squad.configure(SquadCatalog.default_profile())
		net.host_squad_game(0, true)
		net.set_mission(id)
		lobby = main.current_lobby as LobbyUI
		lobby._on_start_game_pressed()
		var deadline := Time.get_ticks_msec() + 45000
		while Time.get_ticks_msec() < deadline:
			if main.current_gate_room != null and main.current_gate_room.has_node("Players") and main.current_gate_room.get_node("Players").get_child_count() == 4:
				if main.current_site == null or (main.current_site is ModularMission and (main.current_site as ModularMission).is_started): break
			await frames(1)
		check(main.current_gate_room != null, "Public mission launches: " + id)
		var count := 0
		for world: Node in main.worlds():
			for node: Node in world.get_node("Players").get_children():
				var actor := node as PlayerController3D
				actor.set_physics_process(false)
				count += 1
				check(actor.squad_slot_id in range(4) and actor.current_weapon.weapon_id == squad.slot(actor.squad_slot_id).primary, "Public mission uses actual selected squad kit: " + id)
		check(count == 4, "Public mission has exactly four operatives: " + id)
		net.disconnect_game()
		await frames(5)
	# Complete a production infiltration with four members and its actual stations.
	campaign.reset_campaign()
	squad.configure(SquadCatalog.default_profile())
	net.host_squad_game(0, true)
	net.set_mission(SGCNetworkManager.MISSION_GOAULD_INFILTRATION)
	(main.current_lobby as LobbyUI)._on_start_game_pressed()
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		if main.current_gate_room is ModularMission and (main.current_gate_room as ModularMission).is_started: break
		await frames(1)
	var mission := main.current_gate_room as ModularMission
	check(mission != null and mission.is_started, "Representative direct mission starts")
	if mission != null:
		for node: Node in mission.players_container.get_children(): node.set_physics_process(false)
		for node: Node in mission.enemies.get_children(): node.set_physics_process(false)
		var human := mission.players_container.get_node("-1") as PlayerController3D
		for step in range(2):
			var objective := mission.objectives.current()
			check(objective.kind == "interact", "Production infiltration station order")
			var station := mission.objectives._attachment_node(objective).get_node("MissionInteract") as MissionInteractable
			human.global_position = station.global_position + Vector3.UP * 0.1
			station.interact(human)
			await frames(2)
		check(mission.objectives.current().kind == "extract", "Human interactions unlock extraction")
		var extraction := mission.objectives.position_of(mission.objectives.current())
		for node: Node in mission.players_container.get_children(): (node as Node3D).global_position = extraction + Vector3.UP * 0.1
		await frames(5)
		check(mission.objectives.is_complete() and mission.mission_result == 1, "Whole standing squad extracts and completes mission")
	net.disconnect_game()
	main.queue_free()
	await frames(5)
	if failed: quit(1)
	else:
		print("PASS seven public squad launches and production infiltration completion")
		await preload("res://tests/support/finish.gd").success(self)
