class_name SquadCatalog
extends RefCounted
## Native catalogue + one policy for menu, server, armory, actors and previews.
const PATH := "res://resources/squad/catalogue.tres"
const SCHEMA_VERSION := 1
static var _data: SquadCatalogueResource

static func data() -> SquadCatalogueResource:
	if _data == null:
		_data = load(PATH) as SquadCatalogueResource
	return _data

static func team(id: String) -> SGTeamDefinition:
	for entry: SGTeamDefinition in data().teams:
		if entry.id == id:
			return entry
	return null

static func member(id: String) -> OperativeDefinition:
	for entry: OperativeDefinition in data().operatives:
		if entry.id == id:
			return entry
	return null

static func equipment(id: String) -> EquipmentDefinition:
	for entry: EquipmentDefinition in data().equipment:
		if entry.id == id:
			return entry
	return null

static func lock_reason(member_id: String, equipment_id: String, slot: int = -1) -> String:
	var person := member(member_id)
	var item := equipment(equipment_id)
	if person == null or item == null:
		return "Unknown operative or equipment"
	if slot >= 0 and item.slot != slot:
		return "Equipment does not fit this slot"
	for qualification: String in item.requirements:
		if qualification not in person.qualifications:
			return item.requirement_text
	return ""

static func member_slot(member_id: String, index: int) -> Dictionary:
	var person := member(member_id)
	if person == null:
		return {}
	return {"slot_id": index, "member_id": member_id, "primary": person.primary,
		"secondary": person.secondary, "gadgets": Array(person.gadgets)}

static func default_profile(team_id: String = "sg1", variant: String = "classic") -> Dictionary:
	var unit := team(team_id)
	if unit == null:
		unit = team("sg1")
	var members: Array = Array(unit.variants.get(variant, unit.members))
	var slots: Array = []
	for index in range(4):
		slots.append(member_slot(str(members[index]), index))
	return {"schema_version": SCHEMA_VERSION, "team_id": unit.id, "variant": variant,
		"play_slot": 0, "slots": slots}

static func validate_slot(slot: Dictionary) -> PackedStringArray:
	var issues := PackedStringArray()
	var member_id := str(slot.get("member_id", ""))
	if member(member_id) == null:
		issues.append("Unknown operative")
		return issues
	for pair: Array in [["primary", EquipmentDefinition.Slot.PRIMARY], ["secondary", EquipmentDefinition.Slot.SIDEARM]]:
		var reason := lock_reason(member_id, str(slot.get(pair[0], "")), int(pair[1]))
		if not reason.is_empty():
			issues.append(reason)
	var gadgets: Variant = slot.get("gadgets", [])
	if not gadgets is Array or gadgets.size() != 2:
		issues.append("Choose two gadgets")
	else:
		if gadgets[0] == gadgets[1]:
			issues.append("Choose two different gadgets")
		for id: Variant in gadgets:
			var reason := lock_reason(member_id, str(id), EquipmentDefinition.Slot.GADGET)
			if not reason.is_empty():
				issues.append(reason)
	return issues

static func validate_profile(profile: Dictionary) -> PackedStringArray:
	var issues := PackedStringArray()
	if int(profile.get("schema_version", 0)) != SCHEMA_VERSION:
		issues.append("Unsupported squad profile version")
	if team(str(profile.get("team_id", ""))) == null:
		issues.append("Unknown team")
	var slots: Variant = profile.get("slots", [])
	if not slots is Array or slots.size() != 4:
		issues.append("A deployment has four roster slots")
		return issues
	var seen: Array[String] = []
	for index in range(4):
		if not slots[index] is Dictionary:
			issues.append("Invalid roster slot")
			continue
		var slot: Dictionary = slots[index]
		if int(slot.get("slot_id", -1)) != index:
			issues.append("Roster slot identity does not match its position")
		var id := str(slot.get("member_id", ""))
		if id in seen:
			issues.append("An operative cannot occupy two slots")
		seen.append(id)
		issues.append_array(validate_slot(slot))
	if int(profile.get("play_slot", -1)) not in range(4):
		issues.append("Choose an operative to control")
	return issues

static func sanitized(profile: Dictionary) -> Dictionary:
	# Return only authored IDs; discard forged stats, capabilities and resource paths.
	if not validate_profile(profile).is_empty():
		return {}
	var clean := {"schema_version": SCHEMA_VERSION, "team_id": str(profile.team_id),
		"variant": str(profile.get("variant", "classic")), "play_slot": int(profile.play_slot), "slots": []}
	for slot: Dictionary in profile.slots:
		clean.slots.append({"slot_id": int(slot.slot_id), "member_id": str(slot.member_id),
			"primary": str(slot.primary), "secondary": str(slot.secondary), "gadgets": Array(slot.gadgets)})
	return clean

static func repaired(profile: Dictionary) -> Dictionary:
	var base := default_profile(str(profile.get("team_id", "sg1")), str(profile.get("variant", "classic")))
	var used: Array[String] = []
	var source: Variant = profile.get("slots", [])
	for index in range(4):
		var candidate: Dictionary = source[index] if source is Array and index < source.size() and source[index] is Dictionary else {}
		var id := str(candidate.get("member_id", ""))
		if member(id) == null or id in used:
			id = str(base.slots[index].member_id)
			if id in used:
				for person: OperativeDefinition in data().operatives:
					if person.id not in used:
						id = person.id
						break
		var slot := member_slot(id, index)
		for key: String in ["primary", "secondary", "gadgets"]:
			if candidate.has(key):
				var trial := slot.duplicate(true)
				trial[key] = candidate[key]
				if validate_slot(trial).is_empty():
					slot = trial
		base.slots[index] = slot
		used.append(id)
	base.play_slot = clampi(int(profile.get("play_slot", 0)), 0, 3)
	return base
