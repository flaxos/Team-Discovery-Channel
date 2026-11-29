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


func _exit_tree() -> void:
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
	_update_display()
	print("SGCBriefingTerminal: Accessed by operative %s" % player.name)


func _update_display() -> void:
	if not is_inside_tree() or screen_label == null:
		return
	var campaign_mgr: Node = _campaign_manager if is_instance_valid(_campaign_manager) else get_node_or_null("/root/CampaignManager")

	if campaign_mgr == null or not campaign_mgr.get("is_campaign_active"):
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
		screen_label.text = "CAMPAIGN VICTORY — %s\n=================================\nALL %d OPERATIONAL STAGES ACCOMPLISHED\nCHALLENGE: %s | SQUAD GRADE: %s (%s) | SEED: #%d%s\nTOTAL HOSTILES ELIMINATED: %d%s\nSTATUS: MISSION COMPLETE — SGC SECURE" % [
			campaign_title.to_upper(),
			int(summary.get("total_stages", 0)),
			challenge_text,
			str(summary.get("rating", "A")),
			loss_tag,
			seed_val,
			mod_line,
			int(summary.get("total_kills", 0)),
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

	screen_label.text = "%s — STAGE %d\n=================================\n%s\nTIER: %s | SEED: #%d | VARIANT: %s%s%s%s\n\nOBJECTIVES:\n%s\n\nDEPLOY: LVL 28 CONTROL ROOM DIALING CONSOLE\nGATE ADDRESS:\n[ %s ]" % [
		campaign_title.to_upper(),
		stage_idx + 1,
		stage_title,
		tier_label,
		seed_val,
		var_label,
		mod_line,
		prior_block,
		carry_block,
		targets,
		glyph_str
	]
	screen_label.modulate = Color(1.0, 0.85, 0.3)
	if status_light != null:
		status_light.light_color = Color(1.0, 0.7, 0.2)
