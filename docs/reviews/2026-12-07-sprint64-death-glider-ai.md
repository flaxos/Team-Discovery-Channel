# Sprint 64: Flying `DeathGliderAI` & Offworld Village Air Raids

**Date:** 7 December 2026
**Branch:** `feat/sprint64-death-glider-ai` (off `main` `f56d632`)
**Status:** Implemented; all automated singleplayer, ENet multiplayer, late-join, OW-2 village regression, and server tick performance checks passed.

---

## Summary of Changes

1. **AA Range & Mounted `.50 Cal` Elevation Extensions:**
   - [`PlayerController3D.gd`](../../client/scripts/entities/PlayerController3D.gd): extended third-person aim ray from `80 m` to `140 m` so mounted operatives can acquire high-altitude flying targets cleanly.
   - [`DeployableTurret.gd`](../../client/scripts/weapons/DeployableTurret.gd): added `@export var manual_range_m: float = 140.0` (used when manned; automated sentry mode remains `28 m`) and clamped manual head pitch (`-20°` to `+55°`) while keeping `_place_occupant()` horizontally anchored on the terrain.
   - [`WeaponM249.gd`](../../client/scripts/weapons/WeaponM249.gd): increased `max_range_m` from `60 m` to `95 m` so heavy LMG gunners can punish breakoff passes.

2. **`DeathGliderAI` & `GliderTransponder` Replication Architecture:**
   - [`DeathGliderAI.gd`](../../client/scripts/npc/DeathGliderAI.gd) + [`DeathGlider.tscn`](../../client/scenes/npc/DeathGlider.tscn): server-authoritative `Path3D` flight controller reusing `DeathGliderProp.get_or_load_cached_assets()` (`GliderHull_LOD1` primary mesh + sockets `CanopyCore`, `MuzzleLeft`, `MuzzleRight`, `ThrusterLeft`, `ThrusterRight`, `FallbackVisual` fallback).
   - Cycles cleanly through `ORBIT_RECON` -> `TELEGRAPH_DIVE` (`1.8 s` shriek SFX + sweeping ground laser beam) -> `STRAFE_RUN` (alternating underwing `PlasmaBolt` fire pushing squads into cover) -> `CLIMB_BREAKOFF` (`4.0 s` exposed thruster vulnerability window at `1.35×` damage multiplier) -> `SMOKING_RETREAT` (`<= 50%` hull, aborts dive & ignites engine smoke while remaining damageable) -> `CRASHING` / `DESTROYED` (outer hillside crash + fireball + `GliderTransponder` drop) or `FORCED_WITHDRAWAL` (perimeter beacon drop upon retreat timeout).
   - Throttled ENet sync capped at `14.7 Hz` (`SYNC_INTERVAL_S = 0.068 s`, `<= 15 Hz`) plus `SpawnVisibility` (`MultiplayerSynchronizer`) `configure_mission_sync()` gating and late-join snapshot RPCs.
   - [`GliderTransponder.gd`](../../client/scripts/props/GliderTransponder.gd) + [`GliderTransponder.tscn`](../../client/scenes/props/GliderTransponder.tscn): server-validated interactable pickup synced across ENet via `PickupSpawner`, `SpawnVisibility`, and late-join snapshot RPCs.

3. **Mission, World & Scene Integration:**
   - [`MissionDefinition.gd`](../../client/scripts/mission/MissionDefinition.gd): additive `air_raid_gliders: int = 0` and `air_raid_on_alarm: bool = false`.
   - [`ModularMission.gd`](../../client/scripts/mission/ModularMission.gd) & [`GateRoom.gd`](../../client/scripts/world/GateRoom.gd): added `AirSupport`/`AirSpawner`, `Pickups`/`PickupSpawner`, `spawn_air_raid()`, HUD tactical air-raid warnings, transponder objective notification, and `stand_down()` combat cleanup on mission end.
   - [`OffworldVillageMission.tscn`](../../client/scenes/mission/OffworldVillageMission.tscn): added `Exterior/AirRaidLoop` (`Path3D`), `Exterior/GliderCrashSite`, manual eastern sandbag `.50 cal` emplacement (`Exterior/Cover/AASandbagsEast` + `Exterior/AATurretEast` with `is_automated_sentry = false`), `$AirSupport`/`$AirSpawner`, and `$Pickups`/`$PickupSpawner`.

---

## Verification Evidence

- **`test_sprint64_death_glider_ai`:** `PASS` — verified `OffworldVillageMission` air-raid loop/AA turret/cover loading, `ORBIT_RECON` -> `TELEGRAPH_DIVE` -> `STRAFE_RUN` (plasma bolts) -> `CLIMB_BREAKOFF`, upward `.50 cal` turret aiming & long-range damage, `50%` `SMOKING_RETREAT`, `0%` hillside crash + `GliderTransponder` recovery, `FORCED_WITHDRAWAL`, `OBJECT_ORPHAN_NODE_COUNT == 0.0` across all teardowns, and **server tick benchmark with `24` Jaffa + `2` flying `DeathGliderAI`s: `avg = 9.18 ms`, `p95 = 11.98 ms`** (`<= 16.6 ms` budget).
- **`test_sprint64_death_glider_ai_multiplayer`:** `PASS` — verified two-process ENet listen + client replication (`<= 15 Hz`), smooth interpolation, authoritative server damage & `SMOKING_RETREAT` -> `CRASHING` -> `DESTROYED`, client `GliderTransponder` recovery, late-joiner state snapshot, and `0` orphan/RPC/child log errors.
- **Regression & Static Tool Suites:**
  - `test_ow2_village_outpost` (`PASS`)
  - `test_ow2_village_outpost_multiplayer` (`PASS`)
  - `test_sprint63_death_glider_prop` (`PASS`)
  - `python3 -m unittest discover -s tools/tests`: **70 / 70 tests OK** (including `test_world_scoping.py`).
