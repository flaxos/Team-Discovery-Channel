extends SceneTree
## Headless deterministic runner for a validated MissionDefinition (.tres) draft launched
## through the real SGC hub -> Level 27 orders -> Armoury -> Control Room -> Offworld ->
## Return -> Level 27 Debrief loop. Used by `tools/level_authoring.py mission run`.

var _output_json_path: String = ""
var _seed_val: int = 101
var _mission_path: String = ""
var _net: SGCNetworkManager = null
var _main: MainGameCoordinator = null


func _init() -> void:
	call_deferred(&"run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func _respond(payload: Dictionary, code: int = 0) -> void:
	if not _output_json_path.is_empty():
		var file := FileAccess.open(_output_json_path, FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(payload, "  ") + "\n")
	print("TDC_AUTHOR_RESULT " + JSON.stringify(payload))
	OS.delay_msec(40)
	quit(code)


func _cleanup() -> void:
	if is_instance_valid(_net):
		_net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if is_instance_valid(_main):
		_main.queue_free()
	await _frames(3)
	if is_instance_valid(_net):
		_net.disconnect_game()


func _fail(errors: Array) -> void:
	await _cleanup()
	await _respond({"ok": false, "version": 1, "errors": errors}, 1)


func run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var i: int = 0
	while i < args.size():
		var a: String = args[i]
		if a == "--mission" and i + 1 < args.size():
			i += 1
			_mission_path = args[i]
		elif a == "--seed" and i + 1 < args.size() and args[i + 1].is_valid_int():
			i += 1
			_seed_val = maxi(1, args[i].to_int())
		elif a == "--output" and i + 1 < args.size():
			i += 1
			_output_json_path = args[i]
		i += 1

	if _mission_path.is_empty() or not ResourceLoader.exists(_mission_path):
		await _fail([LevelAuthoring.issue("missing_mission", "Draft mission does not exist: " + _mission_path)])
		return
	var mission: MissionDefinition = ResourceLoader.load(
		_mission_path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP
	) as MissionDefinition
	if mission == null:
		await _fail([LevelAuthoring.issue("invalid_mission_resource", "Input must be a MissionDefinition .tres resource")])
		return

	var val: Dictionary = await MissionAuthoring.validate_runtime(mission, root)
	if not bool(val.get("ok", false)):
		await _fail(val.get("errors", []) as Array)
		return

	_net = root.get_node_or_null("NetworkManager") as SGCNetworkManager
	if _net == null:
		await _fail([LevelAuthoring.issue("missing_network_manager", "NetworkManager autoload missing")])
		return
	var cm: Node = root.get_node_or_null("CampaignManager")
	if cm != null and cm.has_method(&"deactivate_without_deleting_save"):
		cm.call(&"deactivate_without_deleting_save")
	_net.disconnect_game(true)
	_net.run_seed = _seed_val
	if not _net.set_draft_mission(_mission_path):
		await _fail([LevelAuthoring.issue("invalid_draft_launch", "NetworkManager refused draft mission: " + _mission_path)])
		return

	_main = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(_main)
	await _frames(3)
	if _net.host_game(0) != OK:
		await _fail([LevelAuthoring.issue("host_failed", "Could not start local SGC host")])
		return
	_net.request_start_game()

	var home: GateRoom = null
	for _f: int in range(900):
		var cur: GateRoom = _main.current_gate_room as GateRoom
		if cur != null and _main.current_site != null:
			home = cur
			break
		await _frames(1)
	if home == null:
		await _fail([LevelAuthoring.issue("launch_timeout", "SGC and site worlds did not finish loading")])
		return

	var site: ModularMission = _main.current_site as ModularMission
	var session: MissionSession = _main.session
	if site == null or session == null:
		await _fail([LevelAuthoring.issue("missing_session", "MissionSession or ModularMission missing")])
		return
	if not site.is_started:
		await site.started
	if not site.setup_errors.is_empty():
		await _fail(LevelAuthoring.messages(site.setup_errors, site.definition.layout))
		return
	await _frames(6)

	var terminal: SGCBriefingTerminal = home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	var sgc_dialer: SGCDialingConsole = home.find_child("SGCDialingConsole", true, false) as SGCDialingConsole
	var op1_home: PlayerController3D = home.players_container.get_node_or_null("1") as PlayerController3D
	if terminal == null or sgc_dialer == null or op1_home == null:
		await _fail([LevelAuthoring.issue("missing_sgc_nodes", "SGC briefing terminal, dialing console, or operative missing")])
		return

	# Step 1: Authorize orders at Level 27 Briefing Terminal.
	op1_home.global_position = Vector3(0.0, 5.55, 23.2)
	terminal.interact(op1_home)
	await _frames(2)
	if home.hud != null:
		home.hud.close_expedition_briefing()
	if not terminal.authorize_orders(op1_home):
		await _fail([LevelAuthoring.issue("orders_auth_failed", "Commander could not authorize SGC orders")])
		return
	await _frames(2)

	# Step 2: Check Level 28 Armoury crate readiness, then dial SGC Stargate.
	var crate: ArmoryResupplyStation = home.get_node_or_null("Level28Complex/ArmorySector/AmmoCrate1") as ArmoryResupplyStation
	if crate != null:
		op1_home.global_position = crate.global_position + Vector3(1.5, 0.0, 0.0)
		crate.interact(op1_home)
		await _frames(1)

	home.stargate_mesh.kawoosh_duration_s = 0.08
	op1_home.global_position = sgc_dialer.global_position + Vector3(0, 0, 1.0)
	sgc_dialer.start_dialing(op1_home)
	for _g: int in range(7):
		if sgc_dialer.current_chevron_index < sgc_dialer.chevron_sequence.size():
			sgc_dialer.input_glyph(sgc_dialer.chevron_sequence[sgc_dialer.current_chevron_index])
	for _w: int in range(60):
		await _frames(1)
		if home.stargate_mesh.current_state == StargateRing.GateState.ACTIVE:
			break
	if home.stargate_mesh.current_state != StargateRing.GateState.ACTIVE:
		await _fail([LevelAuthoring.issue("sgc_gate_failed", "SGC outbound wormhole failed to open")])
		return

	home.stargate_mesh._on_extraction_entered(op1_home)
	await _frames(6)
	var op1_site: PlayerController3D = site.players_container.get_node_or_null("1") as PlayerController3D
	if op1_site == null:
		await _fail([LevelAuthoring.issue("offworld_transit_failed", "Operative failed to deploy into offworld site")])
		return
	for _e: int in range(60):
		if not op1_site.is_emerging_from_wormhole:
			break
		await _frames(1)
	if op1_site.health_component != null:
		op1_site.health_component.current_health = 100000.0
	op1_site.set_physics_process(false)

	# Step 3: Complete every enabled authored objective deterministically.
	var safety_iters: int = 0
	while not site.objectives.is_complete() and safety_iters < 32:
		safety_iters += 1
		var obj: MissionObjective = site.objectives.current()
		if obj == null:
			break
		var prev_index: int = site.objectives.index
		if obj.kind == "interact":
			var attach_node: Node3D = site.level.get_node_or_null(str(obj.room))
			var target_pos: Vector3 = site.objectives.position_of(obj)
			if attach_node != null:
				op1_site.global_position = target_pos + Vector3(0, 0.05, 0)
			if not site.objectives.complete_interaction(obj):
				await _fail([LevelAuthoring.issue("objective_failed", "Could not complete interact objective: " + str(obj.id))])
				return
		elif obj.kind == "rescue_contact":
			var survivor: MissionSurvivor = site.allies_container.get_node_or_null("Survivor1") as MissionSurvivor if site.allies_container != null else null
			if survivor == null:
				await _fail([LevelAuthoring.issue("missing_survivor", "Survivor1 did not spawn for rescue_contact")])
				return
			op1_site.global_position = survivor.global_position + Vector3(0.4, 0.05, 0.4)
			survivor.interact(op1_site)
		elif obj.kind in ["reach", "extract"]:
			var spot: Vector3 = site.objectives.position_of(obj)
			var floor_spot: Vector3 = NavigationServer3D.map_get_closest_point(site.level.navigation_map, spot)
			op1_site.global_position = floor_spot + Vector3(0, 0.05, 0)
			if obj.kind == "extract" and obj.require_survivor and site.allies_container != null:
				var rescue_s: MissionSurvivor = site.allies_container.get_node_or_null("Survivor1") as MissionSurvivor
				if rescue_s != null:
					rescue_s.global_position = floor_spot + Vector3(0.5, 0.05, 0.5)
		for _t: int in range(60):
			await _frames(1)
			if site.objectives.is_complete() or site.objectives.index != prev_index:
				break
		if site.objectives.index == prev_index and not site.objectives.is_complete():
			await _fail([LevelAuthoring.issue("objective_stalled", "Objective stalled without completing: " + str(obj.id))])
			return

	if not site.objectives.is_complete():
		await _fail([LevelAuthoring.issue("objectives_incomplete", "Mission objectives did not complete")])
		return

	# Step 4: Return to Earth according to site dialer/Stargate vs direct_extract.
	if session.expedition_phase < MissionSession.ExpeditionPhase.DEBRIEF_READY:
		if site.dialing_console != null and site.stargate_mesh != null:
			site.stargate_mesh.kawoosh_duration_s = 0.08
			var site_dhd: DHDDialer = site.dialing_console
			op1_site.global_position = site_dhd.global_position + Vector3(0, 0, 1.2)
			site_dhd.start_dialing(op1_site)
			for _g2: int in range(7):
				if site_dhd.current_chevron_index < site_dhd.chevron_sequence.size():
					site_dhd.input_glyph(site_dhd.chevron_sequence[site_dhd.current_chevron_index])
			for _b: int in range(4):
				if site_dhd.gdo_index < site_dhd.gdo_sequence.size():
					site_dhd.input_glyph(site_dhd.gdo_sequence[site_dhd.gdo_index])
			for _wg: int in range(60):
				await _frames(1)
				if site.stargate_mesh.current_state == StargateRing.GateState.ACTIVE:
					break
			if is_instance_valid(op1_site):
				site.stargate_mesh._on_extraction_entered(op1_site)
		for _dr: int in range(180):
			await _frames(1)
			if session.expedition_phase >= MissionSession.ExpeditionPhase.DEBRIEF_READY:
				break

	if session.expedition_phase != MissionSession.ExpeditionPhase.DEBRIEF_READY:
		await _fail([LevelAuthoring.issue("debrief_not_ready", "Returned operatives did not enter Level 27 DEBRIEF_READY phase (phase=%d)" % session.expedition_phase)])
		return

	# Step 5: File debrief at Level 27 terminal and conclude cleanly.
	var returnee: PlayerController3D = home.players_container.get_node_or_null("1") as PlayerController3D
	if returnee == null or not terminal.file_debrief(returnee):
		await _fail([LevelAuthoring.issue("debrief_file_failed", "Could not file debrief at Level 27 terminal")])
		return
	await _frames(3)
	if session.expedition_phase != MissionSession.ExpeditionPhase.CONCLUDED or session.result != 1:
		await _fail([LevelAuthoring.issue("debrief_not_concluded", "Debrief conclusion did not succeed cleanly")])
		return

	var timeline_copy: Array = session.timeline.duplicate(true)
	var debrief_copy: Dictionary = session.last_debrief.duplicate(true)
	var orders_preview: Dictionary = mission.build_orders_preview()
	var op_id_str: String = str(mission.operation_id)
	var draft_flag: bool = mission.draft_only
	await _cleanup()
	await _respond(
		{
			"ok": true,
			"version": 1,
			"mission": _mission_path,
			"operation_id": op_id_str,
			"seed": _seed_val,
			"draft_only": draft_flag,
			"orders_preview": orders_preview,
			"debrief": debrief_copy,
			"timeline": timeline_copy
		},
		0
	)
