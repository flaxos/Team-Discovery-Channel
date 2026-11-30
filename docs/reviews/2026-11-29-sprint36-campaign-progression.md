# Sprint 36 — Campaign Progression on Listen and Dedicated Servers

**Date:** 29 November 2026  
**Scope:** [Sprint 36 brief](../plans/operation-quality-sprints.md#36--campaign-progression-on-listen-and-dedicated-servers) (`Operation Ha'tak Strike` listen, fresh-process resume, and dedicated-server progression).

## Root Causes Closed

1. **Stage advance reloaded Stage 1 compound (`CampaignManager`, `MainGameCoordinator`, `NetworkManager`):**
   - `CampaignManager.start_campaign()` and `load_from_disk()` previously overwrote `NetworkManager.selected_mission_id` from `campaign_operation` to `"travel_infiltration"`. When `advance_to_next_stage()` tried `net.set_mission("travel_mothership")` during an active session (`net.mission_started == true`), `NetworkManager.set_mission()` rejected it, leaving `MainGameCoordinator._load_gate_room()` reloading `GoauldInfiltrationMission.tscn` while the HUD and Level 27 terminal showed Stage 2 labels.
   - **Fix:** Keep `NetworkManager.selected_mission_id == MISSION_CAMPAIGN_OPERATION` throughout active campaigns and resolve `{home_scene, site_scene, site_mission_id}` in `MainGameCoordinator._resolve_launch_spec()` from `CampaignManager.get_current_mission_id()`. Standalone missions deactivate in-memory campaign state without deleting the on-disk save (`deactivate_without_deleting_save()`).

2. **Fresh-process active-run disk resume & stable guest identity (`CampaignManager`, `Lobby`, `NetworkManager`, `MissionSession`, `GateRoom`):**
   - `Lobby` never inspected `user://campaign_save.json` on startup, silently overwriting saved runs back to Stage 1; `squad_carryover` was keyed strictly by transient ENet `peer_id`.
   - **Fix:** Added non-mutating `peek_saved_campaign()` / `has_saved_campaign()` and `resume_saved_campaign()` on `CampaignManager`; added host Lobby Resume vs `START NEW CAMPAIGN` (resetting active save while preserving `career_records`, verified inside `1280×720`); added persisted `NetworkManager.get_local_player_identity()` (`--profile-id` override or persisted profile token + normalized callsign) passed in `register_player()` and captured in `MissionSession.capture_state()` so returning guests recover spent supplies across host restarts and changed ENet `peer_id`s without leaking across distinct guests (preserving v1/v2 save compatibility).

3. **Dedicated-server campaign launch & concurrent remote *Proceed* advance (`MainGameCoordinator`, `NetworkManager`, `HUD`):**
   - Dedicated boot bypassed the lobby campaign initializer, and `HUD._on_return_pressed()` blocked every non-server peer from advancing.
   - **Fix:** `MainGameCoordinator._ready()` initializes `CampaignManager.start_campaign()` on dedicated `campaign_operation` boot; `NetworkManager.request_advance_campaign_stage()` / `request_dedicated_campaign_advance(expected_stage_index)` lets connected ready clients advance on dedicated servers with server-side victory (`can_advance_current_stage()`), `expected_stage_index`, and `restart_pending` guards so concurrent client clicks trigger exactly one transition to Stage 2 while failed stages stay retryable and late joiners sync the active stage.

## Verification

- `test_campaign_progression`: Verified real `LobbyUI` launch -> Stage 1 (`GoauldInfiltrationMission.tscn`) -> real HUD *Proceed* -> Stage 2 (`GoauldMothershipBoardingMission.tscn`) physical travel & manifest console interaction -> Stage 2 retry staying on Cargo Bay -> real HUD *Proceed* -> Stage 3 (`GoauldMothershipObjectiveMission.tscn`) physical travel, Engineering reactor sabotage & Bridge helm override -> finale.
- `test_campaign_persistence`: Verified `peek_saved_campaign()`, `resume_saved_campaign()`, Lobby Resume vs `Start New Campaign` preserving `career_records` within `1280×720`, stable guest-identity carryover across new transient `peer_id`s, and non-collision on reused `peer_id`s.
- `test_campaign_multiplayer`: Verified fresh-process host restart + Lobby Resume + returning guest (new `peer_id`) restoring Stage 2 Cargo Bay scene, seed, variation, and spent supplies for both host and guest.
- `test_campaign_variation_multiplayer` & `test_campaign_variation_dedicated`: Verified dedicated auto-init without manual `start_campaign()`, real Cargo Bay scene & definition on server and both clients, rejection of pre-victory advance, simultaneous two-client *Proceed* producing exactly one Stage 1→2 transition, and late-join sync.
- `test_campaign_definition`, `test_mission_selection_uat`, `test_gate_travel_multiplayer`: Verified standalone mission selection, SGC UAT, and standalone travel regressions remain intact.
