# AI Authoring Architecture (`main` @ `1b02db9`)

> **Evidence boundary:** Assessed by reading `tools/level_authoring.py`, `tools/level_authoring/build_catalogue.py`, `client/scripts/level/{author_level.gd,LevelAuthoring.gd,LevelPlanner.gd,LevelTopology.gd,LevelCapabilityCatalogue.gd,LevelAssembler.gd,LevelRoomComposer.gd,LevelNavigation.gd,LevelBuildPipeline.gd,OutdoorBoundary.gd}`, and `docs/maps/{ai-level-authoring.md,mission-events.md}`, plus live CLI executions logged in `build/discovery/pass4/`.

---

## 1. Current AI Pipeline Inventory & Observed CLI Behaviour

| Subcommand (`tools/level_authoring.py`) | Backing Engine Class | Live Exercise Result (`build/discovery/pass4/`) | Verdict |
|---|---|---|---|
| `catalogue [--summary \| --detail]` | `LevelCapabilityCatalogue` | Exit 0 (`catalogue_detail.json`). Lists 15 modules, 16 presets, 8 composites, `tactical`, `themes`, `props`. | Strong read-only discovery contract; honest `tactical_basis: "None of it is play-tested"`. |
| `inspect --layout <tres>` | `author_level.gd` | Exit 0 (`alpha_site_inspect.json`). Dumps instances, sockets, presets, effective theme/fallback, sha256. | Crisp machine inspection; missing live mission/patrol/vista validation metadata. |
| `topology --layout <tres> [--requirements]` | `LevelTopology` | Exit 0 (`goauld_topology.json`). Evaluates 11 graph/connectivity predicates (`distinct_routes`, `only_via`, `chokepoint_rooms`, `dead_ends`). | Valuable design gate; **blind to transport rings, cover, sightlines, and locked-event sequences without manual flags**. |
| `plan --request <json>` | `LevelPlanner` | Mixed: rejected invalid loop (`plan_out.json` — `"Unknown room field: preset_id"` then `"incompatible_sockets"`), **timed out / hung >20s (`task-11348`)** on a 6-room loop including `Room16` (`stargate_dhd`); succeeded in saving a 4-room tree (`plan_tree_out.json`: `attempts=3`, **but** wrote `user://discovery_tree_test.tres` with top-level `"ok": true` despite `"requirements": {"ok": false}` when `check` field mismatched!). | **Brittle schema, silent requirement bypass, & combinatorial bottleneck** on asymmetric multi-socket shells (`Room16`, `Room13`). |
| `apply --layout <tres> --request <json>` | `LevelAuthoring` | Transactional `place`/`move`/`snap`/`connect`/`theme`/`preset`/`composite`/`transport` ops with atomic rollback and UID preservation. | Solid geometry-mutation API, **restricted strictly to `res://resources/levels/` or `user://` outputs**. |
| `validate` / `build` / `preview` | `LevelLayoutValidator` / `LevelEnclosureValidator` / `LevelNavigation` / `LevelBuildPipeline` | `validate` passed on `alpha_site_rescue.tres` (`alpha_site_inspect` + 7 validator passes). | Catches physical leaks/unnavigable regions cleanly, yet **blind to occluded `ExteriorVista` placement** (`ALPHA_VISTA_VISIBLE=false`) and spawn LOS alerts. |

---

## 2. Critical AI Authoring Gaps (`AUTH-AI-*`)

| ID | Gap & Evidence | Impact on Autonomous Content Generation | Priority |
|---|---|---|---|
| **AUTH-AI1** | **Incompatible JSON Schema Between `plan` and `apply`.** Observed live in `build/discovery/pass4/`: `LevelPlanner.gd:67,77-83` accepts `rooms: [{id, kind, module_id, deck, size}]` and `links: [{a, b, type}]` (rejecting `"preset_id"` and `"from"/"to"`), whereas `LevelAuthoring.gd` (`apply`) requires `"preset_id"` and `"from"/"to"/"from_socket"/"to_socket"`. | AI agents calling `apply` after `plan` hit schema rejections (`unsupported_field`), wasting turns normalizing field names. | **P1** |
| **AUTH-AI2** | **No Authoritative Mission / Encounter / Event Authoring CLI (`MissionDefinition`).** `level_authoring.py` stops at `LevelLayout` geometry/presets. There is zero CLI to create, edit, or validate `MissionDefinition` (`MissionObjective`, `MissionPatrolGroup`, `MissionAlert`, `MissionTrigger` / `EV-2`, spawn points, lighting/ambient mood). | An AI can build and validate a Goa'uld fortress `.tres` in 3 CLI calls, then must still hand-write raw text sub-resources in `client/resources/missions/*.tres` without structural validation — causing silent defects (`mothership_objective` missing alarms, `goauld_infiltration` leaving `airman_support = true`, Stage 2 having only `2` Jaffa). | **P1** |
| **AUTH-AI3** | **No Automated Gameplay-Safety Validation Gate (Sightlines, Vistas, Cover, Spawns).** `LevelNavigation` & `LevelEnclosureValidator` pass `alpha_site_rescue.tres` (`ok: true`) even though `cmd_observation`'s `ExteriorVista` faces straight into `checkpoint` (`ALPHA_VISTA_VISIBLE=false`) and `offworld_village` spawn starts inside two Jaffa's live sight cones (`08`). | Maps pass CI validation cleanly while shipping broken vistas, dead-on-spawn stealth alerts, or unusable cover props. | **P1** |
| **AUTH-AI4** | **Planner Loop Scalability & Asymmetric Shell Stalls (`LevelPlanner.gd`).** Default DFS `4,000`-attempt budget can stall for tens of seconds (`task-11348`) or exhaust on closed loops containing mixed `3m`/`6m` or asymmetric multi-socket modules (`Room10`, `Room13`, `Room16`). | Limits automated generation of rich two-route loops around large hero chambers (Stargate hangars, Ha'tak bridges). | **P2** |
| **AUTH-AI5** | **Theme Slot Vocabulary Mismatch (`G-1`) & Theme Asset Vacuum.** `goauld.tres` declares `decoration_slots = ["wall_panels", "floor_detail", ...]` ignored by `LevelThemeResolver.gd` (`wall`, `floor`, `ceiling`, `door_frame`, `portal`, `detail`, `prop`), while `asgard`, `tokra`, `replicator` resolve to `neutral` (`catalogue_detail.json`). | Forces generators (`theme_kit.py`) to work around undocumented slot rules and prevents multi-faction mission generation beyond clay-tinted shells. | **P2** |
| **AUTH-AI6** | **Outdoor Boundary & Gate Integration Excluded from `level_authoring.py`.** `OutdoorBoundary` portals, exterior terrain/foliage placement, exterior markers, and `NavigationLink3D` validation live outside `level_authoring.py` (`docs/plans/outdoor-world-boundary.md`). | AI cannot author or validate combined indoor+outdoor gate sites (like `offworld_village`) through the unified authoring toolset. | **P2** |

---

## 3. Target Unified Authoring Architecture (`Sprint 50–51` Blueprint)

Preserve **D-001** (native `.tres` files remain authoritative; zero shadow JSON databases alongside maps), **D-006** (`OutdoorBoundary` remains explicit sibling of sealed `LevelLayout`), and **D-010** (themes never modify collision/navigation). Extend the toolset horizontally:

```text
  [ AI Prompt / Design Brief ]          [ Human Designer in Godot Editor ]
               |                                       |
               v                                       v
  1. level_authoring.py plan/apply      2. Modular Map Editor Dock (+ Theme/Mission)
     (unified vocabulary: preset_id,       (reads/writes same LevelLayout.tres
      from/to across plan & apply)          + MissionDefinition.tres via Undo/Redo)
               \                                       /
                \---> Native .tres Pair <-------------/
                      - client/resources/levels/<id>.tres       (LevelLayout)
                      - client/resources/missions/<id>.tres     (MissionDefinition)
                                    |
                                    v
  3. Unified Validation Gate (`level_authoring.py validate --mission <tres>`):
     - Structural + Enclosure + NavMesh (`LevelLayoutValidator` / `LevelEnclosureValidator`)
     - Exterior Vista clearance check (fail if any `ExteriorVista` ray/cone hits interior slab!)
     - Mission Referential Proof (`MissionTrigger` locks, all objective/patrol rooms exist)
     - Stealth & Combat Sanity (spawn safety: zero enemy LOS inside entry marker; ammo/patrol parity)
```

### Concrete Additions Required (Executable Contracts)
1. **Unify `plan` & `apply` JSON Contracts:** Accept `preset_id` (alias `kind`) and `from`/`to` (alias `a`/`b`) consistently in `LevelPlanner.gd` and pre-check asymmetric socket-family compatibility before backtracking.
2. **Add `MissionAuthoringSpec` CLI (`tools/level_authoring.py mission ...`):** Support `inspect`, `validate`, and declarative transactional compilation/editing of `MissionDefinition.tres` (objectives, `MissionPatrolGroup` counts/roles/routes, alarm consoles, `MissionTrigger` timers/locks, exterior markers, and enemy encounter intensity budgets).
3. **Add `ExteriorVista` & Spawn-Safety Validators:** Upgrade `validate` (or mission validation) to flag any `ExteriorVista` occluded by an adjoining interior room (`sanitize_exterior_vistas` becomes an **author-time error**, not a silent runtime hide!) and verify no `MissionPatrolGroup` starting marker has unobstructed line-of-sight to the player entry point (`<=25 m`).
4. **Add Theme / Mission Inspector Panels in `addons/modular_editor`:** Expose `default_theme`, `theme_zones`, `theme_id` per room, and an embedded `Mission` summary/validate tab right in the Godot bottom panel so human mappers never lose edits on AI-generated rounds.
