class_name MissionSession
extends Node
## One mission played across more than one world (docs/plans/gate-travel-split-worlds.md).
## It records which world each peer's operative is in, applies the rule for losing the
## mission, and decides which world this peer presents. A single-world mission has no
## session and behaves exactly as it did.
##
## Worlds are untyped here so that this script and GateRoom do not name each other.
signal presented_changed(world: Node)
signal expedition_state_changed(state: Dictionary)

enum ExpeditionPhase { AWAITING_ORDERS, ORDERS_AUTHORIZED, DEPLOYED, DEBRIEF_READY, CONCLUDED }

const EXPEDITION_TARGET_CODE: String = "P3X-421"
const EXPEDITION_MISSION_IDS: Array[String] = [
	"travel_infiltration",
	"travel_offworld_village",
	"travel_alpha_site_rescue",
	"travel_mothership",
	"mothership_objective",
	"travel_survey_qualification",
	"travel_dominion_hatak",
	"travel_dominion_village_raid",
	"travel_dominion_outpost",
	"travel_dominion_pyramid",
	"travel_dominion_escape",
	"mission_draft",
]
const OUTPOST_WITHDRAWAL_VARIANTS: Array[Dictionary] = [
	{
		"id": "standard",
		"label": "Standard Withdrawal (Quiet / Loud)",
		"path": "res://resources/missions/goauld_infiltration.tres",
	},
	{
		"id": "timed_extraction",
		"label": "Timed Extraction (3-Min Clock After Records)",
		"path": "res://resources/missions/goauld_timed_extraction.tres",
	},
	{
		"id": "alarm_escape",
		"label": "Alarm Escape (3-Min Clock Only If Alarm Raised)",
		"path": "res://resources/missions/goauld_alarm_escape.tres",
	},
]

## Home first. A world's operatives start at home unless placed elsewhere.
var worlds: Array[Node] = []
## Host only: peer id -> the world its operative belongs in.
var placement: Dictionary = {}
## Host only: mission participant tracking for debrief reporting.
var participants: Dictionary = {}
var went_offworld: Dictionary = {}
var returned_home: Dictionary = {}
var disconnected_offworld: Dictionary = {}
var mission_start_msec: int = 0
var last_debrief: Dictionary = {}
var last_withdrawal_home_text: String = ""
var last_withdrawal_site_text: String = ""
var _last_withdrawal_urgent: bool = false
var result: int = -1
var presented: Node = null
const SHADOW_SETTLE_S := 1.5
var _settling := false
var _traveling: Dictionary = {}

## Sprint 56-58: SGC mission-start expedition state.
var expedition_phase: int = ExpeditionPhase.AWAITING_ORDERS
var orders_authorized: bool = false
var orders_revision: int = 0
var authorized_by_peer_id: int = 0
var dedicated_commander_peer_id: int = 0
var is_dedicated_session: bool = false
var armoury_readiness: Dictionary = {}
var was_aborted: bool = false
var debrief_ready_payload: Dictionary = {}
var timeline: Array[Dictionary] = []
var selected_withdrawal_variant: String = "standard"
var survivor_returned_home: bool = false
var survivor_home_callsign: String = ""
var survivor_incapacitated: bool = false

## Sprint 60: Episode pacing timestamps & trigger-backed discovery telemetry.
var _prep_start_msec: int = 0
var _deploy_msec: int = -1
var _first_contact_msec: int = -1
var _discovery_msec: int = -1
var _extraction_start_msec: int = -1
var _finish_msec: int = -1


func record_timeline_event(kind: String, detail: Dictionary = {}) -> void:
	var elapsed_ms: int = maxi(0, Time.get_ticks_msec() - mission_start_msec)
	var entry: Dictionary = {
		"seq": timeline.size() + 1,
		"elapsed_ms": elapsed_ms,
		"kind": kind
	}
	for k: Variant in detail.keys():
		entry[k] = detail[k]
	timeline.append(entry)


func mark_first_contact() -> void:
	if _first_contact_msec < 0:
		_first_contact_msec = Time.get_ticks_msec()
		record_timeline_event("first_contact", {})


func mark_discovery_beat(cue_id: String = "") -> void:
	if _discovery_msec < 0:
		_discovery_msec = Time.get_ticks_msec()
		record_timeline_event("discovery_beat", {"cue": cue_id})


func mark_extraction_started() -> void:
	if _extraction_start_msec < 0:
		_extraction_start_msec = Time.get_ticks_msec()
		record_timeline_event("extraction_started", {})


func on_mission_trigger_fired(trigger_id: StringName) -> void:
	var id_str: String = str(trigger_id)
	var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
	if multiplayer.is_server() and campaign_mgr != null and campaign_mgr.get("is_campaign_active"):
		var stage_idx: int = int(campaign_mgr.get("current_stage_index"))
		var stage_data: Dictionary = campaign_mgr.call(&"get_current_stage") as Dictionary
		var stage_opt_trigger: String = str(stage_data.get("optional_intel_trigger_id", ""))
		var opt_id: String = ""
		var opt_title: String = ""
		var opt_payoff: String = ""
		if not stage_opt_trigger.is_empty() and id_str == stage_opt_trigger:
			opt_id = str(stage_data.get("optional_intel_id", id_str))
			opt_title = str(stage_data.get("optional_intel_title", "Optional Field Intel"))
			opt_payoff = str(stage_data.get("optional_intel_payoff", ""))
		elif id_str == "optional_discovery_stage1_armoury":
			opt_id = "opt_outpost_armoury_ledger"
			opt_title = "Outpost Supply Cache Manifest"
			opt_payoff = "Reveals munitions reserve for Stage 2 (+1 Smoke & +1 Medkit on deployment)"
		elif id_str == "optional_discovery_stage2_ramp":
			opt_id = "opt_hatak_ramp_schematics"
			opt_title = "Pel'tak Conduit Bypass Schematics"
			opt_payoff = "Logs upper command shaft vulnerability for Stage 3 bridge assault"
		if not opt_id.is_empty():
			var recorded: bool = bool(campaign_mgr.call(&"record_optional_discovery", opt_id, opt_title, opt_payoff, stage_idx, true))
			if recorded:
				record_timeline_event("optional_discovery", {"id": opt_id, "title": opt_title})
				mark_discovery_beat(opt_id)
	if id_str in ["stage1_ring_codes_cue", "stage2_manifest_discovery_cue", "stage3_helm_decision_cue", "sabotage_releases_bridge"]:
		mark_discovery_beat(id_str)


func _sync_fired_optional_triggers() -> void:
	if not multiplayer.is_server() or worlds.size() < 2 or not is_instance_valid(worlds[1]):
		return
	var site_events: Variant = worlds[1].get(&"events")
	if site_events == null:
		return
	var fired_v: Variant = site_events.get(&"fired")
	if fired_v is PackedStringArray or fired_v is Array:
		for k: Variant in fired_v:
			on_mission_trigger_fired(StringName(str(k)))
	elif fired_v is Dictionary:
		for k: Variant in (fired_v as Dictionary).keys():
			on_mission_trigger_fired(StringName(str(k)))


func get_pacing_metrics() -> Dictionary:
	var end_ms: int = _finish_msec if _finish_msec >= 0 else Time.get_ticks_msec()
	var deploy_ms: int = _deploy_msec if _deploy_msec >= 0 else _prep_start_msec
	var prep_s: int = maxi(0, (deploy_ms - _prep_start_msec) / 1000)
	var contact_s: int = maxi(0, (_first_contact_msec - deploy_ms) / 1000) if _first_contact_msec >= 0 else -1
	var disc_base: int = _first_contact_msec if _first_contact_msec >= 0 else deploy_ms
	var discovery_s: int = maxi(0, (_discovery_msec - disc_base) / 1000) if _discovery_msec >= 0 else -1
	var extraction_s: int = maxi(0, (end_ms - _extraction_start_msec) / 1000) if _extraction_start_msec >= 0 else -1
	var total_s: int = maxi(0, (end_ms - mission_start_msec) / 1000)
	return {
		"prep_seconds": prep_s,
		"deploy_to_contact_seconds": contact_s,
		"contact_to_discovery_seconds": discovery_s,
		"extraction_seconds": extraction_s,
		"total_seconds": total_s,
		"had_contact": _first_contact_msec >= 0,
		"had_discovery": _discovery_msec >= 0,
		"had_extraction": _extraction_start_msec >= 0
	}


func active_site_definition() -> Resource:
	if worlds.size() < 2 or not is_instance_valid(worlds[1]):
		return null
	return worlds[1].get(&"definition") as Resource


func _ready() -> void:
	mission_start_msec = Time.get_ticks_msec()
	_prep_start_msec = mission_start_msec
	multiplayer.peer_disconnected.connect(func(id: int) -> void:
		if worlds.size() >= 2 and world_of(id) != home():
			disconnected_offworld[id] = true
		placement.erase(id)
		if id == dedicated_commander_peer_id:
			dedicated_commander_peer_id = 0
			_refresh_dedicated_commander_on_disconnect.call_deferred()
	)


func add_world(world: Node) -> void:
	worlds.append(world)
	world.set(&"session", self)


func home() -> Node:
	return null if worlds.is_empty() else worlds[0]


func world_of(peer_id: int) -> Node:
	var key := _squad().operative_for_peer(peer_id) if peer_id > 0 else peer_id
	var world: Variant = placement.get(key)
	return world as Node if is_instance_valid(world) else home()


func place(peer_id: int, world: Node) -> void:
	placement[peer_id] = world


func record_participant(peer_id: int, class_id: String, callsign: String) -> void:
	var label := callsign.strip_edges()
	if label.is_empty():
		label = "OPERATIVE %d" % peer_id if peer_id != 1 else "OPERATIVE"
	participants[peer_id] = {"callsign": label, "class_id": class_id}
	disconnected_offworld.erase(peer_id)


func _ensure_participants_recorded() -> void:
	var home_world: Node = home()
	for world in worlds:
		var players_node: Node = world.get(&"players_container") as Node
		if players_node == null:
			continue
		for child in players_node.get_children():
			var p := child as PlayerController3D
			if p == null:
				continue
			if not participants.has(p.peer_id):
				var label: String = p.player_callsign
				if label == "OPERATIVE" and p.peer_id != 1:
					label = "OPERATIVE %d" % p.peer_id
				record_participant(p.peer_id, p.class_id, label)
			if world != home_world:
				went_offworld[p.peer_id] = true


## Draw and hear `world` on this peer and hide the others. Every world keeps simulating.
func present(world: Node) -> void:
	presented = world
	for item in worlds:
		item.call(&"set_presented", item == world)
	presented_changed.emit(world)
	_settle_shadows()


## Loading two worlds can leave the engine's shadow atlas in an allocation it never leaves,
## in which every shadowed light is redrawn every frame (measured in the SGC: 3,938 objects
## drawn a frame instead of 472). Rebuilding the atlas once the view has settled clears it.
func _settle_shadows() -> void:
	if DisplayServer.get_name() == "headless" or _settling:
		return
	_settling = true
	await get_tree().create_timer(SHADOW_SETTLE_S).timeout
	_settling = false
	var viewport := get_viewport()
	if viewport == null:
		return
	var size := viewport.positional_shadow_atlas_size
	if size > 0:
		viewport.positional_shadow_atlas_size = size / 2
		viewport.positional_shadow_atlas_size = size


## Decision D-017:
## - Lost when every operative, in every world, is down.
## - Succeeded when site objectives are complete, no standing operative remains offworld,
##   and at least one operative came home.
func squad_changed() -> void:
	evaluate_outcome()


func requires_survivor_home() -> bool:
	var site_def: Resource = active_site_definition()
	return site_def != null and bool(site_def.get(&"require_survivor_home"))


func is_survivor_safely_home() -> bool:
	if not requires_survivor_home():
		return true
	return survivor_returned_home and not survivor_incapacitated


func evaluate_outcome() -> void:
	if result >= 0 or not multiplayer.is_server():
		return
	var operatives := 0
	var standing := 0
	for world in worlds:
		var state: Vector2i = world.call(&"squad_state")
		operatives += state.x
		standing += state.y
	if operatives > 0 and standing == 0:
		if is_sgc_expedition_enabled():
			expedition_phase = ExpeditionPhase.CONCLUDED
		finish(false)
		return
	if worlds.size() >= 2:
		var site: Node = worlds[1]
		var site_objectives: Variant = site.get(&"objectives")
		var objectives_done: bool = site_objectives != null and bool(site_objectives.call(&"is_complete"))
		var site_squad: Vector2i = site.call(&"squad_state")
		if objectives_done and site_squad.y == 0 and _has_living_returned_operative():
			if requires_survivor_home() and not is_survivor_safely_home():
				record_timeline_event("survivor_left_offworld", {"survivor_incapacitated": survivor_incapacitated})
				if is_sgc_expedition_enabled():
					expedition_phase = ExpeditionPhase.CONCLUDED
				finish(false)
				return
			if is_sgc_expedition_enabled():
				if expedition_phase < ExpeditionPhase.DEBRIEF_READY:
					_enter_debrief_ready_phase()
				return
			finish(true)
			return
		if is_sgc_expedition_enabled() and expedition_phase >= ExpeditionPhase.DEBRIEF_READY:
			return
		publish_withdrawal_status()


func _enter_debrief_ready_phase() -> void:
	expedition_phase = ExpeditionPhase.DEBRIEF_READY
	if worlds.size() >= 2 and is_instance_valid(worlds[1]):
		var site_events: Variant = worlds[1].get(&"events")
		if site_events != null and site_events.has_method(&"stop"):
			site_events.call(&"stop")
	for world: Node in worlds:
		var dialer: Variant = world.get(&"dialing_console")
		if dialer == null and world.has_method(&"find_child"):
			dialer = world.call(&"find_child", "SGCDialingConsole", true, false)
		if dialer != null and dialer.has_method(&"release_stale_dial"):
			dialer.call(&"release_stale_dial", "")
		var gate: StargateRing = world.get(&"stargate_mesh") as StargateRing
		if gate != null and gate.current_state != StargateRing.GateState.INACTIVE:
			gate.close_wormhole()
	debrief_ready_payload = _build_debrief(true)
	last_debrief = debrief_ready_payload
	record_timeline_event("debrief_ready", {
		"returned": debrief_ready_payload.get("returned_operatives", []),
		"home_only": debrief_ready_payload.get("home_only_operatives", []),
		"lost": debrief_ready_payload.get("lost_operatives", []),
		"survivor_status": debrief_ready_payload.get("survivor_status", "")
	})
	if home() != null:
		present(home())
	broadcast_expedition_state()


func _recover_survivor_to_home(site_world: Node, require_extract_zone: bool = true) -> bool:
	if site_world == null or worlds.size() < 2:
		return false
	var home_world: Node = home()
	var site_def: Resource = active_site_definition()
	var site_objectives: Variant = site_world.get(&"objectives")
	var extract_obj: Resource = null
	if site_def != null:
		var def_objs: Variant = site_def.get(&"objectives")
		if def_objs is Array:
			for obj_v: Variant in (def_objs as Array):
				var obj_r := obj_v as Resource
				if obj_r != null and str(obj_r.get(&"kind")) == "extract":
					extract_obj = obj_r
	var site_survivors: Array[Node] = MissionWorld.in_group(site_world, &"mission_survivor")
	var survivor_recovered: bool = site_survivors.is_empty() and not requires_survivor_home()
	var site_gate: StargateRing = site_world.get(&"stargate_mesh") as StargateRing
	if not site_survivors.is_empty():
		survivor_recovered = true
		for s: Node in site_survivors:
			if not is_instance_valid(s) or bool(s.get(&"is_incapacitated")):
				survivor_recovered = false
				if is_instance_valid(s) and bool(s.get(&"is_incapacitated")):
					survivor_incapacitated = true
				break
			if not bool(s.get(&"is_contacted")):
				survivor_recovered = false
				break
			var in_zone: bool = false
			if extract_obj != null and site_objectives != null and site_objectives.has_method(&"inside"):
				in_zone = bool(site_objectives.call(&"inside", s, extract_obj))
			elif not require_extract_zone:
				in_zone = site_gate == null or (s is Node3D and (s as Node3D).global_position.distance_to(site_gate.global_position) <= 12.0)
			if not in_zone and require_extract_zone:
				survivor_recovered = false
				break
			if not in_zone and not require_extract_zone:
				if site_gate == null or not (s is Node3D) or (s as Node3D).global_position.distance_to(site_gate.global_position) > 12.0:
					survivor_recovered = false
					break
	if survivor_recovered and not site_survivors.is_empty():
		survivor_returned_home = true
		survivor_incapacitated = false
		survivor_home_callsign = str(site_survivors[0].get(&"survivor_callsign"))
		var home_allies: Node = home_world.get(&"allies_container") if home_world != null else null
		if home_allies != null and home_allies.get_node_or_null("RescuedSurvivor1") == null:
			var surv_scene := load("res://scenes/entities/MissionSurvivor.tscn") as PackedScene
			if surv_scene != null:
				var home_surv: Node = surv_scene.instantiate()
				home_surv.name = "RescuedSurvivor1"
				home_surv.set(&"survivor_callsign", survivor_home_callsign if not survivor_home_callsign.is_empty() else "LT. VANCE")
				var land_pos: Vector3 = home_world.call(&"return_spawn_position", 99) if home_world.has_method(&"return_spawn_position") else home_allies.global_position
				home_allies.add_child(home_surv, true)
				if home_surv is Node3D:
					(home_surv as Node3D).global_position = land_pos
				if home_surv.has_method(&"mark_extracted_at_sgc"):
					home_surv.call(&"mark_extracted_at_sgc")
		for s: Node in site_survivors:
			if is_instance_valid(s):
				var s_parent: Node = s.get_parent()
				if s_parent != null:
					s_parent.remove_child(s)
				s.queue_free()
	elif not survivor_recovered:
		survivor_returned_home = false
	return survivor_recovered


func complete_direct_extract_return(site_world: Node) -> void:
	if result >= 0 or not multiplayer.is_server() or worlds.size() < 2:
		return
	var site_def: Resource = active_site_definition()
	var mode: String = str(site_def.get(&"return_mode")) if site_def != null else "direct_extract"
	if mode != "direct_extract":
		return
	var home_world: Node = home()
	if home_world != null:
		var home_gate: StargateRing = home_world.get(&"stargate_mesh") as StargateRing
		if home_gate != null and home_gate.is_iris_closed and not home_gate.iris_safety_locked:
			home_gate.set_iris_closed(false)
	var survivor_recovered: bool = _recover_survivor_to_home(site_world, true)
	record_timeline_event("return_authorized", {
		"mode": "direct_extract",
		"survivor_recovered": survivor_recovered
	})
	var p_container: Node = site_world.get(&"players_container") as Node
	if p_container == null:
		return
	var to_return: Array[PlayerController3D] = []
	for child: Node in p_container.get_children():
		var operative := child as PlayerController3D
		if operative != null and operative.health_component != null:
			if not operative.health_component.is_dead and not operative.health_component.is_downed:
				to_return.append(operative)
	for operative: PlayerController3D in to_return:
		if is_instance_valid(operative) and operative.get_parent() == p_container:
			await travel_player(operative, site_world)


func _has_living_returned_operative() -> bool:
	if returned_home.is_empty():
		return false
	var home_world: Node = home()
	if home_world == null:
		return false
	var players_node: Node = home_world.get(&"players_container") as Node
	if players_node == null:
		return true
	for child: Node in players_node.get_children():
		var operative := child as PlayerController3D
		if operative != null and returned_home.has(operative.peer_id):
			var hc: HealthComponent = operative.health_component
			if hc == null or not hc.is_dead:
				return true
	return false


## Server: broadcast clear shared withdrawal / rescue status to both home and offworld HUDs
## so squads distinguish "rally at site", "gate open for home", contested recovery vs loss,
## and standing-at-home rescue opportunities without changing D-017 or adding compulsory consoles.
func publish_withdrawal_status(force: bool = false) -> void:
	if result >= 0 or not is_inside_tree() or multiplayer == null or not multiplayer.is_server() or worlds.size() < 2:
		return
	var home_world: Node = home()
	var site_world: Node = worlds[1]
	var home_squad: Vector2i = home_world.call(&"squad_state")
	var site_squad: Vector2i = site_world.call(&"squad_state")
	var site_objectives: Variant = site_world.get(&"objectives")
	var objectives_done: bool = site_objectives != null and bool(site_objectives.call(&"is_complete"))
	var home_standing: int = home_squad.y
	var site_total: int = site_squad.x
	var site_standing: int = site_squad.y
	var site_downed: int = maxi(0, site_total - site_standing)
	var returned_count: int = returned_home.size()

	var home_text: String = ""
	var site_text: String = ""
	var urgent: bool = false

	if objectives_done:
		if _extraction_start_msec < 0:
			mark_extraction_started()
		var site_gate: StargateRing = site_world.get(&"stargate_mesh") as StargateRing
		var site_dialer: DHDDialer = site_world.get(&"dialing_console") as DHDDialer
		var return_gate_ready: bool = site_dialer == null or (
			site_gate != null
			and site_gate.direction == StargateRing.GateDirection.OUTBOUND
			and site_gate.extraction_authorized
			and site_gate.current_state in [StargateRing.GateState.KAWOOSH, StargateRing.GateState.ACTIVE]
		)
		if not return_gate_ready:
			if site_downed > 0 and site_standing == 0 and home_standing > 0:
				site_text = "AWAY TEAM DOWN — %d STANDING AT SGC CAN DIAL STARGATE TO DEPLOY RESCUE" % home_standing
				home_text = "AWAY TEAM DOWN (%d OFFWORLD) — DIAL STARGATE TO DEPLOY RESCUE OR ABORT" % site_downed
				urgent = true
			elif site_dialer != null and site_dialer.current_phase == DHDDialer.DialPhase.GDO_AUTH:
				site_text = "EARTH WORMHOLE ACTIVE — TRANSMIT GDO IDC AT DHD TO OPEN SGC IRIS"
				home_text = "INCOMING OFFWORLD WORMHOLE — AWAITING AWAY TEAM GDO IDC"
				urgent = true
			elif site_downed > 0 and site_standing > 0:
				site_text = "OBJECTIVES COMPLETE — DIAL EARTH AT DHD & SEND GDO IDC (%d DOWNED: REVIVE OR CROSS WITH LOSSES)" % site_downed
				home_text = "AWAY TEAM READY TO DIAL HOME — %d STANDING, %d DOWNED OFFWORLD" % [site_standing, site_downed]
				urgent = true
			else:
				site_text = "OBJECTIVES COMPLETE — DIAL EARTH AT OFFWORLD DHD & TRANSMIT GDO IDC"
				home_text = "AWAY TEAM OBJECTIVES COMPLETE — AWAITING OFFWORLD DHD & GDO IDC"
				urgent = false
		elif site_downed > 0 and site_standing > 0:
			site_text = "STARGATE OPEN FOR HOME — %d DOWNED OFFWORLD: REVIVE OR CROSS TO RETURN WITH LOSSES" % site_downed
			home_text = "STARGATE OPEN FOR HOME — %d RETURNED | %d STANDING, %d DOWNED OFFWORLD (REVIVE OR CROSS WITH LOSSES)" % [
				returned_count, site_standing, site_downed
			]
			urgent = true
		elif site_downed > 0 and site_standing == 0 and home_standing > 0:
			site_text = "AWAY TEAM DOWN — %d STANDING AT SGC CAN DIAL STARGATE TO DEPLOY RESCUE" % home_standing
			home_text = "AWAY TEAM DOWN (%d OFFWORLD) — DIAL STARGATE TO DEPLOY RESCUE OR ABORT" % site_downed
			urgent = true
		elif returned_count > 0 and site_standing > 0:
			site_text = "STARGATE OPEN FOR HOME — %d RETURNED, %d STANDING OFFWORLD: STEP THROUGH HORIZON" % [
				returned_count, site_standing
			]
			home_text = "STARGATE OPEN FOR HOME — %d RETURNED, WAITING FOR %d STANDING OFFWORLD" % [
				returned_count, site_standing
			]
			urgent = false
		else:
			site_text = "STARGATE OPEN FOR HOME — ALL CLEAR: STEP THROUGH EVENT HORIZON"
			home_text = "RETURN GATE OPEN — AWAY TEAM WITHDRAWING TO SGC"
			urgent = false
	elif site_total > 0 and site_standing == 0 and home_standing > 0:
		site_text = "AWAY TEAM DOWN — %d STANDING AT SGC CAN DIAL STARGATE TO DEPLOY RESCUE" % home_standing
		home_text = "AWAY TEAM DOWN (%d OFFWORLD) — DIAL STARGATE TO DEPLOY RESCUE OR ABORT" % site_downed
		urgent = true
	else:
		return

	if not force and home_text == last_withdrawal_home_text and site_text == last_withdrawal_site_text and urgent == _last_withdrawal_urgent:
		return
	SGCNetworkManager.mission_rpc(self, &"sync_withdrawal_status", [home_text, site_text, urgent])
	sync_withdrawal_status(home_text, site_text, urgent)


func sync_withdrawal_to_peer(peer_id: int) -> void:
	if result >= 0 or not multiplayer.is_server():
		return
	if is_sgc_expedition_enabled():
		sync_expedition_to_peer(peer_id)
	if last_withdrawal_home_text.is_empty() and last_withdrawal_site_text.is_empty():
		return
	if multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer_id):
		sync_withdrawal_status.rpc_id(peer_id, last_withdrawal_home_text, last_withdrawal_site_text, _last_withdrawal_urgent)


@rpc("authority", "call_remote", "reliable")
func sync_withdrawal_status(home_text: String, site_text: String, urgent: bool) -> void:
	if result >= 0:
		return
	last_withdrawal_home_text = home_text
	last_withdrawal_site_text = site_text
	_last_withdrawal_urgent = urgent
	var colour := Color(1.0, 0.72, 0.2) if urgent else Color(0.3, 1.0, 0.5)
	var home_world: Node = home()
	if home_world != null and not home_text.is_empty():
		var home_hud: Variant = home_world.get(&"hud")
		if home_hud != null and not bool(home_hud.get(&"is_mission_ended")):
			home_hud.call(&"update_objective", home_text, colour)
	if worlds.size() >= 2 and not site_text.is_empty():
		var site_hud: Variant = worlds[1].get(&"hud")
		if site_hud != null and not bool(site_hud.get(&"is_mission_ended")):
			site_hud.call(&"update_objective", site_text, colour)


## One result for the whole mission, shown in every world.
func finish(victory: bool) -> void:
	if result >= 0:
		return
	result = 1 if victory else 0
	_finish_msec = Time.get_ticks_msec()
	_sync_fired_optional_triggers()
	var debrief: Dictionary = _build_debrief(victory)
	record_timeline_event("mission_finished", {
		"victory": victory,
		"stealth": str(debrief.get("stealth", "")),
		"lost_count": int(debrief.get("lost_count", 0))
	})

	var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
	if campaign_mgr != null and campaign_mgr.get("is_campaign_active") and multiplayer.is_server() and not is_practice_qualification():
		debrief["pacing"] = get_pacing_metrics()
		var captured_squad: Dictionary = {}
		for world in worlds:
			var p_container: Node = world.get(&"players_container") as Node
			if p_container != null:
				for child in p_container.get_children():
					var p := child as PlayerController3D
					if p != null and not captured_squad.has(p.peer_id):
						captured_squad[p.peer_id] = capture_state(p)
		# Record the completed stage FIRST so finale rating, honors and career records derive
		# from the exact same completed operation (including the final stage).
		var summary_v: Variant = campaign_mgr.call(&"record_stage_completion", debrief, victory, captured_squad)
		if victory and summary_v is Dictionary:
			var summary: Dictionary = summary_v as Dictionary
			if bool(summary.get("completed", false)) and not debrief.is_empty():
				_apply_campaign_finale_summary(debrief, summary)

	last_debrief = debrief

	for world in worlds:
		world.call(&"_finish_mission", victory)
	if not debrief.is_empty():
		SGCNetworkManager.mission_rpc(self, &"sync_debrief", [debrief, victory])
		sync_debrief(debrief, victory)


func _apply_campaign_finale_summary(debrief: Dictionary, summary: Dictionary) -> void:
	var stage_total: int = int(summary.get("total_stages", 3))
	var challenge_text: String = str(summary.get("challenge_summary", MissionDifficulty.tier_name(int(summary.get("difficulty", 0))).to_upper()))
	var camp_grade: String = str(summary.get("rating", debrief.get("rating", "C")))
	var total_losses: int = int(summary.get("total_losses", 0))
	var loss_tag: String = "ALL RETURNED" if total_losses == 0 else ("%d LOSS" % total_losses if total_losses == 1 else "%d LOSSES" % total_losses)
	var honors_arr: Array = (summary.get("honors", []) as Array).duplicate()
	var honors_suffix: String = "" if honors_arr.is_empty() else " | HONORS: %s" % ", ".join(honors_arr)
	debrief["title"] = "CAMPAIGN VICTORY — OPERATION COMPLETE"
	debrief["subtitle"] = "ALL %d STAGES CLEARED | CHALLENGE: %s | SQUAD GRADE: %s (%s)%s" % [
		stage_total, challenge_text, camp_grade, loss_tag, honors_suffix
	]
	debrief["leave"] = "FINALIZE CAMPAIGN"
	debrief["campaign_rating"] = camp_grade
	debrief["campaign_honors"] = honors_arr
	debrief["campaign_total_losses"] = total_losses
	debrief["campaign_challenge"] = challenge_text
	debrief["campaign_total_kills"] = int(summary.get("total_kills", debrief.get("kill_count", 0)))
	debrief["campaign_duration_seconds"] = int(summary.get("total_duration_seconds", debrief.get("duration_seconds", 0)))
	debrief["episode_debrief"] = (summary.get("episode_debrief", {}) as Dictionary).duplicate(true)


func _build_debrief(victory: bool) -> Dictionary:
	if worlds.size() < 2:
		return {}
	_ensure_participants_recorded()
	var home_world: Node = home()
	var site_world: Node = worlds[1]
	var home_players: Node = home_world.get(&"players_container") as Node
	var site_players: Node = site_world.get(&"players_container") as Node

	var returned_names: Array[String] = []
	var home_only_names: Array[String] = []
	var lost_names: Array[String] = []
	var pids: Array = participants.keys()
	pids.sort()
	for pid_v: Variant in pids:
		var pid: int = int(pid_v)
		var label: String = str(participants[pid].get("callsign", "OPERATIVE %d" % pid))
		var hp := home_players.get_node_or_null(str(pid)) as PlayerController3D if home_players != null else null
		var sp := site_players.get_node_or_null(str(pid)) as PlayerController3D if site_players != null else null
		if hp != null:
			var hc: HealthComponent = hp.health_component
			if hc != null and (hc.is_dead or hc.is_downed):
				lost_names.append(label)
			elif returned_home.get(pid, false):
				returned_names.append(label)
			else:
				home_only_names.append(label)
		elif sp != null:
			var sc: HealthComponent = sp.health_component
			if (sc != null and (sc.is_dead or sc.is_downed)) or not victory:
				lost_names.append(label)
		elif went_offworld.get(pid, false) or disconnected_offworld.get(pid, false):
			lost_names.append(label)

	var kills: int = int(site_world.call(&"hostiles_eliminated_count")) if site_world.has_method(&"hostiles_eliminated_count") else 0
	var site_obj: Variant = site_world.get(&"objectives")
	var site_def: Variant = site_world.get(&"definition")
	var obj_done: int = int(site_obj.get(&"index")) if site_obj != null else 0
	var obj_total: int = site_def.objectives.size() if site_def != null else 0
	var stealth: String = str(site_world.call(&"alert_summary")) if site_world.has_method(&"alert_summary") else "UNDETECTED"
	var duration_s: int = maxi(0, (Time.get_ticks_msec() - mission_start_msec) / 1000)

	var ret_text: String = "NONE" if returned_names.is_empty() else "%d (%s)" % [returned_names.size(), ", ".join(returned_names)]
	var lost_text: String = "NONE" if lost_names.is_empty() else "%d (%s)" % [lost_names.size(), ", ".join(lost_names)]
	var home_only_text: String = "NONE" if home_only_names.is_empty() else "%d (%s)" % [home_only_names.size(), ", ".join(home_only_names)]
	var outcome: String = ("ALL AWAY TEAM RETURNED" if lost_names.is_empty() else "RETURNED WITH LOSSES") if victory else ("OPERATION ABORTED" if was_aborted else "SQUAD LOST")

	var tier: int = SGCNetworkManager.DIFFICULTY_EASY
	var run_seed: int = 0
	var active_mods: Array[String] = []
	var variant_label: String = "STANDARD DIRECTIVE"
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if site_world.get("active_difficulty") != null:
		tier = MissionDifficulty.clamp_tier(int(site_world.get("active_difficulty")))
	elif net != null:
		tier = MissionDifficulty.clamp_tier(net.mission_difficulty)
	if site_world.get("active_run_seed") != null:
		run_seed = int(site_world.get("active_run_seed"))
	if site_world.get("active_modifiers") is Array:
		active_mods = MissionDifficulty.sanitize_modifiers(site_world.get("active_modifiers"))
	if site_world.get("active_variant") is Dictionary:
		var site_var: Dictionary = site_world.get("active_variant") as Dictionary
		if not str(site_var.get("objective_variant_label", "")).is_empty():
			variant_label = str(site_var.get("objective_variant_label"))

	var challenge_summary: String = MissionDifficulty.format_challenge_summary(tier, active_mods)
	var stage_rating: String = MissionDifficulty.compute_stage_rating(
		victory, stealth, lost_names.size(), tier, active_mods
	)
	var status_text: String = "STATUS: %s — %s | CHALLENGE: %s | SQUAD GRADE: %s" % [
		outcome, stealth, challenge_summary, stage_rating
	]

	var timer_expired_flag: bool = false
	var site_events: Variant = site_world.get(&"events")
	if site_events != null and site_events.get(&"timer_state") != null:
		timer_expired_flag = int(site_events.get(&"timer_state")) == MissionEvents.TimerState.EXPIRED

	var title_text: String = "EXTRACTION SUCCESSFUL" if victory else ("OPERATION ABORTED" if was_aborted else "MISSION FAILED")
	var subtitle_text: String = (
		"AWAY TEAM DEBRIEF — RETURNED TO SGC"
		if victory
		else ("OPERATION ABORTED — SGC FOLLOW-UP DEBRIEF" if was_aborted else ("EXTRACTION WINDOW EXPIRED — SGC DEBRIEF" if timer_expired_flag else "OFFWORLD OPERATION FAILED — SGC DEBRIEF"))
	)
	var leave_text: String = "RETURN TO SGC BRIEFING"

	var site_target_code: String = EXPEDITION_TARGET_CODE
	var use_authored_op: bool = site_def != null and site_def.has_method(&"has_operation_brief") and bool(site_def.call(&"has_operation_brief"))
	if use_authored_op and not str(site_def.get(&"target_code")).strip_edges().is_empty():
		site_target_code = str(site_def.get(&"target_code")).strip_edges()

	var survivor_status: String = ""
	var site_survivors: Array[Node] = MissionWorld.in_group(site_world, &"mission_survivor")
	var home_survivors: Array[Node] = MissionWorld.in_group(home_world, &"mission_survivor")
	if requires_survivor_home():
		if survivor_incapacitated:
			survivor_status = "INCAPACITATED OFFWORLD"
		elif victory and is_survivor_safely_home():
			var recovered_label: String = survivor_home_callsign if not survivor_home_callsign.is_empty() else "LT. VANCE"
			survivor_status = "RECOVERED ALIVE AT SGC (%s)" % recovered_label
		elif not home_survivors.is_empty():
			survivor_status = "RECOVERED ALIVE AT SGC"
		else:
			survivor_status = "STILL OFFWORLD — NOT RECOVERED"
	elif not site_survivors.is_empty():
		var s0: Node = site_survivors[0]
		if is_instance_valid(s0):
			if bool(s0.get(&"is_incapacitated")):
				survivor_status = "INCAPACITATED"
			elif victory and bool(s0.get(&"is_contacted")):
				survivor_status = "RECOVERED TO SGC"
			elif s0.has_method(&"status_summary"):
				survivor_status = str(s0.call(&"status_summary"))
			else:
				survivor_status = "IN FIELD"

	var evidence_items: Array[String] = []
	if victory and not returned_names.is_empty() and is_survivor_safely_home():
		var authored_ev: Variant = site_def.get(&"debrief_evidence") if use_authored_op else null
		if authored_ev is PackedStringArray and not (authored_ev as PackedStringArray).is_empty():
			for item_ev: String in (authored_ev as PackedStringArray):
				evidence_items.append(item_ev)
		else:
			if obj_done >= 1:
				evidence_items.append("Goa'uld Outpost Power Grid Schematic")
			if obj_done >= 2:
				evidence_items.append("P3X-421 Naquadah Logistics & Command Ledger")
		if evidence_items.is_empty():
			evidence_items.append("Minimal Stargate Telemetry")
	else:
		evidence_items.append("NONE — offworld data never reached Earth")

	var next_impact: String = ""
	if victory:
		if lost_names.is_empty() and stealth == "UNDETECTED":
			var authored_vic: String = str(site_def.get(&"next_assignment_victory")) if use_authored_op else ""
			next_impact = authored_vic if not authored_vic.strip_edges().is_empty() else "Goa'uld garrison remains unaware of SGC reconnaissance; full outpost routes and Ha'tak orbital staging intel unlocked."
		elif lost_names.is_empty():
			var authored_alt: String = str(site_def.get(&"next_assignment_alerted")) if use_authored_op else ""
			next_impact = authored_alt if not authored_alt.strip_edges().is_empty() else "%s intel secured despite alert contact; next Goa'uld sector alerts elevated (+patrol readiness)." % site_target_code
		else:
			next_impact = "Intel reached Earth with away-team losses (%s); SGC CSAR & Command review required before next deployment." % ", ".join(lost_names)
	elif was_aborted:
		if not went_offworld.is_empty():
			next_impact = "Operation aborted before extraction; offworld team lost and %s target remains unresolved — re-brief at Level 27 to retry." % site_target_code
		else:
			next_impact = "Operation aborted prior to deployment; gate address held in SGC standby — re-brief at Level 27 when ready to retry."
	elif requires_survivor_home() and not is_survivor_safely_home() and not returned_names.is_empty():
		title_text = "RESCUE INCOMPLETE — SURVIVOR LEFT OFFWORLD"
		outcome = "SURVIVOR LOST OFFWORLD"
		status_text = "STATUS: %s — %s | CHALLENGE: %s | SQUAD GRADE: %s" % [
			outcome, stealth, challenge_summary, stage_rating
		]
		next_impact = "Operatives returned to SGC while stranded survivor remained offworld on %s; CSAR rescue incomplete — re-brief at Level 27 to retry." % site_target_code
	elif timer_expired_flag:
		next_impact = "Extraction deadline expired before away team crossed home from %s; SGC lockdown protocols active until re-briefing and retry on Level 27." % site_target_code
	else:
		var authored_fail: String = str(site_def.get(&"next_assignment_failure")) if use_authored_op else ""
		next_impact = authored_fail if not authored_fail.strip_edges().is_empty() else "Entire active element lost on %s; SGC lockdown protocols active until re-briefing and retry on Level 27." % site_target_code

	if is_sgc_expedition_enabled() and not victory:
		subtitle_text = "%s | STAYED SGC: %s | EVIDENCE: %s" % [
			"ABORT FOLLOW-UP" if was_aborted else "FAILURE FOLLOW-UP",
			home_only_text,
			"; ".join(evidence_items)
		]

	var next_stage_title: String = ""
	var carried_summary: String = ""
	var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
	if campaign_mgr != null and campaign_mgr.get("is_campaign_active"):
		var stage_idx: int = int(campaign_mgr.get("current_stage_index"))
		var camp_res: Variant = campaign_mgr.get("active_campaign")
		var stage_total: int = int(camp_res.stage_count()) if camp_res != null else 3
		var stage_data: Dictionary = campaign_mgr.call(&"get_current_stage")
		var stage_title: String = str(stage_data.get("stage_title", "Stage %d" % (stage_idx + 1)))
		if run_seed <= 0:
			run_seed = int(campaign_mgr.get("run_seed"))
		if victory:
			if stage_idx + 1 < stage_total:
				var next_data: Dictionary = camp_res.get_stage(stage_idx + 1) if camp_res != null else {}
				next_stage_title = str(next_data.get("stage_title", "Stage %d" % (stage_idx + 2)))
				carried_summary = _format_live_carryover_preview()
				if carried_summary.is_empty() and campaign_mgr.has_method(&"format_carryover_summary"):
					carried_summary = str(campaign_mgr.call(&"format_carryover_summary"))
				title_text = "STAGE %d SECURED: %s" % [stage_idx + 1, stage_title.to_upper()]
				subtitle_text = "INTEL SECURED: %s | NEXT: %s | CARRIED: %s (RESUPPLY IN SGC ARMOURY)" % [
					str(stage_data.get("intel_unlocked_description", "GATE TELEMETRY ACQUIRED")),
					next_stage_title,
					carried_summary
				]
				leave_text = "PROCEED TO NEXT STAGE (STAGE %d/%d)" % [stage_idx + 2, stage_total]
			else:
				# Final campaign summary fields are populated immediately after record_stage_completion()
				# so the final stage is included in rating, honors, and career history identically.
				title_text = "CAMPAIGN VICTORY — OPERATION COMPLETE"
				subtitle_text = "ALL %d STAGES CLEARED | CHALLENGE: %s | SQUAD GRADE: %s" % [
					stage_total, challenge_summary, stage_rating
				]
				leave_text = "FINALIZE CAMPAIGN"
		else:
			title_text = "STAGE %d COMPROMISED: %s" % [stage_idx + 1, stage_title.to_upper()]
			subtitle_text = "RETRY REPLAYS STAGE %d (SEED #%d) WITH PRIOR CARRYOVER PRESERVED — TACTICAL WITHDRAWAL" % [
				stage_idx + 1, run_seed
			]
			leave_text = "RETURN TO SGC BRIEFING"

	return {
		"title": title_text,
		"subtitle": subtitle_text,
		"time": "MISSION DURATION: %02d:%02d" % [duration_s / 60, duration_s % 60],
		"kills": "HOSTILES ELIMINATED: %d" % kills,
		"objectives": "OBJECTIVES COMPLETE: %d / %d" % [obj_done, obj_total],
		"squad": "RETURNED: %s | LOST: %s" % [ret_text, lost_text],
		"status": status_text,
		"leave": leave_text,
		"kill_count": kills,
		"duration_seconds": duration_s,
		"stealth": stealth,
		"lost_count": lost_names.size(),
		"returned_operatives": returned_names,
		"home_only_operatives": home_only_names,
		"lost_operatives": lost_names,
		"home_only_text": home_only_text,
		"is_sgc_expedition": is_sgc_expedition_enabled(),
		"practice_only": is_practice_qualification(),
		"career_impact": "EXCLUDED FROM CAREER RECORDS (PRACTICE QUALIFICATION)" if is_practice_qualification() else "",
		"recommended_next_mission_id": str(site_def.get(&"recommended_next_mission_id")) if use_authored_op else "",
		"evidence_recovered": evidence_items,
		"next_assignment_impact": next_impact,
		"survivor_status": survivor_status,
		"target_code": site_target_code,
		"was_aborted": was_aborted,
		"difficulty": tier,
		"challenge_summary": challenge_summary,
		"rating": stage_rating,
		"run_seed": run_seed,
		"variant_label": variant_label,
		"next_stage_title": next_stage_title,
		"carried_summary": carried_summary,
		"pacing": get_pacing_metrics()
	}


func _format_live_carryover_preview() -> String:
	var parts: Array[String] = []
	var seen: Dictionary = {}
	for world in worlds:
		var p_container: Node = world.get(&"players_container") as Node
		if p_container == null:
			continue
		for child in p_container.get_children():
			var p := child as PlayerController3D
			if p == null or seen.has(p.peer_id):
				continue
			seen[p.peer_id] = true
			var hp: int = int(round(p.health_component.current_health)) if p.health_component != null else 100
			var max_hp: int = int(round(p.health_component.max_health)) if p.health_component != null else 100
			var label: String = str(participants.get(p.peer_id, {}).get("callsign", p.player_callsign))
			parts.append("%s (HP %d/%d, C4 %d, CLAYMORE %d)" % [label, hp, max_hp, p.c4_charges_remaining, p.claymore_charges])
	return " | ".join(parts)


@rpc("authority", "call_local", "reliable")
func sync_debrief(debrief: Dictionary, victory: bool) -> void:
	result = 1 if victory else 0
	last_debrief = debrief
	if victory and home() != null:
		present(home())
	for world in worlds:
		var world_hud: Variant = world.get(&"hud")
		if world_hud != null:
			if debrief.has("kill_count"):
				world_hud.set(&"total_kills", int(debrief["kill_count"]))
			if debrief.has("duration_seconds"):
				world_hud.set(&"mission_seconds", float(debrief["duration_seconds"]))
			world_hud.call(&"set_debrief", debrief)


signal player_traveled(peer_id: int, from_world: Node, to_world: Node)


## Gathers an operative's carried state before removing them from a world.
func capture_state(player: PlayerController3D) -> Dictionary:
	var net: SGCNetworkManager = null
	if is_inside_tree():
		net = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	elif is_instance_valid(player) and player.is_inside_tree():
		net = player.get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	var identity: String = ""
	if net != null and net.peers.has(player.controller_peer()):
		identity = str((net.peers[player.controller_peer()] as Dictionary).get("identity", ""))
	if player.squad_slot_id >= 0:
		identity = "squad:" + player.squad_member_id
	var state: Dictionary = {
		"peer_id": player.peer_id,
		"squad_loadout": player.squad_loadout.duplicate(true),
		"player_identity": identity,
		"class_id": player.class_id,
		"player_callsign": player.player_callsign,
		"active_slot": player.active_slot,
		"primary_weapon_id": player.primary_weapon_id,
		"secondary_weapon_id": player.secondary_weapon_id,
		"turret_cooldown": player.turret_cooldown,
		"melee_cooldown": player.melee_cooldown,
		"server_melee_cooldown": player._server_melee_cooldown,
		"knife_cooldown": player.knife_throw_cooldown,
		"disorientation": player.disorientation_timer,
		"disorientation_speed": player.disorientation_speed_scale,
		"external_impulse": [player.external_impulse_velocity.x, player.external_impulse_velocity.y, player.external_impulse_velocity.z],
		"aid_remaining_ms": maxi(0, player._next_field_aid_ms - Time.get_ticks_msec()),
		"share_remaining_ms": maxi(0, player._next_ammo_share_ms - Time.get_ticks_msec()),
		"claymore_charges": player.claymore_charges,
		"c4_charges_remaining": player.c4_charges_remaining,
		"smoke_grenades_count": player.smoke_grenades_count,
		"throwing_knives_count": player.throwing_knives_count,
		"deployable_shields_count": player.deployable_shields_count,
		"medkit_charges": player.medkit_charges,
		"is_carrying_patch_rom": player.is_carrying_patch_rom,
		"dev_god_mode": player.dev_god_mode,
		"dev_noclip": player.dev_noclip,
		"dev_invisible_to_ai": player.dev_invisible_to_ai,
		"weapons": {}
	}
	var health: HealthComponent = player.health_component
	if health != null:
		state["health"] = health.current_health
		state["max_health"] = health.max_health
		state["is_downed"] = health.is_downed
		state["is_dead"] = health.is_dead
		state["is_stunned"] = health.is_stunned
		state["stun_timer"] = health.stun_timer
		state["bleedout_timer"] = health.bleedout_timer
	if player.current_weapon != null:
		state["weapons"][player.current_weapon.weapon_id] = {
			"current_ammo": player.current_weapon.current_ammo,
			"reserve_ammo": player.current_weapon.reserve_ammo,
			"current_heat": player.current_weapon.current_heat,
			"is_overheated": player.current_weapon.is_overheated,
			"is_reloading": player.current_weapon.is_reloading
		}
	for wid: String in player._weapon_inventory:
		var w: WeaponBase = player._weapon_inventory[wid] as WeaponBase
		if is_instance_valid(w) and not state["weapons"].has(wid):
			state["weapons"][wid] = {
				"current_ammo": w.current_ammo,
				"reserve_ammo": w.reserve_ammo,
				"current_heat": w.current_heat,
				"is_overheated": w.is_overheated,
				"is_reloading": w.is_reloading
			}
	return state


## Applies captured state to a newly spawned operative in the destination world.
func apply_state(player: PlayerController3D, state: Dictionary) -> void:
	if player.squad_slot_id >= 0 and state.get("squad_loadout") is Dictionary:
		var carried: Dictionary = state.squad_loadout
		if str(carried.get("member_id", "")) == player.squad_member_id and SquadCatalog.validate_slot(carried).is_empty():
			player.squad_loadout = carried.duplicate(true)
	if state.has("class_id") and player.class_id != state["class_id"]:
		player.class_id = state["class_id"]
	if state.has("player_callsign"):
		player.player_callsign = state["player_callsign"]
	var health: HealthComponent = player.health_component
	if health != null:
		if state.has("max_health"):
			health.max_health = state["max_health"]
		if state.has("health"):
			health.current_health = state["health"]
		if state.get("is_downed", false):
			health.is_downed = true
			health.bleedout_timer = state.get("bleedout_timer", 30.0)
		if state.get("is_stunned", false):
			health.is_stunned = true
			health.stun_timer = state.get("stun_timer", 0.0)
		health.health_changed.emit(health.current_health, health.max_health)
		health._publish_state()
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
	if state.has("primary_weapon_id"):
		player.primary_weapon_id = str(state["primary_weapon_id"])
	if state.has("secondary_weapon_id"):
		player.secondary_weapon_id = str(state["secondary_weapon_id"])
	if state.has("active_slot"):
		player._equip_slot_local(state["active_slot"])
	if player.current_weapon != null:
		player.weapon_ammo_changed.emit(player.current_weapon.current_ammo, player.current_weapon.reserve_ammo)
	player._broadcast_weapon_state()
	player.turret_cooldown = state.get("turret_cooldown", 0.0)
	player.melee_cooldown = float(state.get("melee_cooldown", 0.0))
	player._server_melee_cooldown = float(state.get("server_melee_cooldown", 0.0))
	player.knife_throw_cooldown = float(state.get("knife_cooldown", 0.0))
	player.disorientation_timer = float(state.get("disorientation", 0.0))
	player.disorientation_speed_scale = float(state.get("disorientation_speed", 1.0))
	var impulse_data: Variant = state.get("external_impulse", [])
	player.external_impulse_velocity = Vector3(float(impulse_data[0]), float(impulse_data[1]), float(impulse_data[2])) if impulse_data is Array and impulse_data.size() == 3 else Vector3.ZERO
	player._next_field_aid_ms = Time.get_ticks_msec() + int(state.get("aid_remaining_ms", 0))
	player._next_ammo_share_ms = Time.get_ticks_msec() + int(state.get("share_remaining_ms", 0))
	player.claymore_charges = state.get("claymore_charges", player.claymore_charges)
	player.c4_charges_remaining = state.get("c4_charges_remaining", player.c4_charges_remaining)
	player.smoke_grenades_count = state.get("smoke_grenades_count", player.smoke_grenades_count)
	player.throwing_knives_count = state.get("throwing_knives_count", player.throwing_knives_count)
	player.deployable_shields_count = state.get("deployable_shields_count", player.deployable_shields_count)
	player.medkit_charges = state.get("medkit_charges", player.max_medkit_charges() if state.get("class_id", player.class_id) == SGCNetworkManager.CLASS_CARTER_TECH else 0)
	player.restrict_field_inventory()
	player.is_carrying_patch_rom = state.get("is_carrying_patch_rom", false)
	if bool(state.get("dev_god_mode", false)) or player.dev_god_mode:
		player.set_dev_god_mode(bool(state.get("dev_god_mode", false)))
	if bool(state.get("dev_noclip", false)) or player.dev_noclip:
		player.set_dev_noclip(bool(state.get("dev_noclip", false)))
	if bool(state.get("dev_invisible_to_ai", false)) or player.dev_invisible_to_ai:
		player.set_dev_invisible_to_ai(bool(state.get("dev_invisible_to_ai", false)))


const TRANSIT_EMERGE_DURATION_S: float = 0.42
const TRANSIT_ANIMATION_DURATION_S: float = 0.95

## Moves one operative from its current world to the destination world.
func travel_player(player: PlayerController3D, from_world: Node = null) -> void:
	if result >= 0 or not multiplayer.is_server() or player == null or worlds.size() < 2:
		return
	var peer_id: int = player.peer_id
	if from_world == null:
		from_world = world_of(peer_id)
	var to_world: Node = worlds[1] if from_world == home() else home()
	if to_world == from_world:
		return
	if from_world != home() and to_world == home():
		var site_objectives: Variant = from_world.get(&"objectives")
		if site_objectives != null and not bool(site_objectives.call(&"is_complete")):
			return
	var to_gate: StargateRing = to_world.get(&"stargate_mesh") as StargateRing
	if to_gate != null and to_gate.is_iris_closed:
		var from_gate_check: StargateRing = from_world.get(&"stargate_mesh") as StargateRing
		if from_gate_check != null:
			var block_msg: String = to_gate.iris_lockout_message() if to_gate.iris_safety_locked else "DESTINATION IRIS CLOSED — TRANSIT BLOCKED"
			from_gate_check.travel_blocked.emit(player, block_msg)
		return
	if _traveling.has(peer_id):
		return
	if to_gate != null and to_gate.is_iris_blocking():
		_traveling[peer_id] = true
		var deadline_ms: int = Time.get_ticks_msec() + int((to_gate.iris_transit_duration_s + 0.5) * 1000.0)
		while is_instance_valid(to_gate) and is_instance_valid(player) and result < 0 and to_gate.is_iris_blocking() and not to_gate.is_iris_closed and Time.get_ticks_msec() < deadline_ms:
			await get_tree().process_frame
		_traveling.erase(peer_id)
		if not is_instance_valid(player) or result >= 0:
			return
		if is_instance_valid(to_gate) and to_gate.is_iris_blocking():
			var mid_from_gate: StargateRing = from_world.get(&"stargate_mesh") as StargateRing
			if mid_from_gate != null:
				var mid_msg: String = to_gate.iris_lockout_message() if to_gate.iris_safety_locked else "DESTINATION IRIS CLOSED — TRANSIT BLOCKED"
				mid_from_gate.travel_blocked.emit(player, mid_msg)
			return
	var net: Node = get_node_or_null("/root/NetworkManager")
	if net != null and net.is_in_active_session() and multiplayer == net.multiplayer:
		_traveling[peer_id] = true
		var transfer_token: int = await net.begin_player_transfer(player)
		_traveling.erase(peer_id)
		if transfer_token < 0 or not is_instance_valid(player) or result >= 0:
			if transfer_token > 0 and is_instance_valid(player):
				net.abort_player_transfer(player.get_multiplayer_authority(), transfer_token)
			return
		var post_to_gate: StargateRing = to_world.get(&"stargate_mesh") as StargateRing
		if post_to_gate != null and post_to_gate.is_iris_closed:
			net.abort_player_transfer(player.get_multiplayer_authority(), transfer_token)
			var post_from_gate: StargateRing = from_world.get(&"stargate_mesh") as StargateRing
			if post_from_gate != null:
				var post_msg: String = post_to_gate.iris_lockout_message() if post_to_gate.iris_safety_locked else "DESTINATION IRIS CLOSED — TRANSIT BLOCKED"
				post_from_gate.travel_blocked.emit(player, post_msg)
			return
	if not participants.has(peer_id):
		var label: String = player.player_callsign
		if label == "OPERATIVE" and peer_id != 1:
			label = "OPERATIVE %d" % peer_id
		record_participant(peer_id, player.class_id, label)

	var state: Dictionary = capture_state(player)

	# Despawn from from_world
	var players_container: Node3D = from_world.get("players_container") as Node3D
	if players_container == null or not players_container.has_node(str(peer_id)):
		return
	players_container.remove_child(player)
	player.queue_free()

	# Keep outgoing wormhole active for a short linger after transit and open destination receiving horizon.
	var from_gate: StargateRing = from_world.get(&"stargate_mesh") as StargateRing
	if from_gate != null and from_gate.current_state == StargateRing.GateState.ACTIVE:
		from_gate.schedule_post_transit_close()
	if to_gate != null:
		to_gate.open_inbound_transit_horizon()

	# Record new world placement and travel history
	place(peer_id, to_world)
	if to_world != home():
		went_offworld[peer_id] = true
		if _deploy_msec < 0:
			_deploy_msec = Time.get_ticks_msec()
		record_timeline_event("deploy_transit", {"peer_id": peer_id})
		if is_sgc_expedition_enabled() and expedition_phase < ExpeditionPhase.DEPLOYED:
			expedition_phase = ExpeditionPhase.DEPLOYED
			broadcast_expedition_state()
	elif from_world != home():
		returned_home[peer_id] = true
		record_timeline_event("return_transit", {"peer_id": peer_id})
		if requires_survivor_home() and not survivor_returned_home:
			var site_objs: Variant = from_world.get(&"objectives")
			if site_objs != null and bool(site_objs.call(&"is_complete")):
				_recover_survivor_to_home(from_world, false)

	# Compute destination landing spot and event-horizon emergence point
	var landing_pos: Vector3
	if to_world == home() and to_world.has_method(&"return_spawn_position"):
		landing_pos = to_world.call(&"return_spawn_position", peer_id)
	else:
		var spawns_container: Node3D = to_world.get("spawns_container") as Node3D
		var spawn_points: Array[Node] = spawns_container.get_children() if spawns_container != null else []
		landing_pos = (spawn_points[0] as Node3D).global_position if not spawn_points.is_empty() else (to_world as Node3D).global_position
	var horizon_pos: Vector3 = to_gate.horizon_exit_position(peer_id, landing_pos.y) if to_gate != null else landing_pos
	to_world.call(&"_spawn_player", peer_id, state.get("class_id", SGCNetworkManager.CLASS_SG3_HEAVY), horizon_pos)

	var target_players: Node3D = to_world.get("players_container") as Node3D
	if target_players != null:
		var new_player := target_players.get_node_or_null(str(peer_id)) as PlayerController3D
		if new_player != null:
			apply_state(new_player, state)
			if to_gate != null:
				new_player.rotation.y = to_gate.horizon_exit_yaw()
			elif to_world == home():
				new_player.rotation.y = PI
			if horizon_pos.distance_to(landing_pos) > 0.15:
				new_player.begin_wormhole_emerge(horizon_pos, landing_pos, TRANSIT_EMERGE_DURATION_S)

	# Synchronize presentation switch & wormhole transit animation + emerge to the travelling client
	if multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(_squad().peer_for_operative(peer_id)):
		sync_presentation_change.rpc_id(_squad().peer_for_operative(peer_id), worlds.find(to_world))
		sync_wormhole_transit.rpc_id(_squad().peer_for_operative(peer_id), worlds.find(to_world), TRANSIT_ANIMATION_DURATION_S, peer_id, horizon_pos, landing_pos, TRANSIT_EMERGE_DURATION_S)
	var local_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	if _squad().peer_for_operative(peer_id) == local_id:
		present(to_world)
		_play_transit_hud(to_world, TRANSIT_ANIMATION_DURATION_S)

	if _squad().active() and _squad().peer_for_operative(peer_id) > 0 and from_gate != null:
		for child: Node in players_container.get_children():
			var follower := child as PlayerController3D
			if follower != null and follower.controller_peer() == 0 and follower.squad_brain != null and str(follower.squad_brain.get("order")) == "follow":
				var goal := from_gate.global_position - from_gate.global_basis.z * 0.8
				goal.y = follower.global_position.y
				follower.squad_brain.set("transit_goal", goal)
	player_traveled.emit(peer_id, from_world, to_world)
	evaluate_outcome()


## Teleports an operative directly to a destination in the same or a sibling world (Dev Console / UAT helper).
func dev_teleport_player(player: PlayerController3D, target_world: Node, dest: Vector3) -> PlayerController3D:
	if player == null or not is_instance_valid(player):
		return null
	var from_world: Node = MissionWorld.of(player)
	if from_world == null:
		from_world = world_of(player.peer_id)
	if target_world == null or not is_instance_valid(target_world):
		target_world = from_world
	if player.mounted_turret != null and is_instance_valid(player.mounted_turret):
		player.mounted_turret.dismount()
		player.mounted_turret = null
	if target_world == from_world or target_world == null or worlds.find(target_world) < 0:
		player.global_position = dest
		player.velocity = Vector3.ZERO
		player._reset_camera_follow()
		return player
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return player

	var peer_id: int = player.peer_id
	if not participants.has(peer_id):
		var label: String = player.player_callsign
		if label == "OPERATIVE" and peer_id != 1:
			label = "OPERATIVE %d" % peer_id
		record_participant(peer_id, player.class_id, label)

	var state: Dictionary = capture_state(player)
	var players_container: Node3D = from_world.get(&"players_container") as Node3D
	if players_container == null or not players_container.has_node(str(peer_id)):
		return player
	players_container.remove_child(player)
	player.queue_free()

	place(peer_id, target_world)
	if target_world != home():
		went_offworld[peer_id] = true
		if _deploy_msec < 0:
			_deploy_msec = Time.get_ticks_msec()
		record_timeline_event("deploy_transit", {"peer_id": peer_id})
		if is_sgc_expedition_enabled() and expedition_phase < ExpeditionPhase.DEPLOYED:
			expedition_phase = ExpeditionPhase.DEPLOYED
			broadcast_expedition_state()
	elif from_world != home():
		returned_home[peer_id] = true
		record_timeline_event("return_transit", {"peer_id": peer_id})
		if requires_survivor_home() and not survivor_returned_home:
			var site_objs: Variant = from_world.get(&"objectives")
			if site_objs != null and bool(site_objs.call(&"is_complete")):
				_recover_survivor_to_home(from_world, false)

	target_world.call(&"_spawn_player", peer_id, state.get("class_id", SGCNetworkManager.CLASS_SG3_HEAVY), dest)
	var new_player: PlayerController3D = null
	var target_players: Node3D = target_world.get(&"players_container") as Node3D
	if target_players != null:
		new_player = target_players.get_node_or_null(str(peer_id)) as PlayerController3D
		if new_player != null:
			apply_state(new_player, state)
			new_player.global_position = dest
			new_player.velocity = Vector3.ZERO
			new_player._reset_camera_follow()

	if multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(_squad().peer_for_operative(peer_id)):
		sync_presentation_change.rpc_id(_squad().peer_for_operative(peer_id), worlds.find(target_world))
	var local_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	if _squad().peer_for_operative(peer_id) == local_id:
		present(target_world)

	player_traveled.emit(peer_id, from_world, target_world)
	return new_player


@rpc("authority", "call_local", "reliable")
func sync_presentation_change(world_index: int) -> void:
	if world_index >= 0 and world_index < worlds.size():
		present(worlds[world_index])


@rpc("authority", "call_remote", "reliable")
func sync_wormhole_transit(world_index: int, duration_s: float, peer_id: int = 0, horizon_pos: Vector3 = Vector3.ZERO, landing_pos: Vector3 = Vector3.ZERO, emerge_duration_s: float = 0.0) -> void:
	if world_index >= 0 and world_index < worlds.size():
		var target_world: Node = worlds[world_index]
		present(target_world)
		_play_transit_hud(target_world, duration_s)
		if peer_id != 0 and emerge_duration_s > 0.0 and horizon_pos.distance_to(landing_pos) > 0.15:
			var pc_container: Node = target_world.get("players_container") as Node
			if pc_container != null:
				var pc := pc_container.get_node_or_null(str(peer_id)) as PlayerController3D
				if pc != null:
					pc.begin_wormhole_emerge(horizon_pos, landing_pos, emerge_duration_s)


func _play_transit_hud(world: Node, duration_s: float) -> void:
	var world_hud: Variant = world.get(&"hud") if world != null else null
	if world_hud != null and world_hud.has_method(&"play_wormhole_transit"):
		world_hud.call(&"play_wormhole_transit", duration_s)


func abort_mission() -> void:
	if not multiplayer.is_server():
		return
	was_aborted = true
	if is_sgc_expedition_enabled():
		expedition_phase = ExpeditionPhase.CONCLUDED
	finish(false)


## Sprint 56-58: SGC Expedition Mission-Start Helpers & Synchronization
func is_sgc_expedition_enabled() -> bool:
	if worlds.size() < 2:
		return false
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net == null or net.selected_mission_id not in EXPEDITION_MISSION_IDS:
		return false
	var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
	if campaign_mgr != null and bool(campaign_mgr.get("is_campaign_active")):
		return false
	return true


func is_campaign_expedition() -> bool:
	if worlds.size() < 2:
		return false
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net == null or net.selected_mission_id not in [SGCNetworkManager.MISSION_CAMPAIGN_OPERATION, SGCNetworkManager.MISSION_DOMINION_CAMPAIGN]:
		return false
	var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
	return campaign_mgr != null and bool(campaign_mgr.get("is_campaign_active"))


func is_practice_qualification() -> bool:
	var site_def: Resource = active_site_definition()
	if site_def != null and bool(site_def.get(&"practice_only")):
		return true
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	return net != null and net.selected_mission_id == SGCNetworkManager.MISSION_QUALIFICATION_SURVEY


func supports_withdrawal_variants() -> bool:
	if not is_sgc_expedition_enabled():
		return false
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	return net != null and net.selected_mission_id == SGCNetworkManager.MISSION_TRAVEL_INFILTRATION


func _find_withdrawal_variant(variant_id: String) -> Dictionary:
	for entry: Dictionary in OUTPOST_WITHDRAWAL_VARIANTS:
		if str(entry.get("id", "")) == variant_id:
			return entry
	return {}


func _apply_site_withdrawal_variant(variant_id: String) -> void:
	if worlds.size() < 2 or not is_instance_valid(worlds[1]):
		return
	var entry: Dictionary = _find_withdrawal_variant(variant_id)
	if entry.is_empty():
		return
	var path: String = str(entry.get("path", ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	var new_def: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
	if new_def != null and worlds[1].has_method(&"apply_runtime_orders_definition"):
		worlds[1].call(&"apply_runtime_orders_definition", new_def)


func _peer_transport_ready(net: SGCNetworkManager, peer_id: int) -> bool:
	if net != null:
		return net.is_peer_transport_connected(peer_id)
	return multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer_id)


func _refresh_dedicated_commander() -> void:
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net == null or not net.is_dedicated_server:
		return
	if dedicated_commander_peer_id > 0 and _peer_transport_ready(net, dedicated_commander_peer_id):
		return
	var peer_ids: Array = []
	for pid: int in multiplayer.get_peers():
		if pid != 1 and _peer_transport_ready(net, pid):
			peer_ids.append(pid)
	peer_ids.sort()
	dedicated_commander_peer_id = int(peer_ids[0]) if not peer_ids.is_empty() else 0


func _refresh_dedicated_commander_on_disconnect() -> void:
	# Wait until ENet finishes draining any simultaneous disconnect batch before
	# selecting a replacement commander and broadcasting updated expedition state.
	if not is_inside_tree() or multiplayer == null or not multiplayer.has_multiplayer_peer():
		return
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net == null or not net.is_in_active_session() or not multiplayer.is_server():
		return
	_refresh_dedicated_commander()
	if is_sgc_expedition_enabled():
		broadcast_expedition_state()


func on_peer_joined_expedition(peer_id: int) -> void:
	if not multiplayer.is_server() or not is_sgc_expedition_enabled():
		return
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and net.is_dedicated_server and peer_id != 1:
		if dedicated_commander_peer_id == 0 or not _peer_transport_ready(net, dedicated_commander_peer_id):
			dedicated_commander_peer_id = peer_id
			broadcast_expedition_state()


func commander_peer_id() -> int:
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if (net != null and net.is_dedicated_server) or is_dedicated_session:
		if dedicated_commander_peer_id > 0:
			return dedicated_commander_peer_id
		if multiplayer.is_server():
			_refresh_dedicated_commander()
		return dedicated_commander_peer_id
	return 1


func can_authorize_orders(peer_id: int) -> bool:
	var cmd_id: int = commander_peer_id()
	return cmd_id > 0 and peer_id == cmd_id


func are_orders_authorized() -> bool:
	if not is_sgc_expedition_enabled():
		return true
	return orders_authorized


func get_expedition_brief() -> Dictionary:
	var site_def: Resource = active_site_definition()
	var use_authored: bool = site_def != null and site_def.has_method(&"has_operation_brief") and bool(site_def.call(&"has_operation_brief"))
	var preview: Dictionary = site_def.call(&"build_orders_preview") as Dictionary if use_authored and site_def.has_method(&"build_orders_preview") else {}
	var target_label: String = str(preview.get("target_code", EXPEDITION_TARGET_CODE))
	if target_label.strip_edges().is_empty():
		target_label = EXPEDITION_TARGET_CODE
	var ret_mode: String = str(preview.get("return_mode", "stargate_dhd"))
	var is_camp: bool = is_campaign_expedition()
	var route_cue: String = "Report to Level 27 Briefing Terminal for host orders."
	var effective_phase: int = expedition_phase
	var effective_auth: bool = orders_authorized
	if is_camp:
		effective_auth = true
		effective_phase = ExpeditionPhase.DEPLOYED if not went_offworld.is_empty() else ExpeditionPhase.ORDERS_AUTHORIZED
		route_cue = "Campaign dossier active: Gear up at Level 28 Armoury, then dial Gate at Control Room."
	else:
		match expedition_phase:
			ExpeditionPhase.ORDERS_AUTHORIZED:
				route_cue = "Orders authorized: Verify gear at Level 28 Armoury, then dial Gate at Control Room."
			ExpeditionPhase.DEPLOYED:
				route_cue = (
					"Away team deployed to %s; complete objectives & assemble at extraction zone." % target_label
					if ret_mode == "direct_extract"
					else "Away team deployed to %s; complete objectives & dial Earth with GDO IDC." % target_label
				)
			ExpeditionPhase.DEBRIEF_READY:
				route_cue = "Returned to SGC: Move from ramp up to Level 27 Briefing Terminal for full debrief."
			ExpeditionPhase.CONCLUDED:
				route_cue = "Expedition concluded."
	var raw_title: String = str(preview.get("title", "OPERATION OUTPOST RECON (%s)" % target_label))
	if raw_title.strip_edges().is_empty():
		raw_title = "OPERATION OUTPOST RECON (%s)" % target_label
	elif use_authored and not raw_title.contains(target_label):
		raw_title = "%s (%s)" % [raw_title, target_label]
	var what_happened_text: String = str(preview.get("what_happened", "UAV telemetry detected sudden Goa'uld excavation and supply traffic around an abandoned outpost on %s." % target_label)) if use_authored else "UAV telemetry detected sudden Goa'uld excavation and supply traffic around an abandoned outpost on %s." % target_label
	var camp_stage_idx: int = 0
	var camp_discovery_q: String = ""
	var camp_decision_cue: String = ""
	var camp_threat_payoff: String = ""
	var camp_opt_payoffs: Array = []
	var camp_recap_confirmed: bool = false
	var camp_recap_available: bool = false
	var camp_completed: bool = false
	var camp_episode_debrief: Dictionary = {}
	var camp_prior_intel: String = ""
	var camp_carry_summary: String = ""
	if is_camp:
		var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
		if campaign_mgr != null:
			camp_stage_idx = int(campaign_mgr.get("current_stage_index"))
			var stage_data: Dictionary = campaign_mgr.call(&"get_current_stage") as Dictionary
			var camp_res: Variant = campaign_mgr.get("active_campaign")
			var stage_total: int = int(camp_res.stage_count()) if camp_res != null else 3
			var camp_title: String = str(camp_res.title) if camp_res != null else "Operation Ha'tak Strike"
			raw_title = "%s — STAGE %d/%d: %s" % [camp_title, camp_stage_idx + 1, stage_total, str(stage_data.get("stage_title", ""))]
			camp_discovery_q = str(stage_data.get("discovery_question", ""))
			camp_decision_cue = str(stage_data.get("decision_cue", ""))
			camp_threat_payoff = str(stage_data.get("threat_payoff", ""))
			camp_recap_confirmed = bool(campaign_mgr.get("compact_recap_confirmed"))
			camp_completed = bool(campaign_mgr.get("campaign_completed"))
			camp_recap_available = camp_stage_idx > 0 and not camp_completed
			if campaign_mgr.has_method(&"get_active_optional_payoffs"):
				camp_opt_payoffs = (campaign_mgr.call(&"get_active_optional_payoffs", camp_stage_idx) as Array).duplicate(true)
			if campaign_mgr.has_method(&"build_episode_debrief"):
				camp_episode_debrief = (campaign_mgr.call(&"build_episode_debrief") as Dictionary).duplicate(true)
			camp_prior_intel = str(campaign_mgr.call(&"get_previous_stage_intel")) if campaign_mgr.has_method(&"get_previous_stage_intel") else ""
			camp_carry_summary = str(campaign_mgr.call(&"format_carryover_summary")) if camp_stage_idx > 0 and campaign_mgr.has_method(&"format_carryover_summary") else ""
			if not camp_prior_intel.is_empty():
				what_happened_text += "\nPrior Stage Intel: " + camp_prior_intel
			if not camp_carry_summary.is_empty():
				what_happened_text += "\nCarried Squad State: " + camp_carry_summary
	var kit_arr: Array = preview.get("kit_suggestions", []) as Array if use_authored else []
	return {
		"title": raw_title,
		"operation_id": str(preview.get("operation_id", "")),
		"draft_only": bool(preview.get("draft_only", false)),
		"practice_only": is_practice_qualification(),
		"recommended_next_mission_id": str(preview.get("recommended_next_mission_id", "")),
		"target_code": target_label,
		"short_brief": str(preview.get("short_brief", "")),
		"what_happened": what_happened_text,
		"must_bring_back": str(preview.get("must_bring_back", "Sabotage outpost power/command telemetry, recover Goa'uld logistics ledgers, and bring live intelligence back across the Stargate.")) if use_authored else "Sabotage outpost power/command telemetry, recover Goa'uld logistics ledgers, and bring live intelligence back across the Stargate.",
		"unknowns": str(preview.get("unknowns", "Active patrol density, commander presence, and whether offworld Naquadah generators feed secondary defense emplacements.")) if use_authored else "Active patrol density, commander presence, and whether offworld Naquadah generators feed secondary defense emplacements.",
		"precautions": str(preview.get("precautions", "Check Level 28 Armoury readiness before embarkation: issued kit works out of the box, suppressed MP5SD lowers alert spread, P90/M249 supports heavy contact, and armor plating cushions plasma hits.")) if use_authored else "Check Level 28 Armoury readiness before embarkation: issued kit works out of the box, suppressed MP5SD lowers alert spread, P90/M249 supports heavy contact, and armor plating cushions plasma hits.",
		"how_to_return": str(preview.get("how_to_return", "Objectives offworld unlock the DHD; dial Earth's 7-chevron address and transmit your 4-beat GDO Iris Code (IDC) before stepping back through the event horizon to Level 27 debrief.")) if use_authored else "Objectives offworld unlock the P3X-421 DHD; dial Earth's 7-chevron address and transmit your 4-beat GDO Iris Code (IDC) before stepping back through the event horizon to Level 27 debrief.",
		"kit_suggestions": kit_arr,
		"return_mode": ret_mode,
		"require_gdo_idc": bool(preview.get("require_gdo_idc", true)),
		"require_survivor_home": bool(preview.get("require_survivor_home", false)),
		"supports_withdrawal_variants": supports_withdrawal_variants(),
		"withdrawal_variant": selected_withdrawal_variant,
		"withdrawal_variants": OUTPOST_WITHDRAWAL_VARIANTS.duplicate(true),
		"is_campaign": is_camp,
		"stage_index": camp_stage_idx,
		"discovery_question": camp_discovery_q,
		"decision_cue": camp_decision_cue,
		"threat_payoff": camp_threat_payoff,
		"optional_payoffs": camp_opt_payoffs,
		"prior_stage_intel": camp_prior_intel,
		"carried_summary": camp_carry_summary,
		"compact_recap_confirmed": camp_recap_confirmed,
		"compact_recap_available": camp_recap_available,
		"campaign_completed": camp_completed,
		"episode_debrief": camp_episode_debrief,
		"route_cue": route_cue,
		"phase": effective_phase,
		"orders_authorized": effective_auth,
		"orders_revision": orders_revision,
		"authorized_by_peer_id": authorized_by_peer_id,
		"commander_peer_id": commander_peer_id(),
		"armoury_readiness": armoury_readiness.duplicate(true),
		"debrief": last_debrief.duplicate(true),
		"was_aborted": was_aborted,
		"survivor_returned_home": survivor_returned_home,
	}


func export_expedition_payload() -> Dictionary:
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	var dedicated_flag: bool = is_dedicated_session or (net != null and net.is_dedicated_server)
	return {
		"phase": expedition_phase,
		"orders_authorized": orders_authorized,
		"orders_revision": orders_revision,
		"authorized_by_peer_id": authorized_by_peer_id,
		"commander_peer_id": commander_peer_id(),
		"is_dedicated_session": dedicated_flag,
		"armoury_readiness": armoury_readiness.duplicate(true),
		"was_aborted": was_aborted,
		"debrief": last_debrief.duplicate(true),
		"withdrawal_variant": selected_withdrawal_variant,
		"survivor_returned_home": survivor_returned_home,
		"practice_only": is_practice_qualification(),
	}


func broadcast_expedition_state() -> void:
	if not multiplayer.is_server():
		return
	var payload: Dictionary = export_expedition_payload()
	SGCNetworkManager.mission_rpc(self, &"sync_expedition_state", [payload])
	sync_expedition_state(payload)


func sync_expedition_to_peer(peer_id: int) -> void:
	if not multiplayer.is_server() or not is_sgc_expedition_enabled():
		return
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net != null and net.is_in_active_session() and not net.mission_ready_peers.has(peer_id):
		return
	var payload: Dictionary = export_expedition_payload()
	if multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(peer_id):
		sync_expedition_state.rpc_id(peer_id, payload)


@rpc("authority", "call_remote", "reliable")
func sync_expedition_state(payload: Dictionary) -> void:
	expedition_phase = int(payload.get("phase", ExpeditionPhase.AWAITING_ORDERS))
	orders_authorized = bool(payload.get("orders_authorized", false))
	orders_revision = int(payload.get("orders_revision", 0))
	authorized_by_peer_id = int(payload.get("authorized_by_peer_id", 0))
	is_dedicated_session = bool(payload.get("is_dedicated_session", false))
	var cmd_id: int = int(payload.get("commander_peer_id", 0))
	if cmd_id > 0:
		dedicated_commander_peer_id = cmd_id
	var next_var: String = str(payload.get("withdrawal_variant", "standard"))
	if next_var != selected_withdrawal_variant:
		selected_withdrawal_variant = next_var
		if supports_withdrawal_variants() and expedition_phase < ExpeditionPhase.DEPLOYED:
			_apply_site_withdrawal_variant(next_var)
	survivor_returned_home = bool(payload.get("survivor_returned_home", survivor_returned_home))
	var arm: Variant = payload.get("armoury_readiness", {})
	if arm is Dictionary:
		armoury_readiness = (arm as Dictionary).duplicate(true)
	was_aborted = bool(payload.get("was_aborted", false))
	var db: Variant = payload.get("debrief", {})
	if db is Dictionary and not (db as Dictionary).is_empty():
		last_debrief = (db as Dictionary).duplicate(true)
	var home_world: Node = home()
	if home_world != null:
		if expedition_phase == ExpeditionPhase.DEBRIEF_READY and not was_aborted and presented != home_world:
			present(home_world)
		if home_world.has_method(&"_update_home_briefing_hud"):
			home_world.call(&"_update_home_briefing_hud")
		var terminal := home_world.find_child("SGCBriefingTerminal", true, false)
		if terminal != null and terminal.has_method(&"_update_display"):
			terminal.call(&"_update_display")
		var console := home_world.find_child("SGCDialingConsole", true, false)
		if console != null and console.has_method(&"_update_screen_visuals"):
			console.call(&"_update_screen_visuals")
	for world: Node in worlds:
		var world_hud: Variant = world.get(&"hud")
		if world_hud != null and world_hud.has_method(&"refresh_expedition_ui"):
			world_hud.call(&"refresh_expedition_ui")
	expedition_state_changed.emit(get_expedition_brief())


func request_set_withdrawal_variant(variant_id: String, peer_id: int = 0) -> bool:
	if not supports_withdrawal_variants():
		return false
	if _find_withdrawal_variant(variant_id).is_empty():
		return false
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		server_set_withdrawal_variant.rpc_id(1, variant_id)
		return true
	var actor_id: int = peer_id if peer_id > 0 else commander_peer_id()
	return _execute_set_withdrawal_variant(actor_id, variant_id)


@rpc("any_peer", "call_remote", "reliable")
func server_set_withdrawal_variant(variant_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	_execute_set_withdrawal_variant(sender, variant_id)


func _execute_set_withdrawal_variant(actor_id: int, variant_id: String) -> bool:
	if not supports_withdrawal_variants() or result >= 0:
		return false
	if not can_authorize_orders(actor_id) or expedition_phase >= ExpeditionPhase.DEPLOYED:
		return false
	if _find_withdrawal_variant(variant_id).is_empty():
		return false
	selected_withdrawal_variant = variant_id
	if orders_authorized:
		orders_authorized = false
		expedition_phase = ExpeditionPhase.AWAITING_ORDERS
		var home_world: Node = home()
		if home_world != null:
			var dialer: Variant = home_world.get(&"dialing_console")
			if dialer == null and home_world.has_method(&"find_child"):
				dialer = home_world.call(&"find_child", "SGCDialingConsole", true, false)
			if dialer != null and dialer.has_method(&"release_stale_dial"):
				dialer.call(&"release_stale_dial", "WITHDRAWAL ORDERS CHANGED — RE-AUTHORIZE AT LEVEL 27 BRIEFING")
	orders_revision += 1
	_apply_site_withdrawal_variant(variant_id)
	record_timeline_event("orders_variant_changed", {
		"actor_id": actor_id,
		"variant_id": variant_id,
		"revision": orders_revision
	})
	broadcast_expedition_state()
	return true


func request_authorize_orders(peer_id: int = 0) -> bool:
	if not is_sgc_expedition_enabled():
		return false
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		server_authorize_orders.rpc_id(1)
		return true
	var actor_id: int = peer_id if peer_id > 0 else commander_peer_id()
	return _execute_authorize_orders(actor_id)


@rpc("any_peer", "call_remote", "reliable")
func server_authorize_orders() -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	_execute_authorize_orders(sender)


func _execute_authorize_orders(actor_id: int) -> bool:
	if not is_sgc_expedition_enabled() or result >= 0:
		return false
	if not can_authorize_orders(actor_id):
		return false
	if expedition_phase >= ExpeditionPhase.DEPLOYED:
		return false
	orders_authorized = true
	orders_revision += 1
	authorized_by_peer_id = actor_id
	expedition_phase = ExpeditionPhase.ORDERS_AUTHORIZED
	record_timeline_event("orders_authorized", {"actor_id": actor_id, "revision": orders_revision})
	broadcast_expedition_state()
	return true


func request_revise_orders(peer_id: int = 0) -> bool:
	if not is_sgc_expedition_enabled():
		return false
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		server_revise_orders.rpc_id(1)
		return true
	var actor_id: int = peer_id if peer_id > 0 else commander_peer_id()
	return _execute_revise_orders(actor_id)


@rpc("any_peer", "call_remote", "reliable")
func server_revise_orders() -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	_execute_revise_orders(sender)


func _execute_revise_orders(actor_id: int) -> bool:
	if not is_sgc_expedition_enabled() or result >= 0:
		return false
	if not can_authorize_orders(actor_id):
		return false
	if expedition_phase >= ExpeditionPhase.DEPLOYED:
		return false
	orders_authorized = false
	orders_revision += 1
	expedition_phase = ExpeditionPhase.AWAITING_ORDERS
	record_timeline_event("orders_revised", {"actor_id": actor_id, "revision": orders_revision})
	var home_world: Node = home()
	if home_world != null:
		var dialer: Variant = home_world.get(&"dialing_console")
		if dialer == null and home_world.has_method(&"find_child"):
			dialer = home_world.call(&"find_child", "SGCDialingConsole", true, false)
		if dialer != null and dialer.has_method(&"release_stale_dial"):
			dialer.call(&"release_stale_dial", "ORDERS HELD/REVISED — RE-AUTHORIZE AT LEVEL 27 BRIEFING")
	broadcast_expedition_state()
	return true


func record_armoury_check(peer_id: int, action: String, weapon_id: String = "") -> void:
	if not multiplayer.is_server() or not is_sgc_expedition_enabled() or peer_id == 0:
		return
	var entry: Dictionary = (armoury_readiness.get(peer_id, {}) as Dictionary).duplicate()
	var callsign: String = str(participants.get(peer_id, {}).get("callsign", "OPERATIVE %d" % peer_id))
	entry["callsign"] = callsign
	entry["gdo_ready"] = true
	if action == "resupply":
		entry["resupplied"] = true
		if not weapon_id.is_empty():
			entry["kit_choice"] = weapon_id
	elif action == "weapon":
		if not weapon_id.is_empty():
			entry["kit_choice"] = weapon_id
	elif action == "armor":
		entry["armor_checked"] = true
	armoury_readiness[peer_id] = entry
	broadcast_expedition_state()


func request_conclude_debrief(peer_id: int = 0) -> bool:
	if not is_sgc_expedition_enabled():
		return false
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		server_conclude_debrief.rpc_id(1)
		return true
	var actor_id: int = peer_id if peer_id > 0 else commander_peer_id()
	return _execute_conclude_debrief(actor_id)


@rpc("any_peer", "call_remote", "reliable")
func server_conclude_debrief() -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	_execute_conclude_debrief(sender)


func _execute_conclude_debrief(actor_id: int) -> bool:
	if not is_sgc_expedition_enabled() or result >= 0:
		return false
	if expedition_phase != ExpeditionPhase.DEBRIEF_READY:
		return false
	if not (can_authorize_orders(actor_id) or returned_home.has(actor_id)):
		return false
	expedition_phase = ExpeditionPhase.CONCLUDED
	record_timeline_event("debrief_concluded", {"actor_id": actor_id, "was_aborted": was_aborted})
	finish(not was_aborted)
	return true


func request_switch_to_regular_orders(peer_id: int = 0, target_mission_id: String = "") -> bool:
	if not is_sgc_expedition_enabled() or not is_practice_qualification():
		return false
	var resolved_id: String = target_mission_id.strip_edges()
	if resolved_id.is_empty():
		var brief: Dictionary = get_expedition_brief()
		resolved_id = str(brief.get("recommended_next_mission_id", "")).strip_edges()
	if resolved_id.is_empty():
		resolved_id = SGCNetworkManager.MISSION_TRAVEL_INFILTRATION
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		server_switch_to_regular_orders.rpc_id(1, resolved_id)
		return true
	var actor_id: int = peer_id if peer_id > 0 else commander_peer_id()
	return _execute_switch_to_regular_orders(actor_id, resolved_id)


@rpc("any_peer", "call_remote", "reliable")
func server_switch_to_regular_orders(target_mission_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	_execute_switch_to_regular_orders(sender, target_mission_id)


func _execute_switch_to_regular_orders(actor_id: int, target_mission_id: String) -> bool:
	if not is_sgc_expedition_enabled() or not is_practice_qualification():
		return false
	if not can_authorize_orders(actor_id):
		return false
	var net: SGCNetworkManager = get_node_or_null("/root/NetworkManager") as SGCNetworkManager
	if net == null:
		return false
	var resolved_id: String = target_mission_id.strip_edges()
	if resolved_id.is_empty() or not SGCNetworkManager.MISSIONS.has(resolved_id):
		resolved_id = SGCNetworkManager.MISSION_TRAVEL_INFILTRATION
	record_timeline_event("qualification_switch_regular_orders", {"actor_id": actor_id, "target": resolved_id})
	return net.switch_mission_in_session(resolved_id)


func request_confirm_compact_recap(peer_id: int = 0) -> bool:
	if not is_campaign_expedition():
		return false
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		server_confirm_compact_recap.rpc_id(1)
		return true
	var actor_id: int = peer_id if peer_id > 0 else commander_peer_id()
	return _execute_confirm_compact_recap(actor_id)


@rpc("any_peer", "call_remote", "reliable")
func server_confirm_compact_recap() -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	_execute_confirm_compact_recap(sender)


func _execute_confirm_compact_recap(actor_id: int) -> bool:
	if not is_campaign_expedition() or result >= 0:
		return false
	var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
	if campaign_mgr == null or not campaign_mgr.has_method(&"confirm_compact_recap"):
		return false
	var ok: bool = bool(campaign_mgr.call(&"confirm_compact_recap"))
	if ok:
		record_timeline_event("compact_recap_confirmed", {"actor_id": actor_id})
		broadcast_expedition_state()
	return ok


func _squad() -> SGCSquadManager:
	return (Engine.get_main_loop() as SceneTree).root.get_node("SquadManager") as SGCSquadManager
