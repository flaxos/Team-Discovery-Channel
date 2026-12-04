# Sprint 57 Review — Build the First Mission Authoring Workflow

- **Branch:** `feat/sprint57-mission-authoring` (stacked on `feat/sprint56-sgc-expedition` @ `dc913d6`, PR `#143`)
- **Date:** 2026-12-05
- **Scope:** Authoring pipeline & SGC runtime integration (`docs/plans/sgc-operation-sprints.md`, Sprint 57)

## Delivered Architecture

1. **Authoritative Operation & Return Contract (`client/scripts/mission/MissionDefinition.gd`)**
   - Extended `MissionDefinition` with `@export_group("SGC Operation")` (`operation_id`, `draft_only`, `target_code`, `short_brief`, `brief_what_happened`, `brief_must_bring_back`, `brief_unknowns`, `brief_precautions`, `brief_how_to_return`, `kit_suggestions`) and `@export_group("Return & Debrief Contract")` (`return_mode`, `require_host_orders`, `require_gdo_idc`, `return_gate_room`, `return_dhd_attachment`, `require_survivor_home`, `debrief_evidence`, `next_assignment_victory`, `next_assignment_alerted`, `next_assignment_failure`, `campaign_next_stage_id`).
   - Added `has_operation_brief()`, `build_orders_preview()`, `has_stargate_in_room()`, and structured `validate_issues()` (with `validate()` delegating directly to it) to diagnose broken return contracts (`missing_return_gate_anchor`, `return_extract_room_mismatch`, `survivor_return_contract_broken`, `unknown_return_mode`) with actionable remedies.
   - Authored canonical Sprint 57 fixtures directly in [`client/resources/missions/goauld_infiltration.tres`](../../client/resources/missions/goauld_infiltration.tres) (`op_outpost_recon`, `P3X-421`, `stargate_dhd`) and [`client/resources/missions/alpha_site_rescue.tres`](../../client/resources/missions/alpha_site_rescue.tres) (`op_alpha_site_rescue`, `P4X-650`, `direct_extract`, `require_survivor_home = true`).

2. **Shared CLI & Editor Transaction Layer (`MissionAuthoring.gd`, `author_level.gd`, `tools/level_authoring.py`)**
   - Extended `MissionAuthoring` (`client/scripts/mission/MissionAuthoring.gd`) with `set_operation`, `set_return_rule`, `update_objective`, and `allow_invalid_draft`, plus extended `inspect_mission` (`operation`, `orders_preview`, `validation`) and `validate_runtime` (`operation` & `return_contract` diagnostics).
   - Updated `client/scripts/level/author_level.gd` (`CACHE_MODE_IGNORE_DEEP`, `orders_preview`, `validation_errors` on WIP invalid drafts).
   - Added `tools/level_authoring.py mission run` (`--mission`, `--seed`, `--output-timeline`, `--gui`, `--timeout`) backed by `client/scripts/mission/run_mission_draft.gd`.

3. **Godot Editor Plugin Integration (`client/addons/modular_editor/`)**
   - Added [`mission_model.gd`](../../client/addons/modular_editor/mission_model.gd) and [`mission_panel.gd`](../../client/addons/modular_editor/mission_panel.gd) integrated via a `TabContainer` (`Level Layout` / `Mission Operation`) in [`plugin.gd`](../../client/addons/modular_editor/plugin.gd).
   - Provides a 3-column authoring UI (`OPERATION & SGC ORDERS BRIEF`, `RETURN & DEBRIEF CONTRACT` + `OBJECTIVE EDITOR`, and `VALIDATION DIAGNOSTICS (SHARED)` + `SGC ORDERS PREVIEW`) with Undo/Redo support and one-click `Run Draft from SGC`.

4. **Deterministic SGC Draft Execution & Lobby Isolation**
   - Added [`client/scenes/mission/DraftModularMission.tscn`](../../client/scenes/mission/DraftModularMission.tscn) (`mission_id = "mission_draft"`), `SGCNetworkManager.MISSION_DRAFT_OPERATION = "mission_draft"` (`hidden = true` so the public Lobby stays isolated), `set_draft_mission()` (refusing invalid drafts with structured warnings), `--listen --auto-start` / `--mission-draft` boot in `MainGameCoordinator.gd`, dynamic `[DRAFT]` titles/orders/kit suggestions in `SGCBriefingTerminal.gd` & `HUD.gd`, `MissionSession.complete_direct_extract_return()` / `timeline` recording (`record_timeline_event()`), and Gate Room vs direct extract routing in `ModularMission.gd` & `GateRoom.gd`.

## Evidence & Verification

### Deterministic CLI & Timeline Outputs

- Inspected `build/sprint57/cli_rescue_timeline.json` (seed `57`, `operation_id = "op_cli_smoke_rescue"`, `return_mode = "direct_extract"`, `require_survivor_home = true`): recorded ordered timeline events `orders_authorized` -> `deploy_transit` -> `objective_progress` (1/2, 2/2) -> `objectives_completed` -> `return_authorized` (`mode = "direct_extract"`, `survivor_recovered = true`) -> `return_transit` -> `debrief_ready` (`survivor_status = "RECOVERED TO SGC"`) -> `debrief_concluded` -> `mission_finished` (`victory = true`, `stealth = "UNDETECTED"`).
- Inspected `build/sprint57/cli_expedition_timeline.json` (seed `57`, `operation_id = "op_outpost_recon"`, `target_code = "P3X-421"`, `return_mode = "stargate_dhd"`, `require_gdo_idc = true`, `objectives = 3 / 3`): completed full Level 27 -> offworld -> DHD + GDO IDC -> Level 27 debrief cycle (`rating = "S"`).

### GPU Visual Captures Reviewed

- `build/sprint57/captures/02_draft_hud_orders_modal.png`: Verified `[DRAFT] ALPHA SITE — OPERATIVE RESCUE (P4X-650)` SGC Level 27 Briefing Orders modal displays authored 5-part briefing text and kit suggestions cleanly without title duplication.
- `build/sprint57/captures/03_editor_mission_panel.png`: Verified 3-column `Mission Operation` tab renders without horizontal clipping on `VALIDATION DIAGNOSTICS (SHARED)` (`[ROOM:cmd_command] missing_return_gate_anchor`, `[OBJECTIVE:extract] return_extract_room_mismatch`) and `SGC ORDERS PREVIEW`.

### Final Verification Run (Headless & Python, After Final Edit)

- `python3 tools/sync_asset_credits.py --check`: **PASS** (`42 assets, full licence texts included; current`).
- `python3 -m unittest discover -s tools/tests -v`: **PASS** (`69` tests in `29.334s`, including `test_level_authoring_cli`, `test_world_scoping`, and `test_zero_duplicate_network_ports_across_test_suites`).
- Godot headless tests (`--headless --fixed-fps 60`, `flock /tmp/tdc-godot-network-tests.lock`, isolated `XDG_*` under `build/test-results/sprint57-final-xdg`):
  - `test_sprint57_mission_authoring.gd`: **PASS** (canonical fixtures, Human/CLI round-trip, broken return-rule diagnosis/repair, Lobby isolation, invalid draft rejection, deterministic SGC draft playthroughs).
  - `test_modular_editor_controls.gd`: **PASS**
  - `test_alpha_site_rescue.gd`: **PASS**
  - `test_alpha_site_rescue_multiplayer.gd`: **PASS** (`slot=9 late=true`, `slot=1 late=false`, `slot=0 late=false`)
  - `test_gate_return_multiplayer.gd`: **PASS** (`two peers gate return, debrief and retry multiplayer`)
  - `test_sprint56_sgc_expedition.gd`: **PASS**

### Open Items & Human Acceptance

- **Two-player human acceptance (`D-011`)**: Explicitly **OPEN**; automated runs verify mechanics, networking, and layout clarity, not human feel or co-op acceptance.
- **PR `#143` CI note**: `gh pr checks 143` recorded 4 passing checks (`Failure-reporting contract`, `Godot single-1/2`, `Godot single-2/2`, `Alignment API security and frontend build`) and 1 failing check (`Godot mp-smoke` where `test_gate_return_multiplayer.gd:151` timed out after 2400 frames waiting for the second peer to spawn on CI, despite passing locally in `task-15426`).
