extends SceneTree
## Real ENet clients claim existing actors; includes four humans and overflow rejection.
const LISTEN_PORT := 19990
const DEDICATED_PORT := 19000
var net: SGCNetworkManager
var squad: SGCSquadManager
var main: MainGameCoordinator
var directory: String
var child := 0
var pids: Array[int] = []
var failed := false
func _init() -> void: call_deferred("run")
func dedicated_mode() -> bool: return OS.get_cmdline_user_args().has("--squad-dedicated")
func port() -> int: return DEDICATED_PORT if dedicated_mode() else LISTEN_PORT
func expected_slot() -> int: return (3 if child == 6 else child - 2) if dedicated_mode() else child - 1

func frames(count: int) -> void:
	for i in range(count):
		OS.delay_msec(1)
		await physics_frame
func check(value: bool, message: String) -> void:
	if not value:
		failed = true
		push_error(message)
func mark(label: String, value: String = "ok") -> void:
	FileAccess.open(directory.path_join(label), FileAccess.WRITE).store_string(value)
func wait_mark(label: String, seconds: int = 35) -> bool:
	var deadline := Time.get_ticks_msec() + seconds * 1000
	while Time.get_ticks_msec() < deadline:
		if FileAccess.file_exists(directory.path_join(label)): return true
		await frames(1)
	return false
func room() -> ModularMission:
	return main.current_gate_room as ModularMission
func wait_room() -> bool:
	var deadline := Time.get_ticks_msec() + 35000
	while Time.get_ticks_msec() < deadline:
		if room() != null and room().is_started and room().players_container.get_child_count() == 4:
			var actor := room().players_container.get_node_or_null(str(squad.operative_for_peer(net.local_peer_id))) as PlayerController3D
			if actor != null or (child == 0 and dedicated_mode()): return true
		await frames(1)
	return false
func spawn_client(index: int) -> void:
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"), "--log-file", directory.path_join("client%d.log" % index), "--script", "res://tests/test_squad_multiplayer.gd", "--", "--squad-child", str(index), "--result-dir", directory, "--squad-dedicated" if dedicated_mode() else "--squad-listen"])
	check(pid > 0, "Client process created")
	pids.append(pid)
func run() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	squad = root.get_node("SquadManager") as SGCSquadManager
	var args := OS.get_cmdline_user_args()
	if args.has("--squad-child"):
		child = int(args[args.find("--squad-child") + 1])
		directory = args[args.find("--result-dir") + 1]
	else:
		directory = ProjectSettings.globalize_path("res://../build/deployment-menu/enet-" + str(OS.get_process_id()))
		DirAccess.make_dir_recursive_absolute(directory)
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(2)
	if child > 0: await client_run()
	else: await host_run()
	for pid: int in pids:
		if OS.is_process_running(pid): OS.kill(pid)
	net.disconnect_game()
	main.queue_free()
	await frames(5)
	if failed: quit(1)
	else:
		print("PASS squad ENet process " + str(child))
		await preload("res://tests/support/finish.gd").success(self)
func host_run() -> void:
	var profile := SquadCatalog.default_profile()
	if dedicated_mode():
		profile.slots[0] = SquadCatalog.member_slot("carter", 0)
		profile.slots[1] = SquadCatalog.member_slot("oneill", 1)
	squad.configure(profile)
	net.is_dedicated_server = dedicated_mode()
	check(net.host_squad_game(port()) == OK, "Squad host starts")
	net.set_mission(SGCNetworkManager.MISSION_GOAULD_INFILTRATION)
	net.request_start_game()
	check(await wait_room(), "Four operative mission starts")
	if room() == null: return
	for actor: Node in room().players_container.get_children(): actor.set_physics_process(false)
	for enemy: Node in room().enemies.get_children(): enemy.set_physics_process(false)
	var carter := room().players_container.get_node("-1" if dedicated_mode() else "-2") as PlayerController3D
	carter.health_component.current_health = 73.0
	carter.health_component._publish_state()
	carter.current_weapon.current_ammo = 7
	carter.medkit_charges = 1
	carter.turret_cooldown = 13.0
	var original := carter.get_instance_id()
	spawn_client(2)
	check(await wait_mark("ready2"), "Two humans + two AI replicate")
	var rack := room().level.get_node("armoury/Attachments/RoomContent/inventory") as ArmoryResupplyStation
	rack.rack_weapons = ["mp5"]
	rack._perform_weapon_swap(carter)
	carter.current_weapon.current_ammo = 7
	carter._broadcast_weapon_state()
	mark("rack_changed")
	check(await wait_mark("rack_synced2"), "Live armory changes synchronize accepted loadout to owner")
	check(squad.owners.values().filter(func(value: Variant) -> bool: return int(value) > 0).size() == (1 if dedicated_mode() else 2), "Actual transport owners match humans, dedicated has no host pawn")
	spawn_client(3)
	check(await wait_mark("ready3"), "Third human claims third slot")
	spawn_client(4)
	check(await wait_mark("ready4"), "Fourth human claims fourth slot")
	if dedicated_mode():
		spawn_client(6)
		check(await wait_mark("ready6"), "Fourth dedicated human takes final AI vacancy")
	check(squad.owners.values().filter(func(value: Variant) -> bool: return int(value) > 0).size() == 4, "Four real humans own four distinct slots")
	check(room().players_container.get_child_count() == 4, "Four humans reuse exactly four actors")
	spawn_client(5)
	check(await wait_mark("rejected5", 60), "Fifth human rejected without a pawn")
	check(room().players_container.get_child_count() == 4, "Overflow produces no duplicate")
	mark("disconnect2")
	check(await wait_mark("left2"), "Client disconnected")
	for i in range(90):
		if carter.controller_peer() == 0: break
		await frames(1)
	carter.set_physics_process(false)
	check(carter.controller_peer() == 0 and carter.get_instance_id() == original, "Vacancy handover keeps existing server pawn")
	check(carter.current_weapon.current_ammo == 7 and carter.medkit_charges == 1 and carter.health_component.current_health == 73.0, "Departure preserves consumed state")
	mark("reconnect2")
	check(await wait_mark("returned2"), "Reconnect synchronizes same roster slot and inventory")
	check(carter.get_instance_id() == original and carter.controller_peer() > 1, "Reconnected human owns original actor")
	mark("finish")
	for index: int in ([2, 3, 4, 5, 6] if dedicated_mode() else [2, 3, 4, 5]): check(await wait_mark("done%d" % index), "Child completed cleanly")
	for index: int in ([2, 3, 4, 5, 6] if dedicated_mode() else [2, 3, 4, 5]):
		var log := FileAccess.get_file_as_string(directory.path_join("client%d.log" % index))
		check(not log.contains("SCRIPT ERROR") and not log.contains("ERROR:"), "No client engine diagnostics")
func client_run() -> void:
	net.player_name = "Squad client %d" % child
	net.player_identity = "squad-network-test-%d" % child
	check(net.join_game("127.0.0.1", port()) == OK, "Client connects")
	if child == 5:
		var connected := false
		var deadline := Time.get_ticks_msec() + 30000
		while Time.get_ticks_msec() < deadline:
			if net.local_peer_id > 1: connected = true
			if connected and not net.is_in_active_session(): break
			await frames(1)
		check(not net.mission_started and squad.slot_for_peer(net.local_peer_id) < 0, "Full squad never admits a fifth operative, including a transport still connecting")
		mark("rejected5")
		net.disconnect_game()
	else:
		check(await wait_room(), "Client receives four stable actors")
		if room() == null: return
		await frames(15)
		var local := room().players_container.get_node(str(squad.operative_for_peer(net.local_peer_id))) as PlayerController3D
		local.set_physics_process(false)
		check(local.is_local_authority and local.squad_slot_id == expected_slot(), "Client controls assigned stable slot")
		check(room().hud.local_player == local, "HUD binds to claimed actor")
		check(local.camera.current, "Claimed pawn owns camera")
		if child == 2:
			check(local.current_weapon.current_ammo == 7 and local.medkit_charges == 1 and local.health_component.current_health == 73.0, "Late join receives used inventory, health and field kit")
			check(local.turret_cooldown > 0.0 and local.turret_cooldown <= 13.0, "Remaining cooldown is synchronized")
		mark("ready%d" % child)
		if child == 2:
			check(await wait_mark("rack_changed"), "Host changed carried weapon through actual armory")
			await frames(15)
			check(local.primary_weapon_id == "mp5" and local.current_weapon.weapon_id == "mp5" and local.has_squad_item("mp5") and local._can_use_weapon(1), "Remote owner can use newly accepted armory weapon")
			mark("rack_synced2")
			check(await wait_mark("disconnect2", 120), "Host requests disconnect phase")
			net.disconnect_game()
			await frames(5)
			mark("left2")
			check(await wait_mark("reconnect2"), "Host requests reconnect phase")
			net.join_game("127.0.0.1", port())
			check(await wait_room(), "Reconnect restores mission")
			await frames(15)
			local = room().players_container.get_node(str(squad.operative_for_peer(net.local_peer_id))) as PlayerController3D
			local.set_physics_process(false)
			check(local.squad_slot_id == expected_slot() and local.current_weapon.weapon_id == "mp5" and local.current_weapon.current_ammo == 7 and local.medkit_charges == 1 and local.health_component.current_health == 73.0, "Reconnect retains slot and carried state: " + JSON.stringify({"slot": local.squad_slot_id, "weapon": local.current_weapon.weapon_id, "ammo": local.current_weapon.current_ammo, "medkit": local.medkit_charges, "health": local.health_component.current_health}))
			mark("returned2")
	check(await wait_mark("finish", 180), "Host completed protocol")
	mark("done%d" % child)
