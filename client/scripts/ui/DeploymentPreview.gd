extends SubViewportContainer
## Four pooled rigs in an isolated cosmetic world, with a freely inspectable kit.
const PreviewOperative := preload("res://scripts/squad/SquadPreviewOperative.gd")
var viewport: SubViewport
var stage: Node3D
var camera: Camera3D
var rigs: Array[Node3D] = []
var focus := -1
var selected_slot := 0
var angle := 0.0
var sidearm := false
var _profile: Dictionary = {}
var drag := false

func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(960, 600)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	stage = Node3D.new()
	viewport.add_child(stage)
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("171e23")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("a1b6c4")
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.environment = env
	stage.add_child(environment)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-40, -35, 0)
	key.light_color = Color("ffe6c5")
	key.light_energy = 1.8
	key.shadow_enabled = true
	stage.add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(0, 2.7, -3)
	rim.light_color = Color("74a5b8")
	rim.omni_range = 10
	rim.light_energy = 5.0
	stage.add_child(rim)
	var floor_mesh := MeshInstance3D.new()
	var floor_shape := CylinderMesh.new()
	floor_shape.top_radius = 4.5
	floor_shape.bottom_radius = 4.5
	floor_shape.height = 0.1
	floor_mesh.mesh = floor_shape
	floor_mesh.position.y = -0.08
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("363d40")
	mat.roughness = 0.85
	floor_mesh.material_override = mat
	stage.add_child(floor_mesh)
	for i in range(4):
		var rig := PreviewOperative.new()
		rig.name = "PreviewSlot%d" % i
		rig.position = Vector3((1.5 - float(i)) * 1.35, 0, 0)
		stage.add_child(rig)
		rigs.append(rig)
	camera = Camera3D.new()
	camera.fov = 34
	stage.add_child(camera)
	camera.current = true
	_update_camera()
	if not _profile.is_empty(): set_profile(_profile)

func set_profile(profile: Dictionary, selected_index: int = -1) -> void:
	if selected_index >= 0: selected_slot = selected_index
	_profile = profile.duplicate(true)
	if rigs.size() != 4: return
	for i in range(4): rigs[i].call("configure", profile.slots[i], sidearm if i == selected_slot else false)
	if inspection >= 0: inspect_item(inspection)

func select_slot(index: int) -> void:
	focus = index
	if index >= 0: selected_slot = index
	_update_camera()
	if not _profile.is_empty(): set_profile(_profile)

func set_sidearm(value: bool) -> void:
	sidearm = value
	if focus < 0: focus = selected_slot
	_update_camera()
	if not _profile.is_empty(): set_profile(_profile)

func rotate_view(amount: float) -> void:
	angle += amount
	_update_camera()

func _update_camera() -> void:
	if camera == null: return
	var point := Vector3((1.5 - float(focus)) * 1.35 if focus >= 0 else 0.0, 0.95, 0)
	var radius := 4.4 if focus >= 0 else 5.9
	if inspection >= 0 and inspected != null:
		point = inspection_target
		radius = inspection_radius
	camera.position = point + Vector3(sin(angle) * radius, 0.5, -cos(angle) * radius)
	camera.look_at(point)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		drag = event.pressed
	if event is InputEventMouseMotion and drag: rotate_view(-event.relative.x * 0.009)

var inspected: Node3D
var inspection := -1
var inspected_id := ""
var inspection_target := Vector3.ZERO
var inspection_radius := 1.0

func inspect_item(index: int) -> void:
	inspection = index
	if inspected != null:
		inspected.free()
		inspected = null
	for rig: Node3D in rigs: rig.visible = index < 0
	if index < 0:
		_update_camera()
		return
	if _profile.is_empty(): return
	var slot: Dictionary = _profile.slots[selected_slot]
	var id := str(slot.primary if index == 0 else (slot.secondary if index == 1 else slot.gadgets[index - 2]))
	inspected_id = id
	inspected = WeaponBase.create_visual(id) if index < 2 else EquipmentPreview.create(id)
	stage.add_child(inspected)
	var bounds := AABB()
	var first := true
	for node: Node in inspected.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null: continue
		var box := mesh.global_transform * mesh.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	inspection_target = bounds.get_center()
	inspection_radius = maxf(0.45, bounds.size.length() * 1.8)
	_update_camera()
