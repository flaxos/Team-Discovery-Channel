# Sprint 44 Review — Intelligible Squad Withdrawal

- **Date:** 29 November 2026
- **Sprint:** 44 (`Give the squad an intelligible withdrawal`)
- **Base revision:** `7e6a6b9` (`main` after Sprint 43)
- **Technical status:** Verified (targeted suites + fast PR CI; D-017 and standalone extraction rules preserved with no compulsory home-console operator)
- **Human two-player playtest status:** Pending (two-human decision/prediction recording remains open)

## Withdrawal & Contested-Exit Clarifications

1. **Rally-at-site vs Gate-open-for-home vs Standalone extraction (`ModularMission.gd`):**
   - Two-world travel missions (`session != null`) display `RALLY AT SITE STARGATE TO OPEN RETURN GATE (ALL STANDING OFFWORLD)` during the final extract objective, then transition to `STARGATE OPEN FOR HOME — ...` once the return wormhole activates.
   - Standalone modular missions (`session == null`) explicitly label extraction `(STANDALONE — RALLY ENDS MISSION)` so squads distinguish immediate rally extraction from split-world gate transit.
2. **Replicated shared withdrawal & rescue status (`MissionSession.gd` + `GateRoom.gd`):**
   - Added `MissionSession.publish_withdrawal_status()` and reliable RPC `sync_withdrawal_status()` (plus late-join delivery via `sync_withdrawal_to_peer()` in `GateRoom._on_peer_connected_during_mission()`):
     - **Clear return:** `STARGATE OPEN FOR HOME — ALL CLEAR: STEP THROUGH EVENT HORIZON` (site) / `RETURN GATE OPEN — AWAY TEAM WITHDRAWING TO SGC` (home).
     - **Partial return in progress:** `STARGATE OPEN FOR HOME — X RETURNED, Y STANDING OFFWORLD` on both peers.
     - **Contested exit with downed operative:** `STARGATE OPEN FOR HOME — X DOWNED OFFWORLD: REVIVE OR CROSS TO RETURN WITH LOSSES` (amber urgency).
     - **Away team down with standing operative at home (D-017 rescue case):** `AWAY TEAM DOWN (X OFFWORLD) — DIAL STARGATE TO DEPLOY RESCUE OR ABORT` at home while keeping the session alive (`result == -1`).
   - Preserves D-017 exactly (failure only when standing operatives across both worlds hit zero; victory when objectives complete, zero standing remain offworld, and >=1 operative returned home) and introduces no compulsory home-console operator.

## Verification

- `test_gate_return`: verified site-rally vs gate-open wording, contested exit revive-or-cross-with-losses cue, partial return live status, return-with-losses debrief callsigns, standing-at-home rescue prompt when away team is down, and all-operatives-down `SQUAD LOST` failure.
- `test_gate_return_multiplayer`: verified two-peer synchronized gate-open status, partial-return shared status on client, return-with-losses debrief naming both operatives identically, and two-world retry.
- `test_modular_extraction_multiplayer`: verified standalone extraction still concludes immediately on rally with late-join snapshot and retry intact.
- `test_four_player_join_dedicated`: verified 4-player dedicated join, late join, and retry regression.
