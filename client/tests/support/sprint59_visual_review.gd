extends SceneTree
## GPU Forward+ visual verification capture script for Sprint 59 Qualification ("The Missing Survey Ping — P2X-119"):
## 1. 01_sgc_qualification_brief_and_drill.png (SGC Level 27 briefing modal + Skip button + Qualification Coach drill strip)
## 2. 02_p2x119_gatehead_and_routes.png (P2X-119 safe gatehead + route junction view)
## 3. 03_p2x119_relay_discovery_and_dhd_idc.png (P2X-119 DHD GDO IDC error recovery prompt)
## 4. 04_sgc_qualification_debrief.png (SGC Level 27 debrief showing sabotage discovery, career-exclusion note & Proceed button)

var net: SGCNetworkManager
var main: MainGameCoordinator


func _init() -> void:
	call_deferred(&"run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		await process_frame


func _capture(path: String) -> void:
	await _frames(5)
	var img: Image = root.get_texture().get_image()
	assert(img != null and not img.is_empty(), "Captured image valid for " + path)
	var abs_path: String = ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	assert(img.save_png(abs_path) == OK, "Saved PNG: " + abs_path)
	print("CAPTURED:", abs_path)


func _cleanup() -> void:
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if is_instance_valid(main):
		main.queue_free()
		main = null
	await _frames(4)
	net.disconnect_game(true)


func run() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	var km := root.get_node_or_null("KeybindingManager")
	if km != null and km.has_method(&"reset_defaults"):
		km.call(&"reset_defaults", true)
	var cm := root.get_node_or_null("CampaignManager")
	if cm != null and cm.has_method(&"reset_campaign"):
		cm.call(&"reset_campaign")

	net.set_mission(SGCNetworkManager.MISSION_QUALIFICATION_SURVEY)
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(2)
	net.host_game(0)
	net.request_start_game()
	while main.current_gate_room == null or main.current_site == null or not (main.current_site as ModularMission).is_started:
		await _frames(1)

	var home := main.current_gate_room as GateRoom
	var site := main.current_site as ModularMission
	var sess: MissionSession = main.session
	var op1 := home.players_container.get_node("1") as PlayerController3D
	op1.health_component.current_health = 100000.0
	var term := home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	home.hud._update_qualification_coach()
	home.hud.open_expedition_briefing(sess, term, op1)
	await _capture("res://../build/sprint59/captures/01_sgc_qualification_brief_and_drill.png")
	home.hud.close_expedition_briefing()

	term.authorize_orders(op1)
	home.stargate_mesh.kawoosh_duration_s = 0.08
	home.stargate_mesh.reserve_connection(false)
	home.stargate_mesh.current_state = StargateRing.GateState.ACTIVE
	home.stargate_mesh.authorize_extraction()
	await sess.travel_player(op1, home)
	await _frames(4)

	var op_site := site.players_container.get_node("1") as PlayerController3D
	op_site.health_component.current_health = 100000.0
	var emerge_dl: int = Time.get_ticks_msec() + 5000
	while op_site.is_emerging_from_wormhole and Time.get_ticks_msec() < emerge_dl:
		await _frames(1)
	for _w: int in range(70):
		await _frames(1)
		if site.hud != null and not site.hud.is_wormhole_transit_active and _w > 10:
			break
	# Capture P2X-119 gatehead / route fork view
	op_site.global_position = site.level.marker(&"entry_junction", &"entry") + Vector3(0.0, 0.0, -2.2)
	op_site.rotation.y = PI
	site.hud._update_qualification_coach()
	await _capture("res://../build/sprint59/captures/02_p2x119_gatehead_and_routes.png")

	# Recover relay + dial DHD + trigger recoverable IDC error prompt for capture 3
	var console_node := site.level.get_node("relay_room").find_child("MissionInteract", true, false) as MissionInteractable
	for _t: int in range(30):
		op_site.global_position = console_node.global_position + Vector3(0.0, 0.0, 0.9)
		op_site.velocity = Vector3.ZERO
		console_node.interact(op_site)
		await _frames(2)
		if site.objectives.index >= 1:
			break
	op_site.global_position = site.dialing_console.global_position + Vector3(0.0, 0.0, 1.35)
	op_site.velocity = Vector3.ZERO
	await _frames(6)
	site.dialing_console.start_dialing(op_site)
	for _c: int in range(7):
		site.dialing_console.input_glyph(site.dialing_console.chevron_sequence[site.dialing_console.current_chevron_index])
	var wrong: String = "DOWN" if site.dialing_console.gdo_sequence[0] != "DOWN" else "UP"
	site.dialing_console.input_glyph(wrong)
	await _frames(4)
	await _capture("res://../build/sprint59/captures/03_p2x119_relay_discovery_and_dhd_idc.png")

	# Recover IDC and return home for capture 4
	for _b: int in range(4):
		site.dialing_console.input_glyph(site.dialing_console.gdo_sequence[site.dialing_console.gdo_index])
	await sess.travel_player(op_site, site)
	for _w2: int in range(70):
		await _frames(1)
		if home.hud != null and not home.hud.is_wormhole_transit_active and _w2 > 12:
			break
	home.hud.open_expedition_briefing(sess, term, home.players_container.get_node("1") as PlayerController3D)
	await _capture("res://../build/sprint59/captures/04_sgc_qualification_debrief.png")

	await _cleanup()
	await _frames(6)
	print("PASS Sprint 59 GPU visual review captures")
	quit(0)
