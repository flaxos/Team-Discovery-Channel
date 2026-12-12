class_name SquadProfileStore
extends RefCounted
const PATH := "user://squad_profiles.cfg"
var path: String
var drafts: Dictionary = {}
var saved: Dictionary = {}
var preferences: Dictionary = {}
var notices := PackedStringArray()
var _preserve_original := false

func _init(save_path: String = PATH) -> void:
	path = save_path

func load_profiles() -> Dictionary:
	var config := ConfigFile.new()
	var result := config.load(path)
	if result != OK:
		_preserve_original = result != ERR_FILE_NOT_FOUND
		if _preserve_original:
			notices.append("Saved squads could not be read; the original file will be preserved.")
		return SquadCatalog.default_profile()
	if int(config.get_value("squads", "version", 0)) != SquadCatalog.SCHEMA_VERSION:
		_preserve_original = true
		notices.append("Unsupported saved squad version; the original file will be preserved.")
		return SquadCatalog.default_profile()
	drafts = _read_profiles(config.get_value("squads", "drafts", {}))
	saved = _read_profiles(config.get_value("squads", "saved", {}))
	var prefs: Variant = config.get_value("squads", "preferences", {})
	preferences = prefs if prefs is Dictionary else {}
	return drafts.get(str(preferences.get("last_team", "sg1")), SquadCatalog.default_profile()).duplicate(true)

func _read_profiles(raw: Variant) -> Dictionary:
	var accepted := {}
	if raw is Dictionary:
		for key: Variant in raw:
			if not raw[key] is Dictionary:
				continue
			var profile: Dictionary = raw[key]
			if not SquadCatalog.validate_profile(profile).is_empty():
				notices.append("Unavailable roster equipment repaired in " + str(key))
				profile = SquadCatalog.repaired(profile)
			accepted[str(key)] = SquadCatalog.sanitized(profile)
	return accepted

func save_draft(profile: Dictionary) -> Error:
	var clean := SquadCatalog.sanitized(profile)
	if clean.is_empty():
		return ERR_INVALID_DATA
	drafts[str(clean.team_id)] = clean
	preferences.last_team = str(clean.team_id)
	return flush()

func save_as(label: String, profile: Dictionary) -> Error:
	var clean := SquadCatalog.sanitized(profile)
	if label.strip_edges().is_empty() or clean.is_empty():
		return ERR_INVALID_DATA
	saved[label.strip_edges()] = clean
	return flush()

func delete_saved(label: String) -> Error:
	saved.erase(label)
	return flush()

func flush() -> Error:
	var absolute := ProjectSettings.globalize_path(path)
	if _preserve_original and FileAccess.file_exists(path):
		var backup := absolute + ".preserved"
		if FileAccess.file_exists(backup):
			return ERR_ALREADY_EXISTS
		var result := DirAccess.copy_absolute(absolute, backup)
		if result != OK:
			return result
		_preserve_original = false
	var config := ConfigFile.new()
	config.set_value("squads", "version", SquadCatalog.SCHEMA_VERSION)
	config.set_value("squads", "drafts", drafts)
	config.set_value("squads", "saved", saved)
	config.set_value("squads", "preferences", preferences)
	var result := config.save(path + ".tmp")
	if result != OK:
		return result
	return DirAccess.rename_absolute(absolute + ".tmp", absolute)
