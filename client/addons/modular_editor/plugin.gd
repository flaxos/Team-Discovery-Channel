@tool
extends EditorPlugin
const Model = preload("model.gd")
const Canvas = preload("canvas.gd")
const RoomControls = preload("room_controls.gd")
const Toolbar = preload("toolbar.gd")
const MissionPanel = preload("mission_panel.gd")
var room_controls: HFlowContainer
var model := Model.new()
var panel: VBoxContainer
var tabs: TabContainer
var layout_tab: VBoxContainer
var mission_panel: MissionPanel
var canvas: Control
var results: RichTextLabel
var path: LineEdit
var dirty := false
var busy := false
var deck_picker: OptionButton
var deck_height: SpinBox
var new_deck: LineEdit
var socket_picker: OptionButton
var default_theme_picker: OptionButton


func _enter_tree() -> void:
	panel = VBoxContainer.new()
	panel.name = "ModularMap"
	tabs = TabContainer.new()
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(tabs)

	layout_tab = VBoxContainer.new()
	layout_tab.name = "Layout"
	layout_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout_tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(layout_tab)

	var toolbar := Toolbar.new()
	toolbar.shortcut_scope = panel
	layout_tab.add_child(toolbar)
	toolbar.build()
	path = toolbar.path
	deck_picker = toolbar.deck_picker
	deck_height = toolbar.deck_height
	new_deck = toolbar.new_deck
	socket_picker = toolbar.socket_picker
	default_theme_picker = toolbar.default_theme_picker
	toolbar.map_action.connect(action)
	toolbar.tool_action.connect(tool_action)
	toolbar.deck_action.connect(deck_action)
	toolbar.deck_selected.connect(select_deck)
	toolbar.default_theme_selected.connect(select_default_theme)
	toolbar.prefab_selected.connect(choose)
	canvas = Canvas.new()
	canvas.model = model
	layout_tab.add_child(canvas)
	canvas.edit_requested.connect(commit)
	canvas.selection_changed.connect(refresh)
	model.changed.connect(refresh)
	room_controls = RoomControls.new()
	room_controls.model = model
	room_controls.canvas = canvas
	layout_tab.add_child(room_controls)
	room_controls.edit_requested.connect(commit)
	results = RichTextLabel.new()
	results.custom_minimum_size.y = 85
	layout_tab.add_child(results)

	mission_panel = MissionPanel.new()
	mission_panel.name = "Mission Operation"
	tabs.add_child(mission_panel)
	mission_panel.edit_requested.connect(commit_mission)
	mission_panel.run_draft_requested.connect(_run_mission_draft_in_sgc)

	add_control_to_bottom_panel(panel, "Modular Map")
	refresh()


func commit_mission(candidate: MissionDefinition, title: String) -> void:
	if busy or candidate == null or mission_panel == null:
		return
	var before: MissionDefinition = MissionAuthoring._copy_mission(mission_panel.model.mission)
	var undo := get_undo_redo()
	undo.create_action(title, UndoRedo.MERGE_DISABLE, panel)
	undo.add_do_method(mission_panel.model, "restore", candidate)
	undo.add_undo_method(mission_panel.model, "restore", before)
	undo.commit_action()


func _run_mission_draft_in_sgc(draft_path: String) -> void:
	if busy or draft_path.strip_edges().is_empty():
		return
	get_editor_interface().get_resource_filesystem().scan()
	var args := PackedStringArray([
		"--windowed", "--resolution", "1280x720",
		"--path", ProjectSettings.globalize_path("res://"),
		"--", "--mission-draft", draft_path, "--listen", "--auto-start"
	])
	OS.create_process(OS.get_executable_path(), args)


func _exit_tree() -> void:
	get_undo_redo().clear_history(get_undo_redo().get_object_history_id(panel))
	remove_control_from_bottom_panel(panel)
	panel.queue_free()


func select_deck(index: int) -> void:
	model.active_deck = StringName(deck_picker.get_item_text(index))
	canvas.drag = false
	canvas.first_socket.clear()
	canvas.selected_connection = -1
	refresh()
	canvas.grab_focus.call_deferred()


func deck_action(title: String) -> void:
	if busy:
		return
	if title == "Add deck":
		var id := new_deck.text.strip_edges()
		if id.is_empty() or model.layout.decks.has(id):
			model.errors = PackedStringArray(["Enter a unique, non-empty deck ID."])
			refresh()
			return
		commit(model.deck_changed(id, deck_height.value), title)
	elif title == "Set elevation":
		commit(model.deck_changed(str(model.active_deck), deck_height.value), title)
	elif title == "Move room to deck":
		commit(model.redecked(canvas.selected, model.active_deck), title)
	elif title == "Bind socket" and socket_picker.selected >= 0:
		commit(
			model.socket_bound(
				canvas.selected,
				StringName(socket_picker.get_item_text(socket_picker.selected)),
				model.active_deck
			),
			title
		)


func choose(name: String) -> void:
	canvas.palette = (
		load("res://resources/level_modules/" + name + ".tres") as LevelModuleDefinition
	)
	canvas.placing = true
	canvas.connecting = false
	canvas.grab_focus()
	canvas.queue_redraw()


func tool_action(title: String) -> void:
	if busy:
		return
	canvas.grab_focus()
	if title == "Select / Move":
		canvas.placing = false
		canvas.connecting = false
	elif title in ["Open passage", "Standard door", "Security door"]:
		if (
			canvas.selected_connection < 0
			or canvas.selected_connection >= model.layout.connections.size()
		):
			model.errors = PackedStringArray(
				["Click a linked doorway marker to select its connection first."]
			)
			refresh()
			return
		var candidate := Model.copy(model.layout)
		candidate.connections[canvas.selected_connection].state = (
			"open"
			if title == "Open passage"
			else "security_door" if title == "Security door" else "door"
		)
		candidate.connections[canvas.selected_connection].initially_locked = false
		commit(candidate, title)
	elif title == "Connect touching rooms":
		var candidate := Model.copy(model.layout)
		var errors := LevelAssembler.connect_touching(candidate)
		if not errors.is_empty():
			model.errors = errors
			refresh()
			return
		var changed := candidate.connections.size() != model.layout.connections.size()
		for i in range(mini(candidate.connections.size(), model.layout.connections.size())):
			if candidate.connections[i].state != model.layout.connections[i].state:
				changed = true
		if not changed:
			model.errors = PackedStringArray(
				[
					"No unlinked matching doorways touch. Rotate/move rooms until their amber doorway markers meet and face each other."
				]
			)
			refresh()
			return
		commit(candidate, title)
	elif title == "Connect sockets":
		canvas.placing = false
		canvas.connecting = true
		canvas.first_socket.clear()
	elif title == "Rotate (R)":
		canvas.rotate_selected()
	elif title == "Remove room + links":
		commit(model.removed(canvas.selected), title)
	elif title == "Disconnect selected":
		var candidate := Model.copy(model.layout)
		for i in range(candidate.connections.size() - 1, -1, -1):
			var edge := candidate.connections[i]
			if edge.from_instance == canvas.selected or edge.to_instance == canvas.selected:
				candidate.connections.remove_at(i)
		commit(candidate, title)
	else:
		if model.layout.instance(canvas.selected) == null:
			return
		var candidate := Model.copy(model.layout)
		if title == "Entry":
			candidate.entry_instance = canvas.selected
		else:
			candidate.destination_instance = canvas.selected
		commit(candidate, title)
	refresh()


func commit(candidate: LevelLayout, title: String) -> void:
	if busy:
		return
	if not model.accepted(candidate):
		refresh()
		return
	var before := Model.copy(model.layout)
	var undo := get_undo_redo()
	undo.create_action(title, UndoRedo.MERGE_DISABLE, panel)
	undo.add_do_method(self, "restore", candidate)
	undo.add_undo_method(self, "restore", before)
	undo.commit_action()


func restore(value: LevelLayout) -> void:
	dirty = true
	var key := ""
	if (
		canvas.selected_connection >= 0
		and canvas.selected_connection < model.layout.connections.size()
	):
		key = connection_key(model.layout.connections[canvas.selected_connection])
	canvas.selected_connection = -1
	model.restore(value)
	canvas.first_socket.clear()
	for i in range(model.layout.connections.size()):
		if connection_key(model.layout.connections[i]) == key:
			canvas.selected_connection = i
	refresh()


func connection_key(edge: LevelModuleConnection) -> String:
	return (
		"%s/%s -> %s/%s" % [edge.from_instance, edge.from_socket, edge.to_instance, edge.to_socket]
	)


func refresh() -> void:
	if results == null:
		return
	room_controls.refresh()
	deck_picker.clear()
	for id: String in model.layout.decks:
		deck_picker.add_item(id)
		if id == str(model.active_deck):
			deck_picker.select(deck_picker.item_count - 1)
	deck_height.set_value_no_signal(float(model.layout.decks.get(str(model.active_deck), 0.0)))
	if default_theme_picker != null:
		for i in range(default_theme_picker.item_count):
			if str(default_theme_picker.get_item_metadata(i)) == str(model.layout.default_theme):
				default_theme_picker.select(i)
				break
	var old_socket := (
		socket_picker.get_item_text(socket_picker.selected) if socket_picker.selected >= 0 else ""
	)
	socket_picker.clear()
	var selected := model.layout.instance(canvas.selected)
	if selected != null:
		for socket in selected.module.sockets:
			socket_picker.add_item(str(socket.id))
			if str(socket.id) == old_socket:
				socket_picker.select(socket_picker.item_count - 1)
	results.text = (
		("Unsaved changes. " if dirty else "Saved. ") + "Selected: " + str(canvas.selected) + "\n"
	)
	if (
		canvas.selected_connection >= 0
		and canvas.selected_connection < model.layout.connections.size()
	):
		var edge := model.layout.connections[canvas.selected_connection]
		results.text += (
			"Connection: %s/%s → %s/%s (%s)\n"
			% [edge.from_instance, edge.from_socket, edge.to_instance, edge.to_socket, edge.state]
		)
	results.text += (
		"\n".join(model.errors)
		if not model.errors.is_empty()
		else "Compatible corridor joins create open passages; room entrances create doors. Click a linked doorway to change its type. [E] opens/closes in 3D. · 8 m grid · WASD/arrows pan · RMB/MMB drag pan · wheel zoom · choose palette to place · select/drag to move · R rotate · connect: click source then destination socket (may snap destination)."
	)
	var notices := LevelRoomComposer.warnings(model.layout)
	if not notices.is_empty():
		results.text += "\n" + "\n".join(notices)
	results.text += "\n" + _topology_summary()
	canvas.queue_redraw()


func select_default_theme(theme_id: StringName) -> void:
	if theme_id != model.layout.default_theme:
		commit(model.default_themed(theme_id), "Set default theme")


func _topology_summary() -> String:
	var stats := LevelTopology.summary(model.layout)
	var decks := PackedStringArray()
	for k: Variant in model.layout.decks.keys():
		decks.append("%s(%.1fm)" % [str(k), float(model.layout.decks[k])])
	var theme_counts := {}
	for item in model.layout.instances:
		var chosen := LevelThemeResolver.selected(model.layout, item)
		var label := str(chosen.id) if chosen != null else "neutral"
		theme_counts[label] = int(theme_counts.get(label, 0)) + 1
	var theme_parts := PackedStringArray()
	for label: Variant in theme_counts:
		theme_parts.append("%s=%d" % [str(label), int(theme_counts[label])])
	var decks_text := ", ".join(decks) if not decks.is_empty() else "none"
	var themes_text := ", ".join(theme_parts) if not theme_parts.is_empty() else str(model.layout.default_theme)
	return (
		"Summary: %d rooms · %d links · %d loops · %d areas · %d bottlenecks · Decks: %s · Themes: %s"
		% [
			int(stats.get("rooms", 0)),
			int(stats.get("links", 0)),
			int(stats.get("loops", 0)),
			int(stats.get("separate_areas", 0)),
			(stats.get("chokepoint_rooms", []) as Array).size(),
			decks_text,
			themes_text
		]
	)


func action(title: String) -> void:
	if title == "Frame layout":
		canvas.frame_layout()
		canvas.grab_focus()
		return
	if busy:
		return
	if title in ["New", "Open"]:
		if dirty:
			model.errors = PackedStringArray(
				["Save changes before New/Open; nothing was discarded."]
			)
			refresh()
			return
		if title == "New":
			commit(LevelLayout.new(), "New layout")
			return
		if not ResourceLoader.exists(path.text):
			model.errors = PackedStringArray(["Layout not found: " + path.text])
			refresh()
			return
		var loaded := (
			ResourceLoader.load(path.text, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as LevelLayout
		)
		if loaded == null:
			model.errors = PackedStringArray(["Not a LevelLayout"])
			refresh()
			return
		if not model.accepted(loaded):
			refresh()
			return
		commit(loaded, "Open layout")
		dirty = false
		refresh()
		canvas.frame_layout.call_deferred()
		return
	if title == "Save":
		if not path.text.begins_with("res://resources/levels/") or not path.text.ends_with(".tres"):
			model.errors = PackedStringArray(["Save under res://resources/levels/ as .tres"])
			refresh()
			return
		if ResourceSaver.save(model.layout, path.text) != OK:
			model.errors = PackedStringArray(["Save failed"])
		else:
			dirty = false
			model.errors.clear()
		refresh()
		return
	var selected_only := title in ["Validate room", "Preview room 3D"]
	var build_layout := (
		model.room_layout(canvas.selected) if selected_only else Model.copy(model.layout)
	)
	if build_layout == null:
		model.errors = PackedStringArray(
			["Select a room using Select / Move, then click Validate room or Preview room 3D."]
		)
		refresh()
		return
	var errors := LevelLayoutValidator.validate(build_layout)
	if not errors.is_empty():
		model.errors = errors
		if "Disconnected instance" in str(errors):
			(
				model
				. errors
				. append(
					"Full-map build requires connected doorways. Click Connect touching rooms to link compatible doorway markers already touching. Markers must coincide and face opposite directions; use R to rotate unconnected rooms. New placements link automatically. Touching solid walls do not create doors. To inspect one room, select it and use Validate room or Preview room 3D."
				)
			)
		refresh()
		return
	busy = true
	var token := str(Time.get_ticks_usec())
	var snapshot := "user://modular_editor_" + token + ".tres"
	var logfile := "user://modular_editor_" + token + ".log"
	if ResourceSaver.save(build_layout, snapshot) != OK:
		model.errors = PackedStringArray(["Could not save build snapshot"])
		busy = false
		refresh()
		return
	var args := PackedStringArray(
		[
			"--headless",
			"--fixed-fps",
			"60",
			"--path",
			ProjectSettings.globalize_path("res://"),
			"--log-file",
			ProjectSettings.globalize_path(logfile),
			"--script",
			"res://scripts/level/build_level.gd",
			"--",
			"--layout",
			snapshot,
			"--validate"
		]
	)
	if title not in ["Validate", "Validate room"]:
		args.append_array(
			PackedStringArray(
				[
					"--build",
					"--output",
					"res://scenes/level/EditorPreview.tscn",
					"--nav-output",
					"res://resources/levels/editor_preview_navigation.res"
				]
			)
		)
	var pid := OS.create_process(OS.get_executable_path(), args)
	if pid < 0:
		model.errors = PackedStringArray(["Could not start headless builder"])
	else:
		var started := Time.get_ticks_msec()
		while OS.is_process_running(pid) and Time.get_ticks_msec() - started < 60000:
			await get_tree().create_timer(0.1).timeout
		if OS.is_process_running(pid):
			OS.kill(pid)
			model.errors = PackedStringArray(["Build timed out"])
		else:
			var log := (
				FileAccess.get_file_as_string(logfile)
				if FileAccess.file_exists(logfile)
				else "Missing builder log"
			)
			if not "PASS modular build and navigation" in log or "ERROR:" in log:
				model.errors = PackedStringArray([log])
			else:
				model.errors.clear()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(snapshot))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(logfile))
	busy = false
	refresh()
	if model.errors.is_empty():
		results.text = (
			"PASS full layout, enclosure and navigation validation. "
			+ ("Rebuilt EditorPreview.tscn" if title not in ["Validate", "Validate room"] else "")
		)
		if title in ["Preview 3D", "Preview room 3D"]:
			get_editor_interface().get_resource_filesystem().scan()
			get_editor_interface().play_custom_scene("res://addons/modular_editor/preview.tscn")
