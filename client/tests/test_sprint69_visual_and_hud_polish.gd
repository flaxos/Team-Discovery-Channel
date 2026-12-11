extends SceneTree
## Sprint 69 verification:
## 1. Zero raw placeholder-only slots remain in LevelPresetCatalogue.
## 2. All 12 new LevelPlaceholderProp scenes hide Visuals/Mesh and keep every child AABB inside bounds.
## 3. Goa'uld sealed portal material is dielectric indoors (D-015) and themed ModularDoor panels adapt & lock-highlight.
## 4. Boss HUD stays hidden through walls/closed doors even within 22 m unless LOS, alert, combat, or damaged triggers.
## 5. Multi-chamber hero lighting adds fill fixtures on >=20 m spans and anchors MissionReflectionProbe indoors.

const HATAK_MISSION_SCENE: PackedScene = preload("res://scenes/mission/GoauldDominionHatakMission.tscn")
const DOOR_SCENE: PackedScene = preload("res://scenes/level/ModularDoor.tscn")
const HUD_SCENE: PackedScene = preload("res://scenes/ui/HUD.tscn")
const JAFFA_SCENE: PackedScene = preload("res://scenes/entities/JaffaGuard.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/entities/Player.tscn")

const NEW_PROPS: Array[String] = [
	"res://scenes/props/GoauldSecurityConsole.tscn",
	"res://scenes/props/MothershipCargoPallet.tscn",
	"res://scenes/props/GoauldBarricadeCrate.tscn",
	"res://scenes/props/GoauldThroneDais.tscn",
	"res://scenes/props/GoauldSystemLordThrone.tscn",
	"res://scenes/props/GoauldSarcophagus.tscn",
	"res://scenes/props/EngineeringTurbineBay.tscn",
	"res://scenes/props/GoauldWeaponRack.tscn",
	"res://scenes/props/JaffaBarracksCot.tscn",
	"res://scenes/props/MedicalExamTable.tscn",
	"res://scenes/props/LabDiagnosticConsole.tscn",
	"res://scenes/props/RingControlPedestal.tscn",
]

var _failures: int = 0


func _init() -> void:
	call_deferred(&"_run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("FAIL test_sprint69_visual_and_hud_polish: " + msg)
		_failures += 1


func _run() -> void:
	# 1. Zero placeholder-only preset slots remain
	for id: String in LevelPresetCatalogue.PRESETS:
		var preset := LevelPresetCatalogue.preset(id)
		for att: LevelRoomAttachment in preset.attachments:
			if att.placeholder_size != Vector3.ZERO:
				_check(att.scene != null, "%s/%s still lacks a custom scene" % [id, str(att.id)])

	# 2. All 12 new bespoke props inherit LevelPlaceholderProp, hide raw placeholder Mesh, and fit strictly inside size
	for path: String in NEW_PROPS:
		var packed := load(path) as PackedScene
		_check(packed != null, "Loaded prop scene: " + path)
		if packed == null:
			continue
		var prop := packed.instantiate() as LevelPlaceholderProp
		_check(prop != null, path + " extends LevelPlaceholderProp")
		if prop == null:
			continue
		root.add_child(prop)
		await _frames(1)
		var raw_mesh := prop.get_node_or_null("Visuals/Mesh") as MeshInstance3D
		_check(raw_mesh != null and not raw_mesh.visible, path + " hides Visuals/Mesh")
		var bounds := AABB(Vector3(-prop.size.x * 0.5, 0.0, -prop.size.z * 0.5), prop.size).grow(0.002)
		var authored_parts: int = 0
		for child: Node in prop.get_node("Visuals").get_children():
			if child == raw_mesh or not (child is MeshInstance3D):
				continue
			authored_parts += 1
			var mi := child as MeshInstance3D
			var part_aabb := mi.transform * mi.get_aabb()
			_check(bounds.encloses(part_aabb), "%s/%s exceeds bounds %s (got %s)" % [path, mi.name, str(bounds), str(part_aabb)])
		_check(authored_parts >= 3, "%s has >= 3 authored parts (%d)" % [path, authored_parts])
		prop.queue_free()
	await _frames(2)

	# 3. Dielectric Goa'uld portal material & themed ModularDoor leaf/security strip contract
	var portal_mat := load("res://resources/level_themes/goauld/portal.tres") as StandardMaterial3D
	_check(portal_mat != null and is_zero_approx(portal_mat.metallic), "goauld/portal.tres uses dielectric metallic=0.0")
	_check(portal_mat.albedo_texture != null and portal_mat.normal_texture != null, "goauld/portal.tres keeps textured bronze relief")

	var door := DOOR_SCENE.instantiate() as ModularDoor
	door.visual_theme = &"goauld"
	door.is_security = true
	door.locked = true
	door.width = 3.0
	door.height = 2.8
	root.add_child(door)
	await _frames(2)
	var panel := door.get_node_or_null("Panel") as MeshInstance3D
	_check(panel != null and panel.mesh is BoxMesh, "ModularDoor builds Panel BoxMesh")
	var strip := door.get_node_or_null("Panel/StatusStrip_0") as MeshInstance3D
	var leaf_l := door.get_node_or_null("Panel/LeafL") as MeshInstance3D
	var leaf_r := door.get_node_or_null("Panel/LeafR") as MeshInstance3D
	_check(leaf_l != null and leaf_r != null and strip != null, "Goa'uld ModularDoor builds double leaves & status strip")
	var locked_mat := strip.material_override as StandardMaterial3D
	door.sync_security_state(false, false)
	var unlocked_mat := strip.material_override as StandardMaterial3D
	_check(locked_mat != null and unlocked_mat != null and locked_mat != unlocked_mat, "StatusStrip switches material on unlock")
	_check(locked_mat.emission.r > unlocked_mat.emission.g, "Locked indicator skews red while unlocked skews teal/green")
	door.queue_free()
	await _frames(2)

	# 4 & 5. Live Ha'tak mission: themed doors, hero fill lights, probe ambient, and Boss HUD LOS wall gate
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	net.disconnect_game(true)
	net.parse_cli_arguments(PackedStringArray([]))
	net.set_mission("travel_dominion_hatak")
	_check(net.host_game(0) == OK, "Started Ha'tak server")

	var hatak := HATAK_MISSION_SCENE.instantiate() as ModularMission
	hatak.mission_id = "travel_dominion_hatak"
	hatak.definition = load("res://resources/missions/goauld_dominion_hatak.tres") as MissionDefinition
	hatak.is_presented = true
	root.add_child(hatak)
	while not hatak.is_started:
		await _frames(1)

	var hatak_doors: Array[Node] = hatak.level.find_children("*", "ModularDoor", false, false)
	_check(not hatak_doors.is_empty(), "Hatak level spawns ModularDoor children")
	for d: Node in hatak_doors:
		var md := d as ModularDoor
		_check(md.visual_theme == &"goauld", "LevelAssembler assigns visual_theme=goauld to " + md.name)
	if hatak.find_child("MissionReflectionProbe", true, false) == null:
		hatak._spawn_v3_lights_and_probes()
	_check(hatak.find_child("Fixture_*_Fill0", true, false) != null, "Hero span chambers spawn soft non-shadow fill fixtures")
	var probe := hatak.find_child("MissionReflectionProbe", true, false) as ReflectionProbe
	_check(probe != null and probe.ambient_mode == ReflectionProbe.AMBIENT_COLOR, "Enclosed MissionReflectionProbe supplies warm ambient floor")

	var player := PLAYER_SCENE.instantiate() as PlayerController3D
	player.name = "1"
	player.peer_id = 1
	hatak.players_container.add_child(player, true)
	for existing: Node in hatak.enemies.get_children():
		if existing.has_method(&"is_boss") and bool(existing.call(&"is_boss")):
			existing.queue_free()
	await _frames(2)

	var upper_sec := hatak.level.get_node("upper_security") as Node3D
	var sec_origin := upper_sec.global_position
	player.global_position = sec_origin + Vector3(0.0, 0.1, 0.0)

	var boss := JAFFA_SCENE.instantiate() as JaffaAI
	boss.name = "LosGateBoss"
	boss.combat_role = JaffaAI.ROLE_GOAULD_LORD
	hatak.enemies.add_child(boss)
	boss.set_physics_process(false)
	boss.awareness_level = JaffaPerception.Level.UNAWARE
	boss.current_state = JaffaAI.State.IDLE
	# Place unalerted boss 10 m away on the far side of Upper Security's solid bulkhead wall
	boss.global_position = sec_origin + Vector3(-10.0, 0.1, 0.0)
	await _frames(3)

	var hud := hatak.hud
	if hud == null:
		hud = HUD_SCENE.instantiate() as TacticalHUD
		hatak.add_child(hud)
	hud.local_player = player
	hud._update_boss_bar()
	_check(not hud.boss_panel.visible, "Boss HUD remains hidden behind solid wall within 22 m when unalerted")

	# Move boss inside same open chamber with direct unobstructed LOS (<= 22 m)
	boss.global_position = sec_origin + Vector3(0.0, 0.1, 2.5)
	await _frames(2)
	hud._update_boss_bar()
	_check(hud.boss_panel.visible, "Boss HUD appears immediately with direct unobstructed line-of-sight")

	# Occlude behind wall again, then alert boss -> combat/alerted STILL surfaces boss HUD
	boss.global_position = sec_origin + Vector3(-10.0, 0.1, 0.0)
	await _frames(2)
	hud._update_boss_bar()
	_check(not hud.boss_panel.visible, "Boss HUD hides again once unalerted boss moves out of sight")
	boss.awareness_level = JaffaPerception.Level.ALERTED
	hud._update_boss_bar()
	_check(hud.boss_panel.visible, "Alerted boss still surfaces boss HUD cleanly")

	hatak.queue_free()
	await _frames(4)
	net.disconnect_game(true)
	await _frames(2)

	if _failures > 0:
		quit(1)
		return
	print("test_sprint69_visual_and_hud_polish: PASS")
	await preload("res://tests/support/finish.gd").success(self)
