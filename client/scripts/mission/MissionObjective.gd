class_name MissionObjective
extends Resource
## Data-driven mission step anchored to a generated room marker or prop attachment.

@export var id: StringName
@export_enum("reach", "interact", "extract", "rescue_contact", "destructible") var kind: String = "reach"
@export var room: StringName
@export var marker: StringName
@export var attachment: StringName
@export var radius: float = 3.0
@export var initially_enabled: bool = true
@export var require_survivor: bool = false
@export var max_hull: float = 250.0
@export var allow_c4_instant: bool = true
@export var text: String
@export var prompt: String = "USE CONSOLE"
