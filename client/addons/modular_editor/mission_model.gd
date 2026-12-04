@tool
extends RefCounted
## Shared mission authoring state for the Godot editor bottom panel.
## Clones native MissionDefinition resources cleanly for UndoRedo and reuses
## MissionDefinition.validate_issues() / MissionAuthoring.save_mission().

signal changed

var mission: MissionDefinition = MissionDefinition.new()
var resource_path: String = "res://resources/missions/goauld_infiltration.tres"
var issues: Array[Dictionary] = []
var errors: PackedStringArray = PackedStringArray()
var dirty: bool = false


func load_mission(path: String) -> bool:
	var clean: String = path.strip_edges().simplify_path()
	if clean.is_empty() or not ResourceLoader.exists(clean):
		errors = PackedStringArray(["Mission resource not found: " + clean])
		changed.emit()
		return false
	var loaded: MissionDefinition = ResourceLoader.load(
		clean, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP
	) as MissionDefinition
	if loaded == null:
		errors = PackedStringArray(["Not a MissionDefinition resource: " + clean])
		changed.emit()
		return false
	mission = MissionAuthoring._copy_mission(loaded)
	resource_path = clean
	dirty = false
	errors.clear()
	revalidate()
	changed.emit()
	return true


func save_mission(path: String = "", allow_invalid_draft: bool = false) -> bool:
	var target: String = (path if not path.strip_edges().is_empty() else resource_path).strip_edges().simplify_path()
	revalidate()
	if not issues.is_empty() and not (allow_invalid_draft and mission.draft_only):
		errors = PackedStringArray(["Cannot save mission with validation errors (set draft_only and use Save Draft if intentionally saving a broken WIP draft)."])
		changed.emit()
		return false
	var save_errs: Array = MissionAuthoring.save_mission(mission, target, true)
	if not save_errs.is_empty():
		var msgs: PackedStringArray = PackedStringArray()
		for item: Variant in save_errs:
			if item is Dictionary:
				msgs.append(str((item as Dictionary).get("reason", "Save failed")))
		errors = msgs
		changed.emit()
		return false
	resource_path = target
	dirty = false
	errors.clear()
	changed.emit()
	return true


func restore(snapshot: MissionDefinition) -> void:
	if snapshot == null:
		return
	mission = MissionAuthoring._copy_mission(snapshot)
	errors.clear()
	revalidate()
	changed.emit()


func revalidate() -> Array[Dictionary]:
	issues = mission.validate_issues()
	return issues


func orders_preview() -> Dictionary:
	return mission.build_orders_preview()


func edited_operation(patch: Dictionary) -> MissionDefinition:
	var next: MissionDefinition = MissionAuthoring._copy_mission(mission)
	if patch.has("title"):
		next.title = str(patch["title"])
	if patch.has("operation_id"):
		next.operation_id = StringName(str(patch["operation_id"]).strip_edges())
	if patch.has("draft_only"):
		next.draft_only = bool(patch["draft_only"])
	if patch.has("practice_only"):
		next.practice_only = bool(patch["practice_only"])
	if patch.has("target_code"):
		next.target_code = str(patch["target_code"])
	if patch.has("short_brief"):
		next.short_brief = str(patch["short_brief"])
	if patch.has("brief_what_happened"):
		next.brief_what_happened = str(patch["brief_what_happened"])
	if patch.has("brief_must_bring_back"):
		next.brief_must_bring_back = str(patch["brief_must_bring_back"])
	if patch.has("brief_unknowns"):
		next.brief_unknowns = str(patch["brief_unknowns"])
	if patch.has("brief_precautions"):
		next.brief_precautions = str(patch["brief_precautions"])
	if patch.has("brief_how_to_return"):
		next.brief_how_to_return = str(patch["brief_how_to_return"])
	if patch.has("kit_suggestions"):
		next.kit_suggestions = _to_packed_lines(patch["kit_suggestions"])
	if patch.has("debrief_evidence"):
		next.debrief_evidence = _to_packed_lines(patch["debrief_evidence"])
	if patch.has("next_assignment_victory"):
		next.next_assignment_victory = str(patch["next_assignment_victory"])
	if patch.has("next_assignment_alerted"):
		next.next_assignment_alerted = str(patch["next_assignment_alerted"])
	if patch.has("next_assignment_failure"):
		next.next_assignment_failure = str(patch["next_assignment_failure"])
	if patch.has("campaign_next_stage_id"):
		next.campaign_next_stage_id = StringName(str(patch["campaign_next_stage_id"]).strip_edges())
	if patch.has("recommended_next_mission_id"):
		next.recommended_next_mission_id = str(patch["recommended_next_mission_id"]).strip_edges()
	return next


func edited_return_rule(patch: Dictionary) -> MissionDefinition:
	var next: MissionDefinition = MissionAuthoring._copy_mission(mission)
	if patch.has("return_mode"):
		next.return_mode = str(patch["return_mode"])
	if patch.has("require_host_orders"):
		next.require_host_orders = bool(patch["require_host_orders"])
	if patch.has("require_gdo_idc"):
		next.require_gdo_idc = bool(patch["require_gdo_idc"])
	if patch.has("return_gate_room"):
		next.return_gate_room = StringName(str(patch["return_gate_room"]).strip_edges())
	if patch.has("return_dhd_attachment"):
		next.return_dhd_attachment = StringName(str(patch["return_dhd_attachment"]).strip_edges())
	if patch.has("require_survivor_home"):
		next.require_survivor_home = bool(patch["require_survivor_home"])
	if patch.has("debrief_evidence"):
		next.debrief_evidence = _to_packed_lines(patch["debrief_evidence"])
	if patch.has("next_assignment_victory"):
		next.next_assignment_victory = str(patch["next_assignment_victory"])
	if patch.has("next_assignment_alerted"):
		next.next_assignment_alerted = str(patch["next_assignment_alerted"])
	if patch.has("next_assignment_failure"):
		next.next_assignment_failure = str(patch["next_assignment_failure"])
	if patch.has("recommended_next_mission_id"):
		next.recommended_next_mission_id = str(patch["recommended_next_mission_id"]).strip_edges()
	return next


func edited_objective(index: int, patch: Dictionary) -> MissionDefinition:
	var next: MissionDefinition = MissionAuthoring._copy_mission(mission)
	if index < 0 or index >= next.objectives.size():
		return next
	var obj: MissionObjective = next.objectives[index]
	if obj == null:
		return next
	if patch.has("id"):
		obj.id = StringName(str(patch["id"]).strip_edges())
	if patch.has("kind"):
		obj.kind = str(patch["kind"])
	if patch.has("room"):
		obj.room = StringName(str(patch["room"]).strip_edges())
	if patch.has("marker"):
		obj.marker = StringName(str(patch["marker"]).strip_edges())
	if patch.has("attachment"):
		obj.attachment = StringName(str(patch["attachment"]).strip_edges())
	if patch.has("radius"):
		obj.radius = float(patch["radius"])
	if patch.has("initially_enabled"):
		obj.initially_enabled = bool(patch["initially_enabled"])
	if patch.has("require_survivor"):
		obj.require_survivor = bool(patch["require_survivor"])
	if patch.has("text"):
		obj.text = str(patch["text"])
	if patch.has("prompt"):
		obj.prompt = str(patch["prompt"])
	return next


static func _to_packed_lines(value: Variant) -> PackedStringArray:
	var result := PackedStringArray()
	if value is PackedStringArray:
		return (value as PackedStringArray).duplicate()
	if value is Array:
		for item: Variant in (value as Array):
			var txt := str(item).strip_edges()
			if not txt.is_empty():
				result.append(txt)
		return result
	for line: String in str(value).split("\n", false):
		var clean := line.strip_edges()
		if not clean.is_empty():
			result.append(clean)
	return result
