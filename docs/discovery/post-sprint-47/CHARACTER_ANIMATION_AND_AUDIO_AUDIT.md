# Character, Animation & Audio Audit (`main` @ `1b02db9`)

> **Evidence boundary:** Inspected via `client/scripts/entities/{SGCHumanRig.gd,SGCSquadVisual.gd,SGCCivilianVisual.gd,JaffaGuardVisual.gd,JaffaGuardArmour.gd,JaffaHorusHelmet.gd,MissionSurvivor.gd}`, `client/scripts/weapons/Weapon{Base,M9,MP5,M249,Staff,Zat}.gd`, `build/discovery/asset_measurements.json`, `build/sprint26/captures/contact.jpg`, `build/discovery/captures/05..09.png`, and `client/audio/` directory inventory (`rg` over every `AudioStreamPlayer*` call in `client/scripts/`).

---

## 1. Character Mesh & Visual System Audit

| Actor / Scene | Visual Pipeline | Measured Cost & Anatomy | Verified Quality / Gameplay Visual Defects |
|---|---|---|---|
| **SGC Operatives (4 Classes)** (`SGCSquadVisual.gd` + `sgc_airman.glb`) | Skinned GLB (`15` meshes, `1` skeleton, `18` clips) + role bone attachments (`Radio`, `Scanner`, `JaffaArmour`, `HeavyCarrier`) + runtime palette tint overrides. | `31,771` tris, `10.05 MB` GLB (`19` PNGs), `7` materials, **`413–508 ms` cold prepare hitch** on first spawn (`capture_audit*.log`). | **1.** Uniform palette color multipliers (`ROLE_PALETTES`, `SGCSquadVisual.gd:25-49`) tint O'Neill/Heavy solid toy-soldier green while creating blotchy beige patches on Reyes/Chen shoulders (`06`, `08`). **2.** Same base body mesh represents O'Neill, Carter, Teal'c, and Heavy (distinct heads/ethnic/gender silhouettes absent; Carter shares identical masculine tactical suit + cap). **3.** Fused tactical vest (`Mil_Suit_R5`) forces class pouches via texture-multiplier workarounds. |
| **SGC Friendly AI Airmen** (`SGCAirman.tscn` + `SGCHumanRig.gd`) | Same shared `sgc_airman.glb` + procedural AI state mapping. | Shared root `PackedScene` cache after `413–508 ms` warm-up. | Good shared visual economy, **but** Reyes/Chen show identical silhouette and blotchy upper-arm texture artifacts (`06`, `08`). |
| **SGC Civilians (3 Roles)** (`SGCCivilianVisual.gd` + `sgc_civilian_head.glb`) | `4` kept suit meshes from `sgc_airman.glb` (`Object_107/113/115/123`) + cropped MakeHuman head (`14,202` tris, alpha-cut hair) + solid cloth material overrides. | Combined `~40k+` tris stationary (`contact.jpg`). | Faces/hair read crisply compared to capsules, though clothing shaders (`cloth()` flat solid albedo) look glossy/plastic under point lights (`contact.jpg` Lab coat glow). |
| **Jaffa Guards / Shock / First Prime** (`JaffaGuardVisual.gd` + `JaffaGuardArmour.gd` + `JaffaHorusHelmet.gd`) | `sgc_airman.glb` suit + procedural/lofted `JaffaGuardArmour` (`Cuirass`, `WaistArmour`, `HorusHelmet` or `SerpentHelmet`). | `31,771` base tris + runtime procedural meshes; **floating bright yellow `BoxMesh` epaulets** visible in `09_alpha_corridor_floor_check.png`. | **1.** Bulbous brown procedural Serpent hood (`09`) vs crisp Falcon loft (`JaffaHorusHelmet.gd`) creates uneven Jaffa readability. **2.** Bright yellow box shoulder epaulets look unmistakably incomplete in gameplay (`09`). **3.** Overhead `Label3D` (`FIRST PRIME`, `SHOCK GRENADIER`) collides horizontally (`08`). |
| **Stranded Survivor (`Lt. Vance`)** (`MissionSurvivor.gd` + `AlphaSiteRescueMission`) | Legacy `Visuals/BodyMesh` (**procedural `CapsuleMesh` + dome beanie!**). | Untextured blue capsule (`05_alpha_obs_room_and_vista.png`). | **Critical Immersion Break:** Flagship Sprint 46–47 rescue target (`Alpha Site Rescue`) is still a pill-shaped greybox capsule! |

---

## 2. Animation Coverage Audit (`18` Clips in `sgc_airman.glb`)

Inspected directly from `sgc_airman.glb` glTF JSON chunk (`E-P5-02`):

- **Present (`18` clips, sourced from UAL1 Standard via `cktang88`):** `idle`, `walk`, `run`, `crouch_idle`, `crouch_walk`, `aim_idle`, `aim_walk`, `aim_crouch_idle`, `aim_crouch_walk`, `ready_idle`, `ready_walk`, `ready_run`, `shoot`, `downed`, `prone_crawl`, `death`, `revive_kneel`, `revived`.
- **What Works:** Locomotion speed blending (`SGCHumanRig.sample_motion`), procedural grounding lift compensation (`sgc_airman_grounding.tres`), two-palm skeletal hand alignment on weapons & M2 tripod (`SGCSquadVisual.PALM_GRIPS` / `ROLE_GRIPS`), and `JaffaAI` staff two-hand reach (`JaffaGuardVisual.update_staff`).
- **Confirmed Animation Gaps:**
  1. **Zero Reload Animations** (for M249 drum, P90 top-mag, MP5SD, or M9 slide).
  2. **Zero Item Throw / Place Animations** (C4 toss, smoke grenade, claymore set, shield deploy, throwing knife).
  3. **Zero Console/DHD Interaction Animations** (typing/operating DHD or Iris consoles).
  4. **No Paired Victim <-> Medic Revive or Body-Drag Animations:** Player kneels (`revive_kneel`), dragged corpse floats procedurally.
  5. **No Death Blend Diversity or Hit-Flinch Feedback:** Single `death` clip; stun/vaporize relies on shader/scale tween (`scale -> 0.01`, `JaffaGuardVisual.gd:128`).
  6. **Unanimated Weapons:** M9 slide does not cycle; M249 bipod remains fused open; Zat'nik'tel does not unfold/open on draw; Staff nose petals do not flare open on fire (`ai-asset-workflow.md:15,17,18`).

---

## 3. Audio Coverage Audit (`15` Files Total)

Exhaustive inventory of `client/audio/` (`952 KB` total across 15 `.wav` assets) and every `AudioStreamPlayer*` reference in `client/scripts/`:

| Audio Category | Current Files Present (`client/audio/`) | Confirmed Gaps & Bugs | Priority |
|---|---|---|---|
| **Ballistic / Energy Firearms** | `sfx_m249.wav` (17 KB), `sfx_p90.wav` (10 KB), `sfx_staff_fire.wav` (30 KB), `sfx_zat.wav` (39 KB) | **`WeaponM9.gd` and `WeaponMP5.gd` omit `fire_sound_path` -> BOTH reuse `WeaponBase.gd:42`'s loud `res://audio/sfx_p90.wav`!** Suppressor stealth (`MP5-SD`, `noise_radius = 6 m`) sounds identical to a loud P90! Zero reload clicks, mag snaps, empty-trigger dry fire, brass casings, or supersonic crack. | **P1** |
| **Stargate / Rings / Iris / GDO** | `sfx_chevron.wav`, `sfx_kawoosh.wav`, `sfx_iris_open.wav`, `sfx_gdo_beep.wav`, `sfx_error_buzz.wav`, `sfx_rings.wav`, `sfx_ring_transfer.wav`, `sfx_ring_retract.wav`, `sfx_klaxon.wav` | Solid signature Sci-Fi audio feedback for Stargate & Rings! **Missing:** Stargate dial-spin ambient rumble, Iris close impact thud vs open (both reuse `sfx_iris_open.wav`), continuous wormhole event-horizon hum loop, DHD crystal tone variation per glyph. | **P2** |
| **Doors, Explosion & World Foley** | `sfx_door_hydraulic.wav`, `sfx_explosion.wav` | **`ModularDoor.gd` plays NO open/close sound at all!** (`sfx_door_hydraulic.wav` only fires in `GateRoom` & `SGCElevator`). Zero concrete/metal/dirt footsteps across the entire game! Zero bullet/plasma impact foley on metal/stone/flesh/shields! | **P1** |
| **Ambience, Music & Tactical Voice/UI** | **NONE (0 files)** | **Zero ambient loops** (SGC reactor/vent hum, offworld wind/insects, Ha'tak sub-bass thrum). **Zero music** (menu/briefing theme, stealth tension bed, extraction countdown pulse). **Zero UI clicks** cleanly distinguished (`PlayerController3D.gd:2305` reuses `sfx_gdo_beep`/`sfx_chevron`), zero callouts/radio squelches, zero downed/revive heartbeat cues. | **P1** |
