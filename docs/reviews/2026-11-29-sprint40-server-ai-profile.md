# Sprint 40 Review — Server AI Cost Profile (Waves & Reinforcements)

- **Date:** 29 November 2026
- **Sprint:** 40 (`Measure server AI cost during waves and reinforcements`)
- **Baseline revision:** `1a84061` (`main` after Sprint 39)
- **Machine:** Linux `6.8.0-151-generic` x86_64 · Intel Core i7-7700K @ 4.20 GHz (8 threads)
- **Host mode:** Headless Godot 4.4.1 (`--headless --fixed-fps 60`, authoritative server physics step)
- **Sampling method:** Physics-tick bracket probes (`process_physics_priority = -1000` / `+1000`) measuring wall-clock µs per server physics tick across **3 independent trials × 300 ticks = 900 samples** per scenario, plus opt-in static profiling counters in `JaffaAI` and `LevelNavigator` (disabled by default in gameplay).

## Candidate 1 — `JaffaAI._nearest_of()` Range Pre-Filter

**Observation:** Assault-profile Jaffa ran `_has_line_of_sight()` (including smoke-cloud scans and 2+ physics raycasts per candidate) on every living player and ally before discarding candidates outside `combat_range * 1.5` (~33 m) or further than an already-found visible target.

**Change (`client/scripts/entities/JaffaAI.gd`):** Reject candidates with `d >= closest_los_dist and (closest_los_target != null or d >= min_any_dist)` before smoke/physics LOS work. This is mathematically equivalent to the original loop for visible, wall-occluded, smoke-obscured, downed, and out-of-range targets (preserving assault fallback rules).

### Isolated Before vs After (`GateRoom.tscn`, 12 assaulting Jaffa + 2 Airmen + 4 Players, 900 ticks)

| Scenario | Metric | Baseline (`1a84061`) | After Candidate 1 | Delta |
|---|---|---|---|---|
| **SGC Mixed** (2 near, 2 far) | `_nearest_of` LOS calls | `64,800` | `21,753` | **−66.4%** |
| | Smoke checks | `86,400` | `43,353` | **−49.8%** |
| | Physics rays cast | `172,836` | `86,706` | **−49.8%** |
| | `_nearest_of` mean µs/tick (% of tick) | `2,500.7 µs` (52%) | `848.4 µs` (28%) | **−66.1%** |
| | Server physics mean / p50 / **p95** | `4,783.7` / `4,555` / **`6,340 µs`** | `3,043.8` / `2,915` / **`4,126 µs`** | **−34.9% p95** |
| | Trial p95s (µs) & IQR | `[6902, 6273, 6132]` · IQR `608` | `[4231, 3777, 4143]` · IQR `394` | All 3 trials improved |
| **SGC All Far** (0 near, 4 far) | `_nearest_of` LOS calls | `64,800` | `0` | **−100.0%** |
| | Smoke checks | `64,800` | `0` | **−100.0%** |
| | Physics rays cast | `135,597` | `0` | **−100.0%** |
| | `_nearest_of` mean µs/tick (% of tick) | `2,571.4 µs` (63%) | `48.9 µs` (3%) | **−98.1%** |
| | Server physics mean / p50 / **p95** | `4,087.1` / `3,916` / **`5,736 µs`** | `1,447.3` / `1,364` / **`2,036 µs`** | **−64.5% p95** |
| | Trial p95s (µs) & IQR | `[5339, 5303, 6063]` · IQR `528` | `[2262, 1891, 1735]` · IQR `246` | All 3 trials improved |

**Verdict:** **Retained.** Major, consistent p95 reduction (−35% to −65%) and 50%–100% physics ray elimination with zero behavioral change.

## Candidate 2 — `LevelNavigator._nearby_npcs()` World-Scoped Spatial Lookup

**Observation:** Every moving modular NPC scanned `Enemies` and `Allies` containers every physics frame ($O(N^2)$ checks), accounting for 16% of physics tick time at 8 NPCs, 20% at 12 NPCs, and **29%** (`762.3 µs/tick`) at 24 NPCs.

**Change (`client/scripts/level/LevelNavigator.gd`):** Shared per-physics-frame 2D spatial hash grid (`NEARBY_CELL_SIZE = 4.0 m > 3.2 m` radius), keyed by `(MissionWorld instance_id, non-standard parent instance_id)` so split worlds remain strictly isolated while reducing container traversal from $O(N^2)$ to $O(N)$ per frame.

### Isolated Before vs After (`goauld_infiltration`, Easy, seed `424242`, 1 player, 900 ticks)

| Population | Metric | Baseline (after C1) | After Candidate 2 | Delta |
|---|---|---|---|---|
| **8 NPCs** (base patrol + 2 Airmen) | `_nearby_npcs` calls / candidate checks | `5,400` / `43,200` | `5,400` / `7,200` | **−83.3% checks** |
| | `_nearby_npcs` mean µs/tick (% of tick) | `97.9 µs` (16%) | `76.0 µs` (13%) | **−22.4%** |
| | Server physics mean / **p95** | `610.6` / **`899 µs`** | `606.3` / **`932 µs`** | Within noise at 8 NPCs |
| **12 NPCs** (+ 4 reinforcements) | `_nearby_npcs` calls / candidate checks | `9,000` / `108,000` | `9,000` / `22,680` | **−79.0% checks** |
| | `_nearby_npcs` mean µs/tick (% of tick) | `192.2 µs` (20%) | `132.2 µs` (14%) | **−31.2%** |
| | Server physics mean / **p95** | `965.6` / **`1,414 µs`** | `916.5` / **`1,322 µs`** | **−6.5% p95** |
| **24 NPCs** (heavy surge) | `_nearby_npcs` calls / candidate checks | `19,800` / `475,200` | `19,800` / `159,690` | **−66.4% checks** |
| | `_nearby_npcs` mean µs/tick (% of tick) | `763.6 µs` (29%) | `409.7 µs` (18%) | **−46.3%** |
| | Server physics mean / p50 / **p95** | `2,658.6` / `2,449` / **`3,865 µs`** | `2,283.2` / `2,118` / **`3,214 µs`** | **−16.8% p95** (−19.9% vs `1a84061`) |
| | Trial p95s (µs) & IQR | `[3865, 3800, 3898]` · IQR `606` | `[3200, 3230, 3214]` · IQR `530` | All 3 trials improved |

**Verdict:** **Retained.** Cuts candidate checks by 66%–83% across all populations and trims server physics p95 by **−6.5%** at 12 NPCs and **−16.8%** (−19.9% vs `1a84061`) at 24 NPCs with strict split-world scoping.

## Behavioral Verification

- `test_jaffa_perception` (extended with assault `_nearest_of` equivalence & zero-ray distant-rejection assertions across visible, wall-occluded, smoke-obscured, downed, and out-of-range targets): **PASS**
- `test_modular_navigation_ta3` (doorway passing, locked-door rerouting, co-patrol non-interference, trailing avoidance): **PASS**
- `test_world_coexistence` (split-world isolation between SGC and Offworld site): **PASS**
- `test_jaffa_ai_smoke`: **PASS**
