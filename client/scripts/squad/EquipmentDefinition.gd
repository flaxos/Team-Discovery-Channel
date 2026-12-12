class_name EquipmentDefinition
extends Resource
enum Slot { PRIMARY, SIDEARM, GADGET }
@export var id: String = ""
@export var label: String = ""
@export var slot: Slot = Slot.PRIMARY
@export var requirements: PackedStringArray = []
@export var requirement_text: String = "Standard field equipment"
