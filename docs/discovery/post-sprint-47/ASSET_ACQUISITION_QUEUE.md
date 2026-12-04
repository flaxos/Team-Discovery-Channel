# Verified Asset Acquisition Queue (`main` @ `1b02db9`)

> **Guardrail note:** **Zero external files were downloaded, purchased, or imported during discovery.** Every external link and licence listed below comes strictly from verified repo intake manifests, `credits/ATTRIBUTIONS.md`, `docs/assets/*.md`, and web search verification in this session (`E-P5-02`). Sketchfab account-gated archives must pass the playbook's `Licence Gate` + `Owner Download Card` step (`docs/assets/ai-asset-workflow.md`) before ingestion.

---

## Tier 1 — Immediate Free CC0 Additions (Unblocked Architectural & Material Leverage)

These assets require **no Sketchfab login** and **zero per-asset purchase** (CC0 1.0 Public Domain via [Poly Haven](https://polyhaven.com/license) or [ambientCG](https://docs.ambientcg.com/license/)), directly solving the flat clay/plastic look across Goa'uld, Alpha Site, and Offworld Village environments:

| Priority | Asset Target & Slot | Verified Source / Creator | Licence | Route & Expected Visual Impact |
|---|---|---|---|---|
| **ACQ-01** | **Goa'uld Cut Basalt / Dark Carved Stone (`wall`, `portal`)** | Poly Haven ([Stone Wall](https://polyhaven.com/a/stone_wall) or dark granite/slate PBR sets) / [ambientCG Stone](https://ambientcg.com/list?q=stone) | **CC0 1.0** | Replaces flat `basalt.tres` solid color across all 14 Goa'uld/Ha'tak modular kits (`1K/2K` triplanar albedo/normal/ORM). |
| **ACQ-02** | **Goa'uld Brushed/Hammered Bronze & Gold Metal (`door_frame`, `detail`, `floor_runner`)** | [ambientCG Metal](https://ambientcg.com/list?category=metal) / Poly Haven metal sets | **CC0 1.0** | Gives ribs, door frames, and runners genuine specular metallic relief once chamber `ReflectionProbe` lighting lands. |
| **ACQ-03** | **Offworld Village Stucco, Timber & Cobblestone (`offworld_village`)** | [ambientCG Fabric/Rock/Metal](https://ambientcg.com/list?category=rock) + Poly Haven wood/plaster sets | **CC0 1.0** | Textures village huts, central fountain plaza, market carts, wooden beams, and cliff borders currently rendered as solid colors (`08_offworld_village_plaza.png`). |
| **ACQ-04** | **SGC Corrugated Blast Door & Weathered Wall Concrete (`GateRoom`, `alpha_site`)** | Poly Haven ([Corrugated Iron](https://polyhaven.com/a/corrugated_iron), [Concrete Wall 005](https://polyhaven.com/a/concrete_wall_005)) | **CC0 1.0** | Replaces solid pure-black blast doors (`02`) and flat grey console boxes (`03`) with ribbed industrial steel and concrete wear. |
| **ACQ-05** | **Alpha Site Exterior Terrain / Exposed Rock (`alpha_site`, `outdoor_gate_site`)** | Poly Haven [Rock 01](https://polyhaven.com/a/rock_01) (already in repo for gate dais!) + additional rock/forest ground sets | **CC0 1.0** | Eliminates striped cardboard canyon appearance seen through windows (`sprint31/05_aperture_vista.png`). |
| **ACQ-06** | **Retargeted Combat / Reload / Crouch Animation Expansion (`sgc_airman.glb`)** | Quaternius **Universal Animation Library** & **Library 2** (`Gonzalo Furnier` — [UAL1](https://quaternius.itch.io/universal-animation-library), [UAL2](https://quaternius.itch.io/universal-animation-library-2)) | **CC0 1.0** (Verify bundled archive licence on UAL2 Standard tier as already done for UAL1) | Supplies distinct rifle reload, hurt flinch, panic alarm-run, and weapon-ready turn variations without Mixamo redistribution issues. |

---

## Tier 2 — Account-Gated Community Leads (Owner Download / Verification Required)

Verify exact creator archive rights via [Sketchfab API metadata](https://api.sketchfab.com/v3/models/) and issue `Owner Download Cards` before staging outside `client/`:

| Priority | Asset Need | Researched Candidate & Creator | Observed Licence & Verification Gap | Fallback if Blocked |
|---|---|---|---|---|
| **ACQ-07** | **High-Fidelity Serpent Guard Helmet (Articulated / Textured)** | [Serpent Guard's Helmet](https://sketchfab.com/3d-models/serpent-guards-helmet-5c5d2555b447405ab2fa8434ffcfd74e) — **AJS** (plus new search for textured articulated Serpent/Horus helms) | CC BY 4.0, `downloadable: true`, **only 771 tris** — needs archive check; unlikely to hit hero close-up bar alone. (**Note:** `lexruel` Horus helmet `45e9dcaa597c4c23bcb0e829123df0ef` is **REJECTED**: `CC BY-NC 4.0`). | Procedural loft + baked normal/gold trim workflow (upgrading `JaffaHorusHelmet.gd` + Serpent loft + PBR textures, or Blender/Tripo/Meshy commission + clean retopo). |
| **ACQ-08** | **Distinct High-Detail Tactical Soldier / Jaffa Armored Body Rig** | Inspect [American Soldier Rigged — RedVeil](https://sketchfab.com/3d-models/american-soldier-rigged-5b1967e7f83547be8a1c3ae656ab1ad4) (`9,710` tris, CC BY 4.0) or [Soldier Fully Rigged — Anon](https://sketchfab.com/3d-models/soldier-fully-rigged-character-d5ee1b51099741d2b5e4010f4f781263) (`25,940` tris, CC BY 4.0) | Free Sketchfab listings; require owner download + bone/UV check (`sgc_airman.glb` is currently `10.05 MB` with blotchy role tinting across `Mil_Suit_R5`). | Repair `sgc_airman.glb` material masks cleanly (split uniform/plate/skin textures without blanket multiplier tinting) + author proper Jaffa chainmail/scaleplate armor meshes instead of `BoxMesh` epaulets. |
| **ACQ-09** | **Detailed Stargate DHD Pedestal (Dial-Home Device)** | Existing shortlist [Stargate DHD — merlincodes](https://sketchfab.com/3d-models/stargate-dhd-b1abb7d1b4504a47a3163f3ac768fe85) (`1,649` tris, 0 textures, CC BY 4.0) is low-poly only; `mc477` DHD (`f300336799f746e990b773d82e51032e`) lacks verified CC BY/free-download grant. | Requires clean new CC0/CC BY search or bespoke generation work order (`docs/assets/intake/sprint27-dhd/work-order.json`). | Upgrade native `OffworldDHD.tscn` with baked glyph ring decal + crisp emissive crystal dome & glyph button shaders (`AS-Gen-02`). |
| **ACQ-10** | **Sci-Fi Cargo / Technical Props (`offworld` & `sgc`)** | [Sci Fi Crate Free — kozlovchik](https://sketchfab.com/3d-models/sci-fi-crate-free-7da640ff85e24dcb9db0fe7f8db67fb1) (`10,144` tris, CC BY 4.0) + Quaternius [Modular Sci-Fi MegaKit](https://quaternius.com) | Check kozlovchik archive via Sketchfab API/owner download; verify Quaternius MegaKit CC0 licence text inside pack. | Procedural trim-sheet crate/rack authoring (`work-order` schema) + Poly Haven CC0 industrial props. |

---

## Explicitly Rejected / Blocked Sources (Do Not Re-Suggest)

- **Raw Mixamo Assets (`mixamo.com`):** Prohibited for raw public-repo commits per Adobe distribution restrictions (`community-characters-animation-shortlist.md:38`).
- **Horus Helmet (`lexruel`, `45e9dcaa597c4c23bcb0e829123df0ef`):** Explicitly `CC BY-NC 4.0` (Non-Commercial — fails Playbook Licence Gate).
- **COD:MW2019 MP5 (`8d32423f6a0f4d1d99ecb0744f40e22f`):** Game rip excluded by Licence Gate.
- **Portfolio-Only Nondownloadable Displays (`Balazs Szeleczki Royal Jaffa`, `BiggsProductions Zat`):** `isDownloadable = false`, zero licence grant.
