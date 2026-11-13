"""Reduce a generated GLB to a triangle budget, keeping its vertex colours.

    python tools/gen3d/decimate_glb.py art/models_raw/enemies/orc_guard.glb assets/models/enemies/orc_guard.glb 1500

Enemies are drawn ~30 px tall from the strategy camera and up to 150 at once
(twice with the shadow pass), so the 6k-triangle TripoSR output is cut to
1.5k for the game (3k for the boss). Raw files stay in art/models_raw/.
"""
import sys
import numpy as np
import trimesh
from scipy.spatial import cKDTree

src_path, out_path, faces = sys.argv[1], sys.argv[2], int(sys.argv[3])
src = trimesh.load(src_path, force="mesh")
mesh = src.simplify_quadric_decimation(face_count=faces)
# Decimation drops vertex colours: copy them back from the nearest source vertex.
_, idx = cKDTree(src.vertices).query(mesh.vertices)
mesh.visual = trimesh.visual.ColorVisuals(mesh, vertex_colors=src.visual.vertex_colors[idx])
mesh.export(out_path)
print(f"{out_path}: {len(src.faces)} -> {len(mesh.faces)} faces, size {np.round(mesh.extents, 2)}")
