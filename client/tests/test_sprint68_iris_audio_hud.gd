extends SceneTree
## Sprint 68 verification: Articulated 1.65s Trinium Iris, Enhanced Audio Mix & Bus Routing,
## Zero HUD Panel Overlap at 1280x720, and Mute-Friendly Telegraphs.

const GATE_SCENE: PackedScene = preload("res://scenes/main/GateRoom.tscn")
const HUD_SCENE: PackedScene = preload("res://scenes/ui/HUD.tscn")
const BOLT_SCENE: PackedScene = preload("res://scenes/entities/PlasmaBolt.tscn")
const GLIDER_SCENE: PackedScene = preload("res://scenes/npc/DeathGlider.tscn")
const JAFFA_SCENE: PackedScene = preload("res://scenes/entities/JaffaGuard.tscn")

var _failures: int = 0


func _init() -> void:
	call_deferred(&"_run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("FAIL test_sprint68_iris_audio_hud: " + msg)
		_failures += 1


func _run() -> void:
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	net.disconnect_game(true)
	net.parse_cli_arguments(PackedStringArray([]))
	net.set_mission(SGCNetworkManager.MISSION_TRAVEL_INFILTRATION)
	_check(net.host_game(0) == OK, "Server started cleanly for Sprint 68 polish test")

	# 1. Audio contracts: duration, SFX/Ambience buses, plasma separation
	var close_wav := load("res://audio/sfx_iris_close.wav") as AudioStreamWAV
	var open_wav := load("res://audio/sfx_iris_open.wav") as AudioStreamWAV
	var glider_wav := load("res://audio/sfx_glider_plasma.wav") as AudioStreamWAV
	var drone_wav := load("res://audio/amb_goauld_drone.wav") as AudioStreamWAV
	_check(close_wav != null and close_wav.get_length() >= 1.5 and close_wav.get_length() <= 2.0,
		"sfx_iris_close.wav in 1.5-2.0s band (%s)" % str(close_wav.get_length() if close_wav else 0.0))
	_check(open_wav != null and open_wav.get_length() >= 1.5 and open_wav.get_length() <= 2.0,
		"sfx_iris_open.wav in 1.5-2.0s band (%s)" % str(open_wav.get_length() if open_wav else 0.0))
	_check(glider_wav != null and glider_wav.get_length() > 0.25, "sfx_glider_plasma.wav valid")
	_check(drone_wav != null and drone_wav.get_length() >= 5.9, "amb_goauld_drone.wav valid 6s bed")
	_check(AudioServer.get_bus_index("SFX") != -1 and AudioServer.get_bus_index("Ambience") != -1,
		"Audio bus layout exposes SFX and Ambience buses")

	# 2. Articulated 20-blade Trinium Iris transit + barrier + rear glow occlusion
	var gr := GATE_SCENE.instantiate() as GateRoom
	root.add_child(gr)
	await _frames(3)
	var gate := gr.stargate_mesh as StargateRing
	var trim := gate.get_node("SGCGateTrim")
	var iris_face := trim.get_node("IrisFace") as MeshInstance3D
	var iris_blades := trim.get_node_or_null("IrisBlades") as Node3D
	_check(gate.iris_transit_duration_s >= 1.5 and gate.iris_transit_duration_s <= 2.0,
		"StargateRing iris_transit_duration_s inside 1.5-2.0s")
	_check(iris_blades != null and iris_blades.get_child_count() == 20, "Articulated 20-blade Trinium shutter present")

	gate.reserve_connection(true)
	gate.sync_trigger_kawoosh()
	gate._finish_kawoosh(gate.activation_id)
	await _frames(2)
	var open_front_energy: float = gate.gate_light.light_energy
	_check(open_front_energy > 2.0, "Open active wormhole front GateLight is bright (%s)" % str(open_front_energy))

	var finished_events: Array[bool] = []
	gate.iris_transit_finished.connect(func(c: bool) -> void: finished_events.append(c))
	_check(gate.set_iris_closed(true), "Command Iris close")
	await _frames(30)  # ~0.5s mid-transit
	_check(gate.is_iris_in_transit() and gate.is_iris_blocking(), "Closing Iris blocks aperture mid-transit")
	_check(iris_face.visible and iris_blades.visible, "IrisFace & IrisBlades visible mid-transit")
	_check(gate.iris_closure > 0.15 and gate.iris_closure < 0.85,
		"Iris closure smoothly mid-sweep (~0.5s): %s" % str(gate.iris_closure))

	var close_guard: int = 0
	while gate.is_iris_in_transit() and close_guard < 160:
		await _frames(1)
		close_guard += 1
	_check(is_equal_approx(gate.iris_closure, 1.0), "Iris reaches full closure 1.0")
	_check(finished_events.size() >= 1 and finished_events[0] == true, "iris_transit_finished(true) emitted")
	_check(gate.gate_light.light_energy < 0.6 and gate.rear_gate_light.light_energy > 2.5,
		"Closed Iris occludes front leak (%s) while preserving rear blue glow (%s)" % [
			str(gate.gate_light.light_energy), str(gate.rear_gate_light.light_energy)])

	_check(gate.set_iris_closed(false), "Command Iris open")
	await _frames(30)  # ~0.5s mid-retraction
	_check(gate.is_iris_in_transit() and gate.is_iris_blocking(),
		"Opening Iris keeps aperture blocked during blade retraction")
	_check(gate._aperture_barrier.collision_layer == 1, "Barrier layer remains solid mid-retraction")
	var open_guard: int = 0
	while gate.is_iris_in_transit() and open_guard < 160:
		await _frames(1)
		open_guard += 1
	await _frames(2)
	_check(not gate.is_iris_blocking() and not iris_face.visible and not iris_blades.visible,
		"Opened Iris clears barrier, IrisFace, and IrisBlades once retraction completes")
	_check(finished_events.size() >= 2 and finished_events[1] == false, "iris_transit_finished(false) emitted")
	_check(gate.gate_light.light_energy > 2.0, "Opened Iris restores front GateLight (%s)" % str(gate.gate_light.light_energy))
	gate.close_wormhole()

	# 3. HUD non-overlap across TopBanner, SquadToastPanel, BossStatusPanel, and RadioCommsPanel
	var hud := gr.get_node_or_null("TacticalHUD") as TacticalHUD
	if hud == null:
		hud = HUD_SCENE.instantiate() as TacticalHUD
		root.add_child(hud)
	root.get_viewport().size = Vector2i(1280, 720)
	var enemies_node := gr.get_node("Enemies") as Node3D
	var test_boss := JAFFA_SCENE.instantiate() as JaffaAI
	test_boss.name = "TestSystemLordBoss"
	test_boss.combat_role = JaffaAI.ROLE_GOAULD_LORD
	enemies_node.add_child(test_boss)
	test_boss.awareness_level = JaffaPerception.Level.ALERTED
	test_boss.current_state = JaffaAI.State.COMBAT
	await _frames(3)
	hud.show_squad_order_toast("WINGMAN HOLDING GATE APPROACH", 3.0)
	hud.show_radio_beat("COL. O'NEILL", "Dialing HA'TAK OB-826 — watch the bulkhead interlocks!", 4.0)
	await _frames(15)
	var top_banner := hud.get_node("TopBanner") as Control
	var toast := hud.squad_toast_panel as Control
	var boss := hud.boss_panel as Control
	var radio := hud.radio_panel as Control
	_check(top_banner.visible and toast.visible and boss.visible and radio.visible,
		"All four top HUD elements display simultaneously with active alerted boss")
	var rects: Array[Rect2] = [
		top_banner.get_global_rect(),
		toast.get_global_rect(),
		boss.get_global_rect(),
		radio.get_global_rect(),
	]
	var names: Array[String] = ["TopBanner", "SquadToastPanel", "BossStatusPanel", "RadioCommsPanel"]
	for i: int in range(rects.size()):
		_check(rects[i].position.y >= 0.0 and rects[i].end.y <= 720.0,
			"%s fits vertically inside 720p (%s)" % [names[i], str(rects[i])])
		for j: int in range(i + 1, rects.size()):
			_check(not rects[i].intersects(rects[j]),
				"%s (%s) must not overlap %s (%s)" % [names[i], str(rects[i]), names[j], str(rects[j])])

	# 4. Mute-friendly Death Glider ground sweep ring + PlasmaBolt audio isolation
	AudioServer.set_bus_mute(0, true)
	var glider := GLIDER_SCENE.instantiate() as DeathGliderAI
	gr.add_child(glider)
	await _frames(2)
	var ground_ring := glider.get_node_or_null("Visuals/GroundTelegraphRing") as MeshInstance3D
	var telegraph_laser := glider.get_node_or_null("Visuals/TelegraphLaser") as MeshInstance3D
	_check(ground_ring != null and telegraph_laser != null,
		"DeathGliderAI provides both aerial laser and mute-friendly GroundTelegraphRing")
	glider.last_telegraph_target = Vector3(12.0, 0.0, -8.0)
	glider._transition_state(DeathGliderAI.State.TELEGRAPH_DIVE)
	glider._notify_hud_telegraph()
	await _frames(2)
	_check(hud.squad_toast_panel.visible and "DEATH GLIDER" in hud.squad_toast_label.text,
		"HUD visual strafe warning appears even when AudioServer Master bus is muted (%s)" % hud.squad_toast_label.text)
	AudioServer.set_bus_mute(0, false)

	var staff_bolt := BOLT_SCENE.instantiate() as PlasmaBolt
	root.add_child(staff_bolt)
	_check(staff_bolt.fire_sound_path == "res://audio/sfx_staff_fire.wav", "Default Jaffa PlasmaBolt sound preserved")
	staff_bolt.queue_free()

	glider.stand_down()
	glider.queue_free()
	gr.queue_free()
	await _frames(4)
	net.disconnect_game(true)
	await _frames(2)

	if _failures > 0:
		quit(1)
		return
	print("test_sprint68_iris_audio_hud: PASS")
	await preload("res://tests/support/finish.gd").success(self)
