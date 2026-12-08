extends SceneTree
## Sprint 68 Forward+ visual capture script (1280x720) for:
##   01_articulated_iris_mid_transit.png
##   02_articulated_iris_sealed_occlusion.png
##   03_hatak_room19_hud_no_overlap.png
##   04_death_glider_mute_telegraphs.png

const GATE_SCENE: PackedScene = preload("res://scenes/main/GateRoom.tscn")
const SHELL_SCENE: PackedScene = preload("res://scenes/mission/GoauldInfiltrationMission.tscn")
const ACT1_SCENE: PackedScene = preload("res://scenes/mission/GoauldDominionVillageRaidMission.tscn")
const JAFFA_SCENE: PackedScene = preload("res://scenes/entities/JaffaGuard.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/entities/Player.tscn")
const OUT_DIR := "../build/sprint68/captures"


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


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Run without --headless under xvfb-run for real Forward+ screenshots")
		quit(1)
		return
	root.size = Vector2i(1280, 720)
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	net.disconnect_game(true)
	net.set_mission(SGCNetworkManager.MISSION_SGC_DEFENSE)
	net.host_game(0)

	# 1 & 2: SGC GateRoom Articulated Iris mid-transit & sealed rear blue glow occlusion
	var gr := GATE_SCENE.instantiate() as GateRoom
	gr.is_presented = true
	root.add_child(gr)
	await _frames(4)
	var gate := gr.stargate_mesh as StargateRing
	gate.reserve_connection(true)
	gate.sync_trigger_kawoosh()
	gate._finish_kawoosh(gate.activation_id)
	await _frames(3)

	var gate_center: Vector3 = gate.global_position
	var gate_fwd: Vector3 = gate.global_basis.z.normalized()
	var cam := _attach_camera(
		gr,
		gate_center + gate_fwd * 8.2 + Vector3(0.4, -0.4, 0.0),
		gate_center
	)
	if gr.hud != null:
		gr.hud.visible = false

	# Pose blades explicitly at mid-transit (54% closure) for clear iris geometry + blue event horizon visibility
	gate.is_iris_closed = true
	gate.iris_closure = 0.54
	gate._update_active_gate_lights()
	var trim := gate.get_node("SGCGateTrim")
	trim.call(&"_apply_closure", 0.54)
	await _frames(6)
	await _save_shot("01_articulated_iris_mid_transit.png")

	# Pose fully sealed Iris (100% closure) to confirm complete front occlusion
	gate.iris_closure = 1.0
	gate._update_active_gate_lights()
	trim.call(&"_apply_closure", 1.0)
	await _frames(6)
	await _save_shot("02_articulated_iris_sealed_occlusion.png")

	cam.queue_free()
	gr.queue_free()
	await _frames(5)
	net.disconnect_game(true)

	# 3: Act IV Ha'tak OB-826 Room 19 Glider Bay + All 4 HUD top panels stacked with zero overlap
	net.set_mission("travel_dominion_hatak")
	net.host_game(0)
	var hatak := SHELL_SCENE.instantiate() as ModularMission
	hatak.mission_id = "travel_dominion_hatak"
	hatak.definition = load("res://resources/missions/goauld_dominion_hatak.tres") as MissionDefinition
	hatak.is_presented = true
	root.add_child(hatak)
	while not hatak.is_started:
		await _frames(1)

	var player := PLAYER_SCENE.instantiate() as PlayerController3D
	player.name = "1"
	player.peer_id = 1
	hatak.players_container.add_child(player, true)
	var room19 := hatak.level.get_node_or_null("glider_bay") as Node3D
	var focus_pt: Vector3 = room19.global_position if room19 != null else Vector3(0.0, 1.5, 0.0)
	var p_spot: Vector3 = focus_pt + Vector3(-5.0, 0.2, 5.5)
	player.global_position = p_spot

	var boss := JAFFA_SCENE.instantiate() as JaffaAI
	boss.name = "CaptureHerakBoss"
	boss.combat_role = JaffaAI.ROLE_GOAULD_LORD
	hatak.enemies.add_child(boss)
	boss.global_position = p_spot + Vector3(-20.0, 0.1, 0.0)
	boss.awareness_level = JaffaPerception.Level.ALERTED
	boss.current_state = JaffaAI.State.COMBAT
	boss.set_physics_process(false)

	var hcam := _attach_camera(hatak, p_spot + Vector3(-2.5, 3.0, 2.2), focus_pt + Vector3(1.5, 1.6, -2.5))
	if hatak.hud != null:
		hatak.hud.visible = true
		hatak.hud.local_player = player
		hatak.hud.show_squad_order_toast("AIRMAN REYES COVERING PORT GLIDER CATWALK", 4.0)
		hatak.hud.show_radio_beat("GEN. HAMMOND", "SG-1, plant C4 on Room 19 Death Gliders and watch the Pel'tak bulkhead.", 4.5)
	await _frames(18)
	await _save_shot("03_hatak_room19_hud_no_overlap.png")

	hcam.queue_free()
	hatak.queue_free()
	await _frames(5)
	net.disconnect_game(true)

	# 4: Act I P3X-208 Death Glider Dive Telegraph Laser + Mute-Friendly Ground Ring + Banner
	net.set_mission("travel_dominion_village_raid")
	net.host_game(0)
	var act1 := ACT1_SCENE.instantiate() as ModularMission
	act1.is_presented = true
	root.add_child(act1)
	while not act1.is_started:
		await _frames(1)

	var p1 := PLAYER_SCENE.instantiate() as PlayerController3D
	p1.name = "1"
	p1.peer_id = 1
	act1.players_container.add_child(p1)
	p1.global_position = Vector3(0.0, 0.1, 22.0)

	var gliders: Array[Node] = act1.call(&"spawn_air_raid", 1)
	await _frames(3)
	var dg := gliders[0] as DeathGliderAI if not gliders.is_empty() else null
	if dg != null:
		dg.set_physics_process(false)
		dg.global_position = Vector3(6.0, 15.0, 6.0)
		dg.look_at(Vector3(0.0, 0.2, 22.0), Vector3.UP)
		dg.last_telegraph_target = Vector3(0.0, 0.25, 22.0)
		dg._transition_state(DeathGliderAI.State.TELEGRAPH_DIVE)
		dg._notify_hud_telegraph()
		dg._update_visual_effects(0.016)
	var cam4 := _attach_camera(act1, Vector3(-11.0, 5.5, 31.0), Vector3(1.5, 4.5, 16.0))
	if act1.hud != null:
		act1.hud.visible = true
		act1.hud.local_player = p1
	await _frames(14)
	await _save_shot("04_death_glider_mute_telegraphs.png")

	if dg != null:
		dg.stand_down()
	cam4.queue_free()
	act1.queue_free()
	await _frames(4)
	net.disconnect_game(true)
	quit(0)
