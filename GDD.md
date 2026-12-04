# Stargate SG Extraction

**A squad goes through the Stargate to answer a question, acts on what it finds, and gets its people home.** One operator at the command terminal can learn where the Ha’tak is going. The other can hear the patrol coming back. Both should have something worth telling the other.

Reconciled on 3 December 2026 against local main (Godot 4.4.1, native ENet; Sprints 48–53). This is a personal non-commercial open-source fan research/game project ([D-032](docs/DECISIONS.md)). The rules and catalogue below reflect that baseline. The founding commitment is two friends walking through the gate, encountering Jaffa and dialing home under pressure. The game supports solo play and up to four operatives. [Team contract](TEAM_CONTRACT.md) · [Delivery roadmap](ROADMAP.md)

## The design target

Build the operation for two people first. Give them incomplete but actionable information, time to read a situation and a reason to tell each other what they see. Let a quiet approach conserve attention and resources. Let a discovered squad recover by making a new decision. Give extraction a consequence even on a perfect stealth run: someone must bring the intelligence home.

**Proposed order of emphasis:** discovery gives the operation its purpose, cooperation changes how the team carries it out, and escalation gives a plan gone wrong a playable ending. Players should be able to name what they discovered, what their partner did that mattered, and what they would try on a replay. Relative emphasis and preferred session length remain owner decisions.

**Future public mission flow.** Start every operation in the SGC. Read the orders at Level 27, prepare at the armoury and control room, step through the gate and report back with the people and discoveries recovered. An SGC Defense breach changes the assignment to an emergency defense and possible outbound evacuation. Move map selection into the SGC orders flow as each operation gains a complete brief and resolution. The expanded briefing room, mission builder, tutorial and episode structure are scoped in the [SGC operation design](docs/plans/sgc-operation-design.md) and [future sprints](docs/plans/sgc-operation-sprints.md).

### Reference operation · recover the Ha’tak ring codes

The first stage of Operation Ha’tak Strike supplies the fiction, compound and rules. The following beats specify the intended experience. Wording and presentation are design proposals. The authored generator already releases command security, and the stage already awards cargo-bay coordinates and a ring frequency. [Campaign stages](client/resources/campaigns/operation_hatak_strike.tres) · [Compound objectives and encounters](client/resources/missions/goauld_infiltration.tres)

| Beat | What players should know or decide | How to judge it in play |
|---|---|---|
| SGC briefing | Command knows the outpost holds the ship’s transit records. The squad needs its destination and a way aboard. Pick a loadout and agree who will watch the approach. | Before dialing, each player can explain what they are bringing back. |
| Arrival | The checkpoint is a direct, guarded way in. The service approach trades speed for a chance to observe the patrol. Make the first junction readable from the arrival side. | A new pair describes two plausible approaches before committing. Record what they actually saw. |
| First contact | One player watches the sentry or alarm station while the other moves. A suspicious guard gives them a chance to pause, divert or press on. | A player can explain why the guard reacted and whether an alarm actually sounded. |
| Generator | Cutting power releases command security upstairs. The useful information is the destination, the way up, and what is now accessible. | Starting at the generator, the pair finds the ascent without coaching and can explain why it is heading for command. |
| Upper command | The operator retrieves the codes. Their partner chooses a job such as watching the approach, locating the exit or recovering a teammate. A quiet squad can leave quietly. | Both players describe a contribution. The discovery is intelligible to the player who did not use the console. |
| Return | Read the squad’s condition and choose when to break contact, revive or leave. Regrouping at the site and crossing the open horizon are distinct actions. | The pair can predict when the mission will end and who will be recorded as lost. |
| Debrief | Account for the people and intelligence brought home. The destination and ring frequency explain the cargo-bay deployment that follows. | Asked what the team can do now, a player names the next destination and why it is accessible. |

The historical solo run took 58 lower-deck room entries between the last reinforcement fight and the first ascent. That observation identifies a place to watch on a current build. It does not tell us whether the problem was the sign, the objective prompt, the ramp sightline or the player choosing to explore. Record the first wrong turn and ask why before changing the route. [Owner run](docs/reviews/2026-11-14-owner-solo-uat.md)

## Mission catalogue at the reviewed revision

The registry defines the launch IDs. The lobby normally omits hidden entries unless already selected. Hidden missions can still have a campaign role or a direct launch path. [Mission registry](client/scripts/net/NetworkManager.gd) · [Lobby selection](client/scripts/ui/Lobby.gd)

| Entry | Access | Player-facing contract |
|---|---|---|
| `sgc_defense` | Lobby | Hold the base through three cleared incursions. Medium adds the lab-ROM upgrade. Hard also requires iris repair during a breach. Dial an authorised outbound gate and extract. |
| `goauld_infiltration` | Lobby, standalone | Insert directly in front of the Stargate, sabotage the generator, download command records, and rally at the site DHD (`dialling`) to resolve extraction. |
| `travel_infiltration` | Lobby, travel | Prepare in the SGC, emerge in front of the compound Stargate, complete its objectives, dial Earth at the DHD, and cross home (valid offworld GDO IDC auto-opens SGC's Iris unless safety-locked, [D-029](docs/DECISIONS.md)). |
| `alpha_site_rescue` | Lobby, standalone | Escort stranded operative `LT. VANCE` (`rescue_contact` + `require_survivor`) across a two-route Alpha Site complex held by stationary hostage-guarding Jaffa invaders (no SGC alarm system) and extract all standing operatives plus survivor. |
| `goauld_timed_extraction` · `goauld_alarm_escape` | Lobby, standalone | A download starts the clock in Timed Extraction. A raised alarm starts it in Alarm Escape, allowing an untimed quiet run. |
| `campaign_operation` | Lobby, linked travel | Three-stage Operation Ha’tak Strike, with host-owned progress, squad carryover and career records. Lobby exposes run seeds and mutators directly ([D-033](docs/DECISIONS.md)). |
| `offworld_village` · `travel_offworld_village` | Lobby, standalone / travel | Arrive at a secluded southern Stargate clearing safely screened from village fire, follow the pine-forest trail to a spread-out multi-building village, disable the storehouse generator relay, download garrison dispatches, and extract at the gate (or cross home to the SGC in the travel variant). |
| `sgc_uat` · `modular_extraction_uat` | UAT toggle (`show_uat_missions`) | Consolidated developer/UAT maps hidden from normal mission lists by default ([D-033](docs/DECISIONS.md)). |
| `travel_mothership` · `mothership_objective` | Normally hidden, also campaign stages | Spawn in front of the Ha'tak hangar Stargate (`Room16HangarShell`), breach via transport rings for the manifest or sabotage hyperdrive before bridge override, and extract at the gate-room DHD. |
| `tauri_alpha_site` · `outdoor_gate_site` · `travel_outdoor_site` | Normally hidden | Tau’ri outpost reconnaissance, exterior gate-to-bunker reconnaissance, and its SGC travel entry. |
| `two_worlds_dev` | Normally hidden, development | Loads two sites for coexistence checks. |

**OW-2 exterior expansion:** `offworld_village` and `travel_offworld_village` expand `OutdoorBoundary` to multiple exterior-linked buildings and doorways with plaza arrival, storehouse relay, garrison dispatches, exterior patrols and gate rally. [Outdoor boundary contract](docs/plans/outdoor-world-boundary.md)

## Mission rules that other features depend on

| Situation | Current rule | Design consequence |
|---|---|---|
| Standalone modular mission | The server advances the first enabled, unfinished objective. A reach needs a standing operative. An interaction uses a designated attachment. Extraction requires at least one standing operative and every standing operative in the zone. | An unconscious teammate can be left behind. Convey that consequence before the final rally if a brief makes rescue important. |
| Travel mission | The SGC and one site coexist. Operatives cross individually with equipment and health. Late joiners arrive at the SGC. Homeward travel opens after site objectives. | Preserve independent deployment. A player waiting at home can still go through to help. A home operator is an optional player choice. |
| End of travel | Everyone down across both worlds loses. After objectives, at least one return and zero standing offworld resolve success. A standing player who stayed home does not count as a return. The SGC also has an abort path. | An away team going down can still leave a rescue opportunity if someone is standing at home. Showing a home player as an extracted away operative would misdescribe the result. |
| Retry and joining | Shared outcomes belong to the server. Active peers receive session state. Campaign run settings and stage variation are built around reproducible retries. | Check what a joining player sees after a discovery or alarm and what disappears on retry. |
| Campaign | Cargo-bay intel leads to boarding, the manifest leads to engineering and bridge objectives, and the final debrief records the operation. The host stores campaign progress and career records separately. Carried supplies and a tier-dependent health floor affect the next deployment. | Make debrief useful for preparation. A failed run, a successful return with losses, a retry and a fresh campaign need distinguishable outcomes. |

Sources for these contracts include the owners’ split-team rules in D-017, the objective resolver, the session result calculation and the campaign manager. The default travel success rule and quiet SGC originated as design defaults. [Decision log](docs/DECISIONS.md) · [Objectives](client/scripts/mission/MissionObjectives.gd) · [Travel session](client/scripts/world/MissionSession.gd) · [Campaign state](client/scripts/campaign/CampaignManager.gd)

### The other reference mission · SGC Defense

Defense gives the gate a different job. For most of this mission danger comes **in** through the horizon. The squad earns the right to dial **out**. Incoming windows default to 38 seconds with 20 seconds of recharge. A valid outbound dial reserves the gate against the next incursion. On Medium, somebody must bring the clean ROM from the lab and upgrade the dialing computer. Hard adds an iris repair during an active breach. These are base-defense objectives. Offworld difficulty tiers use different rules. [Wave controller](client/scripts/world/WaveManager.gd) · [Player guide](docs/PLAYING.md)

**Design target.** A pair under pressure should be able to say “I have the lab run, you have the gate” and later decide when to break away together. The operator needs to know which prerequisite is missing. The defender needs to know whether the gate is admitting enemies or ready for extraction. When changing shared gate prompts, include one Defense run that moves from blocked dial to authorised outbound. A travel-mission prompt that tells the defender to rally offworld would make this mode harder to understand.

## Operatives and encounter design

| Operative | Current identity | Proposed encounter opportunity |
|---|---|---|
| SG-3 Heavy | M249, M9 and deployable M2. 150 HP, 6.0 m/s. | Decide when a loud hold is worth giving away the squad’s position while a partner moves. |
| Tech / Carter | Suppressed MP5SD, Zat, faster revives with greater recovery, two field medkits. 100 HP, 6.8 m/s. | Choose between preserving a quiet route and crossing exposed ground to recover someone. |
| Recon / O’Neill | P90, M9 and timed or remote C4. 120 HP, 7.2 m/s. | Read the next junction and call the patrol crossing. A deliberate loud intervention should cost the team its concealment. |
| Allied Jaffa / Teal’c | Heat-based staff and Zat. Plasma can drain a personal shield. 160 HP, 6.5 m/s. | Recognise a shield response, create an opening and let a partner exploit it. |

Everyone can revive, use shared field kit, move bodies and issue squad orders. Compatible finite reserves can be shared with a nearby teammate. A pair without Carter still has a recovery decision. Missions can opt into friendly Airman support and modular tactical orders. Keep mission-critical interactions accessible to each class unless a future brief explicitly introduces a different rule. [Class and gear contract](docs/plans/co2-roles-and-cover.md) · [Ammo sharing](docs/plans/ammunition-sharing.md) · [Modular squad orders](client/scripts/mission/ModularSquadOrders.gd)

**Recovery and quiet tools.** A downed operative has a 20-second bleedout window. A standard revive restores 40% health, Carter’s restores 75%. A Zat can stun, then kill, then remove a corpse across successive qualifying hits. Stunned guards and bodies can affect later patrol decisions. At a blind corner, the cost of stopping to revive or move someone is time spent exposed. Give the partner a place to observe the approach while that decision plays out. [Health and Zat rules](client/scripts/entities/HealthComponent.gd) · [Stealth coverage](client/tests/test_stealth_takedowns_and_weapons.gd)

**One, two and four players.** For a solo run, provide observation time before a mandatory interaction and a reachable exit afterward. For a pair, give the second player a view or decision the operator lacks. With four, allow players to scout, cover or regroup as pairs without obliging everyone to stand at one console. Shared rally rules still apply. The production benchmark proposed here is a first-time pair on Easy. Use higher tiers to test mastery after the first route reads well.

**Stealth and escalation.** On modular missions, patrols use sight, suspicion, sound, searches and body discovery. Doors and walls can affect hearing. An alerted guard can attempt a console run. An operator can disable a console or interrupt the runner. A completed alarm spends authored reinforcement groups and may trigger a mission-specific consequence. SGC invasion waves have their own assault detection profile. Teach the differences between being noticed, being pursued and the compound alarm sounding. Reserve a forced timer for a mission that authors one. [Alert contract](docs/maps/mission-alert.md) · [Acoustics coverage](client/tests/test_ev2_triggers_and_acoustics.gd) · [Body discovery coverage](client/tests/test_stealth_body_discovery_and_cqc.gd)

**Enemy readability.** A sentry tests observation. An officer can rally guards or accelerate the alarm. A heavy makes holding one approach costly. A grenadier forces a decision about staying in cover. The System Lord on the mothership combines a personal shield with the Kara Kesh. Introduce a recognisable cue and a recoverable first encounter before layering threats. Ask players which enemy changed their plan and how they knew. [Specialist design](docs/plans/sw3-specialist-enemies-and-boss.md) · [Finale patrol and objectives](client/resources/missions/goauld_mothership_objective.tres)

## Places, presentation and player information

Keep the three-floor SGC navigable by purpose. Level 28 contains embarkation and operations, Level 27 briefing and command, and Level 26 support. Preserve the gate silhouette, views through sealed glazing, physical stairs and lift routes. Familiar landmarks should let a returning player find the ramp under alarm lighting. In the compound, give the route to upper command a landmark a player can call out. At an outdoor site, compose the gate, approach and entrance so players can recognise the reverse journey. The enclosed room and exterior navigation contracts are different. [SGC map contract](docs/maps/sgc.md) · [Modular authoring](docs/maps/ai-level-authoring.md) · [Outdoor boundary](docs/plans/outdoor-world-boundary.md)

Use the established third-person view, shoulder aim, remappable controls and live interaction prompts. Proposed readability standard: an essential state change has a visible cue, remains recoverable after a transient message, and can be understood with sound muted or with a rebound interaction key. A teammate looking away from the terminal should still be able to answer “what changed?” Pair each alarm or gate sound with its visible state. Place signs where players actually choose a route. Preserve camera clearance, navigation, collision and gameplay anchors when dressing a space. [Player controls](docs/PLAYING.md) · [Asset workflow](docs/assets/ai-asset-workflow.md)

## Replay and progression

The campaign already has authored stage variants, run seeds, difficulty, operational modifiers, tactical grades and persistent honors. A fixed seed makes route comparisons meaningful. A new seed can vary patrols or objectives within the authored layout. The proposed reward priority is completing the assignment and recovering the team, with recognisable honors for particular ways of doing it. Preserve a satisfying loud success. Review the existing scoring before adding progression currency or power unlocks. One concrete mismatch is that “SYSTEM LORD SLAYER” currently follows Hard difficulty and does not inspect a boss kill. [Tier and scoring rules](client/scripts/mission/MissionDifficulty.gd) · [Campaign design](docs/plans/campaign-variation-and-tiers.md)

### Campaign readiness and tuning

The stage resources and disk format exist. The source review found gaps in loading the correct physical site on advance, restoring an active run from the lobby after a restart, and starting and advancing a dedicated campaign. Sprint 36 proves each through the player entry point. Sprint 38 tests Airman triage and compares open crouching with physical cover. Sprint 39 reconciles the final debrief with career history and tests whether modifiers obscure a squad loss. Treat these behaviours as open until their acceptance cases pass. [Delivery briefs for Antigravity Neon](docs/plans/operation-quality-sprints.md)

## Authoring the next feature

For a mission pitch, specify the question in the briefing, the evidence players find, the decision it enables, the pressure if discovered, the return condition and the line in the debrief that pays it off. Name a solo path and a contribution open to the second operative. List the existing mission entry and resources to reuse. Record the missing capability if a proposed verb falls outside the supported set.

Current mission data supports `reach`, `interact`, `extract`, and `rescue_contact` (`require_survivor`). Events can enable objectives, operate security doors (`release_door`/`lock_door`), start a timer and post a notice under supported conditions. By default (`objective_waypoint_markers = false`, [D-030](docs/DECISIONS.md)), target beacons stay diegetic behind cover with an accessibility override in settings. Escort expansions, remote MALP scouting, `Asgard` / `Tok'ra` / `Replicator` factions, and civilian evacuation are deferred until after Sprint 53 two-player playtest acceptance ([D-033](docs/DECISIONS.md)). [Objective schema](client/scripts/mission/MissionObjective.gd) · [Trigger schema](client/scripts/mission/MissionTrigger.gd) · [Proposed sprint briefs](docs/plans/operation-quality-sprints.md)

## Evidence and acceptance

Implementation claims refer to source and fixtures at the reviewed revision. Sprint 35 records automated four-operative and presentation checks. The dated owner session accepted the early gates on solo play and deferred the two-person checks. New playtest verdicts should name the revision, mission, peer count, route and what the players actually observed. An implementation, a recorded automated pass, an owner art decision and a human co-op verdict answer different questions. [Programme review](docs/reviews/2026-11-27-sprint35-programme-acceptance.md) · [Human playtest record](docs/reviews/2026-11-14-owner-solo-uat.md) · [Testing guide](docs/TESTING.md)
