extends SceneTree
## Forward+ GPU visual capture for Sprint 56 (DISPLAY=:0 --path client --script res://tests/support/sprint56_visual_review.gd).

const MISSION := SGCNetworkManager.MISSION_TRAVEL_INFILTRATION


func _init() -> void:
	call_deferred(&"run")


func frames(count: int) -> void:
	for _i: int in range(count):
		await process_frame


func snap(output_dir: String, filename: String) -> void:
	await frames(10)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output_dir.path_join(filename))


func run() -> void:
	var net: SGCNetworkManager = root.get_node("NetworkManager") as SGCNetworkManager
	net.parse_cli_arguments(PackedStringArray(["--mission", MISSION]))
	var main: MainGameCoordinator = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(4)
	assert(net.host_game(0) == OK)
	(main.current_lobby as LobbyUI)._on_start_game_pressed()
	var home: GateRoom = null
	for _i: int in range(900):
		if main.current_gate_room != null and main.current_site != null:
			var s_node := main.current_site as ModularMission
			if s_node != null and s_node.is_started:
				home = main.current_gate_room as GateRoom
				break
		await physics_frame
	assert(home != null)
	var site := main.current_site as ModularMission
	var session := main.session
	await frames(12)

	root.size = Vector2i(1440, 900)
	var output: String = ProjectSettings.globalize_path("res://../build/sprint56/captures")
	DirAccess.make_dir_recursive_absolute(output)

	var player: PlayerController3D = home.players_container.get_node("1") as PlayerController3D
	player.set_physics_process(false)
	var shrouds := home.get_node_or_null("SectorShrouds")
	if shrouds != null:
		for c: Node in shrouds.get_children():
			c.hide()

	var cam := Camera3D.new()
	home.add_child(cam)
	cam.current = true
	home.hud.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# 1. Extended Level 27 overview (table, west/east/south aisles, spiral rail, gate overlook)
	cam.position = Vector3(5.2, 8.6, 22.8)
	cam.look_at(Vector3(-0.6, 6.2, 11.5))
	await snap(output, "01_l27_briefing_overview.png")

	# 2. South standing bay, terminal & 3 Map/Evidence Wall boards (AWAITING_ORDERS)
	cam.position = Vector3(0.0, 7.6, 19.3)
	cam.look_at(Vector3(0.0, 7.2, 25.7))
	await snap(output, "02_l27_standing_bay_orders.png")

	# 3. Shutters closed + emergency alarm lighting in extended Level 27
	home.toggle_observation_shutters(true)
	home.set_emergency_lights(true)
	for _i: int in range(90):
		await physics_frame
	cam.position = Vector3(3.8, 8.2, 21.5)
	cam.look_at(Vector3(0.0, 6.7, 9.0))
	await snap(output, "03_l27_briefing_shutters_alarm.png")
	home.toggle_observation_shutters(false)
	home.set_emergency_lights(false)
	for _i: int in range(90):
		await physics_frame

	# 4 & 5. Authorize orders & show live player HUD Orders Brief Modal
	var terminal: SGCBriefingTerminal = home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	cam.current = false
	player.camera.current = true
	player.global_position = Vector3(0.0, 5.55, 22.4)
	player.rotation.y = PI
	player.apply_transport_arrival(player.global_position)
	player._update_camera_and_occlusion(1.0 / 60.0)
	home.hud.show()
	terminal.interact(player)
	await snap(output, "05_hud_orders_modal.png")

	terminal.authorize_orders(player)
	home.hud.close_expedition_briefing()
	await frames(4)

	# 6. Live player with compact [TAB] Moving Orders Recap HUD open
	home.hud.toggle_brief_recap(1)
	player.global_position = Vector3(4.5, 5.55, 19.5)
	player.rotation.y = deg_to_rad(35.0)
	player.global_position = Vector3(4.2, 5.55, 20.5)
	player.apply_transport_arrival(player.global_position)
	player._update_camera_and_occlusion(1.0 / 60.0)
	await snap(output, "06_hud_moving_recap.png")
	home.hud.toggle_brief_recap(0)

	# 7. Simulate full return -> DEBRIEF_READY wall + playable SGC Debrief Modal
	home.stargate_mesh.kawoosh_duration_s = 0.05
	home.stargate_mesh.reserve_connection(false)
	home.stargate_mesh.current_state = StargateRing.GateState.ACTIVE
	home.stargate_mesh.authorize_extraction()
	home.stargate_mesh._on_extraction_entered(player)
	for _i: int in range(20):
		await physics_frame
	var p_site := site.players_container.get_node_or_null("1") as PlayerController3D
	if p_site != null:
		p_site.is_emerging_from_wormhole = false
		site.objectives.complete_interaction(site.objectives.definition.objectives[0])
		site.objectives.complete_interaction(site.objectives.definition.objectives[1])
		site.objectives.index = site.objectives.definition.objectives.size()
		await session.travel_player(p_site, site)
		for _w: int in range(65):
			await physics_frame
			await process_frame

	var returned := home.players_container.get_node_or_null("1") as PlayerController3D
	if returned != null:
		returned.set_physics_process(false)
		returned.is_emerging_from_wormhole = false
		returned.camera.current = false
		home.hud.hide()
		cam.current = true
		cam.position = Vector3(0.0, 7.6, 19.3)
		cam.look_at(Vector3(0.0, 7.4, 25.7))
		await snap(output, "04_l27_standing_bay_debrief.png")

		cam.current = false
		returned.camera.current = true
		returned.global_position = Vector3(0.0, 5.55, 22.4)
		returned.rotation.y = PI
		returned.apply_transport_arrival(returned.global_position)
		returned._update_camera_and_occlusion(1.0 / 60.0)
		home.hud.show()
		terminal.interact(returned)
		await snap(output, "07_hud_playable_debrief.png")

	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	main.queue_free()
	await frames(3)
	net.disconnect_game()
	print("Sprint 56 visual captures written to: ", output)
	await preload("res://tests/support/finish.gd").success(self)
