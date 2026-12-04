# Technical and Logic Audit (`main` @ `1b02db9`)

> **Evidence boundary:** All `TECH-*` findings below cite exact file paths, symbol names, and line spans directly observed on `main` @ `1b02db9`. Runtime reproductions and captures were run on local GPU/Vulkan Forward+ (`DISPLAY=:0`) under `build/discovery/`. Automated suite coverage comprises **134** unique Godot suites (`118` single + `16` MP/ded, `0` failures) and **66** Python tests (`0` failures); **44** additional suites listed by `--profile full --list` were **not executed** in this pass and are explicitly flagged.

---

## 1. Automated Verification Run Matrix (`main` @ `1b02db9`)

| Run Target | Artifact | Result | Scope / Caveat |
|---|---|---|---|
| Python Unit Tests | `E-P1-02` | **66 / 66 PASS** (`33.425s`) | Covers `level_authoring`, `theme_kit`, `asset_intake`, `asset_work_order`, `sync_asset_credits`. |
| Asset Credits Check | `E-P1-03` | **PASS** (`27` assets) | Confirms `credits/ATTRIBUTIONS.md` matches `asset_credits.tres`. |
| Godot `single --shard 1/2 --jobs 4` | `build/discovery/tests/single-1/summary.json` | **61 / 61 PASS** (`1` import + `60` suites) | Covers `test_alpha_site_rescue`, `test_sgc_decals_and_textures`, `test_gate_return`, `test_goauld_infiltration_mission`, `test_alarm_escape`, `test_campaign_persistence`, `test_campaign_variation_and_tiers`. |
| Godot `single --shard 2/2 --jobs 4` | `build/discovery/tests/single-2/summary.json` | **59 / 59 PASS** (`1` import + `58` suites) | Covers `test_gate_lifecycle_and_modes`, `test_campaign_progression`, `test_modular_editor`, `test_modular_navigation_ta3`, `test_ow2_village_outpost`, `test_sw3_specialist_enemies_and_boss`, `test_level_planning`. |
| Godot `--profile mp-smoke` | `build/discovery/tests/mp-smoke/summary.json` | **7 / 7 PASS** (`1` import + `6` MP suites) | Covers 4P join, gate travel/return MP, OW2 MP, campaign MP/variation. |
| Godot Targeted MP/Dedicated Batch | `build/discovery/tests/mp-targeted/summary.json` | **10 / 10 PASS** | Covers `alpha_site_rescue` MP + dedicated, mission alert/events MP, SW3/shield/tactics/nav MP, `test_gate_client_authority`, `test_session_lifecycle_multiplayer`. |
| Remaining `--profile full` MP/Ded Suites | `python3 tools/run_godot_tests.py --profile full --list` | **44 suites UNRUN** | Includes `*_dedicated` and additional `*_multiplayer` variants (`test_alarm_escape_multiplayer`, `test_ev2_triggers_and_acoustics_multiplayer`, `test_four_player_join_dedicated`, `test_modular_security`, etc.). |

---

## 2. Master Brief §7 Required Scenario Verification

| Brief Scenario | Verification Method & Outcome | Critical Gaps Discovered |
|---|---|---|
| **1. Post-47 SGC -> Offworld Directional Dialing** | `test_gate_travel`, `test_gate_travel_multiplayer` **PASS** + `02_sgc_control_to_gate.png`. | `WAVE 1/3` HUD leak (`TECH-04`); `SGCDialingConsole` & `SGCIrisConsole` overlap at `3.10 m` (`TECH-03`); `[E]` when `COMPLETE` aborts mission unconfirmed (`TECH-03`). |
| **2. Offworld Earth DHD + 4-Beat GDO IDC Return** | `test_gate_return`, `test_gate_return_multiplayer` **PASS**; **Live Repro FAIL** (`capture_audit_mini.log`). | **`TECH-01` CONFIRMED:** `DHDDialer` never clears `home_world.stargate_mesh.is_iris_closed`; `MissionSession.transfer` skips post-await Iris re-check. Wrong-glyph client error feedback dropped (`TECH-02`). |
| **3. SGC Iris Directional Console & Defense Mode** | `test_gate_lifecycle_and_modes`, `single-1/2` **PASS**; `03_sgc_consoles_proximity.png`. | `WaveManager` increments `enemies_alive` if Iris repairs mid-dial (`TECH-07`); `trigger_climax_incursion` leaves stale intermission/sequence flags (`TECH-07`); ROM death/disconnect softlocks Medium/Hard (`TECH-06`). |
| **4. SGC Decals & Textures Polish** | `test_sgc_decals_and_textures` **PASS**; visually inspected in `02` & `03`. | Floor hazard/kawoosh/SGC decals render cleanly via 5×7 procedural bitmap glyphs (`SGCDecals.gd`), **but** surrounding props (`SGCDialingConsole`, `DialingConsole3`, shutter switch box) remain plain untextured geometric boxes (`03`). |
| **5. Alpha Site Rescue (`Sprint 46–47`) & User Vista/Floor Bug** | `test_alpha_site_rescue`, `_multiplayer`, `_dedicated` **PASS**; captures `04`, `05`, `09`. | `sanitize_exterior_vistas()` (`PR #140`) hides clipping `pine_tree` (`ALPHA_VISTA_VISIBLE=false`), leaving observation window staring into void sky (`05`); `Lt. Vance` is an unrigged capsule (`05`); through-wall `Label3D` spoils search (`04`); `[F] COMBAT KNIFE` overlaps Ammo HUD (`04`/`05`/`09`); `Jaffa` wear glowing yellow box epaulets (`09`). |
| **6. Campaign Progression (`operation_hatak_strike`) & Mutators** | `test_campaign_progression`, `_persistence`, `_variation_and_tiers`, `_multiplayer` **PASS**; `01`, `07`. | Carryover drops `throwing_knives_count`, weapon swaps, offline allies, and `max_health` clamp (`TECH-11`). Stage 2 (`2` Jaffa) & Stage 3 (`4` Jaffa) lack alarms/density; mutators/seeds have no Lobby UI (`01`). |
| **7. Split-Team Co-op (`D-017`) & Late-Join/Dedicated** | `test_gate_client_authority`, `test_session_lifecycle_multiplayer`, `test_alpha_site_rescue_dedicated` **PASS**. | Downed away operative triggers instant `finish(true)` instead of rescue chance (`TECH-05`); `GoauldPersonalShield._ready` snapshot dropped on simultaneous join (`TECH-12`); `WaveManager._broadcast_mission_snapshot` bypasses `mission_rpc` (`TECH-07`). |
| **8. Stealth, AI Flanking, Alert & Acoustics** | `test_mission_alert_multiplayer`, `test_modular_navigation_ta3_multiplayer`, `test_ta2_squad_tactics_multiplayer` **PASS**. | `JaffaAI._process_melee` lacks exit condition (`TECH-09`); `JaffaAI` attaches FX lights to `get_tree().root` leaking across split worlds (`TECH-09`); `ModularDoor` held open by `layer=64` corpses (`TECH-12`); `offworld_village` spawn triggers immediate `?` (`08`). |
| **9. Combat, Downed/Revive & Field Kit** | `test_sw3_specialist_enemies_multiplayer`, `test_goauld_personal_shield_multiplayer` **PASS**. | Downed operatives immune to bullets/plasma/zat_vaporize (`TECH-08`); `revive()` retains `is_stunned`; double `consume_shot` drift at high RPM & omni-directional crouch cover (`TECH-10`). |

---

## 3. Confirmed Findings Register (`TECH-01` – `TECH-12`)

### `TECH-01` — Offworld GDO IDC Does Not Open SGC Iris + Post-Await Transfer Race (P1)
- **Status / Confidence / Proof:** **Runtime-reproduced** on `main` @ `1b02db9` (`build/discovery/capture_audit_mini.log`).
- **Evidence:**
  - `client/scripts/props/DHDDialer.gd:372-386`: `_complete_dial_sequence()` calls `target_stargate.authorize_extraction()` (offworld gate only) and prints `"DHD: SGC IRIS OPENED! WORMHOLE STABILIZED FOR EXTRACTION!"`, never notifying `home_world.stargate_mesh`. `HUD.gd:1266` only redraws local glyphs on `gdo_verified`.
  - `client/scripts/world/MissionSession.gd:609-623`: checks `to_gate.is_iris_closed` **before** `var paused: bool = await net.pause_player_for_transfer(player)` (`L620`), with no post-await re-check if Iris closes during transfer.
  - **Runtime log:** `TECH01_REPRO: require_gdo=true dhd_phase=3 offworld_gdo_authorized=true sgc_iris_before_gdo=true SGC_home_iris_after_gdo=true`.
- **Disposition:** Wire server-side `gdo_verified` / DHD completion -> `session.home().stargate_mesh.set_iris_closed(false)` (only when SGC Iris is intact/authorized), and re-validate `to_gate.is_iris_closed` after `pause_player_for_transfer()` returns before relocating the player.

### `TECH-02` — Client DHD Dialing & GDO Error Feedback Silently Dropped (P2)
- **Status / Confidence / Proof:** **Code-verified** (High confidence).
- **Evidence:** `client/scripts/props/DHDDialer.gd:275-276, 344, 364`: `_apply_glyph()` fires `_trigger_error_feedback()` + `glyph_error.emit()` on server only; `sync_dial_state(player_path, phase, chevron, beat, glyphs, code)` omits `was_error` (contrast `SGCIrisConsole`, which replicates error feedback cleanly).
- **Disposition:** Add explicit `sync_glyph_error.rpc_id(...)` or `was_error: bool` parameter to `sync_dial_state()`.

### `TECH-03` — SGC Control Consoles Spatial Overlap, Unconfirmed Instant Abort & Lock Conflict (P1)
- **Status / Confidence / Proof:** **Code + Visually verified** (`03_sgc_consoles_proximity.png`).
- **Evidence:**
  - `client/scenes/main/GateRoom.tscn:640-649`: `SGCDialingConsole` (`(0,0,14)`) and `DialingConsole3` (`SGCIrisConsole`, `(3.1,0,14)`) sit **`3.10 m`** apart inside overlapping `3.5 m` interaction radii.
  - `client/scripts/props/SGCIrisConsole.gd:39`: `DialingConsole3` is in `&"interactable"`, while `SGCDialingConsole` is not.
  - `client/scripts/entities/PlayerController3D.gd:2795-2909`: pressing `[E]` checks `"interactable"` targets **before** `dialer.cancel_dialing()`; pressing `[E]` on `SGCDialingConsole` when `dialer.current_phase == DHDDialer.DialPhase.COMPLETE` in a split-world mission executes `sgc.request_abort_mission()` -> immediate `finish(false)` with **zero confirmation** (`L2900-2904`); `L804-850` freezes movement completely while dialing.
- **Disposition:** Separate SGC Control Room consoles horizontally or use strict look-raycast aim gating with tie-breaker distance; require two-step confirmation (or hold-to-abort / Pause menu) instead of single-tap `[E]` abort on `DialPhase.COMPLETE`; prioritize active-dial cancellation ahead of adjacent `"interactable"` sweeps.

### `TECH-04` — HUD Leaks (`WAVE 1/3`) & `1280x720` Screen Collisions (P1)
- **Status / Confidence / Proof:** **Runtime + Visually verified** (`02`, `03`, `04`, `05`, `07`, `08`, `09`).
- **Evidence:**
  - `client/scenes/ui/HUD.tscn:244,251`: static labels default to `"WAVE 1 / 3"` and `"HOSTILES: 4 JAFFA GUARDS"`; travel missions on `SGCUATBase` have no `WaveManager` to overwrite them (`02_sgc_control_to_gate.png`).
  - `HUD.tscn` / `HUD.gd` prompt layout overlaps `#AmmoPanel` header at `1280x720` (`[F] COMBAT KNIFE` over `M249 SAW...` in `04`, `05`, `09`).
  - `offworld_village` overhead Jaffa `Label3D` badges collide horizontally when squads cluster (`08_offworld_village_plaza.png`), and starting `?` triggers from spawn.
- **Disposition:** Hide `WaveLabel`/`HostilesLabel` unless `WaveManager` is active or set mode-appropriate headers per `MissionSession`; anchor context prompts cleanly above/left of `#AmmoPanel`; add vertical/declutter rules to AI overhead tags and block spawn-pad sightlines.

### `TECH-05` — Premature Split-Team Victory When Away Operative Is Only Downed (P2)
- **Status / Confidence / Proof:** **Code-verified** (High confidence).
- **Evidence:** `client/scripts/world/MissionSession.gd:133-141`: triggers immediate early `finish(true)` once `not returned_home.is_empty()` and active standing offworld operatives drop to `0`, even if an away operative is in `is_downed` (`20 s` bleedout active) while a teammate in SGC could gate back to revive them.
- **Disposition:** Check `!is_dead` (not merely standing) before declaring early away-team departure victory while bleedout timer remains active.

### `TECH-06` — SGC Defense Patch ROM Carrier Softlock & Validation Gap (P1)
- **Status / Confidence / Proof:** **Code-verified** (High confidence).
- **Evidence:** `client/scripts/props/LabDataPatchDrive.gd:41-88`: never drops or resets `is_retrieved` if `carrier_player` dies or disconnects, softlocking Medium/Hard computer upgrade recovery; `request_pickup` (`L42-48`) omits server-side proximity check and late-join snapshot replication.
- **Disposition:** Connect carrier `died`/`peer_disconnected` -> `reset_patch()`, enforce server reach validation on `request_pickup`, and broadcast state on late join.

### `TECH-07` — `WaveManager` Iris Mid-Dial Counter Lock, Climax State Leak & Unfiltered RPC (P1)
- **Status / Confidence / Proof:** **Code-verified** (High confidence).
- **Evidence:**
  - `client/scripts/world/WaveManager.gd:334-336, 389`: repairing the Iris while `sequence_active` increments `enemies_alive += count` (`L334`) right before `_spawn_wave_jaffa` aborts on `or is_iris_repaired: return` (`L389`), stranding `enemies_alive > 0`.
  - `L553-570`: `trigger_climax_incursion()` omits clearing `is_intermission` / `sequence_active` / `pending_column_spawns` and never sets `incursion_established = true`.
  - `L597-605`: `_broadcast_mission_snapshot` sends unconditional `.rpc()` rather than `SGCNetworkManager.mission_rpc`, and `sync_mission_snapshot` (`L614-625`) never syncs `SGCDialingConsole.is_buffer_corrupted`.
- **Disposition:** Guard `enemies_alive` increment behind post-Iris spawn admissibility; reset transient wave timers on climax entry; route snapshot RPCs through `mission_rpc` and include `is_buffer_corrupted`.

### `TECH-08` — Downed Operatives Immune to Gunfire/Plasma & Retain Stun State Across Revive (P1)
- **Status / Confidence / Proof:** **Code-verified** (High confidence).
- **Evidence:** `client/scripts/entities/HealthComponent.gd:128-138, 147-160`: `take_damage()` checks `elif not is_downed or damage_type == "zat_kill" or damage_type == "kawoosh_vortex" or damage_type == "stealth_takedown"` — making downed operatives **invulnerable to `"bullet"`, `"plasma"`, explosions, and `"zat_vaporize"`** until bleedout expires; `revive()` (`L147-160`) never resets `is_stunned = false`.
- **Disposition:** Allow lethal damage types (`"bullet"`, `"plasma"`, `"explosion"`, `"zat_vaporize"`, etc.) to finish a downed operative (with grace window if desired for playability) and clear `is_stunned` inside `revive()`.

### `TECH-09` — `JaffaAI` Melee Freeze, Split-World Root FX Leaks & Unauthenticated RPC (P1)
- **Status / Confidence / Proof:** **Code-verified** (High confidence).
- **Evidence:**
  - `client/scripts/entities/JaffaAI.gd:1988-1999`: `_process_melee(delta)` applies drag and swings every `1.6 s` with **no range check, no dead/downed target check, and no exit transition** back to combat/chase.
  - `JaffaAI.gd:1980, 2011, 2086`: spawns temporary `OmniLight3D` flashes directly on `get_tree().root` rather than the owning `MissionWorld` (bleeding lights across split worlds when camera switches), and `play_staff_fire_fx` (`L2001`) lacks `"authority"` specifier.
- **Disposition:** Exit `State.MELEE` when target dies or moves outside melee reach + hysteresis; attach transient FX lights under `MissionWorld.of(self)`; add `"authority"` to FX RPCs.

### `TECH-10` — Fire Rate Double-Consume Drift, Omni-Directional Cover & World Teardown Object Leaks (P2)
- **Status / Confidence / Proof:** **Code + Runtime Log verified** (`capture_audit2.log`, `capture_audit_mini.log`).
- **Evidence:**
  - `PlayerController3D.gd:3227-3261`: client calls `current_weapon.consume_shot()` locally before `server_request_fire` runs `current_weapon.try_fire()` server-side; `try_throw_knife()` (`L2633-2660`) validates cooldown client-side before `_use_field_kit` without server knife cooldown enforcement.
  - `PlayerController3D.gd:1773-1782`: `is_protected_by_cover()` checks crouching near `"cover"`/`"sandbag"`/`"barricade"`/`"crate"` props without comparing shooter direction (`omni-directional` cover protection from flanking shots!).
  - Live shutdown logs print `WARNING: ObjectDB instances leaked at exit` across `MainGameCoordinator` world transitions.
- **Disposition:** Make server cooldown/ammo authoritative with crisp snapshot reconciliation; evaluate directional dot-product between cover normal and incoming attack ray; profile shutdown ObjectDB leaks with `--verbose`.

### `TECH-11` — Campaign Stage Carryover Drops Knives, Loadout Changes & Absent Allies (P2)
- **Status / Confidence / Proof:** **Code-verified** (High confidence).
- **Evidence:** `client/scripts/campaign/CampaignManager.gd:285, 515-555`: `apply_carryover()` omits `primary_weapon_id`/`secondary_weapon_id`, `throwing_knives_count`, `_send_field_kit_inventory()`, and `max_health` clamping, while `record_stage_completion()` (`L285`) overwrites `squad_carryover = captured_states.duplicate(true)`, erasing saved carryover state for peers absent from that stage.
- **Disposition:** Merge `captured_states` per persistent player identity instead of full overwrite, include `throwing_knives_count` + `primary/secondary` IDs, and emit `_send_field_kit_inventory()`.

### `TECH-12` — Corpse Door Blocking, Vista Occlusion Masking, Transport & Shield Edge Cases (P2)
- **Status / Confidence / Proof:** **Code + Runtime verified** (`ALPHA_VISTA_VISIBLE=false`, `05_alpha_obs_room_and_vista.png`).
- **Evidence:**
  - `ModularDoor.gd:86-89`: `_has_nearby_npc` checks `npc.collision_layer != 0`; dead Jaffa retain `collision_layer = 64` (`JaffaAI.gd:2062`), blocking auto-close permanently if killed near a doorway.
  - `LevelRoomComposer.gd:253, 428`: `alpha_site_rescue.tres` places `cmd_observation` at `(-16,-8)` `quarter_turn=1` facing East straight into `checkpoint` (`(-8,-8)`), causing `sanitize_exterior_vistas()` to hide the entire `ExteriorVista` (`05_alpha_obs_room_and_vista.png` shows void sky).
  - `TransportRings.gd:144-189`: if `_has_transport_pair()` fails mid-await, the surviving ring never resets from `TELEGRAPH`/`SLAM`/`BEAM` to `INACTIVE`.
  - `GoauldPersonalShield.gd:62-63, 354-361`: `_ready()` requests initial snapshot before `mission_ready_peers` registers the client, dropping initial shield visibility on late/simultaneous joins.
- **Disposition:** Exclude `State.DEAD` (`collision_layer == 64`) from door proximity checks; rotate/relocate `cmd_observation` on `alpha_site_rescue` so its window genuinely faces exterior terrain; reset ring state cleanly if partner unloads mid-sequence; push shield state via readiness-gated `mission_rpc` after peer marks ready.
