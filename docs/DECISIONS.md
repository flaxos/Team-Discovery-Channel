# Decision log

Architectural and product-direction decisions for Stargate SG Extraction. Started 12 November 2026 with the [master roadmap](../ROADMAP.md) audit at `bf56743`.

**Status values.** *Accepted*: already true in the code or signed off by the team. *Recommended*: the roadmap assumes it; an owner has not confirmed it. *Open*: undecided, with the question stated.

Add new entries at the end. Change a decision by adding an entry that supersedes the old one; do not edit history.

| # | Decision | Status |
|---|---|---|
| D-001 | Gameplay systems before the mission map before art | Recommended |
| D-002 | Gate travel by sequential world swap, squad together | Superseded by D-016 |
| D-003 | Mission events extend the existing mission data; no second mission manager | Recommended |
| D-004 | Perception is a server-side component of the enemy controller, with two profiles | Recommended |
| D-005 | One navigation adapter; reroute on the room graph, not by rebaking | Accepted (adapter), Recommended (rerouting) |
| D-006 | Indoor modules and outdoor terrain are separate authoring systems | Recommended, pending a spike |
| D-007 | Host-authoritative ENet; no persistence yet | Accepted (authority), Open (persistence) |
| D-008 | Modular missions inherit `GateRoom` | Accepted; the planned split is deferred by D-016 |
| D-009 | Native `LevelLayout` resources are the only saved map format | Accepted |
| D-010 | Themes never change collision or navigation | Accepted |
| D-011 | Automated tests never count as human acceptance | Accepted |
| D-012 | Faction art is built in the engine by agents | Accepted |
| D-013 | Players may be in different worlds at once | Accepted; strategy in D-016, rules in D-017 |
| D-014 | Phase 1 to 3 gates accepted on a solo owner session | Accepted |
| D-015 | Jaffa armour is matte, not metallic | Accepted |
| D-016 | Gate travel: two worlds side by side in one process; every peer holds both and presents one | Recommended |
| D-017 | Rules for a split team: world count, failure, late joiners, gate direction | Accepted |
| D-029 | Offworld GDO opens SGC Iris unless foothold/safety lockout prevents it | Accepted (owner, 2 Dec 2026) |
| D-030 | Diegetic stealth default with accessibility waypoint toggle | Accepted (owner, 2 Dec 2026) |
| D-031 | Install Blender 4.2 LTS for character/mesh work | Accepted (owner, 2 Dec 2026) |
| D-032 | Non-commercial open-source fan project IP stance | Accepted (owner, 2 Dec 2026) |
| D-033 | Lobby cleanup, UAT consolidation, post-Sprint-53 deferral & Beretta cleanup | Accepted (owner, 2 Dec 2026) |

*(Note: two distinct entries on 16 November 2026 share heading `## D-019` below; preserved intact for historical traceability.)*

---

## D-001 — Priority: gameplay, then map, then art

**Decision.** Build a minimal perception core first (ST-1), then the first designed Goa'uld mission in greybox on top of it (GI-1), then a small Goa'uld art slice (GA-1). The greybox layout and the art brief may proceed in parallel because they are cheap and touch no shared code.

**Why.** Detection that ignores walls makes every modular mission the same running fight (`client/scripts/entities/JaffaAI.gd`, `_find_nearest_target`), so a larger map or better art would not improve play. Perception is reused by every mission style in the [GDD](../GDD.md). The [team contract](../TEAM_CONTRACT.md) already ranks gameplay above bespoke art.

**Alternatives rejected.** Map first: the existing extraction mission shows the gap is behaviour, not rooms. Art first: a kit made before the mission is played targets the wrong rooms.

**Detail.** [Master plan, section 3](plans/master-development-roadmap.md#3-decision-gameplay-map-or-art-first).

## D-002 — Gate-world transition strategy

**Decision.** One world is loaded at a time. Stepping through an authorised gate is a squad-level transition that swaps the world, as the lobby-to-mission and retry transitions already do. Roster state (class, health, ammunition), objective progress and the result move into a session object above the world so that they survive the swap.

**Why.** `NetworkManager.MISSIONS` maps a mission to one scene and `MainGameCoordinator` already replaces the whole world behind a readiness handshake. Player, enemy and gadget spawners and every snapshot RPC are children of one world root. Loading two spaces together would need a second set of spawners, per-space visibility and navigation, and a late-join rule for "which space is each operative in". The swap reuses machinery that is already tested (`test_mission_restart_cleanup`, `test_multiplayer_mission_join`).

**Consequences.** The whole squad travels together. A late joiner loads whichever world the squad is in. `StargateRing.player_extracted` must hand over to a transition instead of ending the mission (`GateRoom._on_player_extracted`).

**Open question.** Whether players may ever be in different worlds at once (for example one staying in the SGC control room). The recommendation assumes not. Changing that reopens this decision.

**Source.** Blockers listed in [the extraction mission guide](maps/modular-extraction-mission.md#remaining-blockers-for-sgc--stargate--offworld-travel); milestones GT-1 to GT-3.

## D-003 — Mission-event architecture

**Decision.** Mission behaviour beyond sequential objectives is added to the existing data contract (`MissionDefinition`, `MissionObjective`, `MissionPatrol`) as a short typed list of triggers and actions, executed by one host-side director node in the mission scene next to `MissionObjectives`. `WaveManager` remains the director of SGC Defense and is not generalised.

**Why.** There is already one data-driven mission path (PR #39). A general event framework written before a second mission exists would be designed without evidence. The first alert and reinforcement rules (EV-1) are therefore written after, or alongside, the first designed mission (GI-1), and a trigger or action is added only when a mission definition uses it.

**Not decided.** Whether SGC Defense is ever migrated onto the same contract. Nothing requires it.

## D-004 — Perception and stealth ownership

**Decision.** Perception is a server-only component used by `JaffaAI`. It has two profiles: *sentry* (line of sight, view cone, graded awareness; selected by `start_patrol`) and *assault* (today's rules; kept for wave and column Jaffa). The awareness state replicates to clients for display only. The level-wide alert state, when it exists, belongs to the mission director (D-003), not to individual enemies.

**Why.** Keeping the assault profile leaves SGC Defense and its test suites unchanged, the same containment PR #39 used for patrol combat. Clients never decide what an enemy knows, consistent with D-007.

**Deferred.** Sharing the component with friendly airmen; noise; light and concealment.

## D-005 — Navigation ownership

**Accepted.** Both AI controllers talk to one navigator. `SGCNavigator` plans over SGC regions when an `SGCMap` is present and otherwise delegates to `LevelNavigator`, which follows the navigation mesh a `LevelAssembly` bakes (PR #38). There is no second bake and no per-faction navigation.

**Recommended.** When a locked door blocks a route, choose an alternative on the layout's room graph (the search `LevelTopology.path` already performs) and walk it room by room. Do not rebake the navigation mesh at run time.

**Why.** The mesh is baked once. A door that is locked at bake time is an obstacle; a door locked later leaves walkable mesh behind it and is detected on the planned path instead. A room-graph detour handles both cases without a rebake and works for both factions.

## D-006 — Indoor versus outdoor authoring

**Decision.** `LevelLayout` and the modular kit are for interiors. Outdoor areas are separate terrain scenes with their own navigation region, joined to interiors through a defined doorway contract. Terrain is not expressed as modules, sockets or footprints.

**Why.** The module system's guarantees (snap, overlap, enclosure, deck height) assume boxes with sockets. Terrain, cliffs and villages break all of them, and bending the validator to fit would weaken it for interiors.

**Status.** Accepted (OW-0 / OW-1). `OutdoorBoundary` (`client/scripts/level/OutdoorBoundary.gd`) joins a separate exterior terrain `NavigationRegion3D` to a sealed modular `LevelAssembly` strictly at declared unconnected doorway sockets via a runtime `ModularDoor` and bidirectional `NavigationLink3D` on the shared `NavigationServer3D` map, preserving interior `LevelEnclosureValidator` checks unchanged. Design and proof: [outdoor-world-boundary.md](plans/outdoor-world-boundary.md), `test_ow0_outdoor_boundary`, and `test_ow1_exterior_gate_site*`.

## D-007 — Network authority and persistent state

**Accepted.** Native Godot ENet with a host or dedicated server that resolves combat, objectives, AI and shared interactions. Clients send requests that are validated by sender, reach and state. No rollback netcode ([team contract](../TEAM_CONTRACT.md), Article III). Joining clients receive snapshots per object behind a readiness gate.

**Open.** Persistence. Nothing is saved between missions today. When it is needed (CA-1), the recommendation is host-owned state written by the host only. Whether progress belongs to the host, to each player, or to a shared campaign file is a product decision.

## D-008 — Mission hosting

**Accepted (PR #39).** `ModularMission` extends `GateRoom` and inherits spawning, late join, squad-down failure, result and retry. SGC-only behaviour is stubbed.

**Planned change.** Extract a slim shared host when gate-travel work starts (GT-1), because that work must restructure state ownership anyway. Not before: a second modular mission can reuse `ModularMission` as it stands, and an early split would touch the stable SGC mission for no player-visible gain.

## D-009 — Level representation

**Accepted (PRs #27, #35, #40).** A native `LevelLayout` `.tres` is the only saved form of a modular map. Planner requests are disposable inputs. Requirement lists in `docs/maps/briefs/` describe intent and are re-checked by tests; they are not a second map format.

## D-010 — Theme contract

**Accepted (PR #35).** A `LevelVisualTheme` supplies materials and decoration only. It cannot change collision, sockets, positions or navigation. A theme without art falls back to `neutral` and says so (`art_status = "fallback"`). Faction art must fit this contract; if a slot is missing, extend the resolver, not the geometry.

## D-011 — Acceptance

**Accepted.** A passing suite establishes that code behaves as tested. It does not establish feel, balance, readability or latency tolerance. Documents may say "human-accepted" only when a dated record of a human run exists under `docs/reviews/`.

## D-012 — How art is made

**Accepted (owner, 14 November 2026).** Faction art is built in the engine by agents: a tool writes each piece as a cosmetic scene of primitive meshes and materials, placed by theme variants. This answers open question 7 of the master plan.

**Why.** It needs nothing the theme system does not already accept, an agent can do it now, every piece is reviewable as text, and a piece matches its slab exactly by construction (D-010). The cost is a blocky look.

**Not ruled out.** Replacing individual pieces with modelled assets later. The piece dimensions in the [Goa'uld visual brief](maps/goauld-visual-brief.md#25-pieces-for-ga-1) are the contract a modelled replacement must meet.

## D-013 — Players may be in different worlds

**Accepted as a requirement (owner, 14 November 2026).** Players do not have to travel through the gate together. Some may be offworld while others are in the SGC. This answers open question 1 of the master plan and the open question in D-002, against that decision's recommendation.

**Consequences.** D-002's strategy (one world loaded at a time, a squad-level swap) no longer satisfies the requirement and is reopened. GT-1, GT-2 and GT-3 as written assume it. **GT-1 is paused** until a split-world design exists, because the session object GT-1 introduces has to know whether there is one world or several.

**Open.** How it is done: one server holding several worlds, per-world visibility and navigation, what "the squad is down" and "extraction" mean when the squad is split, where a late joiner arrives, and what it costs. To be answered by a design document (GT-0) before any code.

## D-014 — Acceptance of phases 1 to 3

**Accepted (owner, 14 November 2026).** After a solo session on `main` at `ce9ad71`, the owner declared UAT passed and deferred the two-player sessions. The roadmap's EX-2, Stealth, Infiltration greybox and Infiltration complete gates are treated as accepted so that later phases can start.

**Record.** [Owner solo UAT, 14 November 2026](reviews/2026-11-14-owner-solo-uat.md), as D-011 requires. It lists which checklist items the log shows, which rest on the owner's statement, and which were not run.

**What this does not establish.** Two-player behaviour on a human run: late join, shared extraction, revive and alert spread between players are covered by automated suites only. The quiet route was attempted once and failed. Tuning values remain provisional.

## D-015 — Jaffa armour finish

**Accepted (owner, 14 November 2026).** The armour and crest materials of `JaffaGuard.tscn` and `JaffaShockGuard.tscn` have no metallic term. The staff weapon is unchanged.

**Why.** No mission has a sky or a reflection probe, so a metallic surface has nothing to reflect and loses its albedo: gold armour rendered dark olive everywhere. Against the Goa'uld walls that measured 1.1 to 1.3 : 1, worse than against the neutral walls it replaced (1.9 : 1). Matte, it measures 3.6 to 5.0 : 1. Sentries must be visible before they are alerted, when they carry no marker. Measurements and captures: [kit guide](maps/goauld-theme-kit.md#readability-measured).

**Consequences.** Jaffa are brighter in every mission, SGC Defense included. A unit test keeps the term at zero. If a lighting pass later adds reflections, a small metallic term can be reconsidered then.

## D-016 — Split-world travel strategy

**Recommended (GT-0 design, 14 November 2026).** Supersedes D-002. Detail and evidence: [Gate travel with a split team](plans/gate-travel-split-worlds.md).

**Decision.** The SGC and one offworld site are both loaded under `WorldContainer` in one server process, in the same 3D space, the site 2,000 m away. Every peer loads both worlds and presents the one its operative is in; the server simulates both. Worlds remain self-contained scenes. A session object above them records which world each peer is in and owns the mission result. Travel hands one operative from a world to the other with the prepare, acknowledge, despawn order that retry already uses.

**Why.** An experiment ran `SGCUATBase.tscn` and the infiltration compound together, 2,000 m apart, with no engine errors; the compound built and its navigation routed at the offset. Each world already has its own navigation map and spawners. Because nothing is loaded or unloaded when someone travels, replication needs no per-world filtering, which avoids the class of fault fixed in PR #39.

**The cost it exposes.** 48 places find `Players`, `Enemies`, `Allies` or `GateRoom` by searching the whole game and taking the first match. With two worlds that is the wrong world for one of them: in the experiment a sentry could not see an operative 3 m away once the SGC was loaded first. Scoping those lookups to the actor's own world is most of GT-1.

**Alternatives rejected.** Each client loading only its own world (needs per-peer visibility and a load handshake per traveller; kept as a later optimisation). Sub-viewports with separate 3D worlds (moves too much stable code). A connection or a process per world (the host is also a player). Operatives owned by the session and teleported (removes `Players` from every world scene, which every suite addresses).

**Consequences.** GT-1 to GT-3 are rewritten in the master plan. The host split planned in D-008 is no longer a prerequisite of travel and stays as risk R11. The four existing missions remain single-world and unchanged; travel is a new kind of mission entry.

**Not established.** Frame time on the host with two worlds, load time and memory on clients, and movement feel 2 km from the origin. GT-1 measures the first before any travel is built.

## D-017 — Rules for a split team

**Accepted (owner, 14 November 2026).** Four answers given to the GT-0 design:

| Question | Decision |
|---|---|
| How many places are live at once | The SGC plus one offworld site |
| When the mission fails | When every operative, in either place, is down |
| Where a late joiner arrives | In the SGC |
| When the gate can be used | Out at any time during the mission; home only after the objectives are complete |

**Defaults set by the design, not by an owner.** The mission succeeds when the objectives are complete and no standing operative remains offworld, provided at least one came home. The SGC is quiet while a team is away. Either can be changed without changing D-016.

**Consequences.** A whole away team can be down while the mission continues, if someone in the SGC is standing. Bleed-out is 20 seconds, so a rescue through the gate only works for a rescuer already beside it. The SGC needs an "abort mission" control so that players are not forced to leave the session (GT-2).


## D-018 — First community asset: crates dress the SGC ammo stations

**Recommended (AP-1c, 16 November 2026; owner art review pending).** The CC0 Poly Haven "Plastic Crate 02" dresses the two SGC armoury ammo resupply stations as a 3 × 3 × 4 stack. The stations' 1.6 × 1.0 × 1.2 m CSG boxes stay as their collision and interaction bodies and stop being drawn; the crates are a collision-free `MultiMeshInstance3D` child. Record: [AP-1c review](reviews/2026-11-16-ap1c-plastic-crate.md).

**Why this asset.** The handoff's first choice, the Sketchfab M9, needs an account download that was not available. The crate is the documented CC0 fallback.

**Why there.** Those boxes take whole crates at a uniform 0.984 scale with no more than 0.11 m to spare, so the visual matches the collision. The modular cargo-room crates would need a stretch of up to 15 % or would leave 0.28 m of invisible collision, and they are TA-1 cover.

**Why the box is kept, not replaced.** Its collision, size, script, interaction and every test that addresses `AmmoCrate1` stay valid, and the baked SGC navigation was built from it. A box that is not drawn (`transparency = 1`, no shadow) still collides; `visible = false` would also hide the crates under it.

**Material.** The source asks for glTF `BLEND` but its JPEG base colour has no alpha, so it is drawn opaque. The source orange is tinted olive to sit with the armoury, its ARM occlusion channel is wired, and mipmaps are generated. All of this happens at runtime; the committed GLB keeps the source material.

**Consequences.** About 385,000 more triangles when both stacks are in view (+0.2 to +0.5 ms GPU on an RTX 3060), because runtime LOD generation did not complete on this mesh. The third-person camera does not fade a stack that hides the player, as it fades the invisible box instead. Owners may change the tint (`CrateStackVisual.DEFAULT_TINT`) or turn the dressing off per station (`imported_crate_visual`).

## D-019 — Realistic weapons: conversion, finish and sharing

**Recommended (AP-1d, 16 November 2026; owner art review pending).** Record: [AP-1d review](reviews/2026-11-16-ap1d-beretta-m9.md).

**Conversion in the engine.** Community weapons arrive as FBX or glTF with loose texture maps. They are converted by `client/scripts/assets/pack_model_glb.gd` from a recipe kept beside the intake record, not by hand in Blender. The recipe makes the conversion repeatable and reviewable, needs no tool beyond Godot 4.4.1, and keeps the creator's geometry, UVs and units; orientation and sockets stay in the game wrapper. Textures are downscaled to 1024² for weapons held at arm's length.

**Finish.** The AP-1a rule stays: imported weapons have metallic 0 at runtime (D-015), while the GLB keeps the creator's metallic map. The M9 reads as grey rather than blued steel; captures of both are in the record for the owner to choose.

**Sharing.** Each weapon GLB is parsed once per session and kept as a `PackedScene` on the tree root. Every operative's copy shares meshes and materials, so drawing a sidearm no longer decodes textures on every peer.

**Consequences.** Credits must reach players before a build is distributed, because CC BY assets now ship. Realistic models may carry manufacturers' markings; licences from modellers do not cover trademarks.

## D-019 — SAW COLLADA staging and source vertex colours (AP-1f)

16 November 2026. The downloaded M249 contains a nested COLLADA scene. Import it in an isolated Godot staging project outside `client/`, then use the existing recipe-driven packer. Keep its geometry and UVs, including the fused extended bipod, and align the measured barrel crown to the existing gameplay muzzle. Do not invent folding or reload articulation. The source has vivid per-part vertex colours; only this weapon disables vertex-colour albedo multiplication in the runtime material, preserving source data in the GLB. The review camera frames measured bounds so long weapons remain fully visible. [Evidence](reviews/2026-11-16-ap1f-m249.md).

## D-020 — Fit imported gate parts to the seven existing anchors (AP-1g)

16 November 2026. The downloaded gate has nine chevrons and a body whose rim/opening ratio cannot match both current bounds under uniform scaling. Use its glyph ring plus front/back chevron/light inserts on the seven unchanged controls; omit the incompatible body and frames. Preserve the original horizon, collision, navigation, areas, iris and DHD. Read the existing replicated chevron count in the visual adapter so snapshot and reset paths remain covered without changing authority or RPCs. Retain original visual fallback. Authorship evidence remains unresolved; on 17 November 2026 the owner authorized committing and merging this integration with the gap documented. [Measurements and evidence](reviews/2026-11-16-ap1g-stargate.md).

## D-021 — Use the existing checkout and honor merge requests

17 November 2026. The owner asked agents to stop creating extra project directories and to commit and merge the prepared asset work to main. Use the supplied checkout for implementation, testing and play. Extra worktrees, clones, sibling checkout directories and project copies require an explicit user request. Existing ignored build/staging paths remain available for generated artifacts and source intake. Preserve unrelated work in older checkouts. A request to commit and merge authorizes delivery after checks, without another confirmation. AGENTS.md is authoritative over older handoff text.

## D-022 — Earned security releases as the first EV-2 chunk

17 November 2026. Extend MissionDefinition with a small typed MissionTrigger list, currently limited to objective completion releasing exactly one named security door plus a notice. MissionEvents acts only on the host, alongside Objectives and Alert; WaveManager remains the SGC director. Apply temporary mission locks after structural navigation validation and before patrol startup, preserve the native layout, and validate that each objective can earn its gate release. Keep door replication/occupancy/AI behavior in ModularDoor. Defer early peer snapshots until host initialization, make fired IDs monotonic and notices live-only, and stop actions when the result is final. Retry creates fresh state. Add further trigger/action types only with a mission that uses them. [Contract](maps/mission-events.md), [evidence](reviews/2026-11-17-ev2-1-objective-doors.md).

## D-023 — Consume raised alarms with the existing mission timer

17 November 2026. Sprint 3 adds only `alarm_raised → start_timer` to `MissionTrigger`, consumed by the standalone Alarm Escape variant. Defaults preserve objective-completion resources. `MissionEvents` observes the existing `MissionAlert`, checks real host state at runtime and initialization, and shares the one-shot action path, clock, notices, snapshots and final-result lifecycle from sprint 2. Do not add a second director or alarm RPC. Require a valid alarm console, an empty objective binding and the existing single-timer limit; reject alarm-driven door releases so objective-gate topology validation remains sound. Quiet console/runner prevention stays in MissionAlert. The native layout is reused unchanged. [Brief](maps/briefs/alarm-escape.md), [contract](maps/mission-events.md), [evidence](reviews/2026-11-17-sprint3-alarm-escape.md).

## D-024 — Bounded alternate-entrance flanks on modular levels

18 November 2026. TA-2 chunk 1 extends LevelNavigator/JaffaAI rather than adding a squad director. One nearby trailing sentry with a visible target can flank when an earlier rank is already engaged. Use the native room graph with live locks, exclude the direct final connection, and validate socket/navmesh legs to another entrance. Commit that route so lock/stall replanning cannot undo the tactical choice. Navigate to a bounded last sighting, never an unseen live target transform; retire on invalidation, incapacitation, alarm priority or mission end. Existing cover/investigation is the fallback. Replicate the flank flag and existing pose; clients run no planner. No layout edits or extra RPCs. Suppression and friendly tactics remain future chunks. [Contract](maps/modular-flanking.md), [evidence](reviews/2026-11-18-sprint4-modular-flanking.md).

## D-025 — Exchange compatible active reserves on the host

18 November 2026. CO-2 chunk 1 adds a separate rebindable B action for an aimed human teammate. Author finite ammunition types on the weapons; choose the transfer amount on the server from donor reserve, recipient magazine size and remaining reserve capacity. Commit both reserve writes before signals, then reuse weapon snapshots and gate-travel inventory capture. Authenticate the donor, validate same world, live standing actors, 3 m reach, torso line of sight, reload state and both current weapon IDs. Host-spawned incarnation tokens and monotonic intent sequences retire requests across retry/handoff and reject replays. A 500 ms successful-transfer cooldown limits repeated presses. No client inventory prediction or new inventory manager. The HUD shows an advisory offer and both participants receive the accepted amount. [Contract](plans/ammunition-sharing.md), [evidence](reviews/2026-11-18-sprint5-ammunition-sharing.md).

## D-026 — Finish the corridor theme through existing cosmetic slots

18 November 2026. Sprint 6 recovers GA-2 part 1 from the mixed historical commit and the unfinished junction entries, preserving that checkout and excluding later room/gameplay work. Extend the generator to `room01`–`room09`; native production geometry remains authoritative. Derive connected floor runners from real header directions, tile them without overlap, wrap corner reveals through their bronze/gold finish and finish both lintel faces to accommodate existing header offsets. Keep the 5 mm high-level gold allowance within slot tolerance; do not move headers or collision as part of this art milestone. Prove neutral/themed structure/navigation equality on the production compound and a connected CLI-authored gallery, and provide controlled captures with explicit owner art acceptance still pending. [Brief](maps/briefs/goauld-corridor-expansion.md), [evidence](reviews/2026-11-18-sprint6-goauld-corridors.md).

## D-027 — Preserve MP5SD fidelity within an explicit measured exception

18 November 2026. Sprint 7 uses the owner-downloaded WillyG99 CC BY 4.0 MP5SD body, omitting its optional red-dot sight because the existing weapon has no optic attachment behavior. Measure the source +X suppressor crown and fit a cosmetic wrapper to the unchanged muzzle; source material names require UV/render comparison before map pairing. Retain two 2K lossless material sets rather than applying the historical 1024 recipe size universally. Their shared decoded mip chains occupy 117.33 MiB: an explicit 128 MiB work-order exception to the provisional 64 MiB weapon target, not a new default. Record the roughly 399 ms cold parse separately from cached copies and short GPU samples. Sprint 10 owns broader weapon LOD/loading review; Sprint 23 owns Carter's rig/grips. D-015 remains the runtime finish while source metallic data and comparison captures stay available for owner review. [Evidence](reviews/2026-11-18-sprint7-mp5-intake.md).

## D-028 — Preserve mapped steel with a local work light

24 November 2026. Sprint 13 binds shared StandardMaterial3D resources to existing SGC drawing meshes. The gate ramp keeps its source metallic map and gains a single bounded work light. A fixed-camera probe experiment improved steel brightness and increased median GPU time from 1.10 ms to 2.18 ms in that view. The probe is available in the review helper. D-015 still governs Jaffa armour and the established weapon finish. [Measurements and views](reviews/2026-11-24-sprint13-sgc-embarkation.md).

## D-029 — Offworld GDO opens SGC Iris unless unsafe (`DEC-01`)

**Accepted (owner, 2 December 2026).** Valid 4-beat offworld GDO IDC authorization automatically commands SGC's Stargate Iris open on the home world (`TECH-01`), **unless** SGC is in a hazardous foothold/malfunction/safety lockout state (`is_iris_opening_blocked`), in which case extraction must wait until SGC is cleared or teams must fall back/dial an alternate sanctuary (e.g. Alpha Site).

## D-030 — Diegetic stealth default with accessibility beacon toggle (`DEC-02`)

**Accepted (owner, 2 December 2026).** Stealth and rescue missions do not leak target positions through solid walls by default (`no_depth_test` beacons hidden outside immediate sight/proximity), while retaining an explicit accessibility toggle so players can opt into waypoint markers when desired.

## D-031 — Blender tooling approved for character/mesh production (`DEC-03`)

**Accepted (owner, 2 December 2026).** Blender (`4.2.23 LTS` installed outside `client/`) is approved for character rigging, armor pauldrons, humanoid survivor replacement (`Lt. Vance`), and repeatable GLB/UV/bake pipelines ahead of Sprint 50.

## D-032 — Non-commercial open-source fan project status (`DEC-04`)

**Accepted (owner, 2 December 2026).** Team Discovery Channel is strictly a personal non-commercial open-source Stargate fan research and game project. Keep MGM/Stargate IP notices clear, avoid monetization, and maintain strict CC0/CC-BY provenance (`ATTRIBUTIONS.md`, excluding `CC BY-NC` and rips).

## D-033 — Lobby cleanup, UAT consolidation & post-Sprint-53 faction deferral (`DEC-05`)

**Accepted (owner, 2 December 2026).** Expose difficulty mutators and run seeds directly in Lobby, consolidate UAT maps behind a clean developer/CLI surface, drop `"GREYBOX"` mission labels, defer `Asgard`, `Tok'ra`, and `Replicator` architecture/factions until after Sprint 53 human playtest acceptance, and remove the redundant root `beretta-m9.zip` copy (preserving the original in `~/Downloads/`).
