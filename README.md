# Team Discovery Channel

Stargate SG Extraction is a Godot 4.4.1 tactical co-op game for up to four operatives. Defend the SGC, deploy to an offworld compound or play the three-stage Operation Ha’tak Strike campaign. The Alignment & Voting app is a separate planning tool.

For current design, playable missions and the next proposed sprints, start with the [GDD](GDD.md) and [roadmap](ROADMAP.md).

## Play locally

From the checkout you want to test:

```sh
godot --path client
```

In the lobby, select a callsign and class, click **ESTABLISH SGC BASE**, choose **LEVEL / MISSION**, then click **LAUNCH SELECTED MISSION**.

Public SGC-first entries include **Campaign: Operation Ha'tak Strike (3-Stage Dossier)**, **Operation Outpost Recon — P3X-421** (choosing Standard, Timed Extraction, or Alarm Escape orders at Level 27), **Operation Village Recon — P6G-312**, **Operation Alpha Site Rescue — P4X-650**, **Qualification: The Missing Survey Ping — P2X-119** (optional supervised practice), and **SGC Emergency — Endless Foothold Defense & Evacuation**. Full catalogue entries and developer `--mission` flags are in the [mission catalogue](GDD.md#mission-catalogue-at-the-reviewed-revision).

To preselect quiet UAT, run `godot --path client -- --mission sgc_uat` (or enable the UAT toggle in the lobby), then host and launch. This flag selects the mission; it does not bypass the lobby. The normal game directory on the development machine is `/home/flax/games/Team-Discovery-Channel`; restart a running game after updating its checkout.

See the [player guide](docs/PLAYING.md) for controls, mission objectives, floor selection, shutters and multiplayer launch commands.

## Current map and validation

Operations is raised above embarkation behind sealed observation glass, with side/rear stair access; Level 27 briefing overlooks it and hosts the deployment orders terminal (`[TAB]` toggles the tactical recap). The gate is 6.7 m across, inside a 24 m wide, 12 m high chamber. These are playable SG-1-informed proportions, with authored peripheral corridors and Level 26 support rooms.

The lift has aimed floor buttons and a floor picker. Both factions navigate the region graph, stairs and lift. Corridor openings are clipped to adjoining rooms; enclosure validation checks the built walls, floors, ceilings and connecting shafts. A failed enclosure check blocks the navigation bake. Buffer-lockout and ROM-upload messages use the objective HUD rather than opening a stuck dialing panel.

The [map authoring contract](docs/maps/sgc.md) covers layout references, schema, art-replacement slots, navigation and enclosure checks. Modular facilities are built with a separate room kit and the shared [AI authoring CLI](docs/maps/ai-level-authoring.md). The [roadmap](ROADMAP.md) tracks the completed Sprints 0–60, PR `#148`, and remaining human acceptance gates (`D-011`).

## Developer checks

```sh
python3 tools/run_godot_tests.py --profile full --timeout 240
python3 -m unittest discover -s tools/tests -v
python3 tools/sync_asset_credits.py --check
```

As of **5 December 2026**, the full test inventory discovers **195 Godot suites** (`--profile full --list`), **69 Python tooling tests** (`tools/tests`), and **42 credited assets**, with all 5 hosted CI checks green on `main` (`abf08c1`, PR `#146`) and PR `#148` (`feat/foothold-endless-airman-balance`). See [testing and UAT](docs/TESTING.md#current-baseline) for detailed suites and manual UAT routes.

## Alignment & Voting app

```sh
npm ci --prefix alignment-app
npm run dev
```

Open [localhost:5173](http://localhost:5173). Retrieve the local access token with `npm --prefix alignment-app run auth-token` and enter it in the app. The API listens on loopback port 4100 by default. Its authentication, deployment settings and generated-document export contract are in the [Alignment app guide](docs/ALIGNMENT.md).

Voting exports write planning snapshots under `docs/generated/`; they do not replace these maintained project documents.

## Project documentation

Start with the [roadmap](ROADMAP.md) and the [documentation index](docs/README.md). [GDD.md](GDD.md) describes the implemented design and future vision; [BOOTSTRAP_PROMPT.md](BOOTSTRAP_PROMPT.md) is the current contributor handoff; [TEAM_CONTRACT.md](TEAM_CONTRACT.md) records the team's grounding pact. Historical plans and audits are linked separately from current operating instructions.

Contributors: **flaxos** — AI orchestration, core systems and combat; **Scotty** — multiplayer, game feel, weapons and perks.
