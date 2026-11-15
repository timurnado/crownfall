# Roadmap, status and risks

## Status (2026-11-14)

| Phase | State |
|---|---|
| 0 Research + design | Done: `TECH.md`, `GAME_DESIGN.md`, `ASSET_PIPELINE.md`, this file |
| 1 Foundation | Done: project, data layer, sim, save, input, camera, tests, tooling. Not done: device export presets + Codemagic workflow |
| 2 Vertical slice (Greenvale 1) | Playable end to end on desktop/software renderer: 6 towers, 8 enemies + boss, 10 waves, abilities, upgrades, sell, targeting modes, HUD, save; main menu with campaign, settings (sound, music, language, graphics quality, reset) and credits; menu, battle and boss music; build menu with tower names and prices, hit flash and topple deaths, result screen with stats, confirm before leaving or restarting; new-enemy cards with a turning 3D portrait, what it does and what counters it; first-play hints (tap a plot, build, start, upgrade, flyers, abilities, boss) that show once and close when done. Towers are hand-modelled in code after the concept sheet (`TowerKit`) with the world's PBR materials; castle, bridge and village houses are hand-modelled (`Structures`); camera glides after a swipe and double tap zooms toward a point; chimney smoke and circling birds (`Ambient`); trees are procedural with branches and leaf-card clusters (`Trees`); all nine enemies use generated 3D models (TripoSR, decimated to 1.5k faces, 3k for the boss) walking procedurally in `unit.gdshader` (legs, arms, bob, harpy wings), one batched draw call per type, with code-drawn weapons (spear, staff, bow, knife, great axe); ground detail (grass tufts, pebbles, slope outcrops) and river flow with bank foam; effects for arrows (streaks), cannon (debris, smoke), frost (shards), venom (splash, cloud), meteor (fire trail) and a camera shake when the boss arrives; first look on a real GPU (RTX 4060) with measured frame times and draw calls in `TECH.md`; 23 generated sound effects + ambience are wired in but have not been listened to or mixed by a human; never run on a phone |
| 3 Core game | Greenvale complete (6 levels): 2 Millbrook Ford, 3 Thornwood Pass, 4 Hollowmere Bend, 5 Briarwatch Fork, 6 Crownfield Gate; levels unlock in order; towers unlock through the campaign (Archer + Cannon first, one new tower per level); Crown Shards (one per best star) buy three small capped perks (start gold, ability cooldown, sell refund), save v2 with migration; every level is proven winnable and losable, and a mixed defence beats every single-tower strategy on every level (tests); two-branch tier 3 for Archer (Marksman / Arrow Volley) and Cannon (Mortar / Fire Bomb) with own models, projectiles and tests; Ashen Lands (3 levels) and achievements; the Cinder Colossus ends Ashen 3 (quench, split + heat aura, fire resistance, climbs out of the lava; TripoSR models from the owner's concepts, lava glows and dims when quenched); open-field (maze) map type with two Greenvale meadows that now open the campaign |
| 4–5 | Not started |

## Next milestones

1. **Device build**: export presets, Codemagic workflows (iOS TestFlight, Android/Huawei APK), first run on real phones. Measure fps, memory, load time; tune camera and touch feel on device.
2. **Audio pass**: listen to and replace weak takes of the generated SFX, add music, mix on device.
3. **Art pass 1**: towers done. TripoSR bodies were tried first (`TowerModels.use_glb`) but read as soft, low-detail blobs, so the six towers are now modelled in code after the concept sheet (`src/battle/tower_kit.gd`): crisp silhouettes, real stone/slate/wood/copper, aiming heads, tier growth and banners. Enemies done for now (TripoSR + procedural walk + code-drawn weapons); a rigged hero-quality pass remains for later. Structures done (`src/world/structures.gd`): castle with battered curtain walls, crenellations, conical slate roofs, gatehouse with arch, portcullis and machicolations, keep with bartizans; three-arch rubble bridge with dressed arch rings and cutwaters; three house types (thatched stone cottage, jettied timber-framed house with tile roof, thatched barn) facing the road. Trees done (`src/world/trees.gd`): branching trunks with leaf clusters at the tips, conifers with whorls of dense needle sprays, edge-on cards faded in the shader, instances chunked for culling. Possible later: LOD impostors for far zoom.
4. **Feel pass**: human playtests of Greenvale 1–6, rebalance (the bot's numbers are the starting point, see `tools/balance_report.gd`).
5. Phase 3 content: the next region (Ashen Lands).

### Work plan of 2026-11-14 (autonomous session; resume from the first unchecked item)

- [x] 1. Two-branch tier 3 for Archer and Cannon
- [x] 2. Draw calls at the widest zoom below 120 (from 147): now 71–89 in a normal battle, ≤ 110 with 40 extra enemies (TECH.md)
- [x] 3. 150-enemy crowd below 700k triangles on medium: 610k–664k at every zoom (`tools/crowd.tscn`, TECH.md)
- [x] 4. Ashen Lands: volcanic biome, lava, 3 levels, unlocked by Greenvale 6 (GAME_DESIGN.md, `tests/test_ashen.gd`)
- [x] 5. Achievements: eleven, menu page, banner in battle, save v3 with migration (`tests/test_achievements.gd`, flow and demo check them)
- [x] 6. Ashen Lands boss proposal in GAME_DESIGN.md (The Cinder Colossus)

### Cinder Colossus (owner's request, 2026-11-14)

- [x] Sim rules as data (quench, split + heat aura, fire resistance, emerge, minions), validated and tested; replaces the Warlord in Ashen 3's last wave (`tests/test_colossus.gd`, `tools/boss_report.gd`)
- [x] Enemy card, rising out of the lava, split and heat-aura effects, lava death (`tools/boss_scene.tscn`, screenshots 32–37)
- [x] Concepts (owner) → TripoSR models + low-detail meshes for the Colossus and Cinder Spawn, lava marked to glow (`tools/gen3d/mark_glow.py`); replaced the code-built stand-ins
- [ ] Optional from the proposal: a "Quenched" achievement; own sounds (split and death reuse the meteor impact)

### Open field / maze levels (owner's request, 2026-11-14)

- [x] `FlowField` route provider (Dijkstra, recomputed on build/sell, walkers reroute from where they stand), can't-close-the-path and not-on-an-enemy rules, flyers fly straight; level `mode`/`field` data validated (`tests/test_open_field.gd`: 3000 random builds never close the path, selling reopens it, no stuck walkers, flyers ignore the maze)
- [x] Greenvale Meadow 1 (8 waves) and 2 (10 waves, two spawns) first in Greenvale, TR/EN names; old saves keep their open levels (tested); bot maze strategy, both won by the bot and lost with no defence (`tools/maze_report.gd`)
- [x] Meadow look (levelled clearing, forest edge, rocks and shrubs on blocked cells, clearings at the spawns, stone road to the gate) and UI (tap any cell, ghost + range ring green/red, warning, path line + preview, grid only while building, first-play hint) — `tools/meadow_scene.tscn`, screenshots 38–41
- [x] `tools/flow.tscn` starts the campaign on the meadow, `tools/demo.tscn` passes; draw calls at the widest zoom 68–79 (≤ 120) on the meadows (TECH.md)
- [ ] Human playtest of the meadows on a phone: cell size for fingers, how much maze players build, gold and wave tuning
- [x] Maze feel: full refund until the first wave, walk length and its change over the maze preview, one-tap "Again" build (`tests/test_maze_feel.gd`, `tools/demo.tscn`)
- [ ] Greenvale Meadow 3 (Willowbrook Fords: creek with two fords) and 4 (Old Rampart Green: ruined wall, breaches) — written, **not committed** (left in the working tree, see below)

**Kaldığımız yer (2026-11-15):** the maze-feel work is committed and pushed (80/80 tests, flow 20/20 and demo with no FAIL; both tools segfault on quit, also before this work). Left uncommitted in the working tree on the owner's machine: Meadow 3/4 (`data/levels/greenvale_meadow_03/04.json`, `tools/levels/make_meadow_levels.py`, `data/campaign.json`, their locale names, fords/creek/ruins in `flow_field.gd`, `data_loader.gd`, `terrain_field.gd`, `world_builder.gd`, `tools/meadow_scene.gd`). With them, 3 tests fail: Meadow 4 is won better by archers alone than by the best mix (`test_balance`, 15.80 vs 15.60), and `test_open_field` still expects Greenvale 1 right after Meadow 2 (campaign order and the old-save test need updating). `tests/test_meadows.gd`, named in the generator's docstring, was never written. Also uncommitted: the "Again" unit test in `test_maze_feel.gd` calls `Battle.again_choice`, but `Battle` does not compile under `-s` (no `Game` autoload), so it errors while the runner still prints "ok"; move `again_choice` to a class without autoloads or drop the test (demo covers the button). Next: fix these, then the phone playtest.

## Risk register

| # | Risk | Impact | Mitigation |
|---|---|---|---|
| 1 | "Realistic 3D" quality bar vs. what generated/blockout assets deliver | High | Environment first (done to a reasonable level); characters via concept → 3D → Blender cleanup; budget for a human 3D artist pass on hero assets if AI output is not good enough |
| 2 | Never tested on a phone: performance of alpha-tested foliage and 2048 shadows on mid-range Mali/Adreno | High | Device build is the next milestone; budgets in `TECH.md`; quality tiers (shadow size, tree count) are one-line changes in `WorldBuilder.BIOMES` |
| 3 | No maintained Godot 4 plugin for Huawei HMS IAP/Ads | Medium | Write a small Android plugin (AAR) ourselves; HMS Maven repo is already reachable in the build environment; ship AppGallery first without ads/IAP if needed |
| 4 | iOS build needs macOS + signing | Medium | Codemagic macOS machine (already used by the owner), Godot exports the Xcode project headless |
| 5 | Balance verified only by a simple bot | Medium | Bot proves every level winnable (with abilities) and lost without defence, and that the best of three mixed plans beats every single-tower plan; Greenvale 6 is not won by the bot without abilities, 3 is the tightest mid-campaign level; needs human playtests |
| 6 | Units are small at the widest zoom on a phone screen | Medium | Units drawn at 1.6× true scale, health bars, default zoom closer than max; re-evaluate on device (map size is data) |
| 7 | Engine built-in triplanar material rendered unlit with shadows in this setup | Low | Replaced by our own `triplanar.gdshader`; avoid `uv1_triplanar` |
| 8 | AI-asset licensing (OpenArt, ElevenLabs, image-to-3D tools) | Medium | Only paid-plan outputs with commercial rights; every file logged in `ASSET_REGISTER.md` |
| 9 | 150 enemies on screen exceed the triangle budget (~1M on medium) | Low | Real waves peak well below 150; unit shadows off on low; per-type LOD meshes if a later level needs bigger crowds |
| 10 | Ashen 3 boss is all or nothing (leak 20 ends the level); without frost the bot wins with little margin (loses at 6000 HP); quench gains only 3 % of road at 5200 HP in bot play | Medium | Numbers in GAME_DESIGN.md; `tools/boss_report.gd -- ashen_03 5200,6000,...` for tuning; human playtests |

## Decisions that need the owner

- Approve a paid image-to-3D tool (or a freelance 3D artist) for characters and towers.
- Bundle ids / app names for App Store and AppGallery before the first device build.

## Next session (prepared 2026-11-14)

- iPhone: `export_presets.cfg` (iOS, `com.timurnado.towerward`, Xcode project only) and `codemagic.yaml` (`ios-testflight`) are in the repo; owner steps in `docs/TESTFLIGHT.md`. Never built yet.
