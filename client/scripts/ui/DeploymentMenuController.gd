extends Node
## Edits trusted IDs through SquadManager; persistence never stores runtime state.
var lobby: LobbyUI
var store := SquadProfileStore.new()
var selected := 0
var _refreshing := false

func control(id: String) -> Node:
	return lobby.get_node("%" + id)

func _ready() -> void:
	lobby = get_parent() as LobbyUI
	var last := store.load_profiles()
	if not _net().is_in_active_session(): _squad().configure(last)
	selected = int(_squad().profile.get("play_slot", 0))
	_squad().changed.connect(refresh)
	_squad().rejected.connect(_notice)
	(control("TeamSearch") as LineEdit).text_changed.connect(_teams)
	(control("TeamOption") as OptionButton).item_selected.connect(_team_selected)
	(control("VariantOption") as OptionButton).item_selected.connect(_variant_selected)
	(control("RestoreTeamButton") as Button).pressed.connect(func() -> void: _squad().configure(SquadCatalog.default_profile(str(_squad().profile.team_id), str(_squad().profile.variant))))
	(control("ClaimSlotButton") as Button).pressed.connect(_claim)
	(control("ReadyButton") as Button).pressed.connect(func() -> void: _squad().set_ready(not bool(_squad().ready_peers.get(_net().local_peer_id, false))))
	(control("SoloButton") as Button).pressed.connect(_solo)
	(control("DisconnectButton") as Button).pressed.connect(func() -> void: _net().disconnect_game(); lobby._update_ui_state(); refresh())
	for id: String in ["PrimaryOption", "SecondaryOption", "GadgetOneOption", "GadgetTwoOption"]:
		(control(id) as OptionButton).item_selected.connect(_equipment_selected.bind(id))
	for i in range(4):
		(control("SlotCard%d" % i) as Button).pressed.connect(_select.bind(i))
	(control("SaveProfileButton") as Button).pressed.connect(_save)
	(control("DuplicateProfileButton") as Button).pressed.connect(_duplicate)
	(control("DeleteProfileButton") as Button).pressed.connect(_delete)
	(control("SavedOption") as OptionButton).item_selected.connect(_load_saved)
	(control("RotateLeft") as Button).pressed.connect(func() -> void: control("DeploymentPreview").rotate_view(-0.4))
	(control("RotateRight") as Button).pressed.connect(func() -> void: control("DeploymentPreview").rotate_view(0.4))
	(control("ViewAllButton") as Button).pressed.connect(func() -> void: control("DeploymentPreview").select_slot(-1))
	(control("PreviewSidearm") as CheckBox).toggled.connect(func(value: bool) -> void: control("DeploymentPreview").set_sidearm(value))
	(control("InspectKitOption") as OptionButton).item_selected.connect(func(index: int) -> void: control("DeploymentPreview").inspect_item(index - 1))
	_teams("")
	_saved()
	refresh()
	for notice: String in store.notices: _notice(notice)
	(control("SoloButton") as Button).grab_focus()

func _exit_tree() -> void:
	var squad := get_node_or_null("/root/SquadManager") as SGCSquadManager
	if squad == null: return
	if squad.changed.is_connected(refresh): squad.changed.disconnect(refresh)
	if squad.rejected.is_connected(_notice): squad.rejected.disconnect(_notice)

func _notice(message: String) -> void:
	lobby.status_label.text = message

func _can_plan() -> bool:
	return not _net().mission_started and (not _net().is_in_active_session() or _net().is_server)

func _can_edit() -> bool:
	if _net().mission_started: return false
	return not _net().is_in_active_session() or int(_squad().owners.get(selected, 0)) == _net().local_peer_id or (_net().is_server and int(_squad().owners.get(selected, 0)) == 0)

func _teams(query: String) -> void:
	var options := control("TeamOption") as OptionButton
	options.clear()
	for team: SGTeamDefinition in SquadCatalog.data().teams:
		if not query.is_empty() and not (team.label + " " + team.purpose).to_lower().contains(query.to_lower()): continue
		options.add_item(team.label)
		var i := options.item_count - 1
		options.set_item_metadata(i, team.id)
		if team.id == str(_squad().profile.get("team_id", "sg1")): options.select(i)

func _team_selected(index: int) -> void:
	if not _can_plan(): return
	var id := str((control("TeamOption") as OptionButton).get_item_metadata(index))
	_squad().configure(store.drafts.get(id, SquadCatalog.default_profile(id)))

func _variant_selected(index: int) -> void:
	if not _can_plan(): return
	var variant := str((control("VariantOption") as OptionButton).get_item_metadata(index))
	_squad().configure(SquadCatalog.default_profile(str(_squad().profile.team_id), variant))

func _select(index: int) -> void:
	selected = index
	control("DeploymentPreview").select_slot(index)
	refresh()

func _claim() -> void:
	if _net().is_in_active_session(): _squad().request_claim(selected)
	else:
		var profile := _squad().profile.duplicate(true)
		profile.play_slot = selected
		_squad().configure(profile)

func _solo() -> void:
	if _net().is_in_active_session(): return
	_net().player_name = lobby.player_name_edit.text.strip_edges()
	_net().is_dedicated_server = false
	if _net().host_squad_game(0, true) == OK: lobby._on_start_game_pressed()

func replace_member(index: int) -> void:
	if _refreshing or not _can_edit(): return
	var id := str(lobby.class_option_button.get_item_metadata(index))
	_squad().request_edit(selected, SquadCatalog.member_slot(id, selected))

func _equipment_selected(index: int, option_id: String) -> void:
	if _refreshing or not _can_edit(): return
	var slot := _squad().slot(selected)
	var item := str((control(option_id) as OptionButton).get_item_metadata(index))
	match option_id:
		"PrimaryOption": slot.primary = item
		"SecondaryOption": slot.secondary = item
		"GadgetOneOption": slot.gadgets[0] = item
		"GadgetTwoOption": slot.gadgets[1] = item
	if not _squad().request_edit(selected, slot): refresh()

func _equipment(id: String, kind: int, selected_id: String, member: String, other: String = "") -> void:
	var options := control(id) as OptionButton
	options.clear()
	for equipment: EquipmentDefinition in SquadCatalog.data().equipment:
		if equipment.slot != kind: continue
		var reason := SquadCatalog.lock_reason(member, equipment.id, kind)
		if equipment.id == other: reason = "The two gadget slots must be different"
		options.add_item(equipment.label + ("  [LOCKED]" if not reason.is_empty() else ""))
		var index := options.item_count - 1
		options.set_item_metadata(index, equipment.id)
		options.set_item_disabled(index, not reason.is_empty())
		options.get_popup().set_item_tooltip(index, reason if not reason.is_empty() else equipment.requirement_text)
		if equipment.id == selected_id: options.select(index)
	options.disabled = not _can_edit()

func refresh() -> void:
	if not is_inside_tree() or not _squad().active(): return
	_refreshing = true
	var profile := _squad().profile
	var unit := SquadCatalog.team(str(profile.team_id))
	(control("TeamPurpose") as Label).text = unit.purpose
	var custom: bool = profile.slots != SquadCatalog.default_profile(unit.id, str(profile.variant)).slots
	(control("TeamBasis") as Label).text = unit.basis + ("  /  CUSTOM DETACHMENT" if custom else "  /  AUTHORED PRESET") + "\nFour-person composition and equipment qualifications: TDC gameplay doctrine."
	(control("TeamBasis") as Label).tooltip_text = unit.source_url
	var variants := control("VariantOption") as OptionButton
	variants.clear()
	for id: Variant in unit.variants:
		variants.add_item(str(id).capitalize() + " preset")
		variants.set_item_metadata(variants.item_count - 1, str(id))
		if str(id) == str(profile.variant): variants.select(variants.item_count - 1)
	variants.visible = unit.variants.size() > 1
	variants.disabled = not _can_plan()
	(control("TeamOption") as OptionButton).disabled = not _can_plan()
	(control("RestoreTeamButton") as Button).disabled = not _can_plan()
	var team_option := control("TeamOption") as OptionButton
	for i in range(team_option.item_count):
		if str(team_option.get_item_metadata(i)) == unit.id: team_option.select(i)
	var slot := _squad().slot(selected)
	var person := SquadCatalog.member(str(slot.member_id))
	lobby.class_option_button.clear()
	var used: Array[String] = []
	for entry: Dictionary in profile.slots: used.append(str(entry.member_id))
	for member: OperativeDefinition in SquadCatalog.data().operatives:
		lobby.class_option_button.add_item(SquadCatalog.team(member.team_id).label + " / " + member.label + " · " + member.role)
		var index := lobby.class_option_button.item_count - 1
		lobby.class_option_button.set_item_metadata(index, member.id)
		lobby.class_option_button.set_item_disabled(index, member.id in used and member.id != person.id)
		if member.id == person.id: lobby.class_option_button.select(index)
	lobby.class_option_button.disabled = not _can_edit()
	var stats: Dictionary = SGCNetworkManager.CLASS_PROFILES[person.archetype]
	var qualifications := PackedStringArray()
	for qualification: String in person.qualifications: qualifications.append(qualification.replace("_", " ").capitalize())
	lobby.class_desc_label.text = person.label + "\n" + person.role.to_upper() + "\n\n" + person.description + "\n\n%.0f HP  •  %.1f m/s\nQualifications: %s" % [stats.health, stats.speed, ", ".join(qualifications)]
	_equipment("PrimaryOption", 0, str(slot.primary), person.id)
	_equipment("SecondaryOption", 1, str(slot.secondary), person.id)
	_equipment("GadgetOneOption", 2, str(slot.gadgets[0]), person.id, str(slot.gadgets[1]))
	_equipment("GadgetTwoOption", 2, str(slot.gadgets[1]), person.id, str(slot.gadgets[0]))
	(control("EquipmentPolicy") as Label).text = "Two equipped gadgets only. Hover a locked item for its qualification. Heavy support: Marine heavy specialists. Staff: Teal'c. Alien sidearms: trained personnel.\nG / Y: equipped gadgets 1 / 2."
	for i in range(4):
		var entry: Dictionary = profile.slots[i]
		var member := SquadCatalog.member(str(entry.member_id))
		var owner_peer := int(_squad().owners.get(i, 0))
		var ownership := str(_net().peers.get(owner_peer, {}).get("name", "Human")) if owner_peer > 0 else "AI vacancy"
		if not _net().is_in_active_session(): ownership = "YOU" if i == int(profile.play_slot) else "AI"
		var ready := " • READY" if bool(_squad().ready_peers.get(owner_peer, false)) else ""
		var card := control("SlotCard%d" % i) as Button
		card.text = "%s%d  %s\n%s · %s%s\n%s / %s" % ["▸ " if i == selected else "", i + 1, member.label, member.role, ownership, ready, SquadCatalog.equipment(str(entry.primary)).label, SquadCatalog.equipment(str(entry.secondary)).label]
		card.tooltip_text = "%s\n%s + %s" % [member.description, SquadCatalog.equipment(str(entry.gadgets[0])).label, SquadCatalog.equipment(str(entry.gadgets[1])).label]
	control("DeploymentPreview").set_profile(profile, selected)
	var inspection := control("InspectKitOption") as OptionButton
	var previous := inspection.selected
	inspection.clear()
	inspection.add_item("Inspect operative fit-out")
	for item: String in [str(slot.primary), str(slot.secondary), str(slot.gadgets[0]), str(slot.gadgets[1])]: inspection.add_item("Inspect: " + SquadCatalog.equipment(item).label)
	inspection.select(maxi(0, previous))
	lobby.roster_list.clear()
	lobby.roster_list.add_item("4 OPERATIVES  •  " + ("SOLO / CO-OP READY" if _squad().deployment_error().is_empty() else _squad().deployment_error()))
	(control("ClaimSlotButton") as Button).disabled = _net().mission_started or (_net().is_in_active_session() and int(_squad().owners.get(selected, 0)) not in [0, _net().local_peer_id])
	(control("SoloButton") as Button).disabled = _net().is_in_active_session()
	(control("DisconnectButton") as Button).disabled = not _net().is_in_active_session()
	(control("ReadyButton") as Button).visible = _net().is_in_active_session() and not _net().is_server
	(control("ReadyButton") as Button).text = "UNREADY" if bool(_squad().ready_peers.get(_net().local_peer_id, false)) else "READY"
	var local_profile := profile.duplicate(true)
	var local_slot := _squad().slot_for_peer(_net().local_peer_id)
	if local_slot >= 0: local_profile.play_slot = local_slot
	var result := store.save_draft(local_profile)
	if result != OK: _notice("Squad could not be saved (%s). Original data retained." % error_string(result))
	_refreshing = false
	lobby._update_ui_state()

func _saved() -> void:
	var options := control("SavedOption") as OptionButton
	options.clear()
	options.add_item("Choose a saved squad…")
	options.set_item_metadata(0, "")
	for label: Variant in store.saved:
		options.add_item(str(label))
		options.set_item_metadata(options.item_count - 1, str(label))

func _save() -> void:
	var label := (control("ProfileName") as LineEdit).text.strip_edges()
	if label.is_empty(): _notice("Enter a profile name to save this squad."); return
	var result := store.save_as(label, _squad().profile)
	_saved()
	_notice("Squad saved: " + label if result == OK else "Could not save squad: " + error_string(result))

func _duplicate() -> void:
	var base := (control("ProfileName") as LineEdit).text.strip_edges()
	if base.is_empty(): base = SquadCatalog.team(str(_squad().profile.team_id)).label
	var label := base + " copy"
	var number := 2
	while store.saved.has(label):
		label = base + " copy " + str(number)
		number += 1
	(control("ProfileName") as LineEdit).text = label
	_save()

func _delete() -> void:
	var options := control("SavedOption") as OptionButton
	var label := str(options.get_item_metadata(options.selected))
	if label.is_empty(): return
	var result := store.delete_saved(label)
	_saved()
	_notice("Deleted saved squad: " + label if result == OK else "Could not delete saved squad: " + error_string(result))

func _load_saved(index: int) -> void:
	if not _can_plan() or index <= 0: return
	var label := str((control("SavedOption") as OptionButton).get_item_metadata(index))
	(control("ProfileName") as LineEdit).text = label
	_squad().configure(store.saved[label])
	_teams((control("TeamSearch") as LineEdit).text)


func _squad() -> SGCSquadManager:
	return (Engine.get_main_loop() as SceneTree).root.get_node("SquadManager") as SGCSquadManager


func _net() -> SGCNetworkManager:
	return (Engine.get_main_loop() as SceneTree).root.get_node("NetworkManager") as SGCNetworkManager
