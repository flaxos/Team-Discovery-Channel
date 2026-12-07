class_name DevConsole
extends PanelContainer
## In-game developer / UAT console (`~` / `F2`): toggles God Mode, No Clip, AI Invisibility,
## refills HP/Ammo, lists POIs & room_ids in the active world, and teleports cleanly.

signal console_closed

var _local_player: PlayerController3D = null
var _status_label: Label = null
var _god_btn: Button = null
var _noclip_btn: Button = null
var _invis_btn: Button = null
var _poi_container: HFlowContainer = null
var _output_log: RichTextLabel = null
var _command_input: LineEdit = null
var _cached_pois: Array[Dictionary] = []
var _history: Array[String] = []
var _history_index: int = -1


func _init() -> void:
	name = "DevConsole"
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_build_ui()
	_refresh_toggle_states()


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -430.0
	offset_right = 430.0
	offset_top = 48.0
	offset_bottom = 520.0
	custom_minimum_size = Vector2(860.0, 472.0)

	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.06, 0.08, 0.11, 0.94)
	panel_style.border_color = Color(0.24, 0.68, 0.92, 0.9)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(6)
	panel_style.set_content_margin_all(10)
	add_theme_stylebox_override("panel", panel_style)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 8)
	add_child(root_vbox)

	# Header
	var header := HBoxContainer.new()
	root_vbox.add_child(header)

	var title := Label.new()
	title.text = "SGC DEV CONSOLE [~ / F2]"
	title.add_theme_color_override("font_color", Color(0.35, 0.88, 1.0))
	title.add_theme_font_size_override("font_size", 16)
	header.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	_status_label = Label.new()
	_status_label.text = "SOLO/HOST READY"
	_status_label.add_theme_color_override("font_color", Color(0.75, 0.85, 0.92))
	_status_label.add_theme_font_size_override("font_size", 13)
	header.add_child(_status_label)

	var close_btn := Button.new()
	close_btn.text = " X "
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(close_console)
	header.add_child(close_btn)

	# Quick Toggle Strip
	var toggles := HBoxContainer.new()
	toggles.add_theme_constant_override("separation", 6)
	root_vbox.add_child(toggles)

	_god_btn = _make_action_button("God: OFF", func() -> void: execute_command("god"))
	_noclip_btn = _make_action_button("NoClip: OFF", func() -> void: execute_command("noclip"))
	_invis_btn = _make_action_button("Invis: OFF", func() -> void: execute_command("invis"))
	var heal_btn: Button = _make_action_button("Heal", func() -> void: execute_command("heal"))
	var ammo_btn: Button = _make_action_button("Full Ammo", func() -> void: execute_command("ammo"))
	var list_btn: Button = _make_action_button("List POIs", func() -> void: execute_command("pois"))
	var refresh_btn: Button = _make_action_button("Refresh", func() -> void: refresh_pois())
	for btn: Button in [_god_btn, _noclip_btn, _invis_btn, heal_btn, ammo_btn, list_btn, refresh_btn]:
		toggles.add_child(btn)

	# POI Quick-Teleport Section
	var poi_header := Label.new()
	poi_header.text = "Quick Teleport POIs & Room IDs (click or type `tp <id>`):"
	poi_header.add_theme_color_override("font_color", Color(0.72, 0.80, 0.88))
	poi_header.add_theme_font_size_override("font_size", 12)
	root_vbox.add_child(poi_header)

	var poi_scroll := ScrollContainer.new()
	poi_scroll.custom_minimum_size = Vector2(0.0, 128.0)
	poi_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(poi_scroll)

	_poi_container = HFlowContainer.new()
	_poi_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_poi_container.add_theme_constant_override("h_separation", 6)
	_poi_container.add_theme_constant_override("v_separation", 4)
	poi_scroll.add_child(_poi_container)

	# Output Log
	_output_log = RichTextLabel.new()
	_output_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_output_log.scroll_following = true
	_output_log.selection_enabled = true
	_output_log.add_theme_font_size_override("normal_font_size", 13)
	root_vbox.add_child(_output_log)

	# Command Prompt
	var prompt_row := HBoxContainer.new()
	root_vbox.add_child(prompt_row)

	var prompt_prefix := Label.new()
	prompt_prefix.text = "> "
	prompt_prefix.add_theme_color_override("font_color", Color(0.35, 0.92, 0.55))
	prompt_row.add_child(prompt_prefix)

	_command_input = LineEdit.new()
	_command_input.placeholder_text = "Type command (help, god, noclip, invis, pois, tp stargate, tp rings, tp glider_bay, tp <x y z>)..."
	_command_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_command_input.text_submitted.connect(_on_command_submitted)
	_command_input.gui_input.connect(_on_input_gui_event)
	prompt_row.add_child(_command_input)

	_append_log("Dev Console ready. Type 'help' for commands.")


func _make_action_button(label_text: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(callback)
	return btn


func bind_player(player: PlayerController3D) -> void:
	_local_player = player
	refresh_pois()
	_refresh_toggle_states()


func open_console() -> void:
	visible = true
	refresh_pois()
	_refresh_toggle_states()
	if _command_input != null:
		_command_input.grab_focus()


func close_console() -> void:
	if not visible:
		return
	visible = false
	console_closed.emit()


func toggle_console() -> void:
	if visible:
		close_console()
	else:
		open_console()


func _has_dev_authority() -> bool:
	if multiplayer == null or not multiplayer.has_multiplayer_peer():
		return true
	return multiplayer.is_server()


func _resolve_local_player() -> PlayerController3D:
	if is_instance_valid(_local_player) and _local_player.is_inside_tree():
		return _local_player
	var players_node: Node = MissionWorld.find(self, "Players")
	if players_node == null:
		var hud: Node = get_parent()
		if hud != null:
			players_node = MissionWorld.find(hud, "Players")
	if players_node != null:
		for child: Node in players_node.get_children():
			var pc := child as PlayerController3D
			if pc != null and pc.is_local_authority:
				_local_player = pc
				return pc
	return null


func _resolve_world() -> Node:
	var player: PlayerController3D = _resolve_local_player()
	if player != null:
		var w: Node = MissionWorld.of(player)
		if w != null:
			return w
	var hud: Node = get_parent()
	if hud != null:
		var hw: Node = MissionWorld.of(hud)
		if hw != null:
			return hw
	return get_tree().current_scene if get_tree() != null else null


func refresh_pois() -> void:
	var world: Node = _resolve_world()
	_cached_pois = collect_session_pois(world)
	if _poi_container == null:
		return
	for child: Node in _poi_container.get_children():
		child.queue_free()
	for entry: Dictionary in _cached_pois:
		var poi_id: String = str(entry.get("id", ""))
		var label_text: String = str(entry.get("label", poi_id))
		var btn := Button.new()
		btn.text = label_text
		btn.focus_mode = Control.FOCUS_NONE
		btn.tooltip_text = "tp %s (%s)" % [poi_id, str(entry.get("position", Vector3.ZERO))]
		btn.add_theme_font_size_override("font_size", 11)
		btn.pressed.connect(func() -> void: execute_command("tp " + poi_id))
		_poi_container.add_child(btn)


func _refresh_toggle_states() -> void:
	var p: PlayerController3D = _resolve_local_player()
	var god_on: bool = p != null and p.dev_god_mode
	var noclip_on: bool = p != null and p.dev_noclip
	var invis_on: bool = p != null and p.dev_invisible_to_ai
	if _god_btn != null:
		_god_btn.text = "God: ON" if god_on else "God: OFF"
		_god_btn.modulate = Color(0.45, 1.0, 0.55) if god_on else Color.WHITE
	if _noclip_btn != null:
		_noclip_btn.text = "NoClip: ON" if noclip_on else "NoClip: OFF"
		_noclip_btn.modulate = Color(0.45, 1.0, 0.55) if noclip_on else Color.WHITE
	if _invis_btn != null:
		_invis_btn.text = "Invis: ON" if invis_on else "Invis: OFF"
		_invis_btn.modulate = Color(0.45, 1.0, 0.55) if invis_on else Color.WHITE
	if _status_label != null:
		var flags: Array[String] = []
		if god_on:
			flags.append("GOD")
		if noclip_on:
			flags.append("NOCLIP")
		if invis_on:
			flags.append("INVIS")
		_status_label.text = ", ".join(flags) if not flags.is_empty() else ("HOST/SOLO" if _has_dev_authority() else "CLIENT (VIEW ONLY)")


func _append_log(line: String) -> void:
	if _output_log != null:
		_output_log.append_text(line + "\n")


func _on_command_submitted(raw: String) -> void:
	var trimmed: String = raw.strip_edges()
	if _command_input != null:
		_command_input.clear()
	if trimmed.is_empty():
		return
	if _history.is_empty() or _history[_history.size() - 1] != trimmed:
		_history.append(trimmed)
	_history_index = _history.size()
	_append_log("> " + trimmed)
	execute_command(trimmed)


func _on_input_gui_event(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed:
		return
	if key.keycode == KEY_UP:
		if not _history.is_empty():
			_history_index = maxi(0, _history_index - 1)
			_command_input.text = _history[_history_index]
			_command_input.caret_column = _command_input.text.length()
		_command_input.accept_event()
	elif key.keycode == KEY_DOWN:
		if not _history.is_empty():
			_history_index = mini(_history.size(), _history_index + 1)
			_command_input.text = _history[_history_index] if _history_index < _history.size() else ""
			_command_input.caret_column = _command_input.text.length()
		_command_input.accept_event()
	elif key.keycode == KEY_TAB:
		_autocomplete_input()
		_command_input.accept_event()


func _autocomplete_input() -> void:
	if _command_input == null:
		return
	var text: String = _command_input.text.strip_edges()
	var parts: PackedStringArray = text.split(" ", false)
	if parts.size() == 2 and parts[0].to_lower() == "tp":
		var needle: String = parts[1].to_lower()
		for entry: Dictionary in _cached_pois:
			var poi_id: String = str(entry.get("id", ""))
			if poi_id.to_lower().begins_with(needle):
				_command_input.text = "tp " + poi_id
				_command_input.caret_column = _command_input.text.length()
				return


func execute_command(raw_command: String) -> String:
	var clean: String = raw_command.strip_edges()
	if clean.is_empty():
		return ""
	var tokens: PackedStringArray = clean.split(" ", false)
	var cmd: String = tokens[0].to_lower()

	if cmd == "clear":
		if _output_log != null:
			_output_log.clear()
		return "Cleared."
	if cmd == "help":
		var msg := (
			"Commands: help | god [on|off] | noclip [on|off] | invis [on|off] | "
			+ "heal | ammo | pois [filter] | rooms [filter] | tp <poi_or_room_id> | tp <x> <y> <z> | clear"
		)
		_append_log(msg)
		return msg

	if not _has_dev_authority():
		var denied := "Dev console commands require host or solo authority."
		_append_log(denied)
		return denied

	var player: PlayerController3D = _resolve_local_player()
	if player == null:
		var missing := "No local player found."
		_append_log(missing)
		return missing

	match cmd:
		"god":
			var next_god: bool = _parse_bool_arg(tokens, 1, not player.dev_god_mode)
			player.set_dev_god_mode(next_god)
			_refresh_toggle_states()
			var out: String = "God mode: %s" % ("ON" if player.dev_god_mode else "OFF")
			_append_log(out)
			return out
		"noclip":
			var next_nc: bool = _parse_bool_arg(tokens, 1, not player.dev_noclip)
			player.set_dev_noclip(next_nc)
			_refresh_toggle_states()
			var out: String = "NoClip: %s" % ("ON" if player.dev_noclip else "OFF")
			_append_log(out)
			return out
		"invis", "notarget":
			var next_inv: bool = _parse_bool_arg(tokens, 1, not player.dev_invisible_to_ai)
			player.set_dev_invisible_to_ai(next_inv)
			_refresh_toggle_states()
			var out: String = "Invis to AI: %s" % ("ON" if player.dev_invisible_to_ai else "OFF")
			_append_log(out)
			return out
		"heal":
			if player.health_component != null:
				player.health_component.dev_restore_full_health()
			var out: String = "Player healed to full HP."
			_append_log(out)
			return out
		"ammo":
			if player.current_weapon != null:
				player.current_weapon.current_ammo = player.current_weapon.mag_capacity
				player.current_weapon.reserve_ammo = player.current_weapon.reserve_capacity
				player.current_weapon.is_overheated = false
				player.current_weapon.current_heat = 0.0
				player.current_weapon.ammo_changed.emit(player.current_weapon.current_ammo, player.current_weapon.reserve_ammo)
				player.weapon_ammo_changed.emit(player.current_weapon.current_ammo, player.current_weapon.reserve_ammo)
			var out: String = "Ammo & weapon heat restored."
			_append_log(out)
			return out
		"pois", "rooms", "list":
			refresh_pois()
			var filt: String = tokens[1].to_lower() if tokens.size() > 1 else ""
			var lines: PackedStringArray = PackedStringArray()
			for entry: Dictionary in _cached_pois:
				var pid: String = str(entry.get("id", ""))
				if not filt.is_empty() and not (filt in pid.to_lower() or filt in str(entry.get("label", "")).to_lower()):
					continue
				lines.append("%s [%s]" % [pid, str(entry.get("category", "poi"))])
			var out: String = "POIs (%d): %s" % [lines.size(), ", ".join(lines)] if not lines.is_empty() else "No matching POIs."
			_append_log(out)
			return out
		"tp", "teleport":
			if tokens.size() == 4 and tokens[1].is_valid_float() and tokens[2].is_valid_float() and tokens[3].is_valid_float():
				var dest := Vector3(tokens[1].to_float(), tokens[2].to_float(), tokens[3].to_float())
				_teleport_player(player, dest)
				var out: String = "Teleported to %s" % str(dest)
				_append_log(out)
				return out
			if tokens.size() >= 2:
				refresh_pois()
				var target_key: String = " ".join(tokens.slice(1)).strip_edges().to_lower()
				var matched: Dictionary = _find_poi(target_key)
				if not matched.is_empty():
					var dest: Vector3 = matched.get("position", Vector3.ZERO) as Vector3
					var matched_world: Node = matched.get("world") as Node
					var current_world: Node = MissionWorld.of(player)
					var out: String = "Teleported to '%s' at %s" % [str(matched.get("id", "")), str(dest)]
					if matched_world != null and matched_world != current_world:
						var sess: MissionSession = null
						if current_world != null:
							sess = current_world.get(&"session") as MissionSession
						if sess == null:
							sess = matched_world.get(&"session") as MissionSession
						if sess != null:
							if visible:
								close_console()
							sess.dev_teleport_player(player, matched_world, dest)
							var dest_hud: Node = matched_world.get(&"hud") as Node
							if dest_hud != null and dest_hud.get("dev_console") != null:
								var dest_console: Node = dest_hud.get("dev_console") as Node
								if dest_console != null and dest_console.has_method(&"refresh_pois"):
									dest_console.call(&"refresh_pois")
									dest_console.call(&"_refresh_toggle_states")
									dest_console.call(&"_append_log", out)
							else:
								_append_log(out)
							return out
					_teleport_player(player, dest)
					_append_log(out)
					return out
				var miss: String = "Unknown POI or room_id: '%s' (run `pois` to list)." % target_key
				_append_log(miss)
				return miss
			var usage: String = "Usage: tp <poi_or_room_id> OR tp <x> <y> <z>"
			_append_log(usage)
			return usage
		_:
			var unknown: String = "Unknown command '%s'. Type 'help'." % cmd
			_append_log(unknown)
			return unknown


func _parse_bool_arg(tokens: PackedStringArray, idx: int, fallback: bool) -> bool:
	if tokens.size() <= idx:
		return fallback
	var v: String = tokens[idx].to_lower()
	if v in ["1", "true", "on", "yes", "enable"]:
		return true
	if v in ["0", "false", "off", "no", "disable"]:
		return false
	return fallback


func _find_poi(query: String) -> Dictionary:
	for entry: Dictionary in _cached_pois:
		if str(entry.get("id", "")).to_lower() == query:
			return entry
	for entry: Dictionary in _cached_pois:
		if str(entry.get("id", "")).to_lower().begins_with(query):
			return entry
	for entry: Dictionary in _cached_pois:
		var eid: String = str(entry.get("id", "")).to_lower()
		var elabel: String = str(entry.get("label", "")).to_lower()
		if query in eid or query in elabel:
			return entry
	return {}


func _teleport_player(player: PlayerController3D, dest: Vector3) -> void:
	if player.mounted_turret != null and is_instance_valid(player.mounted_turret):
		player.mounted_turret.dismount()
		player.mounted_turret = null
	player.global_position = dest
	player.velocity = Vector3.ZERO
	player._reset_camera_follow()


static func collect_pois(world: Node) -> Array[Dictionary]:
	var pois: Array[Dictionary] = []
	var seen := {}
	if world == null or not is_instance_valid(world) or not world.is_inside_tree():
		return pois

	var add_poi := func(pid: String, label_text: String, category: String, pos: Vector3) -> void:
		var clean_id: String = pid.strip_edges()
		if clean_id.is_empty() or seen.has(clean_id):
			return
		seen[clean_id] = true
		pois.append({
			"id": clean_id,
			"label": label_text,
			"category": category,
			"position": pos,
			"world": world,
		})

	# 1. Stargate(s)
	var gates: Array[Node] = world.find_children("*", "StargateRing", true, false)
	for i: int in range(gates.size()):
		var gate := gates[i] as StargateRing
		if gate == null or not gate.is_inside_tree():
			continue
		var gate_pos: Vector3 = gate.horizon_exit_position(1, gate.global_position.y - 1.2)
		var fwd: Vector3 = gate.global_basis.z
		fwd.y = 0.0
		if fwd.length_squared() > 0.001:
			fwd = fwd.normalized()
		else:
			fwd = Vector3.BACK
		gate_pos = gate.global_position + fwd * 3.2
		gate_pos.y = maxf(0.1, gate.global_position.y - 2.6)
		var gid: String = "stargate" if i == 0 else "stargate_%d" % (i + 1)
		add_poi.call(gid, "Stargate" if i == 0 else "Stargate #%d" % (i + 1), "landmark", gate_pos)

	# 2. DHD / SGC Dialing Console
	var dialers: Array[Node] = world.find_children("*", "DHDDialer", true, false)
	for i: int in range(dialers.size()):
		var dialer := dialers[i] as DHDDialer
		if dialer == null or not dialer.is_inside_tree():
			continue
		var dpos: Vector3 = dialer.global_position + dialer.global_basis.z.normalized() * 1.4
		dpos.y = dialer.global_position.y
		var did: String = "dhd" if i == 0 else "dhd_%d" % (i + 1)
		add_poi.call(did, "DHD/Dialer" if i == 0 else "DHD #%d" % (i + 1), "landmark", dpos)

	# 3. Transport Rings
	var rings_list: Array[Node] = world.find_children("*", "TransportRings", true, false)
	for i: int in range(rings_list.size()):
		var rings := rings_list[i] as TransportRings
		if rings == null or not rings.is_inside_tree():
			continue
		var rid: String = "rings" if i == 0 else "rings_%d" % (i + 1)
		var rlabel: String = "Rings #%d" % (i + 1)
		var anc: Node = rings.get_parent()
		while anc != null and anc != world:
			if anc is LevelModule and (anc as LevelModule).instance_id != &"":
				var mod_id: String = str((anc as LevelModule).instance_id)
				rid = "rings" if i == 0 else "rings_" + mod_id
				rlabel = "Rings (%s)" % mod_id
				break
			anc = anc.get_parent()
		add_poi.call(rid, rlabel, "rings", rings.global_position + Vector3(0.0, 0.15, 0.0))

	# 4. Death Gliders
	var gliders: Array[Node] = world.find_children("*", "DeathGliderProp", true, false)
	for i: int in range(gliders.size()):
		var glider := gliders[i] as DeathGliderProp
		if glider == null or not glider.is_inside_tree():
			continue
		var gpos: Vector3 = glider.global_position + glider.global_basis.z.normalized() * 5.2 + Vector3(0.0, 0.15, 0.0)
		var glid: String = "glider" if i == 0 else "glider_%d" % (i + 1)
		add_poi.call(glid, "Death Glider" if i == 0 else "Death Glider #%d" % (i + 1), "vehicle", gpos)

	# 5. OutdoorBoundary Entry / Exit / Arrival & Exterior Doorways
	var outdoor := world.get_node_or_null("Exterior") as OutdoorBoundary
	if outdoor == null:
		var ob_nodes: Array[Node] = world.find_children("*", "OutdoorBoundary", true, false)
		if not ob_nodes.is_empty():
			outdoor = ob_nodes[0] as OutdoorBoundary
	if outdoor != null and outdoor.is_inside_tree():
		var arrival: Node3D = outdoor.marker_node(outdoor.arrival_marker)
		if arrival != null and arrival.is_inside_tree():
			add_poi.call("arrival", "Gate Arrival", "entry_exit", arrival.global_position + Vector3(0.0, 0.15, 0.0))
		for dw: Dictionary in outdoor.configured_doorways():
			var inst_id: StringName = dw.get("instance", &"") as StringName
			var sock_id: StringName = dw.get("socket", &"") as StringName
			var door := outdoor.exterior_door(inst_id, sock_id)
			if door != null and door.is_inside_tree():
				add_poi.call(
					"door_%s_%s" % [str(inst_id), str(sock_id)],
					"Door: %s/%s" % [str(inst_id), str(sock_id)],
					"entry_exit",
					door.global_position + door.global_basis.z.normalized() * 1.6
				)

	# 6. LevelAssembly Entry / Exit + Every room_id
	var level := world.get_node_or_null("Level") as LevelAssembly
	if level == null:
		var lv_nodes: Array[Node] = world.find_children("*", "LevelAssembly", true, false)
		if not lv_nodes.is_empty():
			level = lv_nodes[0] as LevelAssembly
	if level != null and level.layout != null:
		if level.layout.entry_instance != &"":
			var ep: Vector3 = _resolve_module_poi(level, level.layout.entry_instance)
			if ep.is_finite():
				add_poi.call("entry", "Entry (%s)" % str(level.layout.entry_instance), "entry_exit", ep)
		if level.layout.destination_instance != &"":
			var dp: Vector3 = _resolve_module_poi(level, level.layout.destination_instance)
			if dp.is_finite():
				add_poi.call("exit", "Exit (%s)" % str(level.layout.destination_instance), "entry_exit", dp)
		for item: LevelModuleInstance in level.layout.instances:
			if item == null or item.id == &"":
				continue
			var rpos: Vector3 = _resolve_module_poi(level, item.id)
			if rpos.is_finite():
				add_poi.call(str(item.id), str(item.id), "room", rpos)

	# 7. SGCMap Regions
	var sgc_map := world.get_node_or_null("SGCMap") as SGCMap
	if sgc_map != null and sgc_map.definition != null:
		for reg: SGCRegion in sgc_map.definition.regions:
			if reg == null or reg.id == &"":
				continue
			var sid: String = str(reg.id).to_lower()
			add_poi.call(sid, str(reg.id), "room", reg.anchor + Vector3(0.0, 0.15, 0.0))

	# 8. Spawns fallback
	var spawns := world.get_node_or_null("Spawns") as Node3D
	if spawns != null and spawns.is_inside_tree():
		for child: Node in spawns.get_children():
			var sp := child as Node3D
			if sp != null and sp.is_inside_tree():
				add_poi.call("spawn_" + str(sp.name).to_lower(), "Spawn: " + str(sp.name), "entry_exit", sp.global_position)

	return pois


## Collects POIs across the active world and any sibling worlds registered on MissionSession.
static func collect_session_pois(active_world: Node) -> Array[Dictionary]:
	var pois: Array[Dictionary] = collect_pois(active_world)
	if active_world == null or not is_instance_valid(active_world) or not active_world.is_inside_tree():
		return pois
	var sess: MissionSession = active_world.get(&"session") as MissionSession
	if sess == null or sess.worlds.size() < 2:
		return pois

	var seen: Dictionary = {}
	for entry: Dictionary in pois:
		seen[str(entry.get("id", ""))] = true

	var home_world: Node = sess.home()
	for w: Node in sess.worlds:
		if w == null or not is_instance_valid(w) or not w.is_inside_tree() or w == active_world:
			continue
		var prefix: String = "sgc" if w == home_world else "site"
		var w_pois: Array[Dictionary] = collect_pois(w)
		if not w_pois.is_empty() and not seen.has(prefix):
			var shortcut_pos: Vector3 = Vector3.INF
			for candidate_id: String in ["stargate", "gate_room", "entry"]:
				for wp: Dictionary in w_pois:
					if str(wp.get("id", "")) == candidate_id:
						shortcut_pos = wp.get("position", Vector3.ZERO) as Vector3
						break
				if shortcut_pos.is_finite():
					break
			if not shortcut_pos.is_finite():
				shortcut_pos = w_pois[0].get("position", Vector3.ZERO) as Vector3
			if shortcut_pos.is_finite():
				seen[prefix] = true
				pois.append({
					"id": prefix,
					"label": "SGC Hub" if w == home_world else "Offworld Site",
					"category": "world_shortcut",
					"position": shortcut_pos,
					"world": w,
				})
		for wp: Dictionary in w_pois:
			var pid: String = str(wp.get("id", ""))
			if pid.is_empty():
				continue
			var final_id: String = pid if not seen.has(pid) else "%s_%s" % [prefix, pid]
			if seen.has(final_id):
				continue
			seen[final_id] = true
			var merged: Dictionary = wp.duplicate()
			merged["id"] = final_id
			merged["label"] = "%s (%s)" % [str(wp.get("label", pid)), prefix.to_upper()]
			merged["world"] = w
			pois.append(merged)

	return pois


static func _resolve_module_poi(level: LevelAssembly, instance_id: StringName) -> Vector3:
	if level == null or not level.is_inside_tree():
		return Vector3.INF
	var module := level.get_node_or_null(str(instance_id)) as Node3D
	if module == null or not module.is_inside_tree():
		return Vector3.INF
	for marker_name: StringName in [&"entry", &"center", &"destination"]:
		var marker := module.get_node_or_null("Markers/" + str(marker_name)) as Node3D
		if marker != null and marker.is_inside_tree():
			return marker.global_position + Vector3(0.0, 0.15, 0.0)
	var item: LevelModuleInstance = level.layout.instance(instance_id) if level.layout != null else null
	if item != null and item.module != null:
		var local_center: Vector3 = item.module.occupied.get_center()
		local_center.y = 0.15
		return module.to_global(local_center)
	return module.global_position + Vector3(0.0, 0.15, 0.0)
