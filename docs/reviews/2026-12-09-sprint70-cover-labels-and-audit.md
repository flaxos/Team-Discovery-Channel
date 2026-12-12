# Sprint 70 — Tactical Cover Fix, 3D Label & Destructible Polish, ENet Disconnect Hardening & Full CI Audit (9 December 2026)

## Scope & Goals

Following Sprint 69's room corner clearance and visual polish pass, Sprint 70 ran an end-to-end audit of `--profile single` (`145` suites) and `--profile multiplayer` (`68` suites), resolving every surfaced gameplay, presentation, material, and transport failure while keeping human acceptance gates (`D-011`, `D-033`) unchanged.

## Changes Delivered

### 1. Tactical Cover Verification Alignment (`security_checkpoint`)
- **File:** [`client/tests/test_co2_roles_and_cover.gd`](client/tests/test_co2_roles_and_cover.gd)
- **Root cause:** Flushing `cover_left` against the southern perimeter in Sprint 69 eliminated the exterior wedge behind the barricade, causing the test's legacy hardcoded `+Vector3(0, 0, 0.95)` test offset to land outside playable wall bounds.
- **Fix:** Updated the `cp_barricade` check to derive the open navigable `inward_dir` vector toward the `checkpoint` node and position Carter on the open cover side (`inward_dir * 1.15`) opposite the paused Jaffa shooter, restoring directional `0.35x` barricade mitigation verification across single-player, dedicated-server, and listen-server runs.

### 2. Local Nameplate Suppression & Close-Camera 3D Label Fade
- **Files:** [`client/scripts/ui/Nameplate3D.gd`](client/scripts/ui/Nameplate3D.gd), [`client/scripts/entities/JaffaAI.gd`](client/scripts/entities/JaffaAI.gd)
- **Fixes:**
  - `Nameplate3D.setup()` adds idempotent `is_connected` signal guards and `_is_local_owner()` detection across authority/HUD ownership so third-person players never see their own floating nameplate.
  - `Nameplate3D` fades and hides ally `CallsignLabel`/`HealthLabel` inside `< 1.8 m` (and beyond `> 26.0 m`), while preserving the downed revive beacon beyond `>= 1.0 m` so close teammates never obscure the player's crosshair.
  - `JaffaAI._process()` applies distance fading/culling to `_role_badge` at `< 1.6 m` and `> 26.0 m`, while keeping `_tell.position.y` keyed on `has_role_badge` so awareness tells stay cleanly above role anchors even when distance-culled (`test_sprint49_combat_stealth_sightlines`).

### 3. Unified Destructible Waypoint Labels & Charred Wreck Visuals
- **Files:** [`client/scripts/mission/MissionDestructibleTarget.gd`](client/scripts/mission/MissionDestructibleTarget.gd), [`client/scripts/mission/MissionObjectives.gd`](client/scripts/mission/MissionObjectives.gd)
- **Fixes:**
  - `MissionObjectives` sets `beacon_label.visible = not destructible` on active destructible objectives, retaining the floor ring beacon without stacking duplicate text above `HullLabel`.
  - `MissionDestructibleTarget` binds `HullLabel` through `KeybindingManager.bind_waypoint_label()` so through-wall `no_depth_test` respects player accessibility settings instead of staying forced on.
  - Added `_apply_destroyed_visuals()`, `_resolve_wreck_visual_node()` (supporting sibling prop lookup when attached to `Marker3D` nodes such as `system_objective`), and `_spawn_blast_flash()`, tilting/charring `Visuals` and extinguishing emissive surfaces on both live destruction and late-join `sync_state()`.

### 4. HUD Sector Ownership & Tau'ri Dielectric Sealed Portal Material
- **Files:** [`client/scripts/world/GateRoom.gd`](client/scripts/world/GateRoom.gd), [`client/resources/level_themes/tauri_sgc/portal.tres`](client/resources/level_themes/tauri_sgc/portal.tres)
- **Fixes:**
  - `GateRoom` matches `hud.update_sector_display(cur_sec)` when `hud.local_player != null and player == hud.local_player`, keeping sector readouts updated regardless of player node naming.
  - Switched `tauri_sgc/portal.tres` from metallic (`0.8`) to indoor matte dielectric (`metallic = 0.0`, `roughness = 0.82`, `albedo_color = Color(0.46, 0.49, 0.51, 1)`) per `D-015`, matching `goauld/portal.tres`.

### 5. Dedicated Server Simultaneous-Disconnect ENet Fix
- **Files:** [`client/scripts/world/MissionSession.gd`](client/scripts/world/MissionSession.gd), [`client/scripts/net/NetworkManager.gd`](client/scripts/net/NetworkManager.gd)
- **Root cause:** Audited failures in `test_session_lifecycle_dedicated` traced cleanly to `MissionSession._ready()` handling `multiplayer.peer_disconnected` synchronously when the dedicated commander peer disconnected in a multi-client batch (`hud_leave`): `_refresh_dedicated_commander()` picked a peer whose UDP disconnect had already reset libenet's `channelCount = 0` before its `peer_disconnected` signal popped from `ENetMultiplayerPeer::poll()`, causing `broadcast_expedition_state()` -> `mission_rpc()` -> `Unable to send packet on channel 0, max channels: 0` (`enet_packet_peer.cpp:62`).
- **Fixes:**
  - Deferred dedicated commander failover & broadcast to `MissionSession._refresh_dedicated_commander_on_disconnect.call_deferred()`, guarded by server/session activity checks, and gated commander selection via `_peer_transport_ready()`.
  - Added `SGCNetworkManager.is_peer_transport_connected(peer_id)` checking `ENetPacketPeer.is_active()`, `get_state() == ENetPacketPeer.STATE_CONNECTED`, and `get_channels() > 0`, and enforced it in `_broadcast_departure()` (`sync_peer_removed` / `sync_mission_readiness`) and `SGCNetworkManager.mission_rpc()`.

### 6. Parallel CI Runner Port & Timing Hardening
- **Files:** [`client/tests/test_mission_events_multiplayer.gd`](client/tests/test_mission_events_multiplayer.gd), [`client/tests/test_sprint64_death_glider_ai_multiplayer.gd`](client/tests/test_sprint64_death_glider_ai_multiplayer.gd)
- **Fixes:**
  - Separated `test_mission_events_dedicated` (`19932`) from `test_mission_events_multiplayer` (`19931`) via `port()` and `--dedicated-fixture` so parallel `--jobs 3` execution never hits `ERR_CANT_CREATE` (`Error 20`) on port `19931`.
  - Replaced the fixed `18`-frame movement check window in `test_sprint64_death_glider_ai_multiplayer` with a `3000 ms` deadline loop so parallel `--jobs 3` CPU contention does not falsely fail interpolated glider checks.

## Automated Tests & Visual Verification

- **New test suite:** [`client/tests/test_sprint70_cover_labels_and_destructibles.gd`](client/tests/test_sprint70_cover_labels_and_destructibles.gd) covering dielectric `tauri_sgc/portal.tres`, `Nameplate3D` local suppression + `< 1.8 m` fade + downed beacon visibility, `JaffaAI._role_badge` `< 1.6 m` / `> 26.0 m` fade, `MissionObjectives` + `MissionDestructibleTarget` `HullLabel` / `KeybindingManager` toggle + destroyed wreck tilt/emissive extinguishment, and `GateRoom` custom-named `hud.local_player` sector tracking.
- **Forward+ RTX 3060 GPU visual captures:** Captured via [`client/tests/support/sprint70_visual_capture.gd`](client/tests/support/sprint70_visual_capture.gd) (`1280x720`) in `build/sprint70/captures/`:
  - `01_glider_bay_unified_label_and_wreck.png`
  - `02_throne_hall_clean_nameplates.png`
  - `03_tauri_alpha_site_portal.png`
  - `04_outpost_reactor_wreck_vs_active.png`
- **Targeted post-edit checks already verified on final code:**
  - `python3 tools/run_godot_tests.py --skip-import test_session_lifecycle_dedicated` (3 consecutive passes with zero ENet errors), `test_session_lifecycle_multiplayer`, `test_sprint56_sgc_expedition_dedicated`: **PASS**.
  - Parallel `--jobs 3` verification on `test_sprint49_combat_stealth_sightlines`, `test_sprint70_cover_labels_and_destructibles`, `test_mission_events_multiplayer`, `test_mission_events_dedicated`, and `test_sprint64_death_glider_ai_multiplayer`: **5/5 PASS**.
  - `test_co2_roles_and_cover`, `test_co2_roles_and_cover_multiplayer`, `test_co2_roles_and_cover_dedicated`: **PASS**.
- **Full post-edit release verification gate:** Re-running `python3 tools/theme_kit.py --check`, `python3 tools/level_authoring.py catalogue --verify build/level-catalogue.json`, Linux `x86_64` release export (`build/sprint68-export/stargate-sg-extraction.x86_64`), `python3 -m unittest discover -s tools/tests`, and `python3 tools/run_godot_tests.py --profile full --jobs 3` (`213` suites: `145` single + `68` multiplayer) after finalizing this review and `ROADMAP.md`.

## Open Human Gates

- Human solo and 2–4 player playtest sign-offs (`D-011` / `D-033`) remain open for owner execution.
