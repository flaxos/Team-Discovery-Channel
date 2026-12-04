# Post-Sprint 47 Roadmap (`Sprint 48+`)

> **Guiding Thesis:** Do **not** add new enemy factions (`Asgard`, `Tok'ra`, `Replicator` waves), new maps, or extra game modes until the core loop, authoring feedback loop, lighting/PBR coherence, and flagship `Operation Ha'tak Strike` + `Alpha Site` experience meet the gold vertical-slice bar.

---

## 1. Five Highest-Impact Changes (Ranked by Leverage)

| Rank | Change | Why Highest Leverage | Target Sprints |
|---|---|---|---|
| **1** | **Unblock Core Loop & Gate Co-op Integrity (`TECH-01`..`04` + Lobby Cure)** | Fixes broken offworld GDO -> SGC Iris opening, prevents single-tap `[E]` mission aborts & `3.1 m` console collisions, removes `"WAVE 1/3"` Travel leaks & `1280×720` HUD overlaps, hides UAT clutter, and surfaces the already-implemented Mutators + Seed UI in Lobby. Instant 10× UX uplift on existing code. | **Sprint 48** |
| **2** | **Restore Tactical Tension: Combat Fixes + Remove Wallhack Beacons + Sightline Safety** | Fixes downed gunfire immunity, Jaffa melee freezes, Lab ROM carrier softlocks, WaveManager Iris lockups, disables `no_depth_test` through-wall objective spoilers so recon actually matters, rotates `Alpha Site`'s observation window outward (`ExteriorVista`), and stops instant spawn alerts (`offworld_village`). | **Sprint 49** |
| **3** | **Close the Visual & Audio Immersion Gap (Lighting `V3`, Goa'uld PBR, Human Vance/Jaffa, Audio)** | Adds `ReflectionProbe` + `V3` amber lighting so PBR metals shine instead of flat clay; skins `goauld` corridors/chambers & `offworld_village` with CC0 basalt/bronze PBR + crisp trim; replaces `Lt. Vance` pill & yellow box epaulets with rigged humans/pauldrons; upgrades `pack_model_glb` alpha support; gives `MP5-SD` suppressed audio, `M9` distinct fire, footsteps, `ModularDoor` SFX, and base ambience. | **Sprint 50** |
| **4** | **Converge Human + AI Authoring Pipeline (`.tres` Mission CLI + Editor + Safety Gate)** | Eliminates schema mismatch (`plan` vs `apply`), stops silent invalid-requirement saves & asymmetric loop hangs, adds declarative `MissionAuthoringSpec` CLI (`inspect`/`validate`/`apply` on `MissionDefinition.tres`) + `ExteriorVista`/spawn-LOS gates, and exposes Themes/Topology cleanly in Godot's `Modular Map Editor`. Scales future content ×5 safely. | **Sprint 51** |
| **5** | **Deliver Flagship `Operation Ha'tak Strike` + Starfield + Carryover + Human Playtest (`D-011`)** | Turns empty 2-Jaffa Stage 2 and 4-Jaffa Stage 3 into escalating boarding/reactor/bridge/alarm extraction scenarios with working Stage 1 code consequence, complete carryover, real procedural starfield (`GEN-05`), and full two-player human co-op sign-off before any franchise expansion. | **Sprint 52–53** |

---

## 2. Dependency-Aware Phased Sequence (`Sprints 48–53`)

```text
  [Phase A: Sprint 48] Playability & Gate/Lobby Polish (TECH-01..04, Mutator/Seed UI)
         |
         v
  [Phase B: Sprint 49] Combat, AI, Softlocks & Discovery Safety (TECH-05..12, no-wallhack beacons, Alpha vista turn, Village spawn cover)
         |
         +---------------------------+
         v                           v
  [Phase C: Sprint 50]         [Phase D: Sprint 51]
  Visuals, Probes,             Unified AI+Human Authoring
  Goa'uld PBR, Human Vance,    (Schema unify, MissionAuthoringSpec CLI,
  Alpha Foliage & Audio         Vista/Spawn-LOS validators, Editor panels)
         \                           /
          \                         /
           v                       v
  [Phase E: Sprint 52] Flagship Reference Overhaul (`Operation Ha'tak Strike` Stages 2-3 + Starfield + Carryover + Village PBR)
         |
         v
  [Phase F: Sprint 53] Two-Player Human Playtest Sign-Off (`HUMAN_PLAYTEST_PLAN.md`, Performance & Documentation Sync)
```

---

## 3. Explicit Scope Boundaries & Non-Goals (Until Sprint 54+)

- **HOLD:** `Asgard`, `Tok'ra`, and `Replicator` faction enemies/architecture (`client/resources/level_themes/{asgard,tokra,replicator}.tres` stay flagged `neutral` fallback until Phase E passes human acceptance).
- **HOLD:** Level 25 SGC expansion or competitive PvP modes.
- **CLEANUP / ARCHIVE:** Remove untracked root `beretta-m9.zip` into external Downloads/staging (`AGENTS.md`), fix duplicate `D-019` ID in `docs/DECISIONS.md`, archive dormant `alignment-app/` / empty `docs/generated/` cleanly, and reconcile `GDD.md`/`ARCHITECTURE.md` with reality after Sprint 48–51 stabilize contracts.
- **COMMERCIAL/IP GATE:** Any decision to shift toward commercial release requires explicit owner verdict on franchise re-skinning (`PRODUCT_DECISIONS_REQUIRED.md`).
