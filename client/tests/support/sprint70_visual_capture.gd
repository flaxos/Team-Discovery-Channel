extends SceneTree
## Sprint 70 Forward+ visual capture script (1280x720):
##   01_glider_bay_unified_label_and_wreck.png (1 active clean HullLabel + 1 charred tilted Death Glider wreck)
##   02_throne_hall_clean_nameplates.png         (Local nameplate hidden, ally nameplate clear/clean at distance)
##   03_tauri_alpha_site_portal.png              (Tau'ri Alpha Site dielectric bulkhead seal + steel ModularDoor)

const HATAK_SCENE: PackedScene = preload("res://scenes/mission/GoauldDominionHatakMission.tscn")
const OUTPOST_SCENE: PackedScene = preload("res://scenes/mission/GoauldDominionOutpostMission.tscn")
const ALPHA_SCENE: PackedScene = preload("res://scenes/mission/AlphaSiteRescueMission.tscn")
const JAFFA_SCENE: PackedScene = preload("res://scenes/entities/JaffaGuard.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/entities/Player.tscn")
const OUT_DIR := "../build/sprint70/captures"


func _init() -> void:
	call_deferred(&"_run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		await process_frame


func _save_shot(name_str: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var dir_abs := ProjectSettings.globalize_path("res://" + OUT_DIR)
	DirAccess.make_dir_recursive_absolute(dir_abs)
	var file_path := dir_abs.path_join(name_str)
	var err := img.save_png(file_path)
	print("CAPTURE %s -> %s (err=%s, %dx%d)" % [name_str, file_path, str(err), img.get_width(), img.get_height()])


func _attach_camera(parent_node: Node, pos: Vector3, look_at_pt: Vector3) -> Camera3D:
	var cam := Camera3D.new()
	cam.current = true
	cam.fov = 68.0
	cam.far = 350.0
	parent_node.add_child(cam)
	cam.global_position = pos
	cam.look_at(look_at_pt, Vector3.UP)
	return cam


func _freeze_mission_pawns(mission: Node) -> void:
	for group_name: String in ["Allies", "Enemies"]:
		var grp := mission.get_node_or_null(group_name)
		if grp == null:
			continue
		for child: Node in grp.get_children():
			if child.has_method(&"is_boss") and bool(child.call(&"is_boss")):
				child.queue_free()
				continue
			child.set_physics_process(false)
			child.set_process(false)


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Run without --headless for Forward+ GPU captures")
		quit(1)
		return
	create_timer(40.0).timeout.connect(func() -> void:
		push_error("sprint70_visual_capture timed out")
		quit(2)
	)
	root.size = Vector2i(1280, 720)
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	net.disconnect_game(true)
	net.set_mission("travel_dominion_hatak")
	net.host_game(0)

	var hatak := HATAK_SCENE.instantiate() as ModularMission
	hatak.mission_id = "travel_dominion_hatak"
	hatak.definition = load("res://resources/missions/goauld_dominion_hatak.tres") as MissionDefinition
	hatak.is_presented = true
	root.add_child(hatak)
	while not hatak.is_started:
		await _frames(1)
	_freeze_mission_pawns(hatak)
	await _frames(2)

	# Shot 1: Act IV Glider Armoury destructible ordnance console (destroyed wreck) or Room 19 Glider Bay
	var glider_armoury := hatak.level.get_node("glider_armoury") as Node3D
	var d_ammo := hatak.objectives.destructible_target(&"destroy_glider_ammo")
	var d_reactor := hatak.objectives.destructible_target(&"overload_scale_reactor")
	if d_ammo != null:
		hatak.objectives.index = 2
		hatak.objectives._show()
		d_ammo.refresh()
		if d_reactor != null:
			d_reactor._apply_destroyed_visuals(false)
	var cam1 := _attach_camera(
		hatak,
		glider_armoury.to_global(Vector3(-2.6, 2.2, 2.2)),
		glider_armoury.to_global(Vector3(3.3, 0.7, -3.4))
	)
	await _frames(14)
	await _save_shot("01_glider_bay_unified_label_and_wreck.png")
	cam1.queue_free()

	# Shot 2: Clean Nameplate3D (local player hidden + ally visible cleanly in Throne Hall + Herak)
	var throne := hatak.level.get_node("flagship_throne") as Node3D
	var dais := throne.find_child("dais", true, false) as Node3D
	var focus2 := dais.global_position
	var local_p := hatak.players_container.get_node_or_null("1") as PlayerController3D
	if local_p != null:
		local_p.is_emerging_from_wormhole = false
		local_p.set_physics_process(false)
		local_p.global_position = focus2 + Vector3(-1.4, 0.1, -4.2)
		local_p.look_at(focus2, Vector3.UP)
	var ally := PLAYER_SCENE.instantiate() as PlayerController3D
	ally.name = "2"
	ally.peer_id = 2
	hatak.players_container.add_child(ally, true)
	ally.set_physics_process(false)
	ally.is_local_authority = false
	ally.global_position = focus2 + Vector3(2.2, 0.1, -3.5)
	ally.get_node("Nameplate3D").call(&"setup", ally, false)
	ally.get_node("Nameplate3D").call(&"set_callsign", "CARTER", "TECH SPECIALIST")

	var herak := JAFFA_SCENE.instantiate() as JaffaAI
	herak.combat_role = JaffaAI.ROLE_GOAULD_LORD
	herak.boss_display_name = "First Prime Herak"
	hatak.enemies.add_child(herak)
	herak.set_physics_process(false)
	herak.global_position = focus2 + Vector3(-2.0, 0.2, -1.0)
	if hatak.hud != null:
		hatak.hud.visible = true
		hatak.hud.local_player = local_p
		hatak.hud._update_boss_bar()
	var cam2 := _attach_camera(hatak, focus2 + Vector3(-0.2, 2.3, -7.2), focus2 + Vector3(0.0, 1.0, 0.0))
	await _frames(14)
	await _save_shot("02_throne_hall_clean_nameplates.png")
	cam2.queue_free()
	hatak.queue_free()
	await _frames(4)
	net.disconnect_game(true)

	# Shot 3: Tau'ri Alpha Site interior with dielectric portal seal + steel ModularDoor
	net.set_mission("alpha_site_rescue")
	net.host_game(0)
	var alpha := ALPHA_SCENE.instantiate() as ModularMission
	alpha.mission_id = "alpha_site_rescue"
	alpha.definition = load("res://resources/missions/alpha_site_rescue.tres") as MissionDefinition
	alpha.is_presented = true
	root.add_child(alpha)
	while not alpha.is_started:
		await _frames(1)
	_freeze_mission_pawns(alpha)
	var hub := alpha.level.get_node_or_null("checkpoint") as Node3D
	if hub == null:
		for c: Node in alpha.level.get_children():
			if c is LevelModule:
				hub = c as Node3D
				break
	var focus3 := hub.global_position if hub != null else Vector3.ZERO
	var cam3 := _attach_camera(alpha, focus3 + Vector3(2.2, 2.0, 2.2), focus3 + Vector3(-3.0, 1.2, -3.0))
	if alpha.hud != null:
		alpha.hud.visible = false
	await _frames(14)
	await _save_shot("03_tauri_alpha_site_portal.png")
	cam3.queue_free()
	alpha.queue_free()
	await _frames(4)
	net.disconnect_game(true)

	# Shot 4: Act II Outpost destructible pylon active + reactor core wrecked/charred cleanly
	net.set_mission("travel_dominion_outpost")
	net.host_game(0)
	var outpost := OUTPOST_SCENE.instantiate() as ModularMission
	outpost.mission_id = "travel_dominion_outpost"
	outpost.definition = load("res://resources/missions/goauld_dominion_outpost.tres") as MissionDefinition
	outpost.is_presented = true
	root.add_child(outpost)
	while not outpost.is_started:
		await _frames(1)
	_freeze_mission_pawns(outpost)
	var gen := outpost.level.get_node("power_generator") as Node3D
	var dt0 := outpost.objectives.destructible_target(&"disable_power")
	if dt0 != null:
		dt0.apply_hull_damage(99999.0, null, "c4_explosion")
	await _frames(4)
	var gen_focus := gen.to_global(Vector3(0.0, 1.3, 4.5))
	var cam4 := _attach_camera(outpost, gen.to_global(Vector3(-3.2, 2.4, -2.5)), gen_focus)
	if outpost.hud != null:
		outpost.hud.visible = false
	await _frames(12)
	await _save_shot("04_outpost_reactor_wreck_vs_active.png")
	cam4.queue_free()
	outpost.queue_free()
	await _frames(4)
	net.disconnect_game(true)
	quit(0)
