# Sprint 58 Review — Move the Public Catalogue into the SGC

- **Branch:** `feat/sprint58-sgc-catalogue` (stacked on `feat/sprint57-mission-authoring` @ `b649731`, PR `#144`)
- **Date:** 2026-12-05
- **Scope:** Curated SGC hub catalogue migration (`docs/plans/sgc-operation-sprints.md`, Sprint 58)

## Delivered Architecture

1. **Canonical SGC Operation & Return Contracts Across Public Operations**
   - Authored full `@export_group("SGC Operation")` and `@export_group("Return & Debrief Contract")` fields on:
     - [`offworld_village.tres`](../../client/resources/missions/offworld_village.tres) (`op_village_recon`, `P6G-312`, `stargate_dhd`, exterior `DHD` + GDO IDC)
     - [`goauld_timed_extraction.tres`](../../client/resources/missions/goauld_timed_extraction.tres) (`op_outpost_timed_extraction`, `P3X-421`, 3-minute countdown after command records)
     - [`goauld_alarm_escape.tres`](../../client/resources/missions/goauld_alarm_escape.tres) (`op_outpost_alarm_escape`, `P3X-421`, untimed if silent / 3-minute countdown if alarm sounds)
     - [`goauld_mothership_boarding.tres`](../../client/resources/missions/goauld_mothership_boarding.tres) (`op_hatak_cargo_breach`, Stage 2 Ha'tak Cargo Bay)
     - [`goauld_mothership_objective.tres`](../../client/resources/missions/goauld_mothership_objective.tres) (`op_hatak_bridge_strike`, Stage 3 Ha'tak Upper Decks)
   - Verified all 5 via `python3 tools/level_authoring.py mission validate` (`ok: true`, zero warnings).

2. **Curated 5-Operation Public Lobby (`NetworkManager.gd`, `Lobby.gd`, `MissionDifficulty.gd`)**
   - Public Lobby now lists the 5 cohesive SGC operations (7 when `Show UAT / Dev` is toggled; `"Greybox"` labels removed):
     1. `sgc_defense` — `SGC Emergency — Foothold Defense & Evacuation`
     2. `travel_infiltration` — `Operation Outpost Recon — P3X-421` (hosts in-world withdrawal variants on Level 27)
     3. `campaign_operation` — `Campaign: Operation Ha'tak Strike (3-Stage Dossier)`
     4. `travel_offworld_village` — `Operation Village Recon — P6G-312`
     5. `travel_alpha_site_rescue` — `Operation Alpha Site Rescue — P4X-650`
   - Legacy standalone direct-launch IDs (`goauld_infiltration`, `goauld_timed_extraction`, `goauld_alarm_escape`, `offworld_village`, `alpha_site_rescue`) remain intact behind `"hidden": true` for CLI/regression launch parity.

3. **Shared SGC Hub Flow, In-World Withdrawal Variants & Physical Survivor Return (`MissionSession.gd`, `ModularMission.gd`, `MissionObjectives.gd`, `MissionEvents.gd`, `MissionSurvivor.gd`, `GateRoom.gd`)**
   - Migrated Village Recon, Alpha Site Rescue, Ha'tak stages, and Outpost Recon onto the shared SGC hub path (`EXPEDITION_MISSION_IDS`), starting Campaign squads on Level 27 `BriefingSpawns` alongside shared Level 27 modal + wall boards (`SGCBriefingTerminal.gd`).
   - Added Commander-controlled in-world withdrawal variant selection (`Standard Withdrawal`, `Timed Extraction`, `Alarm Escape`) on Level 27 (`MissionSession.request_set_withdrawal_variant`, HUD `ExpeditionVariantSelect`), revoking prior authorization and releasing stale dialing inputs cleanly on change while rebinding `MissionInteractable` objectives (`MissionObjectives.rebind_definition`) and resetting `MissionEvents` (`reset_for_orders`). Offworld countdown timers stop immediately upon physical return to SGC (`_enter_debrief_ready_phase`).
   - Enforced physical survivor recovery on Alpha Site Rescue (`MissionSession.requires_survivor_home()`, `is_survivor_safely_home()`, `HomeSurvivorSpawner` on `GateRoom`, `MissionSurvivor.mark_extracted_at_sgc()`): Lt. Vance transfers physically to `GateRoom/Allies/RescuedSurvivor1` upon valid extraction, whereas returning to SGC with Lt. Vance stranded fails with `"RESCUE INCOMPLETE — SURVIVOR LEFT OFFWORLD"`.

4. **SGC Emergency Defense Briefing & Alpha Site Evacuation Debrief (`GateRoom.gd`, `SGCBriefingTerminal.gd`, `HUD.gd`)**
   - Added `get_defense_emergency_brief()`, staging banner, Level 27 terminal emergency display, HUD emergency modal (`open_defense_emergency_briefing`), `[TAB]` emergency recap, and replicated outbound evacuation debrief (`_build_defense_debrief`, `sync_defense_debrief`) naming `P4X-650 (ALPHA SITE)`, standing evacuated vs lost callsigns, incursion/upgrade outcomes, and follow-up recovery orders.

5. **CI Flake Hardening**
   - Updated `client/tests/test_gate_return_multiplayer.gd` peer-arrival loop from fixed `2400` frames to a 30s wall-clock deadline.

## GPU Visual Verification (`build/sprint58/captures/`)

All 4 Forward+ captures reviewed with zero horizontal text clipping or overlapping controls:
- `01_fresh_sgc_lobby_5_ops.png`: Verified curated 5-entry public Lobby dropdown (`SGC Emergency`, `Operation Outpost Recon — P3X-421`, `Campaign: Operation Ha'tak Strike (3-Stage Dossier)`, `Operation Village Recon — P6G-312`, `Operation Alpha Site Rescue — P4X-650`).
- `02_outpost_level27_variant_modal.png`: Verified Level 27 Briefing Modal with `WITHDRAWAL VARIANT` selector (`Timed Extraction (3-Min Clock After Records)`) and 5-part brief.
- `03_alpha_site_recovered_vance_sgc.png`: Verified Lt. Vance (`SAFE AT EXTRACTION`) physically present on the SGC Gate Room ramp beside O'Neill under `SGC EXPEDITION — RETURNED TO EARTH`.
- `04_sgc_defense_evac_debrief.png`: Verified `EVACUATION TO ALPHA SITE SUCCESSFUL` debrief modal with wrapped outcome lines (`P4X-650 (ALPHA SITE)` destination, `INCURSIONS REPELLED: 3 / 3 | LAB ROM: UPGRADED`, `EVACUATED TO P4X-650: 1 (O'Neill)`).

## Final Verification Run (After Final Code Edits)

- `python3 tools/sync_asset_credits.py --check`: **PASS** (`42 assets, full licence texts included; current`).
- `python3 -m unittest discover -s tools/tests -v`: **PASS** (`69` tests in `tools/tests`, including `test_world_scoping` and `test_zero_duplicate_network_ports_across_test_suites`).
- Godot headless (`--headless --fixed-fps 60`, `flock /tmp/tdc-godot-network-tests.lock`, isolated `XDG_*` under `build/test-results/sprint58-xdg`, gated on exit 0 + zero `ERROR:` / `SCRIPT ERROR:` / `ObjectDB instances leaked`) — **23 / 23 PASS**:
  - `test_sprint58_sgc_catalogue.gd` (`125 checks`)
  - `test_sprint58_sgc_catalogue_multiplayer.gd` (`32 checks`, port `19995`)
  - `test_sprint57_mission_authoring.gd`
  - `test_sprint56_sgc_expedition.gd`
  - `test_sprint56_sgc_expedition_multiplayer.gd`
  - `test_sprint48_gate_iris_and_lobby.gd`
  - `test_mission_selection_uat.gd`
  - `test_gate_travel.gd`
  - `test_gate_return_multiplayer.gd`
  - `test_goauld_infiltration_mission.gd`
  - `test_alarm_escape.gd`
  - `test_mission_countdown.gd`
  - `test_world_coexistence.gd`
  - `test_modular_extraction_mission.gd`
  - `test_ow2_village_outpost.gd`
  - `test_ow2_village_outpost_multiplayer.gd`
  - `test_alpha_site_rescue.gd`
  - `test_alpha_site_rescue_multiplayer.gd`
  - `test_campaign_progression.gd`
  - `test_campaign_multiplayer.gd`
  - `test_campaign_variation_multiplayer.gd`
  - `test_sgc_result_multiplayer.gd`
  - `test_sprint4_revive_settings_smoke.gd`

## Open Human Acceptance

- **Two-player human acceptance (`D-011`)**: Remains explicitly **OPEN** pending live two-player playtest.
