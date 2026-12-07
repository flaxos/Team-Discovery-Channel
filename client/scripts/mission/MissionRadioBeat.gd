class_name MissionRadioBeat
extends Resource
## Non-blocking show-like HUD radio comms beat triggered by MissionEvents (D-011 compliant).

@export var id: StringName
@export var speaker: String = "SGC COMMAND"
@export_multiline var text: String = ""
@export_range(1.0, 20.0, 0.25) var duration_seconds: float = 4.5
@export var priority: int = 0
