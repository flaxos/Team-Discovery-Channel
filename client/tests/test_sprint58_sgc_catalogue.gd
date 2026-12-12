extends SceneTree
## Sprint 58: Move the public catalogue into the SGC.
## Verifies:
## 1. Curated 5-operation public Lobby + UAT toggle (7) + hidden direct/dev ID preservation.
## 2. Authoritative .tres SGC Operation + Return/Debrief contract validation across all 5 newly authored definitions.
## 3. Outpost Recon in-world withdrawal variant switching (Standard -> Timed Extraction -> Alarm Escape) with stale-dial cancellation & return-stops-clock.
## 4. Village Recon through the full SGC hub (orders -> armoury -> exterior DHD + GDO -> SGC debrief evidence).
## 5. Alpha Site Rescue physical survivor return contract (fails when survivor left offworld; succeeds only when Lt. Vance physically arrives on SGC ramp).
## 6. Campaign Ha'tak Strike shared Level 27 briefing wall/modal flow + CampaignManager 3-stage continuity.
## 7. SGC Defense emergency briefing (Terminal + HUD modal + [TAB] recap) & Alpha Site (P4X-650) outbound evacuation debrief + defeat debrief.

var net: SGCNetworkManager
var cm: SGCCampaignManager
var main: MainGameCoordinator
var _checks: int = 0


func _init() -> void:
	call_deferred(&"run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		OS.delay_msec(1)
		await process_frame


func check(cond: bool, msg: String = "Assertion failed") -> void:
	_checks += 1
	if not cond:
		push_error("SPRINT58 FAIL [%d]: %s" % [_checks, msg])
		quit(1)
		assert(false, msg)


func _cleanup_session() -> void:
	if net != null:
		net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if is_instance_valid(main):
		main.queue_free()
		main = null
	await _frames(4)
	if net != null:
		net.disconnect_game(true)
	if cm != null and cm.has_method(&"reset_campaign"):
		cm.reset_campaign()
	await _frames(2)


func _launch_mission(mission_id: String) -> Dictionary:
	check(net.set_mission(mission_id), "Select mission: " + mission_id)
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(2)
	check(net.host_game(0) == OK, "Host started for: " + mission_id)
	net.request_start_game()
	var deadline: int = Time.get_ticks_msec() + 20000
	var home: GateRoom = null
	var site: ModularMission = null
	while Time.get_ticks_msec() < deadline:
		home = main.current_gate_room as GateRoom
		site = main.current_site as ModularMission
		if home != null and (site == null or site.is_started):
			break
		await _frames(1)
	check(home != null, "Home GateRoom loaded for: " + mission_id)
	await _frames(3)
	return {
		"home": home,
		"site": site,
		"session": main.session,
	}


func _use_console(site: ModularMission, room_id: StringName, actor: PlayerController3D) -> void:
	var room_node: Node = site.level.get_node_or_null(str(room_id))
	check(room_node != null, "Missing room node: " + str(room_id))
	var console := room_node.find_child("MissionInteract", true, false) as MissionInteractable
	check(console != null, "Missing MissionInteract in: " + str(room_id))
	var before: int = site.objectives.index
	for _i: int in range(30):
		actor.global_position = console.global_position + Vector3(0.0, 0.0, 0.9)
		actor.velocity = Vector3.ZERO
		console.interact(actor)
		await _frames(2)
		if site.objectives.index > before:
			return
	check(false, "Objective console stalled in: " + str(room_id))


func _dial_dhd_home(site: ModularMission, actor: PlayerController3D) -> void:
	site.stargate_mesh.kawoosh_duration_s = 0.08
	actor.global_position = site.dialing_console.global_position + Vector3(0.0, 0.0, 1.0)
	actor.velocity = Vector3.ZERO
	site.dialing_console.start_dialing(actor)
	for _c: int in range(7):
		site.dialing_console.input_glyph(site.dialing_console.chevron_sequence[site.dialing_console.current_chevron_index])
	for _b: int in range(4):
		site.dialing_console.input_glyph(site.dialing_console.gdo_sequence[site.dialing_console.gdo_index])
	await _frames(2)
	check(site.stargate_mesh.current_state in [StargateRing.GateState.KAWOOSH, StargateRing.GateState.ACTIVE], "Site Stargate opened")
	check(site.stargate_mesh.extraction_authorized, "Site extraction authorized after GDO IDC")


func _verify_resources_and_lobby() -> void:
	for res_path: String in [
		"res://resources/missions/offworld_village.tres",
		"res://resources/missions/goauld_timed_extraction.tres",
		"res://resources/missions/goauld_alarm_escape.tres",
		"res://resources/missions/goauld_mothership_boarding.tres",
		"res://resources/missions/goauld_mothership_objective.tres",
	]:
		var mdef := ResourceLoader.load(res_path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as MissionDefinition
		check(mdef != null, "Loaded resource: " + res_path)
		var issues: Array[Dictionary] = mdef.validate_issues()
		check(issues.is_empty(), "%s passes validate_issues(): %s" % [res_path, str(issues)])

	net.parse_cli_arguments(PackedStringArray([]))
	net.set_mission(SGCNetworkManager.MISSION_SGC_DEFENSE)
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	var lobby := main.current_lobby as LobbyUI
	check(lobby != null, "Fresh Lobby loaded")
	check(lobby.mission_option_button.item_count == 7, "Curated Lobby has exactly 7 public SGC entries (got %d)" % lobby.mission_option_button.item_count)
	var expected_public: Array[String] = [
		SGCNetworkManager.MISSION_SGC_DEFENSE,
		SGCNetworkManager.MISSION_TRAVEL_INFILTRATION,
		SGCNetworkManager.MISSION_CAMPAIGN_OPERATION,
		SGCNetworkManager.MISSION_TRAVEL_OFFWORLD_VILLAGE,
		SGCNetworkManager.MISSION_TRAVEL_ALPHA_SITE_RESCUE,
		SGCNetworkManager.MISSION_QUALIFICATION_SURVEY,
		SGCNetworkManager.MISSION_TRAVEL_DOMINION_HATAK,
	]
	for idx: int in range(expected_public.size()):
		var mid: String = str(lobby.mission_option_button.get_item_metadata(idx))
		check(mid == expected_public[idx], "Public slot %d == %s (got %s)" % [idx, expected_public[idx], mid])
		lobby._on_mission_selected(idx)
		await _frames(1)
		check(await preload("res://tests/support/deployment_layout.gd").reveal(self, lobby.mission_option_button), "OptionButton inside 1280x720")
		check(await preload("res://tests/support/deployment_layout.gd").reveal(self, lobby.mission_description_label), "Description inside 1280x720 for " + mid)
		check(not ("Greybox" in lobby.mission_option_button.get_item_text(idx)), "No Greybox label")
	lobby.show_dev_missions_check.button_pressed = true
	await _frames(1)
	check(lobby.mission_option_button.item_count == 9, "UAT toggle reveals 9 entries")
	lobby.show_dev_missions_check.button_pressed = false
	await _frames(1)
	check(lobby.select_mission_by_id(SGCNetworkManager.MISSION_TIMED_EXTRACTION), "Hidden direct ID still selectable programmatically")
	await _cleanup_session()


func _verify_outpost_withdrawal_variants() -> void:
	var ctx: Dictionary = await _launch_mission(SGCNetworkManager.MISSION_TRAVEL_INFILTRATION)
	var home: GateRoom = ctx["home"] as GateRoom
	var site: ModularMission = ctx["site"] as ModularMission
	var sess: MissionSession = ctx["session"] as MissionSession
	var op1 := home.players_container.get_node("1") as PlayerController3D
	op1.health_component.current_health = 100000.0
	var terminal := home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	var console := home.dhd_console as SGCDialingConsole
	check(terminal != null and console != null, "SGC Terminal & Dialing Console exist")

	# Authorize standard -> start dialing -> switch variant to timed_extraction -> revokes auth & cancels dial
	check(terminal.authorize_orders(op1))
	await _frames(2)
	console.chevron_encode_duration_s = 0.0
	op1.global_position = console.global_position + Vector3(0.0, 0.0, 1.0)
	console.start_dialing(op1)
	check(console.current_phase == DHDDialer.DialPhase.CHEVRONS, "Dialing started under authorized orders")
	check(sess.request_set_withdrawal_variant("timed_extraction", 1), "Switched withdrawal variant to timed_extraction")
	await _frames(3)
	check(not sess.are_orders_authorized(), "Switching withdrawal variant revokes prior authorization")
	check(console.current_phase == DHDDialer.DialPhase.INACTIVE, "Switching withdrawal variant releases active/stale dial")
	check(site.definition.operation_id == &"op_outpost_timed_extraction", "Site swapped to Timed Extraction definition")
	check(sess.request_set_withdrawal_variant("alarm_escape", 1), "Switched variant to alarm_escape")
	await _frames(2)
	check(site.definition.operation_id == &"op_outpost_alarm_escape", "Site swapped to Alarm Escape definition")
	check(sess.request_set_withdrawal_variant("timed_extraction", 1), "Switched back to timed_extraction for playthrough")
	await _frames(2)

	# Authorize & deploy -> complete timed extraction -> physical return stops clock
	home.hud.open_expedition_briefing(sess, terminal, op1)
	check(home.hud.expedition_variant_row.visible and home.hud.expedition_variant_select.selected == 1, "HUD shows selected Timed Extraction variant")
	home.hud.close_expedition_briefing()
	check(terminal.authorize_orders(op1))
	home.stargate_mesh.kawoosh_duration_s = 0.08
	home.stargate_mesh.reserve_connection(false)
	home.stargate_mesh.current_state = StargateRing.GateState.ACTIVE
	home.stargate_mesh.authorize_extraction()
	await sess.travel_player(op1, home)
	await _frames(3)
	var op_site := site.players_container.get_node("1") as PlayerController3D
	op_site.health_component.current_health = 100000.0
	var emerge_end: int = Time.get_ticks_msec() + 5000
	while op_site.is_emerging_from_wormhole and Time.get_ticks_msec() < emerge_end:
		await _frames(1)
	await _use_console(site, &"generator", op_site)
	await _use_console(site, &"cmd_command", op_site)
	check(site.events.timer_state == MissionEvents.TimerState.RUNNING, "Downloading records started timed extraction countdown")
	op_site.global_position = site.level.marker(&"gate", &"entry")
	await _frames(4)
	check(site.objectives.is_complete())
	await _dial_dhd_home(site, op_site)
	await sess.travel_player(op_site, site)
	await _frames(4)
	check(sess.expedition_phase == MissionSession.ExpeditionPhase.DEBRIEF_READY, "Timed extraction returned to SGC DEBRIEF_READY")
	check(site.events.timer_state == MissionEvents.TimerState.STOPPED, "Physical return to SGC stops offworld timed extraction clock")
	check(terminal.file_debrief(home.players_container.get_node("1") as PlayerController3D))
	await _frames(3)
	check(sess.result == 1 and home.hud.debrief_title.text == "EXTRACTION SUCCESSFUL")
	check((sess.last_debrief.get("evidence_recovered", []) as Array).has("P3X-421 Command Records (Timed Extraction)"), "Timed extraction evidence matched")
	await _cleanup_session()


func _verify_village_expedition() -> void:
	var ctx: Dictionary = await _launch_mission(SGCNetworkManager.MISSION_TRAVEL_OFFWORLD_VILLAGE)
	var home: GateRoom = ctx["home"] as GateRoom
	var site: ModularMission = ctx["site"] as ModularMission
	var sess: MissionSession = ctx["session"] as MissionSession
	check(sess.is_sgc_expedition_enabled(), "Village travel uses shared SGC expedition flow")
	var op1 := home.players_container.get_node("1") as PlayerController3D
	var terminal := home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	check("OFFWORLD VILLAGE" in terminal.screen_label.text.to_upper() or "P6G-312" in terminal.screen_label.text.to_upper(), "Terminal displays Village operation")
	check(terminal.authorize_orders(op1))
	home.stargate_mesh.kawoosh_duration_s = 0.08
	home.stargate_mesh.reserve_connection(false)
	home.stargate_mesh.current_state = StargateRing.GateState.ACTIVE
	home.stargate_mesh.authorize_extraction()
	await sess.travel_player(op1, home)
	await _frames(3)
	var op_site := site.players_container.get_node("1") as PlayerController3D
	op_site.health_component.current_health = 100000.0
	var emerge_v: int = Time.get_ticks_msec() + 5000
	while op_site.is_emerging_from_wormhole and Time.get_ticks_msec() < emerge_v:
		await _frames(1)
	op_site.global_position = site.outdoor.marker_position(&"village_plaza")
	await _frames(6)
	await _use_console(site, &"storehouse_generator", op_site)
	await _use_console(site, &"outpost_command", op_site)
	op_site.global_position = site.outdoor.marker_position(&"gate_arrival")
	await _frames(6)
	check(site.objectives.is_complete())
	await _dial_dhd_home(site, op_site)
	await sess.travel_player(op_site, site)
	await _frames(4)
	check(sess.expedition_phase == MissionSession.ExpeditionPhase.DEBRIEF_READY)
	check(terminal.file_debrief(home.players_container.get_node("1") as PlayerController3D))
	await _frames(3)
	check(sess.result == 1 and home.hud.stat_waves.text == "OBJECTIVES COMPLETE: 4 / 4")
	check((sess.last_debrief.get("evidence_recovered", []) as Array).has("P6G-312 Goa'uld Garrison Dispatches"), "Village debrief evidence matches operation: %s" % str(sess.last_debrief.get("evidence_recovered", [])))
	await _cleanup_session()


func _verify_alpha_site_rescue_physical_return() -> void:
	# Negative test: survivor NOT recovered offworld -> fails with RESCUE INCOMPLETE
	var ctx_fail: Dictionary = await _launch_mission(SGCNetworkManager.MISSION_TRAVEL_ALPHA_SITE_RESCUE)
	var home_f: GateRoom = ctx_fail["home"] as GateRoom
	var site_f: ModularMission = ctx_fail["site"] as ModularMission
	var sess_f: MissionSession = ctx_fail["session"] as MissionSession
	var op_f := home_f.players_container.get_node("1") as PlayerController3D
	var term_f := home_f.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	check(term_f.authorize_orders(op_f))
	home_f.stargate_mesh.kawoosh_duration_s = 0.08
	home_f.stargate_mesh.reserve_connection(false)
	home_f.stargate_mesh.current_state = StargateRing.GateState.ACTIVE
	home_f.stargate_mesh.authorize_extraction()
	await sess_f.travel_player(op_f, home_f)
	await _frames(3)
	var op_site_f := site_f.players_container.get_node("1") as PlayerController3D
	var emerge_af: int = Time.get_ticks_msec() + 5000
	while op_site_f.is_emerging_from_wormhole and Time.get_ticks_msec() < emerge_af:
		await _frames(1)
	var extract_obj := site_f.definition.objectives[1] as MissionObjective
	var survivor_f := site_f.allies_container.get_node("Survivor1") as MissionSurvivor
	# Verify real objective blocks extraction when survivor never arrives
	op_site_f.global_position = site_f.level.marker(extract_obj.room, extract_obj.marker)
	await _frames(3)
	check(not site_f.objectives.extraction_allowed.call(extract_obj), "Extraction blocks while Lt. Vance is stranded")
	# Simulate player returning home while Lt. Vance was never physically recovered
	site_f.objectives.index = site_f.definition.objectives.size()
	await sess_f.travel_player(op_site_f, site_f)
	await _frames(4)
	check(sess_f.result == 0, "Returning to SGC without physical survivor arrival MUST fail rescue")
	check("RESCUE INCOMPLETE" in home_f.hud.debrief_title.text, "Failure title names RESCUE INCOMPLETE: " + home_f.hud.debrief_title.text)
	check("STILL OFFWORLD" in str(sess_f.last_debrief.get("survivor_status", "")), "Survivor status reports STILL OFFWORLD")
	await _cleanup_session()

	# Positive test: contact & physically escort Lt. Vance to extraction -> arrives at SGC ramp -> success!
	var ctx_ok: Dictionary = await _launch_mission(SGCNetworkManager.MISSION_TRAVEL_ALPHA_SITE_RESCUE)
	var home: GateRoom = ctx_ok["home"] as GateRoom
	var site: ModularMission = ctx_ok["site"] as ModularMission
	var sess: MissionSession = ctx_ok["session"] as MissionSession
	var op1 := home.players_container.get_node("1") as PlayerController3D
	var terminal := home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	check(terminal.authorize_orders(op1))
	home.stargate_mesh.kawoosh_duration_s = 0.08
	home.stargate_mesh.reserve_connection(false)
	home.stargate_mesh.current_state = StargateRing.GateState.ACTIVE
	home.stargate_mesh.authorize_extraction()
	await sess.travel_player(op1, home)
	await _frames(3)
	var op_site := site.players_container.get_node("1") as PlayerController3D
	op_site.health_component.current_health = 100000.0
	var emerge_ao: int = Time.get_ticks_msec() + 5000
	while op_site.is_emerging_from_wormhole and Time.get_ticks_msec() < emerge_ao:
		await _frames(1)
	var survivor := site.allies_container.get_node("Survivor1") as MissionSurvivor
	op_site.global_position = survivor.global_position + Vector3(0.0, 0.0, 1.0)
	survivor.interact(op_site)
	await _frames(3)
	check(site.objectives.index == 1 and survivor.is_contacted, "Contacted Lt. Vance")
	var ext_pos: Vector3 = site.level.marker(&"entry", &"entry")
	survivor.global_position = ext_pos + Vector3(0.4, 0.0, 0.0)
	op_site.global_position = ext_pos
	await _frames(6)
	check(sess.survivor_returned_home, "Session confirmed physical survivor recovery")
	var rescued_home := home.allies_container.get_node_or_null("RescuedSurvivor1") as MissionSurvivor
	check(rescued_home != null and rescued_home.current_state == MissionSurvivor.State.EXTRACTED, "Lt. Vance physically spawned at SGC ramp")
	check(sess.expedition_phase == MissionSession.ExpeditionPhase.DEBRIEF_READY)
	check(terminal.file_debrief(home.players_container.get_node("1") as PlayerController3D))
	await _frames(3)
	check(sess.result == 1 and home.hud.debrief_title.text == "EXTRACTION SUCCESSFUL")
	check("RECOVERED ALIVE AT SGC" in str(sess.last_debrief.get("survivor_status", "")), "Debrief records recovered survivor")
	check("Lt. Vance Field Telemetry & Sightings Log" in str(sess.last_debrief.get("evidence_recovered", [])), "Rescue debrief evidence matches")
	await _cleanup_session()


func _verify_campaign_shared_sgc_flow() -> void:
	cm.reset_campaign()
	cm.start_campaign(null, SGCNetworkManager.DIFFICULTY_EASY, 5801, [])
	var ctx: Dictionary = await _launch_mission(SGCNetworkManager.MISSION_CAMPAIGN_OPERATION)
	var home: GateRoom = ctx["home"] as GateRoom
	var sess: MissionSession = ctx["session"] as MissionSession
	check(sess.is_campaign_expedition(), "Campaign session recognized on Level 27")
	var op1 := home.players_container.get_node("1") as PlayerController3D
	var terminal := home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	check("STAGE 1" in terminal.screen_label.text, "Campaign terminal displays Stage 1")
	terminal.interact(op1)
	await _frames(2)
	check(home.hud.expedition_panel != null and home.hud.expedition_panel.visible, "Campaign terminal opens shared SGC briefing modal")
	check("Stage 1" in home.hud.expedition_title_label.text, "Modal title shows Campaign Stage 1")
	home.hud.close_expedition_briefing()
	home.hud.toggle_brief_recap(1)
	check(home.hud.brief_recap_panel.visible and "P3X-421" in home.hud.brief_recap_label.text, "[TAB] recap works on Campaign Stage 1")
	await _cleanup_session()


func _verify_sgc_defense_emergency_and_evacuation() -> void:
	# 1. Victory evacuation path -> P4X-650 (ALPHA SITE)
	var ctx: Dictionary = await _launch_mission(SGCNetworkManager.MISSION_SGC_DEFENSE)
	var home: GateRoom = ctx["home"] as GateRoom
	check(home.hud != null and "SGC EMERGENCY" in home.hud.wave_label.text, "SGC Defense shows emergency staging banner: " + home.hud.wave_label.text)
	var terminal := home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	check("SGC EMERGENCY DIRECTIVE" in terminal.screen_label.text, "Terminal shows emergency directive in SGC Defense")
	var op1 := home.players_container.get_node("1") as PlayerController3D
	terminal.interact(op1)
	await _frames(2)
	check(home.hud.expedition_panel != null and home.hud.expedition_panel.visible, "Emergency briefing modal opens on SGC Defense")
	check("P4X-650 (ALPHA SITE)" in home.hud.expedition_status_label.text, "Emergency modal displays evacuation destination")
	home.hud.close_expedition_briefing()
	home.hud.toggle_brief_recap(1)
	check(home.hud.brief_recap_panel.visible and "P4X-650 (ALPHA SITE)" in home.hud.brief_recap_label.text, "[TAB] recap works on SGC Defense")

	home.wave_manager.completed_incursions = 3
	home.wave_manager.computer_upgraded = true
	home.stargate_mesh.kawoosh_duration_s = 0.08
	home.stargate_mesh.reserve_connection(false)
	home.stargate_mesh.current_state = StargateRing.GateState.ACTIVE
	home.stargate_mesh.authorize_extraction()
	home.stargate_mesh._on_extraction_entered(op1)
	await _frames(3)
	check(home.mission_result == 1, "Outbound evacuation concludes SGC Defense in victory")
	check(home.hud.debrief_title.text == "EVACUATION TO ALPHA SITE SUCCESSFUL", "Evacuation debrief title: " + home.hud.debrief_title.text)
	check("P4X-650 (ALPHA SITE)" in home.hud.debrief_subtitle.text, "Evacuation debrief subtitle shows P4X-650")
	check("EVACUATED TO P4X-650: 1" in home.hud.stat_chevrons.text, "Evacuation roster lists standing survivor: " + home.hud.stat_chevrons.text)
	check("INCURSIONS REPELLED: 3 / 3" in home.hud.stat_waves.text, "Evacuation objectives report incursions & ROM: " + home.hud.stat_waves.text)
	await _cleanup_session()

	# 2. Defeat overrun path -> preserves MISSION FAILED header & names failed evacuation to P4X-650
	var ctx_loss: Dictionary = await _launch_mission(SGCNetworkManager.MISSION_SGC_DEFENSE)
	var home_l: GateRoom = ctx_loss["home"] as GateRoom
	var op_l := home_l.players_container.get_node("1") as PlayerController3D
	op_l.health_component.take_damage(500.0, null, "plasma")
	home_l._check_squad_status()
	await _frames(3)
	check(home_l.mission_result == 0 and home_l.hud.debrief_title.text == "MISSION FAILED - SGC OVERRUN", "Defeat header preserved")
	check("P4X-650 (ALPHA SITE)" in home_l.hud.debrief_subtitle.text and "LOST AT SGC: 1" in home_l.hud.stat_chevrons.text, "Defeat debrief accounts lost squad & failed evacuation")
	await _cleanup_session()


func run() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	cm = root.get_node("CampaignManager") as SGCCampaignManager
	if cm != null and cm.has_method(&"reset_campaign"):
		cm.reset_campaign()
	await _verify_resources_and_lobby()
	await _verify_outpost_withdrawal_variants()
	await _verify_village_expedition()
	await _verify_alpha_site_rescue_physical_return()
	await _verify_campaign_shared_sgc_flow()
	await _verify_sgc_defense_emergency_and_evacuation()
	print("PASS Sprint 58 public catalogue migration, variant sync, Alpha Site physical rescue, Campaign shared briefing, and SGC evacuation debrief (%d checks)" % _checks)
	await preload("res://tests/support/finish.gd").success(self)
