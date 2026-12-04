# Art Direction & Environment Audit (`main` @ `1b02db9`)

> **Evidence boundary:** Grounded in direct visual inspection of **14 rendered GPU frames** (`build/discovery/captures/01..09.png`, `build/sprint31/captures/05_aperture_vista.png`, `build/sprint33/captures/01_engineering_reactor_core.png`, `04_bridge_command_helm.png`, `build/sprint34/captures/01_mothership_hero_silhouette_full.png`, `03_bridge_viewport_fleet_vista.png`, `build/sprint26/captures/contact.jpg`), source inspection of `SGCMap.gd`, `SGCDecals.gd`, `theme_kit.py`, `goauld-visual-brief.md`, `LevelThemeResolver.gd`, and `MissionSurvivor.gd`. **Owner subjective art acceptance (`D-011`) remains Pending** across weapons, characters, SGC rooms, and offworld/Ha'tak kits.

---

## 1. Visual Coherence Gap Summary

There is a **three-tier visual quality divide** inside the same game client:

1. **Tier 1 — High-Detail Realistic Firearms & Poly Haven SGC Anchors (`Accepted technically, Art Pending`):** Community firearms (`beretta_m9.glb`, `p90.glb`, `m249.glb`, `mp5sd.glb`, `browning_m2.glb`), `sgc_airman.glb` base silhouette, `stargate_sg1.glb`, and SGC embarkation concrete/steel materials (`embarkation_wall/floor/steel.tres`, `briefing_wood.tres`, `plastic_crate_02_1k.glb`, `industrial_microscope.glb`, `sprint18_television.glb`) look tactile and grounded.
2. **Tier 2 — Flat Solid-Color Clay Modular Interiors & Props (`06`, `07`, `08`, `01_engineering_reactor_core`, `04_bridge_command_helm`):** Every modular offworld building and Ha'tak ship deck uses untextured `StandardMaterial3D` swatches (`metallic = 0`, `albedo_color` flat RGB). Wall ribs, ceilings, and floors have silhouette cutouts (`theme_kit.py`) but **zero stone grain, metallic glint, hieroglyphs, glow fixtures, or atmospheric contrast** — compounded by missing `V3` warm lighting (`ModularMission.gd` leaves white ambient `0.8` + directional sun active; `goauld-visual-brief.md:126-135, G-3`).
3. **Tier 3 — Untextured Primitives & Broken Silhouettes (`03`, `05`, `08`, `09`, `01_mothership_hero`):**
   - **Lt. Vance (`MissionSurvivor`):** giant blue `CapsuleMesh` with yellow dome (`05_alpha_obs_room_and_vista.png`).
   - **Ha'tak Exterior (`01_mothership_hero_silhouette_full.png`):** blocky pyramid atop 3 blunt rectangular booms next to a solid purple rectangle backdrop.
   - **Jaffa Armor (`09_alpha_corridor_floor_check.png`):** bulbous brown Serpent/Horus headpieces paired with bright **yellow rectangular `BoxMesh` epaulets** floating off `sgc_airman` jumpsuits.
   - **SGC Control Consoles (`03_sgc_consoles_proximity.png`):** untextured green-lit boxes next to an unshaded white CSG block; observation window glass lacks believable interior glare/refraction vs solid black blast door slabs (`02`).
   - **Offworld Village (`08_offworld_village_plaza.png`):** clean spatial layout completely dominated by untextured flat plastic primitives (sky, grass, plaza cobbles, fountain circle, stalls, braziers, cart).

---

## 2. World-by-World Visual Audit

| Environment / Scene | Lighting & Atmosphere | Geometry & Architecture | Props & Landmarks | Primary Visual Defects |
|---|---|---|---|---|
| **SGC Sublevels 28/27/26** (`GateRoom.tscn`, `sgc.tres`, `02`, `03`, `sprint26/contact.jpg`) | Dark subterranean moody lighting; Control Room window has heavy horizontal glare; Level 26/27 civilian bays rely on harsh point lights & red strobe alarms (`D-015` workaround keeps weapons readable). | `24 m` embarkation chamber feels appropriately tall, with spiral stair, gantry beams, and 3-floor lift shaft. `embarkation_wall/floor/steel` PBR textures read cleanly (`02`, `03`). | Stargate ring, hazard/kawoosh/sector floor & wall stencils (`SGCDecals.gd`), Ammo Crates (`plastic_crate_02`), CRT TVs (`sprint18_television`), Microscope. **Consoles remain boxy slabs** (`SGCDialingConsole`, `DialingConsole3`). | Solid black blast doors (`02`), glowing unframed white CSG shutter switch (`03`), untextured control/Iris desks, blocky stair/office furniture, bright red placeholder cube in General's office (`contact.jpg`). |
| **Alpha Site Outpost** (`alpha_site_rescue.tres`, `04`, `05`, `09`, `sprint31/05_aperture_vista`) | Uses `tauri_sgc` material fallbacks (same concrete walls + brown concrete floor + diamond-plate window frame). Overly dark corners. | Standard `8×8` / `16×16` modular boxes (`Room03/04/11`). Corridor floor tint shows brown rust-circle puddle seam across doorway (`09`, User Attachment #8). | Alpha Site field comms/crates (`AlphaSiteField*`), stranded survivor **capsule** (`Lt. Vance`). | **Critical:** `cmd_observation` faces East into `checkpoint`, causing PR `#140` (`sanitize_exterior_vistas`) to hide `ExteriorVista` -> window looks into empty grey void (`05`). Pre-hide trees were unshaded green cones (`sprint31/05`). |
| **Goa'uld Compound** (`goauld_infiltration_01.tres`, `06`) | Flat white directional + ambient `0.8` wipes out mood and shadows (`goauld-visual-brief.md:126`, `G-3`). | `theme_kit.py` adds 10 cm recessed wall frames, ceiling ribs, lintel proud bands (`G-9` 5 mm hack), and teal/brown `ModularDoor` leaves (`G-2`). | `OffworldDHD`, `OffworldGenerator*`, `OffworldRecordsTerminal`. | Looks like **flat untextured brown/tan clay** (`06`); wall-to-floor contrast lacks normal relief or specular patina; gold frieze strips read as matte yellow paint (`metallic = 0`). |
| **Goa'uld Ha'tak Mothership** (`07`, `sprint33/01,04`, `sprint34/01,03`) | Same flat bright ambient; zero starship interior bloom, floor bounce, or bridge instrumentation glow (`04_bridge_command_helm`). | Reuses identical modular compound kit (`goauld.tres`). `Room16` hangar & `Room15` transport ring room share exact brown walls cleanly separated only by height. | `MothershipReactorCore` (amber tube), helm table (yellow ball), transport rings. | Bridge viewport stares at **solid purple nebula quad** (`03_bridge_viewport_fleet_vista.png`); exterior pyramid ship lacks surface greebles, hull plating, or engine VFX (`sprint34/01`). |
| **Offworld Village** (`offworld_village`, `08`) | Bright flat daylight directional sun (`322 draw_calls`, `263,907 primitives`, `548 MiB VRAM`). | Symmetrical compound perimeter wall + pitched roofs + central plaza ring around village fountain circle. | Market stalls, wooden cart, braziers, lanterns, exterior Stargate/DHD (`gate_stone.tres` PBR). | Zero PBR plaster, wood grain, foliage clusters, fabric awnings, cobblestone, or grass textures (`08`); only the DHD stone pad uses textured PBR! |
| **Asgard / Tok'ra / Replicator** (`catalogue_detail.json`) | Falls back 100% to `neutral` / `neutral_lighting.tres`. | Zero distinct geometry (`coverage: palette -> neutral fallback`). | None. | **Unbuilt themes** — semantic definitions only. |

---

## 3. Lighting & Rendering Diagnosis (`WHY` PBR Looks Flat)

1. **No Sky / No `ReflectionProbe`s (`G-3` / `D-015`):** `ModularMission.gd:858-861` spawns a plain `WorldEnvironment` + white ambient (`0.8`) and `DirectionalLight3D`. Because interiors lack sky reflections or baked `ReflectionProbe` / `VoxelGI` / `LightmapGI`, any PBR asset with `metallic > 0` turns black! The codebase therefore strips `metallic = 0.0` at runtime in `WeaponBase.gd:180,191` (`D-015`) AND hardcodes `metallic = 0` in `tools/theme_kit.py:51-57`. **Result:** Gold trims, steel guns, aluminum airlocks, and Goa'uld bronze lose every realistic specular highlight and blend into flat plastic/clay.
2. **Modular Header Overlap (`Gap G-9`):** Ten modules (`Room05..Room13`, `Room15`, `Room16`) center north/south headers `0.1 m` outside their cell boundary, colliding with neighbor lintels unless offset proud by `5 mm` (`theme_kit.py:88`).
3. **Floor / Wall Tiling Seams:** `embarkation_floor.tres` uses `2 m` triplanar repeats over `embarkation_wall.tres` (`4 m` repeats), whereas corridor/chamber joins expose sharp brown concrete stain transitions (`09_alpha_corridor_floor_check.png`, Attachment #8).

---

## 4. Highest-Leverage Visual Fixes (Design & Art Impact)

1. **Replace Flat Lighting with Interior Probes + `V3` Mood Profiles:** Add a lightweight baked/runtime `ReflectionProbe` per major chamber or mission root so `metallic` channels on M9/P90/M249/Goa'uld gold/steel can be restored selectively (retiring blanket `D-015` flattening), and wire `LevelVisualTheme.lighting` (`goauld-visual-brief.md:126` amber sconce lighting) into `ModularMission.gd`!
2. **PBR Texture Upgrade for `goauld` & `offworld_village` Trim/Walls/Floors:** Replace pure RGB swatches in `client/resources/level_themes/goauld/*.tres` and village props with shared 1K/2K CC0 PBR stone, hammered bronze/gold trim, plasma-panel emission masks, cobblestone, and timber textures (`ambientCG` / `Poly Haven`).
3. **Retire Capsule NPC (`Lt. Vance`) & Box Epaulet Jaffa Tell:** Swap `MissionSurvivor` onto `SGCHumanRig` + civilian/BDU outfit (Sprint 26 civilian pattern), and replace floating yellow Jaffa shoulder rectangles with diegetic chestplate emblem/hood trim textures or low-poly Serpent/Horus crests.
4. **Fix `Alpha Site` Observation Orientation & Foliage Cards:** Rotate `cmd_observation` in `alpha_site_rescue.tres` so its window actually looks outside (`ExteriorVista` enabled!) and upgrade pine cones + cliff walls to alpha-masked branch cards and rock silhouettes.
