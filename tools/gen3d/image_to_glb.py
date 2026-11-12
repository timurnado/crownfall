"""Image -> game-ready GLB with the open-source TripoSR model (MIT), CPU only.

    python image_to_glb.py --triposr /opt/gen3d/TripoSR --weights /opt/gen3d/weights \
        --height 7.0 --faces 6000 in/archer.png out/archer.glb

Steps: remove background, reconstruct (TripoSR), marching cubes, keep the largest
piece, decimate to the triangle budget, stand it upright with the pivot at the
ground centre, scale to `--height` metres, export GLB with vertex colours.
See tools/gen3d/README.md for setup.
"""
import argparse, sys, numpy as np, torch
from PIL import Image

ap = argparse.ArgumentParser()
ap.add_argument("image"); ap.add_argument("out")
ap.add_argument("--triposr", required=True); ap.add_argument("--weights", required=True)
ap.add_argument("--height", type=float, default=7.0)
ap.add_argument("--faces", type=int, default=6000)
ap.add_argument("--resolution", type=int, default=256)
ap.add_argument("--foreground", type=float, default=0.85)
a = ap.parse_args()
sys.path.insert(0, a.triposr)
import rembg, trimesh
from tsr.system import TSR
from tsr.utils import remove_background, resize_foreground

model = TSR.from_pretrained(a.weights, config_name="config.yaml", weight_name="model.ckpt")
model.renderer.set_chunk_size(8192)
model.to("cpu")

img = remove_background(Image.open(a.image).convert("RGB"), rembg.new_session())
img = resize_foreground(img, a.foreground)
arr = np.array(img).astype(np.float32) / 255.0
arr = arr[:, :, :3] * arr[:, :, 3:4] + (1 - arr[:, :, 3:4]) * 0.5
img = Image.fromarray((arr * 255.0).astype(np.uint8))
img.save(a.out + ".input.png")

with torch.no_grad():
    codes = model([img], device="cpu")
    mesh = model.extract_mesh(codes, True, resolution=a.resolution)[0]

parts = mesh.split(only_watertight=False)
if len(parts) > 1:
    mesh = max(parts, key=lambda m: len(m.faces))
if len(mesh.faces) > a.faces:
    mesh = mesh.simplify_quadric_decimation(face_count=a.faces)
# TripoSR frame: +Z up, +X toward the viewer. Game frame: +Y up, +Z forward.
R = np.array([[0, 1, 0, 0], [0, 0, 1, 0], [1, 0, 0, 0], [0, 0, 0, 1]], dtype=float)
mesh.apply_transform(R)
lo, hi = mesh.bounds
mesh.apply_translation([-(lo[0] + hi[0]) / 2, -lo[1], -(lo[2] + hi[2]) / 2])
mesh.apply_scale(a.height / (hi[1] - lo[1]))
mesh.export(a.out)
print(f"{a.out}: {len(mesh.vertices)} verts, {len(mesh.faces)} faces, size {np.round(mesh.extents, 2)}")
