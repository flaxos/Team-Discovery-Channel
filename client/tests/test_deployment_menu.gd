extends SceneTree
var failed := false
func _init() -> void: call_deferred("run")
func check(value: bool, message: String) -> void:
	if not value:
		failed = true
		push_error(message)
func run() -> void:
	var scene := load("res://scenes/main/Lobby.tscn") as PackedScene
	var lobby := scene.instantiate() as LobbyUI
	root.add_child(lobby)
	await process_frame
	var squad := root.get_node("SquadManager")
	var controller: Node = lobby.deployment_controller
	check(squad.active(), "Normal menu installs full roster")
	var teams := lobby.get_node("%TeamOption") as OptionButton
	check(teams.item_count == 23, "All researched team presets appear numerically")
	check((lobby.get_node("%DeploymentPreview").rigs as Array).size() == 4, "Only four preview rigs are created")
	check(lobby.find_children("*", "CollisionObject3D", true, false).is_empty(), "Menu has no gameplay pawn")
	squad.configure(SquadCatalog.default_profile("sg3"))
	controller._select(1)
	check(lobby.class_desc_label.text.contains("Heavy"), "Heavy Marine has distinct personnel card")
	var heavy_primary := lobby.get_node("%PrimaryOption") as OptionButton
	check(heavy_primary.get_selected_metadata() == "m249", "Marine preview and loadout show authored SAW")
	controller._select(0)
	var primary := lobby.get_node("%PrimaryOption") as OptionButton
	for i in range(primary.item_count):
		if primary.get_item_metadata(i) == "m249": check(primary.is_item_disabled(i), "Team leader cannot inherit heavy training from label")
	var preview: Node = lobby.get_node("%DeploymentPreview")
	squad.configure(SquadCatalog.default_profile())
	controller._select(3)
	preview.select_slot(-1)
	preview.inspect_item(0)
	check(preview.inspected_id == "staff_weapon", "All-four camera preserves selected member for equipment inspection")
	preview.inspect_item(-1)
	var node_count := preview.find_children("*", "Node", true, false).size()
	for i in range(24):
		squad.configure(SquadCatalog.default_profile("sg1" if i % 2 else "sg3"))
		await process_frame
	check(preview.rigs.size() == 4, "Team switches reuse four pooled character rigs")
	check(preview.find_children("*", "Node", true, false).size() <= node_count + 100, "Repeated switches do not accumulate actors/weapons")
	for id: String in ["c4", "claymore", "medkit", "turret", "smoke", "shield", "knife"]:
		var visual := EquipmentPreview.create(id)
		root.add_child(visual)
		check(not visual.find_children("*", "MeshInstance3D", true, false).is_empty(), "Equipment inspection contains actual mesh: " + id)
		check(visual.find_children("*", "MultiplayerSynchronizer", true, false).is_empty(), "Equipment inspection has no gameplay network objects")
		visual.free()
	check(not lobby.start_game_button.disabled and lobby.start_game_button.visible, "Deploy works directly from offline planning")
	lobby.queue_free()
	await process_frame
	if failed: quit(1)
	else:
		print("PASS integrated deployment layout, role locks and bounded preview population")
		await preload("res://tests/support/finish.gd").success(self)
