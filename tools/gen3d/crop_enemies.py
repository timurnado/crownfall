"""Cut art/concepts/enemies_lineup.jpg into one image per enemy (input for image_to_glb.py).

    python tools/gen3d/crop_enemies.py           # writes art/concepts/enemies/<id>.png

Boxes are in pixels of the 2752x1536 original. Neighbours overlap in the lineup
(spear, staff, shield, the troll standing behind the cursed beast). MASKS paints the worst
overlaps out; the troll's legs behind the beast are simply missing and TripoSR guesses them.
"""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "art/concepts/enemies_lineup.jpg"
OUT = ROOT / "art/concepts/enemies"
BOXES = {  # id: (left, top, right, bottom)
    "goblin_runner": (14, 875, 312, 1325),
    "goblin_archer": (292, 800, 484, 1300),
    "orc_guard":     (454, 465, 826, 1310),
    "dark_shaman":   (778, 545, 1088, 1310),
    "harpy":         (1020, 485, 1460, 1325),
    "siege_brute":   (1286, 430, 1872, 1310),
    "stone_troll":   (1727, 230, 2312, 1285),
    "cursed_beast":  (1748, 800, 2525, 1350),
    "warlord":       (2050, 390, 2740, 1305),
}

# The cursed beast stands in front of the troll and overlaps the warlord's cape;
# outline in original-image pixels.
BEAST = [(1750, 1050), (1770, 960), (1840, 910), (1900, 860), (1950, 830), (2025, 790),
         (2050, 820), (2100, 830), (2190, 910), (2290, 950), (2330, 990), (2340, 1030),
         (2440, 1010), (2490, 1000), (2525, 1050), (2515, 1090), (2400, 1120), (2360, 1150),
         (2350, 1210), (2365, 1310), (2310, 1315), (2260, 1230), (2150, 1190), (2090, 1200),
         (2060, 1360), (1970, 1360), (1950, 1230), (1880, 1200), (1870, 1350), (1765, 1340)]
HARPY_WING = [[(1286, 430), (1400, 1000)], [(1286, 1110), (1400, 1310)]]  # rectangles, skip the hammer head
# id: (mode, shapes). "erase" paints the shapes with background grey, "keep" paints everything else.
MASKS = {
    "siege_brute":  ("erase", HARPY_WING),
    "stone_troll":  ("erase", [BEAST]),
    "cursed_beast": ("keep", [BEAST]),
    "warlord":      ("erase", [BEAST]),
}

img = Image.open(SRC).convert("RGB")
assert img.size == (2752, 1536), img.size
BG = (78, 78, 78)
OUT.mkdir(exist_ok=True)
for eid, box in BOXES.items():
    src = img
    if eid in MASKS:
        mode, shapes = MASKS[eid]
        m = Image.new("L", img.size, 0)
        d = ImageDraw.Draw(m)
        for s in shapes:
            (d.rectangle if len(s) == 2 else d.polygon)(s, fill=255)
        if mode == "keep":
            m = Image.eval(m, lambda v: 255 - v)
        src = Image.composite(Image.new("RGB", img.size, BG), img, m)
    src.crop(box).save(OUT / f"{eid}.png")
    print(OUT / f"{eid}.png", box, MASKS.get(eid, ("", ""))[0])
