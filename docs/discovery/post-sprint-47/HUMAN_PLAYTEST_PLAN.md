# Human Playtest & UAT Plan (`D-011` Acceptance)

> **Purpose:** Automated single-process tests verify script contracts, **not fun, clarity, ergonomics, audio legibility, or art appeal**. This plan provides exact, reproducible two-PC multiplayer & solo checklists for the owners to validate gameplay and sign off sprints cleanly under Decision `D-011`.

---

## 1. Pre-Session Checklist

- [ ] Two networked machines (or host + remote LAN/Internet peer; record OS/GPU resolution, e.g., `1920×1080` or `1280×720`).
- [ ] Clean build on verified SHA; confirm audio volume slider at 70–100%.
- [ ] Optional host dedicated vs listen-host recorded in observation log below.

---

## 2. Core Two-Player Co-op Scenarios (45 Minutes Total)

### Test Case A — Split-World Gate Dispatch & Return Under Closed Iris (`Operation Infiltration` / `Campaign Stage 1`)
1. **Brief & Deploy (5m):** Host selects `Campaign: Operation Ha'tak Strike`, Difficulty `Standard`, one Heavy + one Recon/Tech. Both spawn in SGC Level 28/27. Check: Is Control Room HUD free of stale `"WAVE 1/3"` text? Are DHD vs Iris consoles physically unmistakable without accidental overlap?
2. **Outbound Dial & Entry:** Player 1 dials outbound from SGC (`no GDO`), Player 2 operates Blast Shutters / Iris (`closed` behind team or closed after Player 1 enters). Confirm single `[E]` at `DialPhase.COMPLETE` cannot accidentally abort the mission.
3. **Infiltration & Discovery:** Offworld team sneaks toward Generator & Command Records. **Ask:** Can you tell where objectives lie from room signage/briefing without staring at floating text through concrete walls? Does suppressed `MP5-SD` sound distinct and allow stealth kills?
4. **Return Under Fire & GDO IDC (`TECH-01` Gate):** SGC teammate (or test toggle) ensures SGC Iris is **CLOSED**. Away teammate dials Earth `7` chevrons + `4`-beat GDO IDC on Offworld DHD. Confirm: SGC Iris opens smoothly upon GDO authorization, team steps through alive without hitting closed Iris.

### Test Case B — Rescue Under Pressure (`Alpha Site — Operative Rescue`)
1. Enter `Alpha Site Rescue` on `1280×720` or `1920×1080`.
2. Verify observation deck window displays genuine exterior terrain (no clipping trees, no blank blue sky void), and `Lt. Vance` reads as a believable Tau'ri human officer rather than a capsule.
3. Have Leader trigger `Make Contact`, engage checkpoint patrol, deliberately get Leader **downed** (`bleedout` timer active), verify Teammate can step near `Lt. Vance` to transfer lead cleanly OR revive Leader while fighting enemies (and verify downed players take real danger if left exposed).
4. Verify context prompts (`[E]`, `[F]`) never overlap the weapon ammo box on HUD.

### Test Case C — Escalating Mothership Climax (`Operation Ha'tak Strike` Stages 2–3)
1. Finish Stage 1 -> advance into Stage 2 (`Mothership Ring Breach`) & Stage 3 (`Bridge & Engineering`).
2. Verify carried-over weapons, ammo, throwing knives, smoke/C4, and health carry accurately across stages.
3. Trigger Transport Rings (`5`-ring slam/beam), engage `Horus` First Prime & `Goa'uld Lord` (Shield + Kara Kesh), trigger shipboard alarm escape countdown -> extract cleanly.

### Test Case D — SGC Defense & Mutators (`sgc_defense`, Medium/Hard + Mutator UI)
1. Launch `SGC Defense` on **Hard** with at least one lobby Mutator active.
2. Intentionally have ROM carrier die or disconnect while carrying the Lab Patch ROM (`TECH-06` check) — confirm teammate can still retrieve the dropped/reset ROM cleanly and upgrade the Control computer.
3. Repair Iris while wave chevrons are actively dialing (`TECH-07` check) — confirm incursion finishes/advances cleanly without stuck `enemies_alive > 0`.

---

## 3. Subjective Quality & Sign-Off Form (Copy per Session)

```text
Session Date / Git SHA:
Players (Host Callsign / Guest Callsigns & Specs):

1. SGC & Gate Ritual Clarity (1-5): ___   Notes:
2. Combat Gunfeel, Cover & Lethality (1-5): ___   Notes:
3. Stealth Fairness & Objective Discovery (1-5): ___   Notes:
4. Co-op Interplay / SGC Split-Team Utility (1-5): ___   Notes:
5. Visual Immersion & Character Readability (1-5): ___   Notes:
6. Audio Mix, Weapon Distinction & Mood (1-5): ___   Notes:
7. Overall Fun / Replayability Verdict: [Accept / Changes Requested / Reject]
Blocking Issues Observed:
```
