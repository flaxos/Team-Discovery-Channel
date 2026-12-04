# Gameplay Experience Audit (`main` @ `1b02db9`)

> **Evidence boundary:** Gameplay mechanics, mission topology, Lobby exposure, and UI visuals below combine direct inspection of live mission scenes/resources on `main` @ `1b02db9`, execution of **134** unique Godot test suites + **66** Python tool tests, and live GPU/Vulkan Forward+ captures under `DISPLAY=:0` (`build/discovery/captures/01..09.png`). **Zero human co-op playtesting has occurred in this discovery pass** — subjective balance, gunfeel, co-op pacing clarity, and voice/social fun remain **Pending Human UAT** ([`HUMAN_PLAYTEST_PLAN.md`](HUMAN_PLAYTEST_PLAN.md)).

---

## 1. Executive Gameplay Diagnosis

Behind strong architectural plumbing (two coexisting 3D worlds separated by `2 km`, multi-floor SGC with working elevator/stairs/shutter/Iris systems, stealth hearing with wall/door attenuation, multi-stage campaign persistence, four operative specializations), **the actual moment-to-moment game suffers from five systemic experience gaps**:

1. **Broken Discovery & Search Tension:** `MissionObjectives._build_beacon()` (`client/scripts/mission/MissionObjectives.gd:248-302`) renders an unshaded glowing cylinder and a `no_depth_test = true` `Label3D` (`RESCUE CONTACT`, `OBJECTIVE`, `EXTRACTION`) **directly through every concrete wall across the entire level** (`04_alpha_corridor_towards_obs.png`, `09_alpha_corridor_floor_check.png`). Objectives requiring exploration ("Locate stranded Lt. Vance", "Find Command records") collapse into following floating through-wall HUD text.
2. **Co-op & Return-Gate Friction (`TECH-01` / `TECH-03`):**
   - Entering the 4-beat GDO IDC on an offworld DHD emits `gdo_verified` and prints `"DHD: SGC IRIS OPENED!"` (`DHDDialer.gd:382`) while leaving `home_world.stargate_mesh.is_iris_closed = true` (**reproduced live** on `1b02db9`).
   - Standing in SGC Control Room puts `SGCDialingConsole` and `SGCIrisConsole` `3.10 m` apart inside overlapping `3.5 m` interaction radii (`03_sgc_consoles_proximity.png`), while `[E]` on `SGCDialingConsole` during `DialPhase.COMPLETE` immediately aborts the whole mission (`PlayerController3D.gd:2900-2904`) with **no confirmation dialog**.
3. **Campaign Stage Anti-Climax & Broken Fiction Promises:** `Operation Ha'tak Strike` promises a three-stage escalating raid ending with boarding a Goa'uld mothership and sabotaging its hyperdrive under shipboard alarm (`NetworkManager.gd:73-75`, `operation_hatak_strike.tres`). In actual `.tres` data:
   - Stage 2 (`goauld_mothership_boarding.tres`) has only **2 patrolling Jaffa** (`1+1`) and **0 alarm consoles / 0 reinforcements**.
   - Stage 3 (`goauld_mothership_objective.tres`) has only **4 patrolling Jaffa** (`1+1+1+1`) and **0 alarm consoles / 0 reinforcements**, directly contradicting its Lobby description (`"extract under shipboard alarm"`).
   - Stage 1's recovered ring access codes only show an informational notice rather than gating or branching Stage 2.
4. **Placeholder & Greybox Immersion Breaks:**
   - **Lt. Vance (`Alpha Site — Operative Rescue`)** is rendered as a giant blue capsule pill with a yellow dome (`MissionSurvivor.gd`, captured in `05_alpha_obs_room_and_vista.png`), while `Alpha Site`'s observation window stares into empty blue void because PR `#140`'s `sanitize_exterior_vistas()` hides the occluded `ExteriorVista` (`ALPHA_VISTA_VISIBLE=false`).
   - **Goa'uld interior levels (`GoauldInfiltrationMission`, `Ha'tak`)** still display untextured matte clay/brown boxes (`06_goauld_infiltration_start.png`, `07_mothership_objective_world.png`) and carry `"GREYBOX"` in the live HUD title.
   - **`Wave 1 / 3 | HOSTILES: 4 JAFFA GUARDS`** leaks onto the HUD during peaceful Travel missions at SGC (`02_sgc_control_to_gate.png`, `03_sgc_consoles_proximity.png`, `07_mothership_objective_world.png`).
5. **Hidden Progression & Cluttered Entry Surface:** Five difficulty mutators (`VALID_MODIFIER_IDS`) and deterministic run seeds (`CA-2`) have **zero UI controls** in `Lobby.tscn`/`Lobby.gd` (`01_lobby_main.png`), while the Lobby Mission dropdown exposes **11 entries** mixing raw UAT sandboxes (`SGC UAT Base`, `Modular Extraction UAT — Development`), `"Greybox"` titles, and four near-identical variations of `goauld_infiltration_01.tres`.

---

## 2. Full Mission Inventory Audit (`17` Registered Entries)

Measured directly against `client/scripts/net/NetworkManager.gd:44-81`, `client/resources/missions/*.tres`, and `client/resources/campaigns/operation_hatak_strike.tres`:

| Mission ID | Visible in Lobby | World / Layout | Enemy Roster / Alert | Core Gameplay Loop & Audit Verdict |
|---|---|---|---|---|
| `sgc_defense` | Yes | SGC Levels 28/27/26 (`GateRoom.tscn`) | Escalating gate waves + Boss (`WaveManager`) | **Best complete combat sandbox** (repairs, ROM fetch, Iris holdout, 3 floors, overrun fallback). Medium/Hard ROM carrier death softlocks (`TECH-06`); Iris-mid-dial softlocks counter (`TECH-07`). |
| `sgc_uat` | Yes | `SGCUATBase.tscn` | None (friendlies only) | **Dev sandbox exposed to players** in main mission dropdown (`Lobby` item #2); shows stale HUD defaults cleanly bypassed only for enemies. |
| `modular_extraction_uat` | Yes | `ModularExtractionMission.tscn` | Static patrol test | **Dev UAT testbed** exposed to players; dilutes Lobby polish. |
| `goauld_infiltration` | Yes | `goauld_infiltration_01.tres` | **6** Jaffa + Alarm | Still branded **`GOA'ULD INFILTRATION — GREYBOX`** in HUD/Lobby (`06`). Gives player **AI Airman escorts (`airman_support = true`)** against just 6 sentries — trivializing solo stealth tension. |
| `travel_infiltration` | Yes | `SGCUATBase` + `GoauldInfiltration` | **6** Jaffa + Alarm | True SGC-to-offworld two-world mission. Suffers `WAVE 1/3` HUD leak in SGC (`02`), console overlap (`TECH-03`), and GDO-does-not-open-SGC-Iris bug (`TECH-01`). |
| `goauld_timed_extraction` | Yes | `goauld_infiltration_01.tres` | **6** Jaffa + 180s timer | Same compound (`goauld_infiltration_01.tres`), adds 3-minute countdown after records download. Stronger urgency than vanilla infiltration. |
| `goauld_alarm_escape` | Yes | `goauld_infiltration_01.tres` | **6** Jaffa + Alarm->180s | Same compound again (`4th` visible variant); penalizes sloppy stealth with countdown. Good mechanic trapped on an overused greybox layout. |
| `campaign_operation` | Yes | 3-Stage Campaign (`operation_hatak_strike.tres`) | Stage 1: 6 / Stage 2: **2** / Stage 3: **4** | **Flagship pitch, sharpest drop in execution:** Stage 2 (`2` Jaffa, no alarm) and Stage 3 (`4` Jaffa, no alarm) feel emptier than Stage 1 (`6` Jaffa + alarm!). |
| `offworld_village` | Yes | Exterior village + compound | **8** Jaffa + Grenadiers + Alarm | **Strongest environmental variety**, but spawn sits directly inside Jaffa front-left sightline (`08_offworld_village_plaza.png` — `?` alert triggers before player moves) and untextured primitives dominate. |
| `travel_offworld_village` | Yes | `SGCUATBase` + `OffworldVillage` | **8** Jaffa + Alarm | Same village via SGC dial-out (`TECH-01`/`TECH-03`/`TECH-04` apply). |
| `alpha_site_rescue` | Yes | `alpha_site_rescue.tres` | **4** Jaffa + First Prime | Tactile rescue-escort premise (`Lt. Vance`, bleedout transfer, `cargo` flank vs locked checkpoint). Spoiled visually by pill-capsule Vance (`05`), hidden `ExteriorVista` (`ALPHA_VISTA_VISIBLE=false`), through-wall beacon (`04`), and `[F] COMBAT KNIFE` HUD overlap. |
| `two_worlds_dev` | Hidden | `SGCUATBase` + `GoauldInfiltration` | Dev harness | Dev-only world split test (`hidden: true`). Good containment. |
| `tauri_alpha_site` | Hidden | `alpha_site_outpost` | Patrol + notice | Prototype subsumed by `alpha_site_rescue`. Keep hidden/retired. |
| `travel_mothership` | Hidden | `SGCUATBase` + `MothershipBoarding` | **2** Jaffa (`1+1`) | Campaign Stage 2 (`hidden: true`). Undersupplied enemies, no alarms. |
| `mothership_objective` | Hidden | `SGCUATBase` + `MothershipObjective` | **4** Jaffa (`1+1+1+1`) | Campaign Stage 3 (`hidden: true`). Needs complete combat/alarm/boss overhaul. |
| `outdoor_gate_site` | Hidden | `OutdoorGateSiteMission` | Outdoor Jaffa | `OW-1` precursor superseded by `offworld_village` (`OW-2`). |
| `travel_outdoor_site` | Hidden | `SGCUATBase` + `OutdoorGateSite` | Outdoor Jaffa | `OW-1` travel precursor. |

---

## 3. End-to-End Loop Evaluation (`Briefing -> Debrief`)

| Phase | Intended Experience (GDD / Plans) | Actual State on `1b02db9` | Severity / Disposition |
|---|---|---|---|
| **1. Lobby & Setup** | Clear operation selection, class identity, difficulty, mutators, seed/campaign resume (`01_lobby_main.png`). | Class stats/resume work cleanly, **but** 11 mixed prod+UAT missions clutter selector, **0 UI for 5 mutators or run seed**, empty dark roster box until hosted, zero visual preview/map brief. | **P1 — Curate Lobby & Expose Mutators/Seed** |
| **2. SGC Pre-Launch & Briefing** | Briefing on Level 27, Armory gear-up, intentional outbound SGC dialing (no GDO needed leaving base). | SGC multi-floor layout/lift/stairs work (`Level 27` terminal exists), **but** Travel missions show stale `"WAVE 1/3 \| HOSTILES: 4 JAFFA GUARDS"` (`02`), Armory weapon/armor swaps exist without team planning cue, and outbound dialing requires standing on console freezing movement (`804-850`). | **P1 — Fix Travel HUD & Control Room UX** |
| **3. Stargate Sequence & Transit** | 7-chevron directional dial -> Kawoosh -> step through horizon -> split-world load (`D-017`). | Directional glyphs + chevron ring visuals/audio work; split-world transitions cleanly in automated MP smoke. **However**, pressing `[E]` after `DialPhase.COMPLETE` aborts entire mission instantly (`PlayerController3D.gd:2900`), and Iris/DHD overlap creates blind mis-inputs (`03`). | **P1 — Add Abort Confirmation & Separate Consoles** |
| **4. Exploration & Discovery** | Read rooms, scout patrol routes (`checkpoint` vs `storage` flank), search for stranded survivor / intel / traps. | Through-wall `no_depth_test = true` `Label3D` (`MissionObjectives.gd:265`) broadcasts exact target room/corner across whole building (`04`). Zero optional lore terminals, hidden caches, traps, or environmental clues to reward recon. | **P1 — Remove Through-Wall Objective Spoilers** |
| **5. Stealth & Takedowns** | Line-of-sight stealth cones, wall-muffled gunshots (`LevelAcoustics`), Zat 1-hit stun, dragged bodies, prevent alarm runner from hitting console. | Solid mechanical backbone (`JaffaPerception`, `LevelAcoustics` `12 m` wall / `6 m` closed-door penalties, Zat 1-stun / 2-kill / 3-vaporize, AI body discovery -> raise alarm). Undercut by `offworld_village` spawn alert leak (`08`), `airman_support` trivializing stealth in `goauld_infiltration`, and static predictable patrol loops. | **P1 — Fix Spawn Sightlines & Stealth Stakes** |
| **6. Combat, Cover & Teamwork** | 4 distinct classes (Heavy `.50 cal`, Tech suppressed/Zat, Recon P90/C4/knife, Teal'c Staff/Zat), directional tactical cover, revive under pressure. | Class arsenals & field kit (`M2`, `C4`, `Claymore`, `Smoke`, `Shield`, `Knife`) differentiate roles cleanly. **Broken by** `HealthComponent.gd:128-138` downed gunfire immunity (`TECH-08`), omni-directional crouch cover (`TECH-10`), `JaffaAI` permanent melee freeze (`TECH-09`), double-ammo consume risk (`TECH-10`), and zero SGC/away tactical interplay beyond passive HUD text. | **P1 — Repair Combat/Downed Rules & Overhaul AI Melee** |
| **7. Return Dialing & Extraction** | Under pursuit or countdown, dial Earth `7` chevrons + transmit `4`-beat GDO IDC -> SGC opens Iris -> team steps through alive. | **Broken when SGC Iris is closed:** GDO succeeds offworld and prints `"SGC IRIS OPENED!"` while SGC Iris stays closed (`TECH-01`), guaranteeing blocked extraction without manual teammate action (`MissionSession.gd:609-623`). Early downed-operative win (`TECH-05`) cuts clutch revives short. | **P1 — Wire GDO -> Home Iris & Re-check Post-Await** |
| **8. Consequence & Debrief** | Performance rating, tactical carryover across campaign stages, persistent records (`CampaignManager`). | Rating (`A/B/C/D`), variant seeds, and JSON save/resume work (`66`/`134` tests). Carryover drops `throwing_knives_count` / weapons / offline teammates (`TECH-11`), and Stage 1 ring codes do not alter Stage 2 mechanically. | **P2 — Complete Carryover & Real Stage Branching** |

---

## 4. What Works Already (Preserve & Amplify)

1. **Cohesive Asymmetric Foundations:** `sg3_heavy`, `carter_tech`, `oneill_recon`, and `tealc_jaffa` genuinely have distinct silhouettes (M2 tripod, P90/C4/knife, MP5SD/Zat, Staff/Zat), distinct tactical tools, and valid 3-shot Zat rules (`stun -> kill -> vaporize`) coupled with body-dragging before patrols spot corpses.
2. **Genuine Split-World D-017 Simulation:** Both worlds coexisting in one Godot server with independent `NavigationRegion3D` maps (`MissionWorld.gd`), portal-aware `LevelAcoustics` sound propagation, and Iris state isolation is a real engineering differentiator once `TECH-01` and `TECH-03` are repaired.
3. **Working SGC Multi-Level Architecture:** Three-level Cheyenne Mountain (`Level 28/27/26`) with functioning 3-floor lift queueing, blast shutters, briefing monitor, armory station, and industrial decals (`SGCDecals`) provides an authentic home hub waiting for real pre-mission ritual and mid-mission overwatch utility.
4. **Timed & Alarm Escape Modes:** `goauld_alarm_escape` and `goauld_timed_extraction` demonstrate how reusing one mission director + monotonic countdown clock turns calm infiltration into panicked fighting extraction.

---

## 5. Pending Human Playtest Gates (`D-011`)

Automated suites confirm script state machines; **only two human testers on separate PCs can judge**:
- Whether directional arrow dialing (`UP/RIGHT/DOWN/LEFT/...`) + 4-beat GDO IDC feels tense and intuitive under plasma fire, or clumsy when movement freezes (`PlayerController3D.gd:804-850`).
- Whether SGC overwatch (operating Iris, watching CCTV, dispatching/prepping) in two-player split missions is engaging for the teammate waiting at SGC (`D-017`), or boring dead time compared to going offworld together.
- Time-to-kill, M249 vs Staff lethality, cover snap ergonomics, and whether `Alpha Site Rescue` feels tense without its through-wall beacon.

*(Concrete scripted two-player test runs live in [`HUMAN_PLAYTEST_PLAN.md`](HUMAN_PLAYTEST_PLAN.md).)*
