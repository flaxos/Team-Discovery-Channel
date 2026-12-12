class_name SGCBriefingTerminal
extends Node3D
## Interactive Briefing Terminal in SGC Level 27 Briefing Room.
## Displays live campaign status, stage briefing, gate chevron coordinates,
## and operational history to SG operatives.

@onready var interact_area: Area3D = $InteractArea if has_node("InteractArea") else null
@onready var prompt_label: Label3D = $PromptLabel if has_node("PromptLabel") else null
@onready var screen_label: Label3D = $ScreenLabel if has_node("ScreenLabel") else null
@onready var status_light: OmniLight3D = $StatusLight if has_node("StatusLight") else null

var active_player: PlayerController3D = null
var _campaign_manager: Node = null
var _session_bound: Node = null


func _ready() -> void:
	if interact_area != null:
		interact_area.body_entered.connect(_on_body_entered)
		interact_area.body_exited.connect(_on_body_exited)

	_campaign_manager = get_node_or_null("/root/CampaignManager")
	if _campaign_manager != null:
		if _campaign_manager.has_signal(&"campaign_state_synced") and not _campaign_manager.is_connected(&"campaign_state_synced", _update_display):
			_campaign_manager.connect(&"campaign_state_synced", _update_display)
		if _campaign_manager.has_signal(&"campaign_stage_advanced") and not _campaign_manager.is_connected(&"campaign_stage_advanced", _on_campaign_stage_advanced):
			_campaign_manager.connect(&"campaign_stage_advanced", _on_campaign_stage_advanced)
		if _campaign_manager.has_signal(&"campaign_completed_event") and not _campaign_manager.is_connected(&"campaign_completed_event", _on_campaign_completed):
			_campaign_manager.connect(&"campaign_completed_event", _on_campaign_completed)
		if _campaign_manager.has_signal(&"campaign_reset_event") and not _campaign_manager.is_connected(&"campaign_reset_event", _update_display):
			_campaign_manager.connect(&"campaign_reset_event", _update_display)

	_update_display()
	call_deferred("_bind_session")


func _bind_session() -> void:
	var sess: Node = _resolve_session()
	if sess != null and sess != _session_bound:
		_session_bound = sess
		if sess.has_signal(&"expedition_state_changed") and not sess.is_connected(&"expedition_state_changed", _on_expedition_state_changed):
			sess.connect(&"expedition_state_changed", _on_expedition_state_changed)
	_update_display()


func _resolve_session() -> Node:
	var world: Node = MissionWorld.of(self)
	if world != null and world.get(&"session") != null:
		return world.get(&"session") as Node
	return null


func _on_expedition_state_changed(_state: Dictionary) -> void:
	_update_display()


func _exit_tree() -> void:
	if is_instance_valid(_session_bound) and _session_bound.has_signal(&"expedition_state_changed") and _session_bound.is_connected(&"expedition_state_changed", _on_expedition_state_changed):
		_session_bound.disconnect(&"expedition_state_changed", _on_expedition_state_changed)
	_session_bound = null
	if not is_instance_valid(_campaign_manager):
		_campaign_manager = null
		return
	if _campaign_manager.has_signal(&"campaign_state_synced") and _campaign_manager.is_connected(&"campaign_state_synced", _update_display):
		_campaign_manager.disconnect(&"campaign_state_synced", _update_display)
	if _campaign_manager.has_signal(&"campaign_stage_advanced") and _campaign_manager.is_connected(&"campaign_stage_advanced", _on_campaign_stage_advanced):
		_campaign_manager.disconnect(&"campaign_stage_advanced", _on_campaign_stage_advanced)
	if _campaign_manager.has_signal(&"campaign_completed_event") and _campaign_manager.is_connected(&"campaign_completed_event", _on_campaign_completed):
		_campaign_manager.disconnect(&"campaign_completed_event", _on_campaign_completed)
	if _campaign_manager.has_signal(&"campaign_reset_event") and _campaign_manager.is_connected(&"campaign_reset_event", _update_display):
		_campaign_manager.disconnect(&"campaign_reset_event", _update_display)
	_campaign_manager = null


func _on_campaign_stage_advanced(_idx: int, _data: Dictionary) -> void:
	_update_display()


func _on_campaign_completed(_summary: Dictionary) -> void:
	_update_display()


func _on_body_entered(body: Node3D) -> void:
	var player := body as PlayerController3D
	if player != null and (not multiplayer.has_multiplayer_peer() or player.is_multiplayer_authority()):
		active_player = player
		if prompt_label != null:
			prompt_label.visible = true


func _on_body_exited(body: Node3D) -> void:
	if body == active_player:
		active_player = null
		if prompt_label != null:
			prompt_label.visible = false


func interact(player: PlayerController3D) -> void:
	if not is_instance_valid(player):
		return
	_bind_session()
	var sess: Node = _resolve_session()
	var world: Node = MissionWorld.of(self)
	var hud: Variant = world.get(&"hud") if world != null else null
	if player.is_local_authority and hud != null:
		var use_expedition: bool = (
			sess != null
			and (
				(sess.has_method(&"is_sgc_expedition_enabled") and bool(sess.call(&"is_sgc_expedition_enabled")))
				or (sess.has_method(&"is_campaign_expedition") and bool(sess.call(&"is_campaign_expedition")))
			)
		)
		if use_expedition and hud.has_method(&"open_expedition_briefing"):
			hud.call(&"open_expedition_briefing", sess, self, player)
		elif world != null and str(world.get(&"mission_id")) == SGCNetworkManager.MISSION_SGC_DEFENSE and hud.has_method(&"open_defense_emergency_briefing"):
			hud.call(&"open_defense_emergency_briefing", world, self, player)
	print("SGCBriefingTerminal: Accessed by operative %s" % player.name)


func authorize_orders(player: PlayerController3D) -> bool:
	var sess: Node = _resolve_session()
	if sess == null or not sess.has_method(&"request_authorize_orders"):
		return false
	var peer_id: int = player.controller_peer() if is_instance_valid(player) else 0
	if peer_id <= 0: return false
	return bool(sess.call(&"request_authorize_orders", peer_id))


func revise_orders(player: PlayerController3D) -> bool:
	var sess: Node = _resolve_session()
	if sess == null or not sess.has_method(&"request_revise_orders"):
		return false
	var peer_id: int = player.controller_peer() if is_instance_valid(player) else 0
	if peer_id <= 0: return false
	return bool(sess.call(&"request_revise_orders", peer_id))


func file_debrief(player: PlayerController3D) -> bool:
	var sess: Node = _resolve_session()
	if sess == null or not sess.has_method(&"request_conclude_debrief"):
		return false
	var peer_id: int = player.controller_peer() if is_instance_valid(player) else 0
	if peer_id <= 0: return false
	return bool(sess.call(&"request_conclude_debrief", peer_id))


func _update_wall_boards(map_text: String, map_col: Color, intel_text: String, intel_col: Color, prec_text: String, prec_col: Color) -> void:
	var wall := get_parent().get_node_or_null("BriefingMapEvidenceWall") if get_parent() != null else null
	if wall == null:
		return
	var map_lbl := wall.get_node_or_null("MapWallLabel") as Label3D
	if map_lbl != null:
		map_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		map_lbl.font_size = 24
		map_lbl.pixel_size = 0.0032
		map_lbl.width = 1050.0
		map_lbl.text = map_text
		map_lbl.modulate = map_col
	var intel_lbl := wall.get_node_or_null("IntelWallLabel") as Label3D
	if intel_lbl != null:
		intel_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		intel_lbl.font_size = 22
		intel_lbl.pixel_size = 0.003
		intel_lbl.width = 1000.0
		intel_lbl.text = intel_text
		intel_lbl.modulate = intel_col
	var prec_lbl := wall.get_node_or_null("PrecautionsWallLabel") as Label3D
	if prec_lbl != null:
		prec_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		prec_lbl.font_size = 22
		prec_lbl.pixel_size = 0.003
		prec_lbl.width = 1000.0
		prec_lbl.text = prec_text
		prec_lbl.modulate = prec_col


func _update_expedition_display(sess: Node) -> void:
	var brief: Dictionary = sess.call(&"get_expedition_brief") as Dictionary
	var phase: int = int(brief.get("phase", 0))
	var auth: bool = bool(brief.get("orders_authorized", false))
	var rev: int = int(brief.get("orders_revision", 0))
	var is_draft: bool = bool(brief.get("draft_only", false))
	var display_title: String = ("[DRAFT] " + str(brief.get("title", "EXPEDITION"))) if is_draft else str(brief.get("title", "EXPEDITION"))
	var target_label: String = str(brief.get("target_code", "P3X-421"))
	var arm: Dictionary = brief.get("armoury_readiness", {}) as Dictionary
	var readiness_line: String = "%d OPERATIVE(S) LOGGED AT ARMOURY" % arm.size()
	if not arm.is_empty():
		var parts: Array[String] = []
		for pid_v: Variant in arm.keys():
			var row: Dictionary = arm[pid_v] as Dictionary
			var kit: String = str(row.get("kit_choice", "ISSUED")).to_upper()
			var ok_tag: String = "READY" if bool(row.get("resupplied", false)) or bool(row.get("armor_checked", false)) else "KIT"
			parts.append("%s:%s/%s" % [str(row.get("callsign", "OP")), kit, ok_tag])
		readiness_line = " | ".join(parts)

	var debrief: Dictionary = brief.get("debrief", {}) as Dictionary
	if phase >= 3 and not debrief.is_empty():
		var ev_arr: Array = debrief.get("evidence_recovered", []) as Array
		var ev_text: String = "NONE" if ev_arr.is_empty() else "\n- ".join(ev_arr)
		var ret_list: Array = debrief.get("returned_operatives", []) as Array
		var home_only: Array = debrief.get("home_only_operatives", []) as Array
		var lost_list: Array = debrief.get("lost_operatives", []) as Array
		screen_label.text = "%s — SGC DEBRIEF READY\n=================================\nRETURNED: %s\nSTAYED SGC: %s | LOST: %s\nPRESS [E] TO FILE FINAL DEBRIEF REPORT" % [
			display_title,
			"NONE" if ret_list.is_empty() else ", ".join(ret_list),
			"NONE" if home_only.is_empty() else ", ".join(home_only),
			"NONE" if lost_list.is_empty() else ", ".join(lost_list),
		]
		screen_label.modulate = Color(0.3, 1.0, 0.55)
		if status_light != null:
			status_light.light_color = Color(0.2, 1.0, 0.45)
		if prompt_label != null:
			prompt_label.text = "[E] OPEN SGC DEBRIEF & EVIDENCE LOG"
		_update_wall_boards(
			"%s DEBRIEF MAP\nRETURNED: %d | STAYED SGC: %d | LOST: %d\nNEXT: %s" % [
				target_label, ret_list.size(), home_only.size(), lost_list.size(), str(debrief.get("next_assignment_impact", ""))
			],
			Color(0.35, 1.0, 0.55),
			"EVIDENCE REACHED EARTH:\n- %s\n%s | %s" % [ev_text, str(debrief.get("objectives", "")), str(debrief.get("kills", ""))],
			Color(1.0, 0.9, 0.4),
			"MISSION DISPOSITION\n%s\n%s" % [str(debrief.get("status", "")), "PRESS [E] AT TERMINAL TO CONCLUDE"],
			Color(0.45, 0.95, 1.0)
		)
		return

	var status_tag: String = "AUTHORIZED (REV %d)" % rev if auth else "PENDING HOST AUTHORIZATION (REV %d)" % rev
	screen_label.text = "%s\n=================================\nSTATUS: %s\nROUTE: %s\nARMOURY: %s\n\nPRESS [E] FOR FULL BRIEF & AUTHORIZATION" % [
		display_title,
		status_tag,
		str(brief.get("route_cue", "")),
		readiness_line,
	]
	screen_label.modulate = Color(0.35, 0.95, 0.65) if auth else Color(1.0, 0.85, 0.3)
	if status_light != null:
		status_light.light_color = Color(0.2, 0.95, 0.45) if auth else Color(1.0, 0.72, 0.2)
	if prompt_label != null:
		prompt_label.text = "[E] REVIEW ORDERS / TERMINAL" if auth else "[E] REVIEW BRIEF & AUTHORIZE ORDERS"
	_update_wall_boards(
		"SGC EXPEDITION MAP — %s%s\nSTATUS: %s\nWHAT HAPPENED:\n%s" % [
			target_label,
			" [DRAFT]" if is_draft else "",
			status_tag,
			str(brief.get("what_happened", "")),
		],
		Color(0.35, 0.98, 0.65) if auth else Color(0.55, 0.9, 1.0),
		"OBJECTIVE & UNKNOWNS (%s)\nBRING BACK:\n%s\nUNKNOWNS:\n%s" % [
			target_label,
			str(brief.get("must_bring_back", "")),
			str(brief.get("unknowns", "")),
		],
		Color(1.0, 0.88, 0.45),
		"PRECAUTIONS, KIT & RETURN\n%s\nRETURN PROTOCOL:\n%s\nARMOURY: %s" % [
			str(brief.get("precautions", "")),
			str(brief.get("how_to_return", "")),
			readiness_line,
		],
		Color(0.45, 0.98, 0.68)
	)


func _update_display() -> void:
	if not is_inside_tree() or screen_label == null:
		return
	var campaign_mgr: Node = _campaign_manager if is_instance_valid(_campaign_manager) else get_node_or_null("/root/CampaignManager")
	var sess: Node = _resolve_session()
	if (campaign_mgr == null or not campaign_mgr.get("is_campaign_active")) and sess != null and sess.has_method(&"is_sgc_expedition_enabled") and bool(sess.call(&"is_sgc_expedition_enabled")):
		_update_expedition_display(sess)
		return

	if campaign_mgr == null or not campaign_mgr.get("is_campaign_active"):
		var world: Node = MissionWorld.of(self)
		if world != null and str(world.get(&"mission_id")) == SGCNetworkManager.MISSION_SGC_DEFENSE and world.has_method(&"get_defense_emergency_brief"):
			var eb: Dictionary = world.call(&"get_defense_emergency_brief") as Dictionary
			screen_label.text = "SGC EMERGENCY DIRECTIVE\n=================================\nSTATUS: FOOTHOLD DEFENSE ACTIVE\nWAVES: %d / %d CLEARED\nEVACUATION DESTINATION:\n[ %s ]\n\nPRESS [E] FOR EMERGENCY BRIEF" % [
				int(eb.get("completed_incursions", 0)),
				int(eb.get("target_incursions", 3)),
				str(eb.get("target_code", "P4X-650 (ALPHA SITE)")),
			]
			screen_label.modulate = Color(1.0, 0.45, 0.3)
			if status_light != null:
				status_light.light_color = Color(1.0, 0.25, 0.2)
			if prompt_label != null:
				prompt_label.text = "[E] SGC EMERGENCY BRIEFING & EVAC ORDERS"
			_update_wall_boards(
				"SGC EMERGENCY — %s\n%s" % [str(eb.get("target_code", "P4X-650")), str(eb.get("what_happened", ""))],
				Color(1.0, 0.5, 0.35),
				"OBJECTIVE & EVACUATION\n%s\n%s" % [str(eb.get("must_bring_back", "")), str(eb.get("unknowns", ""))],
				Color(1.0, 0.85, 0.35),
				"PRECAUTIONS & EVAC\n%s\n%s" % [str(eb.get("precautions", "")), str(eb.get("how_to_return", ""))],
				Color(0.45, 0.95, 1.0)
			)
			return
		var standby := "SGC MISSION BRIEFING TERMINAL\n=================================\nSTATUS: STANDBY — ALL QUIET\nNO ACTIVE CAMPAIGN OPERATION\n\nAccess lobby or select Campaign Mode\nto initiate an expeditionary directive."
		if campaign_mgr != null and campaign_mgr.has_method(&"get_career_records"):
			var rec: Dictionary = campaign_mgr.call(&"get_career_records")
			var clears: int = int(rec.get("total_completions", 0))
			if clears > 0:
				standby += "\n\nSERVICE RECORD: %d CLEARED | BEST: %s (%s)" % [
					clears,
					str(rec.get("best_rating", "A")),
					str(rec.get("highest_difficulty_name", "Easy")).to_upper()
				]
		screen_label.text = standby
		screen_label.modulate = Color(0.4, 0.8, 1.0)
		if status_light != null:
			status_light.light_color = Color(0.2, 0.6, 1.0)
		return

	var is_completed: bool = campaign_mgr.get("campaign_completed")
	var stage_idx: int = int(campaign_mgr.get("current_stage_index"))
	var stage_data: Dictionary = campaign_mgr.call(&"get_current_stage")
	var campaign_title: String = str(campaign_mgr.get("active_campaign").title) if campaign_mgr.get("active_campaign") != null else "OPERATION"
	var tier_label: String = MissionDifficulty.tier_name(int(campaign_mgr.get("campaign_difficulty"))).to_upper()
	var seed_val: int = int(campaign_mgr.get("run_seed"))
	var mods: PackedStringArray = MissionDifficulty.modifier_names(campaign_mgr.get("active_modifiers"))
	var mod_line: String = "" if mods.is_empty() else "\nMUTATORS: %s" % ", ".join(mods)

	if is_completed:
		var summary: Dictionary = campaign_mgr.call(&"get_campaign_summary")
		var honors: Array = summary.get("honors", [])
		var honors_line: String = "" if honors.is_empty() else "\nHONORS: %s" % ", ".join(honors)
		var total_losses: int = int(summary.get("total_losses", 0))
		var loss_tag: String = "ALL RETURNED" if total_losses == 0 else ("%d LOSS" % total_losses if total_losses == 1 else "%d LOSSES" % total_losses)
		var challenge_text: String = str(summary.get("challenge_summary", tier_label))
		var ep: Dictionary = summary.get("episode_debrief", {}) as Dictionary
		var threat_res: String = str(ep.get("threat_resolution", ""))
		var threat_line: String = "" if threat_res.is_empty() else "\nTHREAT RESOLUTION: %s" % threat_res
		var retries_val: int = int(ep.get("total_retries", 0))
		var opt_count: int = (ep.get("optional_payoffs", []) as Array).size()
		screen_label.text = "CAMPAIGN VICTORY — %s\n=================================\nALL %d OPERATIONAL STAGES ACCOMPLISHED\nCHALLENGE: %s | SQUAD GRADE: %s (%s) | SEED: #%d%s\nTOTAL HOSTILES ELIMINATED: %d | RETRIES: %d | OPTIONAL INTEL: %d%s%s\nSTATUS: MISSION COMPLETE — SGC SECURE" % [
			campaign_title.to_upper(),
			int(summary.get("total_stages", 0)),
			challenge_text,
			str(summary.get("rating", "A")),
			loss_tag,
			seed_val,
			mod_line,
			int(summary.get("total_kills", 0)),
			retries_val,
			opt_count,
			threat_line,
			honors_line
		]
		screen_label.modulate = Color(0.2, 1.0, 0.4)
		if status_light != null:
			status_light.light_color = Color(0.2, 1.0, 0.3)
		return

	var stage_title: String = str(stage_data.get("stage_title", "Stage %d" % (stage_idx + 1)))
	var chevrons: Array = stage_data.get("chevron_sequence", [])
	var glyph_str := "  >  ".join(chevrons)
	var targets: String = str(stage_data.get("target_objectives_summary", ""))
	var stage_var: Dictionary = campaign_mgr.call(&"get_stage_variant", stage_idx) if campaign_mgr.has_method(&"get_stage_variant") else {}
	var var_label: String = str(stage_var.get("objective_variant_label", "STANDARD DIRECTIVE"))
	var prior_intel: String = str(campaign_mgr.call(&"get_previous_stage_intel")) if campaign_mgr.has_method(&"get_previous_stage_intel") else ""
	var prior_block: String = "" if prior_intel.is_empty() else "\nPRIOR INTEL: %s" % prior_intel
	var carry_block: String = ""
	if stage_idx > 0 and campaign_mgr.has_method(&"format_carryover_summary"):
		carry_block = "\nCARRIED STATE: %s (RESUPPLY IN ARMOURY)" % str(campaign_mgr.call(&"format_carryover_summary"))
	var payoff_block: String = ""
	if campaign_mgr.has_method(&"get_active_optional_payoffs"):
		var opt_arr: Array = campaign_mgr.call(&"get_active_optional_payoffs", stage_idx) as Array
		if not opt_arr.is_empty():
			var opt_bits: Array[String] = []
			for o_v: Variant in opt_arr:
				if o_v is Dictionary:
					var o_d: Dictionary = o_v as Dictionary
					opt_bits.append("%s (%s)" % [str(o_d.get("title", "")), str(o_d.get("payoff", ""))])
			payoff_block = "\nOPTIONAL PAYOFF: %s" % "; ".join(opt_bits)
	var recap_tag: String = " | RECAP: CONFIRMED" if (stage_idx > 0 and bool(campaign_mgr.get("compact_recap_confirmed"))) else ""

	screen_label.text = "%s — STAGE %d\n=================================\n%s\nTIER: %s | SEED: #%d | VARIANT: %s%s%s%s%s%s\n\nOBJECTIVES:\n%s\n\nDEPLOY: LVL 28 CONTROL ROOM DIALING CONSOLE\nGATE ADDRESS:\n[ %s ]" % [
		campaign_title.to_upper(),
		stage_idx + 1,
		stage_title,
		tier_label,
		seed_val,
		var_label,
		recap_tag,
		mod_line,
		prior_block,
		carry_block,
		payoff_block,
		targets,
		glyph_str
	]
	screen_label.modulate = Color(1.0, 0.85, 0.3)
	if status_light != null:
		status_light.light_color = Color(1.0, 0.7, 0.2)
	if sess != null and sess.has_method(&"get_expedition_brief"):
		var camp_brief: Dictionary = sess.call(&"get_expedition_brief") as Dictionary
		var d_q: String = str(camp_brief.get("discovery_question", ""))
		var d_cue: String = str(camp_brief.get("decision_cue", ""))
		var extra_q: String = "" if d_q.is_empty() else ("\nDISCOVERY: %s" % d_q)
		var extra_c: String = "" if d_cue.is_empty() else ("\nDECISION: %s" % d_cue)
		_update_wall_boards(
			"%s\nTARGET: %s\n%s%s" % [str(camp_brief.get("title", "")), str(camp_brief.get("target_code", "")), str(camp_brief.get("what_happened", "")), extra_q],
			Color(0.55, 0.9, 1.0),
			"OBJECTIVES & DECISIONS\n%s%s\n%s%s" % [str(camp_brief.get("must_bring_back", "")), extra_c, str(camp_brief.get("unknowns", "")), payoff_block],
			Color(1.0, 0.88, 0.45),
			"PRECAUTIONS & RETURN\n%s\n%s" % [str(camp_brief.get("precautions", "")), str(camp_brief.get("how_to_return", ""))],
			Color(0.45, 0.98, 0.68)
		)
