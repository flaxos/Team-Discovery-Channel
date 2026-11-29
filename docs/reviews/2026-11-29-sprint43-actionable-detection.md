# Sprint 43 Review — Actionable Detection & Muted-Cue Readability

- **Date:** 29 November 2026
- **Sprint:** 43 (`Make detection a decision the partner can act on`)
- **Base revision:** `3056377` (`main` after Sprint 42)
- **Technical status:** Verified (targeted suites + fast PR CI)
- **Human two-player playtest status:** Pending (two-human muted/unmuted playtest judgement remains open; all replicated runner, working-console, interruption, and muted visual HUD cues implemented and verified)

## Present-Cue Audit & Readability Upgrades

1. **Replicated runner target console (`MissionAlert.gd`):**
   - Previously `runner_name` replicated to clients without `runner_console`, so a partner in another room knew someone was running (`!!`) but not *which* alarm console they were racing toward.
   - `sync_state()` and `request_snapshot()` now replicate `synced_runner_console` (`is_console_targeted(index)` and `runner_console_room_name()`), preserving finite reinforcement budgets and late-join snapshots.
2. **Working alarm console highlight (`MissionAlarmConsole.gd`):**
   - When a runner is actively targeting a working console (`alert.is_console_targeted(index)`), the console shifts to runner-matching magenta (`Color(1.0, 0.2, 0.75)`), prepends `!! RUNNER TARGET — `, and extends `visibility_range_end` from `12.0 m` to `42.0 m` (restoring `12.0 m` immediately once the runner is stopped or the alarm ends).
3. **Muted-sound persistent visual HUD cues & interruption feedback (`ModularMission.gd`):**
   - Persistent HUD banner now names the targeted console room while a runner is active (`COMPOUND ALERTED — RUNNER -> <ROOM>: N JAFFA`) and shows finite reinforcement progress once raised (`ALARM RAISED — REINFORCEMENTS X/Y: N JAFFA` → `COMPOUND HUNTING`), keeping critical alert state legible with audio muted.
   - Runner-start toast names the exact console room (`ALARM RUNNER -> <ROOM> CONSOLE — STOP HIM OR DISABLE CONSOLE`).
   - Stopping a runner before the alarm sounds now emits an explicit visual confirmation toast (`ALARM RUNNER STOPPED — ALARM PREVENTED`), leaving the debrief status cleanly distinguishable (`UNDETECTED` vs `SPOTTED, NO ALARM` vs `ALARM RAISED`).

## Verification

- `test_mission_alert_multiplayer`: verified late join during active alarm, finite reinforcements, client console disable, replicated runner `!!` + `synced_runner_console` + expanded console target prompt + persistent HUD banner naming target room, followed by runner interruption keeping `SPOTTED, NO ALARM`, zero reinforcements, restored console prompt range, and untimed infiltration.
- `test_alarm_escape` & `test_alarm_escape_dedicated`: verified ordinary infiltration remains untimed while Alarm Escape starts its countdown strictly on a raised alarm (and never on searching alone or with consoles disabled) across both listen and dedicated sessions.
