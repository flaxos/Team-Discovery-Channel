# Reference Mission Quality Plan (`main` @ `1b02db9`)

> **Selected Reference Vertical Slice:** **`Operation Ha'tak Strike` (`campaign_operation`, Stages 1–3) + Companion Single-Mission Benchmark (`Alpha Site — Operative Rescue`)**
>
> Why this selection maximizes ROI: Every system the game advertises — SGC hub & outbound dialing, split-world stealth infiltration (`D-017`), field-kit combat & downed rescue, Transport Ring ship boarding, multi-stage campaign carryover, shipboard alarm extraction, Offworld GDO return (`TECH-01`), and SGC Iris overwatch — converges inside `Operation Ha'tak Strike`. Making this one end-to-end 3-stage operation genuinely polished creates the repeatable gold standard for all other missions (`offworld_village`, `goauld_alarm_escape`, `alpha_site_rescue`).

---

## 1. Current Gap vs Reference Quality Target

| Quality Pillar | Current Baseline (`main` @ `1b02db9`) | Target Quality Standard ("Playable Gold Bar") |
|---|---|---|
| **Gate & Co-op Reliability** | `TECH-01`: offworld GDO fails to open SGC Iris; `TECH-03`: 3.10 m console overlap & unconfirmed `[E]` abort; `TECH-05`: early win while partner downed; `TECH-04`: `"WAVE 1/3"` shown during calm SGC travel. | Zero Gate/GDO/Iris softlocks across 2P/4P hosted & dedicated MP; zero unconfirmed aborts; clear HUD banner separation between `SGC Defense` and `Travel` ops; downed away operative stays rescuable until bleedout expires. |
| **Discovery & Tension** | `no_depth_test = true` HUD beacons expose objectives across every wall (`04`, `09`). Stage 2 has `2` Jaffa (`0` alarms); Stage 3 has `4` Jaffa (`0` alarms); `goauld_infiltration` gives Airmen against 6 guards. | Exploration beacons hidden or range-gated to line-of-sight (`<=8 m`); minimap/comms sector hints replace wallhacks; Stage 1 stealth infiltration plays with high-stakes patrols (`8–10` guards, alarm risk); Stage 2–3 feature **real escalating Ha'tak boarding combat (`8–12` Jaffa, `Horus` First Prime, `Goa'uld Lord`, working shipboard alarm)**. |
| **Campaign Meaningfulness** | Stage 1 `"recover ring access codes"` emits text notice only; Stage 2–3 carryover drops throwing knives & absent ally state (`TECH-11`). | Recovering Stage 1 ring codes controls Stage 2 breach readiness (locked/hostile security overrides without codes vs tactical ring flank with codes); 100% loadout/ammo/knife/health carryover across peers; Lobyy displays Stage progress cleanly. |
| **Visuals & Lighting** | Flat untextured brown clay boxes (`06`, `07`); white ambient `0.8` wipes shadows; solid purple nebula quad (`sprint34/03`); floating yellow `BoxMesh` Jaffa epaulets (`09`); capsule `Lt. Vance` (`05`). | `ReflectionProbe` + `V3` amber sconce lighting (`goauld-visual-brief.md:126`); `1K/2K` CC0 carved basalt, bronze/gold trim & emission masks (`GEN-01`, `ACQ-01/02`); `SkyMaterial` procedural starfield (`GEN-05`); articulated armor chest/shoulders replacing box epaulets (`GEN-03`); `Alpha Site` `cmd_observation` rotated outward to live mountain vista + humanoid `Lt. Vance` (`MissionSurvivor`). |
| **Combat & AI Feel** | Downed operatives bullet/plasma immune (`TECH-08`); Jaffa freeze permanently in `MELEE` (`TECH-09`); omni-directional crouch cover (`TECH-10`); corpses prop doors open (`TECH-12`). | Snappy lethal combat (downed bleedout + enemy finisher vulnerability); dynamic AI melee/ranged exit hysteresis; directional sandbag/crate cover; clean corpse door clearance. |
| **Audio Clarity** | `M9` & suppressed `MP5-SD` both play loud `sfx_p90.wav`; zero footsteps; silent `ModularDoor`; zero music/ambient bed. | Distinct suppressed `MP5-SD` thwip, crisp `M9` crack, material footsteps, hydraulic `ModularDoor` hiss, ambient SGC hum / Ha'tak thrum, and extraction alarm pulse. |

---

## 2. Quantitative Acceptance Gates for the Reference Operation

Before marking the Reference Operation complete (`Sprint 52–53`), ALL automated and human gates must pass simultaneously:

1. **Automated Technical Gates:** `100%` of `--profile full` Godot suites (`176`+) + Python suites (`66`+) + `MissionAuthoringSpec` referential & spawn-LOS validators pass on a clean `main` checkout with zero `ObjectDB` leak increases.
2. **Performance Floor (1280×720 Vulkan Forward+, RTX 3060 benchmark):** `<= 600 MiB` VRAM, cold airman/squad prepare `<= 200 ms`, frame time `<= 16.6 ms` (`>= 60 FPS`) across both single-world and two-world split views (`world_cost.gd`).
3. **Human Co-op Playtest Sign-Off (`HUMAN_PLAYTEST_PLAN.md`):** Minimum 2 two-player end-to-end runs (Stage 1 -> Stage 2 -> Stage 3 + `Alpha Site Rescue`) completing offworld GDO -> SGC Iris return with **0 blocked exits, 0 console mis-inputs, and affirmative "fun/readable/tense" owner rating (`D-011`)**.
