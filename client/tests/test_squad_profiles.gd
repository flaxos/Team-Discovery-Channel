extends SceneTree
var failed := false

func _init() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error(message)

func run() -> void:
	var path := "user://squad_profile_test.cfg"
	for suffix: String in ["", ".tmp", ".preserved"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	var store := SquadProfileStore.new(path)
	check(store.load_profiles().team_id == "sg1", "First launch loads SG-1")
	var draft := SquadCatalog.default_profile("sg3")
	draft.play_slot = 1
	draft.slots[1].gadgets = ["turret", "shield"]
	check(store.save_draft(draft) == OK and store.save_as("Heavy rescue", draft) == OK, "Draft and named roster write to disk")
	var reopened := SquadProfileStore.new(path)
	var restored := reopened.load_profiles()
	check(restored == draft and reopened.saved["Heavy rescue"] == draft, "Fresh store restores exact selection, gear and controlled slot")
	check(reopened.save_draft(SquadCatalog.default_profile("sg7")) == OK, "Switching teams saves another draft")
	check(reopened.drafts.sg3 == draft, "Previous team draft is preserved")
	check(reopened.delete_saved("Heavy rescue") == OK and not reopened.saved.has("Heavy rescue"), "Deleting a named copy does not delete team draft")
	var config := ConfigFile.new()
	config.load(path)
	var damaged: Dictionary = config.get_value("squads", "drafts")
	damaged.sg3.slots[1].primary = "removed_weapon"
	config.set_value("squads", "drafts", damaged)
	config.save(path)
	var repair := SquadProfileStore.new(path)
	repair.load_profiles()
	check(repair.drafts.sg3.slots[1].primary == "m249" and not repair.notices.is_empty(), "Unavailable equipment is repaired with a visible notice")
	var original := "unreadable squad data\n"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(original)
	file.close()
	var bad := SquadProfileStore.new(path)
	bad.load_profiles()
	check(bad.save_draft(SquadCatalog.default_profile()) == OK, "Corrupt profile can recover")
	check(FileAccess.get_file_as_string(path + ".preserved") == original, "Original corrupt data is preserved before replacement")
	for suffix: String in ["", ".tmp", ".preserved"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if failed:
		quit(1)
	else:
		print("PASS saved team drafts, named rosters, exact reload and protected recovery")
		quit(0)
