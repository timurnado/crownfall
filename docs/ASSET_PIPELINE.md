# Art and audio pipeline

## Principle

Gameplay never depends on a specific asset. Towers, units and structures are looked up by data id, and today they are **blockouts built in code** (`TowerModels`, `UnitModels`, `WorldBuilder`) with real PBR materials. Final assets replace them one id at a time.

## Environment (in engine now)

- Terrain: procedural heightfield per level, 6-layer splat shader (grass, forest floor, rock by slope, cobble road, dirt shoulder, river pebbles) with macro variation. CC0 1k PBR textures.
- Water: one plane, scrolling normal ripples, no screen reads (mobile-safe).
- Vegetation: MultiMesh trees built from alpha-tested leaf cards using scanned leaf/twig atlases; crown-outward normals; wind in the vertex shader.
- Structures (`src/world/structures.gd`) and towers (`src/battle/tower_kit.gd`) are modelled in code after the concept art: lathe profiles, extruded outlines (arches), roof slabs with slope-following UVs (`MeshKit.pbr_uv`), triplanar stone/wood elsewhere. About 12k triangles for the castle, under 1.3k for the bridge and each house, 1–5k per tower.

## Characters, towers, props: 2D concept → 3D game asset

1. **Concept** (OpenArt): orthographic-ish front/side/back sheets per tower tier and per enemy, one style prompt shared by all (realistic medieval materials, muted palette, no cartoon proportions). Approved sheets go to `art/concepts/` with the prompt saved next to them.
2. **Base mesh**: image-to-3D. First choice is the open-source TripoSR (MIT, runs on CPU), set up in `tools/gen3d/`; it runs on the owner's RTX 4060 (~15 s per object) and has produced first-pass meshes for all six towers in `assets/models/towers/` (see ROADMAP). Higher-quality open models (Hunyuan3D-2, TRELLIS) need a GPU with 12–16 GB VRAM; paid services (Tripo, Meshy, Rodin) need approval. Hard-surface towers can alternatively be modelled procedurally/in Blender from the sheet, which gives cleaner topology.
3. **Cleanup** (Blender, scriptable headless via `bpy`): retopology/decimation to budget, UV unwrap, bake high→low normal + AO, 1k (units) / 2k atlas (tower set) textures, pivot at ground centre, +Z forward, metres.
4. **Rig + animation**: today the generated enemies are static meshes animated procedurally in
   `src/battle/unit.gdshader`: legs swing about the hip (left/right in opposite phase, diagonal pairs for
   the cursed beast), arms counter-swing, the body bobs and rolls, harpy wings flap. Per-model hip height,
   arm reach and swing are in `UnitModels.GAIT`, measured from the meshes. The gait phase follows the
   distance actually walked, so slows, freezes and game speed show in the legs.
   Thin held items (spear, staff, bow, knife, axe) melt in image-to-3D, so they are cut away by
   decimation and drawn in code instead (`UnitModels._add_weapons`), baked into the same mesh; vertex
   alpha 0.5 marks them rigid with the arm, 0 also makes them glow (the shaman's orb). Later, for hero quality:
   humanoids on one shared skeleton (walk, attack/cast, hit, death); creatures get their own. Auto-rig (Mixamo for humanoids, licence allows games) then cleanup. Towers animate procedurally in engine (turret yaw, recoil).
5. **LODs**: LOD0/LOD1/LOD2 at 100/50/20 %; Godot auto-LOD on import is acceptable for props.
6. **Import**: glTF 2.0 (`.glb`) into `assets/models/<kind>/<id>.glb`, ASTC textures, no embedded lights/cameras. Colliders are not needed (picking is analytic).

Budgets: unit 3–6k tris (boss 12k), tower 4–8k, prop ≤ 2k, one material per asset where possible.

## Audio

- SFX and ambience: ElevenLabs Sound Effects API (commercial use requires a paid plan; generated while subscribed). Files land in `assets/audio/sfx/<event>.ogg`; `Sfx.play(name)` already maps every gameplay event to a name and stays silent if a file is missing.
- Event names in use: `build upgrade sell shot_arrow shot_bolt shot_shell shot_frost shot_beam shot_vial hit_shell death leak wave_start wave_clear boss victory defeat meteor meteor_impact frost_nova barrier ui_tap error`.
- Voice: sparse. Wave/boss announcements only.
- Mix targets: SFX peaks −6 dBFS, ambience −20 LUFS, shots duck by −6 dB (already applied in code).

## Provenance

Every external or generated file is listed in `docs/ASSET_REGISTER.md` (source, author, licence, date, what we changed). Nothing enters `assets/` without a row.
