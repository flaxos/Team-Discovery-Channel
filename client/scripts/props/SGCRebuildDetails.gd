extends Node3D
## Original room identity details on existing furniture and wall-side envelopes.
## No collision, navigation, interaction, network or mission ownership.

const Detail := preload("res://scripts/props/SGCDetailMesh.gd")
const FINISH := preload("res://resources/materials/sgc/rebuild_trim.tres")
const DIFFUSER := preload("res://resources/materials/sgc/rebuild_diffuser.tres")

var built := false

func _ready() -> void:
	call_deferred("dress")

func dress() -> void:
	if built or not is_inside_tree() or is_queued_for_deletion():
		return
	built = true
	var room := get_parent() as GateRoom
	if room == null:
		return
	var table := room.get_node("Level27Complex/BriefingRoom/ConferenceTable/ReplacementVisual")
	stationery(table, Vector3(-0.56, 0.42, 0.9), "BriefingPapers")
	stationery(table, Vector3(0.42, 0.42, -1.35), "BriefingTray")
	var desk := room.get_node("Level27Complex/GeneralsOffice/HammondsDesk/ReplacementVisual")
	stationery(desk, Vector3(0.5, 0.42, 0.3), "CommandPapers")
	lamp(desk, Vector3(-0.92, 0.43, 0.38), "CommandTaskLamp")
	# A compact analog communications set beside the existing phone/terminal.
	add_mesh(desk, "OfficeComms", Vector3(0.86, 0.52, -0.48), [
		Detail.part(Vector3.ZERO, Vector3(0.38, 0.18, 0.22)),
		Detail.part(Vector3(0, 0.025, 0.116), Vector3(0.25, 0.065, 0.015), 1),
		Detail.part(Vector3(0.12, -0.055, 0.12), Vector3(0.025, 0.025, 0.02), 3)
	])
	# Two workstations reuse the fitted storage/workbench family, away from routes.
	var map := room.get_node("SGCMap") as SGCMap
	for id: String in ["StagingBench0", "StagingBench1"]:
		var body := map.get_node(id) as StaticBody3D
		var visual := body.get_node_or_null("ReplacementVisual")
		if visual != null:
			stationery(visual, Vector3(-0.7, 0.365, 0), id + "Manifest")
	# Dress the retained cover volume as staging cases; do not raise apparent cover.
	var cover := room.get_node("BunkerGeometry/Barricades/SandbagsCenter") as CSGBox3D
	service_case(cover)
	wayfinding(room)

func add_mesh(parent: Node, label: String, at: Vector3, parts: Array[Dictionary]) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.position = at
	instance.mesh = Detail.build(parts)
	instance.material_override = FINISH
	parent.add_child(instance)
	return instance

func stationery(parent: Node, at: Vector3, label: String) -> void:
	var parts: Array[Dictionary] = [
		Detail.part(Vector3(0, 0, 0), Vector3(0.58, 0.018, 0.37)),
		Detail.part(Vector3(-0.28, 0.035, 0), Vector3(0.02, 0.06, 0.37)),
		Detail.part(Vector3(0.28, 0.035, 0), Vector3(0.02, 0.06, 0.37)),
		Detail.part(Vector3(0, 0.035, -0.175), Vector3(0.54, 0.06, 0.02))
	]
	for i in range(3):
		parts.append(Detail.part(Vector3(-0.01 + i * 0.008, 0.018 + i * 0.006, 0.005), Vector3(0.46, 0.005, 0.29), 2))
	parts.append(Detail.part(Vector3(-0.20, 0.043, 0.01), Vector3(0.028, 0.004, 0.24), 3))
	add_mesh(parent, label, at, parts)

func lamp(parent: Node, at: Vector3, label: String) -> void:
	var parts: Array[Dictionary] = [
		Detail.part(Vector3.ZERO, Vector3(0.22, 0.035, 0.19)),
		Detail.part(Vector3(0, 0.21, -0.055), Vector3(0.025, 0.42, 0.025)),
		Detail.part(Vector3(0, 0.42, 0.025), Vector3(0.025, 0.025, 0.19)),
		Detail.part(Vector3(0, 0.39, 0.14), Vector3(0.27, 0.075, 0.19))
	]
	var housing := add_mesh(parent, label, at, parts)
	var face := MeshInstance3D.new()
	face.name = "TaskDiffuser"
	var shape := BoxMesh.new()
	shape.size = Vector3(0.23, 0.008, 0.15)
	face.mesh = shape
	face.position = Vector3(0, 0.348, 0.14)
	face.material_override = DIFFUSER
	housing.add_child(face)

func service_case(body: CSGBox3D) -> void:
	var size := body.size
	var parts: Array[Dictionary] = [Detail.part(Vector3.ZERO, Vector3(size.x, size.y, size.z * 0.9))]
	var span := size.x / 3
	for i in range(3):
		var x := -size.x * 0.5 + span * (i + 0.5)
		parts.append(Detail.part(Vector3(x, 0, 0), Vector3(span - 0.025, size.y - 0.04, size.z - 0.025)))
		parts.append(Detail.part(Vector3(x, size.y * 0.5 - 0.045, 0), Vector3(span - 0.01, 0.07, size.z - 0.01), 1))
		for face: float in [-1, 1]:
			var z := face * (size.z * 0.5 - 0.006)
			parts.append(Detail.part(Vector3(x, 0.12, z), Vector3(0.24, 0.04, 0.012), 1))
			for side: float in [-1, 1]:
				parts.append(Detail.part(Vector3(x + side * span * 0.35, size.y * 0.32, z), Vector3(0.045, 0.09, 0.012), 3))
	var visual := add_mesh(body, "ReplacementVisual", Vector3.ZERO, parts)
	if not AABB(-size / 2, size).grow(0.002).encloses(visual.get_aabb()):
		visual.queue_free()
		return
	body.transparency = 1.0
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func sign_board(at: Vector3, yaw: float, heading: String, destination: String) -> void:
	var plaque := add_mesh(self, heading.to_pascal_case(), at, [
		Detail.part(Vector3.ZERO, Vector3(1.6, 0.48, 0.028)),
		Detail.part(Vector3(-0.73, 0, 0.016), Vector3(0.06, 0.40, 0.007), 3)
	])
	plaque.rotation.y = yaw
	var text := Label3D.new()
	text.name = "Directions"
	text.text = heading + "\n" + destination
	text.font_size = 32
	text.pixel_size = 0.00165
	text.outline_size = 2
	text.modulate = Color(0.89, 0.86, 0.73)
	text.position = Vector3(0.035, 0, 0.019)
	text.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plaque.add_child(text)

func wayfinding(room: GateRoom) -> void:
	sign_board(Vector3(26.82, 1.9, 5), -PI / 2, "28  /  EAST APPROACH", "GATE  <     LIFT / OPS  >")
	sign_board(Vector3(-27.82, 1.9, 6), PI / 2, "28  /  WEST SERVICE", "GATE  <     RETURN LOOP  >")
	sign_board(Vector3(30, 1.9, 10.18), 0, "28  /  EMBARKATION", "LIFT  >    OPS / ARMORY")
	sign_board(Vector3(31, 7.4, 10.18), 0, "27  /  COMMAND", "BRIEFING / OFFICE  <")
	sign_board(Vector3(31, 12.9, 10.18), 0, "26  /  SUPPORT", "STAGING / SUPPLIES  <")
	sign_board(Vector3(23, 7.4, 10.18), 0, "27  /  COMMAND", "OFFICE  <     LIFT  >")
	sign_board(Vector3(-13, 7.4, 8.18), 0, "27  /  OPERATIONS WATCH", "LOCAL CCTV / SECURITY")
	sign_board(Vector3(28.5, 1.9, 45.18), 0, "28  /  GATE DIAGNOSTICS", "ENGINEERING / ROM BENCH")
	sign_board(Vector3(47, 1.9, 28.18), 0, "28  /  ARMORY", "LOADOUT / AMMUNITION")
	sign_board(Vector3(9, 12.9, 10.18), 0, "26  /  STAGING", "EQUIPMENT / SUPPLY CHECK")
	sign_board(Vector3(15, 12.9, 37.82), PI, "26  /  SUPPLY STORAGE", "MEDICAL STORES / SERVICE  >")
	# Preserve the existing node names; change only the local annex description.
	var watch := room.get_node("Level27Complex/SecurityStation/SignSecurity") as Label3D
	watch.text = "LOCAL OPERATIONS WATCH - SUBLEVEL 27"
