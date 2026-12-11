# SGC rebuild — implementation and acceptance

Reviewed 11 December 2026 against `9c4d31b`, using the owner's
`/home/flax/TDC_SGC_REBUILD_PLAN.md`. The owner requested review **and
implementation**, then approved that revision, a new branch in this checkout,
and the restrained concrete/steel and warm command direction. The source plan's
copy-paste A0 handoff is a proposed delegation brief, not a replacement for that
request. Preserve the co-op work, existing UID files, native map and mechanics.
The owner subsequently requested commit and PR delivery. A merge, second
checkout or speculative annex is not part of this task.

## Review findings

1. **Keep the 26-region, 31-connection graph.** The native SGC resource is an
   `SGCMapDefinition`, not the modular kit's `LevelLayout`. Discover the shared
   CLI before using it, but do not run a modular layout transaction against
   `sgc.tres`. Use its native slot/visual contract. No rebake is needed for
   cosmetic changes; a collision/navigation change would require the documented
   bake without `--reset-layout`.
2. **Reuse before acquisition.** The map already has 802 saved slots: 237
   material assignments, 31 visual replacements and 534 placeholders. Existing
   concrete, floor, tread, wood, conduit, fixture, microscope, storage and CRT
   assets provide the first comparison. A placeholder status does not establish
   that a slot is visibly unfinished: runtime styles already supply materials.
3. **Material edits have two consumers.** Explicit slot materials win over the
   runtime style material in `SGCMap._box()`. `_ready()` also applies hard-coded
   tints to duplicated materials. Editing only the resource palette cannot
   produce a consistent reskin. Retain the existing fallback and shared maps.
4. **Warm command needs a surface distinction.** Briefing currently uses the
   concrete floor maps and the office floor inherits wood through its style.
   Keep wood on furniture and introduce a shared matte command floor treatment.
   Keep the earlier owner-requested lighting visibility; improve colour and
   local contrast before lowering global illumination. Sprint 53 explicitly
   checks region light energy and ambient visibility.
5. **Existing screenshots are insufficient.** `sgc_visual_review.gd` loads
   Defense directly, freezes its process and uses a free camera. It lacks an
   office view, lift view, complete normal/alarm pairs, timing metadata and a
   continuous player-camera walk. Retain useful historical angles, but capture
   fresh UAT evidence and label free-camera versus production-camera evidence.
6. **The console already has state.** Keep `SGCDialingConsole`,
   `CRTScreenCenter/StatusReadout`, both light nodes, script, interaction area,
   transforms and RPC behavior. A housing/CRT reskin must keep text readable and
   must not become a new interaction system.
7. **Bounds must distinguish sources.** Saved slots provide local dimensions;
   they do not store runtime world transforms. Source dimensions below are
   accurate to the saved resource, but require a runtime dump before declaring
   an external work order ready. Historical review coordinates are not current
   measurements: the briefing table has moved since Sprint 17.
8. **Use explicit SGC work-order IDs.** At the reviewed baseline the schema
   accepted AS07–35 and AS61–68 only. This implementation adds SGC-A0–A5 and
   explicit native-resource encoding, with validation/regression coverage.
   Three measured requests now record wall, console and command-floor delivery.
   Native fitted scenes are not represented as a completed GLB intake.

## Reference log

Links are research only. Do not commit photographs or copy their logos/UI into
game textures. Source relationships do not establish exact fictional adjacency.

| Source checked | What it establishes | Confidence / use |
| --- | --- | --- |
| [July 2002 first-hand set visit](https://www.rdanderson.com/stargate/features/articles/2002-07-setday1.htm) | Upstairs briefing, command office, lower control and stair relationship | High for the production stack; no measured dimensions |
| [Stage 5 reference index](https://www.rdanderson.com/stargate/locations/index.htm#studio) and the source plan's named `215-*.jpg` views | Gate/ramp, desk, instrument and industrial-bay visual studies | Visual comparison; not texture/mesh permission |
| [Poly Haven licence](https://polyhaven.com/license) | Publisher describes its own assets as CC0 | Reuse credited assets; audit any new exact listing/archive separately |
| [ambientCG licence](https://docs.ambientcg.com/license/) | Publisher's CC0 asset policy | Exact Carpet 001 archive selected after the Carpet 004 camera trial; intake records below |

The plan's transcript floor numbers, RPG-derived placement, Hudolin timestamps
and Continuum walk remain leads, not newly verified facts. No topology change
depends on them. L27 watch and L28 gate diagnostics are TDC annex labels. L25 and
new hangars/annexes remain outside the rebuild.

## A0 inventory and protected envelopes

Source snapshot: `build/sgc-rebuild/a0/source-inventory.json`. It is disposable
evidence derived from the native resource, not a second editable map. Initial
map SHA-256: `89d1abe26ff2c08a851f8dc79da6d5b648aea2dc12ddfee1d878718f15c7a334`.
Initial navigation SHA-256:
`d157c07fc61400ac67e32a48fb8e4402849898adab12a94665a07a407284493c`.

Runtime discovery builds 776 slots from the 802 retained saved records; 26
legacy stair-enclosure entries are not built and remain untouched. All built
IDs/dimensions and protected transforms match the baseline. The 16 newly dressed
non-solid light housings follow the existing ceiling-fit branch; their cosmetic
position changes are explicitly listed in the generated geometry receipt.

| Decision | Live slot / scene branch | Saved dimensions in metres | Work / invariant |
| --- | --- | --- | --- |
| KEEP | `Stargate`, `SGCGateTrim`, gate platform/ramp | Existing ring/aperture and meshes | Gate mechanisms, seven chevrons, iris, emitter pivots, collision and staging envelope |
| RESKIN | `GATE_ROOMWall0_-12.0_0.0` | 24 × 12 × 0.3 | Compare neutral concrete at current 4 m repeat before geometry |
| RESKIN | `GATE_ROOMWall2_-22.0_0.0` / matching Wall3 | 0.3 × 12 × 24.2 | Recessed bay study, both visible faces within existing hull |
| RESKIN | `GATE_ROOMFloor` | 24 × 0.3 × 30 | Existing 2 m floor repeat, seam and ramp readability |
| RESKIN | `AtriumRearPier-9.5`, `AtriumRearPier9.5` | 5 × 12 × 0.4 each | Concrete relief and dark edges, no observation obstruction |
| RESKIN | `AtriumRearHeader` | 14 × 2.7 × 0.4 | Frame stacked observation rooms, retain aperture |
| KEEP / RESKIN | `ControlFrontBase` | 14 × 2.2 × 0.4 | Sealed sill; no walk portal through glass |
| RESKIN | `ControlFrontHeader` | 14 × 0.7 × 0.4 | Fitted reveal and original collision |
| RESKIN | `ControlWindowPost-6.5` / `ControlWindowPost6.5` | 1 × 2.4 × 0.4 each | Dark framed edge, both shutters remain clear |
| REPLACE VISUAL | `Level28Complex/ControlRoomMezzanine/SGCDialingConsole` | Desk 2.6 × 0.9 × 1.2 at local Y 0.45 | Original shallow housing, retain all script-facing nodes and status text |
| KEEP | `DialingConsole1`, `DialingConsole3` | 2 × 1 × 1; 2.2 × 1 × 1.2 | Existing interaction/collision, optional matching cosmetic casing |
| KEEP / DRESS | `Level27Complex/BriefingRoom/ConferenceTable` | 2.4 × 0.8 × 5.5, centre (1.15, 5.9, 15) | Six chairs, wood map, cover/fade and aisles retained |
| KEEP / DRESS | `Level27Complex/GeneralsOffice/HammondsDesk` | 2.8 × 0.8 × 1.6, centre (14, 5.9, 15) | Phone and defense terminal reachable, warm desk silhouette |
| RESKIN | `GENERALS_OFFICEFloor` | 12 × 0.3 × 14 | Shared matte charcoal command floor; furniture retains wood |
| RESKIN | `EAST_CORRIDORFloor` | 9 × 0.3 × 10 | Route and threshold readable, no geometry change |
| KEEP / EXTEND REUSE | `GATE_ROOMServiceConduit` | 0.12 × 0.12 × 29 | Fit existing conduit family within slot; no loose cables |
| KEEP / EXTEND REUSE | `EAST_CORRIDORServiceConduit` | 0.12 × 0.12 × 9 | Same family, all portal and camera envelopes clear |
| KEEP | `StagingBench0`, `StagingBench1` | 3.5 × 0.7 × 0.6 each | Existing fitted workbench; sparse supplies only |
| KEEP | `ServiceCabinet` | 1.2 × 2 × 1.2 | Existing steel and original cover collider |
| KEEP | `SECURITY_STATION` CCTV, lab microscope, armory rack, medical cases | Existing fitted wrappers | Reuse measured intake; label functions at the doorway |
| DEFER | New rover, lab cluster, proper infirmary, hangar, L25 | No approved slots/graph | No new gameplay, room graph or implied medical mechanic |

Room elevations are 28 → 0 m, Ops → 1.5 m, 27 → 5.5 m, 26 → 11 m.
These are game coordinates, not physical depth measurements of the real set.

```mermaid
flowchart LR
  staging["26 Staging"] --- support["26 Support lobby"]
  support ---|lift| command["27 Lift lobby"]
  command --- upper["27 Upper corridor"]
  upper --- office["27 Office"] --- briefing["27 Briefing"]
  briefing --- watch["27 Operations watch"]
  briefing ---|spiral| ops["28 Raised Ops"]
  ops --- connector["28 Side connector"] --- lift["28 Lift lobby"]
  command ---|lift| lift
  lift --- east["28 East approach"] --- gate["28 Gate chamber"]
  gate --- west["28 West return loop"] --- fallback["28 Fallback / connector"]
  fallback --- round["28 Round hallway"] --- lift
```

This is a route summary, not an exhaustive edge list or scale plan. The saved
31 connections remain authoritative, including the support/service loop and
service stairs omitted from this small diagram.

## Bounded implementation sequence

### A0 — source and fresh baseline

- [x] Review contracts, branch/status, source slot and route inventory.
- [x] Owner approves `9c4d31b`, new local branch and the first visual direction.
- [x] Waited for the existing co-op runner to terminate before switching branch
  or launching Godot. Its eight-suite focused matrix passed; the checkout then
  moved to the approved local `codex/sgc-rebuild` branch.
- [x] Discovered `python3 tools/level_authoring.py catalogue --summary`; output
  is under `build/sgc-rebuild/a0/`. Native SGC slots were inspected separately
  because the shared modular CLI does not author `SGCMapDefinition`.
- [x] Recorded runtime slot dimensions/transforms, regions/connections and
  settings in the baseline/candidate capture manifests. Real installed visual
  envelopes and original colliders are checked by the rebuild fixture.
- [x] Captured fresh fixed-camera normal/alert baseline and uninterrupted UAT
  operative-camera baseline. Both normal/alert baseline routes also have
  physical traces and timing data; normal/alert candidate movies are recorded.

### A1 — gate, Ops, briefing

First compare corrected existing concrete/steel/floor at 4/0.5/2 m repeats.
Then apply one shared fitted architectural relief family, one original shallow
console casing and restrained paper/tray dressing. Reuse fixtures/conduits and
wood. Keep additions to three shared materials, one shared trim treatment,
five repeated prop families and one hero console. Record any measured exception.
The first material comparison reused shipped maps. A camera-tested Carpet 004
trial was rejected for its high-contrast diamonds; the quieter public CC0
Carpet 001 source supplies the final command floor. Production-photo pixels
are not asset inputs.

### A2 — corridors and lift

Reuse the accepted relief and lighting language outward on east/west routes,
door jambs, lift approach and service stairs. Place wayfinding at decision points
at player height, not in the centre of passages. Preserve lift buttons, queues,
landing gates, headroom and both perimeter routes.

### A3 — working rooms

Reuse the existing lab microscope, armory storage, watch CRTs, office furniture,
staging workbenches and medical/supply wrappers. Add sparse original paper,
labels and task-light silhouettes where the room function is unclear at the
door. Keep all objective and cover anchors. Medical remains cosmetic.

### A4 — placement decision

**Deferred by design.** No documented route problem presently justifies a
graph redesign. A later proposal requires an annotated graph, walk-time
comparison and owner approval before changing protected IDs/anchors.

### A5 — technical and human acceptance

Require focused and full tests, Linux release/PCK and fallback smoke, credits,
texture budgets and normal/alert cost comparison. A human solo walk and
owner/guest session remain separate gates; automated traversal cannot sign off
first-time wayfinding, taste, sound or co-op experience.

## Measured work packages

| Package | Fit and source | Delivery / acceptance |
| --- | --- | --- |
| Surface A/B | Saved wall/floor slots above; existing credited embarkation 1K maps | Preserve current repeat sizes and capture before/after under the same settings. No new geometry until this comparison exists. |
| Architectural relief | Centre pivot, +Y up, both faces inside each saved wall/post/header envelope | Complete opaque core, inset faces, seams and dark edge strips; one repeatable bay and smaller junction/jamb variants. Never hide a structural gap with decals. |
| Operator focal point | Console local origin at (-2.2, 1.5, 14) in world; desk bounds local (-1.3, 0, -0.6) to (1.3, 0.9, 0.6) | Keep original live display nodes, triggers and light state; camera proof from aisle, Ops and briefing. Reused CRT shell is optional only after fit. |
| Service family | Existing 0.12 m conduit cross section and existing fixture slots | Reuse native fitted conduit/housing; verify bounds and both normal/alarm readability. |
| Room identity | Existing tabletop/desk and wall-side cabinet envelopes | Sparse folders/trays, watch labels and staging stack, original/permitted maps; no traversal or interaction additions. |

The native packages and selected carpet now have measured, validated requests
under `docs/assets/intake/sgc-rebuild/`. The schema explicitly distinguishes
native resources from PNG data and accepts SGC phase IDs. Wall/console source
is native Godot code rather than a GLB/Blender delivery; new generated GLB
requests would still need their own source, bounds, pivots and intake proof.
Request validation is not engine, licence or art acceptance.

## Evidence protocol

Record revision plus source hashes/diff, GPU/driver, Godot version, Forward+,
resolution, FOV, camera transforms, mission `sgc_uat`, normal/alert state,
settling frames, sample count and cold load separately. Keep frame-time p95,
draws, visible triangles and texture memory for the **same views/route**.
Target hardware is the existing RTX 3060; verify actual device before claiming
that baseline. Start with shared 1K maps. A roughly 10% p95 regression needs a
measured trade-off, not an invented passing result.

Required views: gate wide both directions; raised Ops; briefing reverse; office;
spiral approaches; east/west and connector joins; lift at each landing; L26
staging/storage/service. Inspect both faces of glass, both shutters open/closed,
incoming gate, camera fade and original fallback. Static frames supplement a
continuous walk from L26 staging via lift to command/briefing, spiral to Ops,
side route to the gate and the other perimeter route back. Never teleport an
actor and claim the intervening route was walked.

Focused technical checks (shared network-test lock, one owner at a time):

```sh
flock /tmp/tdc-godot-network-tests.lock python3 tools/run_godot_tests.py --timeout 240 test_sgc_map_contract test_sgc_enclosure test_sgc_map_routes test_sgc_lift_routes test_sgc_uat_architecture test_sgc_ai_wayfinding test_mission_selection_uat test_sgc_embarkation_materials test_buffer_lockout_hud test_sprint53_uat_feedback
python3 tools/sync_asset_credits.py --check
```

After the finished slice, run `--profile full --timeout 240`, Python tool checks
and the existing export smoke contracts. Diagnose baseline failures explicitly.
Keep captures and large generated evidence in ignored `build/sgc-rebuild/`;
publish selected review frames and a revision-linked report with accepted work.

## Completion ledger

| Requirement | Authoritative evidence | State at review |
| --- | --- | --- |
| Preserve current work and agreed revision | Git SHA/status, initial snapshot, local branch | Approved; co-op runner finished; local rebuild branch in place |
| A0 runtime/camera baseline | Fresh output + settings/transform manifest | Fresh baseline/candidate manifests and baseline motion recorded |
| A1 material, relief, console, briefing | Actual scene, A/B, walk, focused checks/export | Implemented; source/PCK checks pass. Human art acceptance open. |
| A2 corridors/lift | Scene + three-floor continuous traversal, signs at eye level | Implemented; normal/alert loop and physical route/lift suites pass. First-time human wayfinding open. |
| A3 room identity | Door/close/wide normal/alert views and collision checks | Implemented and captured; original collision remains. Human room-read acceptance open. |
| A4 optional proposal | Documented problem and approved graph | Deferred; graph retained |
| Performance and texture budgets | Same-machine normal/alert p95, counts and maps | Two clean normal/alert comparisons pass provisional 10% p95 guardrail; +16.34 MiB textures |
| UAT and Defense stable | Focused/full and late-join/export evidence | Focused/PCK checks pass; full suite covered with documented serial rechecks of two initial failures |
| Solo plus owner/guest acceptance | Human session record with revision and roles | Open by owner reply on 11 December 2026; no human sessions run |

Current implementation and live verification are recorded in [the dated review](../reviews/2026-12-11-sgc-rebuild.md). A1–A3 code/art and release evidence are present; the dated review retains initial failures and passing serial rechecks. Human exit gates remain explicitly open at the owner’s request.
