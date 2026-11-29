# Sprint 41 Review — First Expedition Briefing & Discovery

- **Date:** 29 November 2026
- **Sprint:** 41 (`Brief two players for their first expedition`)
- **Base revision:** `ffa4260` (`main` after Sprint 40)
- **Technical status:** Verified (targeted suites + fast PR CI)
- **Human two-player playtest status:** Pending (time-to-departure and uncoached help-request observations require a live two-human session; all automatable fresh/resumed/guest-at-home briefing surfaces verified)

## Briefing Discovery Audit & Fixes

1. **Why first-time players missed the Level 27 Briefing Terminal:**
   - Operatives spawn in SGC Level 28 Armoury (`42, 0.1, 34`), with a direct path to the Control Room Dialing Console and Stargate without crossing Level 27.
   - Previously `GateRoom` displayed only `"TRAVEL MISSION: DIAL STARGATE TO DEPLOY AWAY TEAM"` on the HUD objective strip, giving no stage target, no intelligence objective, and no pointer to Level 27 or the Control Room.
2. **Minimum missing information added across existing surfaces:**
   - **Campaign resource (`client/resources/campaigns/operation_hatak_strike.tres`):** added per-stage `hud_deployment_brief` strings naming the target, intelligence/objective wanted, and deployment console for Stages 1–3.
   - **Lobby (`client/scripts/net/NetworkManager.gd` + `client/scripts/ui/Lobby.gd`):** updated the fresh `Operation Ha'tak Strike` lobby description to state Stage 1's target (Goa'uld outpost), intelligence wanted (Ha'tak ring access codes), and deployment point (SGC Level 28 Control Room Dialing Console, full briefing on Level 27) while fitting cleanly inside the 1280×720 lobby viewport. Connected `CampaignManager.campaign_state_synced` / `campaign_reset_event` in `LobbyUI` so guests and resumed Stage 2 sessions refresh live in the lobby. Standalone `goauld_infiltration` retains its standalone fiction.
   - **SGC Home HUD (`client/scripts/world/GateRoom.gd`):** added `_update_home_briefing_hud()` wired to `_ready()`, `_start_foothold_defense()`, and `CampaignManager` sync/reset signals so host, guests joining at home, and resumed Stage 2/3 runs all display the current stage banner, target, intelligence objective, Control Room dial prompt, and Level 27 terminal pointer.
   - **Level 27 Briefing Terminal (`client/scripts/props/SGCBriefingTerminal.gd`):** added explicit `DEPLOY: LVL 28 CONTROL ROOM DIALING CONSOLE` line above the gate chevron address.

## Verification

- `test_campaign_definition`: verified authored `hud_deployment_brief` metadata on Stages 1–3.
- `test_mission_selection_uat`: verified fresh campaign lobby briefing names target, intel wanted, and deployment point within 1280×720 viewport bounds; standalone infiltration stays accurate to standalone fiction; SGC Defense and both UAT missions remain selectable.
- `test_campaign_multiplayer`: verified ENet guest at home sees Stage 1 target/intel/Control Room/Level 27 terminal cues and updates automatically to the Stage 2 Ha'tak Cargo Bay ship-boarding assignment when the host advances.
