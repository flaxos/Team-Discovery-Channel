extends SceneTree


func _init() -> void:
	call_deferred("run")


func run() -> void:
	var scene := load("res://scenes/props/Stargate.tscn") as PackedScene
	var gate := scene.instantiate() as StargateRing
	gate.spin_glyph_band = true
	root.add_child(gate)
	var visual := gate.get_node("CommunityVisual") as StargateVisual
	var pivot := visual.get_node_or_null("GlyphBandPivot") as Node3D
	assert(pivot != null, "Imported band is attached on opt-in gate")
	assert(pivot.get_child_count() == 1)
	var shell := visual.get_node("gate_ring") as Node3D
	var original := shell.transform
	var normal_gate := scene.instantiate() as StargateRing
	root.add_child(normal_gate)
	assert(not normal_gate.has_node("CommunityVisual/GlyphBandPivot"))
	var room := load("res://scenes/main/GateRoom.tscn") as PackedScene
	var room_instance := room.instantiate()
	assert((room_instance.get_node("Stargate") as StargateRing).spin_glyph_band)
	room_instance.free()
	gate.sync_reserve_connection(StargateRing.GateDirection.OUTBOUND)
	for i in range(1, 8):
		gate.sync_chevron_encoding(i, 1.25)
		gate.encoding_elapsed_s = 0.625
		visual._update_glyph_band()
		assert(is_equal_approx(pivot.rotation.z, StargateVisual.glyph_angle(i - 1, 0.5)))
		assert(shell.transform.is_equal_approx(original))
		# Snapshot rebuilds the settled state without replaying an in-flight encode.
		gate.sync_gate_snapshot(StargateRing.GateState.DIALING, StargateRing.GateDirection.OUTBOUND, i, false)
		visual._update_glyph_band()
		assert(is_equal_approx(pivot.rotation.z, StargateVisual.glyph_angle(i - 1, 1.0)))
	gate.sync_reset_chevrons()
	visual._update_glyph_band()
	assert(is_zero_approx(pivot.rotation.z))
	gate.sync_reserve_connection(StargateRing.GateDirection.INBOUND)
	gate.sync_chevron_encoding(1, 1.25)
	gate.encoding_elapsed_s = 0.625
	visual._update_glyph_band()
	assert(is_zero_approx(pivot.rotation.z))
	gate.queue_free()
	normal_gate.queue_free()
	print("test_sgc_glyph_band: PASS")
	await preload("res://tests/support/finish.gd").success(self)
