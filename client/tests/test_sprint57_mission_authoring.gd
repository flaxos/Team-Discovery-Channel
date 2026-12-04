extends SceneTree
## Sprint 57 verification:
## 1. Canonical operation metadata & structured validation on Sprint 56 expedition + Alpha Site rescue.
## 2. Human Godot Editor MissionPanel + CLI MissionAuthoring round-trip on the same .tres draft.
## 3. Broken return-rule & cyclic-trigger diagnosis (code, scope, target_id, remedy) -> repair -> validate.
## 4. Public Lobby draft isolation + refusal of invalid drafts.
## 5. Deterministic real SGC playthrough (Level 27 orders -> Armoury -> Gate -> Offworld -> Return -> Debrief)
##    for BOTH the edited expedition draft (stargate_dhd) and the edited rescue draft (direct_extract).

const MissionPanel = preload("res://addons/modular_editor/mission_panel.gd")
const EXPEDITION_TRES := "res://resources/missions/goauld_infiltration.tres"
const RESCUE_TRES := "res://resources/missions/alpha_site_rescue.tres"
const DRAFT_EXPEDITION := "user://sprint57_expedition_draft.tres"
const DRAFT_RESCUE := "user://sprint57_rescue_draft.tres"
const DRAFT_BROKEN := "user://sprint57_broken_draft.tres"

var net: SGCNetworkManager = null
var main: MainGameCoordinator = null


func _init() -> void:
	call_deferred(&"run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("FAIL Sprint 57: " + msg)
		quit(1)


func _issue_codes(issues: Array[Dictionary]) -> Array[String]:
	var codes: Array[String] = []
	for entry: Dictionary in issues:
		codes.append(str(entry.get("code", "")))
	return codes


func _find_issue(issues: Array[Dictionary], code_str: String) -> Dictionary:
	for entry: Dictionary in issues:
		if str(entry.get("code", "")) == code_str:
			return entry
	return {}


func _verify_canonical_fixtures() -> void:
	for path_str: String in [EXPEDITION_TRES, RESCUE_TRES]:
		var m: MissionDefinition = load(path_str) as MissionDefinition
		check(m != null, "Loaded fixture: " + path_str)
		check(m.has_operation_brief(), "Authored operation brief present: " + path_str)
		var issues: Array[Dictionary] = m.validate_issues()
		check(issues.is_empty(), "Expected 0 issues for %s, got %s" % [path_str, str(issues)])
		var rt: Dictionary = await MissionAuthoring.validate_runtime(m, root)
		check(bool(rt.ok), "Runtime validation passed for %s: %s" % [path_str, str(rt)])
		check(bool(rt.checks.operation) and bool(rt.checks.return_contract), "Operation and return_contract checks passed")


func _verify_human_cli_round_trip() -> void:
	var panel: MissionPanel = MissionPanel.new()
	var panel_host: Control = Control.new()
	panel_host.size = Vector2(1280, 720)
	panel_host.add_child(panel)
	root.add_child(panel_host)
	await _frames(2)

	var undo := UndoRedo.new()
	panel.edit_requested.connect(func(cand: MissionDefinition, action_title: String) -> void:
		var before: MissionDefinition = MissionAuthoring._copy_mission(panel.model.mission)
		undo.create_action(action_title)
		undo.add_do_method(panel.model.restore.bind(cand))
		undo.add_undo_method(panel.model.restore.bind(before))
		undo.commit_action()
	)

	check(panel.open_mission(EXPEDITION_TRES), "MissionPanel opened Sprint 56 expedition")
	check(panel.model.issues.is_empty(), "Initial expedition panel validation clean")

	# Human edit: mark draft_only, update brief_what_happened + first objective text, verify Undo/Redo.
	var human_brief := "HUMAN EDIT: UAV sweep flagged reinforced Staff batteries around P3X-421."
	var human_obj0 := "HUMAN EDIT: SABOTAGE P3X-421 GENERATOR BEFORE ACCESSING UPPER COMMAND"
	panel.draft_only_check.button_pressed = true
	panel.operation_id_edit.text = "op_sprint57_expedition_draft"
	panel.what_happened_edit.text = human_brief
	panel.apply_brief_edits()
	panel.objective_picker.select(0)
	panel._on_objective_selected(0)
	panel.obj_text_edit.text = human_obj0
	panel.apply_objective_edits()
	check(panel.model.mission.brief_what_happened == human_brief, "Human edit applied to model")
	check(panel.model.mission.objectives[0].text == human_obj0, "Human objective edit applied to model")

	undo.undo()
	check(panel.model.mission.objectives[0].text != human_obj0, "Undo reverted objective edit cleanly")
	undo.redo()
	check(panel.model.mission.objectives[0].text == human_obj0, "Redo restored objective edit cleanly")

	panel.mission_path.text = DRAFT_EXPEDITION
	check(panel.save_current_mission(false), "Human saved valid expedition draft")

	# CLI edit on the same .tres draft: edit precautions & second objective without losing human edits!
	var loaded_after_human: MissionDefinition = ResourceLoader.load(DRAFT_EXPEDITION, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as MissionDefinition
	var cli_precaution := "CLI EDIT: Carry P90 or MP5SD; thermal scan shows Shock Guard lead inside Barracks."
	var cli_obj1 := "CLI EDIT: EXTRACT ENCRYPTED NAQUADAH LEDGERS FROM UPPER COMMAND"
	var cli_apply := MissionAuthoring.apply_mission(loaded_after_human, {
		"version": 1,
		"operations": [
			{"op": "set_operation", "brief_precautions": cli_precaution},
			{"op": "update_objective", "id": "download_records", "text": cli_obj1}
		]
	})
	check(cli_apply.ok, "CLI apply succeeded: " + str(cli_apply.get("errors", [])))
	var save_errs: Array = MissionAuthoring.save_mission(cli_apply.mission as MissionDefinition, DRAFT_EXPEDITION, true)
	check(save_errs.is_empty(), "CLI saved edited draft: " + str(save_errs))

	# Reload back in human MissionPanel: BOTH human edits and CLI edits must survive!
	check(panel.open_mission(DRAFT_EXPEDITION), "MissionPanel reloaded CLI-edited draft")
	check(panel.what_happened_edit.text == human_brief, "Human brief survived CLI round-trip")
	check(panel.precautions_edit.text == cli_precaution, "CLI brief edit visible in Human UI")
	check(panel.model.mission.objectives[0].text == human_obj0, "Human objective survived CLI round-trip")
	check(panel.model.mission.objectives[1].text == cli_obj1, "CLI objective edit visible in Human UI")
	check("HUMAN EDIT" in panel.orders_preview_output.text and "[DRAFT]" in panel.orders_preview_output.text, "Orders preview renders merged brief with [DRAFT]")

	# Diagnose broken return rules & cyclic triggers -> repair -> validate.
	# Case A: Expedition draft with bad return DHD anchor + cyclic objective trigger.
	var broken_dhd: MissionDefinition = MissionAuthoring._copy_mission(panel.model.mission)
	broken_dhd.return_dhd_attachment = &"nonexistent_dhd"
	var issues_dhd: Array[Dictionary] = broken_dhd.validate_issues()
	var err_dhd := _find_issue(issues_dhd, "invalid_return_dhd_anchor")
	check(not err_dhd.is_empty() and str(err_dhd.scope) == "room" and not str(err_dhd.remedy).is_empty(),
		"Expected invalid_return_dhd_anchor with scope & remedy, got: " + str(issues_dhd))

	var cyclic_def: MissionDefinition = MissionAuthoring._copy_mission(panel.model.mission)
	cyclic_def.objectives[0].initially_enabled = false
	cyclic_def.objectives[1].initially_enabled = false
	var t_a := MissionTrigger.new()
	t_a.id = &"cyc_a"
	t_a.condition = "objective_completed"
	t_a.objective_id = cyclic_def.objectives[0].id
	t_a.action = "enable_objective"
	t_a.target_objective_id = cyclic_def.objectives[1].id
	var t_b := MissionTrigger.new()
	t_b.id = &"cyc_b"
	t_b.condition = "objective_completed"
	t_b.objective_id = cyclic_def.objectives[1].id
	t_b.action = "enable_objective"
	t_b.target_objective_id = cyclic_def.objectives[0].id
	cyclic_def.triggers.append(t_a)
	cyclic_def.triggers.append(t_b)
	var issues_cyc: Array[Dictionary] = cyclic_def.validate_issues()
	check(_issue_codes(issues_cyc).has("circular_objective_prerequisite"),
		"Detected circular enable_objective dependency: " + str(issues_cyc))

	# Case B: Alpha Site Rescue draft broken via CLI (`stargate_dhd` return on no-gate layout + GDO conflict + missing require_survivor).
	var rescue_src: MissionDefinition = load(RESCUE_TRES) as MissionDefinition
	var rescue_broken_tx := MissionAuthoring.apply_mission(rescue_src, {
		"version": 1,
		"allow_invalid_draft": true,
		"operations": [
			{"op": "set_operation", "draft_only": true, "operation_id": "op_sprint57_rescue_draft", "brief_what_happened": "DRAFT RESCUE: Vance pinned in Observation Deck by Jaffa captors."},
			{"op": "set_return_rule", "return_mode": "stargate_dhd", "require_gdo_idc": true, "return_gate_room": "cmd_command"},
			{"op": "update_objective", "id": "extract", "require_survivor": false}
		]
	})
	check(rescue_broken_tx.ok and rescue_broken_tx.has("validation_errors"), "allow_invalid_draft permitted saving WIP broken rescue draft")
	var broken_rescue: MissionDefinition = rescue_broken_tx.mission as MissionDefinition
	check(MissionAuthoring.save_mission(broken_rescue, DRAFT_BROKEN, true).is_empty(), "Saved broken WIP rescue draft")

	check(panel.open_mission(DRAFT_BROKEN), "MissionPanel loaded broken rescue draft for diagnosis")
	var diag_codes := _issue_codes(panel.model.issues)
	check(diag_codes.has("missing_return_gate_anchor"), "Diagnosed missing_return_gate_anchor: " + str(diag_codes))
	check(diag_codes.has("broken_survivor_return_rule"), "Diagnosed broken_survivor_return_rule: " + str(diag_codes))
	check("Remedy:" in panel.validation_output.text, "Human Validation UI displays actionable remedy")

	# Direct invalid draft must be rejected by SGC launch gate (`set_draft_mission`)!
	check(not net.set_draft_mission(DRAFT_BROKEN), "NetworkManager refuses invalid draft mission")

	# Repair via Human MissionPanel!
	panel.return_mode_picker.select(0) # direct_extract
	panel.require_gdo_idc_check.button_pressed = false
	panel.return_gate_room_edit.text = ""
	panel.return_dhd_attachment_edit.text = ""
	panel.require_survivor_home_check.button_pressed = true
	panel.apply_return_rule_edits()
	panel.objective_picker.select(1) # extract
	panel._on_objective_selected(1)
	panel.obj_require_survivor_check.button_pressed = true
	panel.apply_objective_edits()
	panel.mission_path.text = DRAFT_RESCUE
	check(panel.model.issues.is_empty(), "Repaired rescue draft has 0 validation issues: " + str(panel.model.issues))
	check(panel.save_current_mission(false), "Saved repaired rescue draft cleanly")

	undo.clear_history()
	undo.free()
	panel_host.queue_free()
	await _frames(2)


func _verify_public_lobby_excludes_drafts() -> void:
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	var lobby := main.current_lobby as LobbyUI
	check(lobby != null, "Lobby loaded cleanly")
	check(lobby.mission_option_button.item_count == 5, "Public Lobby default count stays 5 (drafts & UAT hidden, got %d)" % lobby.mission_option_button.item_count)
	if lobby.show_dev_missions_check != null:
		lobby.show_dev_missions_check.button_pressed = true
		await _frames(1)
		check(lobby.mission_option_button.item_count == 7, "Public Lobby with UAT toggle stays 7 (drafts hidden, got %d)" % lobby.mission_option_button.item_count)
	for idx: int in range(lobby.mission_option_button.item_count):
		var mid: String = str(lobby.mission_option_button.get_item_metadata(idx))
		check(mid != SGCNetworkManager.MISSION_DRAFT_OPERATION, "Public Lobby must never list mission_draft")
	main.queue_free()
	main = null
	await _frames(3)


func _play_draft_from_sgc(draft_path: String, expected_snippet: String, is_rescue: bool) -> void:
	net.disconnect_game(true)
	net.run_seed = 5701 if not is_rescue else 5702
	check(net.set_draft_mission(draft_path), "NetworkManager accepted valid draft: " + draft_path)
	main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	check(net.host_game(0) == OK, "Hosted SGC for draft: " + draft_path)
	net.request_start_game()

	var home: GateRoom = null
	for _f: int in range(900):
		var cur: GateRoom = main.current_gate_room as GateRoom
		if cur != null and main.current_site != null:
			home = cur
			break
		await _frames(1)
	check(home != null, "Home SGC and Site loaded for draft")
	var site: ModularMission = main.current_site as ModularMission
	var session: MissionSession = main.session
	if not site.is_started:
		await site.started
	check(site.setup_errors.is_empty(), "Draft setup clean: " + str(site.setup_errors))
	await _frames(6)

	var terminal: SGCBriefingTerminal = home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	var sgc_dialer: SGCDialingConsole = home.find_child("SGCDialingConsole", true, false) as SGCDialingConsole
	var op1: PlayerController3D = home.players_container.get_node_or_null("1") as PlayerController3D
	check(terminal != null and sgc_dialer != null and op1 != null, "SGC terminal, dialer and op1 ready")
	check("[DRAFT]" in terminal.screen_label.text, "Level 27 terminal marks draft as [DRAFT]")
	check(expected_snippet in home.get_node("Level27Complex/BriefingRoom/BriefingMapEvidenceWall/MapWallLabel").text,
		"Level 27 Map Wall displays edited draft brief: " + expected_snippet)

	op1.global_position = Vector3(0.0, 5.55, 23.2)
	terminal.interact(op1)
	await _frames(2)
	check(home.hud.expedition_panel != null and home.hud.expedition_panel.visible, "Briefing modal opened for draft")
	check(expected_snippet in home.hud.expedition_body_label.text, "HUD modal shows authored draft brief")
	home.hud.close_expedition_briefing()
	check(terminal.authorize_orders(op1), "Commander authorized draft orders")
	await _frames(2)

	# Dial SGC Gate -> cross event horizon.
	home.stargate_mesh.kawoosh_duration_s = 0.08
	op1.global_position = sgc_dialer.global_position + Vector3(0, 0, 1.0)
	sgc_dialer.start_dialing(op1)
	for _g: int in range(7):
		sgc_dialer.input_glyph(sgc_dialer.chevron_sequence[sgc_dialer.current_chevron_index])
	for _w: int in range(60):
		await _frames(1)
		if home.stargate_mesh.current_state == StargateRing.GateState.ACTIVE:
			break
	home.stargate_mesh._on_extraction_entered(op1)
	await _frames(6)
	var op1_site: PlayerController3D = site.players_container.get_node_or_null("1") as PlayerController3D
	check(op1_site != null and session.presented == site, "Operative crossed gate to drafted site")
	for _e: int in range(60):
		if not op1_site.is_emerging_from_wormhole:
			break
		await _frames(1)
	if op1_site.health_component != null:
		op1_site.health_component.current_health = 100000.0
	op1_site.set_physics_process(false)

	# Complete all enabled authored objectives.
	for _step: int in range(16):
		if site.objectives.is_complete():
			break
		var obj: MissionObjective = site.objectives.current()
		var prev_idx: int = site.objectives.index
		if obj.kind == "interact":
			op1_site.global_position = site.objectives.position_of(obj) + Vector3(0, 0.05, 0)
			check(site.objectives.complete_interaction(obj), "Completed interact objective: " + str(obj.id))
		elif obj.kind == "rescue_contact":
			var surv := site.allies_container.get_node_or_null("Survivor1") as MissionSurvivor
			check(surv != null, "Survivor1 present for rescue draft")
			op1_site.global_position = surv.global_position + Vector3(0.4, 0.05, 0.4)
			surv.interact(op1_site)
		elif obj.kind in ["reach", "extract"]:
			var spot := NavigationServer3D.map_get_closest_point(site.level.navigation_map, site.objectives.position_of(obj))
			op1_site.global_position = spot + Vector3(0, 0.05, 0)
			if obj.kind == "extract" and obj.require_survivor:
				var surv := site.allies_container.get_node_or_null("Survivor1") as MissionSurvivor
				if surv != null:
					surv.global_position = spot + Vector3(0.5, 0.05, 0.5)
		for _t: int in range(60):
			await _frames(1)
			if site.objectives.is_complete() or site.objectives.index != prev_idx:
				break
	check(site.objectives.is_complete(), "All objectives completed for draft: " + draft_path)

	if session.expedition_phase < MissionSession.ExpeditionPhase.DEBRIEF_READY and site.dialing_console != null:
		site.stargate_mesh.kawoosh_duration_s = 0.08
		var dhd := site.dialing_console
		op1_site.global_position = dhd.global_position + Vector3(0, 0, 1.2)
		dhd.start_dialing(op1_site)
		for _g2: int in range(7):
			dhd.input_glyph(dhd.chevron_sequence[dhd.current_chevron_index])
		for _b: int in range(4):
			dhd.input_glyph(dhd.gdo_sequence[dhd.gdo_index])
		for _wg: int in range(60):
			await _frames(1)
			if site.stargate_mesh.current_state == StargateRing.GateState.ACTIVE:
				break
		site.stargate_mesh._on_extraction_entered(op1_site)
	for _dr: int in range(180):
		await _frames(1)
		if session.expedition_phase >= MissionSession.ExpeditionPhase.DEBRIEF_READY:
			break
	check(session.expedition_phase == MissionSession.ExpeditionPhase.DEBRIEF_READY,
		"Entered playable DEBRIEF_READY at SGC for draft: " + draft_path)
	if is_rescue:
		check("RECOVERED ALIVE AT SGC" in str(session.last_debrief.get("survivor_status", "")),
			"Rescue debrief records survivor recovery status: " + str(session.last_debrief))

	var op1_home: PlayerController3D = home.players_container.get_node_or_null("1") as PlayerController3D
	check(op1_home != null and terminal.file_debrief(op1_home), "Filed Level 27 debrief for draft")
	await _frames(3)
	check(session.expedition_phase == MissionSession.ExpeditionPhase.CONCLUDED and session.result == 1,
		"Draft mission concluded cleanly")
	check(session.timeline.size() >= 5, "Compact timeline recorded expedition events")

	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	main.queue_free()
	main = null
	await _frames(3)
	net.disconnect_game(true)


func run() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	var cm: Node = root.get_node_or_null("CampaignManager")
	if cm != null and cm.has_method(&"reset_campaign"):
		cm.call(&"reset_campaign")

	await _verify_canonical_fixtures()
	await _verify_human_cli_round_trip()
	await _verify_public_lobby_excludes_drafts()
	await _play_draft_from_sgc(DRAFT_EXPEDITION, "HUMAN EDIT:", false)
	await _play_draft_from_sgc(DRAFT_RESCUE, "DRAFT RESCUE:", true)

	print("PASS Sprint 57 canonical operation fixtures, Human/CLI round-trip, broken return-rule diagnosis/repair, Lobby isolation, and deterministic SGC draft playthroughs")
	await preload("res://tests/support/finish.gd").success(self)
