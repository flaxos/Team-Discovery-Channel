class_name MissionDefinition
extends Resource
## Data for a modular mission: the level, its ordered objectives, its patrols and how the
## compound responds once it knows the squad is there. Shown in the HUD banner while it runs.
@export var title: String = ""
@export var layout: LevelLayout
@export var objectives: Array[MissionObjective] = []
@export var patrols: Array[MissionPatrol] = []
## Consoles an alerted Jaffa can reach to raise the alarm. None: the alarm cannot be raised.
@export var alarms: Array[MissionAlarm] = []
## Jaffa that arrive after the alarm. Needs at least one alarm console.
@export var reinforcements: Array[MissionReinforcement] = []
## One-shot objective/alarm conditions that release security doors or start extraction time.
@export var triggers: Array[MissionTrigger] = []
## Optional Airman fireteam staged on either side of the authored entry marker.
@export var airman_support := false
## Optional per-run objective variations (Milestone CA-2).
@export var objective_variants: Array[MissionObjectiveVariant] = []
## Optional named exterior markers provided by a sibling OutdoorBoundary (roadmap OW-0 / D-006).
## Interior-only missions leave this empty.
@export var exterior_markers: PackedStringArray = PackedStringArray()
## Optional exterior portals ("<instance_id>/<socket_id>") bridging separate buildings
## via a sibling OutdoorBoundary. Leave empty for pure-interior or single-building layouts.
@export var exterior_portals: PackedStringArray = PackedStringArray()

@export_group("SGC Operation")
@export var operation_id: StringName = &""
@export var draft_only: bool = false
@export var practice_only: bool = false
@export var target_code: String = ""
@export var short_brief: String = ""
@export_multiline var brief_what_happened: String = ""
@export_multiline var brief_must_bring_back: String = ""
@export_multiline var brief_unknowns: String = ""
@export_multiline var brief_precautions: String = ""
@export_multiline var brief_how_to_return: String = ""
@export var kit_suggestions: PackedStringArray = PackedStringArray()

@export_group("Return & Debrief Contract")
@export_enum("direct_extract", "stargate_dhd", "sgc_evac") var return_mode: String = "direct_extract"
@export var require_host_orders: bool = false
@export var require_gdo_idc: bool = false
@export var return_gate_room: StringName = &""
@export var return_dhd_attachment: StringName = &""
@export var require_survivor_home: bool = false
@export var debrief_evidence: PackedStringArray = PackedStringArray()
@export_multiline var next_assignment_victory: String = ""
@export_multiline var next_assignment_alerted: String = ""
@export_multiline var next_assignment_failure: String = ""
@export var campaign_next_stage_id: StringName = &""
@export var recommended_next_mission_id: String = ""
@export_group("Air Support")
@export var air_raid_gliders: int = 0
@export var air_raid_on_alarm: bool = false


static func parse_patrol_room(entry: String) -> Dictionary:
	if entry.begins_with("exterior:"):
		return {"room": &"exterior", "marker": StringName(entry.substr(9))}
	return {"room": StringName(entry), "marker": &""}


func has_rescue_survivor() -> bool:
	for obj: MissionObjective in objectives:
		if obj != null and obj.kind == "rescue_contact":
			return true
	return false


func objective_variant_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for variant: MissionObjectiveVariant in objective_variants:
		if variant != null and not str(variant.id).is_empty():
			entries.append({"id": str(variant.id), "label": variant.label})
	return entries


func find_variant(variant_id: StringName) -> MissionObjectiveVariant:
	if str(variant_id).is_empty():
		return null
	for variant: MissionObjectiveVariant in objective_variants:
		if variant != null and variant.id == variant_id:
			return variant
	return null


## Returns `Resource` (not `MissionDefinition`) because naming its own class inside a script
## creates a GDScript reference cycle with LevelRoomComposer/StargateRing that leaks at exit.
func with_variant(variant_id: StringName) -> Resource:
	if str(variant_id).is_empty() or variant_id == &"standard":
		return self
	var variant: MissionObjectiveVariant = find_variant(variant_id)
	if variant == null or variant.bonus_objectives.is_empty():
		return self
	var copy: Resource = duplicate(false)
	if copy == null:
		return self
	var existing_ids := {}
	for existing_obj: MissionObjective in objectives:
		if existing_obj != null and existing_obj.id != &"":
			existing_ids[existing_obj.id] = true
	var next_objectives: Array[MissionObjective] = []
	var inserted := false
	for obj: MissionObjective in objectives:
		if not inserted and obj != null and variant.insert_before_id != &"" and obj.id == variant.insert_before_id:
			for bonus: MissionObjective in variant.bonus_objectives:
				if bonus != null and not existing_ids.has(bonus.id):
					next_objectives.append(bonus)
					existing_ids[bonus.id] = true
			inserted = true
		next_objectives.append(obj)
	if not inserted:
		var fallback: Array[MissionObjective] = []
		for i: int in range(next_objectives.size()):
			var obj: MissionObjective = next_objectives[i]
			if not inserted and obj != null and obj.kind == "extract":
				for bonus: MissionObjective in variant.bonus_objectives:
					if bonus != null and not existing_ids.has(bonus.id):
						fallback.append(bonus)
						existing_ids[bonus.id] = true
				inserted = true
			fallback.append(obj)
		next_objectives = fallback
	var empty_variants: Array[MissionObjectiveVariant] = []
	copy.set(&"objectives", next_objectives)
	copy.set(&"objective_variants", empty_variants)
	return copy


func has_operation_brief() -> bool:
	return (
		operation_id != &""
		or not target_code.strip_edges().is_empty()
		or not short_brief.strip_edges().is_empty()
		or not brief_what_happened.strip_edges().is_empty()
		or not brief_must_bring_back.strip_edges().is_empty()
		or not brief_how_to_return.strip_edges().is_empty()
	)


func build_orders_preview() -> Dictionary:
	var obj_summaries: Array = []
	for obj: MissionObjective in objectives:
		if obj == null:
			continue
		obj_summaries.append({
			"id": str(obj.id),
			"kind": obj.kind,
			"room": str(obj.room),
			"require_survivor": obj.require_survivor,
			"initially_enabled": obj.initially_enabled,
			"text": obj.text
		})
	return {
		"operation_id": str(operation_id),
		"draft_only": draft_only,
		"practice_only": practice_only,
		"title": title,
		"target_code": target_code,
		"short_brief": short_brief,
		"what_happened": brief_what_happened,
		"must_bring_back": brief_must_bring_back,
		"unknowns": brief_unknowns,
		"precautions": brief_precautions,
		"how_to_return": brief_how_to_return,
		"kit_suggestions": Array(kit_suggestions),
		"return_mode": return_mode,
		"require_host_orders": require_host_orders,
		"require_gdo_idc": require_gdo_idc,
		"return_gate_room": str(return_gate_room),
		"return_dhd_attachment": str(return_dhd_attachment),
		"require_survivor_home": require_survivor_home,
		"debrief_evidence": Array(debrief_evidence),
		"recommended_next_mission_id": recommended_next_mission_id,
		"objectives": obj_summaries
	}


func has_stargate_in_room(room_id: StringName) -> bool:
	if layout == null or room_id == &"" or room_id == &"exterior":
		return false
	var item: LevelModuleInstance = layout.instance(room_id)
	if item == null or item.module == null:
		return false
	if item.room_preset != null and item.room_preset.id == &"stargate_dhd":
		return true
	for att: LevelRoomAttachment in LevelRoomComposer.resolved(item):
		if att != null and (att.component == &"gate" or att.id == &"Stargate" or att.id == &"stargate"):
			return true
	return false


static func _issue_entry(
	code: String,
	scope: String,
	target_id: String,
	reason: String,
	remedy: String,
	instance_ids: Array = [],
	socket_ids: Array = []
) -> Dictionary:
	return {
		"code": code,
		"scope": scope,
		"target_id": target_id,
		"reason": reason,
		"remedy": remedy,
		"instance_ids": instance_ids,
		"socket_ids": socket_ids
	}


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for entry: Dictionary in validate_issues():
		errors.append(str(entry.get("reason", "")))
	return errors


func validate_issues() -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	if layout == null or objectives.is_empty():
		issues.append(
			_issue_entry(
				"missing_layout_or_objectives",
				"operation",
				str(operation_id),
				"Mission needs a layout and at least one objective",
				"Assign a valid LevelLayout resource and at least one objective ending in extraction."
			)
		)
		return issues
	for layout_err: String in LevelLayoutValidator.validate(layout, true, exterior_portals):
		issues.append(
			_issue_entry(
				layout_err.get_slice(":", 0).to_lower().replace(" ", "_"),
				"layout",
				str(layout.resource_path),
				layout_err,
				"Repair the referenced LevelLayout geometry, sockets, or presets."
			)
		)
	if not exterior_portals.is_empty():
		var connected_indoor := {}
		for edge: LevelModuleConnection in layout.connections:
			connected_indoor["%s/%s" % [edge.from_instance, edge.from_socket]] = true
			connected_indoor["%s/%s" % [edge.to_instance, edge.to_socket]] = true
		var seen_portals := {}
		for raw_key: String in exterior_portals:
			var parts := raw_key.split("/")
			if parts.size() != 2 or parts[0].is_empty() or parts[1].is_empty():
				issues.append(_issue_entry("invalid_exterior_portal", "room", raw_key, "Malformed exterior portal declaration: " + raw_key, "Use '<instance_id>/<socket_id>'."))
				continue
			if seen_portals.has(raw_key):
				issues.append(_issue_entry("duplicate_exterior_portal", "room", raw_key, "Duplicate exterior portal declaration: " + raw_key, "Remove duplicate exterior portal entry."))
				continue
			seen_portals[raw_key] = true
			if connected_indoor.has(raw_key):
				issues.append(_issue_entry("exterior_portal_connected", "room", raw_key, "Exterior portal is already connected indoors: " + raw_key, "Choose an open socket or remove the indoor link.", [parts[0]]))
				continue
			var inst_id := StringName(parts[0])
			var sock_id := StringName(parts[1])
			var portal_item := layout.instance(inst_id)
			if portal_item == null or portal_item.module == null:
				issues.append(_issue_entry("unknown_exterior_portal_instance", "room", parts[0], "Unknown exterior portal instance: " + raw_key, "Reference an existing room instance ID.", [parts[0]]))
				continue
			if portal_item.module.socket(sock_id) == null or not portal_item.allows(sock_id):
				issues.append(_issue_entry("unknown_exterior_portal_socket", "room", raw_key, "Unknown or disabled exterior portal socket: " + raw_key, "Select an enabled doorway socket on the module.", [parts[0]]))
	var ids := {}
	var obj_by_id := {}
	var disabled_objectives := {}
	var seen_rescue_contact := false
	for objective: MissionObjective in objectives:
		if objective == null or objective.id == &"" or ids.has(objective.id):
			issues.append(_issue_entry("invalid_objective_id", "objective", str(objective.id) if objective != null else "", "Duplicate/empty objective id", "Give every objective a unique non-empty id."))
			continue
		ids[objective.id] = true
		obj_by_id[objective.id] = objective
		if not objective.initially_enabled:
			disabled_objectives[objective.id] = true
		if objective.room == &"exterior":
			if objective.kind == "interact":
				if objective.attachment != &"" or objective.marker == &"" or not exterior_markers.has(str(objective.marker)):
					issues.append(_issue_entry("invalid_exterior_objective", "objective", str(objective.id), "Exterior interact objective requires a listed exterior marker and empty attachment: %s" % objective.id, "Set an exterior marker in exterior_markers and clear attachment."))
			elif objective.kind not in ["reach", "extract"]:
				issues.append(_issue_entry("invalid_exterior_objective", "objective", str(objective.id), "Exterior objective must be reach, extract, or marker interact: %s" % objective.id, "Use reach/extract/marker-interact for exterior objectives or place inside an interior room."))
			elif objective.marker == &"" or not exterior_markers.has(str(objective.marker)):
				issues.append(_issue_entry("unknown_exterior_marker", "objective", str(objective.id), "Unknown exterior objective marker: %s/%s" % [objective.id, objective.marker], "Pick an exterior marker listed in exterior_markers."))
		else:
			var item := layout.instance(objective.room)
			if item == null:
				issues.append(_issue_entry("unknown_objective_room", "objective", str(objective.id), "Unknown objective room: %s/%s" % [objective.id, objective.room], "Select an existing room ID from the layout.", [str(objective.room)]))
			elif (objective.kind in ["interact", "destructible"] or objective.attachment != &"") and attachment(objective) == null:
				issues.append(_issue_entry("unknown_objective_attachment", "objective", str(objective.id), "Unknown objective attachment: %s/%s" % [objective.room, objective.attachment], "Pick an active attachment ID present on that room's preset.", [str(objective.room)]))
			if objective.kind == "destructible" and (not is_finite(objective.max_hull) or objective.max_hull <= 0.0):
				issues.append(_issue_entry("invalid_destructible_hull", "objective", str(objective.id), "Destructible objective needs max_hull > 0: %s" % objective.id, "Set max_hull > 0 on destructible objectives.", [str(objective.room)]))
		if objective.kind == "rescue_contact":
			seen_rescue_contact = true
		elif objective.kind == "extract" and objective.require_survivor and not seen_rescue_contact:
			issues.append(_issue_entry("survivor_extract_missing_contact", "objective", str(objective.id), "Survivor extraction requires an earlier rescue_contact objective: %s" % objective.id, "Add a rescue_contact objective earlier in the list or unset require_survivor.", [str(objective.room)]))
	var last_objective: MissionObjective = objectives[-1]
	if last_objective != null and last_objective.kind != "extract":
		issues.append(_issue_entry("final_objective_not_extract", "objective", str(last_objective.id), "The final objective must be an extraction", "Make the final objective kind='extract'."))
	elif last_objective != null and not last_objective.initially_enabled:
		issues.append(_issue_entry("final_extract_disabled", "objective", str(last_objective.id), "Final extraction objective must start enabled", "Set initially_enabled=true on the final extraction objective."))
	for patrol: MissionPatrol in patrols:
		if patrol == null or patrol.rooms.is_empty():
			issues.append(_issue_entry("empty_patrol", "patrol", "", "Empty patrol", "Assign at least one room to every patrol."))
			continue
		for room: String in patrol.rooms:
			if room.begins_with("exterior:"):
				var marker_key := room.substr(9)
				if marker_key.is_empty() or not exterior_markers.has(marker_key):
					issues.append(_issue_entry("unknown_exterior_patrol", "patrol", room, "Unknown exterior patrol marker: " + room, "Use a marker listed in exterior_markers."))
			elif layout.instance(StringName(room)) == null:
				issues.append(_issue_entry("unknown_patrol_room", "patrol", room, "Unknown patrol room: " + room, "Reference existing room IDs from the layout."))
	var consoles := {}
	for alarm: MissionAlarm in alarms:
		if alarm == null or room_attachment(alarm.room, alarm.attachment) == null:
			issues.append(
				_issue_entry(
					"unknown_alarm_console",
					"alarm",
					"%s/%s" % ([alarm.room, alarm.attachment] if alarm != null else ["?", "?"]),
					"Unknown alarm console: %s/%s" % ([alarm.room, alarm.attachment] if alarm != null else ["?", "?"]),
					"Bind each alarm to a real room and attachment ID."
				)
			)
			continue
		var key := "%s/%s" % [alarm.room, alarm.attachment]
		for objective: MissionObjective in objectives:
			if objective != null and objective.kind in ["interact", "destructible"] and "%s/%s" % [objective.room, objective.attachment] == key:
				issues.append(_issue_entry("alarm_conflicts_objective", "alarm", key, "Alarm console is also an objective: " + key, "Use separate attachments for alarm consoles and mission objectives.", [str(alarm.room)]))
		if consoles.has(key):
			issues.append(_issue_entry("duplicate_alarm_console", "alarm", key, "Duplicate alarm console: " + key, "Remove the duplicate alarm console entry.", [str(alarm.room)]))
		consoles[key] = true
	for group: MissionReinforcement in reinforcements:
		if group == null or room_attachment(group.room, group.attachment) == null:
			issues.append(
				_issue_entry(
					"unknown_reinforcement_point",
					"alarm",
					"%s/%s" % ([group.room, group.attachment] if group != null else ["?", "?"]),
					"Unknown reinforcement point: %s/%s" % ([group.room, group.attachment] if group != null else ["?", "?"]),
					"Point reinforcements at an existing room and attachment."
				)
			)
	if not reinforcements.is_empty() and alarms.is_empty():
		issues.append(_issue_entry("reinforcements_missing_alarm", "alarm", "", "Reinforcements need at least one alarm console", "Add at least one MissionAlarm console or clear reinforcements."))
	var trigger_ids := {}
	var door_ids := {}
	var lock_ids := {}
	var enabled_targets := {}
	var timer_count := 0
	for trigger: MissionTrigger in triggers:
		if trigger == null:
			issues.append(_issue_entry("null_trigger", "trigger", "", "Null mission trigger", "Remove null entries from triggers."))
			continue
		var tid := str(trigger.id)
		if tid.strip_edges().is_empty() or trigger_ids.has(trigger.id):
			issues.append(_issue_entry("invalid_trigger_id", "trigger", tid, "Duplicate/empty mission trigger id: %s" % trigger.id, "Give every trigger a unique non-empty id."))
		trigger_ids[trigger.id] = true
		if trigger.condition == "alarm_raised":
			if trigger.objective_id != &"":
				issues.append(_issue_entry("invalid_alarm_trigger", "trigger", tid, "Alarm trigger cannot also name an objective: %s" % trigger.id, "Clear objective_id on alarm_raised triggers."))
			if trigger.room != &"":
				issues.append(_issue_entry("invalid_trigger_room_field", "trigger", tid, "Only room_entered triggers may name a room: %s" % trigger.id, "Clear room on non-room triggers."))
			if alarms.is_empty():
				issues.append(_issue_entry("alarm_trigger_missing_console", "trigger", tid, "Alarm trigger needs an alarm console: %s" % trigger.id, "Add an alarm console or change trigger condition."))
			if trigger.action == "release_door":
				issues.append(_issue_entry("alarm_trigger_cannot_release", "trigger", tid, "Alarm trigger supports start_timer only: %s" % trigger.id, "Change action to start_timer or notice."))
		elif trigger.condition == "alert_searching":
			if trigger.objective_id != &"":
				issues.append(_issue_entry("invalid_alert_trigger", "trigger", tid, "Alert trigger cannot also name an objective: %s" % trigger.id, "Clear objective_id on alert_searching triggers."))
			if trigger.room != &"":
				issues.append(_issue_entry("invalid_trigger_room_field", "trigger", tid, "Only room_entered triggers may name a room: %s" % trigger.id, "Clear room on alert_searching triggers."))
			if trigger.action == "release_door":
				issues.append(_issue_entry("alert_trigger_cannot_release", "trigger", tid, "Alert trigger cannot release doors: %s" % trigger.id, "Tie door releases to objective_completed or room_entered."))
		elif trigger.condition == "room_entered":
			if trigger.objective_id != &"":
				issues.append(_issue_entry("invalid_room_trigger", "trigger", tid, "Room trigger cannot also name an objective: %s" % trigger.id, "Clear objective_id on room_entered triggers."))
			if str(trigger.room).strip_edges().is_empty() or layout.instance(trigger.room) == null:
				issues.append(_issue_entry("unknown_trigger_room", "trigger", tid, "Unknown trigger room: %s/%s" % [trigger.id, trigger.room], "Set room to an existing layout room ID."))
		elif trigger.condition == "stealth_preserved":
			if trigger.objective_id != &"" and not ids.has(trigger.objective_id):
				issues.append(_issue_entry("unknown_trigger_objective", "trigger", tid, "Unknown trigger objective: %s/%s" % [trigger.id, trigger.objective_id], "Set objective_id to one of the mission's objective IDs."))
			if trigger.room != &"" and layout.instance(trigger.room) == null:
				issues.append(_issue_entry("unknown_trigger_room", "trigger", tid, "Unknown trigger room: %s/%s" % [trigger.id, trigger.room], "Set room to an existing layout room ID."))
		elif trigger.condition == "hull_threshold":
			if not is_finite(trigger.threshold_ratio) or trigger.threshold_ratio < 0.0 or trigger.threshold_ratio > 1.0:
				issues.append(_issue_entry("invalid_hull_threshold", "trigger", tid, "Hull threshold must be in [0.0, 1.0]: %s" % trigger.id, "Set threshold_ratio between 0.0 and 1.0."))
			if trigger.objective_id != &"" and not ids.has(trigger.objective_id):
				issues.append(_issue_entry("unknown_trigger_objective", "trigger", tid, "Unknown trigger objective: %s/%s" % [trigger.id, trigger.objective_id], "Set objective_id to one of the mission's objective IDs."))
			if trigger.room != &"" and layout.instance(trigger.room) == null:
				issues.append(_issue_entry("unknown_trigger_room", "trigger", tid, "Unknown trigger room: %s/%s" % [trigger.id, trigger.room], "Set room to an existing layout room ID."))
		elif trigger.condition != "objective_completed":
			issues.append(_issue_entry("unknown_trigger_condition", "trigger", tid, "Unknown mission condition: %s/%s" % [trigger.id, trigger.condition], "Use objective_completed, room_entered, alarm_raised, alert_searching, stealth_preserved, or hull_threshold."))
		else:
			if trigger.room != &"":
				issues.append(_issue_entry("invalid_trigger_room_field", "trigger", tid, "Only room_entered triggers may name a room: %s" % trigger.id, "Clear room on objective_completed triggers."))
			if not ids.has(trigger.objective_id):
				issues.append(_issue_entry("unknown_trigger_objective", "trigger", tid, "Unknown trigger objective: %s/%s" % [trigger.id, trigger.objective_id], "Set objective_id to one of the mission's objective IDs."))
			else:
				for objective: MissionObjective in objectives:
					if objective != null and objective.id == trigger.objective_id and objective.kind == "extract":
						issues.append(_issue_entry("trigger_after_extract", "trigger", tid, "Mission action must precede extraction: %s" % trigger.id, "Reference an objective before the final extraction."))
		if trigger.action == "start_timer":
			timer_count += 1
			if not is_finite(trigger.duration_seconds) or trigger.duration_seconds <= 0.0 or trigger.duration_seconds > 86400.0:
				issues.append(_issue_entry("invalid_timer_duration", "trigger", tid, "Timer duration must be finite and within (0, 86400]: %s" % trigger.id, "Set duration_seconds between 1 and 86400."))
			if trigger.timer_label.strip_edges().is_empty():
				issues.append(_issue_entry("missing_timer_label", "trigger", tid, "Timer needs a label: %s" % trigger.id, "Provide a non-empty timer_label for the HUD."))
			if trigger.security_id != &"":
				issues.append(_issue_entry("timer_targets_door", "trigger", tid, "Timer cannot also target a security door: %s" % trigger.id, "Clear security_id on timer triggers."))
			if trigger.target_objective_id != &"":
				issues.append(_issue_entry("timer_targets_objective", "trigger", tid, "Timer cannot also target an objective: %s" % trigger.id, "Clear target_objective_id on timer triggers."))
			continue
		if trigger.action == "enable_objective":
			if trigger.security_id != &"":
				issues.append(_issue_entry("enable_targets_door", "trigger", tid, "Objective enable trigger cannot target a security door: %s" % trigger.id, "Clear security_id on enable_objective triggers."))
			if not ids.has(trigger.target_objective_id):
				issues.append(_issue_entry("unknown_target_objective", "trigger", tid, "Unknown target objective: %s/%s" % [trigger.id, trigger.target_objective_id], "Point target_objective_id at an existing disabled objective."))
			else:
				var target_obj := obj_by_id[trigger.target_objective_id] as MissionObjective
				if target_obj != null and target_obj.kind == "extract":
					issues.append(_issue_entry("enable_extract_forbidden", "trigger", tid, "Cannot dynamically enable extraction objective: %s" % trigger.id, "Keep extract initially_enabled=true."))
				elif target_obj != null and target_obj.initially_enabled:
					issues.append(_issue_entry("target_already_enabled", "trigger", tid, "Target objective is already initially enabled: %s/%s" % [trigger.id, trigger.target_objective_id], "Set initially_enabled=false on dynamically unlocked objectives."))
				if trigger.condition == "objective_completed" and trigger.target_objective_id == trigger.objective_id:
					issues.append(_issue_entry("self_enabling_objective", "trigger", tid, "Objective cannot enable itself: %s" % trigger.id, "Have a different completed objective enable this target."))
				enabled_targets[trigger.target_objective_id] = true
			continue
		if trigger.action == "show_notice":
			if trigger.notice.strip_edges().is_empty():
				issues.append(_issue_entry("empty_notice_trigger", "trigger", tid, "Notice trigger needs a non-empty notice: %s" % trigger.id, "Enter the notice text shown to players."))
			if trigger.security_id != &"" or trigger.target_objective_id != &"":
				issues.append(_issue_entry("notice_targets_ref", "trigger", tid, "Notice trigger cannot target doors or objectives: %s" % trigger.id, "Clear security_id and target_objective_id."))
			continue
		if trigger.action == "play_radio_beat":
			var has_beat_text := trigger.radio_beat != null and not trigger.radio_beat.text.strip_edges().is_empty()
			if not has_beat_text and trigger.notice.strip_edges().is_empty():
				issues.append(_issue_entry("empty_radio_beat", "trigger", tid, "Radio beat trigger needs text via radio_beat or notice: %s" % trigger.id, "Provide non-empty radio beat dialogue text."))
			if trigger.security_id != &"" or trigger.target_objective_id != &"":
				issues.append(_issue_entry("notice_targets_ref", "trigger", tid, "Radio beat trigger cannot target doors or objectives: %s" % trigger.id, "Clear security_id and target_objective_id."))
			continue
		if trigger.action == "spawn_boss_phase":
			if trigger.boss_reinforce_count < 0 or trigger.boss_reinforce_count > 8:
				issues.append(_issue_entry("invalid_boss_reinforce_count", "trigger", tid, "Boss phase escort count must be within [0, 8]: %s" % trigger.id, "Set boss_reinforce_count between 0 and 8."))
			if trigger.security_id != &"" or trigger.target_objective_id != &"":
				issues.append(_issue_entry("boss_phase_targets_ref", "trigger", tid, "Boss phase trigger cannot target doors or objectives: %s" % trigger.id, "Clear security_id and target_objective_id."))
			continue
		if trigger.action == "toggle_hazard_lock":
			if trigger.target_objective_id != &"":
				issues.append(_issue_entry("door_targets_objective", "trigger", tid, "Hazard lock trigger cannot target an objective: %s" % trigger.id, "Clear target_objective_id on door triggers."))
			var hazard_matches := 0
			for connection: LevelModuleConnection in layout.connections:
				if connection.state == "security_door" and connection.security_id == trigger.security_id:
					hazard_matches += 1
			if str(trigger.security_id).strip_edges().is_empty() or hazard_matches != 1:
				issues.append(_issue_entry("invalid_security_door", "trigger", tid, "Hazard lock trigger needs one named security door: %s/%s" % [trigger.id, trigger.security_id], "Match exactly one security_door connection's security_id."))
			if trigger.duration_seconds < 0.0:
				issues.append(_issue_entry("invalid_hazard_duration", "trigger", tid, "Hazard lock interval must be >= 0: %s" % trigger.id, "Set duration_seconds >= 0."))
			continue
		if trigger.action == "lock_door":
			if trigger.target_objective_id != &"":
				issues.append(_issue_entry("door_targets_objective", "trigger", tid, "Door action cannot target an objective: %s" % trigger.id, "Clear target_objective_id on door triggers."))
			var lock_matches := 0
			for connection: LevelModuleConnection in layout.connections:
				if connection.state == "security_door" and connection.security_id == trigger.security_id:
					lock_matches += 1
			if str(trigger.security_id).strip_edges().is_empty() or lock_matches != 1:
				issues.append(_issue_entry("invalid_security_door", "trigger", tid, "Trigger needs one named security door: %s/%s" % [trigger.id, trigger.security_id], "Match exactly one security_door connection's security_id."))
			if lock_ids.has(trigger.security_id):
				issues.append(_issue_entry("duplicate_lock_trigger", "trigger", str(trigger.security_id), "Security door has multiple lock triggers: %s" % trigger.security_id, "Keep only one lock trigger per security_id."))
			if door_ids.has(trigger.security_id):
				issues.append(_issue_entry("conflicting_door_trigger", "trigger", str(trigger.security_id), "Security door cannot both lock and release: %s" % trigger.security_id, "Choose either lock_door or release_door for this security_id."))
			lock_ids[trigger.security_id] = true
			continue
		if trigger.action != "release_door":
			issues.append(_issue_entry("unknown_trigger_action", "trigger", tid, "Unknown mission action: %s/%s" % [trigger.id, trigger.action], "Use release_door, lock_door, start_timer, enable_objective, or show_notice."))
			continue
		if trigger.target_objective_id != &"":
			issues.append(_issue_entry("door_targets_objective", "trigger", tid, "Door action cannot target an objective: %s" % trigger.id, "Clear target_objective_id on door triggers."))
		var matches := 0
		for connection: LevelModuleConnection in layout.connections:
			if connection.state == "security_door" and connection.security_id == trigger.security_id:
				matches += 1
		if str(trigger.security_id).strip_edges().is_empty() or matches != 1:
			issues.append(_issue_entry("invalid_security_door", "trigger", tid, "Trigger needs one named security door: %s/%s" % [trigger.id, trigger.security_id], "Match exactly one security_door connection's security_id."))
		if door_ids.has(trigger.security_id):
			issues.append(_issue_entry("duplicate_release_trigger", "trigger", str(trigger.security_id), "Security door has multiple release triggers: %s" % trigger.security_id, "Keep only one release trigger per security_id."))
		if lock_ids.has(trigger.security_id):
			issues.append(_issue_entry("conflicting_door_trigger", "trigger", str(trigger.security_id), "Security door cannot both lock and release: %s" % trigger.security_id, "Choose either release_door or lock_door for this security_id."))
		door_ids[trigger.security_id] = true

	for disabled_id: StringName in disabled_objectives:
		if not enabled_targets.has(disabled_id):
			issues.append(_issue_entry("disabled_objective_unreachable", "objective", str(disabled_id), "Disabled objective has no enable trigger: %s" % disabled_id, "Add an enable_objective trigger targeting this objective or set initially_enabled=true."))
	if timer_count > 1:
		issues.append(_issue_entry("multiple_timers", "trigger", "", "Mission supports one extraction timer", "Keep at most one start_timer trigger."))

	# Detect multi-step circular objective prerequisite chains (`enable_objective` graph cycles).
	var dep_graph: Dictionary = {}
	for trigger: MissionTrigger in triggers:
		if trigger != null and trigger.condition == "objective_completed" and trigger.action == "enable_objective":
			if trigger.objective_id != &"" and trigger.target_objective_id != &"" and trigger.objective_id != trigger.target_objective_id:
				if not dep_graph.has(trigger.objective_id):
					dep_graph[trigger.objective_id] = []
				(dep_graph[trigger.objective_id] as Array).append(trigger.target_objective_id)
	var visit_state: Dictionary = {}
	for node_id: StringName in dep_graph.keys():
		if visit_state.has(node_id):
			continue
		var stack: Array[StringName] = [node_id]
		var stack_idx: Array[int] = [0]
		visit_state[node_id] = 1
		while not stack.is_empty():
			var cur: StringName = stack[-1]
			var neighbors: Array = dep_graph.get(cur, []) as Array
			var idx: int = stack_idx[-1]
			if idx >= neighbors.size():
				visit_state[cur] = 2
				stack.pop_back()
				stack_idx.pop_back()
				continue
			stack_idx[-1] = idx + 1
			var nxt: StringName = neighbors[idx] as StringName
			var state_val: int = int(visit_state.get(nxt, 0))
			if state_val == 1:
				issues.append(
					_issue_entry(
						"circular_objective_prerequisite",
						"trigger",
						"%s->%s" % [cur, nxt],
						"Circular objective prerequisite chain: %s -> %s" % [cur, nxt],
						"Break the enable_objective loop so every objective has an acyclic prerequisite."
					)
				)
				break
			elif state_val == 0:
				visit_state[nxt] = 1
				stack.append(nxt)
				stack_idx.append(0)

	# Operation-level brief & return-rule validation (Sprint 57).
	if not return_mode in ["direct_extract", "stargate_dhd", "sgc_evac"]:
		issues.append(
			_issue_entry(
				"invalid_return_mode",
				"operation",
				str(operation_id),
				"Unknown return_mode '%s' (expected direct_extract, stargate_dhd, or sgc_evac)" % return_mode,
				"Choose direct_extract, stargate_dhd, or sgc_evac for return_mode."
			)
		)
	elif return_mode == "direct_extract" and require_gdo_idc:
		issues.append(
			_issue_entry(
				"invalid_return_gdo_rule",
				"operation",
				str(operation_id),
				"GDO IDC return requirement conflicts with return_mode='direct_extract' (site has no offworld DHD return sequence)",
				"Switch return_mode to 'stargate_dhd' with a valid Stargate/DHD room, or disable require_gdo_idc."
			)
		)
	elif return_mode == "stargate_dhd":
		if str(return_gate_room).strip_edges().is_empty():
			issues.append(
				_issue_entry(
					"missing_return_gate_anchor",
					"operation",
					str(operation_id),
					"return_mode='stargate_dhd' requires a return_gate_room containing an offworld Stargate & DHD",
					"Set return_gate_room to a room with the stargate_dhd preset (or '&\"exterior\"' with exterior_markers) or switch return_mode to 'direct_extract'."
				)
			)
		elif return_gate_room == &"exterior":
			if exterior_markers.is_empty():
				issues.append(
					_issue_entry(
						"missing_return_gate_anchor",
						"room",
						"exterior",
						"Exterior Stargate return requires exterior_markers on the mission",
						"Add exterior markers matching the Stargate clearing or pick an interior Stargate room."
					)
				)
		else:
			if layout.instance(return_gate_room) == null:
				issues.append(
					_issue_entry(
						"missing_return_gate_anchor",
						"room",
						str(return_gate_room),
						"Unknown return_gate_room: %s" % return_gate_room,
						"Pick a room present in the LevelLayout that contains an offworld Stargate & DHD, or switch to 'direct_extract'.",
						[str(return_gate_room)]
					)
				)
			elif not has_stargate_in_room(return_gate_room):
				issues.append(
					_issue_entry(
						"missing_return_gate_anchor",
						"room",
						str(return_gate_room),
						"Return gate room '%s' has no Stargate/DHD attachment" % return_gate_room,
						"Assign preset 'stargate_dhd' to '%s', point return_gate_room at the Stargate room, or use return_mode='direct_extract'." % return_gate_room,
						[str(return_gate_room)]
					)
				)
			else:
				var dhd_att_id: StringName = return_dhd_attachment if return_dhd_attachment != &"" else &"dialling"
				if room_attachment(return_gate_room, dhd_att_id) == null and (return_dhd_attachment != &"" or room_attachment(return_gate_room, &"DHD") == null):
					issues.append(
						_issue_entry(
							"invalid_return_dhd_anchor",
							"room",
							"%s/%s" % [return_gate_room, dhd_att_id],
							"Return DHD attachment '%s' missing in room '%s'" % [dhd_att_id, return_gate_room],
							"Set return_dhd_attachment to 'dialling' or 'DHD' on the stargate_dhd room.",
							[str(return_gate_room)]
						)
					)
			if last_objective != null and last_objective.kind == "extract" and last_objective.room != return_gate_room:
				issues.append(
					_issue_entry(
						"return_extract_room_mismatch",
						"objective",
						str(last_objective.id),
						"Final extraction room '%s' does not match return_gate_room '%s'" % [last_objective.room, return_gate_room],
						"Align the final extract objective's room with return_gate_room.",
						[str(last_objective.room), str(return_gate_room)]
					)
				)

	if require_survivor_home:
		if not has_rescue_survivor():
			issues.append(
				_issue_entry(
					"broken_survivor_return_rule",
					"operation",
					str(operation_id),
					"require_survivor_home=true requires a rescue_contact objective",
					"Add a rescue_contact objective for the survivor or set require_survivor_home=false."
				)
			)
		elif last_objective == null or last_objective.kind != "extract" or not last_objective.require_survivor:
			issues.append(
				_issue_entry(
					"broken_survivor_return_rule",
					"objective",
					str(last_objective.id) if last_objective != null else "extract",
					"Survivor return contract broken: require_survivor_home=true requires final extract objective require_survivor=true",
					"Enable require_survivor on the final extraction objective so extraction holds until the survivor arrives alive.",
					[str(last_objective.room)] if last_objective != null else []
				)
			)
	elif has_rescue_survivor() and last_objective != null and last_objective.kind == "extract" and not last_objective.require_survivor:
		issues.append(
			_issue_entry(
				"broken_survivor_return_rule",
				"objective",
				str(last_objective.id),
				"Rescue mission has rescue_contact objective but final extract does not require survivor arrival",
				"Set require_survivor=true on the final extract objective and require_survivor_home=true on the operation.",
				[str(last_objective.room)]
			)
		)

	if operation_id != &"":
		var missing_brief: Array[String] = []
		if target_code.strip_edges().is_empty():
			missing_brief.append("target_code")
		if brief_what_happened.strip_edges().is_empty():
			missing_brief.append("brief_what_happened")
		if brief_must_bring_back.strip_edges().is_empty():
			missing_brief.append("brief_must_bring_back")
		if brief_how_to_return.strip_edges().is_empty():
			missing_brief.append("brief_how_to_return")
		if not missing_brief.is_empty():
			issues.append(
				_issue_entry(
					"incomplete_operation_brief",
					"operation",
					str(operation_id),
					"Operation '%s' is missing SGC briefing fields: %s" % [operation_id, ", ".join(missing_brief)],
					"Fill target_code, brief_what_happened, brief_must_bring_back, and brief_how_to_return in the brief editor or CLI set_operation."
				)
			)

	if issues.is_empty() and not exterior_portals.is_empty():
		var ext_links := _topology_graph_with_exterior(layout)
		var ext_reach := LevelTopology.reach(ext_links, "__exterior__")
		for objective: MissionObjective in objectives:
			if objective != null and objective.room != &"exterior" and not ext_reach.has(str(objective.room)):
				issues.append(_issue_entry("objective_unreachable_exterior", "objective", str(objective.id), "Objective room unreachable from exterior: %s/%s" % [objective.id, objective.room], "Connect an exterior portal or doorway path to reach this room.", [str(objective.room)]))
		for patrol: MissionPatrol in patrols:
			if patrol == null:
				continue
			for room: String in patrol.rooms:
				if not room.begins_with("exterior:") and not ext_reach.has(room):
					issues.append(_issue_entry("patrol_unreachable_exterior", "patrol", room, "Patrol room unreachable from exterior: " + room, "Link this patrol room to the exterior portal network.", [room]))
		for alarm: MissionAlarm in alarms:
			if alarm != null and not ext_reach.has(str(alarm.room)):
				issues.append(_issue_entry("alarm_unreachable_exterior", "alarm", str(alarm.room), "Alarm room unreachable from exterior: %s" % alarm.room, "Link this alarm room to the exterior portal network.", [str(alarm.room)]))
		for group: MissionReinforcement in reinforcements:
			if group != null and not ext_reach.has(str(group.room)):
				issues.append(_issue_entry("reinforcement_unreachable_exterior", "alarm", str(group.room), "Reinforcement room unreachable from exterior: %s" % group.room, "Link this reinforcement room to the exterior portal network.", [str(group.room)]))
		for trigger: MissionTrigger in triggers:
			if trigger != null and trigger.condition == "room_entered" and not ext_reach.has(str(trigger.room)):
				issues.append(_issue_entry("trigger_unreachable_exterior", "trigger", str(trigger.id), "Trigger room unreachable from exterior: %s" % trigger.room, "Link this trigger room to the exterior portal network.", [str(trigger.room)]))

	if issues.is_empty() and not triggers.is_empty():
		var links := _topology_graph_with_exterior(layout)
		for edges: Array in links.values():
			for edge: Dictionary in edges:
				if door_ids.has(StringName(edge.security_id)):
					edge.locked = true
		var start_node := "__exterior__" if not exterior_portals.is_empty() else str(layout.entry_instance)
		var previous := start_node
		var unlock_room_releases := func() -> void:
			var progressed := true
			while progressed:
				progressed = false
				var reachable := LevelTopology.reach(links, previous, [], true)
				for trigger: MissionTrigger in triggers:
					if trigger.condition == "room_entered" and trigger.action == "release_door" and reachable.has(str(trigger.room)):
						for edges: Array in links.values():
							for edge: Dictionary in edges:
								if edge.security_id == str(trigger.security_id) and edge.locked:
									edge.locked = false
									progressed = true
		var sim_enabled: Dictionary = {}
		var sim_completed: Dictionary = {}
		for obj: MissionObjective in objectives:
			if obj != null and obj.initially_enabled:
				sim_enabled[obj.id] = true
		for objective: MissionObjective in objectives:
			unlock_room_releases.call()
			var target_room := start_node if objective.room == &"exterior" else str(objective.room)
			if LevelTopology.path(links, previous, target_room, [], true).is_empty():
				issues.append(_issue_entry("door_blocks_objective", "objective", str(objective.id), "Mission doors block objective: %s" % objective.id, "Release blocking security doors in an earlier room/objective before requiring this objective.", [target_room]))
			if not sim_enabled.has(objective.id):
				# Check if an earlier objective/room could enable it (room_entered unlocks or objective chain).
				var can_enable := false
				for trig: MissionTrigger in triggers:
					if trig != null and trig.action == "enable_objective" and trig.target_objective_id == objective.id:
						if trig.condition == "room_entered":
							can_enable = not LevelTopology.path(links, start_node, str(trig.room), [], true).is_empty()
						elif trig.condition == "objective_completed" and sim_completed.has(trig.objective_id):
							can_enable = true
						elif trig.condition in ["alarm_raised", "alert_searching"]:
							can_enable = false
						if can_enable:
							break
				if not can_enable:
					issues.append(_issue_entry("stalled_objective_dependency", "trigger", str(objective.id), "Disabled objective '%s' can stall with no guaranteed unlock path" % objective.id, "Ensure a reachable earlier objective or room_entered trigger enables '%s'." % objective.id, [target_room]))
			sim_completed[objective.id] = true
			for trigger: MissionTrigger in triggers:
				if trigger.condition == "objective_completed" and trigger.action == "release_door" and trigger.objective_id == objective.id:
					for edges: Array in links.values():
						for edge: Dictionary in edges:
							if edge.security_id == str(trigger.security_id):
								edge.locked = false
				elif trigger.condition == "objective_completed" and trigger.action == "enable_objective" and trigger.objective_id == objective.id:
					sim_enabled[trigger.target_objective_id] = true
			previous = target_room
		unlock_room_releases.call()
		var all_reachable := LevelTopology.reach(links, start_node, [], true)
		for trigger: MissionTrigger in triggers:
			if trigger.condition == "room_entered" and not all_reachable.has(str(trigger.room)):
				issues.append(_issue_entry("door_blocks_trigger_room", "trigger", str(trigger.id), "Mission doors block trigger room: %s" % trigger.room, "Ensure this trigger's room is reachable before all required doors unlock.", [str(trigger.room)]))
		if not lock_ids.is_empty():
			var lock_links := _topology_graph_with_exterior(layout)
			for edges: Array in lock_links.values():
				for edge: Dictionary in edges:
					if lock_ids.has(StringName(edge.security_id)):
						edge.locked = true
			for objective: MissionObjective in objectives:
				var lock_room := start_node if objective.room == &"exterior" else str(objective.room)
				if LevelTopology.path(lock_links, start_node, lock_room, [], true).is_empty():
					issues.append(_issue_entry("lock_blocks_objective", "trigger", str(objective.id), "Lock trigger permanently blocks objective: %s" % objective.id, "Do not lock a doorway that isolates a required objective.", [lock_room]))
			if return_mode == "stargate_dhd" and return_gate_room != &"" and return_gate_room != &"exterior":
				if LevelTopology.path(lock_links, start_node, str(return_gate_room), [], true).is_empty():
					issues.append(_issue_entry("unreachable_return_room", "operation", str(return_gate_room), "Lock trigger permanently blocks return gate room: %s" % return_gate_room, "Preserve at least one unlocked path back to the Stargate/DHD return room.", [str(return_gate_room)]))

	var variant_ids := {}
	for variant: MissionObjectiveVariant in objective_variants:
		if variant == null or str(variant.id).strip_edges().is_empty() or variant_ids.has(variant.id):
			issues.append(_issue_entry("invalid_variant_id", "operation", str(variant.id) if variant != null else "", "Duplicate/empty objective variant id", "Give every objective variant a unique non-empty id."))
			continue
		variant_ids[variant.id] = true
		if variant.label.strip_edges().is_empty():
			issues.append(_issue_entry("missing_variant_label", "operation", str(variant.id), "Objective variant needs a label: %s" % variant.id, "Set a human-readable label on the variant."))
		if not variant.bonus_objectives.is_empty():
			var applied: Resource = with_variant(variant.id)
			var empty_variants: Array[MissionObjectiveVariant] = []
			applied.set(&"objective_variants", empty_variants)
			for err: String in (applied.call(&"validate") as PackedStringArray):
				issues.append(_issue_entry("invalid_variant_mission", "operation", str(variant.id), "Variant %s: %s" % [variant.id, err], "Fix the bonus objective or layout compatibility for this variant."))
	return issues


func _topology_graph_with_exterior(layout_res: LevelLayout) -> Dictionary:
	var links := LevelTopology.graph(layout_res)
	if exterior_portals.is_empty():
		return links
	var connected_indoor := {}
	for edge in layout_res.connections:
		connected_indoor["%s/%s" % [edge.from_instance, edge.from_socket]] = true
		connected_indoor["%s/%s" % [edge.to_instance, edge.to_socket]] = true
	links["__exterior__"] = []
	var seen := {}
	for raw_key: String in exterior_portals:
		if seen.has(raw_key) or connected_indoor.has(raw_key):
			continue
		seen[raw_key] = true
		var parts := raw_key.split("/")
		if parts.size() != 2 or parts[0].is_empty() or parts[1].is_empty():
			continue
		var inst_id := StringName(parts[0])
		var sock_id := StringName(parts[1])
		var item := layout_res.instance(inst_id)
		if item == null or item.module == null or item.module.socket(sock_id) == null or not item.allows(sock_id):
			continue
		var room_key := str(inst_id)
		if not links.has(room_key):
			continue
		links[room_key].append({"to": "__exterior__", "type": "exterior_door", "locked": false, "security_id": ""})
		links["__exterior__"].append({"to": room_key, "type": "exterior_door", "locked": false, "security_id": ""})
	return links


func attachment(objective: MissionObjective) -> LevelRoomAttachment:
	return room_attachment(objective.room, objective.attachment)


## The resolved attachment `id` of layout room `room`, or null.
func room_attachment(room: StringName, id: StringName) -> LevelRoomAttachment:
	var item := layout.instance(room)
	if item != null:
		for value in LevelRoomComposer.resolved(item):
			if value.id == id:
				return value
	return null
