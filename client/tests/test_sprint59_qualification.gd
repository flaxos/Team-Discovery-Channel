extends SceneTree
## Sprint 59: Qualification Operation ("The Missing Survey Ping — P2X-119") single-player test suite.
## Verifies:
## 1. Authoring & public Lobby exposure (`travel_survey_qualification`).
## 2. Live keybinding rebind updates Qualification Coach & [TAB] recap prompts immediately.
## 3. Optional SGC drill (crouch, ADS, Level 28 Armoury) marks & fades cleanly on completion.
## 4. Premature SGC dial before Level 27 authorization is denied with actionable Level 27 reason.
## 5. Safe arrival on P2X-119, exposed & quiet flank routes, junction cue & relay sabotage discovery cue.
## 6. Recoverable GDO IDC error: wrong beat resets 0/4 IDC while keeping 7 chevrons locked, clear message, clean retry.
## 7. SGC Debrief names discovery, recommends Operation Outpost Recon (P3X-421), and excludes practice from CampaignManager records.
## 8. Clean retry reset and "Skip to Regular Orders" (`travel_infiltration`) live transition.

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
		push_error("SPRINT59 FAIL [%d]: %s" % [_checks, msg])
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
	var km := root.get_node_or_null("KeybindingManager")
	if km != null and km.has_method(&"reset_defaults"):
		km.call(&"reset_defaults", true)
	await _frames(2)


func _launch_qualification() -> Dictionary:
	check(net.set_mission(SGCNetworkManager.MISSION_QUALIFICATION_SURVEY), "Select Qualification operation")
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(2)
	check(net.host_game(0) == OK, "Host started for Qualification")
	net.request_start_game()
	var deadline: int = Time.get_ticks_msec() + 20000
	var home: GateRoom = null
	var site: ModularMission = null
	while Time.get_ticks_msec() < deadline:
		home = main.current_gate_room as GateRoom
		site = main.current_site as ModularMission
		if home != null and site != null and site.is_started:
			break
		await _frames(1)
	check(home != null and site != null and site.is_started, "SGC and P2X-119 both started")
	await _frames(3)
	return {"home": home, "site": site, "session": main.session}


func run() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	cm = root.get_node_or_null("CampaignManager") as SGCCampaignManager
	var km := root.get_node_or_null("KeybindingManager")
	check(net != null and cm != null and km != null, "Autoloads ready")
	cm.reset_campaign()
	cm.career_records = {"total_completions": 2, "best_rating": "A"}
	var records_before: String = JSON.stringify(cm.get_career_records())

	# 1. Verify resource + Lobby entry
	var qdef := ResourceLoader.load("res://resources/missions/survey_ping_qualification.tres", "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as MissionDefinition
	check(qdef != null and qdef.practice_only and qdef.target_code == "P2X-119", "Loaded qualification definition")
	check(qdef.validate_issues().is_empty(), "Qualification definition validates clean: %s" % str(qdef.validate_issues()))
	check(SGCNetworkManager.MISSIONS.has(SGCNetworkManager.MISSION_QUALIFICATION_SURVEY), "Registered in NetworkManager.MISSIONS")

	# 2. Launch SGC + P2X-119 qualification
	var ctx: Dictionary = await _launch_qualification()
	var home := ctx["home"] as GateRoom
	var site := ctx["site"] as ModularMission
	var sess := ctx["session"] as MissionSession
	var op1 := home.players_container.get_node("1") as PlayerController3D
	op1.health_component.current_health = 100000.0
	check(sess.is_sgc_expedition_enabled() and sess.is_practice_qualification(), "Practice qualification mode active")

	# 3. Live keybinding rebind reflects in Qualification Coach & [TAB] recap immediately
	home.hud._update_qualification_coach()
	check(home.hud.qualification_panel != null and home.hud.qualification_panel.visible, "Qualification Coach strip visible at SGC start")
	var crouch_v := InputEventKey.new()
	crouch_v.physical_keycode = KEY_V
	check(bool(km.call(&"rebind", "crouch", crouch_v, "replace")), "Rebound crouch -> V")
	await _frames(2)
	check("[V]" in home.hud.qualification_label.text, "Qualification Coach updates live rebind [V]: " + home.hud.qualification_label.text)
	home.hud.toggle_brief_recap(1)
	check("[V]" in home.hud.brief_recap_label.text, "[TAB] recap reflects live rebind [V]: " + home.hud.brief_recap_label.text)
	home.hud.toggle_brief_recap(0)
	km.call(&"reset_defaults", true)
	await _frames(1)

	# 4. Complete safe SGC drill (crouch, ADS, Armoury) -> fades cleanly after orders authorization
	op1.is_crouch_toggled = true
	Input.action_press("aim")
	await _frames(12)
	var armoury := home.find_child("ArmoryResupplyStation", true, false)
	if armoury == null:
		for child: Node in home.find_children("*", "Node3D", true, false):
			if child.has_method(&"_perform_ammo_resupply"):
				armoury = child
				break
	check(armoury != null, "Armoury station present on Level 28")
	op1.global_position = (armoury as Node3D).global_position + Vector3(0.0, 0.0, 0.9)
	op1.velocity = Vector3.ZERO
	armoury.interact(op1)
	await _frames(4)
	Input.action_release("aim")
	op1.is_crouch_toggled = false
	var q_state: Dictionary = home.hud.get_qualification_state()
	check(bool(q_state["drill_crouch"]) and bool(q_state["drill_ads"]) and bool(q_state["drill_armoury"]) and bool(q_state["drill_faded"]), "Drill milestones tracked & faded: " + str(q_state))

	# 5. Premature dial blocked before Level 27 orders
	var console := home.dhd_console as SGCDialingConsole
	check(console != null, "SGC dialing console exists")
	op1.global_position = console.global_position + Vector3(0.0, 0.0, 1.0)
	op1.velocity = Vector3.ZERO
	console.start_dialing(op1)
	await _frames(2)
	check(console.current_phase == DHDDialer.DialPhase.INACTIVE, "Premature dial denied before Level 27 authorization")
	check("LEVEL 27" in console.denial_reason, "Denial explains Level 27 briefing: " + console.denial_reason)

	# 6. Authorize orders at Level 27 -> read brief & dial P2X-119 -> step through
	var terminal := home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	check(terminal != null, "SGC Briefing Terminal exists")
	home.hud.open_expedition_briefing(sess, terminal, op1)
	check(home.hud.expedition_skip_btn != null and home.hud.expedition_skip_btn.visible, "Skip to Outpost Recon button visible during briefing")
	home.hud.close_expedition_briefing()
	check(terminal.authorize_orders(op1), "Host authorized Qualification orders")
	await _frames(2)
	check(not home.hud.qualification_panel.visible, "SGC drill strip fades out once drill complete & orders authorized")

	home.stargate_mesh.kawoosh_duration_s = 0.08
	console.chevron_encode_duration_s = 0.0
	op1.global_position = console.global_position + Vector3(0.0, 0.0, 1.0)
	op1.velocity = Vector3.ZERO
	console.start_dialing(op1)
	for _c: int in range(7):
		console.input_glyph(console.chevron_sequence[console.current_chevron_index])
	await _frames(2)
	check(home.stargate_mesh.current_state in [StargateRing.GateState.KAWOOSH, StargateRing.GateState.ACTIVE], "SGC outbound gate active for P2X-119")
	await sess.travel_player(op1, home)
	await _frames(4)

	var op_site := site.players_container.get_node("1") as PlayerController3D
	op_site.health_component.current_health = 100000.0
	var emerge_dl: int = Time.get_ticks_msec() + 5000
	while op_site.is_emerging_from_wormhole and Time.get_ticks_msec() < emerge_dl:
		await _frames(1)

	# 7. Offworld arrival, two routes, junction trigger, relay recovery & sabotage discovery cue
	check(site.level.get_node_or_null("exposed_lane") != null and site.level.get_node_or_null("patrol_post") != null, "Exposed lane present")
	check(site.level.get_node_or_null("flank_storage") != null and site.level.get_node_or_null("flank_corner") != null, "Quiet cargo flank route present")
	check(site.enemies.get_child_count() == 1, "Single readable patrol spawned (got %d)" % site.enemies.get_child_count())

	var junction_pos: Vector3 = site.level.marker(&"entry_junction", &"entry")
	op_site.global_position = junction_pos
	op_site.velocity = Vector3.ZERO
	await _frames(8)
	check("junction_route_cue" in site.events.fired, "Junction route cue fired on entry_junction arrival: " + str(site.events.fired))

	# Quiet flank route -> Communications relay
	var console_node := site.level.get_node("relay_room").find_child("MissionInteract", true, false) as MissionInteractable
	check(console_node != null, "Survey relay console exists in relay_room")
	var before_idx: int = site.objectives.index
	for _t: int in range(30):
		op_site.global_position = console_node.global_position + Vector3(0.0, 0.0, 0.9)
		op_site.velocity = Vector3.ZERO
		console_node.interact(op_site)
		await _frames(2)
		if site.objectives.index > before_idx:
			break
	check(site.objectives.index == 1 and "sabotage_discovery_cue" in site.events.fired, "Telemetry recovered & sabotage discovery trigger fired")

	# 8. Return to DHD (enter extract rally zone so DHD unlocks), dial 7 chevrons, fail IDC once intentionally -> verify 7 chevrons STAY locked & clear retry message -> recover
	op_site.global_position = site.dialing_console.global_position + Vector3(0.0, 0.0, 1.0)
	op_site.velocity = Vector3.ZERO
	await _frames(6)
	check(site.objectives.is_complete(), "Entering DHD rally completed final extract objective")
	site.stargate_mesh.kawoosh_duration_s = 0.08
	site.dialing_console.start_dialing(op_site)
	await _frames(2)
	check(site.dialing_console.current_phase == DHDDialer.DialPhase.CHEVRONS, "DHD entered 7-chevron dialing phase (phase=%d, denial=%s)" % [site.dialing_console.current_phase, site.dialing_console.denial_reason])
	for _c: int in range(7):
		site.dialing_console.input_glyph(site.dialing_console.chevron_sequence[site.dialing_console.current_chevron_index])
	await _frames(2)
	check(site.dialing_console.current_phase == DHDDialer.DialPhase.GDO_AUTH, "Reached 4-beat GDO IDC phase")

	var expected_first: String = site.dialing_console.gdo_sequence[0]
	var wrong_dir: String = "DOWN" if expected_first != "DOWN" else "UP"
	check(not site.dialing_console.input_glyph(wrong_dir), "Wrong GDO IDC beat rejected cleanly")
	await _frames(2)
	check(site.dialing_console.gdo_error_count == 1, "Recorded recoverable GDO error count")
	check(site.dialing_console.current_phase == DHDDialer.DialPhase.GDO_AUTH, "7 chevrons remained locked across IDC retry")
	check(site.dialing_console.gdo_index == 0, "GDO beat reset cleanly to 0/4")
	check("CHEVRONS STILL LOCKED" in site.dialing_console.last_error_message, "Clear IDC retry cue: " + site.dialing_console.last_error_message)
	check("CHEVRONS STILL LOCKED" in site.hud.dhd_title.text, "HUD reflects IDC recovery guidance: " + site.hud.dhd_title.text)

	for _b: int in range(4):
		check(site.dialing_console.input_glyph(site.dialing_console.gdo_sequence[site.dialing_console.gdo_index]), "Correct GDO beat accepted")
	await _frames(2)
	check(site.dialing_console.last_error_message.is_empty(), "Error message clears upon valid GDO entry")
	check(site.stargate_mesh.extraction_authorized and site.stargate_mesh.current_state in [StargateRing.GateState.KAWOOSH, StargateRing.GateState.ACTIVE], "Earth wormhole & SGC iris open after recovery")

	# 9. Cross home to SGC debrief & verify Career isolation
	await sess.travel_player(op_site, site)
	await _frames(4)
	check(sess.expedition_phase == MissionSession.ExpeditionPhase.DEBRIEF_READY, "Qualification returned to SGC DEBRIEF_READY")
	var q_brief: Dictionary = sess.get_expedition_brief()
	var q_debrief: Dictionary = q_brief.get("debrief", {}) as Dictionary
	check(bool(q_debrief.get("practice_only", false)), "Debrief marked practice_only")
	check((q_debrief.get("evidence_recovered", []) as Array).has("P2X-119 Survey Relay Telemetry Recorder (Deliberate Goa'uld Sabotage Confirmed)"), "Sabotage discovery in debrief: " + str(q_debrief.get("evidence_recovered", [])))
	check("Outpost Recon (P3X-421)" in str(q_debrief.get("next_assignment_impact", "")), "Debrief names next regular operation: " + str(q_debrief.get("next_assignment_impact", "")))

	home.hud.open_expedition_briefing(sess, terminal, home.players_container.get_node("1") as PlayerController3D)
	await _frames(2)
	check("EXCLUDED FROM CAREER STATS" in home.hud.expedition_body_label.text, "Debrief UI explains career exclusion")
	check(home.hud.expedition_skip_btn.visible and "PROCEED TO OUTPOST RECON" in home.hud.expedition_skip_btn.text, "Debrief offers direct Proceed to Outpost Recon button")
	home.hud.close_expedition_briefing()

	check(terminal.file_debrief(home.players_container.get_node("1") as PlayerController3D), "Filed Qualification debrief")
	await _frames(3)
	check(JSON.stringify(cm.get_career_records()) == records_before, "Practice Qualification did NOT mutate CampaignManager.career_records")

	# 10. Clean retry reset AND Skip-to-Regular-Orders live transition to Outpost Recon (P3X-421)
	check(net.request_restart_game(), "Requested clean Qualification retry")
	var retry_dl: int = Time.get_ticks_msec() + 20000
	var prev_home_id: int = home.get_instance_id()
	while Time.get_ticks_msec() < retry_dl:
		var nh := main.current_gate_room as GateRoom
		var ns := main.current_site as ModularMission
		if nh != null and nh.get_instance_id() != prev_home_id and ns != null and ns.is_started:
			home = nh
			site = ns
			sess = main.session
			break
		await _frames(1)
	check(home.get_instance_id() != prev_home_id, "Retry created fresh Qualification instance")
	await _frames(3)
	check(not bool(home.hud.get_qualification_state()["drill_crouch"]) and site.objectives.index == 0 and site.events.fired.is_empty(), "Retry reset drill, objectives & events cleanly")

	# Direct switch to regular orders (`travel_infiltration`)
	var switched_from_id: int = home.get_instance_id()
	check(sess.request_switch_to_regular_orders(1), "Commander switched directly from Qualification to Outpost Recon")
	var sw_dl: int = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < sw_dl:
		var nh2 := main.current_gate_room as GateRoom
		var ns2 := main.current_site as ModularMission
		if nh2 != null and nh2.get_instance_id() != switched_from_id and ns2 != null and ns2.is_started and net.selected_mission_id == SGCNetworkManager.MISSION_TRAVEL_INFILTRATION:
			home = nh2
			site = ns2
			sess = main.session
			break
		await _frames(1)
	check(net.selected_mission_id == SGCNetworkManager.MISSION_TRAVEL_INFILTRATION and not sess.is_practice_qualification(), "Switched cleanly to regular Outpost Recon (P3X-421)")

	await _cleanup_session()
	print("PASS Sprint 59 Qualification (%d checks)" % _checks)
	quit(0)
