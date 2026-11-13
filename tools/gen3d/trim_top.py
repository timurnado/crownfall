"""Remove the top of a generated mesh above a height fraction.

TripoSR melts thin parts (ballista arms, cannon barrel, venom cauldron). We cut
them off and let the game draw those parts in code (they also need to rotate):

    python tools/gen3d/trim_top.py art/models_raw/towers/ballista.glb assets/models/towers/ballista.glb 0.52

Faces with all three vertices above the cut are dropped; vertex colours are kept.
"""
import sys
import trimesh

src, dst, frac = sys.argv[1], sys.argv[2], float(sys.argv[3])
m = trimesh.load(src, force="mesh")
top = m.bounds[1][1]
cut = m.bounds[0][1] + (top - m.bounds[0][1]) * frac
keep = ~(m.vertices[m.faces][:, :, 1] > cut).all(axis=1)
m.update_faces(keep)
m.remove_unreferenced_vertices()
m.export(dst)
print(f"{dst}: cut at {cut:.2f} m, {len(m.faces)} faces left, height {m.bounds[1][1]:.2f} m")
