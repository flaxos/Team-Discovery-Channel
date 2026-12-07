# Gate prop polish

Original Blender-generated meshes from this branch. No downloaded fan art was used.

- SGC outbound: the centred glyph band accelerates and slows on the existing encode state. The established frame, chevrons, lights, iris, collision and event horizon do not rotate. The stand-in glyph stops are cosmetic; a peer joining mid-encode resumes at the last replicated locked stop until the next encode. Offworld and inbound dialing keep their existing presentation.
- Offworld DHD: two banks totalling 39 physical visual keys replace the one-row set. A flared basalt plinth, ribbed stone pedestal and layered bronze console replace the casing. The original angled deck transform, reactive amber dome and interaction remain. The old casing and keys are retained as fallbacks. The casing is used by Outdoor Gate Site and Offworld Village.
- Installed transporter pads: one 2,832-triangle segmented band is shared by the five independently animated rings; the native bevelled mesh remains fallback. Server state, activation and transport are unchanged.

## Rebuild with Blender 4.2
```sh
blender -b -Y --factory-startup -P tools/asset_authoring/build_sgc_glyph_band.py
blender -b -Y --factory-startup -P tools/asset_authoring/build_dhd_and_rings.py
blender -b -Y --factory-startup -P tools/asset_authoring/build_offworld_dhd.py
```

All GLBs use the project's raw runtime import convention (`importer="keep"`).

## Test in game
Launch from this checkout with Godot 4.4.1 and choose Operation Outpost Recon, Standard. At the SGC console, dial outbound and check that the outer frame stays still as the band reverses direction and settles on each lock. For the full DHD casing, choose Outdoor Gate Site or Offworld Village, arrive offworld and approach the angled side of the pedestal. Check the keys and dome at player height; dial the return sequence and watch the lamp change as the gate opens. The standalone Goa'uld Infiltration mission also has paired transporter pads: check that the five metal bands animate independently on both pads and their beam still works. Use a disposable profile or an isolated save directory for local QA.

Automated focused tests: `test_sgc_glyph_band`, `test_gate_prop_polish`, `test_imported_stargate_visual`, `test_chunk3_stargate_smoke`, `test_gate_return`. Multiplayer coverage: existing listen/dedicated ring tests; rendered gameplay and exported-build acceptance are separate.
