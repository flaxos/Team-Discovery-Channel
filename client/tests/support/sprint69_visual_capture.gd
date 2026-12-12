extends SceneTree
## Sprint 69 Forward+ visual capture script (1280x720):
##   01_upper_security_fixed.png   (GoauldSecurityConsole + textured door + dielectric portal + hidden Herak HUD behind walls)
##   02_room17_throne_hall_herak.png (GoauldThroneDais + GoauldSystemLordThrone + LOS Herak boss bar visible)
##   03_room19_glider_bay_pallets.png (Death Gliders + MothershipCargoPallet + hero lighting)
##   04_sarcophagus_and_barricade.png (GoauldSarcophagus + GoauldSecurityConsole + GoauldWeaponRack / security door lock glow)

const HATAK_SCENE: PackedScene = preload("res://scenes/mission/GoauldDominionHatakMission.tscn")
const INFIL_SCENE: PackedScene = preload("res://scenes/mission/GoauldInfiltrationMission.tscn")
const JAFFA_SCENE: PackedScene = preload("res://scenes/entities/JaffaGuard.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/entities/Player.tscn")
const OUT_DIR := "../build/sprint69/captures"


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


func _freeze_and_hide_pawns(mission: Node) -> void:
	for group_name: String in ["Allies", "Players", "Enemies"]:
		var grp := mission.get_node_or_null(group_name)
		if grp == null:
			continue
		for child: Node in grp.get_children():
			if child.has_method(&"is_boss") and bool(child.call(&"is_boss")):
				child.queue_free()
				continue
			child.set_physics_process(false)
			child.set_process(false)
			if group_name != "Enemies" and child is Node3D:
				(child as Node3D).visible = false


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Run without --headless for real Forward+ screenshots")
		quit(1)
		return
	create_timer(35.0).timeout.connect(func() -> void:
		push_error("sprint69_visual_capture timed out")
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

	_freeze_and_hide_pawns(hatak)
	var player := PLAYER_SCENE.instantiate() as PlayerController3D
	player.name = "CapturePlayer"
	player.peer_id = 1
	hatak.players_container.add_child(player, true)
	player.visible = false
	await _frames(2)

	var throne_room := hatak.level.get_node_or_null("flagship_throne") as Node3D
	var upper_sec := hatak.level.get_node_or_null("upper_security") as Node3D
	var hero_pos: Vector3 = throne_room.global_position if throne_room != null else Vector3.ZERO
	var sec_pos: Vector3 = upper_sec.global_position if upper_sec != null else Vector3.ZERO

	var herak := JAFFA_SCENE.instantiate() as JaffaAI
	herak.name = "HerakCaptureBoss"
	herak.combat_role = JaffaAI.ROLE_GOAULD_LORD
	herak.boss_display_name = "First Prime Herak"
	hatak.enemies.add_child(herak)
	herak.set_physics_process(false)
	herak.awareness_level = JaffaPerception.Level.UNAWARE
	herak.current_state = JaffaAI.State.IDLE

	# Shot 1: Put unalerted Herak behind a closed wall within <= 22m of player in UPPER SECURITY
	herak.global_position = sec_pos + Vector3(-12.0, 0.25, -2.0)
	player.global_position = sec_pos + Vector3(1.2, 0.1, 2.2)
	if hatak.hud != null:
		hatak.hud.visible = true
		hatak.hud.local_player = player
		hatak.hud._update_boss_bar()
	var cam1 := _attach_camera(hatak, sec_pos + Vector3(2.4, 2.0, 2.6), sec_pos + Vector3(-2.6, 0.9, -3.2))
	await _frames(14)
	print("SHOT1 boss_panel.visible=", hatak.hud.boss_panel.visible if hatak.hud != null and hatak.hud.boss_panel != null else false)
	await _save_shot("01_upper_security_fixed.png")
	cam1.queue_free()

	# Shot 2: Room 17 Throne Hall (Dais + System Lord Throne + Herak unobscured -> Boss HUD bar visible)
	var dais := throne_room.find_child("dais", true, false) as Node3D if throne_room != null else null
	var throne_focus: Vector3 = dais.global_position if dais != null else hero_pos
	herak.global_position = throne_focus + Vector3(1.8, 0.2, -1.6)
	player.global_position = throne_focus + Vector3(0.0, 0.1, -6.5)
	if hatak.hud != null:
		hatak.hud._update_boss_bar()
	var cam2 := _attach_camera(hatak, throne_focus + Vector3(-3.2, 2.3, -6.2), throne_focus + Vector3(0.3, 1.0, 0.0))
	await _frames(14)
	print("SHOT2 boss_panel.visible=", hatak.hud.boss_panel.visible if hatak.hud != null and hatak.hud.boss_panel != null else false)
	await _save_shot("02_room17_throne_hall_herak.png")
	cam2.queue_free()

	# Shot 3: Room 19 Glider Bay + MothershipCargoPallet + hero lighting (module local coords account for quarter_turn!)
	var glider_bay := hatak.level.get_node_or_null("glider_bay") as Node3D
	herak.queue_free()
	var bay_cam_pos: Vector3 = glider_bay.to_global(Vector3(-2.5, 4.0, 21.5)) if glider_bay != null else Vector3.ZERO
	var bay_look: Vector3 = glider_bay.to_global(Vector3(7.0, 1.0, 8.0)) if glider_bay != null else Vector3.ZERO
	player.global_position = bay_look
	var cam3 := _attach_camera(hatak, bay_cam_pos, bay_look)
	await _frames(14)
	await _save_shot("03_room19_glider_bay_pallets.png")
	cam3.queue_free()

	hatak.queue_free()
	await _frames(5)
	net.disconnect_game(true)

	# Shot 4: Goa'uld Pyramid Sarcophagus sanctum
	net.set_mission("travel_dominion_pyramid")
	net.host_game(0)
	var pyr := INFIL_SCENE.instantiate() as ModularMission
	pyr.mission_id = "travel_dominion_pyramid"
	pyr.definition = load("res://resources/missions/goauld_dominion_pyramid.tres") as MissionDefinition
	pyr.is_presented = true
	root.add_child(pyr)
	while not pyr.is_started:
		await _frames(1)
	_freeze_and_hide_pawns(pyr)

	var sanctum := pyr.level.get_node_or_null("sarcophagus_sanctum") as Node3D
	var sarc_node := sanctum.find_child("sarcophagus", true, false) as Node3D if sanctum != null else pyr.level.find_child("sarcophagus", true, false) as Node3D
	var focus4: Vector3 = sarc_node.global_position if sarc_node != null else Vector3.ZERO
	var cam4 := _attach_camera(pyr, focus4 + Vector3(-2.6, 1.7, -3.4), focus4 + Vector3(0.0, 0.5, 0.0))
	if pyr.hud != null:
		pyr.hud.visible = false
	await _frames(12)
	await _save_shot("04_sarcophagus_and_barricade.png")

	cam4.queue_free()
	pyr.queue_free()
	await _frames(4)
	net.disconnect_game(true)
	quit(0)
