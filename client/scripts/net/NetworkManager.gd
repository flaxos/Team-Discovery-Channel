class_name SGCNetworkManager
extends Node
## Core networking manager using Godot 4 native ENetMultiplayerPeer.
## Manages 4-player co-op lobby, dedicated server hosting, CLI flags, peer registration,
## authority assignment, auto-reconnection, and game start.

signal server_started()
signal peer_connected_event(peer_id: int)
signal peer_disconnected_event(peer_id: int)
signal connection_succeeded()
signal connection_failed()
signal server_disconnected()
signal session_ended()
signal reconnecting_tick(attempt: int, max_attempts: int)
signal auto_reconnect_failed()
signal player_list_updated()
signal game_started()
signal mission_peer_ready(peer_id: int)
signal mission_peer_bake_failed(peer_id: int, world_label: String, reason: String)
signal mission_settings_changed(difficulty: int)
signal run_variation_changed(run_seed: int, modifiers: PackedStringArray)
signal mission_restart_preparing()
signal mission_restart_released()
signal mission_selection_changed(mission_id: String)
signal campaign_selection_changed(campaign_id: String)
signal draft_mission_changed(path: String)
signal _player_transfer_changed()

const DEFAULT_PORT: int = 7777
const MAX_PLAYERS: int = 4
const DIFFICULTY_EASY: int = 0
const DIFFICULTY_MEDIUM: int = 1
const DIFFICULTY_HARD: int = 2
const DIFFICULTY_NAMES: Array[String] = ["Easy", "Medium", "Hard"]
const DIFFICULTY_DESCRIPTIONS: Array[String] = [
	"Survive at least 3 incoming waves, then dial out and extract. No computer upgrade or Iris repair required.",
	"Survive at least 3 incoming waves and upgrade the dialing computer with the clean Lab ROM, then dial out.",
	"Survive at least 3 incoming waves, upgrade the dialing computer and repair the Iris under fire, then dial out."
]

const MISSION_SGC_DEFENSE: String = "sgc_defense"
const MISSION_SGC_UAT: String = "sgc_uat"
const MISSION_MODULAR_EXTRACTION: String = "modular_extraction_uat"
const MISSION_GOAULD_INFILTRATION: String = "goauld_infiltration"
## Development only: the SGC and the infiltration compound loaded side by side, to prove two
## worlds coexist (roadmap GT-1). No travel yet, so the squad stays in the SGC. Not listed in
## the lobby; start it with `--mission two_worlds_dev`.
const MISSION_TWO_WORLDS_DEV: String = "two_worlds_dev"
## Outbound gate travel mission (roadmap GT-2). Gear up in SGC, dial out, step through the
## gate into the Goa'uld infiltration compound.
const MISSION_TRAVEL_INFILTRATION: String = "travel_infiltration"
const MISSION_TIMED_EXTRACTION: String = "goauld_timed_extraction"
const MISSION_ALARM_ESCAPE: String = "goauld_alarm_escape"
const MISSION_TAURI_ALPHA_SITE: String = "tauri_alpha_site"
const MISSION_TRAVEL_MOTHERSHIP: String = "travel_mothership"
const MISSION_MOTHERSHIP_OBJECTIVE: String = "mothership_objective"
const MISSION_CAMPAIGN_OPERATION: String = "campaign_operation"
const MISSION_OUTDOOR_GATE_SITE: String = "outdoor_gate_site"
const MISSION_TRAVEL_OUTDOOR_SITE: String = "travel_outdoor_site"
const MISSION_OFFWORLD_VILLAGE: String = "offworld_village"
const MISSION_TRAVEL_OFFWORLD_VILLAGE: String = "travel_offworld_village"
const MISSION_ALPHA_SITE_RESCUE: String = "alpha_site_rescue"
const MISSION_TRAVEL_ALPHA_SITE_RESCUE: String = "travel_alpha_site_rescue"
const MISSION_QUALIFICATION_SURVEY: String = "travel_survey_qualification"
const MISSION_DOMINION_HATAK: String = "goauld_dominion_hatak"
const MISSION_TRAVEL_DOMINION_HATAK: String = "travel_dominion_hatak"
const MISSION_TRAVEL_DOMINION_VILLAGE_RAID: String = "travel_dominion_village_raid"
const MISSION_TRAVEL_DOMINION_OUTPOST: String = "travel_dominion_outpost"
const MISSION_TRAVEL_DOMINION_PYRAMID: String = "travel_dominion_pyramid"
const MISSION_TRAVEL_DOMINION_ESCAPE: String = "travel_dominion_escape"
const MISSION_DOMINION_CAMPAIGN: String = "campaign_dominion"
const MISSION_DRAFT_OPERATION: String = "mission_draft"
## "scene" is the mission's world. "site" adds a second world beside it (see
## MainGameCoordinator). "hidden" keeps an entry out of the lobby.
const MISSIONS: Dictionary = {
	MISSION_SGC_DEFENSE: {"name": "SGC Emergency — Endless Foothold Defense & Evacuation", "description": "Escalating endless breach inside Cheyenne Mountain: coordinate with teammates and supportive SGC Airmen to stop Jaffa streams from overrunning Control Room and corridors, survive as many waves as possible, or dial P4X-650 (Alpha Site) once Wave 3+ systems are clear to evacuate.", "scene": "res://scenes/main/GateRoom.tscn"},
	MISSION_SGC_UAT: {"name": "SGC UAT Base — No Hostile Activation", "description": "Explore the same three-level SGC with lifts, stairs, props and friendly personnel. No automatic hostile gate activations or enemy waves.", "scene": "res://scenes/main/SGCUATBase.tscn", "uat": true},
	MISSION_MODULAR_EXTRACTION: {"name": "Modular Extraction UAT — Development", "description": "Development slice on the modular test facility: reach the command room, download data from the main console and return to the insertion point. Jaffa patrols are active.", "scene": "res://scenes/mission/ModularExtractionMission.tscn", "uat": true},
	MISSION_GOAULD_INFILTRATION: {"name": "Goa'uld Outpost — Stealth Infiltration", "description": "Direct offworld infiltration launch (P3X-421): sabotage the generator, download command records upstairs and extract at the Stargate.", "scene": "res://scenes/mission/GoauldInfiltrationMission.tscn", "hidden": true},
	MISSION_TWO_WORLDS_DEV: {"name": "Two worlds — development", "description": "Development only: the quiet SGC and the Goa'uld compound running side by side. There is no gate travel yet, so operatives stay in the SGC.", "scene": "res://scenes/main/SGCUATBase.tscn", "site": "res://scenes/mission/GoauldInfiltrationMission.tscn", "hidden": true},
	MISSION_TRAVEL_INFILTRATION: {"name": "Operation Outpost Recon — P3X-421", "description": "Deploy from SGC Level 27 & Level 28 through the Stargate to a two-deck Goa'uld outpost on P3X-421. Choose Standard, Timed Extraction, or Alarm Escape withdrawal orders at the Level 27 Briefing Terminal before dialing.", "scene": "res://scenes/main/SGCUATBase.tscn", "site": "res://scenes/mission/GoauldInfiltrationMission.tscn"},
	MISSION_TIMED_EXTRACTION: {"name": "Goa'uld Infiltration — Timed Extraction", "description": "Direct timed extraction launch (P3X-421): downloading command records starts a 3-minute extraction countdown.", "scene": "res://scenes/mission/TimedExtractionMission.tscn", "hidden": true},
	MISSION_ALARM_ESCAPE: {"name": "Goa'uld Infiltration — Alarm Escape", "description": "Direct alarm escape launch (P3X-421): raising an alarm starts a 3-minute extraction countdown.", "scene": "res://scenes/mission/AlarmEscapeMission.tscn", "hidden": true},
	MISSION_TAURI_ALPHA_SITE: {"name": "Alpha Site Outpost — Reconnaissance", "description": "Offworld Tau’ri outpost: traverse the checkpoint to the command center, recover telemetry records, observe the offworld perimeter and extract.", "scene": "res://scenes/mission/TauriAlphaSiteMission.tscn", "hidden": true},
	MISSION_TRAVEL_MOTHERSHIP: {"name": "Operation Boarding — Mothership Ring Breach", "description": "Travel mission: Dial from SGC to a captured Goa'uld Ha'tak cargo bay, navigate past bulkheads and checkpoints, breach to upper decks via transport rings, and extract.", "scene": "res://scenes/main/SGCUATBase.tscn", "site": "res://scenes/mission/GoauldMothershipBoardingMission.tscn", "hidden": true},
	MISSION_MOTHERSHIP_OBJECTIVE: {"name": "Operation Mothership — Bridge & Engineering", "description": "Travel mission: Infiltrate upper decks, sabotage hyperdrive reactor core, override bridge navigation helm, and extract under shipboard alarm.", "scene": "res://scenes/main/SGCUATBase.tscn", "site": "res://scenes/mission/GoauldMothershipObjectiveMission.tscn", "hidden": true},
	MISSION_CAMPAIGN_OPERATION: {"name": "Campaign: Operation Ha'tak Strike (3-Stage Dossier)", "description": "3-stage campaign dossier: Stage 1 targets a Goa'uld outpost to recover Ha'tak ring access codes, then boards the cargo bay and sabotages its hyperdrive. Deploy via SGC Level 28 Control Room Dialing Console (full briefing on Level 27).", "scene": "res://scenes/main/SGCUATBase.tscn", "site": "res://scenes/mission/GoauldInfiltrationMission.tscn"},
	MISSION_OUTDOOR_GATE_SITE: {"name": "Offworld Gate Site — Bunker Recon", "description": "Arrive at an active exterior Stargate and DHD clearing surrounded by natural rock cover, cross past outdoor Jaffa patrols into a modular Goa'uld outpost bunker, recover telemetry from Command, and extract back at the exterior Stargate.", "scene": "res://scenes/mission/OutdoorGateSiteMission.tscn", "hidden": true},
	MISSION_TRAVEL_OUTDOOR_SITE: {"name": "Operation Gatehead — SGC to Exterior Site", "description": "Travel mission: Dial from SGC to an exterior offworld Stargate clearing, breach the outpost bunker, recover telemetry, and return through the exterior Stargate.", "scene": "res://scenes/main/SGCUATBase.tscn", "site": "res://scenes/mission/OutdoorGateSiteMission.tscn", "hidden": true},
	MISSION_OFFWORLD_VILLAGE: {"name": "Offworld Village — Goa'uld Outpost", "description": "Direct village outpost launch (P6G-312): cross the plaza, disable the power relay, download dispatches, and extract at the exterior Stargate.", "scene": "res://scenes/mission/OffworldVillageMission.tscn", "hidden": true},
	MISSION_TRAVEL_OFFWORLD_VILLAGE: {"name": "Operation Village Recon — P6G-312", "description": "Authorize orders at Level 27, prepare at Level 28 Armoury, and dial P6G-312's forest village outpost. Disable the Goa'uld relay, recover garrison dispatches, and return through the exterior DHD + GDO IDC.", "scene": "res://scenes/main/SGCUATBase.tscn", "site": "res://scenes/mission/OffworldVillageMission.tscn"},
	MISSION_ALPHA_SITE_RESCUE: {"name": "Alpha Site — Operative Rescue", "description": "Direct CSAR rescue launch (P4X-650): locate stranded Lt. Vance, escort him back to extraction, and extract together alive.", "scene": "res://scenes/mission/AlphaSiteRescueMission.tscn", "hidden": true},
	MISSION_TRAVEL_ALPHA_SITE_RESCUE: {"name": "Operation Alpha Site Rescue — P4X-650", "description": "Combat search-and-rescue from SGC Level 27: prepare kit at Armoury, deploy to overrun Alpha Site outpost P4X-650, locate and escort Lt. Vance alive back to extraction, and bring both operatives and survivor home to debrief.", "scene": "res://scenes/main/SGCUATBase.tscn", "site": "res://scenes/mission/AlphaSiteRescueMission.tscn"},
	MISSION_QUALIFICATION_SURVEY: {"name": "Qualification: The Missing Survey Ping — P2X-119", "description": "Optional supervised SGC exercise and offworld qualification on P2X-119. Practice base preparation, dialing, stealth route choice, telemetry recovery, and Earth DHD + GDO IDC return. Replayable anytime; practice supplies do not affect campaign records.", "scene": "res://scenes/main/SGCUATBase.tscn", "site": "res://scenes/mission/SurveyPingQualificationMission.tscn"},
	MISSION_TRAVEL_DOMINION_HATAK: {"name": "Operation Dominion — Ha'tak Flagship (OB-826)", "description": "Large-scale multi-wing Ha'tak assault (OB-826): infiltrate the Death Glider hangar bay (Room 19) with C4 sabotage, shatter the starboard Reactor Shaft (Room 18), defeat First Prime Herak inside Flagship Throne Hall (Room 17), destabilize the Pel'tak Bridge, and fight back to the Embarkation Stargate.", "scene": "res://scenes/main/SGCUATBase.tscn", "site": "res://scenes/mission/GoauldDominionHatakMission.tscn"},
	MISSION_DOMINION_HATAK: {"name": "Goa'uld Dominion — Ha'tak Flagship Direct (OB-826)", "description": "Direct offworld launch onto the large Ha'tak Flagship OB-826 with Port Death Glider Hangar Bay (Room 19), Naquadah Reactor Shaft (Room 18), Throne Hall (Room 17), and Pel'tak Bridge.", "scene": "res://scenes/mission/GoauldDominionHatakMission.tscn", "hidden": true},
	MISSION_TRAVEL_DOMINION_VILLAGE_RAID: {"name": "Act I — Skyburst Over P3X-208", "description": "Operation Goa'uld Dominion Act I: Deploy from SGC to P3X-208 under Death Glider air raids, rescue the village contact, destroy the orbital relay, recover the downed Glider flight transponder, and return safely.", "scene": "res://scenes/main/SGCUATBase.tscn", "site": "res://scenes/mission/GoauldDominionVillageRaidMission.tscn", "hidden": true},
	MISSION_TRAVEL_DOMINION_OUTPOST: {"name": "Act II — Bastion on P3X-403", "description": "Operation Goa'uld Dominion Act II: Breach Bastion P3X-403's 16 m Reactor Shaft (Room 18), shatter cooling pylons, slice Comms Array raid keys, defeat Underlord Moloc, and outrun the self-destruct.", "scene": "res://scenes/main/SGCUATBase.tscn", "site": "res://scenes/mission/GoauldDominionOutpostMission.tscn", "hidden": true},
	MISSION_TRAVEL_DOMINION_PYRAMID: {"name": "Act III — Pyramid of Osiris (P5C-353)", "description": "Operation Goa'uld Dominion Act III: Assault System Lord Osiris's Pyramid Vestibule (Room 20) & Ceremonial Throne Hall (Room 17), extract OB-826 Ha'tak vectors, and survive the sanctuary collapse.", "scene": "res://scenes/main/SGCUATBase.tscn", "site": "res://scenes/mission/GoauldDominionPyramidMission.tscn", "hidden": true},
	MISSION_TRAVEL_DOMINION_ESCAPE: {"name": "Act V — Hyperdrive Collapse Escape (OB-826)", "description": "Operation Goa'uld Dominion Act V Finale: Break First Prime Herak's last-stand blockade under dynamic bulkhead locks, sever the Pel'tak hyperdrive failsafe, and run the gauntlet back to the Stargate.", "scene": "res://scenes/main/SGCUATBase.tscn", "site": "res://scenes/mission/GoauldDominionEscapeMission.tscn", "hidden": true},
	MISSION_DOMINION_CAMPAIGN: {"name": "Campaign: Operation Goa'uld Dominion (5-Stage)", "description": "5-stage campaign across P3X-208 Air Raid, P3X-403 Bastion, P5C-353 Pyramid, Ha'tak Flagship OB-826 Assault, and Final Hyperdrive Collapse Escape. Deploy via SGC Level 28 Control Room (briefing on Level 27).", "scene": "res://scenes/main/SGCUATBase.tscn", "site": "res://scenes/mission/GoauldDominionVillageRaidMission.tscn", "campaign_id": "operation_goauld_dominion", "hidden": true},
	MISSION_DRAFT_OPERATION: {"name": "Draft Operation — SGC Authoring Preview", "description": "Authoring draft mission launched deterministically from the SGC hub.", "scene": "res://scenes/main/SGCUATBase.tscn", "site": "res://scenes/mission/DraftModularMission.tscn", "hidden": true}
}

const CLASS_SG3_HEAVY: String = "sg3_heavy"
const CLASS_CARTER_TECH: String = "carter_tech"
const CLASS_ONEILL_RECON: String = "oneill_recon"
const CLASS_TEALC_JAFFA: String = "tealc_jaffa"

const CLASS_PROFILES: Dictionary = {
	CLASS_SG3_HEAVY: {
		"name": "SG-3 Heavy Support Marine",
		"desc": "Deployable .50 cal M2 tripod ([G], 30s cooldown).",
		"primary": "m249",
		"secondary": "m9",
		"health": 150.0,
		"speed": 6.0
	},
	CLASS_CARTER_TECH: {
		"name": "Tech Specialist & Archaeologist",
		"desc": "Suppressed primary and Zat. Field Medic: 2x revive (75% HP), 2 medkits ([G], +50 HP).",
		"primary": "mp5",
		"secondary": "zat",
		"health": 100.0,
		"speed": 6.8
	},
	CLASS_ONEILL_RECON: {
		"name": "Pointman / Recon Leader",
		"desc": "2 remote or timed C4 satchels ([G] deploy/detonate, [T] timer).",
		"primary": "p90",
		"secondary": "m9",
		"health": 120.0,
		"speed": 7.2
	},
	CLASS_TEALC_JAFFA: {
		"name": "Allied Jaffa / Tok'ra Infiltrator",
		"desc": "Heat-based Staff and Zat (no ammo needed; plasma drains Goa'uld shields).",
		"primary": "staff_weapon",
		"secondary": "zat",
		"health": 160.0,
		"speed": 6.5
	}
}

var is_server: bool = false
var is_dedicated_server: bool = false
var is_auto_connect: bool = false
var auto_connect_address: String = "127.0.0.1"
var server_port: int = DEFAULT_PORT
var auto_start_mission: bool = false
## Explicit adapter for existing class-only UAT/automation; normal launches use squads.
var legacy_class_session: bool = false
var auto_reconnect: bool = false
var reconnect_attempts: int = 0
const MAX_RECONNECT_ATTEMPTS: int = 5

var local_peer_id: int = 1
var selected_class_id: String = CLASS_SG3_HEAVY
var player_name: String = "O'Neill"
var player_identity: String = ""
const PROFILE_CONFIG_PATH: String = "user://operative_profile.cfg"
const VALID_MODIFIER_IDS: PackedStringArray = [
	"shielded_vanguard",
	"rapid_response",
	"heightened_watch",
	"tight_extraction",
	"iron_discipline"
]

const VALID_CAMPAIGN_IDS: PackedStringArray = [
	"operation_hatak_strike",
	"operation_goauld_dominion"
]

var selected_mission_id: String = MISSION_SGC_DEFENSE
var selected_campaign_id: String = "operation_hatak_strike"
var draft_mission_path: String = ""
var mission_difficulty: int = DIFFICULTY_EASY
var run_seed: int = 0
var selected_modifiers: Array[String] = []
var mission_started: bool = false
var restart_pending: bool = false


func _sanitize_modifiers(raw: Array) -> Array[String]:
	var clean: Array[String] = []
	for item: Variant in raw:
		var key: String = str(item).strip_edges().to_lower()
		if VALID_MODIFIER_IDS.has(key) and not clean.has(key):
			clean.append(key)
	return clean

## peer_id -> Dictionary { name: String, class_id: String, node: Node3D }
var peers: Dictionary = {}

var mission_ready_peers: Dictionary = {}
var _scene_ready_peers: Dictionary = {}
var _world_baked_peers: Dictionary = {}
var _bake_failed_peers: Dictionary = {}
var _mission_epoch: int = 0
var _restart_acks: Dictionary = {}
var _player_pauses: Dictionary = {}
var _paused_actors: Dictionary = {}
var _next_transfer_token := 0
var _session_generation := 0

var _peer: ENetMultiplayerPeer


func is_in_active_session() -> bool:
	return _peer != null


func get_mission_epoch() -> int:
	return _mission_epoch


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	# Parse launch arguments if any
	var parsed: Dictionary = parse_cli_arguments()
	if parsed.get("dedicated", false) or parsed.get("server", false):
		is_dedicated_server = true
		start_dedicated_server(server_port)


func _process(_delta: float) -> void:
	if _player_pauses.is_empty():
		return
	var expired := false
	var now := Time.get_ticks_msec()
	for state: Dictionary in _player_pauses.values():
		if not state.acked and not state.timed_out and now >= int(state.deadline):
			state.timed_out = true
			expired = true
	if expired:
		_player_transfer_changed.emit()


## Retrieves combined list of OS command-line arguments and user arguments.
func get_all_cli_args() -> PackedStringArray:
	var combined: Array[String] = []
	for arg: String in OS.get_cmdline_args():
		combined.append(arg)
	for uarg: String in OS.get_cmdline_user_args():
		if not combined.has(uarg):
			combined.append(uarg)
	return PackedStringArray(combined)


## Parses command line launch arguments for dedicated server, auto-connect, and loadout overrides.
func parse_cli_arguments(custom_args: PackedStringArray = PackedStringArray()) -> Dictionary:
	var args: PackedStringArray = custom_args if not custom_args.is_empty() else get_all_cli_args()
	var result: Dictionary = {}

	var i: int = 0
	while i < args.size():
		var a: String = args[i]
		match a:
			"--legacy-class-session":
				legacy_class_session = true
				result["legacy_class_session"] = true
			"--server", "--dedicated":
				result["dedicated"] = true
				is_dedicated_server = true
				is_server = true
			"--listen", "--host":
				result["listen"] = true
				is_dedicated_server = false
				is_server = true
			"--connect", "--client":
				if i + 1 < args.size() and not args[i + 1].begins_with("--"):
					i += 1
					auto_connect_address = args[i]
				result["connect"] = auto_connect_address
				is_auto_connect = true
				is_server = false
			"--port":
				if i + 1 < args.size() and not args[i + 1].begins_with("--"):
					i += 1
					server_port = args[i].to_int()
					result["port"] = server_port
			"--name", "--callsign":
				if i + 1 < args.size() and not args[i + 1].begins_with("--"):
					i += 1
					player_name = args[i]
					result["name"] = player_name
			"--profile-id", "--identity":
				if i + 1 < args.size() and not args[i + 1].begins_with("--"):
					i += 1
					player_identity = args[i].strip_edges()
					result["profile_id"] = player_identity
			"--class":
				if i + 1 < args.size() and not args[i + 1].begins_with("--"):
					i += 1
					var c_candidate: String = args[i]
					if CLASS_PROFILES.has(c_candidate):
						selected_class_id = c_candidate
						result["class"] = selected_class_id
			"--mission":
				if i + 1 < args.size() and not args[i + 1].begins_with("--"):
					i += 1
					if MISSIONS.has(args[i]):
						selected_mission_id = args[i]
						if selected_mission_id == MISSION_DOMINION_CAMPAIGN:
							selected_campaign_id = "operation_goauld_dominion"
						result["mission"] = selected_mission_id
			"--campaign":
				if i + 1 < args.size() and not args[i + 1].begins_with("--"):
					i += 1
					var camp_id := args[i].strip_edges()
					if VALID_CAMPAIGN_IDS.has(camp_id):
						selected_campaign_id = camp_id
						result["campaign"] = selected_campaign_id
			"--mission-draft":
				if i + 1 < args.size() and not args[i + 1].begins_with("--"):
					i += 1
					if set_draft_mission(args[i]):
						result["mission_draft"] = draft_mission_path
						result["mission"] = selected_mission_id
			"--difficulty":
				if i + 1 < args.size() and not args[i + 1].begins_with("--"):
					i += 1
					var tier_name: String = args[i].to_lower()
					var tiers: Dictionary = {"easy": DIFFICULTY_EASY, "medium": DIFFICULTY_MEDIUM, "mid": DIFFICULTY_MEDIUM, "hard": DIFFICULTY_HARD}
					if tiers.has(tier_name):
						mission_difficulty = tiers[tier_name]
						result["difficulty"] = mission_difficulty
			"--seed":
				if i + 1 < args.size() and not args[i + 1].begins_with("--"):
					i += 1
					var raw_seed: String = args[i].strip_edges()
					if raw_seed.is_valid_int():
						var parsed_seed: int = raw_seed.to_int()
						if parsed_seed > 0:
							run_seed = parsed_seed
							result["seed"] = run_seed
			"--modifier", "--modifiers":
				if i + 1 < args.size() and not args[i + 1].begins_with("--"):
					i += 1
					var raw_mods: PackedStringArray = args[i].split(",", false)
					var combined_mods: Array = selected_modifiers.duplicate()
					for m: String in raw_mods:
						combined_mods.append(m)
					selected_modifiers = _sanitize_modifiers(combined_mods)
					result["modifiers"] = selected_modifiers.duplicate()
			"--auto-start":
				result["auto_start"] = true
				auto_start_mission = true
			"--reconnect":
				result["reconnect"] = true
				auto_reconnect = true
		i += 1

	return result


## Starts dedicated server mode on port, without physical host player controller pawn.
func start_dedicated_server(port: int = DEFAULT_PORT) -> Error:
	is_dedicated_server = true
	var err := host_game(port) if legacy_class_session else host_squad_game(port)
	if err == OK:
		print("NetworkManager: SGC Dedicated Server initialized on port %d." % port)
	return err


## Hosts a 4-player SGC mission server on the specified port.
func host_game(port: int = DEFAULT_PORT, private_session: bool = false, squad_session: bool = false) -> Error:
	disconnect_game(false)
	var squad := get_node_or_null("/root/SquadManager") as SGCSquadManager
	if squad != null and not squad_session: squad.profile = {}

	if port < 0 or port > 65535:
		push_warning("NetworkManager: Invalid server port %d" % port)
		return ERR_INVALID_PARAMETER
	var new_peer := ENetMultiplayerPeer.new()
	if private_session: new_peer.set_bind_ip("127.0.0.1")
	var err := new_peer.create_server(port, MAX_PLAYERS)
	if err != OK:
		push_error("NetworkManager: Failed to create server on port %d (Error %d)" % [port, err])
		return err
	_peer = new_peer
	if is_inside_tree() and multiplayer != null:
		(multiplayer as SceneMultiplayer).server_relay = false
		multiplayer.multiplayer_peer = _peer
	is_server = true
	server_port = port
	local_peer_id = 1

	if is_dedicated_server:
		peers[1] = {
			"name": "SGC COMMAND (DEDICATED)",
			"class_id": "dedicated_server",
			"identity": "dedicated_server",
			"node": null
		}
	else:
		peers[1] = {
			"name": player_name,
			"class_id": selected_class_id,
			"identity": get_local_player_identity(),
			"node": null
		}

	server_started.emit()
	player_list_updated.emit()
	print("NetworkManager: Server started on port %d (Dedicated=%s). Peer ID: 1" % [port, str(is_dedicated_server)])
	return OK


## Joins a remote SGC mission server as a client.
func join_game(address: String = "127.0.0.1", port: int = DEFAULT_PORT) -> Error:
	disconnect_game()
	if port <= 0 or port > 65535 or address.strip_edges().is_empty():
		push_warning("NetworkManager: Invalid join target %s:%d" % [address, port])
		return ERR_INVALID_PARAMETER
	var new_peer := ENetMultiplayerPeer.new()
	var err := new_peer.create_client(address, port)
	if err != OK:
		push_error("NetworkManager: Failed to create client to %s:%d (Error %d)" % [address, port, err])
		return err
	_peer = new_peer
	if is_inside_tree() and multiplayer != null:
		(multiplayer as SceneMultiplayer).server_relay = false
		multiplayer.multiplayer_peer = _peer
	is_server = false
	auto_connect_address = address
	server_port = port
	print("NetworkManager: Connecting to %s:%d..." % [address, port])
	return OK


## Closes existing connection or server.
func disconnect_game(reset_settings: bool = true) -> void:
	_session_generation += 1
	var previous := _peer
	_peer = null
	# Resolve suspended session callers before session_ended retires their worlds.
	_player_transfer_changed.emit()
	# Detach the transport before closing sockets or retiring RPC targets. Gameplay
	# callbacks retain a valid local API while the coordinator removes both worlds.
	if is_inside_tree() and multiplayer != null:
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if previous != null:
		previous.close()
	var squad := get_node_or_null("/root/SquadManager")
	if squad != null: squad.clear_session()
	peers.clear()
	mission_ready_peers.clear()
	_scene_ready_peers.clear()
	_world_baked_peers.clear()
	_bake_failed_peers.clear()
	_mission_epoch += 1
	_player_pauses.clear()
	_paused_actors.clear()
	_restart_acks.clear()
	is_server = false
	local_peer_id = 1
	mission_started = false
	restart_pending = false
	if reset_settings:
		mission_difficulty = DIFFICULTY_EASY
		selected_mission_id = MISSION_SGC_DEFENSE
		selected_campaign_id = "operation_hatak_strike"
		draft_mission_path = ""
		run_seed = 0
		selected_modifiers.clear()
		draft_mission_changed.emit(draft_mission_path)
		campaign_selection_changed.emit(selected_campaign_id)
		mission_selection_changed.emit(selected_mission_id)
		run_variation_changed.emit(run_seed, PackedStringArray(selected_modifiers))
	mission_settings_changed.emit(mission_difficulty)
	if previous != null:
		session_ended.emit()


## Offline operatives and the host can select a mode; connected clients follow the host.
func set_mission_difficulty(tier: int) -> bool:
	if tier < DIFFICULTY_EASY or tier > DIFFICULTY_HARD or mission_started:
		return false
	if is_in_active_session() and not is_server:
		return false
	mission_difficulty = tier
	mission_settings_changed.emit(mission_difficulty)
	if is_in_active_session() and is_server:
		sync_mission_settings.rpc(mission_difficulty)
	return true


@rpc("authority", "call_remote", "reliable")
func sync_mission_settings(tier: int) -> void:
	if tier < DIFFICULTY_EASY or tier > DIFFICULTY_HARD or mission_started:
		return
	mission_difficulty = tier
	mission_settings_changed.emit(mission_difficulty)


func set_run_variation(seed_value: int, modifiers: Array = []) -> bool:
	if seed_value < 0 or mission_started:
		return false
	if is_in_active_session() and not is_server:
		return false
	run_seed = seed_value
	selected_modifiers = _sanitize_modifiers(modifiers)
	var packed := PackedStringArray(selected_modifiers)
	run_variation_changed.emit(run_seed, packed)
	if is_in_active_session() and is_server:
		sync_run_variation.rpc(run_seed, packed)
	return true


@rpc("authority", "call_remote", "reliable")
func sync_run_variation(seed_value: int, modifiers: Array) -> void:
	if seed_value < 0:
		return
	run_seed = seed_value
	selected_modifiers = _sanitize_modifiers(modifiers)
	run_variation_changed.emit(run_seed, PackedStringArray(selected_modifiers))


## Include the selected mode in the transition RPC: every peer applies it before loading gameplay.
func request_start_game() -> void:
	if is_server and not mission_started:
		var squad := get_node_or_null("/root/SquadManager") as SGCSquadManager
		if squad != null and not squad.deployment_error().is_empty(): return
		start_game.rpc(mission_difficulty, selected_mission_id)


@rpc("authority", "call_local", "reliable")
func start_game(tier: int = -1, mission_id: String = "") -> void:
	if mission_id != "" and not MISSIONS.has(mission_id): return
	if mission_started:
		return
	if tier != -1:
		if tier < DIFFICULTY_EASY or tier > DIFFICULTY_HARD:
			return
		mission_difficulty = tier
	if mission_id != "": selected_mission_id = mission_id
	_scene_ready_peers.clear()
	_world_baked_peers.clear()
	_bake_failed_peers.clear()
	_mission_epoch += 1
	mission_started = true
	mission_selection_changed.emit(selected_mission_id)
	mission_settings_changed.emit(mission_difficulty)
	game_started.emit()


## Retry the selected mission on every peer; clients wait for the host's decision.
func request_restart_game() -> bool:
	if is_in_active_session() and not is_server:
		# A dedicated server has no host operative, so an operative in the mission asks for it.
		if not mission_started or peers.get(1, {}).get("class_id", "") != "dedicated_server":
			return false
		request_dedicated_restart.rpc_id(1)
		return true
	if not is_server or not mission_started or restart_pending:
		return false
	restart_pending = true
	_player_transfer_changed.emit()
	_complete_mission_restart.call_deferred()
	return true


func _complete_mission_restart() -> void:
	var session: ENetMultiplayerPeer = _peer
	var tier: int = mission_difficulty
	# The host despawns replicated operatives before any peer replaces the spawner.
	# Reliable despawns must be queued ahead of the reliable world-transition RPC.
	var waiting: Array = mission_ready_peers.keys()
	_restart_acks.clear()
	if is_in_active_session():
		prepare_mission_restart.rpc()
	else:
		prepare_mission_restart()
	# Clients stop sending operative state and acknowledge before the host despawns them;
	# freeing first would leave their in-flight packets addressed to a missing node.
	var deadline: int = Time.get_ticks_msec() + 1500
	while session == _peer and Time.get_ticks_msec() < deadline:
		var pending: bool = false
		for id: int in waiting:
			if peers.has(id) and not _restart_acks.has(id):
				pending = true
		if not pending:
			break
		await get_tree().process_frame
	mission_restart_released.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	if not restart_pending or not mission_started or not is_server or session != _peer:
		return
	if is_in_active_session():
		restart_game.rpc(tier, selected_mission_id)
	else:
		restart_game(tier, selected_mission_id)


@rpc("any_peer", "call_remote", "reliable")
func request_dedicated_restart() -> void:
	var sender: int = multiplayer.get_remote_sender_id()
	if is_dedicated_server and (mission_ready_peers.has(sender) or _bake_failed_peers.has(sender)):
		request_restart_game()


## Advances an active campaign to the next stage after a stage victory and reloads both worlds.
## On a dedicated server, any ready connected operative can request advance; the server enforces
## victory and stage-index idempotency so simultaneous client clicks cause exactly one transition.
func request_advance_campaign_stage() -> bool:
	var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
	if campaign_mgr == null or not bool(campaign_mgr.get("is_campaign_active")):
		return false
	var expected_stage: int = int(campaign_mgr.get("current_stage_index"))
	if is_in_active_session() and not is_server:
		if not mission_started or peers.get(1, {}).get("class_id", "") != "dedicated_server":
			return false
		request_dedicated_campaign_advance.rpc_id(1, expected_stage)
		return true
	if not is_server or not mission_started or restart_pending:
		return false
	return _execute_server_campaign_advance(expected_stage)


@rpc("any_peer", "call_remote", "reliable")
func request_dedicated_campaign_advance(expected_stage_index: int) -> void:
	if not is_dedicated_server or not mission_started or restart_pending:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if not mission_ready_peers.has(sender):
		return
	_execute_server_campaign_advance(expected_stage_index)


func _execute_server_campaign_advance(expected_stage_index: int) -> bool:
	if not is_server or not mission_started or restart_pending:
		return false
	var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
	if campaign_mgr == null or not bool(campaign_mgr.get("is_campaign_active")):
		return false
	if int(campaign_mgr.get("current_stage_index")) != expected_stage_index:
		return false
	if campaign_mgr.has_method(&"can_advance_current_stage") and not bool(campaign_mgr.call(&"can_advance_current_stage")):
		return false
	if not bool(campaign_mgr.call(&"advance_to_next_stage")):
		return false
	return request_restart_game()


## Returns a stable operative identity that survives reconnects and host restarts (independent of
## transient ENet peer IDs). Uses explicit `--profile-id` when supplied, otherwise combines a
## persisted per-profile token with the normalized callsign so separate PCs and headless co-located
## test peers remain distinct yet repeatable across relaunches.
func get_local_player_identity() -> String:
	var explicit := player_identity.strip_edges()
	if not explicit.is_empty():
		return explicit
	var callsign_key := player_name.strip_edges().to_lower()
	if callsign_key.is_empty():
		callsign_key = "operative"
	var token := _load_or_create_profile_token()
	return "%s:%s" % [token, callsign_key]


func _load_or_create_profile_token() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(PROFILE_CONFIG_PATH) == OK:
		var existing := str(cfg.get_value("profile", "token", "")).strip_edges()
		if not existing.is_empty():
			return existing
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var token := "op_%08x%08x" % [rng.randi(), rng.randi()]
	cfg.set_value("profile", "token", token)
	cfg.save(PROFILE_CONFIG_PATH)
	return token


@rpc("authority", "call_local", "reliable")
func prepare_mission_restart() -> void:
	mission_ready_peers.clear()
	_scene_ready_peers.clear()
	_world_baked_peers.clear()
	_bake_failed_peers.clear()
	_mission_epoch += 1
	mission_restart_preparing.emit()
	if is_in_active_session() and not is_server:
		acknowledge_mission_restart.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func acknowledge_mission_restart() -> void:
	if is_server and restart_pending:
		_restart_acks[multiplayer.get_remote_sender_id()] = true


@rpc("authority", "call_local", "reliable")
func restart_game(tier: int, mission_id: String = "") -> void:
	if mission_id != "" and not MISSIONS.has(mission_id): return
	restart_pending = false
	if tier < DIFFICULTY_EASY or tier > DIFFICULTY_HARD:
		return
	# A peer registered during preparation stays in the lobby until this new world.
	if not mission_started:
		start_game(tier, mission_id)
		return
	if mission_id != "": selected_mission_id = mission_id
	_scene_ready_peers.clear()
	_world_baked_peers.clear()
	_bake_failed_peers.clear()
	_mission_epoch += 1
	mission_selection_changed.emit(selected_mission_id)
	mission_difficulty = tier
	mission_settings_changed.emit(tier)
	game_started.emit()


@rpc("any_peer", "call_local", "reliable")
func register_player(p_name: String, p_class_id: String, p_identity: String = "") -> void:
	if not CLASS_PROFILES.has(p_class_id):
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = local_peer_id
	var resolved_identity := p_identity.strip_edges()
	if resolved_identity.is_empty():
		resolved_identity = "name:" + p_name.strip_edges().to_lower()
	peers[sender_id] = {
		"name": p_name,
		"class_id": p_class_id,
		"identity": resolved_identity,
		"node": null
	}
	var squad := get_node_or_null("/root/SquadManager")
	if is_server and squad != null and not bool(squad.call("admit_peer", sender_id, resolved_identity)):
		peers.erase(sender_id)
		if _peer != null and sender_id != 1:
			_peer.disconnect_peer(sender_id)
		return
	print("NetworkManager: Registered player '%s' (%s) with Peer ID %d" % [p_name, p_class_id, sender_id])
	player_list_updated.emit()
	# If server, sync full roster to new peer
	if is_server:
		if squad != null:
			squad.call("send_to_peer", sender_id)
		# Transport is a star: the host owns roster announcements, not a client's
		# broadcast arriving before other clients know that peer exists.
		sync_peer_info.rpc(sender_id, p_name, p_class_id)
		if multiplayer.has_multiplayer_peer() and sender_id != multiplayer.get_unique_id():
			sync_mission_settings.rpc_id(sender_id, mission_difficulty)
			if not draft_mission_path.is_empty():
				sync_draft_mission_path.rpc_id(sender_id, draft_mission_path)
			sync_mission_selection.rpc_id(sender_id, selected_mission_id)
			sync_campaign_selection.rpc_id(sender_id, selected_campaign_id)
			if run_seed > 0 or not selected_modifiers.is_empty():
				sync_run_variation.rpc_id(sender_id, run_seed, PackedStringArray(selected_modifiers))
			var campaign_mgr: Node = get_node_or_null("/root/CampaignManager")
			if campaign_mgr != null and campaign_mgr.get("is_campaign_active") and campaign_mgr.has_method(&"sync_to_peer"):
				campaign_mgr.call(&"sync_to_peer", sender_id)
		for id: int in peers:
			if id != sender_id:
				sync_peer_info.rpc_id(sender_id, id, peers[id]["name"], peers[id]["class_id"])
		if mission_started and not restart_pending and sender_id != 1:
			start_game.rpc_id(sender_id, mission_difficulty, selected_mission_id)


@rpc("authority", "call_remote", "reliable")
func sync_peer_info(peer_id: int, p_name: String, p_class_id: String) -> void:
	peers[peer_id] = {
		"name": p_name,
		"class_id": p_class_id,
		"node": null
	}
	player_list_updated.emit()


func _configure_enet_timeouts(peer_id: int) -> void:
	if _peer == null:
		return
	var packet_peer := _peer.get_peer(peer_id)
	if packet_peer != null:
		# Raise timeout_min from ENet's 5s default so heavy two-world loads/navmesh bakes
		# on low-RTT links never falsely drop a loading peer. Explicit disconnects remain instant.
		packet_peer.set_timeout(32, 30000, 60000)


func _on_peer_connected(id: int) -> void:
	_configure_enet_timeouts(id)
	print("NetworkManager: Peer connected with ID: %d" % id)
	peer_connected_event.emit(id)


func _on_peer_disconnected(id: int) -> void:
	print("NetworkManager: Peer disconnected with ID: %d" % id)
	var squad := get_node_or_null("/root/SquadManager")
	if squad != null:
		squad.call("release_peer", id)
	peers.erase(id)
	mission_ready_peers.erase(id)
	_scene_ready_peers.erase(id)
	_world_baked_peers.erase(id)
	_bake_failed_peers.erase(id)
	_restart_acks.erase(id)
	player_list_updated.emit()
	peer_disconnected_event.emit(id)
	_player_transfer_changed.emit()
	if is_server:
		_broadcast_departure.call_deferred(id, _session_generation)


## Returns true when `peer_id` has a live ENet link ready to accept outgoing packets.
func is_peer_transport_connected(peer_id: int) -> bool:
	if not is_inside_tree() or multiplayer == null or not multiplayer.has_multiplayer_peer():
		return false
	if not (peer_id in multiplayer.get_peers()):
		return false
	if _peer != null and multiplayer.multiplayer_peer == _peer:
		var packet_peer: ENetPacketPeer = _peer.get_peer(peer_id)
		if packet_peer == null or not packet_peer.is_active():
			return false
		if packet_peer.get_state() != ENetPacketPeer.STATE_CONNECTED or packet_peer.get_channels() <= 0:
			return false
	return true


func _broadcast_departure(id: int, generation: int) -> void:
	if generation != _session_generation or not is_server or not is_in_active_session() or peers.has(id):
		return
	# ENet must finish draining a loss burst before we send to its survivors.
	var readiness: Array = mission_ready_peers.keys()
	for survivor_id: int in multiplayer.get_peers():
		if survivor_id == 1 or not is_peer_transport_connected(survivor_id):
			continue
		sync_peer_removed.rpc_id(survivor_id, id)
		sync_mission_readiness.rpc_id(survivor_id, readiness)


@rpc("authority", "call_remote", "reliable")
func sync_peer_removed(id: int) -> void:
	peers.erase(id)
	mission_ready_peers.erase(id)
	player_list_updated.emit()
	peer_disconnected_event.emit(id)


func _on_connected_to_server() -> void:
	_configure_enet_timeouts(1)
	local_peer_id = multiplayer.get_unique_id()
	reconnect_attempts = 0
	print("NetworkManager: Successfully connected to server. Local Peer ID: %d" % local_peer_id)
	connection_succeeded.emit()
	# Register self with server
	register_player.rpc(player_name, selected_class_id, get_local_player_identity())


func _on_connection_failed() -> void:
	push_warning("NetworkManager: Connection failed")
	disconnect_game()
	connection_failed.emit()


func _on_server_disconnected() -> void:
	if _peer == null:
		return
	var was_server := is_server
	print("NetworkManager: Server disconnected")
	disconnect_game()
	var generation := _session_generation
	server_disconnected.emit()

	if auto_reconnect and not was_server and generation == _session_generation:
		if reconnect_attempts < MAX_RECONNECT_ATTEMPTS:
			reconnect_attempts += 1
			print("NetworkManager: Auto-reconnecting attempt %d/%d to %s:%d..." % [
				reconnect_attempts, MAX_RECONNECT_ATTEMPTS, auto_connect_address, server_port
			])
			reconnecting_tick.emit(reconnect_attempts, MAX_RECONNECT_ATTEMPTS)
			var tree := get_tree()
			if tree != null:
				var address := auto_connect_address
				var port := server_port
				var timer := tree.create_timer(1.5)
				timer.timeout.connect(func() -> void:
					if generation == _session_generation and auto_reconnect and not is_in_active_session():
						join_game(address, port)
				)
		else:
			print("NetworkManager: Auto-reconnect aborted after reaching maximum attempts.")
			auto_reconnect_failed.emit()


@rpc("any_peer", "call_remote", "reliable")
func report_mission_ready() -> void:
	if not is_server or not mission_started or restart_pending:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender in multiplayer.get_peers() and peers.has(sender) and not mission_ready_peers.has(sender):
		_scene_ready_peers[sender] = true
		_promote_mission_ready(sender)


@rpc("any_peer", "call_remote", "reliable")
func report_world_baked() -> void:
	if not is_server or not mission_started or restart_pending:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender in multiplayer.get_peers() and peers.has(sender) and not mission_ready_peers.has(sender) and not _bake_failed_peers.has(sender):
		_world_baked_peers[sender] = true
		_promote_mission_ready(sender)


@rpc("any_peer", "call_remote", "reliable")
func report_world_bake_failed(world_label: String, reason: String) -> void:
	if not is_server or not mission_started or restart_pending:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender in multiplayer.get_peers() and peers.has(sender):
		_bake_failed_peers[sender] = {"world": world_label, "reason": reason}
		_world_baked_peers.erase(sender)
		if mission_ready_peers.erase(sender):
			sync_mission_readiness.rpc(mission_ready_peers.keys())
		push_warning("NetworkManager: Peer %d withheld from mission readiness after bake failure in %s: %s" % [
			sender, world_label, reason
		])
		mission_peer_bake_failed.emit(sender, world_label, reason)


func _promote_mission_ready(sender: int) -> void:
	if not _scene_ready_peers.has(sender) or not _world_baked_peers.has(sender):
		return
	if mission_ready_peers.has(sender):
		return
	mission_ready_peers[sender] = true
	sync_mission_readiness.rpc(mission_ready_peers.keys())
	mission_peer_ready.emit(sender)


@rpc("authority", "call_remote", "reliable")
func sync_mission_readiness(ready: Array) -> void:
	mission_ready_peers.clear()
	for id: int in ready:
		mission_ready_peers[id] = true


func configure_mission_sync(sync: MultiplayerSynchronizer) -> void:
	if not is_in_active_session() or sync.get_parent().multiplayer != multiplayer:
		return
	# The filter alone gates unready peers. Turning public visibility off as well would hide
	# server-owned actors from every client, because no per-peer visibility is ever granted.
	sync.add_visibility_filter(_mission_peer_visible)
	sync.update_visibility()


func _mission_peer_visible(id: int) -> bool:
	return id == 1 or mission_ready_peers.has(id)


## The owner publishes movement only to the host, which already has its operative.
## Peer-to-peer publication races the host's spawn/despawn stream on other clients.
func configure_player_movement(sync: MultiplayerSynchronizer) -> void:
	if not is_in_active_session() or sync.get_parent().multiplayer != multiplayer:
		return
	sync.add_visibility_filter(_movement_server_visible)
	sync.update_visibility()


func _movement_server_visible(id: int) -> bool:
	return id == 1


## Host-owned observers use the same ordered sender as the authoritative spawner.
## Never echo a delayed pose to the operative who is controlling it.
func configure_player_relay(sync: MultiplayerSynchronizer, owner: int) -> void:
	# Independent MultiplayerAPI fixtures retain their direct synchronization path.
	sync.public_visibility = false
	if not is_in_active_session() or sync.get_parent().multiplayer != multiplayer:
		return
	sync.public_visibility = true
	configure_mission_sync(sync)
	if sync.has_meta("squad_owner_filter"):
		sync.remove_visibility_filter(sync.get_meta("squad_owner_filter"))
	var filter := _movement_observer_visible.bind(owner)
	sync.set_meta("squad_owner_filter", filter)
	sync.add_visibility_filter(filter)
	sync.update_visibility()


func _movement_observer_visible(id: int, owner: int) -> bool:
	return id != owner


## Key-event actions also consult the pause; stopping physics alone does not stop input.
func is_player_paused_for_transfer(actor: Node) -> bool:
	if _player_pauses.has(actor.get_instance_id()):
		return true
	for saved: Dictionary in _paused_actors.values():
		if saved.actor == actor:
			return true
	return false


func pause_player_for_transfer(actor: Node) -> bool:
	return (await begin_player_transfer(actor)) >= 0


func begin_player_transfer(actor: Node) -> int:
	return await _begin_player_transfer(actor)


func abort_player_transfer(owner: int, token: int) -> void:
	if token > 0 and is_server and owner in multiplayer.get_peers():
		resume_player_transfer.rpc_id(owner, token)


## Drain the owner's reliable movement stream before changing its position or world.
func _begin_player_transfer(actor: Node) -> int:
	var owner := actor.get_multiplayer_authority()
	if owner == 1:
		return 0
	if not is_server or restart_pending or owner not in multiplayer.get_peers():
		return -1
	var actor_id := actor.get_instance_id()
	if _player_pauses.has(actor_id):
		return -1
	_next_transfer_token += 1
	var token := _next_transfer_token
	var actor_path := actor.get_path()
	var session_peer := _peer
	var state := {"owner": owner, "token": token, "acked": false, "timed_out": false, "deadline": Time.get_ticks_msec() + 5000}
	_player_pauses[actor_id] = state
	prepare_player_transfer.rpc_id(owner, actor_path, token)
	while session_peer == _peer and not restart_pending and owner in multiplayer.get_peers():
		if state.acked or state.timed_out:
			break
		await _player_transfer_changed
	_player_pauses.erase(actor_id)
	if session_peer != _peer or restart_pending:
		return -1
	if owner not in multiplayer.get_peers():
		return -1
	if not state.acked or not is_instance_valid(actor) or actor.is_queued_for_deletion():
		resume_player_transfer.rpc_id(owner, token)
		return -1
	return token


## Calculate clearance after the owner stops moving. Both replicas commit the new
## position before the owner resumes publishing movement.
func relocate_player(actor: Node, arrival: Callable) -> bool:
	if not is_server:
		return false
	var owner := actor.get_multiplayer_authority()
	var token := await _begin_player_transfer(actor)
	if token < 0:
		return false
	var destination: Vector3 = arrival.call() if arrival.is_valid() else Vector3.INF
	if destination.is_finite():
		actor.apply_transport_arrival(destination)
	if token > 0:
		resume_player_transfer.rpc_id(owner, token, destination)
	return destination.is_finite()


@rpc("authority", "call_remote", "reliable")
func prepare_player_transfer(actor_path: NodePath, token: int) -> void:
	var actor := get_node_or_null(actor_path)
	if actor != null and actor.get_multiplayer_authority() == multiplayer.get_unique_id():
		var sync := actor.get_node("MultiplayerSynchronizer") as MultiplayerSynchronizer
		var cleanup := func() -> void: _paused_actors.erase(token)
		_paused_actors[token] = {"actor": actor, "physics": actor.is_physics_processing(), "visible": sync.public_visibility, "cleanup": cleanup}
		actor.tree_exited.connect(cleanup, CONNECT_ONE_SHOT)
		actor.set_physics_process(false)
		sync.public_visibility = false
		acknowledge_player_transfer.rpc_id(1, token)


@rpc("any_peer", "call_remote", "reliable")
func acknowledge_player_transfer(token: int) -> void:
	if not is_server:
		return
	var sender := multiplayer.get_remote_sender_id()
	for state: Dictionary in _player_pauses.values():
		if state.token == token and state.owner == sender:
			state.acked = true
			_player_transfer_changed.emit()
			return


@rpc("authority", "call_remote", "reliable")
func resume_player_transfer(token: int, destination: Vector3 = Vector3.INF) -> void:
	var saved: Dictionary = _paused_actors.get(token, {})
	if not saved.is_empty() and is_instance_valid(saved.actor):
		var actor: Node = saved.actor
		actor.tree_exited.disconnect(saved.cleanup)
		if destination.is_finite():
			actor.apply_transport_arrival(destination)
		actor.set_physics_process(saved.physics and not MissionWorld.combat_ended(actor))
		(actor.get_node("MultiplayerSynchronizer") as MultiplayerSynchronizer).public_visibility = saved.visible
	_paused_actors.erase(token)


## Sends a mission RPC to every peer that has the receiving node. A peer that is still loading
## the world, or has not yet been sent a spawned actor, would log an engine error; it asks for
## snapshots once its copy exists. World nodes exist on every ready peer. For a spawned actor
## pass its HealthComponent, which knows the peers whose copy has reported in.
## Callers run a `call_local` method themselves. `actor` is untyped on purpose: naming the
## HealthComponent class here would make the two scripts reference each other, and Godot
## then never frees either (reported as leaked resources at exit).
static func mission_rpc(node: Node, method: StringName, args: Array = [], actor: Node = null) -> void:
	if not node.is_inside_tree() or not node.multiplayer.has_multiplayer_peer():
		return
	# Untyped: a script that names its own class from a static function is never freed.
	var net: Node = node.get_node_or_null("/root/NetworkManager")
	var gated: bool = net != null and net.is_in_active_session() and node.multiplayer == net.multiplayer
	var ready_peers: Dictionary = net.get("mission_ready_peers") if gated else {}
	for id: int in node.multiplayer.get_peers():
		if gated and id != 1:
			if not ready_peers.has(id):
				continue
			if not bool(net.call(&"is_peer_transport_connected", id)):
				continue
			if actor != null and not (actor.get("replica_peers") as Dictionary).has(id):
				continue
		node.callv(&"rpc_id", [id, method] + args)


func set_mission(mission_id: String) -> bool:
	if not MISSIONS.has(mission_id) or mission_started: return false
	if is_in_active_session() and not is_server: return false
	if mission_id != MISSION_DRAFT_OPERATION and not draft_mission_path.is_empty():
		draft_mission_path = ""
		draft_mission_changed.emit(draft_mission_path)
		if is_in_active_session() and is_server:
			sync_draft_mission_path.rpc("")
	if mission_id == MISSION_DOMINION_CAMPAIGN and selected_campaign_id != "operation_goauld_dominion":
		set_campaign_id("operation_goauld_dominion")
	selected_mission_id = mission_id
	mission_selection_changed.emit(mission_id)
	if is_in_active_session() and is_server: sync_mission_selection.rpc(mission_id)
	return true


func set_campaign_id(campaign_id: String) -> bool:
	var clean := campaign_id.strip_edges()
	if not VALID_CAMPAIGN_IDS.has(clean) or mission_started:
		return false
	if is_in_active_session() and not is_server:
		return false
	selected_campaign_id = clean
	campaign_selection_changed.emit(selected_campaign_id)
	if is_in_active_session() and is_server:
		sync_campaign_selection.rpc(selected_campaign_id)
	return true


@rpc("authority", "call_remote", "reliable")
func sync_campaign_selection(campaign_id: String) -> void:
	if not VALID_CAMPAIGN_IDS.has(campaign_id) or mission_started:
		return
	selected_campaign_id = campaign_id
	campaign_selection_changed.emit(selected_campaign_id)


func switch_mission_in_session(next_mission_id: String) -> bool:
	if not MISSIONS.has(next_mission_id) or not mission_started or restart_pending:
		return false
	if is_in_active_session() and not is_server:
		return false
	if next_mission_id != MISSION_DRAFT_OPERATION and not draft_mission_path.is_empty():
		draft_mission_path = ""
		draft_mission_changed.emit(draft_mission_path)
	selected_mission_id = next_mission_id
	mission_selection_changed.emit(next_mission_id)
	return request_restart_game()


func set_draft_mission(path: String) -> bool:
	if mission_started or (is_in_active_session() and not is_server):
		return false
	var clean_path: String = path.strip_edges().simplify_path()
	if not (clean_path.begins_with("res://") or clean_path.begins_with("user://")) or not clean_path.ends_with(".tres"):
		return false
	if not ResourceLoader.exists(clean_path):
		return false
	var loaded: Resource = ResourceLoader.load(clean_path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
	if loaded == null or not loaded.has_method(&"validate") or loaded.get(&"layout") == null:
		return false
	var errors: PackedStringArray = loaded.call(&"validate") as PackedStringArray
	if not errors.is_empty():
		push_warning("NetworkManager: Refused invalid draft mission '%s': %s" % [clean_path, "; ".join(errors)])
		return false
	draft_mission_path = clean_path
	selected_mission_id = MISSION_DRAFT_OPERATION
	draft_mission_changed.emit(draft_mission_path)
	mission_selection_changed.emit(selected_mission_id)
	if is_in_active_session() and is_server:
		sync_draft_mission_path.rpc(draft_mission_path)
		sync_mission_selection.rpc(selected_mission_id)
	return true


@rpc("authority", "call_remote", "reliable")
func sync_draft_mission_path(path: String) -> void:
	if mission_started:
		return
	draft_mission_path = path
	draft_mission_changed.emit(draft_mission_path)


@rpc("authority", "call_remote", "reliable")
func sync_mission_selection(mission_id: String) -> void:
	if not MISSIONS.has(mission_id) or mission_started: return
	selected_mission_id = mission_id
	mission_selection_changed.emit(mission_id)


func host_squad_game(port: int = DEFAULT_PORT, private_session: bool = false) -> Error:
	var squad := get_node_or_null("/root/SquadManager") as SGCSquadManager
	if squad != null and not squad.active(): squad.configure(SquadCatalog.default_profile())
	return host_game(port, private_session, true)
