# Post-Sprint 47 Executable Sprint Backlog (`Sprints 48–53`)

> **Self-contained execution rule:** Every sprint card below contains sufficient exact file paths, constraints, verification commands, and exit criteria so an independent agent with zero prior conversation history can execute it safely under [`AGENTS.md`](../../../AGENTS.md), [`TEAM_CONTRACT.md`](../../../TEAM_CONTRACT.md), Decision `D-010` (cosmetic/layout separation), `D-011` (separate human acceptance), and `D-017` (split-world isolation).

---

## Sprint 48 — Core Gate Co-op Integrity, Control Room UX & Lobby Curation (Phase A)

- **Prerequisite:** Clean `main` (`1b02db9`+); inspect `GAMEPLAY_EXPERIENCE_AUDIT.md` & `TECHNICAL_AND_LOGIC_AUDIT.md`.
- **Primary Objective:** Fix all user-blocking SGC/Offworld dialing bugs and Lobby/HUD clutter so every existing mission starts cleanly and extracts reliably in 1P–4P play.
- **Targeted Changes:**
  1. **`TECH-01` (GDO -> SGC Iris + Post-Await Race):**
     - `client/scripts/props/DHDDialer.gd` (`_complete_dial_sequence`, `L372-386`): when `require_gdo_auth` completes on an offworld world inside a `MissionSession`, notify `session.home().stargate_mesh.set_iris_closed(false)` (only if not jammed/locked by an active malfunction rule).
     - `client/scripts/world/MissionSession.gd` (`L609-623`): re-check `to_gate != null and to_gate.is_iris_closed` **after** `await net.pause_player_for_transfer(player)` returns before calling `relocate_player`.
  2. **`TECH-02` (Client DHD Error Feedback):**
     - `client/scripts/props/DHDDialer.gd` (`L275-276, 344, 364`): add `was_error` flag or `sync_glyph_error` RPC so non-host clients emit `glyph_error` and play `sfx_error_buzz.wav`.
  3. **`TECH-03` (Control Consoles & Safe Abort):**
     - `client/scenes/main/GateRoom.tscn` (`L640-649`) & `client/scripts/entities/PlayerController3D.gd` (`L2795-2909`): separate `SGCDialingConsole` and `DialingConsole3` (`SGCIrisConsole`) horizontal clearance (`>=4.2 m` or strict raycast/closer-wins arbitration); add `SGCDialingConsole` to aim-aware priority cleanly; check `dialer.cancel_dialing()` BEFORE adjacent `"interactable"` targets; replace single-tap `[E]` abort on `DialPhase.COMPLETE` with an explicit confirmation prompt (or Pause-menu Abort action) so players cannot nuke runs by double-tapping `[E]`. Also review dial movement lock (`L804-850`) to allow `[ESC]`/instant cancel without clunky delay.
  4. **`TECH-04` (HUD Leaks & `1280×720` Overlap):**
     - `client/scenes/ui/HUD.tscn` (`L244,251`) & `client/scripts/ui/HUD.gd`: clear/hide `#WaveLabel` & `#HostilesLabel` unless `WaveManager` explicitly sets wave state (fixes `"WAVE 1/3 | HOSTILES: 4 JAFFA GUARDS"` showing on Travel SGC missions). Reposition bottom context interaction prompt (`[F] COMBAT KNIFE`) clear of `#AmmoPanel` at `1280×720`.
  5. **Lobby Polish (`client/scripts/ui/Lobby.gd`, `Lobby.tscn`, `NetworkManager.gd`):**
     - Expose the 5 implemented difficulty mutators (`MissionDifficulty.VALID_MODIFIER_IDS`) and deterministic `run_seed` field inside Lobby; move `sgc_uat` and `modular_extraction_uat` behind a dev toggle / `hidden: true` (keep CLI flags `--mission sgc_uat` intact!); drop `— Greybox` from `goauld_infiltration` HUD/Lobby display title.
- **Explicit Non-Goals:** Do NOT alter combat damage tables, AI patrol logic, 3D PBR assets, or Ha'tak stage counts yet.
- **Mandatory Verification:**
  - Add regression tests verifying offworld GDO opens closed `home_world` Iris, post-await Iris closure blocks transit cleanly, and single `[E]` on `DialPhase.COMPLETE` prompts rather than instant-aborting.
  - Run `flock /tmp/tdc-godot-network-tests.lock python3 tools/run_godot_tests.py --profile full --timeout 180`, `python3 -m unittest discover -s tools/tests -v`, and `DISPLAY=:0` screenshots of Lobby (`1280×720`), SGC Control Room, and SGC Consoles.
- **Exit Gate:** Zero automated failures; visual check confirms clean Travel HUD and Lobby Mutators; Human UAT sign-off marked `Pending D-011`.

---

## Sprint 49 — Combat Integrity, Softlock Repairs, Discovery & Sightline Fixes (Phase B)

- **Prerequisite:** Sprint 48 merged to `main`.
- **Primary Objective:** Eliminate all remaining gameplay softlocks (`TECH-05`..`12`), stop through-wall objective spoilers, and fix `Alpha Site` & `Offworld Village` first-minute immersion/sightline bugs.
- **Targeted Changes:**
  1. **`TECH-06` & `TECH-07` (`SGC Defense` Softlocks):**
     - `client/scripts/props/LabDataPatchDrive.gd`: attach `carrier.health_component.died` & `multiplayer.peer_disconnected` -> `reset_patch()`, enforce server-side pickup distance (`<= 3.5 m`), and push late-join ROM status snapshot.
     - `client/scripts/world/WaveManager.gd`: increment `enemies_alive` only if `not is_iris_repaired` (`L334/389`); clear `is_intermission`/`sequence_active`/`pending_column_spawns` inside `trigger_climax_incursion()` (`L553`); route snapshot via `SGCNetworkManager.mission_rpc` (`L604`) and replicate `is_buffer_corrupted`.
  2. **`TECH-08`, `TECH-09`, `TECH-10` & `TECH-05` (Combat & AI):**
     - `client/scripts/entities/HealthComponent.gd` (`L128-160`): allow `"bullet"`, `"plasma"`, `"explosion"`, and `"zat_vaporize"` damage to finish `is_downed` operatives (`bleedout` bypass), and clear `is_stunned = false` in `revive()`.
     - `client/scripts/entities/JaffaAI.gd` (`L1988-2086`): add range/LOS/target-alive exit checks out of `_process_melee`, attach burst/flash `OmniLight3D` nodes under `MissionWorld.of(self)` instead of `get_tree().root`, and add `"authority"` to FX RPCs.
     - `client/scripts/entities/PlayerController3D.gd`: reconcile `consume_shot` / knife cooldown cleanly on server and evaluate directional dot product for `is_protected_by_cover()`.
     - `client/scripts/world/MissionSession.gd` (`L133-141`): require `!is_dead` on away operatives before closing mission prematurely on SGC teammate return (`TECH-05`).
  3. **`TECH-12` & Objective Spoilers / Vista Orientation:**
     - `client/scripts/level/ModularDoor.gd` (`L88`): ignore corpses (`collision_layer == 64` / `State.DEAD`) in `_has_nearby_npc`.
     - `client/scripts/props/TransportRings.gd` (`L144-189`): reset surviving ring to `RingState.INACTIVE` if partner disappears mid-transport.
     - `client/scripts/entities/GoauldPersonalShield.gd`: send late/simultaneous join snapshot after peer enters `mission_ready_peers`.
     - `client/scripts/mission/MissionObjectives.gd` (`L265`): remove global `no_depth_test = true` through-wall beacons (show beacon only when within `<= 8 m` / direct LOS or switch to diegetic room/sector radio cues).
     - `client/resources/levels/alpha_site_rescue.tres`: rotate/position `cmd_observation` so its window faces exterior unobstructed space (re-enabling `ExteriorVista` legitimately without `sanitize_exterior_vistas` hiding it!), and add bunker/wall visual cover in `OffworldVillageMission` / `offworld_village` spawn plaza (`08`) so patrols do not spot players on spawn frame 0 (plus offset/de-overlap AI `Label3D` nametags).
     - Also tune `goauld_infiltration.tres`: set `airman_support = false` (or raise patrol count to `8–10`) so stealth infiltration has genuine stakes.
- **Mandatory Verification:** Run full Godot suite (`176`+), unit tests, plus new regression tests covering downed bullet lethality, melee exit, Lab ROM carrier death drop, corpse door clearing, and `ALPHA_VISTA_VISIBLE == true` capture verification in `Alpha Site Rescue`.

---

## Sprint 50 — Visual Coherence, Lighting (`V3`), Character Silhouettes & Core Audio (Phase C)

- **Prerequisite:** Sprint 49 merged; inspect `ART_DIRECTION_AND_ENVIRONMENT_AUDIT.md`, `MATERIAL_AND_TEXTURE_PIPELINE.md`, `ASSET_ACQUISITION_QUEUE.md`, `ASSET_GENERATION_BACKLOG.md`, `CHARACTER_ANIMATION_AND_AUDIO_AUDIT.md`.
- **Primary Objective:** Eliminate untextured brown clay modular kits, capsule NPC (`Lt. Vance`), floating box epaulets, alpha-stripping packer blocker, and shared/missing firearm & door audio.
- **Targeted Changes:**
  1. **Pipeline Upgrades (`MAT-01`, `MAT-02`):**
     - `client/scripts/assets/pack_model_glb.gd`: add optional `preserve_alpha` (`FORMAT_RGBA8`) + `alpha_scissor` material flag without breaking opaque assets.
     - Add lightweight `ReflectionProbe` boxes in `GateRoom.tscn` + `ModularMission.gd` chambers and wire `LevelVisualTheme.lighting` (`V3` amber sconces, reduced white ambient `0.5`, `goauld-visual-brief.md:126`), enabling selective non-zero `metallic` on bronze/gold/firearm surfaces without turning dark.
  2. **Environment & Prop Materials (`GEN-01`, `GEN-02`, `ACQ-01/02/04`):**
     - Integrate free CC0 PBR material sets (`Poly Haven` / `ambientCG` — `stone_wall`, `metal`, `corrugated_iron`, `concrete_wall_005`) for `goauld` theme (`wall`, `floor`, `ceiling`, `door_frame` — fixing `G-1` `decoration_slots` naming mismatch in `LevelThemeResolver` + `theme_kit.py`), SGC blast doors (`02`), and high-DPI UI screens/signage on Control Room DHD/Iris/Shutter consoles (`03`).
     - Upgrade `AlphaSiteObservationVista.tscn` with alpha-cutout branch cards (`GEN-04`) once `MAT-01` is proved.
  3. **Characters (`Lt. Vance`, `Jaffa`, `SGC Suit` Tint Fix):**
     - Replace `MissionSurvivor` pill capsule mesh (`client/scripts/entities/MissionSurvivor.gd` + scene) with `SGCHumanRig` + `sgc_civilian_head.glb` / Tau'ri uniform (`Lt. Vance` now reads as a real human officer!).
     - Replace floating yellow `BoxMesh` Jaffa shoulder blocks (`JaffaGuardArmour.gd`) with contoured bronze/gold pauldron armor meshes + repair `SGCSquadVisual.gd` (`MAT-07` masks so Heavy/Recon/Tech/Airmen do not tint bare skin/patches neon green).
  4. **Audio Pass (`GEN-07`):**
     - Assign distinct suppressed shot SFX (`res://audio/sfx_mp5sd.wav`) to `WeaponMP5.gd` and punchy 9mm crack (`res://audio/sfx_m9.wav`) to `WeaponM9.gd`.
     - Add footstep audio hooks in `PlayerController3D.gd`, open/close sound in `ModularDoor.gd`, and quiet ambient bed loops (`SGC`, `Ha'tak`, `Offworld`) controllable via HUD SFX/Volume sliders.
- **Mandatory Verification:** `asset_work_order.py --require-ready` & `asset_intake.py` + `gltf-validator` on every modified/new `.glb`, `sync_asset_credits.py --check`, full Godot tests, and `DISPLAY=:0` Vulkan Forward+ capture suite (`1280×720` FPS/VRAM deltas vs `1b02db9` baseline).

---

## Sprint 51 — Unified AI & Human `.tres` Authoring Pipeline (Phase D)

- **Prerequisite:** Sprint 50 merged; inspect `HUMAN_AUTHORING_AUDIT.md`, `AI_AUTHORING_ARCHITECTURE.md`.
- **Primary Objective:** Bring mission logic, themes, vista safety, and topology tooling into the shared `.tres` authoring contract (`D-001` / `D-006`).
- **Targeted Changes:**
  1. **Unify CLI `plan` & `apply` Schemas (`AUTH-AI1`, `AUTH-AI4`):** update `LevelPlanner.gd` to accept `preset_id` (alias `kind`) and `from`/`to` (alias `a`/`b`), fix `plan` returning `ok: true` & writing `.tres` when `requirements.ok == false`, and add pre-prune checks so asymmetric `Room16`/`Room13` loops never stall >5s in GDScript backtracking.
  2. **Declarative `MissionAuthoringSpec` CLI (`AUTH-AI2`):** add `mission inspect`, `mission validate`, and `mission apply` subcommands on `tools/level_authoring.py` reading/writing native `MissionDefinition.tres` resources directly. Enforce: all objective/patrol/trigger rooms/markers exist in the paired `LevelLayout`, `security_id` triggers match lock topology, zero starting patrol LOS reaches the player spawn (`spawn_safety`), and zero `ExteriorVista` cones collide with neighboring modules (`vista_clearance`).
  3. **Upgrade Godot `Modular Map Editor` (`AUTH-H1`–`AUTH-H5`):** add `Theme / Zone` dropdowns (`toolbar.gd`/`room_controls.gd`), a docked `Topology Check` button, and a read/edit `Mission Summary` tab referencing the paired `MissionDefinition.tres` without breaking layout Undo/Redo or round-trip CLI edits.
  4. **Repo Docs & Hygiene Cleanup:** fix duplicate `D-019` decision ID in `docs/DECISIONS.md`, cleanly archive `alignment-app/` or reconnect CI if kept, remove untracked root `beretta-m9.zip` into external Downloads/staging (`AGENTS.md`), and refresh `GDD.md`/`ARCHITECTURE.md`.
- **Mandatory Verification:** `python3 -m unittest discover -s tools/tests -v` (new planner/mission authoring tests), round-trip proof (AI `plan -> mission apply` -> Godot Editor load/edit/save -> CLI `validate`), full Godot suites.

---

## Sprint 52 — Flagship `Operation Ha'tak Strike` Overhaul & Village PBR (Phase E)

- **Prerequisite:** Sprints 48–51 merged (`MissionAuthoringSpec` CLI + Goa'uld PBR + `V3` lighting ready).
- **Primary Objective:** Transform `Operation Ha'tak Strike` Stages 1–3 and `offworld_village` from sparse prototypes into the game's definitive co-op showcase.
- **Targeted Changes:**
  1. **Stage 1 Outpost Code Consequence & Tight Stealth (`goauld_infiltration.tres`):** tune Stage 1 (`8–10` layered Jaffa, `airman_support = false`), replicate a campaign flag (`ring_codes_recovered: bool`) onto `CampaignManager` (`TECH-11` fixed: per-player merge + `throwing_knives_count` + primary/secondary IDs + max HP cap).
  2. **Stage 2 Ha'tak Ring Breach (`goauld_mothership_boarding.tres`):** raise population from `2` Jaffa -> `8–10` escalating patrols (`Guard`, `Shock`, `Grenadier`, `Horus`), wire Ring Security Alarm Console -> `MissionEvents` (`alarm_raised` locks shortcut or triggers Ring reinforcement waves!), and honor Stage 1 `ring_codes_recovered` (`unlocked security bypass` vs `breach defense firefight`).
  3. **Stage 3 Bridge & Reactor Core (`goauld_mothership_objective.tres`):** raise population from `4` Jaffa -> `12+` layered defenders culminating in **Goa'uld Lord (Personal Shield + Kara Kesh) & Horus First Prime** guarding Pel'tac Helm; wire Reactor Sabotage + Helm Override -> genuine **shipboard red-alert klaxon + 180s timed extraction dash back to Transport Rings/Gate** (`EV-2` timer + lighting shift).
  4. **Ha'tak Starfield + Village PBR Polish (`GEN-05`, `ACQ-03`):** replace solid purple rectangle nebula (`sprint34/01,03`) with procedural equirectangular starfield/nebula sky (`WorldEnvironment`), texture exterior Ha'tak pyramid superstructure with hull panels/engine lights, and apply `ACQ-03` CC0 stone/wood/cobble textures across `offworld_village`.
- **Mandatory Verification:** Full Godot suite (`--profile full`), two-world `world_cost.gd` GPU FPS/VRAM audit, and end-to-end automated 3-stage campaign progression & carryover test (`--mission campaign_operation`).

---

## Sprint 53 — Human Co-op Playtest, Balance Calibration & Milestone Sign-Off (Phase F)

- **Prerequisite:** Sprint 52 complete.
- **Primary Objective:** Conduct real multi-PC human playtesting (`HUMAN_PLAYTEST_PLAN.md`), calibrate difficulty/weapon TTK/pacing from live feedback, confirm clean release export (`GateRoom` + `Campaign` + `Credits`), and record explicit Owner `D-011` acceptance verdicts.
- **Execution Scope:**
  - Execute Test Cases A–D across Host + Client(s), capturing `HUMAN_PLAYTEST_PLAN.md` scores and issue notes.
  - Tune numeric damage/health/patrol/timer parameters only as dictated by human playtest notes (`MissionDifficulty`, `Weapon*`, patrol speeds).
  - Run final clean release export smoke test + `python3 tools/run_godot_tests.py --profile full --timeout 240` + `sync_asset_credits.py --check`.
- **Exit Gate:** Owner written acceptance in `docs/reviews/` approving the flagship vertical slice (`Operation Ha'tak Strike` + `Alpha Site Rescue` + `SGC Defense`) before scoping Phase 2 factions (`Asgard`/`Tok'ra`).
