extends SceneTree
## Live ENet client probe used by tools/tests/test_linux_export_smoke.py to verify
## the exported Linux release binary boots as a dedicated server, accepts ENet clients,
## replicates Operation Goa'uld Dominion state, and starts Stage 1 cleanly.

const MAIN_SCENE: PackedScene = preload("res://scenes/main/Main.tscn")

var _port: int = 19971


func _init() -> void:
	call_deferred(&"_run")


func _frames(count: int) -> void:
	for _i: int in range(count):
		OS.delay_msec(4)
		await physics_frame


func _parse_port() -> int:
	var args := OS.get_cmdline_user_args()
	var idx: int = args.find("--port")
	if idx >= 0 and idx + 1 < args.size():
		return int(args[idx + 1])
	return 19971


func _run() -> void:
	_port = _parse_port()
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	var squad := root.get_node("SquadManager") as SGCSquadManager
	var campaign := root.get_node("CampaignManager") as SGCCampaignManager
	net.disconnect_game(true)
	net.parse_cli_arguments(PackedStringArray(["--name", "SMOKE_OP", "--class", "carter_tech"]))

	var main := MAIN_SCENE.instantiate() as MainGameCoordinator
	print("CLI: adding Main to root")
	root.add_child(main)
	await _frames(3)

	var connected: Array[bool] = [false]
	net.connection_succeeded.connect(func() -> void: connected[0] = true)
	print("CLI: joining 127.0.0.1:%d" % _port)
	var err: Error = net.join_game("127.0.0.1", _port)
	if err != OK:
		push_error("Smoke client failed join_game: %s" % str(err))
		quit(1)
		return

	var conn_deadline: int = Time.get_ticks_msec() + 10000
	while not connected[0] and Time.get_ticks_msec() < conn_deadline:
		await _frames(1)
	if not connected[0]:
		push_error("Smoke client timed out connecting to exported server on port %d" % _port)
		quit(2)
		return
	print("CLI: connected peer=%d" % net.local_peer_id)

	var world_deadline: int = Time.get_ticks_msec() + 15000
	var local_spawned: bool = false
	while Time.get_ticks_msec() < world_deadline:
		var active_cid: String = campaign.active_campaign.campaign_id if campaign.active_campaign != null else ""
		if (
			is_instance_valid(main)
			and main.current_gate_room != null
			and main.current_site != null
			and net.selected_mission_id == SGCNetworkManager.MISSION_DOMINION_CAMPAIGN
			and active_cid == "operation_goauld_dominion"
			and main.current_gate_room.players_container.has_node(str(squad.operative_for_peer(net.local_peer_id)))
		):
			local_spawned = true
			break
		await _frames(2)

	var final_cid: String = campaign.active_campaign.campaign_id if campaign.active_campaign != null else ""
	if net.selected_mission_id != SGCNetworkManager.MISSION_DOMINION_CAMPAIGN:
		push_error("Exported server failed to replicate campaign_dominion (got %s)" % net.selected_mission_id)
		quit(3)
		return
	if final_cid != "operation_goauld_dominion":
		push_error("Exported server failed to sync operation_goauld_dominion (got %s)" % final_cid)
		quit(4)
		return
	if not local_spawned:
		push_error("Exported server failed to spawn client operative in GateRoom or boot Dominion Stage 1")
		quit(5)
		return

	if squad.slot_for_peer(net.local_peer_id) >= 0:
		assert(main.current_gate_room.players_container.get_child_count() == 4, "Dedicated release supplies four roster operatives")
		assert(not main.current_gate_room.players_container.has_node("1"), "Dedicated release has no host pawn")
	net.disconnect_game(true)
	await _frames(4)
	if is_instance_valid(main):
		main.queue_free()
	await _frames(4)
	print("LINUX_EXPORT_SMOKE: PASS port=%d peer=%d campaign=%s stage=%d" % [
		_port, net.local_peer_id, final_cid, campaign.current_stage_index
	])
	quit(0)
