class_name MissionAuthoring
extends RefCounted
## Shared JSON authoring and validation helpers for native MissionDefinition (.tres) resources.

const REQUEST_FIELDS := ["version", "create", "operations", "allow_invalid_draft"]
const CREATE_FIELDS := [
	"title", "layout", "airman_support", "exterior_markers", "exterior_portals"
]
const OP_FIELDS := {
	"set_meta": ["op", "title", "layout", "airman_support", "exterior_markers", "exterior_portals"],
	"set_operation": [
		"op",
		"operation_id",
		"draft_only",
		"practice_only",
		"target_code",
		"short_brief",
		"brief_what_happened",
		"brief_must_bring_back",
		"brief_unknowns",
		"brief_precautions",
		"brief_how_to_return",
		"kit_suggestions",
		"debrief_evidence",
		"next_assignment_victory",
		"next_assignment_alerted",
		"next_assignment_failure",
		"campaign_next_stage_id",
		"recommended_next_mission_id"
	],
	"set_return_rule": [
		"op",
		"return_mode",
		"require_host_orders",
		"require_gdo_idc",
		"return_gate_room",
		"return_dhd_attachment",
		"require_survivor_home"
	],
	"update_objective": [
		"op",
		"id",
		"kind",
		"room",
		"marker",
		"attachment",
		"radius",
		"initially_enabled",
		"require_survivor",
		"max_hull",
		"allow_c4_instant",
		"text",
		"prompt"
	],
	"set_objectives": ["op", "objectives"],
	"set_patrols": ["op", "patrols"],
	"set_alarms": ["op", "alarms"],
	"set_reinforcements": ["op", "reinforcements"],
	"set_triggers": ["op", "triggers"],
	"set_variants": ["op", "objective_variants"]
}
const OBJECTIVE_KINDS := ["reach", "interact", "extract", "rescue_contact", "destructible"]
const TRIGGER_CONDITIONS := [
	"objective_completed",
	"alarm_raised",
	"room_entered",
	"alert_searching",
	"stealth_preserved",
	"hull_threshold"
]
const TRIGGER_ACTIONS := [
	"release_door",
	"lock_door",
	"start_timer",
	"enable_objective",
	"show_notice",
	"play_radio_beat",
	"spawn_boss_phase",
	"toggle_hazard_lock"
]
const COMBAT_ROLES := ["trooper", "officer", "heavy", "grenadier", "goauld_lord"]


## Serialize a MissionDefinition into a structured JSON dictionary for CLI inspection.
static func inspect_mission(
	mission: MissionDefinition, path: String, digest: String
) -> Dictionary:
	var objs: Array = []
	for obj: MissionObjective in mission.objectives:
		if obj != null:
			objs.append(_encode_objective(obj))
	var pats: Array = []
	for p: MissionPatrol in mission.patrols:
		if p != null:
			pats.append(_encode_patrol(p))
	var alms: Array = []
	for a: MissionAlarm in mission.alarms:
		if a != null:
			alms.append(_encode_alarm(a))
	var reins: Array = []
	for r: MissionReinforcement in mission.reinforcements:
		if r != null:
			reins.append(_encode_reinforcement(r))
	var trigs: Array = []
	for t: MissionTrigger in mission.triggers:
		if t != null:
			trigs.append(_encode_trigger(t))
	var vars: Array = []
	for v: MissionObjectiveVariant in mission.objective_variants:
		if v != null:
			vars.append(_encode_variant(v))
	var issues: Array[Dictionary] = mission.validate_issues()
	return {
		"resource": path,
		"sha256": digest,
		"title": mission.title,
		"layout": mission.layout.resource_path if mission.layout != null else "",
		"airman_support": mission.airman_support,
		"exterior_markers": Array(mission.exterior_markers),
		"exterior_portals": Array(mission.exterior_portals),
		"operation": {
			"operation_id": str(mission.operation_id),
			"draft_only": mission.draft_only,
			"practice_only": mission.practice_only,
			"target_code": mission.target_code,
			"short_brief": mission.short_brief,
			"brief_what_happened": mission.brief_what_happened,
			"brief_must_bring_back": mission.brief_must_bring_back,
			"brief_unknowns": mission.brief_unknowns,
			"brief_precautions": mission.brief_precautions,
			"brief_how_to_return": mission.brief_how_to_return,
			"kit_suggestions": Array(mission.kit_suggestions),
			"return_mode": mission.return_mode,
			"require_host_orders": mission.require_host_orders,
			"require_gdo_idc": mission.require_gdo_idc,
			"return_gate_room": str(mission.return_gate_room),
			"return_dhd_attachment": str(mission.return_dhd_attachment),
			"require_survivor_home": mission.require_survivor_home,
			"debrief_evidence": Array(mission.debrief_evidence),
			"next_assignment_victory": mission.next_assignment_victory,
			"next_assignment_alerted": mission.next_assignment_alerted,
			"next_assignment_failure": mission.next_assignment_failure,
			"campaign_next_stage_id": str(mission.campaign_next_stage_id),
			"recommended_next_mission_id": mission.recommended_next_mission_id
		},
		"orders_preview": mission.build_orders_preview(),
		"validation": {
			"ok": issues.is_empty(),
			"issues": issues
		},
		"objectives": objs,
		"patrols": pats,
		"alarms": alms,
		"reinforcements": reins,
		"triggers": trigs,
		"objective_variants": vars,
		"layout_summary": (
			LevelTopology.summary(mission.layout) if mission.layout != null else {}
		)
	}


static func _encode_objective(obj: MissionObjective) -> Dictionary:
	return {
		"id": str(obj.id),
		"kind": obj.kind,
		"room": str(obj.room),
		"marker": str(obj.marker),
		"attachment": str(obj.attachment),
		"radius": obj.radius,
		"initially_enabled": obj.initially_enabled,
		"require_survivor": obj.require_survivor,
		"max_hull": obj.max_hull,
		"allow_c4_instant": obj.allow_c4_instant,
		"text": obj.text,
		"prompt": obj.prompt
	}


static func _encode_patrol(patrol: MissionPatrol) -> Dictionary:
	return {
		"rooms": Array(patrol.rooms),
		"marker": str(patrol.marker),
		"size": patrol.size,
		"shock_guard": patrol.shock_guard,
		"personal_shield": patrol.personal_shield,
		"combat_role": patrol.combat_role,
		"lead_role": patrol.lead_role,
		"boss_name": patrol.boss_name
	}


static func _encode_alarm(alarm: MissionAlarm) -> Dictionary:
	return {
		"room": str(alarm.room),
		"attachment": str(alarm.attachment),
		"raise_time": alarm.raise_time,
		"prompt": alarm.prompt
	}


static func _encode_reinforcement(group: MissionReinforcement) -> Dictionary:
	return {
		"room": str(group.room),
		"attachment": str(group.attachment),
		"count": group.count,
		"delay": group.delay,
		"shock_guard": group.shock_guard,
		"personal_shield": group.personal_shield,
		"combat_role": group.combat_role,
		"lead_role": group.lead_role,
		"boss_name": group.boss_name
	}


static func _encode_trigger(trigger: MissionTrigger) -> Dictionary:
	var out := {
		"id": str(trigger.id),
		"condition": trigger.condition,
		"objective_id": str(trigger.objective_id),
		"room": str(trigger.room),
		"threshold_ratio": trigger.threshold_ratio,
		"target_actor_name": str(trigger.target_actor_name),
		"action": trigger.action,
		"security_id": str(trigger.security_id),
		"target_objective_id": str(trigger.target_objective_id),
		"duration_seconds": trigger.duration_seconds,
		"timer_label": trigger.timer_label,
		"speaker": trigger.speaker,
		"notice": trigger.notice,
		"boss_reinforce_count": trigger.boss_reinforce_count
	}
	if trigger.radio_beat != null:
		out["radio_beat"] = {
			"id": str(trigger.radio_beat.id),
			"speaker": trigger.radio_beat.speaker,
			"text": trigger.radio_beat.text,
			"duration_seconds": trigger.radio_beat.duration_seconds,
			"priority": trigger.radio_beat.priority
		}
	return out


static func _encode_variant(variant: MissionObjectiveVariant) -> Dictionary:
	var bonus: Array = []
	for obj: MissionObjective in variant.bonus_objectives:
		if obj != null:
			bonus.append(_encode_objective(obj))
	return {
		"id": str(variant.id),
		"label": variant.label,
		"briefing_note": variant.briefing_note,
		"insert_before_id": str(variant.insert_before_id),
		"bonus_objectives": bonus
	}


static func _copy_mission(source: MissionDefinition) -> MissionDefinition:
	var copy := MissionDefinition.new()
	copy.title = source.title
	copy.layout = source.layout
	copy.airman_support = source.airman_support
	copy.exterior_markers = source.exterior_markers.duplicate()
	copy.exterior_portals = source.exterior_portals.duplicate()
	copy.operation_id = source.operation_id
	copy.draft_only = source.draft_only
	copy.practice_only = source.practice_only
	copy.target_code = source.target_code
	copy.short_brief = source.short_brief
	copy.brief_what_happened = source.brief_what_happened
	copy.brief_must_bring_back = source.brief_must_bring_back
	copy.brief_unknowns = source.brief_unknowns
	copy.brief_precautions = source.brief_precautions
	copy.brief_how_to_return = source.brief_how_to_return
	copy.kit_suggestions = source.kit_suggestions.duplicate()
	copy.return_mode = source.return_mode
	copy.require_host_orders = source.require_host_orders
	copy.require_gdo_idc = source.require_gdo_idc
	copy.return_gate_room = source.return_gate_room
	copy.return_dhd_attachment = source.return_dhd_attachment
	copy.require_survivor_home = source.require_survivor_home
	copy.debrief_evidence = source.debrief_evidence.duplicate()
	copy.next_assignment_victory = source.next_assignment_victory
	copy.next_assignment_alerted = source.next_assignment_alerted
	copy.next_assignment_failure = source.next_assignment_failure
	copy.campaign_next_stage_id = source.campaign_next_stage_id
	copy.recommended_next_mission_id = source.recommended_next_mission_id
	copy.air_raid_gliders = source.air_raid_gliders
	copy.air_raid_on_alarm = source.air_raid_on_alarm
	for obj: MissionObjective in source.objectives:
		if obj != null:
			copy.objectives.append(obj.duplicate() as MissionObjective)
	for patrol: MissionPatrol in source.patrols:
		if patrol != null:
			copy.patrols.append(patrol.duplicate() as MissionPatrol)
	for alarm: MissionAlarm in source.alarms:
		if alarm != null:
			copy.alarms.append(alarm.duplicate() as MissionAlarm)
	for group: MissionReinforcement in source.reinforcements:
		if group != null:
			copy.reinforcements.append(group.duplicate() as MissionReinforcement)
	for trigger: MissionTrigger in source.triggers:
		if trigger != null:
			copy.triggers.append(trigger.duplicate() as MissionTrigger)
	for variant: MissionObjectiveVariant in source.objective_variants:
		if variant == null:
			continue
		var cloned := variant.duplicate() as MissionObjectiveVariant
		cloned.bonus_objectives = []
		for bonus: MissionObjective in variant.bonus_objectives:
			if bonus != null:
				cloned.bonus_objectives.append(bonus.duplicate() as MissionObjective)
		copy.objective_variants.append(cloned)
	return copy


static func _apply_meta(mission: MissionDefinition, data: Dictionary) -> Array:
	if data.has("title"):
		if not data.title is String:
			return [LevelAuthoring.issue("invalid_field_type", "title must be a string")]
		mission.title = str(data.title)
	if data.has("layout"):
		if not data.layout is String or str(data.layout).is_empty():
			return [LevelAuthoring.issue("invalid_layout", "layout must be a resource path string")]
		var path := str(data.layout)
		if not ResourceLoader.exists(path):
			return [LevelAuthoring.issue("missing_layout", "Layout does not exist: " + path)]
		var loaded := load(path) as LevelLayout
		if loaded == null:
			return [LevelAuthoring.issue("invalid_layout_resource", "Input must be a LevelLayout resource: " + path)]
		mission.layout = loaded
	if data.has("airman_support"):
		if not data.airman_support is bool:
			return [LevelAuthoring.issue("invalid_field_type", "airman_support must be a boolean")]
		mission.airman_support = bool(data.airman_support)
	if data.has("exterior_markers"):
		if not data.exterior_markers is Array:
			return [LevelAuthoring.issue("invalid_field_type", "exterior_markers must be an array")]
		var arr := PackedStringArray()
		for item: Variant in data.exterior_markers:
			if not item is String:
				return [LevelAuthoring.issue("invalid_field_type", "exterior_markers entries must be strings")]
			arr.append(str(item))
		mission.exterior_markers = arr
	if data.has("exterior_portals"):
		if not data.exterior_portals is Array:
			return [LevelAuthoring.issue("invalid_field_type", "exterior_portals must be an array")]
		var portals := PackedStringArray()
		for item: Variant in data.exterior_portals:
			if not item is String:
				return [LevelAuthoring.issue("invalid_field_type", "exterior_portals entries must be strings")]
			portals.append(str(item))
		mission.exterior_portals = portals
	return []


static func _decode_objective(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {"error": LevelAuthoring.issue("invalid_objective", "Objective entry must be an object")}
	var kind := str(data.get("kind", "reach"))
	if not kind in OBJECTIVE_KINDS:
		return {"error": LevelAuthoring.issue("invalid_objective", "Unknown objective kind: " + kind)}
	var obj := MissionObjective.new()
	obj.id = StringName(str(data.get("id", "")))
	obj.kind = kind
	obj.room = StringName(str(data.get("room", "")))
	obj.marker = StringName(str(data.get("marker", "")))
	obj.attachment = StringName(str(data.get("attachment", "")))
	obj.radius = float(data.get("radius", 3.0))
	obj.initially_enabled = bool(data.get("initially_enabled", true))
	obj.require_survivor = bool(data.get("require_survivor", false))
	obj.max_hull = float(data.get("max_hull", 250.0))
	obj.allow_c4_instant = bool(data.get("allow_c4_instant", true))
	obj.text = str(data.get("text", ""))
	obj.prompt = str(data.get("prompt", "USE CONSOLE"))
	return {"value": obj}


static func _decode_patrol(data: Variant) -> Dictionary:
	if not data is Dictionary or not data.get("rooms") is Array:
		return {"error": LevelAuthoring.issue("invalid_patrol", "Patrol entry needs a rooms array")}
	var role := str(data.get("combat_role", "trooper"))
	if not role in COMBAT_ROLES:
		return {"error": LevelAuthoring.issue("invalid_patrol", "Unknown combat_role: " + role)}
	var lead := str(data.get("lead_role", ""))
	if not lead.is_empty() and not lead in COMBAT_ROLES:
		return {"error": LevelAuthoring.issue("invalid_patrol", "Unknown lead_role: " + lead)}
	var patrol := MissionPatrol.new()
	var room_arr := PackedStringArray()
	for r: Variant in data.rooms:
		room_arr.append(str(r))
	patrol.rooms = room_arr
	patrol.marker = StringName(str(data.get("marker", "patrol")))
	patrol.size = clampi(int(data.get("size", 2)), 1, 4)
	patrol.shock_guard = bool(data.get("shock_guard", false))
	patrol.personal_shield = bool(data.get("personal_shield", false))
	patrol.combat_role = role
	patrol.lead_role = lead
	patrol.boss_name = str(data.get("boss_name", ""))
	return {"value": patrol}


static func _decode_alarm(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {"error": LevelAuthoring.issue("invalid_alarm", "Alarm entry must be an object")}
	var alarm := MissionAlarm.new()
	alarm.room = StringName(str(data.get("room", "")))
	alarm.attachment = StringName(str(data.get("attachment", "console")))
	alarm.raise_time = float(data.get("raise_time", 2.5))
	alarm.prompt = str(data.get("prompt", "DISABLE ALARM"))
	return {"value": alarm}


static func _decode_reinforcement(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {"error": LevelAuthoring.issue("invalid_reinforcement", "Reinforcement entry must be an object")}
	var role := str(data.get("combat_role", "trooper"))
	if not role in COMBAT_ROLES:
		return {"error": LevelAuthoring.issue("invalid_reinforcement", "Unknown combat_role: " + role)}
	var lead := str(data.get("lead_role", ""))
	if not lead.is_empty() and not lead in COMBAT_ROLES:
		return {"error": LevelAuthoring.issue("invalid_reinforcement", "Unknown lead_role: " + lead)}
	var group := MissionReinforcement.new()
	group.room = StringName(str(data.get("room", "")))
	group.attachment = StringName(str(data.get("attachment", "")))
	group.count = clampi(int(data.get("count", 2)), 1, 4)
	group.delay = float(data.get("delay", 6.0))
	group.shock_guard = bool(data.get("shock_guard", false))
	group.personal_shield = bool(data.get("personal_shield", false))
	group.combat_role = role
	group.lead_role = lead
	group.boss_name = str(data.get("boss_name", ""))
	return {"value": group}


static func _decode_trigger(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {"error": LevelAuthoring.issue("invalid_trigger", "Trigger entry must be an object")}
	var cond := str(data.get("condition", "objective_completed"))
	if not cond in TRIGGER_CONDITIONS:
		return {"error": LevelAuthoring.issue("invalid_trigger", "Unknown trigger condition: " + cond)}
	var act := str(data.get("action", "release_door"))
	if not act in TRIGGER_ACTIONS:
		return {"error": LevelAuthoring.issue("invalid_trigger", "Unknown trigger action: " + act)}
	var trigger := MissionTrigger.new()
	trigger.id = StringName(str(data.get("id", "")))
	trigger.condition = cond
	trigger.objective_id = StringName(str(data.get("objective_id", "")))
	trigger.room = StringName(str(data.get("room", "")))
	trigger.threshold_ratio = float(data.get("threshold_ratio", 0.5))
	trigger.target_actor_name = StringName(str(data.get("target_actor_name", "")))
	trigger.action = act
	trigger.security_id = StringName(str(data.get("security_id", "")))
	trigger.target_objective_id = StringName(str(data.get("target_objective_id", "")))
	trigger.duration_seconds = float(data.get("duration_seconds", 0.0))
	trigger.timer_label = str(data.get("timer_label", ""))
	trigger.speaker = str(data.get("speaker", "SGC COMMAND"))
	trigger.notice = str(data.get("notice", ""))
	trigger.boss_reinforce_count = int(data.get("boss_reinforce_count", 2))
	if data.has("radio_beat") and data.radio_beat is Dictionary:
		var rb_data: Dictionary = data.radio_beat
		var rb := MissionRadioBeat.new()
		rb.id = StringName(str(rb_data.get("id", "")))
		rb.speaker = str(rb_data.get("speaker", trigger.speaker))
		rb.text = str(rb_data.get("text", ""))
		rb.duration_seconds = float(rb_data.get("duration_seconds", 4.5))
		rb.priority = int(rb_data.get("priority", 0))
		trigger.radio_beat = rb
	return {"value": trigger}


static func _decode_variant(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {"error": LevelAuthoring.issue("invalid_variant", "Variant entry must be an object")}
	var variant := MissionObjectiveVariant.new()
	variant.id = StringName(str(data.get("id", "")))
	variant.label = str(data.get("label", ""))
	variant.briefing_note = str(data.get("briefing_note", ""))
	variant.insert_before_id = StringName(str(data.get("insert_before_id", "extract")))
	if data.has("bonus_objectives"):
		if not data.bonus_objectives is Array:
			return {"error": LevelAuthoring.issue("invalid_variant", "bonus_objectives must be an array")}
		for entry: Variant in data.bonus_objectives:
			var res := _decode_objective(entry)
			if res.has("error"):
				return res
			variant.bonus_objectives.append(res.value as MissionObjective)
	return {"value": variant}


## Transactionally create or update a MissionDefinition from a JSON request.
static func apply_mission(source: MissionDefinition, request: Dictionary) -> Dictionary:
	var version: Variant = request.get("version", 1)
	if not (version is int or version is float) or version != 1:
		return {
			"ok": false,
			"errors": [LevelAuthoring.issue("unsupported_version", "Authoring request version must be numeric 1")]
		}
	for key: Variant in request:
		if not str(key) in REQUEST_FIELDS:
			return {
				"ok": false,
				"errors": [LevelAuthoring.issue("unsupported_field", "Unknown request field: " + str(key))]
			}
	var mission: MissionDefinition
	if request.has("create"):
		if source != null:
			return {
				"ok": false,
				"errors": [LevelAuthoring.issue("create_requires_new", "Omit --mission when creating a new mission resource.")]
			}
		if not request.create is Dictionary:
			return {"ok": false, "errors": [LevelAuthoring.issue("invalid_create", "create must be an object")]}
		for key: Variant in request.create:
			if not str(key) in CREATE_FIELDS:
				return {"ok": false, "errors": [LevelAuthoring.issue("unsupported_field", "Unknown create field: " + str(key))]}
		mission = MissionDefinition.new()
		var meta_err := _apply_meta(mission, request.create)
		if not meta_err.is_empty():
			return {"ok": false, "errors": meta_err}
	elif source == null:
		return {"ok": false, "errors": [LevelAuthoring.issue("missing_mission", "Provide create or an existing --mission resource.")]}
	else:
		mission = _copy_mission(source)

	var ops: Variant = request.get("operations", [])
	if not ops is Array:
		return {"ok": false, "errors": [LevelAuthoring.issue("invalid_operations", "operations must be an array")]}
	for index: int in range(ops.size()):
		var data: Variant = ops[index]
		if not data is Dictionary:
			return {"ok": false, "errors": [LevelAuthoring.issue("invalid_operation", "Operation must be an object")]}
		var op := str(data.get("op", ""))
		if not OP_FIELDS.has(op):
			return {"ok": false, "errors": [LevelAuthoring.issue("unsupported_operation", "Unsupported mission operation: " + op)]}
		for k: Variant in data:
			if not str(k) in OP_FIELDS[op]:
				return {"ok": false, "errors": [LevelAuthoring.issue("unsupported_field", "Unsupported %s field: %s" % [op, k])]}
		var err := _run_operation(mission, op, data)
		if not err.is_empty():
			err[0]["operation_index"] = index
			return {"ok": false, "errors": err}

	var issues: Array[Dictionary] = mission.validate_issues()
	var allow_invalid: bool = bool(request.get("allow_invalid_draft", false))
	if not issues.is_empty():
		if allow_invalid and mission.draft_only:
			return {"ok": true, "mission": mission, "validation_errors": issues}
		return {"ok": false, "errors": issues}
	return {"ok": true, "mission": mission}


static func _apply_operation_fields(mission: MissionDefinition, data: Dictionary) -> Array:
	if data.has("operation_id"):
		if not data.operation_id is String:
			return [LevelAuthoring.issue("invalid_field_type", "operation_id must be a string")]
		mission.operation_id = StringName(str(data.operation_id))
	if data.has("draft_only"):
		if not data.draft_only is bool:
			return [LevelAuthoring.issue("invalid_field_type", "draft_only must be a boolean")]
		mission.draft_only = bool(data.draft_only)
	if data.has("practice_only"):
		if not data.practice_only is bool:
			return [LevelAuthoring.issue("invalid_field_type", "practice_only must be a boolean")]
		mission.practice_only = bool(data.practice_only)
	for str_field: String in [
		"target_code",
		"short_brief",
		"brief_what_happened",
		"brief_must_bring_back",
		"brief_unknowns",
		"brief_precautions",
		"brief_how_to_return",
		"next_assignment_victory",
		"next_assignment_alerted",
		"next_assignment_failure",
		"recommended_next_mission_id"
	]:
		if data.has(str_field):
			if not data[str_field] is String:
				return [LevelAuthoring.issue("invalid_field_type", "%s must be a string" % str_field)]
			mission.set(StringName(str_field), str(data[str_field]))
	if data.has("campaign_next_stage_id"):
		if not data.campaign_next_stage_id is String:
			return [LevelAuthoring.issue("invalid_field_type", "campaign_next_stage_id must be a string")]
		mission.campaign_next_stage_id = StringName(str(data.campaign_next_stage_id))
	for arr_field: String in ["kit_suggestions", "debrief_evidence"]:
		if data.has(arr_field):
			if not data[arr_field] is Array:
				return [LevelAuthoring.issue("invalid_field_type", "%s must be an array" % arr_field)]
			var packed := PackedStringArray()
			for entry: Variant in data[arr_field]:
				if not entry is String:
					return [LevelAuthoring.issue("invalid_field_type", "%s entries must be strings" % arr_field)]
				packed.append(str(entry))
			mission.set(StringName(arr_field), packed)
	return []


static func _apply_return_rule(mission: MissionDefinition, data: Dictionary) -> Array:
	if data.has("return_mode"):
		if not data.return_mode is String:
			return [LevelAuthoring.issue("invalid_field_type", "return_mode must be a string")]
		mission.return_mode = str(data.return_mode)
	for bool_field: String in ["require_host_orders", "require_gdo_idc", "require_survivor_home"]:
		if data.has(bool_field):
			if not data[bool_field] is bool:
				return [LevelAuthoring.issue("invalid_field_type", "%s must be a boolean" % bool_field)]
			mission.set(StringName(bool_field), bool(data[bool_field]))
	if data.has("return_gate_room"):
		if not data.return_gate_room is String:
			return [LevelAuthoring.issue("invalid_field_type", "return_gate_room must be a string")]
		mission.return_gate_room = StringName(str(data.return_gate_room))
	if data.has("return_dhd_attachment"):
		if not data.return_dhd_attachment is String:
			return [LevelAuthoring.issue("invalid_field_type", "return_dhd_attachment must be a string")]
		mission.return_dhd_attachment = StringName(str(data.return_dhd_attachment))
	return []


static func _update_objective_entry(mission: MissionDefinition, data: Dictionary) -> Array:
	var target_id := StringName(str(data.get("id", "")))
	if target_id == &"":
		return [LevelAuthoring.issue("missing_objective", "update_objective requires objective id")]
	var found: MissionObjective = null
	for obj: MissionObjective in mission.objectives:
		if obj != null and obj.id == target_id:
			found = obj
			break
	if found == null:
		return [LevelAuthoring.issue("missing_objective", "Unknown objective id: " + str(target_id))]
	if data.has("kind"):
		var kind := str(data.kind)
		if not kind in OBJECTIVE_KINDS:
			return [LevelAuthoring.issue("invalid_objective", "Unknown objective kind: " + kind)]
		found.kind = kind
	if data.has("room"):
		found.room = StringName(str(data.room))
	if data.has("marker"):
		found.marker = StringName(str(data.marker))
	if data.has("attachment"):
		found.attachment = StringName(str(data.attachment))
	if data.has("radius"):
		found.radius = float(data.radius)
	if data.has("initially_enabled"):
		found.initially_enabled = bool(data.initially_enabled)
	if data.has("require_survivor"):
		found.require_survivor = bool(data.require_survivor)
	if data.has("max_hull"):
		found.max_hull = float(data.max_hull)
	if data.has("allow_c4_instant"):
		found.allow_c4_instant = bool(data.allow_c4_instant)
	if data.has("text"):
		found.text = str(data.text)
	if data.has("prompt"):
		found.prompt = str(data.prompt)
	return []


static func _run_operation(mission: MissionDefinition, op: String, data: Dictionary) -> Array:
	match op:
		"set_meta":
			return _apply_meta(mission, data)
		"set_operation":
			return _apply_operation_fields(mission, data)
		"set_return_rule":
			return _apply_return_rule(mission, data)
		"update_objective":
			return _update_objective_entry(mission, data)
		"set_objectives":
			if not data.get("objectives") is Array:
				return [LevelAuthoring.issue("invalid_field_type", "objectives must be an array")]
			var list: Array[MissionObjective] = []
			for entry: Variant in data.objectives:
				var res := _decode_objective(entry)
				if res.has("error"):
					return [res.error]
				list.append(res.value as MissionObjective)
			mission.objectives = list
		"set_patrols":
			if not data.get("patrols") is Array:
				return [LevelAuthoring.issue("invalid_field_type", "patrols must be an array")]
			var list: Array[MissionPatrol] = []
			for entry: Variant in data.patrols:
				var res := _decode_patrol(entry)
				if res.has("error"):
					return [res.error]
				list.append(res.value as MissionPatrol)
			mission.patrols = list
		"set_alarms":
			if not data.get("alarms") is Array:
				return [LevelAuthoring.issue("invalid_field_type", "alarms must be an array")]
			var list: Array[MissionAlarm] = []
			for entry: Variant in data.alarms:
				var res := _decode_alarm(entry)
				if res.has("error"):
					return [res.error]
				list.append(res.value as MissionAlarm)
			mission.alarms = list
		"set_reinforcements":
			if not data.get("reinforcements") is Array:
				return [LevelAuthoring.issue("invalid_field_type", "reinforcements must be an array")]
			var list: Array[MissionReinforcement] = []
			for entry: Variant in data.reinforcements:
				var res := _decode_reinforcement(entry)
				if res.has("error"):
					return [res.error]
				list.append(res.value as MissionReinforcement)
			mission.reinforcements = list
		"set_triggers":
			if not data.get("triggers") is Array:
				return [LevelAuthoring.issue("invalid_field_type", "triggers must be an array")]
			var list: Array[MissionTrigger] = []
			for entry: Variant in data.triggers:
				var res := _decode_trigger(entry)
				if res.has("error"):
					return [res.error]
				list.append(res.value as MissionTrigger)
			mission.triggers = list
		"set_variants":
			if not data.get("objective_variants") is Array:
				return [LevelAuthoring.issue("invalid_field_type", "objective_variants must be an array")]
			var list: Array[MissionObjectiveVariant] = []
			for entry: Variant in data.objective_variants:
				var res := _decode_variant(entry)
				if res.has("error"):
					return [res.error]
				list.append(res.value as MissionObjectiveVariant)
			mission.objective_variants = list
	return []


static func save_mission(mission: MissionDefinition, output: String, overwrite: bool) -> Array:
	output = output.simplify_path()
	if not (output.begins_with("res://resources/missions/") or output.begins_with("user://")) or not output.ends_with(".tres"):
		return [
			LevelAuthoring.issue(
				"invalid_output_path",
				"Mission resources must be saved as .tres under res://resources/missions/ or user://"
			)
		]
	if FileAccess.file_exists(output) and not overwrite:
		return [
			LevelAuthoring.issue(
				"output_exists",
				"Output mission exists; pass --overwrite to replace: " + output
			)
		]
	var dir_path := ProjectSettings.globalize_path(output.get_base_dir())
	DirAccess.make_dir_recursive_absolute(dir_path)
	if ResourceSaver.save(mission, output) != OK:
		return [LevelAuthoring.issue("save_failed", "Failed to save mission resource: " + output)]
	return []


## Perform full engine validation on a MissionDefinition, including navmesh spawn_safety,
## entry spawn LOS isolation from patrols, and vista_clearance against adjacent rooms.
static func validate_runtime(mission: MissionDefinition, root: Node) -> Dictionary:
	var errors: Array = []
	var warnings: Array = []
	var checks: Dictionary = {
		"definition": true,
		"operation": true,
		"return_contract": true,
		"navigation": true,
		"spawn_safety": true,
		"vista_clearance": true
	}
	if mission == null:
		return {
			"ok": false,
			"errors": [LevelAuthoring.issue("missing_mission", "MissionDefinition is null")],
			"warnings": warnings,
			"checks": checks
		}
	for issue: Dictionary in mission.validate_issues():
		checks.definition = false
		var code_str: String = str(issue.get("code", ""))
		var scope_str: String = str(issue.get("scope", ""))
		if code_str in ["incomplete_operation_brief"] or scope_str == "operation":
			checks.operation = false
		if (
			"return" in code_str
			or "survivor" in code_str
			or code_str == "unreachable_return_room"
		):
			checks.return_contract = false
		errors.append(issue)
	if mission.layout == null or not errors.is_empty():
		return {
			"ok": errors.is_empty(),
			"errors": errors,
			"warnings": warnings,
			"checks": checks
		}

	var level := LevelAssembly.new()
	level.layout = mission.layout
	level.exterior_portals = mission.exterior_portals.duplicate()
	root.add_child(level)
	while not level.ready_for_navigation and level.last_errors.is_empty():
		await root.get_tree().process_frame
	if not level.last_errors.is_empty():
		checks.navigation = false
		for msg: String in level.last_errors:
			errors.append(LevelAuthoring.issue("assembly_failed", msg))
		level.queue_free()
		await root.get_tree().process_frame
		await root.get_tree().process_frame
		return {"ok": false, "errors": errors, "warnings": warnings, "checks": checks}
	await root.get_tree().physics_frame

	# Check patrol start rooms do not overlap entry room directly, and spawn offsets sit on navmesh.
	var layout := mission.layout
	var entry_node := level.get_node_or_null(
		"%s/Markers/%s" % [layout.entry_instance, layout.entry_marker]
	) as Node3D
	if mission.exterior_markers.is_empty() and entry_node != null and level.navigation_map.is_valid():
		for i: int in range(SGCNetworkManager.MAX_PLAYERS):
			var spawn_pos := entry_node.global_transform * Vector3(
				(i % 2 - 0.5) * 1.2, 0.05, (i / 2 - 0.5) * 1.6
			)
			var floor_point := NavigationServer3D.map_get_closest_point(level.navigation_map, spawn_pos)
			if floor_point.distance_to(spawn_pos) > 0.5:
				checks.spawn_safety = false
				errors.append(
					LevelAuthoring.issue(
						"spawn_off_navmesh",
						"Operative Spawn%d is not on walkable navigation mesh (distance=%.2fm)"
						% [i + 1, floor_point.distance_to(spawn_pos)],
						[str(layout.entry_instance)]
					)
				)
	for patrol_idx: int in range(mission.patrols.size()):
		var patrol: MissionPatrol = mission.patrols[patrol_idx]
		if patrol == null or patrol.rooms.is_empty():
			continue
		var start_room: String = patrol.rooms[0]
		if start_room.begins_with("exterior:"):
			continue
		if start_room == str(layout.entry_instance):
			checks.spawn_safety = false
			errors.append(
				LevelAuthoring.issue(
					"spawn_inside_patrol",
					"Patrol %d starts inside entry spawn room: %s" % [patrol_idx, start_room],
					[start_room]
				)
			)
			continue
		if (
			mission.exterior_markers.is_empty()
			and entry_node != null
			and level.get_world_3d() != null
			and level.get_world_3d().direct_space_state != null
		):
			var p_marker := level.get_node_or_null("%s/Markers/%s" % [start_room, patrol.marker]) as Node3D
			if p_marker == null:
				p_marker = level.get_node_or_null(start_room) as Node3D
			if p_marker != null:
				var from_eye := entry_node.global_position + Vector3(0.0, 1.4, 0.0)
				var to_eye := p_marker.global_position + Vector3(0.0, 1.5, 0.0)
				if from_eye.distance_to(to_eye) < 28.0:
					var query := PhysicsRayQueryParameters3D.create(from_eye, to_eye)
					var hit := level.get_world_3d().direct_space_state.intersect_ray(query)
					if hit.is_empty():
						checks.spawn_safety = false
						errors.append(
							LevelAuthoring.issue(
								"spawn_exposed_to_los",
								"Entry spawn has unobstructed initial sightline to patrol %d in %s"
								% [patrol_idx, start_room],
								[str(layout.entry_instance), start_room]
							)
						)

	# Check vista_clearance against adjacent module occupied boxes.
	var module_boxes: Dictionary = {}
	for item: LevelModuleInstance in layout.instances:
		if item == null or item.module == null:
			continue
		var deck_y := float(layout.decks.get(str(item.deck), 0.0))
		module_boxes[item.id] = item.placement(deck_y) * item.module.occupied

	for item: LevelModuleInstance in layout.instances:
		if item == null:
			continue
		var mod_node := level.get_node_or_null(str(item.id)) as Node3D
		if mod_node == null:
			continue
		for att: LevelRoomAttachment in LevelRoomComposer.resolved(item):
			if att.component != &"vista":
				continue
			var vista := mod_node.get_node_or_null(LevelRoomComposer.node_path(att)) as Node3D
			if vista == null:
				continue
			var vista_to_root := vista.global_transform
			if level.is_inside_tree():
				vista_to_root = level.global_transform.affine_inverse() * vista.global_transform
			var near_sight := vista_to_root * AABB(Vector3(-1.4, 0.2, 0.15), Vector3(2.8, 2.2, 5.0))
			for other_id: StringName in module_boxes:
				if other_id == item.id:
					continue
				var other_box: AABB = (module_boxes[other_id] as AABB).grow(-0.05)
				if other_box.intersects(near_sight):
					checks.vista_clearance = false
					errors.append(
						LevelAuthoring.issue(
							"vista_occluded",
							"Vista %s/%s window sightline is blocked by room %s" % [item.id, att.id, other_id],
							[str(item.id), str(other_id)]
						)
					)
			var exterior := vista.get_node_or_null(^"ExteriorVista") as Node3D
			if exterior != null and exterior.visible:
				for child: Node in exterior.find_children("*", "MeshInstance3D", true, false):
					var mesh_node := child as MeshInstance3D
					if mesh_node == null or not mesh_node.visible or mesh_node.mesh == null:
						continue
					var m_xform := (
						level.global_transform.affine_inverse() * mesh_node.global_transform
						if level.is_inside_tree()
						else mesh_node.global_transform
					)
					var mesh_aabb: AABB = m_xform * mesh_node.mesh.get_aabb()
					for other_id: StringName in module_boxes:
						if other_id == item.id:
							continue
						if (module_boxes[other_id] as AABB).grow(-0.05).intersects(mesh_aabb):
							checks.vista_clearance = false
							errors.append(
								LevelAuthoring.issue(
									"vista_exterior_clipping",
									"Exterior vista mesh %s inside %s/%s clips room %s"
									% [mesh_node.name, item.id, att.id, other_id],
									[str(item.id), str(other_id)]
								)
							)

	level.queue_free()
	await root.get_tree().process_frame
	await root.get_tree().process_frame
	return {
		"ok": errors.is_empty(),
		"errors": errors,
		"warnings": warnings,
		"checks": checks
	}
