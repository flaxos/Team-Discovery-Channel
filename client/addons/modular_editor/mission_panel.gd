@tool
extends VBoxContainer
## Human Mission & Operation authoring dock sharing native MissionDefinition (.tres)
## resources, validation rules, and SGC orders previews with the CLI authoring pipeline.

const MissionModel = preload("mission_model.gd")

signal edit_requested(candidate: MissionDefinition, title: String)
signal run_draft_requested(path: String)

var model := MissionModel.new()

var mission_path: LineEdit
var status_label: Label

# Operation & SGC Brief fields
var title_edit: LineEdit
var operation_id_edit: LineEdit
var target_code_edit: LineEdit
var draft_only_check: CheckBox
var practice_only_check: CheckBox
var short_brief_edit: LineEdit
var what_happened_edit: TextEdit
var must_bring_back_edit: TextEdit
var unknowns_edit: TextEdit
var precautions_edit: TextEdit
var how_to_return_edit: TextEdit
var kit_suggestions_edit: TextEdit

# Return & Debrief Contract fields
var return_mode_picker: OptionButton
var require_host_orders_check: CheckBox
var require_gdo_idc_check: CheckBox
var require_survivor_home_check: CheckBox
var return_gate_room_edit: LineEdit
var return_dhd_attachment_edit: LineEdit
var debrief_evidence_edit: TextEdit
var next_victory_edit: LineEdit
var next_alerted_edit: LineEdit
var next_failure_edit: LineEdit
var recommended_next_edit: LineEdit

# Objective fields
var objective_picker: OptionButton
var obj_id_edit: LineEdit
var obj_kind_picker: OptionButton
var obj_room_edit: LineEdit
var obj_marker_edit: LineEdit
var obj_attachment_edit: LineEdit
var obj_require_survivor_check: CheckBox
var obj_text_edit: LineEdit
var obj_prompt_edit: LineEdit

# Diagnostics & Live SGC Orders Preview
var validation_output: RichTextLabel
var orders_preview_output: RichTextLabel


func _init() -> void:
	name = "MissionOperationPanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()


func _ready() -> void:
	model.changed.connect(refresh)
	refresh()


func _btn(parent: Control, label: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func _labeled_line(parent: Control, title_str: String, min_w: float = 220.0) -> LineEdit:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = title_str
	lbl.custom_minimum_size.x = 135.0
	row.add_child(lbl)
	var le := LineEdit.new()
	le.custom_minimum_size.x = 120.0
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(le)
	parent.add_child(row)
	return le


func _labeled_text(parent: Control, title_str: String, min_h: float = 48.0) -> TextEdit:
	var box := VBoxContainer.new()
	var lbl := Label.new()
	lbl.text = title_str
	box.add_child(lbl)
	var te := TextEdit.new()
	te.custom_minimum_size = Vector2(0.0, min_h)
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(te)
	parent.add_child(box)
	return te


func _build_ui() -> void:
	var top := HFlowContainer.new()
	top.name = "MissionActions"
	add_child(top)
	mission_path = LineEdit.new()
	mission_path.text = model.resource_path
	mission_path.custom_minimum_size.x = 260.0
	mission_path.tooltip_text = "MissionDefinition (.tres) path under res://resources/missions/ or user://"
	top.add_child(mission_path)
	_btn(top, "Open / Reload", func() -> void: open_mission(mission_path.text))
	_btn(top, "Save", func() -> void: save_current_mission(false))
	_btn(top, "Save Draft", func() -> void: save_current_mission(true))
	_btn(top, "Validate", func() -> void: run_validation())
	_btn(top, "Preview Orders", func() -> void: refresh_orders_preview())
	_btn(top, "Run Draft from SGC", func() -> void: _on_run_draft_pressed())
	status_label = Label.new()
	status_label.text = "Ready"
	top.add_child(status_label)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 260.0
	add_child(scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override(&"margin_left", 6)
	margin.add_theme_constant_override(&"margin_right", 10)
	margin.add_theme_constant_override(&"margin_top", 4)
	margin.add_theme_constant_override(&"margin_bottom", 6)
	scroll.add_child(margin)

	var body := HBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override(&"separation", 12)
	margin.add_child(body)

	# Column 1: Operation & 5-part SGC Brief
	var col_brief := VBoxContainer.new()
	col_brief.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_brief.size_flags_stretch_ratio = 1.05
	body.add_child(col_brief)
	var h_brief := Label.new()
	h_brief.text = "OPERATION & SGC ORDERS BRIEF"
	col_brief.add_child(h_brief)
	title_edit = _labeled_line(col_brief, "Mission Title")
	operation_id_edit = _labeled_line(col_brief, "Operation ID")
	target_code_edit = _labeled_line(col_brief, "Target Address")
	draft_only_check = CheckBox.new()
	draft_only_check.text = "Draft Only (hidden from Lobby; [DRAFT] tag)"
	col_brief.add_child(draft_only_check)
	practice_only_check = CheckBox.new()
	practice_only_check.text = "Practice / Qualification Only (excluded from career records)"
	col_brief.add_child(practice_only_check)
	short_brief_edit = _labeled_line(col_brief, "Short Brief")
	what_happened_edit = _labeled_text(col_brief, "1. What Happened", 48.0)
	must_bring_back_edit = _labeled_text(col_brief, "2. Must Bring Back", 48.0)
	unknowns_edit = _labeled_text(col_brief, "3. What Remains Unknown", 44.0)
	precautions_edit = _labeled_text(col_brief, "4. Precautions & Armoury Options", 48.0)
	how_to_return_edit = _labeled_text(col_brief, "5. How To Return Safely", 48.0)
	kit_suggestions_edit = _labeled_text(col_brief, "Kit Suggestions (one per line)", 42.0)
	_btn(col_brief, "Apply Brief", apply_brief_edits)

	# Column 2: Return Contract, Debrief & Objective Editor
	var col_rules := VBoxContainer.new()
	col_rules.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_rules.size_flags_stretch_ratio = 0.95
	body.add_child(col_rules)
	var h_ret := Label.new()
	h_ret.text = "RETURN & DEBRIEF CONTRACT"
	col_rules.add_child(h_ret)
	var mode_row := HBoxContainer.new()
	var mode_lbl := Label.new()
	mode_lbl.text = "Return Mode"
	mode_lbl.custom_minimum_size.x = 135.0
	mode_row.add_child(mode_lbl)
	return_mode_picker = OptionButton.new()
	for mode_name: String in ["direct_extract", "stargate_dhd", "sgc_evac"]:
		return_mode_picker.add_item(mode_name)
	mode_row.add_child(return_mode_picker)
	col_rules.add_child(mode_row)
	require_host_orders_check = CheckBox.new()
	require_host_orders_check.text = "Require Host Orders (Lvl 27)"
	col_rules.add_child(require_host_orders_check)
	require_gdo_idc_check = CheckBox.new()
	require_gdo_idc_check.text = "Require GDO IDC (stargate_dhd)"
	col_rules.add_child(require_gdo_idc_check)
	require_survivor_home_check = CheckBox.new()
	require_survivor_home_check.text = "Require Survivor Home Alive"
	col_rules.add_child(require_survivor_home_check)
	return_gate_room_edit = _labeled_line(col_rules, "Return Gate Room")
	return_dhd_attachment_edit = _labeled_line(col_rules, "Return DHD Anchor")
	debrief_evidence_edit = _labeled_text(col_rules, "Debrief Evidence (one per line)", 44.0)
	next_victory_edit = _labeled_line(col_rules, "Impact (Quiet Win)")
	next_alerted_edit = _labeled_line(col_rules, "Impact (Alerted Win)")
	next_failure_edit = _labeled_line(col_rules, "Impact (Failure)")
	recommended_next_edit = _labeled_line(col_rules, "Recommended Next ID")
	_btn(col_rules, "Apply Return Rule", apply_return_rule_edits)

	var h_obj := Label.new()
	h_obj.text = "OBJECTIVE EDITOR"
	col_rules.add_child(h_obj)
	var pick_row := HBoxContainer.new()
	var pick_lbl := Label.new()
	pick_lbl.text = "Objective"
	pick_lbl.custom_minimum_size.x = 135.0
	pick_row.add_child(pick_lbl)
	objective_picker = OptionButton.new()
	objective_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	objective_picker.item_selected.connect(_on_objective_selected)
	pick_row.add_child(objective_picker)
	col_rules.add_child(pick_row)
	obj_id_edit = _labeled_line(col_rules, "Objective ID")
	var kind_row := HBoxContainer.new()
	var kind_lbl := Label.new()
	kind_lbl.text = "Kind"
	kind_lbl.custom_minimum_size.x = 135.0
	kind_row.add_child(kind_lbl)
	obj_kind_picker = OptionButton.new()
	for k: String in MissionAuthoring.OBJECTIVE_KINDS:
		obj_kind_picker.add_item(k)
	kind_row.add_child(obj_kind_picker)
	col_rules.add_child(kind_row)
	obj_room_edit = _labeled_line(col_rules, "Room")
	obj_marker_edit = _labeled_line(col_rules, "Marker")
	obj_attachment_edit = _labeled_line(col_rules, "Attachment")
	obj_require_survivor_check = CheckBox.new()
	obj_require_survivor_check.text = "Require Survivor in Extract Zone"
	col_rules.add_child(obj_require_survivor_check)
	obj_text_edit = _labeled_line(col_rules, "HUD Text")
	obj_prompt_edit = _labeled_line(col_rules, "Prompt")
	_btn(col_rules, "Apply Objective", apply_objective_edits)

	# Column 3: Actionable Diagnostics & Live SGC Orders Preview
	var col_diag := VBoxContainer.new()
	col_diag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_diag.size_flags_stretch_ratio = 1.15
	body.add_child(col_diag)
	var h_val := Label.new()
	h_val.text = "VALIDATION DIAGNOSTICS (SHARED)"
	col_diag.add_child(h_val)
	validation_output = RichTextLabel.new()
	validation_output.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	validation_output.custom_minimum_size = Vector2(0.0, 150.0)
	validation_output.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	validation_output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col_diag.add_child(validation_output)
	var h_prev := Label.new()
	h_prev.text = "SGC ORDERS PREVIEW"
	col_diag.add_child(h_prev)
	orders_preview_output = RichTextLabel.new()
	orders_preview_output.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	orders_preview_output.custom_minimum_size = Vector2(0.0, 180.0)
	orders_preview_output.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	orders_preview_output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col_diag.add_child(orders_preview_output)


func open_mission(path_str: String) -> bool:
	mission_path.text = path_str.strip_edges()
	return model.load_mission(mission_path.text)


func save_current_mission(allow_invalid_draft: bool = false) -> bool:
	var target: String = mission_path.text.strip_edges()
	var ok: bool = model.save_mission(target, allow_invalid_draft)
	refresh()
	return ok


func run_validation() -> Array[Dictionary]:
	var found: Array[Dictionary] = model.revalidate()
	refresh()
	return found


func _commit_candidate(candidate: MissionDefinition, action_title: String) -> void:
	model.dirty = true
	if edit_requested.get_connections().is_empty():
		model.restore(candidate)
	else:
		edit_requested.emit(candidate, action_title)


func apply_brief_edits() -> void:
	var candidate: MissionDefinition = model.edited_operation({
		"title": title_edit.text,
		"operation_id": operation_id_edit.text,
		"target_code": target_code_edit.text,
		"draft_only": draft_only_check.button_pressed,
		"practice_only": practice_only_check.button_pressed,
		"short_brief": short_brief_edit.text,
		"brief_what_happened": what_happened_edit.text,
		"brief_must_bring_back": must_bring_back_edit.text,
		"brief_unknowns": unknowns_edit.text,
		"brief_precautions": precautions_edit.text,
		"brief_how_to_return": how_to_return_edit.text,
		"kit_suggestions": kit_suggestions_edit.text
	})
	_commit_candidate(candidate, "Edit Operation Brief")


func apply_return_rule_edits() -> void:
	var mode_str: String = "direct_extract"
	if return_mode_picker.selected >= 0:
		mode_str = return_mode_picker.get_item_text(return_mode_picker.selected)
	var candidate: MissionDefinition = model.edited_return_rule({
		"return_mode": mode_str,
		"require_host_orders": require_host_orders_check.button_pressed,
		"require_gdo_idc": require_gdo_idc_check.button_pressed,
		"require_survivor_home": require_survivor_home_check.button_pressed,
		"return_gate_room": return_gate_room_edit.text,
		"return_dhd_attachment": return_dhd_attachment_edit.text,
		"debrief_evidence": debrief_evidence_edit.text,
		"next_assignment_victory": next_victory_edit.text,
		"next_assignment_alerted": next_alerted_edit.text,
		"next_assignment_failure": next_failure_edit.text,
		"recommended_next_mission_id": recommended_next_edit.text
	})
	_commit_candidate(candidate, "Edit Return & Debrief Rule")


func apply_objective_edits() -> void:
	var idx: int = objective_picker.selected
	if idx < 0 or idx >= model.mission.objectives.size():
		return
	var kind_str: String = "reach"
	if obj_kind_picker.selected >= 0:
		kind_str = obj_kind_picker.get_item_text(obj_kind_picker.selected)
	var candidate: MissionDefinition = model.edited_objective(idx, {
		"id": obj_id_edit.text,
		"kind": kind_str,
		"room": obj_room_edit.text,
		"marker": obj_marker_edit.text,
		"attachment": obj_attachment_edit.text,
		"require_survivor": obj_require_survivor_check.button_pressed,
		"text": obj_text_edit.text,
		"prompt": obj_prompt_edit.text
	})
	_commit_candidate(candidate, "Edit Objective")


func _on_objective_selected(idx: int) -> void:
	_populate_objective_fields(idx)


func _populate_objective_fields(idx: int) -> void:
	if idx < 0 or idx >= model.mission.objectives.size():
		obj_id_edit.text = ""
		obj_room_edit.text = ""
		obj_marker_edit.text = ""
		obj_attachment_edit.text = ""
		obj_require_survivor_check.button_pressed = false
		obj_text_edit.text = ""
		obj_prompt_edit.text = ""
		return
	var obj: MissionObjective = model.mission.objectives[idx]
	if obj == null:
		return
	obj_id_edit.text = str(obj.id)
	for i: int in range(obj_kind_picker.item_count):
		if obj_kind_picker.get_item_text(i) == obj.kind:
			obj_kind_picker.select(i)
			break
	obj_room_edit.text = str(obj.room)
	obj_marker_edit.text = str(obj.marker)
	obj_attachment_edit.text = str(obj.attachment)
	obj_require_survivor_check.button_pressed = obj.require_survivor
	obj_text_edit.text = obj.text
	obj_prompt_edit.text = obj.prompt


func refresh_orders_preview() -> void:
	var preview: Dictionary = model.orders_preview()
	var prefix: String = "[DRAFT] " if bool(preview.get("draft_only", false)) else ""
	var obj_lines: Array[String] = []
	for item: Variant in preview.get("objectives", []) as Array:
		if item is Dictionary:
			var d: Dictionary = item as Dictionary
			obj_lines.append("- %s (%s @ %s): %s" % [str(d.get("id", "")), str(d.get("kind", "")), str(d.get("room", "")), str(d.get("text", ""))])
	orders_preview_output.text = "%s%s [%s]\nReturn: %s (HostOrders=%s, GDO=%s, SurvivorHome=%s)\n\n1. %s\n2. %s\n3. %s\n4. %s\n5. %s\n\nObjectives:\n%s" % [
		prefix,
		str(preview.get("title", "")),
		str(preview.get("target_code", "")),
		str(preview.get("return_mode", "direct_extract")),
		str(preview.get("require_host_orders", false)),
		str(preview.get("require_gdo_idc", false)),
		str(preview.get("require_survivor_home", false)),
		str(preview.get("what_happened", "")),
		str(preview.get("must_bring_back", "")),
		str(preview.get("unknowns", "")),
		str(preview.get("precautions", "")),
		str(preview.get("how_to_return", "")),
		"\n".join(obj_lines)
	]


func _on_run_draft_pressed() -> void:
	run_validation()
	if not model.issues.is_empty():
		model.errors = PackedStringArray(["Fix validation issues before running draft from SGC."])
		refresh()
		return
	var target: String = mission_path.text.strip_edges()
	if not save_current_mission(false):
		return
	run_draft_requested.emit(target)


func refresh() -> void:
	var m: MissionDefinition = model.mission
	if m == null:
		return
	if not mission_path.has_focus():
		mission_path.text = model.resource_path
	title_edit.text = m.title
	operation_id_edit.text = str(m.operation_id)
	target_code_edit.text = m.target_code
	draft_only_check.button_pressed = m.draft_only
	practice_only_check.button_pressed = m.practice_only
	short_brief_edit.text = m.short_brief
	what_happened_edit.text = m.brief_what_happened
	must_bring_back_edit.text = m.brief_must_bring_back
	unknowns_edit.text = m.brief_unknowns
	precautions_edit.text = m.brief_precautions
	how_to_return_edit.text = m.brief_how_to_return
	kit_suggestions_edit.text = "\n".join(m.kit_suggestions)

	for i: int in range(return_mode_picker.item_count):
		if return_mode_picker.get_item_text(i) == m.return_mode:
			return_mode_picker.select(i)
			break
	require_host_orders_check.button_pressed = m.require_host_orders
	require_gdo_idc_check.button_pressed = m.require_gdo_idc
	require_survivor_home_check.button_pressed = m.require_survivor_home
	return_gate_room_edit.text = str(m.return_gate_room)
	return_dhd_attachment_edit.text = str(m.return_dhd_attachment)
	debrief_evidence_edit.text = "\n".join(m.debrief_evidence)
	next_victory_edit.text = m.next_assignment_victory
	next_alerted_edit.text = m.next_assignment_alerted
	next_failure_edit.text = m.next_assignment_failure
	recommended_next_edit.text = m.recommended_next_mission_id

	var prev_sel: int = maxi(0, objective_picker.selected)
	objective_picker.clear()
	for i: int in range(m.objectives.size()):
		var obj: MissionObjective = m.objectives[i]
		objective_picker.add_item("%d: %s (%s)" % [i + 1, str(obj.id), obj.kind] if obj != null else "%d: <null>" % (i + 1))
	if objective_picker.item_count > 0:
		var sel: int = mini(prev_sel, objective_picker.item_count - 1)
		objective_picker.select(sel)
		_populate_objective_fields(sel)
	else:
		_populate_objective_fields(-1)

	var lines: Array[String] = []
	if not model.errors.is_empty():
		for err: String in model.errors:
			lines.append("[FILE ERROR] " + err)
	if model.issues.is_empty():
		lines.append("PASS — 0 validation issues (operation, return contract, doors, layout OK).")
	else:
		for issue: Dictionary in model.issues:
			lines.append(
				"[%s:%s] %s — %s\n  Remedy: %s"
				% [
					str(issue.get("scope", "operation")).to_upper(),
					str(issue.get("target_id", "")),
					str(issue.get("code", "")),
					str(issue.get("reason", "")),
					str(issue.get("remedy", ""))
				]
			)
	validation_output.text = "\n\n".join(lines)
	status_label.text = ("Unsaved | " if model.dirty else "Saved | ") + ("%d issue(s)" % model.issues.size())
	refresh_orders_preview()
