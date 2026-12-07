# Sprint 63: Dual-Use Death Glider Intake & Docked Hangar Sabotage

**Date:** 7 December 2026
**Branch:** `feat/sprint63-death-glider` (off `main` `53f4b24`)
**Asset Status Ledger:**
- **Sourcing:** `integrated` (`community_first_generated_gap`; community listings rejected under NC / untextured-STL gates — owner download card retained below for optional future replacement)
- **Technical integration:** `passed` (`tools/asset_work_order.py --require-ready`, `tools/asset_intake.py`, Khronos `gltf-validator` 0 errors / 0 warnings, `tools/sync_asset_credits.py --check`, `test_sprint63_death_glider_prop` + regression suites)
- **Owner art acceptance:** `art pending` (owner visual review of [`death_glider.glb`](../../client/assets/vehicles/death_glider.glb) and [`DeathGliderProp.tscn`](../../client/scenes/props/DeathGliderProp.tscn) inside [`Room19GliderBay`](../../client/scenes/level/modules/Room19GliderBay.tscn))

---

## Community Acquisition & Owner Download Card

Public Sketchfab v3 API and web searches found no free, textured, commercial/redistribution-compatible (`CC0` / `CC BY` / `CC BY-SA`) Death Glider model:

| Candidate | Platform / ID | Licence | Decision & Evidence |
|---|---|---|---|
| `Inspired by Stargate SG-1: Goa'uld Death Glider` (`ska-ara`) | Sketchfab `814874dcf1334df38727c2132454787d` (11,783 faces) | `CC BY-NC-SA 4.0` | Rejected — `NC` non-commercial restriction fails repository licence gate (`community-asset-playbook.md`). |
| `Stargate SG1 - Death Glider (OldModel )` (`ska-ara`) | Sketchfab `b3cc0a0fedba44a9b7e25aa685680685` (10,714 faces) | `CC BY-NC-SA 4.0` | Rejected — `NC` restriction fails licence gate. |
| `Death Glider from Stargate` (`taichl`) | Thingiverse `thing:4293847` / Printables `30237` | `CC BY` | Rejected for runtime intake — multi-part 3D-printable STL kit lacking UVs, PBR textures, and game LOD topology. |
| `Low-poly Death Glider` (`Alex2244`) | Thingiverse `thing:4948361` | `CC BY-NC` | Rejected — `NC` clause + game-derived geometry. |

### Owner Download Card (Optional Community Art Replacement)

```text
Asset / sprint / role: Goa'uld Death Glider / Sprint 63 & Sprint 64 / Hangar sabotage prop & air-raid gunship
Exact creator listing and creator: Death Glider from Stargate by Martin Taichl (https://www.thingiverse.com/thing:4293847) or Sketchfab CC BY commission
Observed licence + archive/redistribution evidence still needed: taichl STLs carry CC BY but require full UV/retopology/texture authoring; Ska-Ara Sketchfab listings require direct creator CC BY grant waiving NC-SA
Why selected / rejected alternatives / fidelity limitations: Authoritative original Blender 4.2.23 LTS GLB generated via tools/author_death_glider.py satisfies all LOD, socket, UV, ORM, and licence requirements immediately
Download format, texture resolution, required archive components: Binary .glb or .blend/.fbx with <= 18k tris LOD0, <= 5.5k tris LOD1, and 1K lossless PNG albedo/normal/ORM/emission
Cost / account requirement / supported download route attempted: Sketchfab API queried (non-NC filter returned 0 Death Glider hits); no paid purchase authorized
Suggested owner location: ~/Downloads/<archive>.zip
Agent staging copy: /tmp/tdc-asset-intake/death_glider/
Unblocked work to continue: Completed canonical death_glider.glb, DeathGliderProp, cargo_hangar fitting, and Sprint 63 multiplayer/regression checks; Sprint 64 flying AI can reuse this GLB directly
```

---

## Asset Measurements & Intake Summary

- **Schema Update:** Widened [`asset-work-order.schema.json`](../assets/asset-work-order.schema.json) `sprint_id` regex to `^AS(0[7-9]|[12][0-9]|3[0-5]|6[1-8])$` (`AS61`–`AS68`).
- **Generator:** [`tools/author_death_glider.py`](../../tools/author_death_glider.py) (Blender 4.2.23 LTS + NumPy/Pillow 1024² lossless RGB8 maps).
- **Prepared File:** [`client/assets/vehicles/death_glider.glb`](../../client/assets/vehicles/death_glider.glb) (`4,105,348` bytes, `sha256: 7bb29242a16d4420f1ff9ef8d4bb7305f15b838472608c7d8773861e2d7bc56b`).
- **Meshes & Budgets:**
  - `GliderHull_LOD0`: `2,724` triangles (`1,952` vertices, budget `<= 18,000`)
  - `GliderHull_LOD1`: `784` triangles (`729` vertices, budget `<= 5,500`)
  - Shared PBR materials: `1` (`GoauldGliderHull`, opaque, `double_sided: false`), `4` embedded `image/png` textures (`albedo`, `normal` OpenGL tangent-space, `orm` R=AO/G=Roughness/B=Metallic, `emission`).
- **Measured Envelope:** `8.50 m × 2.35 m × 5.20 m` (`min: [-4.25, 0.0, -2.60]`, `max: [4.25, 2.35, 2.60]`), enclosing comfortably within `Room19GliderBay` `cargo` (`12.0 × 11.5 × 10.0 m`) and `glider_bay_0..2` (`9.0 × 5.0 × 7.0 m`).
- **Sockets (`local` metres, `+Y` up, `-Z` forward):**
  - `CanopyCore`: `(0.0, 1.55, -0.35)`
  - `MuzzleLeft`: `(-1.35, 0.42, -2.25)`
  - `MuzzleRight`: `(1.35, 0.42, -2.25)`
  - `ThrusterLeft`: `(-0.95, 0.78, 2.35)`
  - `ThrusterRight`: `(0.95, 0.78, 2.35)`
  - `C4Mount`: `(0.0, 0.72, -1.55)`
- **Headless Instantiation & Sharing (`test_sprint63_death_glider_prop`):** Cold load `67.69 ms`, cached second instance `0.30 ms` sharing `GliderHull_LOD0` and `GliderHull_LOD1` `ArrayMesh` + mipmapped `D-015` matte (`metallic = 0.0`) material.
- **Validation Reports:** [`work-order.json`](../assets/intake/death_glider/work-order.json), [`baseline.json`](../assets/intake/death_glider/baseline.json), [`intake-report.json`](../assets/intake/death_glider/intake-report.json), [`gltf-validator.json`](../assets/intake/death_glider/gltf-validator.json) (`0 errors, 0 warnings`), and [`ATTRIBUTIONS.md`](../../credits/ATTRIBUTIONS.md) (`sync_asset_credits.py --check` passing with 43 exported entries).

---

## Runtime Prop & Hangar Sabotage Verification

- [`DeathGliderProp.gd`](../../client/scripts/props/DeathGliderProp.gd), [`DeathGliderSabotageTarget.gd`](../../client/scripts/props/DeathGliderSabotageTarget.gd), and [`DeathGliderProp.tscn`](../../client/scenes/props/DeathGliderProp.tscn) expose:
  - `GliderHull_LOD0` / `GliderHull_LOD1` runtime toggling (`set_lod_mode(bool)`), socket accessors (`get_socket`, `get_socket_global_position`), and automatic `FallbackVisual` preservation if the GLB fails to load.
  - Three `"cover"`-grouped `StaticBody3D` colliders (`HullCollision`, `WingCoverLeft`, `WingCoverRight`).
  - Server-authoritative C4 sabotage state machine (`INTACT -> ARMED -> SCUTTLED`), proximity/aim forwarding from `C4Mount`, timed detonation with `C4Satchel.show_burst` + `noise_listeners` alert + charred visual/damage state + `MissionObjectives` / `MissionEvents` integration, reset support, and late-joiner `request_snapshot` sync.
- [`cargo_hangar.tres`](../../client/resources/room_presets/cargo_hangar.tres) mounts `DeathGliderProp.tscn` on `vehicle_clearance` (`anchor = &"cargo"`, clear `cargo_right` offset at `18.2, 0, 20`) cleanly across both `Room16HangarShell` and `Room19GliderBay`.
