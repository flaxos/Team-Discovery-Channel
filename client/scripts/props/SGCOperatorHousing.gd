extends MeshInstance3D
## Cosmetic desk or shallow CRT case. Keep all parent script-facing nodes.

enum Form { DESK, CRT }
@export var form := Form.DESK

const Detail := preload("res://scripts/props/SGCDetailMesh.gd")
const FINISH := preload("res://resources/materials/sgc/rebuild_trim.tres")

func _ready() -> void:
	var original := get_aabb()
	var parts: Array[Dictionary] = []
	if form == Form.DESK:
		parts.append(Detail.part(Vector3(0, 0.405, 0), Vector3(2.6, 0.09, 1.2), 2, Color(0.70, 0.74, 0.78)))
		parts.append(Detail.part(Vector3(0, 0.353, 0.50), Vector3(2.5, 0.035, 0.18), 1))
		parts.append(Detail.part(Vector3(0, -0.05, -0.53), Vector3(2.46, 0.72, 0.08)))
		for side: float in [-1, 1]:
			parts.append(Detail.part(Vector3(side * 1.01, -0.04, 0), Vector3(0.48, 0.73, 1.06)))
			parts.append(Detail.part(Vector3(side * 1.01, -0.41, -0.03), Vector3(0.41, 0.08, 0.94), 1))
			for y: float in [-0.23, -0.01, 0.21]:
				parts.append(Detail.part(Vector3(side * 1.01, y, 0.537), Vector3(0.39, 0.18, 0.012), 2, Color(0.76, 0.79, 0.82)))
				parts.append(Detail.part(Vector3(side * 1.04, y + 0.035, 0.547), Vector3(0.23, 0.04, 0.012), 1))
				parts.append(Detail.part(Vector3(side * 0.88, y - 0.04, 0.548), Vector3(0.025, 0.025, 0.014), 3))
		parts.append(Detail.part(Vector3(0, 0.42, 0.58), Vector3(1.7, 0.018, 0.028), 1))
	else:
		parts.append(Detail.part(Vector3(0, 0, -0.045), Vector3(0.63, 0.48, 0.11)))
		for x: float in [-0.328, 0.328]:
			parts.append(Detail.part(Vector3(x, 0, 0), Vector3(0.034, 0.54, 0.2)))
		for y: float in [-0.25, 0.25]:
			parts.append(Detail.part(Vector3(0, y, 0), Vector3(0.69, 0.04, 0.2)))
		for i in range(5):
			parts.append(Detail.part(Vector3(-0.20 + i * 0.055, -0.25, 0.101), Vector3(0.036, 0.008, 0.008), 1))
		parts.append(Detail.part(Vector3(0.24, -0.248, 0.101), Vector3(0.035, 0.012, 0.008), 3))
		for p in parts:
			if p.band == 0:
				p.band = 2
				p.tint = Color(0.78, 0.81, 0.84)
	var candidate := Detail.build(parts)
	if not original.grow(0.01).encloses(candidate.get_aabb()):
		return
	mesh = candidate
	material_override = FINISH
