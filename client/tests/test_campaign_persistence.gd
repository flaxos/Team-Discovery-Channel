extends SceneTree
## Test suite for CampaignManager lifecycle, stage advancement, squad carryover, and disk persistence.

const TEST_SAVE_PATH: String = "user://test_campaign_save.json"

func _init() -> void:
	call_deferred("run")


func run() -> void:
	print("--- Running test_campaign_persistence ---")

	var mgr := SGCCampaignManager.new()
	mgr.name = "TestCampaignManager"
	root.add_child(mgr)

	# 1. Start campaign
	mgr.start_campaign()
	assert(mgr.is_campaign_active, "Campaign should be active after start")
	assert(mgr.active_campaign != null, "Active campaign must be loaded")
	assert(mgr.current_stage_index == 0, "Initial stage is 0")
	assert(mgr.get_current_mission_id() == SGCNetworkManager.MISSION_TRAVEL_INFILTRATION)

	var stage0_chevrons := mgr.get_current_chevron_sequence()
	assert(stage0_chevrons.size() == 7, "Chevron sequence must have 7 glyphs")

	# 2. Stage 0 completion with squad state carryover
	var mock_debrief := {
		"title": "EXTRACTION SUCCESSFUL",
		"kill_count": 14,
		"duration_seconds": 185
	}
	var mock_squad := {
		1: {
			"health": 110.0,
			"max_health": 150.0,
			"active_slot": 1,
			"weapons": {
				"m249": {"current_ammo": 75, "reserve_ammo": 200, "current_heat": 0.0, "is_overheated": false}
			},
			"c4_charges_remaining": 2,
			"claymore_charges": 1
		}
	}

	mgr.record_stage_completion(mock_debrief, true, mock_squad)
	assert(mgr.stage_history.size() == 1, "One stage recorded")
	assert(mgr.stage_history[0]["victory"] == true)
	assert(mgr.has_carryover(1), "Carryover stored for peer 1")
	assert(mgr.get_carryover(1)["health"] == 110.0)
	assert(not mgr.campaign_completed, "Campaign not yet complete after stage 0")

	# 3. Advance to Stage 1
	var advanced := mgr.advance_to_next_stage()
	assert(advanced, "Stage advancement should succeed")
	assert(mgr.current_stage_index == 1)
	assert(mgr.get_current_mission_id() == SGCNetworkManager.MISSION_TRAVEL_MOTHERSHIP)

	# 4. Save to disk and reload in a fresh manager instance
	var saved := mgr.save_to_disk(TEST_SAVE_PATH)
	assert(saved, "Save to disk should succeed")

	var mgr2 := SGCCampaignManager.new()
	mgr2.name = "TestCampaignManager2"
	root.add_child(mgr2)

	var loaded := mgr2.load_from_disk(TEST_SAVE_PATH)
	assert(loaded, "Load from disk should succeed")
	assert(mgr2.is_campaign_active == true)
	assert(mgr2.current_stage_index == 1)
	assert(mgr2.get_current_mission_id() == SGCNetworkManager.MISSION_TRAVEL_MOTHERSHIP)
	assert(mgr2.stage_history.size() == 1)
	assert(mgr2.has_carryover(1) == true)
	assert(mgr2.get_carryover(1)["health"] == 110.0)
	assert(int(mgr2.get_carryover(1)["c4_charges_remaining"]) == 2, "Spent/carried C4 count survives disk resume")
	assert("Ring Codes" in mgr2.get_previous_stage_intel(), "Resumed Stage 2 preserves prior ring-code intel link")
	assert("HP 110/150" in mgr2.format_carryover_summary(1) and "C4 2" in mgr2.format_carryover_summary(1),
		"Resumed Stage 2 formats recognizable carried state: %s" % mgr2.format_carryover_summary(1))

	# 5. Complete Stage 1 and Stage 2 to verify Campaign Completion
	mgr2.record_stage_completion(mock_debrief, true, mock_squad)
	assert(mgr2.current_stage_index == 1)
	assert(not mgr2.campaign_completed)

	advanced = mgr2.advance_to_next_stage()
	assert(advanced)
	assert(mgr2.current_stage_index == 2)
	assert(mgr2.get_current_mission_id() == SGCNetworkManager.MISSION_MOTHERSHIP_OBJECTIVE)

	# Complete final stage
	mgr2.record_stage_completion(mock_debrief, true, mock_squad)
	assert(mgr2.campaign_completed, "Campaign must be marked completed after final stage victory")

	var summary := mgr2.get_campaign_summary()
	assert(summary["completed"] == true)
	assert(summary["total_stages"] == 3)
	assert(summary["stages_won"] == 3)
	assert(summary["total_kills"] == 42) # 14 * 3

	# Attempt to advance past final stage
	assert(not mgr2.advance_to_next_stage(), "Cannot advance past final stage")

	# 6. Sprint 39: Read an existing career record, retry a failed finale with a casualty,
	# verify grade/honors/career agreement and idempotent finalisation across disk reload.
	var test_records_path := "user://test_campaign_records_s39.json"
	var legacy_records := {
		"version": 1,
		"total_completions": 2,
		"best_rating": "B",
		"highest_difficulty": SGCNetworkManager.DIFFICULTY_MEDIUM,
		"highest_difficulty_name": "Medium",
		"fastest_clear_seconds": 620,
		"last_rating": "B",
		"last_honors": ["NO ONE LEFT BEHIND"],
		"recent_runs": [{
			"campaign_id": "operation_hatak_strike",
			"difficulty": SGCNetworkManager.DIFFICULTY_MEDIUM,
			"difficulty_name": "Medium",
			"run_seed": 111111,
			"modifiers": [],
			"rating": "B",
			"honors": ["NO ONE LEFT BEHIND"],
			"total_kills": 20,
			"total_duration_seconds": 620,
			"timestamp": 1700000000
		}]
	}
	var legacy_file := FileAccess.open(test_records_path, FileAccess.WRITE)
	legacy_file.store_string(JSON.stringify(legacy_records, "\t"))
	legacy_file.close()

	var mgr3 := SGCCampaignManager.new()
	mgr3.name = "TestCampaignManager3"
	root.add_child(mgr3)
	assert(mgr3.load_records(test_records_path), "Must read existing career record from disk")
	assert(int(mgr3.get_career_records().get("total_completions", 0)) == 2)

	mgr3.start_campaign(null, SGCNetworkManager.DIFFICULTY_HARD, 909090, ["shielded_vanguard", "rapid_response", "heightened_watch", "iron_discipline"])
	mgr3.record_stage_completion({"kill_count": 5, "duration_seconds": 100, "stealth": "UNDETECTED", "lost_count": 0}, true, {})
	assert(mgr3.advance_to_next_stage())
	mgr3.record_stage_completion({"kill_count": 6, "duration_seconds": 110, "stealth": "UNDETECTED", "lost_count": 0}, true, {})
	assert(mgr3.advance_to_next_stage())
	# Fail stage 2 first, then succeed on seeded retry with 1 casualty and 0 kills (boss alive)
	mgr3.record_stage_completion({"kill_count": 2, "duration_seconds": 45, "stealth": "ALARM RAISED", "lost_count": 2}, false, {})
	assert(not mgr3.campaign_completed, "Failed stage 2 attempt must not complete campaign")
	var retry_summary := mgr3.record_stage_completion({"kill_count": 0, "duration_seconds": 120, "stealth": "UNDETECTED", "lost_count": 1}, true, {})
	assert(mgr3.campaign_completed)
	assert(retry_summary.get("rating") == "A", "Casualty on stage 2 must prevent S even with 4 modifiers")
	assert(int(retry_summary.get("total_losses", 0)) == 1)
	var retry_honors: Array = retry_summary.get("honors", [])
	assert(not retry_honors.has(MissionDifficulty.HONOR_NO_ONE_LEFT_BEHIND), "Casualty must omit NO ONE LEFT BEHIND")
	assert(retry_honors.has(MissionDifficulty.HONOR_HARD_COMPLETION), "Hard retry win without boss kill earns HARD MODE CLEAR")
	assert(not retry_honors.has("SYSTEM LORD SLAYER"))
	# Calling finalisation again must be idempotent
	mgr3.record_stage_completion({"kill_count": 0, "duration_seconds": 50, "stealth": "UNDETECTED", "lost_count": 0}, true, {})
	assert(int(mgr3.get_career_records().get("total_completions", 0)) == 3, "Idempotent finalisation increments completions exactly once")
	assert(mgr3.save_records(test_records_path))

	var mgr4 := SGCCampaignManager.new()
	mgr4.name = "TestCampaignManager4"
	root.add_child(mgr4)
	assert(mgr4.load_records(test_records_path))
	var reloaded_career := mgr4.get_career_records()
	assert(int(reloaded_career.get("total_completions", 0)) == 3)
	assert(reloaded_career.get("last_rating") == "A")
	assert(reloaded_career.get("best_rating") == "A")
	assert(int(reloaded_career.get("last_total_losses", -1)) == 1)
	assert(reloaded_career.get("last_honors") == retry_honors)
	assert((reloaded_career.get("recent_runs", []) as Array).size() == 2, "Previous career history preserved alongside new completion")

	# 7. Sprint 36: Fresh-process disk peek/resume, stable guest identity carryover across changed
	# transient peer IDs, and Lobby Start-New-Campaign reset while retaining career records.
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	var autoload_cm := root.get_node("CampaignManager") as SGCCampaignManager
	autoload_cm.reset_campaign()
	autoload_cm.career_records = reloaded_career.duplicate(true)
	autoload_cm.save_records()

	autoload_cm.start_campaign(null, SGCNetworkManager.DIFFICULTY_MEDIUM, 424242, ["rapid_response"])
	var squad_with_guest := {
		1: {
			"peer_id": 1,
			"player_identity": "prof_host:oneill",
			"player_callsign": "O'Neill",
			"class_id": SGCNetworkManager.CLASS_ONEILL_RECON,
			"health": 88.0,
			"max_health": 120.0,
			"c4_charges_remaining": 1,
			"claymore_charges": 2
		},
		22222: {
			"peer_id": 22222,
			"player_identity": "prof_guest:carter",
			"player_callsign": "Carter",
			"class_id": SGCNetworkManager.CLASS_CARTER_TECH,
			"health": 74.0,
			"max_health": 100.0,
			"medkit_charges": 1,
			"claymore_charges": 1
		}
	}
	autoload_cm.record_stage_completion({"kill_count": 6, "duration_seconds": 90, "stealth": "UNDETECTED", "lost_count": 0}, true, squad_with_guest)
	assert(autoload_cm.advance_to_next_stage())
	# Simulate fresh process startup: clear in-memory campaign while leaving DEFAULT_SAVE_PATH on disk
	autoload_cm.deactivate_without_deleting_save()
	assert(not autoload_cm.is_campaign_active, "Fresh process starts without in-memory campaign active")
	assert(autoload_cm.has_saved_campaign(), "Disk save must be discoverable without activating campaign")
	var peek := autoload_cm.peek_saved_campaign()
	assert(int(peek.get("current_stage_index", -1)) == 1 and int(peek.get("run_seed", 0)) == 424242)
	assert(not autoload_cm.is_campaign_active, "peek_saved_campaign must not mutate is_campaign_active")

	# Verify Lobby offers Resume AND Start New Campaign cleanly inside 1280x720
	assert(net.host_game(0) == OK)
	assert(net.set_mission(SGCNetworkManager.MISSION_CAMPAIGN_OPERATION))
	var lobby := (preload("res://scenes/main/Lobby.tscn") as PackedScene).instantiate() as LobbyUI
	root.add_child(lobby)
	await physics_frame
	await physics_frame
	assert(lobby.start_game_button.text == "RESUME CAMPAIGN (STAGE 2/3)", "Lobby must offer Resume for saved Stage 2: %s" % lobby.start_game_button.text)
	assert(lobby.start_fresh_campaign_button != null and lobby.start_fresh_campaign_button.visible, "Lobby must show Start New Campaign button when save exists")
	assert(lobby.difficulty_option_button.disabled, "Difficulty selector stays locked while resuming saved campaign")
	var vp := root.get_visible_rect()
	assert(vp.encloses(lobby.start_game_button.get_global_rect()) and await preload("res://tests/support/deployment_layout.gd").reveal(self, lobby.start_fresh_campaign_button),
		"Resume and Start New Campaign buttons must fit inside viewport %s (start=%s fresh=%s)" % [str(vp), str(lobby.start_game_button.get_global_rect()), str(lobby.start_fresh_campaign_button.get_global_rect())])

	# Resume from disk and test returning guest carryover with a DIFFERENT transient ENet peer_id (99999 vs 22222)
	assert(autoload_cm.resume_saved_campaign())
	assert(autoload_cm.is_campaign_active and autoload_cm.current_stage_index == 1 and autoload_cm.run_seed == 424242)
	var player_scene := preload("res://scenes/entities/Player.tscn") as PackedScene
	var returning_guest := player_scene.instantiate() as PlayerController3D
	returning_guest.name = "99999"
	returning_guest.class_id = SGCNetworkManager.CLASS_CARTER_TECH
	net.peers[99999] = {"name": "Carter", "class_id": SGCNetworkManager.CLASS_CARTER_TECH, "identity": "prof_guest:carter", "node": null}
	root.add_child(returning_guest)
	returning_guest.set_physics_process(false)
	assert(autoload_cm.has_carryover_for_player(returning_guest), "Returning guest must match saved carryover despite new transient peer_id")
	assert(autoload_cm.apply_carryover(returning_guest))
	assert(is_equal_approx(returning_guest.health_component.current_health, 74.0) and returning_guest.medkit_charges == 1 and returning_guest.claymore_charges == 1,
		"Returning guest must restore spent supplies via stable identity")
	returning_guest.free()

	# A different guest who happens to collide with old peer_id 22222 must NOT inherit Carter's supplies
	var other_guest := player_scene.instantiate() as PlayerController3D
	other_guest.name = "22222"
	other_guest.class_id = SGCNetworkManager.CLASS_TEALC_JAFFA
	net.peers[22222] = {"name": "Teal'c", "class_id": SGCNetworkManager.CLASS_TEALC_JAFFA, "identity": "prof_other:tealc", "node": null}
	root.add_child(other_guest)
	other_guest.set_physics_process(false)
	assert(not autoload_cm.has_carryover_for_player(other_guest), "Different guest identity must not steal prior guest carryover on reused peer_id")
	other_guest.free()

	# Start New Campaign from Lobby clears active save while retaining career records
	lobby._on_start_fresh_campaign_pressed()
	await physics_frame
	assert(not autoload_cm.is_campaign_active and not autoload_cm.has_saved_campaign(), "Start New Campaign resets active save on disk")
	assert(int(autoload_cm.get_career_records().get("total_completions", 0)) == 3, "Start New Campaign retains career records")
	assert(lobby.start_game_button.text == "LAUNCH CAMPAIGN OPERATION" and not lobby.difficulty_option_button.disabled)
	lobby.free()
	net.disconnect_game(true)
	autoload_cm.clear_records()

	# 8. Reset campaign
	mgr2.reset_campaign()
	assert(not mgr2.is_campaign_active)
	assert(mgr2.stage_history.is_empty())
	assert(mgr2.current_stage_index == 0)

	# Cleanup test files
	for p: String in [TEST_SAVE_PATH, test_records_path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	mgr.queue_free()
	mgr2.queue_free()
	mgr3.queue_free()
	mgr4.queue_free()

	print("PASS: test_campaign_persistence completed successfully.")
	quit(0)
