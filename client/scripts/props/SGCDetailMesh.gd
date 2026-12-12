extends RefCounted
## Native, original cosmetic geometry. Dimensions are metres; no physics nodes.

static func build(parts: Array[Dictionary], atlas: bool = true) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cube := BoxMesh.new().get_mesh_arrays()
	for part in parts:
		var basis: Basis = part.get("basis", Basis.IDENTITY)
		var center: Vector3 = part.position
		var size: Vector3 = part.size
		var tint: Color = part.get("tint", Color.WHITE)
		var band: float = float(part.get("band", 0))
		for index: int in cube[Mesh.ARRAY_INDEX]:
			var uv: Vector2 = cube[Mesh.ARRAY_TEX_UV][index]
			if atlas:
				# Four horizontal bands, inset to avoid neighbouring mip colours.
				uv = Vector2(0.02 + uv.x * 0.96, band * 0.25 + 0.015 + uv.y * 0.22)
			surface.set_uv(uv)
			surface.set_normal(basis * cube[Mesh.ARRAY_NORMAL][index])
			surface.set_color(tint)
			surface.add_vertex(center + basis * (cube[Mesh.ARRAY_VERTEX][index] * size))
	surface.index()
	surface.generate_tangents()
	return surface.commit()

static func part(at: Vector3, size: Vector3, band: int = 0, tint: Color = Color.WHITE) -> Dictionary:
	return {"position": at, "size": size, "band": band, "tint": tint}
