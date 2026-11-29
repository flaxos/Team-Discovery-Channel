# Roadmap — Stargate SG Extraction

Reviewed 29 November 2026 against local main at `35aa57e` and the active village changes. The first milestone is a squad that can reach the actual Ha’tak cargo bay, resume there after quitting and advance on a dedicated server. Correctness and measurement precede the next content prototype. [GDD](GDD.md) · [Sprints 36–47](docs/plans/operation-quality-sprints.md)

## Pick up here

**Antigravity Neon starts with Sprint 36.** Follow the campaign from the lobby through the first debrief button. On both peers, identify the loaded scene and interact with the cargo-bay manifest. Check the bridge the same way after stage two. The stage label and briefing terminal alone can report progress while the old map is still loaded. [Campaign sprint and acceptance cases](docs/plans/operation-quality-sprints.md#36--campaign-progression-on-listen-and-dedicated-servers)

**OW-2 (`offworld_village` / `travel_offworld_village`) is implemented.** Multi-building/multi-portal `OutdoorBoundary`, playable offworld village, SGC-to-village travel, and automated listen/dedicated suites are delivered; Sprint 37 tracks the remaining failed-bake readiness gating and retry-UI follow-up against the merged revision.

## Milestone sequence

| Sprint | Goal | Exit evidence |
|---|---|---|
| 36 | Campaign integrity | Real site and definition match each stage. Fresh-process resume preserves stage and supplies. Two clients can advance on dedicated exactly once. |
| 37 | Village readiness | A failed bake keeps the client out of the ready set and explains the failure. A successful retry admits it once. |
| 38 | Rescue and combat balance | Airman triage survives reversed casualty spawn order. Three matched posture runs measure the value of open crouch and real cover. |
| 39 | Debrief and replay | **Implemented (29 Nov 2026):** Finale records stage 3 before building host/guest debrief & career summary; challenge tier/mutators displayed separately from squad grade (`S` requires zero losses at every modifier count); Hard honor renamed `HARD MODE CLEAR` ([review](docs/reviews/2026-11-29-sprint39-finale-grades-honors.md); owner curve sign-off pending). |
| 40 | AI performance | **Implemented (29 Nov 2026):** Measured server physics-tick profiles (900 samples/scenario) showed both hotspots were material; retained `JaffaAI._nearest_of` range pre-filter (−50% to −100% LOS rays, −35% to −65% SGC wave p95) and world-scoped `LevelNavigator` per-frame spatial lookup (−66% to −83% checks, −17% to −20% p95 at 24 NPCs) ([profile](docs/reviews/2026-11-29-sprint40-server-ai-profile.md)). |
| 41–42 | First expedition | A first-time pair states its mission, chooses an approach and finds upper command without coaching. |
| 43–44 | Contact and extraction | Quiet and alarmed runs have legible consequences. Players predict the outcome of a casualty at extraction. |
| 45 | Campaign narrative | Both players explain how the outpost intel and cargo-bay manifest led to the reactor and bridge. |
| 46–47 | Conditional second mission style | Greybox one Alpha Site rescue. A worthwhile two-player recovery earns a production slot with explicit success and loss outcomes. |

The code review identified the failure paths. Runtime reproduction, balance acceptance and performance measurements remain open. Capture baseline costs during combat testing so profiling in 40 can use comparable runs. [Detailed briefs](docs/plans/operation-quality-sprints.md)

## What exists today

| Workstream | Status at the reviewed revision | Remaining design question |
|---|---|---|
| Defense, stealth, alert and mission events | SGC Defense, modular objectives, two routes, sound propagation, body discovery, alarms, timed and alarm-triggered extraction variants | Can a new player tell which consequence they triggered and recover? |
| Tactical combat and roles | Medic aid, compatible ammo transfers, deployable cover, friendly squad tactics, suppression, flanking, knife, personal shields, specialist enemies and bridge boss | Which encounters make a partner’s action matter on Easy as well as Hard? |
| Travel and campaign | Split-team gate travel, return with losses, three linked stages, carryover, saves, seeded variants, tiers, modifiers, grades and career | Can the team explain its intel, choices, losses and rewards after each return? |
| Content and art | Three-floor SGC, Goa’uld compound, Alpha Site, boarding and bridge stages, bounded exterior gate site (OW-1) and multi-building offworld village (OW-2). Sprints 7–35 have a programme review. | Review mission readability and owner art decisions in context. Sprint 37 tracks failed-bake village readiness follow-up. |
| Quality | Automated listen/dedicated, join/retry, travel, mission and campaign fixtures exist. Recent main changes address rendering cost and multiplayer test timing. | Measure frame pacing, readable tells and peer experience on the actual play machines for each observed problem. |

Use the [mission catalogue and contracts](GDD.md), [original engineering matrix](docs/plans/master-development-roadmap.md), [asset programme](docs/plans/asset-vertical-slices.md) and [programme evidence](docs/reviews/2026-11-27-sprint35-programme-acceptance.md). The earlier six-sprint and asset plans retain their handoffs for maintenance.

## Near-term acceptance gates

| Question | Evidence already available | Still needed |
|---|---|---|
| Can two friends get through the gate and home? | Split-world listen and dedicated fixtures. An owner accepted phases 1–3 on a solo run of earlier standalone missions. | A dated human travel run, roles, build, return state and disagreements between host and guest. |
| Is infiltration understandable and worth replaying? | Earlier solo heavy run finished loudly. The attempted quiet route was discovered near stores. | Deliberate quiet and alarmed approaches on the reviewed generation of the game. Record the first cue that changed each approach. |
| Does an operation survive an evening break? | Persistence fixtures call the loader directly. Fresh-process lobby resume is open in Sprint 36. | Resume a human campaign and compare expected stage, supplies, objective and final result. |
| Does the presentation hold up under pressure? | Captures, measured asset costs and the Sprint 35 technical review cover selected scenes. | Observe navigation, HUD prompts, threat cues and aiming in the two-player run. Record art verdicts per asset where applicable. |

Use the existing human test record as a model. Preserve the owner’s solo acceptance while recording the separate two-player evidence. [Solo record](docs/reviews/2026-11-14-owner-solo-uat.md) · [Testing guide](docs/TESTING.md)

## Open product decisions

| Decision for the owners | Working proposal | Where a different choice changes scope |
|---|---|---|
| What should players remember most? | Discovering why a place matters, coordinating with a partner, then improvising if spotted. | A combat-first choice moves encounter work ahead of wayfinding and intelligence presentation. |
| How long should a stage feel? | Measure briefing, contact, objective and return separately on two runs before setting a duration target. | A short-session target affects travel repetition, save expectations and stage length. |
| How should the Hard honor read? | Name the honor after Hard completion. Keep a boss kill optional. | A literal boss-kill honor needs authoritative kill evidence across save, debrief and replay. |
| What expands the game after Ha’tak? | One protected-person recovery using the Alpha Site. | Choosing reconnaissance shifts the prototype to a clue that changes a route decision. |

Longer-range candidates include civilian evacuation, Alpha Site defence, remote scouting, Tok’ra or Asgard settings and Replicator encounters. Promote one only when its pitch defines a player decision, required capability and a small playable proof. Existing owner decisions for split worlds, late joins and gate direction continue to apply. [Decision log](docs/DECISIONS.md) · [Team contract](TEAM_CONTRACT.md)

## Milestone history

Earlier sprint numbers describe the order of development, not current geometry or rules. Historical records are kept as written; see the linked documents for their own baselines.

| Milestone | Delivered work and later corrections |
| --- | --- |
| Sprint 40 (29 November 2026) | Server AI cost profiling and verified optimizations: `JaffaAI._nearest_of()` rejects distant/worse candidates before smoke checks and physics raycasts (−49.8% to −100% physics rays, −34.9% to −64.5% SGC wave physics-frame p95); `LevelNavigator._nearby_npcs()` uses a shared per-physics-frame, world-scoped spatial hash grid (−66.4% to −83.3% neighbour checks, −6.5% p95 at 12 NPCs and −19.9% p95 at 24 NPCs vs `1a84061`) while preserving doorway passing, locked-door rerouting, and split-world isolation (`test_jaffa_perception`, `test_modular_navigation_ta3`, `test_world_coexistence`, `test_jaffa_ai_smoke`; [profile](docs/reviews/2026-11-29-sprint40-server-ai-profile.md)). |
| Sprint 39 (29 November 2026) | Finale debrief ordering fixed so stage 3 enters `stage_history` once before host/guest debrief, briefing terminal, and persisted `career_records` derive the completed summary; idempotent finalisation on retry; challenge tier & modifiers separated from squad grade (`S` strictly requires zero losses across 0–4 modifiers; loud victories stay legible as `B`); Hard completion honor renamed to `HARD MODE CLEAR` regardless of boss kill (`test_campaign_variation_and_tiers`, `test_campaign_variation_multiplayer`, `test_campaign_variation_dedicated`, `test_campaign_persistence`; [review](docs/reviews/2026-11-29-sprint39-finale-grades-honors.md)). |
| Stargate Dialing & Transit Polish (29 November 2026) | Slower paced SGC chevron encoding (`1.25s`/chevron) with pulsing chevron light and CRT/HUD encoding readouts; non-defense SGC Control Room iris console (`SGCIrisConsole`) with replicated `StargateRing.is_iris_closed` state and aperture barrier; full-screen `WormholeTransit.gdshader` overlay, event-horizon emergence stride (`_physics_process`), 8 s outgoing linger, 6 s receiving inbound horizon, and non-lethal one-way/rear/iris blocking (`test_gate_lifecycle_and_modes`, `test_gate_travel`, `test_gate_return`, `_multiplayer`). |
| OW-2 (29 November 2026) | Multi-building/multi-portal `OutdoorBoundary` and `LevelNavigator` exterior/interior navigation, playable `OffworldVillageMission` (3 linked modular buildings, 6 rooms, 5 exterior portals, 7 village props, exterior patrols), selectable standalone (`offworld_village`) and SGC-to-offworld travel (`travel_offworld_village`) missions, two-phase world-baked peer readiness, `ow2_capture.gd` visual captures, and automated suites (`test_ow0_outdoor_boundary`, `test_ow2_village_outpost`, `_multiplayer`, `_dedicated`). |
| Sprints 0–3 | Gate/rendering, basic multiplayer/combat, Jaffa, turrets/C4/claymores, hallway and wave escalation. Offworld transport rings were later removed from the SGC core. |
| Sprints 4–5 | Downing/revive, HUD/settings, dedicated launch, callsigns and reconnect handling. |
| Sprints 6–9 | Expanded bunker rooms, cover/Zat mechanics, briefing/office, vertical combat, resupply/CCTV and defense interactions. |
| Sprints 10–13 | ADS and layout polish, SGC dialing console, incoming/recharge engine and lab-ROM objective. The old 1/2–3/4–5 surge difficulty design is superseded by the current three-incursion minimum and objective gates. |
| Sprints 14–16 | Friendly squad AI, tactical gear, iris repair, hallway connectivity and fog of war. The temporary flat Level 28/control-floor design is superseded by raised operations and side/rear stairs. |
| Sprints 17–20 | Elevation/gunplay and integration work, TPS camera, accessible stair/lift controls, ADS squad selection and persistent remapping. The old numbered offworld proposals were not delivered under those sprint numbers. |
| Stabilisation / Sprint 21 cleanup | Combat authority, mission lifecycle/settings, late joins/retry, NPC/shared-state replication, strict CI and authenticated Alignment exports. See the historical [engineering report](docs/hardening/engineering-report.md). |
| SGC refactor and UAT follow-up (PRs #22–#25) | Authored region/connection/art schema, all three floors, shared faction navigation, mission selector, closer SG-1 proportions, ceilings, independent shutters, grounded lift travel and enclosure/lockout fixes. 51/51 local checks at `a720594`. |
| Modular construction, Phase 1–2 (PRs #27–#31) | Reusable room modules, typed layouts, validation and bake; native visual map editor; automatic doors between touching rooms. |
| Modular construction, Phase 2.5 (PRs #32–#37) | Expanded structural catalogue, vertical connectors and equipment shells, functional room presets and security doors, shared themes and the transactional AI authoring CLI, the integrated two-deck fixture, editor control fixes. |
| Modular NPC navigation (PR #38) | Production Jaffa and airmen navigate modular levels; patrols; AI door use. |
| First modular mission (PR #39) | Modular Extraction UAT: data-driven objectives, extraction rule, patrol combat, two shared netcode fixes. 68/68 local checks. |
| AI level authoring 2.0 (PR #40) | Graph planner, topology checks, six more composites, tactical catalogue metadata, four demonstration maps. 69/69 local checks. |
| SW-1 and AP-1a (15 November 2026) | Stealth takedowns from behind on unalerted sentries (`JaffaAI.can_be_taken_down_by`, `perform_stealth_takedown`, `PlayerController3D.try_stealth_takedown`), quiet Zat incapacitation (`noise_radius = 4.0`, silent stun/kill/vaporize without alerting target or nearby sentries or raising `MissionAlert`), dragging Zat-stunned Jaffa bodies into cover, and licensed CC0 Kenney `.glb` weapon asset ingestion (`p90_smg.glb`, `mp5_silenced.glb`) with D-015 `metallic = 0.0` sanitization and `credits/ATTRIBUTIONS.md` provenance (`test_stealth_takedowns_and_weapons`). |
| AP-1d (16 November 2026, `feat/ap1d-m9-onto-main`) | First realistic weapon. The owner's Sketchfab download of "Beretta M9" by emran.bayati (CC BY 4.0) was converted from FBX in the engine by the new recipe-driven `pack_model_glb.gd` (kept gun and seated magazine, bound five maps, 1024² JPEG with ORM packing; Khronos 0 errors, 0 warnings). `WeaponBase` turns it to −Z and puts its measured bore on the unchanged `MuzzlePoint`; weapon GLBs are now parsed once per session and shared (59 ms first, 0.1 ms after). D-015 matte kept; SGC/offworld captures and a Linux release export checked (`test_imported_m9_visual`). Owner art review pending ([record](docs/reviews/2026-11-16-ap1d-beretta-m9.md), D-019). |
| AP-1c (16 November 2026, `feat/ap1c-crate-cosmetic-proof`) | First community asset proof. The M9 download needed a Sketchfab account (HTTP 401), so the documented CC0 fallback was used: Poly Haven "Plastic Crate 02", packed byte-for-byte into a GLB by the new `tools/gltf_to_glb.py`, validated (Khronos, 0 errors) and loaded at runtime by `RuntimeGLB`. `CrateStackVisual` dresses the two SGC armoury ammo stations with 33 crates each inside their unchanged collision boxes; tint, opacity, occlusion and mipmaps are runtime-only. Forward+ captures, +385,440 triangles in the armoury view, late-join/retry and a Linux release export checked (`test_imported_crate_visual`). Owner art review pending ([record](docs/reviews/2026-11-16-ap1c-plastic-crate.md), D-018). |
| TA-3 (16 November 2026, this branch) | Locked-door rerouting uses the native layout graph with live locks and navmesh legs; NPCs pass to their right when oncoming while preserving co-patrol and trailing non-interference; AI-opened doors close only when clear, with an explicit opt-out and replicated state. Includes dynamic lock/unlock, occupied doorway, manual-door preservation, post-combat patrol resumption hardening and late-join multiplayer coverage. Human playtest pending. |
| GT-3 (15 November 2026) | Return gate travel and SGC debrief (`feat/gt3-return-debrief`). Wired `stargate_dhd` preset's `Stargate` and `DHD` inside `ModularMission`; offworld DHD dialing blocked until objectives complete (D-017); completing objectives in a travel mission opens the site Stargate for home instead of concluding immediately; SGC outbound dialing allowed during travel missions; returning operatives land on the SGC Stargate platform; D-017 success rule finishes the mission once objectives are complete, zero standing operatives remain offworld, and at least one returned home; SGC debrief synced to all peers with real kills, objectives, duration, alert status, and returned vs lost operative callsigns; gates close across both worlds and two-world retry resets cleanly (`test_gate_return`, `test_gate_return_multiplayer`). |
| GT-2 (14 November 2026) | Outbound gate travel from SGC to offworld compound. `MISSION_TRAVEL_INFILTRATION` selectable mission; SGC outbound dialing and extraction authorization; complete operative state capture and hand-off (health, inventory, weapons, ammo, heat, gadget cooldowns, patch ROM); peer presentation switching; late joiner spawning at home; split-squad failure rule; SGC Mezzanine abort control. Single-process and two-process multiplayer test suites pass cleanly. |
| GT-1 (14 November 2026) | Worlds that can coexist. `MissionWorld` scopes 63 lookups to the actor's own world; `MissionSession` places operatives, presents one world per peer and loses the mission only when everyone in both worlds is down; the coordinator loads one world or two. A hidden development mission runs the SGC and the compound together. No travel and no visible change. 80/80 local checks. |
| GT-0 (14 November 2026) | Documentation only: [gate travel with a split team](docs/plans/gate-travel-split-worlds.md). An experiment ran the SGC and the infiltration compound together in one process, 2 km apart, with no errors, and showed the fault to fix first: 48 whole-game lookups, which left a sentry unable to see an operative in front of it. Strategy [D-016](docs/DECISIONS.md); the owners' rules for a split team [D-017](docs/DECISIONS.md). GT-1 to GT-3 rewritten. |
| GA-1 (14 November 2026) | The Goa'uld theme kit: palette on all 20 rooms of the infiltration compound, generated pieces on the 8 that use the narrow corridor or compact chamber, per-module coverage reporting, slot-name validation, a capture tool, and readability measured from captures. Collision and navigation proved identical with and without the theme. Found and fixed: metallic surfaces lose their colour in missions, so Jaffa armour rendered dark; it is now matte (D-015). Found and worked round: ten modules place headers outside their own cell (R21). One new suite; 78/78 local checks. |
| GA-0 (14 November 2026) | Documentation only: the [Goa'uld visual brief](docs/maps/goauld-visual-brief.md) (design language with dimensions and a palette checked against the Jaffa and awareness markers, theme-slot audit with eight gaps, rooms ranked by use, art-method options), the [owner's solo UAT record](docs/reviews/2026-11-14-owner-solo-uat.md) and decisions D-012 to D-014. |
| Master roadmap (PR #41) | Documentation only: audit, capability matrix, milestone plan, decision log. |
| GI-0 and GI-1 (PR #44) | Twenty-room two-deck compound planned with the authoring CLI (gate insertion, guarded checkpoint route and quiet service route to the generator, upper command deck, paired rings); fourth selectable mission with six sentries and an automated quiet-route check. |
| ST-1 (PR #43) | Sentry perception for patrols: view cone and line of sight, suspicious then alerted with a replicated ? / ! tell, one-hop alert spread, search the last seen position and resume the route. Gate waves keep the assault rule. |
| GI-2 (PR #49) | Loud-route playthrough of the infiltration mission with hearing, alarm, reinforcements and cover live; cover verified in the guarded rooms; playtest record template for the human gates. 77/77 local checks. |
| TA-1 (PR #49) | Jaffa fight from behind solid low cover props: spot selection behind the prop, crouch and stand to fire over it, relocation when flanked, marker fallback; perception from eye height. One new suite; 76/76 local checks. |
| ST-2 (PR #49) | Per-weapon noise radii (suppressed MP5 6 m) and explosive and turret noise; sentries hear and search the source; searches visit points around the last known position before resuming. One new suite; 75/75 local checks. |
| EV-1 (PR #46) | Compound alert levels, alarm runners and consoles that operatives can disable, a one-time reinforcement budget, klaxon, banner, toasts and debrief line; wired into the infiltration mission. Two new suites; 74/74 local checks. |
| EX-1 (PR #42) | CI runner repair; readiness-gated mission messages so mid-firefight joins log no errors; hostiles stand down and squad state is final at the result; standing operatives targeted before downed ones; dedicated-server suite, client-requested retry and return to lobby on server loss; mission-owned HUD and debrief text. |

## References

- [Master development plan](docs/plans/master-development-roadmap.md) — capability matrix, dependencies, milestones, art track, risks, work packages
- [Decision log](docs/DECISIONS.md)
- [Game design](GDD.md)
- [Documentation index](docs/README.md)
- [Testing and UAT](docs/TESTING.md)
- [Work tracker](plan/README.md) — historical implementation records
- [Offworld extraction plan](docs/plans/offworld-extraction-mission.md) — the earlier dependency study this roadmap supersedes
