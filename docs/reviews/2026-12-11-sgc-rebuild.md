# SGC rebuild — local candidate

The three-floor SGC keeps its playable layout and gains fitted cast-concrete
bays, a subdued operator bank, matte command carpet, reused service architecture,
sparse working-room details and eye-level wayfinding. The owner approved
`9c4d31b` as the baseline and `codex/sgc-rebuild` in the existing checkout.
The original co-op branch and pre-existing untracked UID files are preserved.
The owner subsequently requested a commit and draft PR. Human acceptance remains
open; no merge is part of this delivery.

**The implementation and release checks are complete. Human art, solo and
owner/guest acceptance remain open at the owner’s request.** The [implementation/acceptance ledger](../plans/sgc-rebuild.md) retains
the source plan's complete scope and optional-annex boundary.

## Review and changes

- Kept all 26 regions, 31 connections, floor elevations, gate/ramp, observation
  glass, both shutters, spiral, lift and interaction anchors. No layout reset or
  navigation rebake. The native resource remains authoritative.
- Reused the credited 1K concrete/floor/steel maps. Resource tints now reach both
  explicit PBR slots and style fallbacks without a second hard-coded tint.
  The warm source floor albedo receives a calibrated blue-grey dye under the
  existing lights; wall/floor/tread repeats remain 4/2/0.5 metres.
- Installed 188 bounded wall/header replacements, totalling 23,700 triangles
  across the whole map. Every individual repeat is below 5,000 triangles. Each
  has an opaque core, inset panels, end piers and both faces finished within the
  original hull. Original colliders stay on their bodies.
- Fitted an original shallow console/CRT casing around the existing script-facing
  nodes. The original display face is restrained blue-grey; live gate status,
  trigger, lights, script and authority remain unchanged.
- Added paper trays, a task-lamp silhouette, compact office communications and
  original route plaques. Staging cases dress the **existing** central cover
  volume; their visible envelope does not imply taller or wider cover.
  The briefing mission display, six chairs, wood furniture, watch CRTs, armory
  storage, microscope and medical/supply wrappers are retained.
- Reused existing fitted conduits/light housings on the remaining 16 regions.
  Command light colours are warmer; the prior visibility/energy requirements
  remain intact. L27 watch and L28 gate diagnostics are labelled local annexes.
  Assigning those housings activates the existing ceiling-fit branch: their
  non-solid visual bodies move flush to the ceiling. Actual light anchors and
  the region-builder code remain unchanged. These 16 cosmetic moves are listed
  separately in the geometry receipt; protected transforms are unchanged.
- Corrected two replacement-contract defects: decimal-bearing saved IDs now
  resolve Godot's sanitized node names without migrating IDs, and root-mesh
  bounds are merged with descendant bounds so a small root cannot conceal an
  oversized child.

## Asset selection and provenance

Carpet 004 was trialled in the real room and rejected because its high-contrast
diamond repeat dominated the floor. The selected [ambientCG Carpet 001](https://ambientcg.com/view?id=Carpet001)
provides a quieter woven surface. Its 1K colour/GL normal/roughness maps use the
publisher's [CC0 policy](https://docs.ambientcg.com/license/); the archive and
individual source hashes, prepared hashes and changes are retained in
[`intake/sgc-rebuild/`](../assets/intake/sgc-rebuild/). Source AO is absent, so
the prepared ORM explicitly uses R=255, G=source roughness, B=0. GL/DX green
channels were independently compared, and preparation reproduced identical bytes.
Raw archives and downloaded source scenes stay outside `client/`; no downloaded
Blender, USD, MaterialX or Godot source file was executed/imported.

The native trim/monitor SVGs and meshes are original project assets. The trim
uses basic SVG fills/paths supported by Godot, with runtime colour swatches to
catch unsupported fills. No production-photo pixels, copied show UI, extracted
meshes or generated-image service were used in these assets. Production photos
were inspected only as visual research and are linked in the plan rather than
bundled in the repository.

There are three new shared material resources: command carpet, paint/rubber/paper
trim and task diffuser. The trim atlas is 512 × 256; the separate static monitor
face is 512 × 256. Both have explicit mipmaps. Existing credited maps/props remain
shared. Work orders for the canonical wall, operator casing and command floor
validate under explicit `SGC-A1` IDs; native SVG/material encoding is distinguished
from lossless PNG data. Request validation does not establish art acceptance.

## Matched frames

Fresh 1440 × 900 Forward+ captures use fixed recorded transforms and a 75° FOV.
The candidate captures cover 21 views in normal/alert lighting, both shutters
sealed in each state and three open-shutter active-gate views. These are labelled
free-camera comparisons, separate from the production-camera movies.

| View | Baseline | Candidate |
| --- | --- | --- |
| Gate wide | [Before](sgc-rebuild-captures/before-gate.png) | [After](sgc-rebuild-captures/after-gate.png) |
| Command office | [Before](sgc-rebuild-captures/before-office.png) | [After](sgc-rebuild-captures/after-office.png) |
| Operator bank | Full baseline set in generated evidence | [Candidate](sgc-rebuild-captures/after-ops.png) |

The full settings/transform/slot manifest and 47 captures are under
`build/sgc-rebuild/candidate-captures/`. Preserve these generated artifacts with
the review receipt. The geometry comparison verifies identical regions,
connections, all 776 built slot IDs/dimensions and protected transforms. The
native resource retains 802 saved entries, including 26 unused legacy stair
enclosure records; these authoring records were preserved. The only transform
differences are the 16 documented non-solid fixture ceiling fits above.

## Motion and performance

The walk starts through the production lobby/coordinator in `sgc_uat`, places the
operative once at L26 staging, then uses continuous collision movement and the
real operative camera: lift → command/office/briefing → spiral → Ops → east side
entry → gate ramp → west return → lift → staging. No mid-route placement or
upward-velocity shortcut is permitted. Camera pose/FOV and operative traces are
recorded. This is automated movement, not human playtesting.

Original visual sources were temporarily restored from `9c4d31b` in this checkout
for baseline evidence; saved current bytes were restored in `finally`, with an
explicit restoration report. No alternate checkout or project copy was created.
Baseline and candidate timing runs disable screenshot writing and vsync, discard
the first 180 ticks and collect over 9,600 samples per normal/alert route.
The RTX 3060/driver and resolution are recorded. The shared development desktop
had another game preview open; measurements are a provisional same-machine
comparison, not isolated-lab or four-player combat guarantees.

Two clean comparisons passed the provisional 10% p95 guardrail:

| State | Baseline p95 | Candidate p95 | Repeat candidate p95 |
| --- | ---: | ---: | ---: |
| Normal | 9.458 ms | 9.473 ms (+0.16%) | 9.352 ms (−1.12%) |
| Alert | 9.823 ms | 9.410 ms (−4.20%) | 9.927 ms (+1.06%) |

Matched fixed-view rendering counters (same normal-light camera):

| View | Draws before → after | Visible primitives before → after |
| --- | ---: | ---: |
| Gate wide | 174 → 158 | 102,378 → 108,186 |
| Operator aisle | 1,209 → 1,175 | 115,012 → 131,368 |
| Office | 749 → 730 | 64,481 → 85,065 |

The alert gate-wide counter is also 174 → 158 draws and 102,378 → 108,186
primitives. These are engine view counters, not a total source triangle budget.
Measured world construction to navigation readiness was 3,405 → 3,838 ms
(+433 ms); OS/driver/disk caches were not purged.

Texture allocation rose from 782,768,640 to 799,904,256 bytes (**+16.34 MiB**).
These small timing differences are measurement variation, not a claimed speedup.
The route has one operative and no hostile wave. Full receipts are
`route-cost-comparison.json` and `candidate-cost-comparison.json` in the generated
evidence folder; view manifests record draw calls, visible triangles and load
measurements separately. Cache state was not purged, so world-instantiation
measurements are not OS-cold launch benchmarks.

The [normal](../../build/sgc-rebuild/candidate-walk-normal.mp4) and
[alert](../../build/sgc-rebuild/candidate-walk-alert.mp4) player-camera movies
both fully decode to **2,455 frames at 15 fps** (2 min 43.7 s each). Their JSON
traces, five selected route stills per movie, file hashes and verification logs
remain under `build/sgc-rebuild/`; generated JPEG sequences were removed only
after full decode and count verification. These local movie links require the
generated evidence, which is not committed. The five matched review PNGs above
are committed. Visual/timing commands explicitly select
the Dummy audio driver after ALSA reported an unavailable device; sound
acceptance remains a human check. No engine diagnostic is treated as a successful
evidence run.

## Verification and delivery gates

| Gate | Current evidence |
| --- | --- |
| Map/enclosure/material/architecture/route/lift/AI/UAT/lighting | Focused source run passed; logs in `build/sgc-rebuild/focused/` |
| Actual wall installation, sanitized IDs, nested bounds, stock fallback, live status, atlas and ORM/mips | Passed in focused/full source checks and the actual release PCK; release checks use explicit failure paths |
| Three measured work orders and reproducible PBR preparation | Request validation JSON and prepared/source hashes in intake |
| Credits | 50 entries synchronized; source/PCK checks and final sync passed |
| Full Godot suite | 217 suites covered: initial 219 records had 217 passes / 2 failures with four workers; both original failed suites passed the final serial run |
| Python tooling and new Linux export/dedicated join/fallback | Initial 72 and follow-up 73 Python tests passed, including joins to the initial and refreshed exported dedicated server. Normal and deliberately missing-CRT release packs passed the explicit console probe. |
| Source/navigation/geometry receipt | [Exact source hashes, package hashes and geometry comparison](sgc-rebuild-evidence.json); protected navigation SHA unchanged and all 45 original untracked paths retained |
| Human solo, owner/guest and art acceptance | **Open. Owner confirmed “Not run yet; keep human acceptance open” on 11 December 2026.** |

The initial full run is retained without rewriting its verdict. Sprint 56's
listen-host expedition stopped at offworld extraction objective index 2, then
its test continued into an out-of-bounds glyph read. The Sprint 68 stress
benchmark exceeded its 16.6 ms tick budget in offworld Acts III (24.61 ms) and
IV (17.74 ms). The benchmark passed serially at 9.87–12.34 ms p95 across all five acts.
Sprint 56 failed its first serial run, then passed on both baseline and candidate
with failure-state diagnostics, and passed again on the restored candidate with
its original, uninstrumented test. All temporary source overlays were restored
byte for byte. No mission logic or thresholds were changed. The extraction
failure remains an intermittent test issue with no established cause; these
passes do not erase its earlier failures.

The first PR CI run exposed two validation problems in the existing offworld
checks: the tick-budget benchmark overlapped ordinary suite workers, and TA-2's
pressure target could be assigned to an alarm console (making it deliberately
ineligible for suppression) or killed by the two Airmen before the assertion.
A follow-up runs the benchmark alone within its runner, with unchanged budgets
and failure handling. A later isolated short-window run still missed Act II at
19.25 ms, so the benchmark now fixes each act's random seed, settles for 120 ticks
and samples 600 ticks instead of 20/150. It also checks that all four operatives,
at least 24 Jaffa and two gliders survive the longer combat window. That audit
also caught the pre-existing host being skipped by the health setup and the
village survivor ending the mission and stopping its AI. The fixture now applies
its health setup to the existing host and protects the survivor during stress
sampling. Actual live aircraft are counted in the mission's `aerial_hostiles`
group, including aircraft spawned under `AirSupport`; ordinary gameplay remains
unchanged. The original short-window results are historical, not substitutes
for this stronger workload audit. TA-2 now disables consoles for that shot-only case, keeps
the target alive, accepts a reproducible seed and exits with detailed diagnostics
on failure. Seed 6 reproduced the original failure. These are test-harness changes;
production AI, alarm, damage and suppression rules are unchanged.

Follow-up source checks passed, including the exclusive benchmark with p95
11.45–12.93 ms across all five acts and live-workload checks. TA-2 passed seeds
1–8. All 73 Python tests then passed, and the refreshed normal/missing-CRT PCKs,
credits, console behavior and exported dedicated/client join passed. Exact logs,
protocol and updated source/package hashes are retained in the receipt. These
validation fixes do not change any production file used by the matched images,
walkthroughs or SGC route-cost measurements.

The Linux export smoke supports `TDC_EXPORT_SMOKE_DIR` so this candidate can be
tested without overwriting `build/sprint68-export`. Default existing behavior is
preserved. The verified candidate is
`build/sgc-rebuild/export/stargate-sg-extraction.x86_64` with its adjacent PCK
(117,278,800 bytes). Keep both files together. The deliberately incomplete
`sgc-missing-crt.pck` is a test artifact, not the candidate. The temporary export
preset was restored byte for byte. The receipt identifies the exact source
bytes on top of `9c4d31b`; its
containing Git commit identifies the reviewed implementation. The draft PR is
stacked against that preserved co-op baseline, which is not yet in `main`.

A4 placement redesign is deferred: no documented problem justified changing the
graph. L25, new annexes/hangars, new interactions, rig changes and wave/objective
changes are outside this rebuild. Full technical and human exit evidence is
required before calling the plan complete.
