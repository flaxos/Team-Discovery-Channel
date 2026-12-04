# Material and Texture Pipeline (`main` @ `1b02db9`)

> **Evidence boundary:** Verified directly against `client/scripts/assets/{pack_model_glb.gd,RuntimeGLB.gd}`, `client/scripts/weapons/WeaponBase.gd`, `client/scripts/map/{SGCMap.gd,SGCDecals.gd}`, `client/scripts/level/LevelThemeResolver.gd`, `tools/{theme_kit.py,gltf_to_glb.py,asset_intake.py,asset_work_order.py,downscale_glb_textures.py}`, `docs/assets/{texture-import-contract.md,community-asset-playbook.md}`, and measured outputs in `build/discovery/asset_measurements.json` + GPU captures (`452–592 MiB` VRAM).

---

## 1. Current Asset Conditioning & Runtime Loading Flows

Three incompatible pipelines currently supply textures and materials across the project:

| Pipeline | Consumers | Image Encoding & Channels | Runtime Behavior & Limitations |
|---|---|---|---|
| **A. `pack_model_glb.gd` -> `.glb` (`importer="keep"`) + `RuntimeGLB` / `WeaponBase`** | All 6 weapons, `stargate_sg1.glb`, `plastic_crate_02_1k.glb`, `worn_metal_rack.glb`, `industrial_microscope.glb`, `sprint18_television.glb`, `field_kit_*` | Decodes & converts images via `Image.FORMAT_RGB8` (`pack_model_glb.gd:49-50`); packs `R=AO, G=Roughness, B=Metallic` (`pack_orm`, `L63-84`), optional DirectX normal `-Y` flip (`L94-98`), PNG or JPEG output. | **Alpha stripped unconditionally (`RGB8`)**. Bypassed Godot `.import` compression (`importer="keep"`), so textures load **uncompressed** at full raw RGBA/RGB mip-chain cost in VRAM (`592 MiB` peak in `07_mothership_objective_world`!). `RuntimeGLB.add_mipmaps()` regenerates mipmaps on CPU at load time; `WeaponBase` caches scenes in `root.meta`. |
| **B. Direct `client/assets/materials/*` -> Native `StandardMaterial3D` `.tres`** | `SGCMap` (`embarkation_wall/floor/steel`, `briefing_wood`, `service_*`), `Offworld` gate pad (`gate_stone`) | **15** texture files (`1024×1024`): JPEG diffuse (`albedo`) + lossless PNG `normal` & packed `orm`/`arm`. Wired into **9** `.tres` resources (`uv1_triplanar = true`, `texture_filter = 5`). | Cleanest PBR quality (`02`, `03`). Uses Godot native resource import cache instead of `GLTFDocument`. **Cannot be baked onto modular themed scenes without UV/triplanar setup**. |
| **C. Procedural Color / Bitmap Swatches (`theme_kit.py`, `SGCDecals.gd`, `SGCMap`)** | `goauld` (`8` `.tres`), `tauri_sgc` (`7` `.tres` + glass), `asgard`/`tokra`/`replicator`/`neutral` themes, `SGCDecals` | Solid `albedo_color` + `metallic = 0` + constant `roughness` (no texture maps at all on `goauld` theme!); `SGCDecals` paints **5×7 monochrome bitmap pixel glyphs** (`SGCDecals.gd:7-39`) onto procedural `ImageTexture`s (`256×64`, `256×256`). | Zero PBR texture detail (`06`, `07`, `08`). `goauld.tres` declares unused `decoration_slots` (`wall_panels`, etc.) instead of resolver keys (`wall`, `floor`, `ceiling`, `door_frame`, `portal`, `detail`, `prop`) (`G-1`). |

---

## 2. Measured Embedded Texture & Memory Footprint

Measured live via `build/discovery/measure_assets.py` & Vulkan Forward+ `Performance` monitors (`1280×720`, NVIDIA GeForce RTX 3060):

- **Shipped `.glb` Inventory:** `18` GLBs (`45.8 MiB` disk), containing **`71` embedded PNG/JPEG textures** + `15` standalone `1024×1024` material maps under `client/assets/materials/` (`18.1 MiB` disk; **zero** maps >1K remain after Milestone 2 MP5SD downscale).
- **Character Texture Bloat:** `sgc_airman.glb` alone weighs **`10.05 MB`** with **`19` embedded PNG images** across `7` materials and `15` segmented clothing meshes (`31,771` tris), causing a **413–508 ms cold hitch** on first spawn (`capture_audit*.log`: `"SGC Airman visual prepared in 413.0–507.9 ms"`).
- **Scene VRAM / Draw-Call Snapshot (1280×720, RTX 3060):**
  - `travel_infiltration` (SGC start): **`452.65 MiB VRAM`**, `199.11 MiB static`, `34 draw_calls`, `2,554 primitives`.
  - `alpha_site_rescue`: **`472.12 MiB VRAM`**, `158.14 MiB static`, `141 draw_calls`, `34,881 primitives`.
  - `goauld_infiltration`: **`496.23 MiB VRAM`**, `188.29 MiB static`, `45 draw_calls`, `35,853 primitives`.
  - `offworld_village`: **`548.08 MiB VRAM`**, `181.31 MiB static`, `322 draw_calls`, `263,907 primitives`.
  - `mothership_objective`: **`592.55 MiB VRAM`**, `217.78 MiB static`, `408 draw_calls`, `208,487 primitives`.

---

## 3. Pipeline Defects & Constraints (`MAT-*`)

| ID | Defect / Architectural Constraint | Observed Location | Impact / Required Fix |
|---|---|---|---|
| **MAT-01** | **Unconditional Alpha Stripping in Packer (`FORMAT_RGB8`)** | `client/scripts/assets/pack_model_glb.gd:49-50` | Prevents packing foliage cards, chain-link grilles, hair cards, decals, or glass cutouts through the standard recipe pipeline. Requires `preserve_alpha` option (`FORMAT_RGBA8`) + alpha-tested `TRANSPARENCY_ALPHA_SCISSOR` support before exterior foliage or decal props can be packaged. |
| **MAT-02** | **Blanket `D-015` Metallic Destruction (`metallic = 0.0`)** | `WeaponBase.gd:180,191`; `tools/theme_kit.py:51-57` | Destroys source metallic PBR response on steel guns, brass/gold Goa'uld trim, and sci-fi armor because levels lack sky/reflection probes. Fix requires adding room `ReflectionProbe` nodes & ambient cubemap fallback before lifting `metallic = 0.0`. |
| **MAT-03** | **Runtime `importer="keep"` Bypasses GPU VRAM Compression (BPTC/VRAM-C)** | All 18 `.glb.import` files; `RuntimeGLB.gd:31-45` | Embedded GLB images decode to uncompressed RGBA8 in VRAM (~`21 MiB` per 2K map, `5.3 MiB` per 1K map) + force synchronous CPU `generate_mipmaps()` hitches on spawn. Needs pre-compressed VRAM-ready textures or `.res` material conversion for high-frequency characters/architecture. |
| **MAT-04** | **`Blender` Missing from Environment** | Verified via `which blender` (`NOT INSTALLED`) | Automatable mesh baking, UV unwrapping, decimation (`browning_m2.glb` = `49.6k` tris, `p90.glb` = `38.1k` tris), and retargeting currently rely purely on raw Python glTF builders (`author_staff_visual.py`) or Node `gltf-transform`. |
| **MAT-05** | **Theme Slot Schema Mismatch (`G-1`) & Non-Textured Theme Kit** | `LevelThemeResolver.gd:6` vs `goauld.tres:2014` (`theme_kit.py`) | Theme `.tres` files declare ignored `decoration_slots` while `theme_kit.py` exports untextured solid colors instead of shared `StandardMaterial3D` PBR material sets with `uv1_triplanar` + trim sheets. |
| **MAT-06** | **Low-Res Procedural Pixel Stencils & Textureless Consoles** | `SGCDecals.gd:7-39`; `03_sgc_consoles_proximity.png` | `5×7` pixel-matrix wall labels read blocky up close; SGC consoles (`SGCDialingConsole`, `DialingConsole3`) have zero authored screen/button UV textures. |
| **MAT-07** | **In-Asset Shader / UV Glitch on `sgc_airman` Role Tinting** | `SGCSquadVisual.gd:25-49`; `06`, `08_offworld_village_plaza.png` | Multiplying `Mil_Suit_R5` base texture directly by strong RGB role colors (e.g. heavy `[0.74, 0.87, 0.58]`) turns bare skin patches and fabric pouches unnatural green or blotchy tan (`06`, `08`). Needs masked tint channels or clean per-role albedo overrides. |
