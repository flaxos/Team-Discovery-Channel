extends SceneTree
var lobby: LobbyUI
var output := "../build/deployment-menu/captures"
func _init() -> void: call_deferred("run")
func wait_frames(count: int) -> void:
	for i in range(count): await process_frame
func snap(label: String) -> void:
	await wait_frames(30)
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png(output + "/" + label + ".png")
	assert(result == OK)
func run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-output="): output = argument.trim_prefix("--capture-output=")
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	lobby = (load("res://scenes/main/Lobby.tscn") as PackedScene).instantiate() as LobbyUI
	root.add_child(lobby)
	await wait_frames(20)
	var squad := root.get_node("SquadManager") as SGCSquadManager
	squad.configure(SquadCatalog.default_profile())
	lobby.get_node("%DeploymentPreview").select_slot(-1)
	await snap("sg1-720")
	(lobby.get_node("%DetailTabs") as TabContainer).current_tab = 1
	lobby.deployment_controller._select(3)
	await snap("tealc-loadout-720")
	squad.configure(SquadCatalog.default_profile("sg3"))
	lobby.deployment_controller._select(1)
	await snap("sg3-heavy-720")
	root.size = Vector2i(1920, 1080)
	DisplayServer.window_set_size(root.size)
	(lobby.get_node("%DetailTabs") as TabContainer).current_tab = 2
	lobby.get_node("%DeploymentPreview").select_slot(-1)
	await snap("mission-1080")
	root.size = Vector2i(2560, 1440)
	DisplayServer.window_set_size(root.size)
	squad.configure(SquadCatalog.default_profile("sg1", "mitchell"))
	(lobby.get_node("%DetailTabs") as TabContainer).current_tab = 0
	await snap("mitchell-1440")
	# Every allowed archetype/gun fit and seven isolated cosmetic equipment views.
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	var view: Node = lobby.get_node("%DeploymentPreview")
	var configurations: Array[Array] = []
	for setup: Array in [["sg1", 0], ["sg1", 1], ["sg1", 3], ["sg3", 1]]:
		var profile := SquadCatalog.default_profile(str(setup[0]))
		var member_id := str(profile.slots[int(setup[1])].member_id)
		for equipment: EquipmentDefinition in SquadCatalog.data().equipment:
			if equipment.slot < 2 and SquadCatalog.lock_reason(member_id, equipment.id, equipment.slot).is_empty():
				configurations.append([str(setup[0]), int(setup[1]), equipment.slot == 1, equipment.id])

	(lobby.get_node("%DetailTabs") as TabContainer).current_tab = 1
	var fit_manifest: Array[String] = []
	for row: Array in configurations:
		var profile := SquadCatalog.default_profile(str(row[0]))
		if bool(row[2]): profile.slots[int(row[1])].secondary = str(row[3])
		else: profile.slots[int(row[1])].primary = str(row[3])
		squad.configure(profile)
		lobby.deployment_controller._select(int(row[1]))
		(lobby.get_node("%PreviewSidearm") as CheckBox).button_pressed = bool(row[2])
		var label := "fit-" + SquadCatalog.member(str(profile.slots[int(row[1])].member_id)).archetype + "-" + str(row[3])
		fit_manifest.append(label)
		await snap(label)
	FileAccess.open(output + "/fit-manifest.json", FileAccess.WRITE).store_string(JSON.stringify(fit_manifest, "  "))
	for id: String in ["c4", "claymore", "medkit", "turret", "smoke", "shield", "knife"]:
		var profile := SquadCatalog.default_profile("sg3" if id == "turret" else "sg1")
		var index := 1 if id == "medkit" or id == "turret" else (3 if id == "knife" else 0)
		profile.slots[index].gadgets = [id, "smoke" if id != "smoke" else "shield"]
		squad.configure(profile)
		lobby.deployment_controller._select(index)
		var inspector := lobby.get_node("%InspectKitOption") as OptionButton
		inspector.select(3)
		inspector.item_selected.emit(3)
		await snap("equipment-" + id)
	(lobby.get_node("%InspectKitOption") as OptionButton).select(0)
	view.inspect_item(-1)
	squad.configure(SquadCatalog.default_profile())
	view.select_slot(-1)
	await wait_frames(90)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await wait_frames(30)
	var times: Array[float] = []
	var previous := Time.get_ticks_usec()
	for i in range(180):
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append(float(now - previous) / 1000.0)
		previous = now
	times.sort()
	var measurements := {"window": "1280x720", "renderer": "Forward+", "samples": times.size(), "vsync": "disabled during measurement", "frame_p50_ms": times[90], "frame_p95_ms": times[171], "static_memory_bytes": Performance.get_monitor(Performance.MEMORY_STATIC), "video_memory_bytes": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED), "preview_rigs": view.rigs.size()}
	FileAccess.open(output + "/performance.json", FileAccess.WRITE).store_string(JSON.stringify(measurements, "  "))
	# D-pad / face-button navigation uses the native Godot focus and popup controls.
	var picker := lobby.get_node("%TeamOption") as OptionButton
	picker.grab_focus()
	var joy := InputEventJoypadButton.new()
	joy.button_index = JOY_BUTTON_A
	joy.pressed = true
	Input.parse_input_event(joy)
	await wait_frames(2)
	joy = joy.duplicate() as InputEventJoypadButton
	joy.pressed = false
	Input.parse_input_event(joy)
	await wait_frames(3)
	assert(picker.get_popup().visible, "Controller A opens team picker")
	await snap("controller-team-picker-720")
	picker.get_popup().hide()
	var duplicate := lobby.get_node("%DuplicateProfileButton") as Button
	duplicate.grab_focus()
	await wait_frames(3)
	var left_scroll := lobby.get_node("%TeamColumn").get_parent() as ScrollContainer
	assert(left_scroll.get_global_rect().intersects(duplicate.get_global_rect()), "Controller focus reveals saved-squad controls")
	var count: int = lobby.deployment_controller.store.saved.size()
	for down: bool in [true, false]:
		var action := InputEventJoypadButton.new()
		action.button_index = JOY_BUTTON_A
		action.pressed = down
		Input.parse_input_event(action)
		await wait_frames(2)
	assert(lobby.deployment_controller.store.saved.size() == count + 1, "Controller creates named duplicate through actual button")
	await snap("saved-profile-controller-720")
	(lobby.get_node("%DetailTabs") as TabContainer).current_tab = 2
	lobby.select_mission_by_id(SGCNetworkManager.MISSION_TRAVEL_INFILTRATION)
	var seed := lobby.get_node("%RunSeedEdit") as LineEdit
	seed.grab_focus()
	await wait_frames(4)
	var right_scroll := lobby.get_node("%DetailColumn").get_parent() as ScrollContainer
	assert(right_scroll.get_global_rect().intersects(seed.get_global_rect()), "Keyboard/controller focus reveals mission settings")
	await snap("mission-settings-focus-720")
	lobby.queue_free()
	await wait_frames(3)
	print("PASS deployment menu GPU captures")
	quit()
