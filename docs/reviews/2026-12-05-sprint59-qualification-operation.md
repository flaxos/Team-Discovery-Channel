# Sprint 59 Review — Teach the Loop Through an Operation (*The Missing Survey Ping — P2X-119*)

- **Date:** 2026-12-05
- **Branch:** `feat/sprint59-qualification-operation` (stacked on `feat/sprint58-sgc-catalogue`)
- **Plan Reference:** [SGC operation sprints 54–60](../plans/sgc-operation-sprints.md) · [SGC operation design](../plans/sgc-operation-design.md#tutorial-as-an-optional-operation)

## Summary of Implementation

1. **Authoring Contracts & Editor Round-Trip (`MissionDefinition`, `MissionAuthoring`, `modular_editor`):**
   - Added `practice_only: bool` and `recommended_next_mission_id: String` to `client/scripts/mission/MissionDefinition.gd` and exported both in `build_orders_preview()`.
   - Exposed both fields in `client/scripts/mission/MissionAuthoring.gd` (`set_operation`, `_apply_operation_fields`, `inspect_mission`, `_copy_mission`) and `client/addons/modular_editor/mission_model.gd` / `mission_panel.gd`.

2. **Authored Qualification Operation (*The Missing Survey Ping — P2X-119*):**
   - Built native `LevelLayout` [client/resources/levels/survey_ping_qualification.tres](../../client/resources/levels/survey_ping_qualification.tres) via `python3 tools/level_authoring.py apply` (`tauri_sgc` theme, 13 instances, 13 connections, 1 loop connecting `gate` (`room16` / `stargate_dhd`) -> `approach` -> `entry_junction` -> **Short Exposed Route** (`exposed_lane` -> `patrol_post` checkpoint) vs **Quiet Cargo Flank** (`flank_corner` -> `flank_storage` cargo -> `flank_turn`) -> `relay_hub` -> `relay_room` (`observation_communications`)).
   - Validated layout cleanly (`validate --summary`: `ok: true`, `warnings: []`; `topology`: `separate_areas: 1`, `loops: 1`).
   - Built native `MissionDefinition` [client/resources/missions/survey_ping_qualification.tres](../../client/resources/missions/survey_ping_qualification.tres) via `python3 tools/level_authoring.py mission apply` (`practice_only = true`, `target_code = "P2X-119"`, `recommended_next_mission_id = "travel_infiltration"`, 2 objectives `recover_survey_telemetry` + `extract`, 1 patrol, and 3 native triggers `junction_route_cue`, `alert_recovery_cue`, `sabotage_discovery_cue`) and scene [client/scenes/mission/SurveyPingQualificationMission.tscn](../../client/scenes/mission/SurveyPingQualificationMission.tscn).
   - Validated mission runtime cleanly (`mission validate`: all 6 checks `definition`, `navigation`, `operation`, `return_contract`, `spawn_safety`, `vista_clearance` passed, `ok: true`, `warnings: []`).

3. **SGC Registration, Progression Isolation & Direct Regular Orders Switch:**
   - Added `MISSION_QUALIFICATION_SURVEY` (`"travel_survey_qualification"`) to `NetworkManager.MISSIONS` (public SGC catalogue now 6 entries, 8 with UAT toggle), `Lobby.gd`, and `MissionSession.EXPEDITION_MISSION_IDS`.
   - Added `MissionSession.is_practice_qualification()` so Qualification operations never call `CampaignManager.record_stage_completion(...)` or mutate `career_records` / `campaign_save.json`.
   - Added host-authoritative `NetworkManager.switch_mission_in_session()` and `MissionSession.request_switch_to_regular_orders()` so squads can skip directly to `Operation Outpost Recon (P3X-421)` (`travel_infiltration`) from the briefing modal or launch straight into it from debrief.
   - Updated `ArmoryResupplyStation.gd` to format the active expedition's `target_code` dynamically and mark only the interacting operative's local drill state via `notify_armoury_note`.

4. **Recoverable GDO IDC Feedback, Live Keybinding Prompts & Supervised Coach HUD:**
   - Extended `KeybindingManager.PROMPT_ACTIONS` with `"C": "crouch"`, `"RMB": "aim"`, `"SHIFT": "sprint"`, and `"B": "share_ammo"`.
   - Updated `DHDDialer.gd` (`gdo_error_count`, `last_error_message`) so wrong GDO IDC beats reset `gdo_index` to `0/4` while keeping all 7 Earth chevrons locked and showing actionable recovery messaging; suppressed redundant 3D billboard overlap when the local player's 2D `DHDPanel` is active.
   - Added non-overlapping bottom-left `QualificationCoachPanel` in `HUD.gd` (auto-hides during Level 27 modal, fades SGC safe drill banner on completion + authorization, tracks per-peer state independently so companions do not lock out learners, updates live on `KeybindingManager.bindings_changed`), plus `SKIP TO OUTPOST RECON (P3X-421)` / `PROCEED TO OUTPOST RECON (P3X-421)` actions, `[TAB]` practice recap, and `"EXCLUDED FROM CAREER STATS"` debrief line.

## Automated & GPU Verification Evidence

| Check | Command / Script | Result |
|---|---|---|
| Credits & Python tests | `python3 tools/sync_asset_credits.py --check && python3 -m unittest discover -s tools/tests -v` | 42 assets current; 69/69 OK |
| Layout & mission validation | `tools/level_authoring.py validate` & `mission validate` on `survey_ping_qualification.tres` | `ok: true`, all checks green, 0 warnings |
| Sprint 59 single-player | `test_sprint59_qualification.gd` | PASS (56 checks, exit 0, 0 log/ObjectDB errors) |
| Sprint 59 multiplayer (port 19996) | `test_sprint59_qualification_multiplayer.gd` | PASS (host 24 checks + client 16 checks, exit 0, 0 log/ObjectDB errors) |
| GPU visual captures (Forward+ RTX 3060) | `sprint59_visual_review.gd` -> 4 PNGs in `build/sprint59/captures/` (`01`..`04`) | Inspected all 4 PNGs; caught & fixed top-left coach overlap and duplicate 3D DHD text, re-captured & re-inspected clean |
| Regression suites (13 additional suites) | `test_sprint48_gate_iris_and_lobby`, `test_mission_selection_uat`, `test_sprint56_sgc_expedition`, `test_sprint57_mission_authoring`, `test_sprint58_sgc_catalogue`, `test_sprint58_sgc_catalogue_multiplayer`, `test_modular_editor_controls`, `test_gate_return_multiplayer`, `test_campaign_progression`, `test_goauld_infiltration_mission`, `test_world_coexistence`, `test_modular_extraction_mission`, `test_gate_travel` | All 15/15 Godot headless suites exited 0 with 0 log/ObjectDB errors |

## Open Human Acceptance

- **D-011 Two-Player Human Acceptance:** **OPEN** (automated two-process ENet checks verified sync and state; live human two-player acceptance remains pending).
- **Fresh Solo & Fresh Pair Qualification Playtest (`sgc-operation-design.md`):** **OPEN** (ask a fresh solo player and a fresh pair to explain why the gate is blocked, choose an approach without coaching, and complete a return in the next regular operation).
