extends SceneTree
## Sprint 48 regression suite:
## 1. Offworld GDO IDC automatically opens SGC's Iris (DEC-01 / TECH-01),
##    unless SGC Iris is safety-locked (e.g. Foothold breach / malfunction), which blocks
##    opening with Wait / Alpha Site guidance and recovers when lock clears.
## 2. Client-side glyph error propagation RPC (TECH-02).
## 3. SGC Control Room console separation, active dialer [E] cancel priority, and 2-step abort (TECH-03).
## 4. HUD clean baseline without stale WAVE 1/3 leaks and non-overlapping AmmoSharePrompt (TECH-04).
## 5. Clean curated Lobby (9 default missions, no "Greybox" label, UAT toggle, Mutators & Run Seed UI within 1280x720) (DEC-05).

const TRAVEL_MISSION := SGCNetworkManager.MISSION_TRAVEL_OFFWORLD_VILLAGE


func _frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var net := root.get_node("NetworkManager") as SGCNetworkManager
	var cm := root.get_node_or_null("CampaignManager")
	if cm != null and cm.has_method(&"reset_campaign"):
		cm.call(&"reset_campaign")

	# --- Part 1: Curated Lobby, UAT Toggle, Mutators & Run Seed (DEC-05)
	net.parse_cli_arguments(PackedStringArray([]))
	net.set_mission(SGCNetworkManager.MISSION_SGC_DEFENSE)
	net.set_run_variation(0, [])
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate() as MainGameCoordinator
	root.add_child(main)
	await _frames(3)
	var lobby := main.current_lobby as LobbyUI
	assert(lobby != null)
	assert(lobby.show_dev_missions_check != null and not lobby.show_dev_missions_check.button_pressed)
	assert(lobby.mission_option_button.item_count == 7, "Curated Lobby shows 7 SGC operations without standalone/UAT clutter (got %d)" % lobby.mission_option_button.item_count)
	var public_ids: Array[String] = []
	for idx: int in range(lobby.mission_option_button.item_count):
		var mid: String = str(lobby.mission_option_button.get_item_metadata(idx))
		var label: String = lobby.mission_option_button.get_item_text(idx)
		public_ids.append(mid)
		assert(mid not in [SGCNetworkManager.MISSION_SGC_UAT, SGCNetworkManager.MISSION_MODULAR_EXTRACTION])
		assert(not ("Greybox" in label), "Drop Greybox label from player Lobby: %s" % label)
	assert(public_ids == [
		SGCNetworkManager.MISSION_SGC_DEFENSE,
		SGCNetworkManager.MISSION_TRAVEL_INFILTRATION,
		SGCNetworkManager.MISSION_CAMPAIGN_OPERATION,
		SGCNetworkManager.MISSION_TRAVEL_OFFWORLD_VILLAGE,
		SGCNetworkManager.MISSION_TRAVEL_ALPHA_SITE_RESCUE,
		SGCNetworkManager.MISSION_QUALIFICATION_SURVEY,
		SGCNetworkManager.MISSION_TRAVEL_DOMINION_HATAK,
	], "Public Lobby order mismatch: %s" % str(public_ids))
	assert(not ("Greybox" in SGCNetworkManager.MISSIONS[SGCNetworkManager.MISSION_GOAULD_INFILTRATION]["description"]))

	# Select Campaign to expose Mutators & Run Seed UI and assert 1280x720 bounds
	var camp_idx: int = -1
	for idx: int in range(lobby.mission_option_button.item_count):
		if str(lobby.mission_option_button.get_item_metadata(idx)) == SGCNetworkManager.MISSION_CAMPAIGN_OPERATION:
			camp_idx = idx
			break
	assert(camp_idx >= 0)
	lobby._on_mission_selected(camp_idx)
	await _frames(2)
	assert(lobby.variation_section.visible, "Campaign exposes Run Seed and Mutators")
	(lobby.get_node("%DetailTabs") as TabContainer).current_tab = 2
	await _frames(2)
	# Mission controls now live in a scrollable planning panel. Verify its viewport
	# and every keyboard-focusable control can be scrolled into view at 720p.
	var detail := lobby.get_node("%DetailColumn")
	var scroll := detail.get_parent() as ScrollContainer
	assert(root.get_visible_rect().encloses(scroll.get_global_rect()), "Mission panel viewport fits 1280x720")
	for ctrl: Control in [lobby.mission_option_button, lobby.difficulty_option_button, lobby.run_seed_edit, lobby.roll_seed_button, lobby.clear_seed_button, lobby.show_dev_missions_check]:
		scroll.ensure_control_visible(ctrl)
		await _frames(2)
		assert(scroll.get_global_rect().intersects(ctrl.get_global_rect()), "Mission control is reachable by scrolling: %s" % ctrl.name)
	assert(root.get_visible_rect().encloses(lobby.roster_list.get_global_rect()))
	assert(root.get_visible_rect().encloses(lobby.start_game_button.get_global_rect()))

	# Interactive Mutator + Seed sync
	(lobby._modifier_checks["rapid_response"] as CheckBox).button_pressed = true
	(lobby._modifier_checks["iron_discipline"] as CheckBox).button_pressed = true
	lobby._on_roll_seed_pressed()
	await _frames(1)
	assert(net.run_seed >= 100000 and net.selected_modifiers == ["rapid_response", "iron_discipline"])
	lobby._on_clear_seed_pressed()
	await _frames(1)
	assert(net.run_seed == 0)

	# UAT toggle exposes UAT maps cleanly
	lobby.show_dev_missions_check.button_pressed = true
	await _frames(1)
	assert(lobby.mission_option_button.item_count == 9, "UAT toggle reveals SGC UAT & Modular Extraction UAT (got %d)" % lobby.mission_option_button.item_count)
	lobby.show_dev_missions_check.button_pressed = false
	await _frames(1)
	assert(lobby.mission_option_button.item_count == 7)

	# --- Part 2: Split-world Travel Mission (GDO -> Home Iris + Foothold Lockout + Console Separation + Abort Confirm + HUD)
	net.set_run_variation(0, [])
	net.set_mission(TRAVEL_MISSION)
	assert(net.host_game(0) == OK)
	lobby._on_start_game_pressed()
	await _frames(3)
	var home: GateRoom = null
	for _w: int in range(900):
		if main.current_gate_room != null and main.current_site != null:
			home = main.current_gate_room as GateRoom
			break
		await _frames(1)
	assert(home != null)
	var site := main.current_site as ModularMission
	var session := main.session as MissionSession
	assert(site != null and session != null)
	if not site.is_started:
		await site.started
	await _frames(5)

	# Check HUD baseline (TECH-04): no leaked "WAVE 1 / 3" & AmmoSharePrompt above AmmoPanel
	assert(not ("WAVE" in home.hud.wave_label.text), "No stale WAVE header on travel SGC: %s" % home.hud.wave_label.text)
	assert(not ("JAFFA" in home.hud.enemies_label.text), "No stale JAFFA header on travel SGC: %s" % home.hud.enemies_label.text)
	var ammo_panel := home.hud.get_node("AmmoPanel") as Control
	assert(home.hud.ammo_share_label.offset_bottom <= ammo_panel.offset_top - 8.0, "AmmoSharePrompt clears AmmoPanel")

	# Console separation >= 4.5m & 2-step abort (TECH-03)
	var sgc_console := home.find_child("SGCDialingConsole", true, false) as SGCDialingConsole
	var iris_console := home.get_node("Level28Complex/ControlRoomMezzanine/DialingConsole3") as SGCIrisConsole
	assert(sgc_console != null and iris_console != null)
	assert(sgc_console.global_position.distance_to(iris_console.global_position) >= 4.5, "SGC consoles separated >= 4.5m")

	var op1 := home.players_container.get_node("1") as PlayerController3D
	sgc_console.current_phase = DHDDialer.DialPhase.COMPLETE
	var arm_res: bool = sgc_console.request_or_confirm_abort_mission(op1)
	assert(not arm_res and session.result == -1, "First [E] press at complete SGC console only arms abort")
	assert(sgc_console.status_readout.text == "CONFIRM ABORT [E]")

	# Active dialer [E] cancel priority even if player stands closer to another prop
	sgc_console.current_phase = DHDDialer.DialPhase.CHEVRONS
	sgc_console.active_dialer = op1
	sgc_console.chevron_sequence = ["UP", "RIGHT", "DOWN", "LEFT", "UP", "LEFT", "UP"]
	op1.global_position = iris_console.global_position + Vector3(0.2, 0.0, 0.0)
	op1._try_interact()
	await _frames(1)
	assert(sgc_console.current_phase == DHDDialer.DialPhase.INACTIVE and sgc_console.active_dialer == null,
		"Active dialer cancels first on [E] even beside Iris console")

	# Confirm second abort check works cleanly later; restore INACTIVE first and test offworld GDO -> Home Iris!
	var home_gate := home.stargate_mesh as StargateRing
	var site_gate := site.stargate_mesh as StargateRing
	var site_dhd := site.find_child("DHD", true, false) as DHDDialer
	if site_dhd == null:
		site_dhd = MissionWorld.find(site, "DHD") as DHDDialer
	assert(home_gate != null and site_gate != null and site_dhd != null and site_dhd.require_gdo_auth)

	# Close SGC Iris manually
	assert(home_gate.set_iris_closed(true) and home_gate.is_iris_closed)

	# 1) Normal GDO completion automatically opens SGC Iris
	site_gate.reserve_connection(false)
	for c: int in range(1, 8):
		site_gate.lock_chevron(c)
	site_dhd.current_phase = DHDDialer.DialPhase.GDO_AUTH
	site_dhd.gdo_sequence = ["UP", "RIGHT", "DOWN", "LEFT"]
	site_dhd.gdo_index = 0
	for beat: String in ["UP", "RIGHT", "DOWN", "LEFT"]:
		assert(site_dhd.input_glyph(beat))
	assert(not home_gate.is_iris_closed, "Offworld GDO IDC must open SGC's Iris when safe")
	assert(site_dhd.current_phase == DHDDialer.DialPhase.COMPLETE and site_gate.extraction_authorized)

	# 2) Foothold / safety lockout blocks remote GDO opening and keeps gate in GDO_AUTH
	site_gate.close_wormhole()
	assert(home_gate.set_iris_closed(true) and home_gate.is_iris_closed)
	home_gate.set_iris_safety_lock(true, "FOOTHOLD BREACH IN SGC GATE ROOM")
	assert(not home_gate.can_remote_gdo_open_iris())
	var denied_msgs: Array[String] = []
	site_dhd.dialing_denied.connect(func(reason: String) -> void: denied_msgs.append(reason))
	site_gate.reserve_connection(false)
	for c: int in range(1, 8):
		site_gate.lock_chevron(c)
	site_dhd.current_phase = DHDDialer.DialPhase.GDO_AUTH
	site_dhd.gdo_sequence = ["UP", "UP", "LEFT", "RIGHT"]
	site_dhd.gdo_index = 0
	for i: int in range(3):
		assert(site_dhd.input_glyph(["UP", "UP", "LEFT", "RIGHT"][i]))
	assert(not site_dhd.input_glyph("RIGHT"), "Safety lock rejects 4th GDO beat for Iris open")
	assert(home_gate.is_iris_closed, "SGC Iris MUST stay closed under Foothold lockout")
	assert(site_dhd.current_phase == DHDDialer.DialPhase.GDO_AUTH, "Stays retryable or cancellable to Alpha Site")
	assert(denied_msgs.size() == 1 and "SGC IRIS SAFETY LOCKED" in denied_msgs[0] and "ALPHA SITE" in denied_msgs[0])

	# 3) Clearing safety lock allows retrying GDO and opening SGC Iris
	home_gate.set_iris_safety_lock(false)
	for beat2: String in ["UP", "UP", "LEFT", "RIGHT"]:
		assert(site_dhd.input_glyph(beat2))
	assert(not home_gate.is_iris_closed, "All-clear restores offworld GDO Iris opening")
	assert(site_dhd.current_phase == DHDDialer.DialPhase.COMPLETE)

	# 4) Confirm 2-step abort actually triggers mission defeat on 2nd press within window
	sgc_console.current_phase = DHDDialer.DialPhase.COMPLETE
	sgc_console._abort_arm_until_msec = 0
	assert(not sgc_console.request_or_confirm_abort_mission(op1) and session.result == -1)
	assert(sgc_console.request_or_confirm_abort_mission(op1) and session.result == 0)

	main.queue_free()
	await _frames(3)
	net.disconnect_game(true)

	# --- Part 3: WaveManager safety-lock lifecycle on SGC Defense
	net.set_mission(SGCNetworkManager.MISSION_SGC_DEFENSE)
	assert(net.host_game(0) == OK)
	var def_room := (load("res://scenes/main/GateRoom.tscn") as PackedScene).instantiate() as GateRoom
	root.add_child(def_room)
	await _frames(3)
	var wm := def_room.wave_manager as WaveManager
	var def_gate := def_room.stargate_mesh as StargateRing
	assert(wm != null and def_gate != null and not def_gate.iris_safety_locked)
	wm.start_next_wave()
	assert(def_gate.iris_safety_locked, "Active Foothold wave locks remote Iris opening")
	wm.is_wormhole_open = false
	wm.sequence_active = false
	wm.enemies_alive = 0
	wm._on_all_incursion_enemies_cleared()
	assert(not def_gate.iris_safety_locked, "Clearing Foothold wave restores Iris safety unlock")

	def_room.queue_free()
	await _frames(2)
	net.disconnect_game(true)
	print("PASS test_sprint48_gate_iris_and_lobby")
	quit(0)
