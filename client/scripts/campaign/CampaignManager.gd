class_name SGCCampaignManager
extends Node
## Central manager for multi-stage operational campaigns (Milestones CA-1 & CA-2).
## Tracks active campaign progression, difficulty tier, deterministic run seed,
## operational mutators, stage variants, tactical ratings, career records,
## squad inventory carryover, and host-authoritative persistence (Decision D-007).

signal campaign_started(campaign_id: String)
signal campaign_stage_advanced(stage_index: int, stage_data: Dictionary)
signal campaign_completed_event(summary: Dictionary)
signal campaign_reset_event()
signal campaign_state_synced()

const DEFAULT_SAVE_PATH: String = "user://campaign_save.json"
const DEFAULT_RECORDS_PATH: String = "user://campaign_records.json"
const CANONICAL_CAMPAIGN_PATH: String = "res://resources/campaigns/operation_hatak_strike.tres"
const DOMINION_CAMPAIGN_PATH: String = "res://resources/campaigns/operation_goauld_dominion.tres"
const CAMPAIGN_PATHS: Dictionary = {
	"operation_hatak_strike": CANONICAL_CAMPAIGN_PATH,
	"operation_goauld_dominion": DOMINION_CAMPAIGN_PATH
}


static func resolve_campaign_definition(campaign_id: String) -> CampaignDefinition:
	var cid: String = campaign_id.strip_edges()
	var path: String = str(CAMPAIGN_PATHS.get(cid, CANONICAL_CAMPAIGN_PATH))
	return load(path) as CampaignDefinition

var active_campaign: CampaignDefinition = null
var is_campaign_active: bool = false
var current_stage_index: int = 0
var stage_history: Array[Dictionary] = []
var squad_carryover: Dictionary = {}
var campaign_completed: bool = false

# CA-2 variation, difficulty tiers, and career persistence
var campaign_difficulty: int = SGCNetworkManager.DIFFICULTY_EASY
var run_seed: int = 0
var active_modifiers: Array[String] = []
var stage_variants: Dictionary = {}
var career_records: Dictionary = {}
var discovered_facts: Dictionary = {}
var stage_retries: Dictionary = {}
var compact_recap_confirmed: bool = false


func _ready() -> void:
	# Connect to peer connection events to sync campaign state to new joiners
	multiplayer.peer_connected.connect(_on_peer_connected)
	load_records()


func _on_peer_connected(peer_id: int) -> void:
	if multiplayer.is_server() and is_campaign_active:
		sync_campaign_state.rpc_id(peer_id, get_state_snapshot())


func sync_to_peer(peer_id: int) -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server() and is_campaign_active:
		sync_campaign_state.rpc_id(peer_id, get_state_snapshot())


func _is_client_blocked() -> bool:
	return multiplayer.has_multiplayer_peer() and not multiplayer.is_server()


func _roll_run_seed() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return rng.randi_range(100000, 9999999)


func _rebuild_stage_variants() -> void:
	stage_variants.clear()
	if active_campaign == null:
		return
	for i: int in range(active_campaign.stage_count()):
		var stage: Dictionary = active_campaign.get_stage(i)
		var avail: Array = stage.get("objective_variants", [])
		stage_variants[str(i)] = MissionDifficulty.build_stage_variant(
			run_seed, i, campaign_difficulty, avail
		)


func start_campaign(
	def: CampaignDefinition = null,
	difficulty: int = -1,
	seed_override: int = 0,
	modifiers: Array = []
) -> void:
	if _is_client_blocked():
		push_warning("CampaignManager: Only server can start a campaign.")
		return

	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if def == null:
		var chosen_cid: String = net.selected_campaign_id if net != null else "operation_hatak_strike"
		def = resolve_campaign_definition(chosen_cid)
	if def == null:
		push_error("CampaignManager: Failed to load campaign definition.")
		return

	var errors := def.validate()
	if not errors.is_empty():
		push_error("CampaignManager: Campaign validation failed: %s" % str(errors))
		return

	var resolved_tier: int = campaign_difficulty
	if difficulty >= 0:
		resolved_tier = MissionDifficulty.clamp_tier(difficulty)
	elif net != null:
		resolved_tier = MissionDifficulty.clamp_tier(net.mission_difficulty)
	else:
		resolved_tier = MissionDifficulty.TIER_EASY

	var resolved_seed: int = seed_override
	if resolved_seed <= 0 and net != null and net.run_seed > 0:
		resolved_seed = net.run_seed
	if resolved_seed <= 0:
		resolved_seed = _roll_run_seed()

	var resolved_mods: Array[String] = []
	if not modifiers.is_empty():
		resolved_mods = MissionDifficulty.sanitize_modifiers(modifiers)
	elif net != null and not net.selected_modifiers.is_empty():
		resolved_mods = MissionDifficulty.sanitize_modifiers(net.selected_modifiers)

	active_campaign = def
	is_campaign_active = true
	current_stage_index = 0
	stage_history.clear()
	squad_carryover.clear()
	discovered_facts.clear()
	stage_retries.clear()
	compact_recap_confirmed = false
	campaign_completed = false
	campaign_difficulty = resolved_tier
	run_seed = resolved_seed
	active_modifiers = resolved_mods
	_rebuild_stage_variants()

	var current_mission_id := get_current_mission_id()
	if net != null and not net.mission_started:
		if net.selected_mission_id != SGCNetworkManager.MISSION_DOMINION_CAMPAIGN:
			net.set_mission(SGCNetworkManager.MISSION_CAMPAIGN_OPERATION)
		net.set_campaign_id(active_campaign.campaign_id)
		net.set_mission_difficulty(campaign_difficulty)
		net.set_run_variation(run_seed, active_modifiers)

	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		sync_campaign_state.rpc(get_state_snapshot())
	campaign_started.emit(active_campaign.campaign_id)
	save_to_disk()
	print("CampaignManager: Started campaign '%s' (%s) [Tier=%s, Seed=%d], stage 0: %s" % [
		active_campaign.campaign_id,
		active_campaign.title,
		MissionDifficulty.tier_name(campaign_difficulty),
		run_seed,
		current_mission_id
	])


func replay_campaign(
	difficulty: int = -1,
	seed_override: int = 0,
	modifiers: Array = []
) -> void:
	if _is_client_blocked():
		push_warning("CampaignManager: Only server can replay a campaign.")
		return
	var next_def: CampaignDefinition = active_campaign
	var target_tier: int = difficulty if difficulty >= 0 else campaign_difficulty
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and not net.mission_started:
		net.run_seed = seed_override if seed_override > 0 else 0
	start_campaign(next_def, target_tier, seed_override, modifiers)


func set_campaign_difficulty(tier: int) -> bool:
	if _is_client_blocked():
		return false
	if tier < MissionDifficulty.TIER_EASY or tier > MissionDifficulty.TIER_HARD:
		return false
	campaign_difficulty = tier
	if active_campaign != null and is_campaign_active:
		_rebuild_stage_variants()
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and not net.mission_started:
		net.set_mission_difficulty(campaign_difficulty)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		sync_campaign_state.rpc(get_state_snapshot())
	save_to_disk()
	campaign_state_synced.emit()
	return true


func set_campaign_modifiers(modifiers: Array) -> bool:
	if _is_client_blocked():
		return false
	active_modifiers = MissionDifficulty.sanitize_modifiers(modifiers)
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and not net.mission_started:
		net.set_run_variation(run_seed, active_modifiers)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		sync_campaign_state.rpc(get_state_snapshot())
	save_to_disk()
	campaign_state_synced.emit()
	return true


func set_run_seed(seed_value: int) -> bool:
	if _is_client_blocked() or seed_value <= 0:
		return false
	run_seed = seed_value
	if active_campaign != null and is_campaign_active:
		_rebuild_stage_variants()
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and not net.mission_started:
		net.set_run_variation(run_seed, active_modifiers)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		sync_campaign_state.rpc(get_state_snapshot())
	save_to_disk()
	campaign_state_synced.emit()
	return true


func get_current_stage() -> Dictionary:
	if active_campaign == null or not is_campaign_active:
		return {}
	return active_campaign.get_stage(current_stage_index)


func get_current_mission_id() -> String:
	var stage := get_current_stage()
	return stage.get("mission_id", "")


func get_current_chevron_sequence() -> Array:
	var stage := get_current_stage()
	return stage.get("chevron_sequence", [])


func get_stage_variant(index: int = -1) -> Dictionary:
	var idx: int = current_stage_index if index < 0 else index
	var key: String = str(idx)
	if stage_variants.has(key) and stage_variants[key] is Dictionary:
		return stage_variants[key] as Dictionary
	return {}


func _has_winning_stage_record(stage_idx: int) -> bool:
	for record_v: Variant in stage_history:
		if record_v is Dictionary:
			var rec: Dictionary = record_v as Dictionary
			if int(rec.get("stage_index", -1)) == stage_idx and bool(rec.get("victory", false)):
				return true
	return false


func record_stage_completion(debrief: Dictionary, victory: bool, captured_states: Dictionary) -> Dictionary:
	if _is_client_blocked():
		return {}
	if not is_campaign_active or active_campaign == null:
		return {}
	if campaign_completed:
		return get_campaign_summary()
	if victory and _has_winning_stage_record(current_stage_index):
		return get_campaign_summary()

	var current_stage := get_current_stage()
	var debrief_copy: Dictionary = debrief.duplicate(true)
	var stealth_str: String = str(debrief_copy.get("stealth", ""))
	if stealth_str.is_empty():
		var status_str: String = str(debrief_copy.get("status", ""))
		if "ALARM RAISED" in status_str:
			stealth_str = "ALARM RAISED"
		elif "SPOTTED" in status_str:
			stealth_str = "SPOTTED, NO ALARM"
		else:
			stealth_str = "UNDETECTED"
	var lost_count: int = maxi(0, int(debrief_copy.get("lost_count", 0)))
	var stage_rating: String = MissionDifficulty.compute_stage_rating(
		victory, stealth_str, lost_count, campaign_difficulty, active_modifiers
	)
	debrief_copy["stealth"] = stealth_str
	debrief_copy["lost_count"] = lost_count
	debrief_copy["rating"] = stage_rating

	var pacing_v: Variant = debrief_copy.get("pacing", {})
	var pacing_dict: Dictionary = (pacing_v as Dictionary).duplicate(true) if pacing_v is Dictionary else {}
	var raw_opt_list: Variant = debrief_copy.get("optional_discoveries", [])
	var recorded_opt_ids: Array[String] = []
	if raw_opt_list is Array:
		for item_v: Variant in (raw_opt_list as Array):
			if item_v is Dictionary:
				var item_d: Dictionary = item_v as Dictionary
				var fid: String = str(item_d.get("id", "")).strip_edges()
				if not fid.is_empty():
					recorded_opt_ids.append(fid)
					if victory:
						record_optional_discovery(
							fid,
							str(item_d.get("title", fid)),
							str(item_d.get("payoff", "")),
							current_stage_index,
							false
						)

	var record := {
		"stage_index": current_stage_index,
		"stage_id": current_stage.get("stage_id", ""),
		"stage_title": current_stage.get("stage_title", ""),
		"mission_id": current_stage.get("mission_id", ""),
		"victory": victory,
		"difficulty": campaign_difficulty,
		"rating": stage_rating,
		"variant": get_stage_variant(current_stage_index),
		"pacing": pacing_dict,
		"optional_discoveries": recorded_opt_ids,
		"debrief": debrief_copy,
		"timestamp": Time.get_unix_time_from_system()
	}
	stage_history.append(record)

	var summary: Dictionary = {}
	if not victory:
		var retry_key: String = str(current_stage_index)
		stage_retries[retry_key] = int(stage_retries.get(retry_key, 0)) + 1
	else:
		squad_carryover = captured_states.duplicate(true)
		if current_stage_index + 1 >= active_campaign.stage_count():
			campaign_completed = true
			summary = get_campaign_summary()
			_record_career_completion(summary)
			save_records()
			campaign_completed_event.emit(summary)
			print("CampaignManager: CAMPAIGN COMPLETED! Grade %s (%s), all %d stages successful." % [
				str(summary.get("rating", "A")),
				str(summary.get("challenge_summary", MissionDifficulty.tier_name(campaign_difficulty).to_upper())),
				active_campaign.stage_count()
			])

	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		sync_campaign_state.rpc(get_state_snapshot())
	save_to_disk()
	return summary if not summary.is_empty() else get_campaign_summary()


func can_advance_current_stage() -> bool:
	if not is_campaign_active or active_campaign == null or campaign_completed:
		return false
	if current_stage_index + 1 >= active_campaign.stage_count():
		return false
	return _has_winning_stage_record(current_stage_index)


func advance_to_next_stage() -> bool:
	if _is_client_blocked():
		push_warning("CampaignManager: Only server can advance campaign stage.")
		return false
	if not is_campaign_active or active_campaign == null or campaign_completed:
		return false

	if current_stage_index + 1 >= active_campaign.stage_count():
		return false

	current_stage_index += 1
	compact_recap_confirmed = false
	var next_stage := get_current_stage()
	var next_mission_id := str(next_stage.get("mission_id", ""))

	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and not net.mission_started:
		if net.selected_mission_id != SGCNetworkManager.MISSION_DOMINION_CAMPAIGN:
			net.set_mission(SGCNetworkManager.MISSION_CAMPAIGN_OPERATION)
		net.set_campaign_id(active_campaign.campaign_id)

	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		sync_campaign_state.rpc(get_state_snapshot())

	campaign_stage_advanced.emit(current_stage_index, next_stage)
	save_to_disk()
	print("CampaignManager: Advanced to stage %d: %s (%s)" % [
		current_stage_index, next_stage.get("stage_title", ""), next_mission_id
	])
	return true


func deactivate_without_deleting_save() -> void:
	if _is_client_blocked():
		return
	if not is_campaign_active:
		return
	is_campaign_active = false
	current_stage_index = 0
	stage_history.clear()
	squad_carryover.clear()
	discovered_facts.clear()
	stage_retries.clear()
	compact_recap_confirmed = false
	campaign_completed = false
	active_campaign = null
	campaign_difficulty = SGCNetworkManager.DIFFICULTY_EASY
	run_seed = 0
	active_modifiers.clear()
	stage_variants.clear()
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		sync_campaign_state.rpc(get_state_snapshot())
	campaign_reset_event.emit()


func reset_campaign() -> void:
	if _is_client_blocked():
		return

	is_campaign_active = false
	current_stage_index = 0
	stage_history.clear()
	squad_carryover.clear()
	discovered_facts.clear()
	stage_retries.clear()
	compact_recap_confirmed = false
	campaign_completed = false
	active_campaign = null
	campaign_difficulty = SGCNetworkManager.DIFFICULTY_EASY
	run_seed = 0
	active_modifiers.clear()
	stage_variants.clear()

	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		sync_campaign_state.rpc(get_state_snapshot())
	campaign_reset_event.emit()

	# Remove active run save on disk while keeping career_records intact
	if FileAccess.file_exists(DEFAULT_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DEFAULT_SAVE_PATH))
	print("CampaignManager: Campaign reset cleanly.")


func has_carryover(peer_id: int) -> bool:
	return squad_carryover.has(peer_id) or squad_carryover.has(str(peer_id))


func get_carryover(peer_id: int) -> Dictionary:
	if squad_carryover.has(peer_id):
		return squad_carryover[peer_id]
	if squad_carryover.has(str(peer_id)):
		return squad_carryover[str(peer_id)]
	return {}


func _resolve_player_identity(player: PlayerController3D) -> String:
	if not is_instance_valid(player):
		return ""
	if player.squad_slot_id >= 0: return "squad:" + player.squad_member_id
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and net.peers.has(player.peer_id):
		var p_info: Dictionary = net.peers[player.peer_id] as Dictionary
		var stored: String = str(p_info.get("identity", "")).strip_edges()
		if not stored.is_empty():
			return stored
	return ""


func get_carryover_for_player(player: PlayerController3D) -> Dictionary:
	if not is_instance_valid(player) or squad_carryover.is_empty():
		return {}
	var identity: String = _resolve_player_identity(player)
	var callsign_norm: String = player.player_callsign.strip_edges().to_lower()
	var class_norm: String = player.class_id.strip_edges().to_lower()

	# 1. Exact stable player_identity match (survives transient ENet peer_id changes across restarts)
	if not identity.is_empty():
		for k: Variant in squad_carryover:
			if squad_carryover[k] is Dictionary:
				var st: Dictionary = squad_carryover[k] as Dictionary
				var saved_id: String = str(st.get("player_identity", "")).strip_edges()
				if not saved_id.is_empty() and saved_id == identity:
					return st

	# 2. Direct peer_id lookup (host peer 1, in-session advance, or legacy v1/v2 save without identity)
	var by_peer: Dictionary = get_carryover(player.peer_id)
	if not by_peer.is_empty():
		var saved_id: String = str(by_peer.get("player_identity", "")).strip_edges()
		var saved_cs: String = str(by_peer.get("player_callsign", "")).strip_edges().to_lower()
		var id_mismatch: bool = not identity.is_empty() and not saved_id.is_empty() and saved_id != identity
		var cs_mismatch: bool = (
			player.peer_id != 1
			and not callsign_norm.is_empty()
			and callsign_norm != "operative"
			and not saved_cs.is_empty()
			and saved_cs != "operative"
			and saved_cs != callsign_norm
		)
		if not id_mismatch and not cs_mismatch:
			return by_peer

	# 3. Returning guest fallback by callsign (preferring matching class_id if callsigns collide)
	if not callsign_norm.is_empty() and callsign_norm != "operative":
		var callsign_match: Dictionary = {}
		for k: Variant in squad_carryover:
			if squad_carryover[k] is Dictionary:
				var st: Dictionary = squad_carryover[k] as Dictionary
				var saved_cs: String = str(st.get("player_callsign", "")).strip_edges().to_lower()
				if saved_cs == callsign_norm:
					var saved_class: String = str(st.get("class_id", "")).strip_edges().to_lower()
					if not class_norm.is_empty() and saved_class == class_norm:
						return st
					if callsign_match.is_empty():
						callsign_match = st
		if not callsign_match.is_empty():
			return callsign_match

	return {}


func has_carryover_for_player(player: PlayerController3D) -> bool:
	return not get_carryover_for_player(player).is_empty()


func get_previous_stage_intel() -> String:
	if not is_campaign_active or active_campaign == null or current_stage_index <= 0:
		return ""
	var prev: Dictionary = active_campaign.get_stage(current_stage_index - 1)
	return str(prev.get("intel_unlocked_description", ""))


func format_carryover_summary(peer_id: int = -1) -> String:
	var entries: Array[Dictionary] = []
	if peer_id >= 0:
		var single := get_carryover(peer_id)
		if not single.is_empty():
			entries.append(single)
	else:
		var keys: Array = squad_carryover.keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
		for k: Variant in keys:
			if squad_carryover[k] is Dictionary:
				entries.append(squad_carryover[k] as Dictionary)
	if entries.is_empty():
		return "STANDARD SGC LOADOUT"
	var parts: Array[String] = []
	for state: Dictionary in entries:
		var callsign: String = str(state.get("player_callsign", "OP %s" % str(state.get("peer_id", "")))).strip_edges()
		if callsign.is_empty():
			callsign = "OPERATIVE"
		var hp: int = int(round(float(state.get("health", 100.0))))
		var max_hp: int = int(round(float(state.get("max_health", 100.0))))
		var supply_bits: Array[String] = ["HP %d/%d" % [hp, max_hp]]
		if state.has("c4_charges_remaining"):
			supply_bits.append("C4 %d" % int(state.get("c4_charges_remaining", 0)))
		if state.has("claymore_charges"):
			supply_bits.append("CLAYMORE %d" % int(state.get("claymore_charges", 0)))
		if state.has("smoke_grenades_count"):
			supply_bits.append("SMOKE %d" % int(state.get("smoke_grenades_count", 0)))
		if state.has("throwing_knives_count"):
			supply_bits.append("KNIVES %d" % int(state.get("throwing_knives_count", 0)))
		if state.has("medkit_charges") and int(state.get("medkit_charges", 0)) > 0:
			supply_bits.append("MEDKIT %d" % int(state.get("medkit_charges", 0)))
		parts.append("%s (%s)" % [callsign, ", ".join(supply_bits)])
	return " | ".join(parts)


func apply_carryover(player: PlayerController3D) -> bool:
	if not is_instance_valid(player):
		return false
	var state := get_carryover_for_player(player)
	if state.is_empty():
		return false

	# Apply weapons and reserve counts
	if state.has("weapons"):
		for wid: String in state["weapons"]:
			var w_data: Dictionary = state["weapons"][wid]
			if not player._weapon_inventory.has(wid):
				player._equip_weapon_by_id(wid)
			var w: WeaponBase = player._weapon_inventory.get(wid) as WeaponBase
			if is_instance_valid(w):
				w.current_ammo = w_data.get("current_ammo", w.current_ammo)
				w.reserve_ammo = w_data.get("reserve_ammo", w.reserve_ammo)
				w.current_heat = w_data.get("current_heat", w.current_heat)
				w.is_overheated = w_data.get("is_overheated", false)
				w.is_reloading = false

	if state.has("active_slot"):
		player._equip_slot_local(state["active_slot"])
	if player.current_weapon != null:
		player.weapon_ammo_changed.emit(player.current_weapon.current_ammo, player.current_weapon.reserve_ammo)
	player._broadcast_weapon_state()

	# Apply health, preserving partial damage down to difficulty/mutator survival floor
	var min_hp: float = MissionDifficulty.carryover_min_health(campaign_difficulty, active_modifiers)
	var health: HealthComponent = player.health_component
	if health != null:
		if state.has("max_health"):
			health.max_health = state["max_health"]
		if state.has("health"):
			health.current_health = maxf(min_hp, float(state["health"]))
		health.is_downed = false
		health.is_dead = false
		health.is_stunned = false
		health.health_changed.emit(health.current_health, health.max_health)
		health._publish_state()

	# Apply tactical supplies
	player.turret_cooldown = state.get("turret_cooldown", 0.0)
	player.claymore_charges = state.get("claymore_charges", player.claymore_charges)
	player.c4_charges_remaining = state.get("c4_charges_remaining", player.c4_charges_remaining)
	player.smoke_grenades_count = state.get("smoke_grenades_count", player.smoke_grenades_count)
	player.throwing_knives_count = clampi(
		int(state.get("throwing_knives_count", player.throwing_knives_count)),
		0,
		player.MAX_THROWING_KNIVES
	)
	player.deployable_shields_count = state.get("deployable_shields_count", player.deployable_shields_count)
	player.medkit_charges = state.get("medkit_charges", player.medkit_charges)
	player.is_carrying_patch_rom = bool(state.get("is_carrying_patch_rom", false))
	if current_stage_index == 1 and has_discovered_fact("opt_outpost_armoury_ledger"):
		player.smoke_grenades_count = mini(player.MAX_SMOKE_GRENADES, player.smoke_grenades_count + 1)
		player.medkit_charges = mini(player.max_medkit_charges(), player.medkit_charges + 1)
	if current_stage_index == 1 and has_discovered_fact("opt_dominion_glider_transponder"):
		player.smoke_grenades_count = mini(player.MAX_SMOKE_GRENADES, player.smoke_grenades_count + 1)
		if player.max_medkit_charges() > 0:
			player.medkit_charges = mini(player.max_medkit_charges(), player.medkit_charges + 1)
		else:
			player.claymore_charges = mini(player.MAX_CLAYMORE_CHARGES, player.claymore_charges + 1)
	elif current_stage_index == 2 and has_discovered_fact("opt_dominion_outpost_keys"):
		player.c4_charges_remaining = mini(player.MAX_C4_CHARGES, player.c4_charges_remaining + 1)
		player.smoke_grenades_count = mini(player.MAX_SMOKE_GRENADES, player.smoke_grenades_count + 1)
	elif current_stage_index == 3 and has_discovered_fact("opt_dominion_pyramid_codex"):
		player.c4_charges_remaining = mini(player.MAX_C4_CHARGES, player.c4_charges_remaining + 1)
		if player.max_medkit_charges() > 0:
			player.medkit_charges = mini(player.max_medkit_charges(), player.medkit_charges + 1)
		else:
			player.claymore_charges = mini(player.MAX_CLAYMORE_CHARGES, player.claymore_charges + 1)
	elif current_stage_index == 4 and has_discovered_fact("opt_dominion_hatak_flank"):
		player.smoke_grenades_count = mini(player.MAX_SMOKE_GRENADES, player.smoke_grenades_count + 1)
		if player.max_medkit_charges() > 0:
			player.medkit_charges = mini(player.max_medkit_charges(), player.medkit_charges + 1)
		else:
			player.claymore_charges = mini(player.MAX_CLAYMORE_CHARGES, player.claymore_charges + 1)
	return true


func has_discovered_fact(fact_id: String) -> bool:
	return discovered_facts.has(fact_id)


func record_optional_discovery(
	fact_id: String,
	title: String,
	payoff: String,
	stage_idx: int = -1,
	sync_now: bool = true
) -> bool:
	if _is_client_blocked() or not is_campaign_active or fact_id.strip_edges().is_empty():
		return false
	if discovered_facts.has(fact_id):
		return false
	var idx: int = stage_idx if stage_idx >= 0 else current_stage_index
	discovered_facts[fact_id] = {
		"id": fact_id,
		"stage_index": idx,
		"title": title,
		"payoff": payoff
	}
	if sync_now:
		if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
			sync_campaign_state.rpc(get_state_snapshot())
		save_to_disk()
	return true


func confirm_compact_recap() -> bool:
	if _is_client_blocked() or not is_campaign_active:
		return false
	if compact_recap_confirmed:
		return true
	compact_recap_confirmed = true
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		sync_campaign_state.rpc(get_state_snapshot())
	else:
		campaign_state_synced.emit()
	save_to_disk()
	return true


func get_active_optional_payoffs(stage_idx: int = -1) -> Array[Dictionary]:
	var target_stage: int = stage_idx if stage_idx >= 0 else current_stage_index
	var out: Array[Dictionary] = []
	var keys: Array = discovered_facts.keys()
	keys.sort()
	for k_v: Variant in keys:
		var entry_v: Variant = discovered_facts[k_v]
		if entry_v is Dictionary:
			var entry: Dictionary = entry_v as Dictionary
			if int(entry.get("stage_index", 0)) < target_stage:
				out.append(entry.duplicate(true))
	return out


func build_episode_debrief() -> Dictionary:
	var discoveries: Array[String] = []
	var pacing_stages: Array[Dictionary] = []
	var won_by_stage: Dictionary = {}
	for rec_v: Variant in stage_history:
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var s_idx: int = int(rec.get("stage_index", -1))
		var is_win: bool = bool(rec.get("victory", false))
		if is_win and s_idx >= 0 and active_campaign != null:
			var st: Dictionary = active_campaign.get_stage(s_idx)
			var payoff: String = str(st.get("threat_payoff", st.get("intel_unlocked_description", st.get("stage_title", ""))))
			if not won_by_stage.has(s_idx):
				won_by_stage[s_idx] = true
				discoveries.append("Stage %d (%s): %s" % [s_idx + 1, str(st.get("stage_title", "")), payoff])
		if is_win and rec.get("pacing") is Dictionary and not (rec["pacing"] as Dictionary).is_empty():
			var p: Dictionary = (rec["pacing"] as Dictionary).duplicate(true)
			p["stage_index"] = s_idx
			pacing_stages.append(p)
	var optional_list: Array[Dictionary] = []
	var opt_keys: Array = discovered_facts.keys()
	opt_keys.sort()
	for ok: Variant in opt_keys:
		if discovered_facts[ok] is Dictionary:
			optional_list.append((discovered_facts[ok] as Dictionary).duplicate(true))
	var retry_total: int = 0
	for rk: Variant in stage_retries.keys():
		retry_total += int(stage_retries[rk])
	var rating_info: Dictionary = MissionDifficulty.compute_campaign_rating(stage_history, campaign_difficulty, active_modifiers)
	var total_losses: int = int(rating_info.get("total_losses", 0))
	var op_label: String = active_campaign.title if active_campaign != null and not active_campaign.title.is_empty() else "Operation Ha'tak Strike"
	var threat_text: String = "%s ongoing — Threat telemetry remains active." % op_label
	if campaign_completed and active_campaign != null and active_campaign.stage_count() > 0:
		var last_st: Dictionary = active_campaign.get_stage(active_campaign.stage_count() - 1)
		threat_text = str(last_st.get("threat_payoff", "Original threat answered: Ha'tak orbital threat neutralized."))
	return {
		"threat_resolution": threat_text,
		"stage_discoveries": discoveries,
		"optional_payoffs": optional_list,
		"total_losses": total_losses,
		"total_retries": retry_total,
		"stage_retries": stage_retries.duplicate(true),
		"loss_accounting": "Losses: %d operative(s) compromised | Retries/setbacks: %d" % [total_losses, retry_total],
		"pacing_stages": pacing_stages
	}


func get_campaign_summary() -> Dictionary:
	var total_kills := 0
	var total_duration := 0
	var stages_won := 0
	for record: Dictionary in stage_history:
		if record.get("victory", false):
			stages_won += 1
		var debrief: Dictionary = record.get("debrief", {})
		total_kills += int(debrief.get("kill_count", 0))
		total_duration += int(debrief.get("duration_seconds", 0))

	var rating_data: Dictionary = MissionDifficulty.compute_campaign_rating(
		stage_history, campaign_difficulty, active_modifiers
	)

	return {
		"campaign_id": active_campaign.campaign_id if active_campaign != null else "",
		"title": active_campaign.title if active_campaign != null else "",
		"total_stages": active_campaign.stage_count() if active_campaign != null else 0,
		"stages_won": stages_won,
		"completed": campaign_completed,
		"total_kills": total_kills,
		"total_duration_seconds": total_duration,
		"total_losses": int(rating_data.get("total_losses", 0)),
		"zero_losses": bool(rating_data.get("zero_losses", true)),
		"all_undetected": bool(rating_data.get("all_undetected", false)),
		"difficulty": campaign_difficulty,
		"difficulty_name": MissionDifficulty.tier_name(campaign_difficulty),
		"challenge_summary": str(rating_data.get("challenge_summary", MissionDifficulty.format_challenge_summary(campaign_difficulty, active_modifiers))),
		"run_seed": run_seed,
		"active_modifiers": active_modifiers.duplicate(),
		"stage_variants": stage_variants.duplicate(true),
		"rating": str(rating_data.get("rating", "C")),
		"honors": (rating_data.get("honors", []) as Array).duplicate(),
		"stage_history": stage_history.duplicate(true),
		"discovered_facts": discovered_facts.duplicate(true),
		"stage_retries": stage_retries.duplicate(true),
		"episode_debrief": build_episode_debrief()
	}


func get_state_snapshot() -> Dictionary:
	return {
		"is_campaign_active": is_campaign_active,
		"campaign_id": active_campaign.campaign_id if active_campaign != null else "",
		"current_stage_index": current_stage_index,
		"campaign_completed": campaign_completed,
		"campaign_difficulty": campaign_difficulty,
		"run_seed": run_seed,
		"active_modifiers": active_modifiers.duplicate(),
		"stage_variants": stage_variants.duplicate(true),
		"stage_history": stage_history.duplicate(true),
		"squad_carryover": squad_carryover.duplicate(true),
		"discovered_facts": discovered_facts.duplicate(true),
		"stage_retries": stage_retries.duplicate(true),
		"compact_recap_confirmed": compact_recap_confirmed
	}


@rpc("authority", "call_local", "reliable")
func sync_campaign_state(state: Dictionary) -> void:
	var incoming_history: Array = (state.get("stage_history", []) as Array).duplicate(true)
	var raw_carryover: Variant = state.get("squad_carryover", {})
	var incoming_carryover: Dictionary = (raw_carryover as Dictionary).duplicate(true) if raw_carryover is Dictionary else {}
	var raw_variants: Variant = state.get("stage_variants", {})
	var incoming_variants: Dictionary = (raw_variants as Dictionary).duplicate(true) if raw_variants is Dictionary else {}

	is_campaign_active = bool(state.get("is_campaign_active", false))
	current_stage_index = int(state.get("current_stage_index", 0))
	campaign_completed = bool(state.get("campaign_completed", false))
	campaign_difficulty = MissionDifficulty.clamp_tier(int(state.get("campaign_difficulty", SGCNetworkManager.DIFFICULTY_EASY)))
	run_seed = int(state.get("run_seed", 0))
	active_modifiers = MissionDifficulty.sanitize_modifiers(state.get("active_modifiers", []))
	stage_variants = incoming_variants
	stage_history.clear()
	for record: Variant in incoming_history:
		if record is Dictionary:
			stage_history.append(record)
	squad_carryover = incoming_carryover
	var raw_facts: Variant = state.get("discovered_facts", {})
	discovered_facts = (raw_facts as Dictionary).duplicate(true) if raw_facts is Dictionary else {}
	var raw_retries: Variant = state.get("stage_retries", {})
	stage_retries = (raw_retries as Dictionary).duplicate(true) if raw_retries is Dictionary else {}
	compact_recap_confirmed = bool(state.get("compact_recap_confirmed", false))

	var cid: String = state.get("campaign_id", "")
	if not cid.is_empty():
		if active_campaign == null or active_campaign.campaign_id != cid:
			if CAMPAIGN_PATHS.has(cid):
				active_campaign = load(str(CAMPAIGN_PATHS[cid])) as CampaignDefinition
	else:
		active_campaign = null

	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and is_campaign_active:
		if not cid.is_empty():
			net.selected_campaign_id = cid
		net.mission_difficulty = campaign_difficulty
		net.run_seed = run_seed
		net.selected_modifiers = active_modifiers.duplicate()
		net.mission_settings_changed.emit(campaign_difficulty)
		net.run_variation_changed.emit(run_seed, PackedStringArray(active_modifiers))

	campaign_state_synced.emit()


func save_to_disk(path: String = DEFAULT_SAVE_PATH) -> bool:
	var data := {
		"version": 2,
		"is_campaign_active": is_campaign_active,
		"campaign_id": active_campaign.campaign_id if active_campaign != null else "",
		"current_stage_index": current_stage_index,
		"campaign_completed": campaign_completed,
		"campaign_difficulty": campaign_difficulty,
		"run_seed": run_seed,
		"active_modifiers": active_modifiers,
		"stage_variants": stage_variants,
		"stage_history": stage_history,
		"squad_carryover": squad_carryover,
		"discovered_facts": discovered_facts,
		"stage_retries": stage_retries,
		"compact_recap_confirmed": compact_recap_confirmed
	}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("CampaignManager: Could not open %s for saving: %s" % [path, error_string(FileAccess.get_open_error())])
		return false
	var json_str := JSON.stringify(data, "\t")
	file.store_string(json_str)
	file.close()
	return true


func load_from_disk(path: String = DEFAULT_SAVE_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var json_str := file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(json_str) != OK:
		push_warning("CampaignManager: Failed to parse campaign save from %s." % path)
		return false

	var data: Dictionary = json.data as Dictionary
	if data == null or not data.has("is_campaign_active"):
		return false

	is_campaign_active = bool(data.get("is_campaign_active", false))
	current_stage_index = int(data.get("current_stage_index", 0))
	campaign_completed = bool(data.get("campaign_completed", false))
	campaign_difficulty = MissionDifficulty.clamp_tier(int(data.get("campaign_difficulty", SGCNetworkManager.DIFFICULTY_EASY)))
	run_seed = int(data.get("run_seed", 0))
	active_modifiers = MissionDifficulty.sanitize_modifiers(data.get("active_modifiers", []))
	var raw_variants: Variant = data.get("stage_variants", {})
	stage_variants = (raw_variants as Dictionary).duplicate(true) if raw_variants is Dictionary else {}
	stage_history.clear()
	for record: Variant in data.get("stage_history", []):
		if record is Dictionary:
			stage_history.append(record)
	squad_carryover = data.get("squad_carryover", {})
	var raw_facts: Variant = data.get("discovered_facts", {})
	discovered_facts = (raw_facts as Dictionary).duplicate(true) if raw_facts is Dictionary else {}
	var raw_retries: Variant = data.get("stage_retries", {})
	stage_retries = (raw_retries as Dictionary).duplicate(true) if raw_retries is Dictionary else {}
	compact_recap_confirmed = bool(data.get("compact_recap_confirmed", false))

	var cid: String = data.get("campaign_id", "")
	if not cid.is_empty():
		if CAMPAIGN_PATHS.has(cid):
			active_campaign = load(str(CAMPAIGN_PATHS[cid])) as CampaignDefinition
	else:
		active_campaign = null

	if is_campaign_active and active_campaign != null and stage_variants.is_empty() and run_seed > 0:
		_rebuild_stage_variants()

	if is_campaign_active and active_campaign != null:
		var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
		if net != null and not net.mission_started:
			if net.selected_mission_id != SGCNetworkManager.MISSION_DOMINION_CAMPAIGN:
				net.set_mission(SGCNetworkManager.MISSION_CAMPAIGN_OPERATION)
			net.set_campaign_id(active_campaign.campaign_id)
			net.set_mission_difficulty(campaign_difficulty)
			net.set_run_variation(run_seed, active_modifiers)

	campaign_state_synced.emit()
	print("CampaignManager: Loaded campaign save from %s (stage %d, tier %s)." % [
		path, current_stage_index, MissionDifficulty.tier_name(campaign_difficulty)
	])
	return true


func peek_saved_campaign(path: String = DEFAULT_SAVE_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var json_str := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(json_str) != OK or not (json.data is Dictionary):
		return {}
	var data: Dictionary = json.data as Dictionary
	if not bool(data.get("is_campaign_active", false)) or bool(data.get("campaign_completed", false)):
		return {}
	var cid: String = str(data.get("campaign_id", ""))
	if not CAMPAIGN_PATHS.has(cid):
		return {}
	var def := load(str(CAMPAIGN_PATHS[cid])) as CampaignDefinition
	if def == null:
		return {}
	var stage_idx: int = clampi(int(data.get("current_stage_index", 0)), 0, maxi(0, def.stage_count() - 1))
	var stage_data: Dictionary = def.get_stage(stage_idx)
	return {
		"valid": true,
		"campaign_id": cid,
		"title": def.title,
		"current_stage_index": stage_idx,
		"stage_count": def.stage_count(),
		"stage_title": str(stage_data.get("stage_title", "Stage %d" % (stage_idx + 1))),
		"briefing": str(stage_data.get("briefing", "")),
		"hud_deployment_brief": str(stage_data.get("hud_deployment_brief", "")),
		"difficulty": MissionDifficulty.clamp_tier(int(data.get("campaign_difficulty", SGCNetworkManager.DIFFICULTY_EASY))),
		"run_seed": int(data.get("run_seed", 0)),
		"active_modifiers": MissionDifficulty.sanitize_modifiers(data.get("active_modifiers", []))
	}


func has_saved_campaign(path: String = DEFAULT_SAVE_PATH) -> bool:
	return not peek_saved_campaign(path).is_empty()


func resume_saved_campaign(path: String = DEFAULT_SAVE_PATH) -> bool:
	if _is_client_blocked():
		return false
	if not has_saved_campaign(path):
		return false
	if not load_from_disk(path):
		return false
	if not is_campaign_active or active_campaign == null or campaign_completed:
		return false
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		sync_campaign_state.rpc(get_state_snapshot())
	return true


func _record_career_completion(summary: Dictionary) -> void:
	var cid: String = str(summary.get("campaign_id", "operation_hatak_strike"))
	var completions: int = int(career_records.get("total_completions", 0)) + 1
	var rating: String = str(summary.get("rating", "C"))
	var prev_best_rating: String = str(career_records.get("best_rating", ""))
	var best_rating: String = rating
	if not prev_best_rating.is_empty() and MissionDifficulty.rating_rank(prev_best_rating) > MissionDifficulty.rating_rank(rating):
		best_rating = prev_best_rating

	var tier: int = int(summary.get("difficulty", campaign_difficulty))
	var highest_diff: int = maxi(int(career_records.get("highest_difficulty", -1)), tier)
	var duration_s: int = int(summary.get("total_duration_seconds", 0))
	var prev_fastest: int = int(career_records.get("fastest_clear_seconds", 0))
	var fastest_clear: int = duration_s if prev_fastest <= 0 else mini(prev_fastest, duration_s)

	var history: Array = []
	if career_records.get("recent_runs") is Array:
		history = (career_records["recent_runs"] as Array).duplicate(true)
	var honors_copy: Array = (summary.get("honors", []) as Array).duplicate()
	var mods_copy: Array = (summary.get("active_modifiers", []) as Array).duplicate()
	var total_losses: int = int(summary.get("total_losses", 0))
	var challenge_summary: String = str(summary.get("challenge_summary", MissionDifficulty.format_challenge_summary(tier, mods_copy)))
	history.append({
		"campaign_id": cid,
		"difficulty": tier,
		"difficulty_name": MissionDifficulty.tier_name(tier),
		"challenge_summary": challenge_summary,
		"run_seed": int(summary.get("run_seed", run_seed)),
		"modifiers": mods_copy,
		"rating": rating,
		"total_losses": total_losses,
		"honors": honors_copy,
		"total_kills": int(summary.get("total_kills", 0)),
		"total_duration_seconds": duration_s,
		"timestamp": Time.get_unix_time_from_system()
	})
	while history.size() > 10:
		history.pop_front()

	career_records = {
		"version": 1,
		"total_completions": completions,
		"best_rating": best_rating,
		"highest_difficulty": highest_diff,
		"highest_difficulty_name": MissionDifficulty.tier_name(highest_diff),
		"fastest_clear_seconds": fastest_clear,
		"last_rating": rating,
		"last_total_losses": total_losses,
		"last_challenge_summary": challenge_summary,
		"last_honors": honors_copy,
		"recent_runs": history
	}


func get_career_records() -> Dictionary:
	return career_records.duplicate(true)


func save_records(path: String = DEFAULT_RECORDS_PATH) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(career_records, "\t"))
	file.close()
	return true


func load_records(path: String = DEFAULT_RECORDS_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var json_str := file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(json_str) != OK:
		return false
	if not (json.data is Dictionary):
		return false
	career_records = (json.data as Dictionary).duplicate(true)
	return true


func clear_records(path: String = DEFAULT_RECORDS_PATH) -> void:
	career_records.clear()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
