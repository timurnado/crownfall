"""Mark the lava in a generated GLB so unit.gdshader makes it glow.

    python tools/gen3d/mark_glow.py assets/models/enemies/cinder_colossus.glb [min_weight]

Lava cracks come out of TripoSR as orange-tinted vertex colours. Each vertex
gets a "lava" weight from its saturation, red level and hue (red > green > blue);
above `min_weight` (default 0.2) its alpha becomes 0.85 (glowing body, see the
shader header) and its colour is pushed toward bright lava orange by the weight,
so thin cracks blurred by the vertex spacing still read. The shader dims the
glow when the enemy is quenched. Runs in place; run it on every detail level.
"""
import sys
import numpy as np
import trimesh

LAVA = np.array([1.0, 0.45, 0.1])
path = sys.argv[1]
min_w = float(sys.argv[2]) if len(sys.argv) > 2 else 0.2
mesh = trimesh.load(path, force="mesh")
c = mesh.visual.vertex_colors.astype(float) / 255.0
rgb = c[:, :3]
r, g, b = rgb[:, 0], rgb[:, 1], rgb[:, 2]
mx, mn = rgb.max(1), rgb.min(1)
sat = (mx - mn) / np.maximum(mx, 1e-3)
w = np.clip((sat - 0.3) / 0.4, 0, 1) * np.clip((r - 0.1) / 0.3, 0, 1)
w *= (r >= g) & (g >= b * 0.9)
glow = w > min_w
k = (w * 0.75)[:, None]
rgb[glow] = rgb[glow] * (1 - k[glow]) + LAVA * k[glow]
c[:, :3] = rgb
c[:, 3] = np.where(glow, 0.85, 1.0)
mesh.visual = trimesh.visual.ColorVisuals(mesh, vertex_colors=np.round(c * 255).astype(np.uint8))
mesh.export(path)
print(f"{path}: {glow.sum()} of {len(c)} vertices glow ({glow.mean():.1%})")
