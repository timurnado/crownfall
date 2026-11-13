# Roadmap, status and risks

## Status (2026-11-12)

| Phase | State |
|---|---|
| 0 Research + design | Done: `TECH.md`, `GAME_DESIGN.md`, `ASSET_PIPELINE.md`, this file |
| 1 Foundation | Done: project, data layer, sim, save, input, camera, tests, tooling. Not done: device export presets + Codemagic workflow |
| 2 Vertical slice (Greenvale 1) | Playable end to end on desktop/software renderer: 6 towers, 8 enemies + boss, 10 waves, abilities, upgrades, sell, targeting modes, HUD, save; main menu with campaign, settings (sound, music, language, graphics quality, reset) and credits; menu, battle and boss music; build menu with tower names and prices, hit flash and topple deaths, result screen with stats, confirm before leaving or restarting; new-enemy cards with a turning 3D portrait, what it does and what counters it; first-play hints (tap a plot, build, start, upgrade, flyers, abilities, boss) that show once and close when done. Towers are hand-modelled in code after the concept sheet (`TowerKit`) with the world's PBR materials; castle, bridge and village houses are hand-modelled (`Structures`); camera glides after a swipe and double tap zooms toward a point; chimney smoke and circling birds (`Ambient`); trees are procedural with branches and leaf-card clusters (`Trees`); eight enemies use generated 3D models (TripoSR, static, moved by procedural bob and sway), the stone troll keeps its code model until a solo concept is converted; 23 generated sound effects + ambience are wired in but have not been listened to or mixed by a human; never run on a phone |
| 3 Core game | Started: Greenvale levels 2 (Millbrook Ford, 12 waves) and 3 (Thornwood Pass, two roads, 14 waves); levels unlock in order; every level is proven winnable (auto-plan bot with abilities) and losable in the tests |
| 4–5 | Not started |

## Next milestones

1. **Device build**: export presets, Codemagic workflows (iOS TestFlight, Android/Huawei APK), first run on real phones. Measure fps, memory, load time; tune camera and touch feel on device.
2. **Audio pass**: listen to and replace weak takes of the generated SFX, add music, mix on device.
3. **Art pass 1**: towers done. TripoSR bodies were tried first (`TowerModels.use_glb`) but read as soft, low-detail blobs, so the six towers are now modelled in code after the concept sheet (`src/battle/tower_kit.gd`): crisp silhouettes, real stone/slate/wood/copper, aiming heads, tier growth and banners. Next: enemies (crop `art/concepts/enemies_lineup.jpg`, generate on the GPU machine, then rig/animate: TripoSR meshes are static, so walk cycles need an auto-rig step or procedural bobbing as today). Structures done (`src/world/structures.gd`): castle with battered curtain walls, crenellations, conical slate roofs, gatehouse with arch, portcullis and machicolations, keep with bartizans; three-arch rubble bridge with dressed arch rings and cutwaters; three house types (thatched stone cottage, jettied timber-framed house with tile roof, thatched barn) facing the road. Trees done (`src/world/trees.gd`): branching trunks with leaf clusters at the tips, conifers with whorls of dense needle sprays, edge-on cards faded in the shader, instances chunked for culling. Possible later: LOD impostors for far zoom.
4. **Feel pass**: human playtests of Greenvale 1, rebalance.
5. Phase 3 content: Greenvale levels 4–6, tower unlock order, permanent progression.

## Risk register

| # | Risk | Impact | Mitigation |
|---|---|---|---|
| 1 | "Realistic 3D" quality bar vs. what generated/blockout assets deliver | High | Environment first (done to a reasonable level); characters via concept → 3D → Blender cleanup; budget for a human 3D artist pass on hero assets if AI output is not good enough |
| 2 | Never tested on a phone: performance of alpha-tested foliage and 2048 shadows on mid-range Mali/Adreno | High | Device build is the next milestone; budgets in `TECH.md`; quality tiers (shadow size, tree count) are one-line changes in `WorldBuilder.BIOMES` |
| 3 | No maintained Godot 4 plugin for Huawei HMS IAP/Ads | Medium | Write a small Android plugin (AAR) ourselves; HMS Maven repo is already reachable in the build environment; ship AppGallery first without ads/IAP if needed |
| 4 | iOS build needs macOS + signing | Medium | Codemagic macOS machine (already used by the owner), Godot exports the Xcode project headless |
| 5 | Balance verified only by a simple bot | Medium | Bot proves winnable without abilities and lost without defence; Ballista-only and Arcane-only still scrape a 1-star win, needs human playtest and tuning |
| 6 | Units are small at the widest zoom on a phone screen | Medium | Units drawn at 1.6× true scale, health bars, default zoom closer than max; re-evaluate on device (map size is data) |
| 7 | Engine built-in triplanar material rendered unlit with shadows in this setup | Low | Replaced by our own `triplanar.gdshader`; avoid `uv1_triplanar` |
| 8 | AI-asset licensing (OpenArt, ElevenLabs, image-to-3D tools) | Medium | Only paid-plan outputs with commercial rights; every file logged in `ASSET_REGISTER.md` |

## Decisions that need the owner

- Approve a paid image-to-3D tool (or a freelance 3D artist) for characters and towers.
- Bundle ids / app names for App Store and AppGallery before the first device build.
