# SGC Deployment menu — accepted implementation contract

Requested 11 December 2026, based on `0c67458` in this checkout. Work branch:
`codex/sgc-deployment-menu`. Preserve the SGC rebuild and the 45 original
untracked UID files recorded in `build/deployment-menu/initial-status.txt`.
No additional checkout/worktree. The user asked to implement the complete plan.

## Locked user choices

- Full four-person squad: one chosen operative + three AI in solo; humans claim
  slots in co-op and AI fills vacancies. One operative + orders, no body swapping.
- Screen-first team information with clearly labelled expanded/TDC additions.
- Classic SG-1 by default; Jonas and Mitchell presets and Vala reserve; four active.
- Mixed detachments; personnel retain their own qualifications and roles.
- Real 3D kit previews using existing bodies/role outfits, not celebrity likenesses.
- One primary, one sidearm, two distinct gadgets. Radio/GDO/basic kit standard issue.

## Catalogue and doctrine

The authoritative native catalogue is `client/resources/squad/catalogue.tres`.
It contains SG-1 through SG-22 plus SG-25, numerically sorted; do not invent
SG-23/24. Screen reference:
https://rdanderson.com/stargate/lexicon/entries/sgteams.htm . Team membership,
expanded role interpretations, TDC four-person composition and equipment policy
are separate claims. Generic personnel are original SGC operatives, not invented
historical cast. Named roster is O'Neill, Carter, Jackson, Teal'c, Jonas, Mitchell,
Vala, each unique across the four active slots.

Default templates:
- General: leader/recon/engineer/medic (SG2,4,6,10,14,15,17,19,20,21,22,25).
- Marine: leader/heavy/rifleman/medic (SG3,5,18).
- Science: leader/engineer/cultural/medic (SG7,11,16).
- Medical: leader/medic/medic/rifleman (SG8,12).
- Diplomatic: leader/cultural/rifleman/medic (SG9).
- Survey: leader/recon/cultural/medic (SG13).
- SG1: O'Neill P90/M9/C4/claymore; Carter P90/Zat/medkit/shield;
  Jackson P90/M9/smoke/shield; Teal'c staff/Zat/smoke/knife.
  Jonas replaces Jackson; Mitchell replaces O'Neill; Vala is a late-era reserve.

Qualifications are immutable trusted member data, not client-provided tags.
Common: P90, MP5, M9, smoke, shield, throwing knife.
SAW + deployable M2: heavy specialists of SG3/5/18 only.
Staff: Teal'c is the only initially qualified member.
Zat: all seven SG1 characters; SG2/17 leader+recon, SG3/4 leaders (explicit TDC doctrine).
C4/claymore: leader/recon/engineer demolition qualification.
Medkit: medics and Carter's retained field-aid training.
Reuse current weapon/gadget stats, charges/cooldowns and four combat archetypes;
science/cultural/medic reuse the current tech stat archetype but distinct job labels.
World-mounted weapons retain existing interaction rules.

## Menu and saving

Left: team search/dropdown, variant, purpose/source badge, saved profiles.
Centre: four equipped operatives, selected-member focus/rotation/weapon inspection.
Right: Personnel / Loadout / Mission panels. Bottom: four slot cards, ownership,
readiness and Deploy. Top: Solo/Host/Join/settings/status. Retain keybindings,
credits, campaign continue/reset, difficulty, modifiers/seed, developer mission toggle.
No combat/network/mission actors may be instantiated by preview rendering.
Shared production appearance/weapon builders supply real fit, outfits and gear.

Team switches recall per-team drafts (Custom badge); Restore Defaults is explicit.
Autosave last profile and named Save As/Duplicate/Delete. Save IDs and selections,
not runtime health/ammo. Versioned local store separate from operative identity;
atomic writes, visible repair notices, preserve malformed/unsupported originals.
Named characters keep fixed roles. Replacing a slot can attach another team's
qualified member; no duplicate operative IDs. All presets immediately available;
no XP/currency/grind or new weapon/character art phase.

## Runtime and network

Host-authoritative squad profile, ownership and equipment validation; clients claim
one slot and edit only that member's allowed kit. Stable slot/actor IDs are separate
from transport peer IDs. No fake ENet peers. Validate at edits, ready, launch,
respawn/transfer, armory, resupply and gadget/weapon actions. A fifth human is rejected.
Human/bot control uses the same operative weapons, ammo, damage and gadget actions.
Bots reuse existing navigation, targeting, cover, suppression and revive tactics.
Extend orders with member targeting and Use Gadget 1/2; explosives/portable M2
require explicit orders; aid/cover can be automatic. Do not auto-dial gates or
complete campaign objectives. Gameplay role specialization must be real, not a
menu-only or MP5-only stand-in.

Fill to four active operatives; replace generic deployable escort Airmen, retain
facility guards/civilians/objective NPCs. Downed/standing/mission outcome and
extraction rules include roster actors. Dedicated server has no host pawn.
Join/disconnect changes control of the existing operative, retaining position,
health/ammo/charges/cooldowns; no duplicate or refill. Reconnect remembers slot.
Preserve authoritative multi-world travel, retry and campaign carryover.
Retain legacy class IDs/API adapters; test legacy behavior separately while all
normal menu/dedicated squad flows use the complete roster.

Mission panel consumes existing public catalogue/campaigns with objectives,
briefing/progress and recommended roles. Recommendations do not invent hard team
locks. Keep SGC briefing + gate travel and existing campaign saves. Freeze planning
edits on deployment; armories enforce the same equipment policy.

## Verification and completion

- [x] Branch and original-work inventory; native catalogue and shared policy.
- [x] Catalogue qualification/forgery/mixed/era tests and save/recovery tests passed.
- [x] Authoritative runtime loadouts and qualification-enforced field kit/armory.
- [x] Stable four-slot ownership, human/bot control, real bot weapons/gadgets/orders.
- [x] Mission transfer, campaign/outcomes, late join/disconnect/reconnect/dedicated.
- [x] Deployment UI with shared 3D previews and all existing mission/session controls.
- [x] Menu persistence, UI/controller 720/1080/1440, real GPU fit/performance evidence.
- [x] 1/2/4 human + vacancy AI, fifth rejection, ownership races/invalid requests.
- [x] All public missions launch with correct squad; representative full completion.
- [ ] Full Godot/Python checks, clean Linux export/probes, credits, final source audit.

Generated evidence belongs in `build/deployment-menu/`. Do not call the work
complete based on catalogue/UI alone. Preserve the original scope through compaction.
No new science/diplomacy minigames, story missions, body-switching or likeness art.

Acceptance follow-up: the implementation is present, but strict exported-menu
diagnostics and human UAT remain open. See `TDC_ANTIGRAVITY_HANDOFF.md` for the
bounded 12 December handoff and the latest checks; do not infer release acceptance
from passing functional assertions alone.
