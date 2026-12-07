extends SceneTree

const RingTransportVfx = preload("res://scripts/props/RingTransportVfx.gd")

func _init() -> void:
	call_deferred("run")


func run() -> void:
	var dhd := (load("res://scenes/props/OffworldDHD.tscn") as PackedScene).instantiate()
	root.add_child(dhd)
	var deck := dhd.get_node("Exterior/Deck") as Node3D
	assert(deck.get_node_or_null("DhdKeyBanks") is MeshInstance3D)
	assert(not (deck.get_node("Key01") as MeshInstance3D).visible)
	assert((deck.get_node("Dome") as MeshInstance3D).material_override != null)
	var band := RingTransportVfx._installed_band()
	assert(band != null)
	var size := band.get_aabb().size
	assert(size.x > 4.5 and size.z > 4.5 and size.x <= 4.61 and size.z <= 4.61)
	assert(size.y <= 0.145)
	var rings := (load("res://scenes/props/TransportRings.tscn") as PackedScene).instantiate()
	root.add_child(rings)
	var stack := rings.get_node("RingsStack")
	var plate := rings.get_node("FloorPlate") as MeshInstance3D
	var light := OmniLight3D.new()
	rings.add_child(light)
	var vfx := RingTransportVfx.new()
	rings.add_child(vfx)
	vfx.configure(stack, plate, light)
	assert(stack.get_child_count() == 5)
	var mesh := (stack.get_child(0) as MeshInstance3D).mesh
	assert(mesh == band)
	for child in stack.get_children():
		assert((child as MeshInstance3D).mesh == mesh)
	vfx.show_phase(&"SLAM", true, 0.1, 1.0)
	assert((stack.get_child(4) as MeshInstance3D).position.y > (stack.get_child(0) as MeshInstance3D).position.y)
	vfx.show_phase(&"INACTIVE", true, 0.0, 1.0)
	assert(not (stack as Node3D).visible)
	dhd.queue_free()
	rings.queue_free()
	print("test_gate_prop_polish: PASS")
	await preload("res://tests/support/finish.gd").success(self)
