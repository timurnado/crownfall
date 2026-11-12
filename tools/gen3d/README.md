# Image → 3D with TripoSR (open source, runs on CPU)

Used to turn approved concept images (`art/concepts/`) into first-pass game meshes.

- Code: github.com/VAST-AI-Research/TripoSR (MIT). Weights: huggingface.co/stabilityai/TripoSR (MIT).
- No GPU needed: about 1–2 minutes per object on 4 CPU cores. Quality is "good blockout", not hero asset:
  one image in, so the back is guessed, detail is soft, colours are per-vertex.

Setup (once, outside the repo):

```bash
git clone --depth 1 https://github.com/VAST-AI-Research/TripoSR /opt/gen3d/TripoSR
python3 -m venv /opt/gen3d/venv && . /opt/gen3d/venv/bin/activate
pip install torch torchvision omegaconf einops transformers==4.35.0 trimesh rembg onnxruntime \
    huggingface-hub xatlas PyMCubes fast-simplification "numpy<2" pillow
mkdir -p /opt/gen3d/weights && cd /opt/gen3d/weights
curl -LO https://huggingface.co/stabilityai/TripoSR/resolve/main/model.ckpt
curl -LO https://huggingface.co/stabilityai/TripoSR/resolve/main/config.yaml
```

`tsr/models/isosurface.py` imports `torchmcubes` (needs a CUDA/C++ build). Replace that import with the
PyMCubes shim shown in `triposr_cpu.patch` to run on CPU.

Then: `python tools/gen3d/image_to_glb.py --triposr /opt/gen3d/TripoSR --weights /opt/gen3d/weights in.png out.glb`
