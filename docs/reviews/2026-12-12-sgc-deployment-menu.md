# SGC deployment menu and four-operative squad

Implementation branch: `codex/sgc-deployment-menu`, based on `0c67458`.
The earlier SGC rebuild, its navigation graph and its open human acceptance are preserved.
The original 45 unrelated untracked UID files remain outside this task's change set.

## Player experience

The main menu now combines detachment selection, personnel, equipment, 3D inspection
and existing mission/campaign selection. SG-1 is the default, with classic, Jonas and
Mitchell presets; Vala can replace an active member. SG-1–22 and SG-25 provide 23
numerically ordered team choices and 95 personnel profiles. Four members deploy.
Mixed teams retain each member's own qualifications. No progression unlock is required.

The catalogue separates television team purposes from TDC composition and equipment
doctrine. Generic teams use original personnel profiles rather than invented historical
cast. Team reference: [Richard Dean Anderson's SG-team lexicon](https://rdanderson.com/stargate/lexicon/entries/sgteams.htm).
Named cards distinguish Carter's science/engineering from Jackson's archaeology/languages.

Each operative chooses a primary, sidearm and two different gadgets. The same policy
checks the menu, host, pawn actions and armory. Marine heavy specialists qualify for
SAW/portable M2; Teal'c qualifies for staff; designated alien-sidearm training controls
Zats. Medkits and demolition equipment also require individual qualifications.
World-mounted M2s retain their existing interaction rules.

Per-team drafts, the chosen operative and named squads persist separately from operative
identity and campaign runtime state. Save As, Duplicate, Delete and Restore Defaults
are available. Saves contain IDs, use atomic replacement, repair unavailable choices
and preserve malformed originals with a visible notice.

Solo starts a private loopback session with one human and three vacancy bots. Host/Join
use the same four slots; humans claim existing operatives. Each has a stable actor key,
separate from the real transport peer. Joining, leaving and reconnecting preserve the
pawn, position, health, weapon inventory, gadget charges and cooldowns. A dedicated
server has four roster actors and no physical host operative. A fifth human is rejected.

Bots drive the production PlayerController/WeaponBase, with shared navigation and cover
helpers. They fire/reload the chosen weapons, use an equipped sidearm when the primary
is unavailable, revive casualties, provide field aid, and obey member-specific orders.
Explosives and portable M2s require explicit gadget orders. Bot-only presence cannot
advance reach/extraction objectives or story room triggers. Briefing, dialing and mission
interactions remain human actions; the squad still counts in survival/extraction rules.

## Controls and inspection

- Select a roster card, edit Personnel/Loadout/Mission, then Deploy. Claim chooses the
  human-controlled slot. Co-op guests mark Ready; edits clear readiness.
- Drag or use orbit buttons/LB–RB to rotate the cosmetic preview. Inspect primary,
  sidearm or either gadget. Four pooled rigs share production materials, weapon builders
  and hand fitting; the preview contains no health, combat, physics or network actors.
- D-pad/left stick navigates the menu, A selects, B cancels. Keyboard focus and scroll
  panels reveal saved-squad and mission settings. Keyboard controls and credits remain.
- G and Y use equipped gadgets 1/2. In the squad wheel, 1–4 selects a member and 0 selects
  all/nearest AI. The wheel includes both gadget orders. One human operative is controlled
  throughout; ownership changes do not provide body hopping.

The existing generic body/role outfits are reused. Field-aid inspection uses an original
procedural pouch; other kit inspectors reuse existing prop meshes and cosmetic adapters.
No new external asset download or licence dependency was introduced.

## Verification evidence

Generated logs and full matrix captures are under `build/deployment-menu/`.
The handoff at `TDC_ANTIGRAVITY_HANDOFF.md` records the bounded acceptance pass.
`build/deployment-menu/regression-resolution.json` links the original full run and its successful focused rechecks.

Already observed in focused checks:

- Native catalogue/era/mixed-team/forgery rules and profile recovery/persistence.
- Actual four-pawn mission spawning; consumed inventory survives ownership and transfer.
- Real multi-process listen-host ownership, 2/4 humans, overflow rejection and reconnect.
- Production AI P90 damage/reload, field aid and explicitly ordered portable M2.
- Seven public mission launches and complete infiltration via its actual stations and
  whole-standing-squad extraction; two-world travel and split-squad defeat.
- Forward+ 720p/1080p/1440p images, 17 allowed archetype/weapon fits and seven equipment inspectors.
  An uncapped 180-frame source-menu sample recorded p50 1.503 ms / p95 2.395 ms,
  four preview rigs and approximately 459 MiB reported video memory on RTX 3060.
  This is local evidence, not a hardware-independent performance guarantee.

The original full run covered 228 Godot checks (227 suites plus strict import): 209 passed initially and all 19
failures passed focused rechecks (`regression-resolution.json`). Later bot steering
changes passed bot actions, travel and public mission completion. Python's 73 tests
passed against the fresh Linux export, including the actual exported dedicated
server, and the 50-asset credits check passed. These results precede the bounded
spawn-teardown fix; its focused rechecks are recorded separately in the handoff.

The extra three-bot stress probe retained four standing operatives, at least 24
live Jaffa and two live aircraft for all five 600-frame samples after 120 warmup
frames. The editor build exceeded 16.6 ms in several acts. The release build met
that budget (p95 10.05 / 15.40 / 16.54 / 14.36 / 13.46 ms), but initially failed the
strict diagnostic check because replicated actor cleanup emitted native errors.
The bounded fix retires those actors while their MultiplayerSpawners remain alive;
it does not suppress diagnostics or alter the measured workload.

An independent exported menu-window issue reports invalid native disconnects for
`root.focus_entered` and `root.tree_exited`. Functional controller/capture assertions
pass, but that does **not** make its strict package result a pass. This resembles
Godot's documented [native callable connection issue](https://github.com/godotengine/godot/pull/123998);
the engine attribution remains an inference, not a verified project fix. The
handoff records whether this warning persisted after the bounded pass.
Human solo/co-op play and subjective art acceptance remain open; automated checks do
not change the owner's earlier acceptance decision.

## Runtime compatibility

Normal menu, CLI auto-start and dedicated flows use `host_squad_game()` and the complete
roster. The existing `host_game()` class-only API and explicit `--legacy-class-session` CLI adapter remain available to legacy fixtures. Normal dedicated launches do not use the adapter.
Legacy archetype IDs/stats are retained. Regression tests exercise that adapter separately
from the new roster flow; production squad tests do not substitute MP5 Airman stand-ins.

Roster movement synchronizers remain server-owned through control changes. A real owner
publishes validated movement intent to the host, and the host relays it to observers.
Root RPC ownership and stable actor identity are distinct. Slot edits and readiness use
host revisions; client-provided stats/qualifications/resource paths are discarded.

## Bounded handoff outcome — 12 December

The spawn teardown fix passed strict import plus seven focused source suites,
eight standalone package probes, a fresh exported dedicated-server smoke test,
and all five release stress acts without engine errors. Final release p95 values:
8.47 / 14.47 / 14.53 / 12.26 / 12.59 ms; the unchanged gate is 16.6 ms.
The exported GPU/menu probe still fails strictly on native root-window
`focus_entered` and `tree_exited` disconnect errors, despite completing its image
captures. No diagnostic filter was relaxed. Work stops at this remaining issue
for the requested Antigravity handoff. Human solo/co-op/art acceptance remains open.

See [the handoff](../../TDC_ANTIGRAVITY_HANDOFF.md) and
[the evidence receipt](sgc-deployment-menu-evidence.json).
Selected source captures: [SG-1](deployment-menu-captures/sg1-720.png),
[SG-3 heavy](deployment-menu-captures/sg3-heavy-720.png),
[mission panel](deployment-menu-captures/mission-1080.png),
[Mitchell preset](deployment-menu-captures/mitchell-1440.png).
