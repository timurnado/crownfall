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
- [x] Greenvale Meadow 3 (Willowbrook Fords: creek with two fords, no flyers) and 4 (Old Rampart Green: ruined wall with breaches, two entrances) after Meadow 2; written by `tools/levels/make_meadow_levels.py`; the creek cells match the carved creek, enemies cross at fords and breaches (`tests/test_meadows.gd`); both won by the bot without abilities, lost with no defence, a mix beats every single type (Meadow 4: 27–28 vs 20.8)

**Kaldığımız yer (2026-11-18, morning):** "Work plan of 2026-11-17" (below): 0, 1 and 2 done and pushed (four towers from the first meadow; stutters fixed; all nine enemies and the Ancient Dragon regenerated from the solo concepts with their own weapons); 3 partly done (colour grading per biome only). Next: finish item 3 (shadows, foliage, tiling, water; goblins on ash), then item 4 (ask the owner to start TestFlight). Full test suite after item 2: 111 tests, 0 failed.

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

### Work plan of 2026-11-15 (owner's list; resume from the first unchecked item)

- [x] 1. Finish Meadow 3 and 4 (campaign order tests, `tests/test_meadows.gd`, Meadow 4 balance in level data only)
- [x] 2. "Again" unit test without the `Game` autoload; the test runner counts a script that fails to load as FAIL
- [x] 3. Segfault when flow/demo quit: fix if it touches the game, else note the cause in TECH.md
- [x] 4. Frostpeak region: snowy mountain biome, 3 levels (one open field), unlocked by Ashen 3
- [x] 5. Daily challenge (date seed: level + modifier, one Crown Shard a day at most)
- [x] 6. Two-branch tier 3 for Ballista, Frost, Arcane and Venom (eight branches with their own models, `tests/test_branches.gd` covers all six towers; GAME_DESIGN.md)
- [x] 7. Time of day per level and cloud shadows (rendered and checked, merged to main on 2026-11-15)

### Work plan of 2026-11-15, evening (owner's second list; resume from the first unchecked item)

- [x] 1. Finish the time of day: renders of Greenvale 2/5, Ashen 2, Frostpeak 2/3 checked, phone budget measured (TECH.md), merged, branch deleted
- [x] 2. Frostpeak boss, the Ancient Dragon: wavy flight over road and maze, frost breath silences a tower, one landing at half health; data-driven, tested, last wave of Frostpeak 3; code-built stand-in model, enemy card, dive-in and ice-shatter death (GAME_DESIGN.md)
- [x] 3. General pass: every level played by the bot and shot (`tools/tour_scene.tscn`), visual bugs fixed (houses vs. plots, houses vs. houses and trees, toast text on snow), balance report run, Ashen 1/2 made harder and Greenvale 3 easier in level data only

## Next session (prepared 2026-11-14)

- iPhone: `export_presets.cfg` (iOS, `com.timurnado.towerward`, Xcode project only) and `codemagic.yaml` (`ios-testflight`) are in the repo; owner steps in `docs/TESTFLIGHT.md`. Never built yet.

### Work plan of 2026-11-17 (first phone playtest; GPU machine; resume from the first unchecked item)

Owner's notes from TestFlight build 4 on an iPhone: menu scrolling did not work (fixed in the cloud: `TouchScroll`), only two towers at the start (to do here, item 0), taps sometimes picked the wrong cell (fixed: `tools/pick_check`), occasional freezes and stutters, enemies do not look good, the look can be better.

- [x] 0. Four towers from the first level: Archer, Cannon, Frost and Ballista on every meadow, Arcane and Venom unlocked on the next levels (one per level). The meadows' waves were tuned for two towers, so re-tune them (level data only: waves, start gold) until `test_balance` (mixed beats every single type; unlock order: first level offers four towers including those) and `test_open_field` (meadows won by the bot, lost without defence) pass. Tried in the cloud: with all six on Meadow 3 single Venom/Arcane beat the best mix, and Greenvale 1 with five towers was lost by the bot without abilities.
  Done 2026-11-18: meadows offer Archer, Cannon, Frost, Ballista; Greenvale 1 adds Arcane, Greenvale 2 Venom. Re-tuned in level data: Meadow 3 harpies in waves 6/8/10 and start gold 330 → 380 (Cannon only had beaten every mix); Greenvale 1 first Dark Shamans and Cursed Beasts, start gold 320 → 380 (Arcane/Prism only had scored 35 vs mix 17); Greenvale 3 two more harpy groups (Venom only had tied the mix). `test_bot_wins_a_level_with_every_branch` now keeps the branch's tower in the bot's eight (Ballista was the ninth pick). Full suite: 111 tests pass.
- [x] 1. Stutters: profile a whole meadow and a road level on this GPU with the frame-time tool; find hitches over 33 ms. Likely first-use shader/pipeline compiles of effects, projectiles and enemy materials, and per-shot allocations (CPUParticles, tweens, materials). Fix: warm every material, mesh and particle type once off-screen during the level load (behind the loading screen), pool or reuse particle emitters, avoid per-event `new()` in the hot path. Measure before/after (worst frame, 99th percentile) and write it in TECH.md.
  Done 2026-11-18 (`tools/hitch.tscn`, TECH.md "Stutters"): warm-up behind a curtain at battle start, `TowerKit` bakes each look once, cheaper maze preview. Greenvale 1 worst frame 159 → 21 ms (7 → 0 frames over 33 ms), Meadow 2 187 → 38 ms (42 → 5, none over 50 ms); Ashen 3 and Frostpeak 3 none over 33 ms. Also fixed: an empty meadow cell in front of a tower could not be tapped (the tower body won), which failed 5 checks in `tools/meadow_scene`. `tools/pick_check` passed 3 of 4 runs (one run 25/26: timing-dependent).
- [x] 2. Enemies: convert the eight solo concepts `art/concepts/enemies/<id>_solo.png` with TripoSR into `assets/models/enemies/<id>.glb` plus their LODs (keep the old ones in `art/models_raw/enemies/` for comparison). Then the Ancient Dragon from `ancient_dragon.png` (wings code-drawn if TripoSR melts them). Check brightness per model so each reads clearly on grass, ash and snow from the game camera; keep the weapons that still melt as code-drawn parts.
  Done 2026-11-18 (second run, TripoSR alone, one model per command, no memory trouble; ~20 s each on the RTX 4060): all nine renewed from `<id>_solo.png` (goblin runner, goblin archer, orc guard, dark shaman, harpy, siege brute, cursed beast, warlord) and the Ancient Dragon from `ancient_dragon.png`; none kept old. Raw 6k files `art/models_raw/enemies/<id>_solo.glb` next to the old ones; game copies 1500/375 triangles (warlord and dragon 3000/750, beast LOD 520 to keep its crystal tips). Every weapon now comes out of TripoSR whole (goblin knife and bow, orc sword and shield, shaman staff, brute tower shield, warlord axe), so the code-drawn weapons are gone (`UnitModels._add_weapons` is empty, kept for later). The dragon's wings did not melt: no code wings; the code dragon stays only as the fallback. Warlord with `--tilt 8` (auto 22° laid him back). Beast and dragon were drawn in three-quarter view: `GLB_YAW` 63°. Dragon 4.4 m (wings raised, so it needs the height to stay a boss); breath starts at its new jaws. Brightness ratios re-measured (`tools/gen3d/concept_ratio.py`). Cursed Beast: the new model is dark fur with magenta crystals and no longer reads white on grass, ash or snow, so no per-biome change was needed. Shots on each biome from the game angle: `docs/screenshots/56–58_enemies_*` (`tools/preview_units.tscn -- biome=ashen cam=top`). Seen: the small goblins are low-contrast on Ashen's brown ash (a job for item 3). `tools/dragon_scene` 6/6. Crowd test (150 extra enemies of every type): Greenvale 6 108 draws / 629k, Ashen 2 104 / 438k, Frostpeak 2 110–123 draws / 460–530k (varies run to run with the effects on screen; one run over the 120-draw line).
- [ ] 3. Look: a pass on a real GPU over a meadow, a road level, Ashen and Frostpeak: colour grading, contrast and saturation, shadow softness, foliage colour variety, ground texture tiling at the widest zoom, water. Before/after screenshots; keep the phone budget (draws < 120, triangles < 700k on medium).
  Partly done 2026-11-18: colour grading per biome (`grade` in `WorldBuilder.BIOMES`: Greenvale less yellow and more contrast, Ashen brighter (+12 %, ambient 0.5 → 0.58), Frostpeak more contrast and colour); before/after in `docs/screenshots/53–55_grade_*`; budget held (68–83 draws, ≤ 502k triangles on medium). Not done: shadow softness, foliage colour variety, ground tiling at the widest zoom, water. Seen in the shots: Cursed Beasts read almost white on grass and ash (a model-brightness job for item 2).
- [ ] 4. TestFlight: when 1–3 are pushed, tell the owner to start `iOS → TestFlight` in Codemagic (about 4 min); Codemagic is not reachable from here.

### Work plan of 2026-11-19 (owner's phone notes, seven items; resume from the first unchecked item)

- [x] 1. Tower panel always opens and stays whole (39ed788)
- [x] 2. Enemies walk the previewed line: one fork rule (`FlowField.next_cell`) for the preview, new enemies and rerouted ones; every enemy starts from the spawn cell the preview draws from; one line per entrance. Tests in `test_open_field.gd` (even fork, mid-wave reroute, two entrances). Meadow 2 and 3 re-tuned in level data for `test_balance`.
- [x] 3. Map rotation: two-finger twist, Q / E, right-button drag; compass button back to north. `tools/pick_check.tscn` covers twist, keys, tower and cell picking and the walk preview in a turned view (22 / 22).
- [x] 4. Ability tour on the first meadow: one balloon per ability (what, when, recharge), Next / Skip, saved once (`seen_hints.abilities`), EN + TR. `tests/test_ability_tour.gd`, `tools/ability_tour_check.tscn` (23 / 23).
- [x] 5. Credits: no AI tool names on screen, licences kept (`tests/test_credits.gd`); `ASSET_REGISTER.md` untouched.
- [x] 6. Towers: more detail and a visible step per tier (archers with bows, shields, merlons, machicolations, icicles, rune stones, barrels, lanterns); no new materials. Medium: draws unchanged (64–89), +13–20k triangles (≤ 548k). `docs/screenshots/59–61_towers_*`.
- [x] 7. Enemies: per-model colour grade toward the concepts (saturation, contrast, steel lifted), Cursed Beast darker; `tests/test_unit_grade.gd`; `docs/screenshots/62–63_enemies_*`. TripoSR not re-run. Not done: bigger weapons and helmets. They are part of the generated meshes, so making them bigger means new models or code-drawn parts (`UnitModels._add_weapons`). Siege Brute armour still looks patchy up close.

### Hunyuan3D-2mini enemy models (owner's request, 2026-11-19; resume from the first unchecked item)

Rule (owner): Hunyuan models never replace the TripoSR ones. They live in `assets/units_hunyuan/`, and one project setting, `towerward/models/hunyuan_enemies`, turns them on. It stays **off** until the store decision is made. Licence: not for the EU, the UK or South Korea (`docs/ASSET_REGISTER.md`). **Owner:** before shipping a build to every store, add `assets/units_hunyuan/*` to the export's `exclude_filter`.

- [x] 1. Setup in `C:\gen3d\hunyuan` (separate venv, shape model only; the paint model cannot be built here, see `tools/gen3d/README.md`). It needed a reboot first: a leaking Windows Storage Service held the 8 GB page file.
- [x] 2. Orc Guard trial: clearly better than TripoSR (real armour plates, helmet, belt, legs; colours projected from the concept). `docs/screenshots/64_orc_guard_triposr_vs_hunyuan.png`, `tests/test_hunyuan_models.gd`.
- [x] 3. The other eleven, one by one. Done: goblin_runner (better: sharper body, straps, hair), goblin_archer (truer to the concept: dark leather hood and vest, bow and quiver; TripoSR had a pale hood), dark_shaman (cleaner, no speckle), harpy (feathered wing tips, crest), siege_brute (clean plates, spiked pauldrons, riveted shield: fixes the patchy armour), cursed_beast (real head and snout, sharp crystals; Hunyuan made it side-on, `HY_YAW` 90), warlord (crowned helmet, spiked pauldrons, clean axe and halberd), stone_troll (fingers, shoulders; brightness kept down, it was too white). `docs/screenshots/65–67_*`. ancient_dragon (big clean symmetric wings, faces +Z; wing beat checked). **Kept on TripoSR:** cinder_spawn (Hunyuan put a ground plate under it and it reads smaller), cinder_colossus (almost the same shape, less lava). `docs/screenshots/68_*`. Nothing was drawn in code any more, so no weapon shows twice; walk and wing beat checked with `preview_units phase=`; biome brightness per model in `UnitModels.HY_RATIO`.

### Work plan of 2026-11-20 (owner's phone notes after build with the map turn; resume from the first unchecked item)
- [x] Menu background stutter: the menu orbit set `yaw_deg` while the camera eased back to its own heading (added with map turning), so every ~14 s the view jumped up to 17.6° in one frame. `StrategyCamera.snap_yaw()`; measured by `tools/menu_orbit_check.tscn` (done in the cloud session)
- [x] Codex page in the main menu: towers with tiers and specialisations (damage, shots/s, range, cost, special), enemies with portrait, numbers, what they do and the counter (`tests/test_codex.gd`, `docs/screenshots/72-73`) (done in the cloud session)
- [x] 1. (2026-11-27, RTX 4060: all 16 levels and the menu measured before/after, see TECH.md "Stutter pass of 2026-11-27". Every frame over 33 ms was GDScript on a tap, no compiles; panel reopens a frame after build/upgrade, shared style boxes, pooled lights/beams/texts, particle budget per preset, one shadow split on medium, no unit shadows for over-budget crowds; menu backdrop 546k → 404k triangles. Left over 33 ms: only the bot's several-taps-in-one-frame. Not done: why the build menu costs ~8 ms through `Battle.select_slot` but 2–3 ms step by step (time box). Also checked: type rim and tier bands toned down, `docs/screenshots/77-79`. Found, not mine: `tools/flow.tscn` fails at "level select lists the Greenvale road levels" on the code before this pass too) In-battle stutters and heavy spots (GPU machine): run `tools/hitch.tscn` on every level at the phone's medium preset; find frames > 33 ms and their cause (particles, death effects, projectile spawning, shadows, path preview, UI rebuilds). Pool projectiles and effects, cap simultaneous particles, lower shadow cost on medium. Write before/after in TECH.md
- [x] 2. (cloud, 2026-11-27: towers grow 16 % / 32 % taller per tier (`TowerKit.TIER_SCALE`, widening 5 % / 10 %), a bronze band round the foot at tier 2 and a gold band with studs at tier 3 (`_tier_band`), a golden ring, sparks, flash and ▲ on upgrade; `docs/screenshots/75-76`) Upgrades visible at a glance: each tier changes the tower's silhouette (height, extra floor/roof, banners, bigger weapon, glow for branch towers), plus a short upgrade burst; before/after screenshot from the game camera
- [x] 3. (cloud, 2026-11-27: `UnitModels.READ_SCALE` draws goblins ×1.4, spawn ×1.35, harpy ×1.25, orc/shaman/beast ×1.15–1.2; `UnitModels.ACCENT` per type in `unit.gdshader`: a 14 % colour wash and a soft rim in that colour; `docs/screenshots/74`. Check on a real GPU that the rim is not too strong) Enemies tell apart at game zoom: larger on screen (scale per type, keep hit radius), distinct colour per type (team-colour cloth/accents), a soft outline or rim light, and a size/shape that reads (runner small and quick, troll big, brute wide); screenshot from the game camera in all three biomes
