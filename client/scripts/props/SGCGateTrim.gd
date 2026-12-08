extends Node3D
## SGC-only dressing: articulated 20-blade Trinium Iris shutter & rim housing.
## Gate and wave snapshots remain the authoritative owners of gate and iris state.

const BLADE_COUNT: int = 20
const APERTURE_RADIUS: float = 2.76
const PIVOT_RADIUS: float = 2.80
const OPEN_PIVOT_ANGLE_RAD: float = -1.04
const CLOSED_PIVOT_ANGLE_RAD: float = -0.15

@onready var gate := get_parent() as StargateRing
@onready var servo := get_node_or_null("../../IrisServoHousing") as IrisServoHousing
@onready var iris := $IrisFace as MeshInstance3D

var blades_root: Node3D = null
var _blade_pivots: Array[Node3D] = []
var _iris_shader_mat: ShaderMaterial = null
var _displayed_closure: float = 0.0


func _ready() -> void:
	# The gate attaches AP-1g in its own _ready, after this child enters.
	_update_rim.call_deferred()
	_ensure_iris_materials_and_blades()
	if gate != null and not gate.iris_state_changed.is_connected(_on_iris_state_changed):
		gate.iris_state_changed.connect(_on_iris_state_changed)
	_displayed_closure = _target_closure()
	_apply_closure(_displayed_closure)


func _on_iris_state_changed(_closed: bool) -> void:
	_apply_closure(_current_closure())


func _update_rim() -> void:
	# The fallback torus already fills this envelope.
	if gate == null:
		return
	$Rim.visible = gate.has_node("CommunityVisual")


func _process(_delta: float) -> void:
	# Snapshots and animations can arrive in any order. Mirror authoritative gate closure smoothly.
	var closure: float = _current_closure()
	if not is_equal_approx(_displayed_closure, closure) or iris.visible != (closure > 0.001):
		_displayed_closure = closure
		_apply_closure(_displayed_closure)


func _is_defense_secured() -> bool:
	return (
		servo != null
		and gate != null
		and servo.is_repaired
		and gate.direction == StargateRing.GateDirection.INBOUND
		and gate.current_state == StargateRing.GateState.ACTIVE
	)


func _target_closure() -> float:
	if gate == null:
		return 0.0
	if _is_defense_secured() or gate.is_iris_closed:
		return 1.0
	return 0.0


func _current_closure() -> float:
	if gate == null:
		return 0.0
	var base: float = clampf(gate.iris_closure, 0.0, 1.0)
	if _is_defense_secured():
		return 1.0
	return base


func _ensure_iris_materials_and_blades() -> void:
	if iris != null:
		iris.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		var mat := iris.get_active_material(0) as ShaderMaterial
		if mat == null and iris.mesh != null and iris.mesh.get_surface_count() > 0:
			mat = iris.mesh.surface_get_material(0) as ShaderMaterial
		if mat != null:
			_iris_shader_mat = mat.duplicate() as ShaderMaterial
			iris.material_override = _iris_shader_mat

	if blades_root == null:
		blades_root = get_node_or_null("IrisBlades") as Node3D
	if blades_root == null:
		blades_root = Node3D.new()
		blades_root.name = "IrisBlades"
		blades_root.position = Vector3(0.0, 0.0, 0.195)
		add_child(blades_root)

	if not _blade_pivots.is_empty() or blades_root.get_child_count() >= BLADE_COUNT:
		if _blade_pivots.is_empty():
			for child: Node in blades_root.get_children():
				if child is Node3D:
					_blade_pivots.append(child as Node3D)
		return

	var blade_mesh := _build_curved_trinium_blade_mesh()
	var mat_even := StandardMaterial3D.new()
	mat_even.albedo_color = Color(0.28, 0.34, 0.39)
	mat_even.metallic = 0.78
	mat_even.roughness = 0.30
	var mat_odd := StandardMaterial3D.new()
	mat_odd.albedo_color = Color(0.24, 0.30, 0.35)
	mat_odd.metallic = 0.80
	mat_odd.roughness = 0.33

	for i: int in range(BLADE_COUNT):
		var mount_angle: float = float(i) * TAU / float(BLADE_COUNT)
		var pivot := Node3D.new()
		pivot.name = "TriniumBladePivot_%02d" % i
		var z_offset: float = 0.008 * float((i % 3) - 1)
		pivot.position = Vector3(cos(mount_angle) * PIVOT_RADIUS, sin(mount_angle) * PIVOT_RADIUS, z_offset)
		pivot.rotation.z = mount_angle + OPEN_PIVOT_ANGLE_RAD

		var blade := MeshInstance3D.new()
		blade.name = "BladeMesh"
		blade.mesh = blade_mesh
		blade.material_override = mat_even if (i % 2 == 0) else mat_odd
		blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		pivot.add_child(blade)
		blades_root.add_child(pivot)
		_blade_pivots.append(pivot)


func _build_curved_trinium_blade_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Sweeping curved Trinium sector blade extending from pivot inward (-x local toward ring center),
	# with heel kept strictly inside the outer Trinium rim casing so closed corners never protrude.
	var half_thick: float = 0.011
	var profile_pts: Array[Vector2] = [
		Vector2(0.06, 0.36),
		Vector2(-0.62, 0.48),
		Vector2(-1.48, 0.42),
		Vector2(-2.28, 0.23),
		Vector2(-2.90, 0.045),
		Vector2(-2.86, -0.13),
		Vector2(-2.12, -0.32),
		Vector2(-1.18, -0.40),
		Vector2(-0.18, -0.28),
	]
	var center_xy := Vector2(-1.38, 0.05)
	var n: int = profile_pts.size()
	for idx: int in range(n):
		var a: Vector2 = profile_pts[idx]
		var b: Vector2 = profile_pts[(idx + 1) % n]
		# Front face (+Z)
		st.set_normal(Vector3.BACK)
		st.add_vertex(Vector3(center_xy.x, center_xy.y, half_thick))
		st.set_normal(Vector3.BACK)
		st.add_vertex(Vector3(a.x, a.y, half_thick))
		st.set_normal(Vector3.BACK)
		st.add_vertex(Vector3(b.x, b.y, half_thick))
		# Rear face (-Z)
		st.set_normal(Vector3.FORWARD)
		st.add_vertex(Vector3(center_xy.x, center_xy.y, -half_thick))
		st.set_normal(Vector3.FORWARD)
		st.add_vertex(Vector3(b.x, b.y, -half_thick))
		st.set_normal(Vector3.FORWARD)
		st.add_vertex(Vector3(a.x, a.y, -half_thick))
		# Perimeter bevel edge
		var edge: Vector2 = (b - a).normalized()
		var edge_n := Vector3(edge.y, -edge.x, 0.0).normalized()
		var fa := Vector3(a.x, a.y, half_thick)
		var fb := Vector3(b.x, b.y, half_thick)
		var ba := Vector3(a.x, a.y, -half_thick)
		var bb := Vector3(b.x, b.y, -half_thick)
		st.set_normal(edge_n)
		st.add_vertex(fa)
		st.add_vertex(ba)
		st.add_vertex(bb)
		st.set_normal(edge_n)
		st.add_vertex(fa)
		st.add_vertex(bb)
		st.add_vertex(fb)
	return st.commit()


func _apply_closure(closure: float) -> void:
	var c: float = clampf(closure, 0.0, 1.0)
	var visible_now: bool = c > 0.001 or _target_closure() > 0.001
	if iris != null:
		iris.visible = visible_now
	if _iris_shader_mat != null:
		_iris_shader_mat.set_shader_parameter("closure_amount", c)
	if blades_root != null:
		blades_root.visible = visible_now
		var eased: float = c * c * (3.0 - 2.0 * c)
		blades_root.rotation.z = lerpf(0.32, 0.0, eased)
		var pivot_swing: float = lerpf(OPEN_PIVOT_ANGLE_RAD, CLOSED_PIVOT_ANGLE_RAD, eased)
		for i: int in range(_blade_pivots.size()):
			var pivot: Node3D = _blade_pivots[i]
			var mount_angle: float = float(i) * TAU / float(BLADE_COUNT)
			pivot.rotation.z = mount_angle + pivot_swing
			# Retract slightly deeper into outer rim when almost completely open
			var radius_shift: float = lerpf(PIVOT_RADIUS + 0.14, PIVOT_RADIUS - 0.04, eased)
			pivot.position.x = cos(mount_angle) * radius_shift
			pivot.position.y = sin(mount_angle) * radius_shift
