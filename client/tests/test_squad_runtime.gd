extends SceneTree
var failed := false

func _init() -> void: call_deferred("run")
func check(value: bool, message: String) -> void:
	if not value:
		failed = true
		push_error(message)
func frames(count: int) -> void:
	for i in range(count): await physics_frame

func run() -> void:
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	var squad := root.get_node("SquadManager")
	net.disconnect_game()
	squad.configure(SquadCatalog.default_profile())
	net.set_mission(SGCNetworkManager.MISSION_GOAULD_INFILTRATION)
	check(net.host_squad_game(0, true) == OK, "Private solo server starts")
	# Planning authority, claims and readiness run before any mission actor exists.
	for peer in range(2, 4):
		net.peers[peer] = {"identity": "planning%d" % peer, "class_id": "oneill_recon", "name": "Planning"}
		check(squad.admit_peer(peer, "planning%d" % peer), "Planning peer admitted")
	check(squad._claim(2, 3) and not squad._claim(3, 3), "Competing claims grant one owner only")
	check(squad._claim(2, 1), "Human can return to a vacant planning slot")
	var forbidden: Dictionary = squad.slot(1)
	forbidden.primary = "staff_weapon"
	forbidden.qualifications = ["jaffa_weapons"]
	var serial: int = squad.revision
	check(not squad._edit(2, 1, forbidden) and squad.revision == serial, "Forged request cannot mutate accepted state or revision")
	check(not squad._edit(2, 2, SquadCatalog.member_slot("vala", 2)), "A guest cannot edit another owner's slot")
	squad.ready_peers[2] = true
	var edit: Dictionary = squad.slot(3)
	edit.gadgets = ["knife", "shield"]
	check(squad._edit(1, 3, edit) and squad.ready_peers.is_empty(), "Accepted planning edit clears all human readiness")
	net.mission_started = true
	check(not squad._claim(1, 3), "Host cannot body-hop into an AI operative after deployment")
	net.mission_started = false
	net.request_start_game()
	check(not net.mission_started, "Host cannot launch before every human is ready")
	for peer in range(2, 4): net.peers.erase(peer)
	squad.configure(SquadCatalog.default_profile())
	squad._on_server_started()
	var mission := (load("res://scenes/mission/GoauldInfiltrationMission.tscn") as PackedScene).instantiate() as ModularMission
	root.add_child(mission)
	while not mission.is_started: await frames(1)
	await frames(2)
	check(mission.players_container.get_child_count() == 4, "Actual mission has exactly four roster pawns")
	var ids := ["oneill", "carter", "jackson", "tealc"]
	for i in range(4):
		var actor := mission.players_container.get_node(str(-i - 1)) as PlayerController3D
		actor.set_physics_process(false)
		check(actor.squad_member_id == ids[i], "Roster identity survives spawning")
		check(actor.current_weapon.weapon_id == squad.slot(i).primary, "Real WeaponBase matches selected primary")
		check(actor.get_multiplayer_authority() > 0, "No fake/negative transport authorities")
		check(actor.controller_peer() == (1 if i == 0 else 0), "One human and three vacancy bots")
		check(actor.has_squad_item("smoke") == ("smoke" in squad.slot(i).gadgets), "Only two selected utilities are issued")
		check(actor.squad_brain != null, "Every pawn supports ownership handover")
	var carter := mission.players_container.get_node("-2") as PlayerController3D
	check(not carter.has_squad_item("staff_weapon"), "Server does not grant alien staff through class or team")
	check(carter.medkit_charges == 2 and carter.c4_charges_remaining == 0, "Field aid is present and unequipped explosives absent")
	var tealc := mission.players_container.get_node("-4") as PlayerController3D
	tealc.health_component.current_health = 77.0
	tealc.current_weapon.current_ammo = 3
	tealc.smoke_grenades_count = 1
	tealc.turret_cooldown = 13.0
	var original := tealc.get_instance_id()
	for peer in range(2, 5):
		net.peers[peer] = {"identity": "fixture%d" % peer, "class_id": "oneill_recon", "name": "Human"}
		check(squad.admit_peer(peer, "fixture%d" % peer), "Human claims AI vacancy")
	check(not squad.admit_peer(5, "overflow"), "Fifth human rejected")
	check(tealc.get_instance_id() == original and tealc.health_component.current_health == 77.0 and tealc.current_weapon.current_ammo == 3 and tealc.smoke_grenades_count == 1 and tealc.turret_cooldown == 13.0, "Joining takes existing pawn without refill")
	check(not squad._edit(2, 2, SquadCatalog.member_slot("vala", 2)), "Guest cannot replace another owner's operative")
	squad.release_peer(4)
	check(tealc.controller_peer() == 0 and tealc.get_instance_id() == original and tealc.current_weapon.current_ammo == 3, "Disconnect returns same actor and inventory to AI")
	net.peers[8] = {"identity": "fixture4", "class_id": "oneill_recon", "name": "Reconnect"}
	check(squad.admit_peer(8, "fixture4") and squad.slot_for_peer(8) == 3, "Reconnect remembers stable slot with new peer ID")
	check(tealc.controller_peer() == 8 and tealc.current_weapon.current_ammo == 3, "Reconnected owner retains consumed ammo")
	var session := MissionSession.new()
	root.add_child(session)
	var state := session.capture_state(tealc)
	check(state.player_identity == "squad:tealc", "Campaign identity belongs to member, not transient controller")
	tealc.current_weapon.current_ammo = 1
	session.apply_state(tealc, state)
	check(tealc.current_weapon.current_ammo == 3 and tealc.health_component.current_health == 77.0, "Transfer restores actual carried weapon/health state")
	session.free()
	mission.queue_free()
	await frames(3)
	net.disconnect_game()
	squad.profile = {}
	if failed: quit(1)
	else:
		print("PASS four production pawns, real loadouts, ownership, restrictions and carried state")
		await preload("res://tests/support/finish.gd").success(self)
