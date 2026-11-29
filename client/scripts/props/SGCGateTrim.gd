extends Node3D
## SGC-only dressing. Gate and wave snapshots remain the owners of gate and iris state.

@onready var gate := get_parent() as StargateRing
@onready var servo := get_node_or_null("../../IrisServoHousing") as IrisServoHousing
@onready var iris := $IrisFace as MeshInstance3D


func _ready() -> void:
	# The gate attaches AP-1g in its own _ready, after this child enters.
	_update_rim.call_deferred()
	if gate != null and not gate.iris_state_changed.is_connected(_on_iris_state_changed):
		gate.iris_state_changed.connect(_on_iris_state_changed)
	_update_iris()


func _on_iris_state_changed(_closed: bool) -> void:
	_update_iris()


func _update_rim() -> void:
	# The fallback torus already fills this envelope.
	if gate == null:
		return
	$Rim.visible = gate.has_node("CommunityVisual")


func _process(_delta: float) -> void:
	# Snapshots can arrive in either order. Derive presentation from the current pair.
	_update_iris()


func _update_iris() -> void:
	if iris == null:
		return
	var defense_secured: bool = (
		servo != null
		and gate != null
		and servo.is_repaired
		and gate.direction == StargateRing.GateDirection.INBOUND
		and gate.current_state == StargateRing.GateState.ACTIVE
	)
	iris.visible = gate != null and (gate.is_iris_closed or defense_secured)
