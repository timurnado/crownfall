# Image → 3D with TripoSR (open source, GPU or CPU)

Used to turn approved concept images (`art/concepts/`) into first-pass game meshes.

- Code: github.com/VAST-AI-Research/TripoSR (MIT). Weights: huggingface.co/stabilityai/TripoSR (MIT).
- Speed: ~15 s per object on an RTX 4060 (8 GB, uses well under 8 GB), 1–2 minutes on 4 CPU cores.
  Quality is "good blockout", not hero asset: one image in, so the back is guessed, detail is soft,
  thin parts (ballista arms, the cannon barrel) melt or vanish, colours are per-vertex.

## Setup (once, outside the repo)

Windows + NVIDIA GPU (used on the owner's machine, Git Bash, installed in `C:\gen3d`):

```bash
mkdir -p /c/gen3d/weights && cd /c/gen3d
git clone --depth 1 https://github.com/VAST-AI-Research/TripoSR TripoSR
py -3.11 -m venv venv
./venv/Scripts/python -m pip install torch torchvision --index-url https://download.pytorch.org/whl/cu124
./venv/Scripts/python -m pip install omegaconf einops transformers==4.35.0 trimesh rembg onnxruntime \
    huggingface-hub xatlas PyMCubes fast-simplification "numpy<2" pillow scipy
cd weights
curl -LO https://huggingface.co/stabilityai/TripoSR/resolve/main/model.ckpt
curl -LO https://huggingface.co/stabilityai/TripoSR/resolve/main/config.yaml
cd ../TripoSR && git apply /path/to/repo/tools/gen3d/triposr_cpu.patch
```

Linux/CPU: same packages with the CPU torch wheel, e.g. in `/opt/gen3d`.

`tsr/models/isosurface.py` imports `torchmcubes` (needs a CUDA/C++ build). `triposr_cpu.patch` swaps it
for PyMCubes. Only marching cubes runs on the CPU (a second or two); the network runs on the GPU.

## Run

```bash
python tools/gen3d/crop_lineup.py      # towers_lineup.jpg -> art/concepts/towers/<id>.png
python tools/gen3d/image_to_glb.py --triposr /c/gen3d/TripoSR --weights /c/gen3d/weights \
    --height 7.5 --faces 6000 art/concepts/towers/archer.png assets/models/towers/archer.glb
```

`--device` defaults to `cuda` when available. The concept art is drawn from ~25° above, which makes TripoSR
lean the model toward the viewer. The script tips it back upright and picks the angle that gives the
smallest footprint (it printed 22–29° for five towers and 10° for frost). Override with `--tilt <deg>`.

Heights used for the towers (matching the blockouts): archer 7.5, ballista 4.5, cannon 4.2, frost 8,
arcane 8.5, venom 7 metres.

## After generation

- Raw TripoSR output is kept in `art/models_raw/towers/` (not imported by Godot).
- Thin parts melt, so the game draws them in code and the melted tops are cut off:

```bash
python tools/gen3d/trim_top.py art/models_raw/towers/ballista.glb assets/models/towers/ballista.glb 0.52
python tools/gen3d/trim_top.py art/models_raw/towers/cannon.glb   assets/models/towers/cannon.glb   0.9
python tools/gen3d/trim_top.py art/models_raw/towers/venom.glb    assets/models/towers/venom.glb    0.88
```

- Towers in the game are now built by `TowerKit` (code). With `TowerModels.use_glb = true`, `TowerModels` uses a GLB as the tower body when it exists (footprint capped at 3.1 m, tiers scale 1.0/1.08/1.16,
  vertex colours brightened ×1.55) and adds the rotating ballista/cannon heads, the venom cauldron and tier banners.
- Check the result: `tools/shot.sh res://tools/preview_towers.tscn -- out=/tmp/towers.png tiers=3 glb=1` (`cam=near ids=archer,cannon` for a close-up)

## Enemies

```bash
python tools/gen3d/crop_enemies.py     # enemies_lineup.jpg -> art/concepts/enemies/<id>.png
for p in goblin_runner:1.25 goblin_archer:1.3 orc_guard:2.0 dark_shaman:1.9 harpy:1.6 \
         siege_brute:2.7 stone_troll:3.2 cursed_beast:1.7 warlord:3.5; do
  python tools/gen3d/image_to_glb.py --triposr /c/gen3d/TripoSR --weights /c/gen3d/weights \
      --height ${p##*:} --faces 6000 art/concepts/enemies/${p%%:*}.png art/models_raw/enemies/${p%%:*}.glb
done
```

Heights are the blockout heights from `UnitModels.HEIGHT`. Output is in `art/models_raw/enemies/` and is
not used by the game yet. Preview: `docs/screenshots/20_enemies_triposr.png` (front, 3/4, side, back).

- Figures overlap in the lineup, and background removal keeps whatever touches them. `crop_enemies.py`
  paints the worst overlaps out before conversion: the harpy's wing next to the siege brute and the
  cursed beast (erased for the troll and warlord, kept alone for the beast itself).
- Good blockouts: goblin runner, goblin archer, orc guard, dark shaman, siege brute.
- Usable with flaws: harpy (background removal ate most of the left wing), cursed beast (a lump of the
  troll's foot under its head), warlord (a scrap of the beast's tail at his feet).
- Thin weapons melt or vanish (orc spear, shaman staff, goblin bow), as with the towers.
- **Stone troll is not usable:** the beast stands in front of its legs, so the input has no legs and
  TripoSR returns a legless torso. It needs its own full-body concept image.

## Stone troll

The lineup crop of the troll overlapped other figures, so it was made from a solo concept,
`art/concepts/enemies/stone_troll_solo.png` (full body, plain background; auto tilt 0):

```bash
python tools/gen3d/image_to_glb.py --triposr /c/gen3d/TripoSR --weights /c/gen3d/weights --height 3.2     --faces 6000 art/concepts/enemies/stone_troll_solo.png art/models_raw/enemies/stone_troll_solo.glb
cp art/models_raw/enemies/stone_troll_solo.glb assets/models/enemies/stone_troll.glb
```

Clean result: both legs, both arms, fists. Its light grey stone comes out almost white in game
under `UnitModels.BODY_BRIGHTNESS` (1.9), which suits the darker models.

## Game copies of the enemies (decimated)

`assets/models/enemies/*.glb` are the raw TripoSR files cut to 1500 triangles (warlord 3000), because up to
150 enemies are on screen and each is drawn twice (shadow pass). Raw 6k files stay in `art/models_raw/enemies/`.

```bash
for i in goblin_runner goblin_archer orc_guard dark_shaman harpy siege_brute cursed_beast; do
  python tools/gen3d/decimate_glb.py art/models_raw/enemies/$i.glb assets/models/enemies/$i.glb 1500; done
python tools/gen3d/decimate_glb.py art/models_raw/enemies/stone_troll_solo.glb assets/models/enemies/stone_troll.glb 1500
python tools/gen3d/decimate_glb.py art/models_raw/enemies/warlord.glb assets/models/enemies/warlord.glb 3000
```

Brightness per model (`UnitModels.CONCEPT_RATIO`) is concept-art luminance / mean vertex-colour luminance;
re-measure it if a model is regenerated. The walk is procedural (`unit.gdshader`, `UnitModels.GAIT`).
Weapons TripoSR melts (spear, staff, bow, axe) are drawn in code (`UnitModels._add_weapons`); hand
positions there are measured on the current meshes, so re-check them after regenerating a model.

## Cinder Colossus and Cinder Spawn

Solo concepts (owner, plain background). The spawn is a four-legged hound drawn side-on, so it gets
`GLB_YAW -90` and the four-legged gait. The lava is marked after decimation so both detail levels glow:

```bash
python tools/gen3d/image_to_glb.py ... --height 4.4 --faces 6000 art/concepts/enemies/cinder_colossus.png art/models_raw/enemies/cinder_colossus.glb
python tools/gen3d/image_to_glb.py ... --height 1.0 --faces 6000 art/concepts/enemies/cinder_spawn.png art/models_raw/enemies/cinder_spawn.glb
python tools/gen3d/decimate_glb.py art/models_raw/enemies/cinder_colossus.glb assets/models/enemies/cinder_colossus.glb 3000
python tools/gen3d/decimate_glb.py art/models_raw/enemies/cinder_colossus.glb assets/models/enemies/lod/cinder_colossus.glb 750
python tools/gen3d/decimate_glb.py art/models_raw/enemies/cinder_spawn.glb assets/models/enemies/cinder_spawn.glb 1500
python tools/gen3d/decimate_glb.py art/models_raw/enemies/cinder_spawn.glb assets/models/enemies/lod/cinder_spawn.glb 375
for f in assets/models/enemies/cinder_*.glb assets/models/enemies/lod/cinder_*.glb; do python tools/gen3d/mark_glow.py $f; done
```

Auto tilt: 0° (colossus), 15° (spawn). `mark_glow.py` gives orange vertices alpha 0.85 (glowing body in
`unit.gdshader`) and pushes them toward lava orange; about 6 % of the colossus and 19 % of the spawn glow.
Brightness ratios (concept / vertex luminance): colossus 1.70, spawn 1.46.

## Enemies from solo concepts (2026-11-18)

The owner's solo concepts (`art/concepts/enemies/<id>_solo.png`, plain background, full body) replaced the
lineup crops. Run TripoSR alone (no Godot test run alongside: both together ran the machine out of memory),
one model per command:

```bash
for p in goblin_runner:1.25 goblin_archer:1.3 orc_guard:2.0 dark_shaman:1.9 harpy:1.6 siege_brute:2.7 cursed_beast:1.7; do
  python tools/gen3d/image_to_glb.py --triposr /c/gen3d/TripoSR --weights /c/gen3d/weights --height ${p##*:} --faces 6000 \
      --save-input /tmp/${p%%:*}_in.png art/concepts/enemies/${p%%:*}_solo.png art/models_raw/enemies/${p%%:*}_solo.glb
done
python tools/gen3d/image_to_glb.py ... --height 3.5 --faces 6000 --tilt 8 art/concepts/enemies/warlord_solo.png art/models_raw/enemies/warlord_solo.glb
python tools/gen3d/image_to_glb.py ... --height 2.4 --faces 8000 art/concepts/enemies/ancient_dragon.png art/models_raw/enemies/ancient_dragon.glb
# game copies: 1500 / 375 (beast LOD 520), warlord and dragon 3000 / 750
python tools/gen3d/decimate_glb.py art/models_raw/enemies/<id>_solo.glb assets/models/enemies/<id>.glb 1500
python tools/gen3d/decimate_glb.py art/models_raw/enemies/<id>_solo.glb assets/models/enemies/lod/<id>.glb 375
python tools/gen3d/concept_ratio.py /tmp/<id>_in.png assets/models/enemies/<id>.glb   # -> UnitModels.CONCEPT_RATIO
```

- All clean; every weapon survives (knife, bow, sword and shield, staff, tower shield, great axe), so nothing is
  drawn in code any more. The dragon's wings survive too.
- Warlord: auto tilt (22°) laid him back because of the flaring cape; `--tilt 8` stands him upright.
- Beast and dragon are drawn in three-quarter view: their body axis is 63° off +Z (`UnitModels.GLB_YAW`).
- The dragon's model height is 4.4 m in game (`UnitModels.HEIGHT`): its wings are raised, so at the old 2.4 m it
  was smaller than a troll.
- Old lineup-crop models stay in `art/models_raw/enemies/<id>.glb` for comparison.
- Check: `tools/shot.sh res://tools/preview_units.tscn -- out=/tmp/u.png biome=ashen cam=top` (each biome's ground
  and light, from about the game camera's angle).

## Hunyuan3D-2mini (2026-11-19, optional model set)

Tencent Hunyuan3D-2mini shape model, **Tencent Hunyuan 3D 2.0 Community License**: not valid in the EU, the UK or
South Korea, outputs included (see `docs/ASSET_REGISTER.md`). So its models live in `assets/units_hunyuan/`
(+ `lod/`), next to the TripoSR ones, and the game draws them only with the project setting
`towerward/models/hunyuan_enemies = true` (default false; `UnitModels.use_hunyuan`, `set_hunyuan()`). An enemy
without a Hunyuan file keeps its TripoSR model. A build for every store should also leave the folder out of the
export (`exclude_filter`), since shipping the files counts as distributing them.

Setup (outside the repo, separate venv, nothing from TripoSR touched):

```bash
mkdir -p /c/gen3d/hunyuan && cd /c/gen3d/hunyuan
git clone --depth 1 https://github.com/Tencent-Hunyuan/Hunyuan3D-2.git
py -3.11 -m venv venv
./venv/Scripts/pip install torch==2.6.0 torchvision==0.21.0 --index-url https://download.pytorch.org/whl/cu124
./venv/Scripts/pip install "transformers==4.48.3" "diffusers==0.32.2" einops opencv-python numpy omegaconf tqdm \
    trimesh pymeshlab pygltflib xatlas accelerate rembg onnxruntime huggingface_hub fast-simplification scipy pyyaml
cd Hunyuan3D-2 && ../venv/Scripts/pip install -e . --no-deps && cd ..
HF_HOME=/c/gen3d/hunyuan/hf ./venv/Scripts/python -c "from huggingface_hub import snapshot_download as d; \
  d('tencent/Hunyuan3D-2mini', allow_patterns=['hunyuan3d-dit-v2-mini/config.yaml','hunyuan3d-dit-v2-mini/model.fp16.safetensors'])"
D=$(ls -d hf/hub/models--tencent--Hunyuan3D-2mini/snapshots/*/hunyuan3d-dit-v2-mini)
./venv/Scripts/python /path/to/repo/tools/gen3d/split_safetensors.py $D/model.fp16.safetensors mini_split && cp $D/config.yaml mini_split/
```

- transformers 5.x renamed DINOv2's attention weights, so the checkpoint does not load: keep 4.48.
- The paint (texture) model needs `custom_rasterizer`, a CUDA/C++ extension; without Visual Studio C++ and the CUDA
  toolkit it cannot be built, so colour comes from the concept image instead (`hunyuan_color.py`).
- The stock loader (`from_pretrained` + `enable_model_cpu_offload`) fails: the shape pipeline lacks the
  `components` attribute accelerate's offload needs, and with the whole model resident the 8 GB card spilled into
  shared memory (41 s per step). `--split` runs the image encoder and the DiT+VAE in separate processes, weights
  read straight onto the GPU: 70–80 s per model, peak 2.4 GB VRAM.
- rembg ≥ 2.0.6x defaults to BRIA RMBG-2.0 (CC BY-NC); the scripts ask for `u2net` (Apache-2.0) explicitly.

Per enemy (one command each, no Godot or tests running alongside):

```bash
HF_HOME=/c/gen3d/hunyuan/hf /c/gen3d/hunyuan/venv/Scripts/python tools/gen3d/hunyuan_shape.py \
    --repo /c/gen3d/hunyuan/Hunyuan3D-2 --split /c/gen3d/hunyuan/mini_split \
    art/concepts/enemies/<id>_solo.png /c/gen3d/hunyuan/out/<id>.glb          # raw, ~650k tris, stays outside the repo
/c/gen3d/hunyuan/venv/Scripts/python tools/gen3d/hunyuan_color.py /c/gen3d/hunyuan/out/<id>.glb \
    art/models_raw/enemies/<id>_hy.glb --height <HEIGHT>                     # coloured, 6k tris
/c/gen3d/hunyuan/venv/Scripts/python tools/gen3d/decimate_glb.py art/models_raw/enemies/<id>_hy.glb assets/units_hunyuan/<id>.glb 1500
/c/gen3d/hunyuan/venv/Scripts/python tools/gen3d/decimate_glb.py art/models_raw/enemies/<id>_hy.glb assets/units_hunyuan/lod/<id>.glb 375
```

Then measure `UnitModels.HY_RATIO` (concept / vertex luminance, times ~1.3 for the darker projected steel to read
from the game camera) and compare: `tools/preview_units.tscn -- hy=0|1 ids=<id> [cam=top]`.
Hunyuan models keep their own weapons inside the mesh (nothing is drawn in code: `UnitModels._add_weapons` is empty).
