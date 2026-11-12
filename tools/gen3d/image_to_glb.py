"""Image -> game-ready GLB with the open-source TripoSR model (MIT), on GPU (CUDA) or CPU.

    python image_to_glb.py --triposr /opt/gen3d/TripoSR --weights /opt/gen3d/weights \
        --height 7.0 --faces 6000 in/archer.png out/archer.glb

Steps: remove background, reconstruct (TripoSR), marching cubes, keep the largest
piece, decimate to the triangle budget (vertex colours carried over), undo the
concept camera's downward tilt, stand it upright with the pivot at the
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
ap.add_argument("--tilt", type=float, default=None,
                help="degrees to tip the model back upright; default: auto (smallest footprint)")
ap.add_argument("--save-input", help="also write the background-removed input image here")
ap.add_argument("--device", default="cuda" if torch.cuda.is_available() else "cpu")
a = ap.parse_args()
sys.path.insert(0, a.triposr)
import rembg, trimesh
from tsr.system import TSR
from tsr.utils import remove_background, resize_foreground

model = TSR.from_pretrained(a.weights, config_name="config.yaml", weight_name="model.ckpt")
model.renderer.set_chunk_size(8192)
model.to(a.device)
print(f"device: {a.device}")

img = remove_background(Image.open(a.image).convert("RGB"), rembg.new_session())
img = resize_foreground(img, a.foreground)
arr = np.array(img).astype(np.float32) / 255.0
arr = arr[:, :, :3] * arr[:, :, 3:4] + (1 - arr[:, :, 3:4]) * 0.5
img = Image.fromarray((arr * 255.0).astype(np.uint8))
if a.save_input:
    img.save(a.save_input)

with torch.no_grad():
    codes = model([img], device=a.device)
    mesh = model.extract_mesh(codes, True, resolution=a.resolution)[0]

parts = mesh.split(only_watertight=False)
if len(parts) > 1:
    mesh = max(parts, key=lambda m: len(m.faces))
if len(mesh.faces) > a.faces:
    src = mesh
    mesh = mesh.simplify_quadric_decimation(face_count=a.faces)
    # Decimation drops vertex colours: copy them back from the nearest source vertex.
    from scipy.spatial import cKDTree
    _, idx = cKDTree(src.vertices).query(mesh.vertices)
    mesh.visual = trimesh.visual.ColorVisuals(mesh, vertex_colors=src.visual.vertex_colors[idx])
# TripoSR frame: +Z up, +X toward the viewer. Game frame: +Y up, +Z forward.
R = np.array([[0, 1, 0, 0], [0, 0, 1, 0], [1, 0, 0, 0], [0, 0, 0, 1]], dtype=float)
mesh.apply_transform(R)
# Concept art is drawn from above (~25 deg), TripoSR assumes a level camera, so the
# model comes out leaning toward the viewer (+Z). Rotate it back about X.
def _rot_x(deg):
    r = np.radians(-deg)
    return np.array([[1, 0, 0, 0], [0, np.cos(r), -np.sin(r), 0], [0, np.sin(r), np.cos(r), 0], [0, 0, 0, 1]])
def _depth_ratio(deg):
    p = mesh.vertices @ _rot_x(deg)[:3, :3].T
    return np.ptp(p[:, 2]) / np.ptp(p[:, 1])
tilt = a.tilt if a.tilt is not None else min(range(0, 41), key=_depth_ratio)
mesh.apply_transform(_rot_x(tilt))
print(f"tilt correction: {tilt} deg")
lo, hi = mesh.bounds
mesh.apply_translation([-(lo[0] + hi[0]) / 2, -lo[1], -(lo[2] + hi[2]) / 2])
mesh.apply_scale(a.height / (hi[1] - lo[1]))
mesh.export(a.out)
print(f"{a.out}: {len(mesh.vertices)} verts, {len(mesh.faces)} faces, size {np.round(mesh.extents, 2)}")
