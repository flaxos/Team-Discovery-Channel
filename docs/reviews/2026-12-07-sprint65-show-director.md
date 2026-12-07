# Sprint 65: Show-Like Mission Director & Destructible Objectives

**Date:** 7 December 2026
**Branch:** `feat/sprint65-show-director` (off `main` `5d241ee`)
**Status:** Implemented; verified across solo, ENet multiplayer/late-join, backward-compatible resource validation, `--profile mp-smoke`, and Python tool suites.

---

## Summary of Changes

1. **Destructible Objectives (`MissionObjective` + `MissionDestructibleTarget` + `MissionObjectives`):**
   - [`MissionObjective.gd`](../../client/scripts/mission/MissionObjective.gd): expanded `kind` enum with `"destructible"` alongside additive `max_hull: float = 250.0` and `allow_c4_instant: bool = true`.
   - [`MissionDestructibleTarget.gd`](../../client/scripts/mission/MissionDestructibleTarget.gd): server-authoritative structural `StaticBody3D` (hit Layer `4`, `HealthComponent` with `is_structural = true`) supporting bullets, plasma, Zat energy shots, and C4 breach (`allow_c4_instant`), replicated across ENet with late-join snapshot sync.
   - [`HealthComponent.gd`](../../client/scripts/entities/HealthComponent.gd): added `@export var is_structural: bool = false` so structural targets convert Zat hits cleanly into `35.0` HP energy damage rather than biological stun/2-shot vaporize.
   - [`MissionObjectives.gd`](../../client/scripts/mission/MissionObjectives.gd): spawns/manages `MissionDestructibleTarget` instances, updates active HUD waypoint beacon styling for destructibles, and completes objective progression via `complete_destructible()`.

2. **Show-Like Director Triggers, Radio Comms & Boss Phases (`MissionTrigger`, `MissionRadioBeat`, `MissionEvents`, `HUD`):**
   - [`MissionRadioBeat.gd`](../../client/scripts/mission/MissionRadioBeat.gd): additive `Resource` (`id`, `speaker`, `text`, `duration_seconds`, `priority`).
   - [`MissionTrigger.gd`](../../client/scripts/mission/MissionTrigger.gd): added conditions `"stealth_preserved"` and `"hull_threshold"` (`threshold_ratio`, `target_actor_name`), and actions `"play_radio_beat"`, `"spawn_boss_phase"` (`boss_reinforce_count`), and `"toggle_hazard_lock"` (`security_id`, optional cyclic `duration_seconds`), plus convenience `speaker` and `radio_beat` exports.
   - [`GoauldPersonalShield.gd`](../../client/scripts/entities/GoauldPersonalShield.gd): added `restore_full_shield()` to cleanly recharge overloaded/depleted shields and publish `"restore"` syncs.
   - [`MissionEvents.gd`](../../client/scripts/mission/MissionEvents.gd) & [`ModularMission.gd`](../../client/scripts/mission/ModularMission.gd): implemented server-side condition polling for `"hull_threshold"` (destructibles and boss HP ratios) and `"stealth_preserved"` (alarm calm at objective/room boundaries), sequential live-only radio beat broadcasting (`sync_fired` skips replay on late-join snapshots), Phase 2 boss shield restore + walkable navmesh escort spawning, and cyclic `ModularDoor` hazard locks cleanly stopped on `stop()` / `reset_for_orders()`.
   - [`HUD.gd`](../../client/scripts/ui/HUD.gd): added non-blocking, sequentially queued `RadioCommsPanel` (`show_radio_beat()`, `D-011` compliant with `MOUSE_FILTER_IGNORE` and never altering pause or mouse capture).

3. **Schema & Authoring Parity:**
   - [`MissionDefinition.gd`](../../client/scripts/mission/MissionDefinition.gd) & [`MissionAuthoring.gd`](../../client/scripts/mission/MissionAuthoring.gd): extended validation, `OBJECTIVE_KINDS`, `TRIGGER_CONDITIONS`, `TRIGGER_ACTIONS`, `OP_FIELDS`, JSON inspect/apply/encode/decode codecs (including `MissionRadioBeat`), and mission copying without breaking any existing `.tres` campaign/qualification missions.

---

## Verification Evidence

- **`test_sprint65_show_director`:** `PASS` — verified backward-compatible validation across existing `.tres` missions, `MissionAuthoring.inspect_mission()` / `apply_mission()` round-trips (`max_hull`, `allow_c4_instant`, `MissionRadioBeat`, all new trigger conditions/actions), gunfire/Zat/C4 destructible progression, non-blocking `D-011` queued HUD comms beats, `stealth_preserved` quiet vs post-alarm suppression divergence, `hull_threshold` `spawn_boss_phase` shield restore + 2 walkable Shock Guard escorts, `toggle_hazard_lock` cyclic door toggling, and `OBJECT_ORPHAN_NODE_COUNT == 0.0`.
- **`test_sprint65_show_director_multiplayer`:** `PASS` — verified two-process ENet destructible HP/destruction replication, live HUD radio beat broadcast, hazard door lock sync, and late-joiner snapshot restoration without replaying expired live radio beats.
- **Regression & Tool Suites:**
  - `test_mission_events`, `test_sprint57_mission_authoring`, `test_sprint58_sgc_catalogue`, `test_goauld_dominion_maps`: `PASS`
  - `--profile mp-smoke` (6 multiplayer suites including `test_ow2_village_outpost_multiplayer`, `test_campaign_multiplayer`, `test_campaign_variation_multiplayer`): `PASS`
  - `python3 -m unittest discover -s tools/tests`: **70 / 70 tests OK**
