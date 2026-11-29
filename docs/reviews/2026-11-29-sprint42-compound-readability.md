# Sprint 42 Review — Compound Route Readability & Ascent Cues

- **Date:** 29 November 2026
- **Sprint:** 42 (`Make the compound readable from both approaches`)
- **Base revision:** `b8714c5` (`main` after Sprint 41)
- **Technical status:** Verified (targeted suites + fast PR CI; zero layout/topology mutation)
- **Human two-player playtest status:** Pending (uncoached route-choice and ascent timing require a live two-human run; addresses the 58-room lower-deck circling observation from `docs/reviews/2026-11-14-owner-solo-uat.md`)

## Weakest Cues Identified & Fixed

1. **Hidden objective beacon on `interact` objectives (`MissionObjectives.gd`):**
   - Previously `beacon.visible = objective != null and objective.kind != "interact"`, leaving both `sabotage_generator` and upper-deck `download_records` with zero spatial beacon — directly explaining why the solo UAT player circled the lower deck for 58 room entries after clearing reinforcements.
   - `MissionObjectives._show()` now displays the existing through-wall `ObjectiveBeacon` (1.35 m gold ring + `no_depth_test` prompt label) for `interact` objectives as well as `reach` and `extract`.
2. **Missing approach & ascent guidance (`goauld_infiltration.tres`):**
   - Objective 1 now exposes both authored approaches (`GUARDED CHECKPOINT OR QUIET SERVICE ROUTE`).
   - The `generator_releases_command` trigger notice and Objective 2 now explicitly direct operatives to ascend the ramp via Inner Junction (`ASCEND RAMP VIA INNER JUNCTION`).
3. **Cryptic HUD sector names & unlabelled junctions (`ModularMission.gd`):**
   - Added readable `SECTOR_DISPLAY_NAMES` mappings so raw room IDs (`APPROACH`, `SVC_ADAPTER`, `INNER`, `MAINT`, `UP_HALL`, `CMD_COMMAND`) read as navigable landmarks on the HUD.
   - Added pure-visual, non-colliding `WayfindingSignage` (`Label3D` placards positioned from `level.layout.connections` socket transforms, childed to `ModularMission` so `LevelAssembly` geometry/collision/navmesh stay 100% untouched):
     - Gate arrival exits: `CHECKPOINT ROUTE (GUARDED)` vs `SERVICE ROUTE (QUIET)`
     - Stores junction: `MAINTENANCE -> GENERATOR` vs `LOWER RINGS (SIDE CHAMBER)`
     - Generator exits: `INNER JUNCTION -> UPPER DECK RAMP` vs `MAINTENANCE -> SERVICE EXIT`
     - Inner junction ramp: `▲ RAMP TO UPPER COMMAND (SECURITY LOCKED)`, dynamically flipping to bright green `(SECURITY RELEASED)` when `generator_releases_command` fires.

## Verification

- `test_goauld_infiltration_mission`: verified quiet route, guarded checkpoint, junction wayfinding signs, live ramp lock->released update on sabotage, interact objective beacons, readable sector names, extraction, retry, and failure.
- `test_goauld_infiltration_loud`: verified loud route, cover, hearing, alarm, reinforcements, and extraction.
- `test_mission_events`: verified authored command security door lock/release, TA-3 locked-door rerouting, notice sync, one-shot safety, and retry reset.
