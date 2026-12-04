# Product Decisions Required (`Post-Sprint 47` -> `Sprint 48+`)

> **Resolution Log (2 December 2026):** Owner answered `DEC-01` through `DEC-05` (`docs/DECISIONS.md` entries `D-029`–`D-033`) and launched `/goal` execution for Sprints 48–52 up to the Sprint 53 Human Playtest gate.

| Decision ID | Owner Verdict (2 Dec 2026) | Recorded Policy |
|---|---|---|
| `DEC-01` | **Option A + Foothold Lockout Exception** (`D-029`) | Offworld GDO IDC auto-opens SGC Iris unless an explicit foothold/malfunction/lockout state blocks safe opening (forcing teams to wait for clear or divert/dial Alpha Site in future foothold scenarios). |
| `DEC-02` | **Option A — Diegetic Stealth Default + Toggle** (`D-030`) | Remove through-wall `no_depth_test` beacons by default on stealth/rescue missions; provide explicit Accessibility toggle for waypoint markers. |
| `DEC-03` | **Install Blender** (`D-031`) | Installed `Blender 4.2.23 LTS` cleanly to `/home/flax/.local/opt/` + `/home/flax/bin/blender` for Sprint 50 humanoid/armor/UV work. |
| `DEC-04` | **Non-Commercial Open-Source Fan Project** (`D-032`) | Personal non-commercial open-source fan research/game project; keep MGM fan IP & gun trademark boundaries cleanly documented and CC0/CC-BY rules enforced. |
| `DEC-05` | **Approve All Cleanup & Deferrals** (`D-033`) | Fix Lobby & expose mutators/seeds, consolidate UAT maps (`sgc_uat`/`modular_extraction_uat` under dev/CLI toggle), defer Asgard/Tok'ra/Replicator until after Sprint 53 sign-off, and remove duplicate root `beretta-m9.zip` (`~/Downloads/beretta-m9.zip` preserved). |

---

---

## `DEC-01` — Split-Team GDO / SGC Iris Control vs Solo-Safe Extraction (`TECH-01`)

- **Context:** Today (`DHDDialer.gd:372-386`), an offworld away team entering the 4-beat GDO IDC receives `"DHD: SGC IRIS OPENED!"` while `home_world.stargate_mesh.is_iris_closed` stays `true` (`SGC_home_iris_after_gdo=true`). If the SGC Iris is shut, players are trapped offworld unless another operative manually operates the SGC Iris console.
- **Options:**
  - **(A) Recommended — Auto-Open SGC Iris on Valid GDO IDC:** Valid 4-beat GDO authorization automatically commands `session.home().stargate_mesh.set_iris_closed(false)` (canonically how Cheyenne Mountain handles incoming SG-1 IDC signals!). SGC players still enjoy manual Iris closing/defense during attacks, while solo/full-away squads never softlock.
  - **(B) Strict Split-Team Human Requirement:** Require a peer to stay in SGC to operate the Iris console manually.
- **Impact:** Directly gates **Sprint 48 (`TECH-01`)**.

---

## `DEC-02` — Objective Waypoint Visibility & Discovery Balance

- **Context:** `MissionObjectives._build_beacon()` (`L265`) currently sets `no_depth_test = true` on floating `Label3D` beacons (`RESCUE CONTACT`, `OBJECTIVE`, `EXTRACTION`), revealing target locations through every wall across the entire level (`04_alpha_corridor_towards_obs.png`).
- **Options:**
  - **(A) Recommended — Diegetic Stealth Default + Accessibility Toggle:** Remove through-wall `no_depth_test = true` labels on `Standard`/`Hard` stealth & rescue ops (rendering beacons only within `<= 8 m` / direct line-of-sight alongside radio/room-name cues), while adding an explicit `Accessibility -> Objective Waypoint Markers` Lobby/HUD toggle (and optionally keeping markers on `Easy`).
  - **(B) Keep Always-On Beacons:** Treat all missions as arcade waypoint runs.
- **Impact:** Shapes **Sprint 49** stealth/exploration tuning across `Alpha Site` and `Operation Ha'tak Strike`.

---

## `DEC-03` — Character Art Bar, Blender Tooling & Owner Download Cards

- **Context:**
  - `Lt. Vance` (`MissionSurvivor.gd`) is a blue pill capsule (`05_alpha_obs_room_and_vista.png`); `O'Neill`, `Carter`, `Teal'c`, `Heavy`, `Reyes`, `Chen`, and `Jaffa` all share one male `sgc_airman.glb` base body with blotchy role RGB tints (`06`, `08`) and floating yellow `BoxMesh` Jaffa epaulets (`09`).
  - **Host constraint:** `blender` is **not installed** on this workstation (`which blender` -> not found).
- **Decisions Needed:**
  1. **Install `blender` (4.2+ LTS)** on this workstation for clean mesh retargeting/baking (`MAT-04`), OR rely strictly on Python glTF builders / external workstation processing?
  2. **Sourcing Strategy for Hero Characters (`Lt. Vance`, `Carter`, `Jaffa` Armor):** Use **free CC0/Python-repaired rigs & procedural pauldrons** (`Sprint 50` unblocked path), OR authorize specific Sketchfab **Owner Download Cards** (`RedVeil Soldier`, `AJS Serpent Helmet`, or paid store/commissioned assets)?
- **Impact:** Gates **Sprint 50** asset approach (`GEN-03`, `ACQ-07`, `ACQ-08`).

---

## `DEC-04` — Franchise IP, Firearm Trademarks & Authorship Exception Policy

- **Context (`LORE_AND_WORLD_CONSISTENCY.md §4`):**
  - Core IP (*Stargate*, *SG-1*, *SGC*, *Goa'uld*, *Jaffa*, *Zat*, *Ha'tak*, *Teal'c*, *O'Neill*, *Carter*) is MGM / Amazon Studios IP; gun meshes retain `Beretta`, `FN`, and `HK` markings (`ATTRIBUTIONS.md:46,56,66,79`); `stargate_sg1.glb` (`rossrobotics`) relies on a recorded `2026-11-17` owner authorship-gap waiver (`ATTRIBUTIONS.md:115`).
- **Decision Needed:** Re-affirm that Team Discovery Channel operates strictly as a **non-commercial open-source fan research/game project** (requiring zero IP rebranding now, while strictly prohibiting monetization or unvetted `CC BY-NC` / ripped assets), OR initiate a commercial IP decoupling plan?

---

## `DEC-05` — Lobby Curation, Parked Factions & Historical Cleanup

- **Context:**
  - Lobby mixes `2` dev UAT entries (`SGC UAT Base`, `Modular Extraction UAT`) and `4` copies of `goauld_infiltration_01.tres` (`01_lobby_main.png`), while `Asgard`, `Tok'ra`, and `Replicator` themes resolve `100%` to `neutral`.
  - Checkout also holds `4` obsolete `git stash` entries (`stash@{0..3}`), dormant `alignment-app/`, duplicate `D-019` ID in `docs/DECISIONS.md`, and untracked `beretta-m9.zip` (`23 MB`) in repo root.
- **Decisions Needed (Approve Yes/No Batch):**
  1. Hide `sgc_uat` and `modular_extraction_uat` behind a dev flag / keep CLI-launchable so public Lobby is clean? *(Recommended: Yes)*
  2. Defer `Asgard`, `Tok'ra`, and `Replicator` factions until **Sprint 53** human acceptance passes on `Operation Ha'tak Strike` & `Alpha Site`? *(Recommended: Yes)*
  3. Approve cleanup in **Sprint 51**: relocate root `beretta-m9.zip` to external `~/Downloads/` / staging, fix duplicate `D-019`, drop obsolete `stash@{0..3}` (after owner confirms nothing personal remains), archive dormant `alignment-app/`, and refresh `GDD.md`/`ARCHITECTURE.md`?
