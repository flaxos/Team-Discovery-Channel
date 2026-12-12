# Sprint 69: UAT Corner-Pinch Fix, Bespoke Room Props, Portal/Door Readability & Boss HUD LOS Polish

**Date:** 2026-12-09  
**Baseline:** `main` @ `4d2e439` (`Operation Goa'uld Dominion` Sprints 61–68 complete)  
**Status:** Technical deliverables implemented and verified (`71/71` Python tools tests, `--profile fast` `10/10`, `--profile mp-smoke` `7/7`, `27/27` targeted Godot regression/benchmark suites including `p95 <= 10.65 ms` across Acts I–V, RTX 3060 Forward+ GPU captures visually inspected, Linux `x86_64` dedicated export ENet smoke pass). Human owner solo & 2–4 player UAT acceptance (`D-011` / Sprint 68–69 walkthrough) remains open.

---

## 1. Live UAT Defect Remediation (`UPPER SECURITY` & Room Clearances)

Following live UAT screenshots from Act IV Ha'tak `OB-826` (`upper_security` and `glider_bay`), every modular room preset was audited for narrow pinches between furniture/consoles and enclosing walls or docked vehicles:

- **Flush Wall Clearances Across 18 Presets ([`tools/level_authoring/build_room_presets.py`](../../tools/level_authoring/build_room_presets.py), [`client/resources/room_presets/`](../../client/resources/room_presets/)):** Eliminated corner pinch gaps on `console`, `security_console`, crates, cover blocks, armour/resupply stations, weapon racks, barracks/detention cots, medical gear, viewport frame, and ring pedestal (`±3.3 / -3.4`, `±3.1`, etc. flush to walls) and widened `cargo_hangar.tres` `cargo_right` (`18.8, 0, 20`) to clear Death Glider wings by `1.55 m`. Regenerated and verified [`build/level-catalogue.json`](../../build/level-catalogue.json).
- **Close Prop Cover Approach ([`client/scripts/entities/JaffaAI.gd`](../../client/scripts/entities/JaffaAI.gd)):** Tightened `cover_arrival_radius = 0.35` when a `cover_prop` is valid (`1.2` fallback) so Jaffa step cleanly behind wall-flushed props without stopping `1.2 m` shy (`test_jaffa_prop_cover` PASS).
- **Automated Regression Suite ([`client/tests/test_room_corner_clearances.gd`](../../client/tests/test_room_corner_clearances.gd)):** Asserts clean wall/wing clearances across all 20 presets, compatible modules, `upper_security` corners, and the `glider_bay` lane.

---

## 2. Elimination of All 26 Remaining Raw `RoomPlaceholder` Boxes

All `26` placeholder-only (`scene == null and placeholder_size != Vector3.ZERO`) slots across the 12 incomplete room presets now resolve to authored, textured `LevelPlaceholderProp` scenes inheriting [`RoomPlaceholder.tscn`](../../client/scenes/level/RoomPlaceholder.tscn) with `Visuals/Mesh` hidden, `D-010` collision/navigation parity intact, and every visual child AABB bounded strictly inside `bounds.grow(0.002)`:

- Generated & bounds-verified `12` bespoke `.tscn` prop scenes via [`tools/level_authoring/build_prop_scenes.py`](../../tools/level_authoring/build_prop_scenes.py):
  - `GoauldSecurityConsole.tscn` (`1.0 × 1.0 × 0.8`) -> wired to `security_control`, `security_checkpoint`, `detention`, `armoury`, `cargo`, `jaffa_barracks`, `sarcophagus`
  - `MothershipCargoPallet.tscn` (`2.0 × 2.0 × 2.0`) -> `cargo_hangar` (`cargo_left`, `cargo_right`)
  - `GoauldBarricadeCrate.tscn` (`1.4 × 1.0 × 1.4`) -> `security_checkpoint` (`cover_left`, `cover_right`)
  - `GoauldThroneDais.tscn` (`3.0 × 0.15 × 3.0`) & `GoauldSystemLordThrone.tscn` (`1.0 × 1.8 × 1.0`) -> `ceremonial` (`Room17ThroneHall` in Ha'tak `flagship_throne` & Pyramid `throne_room`)
  - `GoauldSarcophagus.tscn` (`1.6 × 0.9 × 2.6`) -> `sarcophagus`
  - `EngineeringTurbineBay.tscn` (`2.0 × 1.5 × 3.0`) -> `engineering`
  - `GoauldWeaponRack.tscn` (`1.0 × 1.8 × 0.5`) -> `armoury`, `jaffa_barracks`
  - `JaffaBarracksCot.tscn` (`1.3 × 0.5 × 1.8`) -> `detention`, `jaffa_barracks`
  - `MedicalExamTable.tscn` (`1.2 × 0.9 × 2.2`) & `LabDiagnosticConsole.tscn` (`1.0 × 1.4 × 1.0`) -> `laboratory_medical`
  - `RingControlPedestal.tscn` (`0.5 × 1.0 × 0.5`) -> `ring_transport`
- Reused existing authored scenes `OffworldGeneratorConsole.tscn` (`engineering` console) and `OffworldCommandStation.tscn` (`laboratory_medical` console), reducing unauthored placeholder slots across `LevelPresetCatalogue` to **0**.

---

## 3. Sealed Bulkhead Portal, Architectural Door Leaves & Lighting Clarity

- **Dielectric Goa'uld Sealed Portals ([`tools/theme_kit.py`](../../tools/theme_kit.py), [`client/resources/level_themes/goauld/portal.tres`](../../client/resources/level_themes/goauld/portal.tres)):** Switched `MATERIAL_SPECS["portal"]` to `"metallic": False` (`metallic = 0.0`, `albedo_color = Color(0.62, 0.54, 0.46, 1)`) per `D-015` so sealed doorway closures show carved horizontal bronze block relief indoors instead of crushing to `#030403` black under enclosed `ReflectionProbe` capture while preserving `PALETTE["portal"]` luminance checks (`test_theme_kit.py`).
- **Theme-Aware Double-Leaf `ModularDoor` ([`client/scripts/level/ModularDoor.gd`](../../client/scripts/level/ModularDoor.gd), [`client/scripts/level/LevelAssembler.gd`](../../client/scripts/level/LevelAssembler.gd), [`client/scripts/level/LevelAssembly.gd`](../../client/scripts/level/LevelAssembly.gd)):** Replaced flat single-color door slabs with double-leaf architectural bulkhead panels (Goa'uld carved basalt/bronze leaf & frame bands, or brushed steel/hazard styling for Tau'ri/Neutral doors) and dynamic `StatusStrip` emissives reflecting `locked` vs unlocked state, keeping `Panel` `BoxMesh` dimensions, collision (`BoxShape3D`), and `D-010` navigation parity untouched.
- **Hero-Room Fill Lighting & Indoor Probe Anchor ([`client/scripts/mission/ModularMission.gd`](../../client/scripts/mission/ModularMission.gd)):** Anchored `MissionReflectionProbe` inside an actual chamber center with a warm `ReflectionProbe.AMBIENT_COLOR` floor (`Color(0.22, 0.19, 0.16)`, `0.45`) outdoors-excluded, raised fixture range up to `26.0 m` with scaled mount heights for oversized hero rooms (`Room17`–`Room19`), and added two non-shadow soft fill fixtures on spans `>= 20.0 m`.

---

## 4. Line-of-Sight Gated Boss HUD Bar & MP Stability Fix

- **Boss HUD Wall Occlusion Fix ([`client/scripts/ui/HUD.gd`](../../client/scripts/ui/HUD.gd)):** `_update_boss_bar()` now gates its `<= 22.0 m` `close_enough` trigger behind `_has_line_of_sight_to_boss()`, casting a collision layer-1 ray at eye height (`+1.5 m`) so System Lord bars (`First Prime Herak`) remain hidden behind closed walls/doors during unrelated objectives until spotted unobstructed, alerted, in combat, using Kara Kesh, or damaged.
- **Test Harness Emergence Sync Fix ([`client/tests/test_sprint60_hatak_campaign_multiplayer.gd`](../../client/tests/test_sprint60_hatak_campaign_multiplayer.gd)):** `_deploy_all_standing_to_site()` now waits for server-side `is_emerging_from_wormhole` (`0.42 s`) completion across peers before marking offworld deployment so client room-discovery checks do not race against the arrival lerp.

---

## 5. Verification Evidence

- **Unit, Authoring & Export Smoke (Python + Godot):**
  - `python3 tools/theme_kit.py --check` & `python3 tools/level_authoring.py catalogue --verify build/level-catalogue.json` -> PASS (`ok: true`)
  - `python3 -m unittest discover -s tools/tests` -> `71` tests OK (`test_theme_kit`, `test_level_authoring`, `test_level_catalogue`, `test_linux_export_smoke`, etc.)
  - Linux `x86_64` export (`build/sprint68-export/stargate-sg-extraction.x86_64` refreshed) + `test_linux_export_smoke.py` -> PASS
- **Headless Godot Runners (`tools/run_godot_tests.py --fixed-fps 60`):**
  - `--profile fast` (`10/10` PASS) and `--profile mp-smoke` (`7/7` PASS)
  - New [`test_sprint69_visual_and_hud_polish.gd`](../../client/tests/test_sprint69_visual_and_hud_polish.gd) + `26` targeted suites (`test_room_corner_clearances`, `test_modular_presets`, `test_goauld_theme`, `test_modular_doors`, `test_uat_fixes_and_dev_console`, `test_jaffa_prop_cover`, `test_sgc_map_contract`, `test_goauld_dominion_maps`, `test_sprint61_hero_modules`, `test_sprint66_acts_1_to_3`, `test_sprint67_dominion_campaign*`, `test_sprint68_iris_audio_hud`, `test_sprint68_dominion_benchmark`, `test_offworld_resupply*`, `test_modular_security`, `test_modular_squad_orders_multiplayer`, `test_modular_navigation_ta3`, `test_mothership_boarding`, `test_mothership_objective`, `test_alpha_site_outpost`, `test_ta2_squad_tactics`, `test_sprint60_hatak_campaign_pacing`, `test_sprint60_hatak_campaign_multiplayer`) -> PASS (`27/27`, plus 2x back-to-back PASS on `test_sprint60_hatak_campaign_multiplayer`)
  - `test_sprint68_dominion_benchmark` measured (`4P + 24 Jaffa + 2 Gliders`): Act I `p95=10.48 ms`, Act II `p95=10.21 ms`, Act III `p95=10.65 ms`, Act IV `p95=9.19 ms`, Act V `p95=9.95 ms` (`<= 16.6 ms`, `0` orphans)
- **Forward+ Vulkan RTX 3060 Visual Captures ([`client/tests/support/sprint69_visual_capture.gd`](../../client/tests/support/sprint69_visual_capture.gd)):**
  - Inspected `build/sprint69/captures/01_upper_security_fixed.png`, `02_room17_throne_hall_herak.png`, `03_room19_glider_bay_pallets.png`, and `04_sarcophagus_and_barricade.png` (`1280×720`, `err=0`): confirmed sculpted `GoauldSecurityConsole`, bronze double-leaf `ModularDoor`, readable dark bronze `Closures` portals, hidden-behind-walls vs LOS-visible `First Prime Herak` Boss HUD bar, illuminated `Room19` Death Glider wing lanes, and glowing `GoauldSarcophagus`.

## 6. Open Human Acceptance Gates

- [ ] **Owner solo + 2–4 player live UAT walkthrough (`D-011` / Sprint 68–69 polish verification):** Verify corner-pinch resolution in `UPPER SECURITY` / `GLIDER BAY`, visual readability of portals/doors/bespoke props, and Boss HUD LOS behavior during live campaign play (`operation_goauld_dominion` Acts I–V + `D-033` gate).
