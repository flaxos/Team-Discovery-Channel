class_name SGCIrisConsole
extends CSGBox3D
## SGC Control Room Mezzanine Iris Control Console.
## Enables opening and closing the Stargate Trinium Iris in non-defense modes
## (UAT, travel, campaign) with server-authoritative replicated iris state.

const SGCDialingConsoleScript = preload("res://scripts/props/SGCDialingConsole.gd")

@export var gate_path: NodePath = NodePath("../../../Stargate")
@export var dialing_console_path: NodePath = NodePath("../SGCDialingConsole")

var target_stargate: StargateRing = null
var dialing_console: SGCDialingConsoleScript = null
var prompt_label: Label3D = null
var indicator_light: OmniLight3D = null
var _last_closed: bool = false
var _last_manual_allowed: bool = false


func _ready() -> void:
	add_to_group(&"interactable")
	add_to_group(&"sgc_iris_console")
	target_stargate = get_node_or_null(gate_path) as StargateRing
	if target_stargate == null:
		target_stargate = MissionWorld.find(self, "Stargate") as StargateRing
	dialing_console = get_node_or_null(dialing_console_path) as SGCDialingConsoleScript
	if dialing_console == null:
		dialing_console = MissionWorld.find(self, "SGCDialingConsole") as SGCDialingConsoleScript

	prompt_label = Label3D.new()
	prompt_label.name = "IrisPromptLabel"
	prompt_label.position = Vector3(0.0, 1.15, 0.0)
	prompt_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	prompt_label.font_size = 20
	prompt_label.outline_size = 4
	add_child(prompt_label)

	indicator_light = OmniLight3D.new()
	indicator_light.name = "IrisIndicatorLight"
	indicator_light.position = Vector3(0.0, 0.85, 0.0)
	indicator_light.omni_range = 3.5
	indicator_light.light_energy = 1.2
	add_child(indicator_light)

	if target_stargate != null and not target_stargate.iris_state_changed.is_connected(_on_iris_state_changed):
		target_stargate.iris_state_changed.connect(_on_iris_state_changed)
	_refresh_visuals()


func _process(_delta: float) -> void:
	var allowed: bool = can_operate_iris()
	var closed: bool = target_stargate != null and target_stargate.is_iris_closed
	if allowed != _last_manual_allowed or closed != _last_closed:
		_refresh_visuals()


func can_operate_iris() -> bool:
	if target_stargate == null:
		return false
	if dialing_console != null:
		return dialing_console.can_toggle_manual_iris()
	var world: Node = MissionWorld.of(self)
	var manager: Node = world.get_node_or_null("WaveManager") if world != null else null
	return manager == null or not bool(manager.get(&"hostile_gate_activation_enabled"))


func interact(player: Node = null) -> bool:
	var operative := player as PlayerController3D
	if operative == null:
		return false
	if global_position.distance_to(operative.global_position) > 3.6:
		return false
	if dialing_console != null:
		return dialing_console.request_toggle_iris(operative)
	if not can_operate_iris():
		return false
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		request_toggle_iris.rpc_id(1)
		return true
	return target_stargate.toggle_iris()


@rpc("any_peer", "call_local", "reliable")
func request_toggle_iris() -> void:
	if not multiplayer.is_server() or not can_operate_iris():
		return
	target_stargate.toggle_iris()


func _on_iris_state_changed(_closed: bool) -> void:
	_refresh_visuals()


func _refresh_visuals() -> void:
	var allowed: bool = can_operate_iris()
	var closed: bool = target_stargate != null and target_stargate.is_iris_closed
	_last_manual_allowed = allowed
	_last_closed = closed
	if prompt_label != null:
		var bindings: Node = get_node_or_null("/root/KeybindingManager")
		if not allowed:
			prompt_label.text = "IRIS CONTROL: DEFENSE OVERRIDE LOCKED"
			prompt_label.modulate = Color(1.0, 0.45, 0.35)
		elif closed:
			var label := "[E] OPEN SGC IRIS (CLOSED)"
			prompt_label.text = bindings.format_prompt(label) if bindings != null else label
			prompt_label.modulate = Color(1.0, 0.72, 0.25)
		else:
			var label := "[E] CLOSE SGC IRIS (OPEN)"
			prompt_label.text = bindings.format_prompt(label) if bindings != null else label
			prompt_label.modulate = Color(0.35, 0.95, 0.55)
	if indicator_light != null:
		if not allowed:
			indicator_light.light_color = Color(1.0, 0.25, 0.15)
		elif closed:
			indicator_light.light_color = Color(1.0, 0.55, 0.1)
		else:
			indicator_light.light_color = Color(0.2, 0.9, 0.45)
