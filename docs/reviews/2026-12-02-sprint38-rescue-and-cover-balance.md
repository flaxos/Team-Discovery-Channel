# Sprint 38 — Rescue Priority and Measured Cover Balance

**Date:** 2 December 2026  
**Scope:** [Sprint 38 brief](../plans/operation-quality-sprints.md#38--make-rescue-priority-and-cover-pay-off-in-play) (Airman nearest-reachable rescue triage, matched Easy encounter cover/spread measurements, server-authoritative cover mitigation, and weapon spread tuning).

## Root Causes Closed

1. **Airman rescue triage picked scene-tree order regardless of distance or locked doors (`LevelNavigator`, `SGCAirmanAI`):**
   - `SGCAirmanAI._find_nearest_downed_player()` returned the first downed child in `Players`, ignoring walking distance and locked routes.
   - **Fix:** Added pure static [`LevelNavigator.reachable_path_length()`](../../client/scripts/level/LevelNavigator.gd) reusing the shared locked-door/walking-graph detour helpers (returning `INF` when a casualty sits behind a locked route). Updated [`SGCAirmanAI._casualty_reach_distance()`](../../client/scripts/entities/SGCAirmanAI.gd), `_find_best_downed_player_from()`, `_physics_process()` partner distance comparison, and `_process_revive()` in-transit re-evaluation to select the nearest reachable casualty with deterministic `peer_id`/name tie-breaking while preserving the reviver vs `COVER_FIRE` partner split.

2. **Open-ground crouch dominated cover and spread (`LevelRoomComposer`, `LevelAssembly`, `PlayerController3D`, `HealthComponent`, `HUD`):**
   - `HealthComponent.take_damage()` granted `0.35×` damage mitigation to any crouching `PlayerController3D` or `SGCAirmanAI` regardless of cover, while modular compound low-cover props lacked `"cover"` group membership and remote clients' `is_in_cover` wasn't evaluated server-side. Simultaneously, crouched ADS gave `0.01×` spread (an 8 mm 10 m group on a P90), identical to a mounted `.50 cal` turret.
   - **Fix:**
     - Added shared [`LevelRoomComposer.is_low_cover_attachment()`](../../client/scripts/level/LevelRoomComposer.gd) and [`LevelRoomComposer.tag_runtime_cover()`](../../client/scripts/level/LevelRoomComposer.gd) (invoked from both `populate()` and runtime `LevelAssembly.validate_and_bake()`) to add qualifying low-cover attachments and their `StaticBody3D` colliders to group `"cover"`.
     - Added [`PlayerController3D.is_protected_by_cover()`](../../client/scripts/entities/PlayerController3D.gd) (requiring `is_crouching` and evaluating `_check_near_cover()` server-side for remote peers when needed, with ancestor `"cover"` checks on raycast colliders) and updated [`HealthComponent.take_damage()`](../../client/scripts/entities/HealthComponent.gd) so ordinary incoming damage is `1.0×` in open ground (standing or crouching) and `0.35×` only on mounted `.50 cal` turrets or crouched behind real cover. All bypass damage types (`zat_kill`, `zat_vaporize`, `kawoosh_vortex`, `stealth_takedown`, `melee_slow`, `melee_slow_flank`) remain untouched.
     - Introduced `PlayerController3D.SPREAD_MULT_CROUCH_ADS = 0.20` across firing, `server_request_fire()`, and [`HUD.get_stance_multiplier()`](../../client/scripts/ui/HUD.gd), reserving `0.01×` strictly for deployed/mounted `.50 cal` turrets.

## Measured Easy Encounter Comparison (`seed = 38001`)

Fixed conditions: `goauld_infiltration` (`checkpoint` / open `approach2`), `DIFFICULTY_EASY`, `CLASS_ONEILL_RECON` (`100` HP), weapon `p90`, range `10.0 m`, Easy Jaffa plasma bolt (`45.0` raw damage), `30` incoming hits / `60` P90 shots per posture (plus `10` physical chest-height `PlasmaBolt` shots at a `DeployableShield`).

| Posture | Baseline Damage/Hit | Tuned Damage/Hit | Shots to Down (`100` HP) | Baseline Spread Mult / 10 m Group | Tuned Spread Mult / 10 m Group | Notes |
|---|---:|---:|---:|---|---|---|
| Open Stand (Hipfire) | `45.00` | `45.00` | `3` -> `3` | `1.00×` / `0.795 m` (`1.385°` mean) | `1.00×` / `0.795 m` (`1.385°` mean) | Unchanged baseline |
| Open Stand (ADS) | `45.00` | `45.00` | `3` -> `3` | `0.35×` / `0.273 m` (`0.465°` mean) | `0.35×` / `0.273 m` (`0.465°` mean) | Unchanged ADS cluster |
| Open Crouch (Hipfire) | **`15.75`** | **`45.00`** | `7` -> **`3`** | `0.40×` / `0.318 m` (`0.486°` mean) | `0.40×` / `0.318 m` (`0.486°` mean) | Removes invisible open-ground armor |
| Open Crouch (ADS) | **`15.75`** | **`45.00`** | `7` -> **`3`** | **`0.01×` / `0.008 m` (`0.009°` mean)** | **`0.20×` / `0.160 m` (`0.300°` mean)** | Tighter than standing ADS (`0.273 m`), no longer laser-flat |
| Cover Crouch (`DeployableShield`) | `15.75` (`near=true`) | `15.75` (`near=true`) | `7` -> `7` | — | — | Physically intercepts `10/10` chest-height plasma bolts (`0/10` hit) |
| Cover Crouch (Modular `checkpoint` Barricade) | `15.75` (**`in_cover=false`, un-tagged**) | **`15.75` (`in_cover=true`, tagged)** | `7` -> `7` | — | — | Compound barricades now register in `"cover"` server-authoritatively |
| Mounted `.50 cal` Turret | `15.75` | `15.75` | `7` -> `7` | `turret_spread_deg=0.25`, `hud=0.01×` | `turret_spread_deg=0.25`, `hud=0.01×` | Preserved intact |

**Rationale:** Before tuning, crouching anywhere in open terrain yielded identical hit mitigation (`15.75` damage, `7` shots to down) AND tighter dispersion (`0.008 m` at 10 m) than standing behind cover or using a mounted gun. Setting open crouch mitigation to `1.0×` (`3` shots to down, matching exposed standing) while preserving `0.35×` (`7` shots) plus physical projectile blocking (`10/10` bolts intercepted) strictly behind cover/shields makes taking cover, deploying `DeployableShield`, and coordinating partner flanking/suppression meaningfully valuable without making Easy encounters unfair.

## Verification

Targeted squads, cover, weapon-bloom, and tactics suites all passed (`flock /tmp/tdc-godot-network-tests.lock python3 tools/run_godot_tests.py --skip-import test_ta2_squad_tactics test_ta2_squad_tactics_multiplayer test_ta2_squad_tactics_dedicated test_co2_roles_and_cover test_co2_roles_and_cover_multiplayer test_sprint2_tactics_smoke test_sprint17_weapon_bloom_hud test_airman_tactical_anchors`):

- `test_ta2_squad_tactics` — PASS (nearest casualty chosen across reversed child/downing order, reviver/`COVER_FIRE` split, and locked `checkpoint<->barracks` casualty skipped for further reachable casualty)
- `test_ta2_squad_tactics_multiplayer` — PASS (listen ENet triage + replicated `COVER_FIRE` + retry)
- `test_ta2_squad_tactics_dedicated` — PASS (dedicated ENet triage + replicated `COVER_FIRE` + retry)
- `test_co2_roles_and_cover` — PASS (open stand/crouch `1.0×`, modular `checkpoint` barricade `"cover"` tag & `0.35×`, `melee_slow` bypass `1.0×`, `SPREAD_MULT_CROUCH_ADS == 0.20`)
- `test_co2_roles_and_cover_multiplayer` — PASS
- `test_sprint2_tactics_smoke` — PASS
- `test_sprint17_weapon_bloom_hud` — PASS
- `test_airman_tactical_anchors` — PASS
