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
