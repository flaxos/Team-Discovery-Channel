extends SceneTree
var world: GateRoom
var gate: StargateRing
var waves: WaveManager
var dialer: SGCDialingConsole
var player: PlayerController3D

func _init() -> void:
	call_deferred("run_test")

func frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame

func run_test() -> void:
	world = load("res://scenes/main/GateRoom.tscn").instantiate() as GateRoom
	root.add_child(world)
	gate = world.get_node("Stargate") as StargateRing
	waves = world.get_node("WaveManager") as WaveManager
	waves.set_physics_process(false)
	var trim := gate.get_node("SGCGateTrim") as Node3D
	var iris := trim.get_node("IrisFace") as MeshInstance3D
	var rim := trim.get_node("Rim") as Node3D
	await process_frame
	assert(rim.visible == gate.has_node("CommunityVisual"), "The stock torus stays the fallback")
	var torus := gate.get_node("GateRingMesh") as MeshInstance3D
	if OS.get_cmdline_user_args().has("--expect-rim-fallback"):
		assert(not rim.visible and torus.visible, "A pack without AP-1g retains the original gate")
	for node: Node in trim.find_children("*", "", true, false):
		assert(not (node is CollisionObject3D or node is CollisionShape3D or node is NavigationRegion3D))
	for part: MeshInstance3D in rim.get_children():
		var points := part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		for vertex: Vector3 in points:
			var local := part.transform * vertex
			var radial := Vector2(local.x, local.y).length()
			assert(radial >= 3.06 and radial <= 3.351 and absf(local.z) <= 0.3,
				"Rim geometry must stay outside the opening and within the stock envelope")
	assert(not iris.visible, "Iris starts clear")
	dialer = world.dhd_console as SGCDialingConsole
	var readout := dialer.get_node("CRTScreenCenter/StatusReadout") as Label3D
	assert(readout.text == "GATE STANDBY")
	player = load("res://scenes/entities/Player.tscn").instantiate() as PlayerController3D
	player.name = "1"
	world.get_node("Players").add_child(player)
	player.set_physics_process(false)
	waves.set_difficulty(WaveManager.DifficultyTier.EASY)
	assert(waves.target_activations == 3, "Easy requires at least three incursions")
	dialer.start_dialing(player)
	assert(dialer.current_phase == DHDDialer.DialPhase.INACTIVE, "Fast staging dialout cannot bypass minimum waves")
	for count: int in range(3):
		waves.completed_incursions = count
		assert(not waves.requirements_met(), "Fewer than 3 waves cannot extract")
	waves.completed_incursions = 3
	assert(waves.requirements_met(), "Easy unlocks after three waves")
	waves.set_difficulty(WaveManager.DifficultyTier.MEDIUM)
	assert(not waves.requirements_met(), "Medium additionally requires computer upgrade")
	player.is_carrying_patch_rom = true
	dialer.start_patch_upload(player)
	assert(dialer.is_uploading_patch, "ROM holder can upgrade computer")
	assert(dialer.update_upload(10.1), "Upgrade requires the timed upload")
	assert(waves.requirements_met(), "Medium unlocks after minimum waves plus upgrade")
	waves.set_difficulty(WaveManager.DifficultyTier.HARD)
	assert(not waves.requirements_met(), "Hard additionally requires under-fire iris repair")
	var servo: IrisServoHousing = world.get_node("IrisServoHousing") as IrisServoHousing
	servo.start_repair(player)
	assert(not servo.is_repairing, "Hard cannot pre-stage iris repair during safe staging")
	gate.reserve_connection(true)
	gate.sync_trigger_kawoosh()
	gate._finish_kawoosh(gate.activation_id)
	waves.is_wormhole_open = true
	waves.is_wave_active = true
	waves.incursion_established = true
	waves.inbound_wormhole_timer = 38
	assert(gate.event_horizon_mesh.visible, "Stable incoming horizon stays visible")
	assert(not iris.visible, "Jammed inbound gate presents an open iris")
	var extracted: Array[bool] = [false]
	gate.player_extracted.connect(func(_p: Node) -> void: extracted[0] = true)
	gate._on_extraction_entered(player)
	assert(not extracted[0], "Incoming wormholes cannot extract players")
	servo.start_repair(player)
	assert(servo.is_repairing, "Hard allows repair under incoming fire")
	for _stage: int in range(3):
		servo.update_repair(2.6)
	assert(waves.iris_repaired_under_fire, "Under-fire repair objective must be earned")
	await process_frame
	await process_frame
	assert(iris.visible and gate.event_horizon_mesh.visible, "Secured inbound iris covers the running horizon")
	assert(not gate.extraction_authorized, "The visual adds no extraction permission")
	assert(waves.requirements_met(), "Hard needs all cumulative objectives")
	waves.pending_column_spawns = 6
	waves.enemies_alive = 6
	gate.close_wormhole()
	assert(not waves.is_wormhole_open and waves.pending_column_spawns == 0, "Closure atomically clears incoming spawn queue")
	var before: int = world.get_node("Enemies").get_child_count()
	waves._spawn_ramp_reinforcements(2)
	waves._spawn_wave_jaffa(2)
	waves._spawn_next_column_rank()
	assert(world.get_node("Enemies").get_child_count() == before, "No spawner can create Jaffa with a closed gate")
	# Outbound reservation blocks recharge races immediately, not only after chevron 7.
	waves.is_wave_active = false
	dialer.start_dialing(player)
	assert(dialer.current_phase == DHDDialer.DialPhase.CHEVRONS, "Objectives grant dialing")
	assert(waves.outbound_reserved and gate.direction == StargateRing.GateDirection.OUTBOUND, "Dial start owns gate atomically")
	assert(readout.text == "CHEVRONS 0/7")
	dialer.input_glyph(dialer.chevron_sequence[0])
	assert(readout.text == "CHEVRONS 1/7")
	dialer.cancel_dialing()
	assert(readout.text == "GATE STANDBY")
	dialer.start_dialing(player)
	assert(readout.text == "CHEVRONS 0/7")
	var wave: int = waves.current_wave
	waves.start_next_wave()
	assert(waves.current_wave == wave, "Incoming cannot steal an outbound reservation")
	for _glyph: int in range(7):
		dialer.input_glyph(dialer.chevron_sequence[dialer.current_chevron_index])
	assert(not dialer.require_gdo_auth and dialer.current_phase == DHDDialer.DialPhase.COMPLETE,
		"SGC outbound dialing leaves base directly without requiring GDO IDC")
	gate._finish_kawoosh(gate.activation_id)
	assert(gate.event_horizon_mesh.visible and gate.extraction_authorized, "SGC outbound completes authorization on chevron 7")
	assert(readout.text == "OUTBOUND READY")
	await process_frame
	await process_frame
	assert(not iris.visible, "Previous inbound repair never covers authorized outbound travel")
	gate._on_extraction_entered(player)
	assert(extracted[0], "Authorized outbound wormhole can extract")
	waves.end_mission()
	# Closing during Kawoosh must kill the old stabilization callback.
	gate.reserve_connection(true)
	gate.sync_trigger_kawoosh()
	var stale: int = gate.activation_id
	gate.close_wormhole()
	gate._finish_kawoosh(stale)
	assert(gate.current_state == StargateRing.GateState.INACTIVE and not gate.event_horizon_mesh.visible, "Stale callbacks cannot reopen a closed gate")
	# Closing during inbound chevrons must not spawn after its awaited timers resume.
	waves.mission_ended = false
	waves.outbound_reserved = false
	waves.is_wave_active = false
	waves.start_next_wave()
	assert(not waves.is_iris_repaired and waves.iris_repaired_under_fire, "Later breaches re-jam physical iris without erasing Hard objective")
	waves.end_mission()
	await frames(180)
	assert(not gate.event_horizon_mesh.visible and world.get_node("Enemies").get_child_count() == before, "Mission end cancels pending sequence and all future spawning")

	# Phase 2 polish: slower SGC chevron encoding, non-defense SGC iris control, and one-way non-lethal blocking.
	world.mission_result = -1
	waves.mission_ended = false
	waves.outbound_reserved = false
	waves.is_wave_active = false
	waves.hostile_gate_activation_enabled = false
	var iris_console := world.get_node("Level28Complex/ControlRoomMezzanine/DialingConsole3") as SGCIrisConsole
	assert(iris_console != null and iris_console.can_operate_iris(), "Non-defense modes expose SGC Control Room iris control")
	player.global_position = iris_console.global_position + Vector3(0.0, 0.0, 1.0)
	assert(iris_console.interact(player), "Operative engages coded SGC iris close sequence in non-defense mode")
	assert(not gate.is_iris_closed and iris_console.current_phase == SGCIrisConsole.IrisAuthPhase.ENTERING_CODE,
		"Single [E] press enters coded iris input instead of toggling iris directly")
	var wrong_iris: String = "DOWN" if iris_console.code_sequence[0] != "DOWN" else "UP"
	assert(not iris_console.input_code_glyph(wrong_iris) and iris_console.code_index == 0,
		"Wrong iris override glyph resets code sequence")
	assert(gate.iris_transit_duration_s >= 1.5 and gate.iris_transit_duration_s <= 2.0,
		"Iris transit duration stays inside 1.5-2.0s band: %s" % str(gate.iris_transit_duration_s))
	var iris_blades := trim.get_node_or_null("IrisBlades") as Node3D
	assert(iris_blades != null and iris_blades.get_child_count() >= 20, "Articulated 20-blade Trinium shutter present")

	for _beat: int in range(SGCIrisConsole.IRIS_CODE_LENGTH):
		assert(iris_console.input_code_glyph(iris_console.code_sequence[iris_console.code_index]))
	await process_frame
	assert(gate.is_iris_closed and iris.visible and gate.is_iris_blocking(),
		"Coded SGC iris close begins sweep, renders IrisFace/Blades, and blocks aperture immediately")
	assert(gate._aperture_barrier.collision_layer == 1, "Closing SGC iris physically blocks aperture")
	# Advance to full closure (1.65s -> ~100 frames at 60Hz)
	var close_steps: int = 0
	while gate.is_iris_in_transit() and close_steps < 240:
		await process_frame
		close_steps += 1
	assert(is_equal_approx(gate.iris_closure, 1.0), "Iris settles at full closure 1.0")

	assert(iris_console.interact(player), "Operative engages coded SGC iris open sequence in non-defense mode")
	assert(gate.is_iris_closed and iris_console.current_phase == SGCIrisConsole.IrisAuthPhase.ENTERING_CODE)
	for _beat: int in range(SGCIrisConsole.IRIS_CODE_LENGTH):
		assert(iris_console.input_code_glyph(iris_console.code_sequence[iris_console.code_index]))
	await process_frame
	assert(not gate.is_iris_closed and gate.is_iris_in_transit() and gate.is_iris_blocking(),
		"Coded SGC iris open keeps aperture blocked while blades are still mid-retraction")
	assert(iris.visible and iris_blades.visible and gate._aperture_barrier.collision_layer == 1,
		"Mid-transit iris remains visible and blocking until retraction completes")
	var open_steps: int = 0
	while gate.is_iris_in_transit() and open_steps < 240:
		await process_frame
		open_steps += 1
	await process_frame
	assert(not gate.is_iris_closed and is_equal_approx(gate.iris_closure, 0.0) and not iris.visible,
		"Coded SGC iris open clears IrisFace once 1.65s retraction completes")
	assert(gate._aperture_barrier.collision_layer == 0, "Aperture barrier clears once Iris retraction completes")

	# Slower SGC chevron encoding via input_glyph_paced()
	waves.hostile_gate_activation_enabled = true
	assert(dialer.chevron_encode_duration_s >= 1.0, "Default SGC chevron encode cadence must be deliberately slow")
	dialer.chevron_encode_duration_s = 0.12
	player.global_position = dialer.global_position + Vector3(0.0, 0.0, 1.0)
	dialer.start_dialing(player)
	assert(dialer.input_glyph_paced(dialer.chevron_sequence[0]), "First paced glyph starts encoding")
	assert(dialer.is_encoding_chevron and dialer.current_chevron_index == 0, "Chevron waits for encode duration before locking")
	assert(readout.text == "ENCODING 1/7", "CRT readout reflects active chevron encoding: " + readout.text)
	assert(not dialer.input_glyph_paced(dialer.chevron_sequence[1]), "Second glyph ignored while first chevron is still encoding")
	await frames(12)
	assert(not dialer.is_encoding_chevron and dialer.current_chevron_index == 1 and gate.locked_chevrons_count == 1,
		"Chevron locks cleanly after encode duration elapses")
	dialer.cancel_dialing()

	# One-way wormhole & closed-iris non-lethal blocking (zero damage/death)
	var blocked_reasons: Array[String] = []
	gate.travel_blocked.connect(func(_p: Node, reason: String) -> void: blocked_reasons.append(reason))
	var hp_before: float = player.health_component.current_health
	extracted[0] = false
	gate.open_inbound_transit_horizon(5.0)
	assert(gate.current_state == StargateRing.GateState.ACTIVE and gate.direction == StargateRing.GateDirection.INBOUND)
	assert(gate._aperture_barrier.collision_layer == 1, "Active inbound wormhole physically blocks reverse entry")
	gate._on_extraction_entered(player)
	assert(not extracted[0] and not blocked_reasons.is_empty(), "Inbound one-way wormhole blocks travel")
	assert(is_equal_approx(player.health_component.current_health, hp_before) and not player.health_component.is_dead,
		"One-way wormhole block must not damage or kill operative")
	gate.close_wormhole()

	# Active outbound gate blocks rear approach and closed iris without damage, allows front entry
	gate.reserve_connection(false)
	gate.sync_trigger_kawoosh()
	gate._finish_kawoosh(gate.activation_id)
	gate.authorize_extraction()
	assert(gate._rear_barrier.collision_layer == 1, "Active outbound wormhole blocks rear entry")
	player.global_position = gate.to_global(Vector3(0.0, -2.0, -1.2))
	gate._on_extraction_entered(player)
	assert(not extracted[0] and is_equal_approx(player.health_component.current_health, hp_before),
		"Rear approach on active outbound wormhole blocked without damage")
	gate.set_iris_closed(true)
	var wait_close_steps: int = 0
	while gate.is_iris_in_transit() and wait_close_steps < 240:
		await process_frame
		wait_close_steps += 1
	player.global_position = gate.to_global(Vector3(0.0, -2.0, 1.2))
	gate._on_extraction_entered(player)
	assert(not extracted[0] and is_equal_approx(player.health_component.current_health, hp_before),
		"Closed iris blocks outbound transit without damage")
	gate.set_iris_closed(false)
	gate._on_extraction_entered(player)
	assert(not extracted[0], "Mid-transit opening iris still blocks immediate plunge until retraction completes")
	var wait_open_steps: int = 0
	while gate.is_iris_blocking() and wait_open_steps < 240:
		await process_frame
		wait_open_steps += 1
	gate._on_extraction_entered(player)
	assert(extracted[0], "Open front outbound event horizon permits transit after iris finishes opening")
	gate.close_wormhole()

	# Retire the operative's area overlaps before freeing the release scene.
	player.collision_layer = 0
	await frames(3)
	player.queue_free()
	await process_frame
	world.queue_free()
	await process_frame
	print("test_gate_lifecycle_and_modes: PASS dial, iris, aperture, horizon, authority and cancellation")
	quit(0)
