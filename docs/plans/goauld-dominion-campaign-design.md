# Goa'uld Dominion Campaign & Scale Architecture

*Architectural design and honest capability specification for **Sprints 61–68**, extending the SGC operation programme ([SGC operations design](sgc-operation-design.md) and [Sprints 54–60](sgc-operation-sprints.md)) into a multi-act Goa'uld Dominion campaign featuring monumental hero interiors, reusable Death Gliders (hangar props + flying village attackers), and TV-episode mission pacing.*

---

## 1. Honest baseline: what works today vs. Sprints 61–68

Per `AGENTS.md` and `TEAM_CONTRACT.md`, authored maps never invent runtime mechanics or unloaded geometry. Below is the strict split between what is **built and validated today** on branch `feat/goauld-dominion-campaign-maps` versus what requires engine, module, or asset delivery in **Sprints 61–68**.

### 1.1 Delivered today (`draft_only: true` playable maps & missions)

Three large modular Goa'uld campaign facilities were authored, validated across all 7 layout stages and all 6 mission validation stages (`definition`, `navigation`, `operation`, `return_contract`, `spawn_safety`, `vista_clearance`), navigation-baked, and preview-captured with zero warnings:

| Map & Mission Resource | Rooms | Links | Loops | Decks | Objectives & Flow | Threat Profile |
| --- | --- | --- | --- | --- | --- | --- |
| **Outpost Bastion (`P3X-403`)**<br>[Layout](../../client/resources/levels/goauld_dominion_outpost.tres) · [Mission](../../client/resources/missions/goauld_dominion_outpost.tres) | 27 | 31 | 5 | `deck0` + `upper` (`room14` ramp + paired `room15` transport rings) | 5 primary + `deep_intel` variant: disable West wing `power_generator`, extract Comms keys, release `outpost_command_seal`, overload `command_bridge`, 150 s self-destruct escape to `gate` | 6 patrols (incl. shielded `goauld_lord` *Underlord Moloc*), 3 alarm consoles, 2 reinforcement waves |
| **System Lord Pyramid (`P5C-353`)**<br>[Layout](../../client/resources/levels/goauld_dominion_pyramid.tres) · [Mission](../../client/resources/missions/goauld_dominion_pyramid.tres) | 27 | 30 | 4 | `deck0` + `upper` (`grand_ramp` + paired `room15` rings) | 5 primary + `prisoner_sweep` variant: overload subterranean West `vault_generator`, recover Archive codex, drop `throne_seal` from East Cloister, sabotage Ceremonial Throne Dais, 160 s collapse escape | 6 patrols (incl. shielded *System Lord Osiris* + Honor Guard), 3 alarm consoles, 2 reinforcement waves (`temple_barracks`, `sarcophagus_sanctum`) |
| **Ha'tak Flagship (`OB-826`)**<br>[Layout](../../client/resources/levels/goauld_dominion_hatak.tres) · [Mission](../../client/resources/missions/goauld_dominion_hatak.tres) | 26 | 31 | 6 | `deck0` + `upper` (`deck_ramp` + paired `room15` rings) | 5 primary + `scuttle_glider_ordnance` variant: sabotage Port `glider_bay` catapults, overload Starboard `reactor_core`, unlock `bridge_blast_door`, seize `peltak_bridge` helm, 180 s hyperdrive collapse escape | 7 patrols (incl. *First Prime Herak* guarding `flagship_throne` + `pel'tak` Heavy crew), 3 alarm consoles, 2 reinforcement waves |

### 1.2 Documented current gaps (scheduled for Sprints 61–68)

| Gap Area | Current State in Repo | Target Resolution |
| --- | --- | --- |
| **Monumental hero rooms (`> 16×24 m`)** | *Delivered in Sprint 61 (`#150`)*: `Room17ThroneHall` (`24×32×14 m`), `Room18ReactorShaft` (`24×24×16 m`), `Room19GliderBay` (`32×40×14 m`), and `Room20PyramidVestibule` (`24×24×14 m`) with floor sockets (`y = 0`); upper mezzanine sockets planned in Sprints 66–67. | **Sprints 66–67**: Swap `goauld_dominion_*.tres` placeholder halls (`Room13`/`Room16`) for `Room17`–`Room20`. |
| **Goa'uld structural kit for large rooms** | *Delivered in Sprint 62*: `tools/theme_kit.py` now generates carved basalt, anodized bronze ribs/plinths, and gold friezes (`672` variants across all `19` modules `room01`–`room20`, eliminating the `room13` palette fallback on Pyramid/Ha'tak). | Completed for `Room01`–`Room20`; runtime emissive glyph trims optional in Sprints 66–67. |
| **Death Glider 3D vehicle asset** | No Death Glider `.glb` exists under `client/assets/` today; `docs/assets/asset-work-order.schema.json` restricts `sprint_id` to `^AS(0[7-9]\|[12][0-9]\|3[0-5])$`. | **Sprint 63**: Extend work-order schema regex, complete community intake / custom recipe `pack_model_glb.gd` -> `death_glider.glb`, and stage docked hangar prop in `Room19GliderBay`. |
| **Flying air attacker over villages** | `OffworldVillageMission` has ground Jaffa patrols + `OutdoorBoundary`; no flying enemy controller or air-to-ground telegraph exists. | **Sprint 64**: Implement server-authoritative `DeathGliderAI` flying spline strafing runs over exterior village/outpost maps with plasma bolts & AA counterplay. |
| **Show-like Mission Director** | `MissionObjective` supports `reach`, `interact`, `extract`, `rescue_contact`; `MissionTrigger` supports `objective_completed`, `alarm_raised`, `room_entered`, `alert_searching` -> `release_door`, `lock_door`, `start_timer`, `enable_objective`, `show_notice`. | **Sprint 65**: Add destructible core damage objectives, stealth-preserved vs. loud branch triggers, synced radio comms/subtitle beat queue, and System Lord boss phase scripts. |

---

## 2. Five-act episode campaign arc (`operation_goauld_dominion`)

The Goa'uld Dominion arc strings outdoor defense, infiltration, subterranean demolition, and flagship boarding into a cohesive five-act SG-1 episode structure compatible with `CampaignDefinition`, carried-state intel (`CampaignManager.get_previous_stage_intel()`), and split-team D-017 Stargate withdrawal rules.

| Act | Target World | Mission Archetype | Show Beat & Key Decision | Maps & Hero Anchor |
| --- | --- | --- | --- | --- |
| **Act I: Skyburst Over P3X-208** | Offworld Timber Village | Outdoor Village Defense + Air Raid Survival | Evacuate village elders to Stargate clearing while pinning/repelling orbital **Death Glider** strafing runs; recover downed Glider flight transponder. | [Offworld Village](../../client/scenes/mission/OffworldVillageMission.tscn) + Sprint 64 `DeathGliderAI` |
| **Act II: Bastion on P3X-403** | Coastal/Canyon Outpost | Two-Deck Infiltration & Sabotage | Transponder locks onto P3X-403. Split across detention wing & naquadah sub-reactor, slice Comms Array, breach Upper Bridge, and outrun 150 s detonation. | `goauld_dominion_outpost.tres` -> Sprint 66 upgrade with `Room18ReactorShaft` |
| **Act III: Pyramid of Osiris (P5C-353)** | Desert System Lord Pyramid | Symmetrical Cloister Breach & Boss Confrontation | Cloister stealth bypass vs. sarcophagus heavy assault; storm monumental **Throne Hall**, disrupt System Lord dais/personal shield, retrieve Ha'tak orbital vectors. | `goauld_dominion_pyramid.tres` -> Sprint 66 upgrade with `Room17ThroneHall` & `Room20PyramidVestibule` |
| **Act IV: Ha'tak Flagship (`OB-826`)** | Orbiting Mothership | Dual-Flank Capital Ship Strike | Embark via shipboard Stargate; strike opposite flanks — sabotage docked Death Gliders in **Port Hangar Bay** + overload **Starboard Scale Reactor** — to unlock Pel'tak blast doors. | `goauld_dominion_hatak.tres` -> Sprint 67 upgrade with `Room19GliderBay` + `Room18ReactorShaft` |
| **Act V: Hyperdrive Collapse** | Ha'tak Pel'tak & Embarkation Spine | Running Extraction Finale | System Lord First Prime stages last stand; countdown destabilizes decks (`lock_door` hazards + collapsing bulkheads); team must fight back to Gate or use rings with surviving squadmates. | Integrated finale stage in `operation_goauld_dominion.tres` (Sprint 67) |

---

## 3. At-scale hero module specifications (Sprints 61–62)

Existing 8 m / 16 m rooms excel for gunfights and flanking loops, but hero Goa'uld interiors from the series require dramatic ceiling headroom, clear elevated sightlines, and structured low-cover islands so 4-player co-op firefights read cleanly without starving framerate.

| Module ID | Footprint (`W × L × H`) | Sockets & Decks | Functional Presets & Cover Contract | Architectural Identity |
| --- | --- | --- | --- | --- |
| **`room17`**<br>`Room17ThroneHall` | `24 × 32 × 14 m` | `north_00..02`, `south_00..02`, `east_00..02`, `west_00..02` on `deck0` + optional upper mezzanine balcony sockets on `upper` (+4 m) | `ceremonial`, `command` (3 `cover`-tagged obsidian pillar rows + stepped dais plinths, zero AI path deadlocks) | Grand stepped Horus throne dais, twin fire braziers, towering fluted obelisk columns, gold-and-basalt relief frieze |
| **`room18`**<br>`Room18ReactorShaft` | `24 × 24 × 16 m` | `north_00`, `south_00`, `east_00`, `west_00` on BOTH `deck0` and `upper` (+4 m / +8 m perimeter catwalks) | `generator`, `engineering` (ring catwalk `navmesh` + shielded core bridge + `system_objective` cooling pylons) | Exposed naquadah reactor column glowing cyan-gold down a deep vertical core pit; players shoot cooling coils from catwalks |
| **`room19`**<br>`Room19GliderBay` | `32 × 40 × 14 m` | `east_00..02`, `west_00..02`, `south_00` (`wide_passage`) on `deck0` + catwalk overhang sockets on `upper` | `cargo_hangar` (3 docked **Death Glider** hull props as heavy cover + ordance racks + cargo gantry) | Mothership hangar bay with curved launch catapult rails, forcefield space aperture vista (validating `ExteriorVista` clearances!) |
| **`room20`**<br>`Room20PyramidVestibule` | `24 × 24 × 14 m` | `north_00`, `east_00`, `west_00` (`passage`), `south_01` (`wide_passage`) on `deck0` | `stargate_dhd` (monumental sand-stone Stargate plinth, elevated DHD console, lateral sphinx/brazier cover) | Replaces outdoor forest canyon backdrop on Pyramid missions with carved pyramid facade, obelisks, and torchlight |

---

## 4. Dual-use Death Glider architecture (Sprints 63–64)

Building one clean, recipe-packed 3D Death Glider model (`client/assets/vehicles/death_glider.glb`) maximizes art value across two distinct gameplay pillars:

1. **Asset Contract (`death_glider.glb`)**:
   - Parametric targets: ~`8.5 m` crescent wingspan, `5.2 m` fuselage length, `1.9 m` cockpit height; strict `D-015` matte PBR compliance (`metallic <= 0.15` for dark alloy plates so interior mission lighting never crushes textures black, discrete emissive engine vents and staff-cannon muzzle lenses); `LOD0` (`<= 18,000` tris) for hangar inspection and `LOD1` (`<= 5,500` tris) for flying passes at 60+ m.
   - Exported sockets / markers inside wrapper scene: `CanopyCore`, `MuzzleLeft`, `MuzzleRight`, `ThrusterLeft`, `ThrusterRight`, `C4Mount` (fuselage belly anchor).
2. **Use Case A — Docked Hangar Prop (`DeathGliderProp.tscn`, Sprint 63)**:
   - Placed on landing cradles inside `Room19GliderBay` (up to 3 hulls per bay).
   - Provides multi-height tactical cover (`cover` group collision hulls under curved wings — clear of AI door paths), plus interactive `C4Mount` sabotage target triggering smoke/spark SFX and scorched hull state swap upon objective completion.
3. **Use Case B — Flying Air Attacker (`DeathGliderAI.gd`, Sprint 64)**:
   - Spawns on outdoor maps (`OffworldVillageMission` and Act I outdoor clearings) along designer-authored `Path3D` aerial circuit splines (`altitude 35–85 m` above obstacle envelope so collision queries are lightweight raycasts, never full navmesh updates).
   - **Combat State Machine (Server-Authoritative)**: `ORBIT_RECON` -> `TELEGRAPH_DIVE` (1.8 s shriek SFX + ground sweep reticle warning, replicated via throttled transform + state sync at 15 Hz) -> `STRAFE_RUN` (burst of twin AoE plasma bolts matching `Jaffa` plasma travel speed, pushing players behind cottages, trees, and `.50 cal` sandbags) -> `CLIMB_BREAKOFF` (4 s vulnerability window as underside engine ports flare).
   - **Counterplay & Destruction**: Taking sustained small-arms / mounted `.50 cal` M2 / heavy weapon damage triggers `SMOKING_RETREAT` at 50% hull and either `FORCED_WITHDRAWAL` (leaving a dropped transponder objective on Act I) or scripted cliffside crash plume at 0% hull, with strict server projectile caps so dedicated server frame times stay `<= 16.6 ms`.

---

## 5. Show-like mission director extensions (Sprint 65)

To evoke full *Stargate SG-1* episodes inside deterministic co-op missions without fragile cutscenes:

- **Destructible Core Objectives (`kind: "destructible"`)**: Targets like Shield Pylons, Reactor Cooling Conduits, and Docked Death Gliders carry server-replicated health + weapon/C4 damage acceptance while honoring full late-join state replication.
- **Stealth-vs-Loud Branch Triggers**: `MissionTrigger` adds `condition: "stealth_preserved"` and `"branch_switch"`, letting quiet teams bypass locked bulkheads via maintenance shafts (`comms_array` code recovery) while loud teams fight through dynamic breach waves (`MissionReinforcement` cooldown escalation).
- **Synced Squad Radio Beat Queue**: Lightweight `MissionRadioBeat` entries attached to objectives/triggers fire non-blocking HUD comms banners + subtitle text (`COL. HARRIGAN`, `DR. CARTER`, `TEAL'C-EQUIV` callouts) synchronized once per transition without stealing camera or player movement controls (`D-011` responsiveness invariant).
- **Multi-Phase System Lord Boss Encounters**: Extends `combat_role: "goauld_lord"` with personal shield overload recovery phases (drop cover pillars/pylons -> expose lord -> summon elite Horus reinforcement pair at 50% HP -> clean death/retreat debrief evidence).
