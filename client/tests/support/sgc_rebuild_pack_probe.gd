extends SceneTree
## Release-safe checks: asserts are removed from release templates.

var failed := false

func _init() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func run() -> void:
	var missing := "--expect-cctv-fallback" in OS.get_cmdline_user_args()
	check(FileAccess.file_exists("res://assets/props/sprint18_television.glb") != missing,
		"Pack must contain exactly the requested optional-model variant")
	var room := load("res://scenes/main/SGCUATBase.tscn").instantiate() as GateRoom
	root.add_child(room)
	await (room.get_node("SGCMap") as SGCMap).navigation_ready
	var bank := room.find_child("CCTVMonitorBank", true, false) as CSGBox3D
	check(bank != null, "CCTV bank exists in packed UAT")
	if bank == null:
		quit(1)
		return
	var dressing := bank.get_node("ReplacementVisual") as MeshInstance3D
	check(bank.use_collision and bank.size == Vector3(0.6, 1.6, 4),
		"Original console collision envelope survives export")
	check((bank.transparency == 0 and dressing.mesh == null) if missing else
		(bank.transparency == 1 and dressing.mesh != null),
		"Stock render stays visible when optional CRT model is absent")
	var player := load("res://scenes/entities/Player.tscn").instantiate() as PlayerController3D
	player.name = "1"
	player.is_local_authority = true
	room.get_node("Players").add_child(player, true)
	player.global_position = bank.global_position + Vector3(0.5, 0, 0.5)
	var console := room.find_child("CCTVMonitorBank", true, false) as SecurityMonitorConsole
	console.interact(player)
	check(player.is_in_cctv_mode and console.active_player == player,
		"Packed console enters surveillance mode")
	for index: int in [1, 2, 3, 0]:
		console.cycle_feed()
		check(console.current_feed_index == index and
			player.camera_rig.global_position.distance_to(SecurityMonitorConsole.FEEDS[index].position) < 0.1,
			"Packed console cycles all four real camera feeds")
	console.exit_cctv()
	check(not player.is_in_cctv_mode, "Packed console exits surveillance mode")
	if failed:
		quit(1)
	else:
		print("SGC_REBUILD_PACK_PROBE: PASS (fallback=%s)" % missing)
		# Retire physics contacts before the world, as in the interactive fixture.
		player.set_physics_process(false)
		player.collision_layer = 0
		player.collision_mask = 0
		for frame in range(3):
			await physics_frame
		player.queue_free()
		await process_frame
		await preload("res://tests/support/finish.gd").success(self)
