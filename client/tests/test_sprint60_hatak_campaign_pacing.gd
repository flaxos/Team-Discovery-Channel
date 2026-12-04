extends SceneTree
## Sprint 60: End-to-end Episode Pacing, Optional Discoveries, Carryover Payoffs,
## Cold Two-Process Save/Resume, Retry Accounting, and Episode Finale Debrief.

const CAMPAIGN_MISSION := SGCNetworkManager.MISSION_CAMPAIGN_OPERATION
const TEST_SEED := 6042026
const TEST_MODIFIERS := ["rapid_response"]

var net: SGCNetworkManager
var campaign_mgr: SGCCampaignManager
var main: MainGameCoordinator


func _init() -> void:
	call_deferred("run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		OS.delay_msec(4)
		await physics_frame


func _is_resume_child() -> bool:
	return OS.get_cmdline_user_args().has("--sprint60-resume-child") or OS.get_cmdline_args().has("--sprint60-resume-child")


func _wait_worlds(expected_players: int = 1, previous_home_id: int = 0) -> Array:
	var deadline := Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < deadline:
		if is_instance_valid(main):
			var home := main.current_gate_room as GateRoom
			var site := main.current_site as ModularMission
			var has_local := home != null and home.players_container.has_node(str(net.local_peer_id))
			var count_ok := expected_players < 0 or (home != null and home.players_container.get_child_count() == expected_players)
			if home != null and site != null and home.get_instance_id() != previous_home_id and site.is_started and has_local and count_ok:
				return [home, site]
		await _frames(1)
	assert(false, "Timed out waiting for two-world campaign to start")
	return []


func _move_operative_to(world: Node, player: PlayerController3D, pos: Vector3) -> void:
	assert(is_instance_valid(player))
	player.global_position = pos
	player.velocity = Vector3.ZERO
	await _frames(4)


func _move_into_room(site: ModularMission, player: PlayerController3D, room_id: StringName) -> void:
	var mod := site.level.get_node_or_null(str(room_id)) as Node3D
	var item := site.level.layout.instance(room_id)
	assert(mod != null and item != null and item.module != null, "Missing room %s" % str(room_id))
	var occ: AABB = item.module.occupied
	var center: Vector3 = occ.get_center()
	var local_spot := Vector3(center.x, occ.position.y + 0.35, center.z)
	assert(occ.has_point(local_spot + Vector3.UP * 0.25), "Local test spot must fall inside %s occupied bounds" % str(room_id))
	await _move_operative_to(site, player, mod.to_global(local_spot))
	await _frames(6)


func _deploy_to_site(home: GateRoom, site: ModularMission) -> PlayerController3D:
	var dialer: SGCDialingConsole = home.dialing_console as SGCDialingConsole
	assert(dialer != null, "Home SGC dialing console missing")
	var player := home.players_container.get_node_or_null("1") as PlayerController3D
	assert(player != null, "Home operative missing")
	await _move_operative_to(home, player, dialer.global_position + Vector3(0.0, 0.0, 0.9))
	dialer.start_dialing(player)
	await _frames(2)
	for glyph: String in dialer.chevron_sequence.duplicate():
		assert(dialer.input_glyph(glyph))
	await _frames(3)
	var gate := home.stargate_mesh as StargateRing
	assert(gate != null and (gate.current_state == StargateRing.GateState.ACTIVE or gate.current_state == StargateRing.GateState.KAWOOSH), "SGC outgoing wormhole did not open")
	await main.session.travel_player(player, home)
	await _frames(6)
	var offworld_p := site.players_container.get_node_or_null("1") as PlayerController3D
	assert(offworld_p != null, "Operative did not arrive on site world")
	return offworld_p


func _complete_all_site_objectives(site: ModularMission, player: PlayerController3D) -> void:
	var safety: int = 0
	while not site.objectives.is_complete() and safety < 24:
		safety += 1
		var obj: MissionObjective = site.objectives.current()
		assert(obj != null)
		var spot: Vector3 = site.objectives.position_of(obj)
		await _move_operative_to(site, player, spot)
		if obj.kind == "interact":
			var att := site.objectives._attachment_node(obj)
			var station := att.get_node_or_null("MissionInteract") as MissionInteractable if att != null else null
			assert(station != null, "Missing MissionInteractable for %s" % str(obj.id))
			station.interact(player)
			await _frames(4)
		else:
			await _frames(6)
	assert(site.objectives.is_complete(), "All site objectives must complete (stopped at idx %d)" % site.objectives.index)


func _dial_home_and_extract(site: ModularMission, home: GateRoom, player: PlayerController3D) -> void:
	var offworld_dhd := site.dialing_console as DHDDialer
	assert(offworld_dhd != null, "Offworld DHD missing")
	await _move_operative_to(site, player, offworld_dhd.global_position + Vector3(0.0, 0.0, 1.2))
	offworld_dhd.start_dialing(player)
	await _frames(2)
	for glyph: String in offworld_dhd.chevron_sequence.duplicate():
		assert(offworld_dhd.input_glyph(glyph))
	await _frames(2)
	if offworld_dhd.require_gdo_auth:
		for beat: String in offworld_dhd.gdo_sequence.duplicate():
			assert(offworld_dhd.input_glyph(beat))
		await _frames(2)
	var site_gate := site.stargate_mesh as StargateRing
	assert(site_gate != null and (site_gate.current_state == StargateRing.GateState.ACTIVE or site_gate.current_state == StargateRing.GateState.KAWOOSH), "Return wormhole failed to open")
	await main.session.travel_player(player, site)
	await _frames(8)
	var returned := home.players_container.get_node_or_null("1") as PlayerController3D
	assert(returned != null, "Operative did not return safely to SGC")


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


func run() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	campaign_mgr = root.get_node("CampaignManager") as SGCCampaignManager
	if _is_resume_child():
		await _run_process_b_resume()
	else:
		await _run_process_a_stage1_then_spawn_child()


func _run_process_a_stage1_then_spawn_child() -> void:
	campaign_mgr.reset_campaign()
	campaign_mgr.clear_records()
	net.player_name = "SGC Pacing Lead"
	net.selected_class_id = SGCNetworkManager.CLASS_CARTER_TECH
	assert(net.set_mission(CAMPAIGN_MISSION))
	assert(net.set_mission_difficulty(SGCNetworkManager.DIFFICULTY_HARD))
	assert(net.set_run_variation(TEST_SEED, TEST_MODIFIERS))
	campaign_mgr.start_campaign(null, SGCNetworkManager.DIFFICULTY_HARD, TEST_SEED, TEST_MODIFIERS)
	assert(net.host_game(0) == OK)

	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	net.request_start_game()

	var w0 := await _wait_worlds(1)
	var home0: GateRoom = w0[0] as GateRoom
	var site0: ModularMission = w0[1] as ModularMission
	assert(site0.scene_file_path == "res://scenes/mission/GoauldInfiltrationMission.tscn")

	var brief0: Dictionary = main.session.get_expedition_brief()
	assert(bool(brief0.get("is_campaign", false)))
	assert(not str(brief0.get("discovery_question", "")).is_empty(), "Stage 1 must have discovery_question")
	assert(not str(brief0.get("decision_cue", "")).is_empty(), "Stage 1 must have decision_cue")
	assert(not bool(brief0.get("compact_recap_available", true)), "Stage 1 must not show Stage 2/3 compact recap")

	var p0 := await _deploy_to_site(home0, site0)
	await _move_into_room(site0, p0, &"armoury")
	assert(campaign_mgr.has_discovered_fact("opt_outpost_armoury_ledger"), "Entering Armoury offworld must record opt_outpost_armoury_ledger")
	assert(site0.events.fired.has("optional_discovery_stage1_armoury"))

	# Simulate tactical combat, resource spend, and partial injury
	p0.c4_charges_remaining = maxi(0, p0.c4_charges_remaining - 1)
	var expected_c4_after_stage1: int = p0.c4_charges_remaining
	p0.smoke_grenades_count = 0
	p0.medkit_charges = 0
	p0.health_component.current_health = 72.0
	site0.alert.report_body_discovered(p0.global_position)
	await _frames(3)

	await _complete_all_site_objectives(site0, p0)
	assert(site0.events.fired.has("stage1_ring_codes_cue"))
	await _dial_home_and_extract(site0, home0, p0)

	assert(main.session.result == 1, "Stage 1 must finish in victory")
	var d1: Dictionary = main.session.last_debrief
	var p1_metrics: Dictionary = d1.get("pacing", {}) as Dictionary
	assert(not p1_metrics.is_empty(), "Stage 1 debrief must capture pacing telemetry")
	assert(bool(p1_metrics.get("had_contact", false)), "Stage 1 must record contact beat")
	assert(bool(p1_metrics.get("had_discovery", false)), "Stage 1 must record discovery beat")
	assert(bool(p1_metrics.get("had_extraction", false)), "Stage 1 must record extraction beat")
	assert(int(p1_metrics.get("prep_seconds", -1)) >= 0)
	assert(int(p1_metrics.get("total_seconds", -1)) >= 0)

	assert(campaign_mgr.can_advance_current_stage())
	assert(campaign_mgr.advance_to_next_stage())
	assert(campaign_mgr.current_stage_index == 1)
	assert(FileAccess.file_exists(SGCCampaignManager.DEFAULT_SAVE_PATH), "Stage 2 campaign save must exist on disk before child spawn")
	var expected_saved_hp: int = int(campaign_mgr.get_carryover_for_player(home0.players_container.get_node("1") as PlayerController3D).get("health", 72))

	# Cleanly close Process A without deleting the saved run, then launch cold Process B!
	await _teardown_session()
	var child_out: Array = []
	var exit_code: int = OS.execute(
		OS.get_executable_path(),
		[
			"--headless",
			"--fixed-fps", "60",
			"--path", ProjectSettings.globalize_path("res://"),
			"--script", "res://tests/test_sprint60_hatak_campaign_pacing.gd",
			"--", "--sprint60-resume-child",
			"--expected-c4", str(expected_c4_after_stage1),
			"--expected-hp", str(expected_saved_hp)
		],
		child_out,
		true
	)
	var child_text: String = "\n".join(child_out)
	print("=== Sprint 60 Process B Resume Output ===\n%s" % child_text)
	assert(exit_code == 0, "Cold Process B failed with exit code %d" % exit_code)
	assert("PASS: test_sprint60_hatak_campaign_pacing_child" in child_text)
	assert(not ("SCRIPT ERROR:" in child_text), "Process B emitted SCRIPT ERROR")
	assert(not ("ObjectDB instances leaked" in child_text), "Process B leaked ObjectDB instances")
	print("PASS: test_sprint60_hatak_campaign_pacing completed successfully.")
	await preload("res://tests/support/finish.gd").success(self)


func _run_process_b_resume() -> void:
	var uargs := OS.get_cmdline_user_args()
	var exp_c4_idx := uargs.find("--expected-c4")
	var expected_c4: int = int(uargs[exp_c4_idx + 1]) if exp_c4_idx >= 0 and exp_c4_idx + 1 < uargs.size() else 1
	var exp_hp_idx := uargs.find("--expected-hp")
	var expected_hp: int = int(uargs[exp_hp_idx + 1]) if exp_hp_idx >= 0 and exp_hp_idx + 1 < uargs.size() else 72

	var peek: Dictionary = campaign_mgr.peek_saved_campaign()
	assert(bool(peek.get("valid", false)), "Cold boot must see saved campaign")
	assert(int(peek.get("current_stage_index", -1)) == 1, "Saved campaign must point to Stage 2 (idx 1)")
	assert(int(peek.get("run_seed", 0)) == TEST_SEED)
	assert(int(peek.get("difficulty", -1)) == SGCNetworkManager.DIFFICULTY_HARD)
	assert(peek.get("active_modifiers", []) == TEST_MODIFIERS)
	assert(campaign_mgr.resume_saved_campaign(), "Cold Process B resume_saved_campaign must succeed")
	assert(campaign_mgr.has_discovered_fact("opt_outpost_armoury_ledger"), "Resumed run must retain Stage 1 optional Armoury fact")
	assert(not campaign_mgr.compact_recap_confirmed, "Stage 2 compact recap starts unconfirmed")
	assert(campaign_mgr.get_active_optional_payoffs(1).size() == 1, "Stage 2 must surface Stage 1 optional payoff")

	net.player_name = "SGC Pacing Lead"
	net.selected_class_id = SGCNetworkManager.CLASS_CARTER_TECH
	assert(net.set_mission(CAMPAIGN_MISSION))
	assert(net.host_game(0) == OK)
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	net.request_start_game()

	var w1 := await _wait_worlds(1)
	var home1: GateRoom = w1[0] as GateRoom
	var site1: ModularMission = w1[1] as ModularMission
	assert(site1.scene_file_path == "res://scenes/mission/GoauldMothershipBoardingMission.tscn")

	var home_p1 := home1.players_container.get_node_or_null("1") as PlayerController3D
	assert(home_p1 != null)
	assert(home_p1.c4_charges_remaining == expected_c4, "Stage 2 C4 carryover must match Stage 1 remaining (%d vs %d)" % [home_p1.c4_charges_remaining, expected_c4])
	assert(int(round(home_p1.health_component.current_health)) == expected_hp, "Stage 2 HP carryover must match (%d vs %d)" % [int(round(home_p1.health_component.current_health)), expected_hp])
	assert(home_p1.smoke_grenades_count >= 1, "Stage 1 Armoury ledger payoff must grant +1 smoke on Stage 2")

	var term1 := home1.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	assert(term1 != null and "OPTIONAL PAYOFF:" in term1.screen_label.text and "CARRIED STATE:" in term1.screen_label.text)

	var b1: Dictionary = main.session.get_expedition_brief()
	assert(bool(b1.get("compact_recap_available", false)), "Stage 2 brief must offer compact recap")
	assert(not bool(b1.get("compact_recap_confirmed", true)))
	assert(main.session.request_confirm_compact_recap(1))
	await _frames(3)
	assert(campaign_mgr.compact_recap_confirmed, "Compact recap confirmation must update CampaignManager")
	assert("RECAP: CONFIRMED" in term1.screen_label.text)

	# Confirm SGC modal displays Stage 2 recap & controls
	home1.hud.open_expedition_briefing(main.session, term1, home_p1)
	await _frames(2)
	assert(home1.hud.expedition_primary_btn.visible and home1.hud.expedition_primary_btn.disabled)
	assert("COMPACT RECAP CONFIRMED" in home1.hud.expedition_primary_btn.text)
	home1.hud.expedition_panel.visible = false

	var off_p1 := await _deploy_to_site(home1, site1)
	await _move_into_room(site1, off_p1, &"ramp")
	assert(campaign_mgr.has_discovered_fact("opt_hatak_ramp_schematics"), "Entering ramp on Stage 2 must record opt_hatak_ramp_schematics")
	assert(site1.events.fired.has("optional_discovery_stage2_ramp"))
	site1.alert.report_body_discovered(off_p1.global_position)
	await _frames(2)
	await _complete_all_site_objectives(site1, off_p1)
	assert(site1.events.fired.has("stage2_manifest_discovery_cue"))
	await _dial_home_and_extract(site1, home1, off_p1)
	assert(main.session.result == 1)

	assert(campaign_mgr.advance_to_next_stage())
	assert(campaign_mgr.current_stage_index == 2)
	var old_home_id: int = home1.get_instance_id()
	assert(net.request_restart_game())
	var w2_fail := await _wait_worlds(1, old_home_id)
	var home2_f: GateRoom = w2_fail[0] as GateRoom
	var site2_f: ModularMission = w2_fail[1] as ModularMission
	assert(site2_f.scene_file_path == "res://scenes/mission/GoauldMothershipObjectiveMission.tscn")

	# Attempt 1 on Stage 3 ends in tactical withdrawal / defeat -> logs retry without ending campaign
	var off_p2_f := await _deploy_to_site(home2_f, site2_f)
	off_p2_f.health_component.current_health = 0.0
	main.session.finish(false)
	await _frames(4)
	assert(int(campaign_mgr.stage_retries.get("2", 0)) == 1, "Failed Stage 3 attempt must increment stage_retries['2']")
	assert(not campaign_mgr.campaign_completed and campaign_mgr.is_campaign_active)

	# Attempt 2 (retry) completes Stage 3 cleanly and yields Episode Finale Debrief
	old_home_id = home2_f.get_instance_id()
	assert(net.request_restart_game())
	var w2 := await _wait_worlds(1, old_home_id)
	var home2: GateRoom = w2[0] as GateRoom
	var site2: ModularMission = w2[1] as ModularMission
	var off_p2 := await _deploy_to_site(home2, site2)
	site2.alert.report_body_discovered(off_p2.global_position)
	await _frames(2)
	await _complete_all_site_objectives(site2, off_p2)
	assert(site2.events.fired.has("stage3_helm_decision_cue"))
	await _dial_home_and_extract(site2, home2, off_p2)

	assert(main.session.result == 1)
	assert(campaign_mgr.campaign_completed, "Stage 3 clear must complete campaign")
	var finale: Dictionary = main.session.last_debrief
	assert(str(finale.get("title", "")) == "CAMPAIGN VICTORY — OPERATION COMPLETE")
	var ep: Dictionary = finale.get("episode_debrief", {}) as Dictionary
	assert(not ep.is_empty(), "Campaign finale debrief must include episode_debrief")
	assert(not str(ep.get("threat_resolution", "")).is_empty())
	assert((ep.get("stage_discoveries", []) as Array).size() == 3, "Episode debrief must summarize all 3 stage discoveries")
	assert((ep.get("optional_payoffs", []) as Array).size() == 2, "Episode debrief must preserve both optional payoffs")
	assert(int(ep.get("total_retries", 0)) == 1, "Episode debrief must preserve retry count (1)")
	assert((ep.get("pacing_stages", []) as Array).size() == 3, "Episode debrief must preserve pacing across all 3 winning stages")
	assert("THREAT RESOLUTION:" in home2.hud.stat_status.text, "Finale HUD stat_status must render episode debrief")
	var term2 := home2.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	assert(term2 != null and "RETRIES: 1" in term2.screen_label.text and "OPTIONAL INTEL: 2" in term2.screen_label.text)

	await _teardown_session()
	campaign_mgr.reset_campaign()
	campaign_mgr.clear_records()
	print("PASS: test_sprint60_hatak_campaign_pacing_child completed successfully.")
	await preload("res://tests/support/finish.gd").success(self)
