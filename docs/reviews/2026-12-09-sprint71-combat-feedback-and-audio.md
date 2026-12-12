# Sprint 71 — Combat Hit/Damage Feedback, Dedicated Audio Synthesis & Indoor Material/FX Polish (9 December 2026)

## Scope & Goals

Sprint 71 strengthens immediate combat legibility and sensory polish across firearms, shields, destructible targets, radio transmissions, Death Glider dives, and interior materials (`D-015`), backed by deterministic audio synthesis, authoritative ENet hit/damage verification, and Forward+ RTX 3060 visual captures, while leaving human acceptance gates (`D-011`, `D-033`) open.

## Changes Delivered

### 1. Deterministic Combat, Glider, Shield & UI Audio (`tools/author_audio.py`)
- Added Section `# 9` using fresh independent RNG seeds (`7101`–`7106`) so existing WAV hashes stay bit-identical, synthesizing and importing 6 mono 44.1 kHz 16-bit WAV assets in `client/audio/`:
  - [`sfx_glider_shriek.wav`](../../client/audio/sfx_glider_shriek.wav) (`1.35 s`): Dedicated twin-turbine Doppler dive shriek replacing pitch-shifted `sfx_kawoosh.wav` in [`DeathGliderAI.gd`](../../client/scripts/npc/DeathGliderAI.gd).
  - [`sfx_radio_chirp.wav`](../../client/audio/sfx_radio_chirp.wav) (`0.22 s`): VHF tactical radio squelch chirp played on the `&"UI"` bus at each radio beat onset in [`HUD.gd`](../../client/scripts/ui/HUD.gd).
  - [`sfx_hitmarker.wav`](../../client/audio/sfx_hitmarker.wav) (`0.065 s`) & [`sfx_hitmarker_kill.wav`](../../client/audio/sfx_hitmarker_kill.wav) (`0.135 s`): Distinct tactile hit tick and two-stage kill/overload confirmation chime routed through `&"UI"` with `>= 55 ms` audio throttle.
  - [`sfx_shield_deflect.wav`](../../client/audio/sfx_shield_deflect.wav) (`0.26 s`): Metallic resonant personal-shield deflection shimmer used on world 3D deflects and amber blocked hitmarkers.
  - [`sfx_reload.wav`](../../client/audio/sfx_reload.wav) (`0.42 s`): Tactical magazine release, seat thump, and bolt-rack foley plus throttled empty-magazine dry-fire tick (`>= 280 ms`) in [`WeaponBase.gd`](../../client/scripts/weapons/WeaponBase.gd) and remote `sync_weapon_state()` in [`PlayerController3D.gd`](../../client/scripts/entities/PlayerController3D.gd).

### 2. Server-Authoritative Hitmarkers & Directional Damage Indicators
- **Files:** [`client/scripts/entities/HealthComponent.gd`](../../client/scripts/entities/HealthComponent.gd), [`client/scripts/entities/PlayerController3D.gd`](../../client/scripts/entities/PlayerController3D.gd), [`client/scripts/ui/HUD.gd`](../../client/scripts/ui/HUD.gd)
- Added `HIT_KIND_NORMAL`, `HIT_KIND_SHIELD_BLOCKED`, `HIT_KIND_SHIELD_OVERLOAD`, and `HIT_KIND_KILL` constants plus duck-typed `_notify_attacker_hit()` routing (including mounted `.50 cal` turret credit via `mounted_player`, C4/firearm destructible hits, Zat overloads/kills, and allied/self-damage suppression).
- Added `combat_hit_confirmed(hit_kind)` signal, `notify_combat_hit()`, and server-validated `sync_combat_hit.rpc_id(peer_id, hit_kind)` (`@rpc("any_peer", "call_remote", "reliable")` guarded by `get_remote_sender_id() == 1`, `is_peer_transport_connected()`, and `replica_peers`).
- Extended `HUD._draw_crosshair()` to render fading shadow-backed X-tick hitmarkers around `aim_pos` (white normal, amber shield-blocked, cyan overload, crimson kill) and up to `6` radial directional threat arcs + chevrons fed from `_on_player_damage_taken()` / `register_damage_direction()` with `~18°` close-bearing deduplication and `1.15 s` decay.

### 3. Split-World FX Ownership & Audio Routing Fixes
- **Files:** [`client/scripts/mission/MissionDestructibleTarget.gd`](../../client/scripts/mission/MissionDestructibleTarget.gd), [`client/scripts/entities/GoauldPersonalShield.gd`](../../client/scripts/entities/GoauldPersonalShield.gd), [`client/scripts/mission/MissionAlert.gd`](../../client/scripts/mission/MissionAlert.gd)
- Tracked `_had_live_state` in `MissionDestructibleTarget` while preserving the 3-argument `sync_state(p_hp, p_max_hp, p_destroyed)` RPC contract so live destruction triggers both `_spawn_blast_flash()` and positional `sfx_explosion.wav` while late-join snapshots apply charred wreck visuals silently; parented blast flash/explosion FX to `MissionWorld.fx_parent(self)` with `top_level = true`.
- Routed `GoauldPersonalShield` deflection (`>= 90 ms` throttled `sfx_shield_deflect.wav`) and overload (`sfx_zat.wav`) `AudioStreamPlayer3D` emitters through `_play_world_sfx()` on `MissionWorld.fx_parent(self)` so killing a boss right after overload never cuts off shield audio.
- Simplified `MissionAlert._play_klaxon()` bus lookup directly to `&"Ambience"`.

### 4. Remaining Unmapped High-Metallic Indoor Materials (`D-015`)
- Tuned interior materials without texture maps to prevent dark metallic mirror blowouts:
  - [`client/scenes/entities/SGCJaffaArmour.tscn`](../../client/scenes/entities/SGCJaffaArmour.tscn): `Material_bronze` (`metallic = 0.0`, `roughness = 0.68`) & `Material_trim` (`metallic = 0.0`, `roughness = 0.58`).
  - [`client/scenes/props/TransportRings.tscn`](../../client/scenes/props/TransportRings.tscn): `Mat_FloorPlate` (`metallic = 0.0`, `roughness = 0.72`) & `Mat_GoldRings` (`metallic = 0.18`, `roughness = 0.42`).
  - [`client/scenes/props/LabDataPatchDrive.tscn`](../../client/scenes/props/LabDataPatchDrive.tscn): `Mat_ROMDrive` (`metallic = 0.15`, `roughness = 0.38`, emission preserved).
  - [`client/scenes/props/DHDConsole.tscn`](../../client/scenes/props/DHDConsole.tscn): `Mat_ConsoleSteel` (`metallic = 0.0`, `roughness = 0.70`).

## Automated Tests & Forward+ RTX 3060 Visual Captures

- **New single-player suite:** [`client/tests/test_sprint71_combat_feedback_and_audio.gd`](../../client/tests/test_sprint71_combat_feedback_and_audio.gd) — **PASS** (`0` orphan nodes), verifying all 6 WAV lengths & buses, `D-015` prop/armour materials, all 4 hitmarker kinds + turret forwarding + C4 destructible + self-damage suppression, directional damage bearings/dedup/expiry, and destructible late-join semantics.
- **New multiplayer ENet suite (`127.0.0.1:19979`):** [`client/tests/test_sprint71_combat_feedback_multiplayer.gd`](../../client/tests/test_sprint71_combat_feedback_multiplayer.gd) — **PASS** (`0` errors, `0` orphans), verifying live ENet `sync_combat_hit` replication (`NORMAL`, `KILL`, `SHIELD_BLOCKED`, `SHIELD_OVERLOAD`) and replicated enemy `source_path` directional damage arc trigger on the remote client HUD.
- **Targeted regressions already verified:** `test_gate_prop_polish`, `test_sprint50_visuals_and_audio`, `test_sprint68_iris_audio_hud`, `test_goauld_personal_shield`, `test_goauld_personal_shield_multiplayer`, `test_goauld_personal_shield_dedicated`, `test_sw3_specialist_enemies_and_boss`, `test_sprint65_show_director_multiplayer` — **PASS**.
- **Forward+ RTX 3060 GPU visual captures (`1280x720`):** Captured via [`client/tests/support/sprint71_visual_capture.gd`](../../client/tests/support/sprint71_visual_capture.gd) in `build/sprint71/captures/` and visually inspected:
  - `01_hitmarker_and_damage_arc_combat.png`: Outpost combat showing crisp red `KILL` hitmarker X-ticks + crimson directional threat arc & chevron.
  - `02_shield_deflect_and_radio_hud.png`: Throne Hall showing Herak's active personal shield aura, amber `SHIELD_BLOCKED` hitmarker, `BossStatusPanel`, and `[RADIO // COL. HARRIGAN]` panel cleanly separated.
  - `03_transport_rings_and_tealc_matte.png`: Illuminated ring chamber showing satin-matte `TransportRings` floor plate + matte `D-015` Teal'c armor.
- **Final post-edit release gate:** Running `theme_kit.py --check`, `level_authoring.py catalogue --verify`, Linux release export rebuild, `tools/tests`, and `run_godot_tests.py --profile full --jobs 3` immediately after updating this review and `ROADMAP.md`.

## Open Human Gates

- Human solo and 2–4 player playtest sign-offs (`D-011` / `D-033`) and owner art acceptance remain open for live human validation.
