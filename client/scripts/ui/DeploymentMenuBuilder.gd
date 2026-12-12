extends RefCounted
## Layout construction keeps mission/session handlers in LobbyUI, with a cosmetic stage.
static func add(parent: Node, node: Node, id: String = "") -> Node:
	parent.add_child(node)
	node.owner = parent if parent is LobbyUI else parent.owner
	if not id.is_empty():
		node.name = id
		node.owner = parent if parent is LobbyUI else parent.owner
		node.unique_name_in_owner = true
	return node

static func label(parent: Node, text: String, id: String = "", size: int = 15) -> Label:
	var node := Label.new()
	node.text = text
	node.autowrap_mode = TextServer.AUTOWRAP_OFF if parent is HBoxContainer else TextServer.AUTOWRAP_WORD_SMART
	node.add_theme_font_size_override("font_size", size)
	add(parent, node, id)
	return node

static func button(parent: Node, text: String, id: String) -> Button:
	var node := Button.new()
	node.text = text
	node.custom_minimum_size.y = 34
	add(parent, node, id)
	return node

static func option(parent: Node, id: String) -> OptionButton:
	var node := OptionButton.new()
	node.custom_minimum_size.y = 34
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.clip_text = true
	add(parent, node, id)
	return node

static func edit(parent: Node, hint: String, id: String) -> LineEdit:
	var node := LineEdit.new()
	node.placeholder_text = hint
	node.custom_minimum_size.x = 150
	node.custom_minimum_size.y = 34
	add(parent, node, id)
	return node

static func check(parent: Node, text: String, id: String) -> CheckBox:
	var node := CheckBox.new()
	node.text = text
	add(parent, node, id)
	return node

static func column(parent: Node, id: String = "") -> VBoxContainer:
	var node := VBoxContainer.new()
	node.add_theme_constant_override("separation", 9)
	add(parent, node, id)
	return node

static func row(parent: Node, id: String = "") -> HBoxContainer:
	var node := HBoxContainer.new()
	node.add_theme_constant_override("separation", 8)
	add(parent, node, id)
	return node

static func scroll_column(parent: Node, width: float, id: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	add(parent, panel)
	var margin := MarginContainer.new()
	for edge: String in ["left", "top", "right", "bottom"]: margin.add_theme_constant_override("margin_" + edge, 14)
	add(panel, margin)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.resized.connect(func() -> void: keep_focus_visible.call_deferred(weakref(scroll)))
	scroll.get_v_scroll_bar().changed.connect(func() -> void: keep_focus_visible.call_deferred(weakref(scroll)))
	add(margin, scroll)
	var box := column(scroll, id)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return box

static func build(root: Control) -> void:
	bind_controller_navigation()
	var theme := Theme.new()
	theme.default_font_size = 15
	for type: String in ["Button", "OptionButton", "LineEdit", "TabContainer", "ItemList", "PanelContainer"]:
		for state: String in ["normal", "panel", "hover", "pressed", "focus", "disabled"]:
			var style := StyleBoxFlat.new()
			style.bg_color = Color("263138") if state != "hover" else Color("3b474c")
			style.border_color = Color("bfab80") if state in ["focus", "pressed"] else Color("435055")
			style.set_border_width_all(2 if state == "focus" else 1)
			style.set_corner_radius_all(3)
			style.content_margin_left = 9
			style.content_margin_right = 9
			style.content_margin_top = 6
			style.content_margin_bottom = 6
			theme.set_stylebox(state, type, style)
	theme.set_color("font_color", "Label", Color("d4dedf"))
	theme.set_color("font_color", "Button", Color("e4e0d4"))
	root.theme = theme
	var background := ColorRect.new()
	background.color = Color("11191e")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add(root, background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge: String in ["left", "top", "right", "bottom"]: margin.add_theme_constant_override("margin_" + edge, 16)
	add(root, margin)
	var main := column(margin)
	var header := row(main)
	var title := label(header, "STARGATE COMMAND", "", 27)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button(header, "SOLO", "SoloButton")
	button(header, "HOST", "HostButton")
	button(header, "JOIN", "JoinButton")
	button(header, "CONTROLS", "KeybindingsButton")
	button(header, "CREDITS", "AssetCreditsButton")
	var connection := row(main, "ConnectionRow")
	label(connection, "CALLSIGN")
	edit(connection, "Your callsign", "PlayerNameEdit").text = "SGC Operative"
	label(connection, "ADDRESS")
	edit(connection, "127.0.0.1", "IpAddressEdit").text = "127.0.0.1"
	button(connection, "DISCONNECT", "DisconnectButton")
	label(main, "DEPLOYMENT  /  PERSONNEL • EQUIPMENT • MISSION", "StatusLabel", 13)
	var columns := row(main)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := scroll_column(columns, 225, "TeamColumn")
	label(left, "01  /  DETACHMENT", "", 13)
	edit(left, "Search SG teams…", "TeamSearch")
	option(left, "TeamOption")
	option(left, "VariantOption")
	label(left, "", "TeamPurpose", 18)
	label(left, "", "TeamBasis", 12)
	button(left, "RESTORE DEFAULTS", "RestoreTeamButton")
	label(left, "SAVED SQUADS", "", 13)
	option(left, "SavedOption")
	edit(left, "Profile name", "ProfileName")
	button(left, "SAVE AS", "SaveProfileButton")
	var saved_row := row(left)
	button(saved_row, "DUPLICATE", "DuplicateProfileButton")
	button(saved_row, "DELETE", "DeleteProfileButton")
	label(left, "Radio, GDO and basic field kit are standard issue. Four active operatives; qualifications follow each member.", "", 12)
	var middle := column(columns)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.custom_minimum_size.x = 260
	label(middle, "02  /  SQUAD INSPECTION", "", 13)
	var preview := load("res://scripts/ui/DeploymentPreview.gd").new() as SubViewportContainer
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add(middle, preview, "DeploymentPreview")
	var view_row := row(middle)
	button(view_row, "↶", "RotateLeft")
	button(view_row, "ALL FOUR", "ViewAllButton")
	button(view_row, "↷", "RotateRight")
	check(view_row, "Sidearm", "PreviewSidearm")
	option(middle, "InspectKitOption")
	label(middle, "Drag / LB–RB: orbit • D-pad: navigate • A: select", "", 12)
	var right := scroll_column(columns, 335, "DetailColumn")
	var tabs := TabContainer.new()
	tabs.use_hidden_tabs_for_min_size = false
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add(right, tabs, "DetailTabs")
	var personnel := column(tabs)
	personnel.name = "Personnel"
	label(personnel, "SELECTED OPERATIVE", "", 13)
	option(personnel, "ClassOptionButton")
	label(personnel, "", "ClassDescLabel")
	button(personnel, "PLAY THIS OPERATIVE / CLAIM", "ClaimSlotButton")
	var loadout := column(tabs)
	loadout.name = "Loadout"
	for entry: Array in [["Primary", "PrimaryOption"], ["Sidearm", "SecondaryOption"], ["Gadget 1", "GadgetOneOption"], ["Gadget 2", "GadgetTwoOption"]]:
		label(loadout, str(entry[0]), "", 13)
		option(loadout, str(entry[1]))
	label(loadout, "", "EquipmentPolicy", 12)
	var mission := column(tabs)
	mission.name = "Mission"
	label(mission, "DESTINATION & ORDERS", "", 13)
	option(mission, "MissionOptionButton")
	var campaigns := column(mission, "CampaignHBox")
	option(campaigns, "CampaignOptionButton")
	label(mission, "", "MissionDescriptionLabel")
	label(mission, "Recommended: command, technical expertise, security and field aid. Adapt your detachment to the briefing.", "", 12)
	var diff := column(mission)
	label(diff, "Difficulty", "", 13)
	option(diff, "DifficultyOptionButton")
	label(mission, "", "DifficultyDescriptionLabel", 12)
	var variation := column(mission, "VariationSection")
	edit(variation, "Run seed (optional)", "RunSeedEdit")
	var seeds := row(variation)
	button(seeds, "ROLL SEED", "RollSeedButton")
	button(seeds, "CLEAR", "ClearSeedButton")
	for entry: Array in [["Shielded vanguard", "ModShieldedVanguardCheck"], ["Rapid response", "ModRapidResponseCheck"], ["Heightened watch", "ModHeightenedWatchCheck"], ["Tight extraction", "ModTightExtractionCheck"], ["Iron discipline", "ModIronDisciplineCheck"]]: check(variation, str(entry[0]), str(entry[1]))
	check(mission, "Advanced / developer missions", "ShowDevMissionsCheck")
	button(mission, "RESET CAMPAIGN SAVE", "StartFreshCampaignButton")
	var cards := row(main, "RosterCards")
	for i in range(4):
		var card := button(cards, "", "SlotCard%d" % i)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size.y = 75
		card.clip_text = true
	var bottom := row(main)
	var roster := ItemList.new()
	roster.custom_minimum_size.y = 45
	roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add(bottom, roster, "RosterList")
	button(bottom, "READY", "ReadyButton")
	button(bottom, "DEPLOY SQUAD", "StartGameButton")

## Godot's project UI defaults here contain keys only. Add native pad navigation
## without replacing keyboard controls or the user's gameplay bindings.
static func bind_controller_navigation() -> void:
	for binding: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B], ["ui_up", JOY_BUTTON_DPAD_UP], ["ui_down", JOY_BUTTON_DPAD_DOWN], ["ui_left", JOY_BUTTON_DPAD_LEFT], ["ui_right", JOY_BUTTON_DPAD_RIGHT]]:
		var action := str(binding[0])
		var event := InputEventJoypadButton.new()
		event.device = -1
		event.button_index = int(binding[1])
		if not InputMap.has_action(action): InputMap.add_action(action)
		if not InputMap.action_has_event(action, event): InputMap.action_add_event(action, event)
	for binding: Array in [["ui_up", JOY_AXIS_LEFT_Y, -1.0], ["ui_down", JOY_AXIS_LEFT_Y, 1.0], ["ui_left", JOY_AXIS_LEFT_X, -1.0], ["ui_right", JOY_AXIS_LEFT_X, 1.0]]:
		var action := str(binding[0])
		var event := InputEventJoypadMotion.new()
		event.device = -1
		event.axis = int(binding[1])
		event.axis_value = float(binding[2])
		if not InputMap.action_has_event(action, event): InputMap.action_add_event(action, event)


static func keep_focus_visible(reference: WeakRef) -> void:
	var scroll := reference.get_ref() as ScrollContainer
	if not is_instance_valid(scroll) or not scroll.is_inside_tree(): return
	var focused := scroll.get_viewport().gui_get_focus_owner()
	if focused != null and scroll.is_ancestor_of(focused): scroll.ensure_control_visible(focused)
