# TOWERWARD: The Last Bastion

Fantasy tower defense for iOS, Android and Huawei AppGallery. *Build. Defend. Survive.*

Engine: **Godot 4.7** (GDScript, Mobile renderer). Everything is text: scenes, scripts, JSON data.

## Run

```bash
godot --path .                       # play (desktop; mouse = touch)
tools/check.sh                       # import, compile every script, run all tests
godot --headless --path . -s tools/balance_report.gd     # how scripted strategies fare per level
tools/shot.sh res://tools/demo.tscn -- out=/tmp/shots    # automated play-through + screenshots (software GL/Vulkan)
```

## Layout

| Path | What |
|---|---|
| `data/` | All balance and content: towers, enemies, abilities, economy, campaign, levels, locale (EN/TR) |
| `src/sim/` | Deterministic battle rules. No nodes, no rendering. Fully unit-tested |
| `src/core/` | Data loading + validation, save file, autoload (`Game`), sound player |
| `src/world/` | Terrain field, world builder (terrain, water, forest, castle, bridge), shaders, mesh kit |
| `src/battle/` | Battle controller, view (units, projectiles, FX), camera, input, blockout models |
| `src/ui/` | HUD, menu, UI kit, vector icons |
| `tests/` | Headless tests + balance bot |
| `tools/` | Checks, balance report, world preview, automated demo |
| `docs/` | Design, tech, asset pipeline, roadmap and risks |

Start with `docs/TECH.md` and `docs/GAME_DESIGN.md`. Current status and open risks: `docs/ROADMAP.md`.
