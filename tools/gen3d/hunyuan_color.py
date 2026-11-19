"""Colour an untextured Hunyuan3D-2mini mesh from its concept image and make a game-frame GLB.

    python tools/gen3d/hunyuan_color.py /c/gen3d/hunyuan/out/orc_guard.glb art/models_raw/enemies/orc_guard_hy.glb \
        --height 2.0 --faces 6000

The Hunyuan paint (texture) model needs a CUDA/C++ build this machine cannot do, so
colour comes from the background-removed input image (<raw>.input.png, written by
hunyuan_shape.py) by orthographic projection along the view axis (+Z in Hunyuan's
frame, image right = +X). The mesh's silhouette box is fitted to the image's
foreground box. Vertices the camera sees (depth test against a splatted depth
map, facing the viewer) take the pixel under them; hidden ones (back, inner
sides) take the pixel straight through them, darkened by --back, which reads as
the same armour/cloth seen from behind. The dense mesh is coloured first, then
decimated to --faces with colours copied from the nearest dense vertices.
Output: +Y up, +Z forward, pivot at the ground centre, --height metres tall,
vertex colours (as the TripoSR models, so unit.gdshader treats them alike).
"""
import argparse
import numpy as np
import trimesh
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree

ap = argparse.ArgumentParser()
ap.add_argument("raw"); ap.add_argument("out")
ap.add_argument("--image", help="default: <raw>.input.png")
ap.add_argument("--height", type=float, required=True)
ap.add_argument("--faces", type=int, default=6000)
ap.add_argument("--back", type=float, default=0.8, help="brightness of hidden (back) vertices")
ap.add_argument("--yaw", type=float, default=0.0, help="turn the model about Y after colouring (deg)")
ap.add_argument("--tilt", type=float, default=0.0, help="tip the model back about X (deg)")
a = ap.parse_args()

mesh = trimesh.load(a.raw, force="mesh")
parts = mesh.split(only_watertight=False)
if len(parts) > 1:
    mesh = max(parts, key=lambda m: len(m.faces))
img = np.array(Image.open(a.image or a.raw + ".input.png").convert("RGBA")).astype(np.float32) / 255.0
alpha = img[:, :, 3] > 0.5
# Fill the background with the nearest foreground colour so edge samples never pick it up.
_, (iy, ix) = ndimage.distance_transform_edt(~alpha, return_indices=True)
rgb = img[iy, ix, :3]
H, W = alpha.shape
ys, xs = np.nonzero(alpha)
v = mesh.vertices
n = mesh.vertex_normals
# fit the mesh's X/Y box onto the image's foreground box
sx = (xs.max() - xs.min()) / np.ptp(v[:, 0])
sy = (ys.max() - ys.min()) / np.ptp(v[:, 1])
px = np.clip(xs.min() + (v[:, 0] - v[:, 0].min()) * sx, 0, W - 1)
py = np.clip(ys.max() - (v[:, 1] - v[:, 1].min()) * sy, 0, H - 1)
# depth map (front = largest z) from the dense vertices, gaps closed by a max filter
R = 4  # depth grid cell in image pixels
gx, gy = (px / R).astype(int), (py / R).astype(int)
depth = np.full((H // R + 1, W // R + 1), -np.inf)
np.maximum.at(depth, (gy, gx), v[:, 2])
depth = ndimage.maximum_filter(depth, size=3)
eps = 0.02 * np.ptp(v[:, 1])
seen = (v[:, 2] >= depth[gy, gx] - eps) & (n[:, 2] > -0.1)
col = rgb[py.astype(int), px.astype(int)]
col[~seen] *= a.back
print(f"{seen.mean():.0%} of vertices seen from the front")
mesh.visual = trimesh.visual.ColorVisuals(mesh, vertex_colors=np.round(np.clip(np.c_[col, np.ones(len(col))], 0, 1) * 255).astype(np.uint8))

src = mesh
if len(mesh.faces) > a.faces:
    mesh = mesh.simplify_quadric_decimation(face_count=a.faces)
    # average the 8 nearest dense vertices: smooth, no speckle from single pixels
    _, idx = cKDTree(src.vertices).query(mesh.vertices, k=8)
    c = src.visual.vertex_colors[idx].astype(float).mean(axis=1)
    mesh.visual = trimesh.visual.ColorVisuals(mesh, vertex_colors=np.round(c).astype(np.uint8))


def rot(axis, deg):
    return trimesh.transformations.rotation_matrix(np.radians(deg), axis)


if a.tilt:
    mesh.apply_transform(rot([1, 0, 0], -a.tilt))
if a.yaw:
    mesh.apply_transform(rot([0, 1, 0], a.yaw))
lo, hi = mesh.bounds
mesh.apply_translation([-(lo[0] + hi[0]) / 2, -lo[1], -(lo[2] + hi[2]) / 2])
mesh.apply_scale(a.height / (hi[1] - lo[1]))
mesh.export(a.out)
print(f"{a.out}: {len(src.faces)} -> {len(mesh.faces)} faces, size {np.round(mesh.extents, 2)}")
