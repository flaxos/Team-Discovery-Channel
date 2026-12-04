extends SceneTree
## Real processes, full operative roster, deliberately delayed loads, round-trip gate travel,
## connected retry and replacement late join after retry. The dedicated variant has four
## remote operatives plus its pawnless server; the listen host is one of four operatives.
const DelayedCoordinator = preload("res://tests/support/delayed_mission_coordinator.gd")
const MISSION := SGCNetworkManager.MISSION_TRAVEL_INFILTRATION
const CLASSES: Array[String] = ["carter_tech", "oneill_recon", "tealc_jaffa", "sg3_heavy"]
const RECON_SLOT := 2
const M2_SLOT := 3
const KIT_DEPLOY_AT := Vector3(0.0, 0.05, 4.5)
const KIT_SHIELD_AT := Vector3(-1.15, 0.05, 4.4)
const KIT_CLAYMORE_AT := Vector3(0.04, 0.05, 3.95)
const KIT_SATCHEL_AT := Vector3(0.10, 0.12, 4.85)
const KIT_SMOKE_AT := Vector3(4.3, 0.12, 0.8)
const KIT_SPENT := [1, 1, 1, 0]
const KIT_FULL := [2, 2, 2, 1]
const M2_DEPLOY_AT := Vector3(2.2, 0.05, 4.5)
const M2_TURRET_AT := Vector3(2.2, 0.05, 2.9)
var net: SGCNetworkManager
var main: MainGameCoordinator
var output_dir: String
var slot := 0
var generation := 0
var children: Array[int] = []
var ids: Array[int] = []
var is_dedicated := false
var m2_deployed_path: NodePath
var m2_shot_origins: Array[Vector3] = []


func _init() -> void:
	call_deferred("run")


func require(condition: bool, message: String = "Fixture requirement failed") -> void:
	if condition:
		return
	push_error(message)
	mark("failure", message)
	for pid: int in children:
		if OS.is_process_running(pid):
			OS.kill(pid)
	quit(1)


func dedicated() -> bool:
	return false


func port() -> int:
	return 19934 if is_dedicated else 19933


func frames(count: int) -> void:
	for i in range(count):
		if is_instance_valid(main):
			for world: GateRoom in main.worlds():
				var mine := world.players_container.get_node_or_null(str(net.local_peer_id)) as PlayerController3D
				if mine != null:
					mine.set_physics_process(mine.is_emerging_from_wormhole)
				if net.is_server:
					for actor: PlayerController3D in world.players_container.get_children():
						actor.health_component.frozen = true
					if world is ModularMission and (world as ModularMission).is_started:
						(world as ModularMission).alert.set_physics_process(false)
						for enemy: JaffaAI in (world as ModularMission).enemies.get_children():
							enemy.stand_down()
		OS.delay_msec(1)
		await process_frame


func mark(label: String, value: Variant = true) -> void:
	var target := output_dir.path_join(label)
	var temporary := target + ".tmp." + str(OS.get_process_id())
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()
	DirAccess.rename_absolute(temporary, target)


func exists(label: String) -> bool:
	return FileAccess.file_exists(output_dir.path_join(label))


func read_mark(label: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(output_dir.path_join(label)))


func marked(label: String) -> bool:
	var deadline := Time.get_ticks_msec() + 65000
	while Time.get_ticks_msec() < deadline:
		if exists("failure"):
			quit(1)
			return false
		if exists(label):
			return true
		await frames(1)
	if slot == 0:
		for file: String in DirAccess.get_files_at(output_dir):
			if file.ends_with(".log"):
				print(FileAccess.get_file_as_string(output_dir.path_join(file)))
	require(false, "Missing barrier: " + label)
	return false


func before_load() -> void:
	generation += 1
	mark("loading_%d_%d" % [slot, generation], net.local_peer_id)
	require(await marked("load_%d_%d" % [slot, generation]))


func worlds(previous: int = 0) -> void:
	var deadline := Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < deadline:
		var home := main.current_gate_room as GateRoom
		var site := main.current_site as ModularMission
		if home != null and site != null and site.is_started and home.get_instance_id() != previous:
			var mine := home.players_container.get_node_or_null(str(net.local_peer_id))
			if (slot == 0 and is_dedicated) or mine != null:
				require(site.setup_errors.is_empty() and site.level.last_errors.is_empty())
				return
		await frames(1)
	require(false, "Two worlds and own operative did not start")


func child_display_args(_index: int) -> PackedStringArray:
	return PackedStringArray(["--headless"])


func spawn_child(index: int) -> int:
	var args := child_display_args(index)
	args.append_array(PackedStringArray([
		"--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
		"--log-file", output_dir.path_join("client_%d.log" % index),
		"--script", client_script(),
		"--", "--roster-child", str(index), "--result-dir", output_dir
	]))
	if is_dedicated:
		args.append("--pawnless-fixture")
	var pid := OS.create_process(OS.get_executable_path(), args)
	require(pid > 0)
	children.append(pid)
	return pid


func client_script() -> String:
	return "res://tests/test_four_player_join_multiplayer.gd"


func travel(id: int) -> void:
	await travel_between(id, main.current_gate_room as GateRoom, main.current_site as GateRoom)


func travel_between(id: int, source: GateRoom, destination: GateRoom) -> void:
	var gate := source.stargate_mesh
	if gate.current_state != StargateRing.GateState.INACTIVE and gate.direction == StargateRing.GateDirection.INBOUND:
		gate.close_wormhole()
		await frames(2)
	if gate.current_state == StargateRing.GateState.INACTIVE:
		require(gate.reserve_connection(false))
		gate.authorize_extraction()
		for chevron in range(1, 8):
			gate.lock_chevron(chevron)
	var deadline := Time.get_ticks_msec() + 15000
	while gate.current_state != StargateRing.GateState.ACTIVE and Time.get_ticks_msec() < deadline:
		await frames(1)
	require(gate.current_state == StargateRing.GateState.ACTIVE, "The staged gate connection stabilizes")
	var actor := source.players_container.get_node(str(id)) as PlayerController3D
	gate._on_extraction_entered(actor)
	var arrival_deadline := Time.get_ticks_msec() + 15000
	while not destination.players_container.has_node(str(id)) and Time.get_ticks_msec() < arrival_deadline:
		await frames(1)
	require(not source.players_container.has_node(str(id)), "Gate travel removes the source operative")
	require(destination.players_container.has_node(str(id)), "Gate travel spawns the destination operative")
	var arrived := destination.players_container.get_node_or_null(str(id)) as PlayerController3D
	var emerge_deadline := Time.get_ticks_msec() + 5000
	while arrived != null and arrived.is_emerging_from_wormhole and Time.get_ticks_msec() < emerge_deadline:
		await frames(1)


func snapshot(label: String, active_slots: Array[int], expected_count: int = 4) -> void:
	# Server expectations are read by clients, but never applied to their replicas.
	var expected: Dictionary = {}
	for w in range(2):
		var world := main.worlds()[w] as GateRoom
		for actor: PlayerController3D in world.players_container.get_children():
			check_imported_loadout(actor)
			expected[str(actor.peer_id)] = {"world": w, "class": actor.class_id, "slot": actor.active_slot,
				"position": [actor.position.x, actor.position.y, actor.position.z],
				"health": actor.health_component.current_health, "crouching": actor.is_crouching}
	require(expected.size() == expected_count, "Exactly the expected operative identities across both worlds")
	require(not is_dedicated or not expected.has("1"), "Dedicated host remains pawnless")
	mark("stations_" + label, civilian_stations())
	mark("snapshot_" + label, expected)
	for index in active_slots:
		require(await marked("seen_%s_%d" % [label, index]))


func see_snapshot(label: String) -> void:
	require(await marked("snapshot_" + label))
	var expected: Dictionary = read_mark("snapshot_" + label)
	var correct := false
	var mismatch_detail := ""
	var deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		correct = true
		mismatch_detail = ""
		var count := 0
		for w in range(2):
			var world := main.worlds()[w] as GateRoom
			for actor: PlayerController3D in world.players_container.get_children():
				count += 1
				var item: Dictionary = expected.get(str(actor.peer_id), {})
				if item.is_empty():
					correct = false
					mismatch_detail = "missing expected peer %s" % str(actor.peer_id)
					continue
				var xyz: Array = item.position
				var exp_pos := Vector3(xyz[0], xyz[1], xyz[2])
				if int(item.world) != w or item["class"] != actor.class_id or int(item.slot) != actor.active_slot or actor.position.distance_to(exp_pos) >= 0.1 or not is_equal_approx(float(item.health), actor.health_component.current_health) or bool(item.crouching) != actor.is_crouching:
					correct = false
					mismatch_detail = "peer=%s world=%s/%s class=%s/%s slot=%s/%s pos=%s/%s hp=%s/%s crouch=%s/%s" % [str(actor.peer_id), str(w), str(item.world), actor.class_id, str(item["class"]), str(actor.active_slot), str(item.slot), str(actor.position), str(exp_pos), str(actor.health_component.current_health), str(item.health), str(actor.is_crouching), str(item.crouching)]
		if count != expected.size():
			correct = false
			mismatch_detail = "count=%d expected=%d" % [count, expected.size()]
		if correct:
			break
		await frames(1)
	require(correct, "Roster/class/health/motion mismatch: %s (%s)" % [label, mismatch_detail])
	for world: GateRoom in main.worlds():
		for actor: PlayerController3D in world.players_container.get_children():
			check_imported_loadout(actor)
	var own_world := int(expected[str(net.local_peer_id)].world)
	require(main.session.presented == main.worlds()[own_world], "Each operative presents its own world")
	var site := main.current_site as ModularMission
	if label == "returned":
		require(site.objectives.is_complete(), "The return snapshot follows objective completion")
	else:
		require(site.events.fired.is_empty())
	require(read_mark("stations_" + label) == civilian_stations(),
		"Stationary SGC civilian roles match on every visible and hidden world after " + label)
	mark("seen_%s_%d" % [label, slot])


func civilian_stations() -> String:
	var room := main.current_gate_room as GateRoom
	var stations := room.get_node_or_null(^"CivilianStations")
	require(stations != null and stations.get_child_count() == 3, "SGC has three native civilian stations")
	require(not main.current_site.has_node(^"CivilianStations"), "Offworld has its own authored population")
	var poses := {}
	for station: Marker3D in stations.get_children():
		var actor := station.get_node_or_null(^"Civilian") as SGCCivilianVisual
		require(actor != null and actor.has_skeletal_body and actor.work_prop != null, "Each peer loads the full civilian visual")
		require(actor.is_visible_in_tree() == room.is_presented, "Civilian visibility follows the SGC world")
		poses[station.name] = [actor.role, str(actor.global_transform)]
	return JSON.stringify(poses)


func check_imported_loadout(actor: PlayerController3D) -> void:
	var rig := actor.get_node(^"Visuals/SquadRig")
	require(rig.skeleton != null and rig.skin_visual.visible and not actor.body_mesh.visible,
		"Every squad member uses the shared skin, including remote spawns and replacements")
	var has_radio: bool = rig.recon_mount != null and rig.recon_mount.visible
	require(has_radio == (actor.class_id == SGCNetworkManager.CLASS_ONEILL_RECON),
		"Only O’Neill Recon carries the radio, including after travel and retry")
	var has_scanner: bool = rig.tech_mount != null and rig.tech_mount.visible
	require(has_scanner == (actor.class_id == SGCNetworkManager.CLASS_CARTER_TECH),
		"The tech scanner follows Carter through travel, replacement and retry")
	var has_jaffa_kit: bool = rig.jaffa_mount != null and rig.jaffa_mount.visible
	require(has_jaffa_kit == (actor.class_id == SGCNetworkManager.CLASS_TEALC_JAFFA),
		"Teal’c keeps the bronze Jaffa kit after travel, replacement and retry")
	var has_carrier: bool = rig.heavy_mount != null and rig.heavy_mount.visible
	require(has_carrier == (actor.class_id == SGCNetworkManager.CLASS_SG3_HEAVY),
		"Only SG-3 Heavy carries the Heavy kit after travel, replacement and retry")
	if has_carrier:
		var weapon := actor.current_weapon
		var primary := actor.active_slot == 1
		var id := "m249" if primary else "m9"
		var muzzle := Vector3(0, 0.03, -0.62) if primary else Vector3(0, 0.02, -0.18)
		require(weapon != null and weapon.weapon_id == id and weapon.muzzle_point.position.is_equal_approx(muzzle)
			and weapon.has_node(^"WeaponModel/ImportedGLB"),
			"Heavy keeps the credited visual, assigned slot and original gameplay muzzle")
	if actor.active_slot == 2 and actor.class_id in [
		SGCNetworkManager.CLASS_CARTER_TECH, SGCNetworkManager.CLASS_TEALC_JAFFA
	]:
		var zat := actor.current_weapon as WeaponZat
		require(zat != null and zat.muzzle_point.position.is_equal_approx(Vector3(0, 0.05, -0.20)),
			"Zat secondary keeps its emitter and slot on each replica")
		require(zat.has_node("WeaponModel/ImportedGLB/ZatBody"), "Original Zat mesh on secondary")
		return
	if actor.class_id == SGCNetworkManager.CLASS_TEALC_JAFFA:
		var staff := actor.current_weapon as WeaponStaff
		require(staff != null and staff.muzzle_point.position.is_equal_approx(Vector3(0, 0, -1.05)),
			"Teal'c keeps the staff and muzzle through replica builds")
		require(staff.has_node("WeaponModel/ImportedGLB/StaffBody"), "Original staff mesh on Teal'c replica")
		return
	if actor.class_id != SGCNetworkManager.CLASS_CARTER_TECH:
		return
	var gun := actor.current_weapon as WeaponMP5
	require(gun != null and gun.muzzle_point.position.is_equal_approx(Vector3(0, 0.01, -0.36)), "Carter keeps MP5 and muzzle")
	var imported := gun.get_node_or_null("WeaponModel/ImportedGLB")
	require(imported != null and imported.has_node("MP5SD_Obj"), "Imported MP5SD survives " + str(actor.get_path()))
	var mesh := imported.get_node("MP5SD_Obj") as MeshInstance3D
	var triangles := 0
	for surface in range(mesh.mesh.get_surface_count()):
		triangles += (mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	require(triangles == 10669, "Real MP5SD body on each Carter replica")


func run() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	var args := OS.get_cmdline_user_args()
	if args.has("--roster-child"):
		slot = args[args.find("--roster-child") + 1].to_int()
	is_dedicated = dedicated() or args.has("--pawnless-fixture")
	output_dir = args[args.find("--result-dir") + 1] if slot > 0 else ProjectSettings.globalize_path("res://../build/test-results/roster-" + str(OS.get_process_id()))
	DirAccess.make_dir_recursive_absolute(output_dir)
	main = load("res://scenes/main/Main.tscn").instantiate() as MainGameCoordinator
	if slot > 0:
		main.set_script(DelayedCoordinator)
		main.set("before_load", before_load)
		# An old scene-ready reply can cross preparation. It must not authorize spawns
		# into the replacement world while this peer is deliberately still loading.
		net.mission_restart_preparing.connect(func() -> void: net.report_mission_ready.rpc_id(1))
	root.add_child(main)
	if slot > 0:
		await run_client()
	else:
		await run_host()
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	main.queue_free()
	await frames(3)
	net.disconnect_game()
	mark("exit_%d" % slot)
	print("PASS four-operative roster, delayed loads, travel and retry (dedicated=%s slot=%d)" % [is_dedicated, slot])
	await preload("res://tests/support/finish.gd").success(self)


func run_host() -> void:
	net.is_dedicated_server = is_dedicated
	if not is_dedicated:
		net.selected_class_id = SGCNetworkManager.CLASS_TEALC_JAFFA
	require(net.host_game(port()) == OK)
	require(net.set_mission(MISSION))
	net.request_start_game()
	await worlds()
	var count := 4 if is_dedicated else 3
	var active: Array[int] = []
	for index in range(1, count + 1):
		spawn_child(index)
		require(await marked("loading_%d_1" % index))
		var id := int(read_mark("loading_%d_1" % index))
		ids.append(id)
		require(not net.mission_ready_peers.has(id), "A transport connection is not mission readiness")
		require(not main.current_gate_room.get_node("Players").has_node(str(id)))
		if index == 2:
			# First remote operative changes world while the next late peer has no worlds.
			await travel(ids[0])
		await frames(30)
		mark("load_%d_1" % index)
		require(await marked("ready_%d_1" % index))
		if index == 1:
			var actor := (main.current_gate_room as GateRoom).players_container.get_node(str(id)) as PlayerController3D
			actor.health_component.frozen = false
			actor.health_component.take_damage(13.0)
			actor.health_component.frozen = true
		active.append(index)
	var tealc_id: int = ids[3] if is_dedicated else 1
	await travel(tealc_id) # Prove Teal'c builds the same staff visual at the destination.
	await frames(30)
	await snapshot("split", active)
	# Client-owned movement must still replicate to the server and every other client.
	mark("move")
	require(await marked("moved"))
	var moving := (main.current_site as GateRoom).players_container.get_node(str(ids[0])) as PlayerController3D
	var target: Array = read_mark("moved")
	var movement_deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < movement_deadline:
		if moving.is_crouching and moving.position.distance_to(Vector3(target[0], target[1], target[2])) < 0.05:
			break
		await frames(1)
	require(moving.is_crouching and moving.position.distance_to(Vector3(target[0], target[1], target[2])) < 0.05)
	moving.switch_slot(2)
	var tealc := (main.current_site as GateRoom).players_container.get_node(str(tealc_id)) as PlayerController3D
	tealc.switch_slot(2)
	await snapshot("motion", active)
	# Stage completed objectives for the placement check. The gate-return fixture plays the objectives.
	var objectives := (main.current_site as ModularMission).objectives
	var completed := objectives.definition.objectives.size()
	SGCNetworkManager.mission_rpc(objectives, &"sync_state", [completed])
	objectives.sync_state(completed)
	await travel_between(ids[0], main.current_site as GateRoom, main.current_gate_room as GateRoom)
	await frames(30)
	await snapshot("returned", active)
	var previous := main.current_gate_room.get_instance_id()
	require(net.request_restart_game())
	for index in active:
		require(await marked("loading_%d_2" % index))
		require(not net.mission_ready_peers.has(ids[index - 1]), "Old readiness cannot authorize the retry world")
		mark("load_%d_2" % index)
		require(await marked("ready_%d_2" % index))
	await worlds(previous)
	await frames(30)
	var carter := (main.current_gate_room as GateRoom).players_container.get_node(str(ids[0])) as PlayerController3D
	require(carter.active_slot == 1 and carter.current_weapon is WeaponMP5, "Retry rebuilds the primary loadout")
	await snapshot("retry", active)
	await _host_prepare_field_kit()
	await _host_prepare_m2()
	# Free one operative slot, then late join after retry while existing operatives travel and iris secures.
	var leaver := leaver_slot()
	var leaver_id := ids[leaver - 1]
	mark("leave_%d" % leaver)
	require(await marked("exit_%d" % leaver))
	var leave_deadline := Time.get_ticks_msec() + 20000
	while net.peers.has(leaver_id) and Time.get_ticks_msec() < leave_deadline:
		await frames(1)
	require(not net.peers.has(leaver_id))
	active.erase(leaver)
	var replacement := replacement_slot()
	spawn_child(replacement)
	require(await marked("loading_%d_1" % replacement))
	var zat_traveler_id: int = ids[0] if is_dedicated else 1
	var zat_traveler := (main.current_gate_room as GateRoom).players_container.get_node(str(zat_traveler_id)) as PlayerController3D
	zat_traveler.switch_slot(2)
	await travel(zat_traveler_id)
	var traveled := (main.current_site as GateRoom).players_container.get_node(str(zat_traveler_id)) as PlayerController3D
	require(traveled.active_slot == 2 and traveled.current_weapon is WeaponZat, "Travel carries the Zat secondary")
	await travel(ids[RECON_SLOT - 1])
	var recon_traveled := (main.current_site as GateRoom).players_container.get_node(str(ids[RECON_SLOT - 1])) as PlayerController3D
	require(_kit_inventory(recon_traveled) == KIT_SPENT, "Server carries all four stocks through the gate")
	require(_matches_kit(), "Server retains all four deployments in the original world")
	require(_kit_deployments(main.current_site as GateRoom).get_child_count() == 0, "Deployments stay behind")
	await _host_secure_inbound_iris()
	mark("load_%d_1" % replacement)
	require(await marked("ready_%d_1" % replacement))
	active.append(replacement)
	await frames(30)
	await snapshot("rejoined", active)
	var turret := main.current_gate_room.get_node_or_null(m2_deployed_path) as DeployableTurret
	require(_check_m2(turret, ids[M2_SLOT - 1]), "Server retains mounted M2 and aim across late join")
	require(_iris_matches(true), "Host iris matches the current checkpoint")
	for index in active:
		require(await marked("consolidated_rejoined_%d" % index))
	previous = main.current_gate_room.get_instance_id()
	require(net.request_restart_game())
	for index in active:
		var epoch := 2 if index == replacement else 3
		require(await marked("loading_%d_%d" % [index, epoch]))
		var id := int(read_mark("loading_%d_1" % index))
		require(not net.mission_ready_peers.has(id), "Replacement peers also load before retry spawning")
		mark("load_%d_%d" % [index, epoch])
		require(await marked("ready_%d_%d" % [index, epoch]))
	await worlds(previous)
	await frames(30)
	require(_kit_cleared(), "Retry clears the old field kit in both worlds")
	require(main.current_gate_room.get_node("TurretDeployments").get_child_count() == 0, "Retry clears deployed M2s")
	require(_iris_matches(false), "Host iris matches the current checkpoint")
	await snapshot("second_retry", active)
	for index in active:
		require(await marked("consolidated_second_retry_%d" % index))
	for index in active:
		mark("leave_%d" % index)
		require(await marked("exit_%d" % index))
		var id := int(read_mark("loading_%d_1" % index))
		var deadline := Time.get_ticks_msec() + 15000
		while net.peers.has(id) and Time.get_ticks_msec() < deadline:
			await frames(1)
		require(not net.peers.has(id))
		await frames(10)
	await frames(40)
	for file: String in DirAccess.get_files_at(output_dir):
		if file.ends_with(".log"):
			var log := FileAccess.get_file_as_string(output_dir.path_join(file))
			require(not log.contains("ERROR:") and not log.contains("ObjectDB"), log)


func replacement_slot() -> int:
	return 5 if is_dedicated else 4


func leaver_slot() -> int:
	return 4 if is_dedicated else 1


func class_for_slot(index: int) -> String:
	match index:
		1:
			return SGCNetworkManager.CLASS_CARTER_TECH
		2:
			return SGCNetworkManager.CLASS_ONEILL_RECON
		3:
			return SGCNetworkManager.CLASS_SG3_HEAVY
		4:
			return SGCNetworkManager.CLASS_TEALC_JAFFA if is_dedicated else SGCNetworkManager.CLASS_CARTER_TECH
		5:
			return SGCNetworkManager.CLASS_TEALC_JAFFA
	return CLASSES[(index - 1) % CLASSES.size()]


func _kit_deployments(world: GateRoom) -> Node3D:
	return world.get_node("FieldKitDeployments") as Node3D


func _kit_inventory(actor: PlayerController3D) -> Array:
	return [actor.claymore_charges, actor.c4_charges_remaining, actor.smoke_grenades_count, actor.deployable_shields_count]


func _kit_map() -> Dictionary:
	var props := {}
	for child: Node3D in _kit_deployments(main.current_gate_room as GateRoom).get_children():
		if child is ClaymoreMine:
			props["claymore"] = child
		elif child is C4Satchel:
			props["satchel"] = child
		elif child is SmokeGrenade:
			props["smoke"] = child
		elif child is DeployableShield:
			props["shield"] = child
	return props


func _matches_kit() -> bool:
	var kit := _kit_map()
	if kit.size() != 4 or _kit_deployments(main.current_gate_room as GateRoom).get_child_count() != 4:
		return false
	var shield := kit.shield as DeployableShield
	var claymore := kit.claymore as ClaymoreMine
	var satchel := kit.satchel as C4Satchel
	var smoke := kit.smoke as SmokeGrenade
	return shield.position.distance_to(KIT_SHIELD_AT) < 0.02 and shield.health_component.current_health == 475.0 \
		and shield.is_in_group("cover") and shield.has_node("Visuals/ShieldMesh") \
		and claymore.position.distance_to(KIT_CLAYMORE_AT) < 0.02 and claymore.is_armed \
		and (claymore.get_node("BodyMesh/ArmedLens") as MeshInstance3D).visible \
		and satchel.position.distance_to(KIT_SATCHEL_AT) < 0.02 and satchel.is_armed \
		and satchel.led_light.visible and satchel.mode == C4Satchel.C4Mode.REMOTE \
		and smoke.position.distance_to(KIT_SMOKE_AT) < 0.02 and smoke.is_detonated \
		and smoke.cloud_remaining > 0.0 and smoke.cloud_area.is_in_group("smoke_cloud") \
		and not (smoke.get_node("CanisterMesh") as MeshInstance3D).visible


func _kit_cleared() -> bool:
	return _kit_deployments(main.current_gate_room as GateRoom).get_child_count() == 0 \
		and _kit_deployments(main.current_site as GateRoom).get_child_count() == 0


func _host_prepare_field_kit() -> void:
	require(await marked("kit_positioned"))
	var home := main.current_gate_room as GateRoom
	var actor := home.players_container.get_node(str(ids[RECON_SLOT - 1])) as PlayerController3D
	var deadline := Time.get_ticks_msec() + 15000
	while actor.global_position.distance_to(KIT_DEPLOY_AT) > 0.01 and Time.get_ticks_msec() < deadline:
		await frames(1)
	require(actor.global_position.distance_to(KIT_DEPLOY_AT) < 0.01, "Host sees remote deployer's pose")
	mark("kit_deploy")
	deadline = Time.get_ticks_msec() + 15000
	while _kit_map().size() < 4 and Time.get_ticks_msec() < deadline:
		await frames(1)
	var kit := _kit_map()
	if kit.size() != 4:
		require(false, "Host receives all four remote placement requests")
		return
	require(_kit_inventory(actor) == KIT_SPENT, "Exactly one use of each item consumed")
	var shield := kit.shield as DeployableShield
	var claymore := kit.claymore as ClaymoreMine
	require(shield.position.distance_to(KIT_DEPLOY_AT + Vector3(0, 0, -1.3)) < 0.03, "Original shield placement")
	require(claymore.position.distance_to(KIT_DEPLOY_AT + Vector3(0, 0.05, -1.2)) < 0.03, "Original claymore placement")
	shield.health_component.take_damage(125.0)
	var satchel := kit.satchel as C4Satchel
	var smoke := kit.smoke as SmokeGrenade
	shield.position = KIT_SHIELD_AT
	claymore.position = KIT_CLAYMORE_AT
	satchel.freeze = true
	satchel.position = KIT_SATCHEL_AT
	smoke.freeze = true
	smoke.position = KIT_SMOKE_AT
	smoke.cloud_duration_s = 90.0
	require(await marked("kit_stock_seen"))
	deadline = Time.get_ticks_msec() + 15000
	while not _matches_kit() and Time.get_ticks_msec() < deadline:
		await frames(1)
	require(_matches_kit(), "Server has armed props, active smoke and damaged shield")


func _client_deploy_field_kit() -> void:
	var home := main.current_gate_room as GateRoom
	var actor := home.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	actor.global_position = KIT_DEPLOY_AT
	actor.rotation.y = 0.0
	mark("kit_positioned")
	require(await marked("kit_deploy"))
	actor._plant_claymore()
	actor._deploy_tactical_gadget()
	actor.throw_smoke_grenade()
	actor.deploy_shield()
	actor.deploy_shield() # No extra cover appears with an empty slot.
	var deadline := Time.get_ticks_msec() + 15000
	while _kit_inventory(actor) != KIT_SPENT and Time.get_ticks_msec() < deadline:
		await frames(1)
	require(_kit_inventory(actor) == KIT_SPENT, "Remote inventory reflects server-confirmed uses")
	mark("kit_stock_seen")


func _check_m2(turret: DeployableTurret, id: int) -> bool:
	if turret == null or not turret.has_node("TurretHead/M2Gun") or not turret.has_node("M2Tripod"):
		return false
	if not is_instance_valid(turret.mounted_player) or turret.mounted_player.name != str(id):
		return false
	if absf(turret.turret_head.rotation.y) <= 1.57 or not _operator_behind_gun(turret):
		return false
	var rig := turret.mounted_player.get_node(^"Visuals/SquadRig") as Node3D
	if rig.pose != &"aim_crouch_idle":
		return false
	var right: Vector3 = rig.to_global(rig.hand_center(rig.grip_bones[0], rig.grip_bones[1]))
	var left: Vector3 = rig.to_global(rig.hand_center(rig.grip_bones[2], rig.grip_bones[3]))
	return right.distance_to(turret.right_grip.global_position) < 0.04 \
		and left.distance_to(turret.left_grip.global_position) < 0.04


func _operator_behind_gun(turret: DeployableTurret) -> bool:
	var actor := turret.mounted_player as PlayerController3D
	var rear := turret.turret_head.global_basis.z
	return actor != null and not actor.weapon_holder.visible \
		and (actor.global_position - turret.global_position).distance_to(rear * DeployableTurret.GUNNER_REAR_OFFSET) < 0.01 \
		and actor.visuals.global_basis.z.dot(rear) > 0.99


func _host_prepare_m2() -> void:
	if not await marked("m2_positioned"):
		return
	var home := main.current_gate_room as GateRoom
	var id := ids[M2_SLOT - 1]
	var actor := home.players_container.get_node(str(id)) as PlayerController3D
	var deadline := Time.get_ticks_msec() + 15000
	while actor.global_position.distance_to(M2_DEPLOY_AT) > 0.01 and Time.get_ticks_msec() < deadline:
		await frames(1)
	require(actor.global_position.distance_to(M2_DEPLOY_AT) <= 0.01, "Server sees remote deployer's position")
	m2_deployed_path = NodePath("TurretDeployments/DeployedM2_" + str(id))
	mark("m2_deploy", String(m2_deployed_path))
	if not await marked("m2_mounted"):
		return
	var turret := home.get_node(m2_deployed_path) as DeployableTurret
	require(turret.mounted_player == actor and actor.mounted_turret == turret, "Mount admitted on the server")
	require(turret.global_position.is_equal_approx(M2_TURRET_AT), "Existing deployment offset")
	deadline = Time.get_ticks_msec() + 5000
	while not _operator_behind_gun(turret) and Time.get_ticks_msec() < deadline:
		await frames(1)
	require(_operator_behind_gun(turret), "Server places the remote operative behind the gun as soon as they mount")
	m2_shot_origins.clear()
	turret.turret_fired.connect(func(origin: Vector3, _direction: Vector3) -> void: m2_shot_origins.append(origin))
	mark("m2_fire")
	deadline = Time.get_ticks_msec() + 15000
	while m2_shot_origins.is_empty() and Time.get_ticks_msec() < deadline:
		await frames(1)
	require(m2_shot_origins.size() == 1 and m2_shot_origins[0].is_equal_approx(turret.muzzle_point.global_position),
		"Remote input produces one authoritative shot from the existing marker")
	if not await marked("m2_turned"):
		return
	deadline = Time.get_ticks_msec() + 15000
	while not _check_m2(turret, id) and Time.get_ticks_msec() < deadline:
		await frames(1)
	require(_check_m2(turret, id), "The remote operative follows a turn past 90 degrees on the server")


func _client_deploy_and_mount_m2() -> void:
	var home := main.current_gate_room as GateRoom
	var actor := home.players_container.get_node(str(net.local_peer_id)) as PlayerController3D
	actor.global_position = M2_DEPLOY_AT
	actor.rotation.y = 0.0
	mark("m2_positioned")
	if not await marked("m2_deploy"):
		return
	actor._deploy_tactical_gadget()
	var path := NodePath(str(read_mark("m2_deploy")))
	var turret: DeployableTurret
	var deadline := Time.get_ticks_msec() + 15000
	while turret == null and Time.get_ticks_msec() < deadline:
		await frames(1)
		turret = home.get_node_or_null(path) as DeployableTurret
	if turret == null:
		require(false, "Deployment appears on the owning client")
		return
	actor._try_interact()
	deadline = Time.get_ticks_msec() + 15000
	while actor.mounted_turret != turret and Time.get_ticks_msec() < deadline:
		await frames(1)
	require(actor.mounted_turret == turret, "Owner receives mount confirmation")
	mark("m2_mounted", net.local_peer_id)
	if await marked("m2_fire"):
		turret.receive_player_input(turret.global_position + Vector3(10, 0.75, 5), true)
		deadline = Time.get_ticks_msec() + 15000
		while not _check_m2(turret, net.local_peer_id) and Time.get_ticks_msec() < deadline:
			await frames(1)
		require(_check_m2(turret, net.local_peer_id), "The owner stays behind and faces the gun after the turn")
		mark("m2_turned")


func _host_secure_inbound_iris() -> void:
	var home := main.current_gate_room as GateRoom
	var gate := home.stargate_mesh
	gate.close_wormhole()
	require(gate.reserve_connection(true))
	for i in range(1, 8):
		gate.lock_chevron(i)
	var deadline := Time.get_ticks_msec() + 15000
	while gate.current_state != StargateRing.GateState.ACTIVE and Time.get_ticks_msec() < deadline:
		await frames(1)
	require(gate.current_state == StargateRing.GateState.ACTIVE)
	var servo := home.get_node("IrisServoHousing") as IrisServoHousing
	var actor := home.players_container.get_node(str(ids[M2_SLOT - 1])) as PlayerController3D
	servo.start_repair(actor)
	for i in range(3):
		servo.update_repair(2.6)
	await frames(2)
	require(_iris_matches(true), "Host presents secured iris before replacement loads")


func _iris_matches(secured: bool) -> bool:
	var home := main.current_gate_room as GateRoom
	var gate := home.stargate_mesh
	var iris := gate.get_node("SGCGateTrim/IrisFace") as MeshInstance3D
	var servo := home.get_node("IrisServoHousing") as IrisServoHousing
	if not secured:
		return not iris.visible and not servo.is_repaired
	return iris.visible and servo.is_repaired and servo.completed_stages == 3 \
		and servo.prompt_label.text.begins_with("IRIS SECURED") \
		and gate.direction == StargateRing.GateDirection.INBOUND and gate.event_horizon_mesh.visible


func _on_consolidated_client_verified(_label: String) -> void:
	pass


func _client_verify_consolidated(label: String) -> void:
	var deadline := Time.get_ticks_msec() + 15000
	if label == "rejoined":
		while not _matches_kit() and Time.get_ticks_msec() < deadline:
			await frames(1)
		require(_matches_kit(), "Peer receives four field-kit replicas and current state")
		if slot == RECON_SLOT:
			var recon_actor := (main.current_site as GateRoom).players_container.get_node(str(net.local_peer_id)) as PlayerController3D
			while _kit_inventory(recon_actor) != KIT_SPENT and Time.get_ticks_msec() < deadline:
				await frames(1)
			require(_kit_inventory(recon_actor) == KIT_SPENT, "Remote Recon sees spent stock after travel")
		var path := NodePath(str(read_mark("m2_deploy")))
		var m2_id := int(read_mark("m2_mounted"))
		var m2_ok := false
		while Time.get_ticks_msec() < deadline:
			var turret := main.current_gate_room.get_node_or_null(path) as DeployableTurret
			if _check_m2(turret, m2_id):
				m2_ok = true
				break
			await frames(1)
		require(m2_ok, "Every observer must see the deployed M2 visual, occupant and aim")
		while not _iris_matches(true) and Time.get_ticks_msec() < deadline:
			await frames(1)
		require(_iris_matches(true), "Iris or repair readout missing at rejoined")
	elif label == "second_retry":
		var actor := (main.current_gate_room as GateRoom).players_container.get_node(str(net.local_peer_id)) as PlayerController3D
		require(_kit_cleared() and _kit_inventory(actor) == KIT_FULL, "Peer sees clear worlds and restocked kit after retry")
		require(main.current_gate_room.get_node("TurretDeployments").get_child_count() == 0, "Every client sees an empty M2 deployment list after retry")
		while not _iris_matches(false) and Time.get_ticks_msec() < deadline:
			await frames(1)
		require(_iris_matches(false), "Iris or repair readout not reset at second_retry")
	await _on_consolidated_client_verified(label)
	mark("consolidated_%s_%d" % [label, slot])


func run_client() -> void:
	net.player_name = "Roster %d" % slot
	net.selected_class_id = class_for_slot(slot)
	require(net.join_game("127.0.0.1", port()) == OK)
	await worlds()
	mark("ready_%d_1" % slot)
	var replacement := slot == replacement_slot()
	if not replacement:
		await see_snapshot("split")
		if slot == 1:
			require(await marked("move"))
			var actor := (main.current_site as GateRoom).players_container.get_node(str(net.local_peer_id)) as PlayerController3D
			actor.position += Vector3(0.4, 0, 0.6)
			actor.is_crouching = true
			mark("moved", [actor.position.x, actor.position.y, actor.position.z])
		await see_snapshot("motion")
		await see_snapshot("returned")
		var previous := main.current_gate_room.get_instance_id()
		await worlds(previous)
		mark("ready_%d_2" % slot)
		await see_snapshot("retry")
		if slot == RECON_SLOT:
			await _client_deploy_field_kit()
		elif slot == M2_SLOT:
			await _client_deploy_and_mount_m2()
		if slot == leaver_slot():
			require(await marked("leave_%d" % slot))
			return
	await see_snapshot("rejoined")
	await _client_verify_consolidated("rejoined")
	var previous := main.current_gate_room.get_instance_id()
	await worlds(previous)
	mark("ready_%d_%d" % [slot, generation])
	await see_snapshot("second_retry")
	await _client_verify_consolidated("second_retry")
	require(await marked("leave_%d" % slot))
