# Human Authoring Tools Audit (`main` @ `1b02db9`)

> **Evidence boundary:** Assessed directly from `client/addons/modular_editor/` (`plugin.gd`, `canvas.gd`, `toolbar.gd`, `room_controls.gd`, `model.gd`, `preview.gd`), `docs/maps/modular-editor.md`, `docs/maps/modular-catalogue.md`, `docs/maps/modular-room-presets.md`, `docs/maps/sgc.md`, and `client/scripts/map/SGCMap.gd`. Note: Interactive Godot GUI click-through was not driven live on desktop; usability verdicts come from full source inspection of editor widgets/handlers + prior UAT checklists (`modular-editor.md:43-56,97-100`).

---

## 1. What Exists Today (`Modular Map Editor` Plugin)

`client/addons/modular_editor/` provides a real, functional **structural layout editor** backed directly by native `LevelLayout` `.tres` resources (`D-001` / `LevelLayoutValidator`) with full `EditorUndoRedoManager` integration:

| Capability Area | Implemented Tooling | Source Verification |
|---|---|---|
| **2D Canvas & Navigation** | `8 m` grid snap, WASD/Arrows/RMB/MMB pan, wheel zoom centred on cursor, footprint & socket overlays, error highlights (`red` outline). | `canvas.gd:142-394` |
| **15-Module Structural Palette** | Auto-discovers `LevelModuleDefinition` resources via `LevelCatalogue.all_modules()`, sorted by area/height/ID (`Room01`–`Room16`). | `modular-catalogue.md`, `modular-editor.md:13` |
| **Placement, Snapping & Doors** | Click-to-place, drag-to-move, `R` rotate (90°), auto-connect touching compatible sockets (`open`/`door`), transactional rejection on broken sockets or overlaps. | `canvas.gd:229-384`, `model.gd` |
| **Vertical & Socket Deck Binding** | Deck creation/elevation management, active deck filtering on canvas, per-socket deck assignment (`bind_socket`). | `toolbar.gd`, `LevelModuleInstance.gd:32-49` |
| **Room Presets & Overrides** | Assign one of 16 `LevelRoomPreset` roles (`room_controls.gd`), override local attachment `X/Y/Z/yaw` or toggle optional props, retain inactive overrides cleanly on preset switch. | `room_controls.gd`, `modular-room-presets.md` |
| **Security Doors & Transport** | Switch links (`open`, `door`, `security_door`), set `security_id` & `initially_locked`, assign `LevelTransportEndpoint` IDs for Transport Rings. | `room_controls.gd`, `LevelAuthoring.gd` |
| **Headless Validation & 3D Preview** | Asynchronous per-room or full-map `Validate`, `Rebuild` (`EditorPreview.tscn`), and `Preview 3D` (launches playable cutaway walk-through via `preview.tscn`). | `plugin.gd`, `preview.gd` |

---

## 2. Critical Human Authoring Gaps (`AUTH-H-*`)

| ID | Gap & Evidence | Impact on Human Level Designers | Priority |
|---|---|---|---|
| **AUTH-H1** | **Zero Mission, Objective, Patrol, or Trigger Authoring UI.** `Modular Map Editor` edits `LevelLayout` only. `MissionDefinition`, `MissionObjective`, `MissionPatrolGroup` (`guards`, `roles`, `patrol_rooms`), `MissionAlert` consoles, and `MissionTrigger` (`EV-2`) live in separate raw `.tres` files with zero dock/graph UI (`alpha_site_rescue.tres` vs `client/resources/missions/*.tres`). | A human designer cannot build a playable mission without hand-writing text `.tres` sub-resources or copying existing missions (`MissionDefinition` has no visual timeline, patrol path overlay, or lock-dependency graph). | **P1** |
| **AUTH-H2** | **No Theme, Theme Zone, or Lighting Preview Controls in Plugin.** `LevelModuleInstance` supports `theme_id`, `theme_zone`, and `LevelLayout.default_theme`, yet `toolbar.gd` and `room_controls.gd` expose **zero theme or zone dropdowns**. | Designers must edit raw `.tres` Inspector properties to apply `goauld` / `tauri_sgc` themes or paint thematic zones (`asgard`, `tokra`). | **P1** |
| **AUTH-H3** | **No Outdoor / Exterior Boundary Integration (`D-006`).** Terrain, cliffs, foliage, Stargate pads, exterior markers, and `NavigationLink3D` bridges (`OutdoorBoundary.gd`) live outside `Modular Map Editor`. | Unconnected doorways meant to open outdoors (`offworld_village`, `outdoor_gate_site`) look identical to missing interior connections and fail enclosure checks unless wired manually in 3D scene trees. | **P1** |
| **AUTH-H4** | **2D Top-Down Abstraction Only — No Live 3D Gizmos, Cover, or Sightline Overlays.** Canvas renders 2D boxes; visual props from presets/themes, sightlines, `ExteriorVista` placement cones (`cmd_observation` facing into `checkpoint` on `alpha_site_rescue`!), and Jaffa spawn FOV (`offworld_village` spawn alert) are invisible until launching a full `Preview 3D` build. | Explains **directly** why `alpha_site_rescue`'s `cmd_observation` ended up rotated into a wall (`05`) and why `offworld_village` sentries spot the player at frame 0 (`08`). | **P1** |
| **AUTH-H5** | **No Graph Topology / Planner Panel in Editor.** `ai-level-authoring-2.md:99` confirms `LevelPlanner` and `LevelTopology` (`distinct_routes`, `only_via`, dead ends, chokepoints) exist only in CLI, not in `Modular Map Editor`. | Human authors cannot test whether a stealth map truly preserves two non-overlapping infiltration routes inside Godot without running CLI JSON queries. | **P2** |
| **AUTH-H6** | **SGC Base Uses Separate Bespoke Workflow (`SGCMap`).** `client/resources/maps/sgc.tres` uses `SGCMapDefinition` / `SGCRegion` / `SGCConnection` and `bake_sgc_map.gd` (`docs/maps/sgc.md`) rather than `LevelLayout` / `Modular Map Editor`. | Any updates to SGC (e.g., Control Room layout changes for `TECH-03`, new briefing props, decals) require editing `SGCMapDefinition` code/resources and re-running bespoke SGC bake scripts. | **P2** |
| **AUTH-H7** | **Multi-Deck Canvas Clutter & Vertical Visibility Limits.** Only `active_deck` shows editable rooms (`canvas.gd:200-203, 282`); stacked multi-deck rooms or ramp overhangs do not ghost adjacent floors clearly, and rotating connected rooms forces manual disconnect/reconnect cycles (`canvas.gd:238-242`). | Slows vertical iteration on multi-deck Goa'uld ships (`Room14Ramp4m`, `Room15TransportChamber`). | **P2** |

---

## 3. Round-Trip Safety Verdict (Human <-> AI)

- **Strengths:** Because `LevelLayout` `.tres` is the single source of truth (`D-001`), saved changes in Godot Inspector or `Modular Map Editor` remain valid inputs for `tools/level_authoring.py`, and AI-authored maps open directly in `Modular Map Editor` (`ai-level-authoring.md:183`). Explicit `door`/`open`/`security_door` links and inactive `LevelRoomOverride` records survive edits cleanly (`RoomPresets`, `LevelAuthoring.gd`).
- **Danger Zone:** Re-running author-time code generators (`tools/theme_kit.py`, `tools/level_authoring/build_catalogue.py`, `tools/level_authoring/build_room_presets.py`) **overwrites** generated scenes/resources (`modular-catalogue.md:5`, `modular-room-presets.md:91`), and editing a scene directly without calling `Capture` fails `LevelEnclosureValidator` (`test_modular_level.gd:159`). Any future authoring upgrade must keep human edits inside `.tres` / non-regenerated overrides cleanly separated from batch kit generators.
