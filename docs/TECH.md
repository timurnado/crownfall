# Technical decisions and architecture

## Engine: Godot 4.7 (stable), GDScript, Mobile renderer

| Criterion | Godot 4.7 | Unity 6 | Unreal 5 | Web 3D (three.js/Babylon + Capacitor) |
|---|---|---|---|---|
| Mobile 3D performance | Native Vulkan/Metal, GLES3 fallback | Best in class | Heavy for mid-range | WebView overhead, weakest |
| Claude Code / AI workflow | Text scenes + scripts, headless CLI, runs in CI containers | Binary-ish YAML, licence server, editor needed | Poor | Excellent |
| Licence / cost | MIT, no fees, no seat licence | Per-seat + runtime terms | Royalty | Free |
| iOS / Android / Huawei | Official iOS + Android export; Huawei = Android APK/AAB without GMS | Official + Huawei plugin | Official | Via Capacitor |
| Verification in this toolchain | Runs headless and under software Vulkan here | Not runnable here | No | Runs |

Decision: **Godot 4.7**. It is the only option that is native on device, free of licence risk, and fully drivable from the command line, which is what makes "build, test, verify every milestone" real. Unity's advantage (asset store, official HMS plugin) does not outweigh that for a game whose rules are simple and whose content is data.

Language: **GDScript** only. No C#, no GDExtension until a profile demands it.

Renderer: **Mobile** (Vulkan on Android, Metal on iOS). Fallback to Compatibility (GLES3) stays possible because no shader uses screen/depth reads.

## Architecture

```
data/*.json ──► DataLoader (load + validate) ──► SimWorld  (rules, deterministic, 30 Hz)
                                                    │  commands ▲        │ state + events
                                                    │           │        ▼
                         BattleInput ─► Battle (controller) ─► BattleView (nodes, FX)
                           tap/pan/zoom      │      ▲               
                                             ▼      │ intents
                              StrategyCamera       Hud
```

- **SimWorld** owns every rule: movement, targeting, damage types, statuses, economy, waves, abilities, win/lose. It never touches the scene tree. The view reads state and drains an event list. Consequences: rules are unit-tested headless, a bot can play whole levels in milliseconds (solvability proof, balance report), game speed is just "step more often", and replacing art never touches rules.
- **Data-driven**: towers, enemies, abilities, economy, levels (routes, build slots, waves, world seed) are JSON. `DataLoader.validate` rejects bad data (unknown ids, slots on roads/river, air units on ground routes) and runs in the test suite and at startup.
- **Paths**: predefined routes (polylines, corner-rounded once and shared by sim, terrain and tests). Towers go on fixed build slots, so a route can never be blocked. `SimRoute` is the only thing enemies ask for a position; a navmesh/flow-field route provider can replace it later for maze-style maps without changing enemies or towers.
- **Camera** (`StrategyCamera`): standalone rig driven by `pan_pixels` / `zoom_by`. Pitch, yaw, FOV, zoom limits, bounds, smoothing and an orthographic switch are exported and can be set per level (`world.camera`). Decision: **perspective, 30° FOV, 54° pitch**. Narrow FOV keeps distortion low like an orthographic view while preserving depth, fog and parallax; true ortho flattened the terrain in tests.
- **Input** (`BattleInput`): converts touch/mouse into `tap`, `pan`, `zoom`. Picking is done in screen space so slots and enemies stay easy to hit at any zoom.
- **Terrain** (`TerrainField`): one analytic height/mask function per level (seeded noise, levelled roads and plots, carved river, castle plateau). Mesh, props, unit heights and touch ray-casts all sample it, so they cannot disagree.
- **Save** (`SaveGame`): versioned JSON, atomic write (tmp + rename), `.bak` recovery, migration hook.
- **Localisation**: `data/locale/en.json` (source) and `tr.json`; a test fails if a key is missing.

## Conventions

- `snake_case` files, `PascalCase` `class_name`, one class per file. Ids in data are `snake_case` and double as asset names (`assets/audio/sfx/<event>.ogg`, later `assets/models/towers/<id>_l<level>.glb`).
- Sim code uses `Vector2(x, z)`; the view lifts to 3D with `TerrainField.walk_height`.
- No gameplay values in scripts. If a number affects balance it lives in `data/`.
- Errors: `push_error` for data/save problems (never crash on bad save), validation errors are test failures.

## Performance budget (mid-range phone, 2021-class, 60 fps target, 30 fps floor)

| Item | Budget | Vertical slice today |
|---|---|---|
| Triangles in view | ≤ 700k | 430k–630k (terrain 62k, foliage dominates) |
| Draw calls | ≤ 150 | 35–40 static + 1 per unit/tower |
| Active enemies | 150 | sim cost is linear, ~2.7k range checks per tick at 18 towers |
| Textures | ≤ 120 MB VRAM | 20 × 1k maps + 3 leaf atlases, ASTC on device |
| Particles/FX | ≤ 48 concurrent | hard cap in `BattleView` |
| Shadows | 1 directional, 2 splits, 2048 | as budgeted |

Already in place: MultiMesh for all vegetation and rocks (chunked into 90 m cells so off-screen trees are culled), one baked mesh per unit/tower/structure, pooled projectiles, FX cap, no screen-space effects, no per-frame allocations in the sim hot loop beyond event dictionaries.
Quality presets (`WorldBuilder.QUALITY`, chosen in settings; default medium on phones, high on desktop): low = 55 % trees, 1024 shadow atlas, 120 m shadows, no glow, no MSAA; medium = 80 % trees, 2048, 160 m, glow; high = all trees, 2048, 190 m, glow, 2× MSAA. Glow is additive with an HDR threshold of 1.35 so only emissive parts (crystals, orb, venom, meteor) bloom.
To do with a real device profile (not blindly): foliage LOD/impostors at far zoom, alpha-tested leaf overdraw, shadow distance, optional 30 fps cap and quality tiers.

## Phones

- UI scale: on mobile `Game._apply_display` sets `content_scale_factor = clamp(4.4 / short-side-inches, 1.0, 1.7)`, so an iPhone gets ~1.7 (52-unit buttons ≈ 48 pt, 18-unit text ≈ 16 pt) and tablets stay at 1.0. Mobile is capped at 60 fps.
- Safe areas: `UiKit.safe_insets()` reads the notch / Dynamic Island / home-indicator insets; every screen uses `UiKit.safe_margins`.
- Short screens use a compact menu layout (`UiKit.compact()`), long pages scroll with touch, and the battle build panel hides the ability bar and wave button while it is open.
- Test on desktop at iPhone proportions: `xvfb-run -s "-screen 0 1280x600x24" godot --path . --resolution 1280x591 res://tools/flow.tscn -- out=/tmp/ph ui_scale=1.7 safe=64,0,64,20`

## Testing and builds

- `tools/check.sh`: import → compile all scripts → run `tests/` (rules, data validation, save round-trip and corruption recovery, level solvability with the balance bot).
- `tools/demo.tscn`: drives the real game with synthetic input events and a scripted match, asserts on the results and saves screenshots. Works on a GPU-less machine through Mesa (lavapipe).
- Device builds: Godot export templates + Codemagic (already used for the owner's other app, no GitHub Actions minutes). iOS: Godot exports an Xcode project, Codemagic's macOS machine signs and uploads to TestFlight. Android/Huawei: one Gradle build, two flavours (`play` with Google Billing/AdMob, `huawei` with HMS IAP/Ads Kit and no GMS dependency). Not set up yet: see ROADMAP.

## Third-party code and tools

| Item | Licence | Use | Status |
|---|---|---|---|
| Godot Engine 4.7 | MIT | engine | in use |
| Poly Haven textures | CC0 | terrain, stone, wood, leaves | in use, see ASSET_REGISTER |
| GUT (bitwes/Gut) | MIT | richer test runner | not needed yet; our 60-line runner covers it |
| Terrain3D (TokisanGames) | MIT | sculpted terrain, GDExtension | deferred; analytic terrain is enough and has zero native deps |
| godot-admob-plugin (poingstudios) | MIT | AdMob rewarded ads iOS/Android | evaluate in Phase 5 |
| Godot iOS/Android IAP plugins (godot-sdk-integrations) | MIT | StoreKit / Play Billing | evaluate in Phase 5 |
| Huawei HMS for Godot | none verified | IAP + Ads Kit on AppGallery | no maintained Godot 4 plugin found; plan is a small Godot Android plugin (AAR) of our own wrapping HMS IAP and Ads Kit |

Nothing is installed until its phase needs it.
