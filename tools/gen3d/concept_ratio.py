"""Brightness ratio for UnitModels.CONCEPT_RATIO: mean luminance of the concept's
foreground (background removed, as fed to TripoSR) / mean vertex-colour luminance
of the generated model, both in sRGB.

    python tools/gen3d/concept_ratio.py input.png model.glb

`input.png` is the image written by image_to_glb.py --save-input (grey 0.5
background); pixels within 0.02 of that grey count as background.
"""
import sys, numpy as np, trimesh
from PIL import Image

img = np.asarray(Image.open(sys.argv[1]).convert("RGB")).astype(np.float32) / 255.0
lum = img @ np.array([0.2126, 0.7152, 0.0722])
fg = np.abs(img - 0.5).max(axis=2) > 0.02
scene = trimesh.load(sys.argv[2])
mesh = scene.dump(concatenate=True) if hasattr(scene, "dump") else scene
vc = np.asarray(mesh.visual.vertex_colors)[:, :3].astype(np.float32) / 255.0
vl = vc @ np.array([0.2126, 0.7152, 0.0722])
print("%s concept %.3f model %.3f ratio %.2f" % (sys.argv[2], lum[fg].mean(), vl.mean(), lum[fg].mean() / vl.mean()))
