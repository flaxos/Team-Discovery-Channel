# Goa'uld Dominion Campaign Sprints (Sprints 61–68)

Detailed sprint plan building out monumental Goa'uld interiors, dual-use Death Gliders (hangar sabotage props and flying village air attackers), and show-like multi-objective missions on top of the playable `draft_only` baseline documented in [Goa'uld Dominion campaign design](goauld-dominion-campaign-design.md).

Depends on completion of [SGC operation sprints 54–60](sgc-operation-sprints.md) and honors all repository navigation, multiplayer authority, `D-015` matte PBR, and dedicated-server readiness gates.

---

## Dependency sequence

```text
Sprint 61 (Hero Modules Room17–20)
   └─▶ Sprint 62 (Goa'uld Scale Theme Kit + Room13/17–20 Pieces)
          ├─▶ Sprint 66 (Acts I–III Campaign Map & Mission Upgrade)
          └─▶ Sprint 67 (Acts IV–V Ha'tak Flagship & operation_goauld_dominion)
                 └─▶ Sprint 68 (Dedicated Co-op Profiling, Balance & Human UAT)

Sprint 63 (Dual-Use Death Glider GLB + Hangar Prop)
   ├─▶ Sprint 64 (Flying DeathGliderAI & Village Air Raids) ──▶ Sprint 66
   └─▶ Sprint 67 (Docked Gliders inside Room19GliderBay)

Sprint 65 (Show-Like Mission Director Extensions) ──▶ Sprints 66 & 67
```

---

## Sprint 61: At-Scale Hero Structural Modules (`Room17`–`Room20`) — *Implemented*

* **Goal:** Deliver four monumental modular shells cleanly integrated with `LevelCatalogue`, `LevelLayoutValidator`, `LevelRoomComposer`, and `LevelNavigator` so large rooms read with true SG-1 set scale.
* **Deliverables (Completed):**
  1. Generator & scene modules under `tools/level_authoring/build_hero_modules.py`, `client/scenes/level/modules/`, and `.tres` descriptors under `client/resources/level_modules/`:
     * `room17` (`Room17ThroneHall`, `24 × 32 × 14 m`): colonnade pillars, 2 `"cover"` plinths, mezzanine cornice ledges, 14 sockets.
     * `room18` (`Room18ReactorShaft`, `24 × 24 × 16 m`): central naquadah core column, 4 `"cover"` pylon buttresses, overhead catwalk girders, `reactor_service` anchor, 12 sockets.
     * `room19` (`Room19GliderBay`, `32 × 40 × 14 m`): launch rails, gantry trusses, 2 `"cover"` barricades, `cargo` + `glider_bay_0..2` anchors, 10 sockets.
     * `room20` (`Room20PyramidVestibule`, `24 × 24 × 14 m`): corner obelisks, 2 `"cover"` plinths, `gate` anchor (`Markers/entry` & `destination` at `(8, 0, 15.5)`), 8 sockets.
     * *(Note: Perimeter upper-deck catwalk sockets & `ExteriorVista` hangar shield windows remain targeted for Sprint 62/67 hero-set expansion alongside Scale Theme Kit trim pieces.)*
  2. Registered `HERO_MODULES` in `client/scripts/level/LevelCatalogue.gd`, `e15`–`e18` in `client/resources/level_capabilities/semantics.tres`, editor labels in `client/addons/modular_editor/toolbar.gd`, and preset compatibility in `client/resources/room_presets/` (`ceremonial`, `command`, `generator`, `engineering`, `cargo_hangar`, `stargate_dhd`) + `tools/level_authoring/build_room_presets.py`.
* **Performance & Nav Guardrails:** All sockets aligned on `y = 0` (`8 m` grid), `>= 2.0 m` AI aisles around cover/columns, clean `equipment_clearances`, zero overlap across `0°`/`90°` rotations.
* **Automated Acceptance:** `client/tests/test_sprint61_hero_modules.gd` + updated `test_level_catalogue.gd` (`counts.module == 19`) and `test_modular_integration.gd`.

---

## Sprint 62: Goa'uld Scale Theme Kit & `Room13` Architectural Pieces — *Implemented*

* **Goal:** Eliminate the `goauld -> goauld (palette)` fallback on `room13` (`goauld_dominion_pyramid.tres` and `goauld_dominion_hatak.tres`) and extend `tools/theme_kit.py` to generate full structural piece geometry across `room13` and `room17`–`room20`.
* **Deliverables (Completed):**
  1. Extended `tools/theme_kit.py` `MODULES` across all 19 structural modules (`room01`–`room20`) and fixed narrow split-stub jamb clamping in `wall_piece()` plus slab-bounded beam filtering in `ceiling_piece()`.
  2. Added `hero_detail_piece()` emitting stepped basalt/bronze/gold Goa'uld pieces (`672` total theme variants in `client/resources/level_themes/goauld.tres` and shared `.tscn` pieces in `client/scenes/level/themes/goauld/`) keeping gold friezes strictly at `>= 2.8 m` door-head height across `Room17`–`Room20` colonnades, obelisks, reactor core columns, gantries, launch rails, and low cover plinths.
  3. Reclassified free-standing hero columns (`Pillar*`, `Obelisk*`, `ReactorCoreColumn`) in `tools/level_authoring/build_hero_modules.py` as `detail` slots so perimeter `wall` relief contracts remain 100% uniform.
  4. Coverage audit asserted in `client/tests/test_goauld_theme.gd` (`PIECE_MODULES` covering all 19 modules) and `client/tests/test_goauld_dominion_maps.gd` asserting `0` `"palette"` fallbacks across Outpost, Pyramid, and Ha'tak layouts.
* **Automated Acceptance:** `tools/theme_kit.py --check`, `tools/tests/test_theme_kit.py`, `client/tests/test_goauld_theme.gd`, and `client/tests/test_goauld_dominion_maps.gd` all passing cleanly.

---

## Sprint 63: Dual-Use Death Glider Intake & Docked Hangar Sabotage — *Implemented*

* **Goal:** Acquire/prepare the single canonical `death_glider.glb` asset and ship its stationary/interactive **Hangar Prop** role (`DeathGliderProp.tscn`) for `Room19GliderBay` and bastion staging wings.
* **Deliverables (Completed):**
  1. Widened `sprint_id` regex in [asset-work-order.schema.json](../assets/asset-work-order.schema.json) (`^AS(0[7-9]|[12][0-9]|3[0-5]|6[1-8])$`), recorded community-search rejections under the NC/STL gates (`docs/assets/intake/death_glider/work-order.json`, [Sprint 63 review](../reviews/2026-12-07-sprint63-death-glider.md)), authored deterministic `tools/author_death_glider.py` generating `client/assets/vehicles/death_glider.glb`, verified `0` Khronos validator errors, and updated `credits/ATTRIBUTIONS.md` (`sync_asset_credits.py --check`: `43` entries).
  2. Visual envelope & LOD contract: `8.50 × 2.35 × 5.20 m` crescent airframe, `GliderHull_LOD0` (`2,724` tris `<= 18,000`), `GliderHull_LOD1` (`784` tris `<= 5,500`), single shared 1K lossless PNG material (`D-015` matte `metallic = 0.0` + mipmaps at runtime), and all 6 socket nodes (`CanopyCore`, `MuzzleLeft`, `MuzzleRight`, `ThrusterLeft`, `ThrusterRight`, `C4Mount`).
  3. Interactive `client/scenes/props/DeathGliderProp.tscn` + `DeathGliderProp.gd` fitted into `cargo_hangar.tres` (`Room19GliderBay` & `Room16HangarShell`), exposing under-wing `"cover"` colliders (`WingCoverLeft`, `WingCoverRight`, `HullCollision`), LOD toggle, `FallbackVisual`, and server-authoritative C4 sabotage (`INTACT -> ARMED -> SCUTTLED`) + late-join snapshot replication.
* **Automated Acceptance:** `sync_asset_credits.py --check`, `test_asset_work_order.py`, Khronos `gltf-validator` (0 errors, 0 warnings), and `test_sprint63_death_glider_prop.gd` passing cleanly.

---

## Sprint 64: Flying `DeathGliderAI` & Offworld Village Air Raids

* **Status:** **Implemented (7 December 2026)** — [review](docs/reviews/2026-12-07-sprint64-death-glider-ai.md) (`test_sprint64_death_glider_ai`, `test_sprint64_death_glider_ai_multiplayer`, `test_ow2_village_outpost`, `test_ow2_village_outpost_multiplayer`, `test_sprint63_death_glider_prop`; server perf `avg 9.18 ms`, `p95 11.98 ms` with 24 Jaffa + 2 Gliders; `AirRaidLoop` + manual `AATurretEast` integrated into `OffworldVillageMission`; Act I `goauld_dominion_village_raid.tres` follows Sprint 65 director extensions in Sprint 66).
* **Goal:** Reuse `death_glider.glb` as a menacing server-authoritative flying gunship attacking exterior clearings — starting with `OffworldVillageMission` and Act I of `operation_goauld_dominion`.
* **Dependencies:** Sprint 63 (`death_glider.glb` with `LOD1` & muzzle/thruster markers).
* **Deliverables:**
  1. `client/scripts/npc/DeathGliderAI.gd` + `client/scenes/npc/DeathGlider.tscn`:
     * Server-driven flight controller orbiting along designer-authored aerial `Path3D` loops (`35–85 m` AGL above terrain/building heights).
     * Clear telegraph loop: `ORBIT_RECON` -> `TELEGRAPH_DIVE` (1.8 s siren + ground laser sweep line) -> `STRAFE_RUN` (burst of plasma bolts from `MuzzleLeft`/`MuzzleRight`) -> `CLIMB_BREAKOFF` (4 s engine heat-vent vulnerability).
     * Replicated transforms throttled cleanly over ENet (`<= 15 Hz` interpolation snapshot) with zero client authority leaks.
  2. Counterplay & Village Integration:
     * Positioned sandbag `.50 cal` M2 / heavy AA points in `OffworldVillageMission` & village barn cover so players can pin and repel Gliders cleanly without unavoidable insta-kills.
     * Reaching `50%` hull forces `SMOKING_RETREAT`; `0%` triggers scripted hillside crash + drop of the **Glider Flight Transponder** (bridging narrative coordinates to Act II Outpost).
* **Performance Guardrail:** Dedicated server idle + 2-Glider raid physics step stays `<= 16.6 ms` at 24 ground Jaffa + 2 flying Gliders; zero orphan projectiles after `retry_mission`.
* **Automated Acceptance:** `test_sprint64_death_glider_ai.gd` (single-process & two-process ENet listen/dedicated server strafe, hull damage, retreat/crash transition, late-joiner sync).

---

## Sprint 65: Show-Like Mission Director & Destructible Objectives

* **Status:** **Implemented (7 December 2026)** — [review](docs/reviews/2026-12-07-sprint65-show-director.md) (`test_sprint65_show_director`, `test_sprint65_show_director_multiplayer`, `test_mission_events`, `test_sprint57_mission_authoring`, `test_sprint58_sgc_catalogue`, `test_goauld_dominion_maps`, `--profile mp-smoke` 6/6, `tools/tests` 70/70).
* **Goal:** Extend `MissionObjective`, `MissionTrigger`, and `MissionSession` so large campaign maps play with television-episode pacing, multi-stage hardware destruction, dynamic stealth/loud divergence, and boss phases.
* **Deliverables:**
  1. `MissionObjective` additive fields:
     * `kind = "destructible"` (server-replicated hull health + explosive charge progress for Reactor Cooling Pylons, Hangar Gliders, and Shield Generators).
  2. `MissionTrigger` additive conditions & actions:
     * Conditions: `stealth_preserved` (unlock alternate maintenance shortcuts if undetected), `hull_threshold` (boss/core HP triggers).
     * Actions: `play_radio_beat` (non-blocking synced HUD subtitle/radio banner), `spawn_boss_phase` (temporary shield recharge + guard summon at 50% System Lord HP), `toggle_hazard_lock` (self-destruct bulkhead lockdowns guiding extraction flow).
  3. Update `MissionAuthoring.gd` & `tools/level_authoring.py mission validate` schema checks so every new field remains 100% authorable via JSON recipes.
* **Invariant Check:** Radio beats MUST remain non-blocking UI overlays — never pausing movement or locking mouse capture (`D-011`).
* **Automated Acceptance:** `test_sprint65_show_director.gd` + backward-compatibility pass of `test_sprint57_mission_authoring.gd` and `test_sprint58_sgc_catalogue.gd`.

---

## Sprint 66: Acts I–III Map Upgrades & Campaign Integration

* **Status:** **Implemented (7 December 2026)** — [review](docs/reviews/2026-12-07-sprint66-acts-1-to-3.md) (`test_sprint66_acts_1_to_3`, `test_goauld_dominion_maps`, `test_sprint65_show_director`, `_multiplayer`, `test_sprint64_death_glider_ai`, `_multiplayer`, `test_ow2_village_outpost`, `_multiplayer`, `test_sprint57_mission_authoring`, `test_sprint58_sgc_catalogue`, `test_mission_events`, `test_goauld_theme`, `test_sprint61_hero_modules`, `test_level_catalogue`, `test_mission_selection_uat`, `--profile mp-smoke` 6/6, `tools/tests` 70/70).
* **Goal:** Upgrade Act I (`OffworldVillage` Air Raid), Act II (`goauld_dominion_outpost.tres`), and Act III (`goauld_dominion_pyramid.tres`) with Sprints 61–65 modules, pieces, Death Gliders, and director beats.
* **Deliverables:**
  1. **Act I (`goauld_dominion_village_raid.tres`)**: Author dedicated Act I variant over `OffworldVillageMission` combining civilian rescue, incoming `DeathGliderAI` air-raid passes, and transponder recovery at the crash site.
  2. **Act II (`goauld_dominion_outpost.tres` v2)**: Upgrade `power_generator` -> `room18` (`Room18ReactorShaft`) with destructible cooling pylons (`Sprint 65`) and full `goauld -> goauld (pieces)` geometry.
  3. **Act III (`goauld_dominion_pyramid.tres` v2)**: Upgrade `gate` -> `room20` (`Room20PyramidVestibule`) and `throne_room` -> `room17` (`Room17ThroneHall`) with stepped dais pillars, System Lord boss phases, and radio story beats linking Act II transponder keys to Act IV orbital Ha'tak vectors.
* **Automated Acceptance:** All Act I–III layouts pass `level_authoring.py validate` (`0` palette fallbacks, `vista_clearance: true`, `ready_for_navigation: true`); integration soak tests verify clean stealth and loud playthrough paths.

---

## Sprint 67: Acts IV–V Ha'tak Flagship Finale & `operation_goauld_dominion`

* **Status:** **Implemented (8 December 2026)** — [review](docs/reviews/2026-12-08-sprint67-hatak-finale-campaign.md) (`test_sprint67_dominion_campaign`, `test_sprint67_dominion_campaign_multiplayer`, `test_sprint67_dominion_campaign_dedicated`, `test_goauld_dominion_maps`, `test_campaign_*`, `test_sprint66_acts_1_to_3`, `test_sprint65_*`, `test_sprint64_*`, `test_sprint60_*`, `--profile mp-smoke` 6/6, `catalogue --verify`, and `tools/tests` 70/70 OK; Act IV upgraded with `room19` + 3 `DeathGliderProp`s/`room18`/`room17`; Act V `goauld_dominion_escape.tres` + dynamic bulkheads authored; 5-stage `operation_goauld_dominion.tres` wired; `draft_only = false` cleared across all 5 acts).
* **Goal:** Upgrade `goauld_dominion_hatak.tres` into the two-stage monumental Ha'tak Flagship assault & collapse finale (`Room19GliderBay`, `Room18ReactorShaft`, `Room17ThroneHall`), wire `operation_goauld_dominion.tres` campaign progression, and promote all stages out of `draft_only`.
* **Deliverables:**
  1. **Act IV (`goauld_dominion_hatak.tres` v2)**: Swap `glider_bay` -> `room19` (`Room19GliderBay`) populated with 3 interactive `DeathGliderProp` hulls, upgrade `reactor_core` -> `room18`, upgrade `flagship_throne` -> `room17`, and author Pel'tak blast-door sabotage + hyperdrive destabilization triggers.
  2. **Act V (`goauld_dominion_escape.tres` or Phase-2 Director Switch)**: Running hyperdrive collapse gauntlet back to Embarkation Stargate under dynamic `lock_door` bulkhead hazards, First Prime last-stand wave, and D-017 split-world return scoring.
  3. **`CampaignDefinition` (`client/resources/campaigns/operation_goauld_dominion.tres`)**: Register 5-stage campaign with carried intel continuity (`transponder -> outpost keys -> pyramid codex -> flagship destroy -> debrief honor`), lobby selection, and clear `draft_only: false` graduation across SGC briefing terminals.
* **Automated Acceptance:** Full `CampaignManager` multi-stage progression, persistence, resume/retry, and dedicated-server campaign tests (matching Sprint 36/39/45 rigor).

---

## Sprint 68: Dedicated Server, 4-Player Co-op Hardening & Human UAT Sign-off

* **Goal:** Stress-test every Goa'uld Dominion act under realistic 4-player dedicated-server load, lock frame-time budgets, verify visual quality in Forward+ captures, and conduct owner/co-op UAT sign-off.
* **Status (8 Dec 2026):** **Technical implementation complete & verified ([review](docs/reviews/2026-12-08-sprint68-hardening-iris-and-uat.md)); interactive human UAT gates below remain open.**
  * 5-act 4P + 24 `JaffaAI` + 2 `DeathGliderAI` benchmark passes at `8.74–9.87 ms` p95 after fixing `MissionWorld.find` negative caching, `JaffaPerception` `bool(null)`, `JaffaAI` redundant crouch writes, and `DeathGliderAI` late-join RPC replica gating (`test_sprint68_dominion_benchmark`).
  * Articulated 20-blade `1.65 s` Trinium Iris, synchronized open/close WAVs, mid-transit blocking, rear glow occlusion, enhanced `amb_goauld_drone.wav` + `sfx_glider_plasma.wav`, prop/plasma `&"SFX"` bus routing, dynamic `HUD` waterfall non-overlap, and mute-friendly `GroundTelegraphRing` implemented & verified (`test_sprint68_iris_audio_hud`, `test_gate_lifecycle_and_modes`, Forward+ RTX 3060 captures).
  * Linux `x86_64` release export (`client/export_presets.cfg`) & live dedicated ENet client smoke test verified (`tools/tests/test_linux_export_smoke.py`).
* **Deliverables:**
  1. Server AI & air-support frame-time benchmark (`p95 <= 16.6 ms` with 24 active Jaffa + 2 flying Death Gliders + 4 replicated players).
  2. Visual & audio polish sweep: ambient Goa'uld synthesizer drone, staff/glider plasma mixing, HUD radio legibility, mute-friendly visual telegraph verification, and **Articulated Trinium Iris Deployment Animation (1.5–2.0 s)**: replace the instant `IrisFace.visible` toggle in `SGCGateTrim.gd` with an articulated multi-blade rotating Trinium shutter assembly sweeping radially open/closed over `1.5–2.0 s`, synchronized with metallic hydraulic/trinium deployment audio, mid-transit aperture blocking state, and rear blue event-horizon glow occlusion.
  3. Dedicated Linux release export smoke test + owner solo & 2–4 player human playtest review record under `docs/reviews/`.
* **Human Sign-off Gates (pending owner/co-op session):**
  * [ ] Does fighting inside `Room17ThroneHall`, `Room18ReactorShaft`, and `Room19GliderBay` feel unmistakably like an episode set rather than linked boxes?
  * [ ] Do flying `DeathGliderAI` passes push squads to cover with readable audio/visual telegraphs and fair counterplay?
  * [ ] Is difficulty pacing balanced between solo+Airmen and 2–4 human co-op across all 5 acts?
