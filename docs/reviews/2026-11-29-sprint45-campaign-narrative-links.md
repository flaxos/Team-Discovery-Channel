# Sprint 45 Review — Campaign Stage Narrative Links & Carried-State Continuity

- **Date:** 29 November 2026
- **Sprint:** 45 (`Connect the outpost, cargo bay and bridge`)
- **Base revision:** `0b271de` (`main` after Sprint 44)
- **Technical status:** Verified (targeted suites + fast PR CI; three-stage structure and host save format preserved)
- **Human two-player playtest status:** Pending (guest interview on ring platform and reactor-before-bridge rationale requires a live two-human playtest; all automated causal debrief/briefing/objective links and save-resume carryover surfaces verified)

## Causal Links Tightened

1. **Outpost ring codes -> Cargo Bay ring breach (`operation_hatak_strike.tres`, `goauld_mothership_boarding.tres`):**
   - Stage 1 unlocked intel explicitly links the recovered **Ha'tak Cargo Bay Gate Address & Ring Codes** to unlocking the Transport Ring breach to Deck 1.
   - Stage 2 deployment HUD, briefing, `reach_rings` objective, and `ring_chamber_entry_notice` explain that the outpost ring codes unlock the lower transport ring platform to breach Deck 1 and download the shipboard manifest.
2. **Shipboard manifest -> Hyperdrive Reactor before Bridge -> Withdrawal (`operation_hatak_strike.tres`, `goauld_mothership_objective.tres`):**
   - Stage 2 unlocked intel (`Shipboard Manifest`) explicitly maps the **Hyperdrive Core** (which releases the locked Bridge blast door) and the **Bridge Helm**.
   - Stage 3 deployment HUD, briefing, `sabotage_hyperdrive` objective, `sabotage_releases_bridge` notice, `override_bridge_helm` objective, and `extract_gate` trace the full sequence: sabotage reactor FIRST to release the Bridge blast door -> override Bridge helm -> withdraw to Stargate.
3. **Debrief & Briefing Terminal carried-state preparation (`CampaignManager.gd`, `MissionSession.gd`, `SGCBriefingTerminal.gd`):**
   - Added `CampaignManager.get_previous_stage_intel()` and `format_carryover_summary(peer_id)` to render recognizable carried HP and tactical charges (C4, claymores, smoke, medkits).
   - Stage 1 and Stage 2 victory debriefs now state `INTEL SECURED`, `NEXT: <next stage title>`, and live `CARRIED: <HP & charges> (RESUPPLY IN SGC ARMOURY)`, while failure debriefs explicitly clarify that retry replays the same stage & seed with prior carryover preserved.
   - Level 27 `SGCBriefingTerminal` now renders `PRIOR INTEL` and `CARRIED STATE` on Stages 2 and 3.

## Verification

- `test_campaign_progression`: verified Stage 1->2->3 debrief narrative links, carried HP/C4/claymore preview in debrief and briefing terminal, failure/retry vs victory/advance contrast, and Stage 3 reactor-before-bridge briefing.
- `test_campaign_persistence`: verified save/reload resume at Stage 2 preserves stage, seed, carried HP & spent C4 charges, `get_previous_stage_intel()`, and `format_carryover_summary()`.
- `test_campaign_multiplayer`: verified remote ENet guest sees Stage 2 outpost-ring-code -> Deck 1 breach -> manifest link on both home HUD and Level 27 terminal.
