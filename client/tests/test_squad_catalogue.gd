extends SceneTree
var failed := false

func _init() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error(message)

func run() -> void:
	var catalogue := SquadCatalog.data()
	check(catalogue != null and catalogue.teams.size() == 23, "23 researched designations are available")
	var previous := 0
	for unit: SGTeamDefinition in catalogue.teams:
		check(unit.number > previous, "Team picker is numerically sorted")
		previous = unit.number
		var profile := SquadCatalog.default_profile(unit.id)
		check(SquadCatalog.validate_profile(profile).is_empty(), "Team defaults are deployable: " + unit.id)
		for variant: String in unit.variants:
			check(SquadCatalog.validate_profile(SquadCatalog.default_profile(unit.id, variant)).is_empty(), "Era roster is deployable")
	check(SquadCatalog.team("sg23") == null and SquadCatalog.team("sg24") == null, "Unsupported designations are not invented")
	var mixed := SquadCatalog.default_profile()
	var heavy_id := "sg3_heavy_2"
	mixed.slots[2] = SquadCatalog.member_slot(heavy_id, 2)
	check(SquadCatalog.validate_profile(mixed).is_empty(), "Borrowed Marine retains his own qualification in SG-1")
	check(not SquadCatalog.lock_reason("oneill", "m249").is_empty(), "Changing team label cannot train O'Neill as a Marine heavy")
	check(not SquadCatalog.lock_reason("sg3_leader_1", "m249").is_empty(), "SG-3 alone does not grant every Marine a SAW")
	check(SquadCatalog.lock_reason(heavy_id, "m249").is_empty(), "Qualified Marine carries SAW")
	check(SquadCatalog.lock_reason("tealc", "staff_weapon").is_empty(), "Teal'c has staff qualification")
	check(not SquadCatalog.lock_reason("carter", "staff_weapon").is_empty(), "Carter cannot equip staff through UI or payload")
	check(SquadCatalog.lock_reason("sg2_recon_2", "zat").is_empty(), "Selected SG-2 training is explicit TDC doctrine")
	check(not SquadCatalog.lock_reason("sg2_medic_4", "zat").is_empty(), "Other SG-2 roles do not inherit training")
	var duplicate := SquadCatalog.default_profile()
	duplicate.slots[1] = SquadCatalog.member_slot("oneill", 1)
	check(not SquadCatalog.validate_profile(duplicate).is_empty(), "One character cannot occupy two slots")
	var forged := SquadCatalog.default_profile()
	forged.slots[0].primary = "staff_weapon"
	forged.slots[0].qualifications = ["jaffa_weapons"]
	check(SquadCatalog.sanitized(forged).is_empty(), "Forged qualifications cannot authorize an item")
	forged = SquadCatalog.default_profile()
	forged.slots[0].health = 999999
	check(not SquadCatalog.sanitized(forged).slots[0].has("health"), "Untrusted runtime stats are discarded")
	var repaired := SquadCatalog.repaired({"team_id": "sg3", "slots": [{"member_id": "removed_person"}]})
	check(SquadCatalog.validate_profile(repaired).is_empty() and repaired.slots[0].member_id == "sg3_leader_1", "Repair uses the authored team roster")
	check(SquadCatalog.member("carter").role == "Science / engineering", "Carter is not described as the archaeologist")
	check(SquadCatalog.member("jackson").role == "Archaeology / linguistics", "Jackson owns his actual specialization")
	if failed:
		quit(1)
	else:
		print("PASS native squad catalogue, era presets, mixed detachments and server equipment policy")
		quit(0)
