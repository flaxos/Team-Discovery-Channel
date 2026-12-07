extends SceneTree
## Sprint 67 end-to-end verification for Acts IV-V & Operation Goa'uld Dominion:
##   1. operation_goauld_dominion.tres schema, 5 published acts (draft_only == false), CLI flags.
##   2. LobbyUI 7-item public slot invariance + CampaignOptionButton switching cleanly inside 1280x720.
##   3. Full 5-stage campaign progression (1/5 -> 2/5 -> 3/5 -> 4/5 -> 5/5 -> Finale Debrief):
##      - Act I (P3X-208): Stargate return with rescued village informant (`_recover_survivor_to_home`)
##        + quiet relay optional discovery (`opt_dominion_glider_transponder`) -> Stage 2 bonus payoff.
##      - Act II (P3X-403): Room18 scene boot, failure retry stays on Stage 2/5, quiet nav intel carryover.
##      - Act III (P5C-353): Room20/Room17 boot, disk save/resume preserves active 5-stage campaign state.
##      - Act IV (OB-826 Ha'tak v2): Room19 3 interactive DeathGliderProp hulls (C4 on glider_bay_west
##        completes sabotage_glider_bay), Room18 destructible reactor, Pel'tak blast door unlock,
##        First Prime Herak 50% Phase 2 escorts in Room17, Pel'tak helm 180s timer & cyclic hazard lock.
##      - Act V (OB-826 Escape): release bridge_blast_door, shatter Room18 damper coils -> 135s timer +
##        dynamic lock_door on aft_bulkhead_seal & throne_bulkhead_seal, Transport Ring/flank routes preserved,
##        Herak last-stand Phase 2 (3 escorts), Pel'tak failsafe purge, Stargate escape -> 5-stage Finale.

const LOBBY_SCENE: PackedScene = preload("res://scenes/main/Lobby.tscn")
const MAIN_SCENE: PackedScene = preload("res://scenes/main/Main.tscn")
const DOMINION_CAMPAIGN_PATH := "res://resources/campaigns/operation_goauld_dominion.tres"
const TEST_SAVE_PATH := "user://test_sprint67_dominion_save.json"
const TEST_SEED := 67042
const TEST_MODS := ["rapid_response"]

var _failures: int = 0
var net: SGCNetworkManager
var campaign_mgr: SGCCampaignManager
var main: MainGameCoordinator


func _init() -> void:
	call_deferred(&"_run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		OS.delay_msec(2)
		await physics_frame


func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("FAIL test_sprint67_dominion_campaign: " + msg)
		_failures += 1


func _wait_worlds(previous_home_id: int = 0) -> Array:
	var deadline: int = Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < deadline:
		if is_instance_valid(main):
			var home := main.current_gate_room as GateRoom
			var site := main.current_site as ModularMission
			var has_local: bool = home != null and home.players_container.has_node(str(net.local_peer_id))
			if home != null and site != null and home.get_instance_id() != previous_home_id and site.is_started and has_local:
				return [home, site]
		await _frames(1)
	_check(false, "Timed out waiting for two-world campaign stage to boot")
	return []


func _move_player(player: PlayerController3D, pos: Vector3) -> void:
	player.global_position = pos + Vector3(0.0, 0.08, 0.0)
	player.velocity = Vector3.ZERO
	await _frames(3)


func _freeze_standard_jaffa(site: ModularMission) -> void:
	if site == null or site.enemies == null:
		return
	for child: Node in site.enemies.get_children():
		var jaffa := child as JaffaAI
		if jaffa != null and jaffa.combat_role != JaffaAI.ROLE_GOAULD_LORD:
			jaffa.set_physics_process(false)
			jaffa.set_process(false)


func _find_boss(site: ModularMission) -> JaffaAI:
	for child: Node in site.enemies.get_children():
		var jaffa := child as JaffaAI
		if jaffa != null and jaffa.combat_role == JaffaAI.ROLE_GOAULD_LORD:
			return jaffa
	return null


func _find_door(level: LevelAssembly, sec_id: StringName) -> ModularDoor:
	for child: Node in level.get_children():
		var door := child as ModularDoor
		if door != null and door.is_security and door.security_id == sec_id:
			return door
	return null


func _deploy_to_site(home: GateRoom, site: ModularMission) -> PlayerController3D:
	var dialer: SGCDialingConsole = home.dialing_console as SGCDialingConsole
	_check(dialer != null, "Home SGC dialing console missing")
	var player := home.players_container.get_node_or_null("1") as PlayerController3D
	_check(player != null, "Home operative missing")
	await _move_player(player, dialer.global_position + Vector3(0.0, 0.0, 0.9))
	dialer.start_dialing(player)
	await _frames(2)
	for glyph: String in dialer.chevron_sequence.duplicate():
		_check(dialer.input_glyph(glyph), "SGC dial glyph accepted: " + glyph)
	await _frames(3)
	var gate := home.stargate_mesh as StargateRing
	_check(gate != null and (gate.current_state == StargateRing.GateState.ACTIVE or gate.current_state == StargateRing.GateState.KAWOOSH),
		"SGC outgoing wormhole opened")
	await main.session.travel_player(player, home)
	await _frames(4)
	var offworld_p := site.players_container.get_node_or_null("1") as PlayerController3D
	_check(offworld_p != null, "Operative transferred to site world")
	if offworld_p != null:
		var emerge_deadline: int = Time.get_ticks_msec() + 5000
		while offworld_p.is_emerging_from_wormhole and Time.get_ticks_msec() < emerge_deadline:
			await _frames(1)
		await _frames(2)
	return offworld_p


func _dial_home_and_extract(site: ModularMission, home: GateRoom, player: PlayerController3D) -> void:
	await _complete_remaining_non_extract_objectives(site, player)
	var offworld_dhd := site.dialing_console as DHDDialer
	_check(offworld_dhd != null, "Offworld DHD missing")
	await _move_player(player, offworld_dhd.global_position + Vector3(0.0, 0.0, 1.2))
	var extract_wait: int = 0
	while not site.objectives.is_complete() and extract_wait < 20:
		extract_wait += 1
		await _frames(2)
	offworld_dhd.start_dialing(player)
	await _frames(2)
	for glyph: String in offworld_dhd.chevron_sequence.duplicate():
		_check(offworld_dhd.input_glyph(glyph), "Offworld return glyph accepted: " + glyph)
	await _frames(2)
	if offworld_dhd.require_gdo_auth:
		for beat: String in offworld_dhd.gdo_sequence.duplicate():
			_check(offworld_dhd.input_glyph(beat), "GDO IDC digit accepted")
		await _frames(2)
	var site_gate := site.stargate_mesh as StargateRing
	_check(site_gate != null and (site_gate.current_state == StargateRing.GateState.ACTIVE or site_gate.current_state == StargateRing.GateState.KAWOOSH),
		"Offworld return wormhole opened")
	await main.session.travel_player(player, site)
	await _frames(8)
	var returned := home.players_container.get_node_or_null("1") as PlayerController3D
	_check(returned != null, "Operative extracted safely back to SGC")
	if returned != null:
		var ret_deadline: int = Time.get_ticks_msec() + 5000
		while returned.is_emerging_from_wormhole and Time.get_ticks_msec() < ret_deadline:
			await _frames(1)
		await _frames(2)


func _complete_remaining_non_extract_objectives(site: ModularMission, player: PlayerController3D) -> void:
	var guard: int = 0
	while not site.objectives.is_complete() and guard < 10:
		guard += 1
		var obj: MissionObjective = site.objectives.current()
		if obj == null or obj.kind == "extract":
			return
		if obj.kind == "destructible":
			var target := site.objectives.destructible_target(obj.id)
			_check(target != null, "Destructible target exists for variant objective %s" % str(obj.id))
			if target != null and target.health_component != null:
				target.apply_hull_damage(target.health_component.max_health + 25.0, player, "bullet")
				await _frames(4)
		elif obj.kind == "interact":
			await _use_room_interact(site, obj.room, player)
		else:
			await _move_player(player, site.objectives.position_of(obj))
			await _frames(4)


func _use_room_interact(site: ModularMission, room_id: StringName, player: PlayerController3D) -> void:
	var room_node: Node = site.level.get_node_or_null(str(room_id))
	_check(room_node != null, "Room node exists: " + str(room_id))
	var station: MissionInteractable = room_node.find_child("MissionInteract", true, false) as MissionInteractable if room_node != null else null
	_check(station != null, "MissionInteract exists in room: " + str(room_id))
	if station == null:
		return
	var before: int = site.objectives.index
	for _i: int in range(15):
		await _move_player(player, station.global_position + Vector3(0.0, 0.0, 1.0))
		station.interact(player)
		await _frames(3)
		if site.objectives.index > before:
			return
	_check(false, "MissionInteract in %s did not complete active objective" % str(room_id))


func _teardown_session() -> void:
	if is_instance_valid(net):
		net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if is_instance_valid(main):
		main.queue_free()
		main = null
	await _frames(4)
	if is_instance_valid(net):
		net.disconnect_game(true)
	await _frames(3)


func _run() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	campaign_mgr = root.get_node("CampaignManager") as SGCCampaignManager
	_check(net != null and campaign_mgr != null, "Autoloads NetworkManager & CampaignManager present")

	campaign_mgr.reset_campaign()
	campaign_mgr.clear_records()
	_test_campaign_definition_and_cli()
	await _test_lobby_campaign_selection()
	await _test_full_5_stage_dominion_campaign()

	campaign_mgr.reset_campaign()
	campaign_mgr.clear_records()
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	await _frames(4)
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0.0,
		"Zero orphan nodes after Sprint 67 end-to-end campaign suite (got %s)" % str(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)))

	if _failures > 0:
		quit(1)
		return
	print("PASS Sprint 67 Operation Goa'uld Dominion 5-Act campaign, Room19 3-glider Hatak, Escape collapse & SGC carryovers")
	await preload("res://tests/support/finish.gd").success(self)


func _test_campaign_definition_and_cli() -> void:
	var def := load(DOMINION_CAMPAIGN_PATH) as CampaignDefinition
	_check(def != null, "Loaded operation_goauld_dominion.tres")
	if def != null:
		_check(def.campaign_id == "operation_goauld_dominion", "campaign_id matches operation_goauld_dominion")
		_check(def.stages.size() == 5, "Campaign has 5 stages")
		var issues: PackedStringArray = def.validate()
		_check(issues.is_empty(), "operation_goauld_dominion.tres validate clean: " + ", ".join(issues))

	for act_path: String in [
		"res://resources/missions/goauld_dominion_village_raid.tres",
		"res://resources/missions/goauld_dominion_outpost.tres",
		"res://resources/missions/goauld_dominion_pyramid.tres",
		"res://resources/missions/goauld_dominion_hatak.tres",
		"res://resources/missions/goauld_dominion_escape.tres",
	]:
		var mdef := load(act_path) as MissionDefinition
		_check(mdef != null and not mdef.draft_only, "Act mission published (draft_only == false): " + act_path)

	var cli: Dictionary = net.parse_cli_arguments(PackedStringArray(["--mission", SGCNetworkManager.MISSION_DOMINION_CAMPAIGN]))
	_check(str(cli.get("mission", "")) == SGCNetworkManager.MISSION_DOMINION_CAMPAIGN, "--mission campaign_dominion accepted")
	_check(net.selected_campaign_id == "operation_goauld_dominion", "--mission campaign_dominion auto-selects operation_goauld_dominion")

	net.set_campaign_id("operation_hatak_strike")
	var cli_flag: Dictionary = net.parse_cli_arguments(PackedStringArray(["--mission", SGCNetworkManager.MISSION_CAMPAIGN_OPERATION, "--campaign", "operation_goauld_dominion"]))
	_check(str(cli_flag.get("campaign", "")) == "operation_goauld_dominion", "--campaign operation_goauld_dominion CLI flag parsed")
	_check(net.selected_campaign_id == "operation_goauld_dominion", "--campaign sets selected_campaign_id")


func _test_lobby_campaign_selection() -> void:
	net.set_mission(SGCNetworkManager.MISSION_SGC_DEFENSE)
	net.set_campaign_id("operation_hatak_strike")
	var lobby := LOBBY_SCENE.instantiate() as LobbyUI
	root.add_child(lobby)
	await _frames(4)

	_check(lobby.mission_option_button.item_count == 7, "Lobby keeps 7 public mission slots (%d)" % lobby.mission_option_button.item_count)
	_check(lobby.campaign_hbox != null and not lobby.campaign_hbox.visible, "CampaignHBox hidden on non-campaign missions")

	for idx: int in range(lobby.mission_option_button.item_count):
		if str(lobby.mission_option_button.get_item_metadata(idx)) == SGCNetworkManager.MISSION_CAMPAIGN_OPERATION:
			lobby.mission_option_button.select(idx)
			lobby._on_mission_selected(idx)
			break
	await _frames(2)

	_check(lobby.campaign_hbox.visible, "CampaignHBox becomes visible when Campaign Operation selected")
	_check(lobby.campaign_option_button.item_count == 2, "Campaign selector lists both campaigns")
	_check(net.selected_campaign_id == "operation_hatak_strike", "Campaign selector defaults to operation_hatak_strike")

	lobby.select_campaign_by_id("operation_goauld_dominion")
	await _frames(2)
	_check(net.selected_campaign_id == "operation_goauld_dominion", "Lobby select_campaign_by_id switches NetworkManager to operation_goauld_dominion")
	var rect := lobby.campaign_hbox.get_global_rect()
	_check(rect.position.x >= 0.0 and rect.end.x <= 1280.0 and rect.end.y <= 720.0,
		"CampaignHBox fits cleanly inside 1280x720 bounds (%s)" % str(rect))

	lobby.queue_free()
	await _frames(4)


func _test_full_5_stage_dominion_campaign() -> void:
	campaign_mgr.reset_campaign()
	campaign_mgr.clear_records()
	net.player_name = "Maj. Carter"
	net.selected_class_id = SGCNetworkManager.CLASS_CARTER_TECH
	_check(net.set_mission(SGCNetworkManager.MISSION_CAMPAIGN_OPERATION), "Set mission campaign_operation")
	_check(net.set_campaign_id("operation_goauld_dominion"), "Set campaign operation_goauld_dominion")
	_check(net.set_mission_difficulty(SGCNetworkManager.DIFFICULTY_HARD), "Set hard difficulty")
	_check(net.set_run_variation(TEST_SEED, TEST_MODS), "Set Dominion seed & modifier")
	campaign_mgr.start_campaign(campaign_mgr.resolve_campaign_definition("operation_goauld_dominion"), SGCNetworkManager.DIFFICULTY_HARD, TEST_SEED, TEST_MODS)
	_check(net.host_game(0) == OK, "Host ENet loopback cleanly")

	main = MAIN_SCENE.instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	net.request_start_game()

	# =========================================================================
	# STAGE 1/5 — Act I: P3X-208 Village Raid + Survivor Stargate Extraction
	# =========================================================================
	var w0 := await _wait_worlds()
	var home0: GateRoom = w0[0] as GateRoom
	var site0: ModularMission = w0[1] as ModularMission
	_check(site0.scene_file_path == "res://scenes/mission/GoauldDominionVillageRaidMission.tscn",
		"Stage 1/5 loads GoauldDominionVillageRaidMission, got %s" % site0.scene_file_path)
	var term0 := home0.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	_check(term0 != null and "STAGE 1" in term0.screen_label.text and "DOMINION" in term0.screen_label.text,
		"SGC terminal displays Stage 1 of Operation Goa'uld Dominion")

	var p0 := await _deploy_to_site(home0, site0)
	_freeze_standard_jaffa(site0)
	if p0.health_component != null:
		p0.health_component.current_health = 100.0

	var survivors: Array[Node] = MissionWorld.in_group(site0, &"mission_survivor")
	_check(not survivors.is_empty(), "Act I spawned MissionSurvivor")
	var survivor: Node = survivors[0] if not survivors.is_empty() else null
	if survivor is Node3D:
		await _move_player(p0, (survivor as Node3D).global_position + Vector3(1.2, 0.0, 0.0))
		if survivor.has_method(&"interact"):
			survivor.call(&"interact", p0)
		await _frames(3)
	_check(site0.objectives.index >= 1, "Stage 1 Obj 0 survivor rescued")

	var jammer := site0.objectives.destructible_target(&"destroy_jammer")
	_check(jammer != null, "Stage 1 destroy_jammer target present")
	if jammer != null:
		jammer.apply_hull_damage(jammer.health_component.max_health + 20.0, p0, "bullet")
		await _frames(4)
	_check(site0.events.fired.has("act1_stealth_relay_beat"), "Stage 1 quiet jammer fired act1_stealth_relay_beat")
	_check(campaign_mgr.has_discovered_fact("opt_dominion_glider_transponder"),
		"Stage 1 recorded opt_dominion_glider_transponder optional discovery")

	var glider_ai := site0.air_support.get_child(0) as DeathGliderAI if site0.air_support != null and site0.air_support.get_child_count() > 0 else null
	_check(glider_ai != null, "Stage 1 spawned DeathGliderAI")
	if glider_ai != null:
		glider_ai.crash_duration_s = 0.25
		glider_ai.health_component.take_damage(glider_ai.health_component.max_health + 50.0, p0, "50cal_heavy")
		var glider_deadline: int = Time.get_ticks_msec() + 4000
		while glider_ai.current_state != DeathGliderAI.State.DESTROYED and Time.get_ticks_msec() < glider_deadline:
			await _frames(1)
		var xpdr := glider_ai.dropped_transponder as GliderTransponder
		_check(xpdr != null and is_instance_valid(xpdr), "Stage 1 downed DeathGlider dropped transponder")
		if xpdr != null:
			await _move_player(p0, xpdr.global_position + Vector3(1.0, 0.0, 0.0))
			xpdr.interact(p0)
			await _frames(2)

	await _use_room_interact(site0, &"outpost_command", p0)
	_check(site0.objectives.current() != null and site0.objectives.current().id == &"extract_gate", "Stage 1 reached extract_gate")

	p0.c4_charges_remaining = 1
	p0.smoke_grenades_count = 0
	p0.medkit_charges = 0
	p0.health_component.current_health = 80.0
	if survivor is Node3D:
		(survivor as Node3D).global_position = site0.dialing_console.global_position + Vector3(-1.2, 0.05, 0.0)
	await _dial_home_and_extract(site0, home0, p0)

	_check(main.session.result == 1, "Stage 1 ended in VICTORY with survivor returned via stargate_dhd (result=%d)" % main.session.result)
	_check(main.session.survivor_returned_home, "MissionSession.survivor_returned_home set true on stargate_dhd return")
	_check(home0.hud != null and home0.hud.return_btn.text == "PROCEED TO NEXT STAGE (STAGE 2/5)",
		"Stage 1 debrief prompts Stage 2/5 (%s)" % (home0.hud.return_btn.text if home0.hud != null else ""))

	# =========================================================================
	# STAGE 2/5 — Act II: P3X-403 Bastion (Payoffs + Retry Isolation)
	# =========================================================================
	var old_home_id: int = home0.get_instance_id()
	home0.hud._on_return_pressed()
	var w1 := await _wait_worlds(old_home_id)
	var home1: GateRoom = w1[0] as GateRoom
	var site1: ModularMission = w1[1] as ModularMission
	_check(campaign_mgr.current_stage_index == 1, "Advanced to Stage 2/5 (idx 1)")
	_check(site1.scene_file_path == "res://scenes/mission/GoauldDominionOutpostMission.tscn",
		"Stage 2/5 loads GoauldDominionOutpostMission, got %s" % site1.scene_file_path)
	_check(site1.level.layout.instance(&"power_generator").module.id == &"room18", "Act II power_generator uses room18")

	var p1_home := home1.players_container.get_node_or_null("1") as PlayerController3D
	_check(p1_home != null, "Stage 2 home operative spawned")
	if p1_home != null:
		_check(p1_home.c4_charges_remaining == 1, "Stage 2 preserved Stage 1 remaining C4 (1)")
		_check(int(round(p1_home.health_component.current_health)) == 80, "Stage 2 preserved Stage 1 HP (80)")
		_check(p1_home.smoke_grenades_count >= 1 and p1_home.medkit_charges >= 1,
			"Stage 1 optional intel opt_dominion_glider_transponder granted +1 Smoke & Medkit")

	var term1 := home1.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	_check(term1 != null and "STAGE 2" in term1.screen_label.text and "OPTIONAL PAYOFF:" in term1.screen_label.text,
		"Stage 2 SGC terminal displays Stage 2 optional payoff")

	# Retry isolation: defeat keeps current_stage_index == 1
	main.session.finish(false)
	await _frames(4)
	_check(int(campaign_mgr.stage_retries.get("1", 0)) == 1, "Failed Stage 2 attempt logged stage_retries['1'] == 1")
	old_home_id = home1.get_instance_id()
	_check(net.request_restart_game(), "Restart Stage 2 retry requested")
	var w1r := await _wait_worlds(old_home_id)
	var home1r: GateRoom = w1r[0] as GateRoom
	var site1r: ModularMission = w1r[1] as ModularMission
	_check(campaign_mgr.current_stage_index == 1 and site1r.scene_file_path == "res://scenes/mission/GoauldDominionOutpostMission.tscn",
		"Stage 2 retry stays cleanly on GoauldDominionOutpostMission")

	var p2_off := await _deploy_to_site(home1r, site1r)
	_freeze_standard_jaffa(site1r)
	p2_off.health_component.max_health = 100000.0
	p2_off.health_component.current_health = 100000.0
	for pylon_id: StringName in [&"disable_power", &"destroy_cooling_manifold"]:
		var pylon := site1r.objectives.destructible_target(pylon_id)
		if pylon != null:
			pylon.apply_hull_damage(pylon.health_component.max_health + 10.0, p2_off, "bullet")
			await _frames(3)
	await _use_room_interact(site1r, &"comms_array", p2_off)
	_check(site1r.events.fired.has("stealth_nav_radio"), "Stage 2 fired stealth_nav_radio")
	_check(campaign_mgr.has_discovered_fact("opt_dominion_outpost_keys"), "Stage 2 recorded opt_dominion_outpost_keys")
	main.session.finish(true)
	await _frames(4)
	_check(home1r.hud.return_btn.text == "PROCEED TO NEXT STAGE (STAGE 3/5)", "Stage 2 victory offers Stage 3/5")

	# =========================================================================
	# STAGE 3/5 — Act III: P5C-353 Pyramid + Disk Save/Reload Verification
	# =========================================================================
	old_home_id = home1r.get_instance_id()
	home1r.hud._on_return_pressed()
	var w2 := await _wait_worlds(old_home_id)
	var home2: GateRoom = w2[0] as GateRoom
	var site2: ModularMission = w2[1] as ModularMission
	_check(campaign_mgr.current_stage_index == 2, "Advanced to Stage 3/5 (idx 2)")
	_check(site2.scene_file_path == "res://scenes/mission/GoauldDominionPyramidMission.tscn",
		"Stage 3/5 loads GoauldDominionPyramidMission, got %s" % site2.scene_file_path)
	_check(site2.level.layout.instance(&"gate").module.id == &"room20", "Act III gate uses room20")
	_check(site2.level.layout.instance(&"throne_room").module.id == &"room17", "Act III throne_room uses room17")

	_check(campaign_mgr.save_to_disk(TEST_SAVE_PATH), "Saved Stage 3/5 Dominion run to disk")
	var mgr_reload := SGCCampaignManager.new()
	mgr_reload.name = "DominionSaveReloadCheck"
	root.add_child(mgr_reload)
	_check(mgr_reload.load_from_disk(TEST_SAVE_PATH), "Reloaded 5-stage Dominion run from disk")
	_check(mgr_reload.active_campaign != null and mgr_reload.active_campaign.campaign_id == "operation_goauld_dominion",
		"Reloaded run preserves campaign_id == operation_goauld_dominion")
	_check(mgr_reload.current_stage_index == 2 and mgr_reload.get_current_mission_id() == SGCNetworkManager.MISSION_TRAVEL_DOMINION_PYRAMID,
		"Reloaded run preserves Stage 3 index & mission_id")
	_check(mgr_reload.has_discovered_fact("opt_dominion_glider_transponder") and mgr_reload.has_discovered_fact("opt_dominion_outpost_keys"),
		"Reloaded run preserves discovered facts")
	mgr_reload.queue_free()
	mgr_reload = null

	main.session.finish(true)
	await _frames(4)
	_check(home2.hud.return_btn.text == "PROCEED TO NEXT STAGE (STAGE 4/5)", "Stage 3 victory offers Stage 4/5")

	# =========================================================================
	# STAGE 4/5 — Act IV: Ha'tak Flagship OB-826 (Room19 3x Gliders, Reactor, Herak Phase 2, Pel'tak)
	# =========================================================================
	old_home_id = home2.get_instance_id()
	home2.hud._on_return_pressed()
	var w3 := await _wait_worlds(old_home_id)
	var home3: GateRoom = w3[0] as GateRoom
	var site3: ModularMission = w3[1] as ModularMission
	_check(campaign_mgr.current_stage_index == 3, "Advanced to Stage 4/5 (idx 3)")
	_check(site3.scene_file_path == "res://scenes/mission/GoauldDominionHatakMission.tscn",
		"Stage 4/5 loads GoauldDominionHatakMission, got %s" % site3.scene_file_path)
	_check(site3.level.layout.instance(&"glider_bay").module.id == &"room19", "Act IV glider_bay uses room19")
	_check(site3.level.layout.instance(&"reactor_core").module.id == &"room18", "Act IV reactor_core uses room18")
	_check(site3.level.layout.instance(&"flagship_throne").module.id == &"room17", "Act IV flagship_throne uses room17")

	var p3 := await _deploy_to_site(home3, site3)
	_freeze_standard_jaffa(site3)
	p3.health_component.max_health = 100000.0
	p3.health_component.current_health = 100000.0

	# Verify 3 interactive DeathGliderProp hulls in Room19GliderBay & plant C4 on glider_bay_west
	var glider_center := site3.level.get_node_or_null("glider_bay/Attachments/Interactions/cargo/vehicle_clearance") as DeathGliderProp
	var glider_west := site3.level.get_node_or_null("glider_bay/Attachments/Interactions/glider_bay_0/glider_bay_west") as DeathGliderProp
	var glider_east := site3.level.get_node_or_null("glider_bay/Attachments/Interactions/glider_bay_1/glider_bay_east") as DeathGliderProp
	_check(glider_center != null and glider_west != null and glider_east != null,
		"Room19GliderBay mounted all 3 DeathGliderProp hulls (cargo, glider_bay_0, glider_bay_1)")
	if glider_west != null:
		var c4_mount: Node3D = glider_west.get_socket(&"C4Mount")
		_check(c4_mount != null and c4_mount.has_method(&"interact"), "glider_bay_west exposes interactive C4Mount socket")
		if c4_mount != null and c4_mount.has_method(&"interact"):
			await _move_player(p3, c4_mount.global_position + Vector3(0.0, 0.0, 1.0))
			c4_mount.call(&"interact", p3)
			await _frames(2)
		_check(glider_west.sabotage_state == DeathGliderProp.SabotageState.ARMED,
			"glider_bay_west arms on C4Mount interact")
		var fuse_deadline: int = Time.get_ticks_msec() + 6000
		while glider_west.sabotage_state != DeathGliderProp.SabotageState.SCUTTLED and Time.get_ticks_msec() < fuse_deadline:
			await _frames(2)
		_check(glider_west.sabotage_state == DeathGliderProp.SabotageState.SCUTTLED,
			"glider_bay_west transitioned to SCUTTLED on C4 sabotage")
	_check(site3.objectives.index >= 1, "Sabotaging glider_bay_west completed Act IV Obj 0 (sabotage_glider_bay)")
	_check(site3.events.fired.has("sabotage_glider_bay"), "Act IV fired sabotage_glider_bay radio beat")

	# Destructible Starboard Reactor Shaft (Room18) + quiet beat
	var reactor4 := site3.objectives.destructible_target(&"overload_scale_reactor")
	_check(reactor4 != null, "Act IV overload_scale_reactor destructible target present")
	if reactor4 != null:
		reactor4.apply_hull_damage(170.0, p3, "bullet")
		await _frames(8)
		_check(site3.events.fired.has("reactor_half_radio"), "Act IV 50%% reactor beat fired")
		reactor4.apply_hull_damage(200.0, p3, "c4_explosion")
		await _frames(4)
		_check(reactor4.is_destroyed, "Act IV overload_scale_reactor destroyed")
		_check(site3.events.fired.has("stealth_reactor_beat"), "Act IV quiet reactor fired stealth_reactor_beat")
		_check(campaign_mgr.has_discovered_fact("opt_dominion_hatak_flank"),
			"Act IV recorded opt_dominion_hatak_flank optional discovery")

	# Release bridge_blast_door via upper_security
	var blast4 := _find_door(site3.level, &"bridge_blast_door")
	_check(blast4 != null and blast4.locked, "Act IV bridge_blast_door starts locked")
	await _use_room_interact(site3, &"upper_security", p3)
	_check(site3.events.fired.has("unlock_peltak_blast_door"), "Act IV unlock_peltak_blast_door fired")
	_check(blast4 != null and not blast4.locked, "Act IV bridge_blast_door unlocked")

	# First Prime Herak 50% Phase 2 in Room17ThroneHall
	var herak4 := _find_boss(site3)
	_check(herak4 != null, "Act IV First Prime Herak spawned")
	if herak4 != null:
		var shield4 := herak4.get_node_or_null("PersonalShield") as GoauldPersonalShield
		if shield4 != null:
			shield4._trigger_overload(p3, "c4_explosion")
		var before_en4: int = site3.enemies.get_child_count()
		herak4.health_component.take_damage(herak4.health_component.max_health * 0.6, p3, "plasma")
		await _frames(10)
		_check(site3.events.fired.has("herak_phase_two"), "Act IV Herak 50%% hull triggered herak_phase_two")
		_check(site3.enemies.get_child_count() == before_en4 + 2, "Act IV Herak Phase 2 spawned 2 Horus escorts in Room17")

	# Pel'tak helm -> 180s hyperdrive timer & cyclic blast door toggle
	await _use_room_interact(site3, &"peltak_bridge", p3)
	_check(site3.events.fired.has("start_hatak_collapse"), "Act IV started 180s hyperdrive collapse timer")
	_check(site3.events.fired.has("peltak_destabilize_beat"), "Act IV played peltak_destabilize_beat")
	_check(site3.events.fired.has("hazard_bridge_seal_cycle"), "Act IV activated cyclic hazard_bridge_seal_cycle")
	_check(blast4 != null and blast4.locked, "Act IV cyclic hazard latched bridge_blast_door")

	await _dial_home_and_extract(site3, home3, p3)
	_check(main.session.result == 1, "Stage 4 ended in VICTORY")
	_check(home3.hud.return_btn.text == "PROCEED TO NEXT STAGE (STAGE 5/5)", "Stage 4 debrief offers Stage 5/5")

	# =========================================================================
	# STAGE 5/5 — Act V: Hyperdrive Collapse Escape & Finale Campaign Debrief
	# =========================================================================
	old_home_id = home3.get_instance_id()
	home3.hud._on_return_pressed()
	var w4 := await _wait_worlds(old_home_id)
	var home4: GateRoom = w4[0] as GateRoom
	var site4: ModularMission = w4[1] as ModularMission
	_check(campaign_mgr.current_stage_index == 4, "Advanced to Stage 5/5 (idx 4)")
	_check(site4.scene_file_path == "res://scenes/mission/GoauldDominionEscapeMission.tscn",
		"Stage 5/5 loads GoauldDominionEscapeMission, got %s" % site4.scene_file_path)

	var p4_home := home4.players_container.get_node_or_null("1") as PlayerController3D
	_check(p4_home != null and p4_home.smoke_grenades_count >= 1 and p4_home.medkit_charges >= 1,
		"Stage 4 optional discovery opt_dominion_hatak_flank granted +1 Smoke & Medkit at SGC")

	var p4 := await _deploy_to_site(home4, site4)
	_freeze_standard_jaffa(site4)
	p4.health_component.max_health = 100000.0
	p4.health_component.current_health = 100000.0

	var bridge5 := _find_door(site4.level, &"bridge_blast_door")
	var aft5 := _find_door(site4.level, &"aft_bulkhead_seal")
	var throne5 := _find_door(site4.level, &"throne_bulkhead_seal")
	_check(bridge5 != null and bridge5.locked, "Act V bridge_blast_door starts locked")
	_check(aft5 != null and not aft5.locked, "Act V aft_bulkhead_seal starts open")
	_check(throne5 != null and not throne5.locked, "Act V throne_bulkhead_seal starts open")

	# Obj 0: Release Upper Security Pel'tak seal
	await _use_room_interact(site4, &"upper_security", p4)
	_check(site4.events.fired.has("unlock_collapse_bridge_door"), "Act V bridge_blast_door released")
	_check(bridge5 != null and not bridge5.locked, "Act V bridge_blast_door unlocked cleanly")

	# Obj 1: Shatter Reactor Shaft Damper Coils -> 135s collapse timer + BOTH lock_door bulkhead slams!
	var coils5 := site4.objectives.destructible_target(&"shatter_damper_coils")
	_check(coils5 != null, "Act V shatter_damper_coils destructible target present")
	if coils5 != null:
		coils5.apply_hull_damage(140.0, p4, "bullet")
		await _frames(8)
		_check(site4.events.fired.has("escape_damper_half_radio"), "Act V 50%% damper radio fired")
		coils5.apply_hull_damage(200.0, p4, "c4_explosion")
		await _frames(4)
		_check(coils5.is_destroyed, "Act V shatter_damper_coils destroyed")

	_check(site4.events.fired.has("escape_collapse_timer"), "Act V started 135s collapse countdown")
	_check(site4.events.fired.has("lock_aft_bulkhead"), "Act V fired lock_aft_bulkhead")
	_check(site4.events.fired.has("lock_throne_bulkhead"), "Act V fired lock_throne_bulkhead")
	_check(aft5 != null and aft5.locked, "Act V aft_bulkhead_seal slammed locked via lock_door")
	_check(throne5 != null and throne5.locked, "Act V throne_bulkhead_seal slammed locked via lock_door")

	# Confirm alternate Transport Ring + wing bypass routes remain intact
	var r_up := site4.level.layout.instance(&"ring_upper")
	var r_lo := site4.level.layout.instance(&"ring_lower")
	_check(r_up != null and r_lo != null and not r_up.transport_endpoints.is_empty(),
		"Act V upper<->lower Transport Rings remain intact during bulkhead lockdown")

	# First Prime Herak last-stand Phase 2 spawns 3 Horus escorts in Room17
	var herak5 := _find_boss(site4)
	_check(herak5 != null, "Act V First Prime Herak spawned")
	if herak5 != null:
		var shield5 := herak5.get_node_or_null("PersonalShield") as GoauldPersonalShield
		if shield5 != null:
			shield5._trigger_overload(p4, "c4_explosion")
		var before_en5: int = site4.enemies.get_child_count()
		herak5.health_component.take_damage(herak5.health_component.max_health * 0.6, p4, "plasma")
		await _frames(10)
		_check(site4.events.fired.has("herak_last_stand_phase"), "Act V Herak last-stand 50%% hull triggered spawn_boss_phase")
		_check(site4.enemies.get_child_count() == before_en5 + 3, "Act V Herak last-stand spawned 3 Horus escorts")

	# Obj 2: Purge Pel'tak hyperdrive failsafe -> cyclic bridge hazard + escape beat
	await _use_room_interact(site4, &"peltak_bridge", p4)
	_check(site4.events.fired.has("hazard_bridge_collapse_cycle"), "Act V cyclic bridge_blast_door hazard active")
	_check(site4.events.fired.has("escape_run_beat"), "Act V escape_run_beat fired")
	_check(site4.objectives.current() != null and site4.objectives.current().id == &"extract_gate", "Act V reached final extract_gate")

	# Final Stargate escape back to Earth
	await _dial_home_and_extract(site4, home4, p4)
	_check(main.session.result == 1, "Act V Finale ended in VICTORY")
	_check(campaign_mgr.campaign_completed, "CampaignManager marked operation_goauld_dominion COMPLETE")
	_check(home4.hud.return_btn.text == "FINALIZE CAMPAIGN",
		"Finale debrief button says FINALIZE CAMPAIGN (%s)" % home4.hud.return_btn.text)
	var ep: Dictionary = main.session.last_debrief.get("episode_debrief", {}) as Dictionary
	_check((ep.get("stage_discoveries", []) as Array).size() == 5,
		"Episode debrief recorded all 5 stage discoveries (got %d)" % (ep.get("stage_discoveries", []) as Array).size())
	_check(str(main.session.last_debrief.get("title", "")) == "CAMPAIGN VICTORY — OPERATION COMPLETE",
		"Finale debrief title matches (%s)" % str(main.session.last_debrief.get("title", "")))

	await _teardown_session()
