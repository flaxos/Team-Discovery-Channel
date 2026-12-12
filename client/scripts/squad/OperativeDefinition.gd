class_name OperativeDefinition
extends Resource
## Qualifications belong to this trusted member, never to a client-supplied team name.
@export var id: String = ""
@export var label: String = ""
@export var team_id: String = ""
@export var role: String = ""
@export var description: String = ""
@export var archetype: String = "oneill_recon"
@export var qualifications: PackedStringArray = []
@export var primary: String = "p90"
@export var secondary: String = "m9"
@export var gadgets: PackedStringArray = ["smoke", "shield"]
@export var named_character: bool = false
