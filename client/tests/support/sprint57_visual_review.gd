extends SceneTree
## Forward+ GPU visual capture for Sprint 57 (`DISPLAY=:0 --path client --script res://tests/support/sprint57_visual_review.gd`).

const MissionPanel = preload("res://addons/modular_editor/mission_panel.gd")
const RESCUE_TRES := "res://resources/missions/alpha_site_rescue.tres"
const VISUAL_DRAFT := "user://sprint57_visual_rescue_draft.tres"


func _init() -> void:
	call_deferred(&"run")


func frames(count: int) -> void:
	for _i: int in range(count):
		await process_frame


func snap(output_dir: String, filename: String) -> void:
	await frames(10)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output_dir.path_join(filename))


func run() -> void:
	root.size = Vector2i(1440, 900)
	var output: String = ProjectSettings.globalize_path("res://../build/sprint57/captures")
	DirAccess.make_dir_recursive_absolute(output)

	# Stage a draft rescue mission (`draft_only = true`) so [DRAFT] and rescue details show live.
	var rescue_src: MissionDefinition = load(RESCUE_TRES) as MissionDefinition
	assert(rescue_src != null)
	var draft_tx: Dictionary = MissionAuthoring.apply_mission(rescue_src, {
		"version": 1,
		"operations": [
			{
				"op": "set_operation",
				"draft_only": true,
				"operation_id": "op_sprint57_visual_rescue",
				"brief_what_happened": "SPRINT 57 DRAFT: Lt. Vance pinned in Alpha Site Observation Deck by Jaffa captors."
			}
		]
	})
	assert(draft_tx.ok)
	assert(MissionAuthoring.save_mission(draft_tx.mission as MissionDefinition, VISUAL_DRAFT, true).is_empty())

	var net: SGCNetworkManager = root.get_node("NetworkManager") as SGCNetworkManager
	assert(net.set_draft_mission(VISUAL_DRAFT))
	var main: MainGameCoordinator = (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await frames(4)
	assert(net.host_game(0) == OK)
	net.request_start_game()

	var home: GateRoom = null
	for _i: int in range(900):
		if main.current_gate_room != null and main.current_site != null:
			var s_node := main.current_site as ModularMission
			if s_node != null and s_node.is_started:
				home = main.current_gate_room as GateRoom
				break
		await physics_frame
	assert(home != null)
	await frames(12)

	var player: PlayerController3D = home.players_container.get_node("1") as PlayerController3D
	player.set_physics_process(false)
	var shrouds := home.get_node_or_null("SectorShrouds")
	if shrouds != null:
		for c: Node in shrouds.get_children():
			c.hide()

	var cam := Camera3D.new()
	home.add_child(cam)
	cam.current = true
	home.hud.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# 1. Level 27 Evidence Wall + Briefing Terminal displaying [DRAFT] Alpha Site Rescue brief
	cam.position = Vector3(0.0, 7.6, 19.3)
	cam.look_at(Vector3(0.0, 7.2, 25.7))
	await snap(output, "01_draft_level27_wall_and_terminal.png")

	# 2. HUD Expedition Briefing Modal for the authored Rescue draft (5-part brief + kit suggestions + return rule)
	var terminal: SGCBriefingTerminal = home.find_child("SGCBriefingTerminal", true, false) as SGCBriefingTerminal
	cam.current = false
	player.camera.current = true
	player.global_position = Vector3(0.0, 5.55, 22.4)
	player.rotation.y = PI
	player.apply_transport_arrival(player.global_position)
	player._update_camera_and_occlusion(1.0 / 60.0)
	home.hud.show()
	terminal.interact(player)
	await snap(output, "02_draft_hud_orders_modal.png")
	home.hud.close_expedition_briefing()

	# Clean up 3D worlds before rendering standalone MissionPanel at 1280x720
	net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	main.queue_free()
	await frames(4)
	net.disconnect_game(true)

	# 3. Human MissionPanel UI diagnosing a broken return rule alongside live Orders Preview
	root.size = Vector2i(1280, 720)
	var bg := ColorRect.new()
	bg.color = Color(0.11, 0.13, 0.16, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var panel: MissionPanel = MissionPanel.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(panel)
	root.add_child(bg)
	await frames(2)
	panel.open_mission(VISUAL_DRAFT)
	panel.return_mode_picker.select(1) # stargate_dhd (invalid on Alpha Site!)
	panel.return_gate_room_edit.text = "cmd_command"
	panel.require_gdo_idc_check.button_pressed = true
	panel.apply_return_rule_edits()
	await snap(output, "03_editor_mission_panel.png")

	bg.queue_free()
	await frames(3)
	print("PASS Sprint 57 GPU captures saved to " + output)
	await preload("res://tests/support/finish.gd").success(self)
