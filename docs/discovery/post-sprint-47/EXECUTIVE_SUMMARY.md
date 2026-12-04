# Executive Summary — Post-Sprint 47 Discovery & Technical Audit

- **Repository Baseline:** `main` @ [`1b02db9a63fb4b90e2fae1ffec89804fe4522189`](file:///home/flax/games/Team-Discovery-Channel) (clean tree; zero source, resource, `GDD.md`, or `ROADMAP.md` mutations during audit).
- **Discovery Package Location:** [`docs/discovery/post-sprint-47/`](README.md) (`21` deliverables across 8 completed passes; verified evidence logged in [`DISCOVERY_EVIDENCE.md`](DISCOVERY_EVIDENCE.md)).

---

## 1. Core Diagnosis: "Engineered & Test-Green, Yet Unfinished to Play"

Team Discovery Channel has built an unusually capable technical core: **134 / 134 executed Godot suites** (`118` single + `16` MP/dedicated; **44** additional `--profile full` suites unrun) and **66 / 66 Python tool tests** pass on `1b02db9`, validating two coexisting 3D worlds (`D-017`), wall/door-attenuated stealth AI, 3-level SGC with working lift/stairs/decals, directional dialing + GDO/Iris state machines, multi-stage campaign persistence, and a validated `.tres` modular map generator (`level_authoring.py`).

**However, live GPU execution (`DISPLAY=:0`, RTX 3060 Vulkan Forward+) and source inspection prove why automated green tests overstate player readiness:**

1. **Critical Gate & Co-op Softlocks & UX Friction (`TECH-01`–`04`):**
   - **Live-reproduced blocker (`TECH-01`):** Completing Earth `7`-chevron dialing + `4`-beat GDO IDC on an offworld DHD prints `"DHD: SGC IRIS OPENED!"` while leaving SGC's closed Iris **shut** (`SGC_home_iris_after_gdo=true`), trapping returning teams unless a peer manually opens it at SGC; `MissionSession.transfer` also skips re-checking Iris state after an `await` pause.
   - `SGCDialingConsole` & `SGCIrisConsole` overlap at `3.10 m` inside shared `3.5 m` radii (`03_sgc_consoles_proximity.png`), while a single `[E]` press in `DialPhase.COMPLETE` immediately **aborts the entire mission with zero confirmation**.
   - Every Travel mission in SGC displays stale `"WAVE 1 / 3 | HOSTILES: 4 JAFFA GUARDS"` defaults on the live HUD (`02_sgc_control_to_gate.png`), and `[F] COMBAT KNIFE` overlaps `#AmmoPanel` at `1280×720` (`04`, `05`, `09`).
   - All **5 implemented Mutators** and **Run Seeds** are completely hidden from the Lobby UI (`01_lobby_main.png`), which instead surfaces 2 dev UAT levels and `"GREYBOX"` mission labels.
2. **Broken Discovery, Anti-Climax & Combat Bugs (`TECH-05`–`12`):**
   - `no_depth_test = true` HUD beacons broadcast exact objective locations through concrete walls (`04`, `09`), destroying exploration and rescue tension.
   - Flagship `Operation Ha'tak Strike` drops sharply after Stage 1 (`6` Jaffa + alarm): **Stage 2 has only `2` Jaffa (`0` alarms)** and **Stage 3 has only `4` Jaffa (`0` alarms)**, directly contradicting Lobby `"extract under shipboard alarm"`.
   - Downed operatives are immune to bullets/plasma (`HealthComponent.gd:128-138`), `JaffaAI._process_melee` lacks an exit check (`L1988-1999`), Lab ROM death/disconnect softlocks Medium/Hard SGC Defense (`LabDataPatchDrive.gd`), and `offworld_village` spawns in live patrol sightlines (`08`).
3. **Three-Tier Visual & Audio Split (`Pass 5`):**
   - Realistic firearms (`M9`, `P90`, `MP5-SD`, `M249`, `M2`) & SGC Embarkation concrete/steel sit beside **untextured flat clay Goa'uld boxes** (`06`, `07`), a **blue capsule pill (`Lt. Vance`) & blank sky void window** (`05` — because PR `#140` hides the occluded `ExteriorVista`), a **solid purple rectangle nebula beside a low-poly Ha'tak** (`sprint34/01,03`), **floating yellow box Jaffa epaulets** (`09`), blotchy role-tinted suits (`06`, `08`), missing footsteps/`ModularDoor` SFX, and **`MP5-SD` / `M9` sharing loud `sfx_p90.wav`**.
4. **Authoring Split Between Layout & Gameplay (`Pass 4`):**
   - `Modular Map Editor` and `level_authoring.py` cleanly share `LevelLayout.tres`, **but** neither edits/validates `MissionDefinition.tres` (objectives/patrols/triggers/spawn LOS/vista occlusion), `plan` and `apply` use conflicting JSON field names (`kind`/`a`/`b` vs `preset_id`/`from`/`to`), `plan` hung >20s on a `Room16` loop (`task-11348`) yet saved `.tres` files with `ok: true` when `requirements.ok == false`.

---

## 2. Top 5 Priorities (`Sprint 48` Onward)

1. **Sprint 48 (Playability & Gate Polish):** Fix `TECH-01`..`04` (GDO -> SGC Iris open + post-await recheck, console separation/safe abort confirm, Travel HUD `"WAVE 1/3"` fix, `1280×720` prompt layout, expose Lobby Mutators/Seed, hide dev UAT noise).
2. **Sprint 49 (Combat, Discovery & Sightlines):** Fix `TECH-05`..`12` (downed gunfire lethality, AI melee exit, ROM carrier drop, WaveManager Iris fix, corpse door clearance), strip global wallhack `Label3D` beacons, rotate `Alpha Site` observation outward (`ExteriorVista`), fix `offworld_village` spawn cover.
3. **Sprint 50 (Lighting, Goa'uld PBR, Characters & Audio):** Add `ReflectionProbe` + `V3` amber lighting, skin Goa'uld architecture with CC0 stone/bronze PBR & trim (`GEN-01`), turn `Lt. Vance` into a rigged human + sculpted Jaffa pauldrons (`GEN-03`), enable packer alpha preservation (`MAT-01`), add suppressed `MP5-SD`, `M9`, footsteps, `ModularDoor` SFX, and base ambience (`GEN-07`).
4. **Sprint 51 (Unified Human + AI Authoring):** Harmonize `plan`/`apply` schema, fix requirement bypass & loop hangs, add `MissionAuthoringSpec` CLI + spawn-LOS/vista validators, add Theme/Mission/Topology panels cleanly in Godot's `Modular Map Editor`.
5. **Sprints 52–53 (Flagship Reference Slice & Human Playtest):** Overhaul `Operation Ha'tak Strike` Stages 2–3 (`8–12` enemies, working shipboard alarm & Stage 1 code consequence, full carryover `TECH-11`, procedural starfield `GEN-05`, village PBR `ACQ-03`), then execute scripted two-player LAN/Internet UAT (`HUMAN_PLAYTEST_PLAN.md`) for owner `D-011` sign-off before opening new factions.

---

## 3. Recommended Next Action for Owners

1. Review and answer the **5 short decisions** in [`PRODUCT_DECISIONS_REQUIRED.md`](PRODUCT_DECISIONS_REQUIRED.md) (especially `DEC-01` auto-open SGC Iris vs manual teammate gatekeeper, `DEC-02` wallhack beacon policy, and `DEC-03` Blender / character art approach).
2. Explicitly approve launching **Sprint 48** ([`SPRINT_BACKLOG.md`](SPRINT_BACKLOG.md#sprint-48--core-gate-co-op-integrity-control-room-ux--lobby-curation-phase-a)) — no implementation has started per assignment guardrails.
