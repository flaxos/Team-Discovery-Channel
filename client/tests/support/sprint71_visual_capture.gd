extends SceneTree
## Sprint 71 Forward+ visual capture script (1280x720):
##   01_hitmarker_and_damage_arc_combat.png
##   02_shield_deflect_and_radio_hud.png
##   03_transport_rings_and_tealc_matte.png

const HATAK_SCENE: PackedScene = preload("res://scenes/mission/GoauldDominionHatakMission.tscn")
const OUTPOST_SCENE: PackedScene = preload("res://scenes/mission/GoauldDominionOutpostMission.tscn")
const JAFFA_SCENE: PackedScene = preload("res://scenes/entities/JaffaGuard.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/entities/Player.tscn")
const OUT_DIR := "../build/sprint71/captures"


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


func _freeze_pawns(mission: Node) -> void:
	for grp_name: String in ["Allies", "Enemies"]:
		var grp := mission.get_node_or_null(grp_name)
		if grp == null:
			continue
		for c: Node in grp.get_children():
			if c.has_method(&"is_boss") and bool(c.call(&"is_boss")):
				c.queue_free()
				continue
			c.set_physics_process(false)
			c.set_process(false)


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Run without --headless for Forward+ GPU captures")
		quit(1)
		return
	create_timer(45.0).timeout.connect(func() -> void:
		push_error("sprint71_visual_capture timed out")
		quit(2)
	)
	root.size = Vector2i(1280, 720)
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	net.disconnect_game(true)

	# Shot 1: Active crosshair KILL hitmarker + directional damage arc in Outpost combat
	net.set_mission("travel_dominion_outpost")
	net.host_game(0)
	var outpost := OUTPOST_SCENE.instantiate() as ModularMission
	outpost.mission_id = "travel_dominion_outpost"
	outpost.definition = load("res://resources/missions/goauld_dominion_outpost.tres") as MissionDefinition
	outpost.is_presented = true
	root.add_child(outpost)
	while not outpost.is_started:
		await _frames(1)
	_freeze_pawns(outpost)

	var p1 := outpost.players_container.get_node("1") as PlayerController3D
	p1.is_emerging_from_wormhole = false
	p1.set_physics_process(false)
	var gen := outpost.level.get_node("power_generator") as Node3D
	p1.global_position = gen.to_global(Vector3(0.0, 0.1, -2.5))
	p1.look_at(gen.to_global(Vector3(0.0, 1.2, 4.0)), Vector3.UP)
	if p1.camera != null:
		p1.camera.current = true
		p1.camera.global_position = p1.global_position + Vector3(0.8, 2.2, -3.2)
		p1.camera.look_at(gen.to_global(Vector3(0.0, 1.3, 4.0)), Vector3.UP)
	var hud1 := outpost.hud as TacticalHUD
	if hud1 != null:
		hud1.visible = true
		hud1.bind_local_player(p1)
		hud1.crosshair_override_pos = Vector2(640, 360)
		hud1.register_damage_direction(p1.global_position + Vector3(8.0, 0.0, 1.0), true)
		hud1._on_combat_hit_confirmed(HealthComponent.HIT_KIND_KILL)
		await _frames(2)
	await _save_shot("01_hitmarker_and_damage_arc_combat.png")
	outpost.queue_free()
	await _frames(4)
	net.disconnect_game(true)

	# Shot 2 & 3 in Ha'tak Flagship: Shielded Boss + Radio + Amber Hitmarker; and Matte TransportRings + Teal'c
	net.set_mission("travel_dominion_hatak")
	net.host_game(0)
	var hatak := HATAK_SCENE.instantiate() as ModularMission
	hatak.mission_id = "travel_dominion_hatak"
	hatak.definition = load("res://resources/missions/goauld_dominion_hatak.tres") as MissionDefinition
	hatak.is_presented = true
	root.add_child(hatak)
	while not hatak.is_started:
		await _frames(1)
	_freeze_pawns(hatak)

	var throne := hatak.level.get_node("flagship_throne") as Node3D
	var dais := throne.find_child("dais", true, false) as Node3D
	var focus2 := dais.global_position if dais != null else throne.global_position
	var herak := JAFFA_SCENE.instantiate() as JaffaAI
	herak.combat_role = JaffaAI.ROLE_GOAULD_LORD
	herak.boss_display_name = "First Prime Herak"
	hatak.enemies.add_child(herak, true)
	herak.set_physics_process(false)
	herak.global_position = focus2 + Vector3(0.0, 0.1, 0.0)
	herak.look_at(focus2 + Vector3(0.0, 0.1, -5.0), Vector3.UP)
	var p2 := hatak.players_container.get_node("1") as PlayerController3D
	p2.is_emerging_from_wormhole = false
	p2.set_physics_process(false)
	p2.global_position = focus2 + Vector3(-1.2, 0.1, -4.5)
	p2.look_at(herak.global_position, Vector3.UP)
	if p2.camera != null:
		p2.camera.current = true
		p2.camera.global_position = focus2 + Vector3(-0.3, 2.3, -6.8)
		p2.camera.look_at(herak.global_position + Vector3(0.0, 1.1, 0.0), Vector3.UP)
	var hud2 := hatak.hud as TacticalHUD
	if hud2 != null:
		hud2.visible = true
		hud2.bind_local_player(p2)
		hud2.crosshair_override_pos = Vector2(640, 360)
		hud2._update_boss_bar()
		hud2.show_radio_beat("CARTER", "Zat shots overload his personal shield — kinetic fire bounces!", 5.0)
	await _frames(12)
	if hud2 != null:
		herak.health_component.take_damage(35.0, p2, "bullet")
		await _frames(2)
	await _save_shot("02_shield_deflect_and_radio_hud.png")

	# Shot 3: TransportRings matte FloorPlate + Teal'c wearing matte SGCJaffaArmour
	var ring_mod: Node3D = null
	var ring_node: Node3D = null
	for child: Node in hatak.level.get_children():
		var candidate := child.find_child("Rings", true, false) as Node3D
		if candidate != null:
			ring_node = candidate
			ring_mod = child as Node3D
			break
	var focus3 := ring_node.global_position if ring_node != null else (ring_mod.global_position if ring_mod != null else focus2)
	var room_forward := -ring_mod.global_basis.z if ring_mod != null else Vector3.FORWARD
	var room_right := ring_mod.global_basis.x if ring_mod != null else Vector3.RIGHT
	var tealc := PLAYER_SCENE.instantiate() as PlayerController3D
	tealc.name = "TealcPreview"
	tealc.class_id = SGCNetworkManager.CLASS_TEALC_JAFFA
	hatak.players_container.add_child(tealc, true)
	tealc.set_physics_process(false)
	tealc.is_local_authority = false
	tealc.global_position = focus3 + room_right * 1.15 + room_forward * 0.45 + Vector3(0.0, 0.08, 0.0)
	tealc.look_at(focus3 - room_forward * 2.5, Vector3.UP)
	var cam3 := Camera3D.new()
	cam3.current = true
	cam3.fov = 68.0
	hatak.add_child(cam3)
	cam3.global_position = focus3 - room_forward * 2.7 + Vector3(0.0, 1.85, 0.0)
	cam3.look_at(focus3 + room_right * 0.45 + Vector3(0.0, 0.75, 0.0), Vector3.UP)
	if hud2 != null:
		hud2.visible = false
	await _frames(8)
	await _save_shot("03_transport_rings_and_tealc_matte.png")

	cam3.queue_free()
	hatak.queue_free()
	await _frames(4)
	net.disconnect_game(true)
	quit(0)
