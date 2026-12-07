# Sprint 67: Acts IV–V Ha'tak Flagship Finale & `operation_goauld_dominion`

**Date:** 8 December 2026
**Branch:** `feat/sprint67-hatak-finale-campaign` (off `main` `282a467`)
**Status:** Implemented; all 5 Goa'uld Dominion acts published (`draft_only = false`) and wired end-to-end into `operation_goauld_dominion.tres`, Lobby campaign switching, multi-stage persistence, listen/dedicated ENet sync, Show-Director bulkheads/phases, and 3-glider `Room19GliderBay` gameplay.

---

## Summary of Changes

1. **Module-Scoped 3-Glider Hangar Attachments (`LevelRoomAttachment` + `cargo_hangar.tres` + `DeathGliderProp`):**
   - [`LevelRoomAttachment.gd`](../../client/scripts/level/LevelRoomAttachment.gd) & [`LevelRoomComposer.gd`](../../client/scripts/level/LevelRoomComposer.gd): added optional `compatible_modules: PackedStringArray = []` filtering inside `resolved()` so `cargo_hangar` stays at `20` total presets (`test_level_catalogue`) while mounting `glider_bay_west` (`glider_bay_0`) and `glider_bay_east` (`glider_bay_1`) exclusively on `room19` (`Room19GliderBay`) alongside `vehicle_clearance` (`cargo`), leaving `room16` (`Room16HangarShell`) untouched.
   - [`build_room_presets.py`](../../tools/level_authoring/build_room_presets.py): synced generator output for attachment `compatible_modules`.
   - [`DeathGliderProp.gd`](../../client/scripts/props/DeathGliderProp.gd): updated `_complete_linked_objective()` to resolve `linked_objective_id` or `linked_event_id` via `complete_by_id(...)` before falling back to `complete_interaction(...)`.

2. **Act IV — Ha'tak Flagship Assault OB-826 (`goauld_dominion_hatak.tres` layout & mission v2):**
   - Upgraded [`client/resources/levels/goauld_dominion_hatak.tres`](../../client/resources/levels/goauld_dominion_hatak.tres) via `tools/level_authoring.py apply`: `glider_bay` -> `room19` (`Room19GliderBay`, mounting `3` interactive `DeathGliderProp` hulls), `reactor_core` -> `room18` (`Room18ReactorShaft`), `flagship_throne` -> `room17` (`Room17ThroneHall`), shifted `upper_flank_e`/`upper_flank_e2`/`peltak_bridge`, preserving `bridge_blast_door` (`26` rooms, `31` links, `6` loops, `separate_areas: 1`, `26/26` `goauld` `"pieces"` coverage, `0` warnings).
   - Updated [`client/resources/missions/goauld_dominion_hatak.tres`](../../client/resources/missions/goauld_dominion_hatak.tres) (`draft_only = false`, `overload_scale_reactor` `320` HP destructible + `reactor_half_radio`/`stealth_reactor_beat`, C4-capable `sabotage_glider_bay` + radio beat, `herak_phase_two` `spawn_boss_phase` 2 Horus escorts in `Room17ThroneHall`, `unlock_peltak_blast_door`, `180 s` `start_hatak_collapse`, cyclic `16 s` `hazard_bridge_seal_cycle`, `destroy_glider_ammo` ordnance variant).

3. **Act V — Hyperdrive Collapse Escape (`goauld_dominion_escape.tres` layout & mission + `GoauldDominionEscapeMission.tscn`):**
   - Authored [`client/resources/levels/goauld_dominion_escape.tres`](../../client/resources/levels/goauld_dominion_escape.tres) (`26` rooms, `31` links, `6` loops, `separate_areas: 1`, `3` security doors: `bridge_blast_door` + dynamically locked `aft_bulkhead_seal` and `throne_bulkhead_seal`), [`client/resources/missions/goauld_dominion_escape.tres`](../../client/resources/missions/goauld_dominion_escape.tres) (`draft_only = false`, `unlock_collapse_bulkhead`, `shatter_damper_coils` `260` HP destructible triggering `135 s` `escape_collapse_timer` + simultaneous `lock_aft_bulkhead`/`lock_throne_bulkhead` `lock_door` slams, `herak_last_stand_phase` spawning 3 Horus escorts, `purge_peltak_failsafe`, `14 s` cyclic `hazard_bridge_collapse_cycle`, `purge_glider_ordnance` variant), and [`GoauldDominionEscapeMission.tscn`](../../client/scenes/mission/GoauldDominionEscapeMission.tscn) alongside [`GoauldDominionOutpostMission.tscn`](../../client/scenes/mission/GoauldDominionOutpostMission.tscn) and [`GoauldDominionPyramidMission.tscn`](../../client/scenes/mission/GoauldDominionPyramidMission.tscn).

4. **Multi-Campaign `operation_goauld_dominion.tres`, Graduation Out of `draft_only`, & Runtime Fixes:**
   - Cleared `draft_only = false` across all 5 acts (`goauld_dominion_village_raid`, `outpost`, `pyramid`, `hatak`, `escape`).
   - Authored 5-stage [`operation_goauld_dominion.tres`](../../client/resources/campaigns/operation_goauld_dominion.tres) (`act_1_village_raid` -> `act_2_outpost_bastion` -> `act_3_system_lord_pyramid` -> `act_4_hatak_flagship` -> `act_5_hyperdrive_escape`) with carried intel chains (`opt_dominion_glider_transponder` -> `opt_dominion_outpost_keys` -> `opt_dominion_pyramid_codex` -> `opt_dominion_hatak_flank` -> Finale debrief).
   - Wired multi-campaign selection across [`CampaignManager.gd`](../../client/scripts/campaign/CampaignManager.gd) (with medic `+1 Medkit` / non-medic `+1 Claymore` fallback bonuses on optional intel payoffs), [`NetworkManager.gd`](../../client/scripts/net/NetworkManager.gd) (`MISSION_DOMINION_CAMPAIGN`, `MISSION_TRAVEL_DOMINION_*`, `selected_campaign_id`, `--campaign` CLI flag, server authority guard), [`MainGameCoordinator.gd`](../../client/scripts/world/MainGameCoordinator.gd), [`MissionDifficulty.gd`](../../client/scripts/mission/MissionDifficulty.gd), [`Lobby.tscn`](../../client/scenes/main/Lobby.tscn), and [`Lobby.gd`](../../client/scripts/ui/Lobby.gd) (preserving the 7 curated public mission slots while exposing `CampaignOptionButton` cleanly inside `1280x720`).
   - Fixed [`MissionSession.gd`](../../client/scripts/world/MissionSession.gd) (`_recover_survivor_to_home`) so `stargate_dhd` missions with `require_survivor_home = true` (Act I) cleanly recover contacted survivors through SGC travel; hardened [`DeathGliderAI.gd`](../../client/scripts/npc/DeathGliderAI.gd) (`mission_restart_preparing` halt + `restart_pending` guard) to eliminate transient late-join RPC packets across dedicated Stage `0->1` swaps.

---

## Verification Evidence

- **`tools/level_authoring.py` Validation, Topology & Catalogue:**
  - `validate` & `topology` on `goauld_dominion_hatak.tres` & `goauld_dominion_escape.tres`: `ok: true`, `warnings: []`, `26/26` `goauld` `"pieces"`, `26` rooms / `31` links / `6` loops / `separate_areas: 1` (`escape` includes `aft_bulkhead_seal`, `throne_bulkhead_seal`, `bridge_blast_door`).
  - `catalogue --verify build/level-catalogue.json`: `ok: true`.
- **Godot Test Suites (run after final code/resource edits):**
  - `test_goauld_dominion_maps` (all 5 acts published, hero modules `room19`/`room18`/`room17`/`room20`, 3 `DeathGliderProp`s on Act IV & V): `PASS`
  - `test_sprint67_dominion_campaign` (CLI flags, Lobby 7-item invariance & campaign selector, full Stages `1/5 -> 5/5 -> Finale Debrief`, Act I survivor DHD extraction, Room19 C4 sabotage, Reactor/Damper destructibles, Herak Phase 2, Act V dual `lock_door` bulkheads, disk save/reload, `0` orphan nodes): `PASS`
  - `test_sprint67_dominion_campaign_multiplayer` & `test_sprint67_dominion_campaign_dedicated` (listen & dedicated 3-process ENet, authority guards, Stage 4 client `DeathGliderProp` C4 RPC, Stage 5 replicated bulkheads, 5-stage finale agreement): `PASS`
  - `test_campaign_definition`, `test_campaign_persistence`, `test_campaign_progression`, `test_campaign_multiplayer`, `test_campaign_variation_and_tiers`, `test_campaign_variation_multiplayer`, `test_campaign_variation_dedicated`: `PASS`
  - `test_sprint66_acts_1_to_3`, `test_sprint65_show_director`, `test_sprint65_show_director_multiplayer`, `test_sprint64_death_glider_ai`, `test_sprint64_death_glider_ai_multiplayer`, `test_sprint63_death_glider_prop`, `test_sprint61_hero_modules`, `test_sprint60_hatak_campaign_pacing`, `test_sprint60_hatak_campaign_multiplayer`, `test_sprint58_sgc_catalogue`, `test_sprint57_mission_authoring`, `test_sprint48_gate_iris_and_lobby`, `test_mission_selection_uat`, `test_goauld_theme`, `test_modular_integration`, `test_modular_presets`, `test_level_catalogue`: `PASS`
  - `--profile mp-smoke` (6 multiplayer suites): `PASS`
- **Python Authoring, Scoping, Port Collision & Asset Suites:**
  - `python3 -m unittest discover -s tools/tests`: **70 tests in 84.156s, OK**.
