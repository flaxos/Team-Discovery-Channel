# Sprint 39 Review — Finale, Grades & Honors Agreement

- **Date:** 29 November 2026
- **Sprint:** 39 (`Make the finale, grades and honors agree`)
- **Base revision:** `d6f91aa` (`main` after Phase 2 Stargate polish)
- **Technical status:** Verified (targeted suites + fast PR CI)
- **Owner review status:** Representative scoring table ready for owner acceptance (provisional defaults implemented per `docs/plans/operation-quality-sprints.md`)

## Root Causes Fixed

1. **Finale debrief computed before Stage 3 entered campaign history (`MissionSession.gd` + `CampaignManager.gd`):**
   - Previously `MissionSession.finish()` called `_build_debrief()` before `CampaignManager.record_stage_completion()`, so `compute_campaign_rating()` ran on only Stages 0 and 1 while `career_records` computed over Stages 0–2.
   - `MissionSession.finish()` now records stage completion first via `CampaignManager.record_stage_completion()` (which returns the authoritative completed summary), then stamps `title`, `subtitle`, `leave`, `campaign_rating`, `campaign_honors`, `campaign_total_losses`, and `campaign_challenge` from that exact same summary before syncing `sync_debrief` to host and guests.
   - `CampaignManager.record_stage_completion()` is now idempotent once `campaign_completed` is true (or for an already-won stage index), preventing duplicate history entries or double-counted `total_completions` on retry finalisation.
2. **Challenge settings no longer mask squad losses (`MissionDifficulty.gd`):**
   - Removed `+10 * tier` and `+5 * modifiers.size()` from `compute_stage_rating()`.
   - Challenge settings are formatted and displayed separately (`MissionDifficulty.format_challenge_summary()`, e.g. `CHALLENGE: HARD +2 MODS | SQUAD GRADE: A (1 LOSS)`).
   - Top grade `S` strictly requires `lost_count == 0` at stage level and `zero_losses == true` at campaign level.
3. **Hard-completion honor renamed (`MissionDifficulty.gd`):**
   - Replaced `"SYSTEM LORD SLAYER"` with `MissionDifficulty.HONOR_HARD_COMPLETION` (`"HARD MODE CLEAR"`), awarded for completing Operation Ha'tak Strike on Hard whether or not the Bridge System Lord is defeated.

## Representative Squad Grades (For Owner Curve Review)

Challenge tier (Easy / Medium / Hard) and active modifiers (0–4) are displayed alongside the squad grade and never offset casualties:

| Stage Outcome | 0 Losses | 1 Loss | 2 Losses |
|---|---|---|---|
| `UNDETECTED` | **S** (120) | **A** (95) | **C** (70) |
| `SPOTTED, NO ALARM` | **A** (105) | **B** (80) | **C** (55) |
| `ALARM RAISED` (loud win) | **B** (90) | **C** (65) | **C** (40) |
| Defeat (`victory = false`) | **F** | **F** | **F** |

Representative 3-stage campaign results on Hard + 2 or 4 modifiers:

| Stages 0–1 | Stage 2 (Bridge Finale) | Campaign Grade | Honors Earned |
|---|---|---|---|
| Clean `UNDETECTED`, 0 losses | Clean `UNDETECTED`, 0 losses | **S** | `GHOST SQUAD`, `NO ONE LEFT BEHIND`, `HARD MODE CLEAR`, `MUTATOR VETERAN` |
| Clean `UNDETECTED`, 0 losses | `UNDETECTED`, **1 loss** | **A** (capped below `S`) | `GHOST SQUAD`, `HARD MODE CLEAR`, `MUTATOR VETERAN` (`NO ONE LEFT BEHIND` removed) |
| Clean `UNDETECTED`, 0 losses | `ALARM RAISED`, 0 losses | **A** | `NO ONE LEFT BEHIND`, `HARD MODE CLEAR`, `MUTATOR VETERAN` (`GHOST SQUAD` removed) |
| All `ALARM RAISED`, 0 losses | `ALARM RAISED`, 0 losses | **B** (legible success) | `NO ONE LEFT BEHIND`, `HARD MODE CLEAR`, `MUTATOR VETERAN` |

## Verification

- `test_campaign_persistence`: legacy career record load, failed finale retry with 1 casualty & 4 modifiers (`Grade A`, `HARD MODE CLEAR`, no `NO ONE LEFT BEHIND`), idempotent repeat finalisation, and disk reload agreement.
- `test_campaign_variation_and_tiers`: full 0..4 modifier × 3 tier loss-visibility matrix, live `MissionSession.finish(true)` finale ordering with bridge alarm & boss alive (`Grade A`, stripped `GHOST SQUAD`, earned `HARD MODE CLEAR`), HUD/summary/career agreement, and fresh replay.
- `test_campaign_variation_multiplayer` & `test_campaign_variation_dedicated`: listen and dedicated two-peer agreement across host debrief, guest debrief, guest HUD subtitle, synced `CampaignManager`, and reloaded career history.
