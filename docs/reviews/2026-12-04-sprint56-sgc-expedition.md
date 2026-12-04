# Sprint 56 Review — SGC Mission Start Around One Expedition & Level 27 Graybox Extension

**Date:** 4 December 2026  
**Checkout:** `/home/flax/games/Team-Discovery-Channel` (branch `docs/sgc-operation-sprints` on top of Sprints 48–55 working tree)  
**Scope:** Sprint 56 from [`docs/plans/sgc-operation-sprints.md`](../plans/sgc-operation-sprints.md) and [`docs/plans/sgc-operation-design.md`](../plans/sgc-operation-design.md), including integrating verified Sprints 54 (camera containment) and 55 (firing presentation) into the user's primary checkout.  
**Human acceptance status:** **OPEN (`D-011`)** — technical, architectural, enclosure, multiplayer, dedicated-server, and Forward+ GPU visual checks passed; first-time player 2-player runtime sign-off awaits owner playtest.

---

## 1. Level 27 Briefing Room Extension — Dimensioned Plan & Section

Region `BRIEFING_ROOM` in [`SGCMapDefinition.gd`](../../client/scripts/map/SGCMapDefinition.gd) and [`sgc.tres`](../../client/resources/maps/sgc.tres) was extended south from `Rect2(-7, 8, 14, 14)` (`Z: 8..22`) to `Rect2(-7, 8, 14, 18)` (`Z: 8..26`) while keeping `regions.size() == 26` and preserving all 268 custom asset/PBR slot bindings (`802` art slots, `708` baked navigation polygons).

### Dimensioned Plan View (Level 27, Floor `Y = +5.50 m`, `X: -7.0..+7.0`, `Z: 8.0..26.0`)

```text
NORTH (Overlook into Gate Room Y=0..12)  Z = 7.70..8.10
+-----------------------------------------------------------------------+  Z = 8.00
|  [Spiral Stairs]  |            NORTH OVERLOOK CORRIDOR                |
|  Hole X:-6.9..-2.1|  (Clear depth: 4.25 m from glass/shutter to table)|
|  Z: 9.6..14.4     |                                                   |
|  Top Landing      |      +-----------------------+  Z = 12.25         |
|  X:-6.8..-5.4     | [Ch] |                       | [Ch]               |
|  <-- West Portal  |  W1  |   CONFERENCE TABLE    |  E1   (East Portal |
|  Security (-7,15) |  W2  |   center (1.15, 15.0) |  E2    to Gen Office|
|                   |  W3  |   2.40 x 0.80 x 5.50  |  E3    at +7, 15)  |
|  (West Aisle:     |      +-----------------------+  Z = 17.75         |
|   1.30 m clear    |                                                   |
|   rail-to-chair)  |       (East Main Approach: 3.80 m clear)          |
|                   |                                   [BriefingSpawn] |
|                   |   SOUTH CIRCULATION GALLERY       (4.5..5.7, 19.. |
|                   |   (Gallery + Bay depth: 6.25 m)    20.6)          |
|                                                                       |
|            +-------------------------------------------+              |
|            |    STANDING BAY (Z = 22.0..24.0)          |              |
|            |          [SGCBriefingTerminal]            |  Z = 24.30   |
|  [PrecautionsBoard]     [MapWallBoard]     [IntelBoard]|  Z = 25.72   |
+-----------------------------------------------------------------------+  Z = 26.00
West X = -7.00                                                East X = +7.00
```

### Section Cut (West-to-East / North-to-South Vertical Stack)

- **Sublevel 26 Support:** Floor `Y = +11.0 m`, ceiling `+14.8 m` (`STAGING` / `SUPPORT_CORRIDOR` / `STORAGE`).
- **Sublevel 27 Briefing Room:** Floor `Y = +5.50 m`, ceiling underside `Y = +9.30 m` (`3.80 m` clear height; beam soffits `+9.12 m`).
  - `BriefingMapEvidenceWall` boards mounted flush against south wall (`Z = 25.72`, centered `Y = 7.72 m`, `0.12 m` depth).
  - `SGCBriefingTerminal` pedestal (`1.2 × 1.1 × 0.6 m`) at `(0.0, 5.50, 24.30)`, screen angled toward `-Z` (`+30°` tilt), anti-glare matte CRT surface (`roughness = 0.85`).
  - `Level28Complex/ControlRoomMezzanine/SignControl` relocated downward inside Control Room (`Y = 3.1` relative = `+4.60 m` world Y, below Control Room ceiling `+5.00 m`) so zero text protrudes through the Level 27 extended floor.
- **Sublevel 28 Control Room & Gate Atrium:** Control Room mezzanine floor `Y = +1.50 m`, ceiling `+5.00 m`; Embarkation floor `Y = +0.00 m`, Gate Platform `Y = +2.00 m`, Gate Ring center `(0, +4.30, -15.0)`.

### Measured Collider Clearances (Verified in `test_sprint56_sgc_expedition.gd`)

| Zone | Bounding Colliders | Clear Space | Target | Status |
|---|---|---|---|---|
| West single-file aisle | `SpiralHoleEastGuard` (`-2.05`) to `ChairWest1` (`-0.75`) | **1.30 m** | `>= 1.20 m` | PASS |
| East main approach | `ChairEast3` (`+3.05`) to `BRIEFING_ROOMWall3` (`+6.85`) | **3.80 m** | `>= 2.00 m` | PASS |
| North overlook strip | `WallNorthLowerRail`/`Shutters` (`Z = 8.00`) to `ConferenceTable` (`12.25`) | **4.25 m** | `>= 2.00 m` | PASS |
| South gallery + standing bay | `ConferenceTable` (`Z = 17.75`) to `SGCBriefingTerminal` (`24.00`) | **6.25 m** | `>= 2.00 m` | PASS |
| Stair landing -> Command Office | Two simultaneous `0.4 m` radius capsules (`Z = 20.5`, bay reader at `Z = 23.2`) | Unobstructed | Independent | PASS |

---

## 2. SGC Expedition Loop Delivered (`travel_infiltration`)

- **Spawn & Orders (`GateRoom.gd`, `MissionSession.gd`, `SGCBriefingTerminal.gd`, `HUD.gd`):**
  - Operatives on standalone `MISSION_TRAVEL_INFILTRATION` spawn along the Level 27 briefing approach (`BriefingSpawns`), while `MISSION_SGC_DEFENSE`, `MISSION_SGC_UAT`, campaigns, and other public missions preserve their existing Level 28 spawns.
  - Interacting (`[E]`) with `SGCBriefingTerminal` opens `ExpeditionBriefingModal` answering what happened, what must come back, unknowns, armoury precautions/options, and how to return, synced live to the 3 `BriefingMapEvidenceWall` boards.
  - Only the commander (`peer 1` on solo/listen; `commander_peer_id()` dynamically assigned to the first connected peer on dedicated servers with `is_dedicated_session` replicated) can authorize or hold/revise orders; `[TAB]` (or `[O]`) toggles the compact non-blocking `BriefRecapPanel` while moving.
- **Independent Armoury & Recoverable Control Room Dialing (`ArmoryResupplyStation.gd`, `ArmoryArmorStation.gd`, `DHDDialer.gd`, `SGCDialingConsole.gd`):**
  - Premature dialing before host authorization is rejected cleanly with actionable feedback (`"ORDERS NOT AUTHORIZED — AUTHORIZE EXPEDITION AT LEVEL 27 BRIEFING TERMINAL FIRST"`), flashing `"ORDERS REQ — LVL 27"` without locking the console.
  - Holding/revising orders invokes `release_stale_dial()`, cancelling any in-progress dialing and closing any pending dialing ring; dropping dialer distance/health cleanly frees the console; a duplicate dial request while outbound wormhole is active cannot start a second operation.
  - Checking `AmmoCrate`, `WeaponRack`, or `ArmoryArmorStation` logs readiness + GDO confirmation and brief-informed kit notes in `session.armoury_readiness`, synced to all peers and Level 27 displays.
  - Fixed `MissionSession.apply_state()` so `primary_weapon_id` and `secondary_weapon_id` chosen in SGC Armoury carry faithfully across gate transit; fixed `MissionSession.broadcast_expedition_state()` and `DHDDialer._send_denial()` to use `SGCNetworkManager.mission_rpc()` so delayed-loading peers never receive premature RPCs.
- **Physical Return & Playable SGC Debrief (`MissionSession.gd`, `HUD.gd`):**
  - Returning through the offworld DHD (7-chevron Earth address + 4-beat GDO IDC) places returnees on the SGC ramp in `ExpeditionPhase.DEBRIEF_READY`, closes gates cleanly, and keeps returnees alive and mobile to walk up to Level 27 `SGCBriefingTerminal` and view the updated Map & Evidence Wall.
  - The debrief states separately who returned, who stayed home-only at SGC, who was lost, what evidence reached Earth, and how the next assignment changes, with a truthful failure/abort follow-up (`OPERATION ABORTED`) and clean `RETRY EXPEDITION` / `RETURN TO LOBBY`.

---

## 3. Automated & Visual Evidence Register

All Godot checks executed headless at `--fixed-fps 60` under `flock /tmp/tdc-godot-network-tests.lock` with isolated `XDG_*` under `build/sprint56/xdg/`. All **26 suites passed** on the final code state:

- **Sprint 56 New Suites:**
  - `client/tests/test_sprint56_sgc_expedition.gd` — **PASS** (collider clearances, stair/lift walks, closed shutters, alarm, 2-capsule simultaneous passage, camera sweep, premature dial, `[TAB]` recap, order revision stale-dial reset, Armoury MP5SD carryover, DHD+GDO return, playable `DEBRIEF_READY` ramp -> Level 27 walk, abort & retry)
  - `client/tests/test_sprint56_sgc_expedition_multiplayer.gd` — **PASS** (2-process ENet Listen Host + Guest: guest read-only vs host authorization, wall/HUD sync, independent Armoury + Control Room prep, interrupted dial handoff, partial loss debrief, restart)
  - `client/tests/test_sprint56_sgc_expedition_dedicated.gd` — **PASS** (3-process ENet Dedicated Server + 2 Clients: dedicated commander assignment, late joiner brief sync, independent prep, physical gate trigger crossing both ways, zero-loss return & playable debrief)
- **Updated Legacy Suites:** `test_gate_travel.gd`, `test_gate_return.gd`, `test_gate_return_multiplayer.gd` — **ALL PASS**
- **SGC Enclosure, Architecture, Routes, AI, Defense, Camera & Firing:** `test_sgc_enclosure.gd`, `test_sgc_map_contract.gd`, `test_sgc_map_routes.gd`, `test_sgc_uat_architecture.gd`, `test_sgc_ai_wayfinding.gd`, `test_sgc_lift_routes.gd`, `test_sgc_decals_and_textures.gd`, `test_sprint7_level27_smoke.gd`, `test_sgc_result_multiplayer.gd`, `test_sgc_result_dedicated.gd`, `test_sprint48_gate_iris_and_lobby.gd`, `test_sprint54_camera_containment.gd`, `test_sprint55_firing_presentation.gd` — **ALL PASS**
- **HUD, Campaign, Carryover & 4-Player Delayed Join:** `test_buffer_lockout_hud.gd`, `test_gate_travel_multiplayer.gd`, `test_campaign_progression.gd`, `test_campaign_multiplayer.gd`, `test_ammunition_sharing_travel.gd`, `test_four_player_join_multiplayer.gd`, `test_four_player_join_dedicated.gd` — **ALL PASS**
- **Forward+ GPU Visual Review (`NVIDIA GeForce RTX 3060`, `1440×900`, `build/sprint56/captures/`):**
  - `01_l27_briefing_overview.png` — table, chairs, aisles, spiral rail, overlook sightline to Stargate
  - `02_l27_standing_bay_orders.png` — `SGCBriefingTerminal` (anti-glare CRT centered text) + 3 `BriefingMapEvidenceWall` boards in `AWAITING_ORDERS`
  - `03_l27_briefing_shutters_alarm.png` — `BriefingBlastShutters` sealed + red emergency lighting
  - `04_l27_standing_bay_debrief.png` — wall boards dynamically updated after P3X-421 return (`DEBRIEF_READY`)
  - `05_hud_orders_modal.png` — `ExpeditionBriefingModal` with 5-part brief & `AUTHORIZE ORDERS`
  - `06_hud_moving_recap.png` — live operative with `[TAB]` compact `BriefRecapPanel`
  - `07_hud_playable_debrief.png` — live operative filing `SGC DEBRIEF` at Level 27 after returning on the ramp

---

## 4. Launch Command & 2-Minute Human Playtest Script (Two-Player Acceptance `D-011` Remains Open)

**Launch right from this checkout (clean isolated save dir recommended or standard desktop launch):**

```bash
cd /home/flax/games/Team-Discovery-Channel/client
/home/flax/bin/godot --path . -- --mission travel_infiltration
```

For a two-player local check, open one Host instance with `--mission travel_infiltration` (click **Host**, then **LAUNCH TRAVEL MISSION**) and a second Guest instance joining `127.0.0.1` (`2424`).

**2-Minute Playtest Verification:**
1. Both players spawn on Level 27 near the Briefing Room approach; verify walking around both sides of the conference table, behind the terminal bay, and past the spiral stairs without snagging or camera clipping.
2. Have the Guest inspect `SGCBriefingTerminal` (`[E]`) — confirm orders show as awaiting Host; try dialing Control Room early to confirm clear `"ORDERS NOT AUTHORIZED"` guidance.
3. Have the Host authorize orders (`AUTHORIZE ORDERS`), close modal (`Esc`), and press `TAB` while jogging downstairs (`SGCElevator` or stairs) to read the compact Orders Recap.
4. Split up on Level 28: one player swaps to `MP5SD` / checks munitions & armor in the Armoury while the other dials the 7-chevron outbound sequence in the Control Room.
5. Cross the Stargate together, complete `Goa'uld Outpost` objectives, dial Earth + 4-beat GDO IDC on the offworld DHD, step back onto the SGC ramp (free to move!), walk back up to Level 27 to inspect the updated Evidence Wall, and click `FILE DEBRIEF & CONCLUDE`.
