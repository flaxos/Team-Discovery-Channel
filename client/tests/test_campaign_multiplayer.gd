extends SceneTree
## Two-process multiplayer test for Milestone CA-1: Campaign State Replication.
## Tests:
## 1. Host initializes CampaignManager with active campaign (Operation Ha'tak Strike).
## 2. Remote client peer connects via ENet.
## 3. Host broadcasts state snapshot upon client connection.
## 4. Client receives sync_campaign_state and asserts matching campaign ID and stage 0.
## 5. Host advances campaign to stage 1 -> client synchronizes stage 1 metadata.
## 6. Clean disconnection and session teardown.

const PORT := 19888
var child_pid: int = -1
var output_dir: String
var net: SGCNetworkManager
var campaign_mgr: SGCCampaignManager


func _init() -> void:
	call_deferred("run_test")


func frames(count: int) -> void:
	for _i: int in range(count):
		OS.delay_msec(1)
		await process_frame


func mark(label: String, text: String = "ok") -> void:
	FileAccess.open(output_dir.path_join(label), FileAccess.WRITE).store_string(text)


func wait_until(condition: Callable, timeout_ms: int = 25000) -> bool:
	var deadline: int = Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		OS.delay_msec(5)
		await process_frame
	return condition.call()


func marked(label: String, timeout_ms: int = 25000) -> bool:
	if await wait_until(func() -> bool: return FileAccess.file_exists(output_dir.path_join(label)), timeout_ms):
		return true
	if not is_child():
		print(FileAccess.get_file_as_string(output_dir.path_join("client.log")))
	return false


func is_child() -> bool:
	return OS.get_cmdline_user_args().has("--campaign-child")


func _finalize() -> void:
	if child_pid > 0 and OS.is_process_running(child_pid):
		OS.kill(child_pid)


func run_test() -> void:
	net = root.get_node("NetworkManager") as SGCNetworkManager
	campaign_mgr = root.get_node("CampaignManager") as SGCCampaignManager
	assert(net != null and campaign_mgr != null)

	var user_args := OS.get_cmdline_user_args()
	if is_child():
		output_dir = user_args[user_args.find("--dir") + 1]
		await run_child()
	else:
		output_dir = "build/test-results/campaign-multiplayer-%d" % OS.get_process_id()
		DirAccess.make_dir_recursive_absolute(output_dir)
		await run_parent()


func run_child() -> void:
	print("--- Running test_campaign_multiplayer [Client] ---")
	net.player_name = "ClientCarter"
	net.selected_class_id = SGCNetworkManager.CLASS_CARTER_TECH
	assert(net.join_game("127.0.0.1", PORT) == OK)

	# Wait for connection to host
	await wait_until(func() -> bool: return net.is_in_active_session(), 25000)
	assert(net.is_in_active_session(), "Client failed to connect to host")

	# Wait for campaign state to sync from host
	await wait_until(func() -> bool: return campaign_mgr.is_campaign_active, 25000)
	assert(campaign_mgr.is_campaign_active, "Client received active campaign state")
	assert(campaign_mgr.active_campaign != null)
	assert(campaign_mgr.active_campaign.campaign_id == "operation_hatak_strike")
	assert(campaign_mgr.current_stage_index == 0)
	assert(campaign_mgr.get_current_mission_id() == SGCNetworkManager.MISSION_TRAVEL_INFILTRATION)

	# Sprint 41: Guest joining at SGC home sees Stage 1 target, intel wanted, and deployment cue on HUD & terminal
	var home_scene := (load("res://scenes/main/SGCUATBase.tscn") as PackedScene).instantiate() as GateRoom
	root.add_child(home_scene)
	await frames(5)
	assert(home_scene.hud != null)
	assert("STAGE 1/3" in home_scene.hud.objective_label.text and "OUTPOST" in home_scene.hud.objective_label.text and "RING CODES" in home_scene.hud.objective_label.text,
		"Guest at home must see Stage 1 target & intel wanted: %s" % home_scene.hud.objective_label.text)
	assert("CONTROL ROOM" in home_scene.hud.objective_label.text, "Guest at home must see deployment location")
	var guest_terminal := home_scene.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	assert(guest_terminal != null and "STAGE 1" in guest_terminal.screen_label.text and "CONTROL ROOM" in guest_terminal.screen_label.text)

	mark("client_stage0_synced")

	# Wait for host to advance stage to 1 (Boarding — Ha'tak Cargo Bay)
	await wait_until(func() -> bool: return campaign_mgr.current_stage_index == 1, 25000)
	await frames(3)
	assert(campaign_mgr.current_stage_index == 1, "Client synchronized stage 1 advancement")
	assert(campaign_mgr.get_current_mission_id() == SGCNetworkManager.MISSION_TRAVEL_MOTHERSHIP)
	assert("STAGE 2/3" in home_scene.hud.objective_label.text and "CARGO BAY" in home_scene.hud.objective_label.text and "MANIFEST" in home_scene.hud.objective_label.text,
		"Guest resuming Stage 2 must see Ha'tak ship boarding assignment: %s" % home_scene.hud.objective_label.text)
	assert("OUTPOST RING CODES" in home_scene.hud.objective_label.text and "BREACH DECK 1" in home_scene.hud.objective_label.text,
		"Guest at Stage 2 must see why the transport ring platform matters: %s" % home_scene.hud.objective_label.text)
	assert("STAGE 2" in guest_terminal.screen_label.text and "cargo bay" in guest_terminal.screen_label.text.to_lower() and "Ring Codes" in guest_terminal.screen_label.text)

	mark("client_stage1_synced")

	# Wait for test completion signal
	assert(await marked("test_complete", 25000))
	home_scene.queue_free()
	await frames(3)
	net.disconnect_game()
	print("PASS: test_campaign_multiplayer [Client] completed successfully.")
	quit(0)


func run_parent() -> void:
	print("--- Running test_campaign_multiplayer [Host] ---")
	campaign_mgr.reset_campaign()
	net.player_name = "HostONeill"
	net.selected_class_id = SGCNetworkManager.CLASS_ONEILL_RECON

	assert(net.host_game(PORT) == OK)
	campaign_mgr.start_campaign()
	assert(campaign_mgr.is_campaign_active)
	assert(campaign_mgr.current_stage_index == 0)

	# Mount SGC home on host as well so RPC paths match when client joins at home
	var host_home := (load("res://scenes/main/SGCUATBase.tscn") as PackedScene).instantiate() as GateRoom
	root.add_child(host_home)
	await frames(5)
	assert(host_home.hud != null and "STAGE 1/3" in host_home.hud.objective_label.text and "RING CODES" in host_home.hud.objective_label.text)

	# Spawn child client process
	var engine_path := OS.get_executable_path()
	var args: Array = [
		"--headless",
		"--path", ProjectSettings.globalize_path("res://"),
		"--log-file", output_dir.path_join("client.log"),
		"--script", "res://tests/test_campaign_multiplayer.gd",
		"--",
		"--campaign-child",
		"--dir", output_dir
	]
	child_pid = OS.create_process(engine_path, args)
	assert(child_pid > 0, "Child client process spawned")

	# Wait for client to connect and sync stage 0
	assert(await marked("client_stage0_synced"), "Client synced stage 0")

	# Advance host to stage 1 (Boarding — Ha'tak Cargo Bay)
	assert(campaign_mgr.advance_to_next_stage())
	assert(campaign_mgr.current_stage_index == 1)
	await frames(3)
	assert("STAGE 2/3" in host_home.hud.objective_label.text and "CARGO BAY" in host_home.hud.objective_label.text)

	# Wait for client to sync stage 1
	assert(await marked("client_stage1_synced"), "Client synced stage 1")

	mark("test_complete")
	await frames(15)

	_finalize()
	host_home.queue_free()
	await frames(3)
	campaign_mgr.reset_campaign()
	net.disconnect_game()

	print("PASS: test_campaign_multiplayer [Host] completed successfully.")
	await preload("res://tests/support/finish.gd").success(self)
