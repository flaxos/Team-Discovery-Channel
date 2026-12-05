# Playing and local UAT

Use Godot **4.4.1**. Run commands from the repository root unless using an absolute `--path`.

## Start the updated map

```sh
godot --path client -- --mission sgc_uat
```

1. Enter your callsign and choose a specialization/loadout.
2. Click **ESTABLISH SGC BASE (HOST PORT 7777)**.
3. In **LEVEL / MISSION**, choose one of the 6 public operations:
   - **SGC Emergency — Endless Foothold Defense & Evacuation** (`sgc_defense`): Defend Cheyenne Mountain against escalating endless waves and dial `P4X-650` after Wave 3+ (with difficulty objectives cleared) or hold endlessly.
   - **Operation Outpost Recon — P3X-421** (`travel_infiltration`): Start at SGC, pick **Standard**, **Timed Extraction**, or **Alarm Escape** withdrawal orders at the Level 27 Briefing Terminal, gear up at Level 28 Armoury, dial out, and return home via Earth DHD + 4-beat GDO IDC ([D-029](DECISIONS.md)).
   - **Campaign: Operation Ha'tak Strike (3-Stage Dossier)** (`campaign_operation`): Linked 3-stage campaign (`P3X-421` Outpost → Ha'tak Cargo Bay → Ha'tak Hyperdrive & Bridge) with carried intel, squad supplies, seeds, mutators, and career honors.
   - **Operation Village Recon — P6G-312** (`travel_offworld_village`): Deploy from SGC to a secluded southern clearing safely screened from fire, follow the pine-forest trail to disable the village relay, download garrison dispatches, and return home.
   - **Operation Alpha Site Rescue — P4X-650** (`travel_alpha_site_rescue`): CSAR mission from SGC to overrun Alpha Site `P4X-650`; rescue stranded operative `LT. VANCE` and bring squad + survivor back to Cheyenne Mountain.
   - **Qualification: The Missing Survey Ping — P2X-119** (`travel_survey_qualification`): Optional supervised training operation covering Level 27 orders, SGC outbound dialing, Earth DHD + GDO IDC, stealth route choices, and debrief without mutating campaign records.
4. Choose difficulty (plus optional mutators/seed on campaign runs) and click **LAUNCH SELECTED MISSION**.

For development/testing, toggle **Show UAT Missions** in the lobby to reveal `sgc_uat` (**SGC UAT Base — No Hostile Activation**) and `modular_extraction_uat`. Standalone offworld test scenarios (`goauld_infiltration`, `goauld_timed_extraction`, `goauld_alarm_escape`, `offworld_village`, `alpha_site_rescue`) and dev fixtures (`two_worlds_dev`, `mission_draft`) are hidden from normal lists but still launch via `--mission <id>`. See the [infiltration guide](maps/goauld-infiltration-mission.md) and [modular guide](maps/modular-extraction-mission.md).

Modular-mission Jaffa can now send a trailing guard around another entrance while an earlier rank engages you. Locked security doors can stop that route; ordinary closed doors can still be opened by guards. If there is no usable alternate, they keep their ordinary combat/cover behavior. [Behavior and limits](maps/modular-flanking.md).

The Goa'uld corridor kit now covers corners, junctions, wide passages and width
adapters: 14 of the compound's 20 rooms have built pieces. Floor runners continue
through branches; physical room sizes, doors and routes retain their existing
rules. See the [visual review and gallery](reviews/2026-11-18-sprint6-goauld-corridors.md).

A hidden development mission, **Two worlds** (`--mission two_worlds_dev`), loads the quiet SGC and the Goa'uld compound side by side without gate travel for coexistence tests and frame-cost measurement ([architecture](ARCHITECTURE.md#worlds-and-the-session)).

UAT inherits the Defense map, including props, friendly personnel, stairs and the lift. It disables automatic hostile gate activations and enemy waves; it is an exploration/test mode rather than an extraction run. Difficulty is disabled. The host owns mission/difficulty selection; clients receive it, including on joining and retry.

When SGC Defense reaches its debrief, combat stops and health stays at the result state. A squadmate joining at that point sees the debrief. **Retry Mission** starts a fresh round for the connected squad.

The base game on the development machine is `/home/flax/games/Team-Discovery-Channel/client`. To ensure that copy is loaded:

```sh
godot --path /home/flax/games/Team-Discovery-Channel/client -- --mission sgc_uat
```

An Orca worktree is a separate checkout. Updating either copy does not update the other, and changing files does not refresh an already running game. Restart after installing fixes. If you see the old flat control room or cannot select missions, check the launch path and branch/commit first.

## Multiplayer

The default ENet port is **7777/UDP**. A joining player enters the host address in the lobby and clicks **DIAL IN / CONNECT**. The host launches the selected mission.

For a dedicated server and client, use separate terminals:

```sh
godot --headless --path client -- --server --port 7777 --mission sgc_defense --difficulty medium
godot --path client -- --connect 127.0.0.1 --port 7777 --name Carter --class carter_tech
```

For a quiet dedicated server, replace the server mission with `--mission sgc_uat`; for the modular mission, use `--mission modular_extraction_uat`; for Timed Extraction, use `--mission goauld_timed_extraction`; for Alarm Escape, use `--mission goauld_alarm_escape`. A dedicated server has no host operative, so on the modular mission any connected operative's **Retry mission** restarts it for everyone. If the server stops, clients return to the lobby. Replace `127.0.0.1` with the server's address for another machine. The dedicated server bypasses the lobby; a normal client does not. Keep peers on compatible code. Selecting `--mission` on a joining client does not override the server.

## Default controls

Bindings can be changed in **TACTICAL CONTROLS & FIELD MANUAL** in the lobby or with **F1 / ESC** during a mission. Prompts follow your bindings; the defaults below assume no remapping.

| Action | Default |
| --- | --- |
| Move / sprint / crouch | WASD or arrows / Shift / C or Ctrl |
| Fire / aim down sights / reload | Left mouse / hold right mouse / R |
| Interact; hold for revive or repair | E |
| Give reserve ammunition to aimed teammate | B |
| Primary / secondary | 1 / 2 |
| Claymore / ballistic shield / smoke | 3 / 4 / 5 |
| Class gadget or nearby-body drag / dedicated drag toggle | G / H |
| Cycle C4 timer mode | T |
| Squad wheel / context ping | Hold Q or M4 / tap Q or M4; MMB quick ping |
| Briefing recap overlay | Tab |
| Zoom | Mouse wheel |

While holding ADS, hold Q/M4, move the mouse to a squad-wheel slice, then release Q/M4 to issue the order without releasing ADS. The center deadzone cancels. Rebinding conflicts offer Swap, Replace or Cancel. ESC cancels input capture; RESET DEFAULTS restores defaults. Held actions reject mouse-wheel pulses. Settings persist in Godot's `user://keybindings.cfg`.

To share ammunition, aim at a standing teammate within **3 metres** and press **B**.
Both active weapons must use the same ammunition: MP5/M9 share 9×19 mm, P90 uses
5.7×28 mm, and M249 uses 5.56×45 mm. Staff and Zat energy weapons cannot share.
Each press gives up to one recipient magazine from your reserve, capped by your
stock and their reserve capacity; loaded magazines stay intact. The aimed prompt
shows the amount or a reason such as incompatible ammunition, full reserve or a
reload. Walls block transfers. Both participants receive confirmation after the
server accepts it. Sharing is unavailable while incapacitated, traveling or after
the mission result. The binding follows remapping in the field manual.

## Floors, stairs and shutters

The main floors are Level 28 at 0 m, Level 27 at 5.5 m, and Level 26 at 11 m. The Level 28 control room has a 1.5 m raised floor, with sealed glass overlooking embarkation. Reach it by the side/rear stairs; there is no direct embarkation-to-control-room doorway. The corner spiral connects operations to briefing. Service stairs provide other vertical routes. Level 25 is not playable.

Inside the lift, press **E** away from a specific control to open the floor picker. Select Level 28, 27 or 26. Alternatively, aim at the individual cabin button and press **E**. Travel takes about three seconds per floor, plus door operation. The current/moving picker choices are disabled; calls made during transit can queue. The rider should remain on the cabin floor, including the full Level 26→28 descent.

The control-room window and briefing-room window have separate shutter consoles. Toggle the console in the room whose window you want to seal. Side blast doors use their own consoles. These operations are server controlled and replicated.

## Endless Foothold Defense and the buffer-lockout objective

| Difficulty | Requirements before optional Alpha Site (`P4X-650`) evacuation |
| --- | --- |
| Easy | At least 3 cleared incursions, Control Room clear of hostiles. |
| Medium | 3 cleared incursions, clean Lab ROM computer upgrade, and Control Room clear. |
| Hard | Medium requirements plus Trinium Iris servo repair during an active incoming breach. |

- **Escalating Endless Breaches:** Incoming windows open for 38 seconds with a 20-second baseline recharge after Wave 1 (shortening to `8–16s` on higher waves). Wave sizes and spawn cadence scale with both wave number and active co-op player count, deploying Shock Guards earlier (`Wave 2`), mid-wave side corridor flanking squads (`Wave 4+`), and periodic Goa'uld System Lords (`Waves 4, 7, 10...`). Once Wave 3+ objectives are met, you can either dial `P4X-650` during intermission to evacuate or stay and fight endless waves for score.
- **Sector Takeovers & Base Compromise (`100%` Overrun):** Jaffa push past the Gate Room along the `CONTROL_ROOM`, `EAST_CORRIDOR`, and `WEST_CORRIDOR` routes. Hostiles inside the Control Room lock out outbound dialing (`CONTROL ROOM BREACHED: CLEAR HOSTILES TO ACCESS DIALING COMPUTER`) and escalate Base Compromise (slowly recovering when inner corridors are cleared). If Base Compromise reaches `100%`, the mission fails (`MISSION FAILED - SGC OVERRUN (BASE COMPROMISED)`).
- **Supportive SGC Airmen:** Allied Airmen (`Airman Davis` and `Sgt. Siler`) suppress advancing Jaffa with burst MP5 fire (`4.8°` spread, 24-round magazine reloads), slower-tracking `.50 cal` turret bursts, fallback behavior under pressure, and player revives — operatives must hold the Gate Room and reclaim breached sectors themselves.
- **SGC vs Offworld Dialing:** From the SGC Control Room console, enter 7 chevrons without a GDO code (`require_gdo_auth = false`). From an offworld Earth DHD, dial the 7-chevron Earth address and enter your 4-beat GDO IDC (`require_gdo_auth = true`), which automatically opens the SGC Iris unless safety-locked ([D-029](DECISIONS.md)).

**DIALING BUFFER LOCKED** means retrieve the clean ROM from the Level 28 laboratory, return to the control-room dialing computer and hold interact for the upload. It is a mission objective, not a system error. Its notice and upload progress appear in the objective HUD. They must not open a permanent dialing overlay. An approved dialing session opens its own panel; cancelling the interaction closes it.

If the old undismissable lockout panel is still on screen after updating, restart the running game to load the fix. Report the mission, difficulty, floor, exact message and action that triggered any recurrence. For map gaps, include the two connecting rooms, direction of travel and a screenshot if available; the [enclosure rule](maps/sgc.md#indoor-enclosure-rule) covers structural closure, while visual review covers rendering.
