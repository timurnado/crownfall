"""Cut art/concepts/towers_lineup.jpg into one image per tower (input for image_to_glb.py).

    python tools/gen3d/crop_lineup.py            # writes art/concepts/towers/<id>.png

Boxes are in pixels of the 2752x1536 original and stop above the caption text.
"""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "art/concepts/towers_lineup.jpg"
OUT = ROOT / "art/concepts/towers"
BOXES = {  # id: (left, top, right, bottom)
    "archer":   (76, 330, 520, 1259),
    "ballista": (526, 647, 970, 1259),
    "cannon":   (980, 605, 1442, 1259),
    "frost":    (1459, 310, 1789, 1245),
    "arcane":   (1816, 337, 2243, 1259),
    "venom":    (2264, 124, 2704, 1266),
}

img = Image.open(SRC).convert("RGB")
assert img.size == (2752, 1536), img.size
OUT.mkdir(exist_ok=True)
for tid, box in BOXES.items():
    img.crop(box).save(OUT / f"{tid}.png")
    print(OUT / f"{tid}.png", box)
