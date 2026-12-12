extends SceneTree
## Sprint 70 verification:
## 1. Nameplate3D hides own labels dynamically and hides/fades ally banners < 1.8m from camera lens or > 26m.
## 2. JaffaAI _role_badge fades out near camera (< 1.6m) and beyond 26m.
## 3. MissionObjectives suppresses duplicate beacon_label on active destructible targets; HullLabel honors KeybindingManager.
## 4. Destroyed MissionDestructibleTarget applies per-instance charred wreck visuals & tilts Visuals without altering Structure.
## 5. tauri_sgc/portal.tres is dielectric (metallic = 0.0) and HUD tracks hud.local_player sector across custom names.

const HATAK_SCENE: PackedScene = preload("res://scenes/mission/GoauldDominionHatakMission.tscn")
const INFIL_SCENE: PackedScene = preload("res://scenes/mission/GoauldInfiltrationMission.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/entities/Player.tscn")
const JAFFA_SCENE: PackedScene = preload("res://scenes/entities/JaffaGuard.tscn")

var _failures: int = 0


func _init() -> void:
	call_deferred(&"_run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("FAIL test_sprint70_cover_labels_and_destructibles: " + msg)
		_failures += 1


func _run() -> void:
	# 1. Dielectric Tau'ri portal material (D-015)
	var tauri_portal := load("res://resources/level_themes/tauri_sgc/portal.tres") as StandardMaterial3D
	_check(tauri_portal != null and is_zero_approx(tauri_portal.metallic), "tauri_sgc/portal.tres uses dielectric metallic=0.0")
	_check(tauri_portal != null and tauri_portal.roughness >= 0.75, "tauri_sgc/portal.tres uses high indoor roughness")

	# 2. Nameplate3D self-hide & camera distance fade + JaffaAI badge distance fade
	var stage := Node3D.new()
	root.add_child(stage)
	var cam := Camera3D.new()
	stage.add_child(cam)
	cam.current = true
	cam.global_position = Vector3(0.0, 1.6, 8.0)

	var ally := PLAYER_SCENE.instantiate() as PlayerController3D
	ally.name = "99"
	ally.peer_id = 99
	stage.add_child(ally)
	ally.set_physics_process(false)
	ally.global_position = Vector3.ZERO
	ally.is_local_authority = false
	var np := ally.get_node("Nameplate3D") as Nameplate3D
	np.setup(ally, false)
	await _frames(2)
	_check(np.callsign_label.visible and np.health_label.visible, "Ally nameplate shows at 8 m")

	# Close to camera (< 1.8 m) hides non-downed labels so ally shoulders don't blind crosshairs
	cam.global_position = np.global_position + Vector3(0.0, 0.0, 1.1)
	await _frames(2)
	_check(not np.callsign_label.visible and not np.health_label.visible, "Ally nameplate hides when < 1.8 m from camera")

	# Downed beacon still displays cleanly when >= 1.0 m away
	cam.global_position = np.global_position + Vector3(0.0, 0.0, 6.0)
	ally.health_component.take_damage(9999.0, null, "bullet")
	await _frames(2)
	_check(np.downed_beacon.visible, "Downed beacon stays visible for teammates >= 1.0 m away")

	# Local authority always hides CallsignLabel & HealthLabel even if setup ran earlier
	ally.health_component.revive(null)
	ally.is_local_authority = true
	await _frames(2)
	_check(not np.callsign_label.visible and not np.health_label.visible, "Local operative nameplate stays hidden")

	# JaffaAI boss badge fades/hides inside 1.6 m and outside 26 m
	var boss := JAFFA_SCENE.instantiate() as JaffaAI
	boss.combat_role = JaffaAI.ROLE_GOAULD_LORD
	boss.boss_display_name = "First Prime Herak"
	stage.add_child(boss)
	boss.set_physics_process(false)
	boss.global_position = Vector3(4.0, 0.0, 0.0)
	cam.global_position = boss.global_position + Vector3(0.0, 2.34, 8.0)
	await _frames(2)
	_check(boss._role_badge != null and boss._role_badge.visible, "Boss badge visible at 8 m")
	cam.global_position = boss._role_badge.global_position + Vector3(0.0, 0.0, 1.0)
	await _frames(2)
	_check(not boss._role_badge.visible, "Boss badge hides inside 1.6 m camera range")
	cam.global_position = boss._role_badge.global_position + Vector3(0.0, 0.0, 32.0)
	await _frames(2)
	_check(not boss._role_badge.visible, "Boss badge hides beyond 26 m range")
	stage.queue_free()
	await _frames(3)

	# 3. Act II Outpost destructible target: unified label + KeybindingManager toggle + charred wreck visuals
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	net.disconnect_game(true)
	net.parse_cli_arguments(PackedStringArray([]))
	net.set_mission("travel_dominion_outpost")
	_check(net.host_game(0) == OK, "Started Outpost server cleanly")

	var outpost := INFIL_SCENE.instantiate() as ModularMission
	outpost.mission_id = "travel_dominion_outpost"
	outpost.definition = load("res://resources/missions/goauld_dominion_outpost.tres") as MissionDefinition
	root.add_child(outpost)
	while not outpost.is_started:
		await _frames(1)

	var obj0 := outpost.objectives.current()
	_check(obj0 != null and obj0.kind == "destructible", "Outpost starts on destructible objective")
	_check(outpost.objectives.beacon != null and outpost.objectives.beacon.visible, "Destructible objective shows floor ring beacon")
	_check(outpost.objectives.beacon_label != null and not outpost.objectives.beacon_label.visible, "Destructible suppresses duplicate beacon_label")

	var dest_target := outpost.objectives.destructible_target(obj0.id)
	_check(dest_target != null and dest_target.label != null and dest_target.label.visible, "HullLabel visible on active destructible")
	var km: Node = root.get_node_or_null("/root/KeybindingManager")
	if km != null:
		km.call(&"set_objective_waypoint_markers", false)
		await _frames(1)
		_check(not dest_target.label.no_depth_test, "HullLabel disables through-wall no_depth_test when waypoint markers off")
		km.call(&"set_objective_waypoint_markers", true)
		await _frames(1)
		_check(dest_target.label.no_depth_test, "HullLabel follows KeybindingManager waypoint toggle ON")

	var wreck_prop := dest_target._resolve_wreck_visual_node(dest_target.get_parent() as Node3D)
	var visuals_node := wreck_prop.get_node_or_null("Visuals") as Node3D if wreck_prop != null else null
	var rot_before := visuals_node.rotation if visuals_node != null else Vector3.ZERO
	dest_target.apply_hull_damage(99999.0, null, "c4_explosion")
	await _frames(3)
	_check(dest_target.is_destroyed, "C4 sabotage destroys pylon target cleanly")
	_check(visuals_node != null and not visuals_node.rotation.is_equal_approx(rot_before), "Destroyed prop slumps Visuals cleanly")
	var still_emissive: bool = false
	for node: Node in visuals_node.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null and mi.visible and mi.material_override is StandardMaterial3D:
			if (mi.material_override as StandardMaterial3D).emission_enabled:
				still_emissive = true
	_check(not still_emissive, "Destroyed prop extinguishes emissive engines/cores across Visuals")

	outpost.queue_free()
	await _frames(4)
	net.disconnect_game(true)
	await _frames(2)

	# 4. Custom-named hud.local_player still drives HUD sector label cleanly in Ha'tak
	net.set_mission("travel_dominion_hatak")
	_check(net.host_game(0) == OK, "Started Ha'tak server cleanly")
	var hatak := HATAK_SCENE.instantiate() as ModularMission
	hatak.mission_id = "travel_dominion_hatak"
	hatak.definition = load("res://resources/missions/goauld_dominion_hatak.tres") as MissionDefinition
	root.add_child(hatak)
	while not hatak.is_started:
		await _frames(1)
	var custom_p := PLAYER_SCENE.instantiate() as PlayerController3D
	custom_p.name = "LocalUAT"
	custom_p.peer_id = 1
	hatak.players_container.add_child(custom_p)
	custom_p.set_physics_process(false)
	if hatak.hud != null:
		hatak.hud.local_player = custom_p
	var upper_sec := hatak.level.get_node("upper_security") as Node3D
	custom_p.global_position = upper_sec.global_position + Vector3(0.0, 0.1, 0.0)
	await _frames(4)
	if hatak.hud != null and hatak.hud.operative_label != null:
		_check("UPPER SECURITY" in hatak.hud.operative_label.text,
			"HUD sector updates for hud.local_player regardless of node name (%s)" % hatak.hud.operative_label.text)

	hatak.queue_free()
	await _frames(4)
	net.disconnect_game(true)
	await _frames(2)

	if _failures > 0:
		quit(1)
		return
	print("test_sprint70_cover_labels_and_destructibles: PASS")
	await preload("res://tests/support/finish.gd").success(self)
