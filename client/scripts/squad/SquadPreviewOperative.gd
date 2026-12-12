extends "res://scripts/entities/SGCSquadAppearance.gd"
## A cosmetic rig only. Deliberately has no Player, weapon actor, health or RPCs.
var loadout: Dictionary = {}
var held: Node3D
var holster: Node3D
var inspect_sidearm := false
var equipped_id := ""
var holstered_id := ""

func _ready() -> void:
	initialize_appearance()
	_refresh()

func configure(slot: Dictionary, sidearm: bool = false) -> void:
	loadout = slot.duplicate(true)
	inspect_sidearm = sidearm
	if is_node_ready(): _refresh()

func _refresh() -> void:
	if skeleton == null or loadout.is_empty(): return
	apply_class_appearance(SquadCatalog.member(str(loadout.member_id)).archetype)
	var id := str(loadout.secondary if inspect_sidearm else loadout.primary)
	var other := str(loadout.primary if inspect_sidearm else loadout.secondary)
	if id == equipped_id and other == holstered_id: return
	equipped_id = id
	holstered_id = other
	if held != null: held.free()
	if holster != null: holster.free()
	held = WeaponBase.create_visual(id)
	add_child(held)
	holster = WeaponBase.create_visual(other)
	add_child(holster)
	holster.position = Vector3(0.24, 0.65, 0.08)
	holster.rotation_degrees = Vector3(-80, 0, 0)
	# Long primaries are slung along the back during sidearm inspection.
	if inspect_sidearm:
		holster.position = Vector3(-0.24, 1.3, 0.25)
		holster.rotation_degrees = Vector3(-90, 0, 15)

func _process(delta: float) -> void:
	if held == null or skeleton == null: return
	update_pose(&"ready_idle", false, delta)
	var primary := to_global(hand_center(grip_bones[0], grip_bones[1]))
	fit_model(held, equipped_id, global_basis.orthonormalized(), primary, true)
