# Sprint 60 Review — Rework One Campaign for Episode Pacing (*Operation Ha'tak Strike*)

- **Date:** 2026-12-05
- **Branch:** `feat/sprint60-hatak-campaign-pacing` (stacked on `feat/sprint59-qualification-operation`)
- **Plan Reference:** [SGC operation sprints 54–60](../plans/sgc-operation-sprints.md)

## Summary of Implementation

1. **Three-Stage Episode Structure, Discovery Questions & Optional Triggers:**
   - Updated [operation_hatak_strike.tres](../../client/resources/campaigns/operation_hatak_strike.tres) (`stage_1_intel`, `stage_2_breach`, `stage_3_objective`) with per-stage `discovery_question`, `decision_cue`, `optional_intel_id`, `optional_intel_trigger_id`, `optional_intel_title`, `optional_intel_payoff`, and `threat_payoff` metadata while preserving all existing stage IDs, mission mappings, gate addresses, and objective variants.
   - Added non-blocking `MissionTrigger` cues to:
     - [goauld_infiltration.tres](../../client/resources/missions/goauld_infiltration.tres): `optional_discovery_stage1_armoury` (`room_entered` `&"armoury"`) and `stage1_ring_codes_cue` (`objective_completed` `&"download_records"`).
     - [goauld_mothership_boarding.tres](../../client/resources/missions/goauld_mothership_boarding.tres): `optional_discovery_stage2_ramp` (`room_entered` `&"ramp"`) and `stage2_manifest_discovery_cue` (`objective_completed` `&"download_manifest"`).
     - [goauld_mothership_objective.tres](../../client/resources/missions/goauld_mothership_objective.tres): `stage3_helm_decision_cue` (`objective_completed` `&"override_bridge_helm"`).

2. **Pacing Telemetry, Optional Carryover Payoffs & Save/Resume State (`CampaignManager`, `ModularMission`, `MissionSession`):**
   - Extended [CampaignManager.gd](../../client/scripts/campaign/CampaignManager.gd) with `discovered_facts`, `stage_retries`, `compact_recap_confirmed`, `record_optional_discovery()`, `has_discovered_fact()`, `confirm_compact_recap()`, `get_active_optional_payoffs()`, `build_episode_debrief()`, Stage 2 Armoury ledger carryover payoff (`+1 smoke`, `+1 medkit` up to class caps in `apply_carryover()`), v2 JSON persistence + RPC sync, and clean state resets in `start_campaign()`, `reset_campaign()`, and `deactivate_without_deleting_save()`.
   - Wired episode phase timestamps (`_prep_start_msec`, `_deploy_msec`, `_first_contact_msec`, `_discovery_msec`, `_extraction_start_msec`, `_finish_msec`), `get_pacing_metrics()`, live and end-of-stage trigger-backed discovery capture (`on_mission_trigger_fired()`, `_sync_fired_optional_triggers()`), and synchronized `request_confirm_compact_recap()` RPCs in [MissionSession.gd](../../client/scripts/world/MissionSession.gd) and [ModularMission.gd](../../client/scripts/mission/ModularMission.gd).
   - Attached `episode_debrief` to `finish()` finale payloads while leaving existing `debrief["subtitle"]` formatting unchanged for backwards compatibility.

3. **Compact Returning-Operative Recap & Finale Episode Debrief UI (`SGCBriefingTerminal`, `HUD`):**
   - Updated [SGCBriefingTerminal.gd](../../client/scripts/props/SGCBriefingTerminal.gd) and wall summary boards to surface `OPTIONAL PAYOFF:`, `RECAP: CONFIRMED`, discovery questions, decision cues, and campaign victory threat/retry/intel counts.
   - Updated [HUD.gd](../../client/scripts/ui/HUD.gd) to add the non-blocking Stage 2/3 returning-operative compact recap header (`CONFIRM COMPACT RECAP`), `[TAB]` orders recap enrichment (discovery question, decision cue, prior discovery, active payoff, carried state), `CAMPAIGN EPISODE DEBRIEF` modal view when completed, and wrapped `VictoryModal` `stat_status` finale readout showing threat resolution, 3-stage discoveries, optional intel payoffs, loss/retry accounting, and per-stage pacing telemetry.

## Automated & GPU Verification Evidence

| Check | Command / Script | Result |
|---|---|---|
| Credits & Python tests | `python3 tools/sync_asset_credits.py --check && python3 -m unittest discover -s tools/tests -v` | 42 assets current; 69/69 OK (incl. port uniqueness & test inventory) |
| Mission runtime validation | `tools/level_authoring.py mission validate` on `goauld_infiltration`, `goauld_mothership_boarding`, `goauld_mothership_objective` | `ok: true` across all 6 checks (`definition`, `navigation`, `operation`, `return_contract`, `spawn_safety`, `vista_clearance`) |
| Sprint 60 single-player & cold resume | `test_sprint60_hatak_campaign_pacing.gd` (Process A -> `OS.execute` `--sprint60-resume-child` Process B across Stages 1–3 + failure retry + finale) | PASS (exit 0, 0 `ERROR:`/`SCRIPT ERROR:`/`ObjectDB` leaks) |
| Sprint 60 multiplayer (port `19997`) | `test_sprint60_hatak_campaign_multiplayer.gd` (2-player ENet Host + Guest across Stages 1–3 incl. Guest Armoury & Ramp discoveries, Host recap confirm sync, Stage 3 1 operative KIA loss) | PASS (host & client exit 0, 0 `ERROR:`/`SCRIPT ERROR:`/`ObjectDB` leaks) |
| GPU visual captures (Forward+ RTX 3060) | `sprint60_visual_review.gd` -> 4 PNGs in `build/sprint60/captures/` (`01`..`04`) | Inspected all 4 PNGs via `read_file`; fixed Stage 2 cargo capture framing & widened `VictoryModal` (`HUD.gd`) with `N/A` discovery fallback + `autowrap`, re-captured & re-inspected clean |
| Campaign & mission regression suites (13 additional suites) | `test_campaign_definition`, `test_campaign_persistence`, `test_campaign_progression`, `test_campaign_multiplayer`, `test_campaign_variation_and_tiers`, `test_campaign_variation_multiplayer`, `test_mothership_boarding`, `test_mothership_objective`, `test_ev2_triggers_and_acoustics`, `test_mission_countdown`, `test_sprint52_campaign_hatak_and_village`, `test_sprint58_sgc_catalogue`, `test_sprint59_qualification` | All 15/15 Godot headless suites exited 0 with 0 `ERROR:`/`SCRIPT ERROR:`/`ObjectDB` leaks |

## Open Human Acceptance

- **D-011 Two-Player Human Acceptance:** **OPEN** (two-process ENet campaign sync across all 3 stages and loss/discovery accounting passed automated checks; live human two-player acceptance remains pending).
- **Episode Pacing & Fresh-Player Campaign Playtests:** **OPEN** (solo & two-player human feel evaluation of Ha'tak 3-stage pacing, optional side-room payoff discovery, and compact recap usability pending).
