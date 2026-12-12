extends MeshInstance3D
## A complete opaque core and inset bays, wholly inside each authoritative slot.
## Both wall faces are finished. Original body, collisions and portals remain.

const Detail := preload("res://scripts/props/SGCDetailMesh.gd")
const CONCRETE := preload("res://resources/materials/sgc/embarkation_wall.tres")

func fit_to_slot(size: Vector3) -> void:
	var along_x := size.x >= size.z
	var width := size.x if along_x else size.z
	var depth := size.z if along_x else size.x
	var parts: Array[Dictionary] = []
	# The continuous core closes the entire face; end piers cover corner joins.
	parts.append(Detail.part(Vector3.ZERO, Vector3(width, size.y, depth * 0.66)))
	var pier := minf(0.22, width * 0.18)
	var bays := maxi(1, ceili(width / 4.0))
	for i in range(bays + 1):
		var x := lerpf(-width * 0.5 + pier * 0.5, width * 0.5 - pier * 0.5, float(i) / bays)
		parts.append(Detail.part(Vector3(x, 0, 0), Vector3(pier, size.y, depth), 0, Color(0.52, 0.53, 0.52)))
	var rail := minf(0.14, size.y * 0.15)
	for y: float in [-size.y * 0.5 + rail * 0.5, size.y * 0.5 - rail * 0.5]:
		parts.append(Detail.part(Vector3(0, y, 0), Vector3(width, rail, depth), 0, Color(0.40, 0.42, 0.42)))
	# Recessed cast joints, rather than thin protruding rails that sparkle at range.
	var rows := maxi(1, ceili(size.y / 2.4))
	var row_height := (size.y - rail * 2) / rows
	for bay in range(bays):
		var left := lerpf(-width * 0.5 + pier * 0.5, width * 0.5 - pier * 0.5, float(bay) / bays) + pier * 0.5
		var right := lerpf(-width * 0.5 + pier * 0.5, width * 0.5 - pier * 0.5, float(bay + 1) / bays) - pier * 0.5
		for row in range(rows):
			var y := -size.y * 0.5 + rail + row_height * (row + 0.5)
			parts.append(Detail.part(Vector3((left + right) * 0.5, y, 0),
				Vector3(maxf(0.001, right - left), maxf(0.01, row_height - 0.035), depth * 0.72)))
	if not along_x:
		for p in parts:
			p.position = Vector3(p.position.z, p.position.y, p.position.x)
			p.size = Vector3(p.size.z, p.size.y, p.size.x)
	mesh = Detail.build(parts, false)
	material_override = CONCRETE
