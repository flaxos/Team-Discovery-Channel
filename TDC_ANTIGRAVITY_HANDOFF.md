# TDC Antigravity handoff — 12 December 2026

Historical acceptance snapshot. Flax subsequently authorized committing, opening a
PR and merging this work to main. Delivery is recorded in Git history; the
remaining export warnings and human acceptance below are still open.

Codex is done editing. It is safe for Antigravity to take ownership. No Codex
verification jobs remain running. This was one bounded teardown fix-and-verify
pass; do not restart the menu implementation or discard the current changes.

## Checkout and work

- Checkout: `/home/flax/games/Team-Discovery-Channel` (the supplied checkout).
- Branch: `codex/sgc-deployment-menu`.
- HEAD: `0c6745858f1bc682e0d647a82fe3379822e2886b`.
- Implementation remains uncommitted. No push, merge, clone or extra worktree.
- Preserve the original 45 unrelated untracked UID files listed in
  `build/deployment-menu/initial-status.txt`; they are not task deliverables.
- Exact final status and source hashes: `build/deployment-menu/handoff-status.txt`
  and `docs/reviews/sgc-deployment-menu-evidence.json`.
- SGC navigation SHA remains
  `d157c07fc61400ac67e32a48fb8e4402849898adab12a94665a07a407284493c`.

The menu/squad implementation is present: 23 teams, named SG-1 era presets,
mixed four-member rosters, qualified weapons/two gadgets, saved profiles, four
cosmetic previews and integrated existing missions. Solo has three production
bots; co-op claims existing pawns and retains consumed state through handover,
reconnect, travel and campaign carryover. Review:
`docs/reviews/2026-12-12-sgc-deployment-menu.md`. Accepted contract:
`docs/plans/sgc-deployment-menu.md`.

## Bounded fix

Added `client/scripts/world/SpawnedActorTeardown.gd`, armed by GateRoom and refreshed
when ModularMission creates late ally/air spawners. Its first-exiting child frees
replicated actors while their spawners still exist. This fixes the exported
actor/spawner teardown errors without filtering diagnostics, changing combat,
changing measured stress populations, or upgrading pinned Godot 4.4.1.

## Verification and exact remaining failure

- Earlier full run: 227 Godot suites plus strict import (228 checks); 209 checks
  passed initially and all 19 failures passed focused rechecks. Evidence:
  `build/deployment-menu/regression-resolution.json`. This is coverage assembled
  from the full run and rechecks, not a claim of a new full run after this fix.
- After teardown fix: strict import + seven focused suites all pass. Command:
  `python3 tools/run_godot_tests.py --timeout 240 --output build/deployment-menu/bounded-source test_squad_runtime test_squad_bot_actions test_squad_travel test_squad_multiplayer test_squad_dedicated test_mission_restart_cleanup test_campaign_persistence`.
- Clean Linux export and all eight standalone probes pass: catalogue, profiles,
  menu, runtime, bot actions, travel, public missions/completion and credits.
  Commands/logs are in `build/deployment-menu/bounded_verify.py` and
  `build/deployment-menu/bounded-results.json`.
- Release three-bot stress passes all five acts cleanly: p95
  8.47 / 14.47 / 14.53 / 12.26 / 12.59 ms (16.6 ms gate). Protocol unchanged:
  seeds 6800–6804, 120 warmup / 600 samples, four standing operatives,
  at least 24 live Jaffa / two live aircraft. Earlier editor three-bot probes
  exceeded budget; those logs remain available. Existing legacy S68 passed.
- Python 73/73 and credits sync passed against the earlier fresh export;
  `python-tools-final.log` and `credits-sync-final.log` retain that evidence.
  After this fix, a fresh exported dedicated-server smoke also passes:
  `TDC_EXPORT_SMOKE_DIR=$PWD/build/deployment-menu/export python3 -m unittest discover -s tools/tests -p test_linux_export_smoke.py -v`.
- Source Forward+ captures, 17 allowed body/weapon fits, seven gadget inspectors,
  controller navigation and 720p/1080p/1440p checks passed. Selected images are
  under `docs/reviews/deployment-menu-captures/`.
- **Still fails:** strict exported GPU/menu probe. It finishes its captures but
  emits two native disconnect errors on `root` (Window), signals `focus_entered`
  and `tree_exited`, callable empty. Log: `build/deployment-menu/pck-gpu-preview.log`.
  This is not a pass even though the process returns 0. `bounded-live.json`
  correctly ends failed at this final probe. Do not hide or whitelist the errors.

Fresh candidate binary + adjacent PCK:
`build/deployment-menu/export/stargate-sg-extraction.x86_64`.
The candidate is reviewable; strict release acceptance remains open.
Generated scripts and logs are in ignored `build/deployment-menu/`; they are not
additional project copies. Preserve prior failed logs for comparison.

## Human acceptance and next bounded task

Human solo walkthrough, owner/guest co-op session and subjective art acceptance
remain **not run / open**, per Flax. Do not mark them accepted automatically.

Antigravity's next bounded task: isolate the exported menu root-window connection
warnings (PopupMenu/OptionButton lifetime), make at most one safe project fix on
pinned Godot 4.4.1, and rerun the same strict exported GPU/menu probe. A related
upstream native callable issue is documented at
https://github.com/godotengine/godot/pull/123998 ; engine attribution is an inference.
Keep the roster/gameplay implementation and existing acceptance evidence intact.
Do not push or merge without a new instruction.
