# Sprint 37 — Village Readiness Depends on a Successful Bake

**Date:** 1 December 2026  
**Scope:** [Sprint 37 brief](../plans/operation-quality-sprints.md#37--make-village-readiness-depend-on-a-successful-bake) (OW-2 readiness gating, failed-bake UI feedback, single recovery admission, standalone and two-world listen/dedicated coverage).

## Root Causes Closed

1. **Pre-existing and completion-signal bake failures bypassed readiness (`LevelAssembly`, `OutdoorBoundary`, `GateRoom`, `ModularMission`):**
   - Clients checking world readiness waited only on `not ready_for_navigation` and only reported `report_world_baked()` afterward without checking `last_errors` or whether the finished bake actually left `ready_for_navigation == true`. Missing layouts, pre-existing errors, or errors delivered asynchronously when `navigation_ready` fired could fall through to snapshot requests and ready admission.
   - **Fix:**
     - Added explicit `bake_finished` completion state to [`LevelAssembly`](../../client/scripts/level/LevelAssembly.gd) and [`OutdoorBoundary`](../../client/scripts/level/OutdoorBoundary.gd) alongside `_exit_tree()` teardown cleanup.
     - Updated [`ModularMission._await_navigation_and_start()`](../../client/scripts/mission/ModularMission.gd) and [`ModularMission._is_tearing_down()`](../../client/scripts/mission/ModularMission.gd) to await `bake_finished`, record `level.last_errors` / `outdoor.last_errors`, guard bottom-up `_exit_tree()` teardown before querying `NavigationServer3D`, and avoid initializing objectives/patrols on invalid navigation.
     - Updated [`GateRoom._await_worlds_baked_and_report()`](../../client/scripts/world/GateRoom.gd) (and server-side late-join await in `_on_peer_connected_during_mission()`) so any world (`Level` or `Exterior`) finishing with `not ready_for_navigation` or non-empty `last_errors` aborts before `request_snapshot()` / `report_world_baked()`.

2. **Host ready-set exclusion & explicit failed-bake retry UX (`NetworkManager`, `GateRoom`, `HUD`):**
   - **Fix:** Added `mission_peer_bake_failed`, `_bake_failed_peers`, and `@rpc report_world_bake_failed(world_label, reason)` on [`NetworkManager`](../../client/scripts/net/NetworkManager.gd). Server/host removes failing peers from `_world_baked_peers` and `mission_ready_peers`, rejects stale `report_world_baked()` calls from `_bake_failed_peers`, and permits `request_dedicated_restart()` from a peer tracked in `_bake_failed_peers` so a dedicated client whose initial bake failed can trigger retry cleanly.
   - Added `world_bake_failed` on [`GateRoom`](../../client/scripts/world/GateRoom.gd) and [`HUD.show_world_bake_failure()`](../../client/scripts/ui/HUD.gd), routing failed-world telemetry (`OFFWORLD VILLAGE — GOA'ULD OUTPOST`, failing component `Exterior` / `Level`, error detail, and retry prompt) to `session.presented.hud` in both standalone and two-world SGC-to-village sessions.

## Verification

Targeted OW-2 and gate-travel suites passed (`flock /tmp/tdc-godot-network-tests.lock python3 tools/run_godot_tests.py --skip-import test_ow0_outdoor_boundary test_ow2_village_outpost test_ow2_village_outpost_multiplayer test_ow2_village_outpost_dedicated test_gate_travel_multiplayer`):

- `test_ow0_outdoor_boundary` — PASS
- `test_ow2_village_outpost` — PASS
- `test_ow2_village_outpost_multiplayer` — PASS (including Phase 4 standalone Case A pre-existing + Case B completion-signal bake failures, client failure modal, host ready-set exclusion, clean single-admission valid retry, and late-join parity; and Phase 5 two-world SGC-to-village Case B failure, valid retry, usable Stargate transit, plaza objective sync, and late join)
- `test_ow2_village_outpost_dedicated` — PASS (including dedicated standalone Case A + Case B client-driven retry via `HUD._on_restart_pressed()`, single admission, full traversal & retry; plus dedicated two-world `travel_offworld_village` Case A failure, retry, Stargate delivery, objective sync, and late-join verification)
- `test_gate_travel_multiplayer` — PASS
