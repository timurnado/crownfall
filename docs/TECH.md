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
- **Paths**: predefined routes (polylines, corner-rounded once and shared by sim, terrain and tests). Towers go on fixed build slots, so a route can never be blocked. `SimRoute` is the only thing enemies ask for a position.
- **Open field (maze levels)**: `"mode": "open_field"` levels carry a `field` block (rect, 3–4.5 m cell, spawns with their cells and an entry point outside the field, goal cells, gate, blocked cells: rocks or `"shrub"`). `FlowField` (`src/sim/flow_field.gd`) is the route provider: Dijkstra from the goal cells (costs 10 / 14, no corner cutting, binary heap), recomputed when a tower is built or sold. It hands out ordinary `SimRoute`s (entry → cell centres, straight runs merged → gate, corners rounded as on the roads), so enemies, towers and tests do not change. When the maze changes, every ground walker gets a new route that starts where it stands (`SimRoute.base` keeps its progress counting up), so no one jumps, stops or turns back. A build is refused (`SimWorld.block_reason`) on rock / spawn / goal cells, under an enemy, or when it would leave any spawn or any walker without a 4-connected way to a goal (`FlowField.still_open`, BFS). Flyers use a straight air route from the spawn entry to the gate. Every cell is a build slot (`slot = r * cols + c`), so save, HUD and towers treat it like any level. `DataLoader._validate_field` checks the grid, the open path and that no wave uses a route that is not a spawn.
- **Camera** (`StrategyCamera`): standalone rig driven by `pan_pixels` / `zoom_by`. Pitch, yaw, FOV, zoom limits, bounds, smoothing and an orthographic switch are exported and can be set per level (`world.camera`). Decision: **perspective, 30° FOV, 54° pitch**. Narrow FOV keeps distortion low like an orthographic view while preserving depth, fog and parallax; true ortho flattened the terrain in tests.
- **Input** (`BattleInput`): converts touch/mouse into `tap`, `pan`, `zoom`. Picking is done in screen space so slots and enemies stay easy to hit at any zoom.
- **Terrain** (`TerrainField`): one analytic height/mask function per level (seeded noise, levelled roads and plots, carved river, castle plateau). Mesh, props, unit heights and touch ray-casts all sample it, so they cannot disagree.
- **Save** (`SaveGame`): versioned JSON, atomic write (tmp + rename), `.bak` recovery, step-by-step `_migrate`. Version 2 adds `perks` (Crown Shard ranks); shards are not stored but derived from best stars, so v1 saves keep every star and arrive with their shards ready to spend (tested). Version 3 adds `achievements` (id → unix time earned) and `stats` (lifetime `kills`, `built` tower types, `branches` as `type:branch`); older saves arrive with both empty (tested). Version 4 adds `daily` (shards won in daily challenges, the date of the last one, wins): `shards_earned` counts them next to the stars; `DailyChallenge` (`src/core/daily_challenge.gd`, no autoload) picks and applies the day's modifier to copies of the level and enemy data. `Achievements` (`src/core/achievements.gd`) reads sim events in `Battle._drain_events` after the result is recorded, so region goals see this battle's stars; it saves on an unlock or a counter change, and kill counts at the end of the battle (or on leaving it).
- **Localisation**: `data/locale/en.json` (source) and `tr.json`; a test fails if a key is missing.

## Conventions

- `snake_case` files, `PascalCase` `class_name`, one class per file. Ids in data are `snake_case` and double as asset names (`assets/audio/sfx/<event>.ogg`, later `assets/models/towers/<id>_l<level>.glb`).
- Sim code uses `Vector2(x, z)`; the view lifts to 3D with `TerrainField.walk_height`.
- No gameplay values in scripts. If a number affects balance it lives in `data/`.
- Errors: `push_error` for data/save problems (never crash on bad save), validation errors are test failures.
- Snow: `snow_cover` is a global shader uniform (`project.godot` `[shader_globals]`), set by `WorldBuilder.build` from the biome (Frostpeak 1.0, else 0). `triplanar.gdshader`, `uv_pbr.gdshader` (roofs; `MeshKit.pbr_uv` is a ShaderMaterial now, same look as the old StandardMaterial3D) and `foliage.gdshader` whiten what faces up, so shared cached materials need no per-biome copies.
- Threads: every `WorkerThreadPool.add_task` id must be waited on with `wait_for_task_completion`. `BattleView` merged tower meshes in tasks it never waited on, and the engine segfaulted on quit after any tower was built (flow/demo exited 139; found 2026-11-15). It now waits on finished tasks when the merge lands and on all of them in `_exit_tree`. A clean quit can still report a few leaked Ogg playbacks: an engine audio-thread race at shutdown, harmless.

- Time of day and cloud shadows: `level.world.time` (`day` | `morning` | `evening`) goes through `WorldBuilder.lit` (sun angle, colour, energy, ambient, sky and fog; `WorldBuilder.TIMES`), scaled per biome by `time_strength` (Ashen 0.45: its sun is already low and orange, a full evening drowned the road in red haze). Cloud shadows are the `cloud_shadow` / `cloud_wind` shader globals read by `clouds.gdshaderinc` in terrain, triplanar, foliage and grass: one value-noise lookup that darkens albedo, no extra pass. `tools/preview_world.tscn -- time=... clouds=...` overrides both for A/B shots.

## Performance budget (mid-range phone, 2021-class, 60 fps target, 30 fps floor)

| Item | Budget | Vertical slice today |
|---|---|---|
| Triangles in view | ≤ 700k | medium 505k–580k (meadows 500k–547k), low 350k–410k (meadows 314k–384k), high ~780k–800k (desktop only); foliage dominates. 150 enemies: medium 610k–664k with low-detail unit meshes (see below) |
| Draw calls (incl. shadow pass) | ≤ 120 | medium 71–89, low 68–78 (18 towers + a wave); 40 extra enemies: medium ≤ 110 (2026-11-14, see below). Open-field meadows with the bot's full maze (23–26 towers + a wave), far / default / near: Meadow 1 medium 79 / 85 / 67, low 73 / 72 / 68; Meadow 2 medium 75 / 72 / 60, low 68 / 67 / 57; Meadow 3 (creek) medium 85 / 79 / 66, low 78 / 70 / 63; Meadow 4 (ruined wall) medium 85 / 83 / 69, low 79 / 78 / 66 (Greenvale 1 the same run: medium 86 / 83 / 73). Grid, path and preview lines are one mesh each |
| Active enemies | 150 | sim cost is linear, ~2.7k range checks per tick at 18 towers |
| Textures | ≤ 120 MB VRAM | 20 × 1k maps + 3 leaf atlases, ASTC on device |
| Particles/FX | one draw per effect look | `FxBatch`: every live particle of a look in one MultiMesh (cap 256 each), CPU-simulated; floating texts capped at 12 |
| Shadows | 1 directional, 2 splits, 2048 | as budgeted |

### Measured on a real GPU (2026-11-13)

`tools/perf.tscn` builds a tower on every slot of a level, puts a wave on the road and records frame time,
render CPU/GPU time, draw calls and triangles at three zooms per quality preset (vsync off). It prints a
`FAIL` line for anything over the phone budget. Options: `level=`, `qualities=`, `towers=0`, `enemies=0`, `shadows=0`.

Greenvale 1, 18 towers, 1920×1080, RTX 4060 (Vulkan, Mobile renderer):

| Preset | Frame (far / default / near) | GPU | Draw calls | Triangles |
|---|---|---|---|---|
| low | 4.7 / 4.1 / 3.4 ms | 3.0–4.4 ms | 136 / 120 / 99 | 414k / 455k / 459k |
| medium | 5.2 / 4.5 / 3.5 ms | 3.2–4.9 ms | 157 / 137 / 102 | 609k / 612k / 573k |
| high | 5.8 / 5.1 / 3.7 ms | 3.4–5.5 ms | 176 / 150 / 113 | 780k / 746k / 715k |

(Before the draw-call work below; for current numbers see the paragraph after the list.) Render CPU time is 0.25–0.3 ms. A desktop GPU has huge headroom; the numbers that matter for phones are draw
calls and triangles. About 40 % of draw calls are the shadow pass (every shadow caster is drawn again).
What brought draw calls down from 192–290 before this pass:
- trees: one MultiMesh per species for the whole battlefield plus 8 around it (`_multimesh_ring`) instead of a
  90 m grid (134 surfaces → ~45); the camera always sees most of the battlefield, so the grid culled little;
- village houses baked into one mesh per material (`MeshKit.Merge`), 34 surfaces → 7;
- build plots as one MultiMesh; birds cast no shadows;
- settled tower bodies baked into one mesh (`BattleView._tower_bodies`) on a worker thread whenever a tower is
  built, upgraded or sold (~25 ms on desktop, off the main thread); aiming heads stay separate nodes.
- enemies: one MultiMesh per type (`UnitBatch`) and one for all health bars, animated in `unit.gdshader`
  from per-instance custom data, so a crowd costs a draw call per type instead of 2–4 per enemy; generated
  enemy meshes cut from 6k to 1.5k triangles (boss 3k) with `tools/gen3d/decimate_glb.py`.

After these, Greenvale 1 with 18 towers and a wave on medium: 145 / 120 / 90 draw calls, 580k / 540k / 537k
triangles (far / default / near). Stress test `crowd=150` (150 extra enemies of every type on the roads):
medium 123–183 draw calls but ~1.04M triangles, because every unit is drawn twice (shadow pass); on low units
cast no shadows (630k–930k). A real wave peaks well below 150; if one gets there on a phone, the next steps
are a cheaper shadow mesh for units or a unit-shadow toggle on medium.

#### Draw-call pass of 2026-11-14 (budget lowered from 150 to 120)

Godot's counter (`RENDER_TOTAL_DRAW_CALLS_IN_FRAME`) moves with the number of drawn *objects* per pass
(main + shadow), not with surfaces inside one mesh: folding tints or trunks into fewer surfaces measured
identical. So the work was cutting nodes and MultiMeshes:
- every effect (puff, debris, smoke, shards, fire, rings) is one CPU-simulated MultiMesh per look
  (`FxBatch`) and every projectile kind (plus its streak) one MultiMesh; before, each hit added 2–4 particle
  nodes and each arrow a node. Instance colours need `vertex_color_is_srgb` to match the old particles.
- chimney smoke: one GPU emitter for all chimneys (emission points); birds: one MultiMesh, wings flapped in
  `bird.gdshader`.
- tints of one texture or plain colour share a material with the tint baked as vertex colour
  (`MeshKit._base`); pixel-identical on towers (mean difference 0.12/255).
- rocks: one shape in one MultiMesh (random tilt and uneven scale keep them varied) instead of three.
- turning tower heads of settled towers: one MultiMesh per head look (`BattleView._batch_heads`), the
  aimed instance's transform is updated on each shot.
- trees outside the battlefield cast no shadow on low and medium (`QUALITY.outer_shadows`); they stand
  beyond where the camera looks closely, the battlefield trees keep theirs. A/B screenshots at the widest
  zoom show no visible difference.
- fixed: selling a tower now rebakes the merged tower bodies (the sold body stayed visible before).

`tools/perf.tscn` now builds only the towers the level unlocks (all 18 slots filled), waits in real time
(vsync off makes frames ~1 ms) and takes `crowd=`, `views=`, `hide=Prefix,...` and `list=1` (prints every
visible geometry node with its surface count and shadow flag) for this kind of hunt.

Draw calls far / default / near, 18 towers + a wave, 1920×1080, medium (before → after):

| Level | Normal battle | +40 enemies (`crowd=40`) |
|---|---|---|
| Greenvale 1 | 145 / 120 / 90 → 86 / 82 / 73 | 143 → 103 / 99 / 91 |
| Greenvale 3 | — → 89 / 84 / 74 | 124 → 110 / 103 / 93 |
| Greenvale 6 | 148 → 85 / 80 / 71 | 159 / 152 → 106 / 100 / 97 |

Low: 77 / 78 / 68 (Greenvale 1). High: 107 / 102 / 87 draws but ~800k triangles (desktop preset, over the
phone triangle budget on purpose). Triangles on medium: 507k–581k in a normal battle, 650k–722k with 40
extra enemies (step "crowd" below brings enemy triangles down).

#### Time of day (2026-11-15)

`tools/perf.tscn`, 1280×720, medium, draws far / default / near and the most triangles: Greenvale 2 (morning)
89 / 86 / 76, 509k; Greenvale 5 (evening) 94 / 90 / 77, 537k; Ashen 2 (evening) 80 / 82 / 71, 325k; Frostpeak 2
(morning) 64 / 63 / 54, 465k; Frostpeak 3 (evening) 75 / 78 / 68, 461k. All inside the phone budget. The lower sun
adds no draw calls; cloud shadows are shader-only.

#### Crowd of 150 (2026-11-14)

`tools/crowd.tscn` (same report as perf, defaults `level=greenvale_06 qualities=low,medium crowd=150`):
150 extra enemies of every type spread along the roads, towers on every slot, a wave running.
- every generated enemy has a low-detail mesh at 25 % (`assets/models/enemies/lod/`, 375 triangles,
  warlord 750; cut from the 6k raw model, placed by the full model's bounds so both line up);
- units outside the camera frustum (+6 m for shadows) are not put into their batch, since a MultiMesh draws
  every instance it holds;
- `BattleView._update_view_lod`: low detail at the widest fifth of the zoom range (units ~30 px tall), and
  closer in only while the units on screen would cost more than the preset's `unit_tris` (medium 140k
  including the shadow pass, low 150k, high 500k), back to full below 80 % so it does not flicker. Normal
  waves at default zoom keep full detail; 100+ units at near zoom look coarser (blobby heads), the price
  of the budget.
- `ArrayMesh.shadow_mesh` was tried for cheap unit shadows: no effect on MultiMesh draws in the Mobile
  renderer, dropped.

Triangles / draw calls far / default / near, medium, 1920×1080 (before: ~1.02M–1.08M at every zoom):

| Level | Far | Default | Near |
|---|---|---|---|
| Greenvale 1 | 664k / 104 | 660k / 103 | 611k / 91 |
| Greenvale 3 | 651k / 107 | 648k / 109 | 635k / 94 |
| Greenvale 6 | 656k / 109 | 626k / 103 | 638k / 94 |

Low on Greenvale 6: 401k / 418k / 441k, 84–94 draws. Frame time on the RTX 4060 stays ~5 ms.

Ashen Lands (no leaf cards, so much lighter): Ashen 1 / 3 medium 283k–313k triangles, 82–95 draws; low
196k–263k, 64–75 draws; with 150 extra enemies (Ashen 3, medium) 383k–439k, 87–97 draws. The lava is one
opaque plane with emission (no screen reads, seamless `NoiseTexture2D` for the crust); embers are one GPU
emitter.
"high" exceeds the phone triangle budget on purpose: it is the desktop default; phones default to medium.

Software Vulkan (Mesa lavapipe, used for screenshots on the Linux machine) renders sRGB textures and vertex
colours noticeably darker than a real GPU. Colour tints tuned there (thatch ×2.25, enemy vertex colours ×1.9,
leaf tint) over-brightened on real hardware; they were re-tuned on the RTX 4060 so the game matches the
approved screenshots. Judge colour on a real GPU only.

Already in place: MultiMesh for all vegetation and rocks (chunked into 90 m cells so off-screen trees are culled), one baked mesh per unit/tower/structure, pooled projectiles, FX cap, no screen-space effects, no per-frame allocations in the sim hot loop beyond event dictionaries.
Quality presets (`WorldBuilder.QUALITY`, chosen in settings; default medium on phones, high on desktop): low = 55 % trees, 1024 shadow atlas, 120 m shadows, no glow, no MSAA; medium = 80 % trees, 2048, 160 m in one shadow split, glow; high = all trees, 2048, 190 m, glow, 2× MSAA. Ground detail (`GroundDetail.QUALITY`): none on low, 3.5k grass tufts + 700 pebbles on medium, 7k + 1.4k on high; each set is one shadowless MultiMesh (9 / 32 triangles apiece). Rock outcrops on slopes join the existing rock MultiMeshes. The river's flow/foam map (256², baked from the river line and terrain depth in ~60 ms at load) drives water direction and bank foam on every preset. Glow is additive with an HDR threshold of 1.35 so only emissive parts (crystals, orb, venom, meteor) bloom.
Look pass of 2026-12-17 (all in shaders and light settings, no new draws or triangles): `shadow_blur` per preset (wider PCF taps at the same count), leaf hue per tree and grove, distance-weighted and rotated coarse ground layer plus `ground_vary` patches per biome, water depth from the flow map's alpha channel (0 at the bank, 1 from 2.2 m). Medium after: Meadow 2 64–77 draws / ≤ 509k, Greenvale 4 71–87 / ≤ 535k, Ashen 2 65–76 / ≤ 334k, Frostpeak 2 54–67 / ≤ 484k, Frostpeak 1 67–79 / ≤ 436k triangles; the same as before.
To do with a real device profile (not blindly): foliage LOD/impostors at far zoom, alpha-tested leaf overdraw, shadow distance, optional 30 fps cap and quality tiers.

#### Stutters (2026-11-18, RTX 4060, 1280×720, medium, vsync 60, game speed ×3)

`tools/hitch.tscn -- level=ID [speed=3] [quality=medium] [warm=0]` plays a whole level with the bot
in real time and times every frame: mean, 99th percentile, worst, every frame over 33 ms with the
renderer's pipeline compilations in it, and the bot's own taps over 8 ms.

Causes found: (1) pipeline compiles the first time a material is drawn (first goblin 160–210 ms,
first shots and towers 35–85 ms); (2) `TowerKit` modelled every new tower in GDScript (~20 ms each on
this CPU); (3) on the open field every tap rebuilt the walk preview: two extra Dijkstra runs, terrain
noise sampled four times per ribbon segment through `SurfaceTool`, and a new ghost material per tap
(27 ms, then 10 ms more after building for the path line).

Fixes: `BattleView.prewarm()` draws one of everything the level can show (each enemy at both details,
health bar, every tower tier and branch as built, as batched heads and as merged bodies, the ghost,
every projectile and effect batch, beam, flash light, floating text, meteor, ice) for three frames behind
an opaque curtain at the start of the battle (load +0.5–1 s, 58 → ~155 compiles during load);
`TowerKit` bakes each look once and later builds only make nodes; the walk preview reuses its lines
for the length, caches the current walk per field version, samples terrain heights once per point on
a 25 cm grid and builds `ArrayMesh` arrays directly; two cached ghost materials.

| Level | Before: worst / >33 ms / >50 ms | After: worst / >33 ms / >50 ms |
|---|---|---|
| Greenvale 1 (road, 10 waves) | 159 ms / 7 / 1 | 21 ms / 0 / 0 |
| Greenvale Meadow 2 (open field) | 187 ms / 42 / 23 | 38 ms / 5 / 0 |
| Ashen 3 (Colossus) | – | 32 ms / 0 / 0 |
| Frostpeak 3 (Dragon) | – | 24 ms / 0 / 0 |
| Greenvale Meadow 3 (open field) | – | 41 ms / 6 / 0 |

Mean 16.7 ms and p99 16.8–16.9 ms everywhere (vsync). A maze build tap still costs 10–17 ms of
GDScript (preview Dijkstra 2.7 ms, `build_tower` with its flow-field recompute 3.1 ms, build menu
1.5 ms, tower panel 1 ms), so on the meadows a frame can miss one vsync on a tap; on a phone that is
several times slower, so `FlowField._costs` is the next thing to move to a worker thread if the
device build still stutters on the open field.

#### Stutter pass of 2026-11-27 (RTX 4060, 1280×720, medium, vsync 60, ×3, all 16 levels)

Before: 12 of 16 levels had no frame over 33 ms. Frostpeak 2 had 7 (worst 51.7 ms), the four meadows
2–3 each (worst 44.9 / 88.1 / 99.9 / 50.7 ms). No pipeline compiles in any of them (the prewarm
holds), render CPU ≤ 0.7 ms and GPU ≤ 3.2 ms in every hitch frame: every one was GDScript on a tap.
`hitch.gd` now splits the bot's taps (select + menu / build or upgrade + panel / deselect) and
`tools/tap_probe.tscn` times single taps:
- the panel was rebuilt twice per build/upgrade tap (build menu, then the tower panel in the same
  frame); an upgrade tap was 7.7 ms median, opening the tower panel right after it 4.1 ms (max 38 ms
  with the branch choice cards);
- the 82 / 70 ms meadow frames were an upgrade tap, the t = 0 frames the bot placing 3–4 towers at once;
- every effect was already one `FxBatch` MultiMesh per look and every projectile a MultiMesh, but each
  flash was a new `OmniLight3D`, each arcane shot a new node with a new `BoxMesh`, each "+5" a new
  `Label3D`, all freed again; particle counts were the same on every preset.

Fixes:
- `Battle._reselect_next_frame`: after a build or upgrade the panel closes and reopens on the next
  frame (skipped if the player picked something else); upgrade tap 7.7 → 2.7 ms median, build 4.5 → 3.4 ms.
- `UiKit.shared_box`: buttons and panels share their style boxes (5 new ones per button before);
  tower panel 4.1 → 1.8 ms median.
- `BattleView.FX_BUDGET` (low / medium / high): flash lights 2 / 3 / 8, beams 6 / 8 / 16, floating
  texts 8 / 10 / 12, made once at setup and reused (oldest first when all are busy); every burst's
  particle count and each `FxBatch` cap × 0.5 / 0.65 / 1.0.
- Shadows on medium: `QUALITY.shadow_splits` 1 (one orthogonal map instead of two PSSM splits; the same
  look in A/B shots, near zoom 544k → 446k triangles, far / default unchanged), and units cast no
  shadow while a crowd is over the preset's `unit_tris` (`UnitBatch.set_shadow`; 300 extra enemies:
  789k → 641k triangles, 116 → 101 draws, back inside the 700k budget).

| Level | Before: worst / >33 / >50 ms | After |
|---|---|---|
| Greenvale 1–6 | 20.4–22.6 / 0 / 0 | 20.0–27.3 / 0 / 0 |
| Frostpeak 1, 3 | 20.5, 21.9 / 0 / 0 | 20.0, 20.1 / 0 / 0 |
| Frostpeak 2 | 51.7 / 7 / 1 | 49.0 / 6 / 0 |
| Ashen 1–3 | 32.6, 21.9, 29.6 / 0 / 0 | 20.7, 21.8, 20.0 / 0 / 0 |
| Meadow 1 | 44.9 / 2 / 0 | 31.7 / 0 / 0 |
| Meadow 2 | 88.1 / 3 / 1 | 48.1 / 3 / 0 |
| Meadow 3 | 99.9 / 2 / 1 | 81.0 / 2 / 1 |
| Meadow 4 | 50.7 / 3 / 1 | 48.1 / 3 / 0 |

Mean 16.7 ms and p99 ≤ 16.9 ms everywhere. What is left over 33 ms is the bot doing what a finger
cannot: several taps in one frame (t = 0: 3–4 towers; Meadow 3 at 76.6 s: 13 build attempts on
blocked cells, 63.5 ms) or "select empty cell + build" together, ~12–22 ms of GDScript, which a player
spreads over two taps. Still open: opening the build menu costs ~8 ms through `Battle.select_slot`
but 2–3 ms when its steps are called one by one (tap_probe, headless); not found within the time box,
worth a profiler run on the device build.

Main menu (`tools/menu_hitch.tscn`, 60 s on the title page, medium): no frame over 33 ms before or
after (worst 17.3 / 17.4 ms), GPU 3.6–3.8 ms. Its `ab=1` pass turns parts off one at a time: outer
scenery −0.6 ms, glow −0.4, sun shadow −0.35, grass tufts / pebbles −0.3 each, one shadow split −0.2.
The menu backdrop (`WorldBuilder.menu`) now uses one shadow split over 120 m, half the grass tufts and
no pebbles: 546k → 404k triangles, 63 → 62 draws, no visible change from the orbit
(`docs/screenshots/79`). On this GPU the time hardly moves (noise ±0.3 ms); on a phone the triangles are
what counts.

Looks checked on the same GPU: the type rim of `unit.gdshader` painted whole units (Cinder Colossus
orange, Warlord red; their generated normals put most of the model at the rim) and the
luminance-kept wash reached 3–4× in one channel for saturated accents, since `accent` arrives linear.
Now rim 0.15 at power 6 and the wash capped at 2× per channel (`docs/screenshots/77`, three biomes).
Tier bands: the gold (emission 0.45) read as a flat yellow plate and the bronze vanished on the plot;
now a deeper gold (emission 0.2) and a lighter bronze (`docs/screenshots/78`, `perf.gd tiers=1`).

#### Open-field taps, 2026-12-17 (RTX 4060, 1280×720, medium, vsync 60, ×3)

The 2026-11-27 pass left frames over 33 ms on the meadows and Frostpeak 2 (an open field too). Timing
`Battle.select_slot` step by step in a windowed run (not headless, where the panel costs much less)
showed where a tap went on Frostpeak 2: opening the build menu 3.6 ms, the walk preview (Dijkstra
4.1 ms, ribbon mesh 3.3 ms, still-open check 1.2 ms, walk length 0.9 ms), then building 7.4 ms
(Dijkstra again, every walker rerouted) and the walk line rebuilt 3.1 ms; a tower panel 6–12 ms
(30-odd controls made and put in the tree each time). The grid is only 20 × 16 cells: all GDScript
overhead.

Fixes:
- `FlowField.keeps_paths`: a tower on a cell that is not on any walk (nor a corner beside one of its
  diagonal steps) cannot change the walk (costs only rise, the walk keeps its cost, `next_cell` picks
  the same neighbour), so the preview and `still_open` skip Dijkstra for it.
- The preview keeps its cost field; building on that cell next (always the case: a cell is previewed
  before it is built on) uses it instead of a second Dijkstra.
- `_costs` with its neighbour rules inline (no `_step_ok` call, no untyped arrays); `next_cell` on
  the live field memoised per field version, so rerouting every walker follows chains already worked out.
- `tests/test_open_field.gd::test_quick_preview_and_build_match_a_full_recompute` checks preview,
  still-open and build against a full Dijkstra on 5 levels (a one-off run of old vs new code: 3086
  cells, no difference, 5× faster).
- `BattleView._lines_mesh` caches its last meshes by their lines (the preview off the walk is the walk,
  the walk after a build is the preview just shown; both lines now 0.32 m wide), one height sample per
  point for these narrow strips, vertices written into a sized array.
- `Hud`: the build menu and the tower panel are made once per battle and refilled (texts, metas,
  disabled) instead of rebuilt; the bottom bar and `hide_cell` skip work when nothing changes.

Single taps (`tools/tap_probe.tscn`, windowed, mean): Frostpeak 2 select empty cell 12.9 → 5.4–6.1 ms,
select tower 12.3 → 3.8–4.2 ms, build 2.5 → 2.1–2.5 ms (before: run with the old code).

| Level | Before: worst / >33 / >50 ms | After |
|---|---|---|
| Meadow 2 | 45.2 / 4 / 0 | 91.8 / 1 / 1 (16 bot taps in one frame) |
| Meadow 3 | 43.3 / 5 / 0 (81.0 / 2 / 1 on 2026-11-27) | 26.4 / 0 / 0 |
| Meadow 4 | 99.9 / 4 / 1 | 26.6 / 0 / 0 |
| Frostpeak 2 | 100.4 / 23 / 6 | 54.2 / 1 / 1 (8 bot taps in one frame) |

Mean 16.7 ms, p99 16.8–16.9 ms (before up to 20.6). Every bot frame with one tap is now ≤ 9 ms of
GDScript (before 10–30 ms on Frostpeak 2). The two frames left over 33 ms are the bot's upgrade burst
(16 and 8 select + build/upgrade calls in one frame, ~4.6 ms each), which a finger cannot do. The
t = 0 frame (3–4 towers at once) is 16–26 ms now.

#### Motion between sim steps (2026-12-22)

The sim steps 30 times a second (`Battle.DT`), the screen draws 60 or 120. The view calls `snapshot()` before the last step of a frame and draws every enemy and projectile `_acc / DT` of the way between the two states, so motion is one step (33 ms) late but even. `tools/motion_check.tscn` at 60 fps, 1x: projectiles standing still in 53.2 % → 0.0 % of frames; spread (std / mean) of a walking enemy's steps 0.17 → 0.06.

The cloud container has no Vulkan: Godot falls back to OpenGL there. Colours in its screenshots are not those of the Mobile renderer. A MultiMesh with custom data must also have `use_colors` (white), or OpenGL multiplies it by garbage.

Checked on the RTX 4060 (Vulkan, Mobile, 2026-12-24): the imported enemy GLBs do carry no normals, so `generate_normals` runs. Under Vulkan the units look almost the same with and without them (`preview_units cam=top phase=0.25`, three biomes, b49fcf8 vs f8d91d0 in a worktree): 4 % of the pixels change, their mean luma +6 % on grass, −3 % on ash, −7 % on snow, mixed per unit; the type rim shows a little more on ash (troll, orc). Nothing too dark, washed out or too bright that was not so before, so `UnitModels.LIGHT` (0.62) and `accent_strength` (0.15) stay (`docs/screenshots/85`). The harpy is the darkest unit on grass and ash, as before; its pink rim keeps it readable.

#### Frame times after the motion pass (2026-12-24, RTX 4060, 1280×720, medium, vsync 60, ×3)

`tools/hitch.tscn` on five levels; earlier numbers from the 2026-11-27 and 2026-12-17 tables.

| Level | Before: worst / >33 / >50 ms | After f8d91d0 |
|---|---|---|
| Greenvale 1 | 20.0–27.3 / 0 / 0 | 24.4 / 0 / 0 |
| Greenvale 6 | 20.0–27.3 / 0 / 0 | 25.6 / 0 / 0 |
| Meadow 3 | 26.4 / 0 / 0 | 34.5 / 1 / 0, rerun 32.1 / 0 / 0 |
| Ashen 2 | 21.8 / 0 / 0 | 110.9 / 1 / 1, rerun 19.5 / 0 / 0 |
| Frostpeak 2 | 54.2 / 1 / 1 | 28.7 / 0 / 0 |

Mean 16.7 ms, p99 16.8–17.0 ms everywhere. The motion pass adds no frame over 33 ms:
- Ashen 2's 110.9 ms frame had 4.8 ms of process time, 0.3 ms render CPU, 2.0 ms GPU and no compiles, and did not come back in the rerun: the OS, not the game.
- Meadow 3's 32–35 ms frame is the bot's first upgrade (it starts upgrading when its build plan is done), with 18–20 pipeline compiles nearby and 3 to 20 bot taps in that frame. The b49fcf8 worktree (before the motion pass) shows it too: 34.0 / 33.9 ms, 18–19 compiles, at the first upgrade. Not fixed here. Taking the upgrade apart in a probe (ring, puff, flash light, ▲, the tier-2 model as a node and merged) did not give the same set of compiles twice, because the compiles are counted when the background compile finishes. A finger makes one upgrade per tap, and the bot does several in that frame.
- `hitch.gd` options for this: `over=MS` lists frames over MS instead of 33, `compiles=1` lists every frame with a pipeline compile; every listed frame shows enemies gone, abilities the bot cast and lives lost.

Budget (`tools/perf.tscn qualities=medium`, 1920×1080, towers on every slot, far / default / near): Greenvale 1 90 / 87 / 74 draws, 534k / 536k / 446k triangles; Greenvale 6 86 / 81 / 71, 533k / 521k / 454k; Meadow 3 86 / 81 / 66, 515k / 513k / 440k; Ashen 2 75 / 76 / 67, 306k / 334k / 279k; Frostpeak 2 67 / 63 / 54, 433k / 484k / 386k. 150 extra enemies (`tools/crowd.tscn`, Greenvale 6): 106 / 108 / 114 draws, 604k / 574k / 493k. Inside 120 draws and 700k triangles everywhere.

Animation check on the same GPU (`tools/clip.tscn`, 1280×720, `--fixed-fps 30 --write-movie`, frame by frame; options added: `sell=10` sells the tower in view, `leak=1` plays a leak at frame 60):
- Head turn and recoil (cannon, ballista), hit stagger and flash, death falls, the upgrade burst: nothing broken or overdone. The ▲ of an upgrade is large at near zoom, but it ends at the size it had before the pass.
- Sale: the sold tower's body stays in the merged tower mesh until the next merge lands from its worker thread (75–120 ms here with 18–26 towers, several times that on a phone). The 0.22 s fold played inside that full-size copy, so on a phone the tower would blink out. The fold now waits for the merge without it (`BattleView._sinking`).
- Leak: the red edge went from 0.55 of the way out at 0.6 alpha to 0.72 at 0.42 alpha, and fades in 0.5 s instead of 0.6. Before, it tinted most of a 16:9 screen red on every leak. The shake (0.5 × distance / 115 m, 0.35 s) stays.

Transitions (`tools/flow.tscn` recorded with `--write-movie`, mean brightness per frame): menu → battle fades to black in 0.12 s, stays black while the battle builds and warms up, then fades in over 0.3 s; battle → menu (leave, confirm) does the same. On every menu page change the whole screen brightened by half for a frame and sank back over 0.16 s: the page fade took `_root` to alpha 0 with the vignette in it. Now only the page fades and glides, and the vignette stays (no spike in the brightness trace). The speed button goes 1x → 2x → 3x → 1x with the play / fast / faster icons. Both are now checked in `flow.gd`, and so is the way back to the level select.

`tools/flow.tscn` had 5 FAILs at the level select since the campaign page got its tiles (47c1c5f): the flow looked for a button whose text is the level name, but a tile is a button without text, with the name in a label inside. The bug was in the tool, not the game. Now `_find_tile` walks up from the label to the button. The flow also plays on a fresh save of its own (`user://flow_save.json`), so it no longer depends on the player's save or writes to it. Once the battle could start, two checks that had never run failed, both because they were out of date: (1) on the first meadow the ability tour comes between the first tower and the wave hint (added later; the flow now expects it and skips it); (2) the double-tap zoom was written for a road level, but on the meadow every first tap selects a cell, and a second tap then counts as a selection by design (`Battle._on_double_tap`). The flow now double-taps open ground off the grid. Result: 0 FAILs.

All tests after this pass (2026-12-24, RTX 4060): `tools/check.sh` 0 broken scripts, `tests/` 127 tests, 0 failed; `flow` 25 PASS, `ability_tour_check` 23, `pick_check` 22, `demo` 26 (victory, 3 stars), `scroll_check` 3, `menu_orbit_check` PASS; `motion_check` (`--headless --fixed-fps 60`, as its header says) at 1x: projectiles 0.0 % standing still, enemy step spread 0.07; at 3x: 0.0 %, 0.05. 0 FAIL everywhere.

## Phones

- UI scale: on mobile `Game._apply_display` sets `content_scale_factor = clamp(4.4 / short-side-inches, 1.0, 1.7)`, so an iPhone gets ~1.7 (52-unit buttons ≈ 48 pt, 18-unit text ≈ 16 pt) and tablets stay at 1.0. Mobile is capped at 60 fps.
- Safe areas: `UiKit.safe_insets()` reads the notch / Dynamic Island / home-indicator insets; every screen uses `UiKit.safe_margins`.
- Short screens use a compact menu layout (`UiKit.compact()`), long pages scroll with touch, and the battle build panel hides the ability bar and wave button while it is open.
- Test on desktop at iPhone proportions: `xvfb-run -s "-screen 0 1280x600x24" godot --path . --resolution 1280x591 res://tools/flow.tscn -- out=/tmp/ph ui_scale=1.7 safe=64,0,64,20`

## Testing and builds

- `tools/check.sh`: import → compile all scripts → run `tests/` (rules, data validation, save round-trip and corruption recovery, level solvability with the balance bot).
- `tools/preview_fx.tscn -- out=DIR [level=ID]`: fires cannon/frost/venom hits, a meteor and live arrows at one spot and saves timed frames; prints the boss camera-shake offset.
- `tools/perf.tscn`: frame time, draw calls and triangles per quality preset and zoom (see above).
- `tools/hitch.tscn`: stutter hunt over a whole level played by the bot (see "Stutters").
- `tools/menu_hitch.tscn -- [quality=medium] [seconds=60] [ab=1]`: the same for the main menu backdrop; `ab=1` measures the GPU with one part of the scene off at a time.
- `tools/tap_probe.tscn -- level=ID`: GDScript time of single taps (select, build, upgrade, deselect) through `Battle`.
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
