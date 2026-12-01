# Sprints 46 & 47 — Alpha Site Protected Survivor Rescue

**Date:** 2 December 2026  
**Scope:** [Sprint 46 & 47 briefs](../plans/operation-quality-sprints.md#46--prototype-one-new-mission-verb) (protected-subject rescue prototype, objective vocabulary expansion `rescue_contact` + `require_survivor`, 2-route Alpha Site rescue layout, standalone mission slot, listen/dedicated/late-join coverage, and regression verification).

## Sprint 46 Prototype Evaluation & Edge-Case Record

| Scenario | Verified Behaviour | Result / Readability |
|---|---|---|
| Initial stranded contact (`cmd_observation`) | `Survivor1` (`LT. VANCE`) spawns on walkable observation deck floor in `State.WAITING_CONTACT` with `[E] LT. VANCE / AWAITING CONTACT` nameplate and `RESCUE CONTACT` beacon; interacting binds `leader_peer_id`/`leader_callsign`, transitions to `State.FOLLOWING`, and advances objective `0 -> 1`. | Pass (solo + ENet client) |
| Solo completion & extraction gating | Single standing operative can contact, escort, and extract together; entering `entry` extraction radius alone while `Survivor1` is still outside emits a deduplicated `HOLD EXTRACTION — WAITING FOR SURVIVOR` toast and holds extraction until `Survivor1` enters `entry`. | Pass |
| Leader downed -> handoff | When the active leader goes down, `MissionSurvivor` clears `leader_peer_id`, records `stopped_sector`, switches to `State.WAITING_LEADER` (`[E] LT. VANCE / WAITING AT <SECTOR>`), and transfers escort cleanly to any standing operative who presses `[E]`. | Pass (solo + listen + dedicated) |
| Leader disconnected | Freeing/removing the active leader cleanly transitions `MissionSurvivor` to `State.WAITING_LEADER` with `LEADER DISCONNECTED — WAITING FOR HANDOFF` and zero script errors. | Pass |
| Blocked doorway (reroute & hard block) | Locking `checkpoint_gate` routes `Survivor1` through the alternate `barracks -> cargo_bay -> west_hall` flank via `LevelNavigator`; locking `cmd_lock` transitions `Survivor1` cleanly into `State.BLOCKED` (`STOPPED AT LOCKED DOOR (UPPER COMMAND ROOM)`) without vibration and resumes `FOLLOWING` automatically on unlock. | Pass |
| Late join mid-escort | Newly joining clients replicate `is_contacted`, `current_state`, `leader_peer_id`, `leader_callsign`, `stopped_sector`, and `objectives.index == 1` cleanly via `SceneReplicationConfig` + `request_survivor_snapshot()`. | Pass (listen + dedicated) |
| Retry cleanup | `request_restart_game()` destroys the prior world and spawns a fresh `WAITING_CONTACT` survivor with `objectives.index == 0`, `failure_reason == ""`, and `mission_result == -1` with zero `ObjectDB` leaks. | Pass (solo + listen + dedicated) |
| Survivor loss rule | Incapacitating `Survivor1` transitions once to `State.INCAPACITATED`, emits `survivor_incapacitated`, syncs `failure_reason` (`SURVIVOR LOST — LT. VANCE INCAPACITATED`) to active and late-joining peers, freezes world combatants (`GateRoom._stop_combatant`), and finishes once with `RESCUE FAILED`. | Pass (solo + listen + dedicated) |

**Promotion Verdict (Sprint 46 -> 47):** The rescue-and-escort loop gives a two-operative pair a genuine reason to split leader vs point security, creates meaningful route choices when bypassing `checkpoint`, surfaces clear visual/HUD state on leader down/disconnect/blockage, and completes cleanly solo and under ENet listen/dedicated servers. Promoted to standalone visible mission slot `alpha_site_rescue`; formal two-player human session impressions remain tracked alongside the other Sprints 41–45 human acceptance gates.

## Sprint 47 Deliverables

1. **Two-route Alpha Site Rescue Layout (`tools/level_authoring.py`):**
   - Generated [`alpha_site_rescue.tres`](../../client/resources/levels/alpha_site_rescue.tres) (`tauri_sgc` theme, 10 rooms, 0 layout errors) validated against [`alpha_site_rescue.requirements.json`](../maps/briefs/alpha_site_rescue.requirements.json):
     - Two distinct unlocked approaches between `extract_hub` and `inner_hub`: guarded `checkpoint` route vs longer `west_hall -> cargo_bay -> barracks` flank.
     - Single-approach observation/command wing (`cmd_observation` reached `only_via cmd_command`).
   - Preserved original [`ai2_tauri_alpha_site.tres`](../../client/resources/levels/ai2_tauri_alpha_site.tres), [`tauri_alpha_site.tres`](../../client/resources/missions/tauri_alpha_site.tres), and [`TauriAlphaSiteMission.tscn`](../../client/scenes/mission/TauriAlphaSiteMission.tscn) untouched.

2. **Objective Vocabulary, Protected Subject & Standalone Mission Slot:**
   - Expanded [`MissionObjective.gd`](../../client/scripts/mission/MissionObjective.gd) (`rescue_contact` kind and `require_survivor` extraction gate), [`MissionDefinition.gd`](../../client/scripts/mission/MissionDefinition.gd), [`MissionObjectives.gd`](../../client/scripts/mission/MissionObjectives.gd), [`MissionSurvivor.gd`](../../client/scripts/entities/MissionSurvivor.gd) / [`MissionSurvivor.tscn`](../../client/scenes/entities/MissionSurvivor.tscn), [`ModularMission.gd`](../../client/scripts/mission/ModularMission.gd), and [`GateRoom.gd`](../../client/scripts/world/GateRoom.gd).
   - Authored [`alpha_site_rescue.tres`](../../client/resources/missions/alpha_site_rescue.tres) and [`AlphaSiteRescueMission.tscn`](../../client/scenes/mission/AlphaSiteRescueMission.tscn), and registered `MISSION_ALPHA_SITE_RESCUE` in [`NetworkManager.gd`](../../client/scripts/net/NetworkManager.gd), [`MissionDifficulty.gd`](../../client/scripts/mission/MissionDifficulty.gd), and [`Lobby.gd`](../../client/scripts/ui/Lobby.gd) (`LAUNCH ALPHA SITE RESCUE`, verified within `1280×720` alignment envelope).

## Verification

- `flock /tmp/tdc-godot-network-tests.lock python3 tools/run_godot_tests.py --skip-import test_alpha_site_rescue test_alpha_site_rescue_multiplayer test_alpha_site_rescue_dedicated` — **3/3 PASS**.
- `flock /tmp/tdc-godot-network-tests.lock python3 tools/run_godot_tests.py test_alpha_site_outpost test_mission_selection_uat test_gate_travel_multiplayer test_level_planning test_gate_travel test_goauld_infiltration_mission test_modular_extraction_mission test_world_coexistence` — **8/8 PASS** (covering `tauri_alpha_site`, `travel_infiltration`, Lobby layout, and modular planning regressions).
- `python3 tools/level_authoring.py topology --layout res://resources/levels/alpha_site_rescue.tres --requirements docs/maps/briefs/alpha_site_rescue.requirements.json` — **PASS** (`"ok": true`).
