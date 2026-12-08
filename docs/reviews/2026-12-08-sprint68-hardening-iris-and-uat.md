# Sprint 68: Dedicated Server, 4-Player Co-op Hardening, Articulated Trinium Iris & UAT

**Date:** 8 December 2026  
**Branch:** `feat/sprint68-hardening-iris-and-uat` (off `main` `a0c876a`)  
**Status:** Technical deliverables implemented and verified (`p95 <= 9.87 ms` across all 5 acts, articulated `1.65 s` Trinium Iris, audio/HUD/telegraph polish, `DeathGliderAI` late-join replica gating, Linux dedicated release export ENet smoke pass, Forward+ RTX 3060 visual captures). Human owner solo & 2–4 player co-op sign-off gates (`D-011` / Sprint 68 interactive UAT) remain open for live human playthrough validation.

---

## 1. Server AI & Air-Support Performance Root-Cause Fixes (`4P + 24 Jaffa + 2 Gliders`)

Initial profiling of [`test_sprint68_dominion_benchmark.gd`](../../client/tests/test_sprint68_dominion_benchmark.gd) (`150` physics ticks per act with `4` operatives, `24` active `JaffaAI`, and `2` flying `DeathGliderAI`) uncovered three hot-path bugs across Acts II–V:

1. **Uncached negative lookups in [`MissionWorld.gd`](../../client/scripts/world/MissionWorld.gd):** `MissionWorld.find(self, "Allies")` only cached hits, causing every mission without an `"Allies"` subtree (`GoauldInfiltrationMission` Acts II–V) to run full recursive `world.find_child("Allies", true, false)` traversals across ~`13,954` scene nodes every AI physics tick. Adding a direct child check + child-count-keyed `500 ms` negative miss cache (`FIND_MISS_CACHE_META`) reduced `_find_nearest_target()` cost from `629.8 ms` to `34.1 ms` per 60 frames (~`19x` faster).
2. **`bool(null)` error storm in [`JaffaPerception.gd`](../../client/scripts/entities/JaffaPerception.gd):** Iterating `Enemies` checked `bool(body.get(&"body_discovered_flag"))`, which threw `Invalid call. Nonexistent 'bool' constructor` when encountering `DeathGliderAI` nodes. Guarded `aerial_hostiles` and used explicit `== true` comparison (`is_contacted` & `body_discovered_flag`).
3. **No-op physics transform writes in [`JaffaAI.gd`](../../client/scripts/entities/JaffaAI.gd):** Cached `_applied_crouch_state` and `_staff_pose_state` so `_set_crouching()` / `_reset_staff_position()` skip redundant per-frame `CollisionShape3D` and staff rig writes.

### Measured Benchmark Results (Headless Server, `--fixed-fps 60`, `150` frames/act, `0` Orphans)

| Act | Scenario | Pre-Fix `p95` | Post-Fix `avg` | Post-Fix `p50` | Post-Fix `p95` | Target (`<= 16.6 ms`) |
|---|---|---:|---:|---:|---:|---|
| Act I | `goauld_dominion_village_raid` (`P3X-208`) | `9.06 ms` | `7.63 ms` | `7.37 ms` | **`9.52 ms`** | **PASS** |
| Act II | `goauld_dominion_outpost` (`P3X-403`) | `29.09 ms` | `7.13 ms` | `6.62 ms` | **`9.49 ms`** | **PASS** |
| Act III | `goauld_dominion_pyramid` (`P5C-353`) | `31.53 ms` | `7.00 ms` | `6.23 ms` | **`9.87 ms`** | **PASS** |
| Act IV | `goauld_dominion_hatak` (`OB-826`) | `20.47 ms` | `6.27 ms` | `5.65 ms` | **`8.94 ms`** | **PASS** |
| Act V | `goauld_dominion_escape` (`OB-826 Escape`) | `21.71 ms` | `6.12 ms` | `5.51 ms` | **`8.74 ms`** | **PASS** |

---

## 2. Articulated 1.65 s Trinium Iris, Audio Polish, HUD Stack & Visual Telegraphs

1. **Articulated 20-Blade Trinium Iris (`1.65 s` transit):**
   - [`StargateRing.gd`](../../client/scripts/props/StargateRing.gd): Added `IRIS_TRANSIT_DURATION_S = 1.65`, normalized `iris_closure` interpolation, `is_iris_blocking()`, `is_iris_in_transit()`, `iris_transit_finished(closed: bool)`, aperture barrier retention while retracting (`iris_closure > 0.08`), Kawoosh suppression when blocking, front `GateLight` smooth occlusion (`lerpf(2.5, 0.35, iris_closure)`), `RearGateLight` shadow casting (`EventHorizon` non-shadowing while Iris blades/disc cast double-sided shadows), and synchronized `sfx_iris_close.wav` / `sfx_iris_open.wav` routing on `&"SFX"`.
   - [`SGCGateTrim.gd`](../../client/scripts/props/SGCGateTrim.gd) & [`SGCIrisFace.gdshader`](../../client/shaders/SGCIrisFace.gdshader): Constructed a procedural 20-blade beveled Trinium shutter assembly (`IrisBlades`) synchronized to `gate.iris_closure` with shader aperture cutout (`closure_amount`, `render_mode cull_disabled`) while preserving `SGCGateTrim/IrisFace` (`MeshInstance3D`) compatibility and Foothold repair closure.
   - [`MissionSession.gd`](../../client/scripts/world/MissionSession.gd): `travel_player()` cleanly awaits active open retraction when an offworld GDO IDC just triggered Iris opening before transit completes.
2. **Audio Synthesis, Mix & Bus Routing ([`author_audio.py`](../../tools/author_audio.py) + [`PlasmaBolt.gd`](../../client/scripts/weapons/PlasmaBolt.gd) + [`DeathGliderAI.gd`](../../client/scripts/npc/DeathGliderAI.gd)):**
   - Generated `sfx_iris_close.wav` (`1.650 s`), `sfx_iris_open.wav` (`1.650 s`), `sfx_glider_plasma.wav` (`0.480 s`), and an enhanced seamless 6.0 s atmospheric Goa'uld synth drone (`amb_goauld_drone.wav`).
   - Updated [`PlasmaBolt.gd`](../../client/scripts/weapons/PlasmaBolt.gd) to route audio to `&"SFX"`, attach shot audio to `MissionWorld.fx_parent(self)` so early impacts never cut tails short, skip duplicate audio when fired by `PlayerController3D`, and support distinct glider wing-cannon SFX (`sfx_glider_plasma.wav`, `-3.0 dB`, `120 m` range).
   - Fixed [`WaveManager.gd`](../../client/scripts/world/WaveManager.gd) invalid `&"Klaxons / Ambience"` bus lookup and routed prop/turret `AudioStreamPlayer3D` emitters (`IrisServoHousing`, `DeployableTurret`, `DHDDialer`, `SGCIrisConsole`, `GateRoom`, `ArmoryArmorStation`, `ArmoryResupplyStation`, `LabDataPatchDrive`, `SGCElevator`, `C4Satchel`) onto `&"SFX"`.
3. **HUD Top-Stack Layout & Mute-Friendly Visual Telegraphs ([`HUD.gd`](../../client/scripts/ui/HUD.gd), [`DeathGliderAI.gd`](../../client/scripts/npc/DeathGliderAI.gd)):**
   - Added `_layout_top_panels()` waterfall positioning in `HUD.gd` so `TopBanner`, `SquadToastPanel`, `BossStatusPanel`, and `RadioCommsPanel` cascade dynamically with `8 px` vertical separation and zero intersection at `1280x720`.
   - Added a pulsing ground impact warning ring (`GroundTelegraphRing`) on `DeathGliderAI.gd` paired with `TelegraphLaser` and HUD warning banner (`_notify_hud_status` updated so HUD banners display consistently even when `AudioServer` is muted).

---

## 3. Linux Dedicated Release Export & Forward+ Captures

- Added [`client/export_presets.cfg`](../../client/export_presets.cfg) (`Linux` `x86_64` release preset targeting `build/sprint68-export/stargate-sg-extraction.x86_64` using Godot `4.4.1.stable` export templates) and exported `stargate-sg-extraction.x86_64` (`67 MB`) + `stargate-sg-extraction.pck` (`107 MB`).
- Added automated dedicated ENet smoke test [`tools/tests/test_linux_export_smoke.py`](../../tools/tests/test_linux_export_smoke.py) + [`client/tests/support/linux_export_smoke_client.gd`](../../client/tests/support/linux_export_smoke_client.gd) (`port 19971`): boots exported dedicated binary (`--dedicated --mission campaign_dominion --auto-start`), connects live ENet client, verifies `operation_goauld_dominion` Stage 1 replication and GateRoom operative spawn, and verifies clean shutdown (`OK`).
- Captured & visually inspected Forward+ screenshots on `NVIDIA GeForce RTX 3060` (`client/tests/support/sprint68_visual_capture.gd` -> `build/sprint68/captures/`):
  - `01_articulated_iris_mid_transit.png`: 20 curved Trinium blades + active blue horizon visible through shrinking center aperture and illuminating the ramp floor.
  - `02_articulated_iris_sealed_occlusion.png`: Completely interlocked spiral Trinium shutter occluding front horizon & darkening front ramp spill while chevron housing remains clean outside the ring.
  - `03_hatak_room19_hud_no_overlap.png`: `Room19GliderBay` + simultaneous `TopBanner`, `SquadToastPanel`, `BossStatusPanel`, and `RadioCommsPanel` stacked cleanly without collision at `1280x720`.
  - `04_death_glider_mute_telegraphs.png`: `DeathGliderAI` dive with aerial `TelegraphLaser`, pulsing `GroundTelegraphRing` on cobblestone plaza, and HUD strafe warning toast.

---

## 4. Open Human UAT Sign-off Checklist (`D-011` / Sprint 68 Interactive Gates)

Per project rules, human subjective & interactive co-op acceptance gates are tracked separately and **not** marked complete automatically:

- [ ] **Gate 1 — Hero Set Identity (`Room17ThroneHall`, `Room18ReactorShaft`, `Room19GliderBay`):** Human owner confirms live traversal, sightlines, lighting mood, and props feel unmistakably like an episode set across Acts II–V.
- [ ] **Gate 2 — Death Glider Counterplay & Telegraph Readability:** Human co-op testers verify audio/visual warnings (`TelegraphLaser`, `GroundTelegraphRing`, dive shriek, HUD notice, smoking retreat / wing-cannon balance) give fair reaction windows under fire (including audio-muted play).
- [ ] **Gate 3 — Solo+Airmen vs 2–4 Player Co-op Pacing (`D-011`):** Dated human listen/dedicated run across `operation_goauld_dominion` Stages `1/5 -> 5/5`, verifying difficulty curve, iris timing in firefight rescues, and career save/resume feel.
