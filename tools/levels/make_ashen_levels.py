# Ashen Lands level generator (2026-11-14). Run from the repo root:
#   python tools/levels/ashen_sketches.py <dir> && python tools/levels/make_ashen_levels.py <dir> 1.5 1.85 1.6
# (needs numpy; the arguments are the per-level wave size factors the shipped files use)
"""Writes data/levels/ashen_0{1,2,3}.json from the sketches, slots and wave plans.
Waves lean on armour (orc guards, siege brutes, stone trolls); a few fast or flying
groups keep pure anti-armour builds honest. usage: make_levels.py <sketch dir> <diff1> <diff2> <diff3>"""
import json, sys, math
D = sys.argv[1]
diff = [float(x) for x in sys.argv[2:5]]
SLOTS = {
 "ashen_01": [[1.6, 7.1], [8.5, -2.5], [5.6, 31.8], [-2.4, 22.7], [10.6, 24.2], [-23.9, -4.6], [13.2, 3.4], [-2.6, -8.1], [-8.1, 36.2], [24.8, -30.6], [-6.6, 4.8], [-7.6, 27.5], [-39.0, -19.2], [-15.6, -4.2], [29.7, -46.9], [-50.5, -26.4]],
 "ashen_02": [[13.8, -1.8], [24.0, -14.2], [18.3, 13.9], [6.4, 29.2], [12.5, -10.8], [25.9, -6.4], [23.8, 5.9], [9.2, 5.9], [6.2, 12.7], [5.7, 21.5], [18.5, 23.8], [18.1, 30.9], [19.3, -24.9], [7.9, -17.0], [-51.0, -15.9], [-0.1, -18.7], [49.4, -31.8]],
 "ashen_03": [[-6.8, 20.5], [3.2, 14.0], [3.0, 33.3], [-8.6, 29.2], [6.0, 22.1], [-9.4, 5.6], [7.7, 0.0], [-3.0, -4.5], [-2.1, -33.6], [-33.7, 13.9], [-3.6, -52.9], [-51.2, 8.3], [-21.5, 6.0], [-0.6, -26.2], [-44.5, 6.1], [50.9, -25.7], [19.1, -3.9], [-7.5, -46.1]],
}
GOLD = {"ashen_01": 480, "ashen_02": 410, "ashen_03": 620}
# per wave: list of (enemy, base count, interval, route index, delay); count grows with the wave and difficulty
PLANS = {
 "ashen_01": [
  [("orc_guard", 5, 1.6, 0, 0), ("goblin_runner", 8, 0.8, 1, 3)],
  [("orc_guard", 6, 1.4, 1, 0), ("orc_guard", 4, 1.6, 0, 5)],
  [("siege_brute", 1, 4.0, 0, 0), ("orc_guard", 6, 1.3, 1, 3), ("harpy", 4, 1.6, "air", 6)],
  [("stone_troll", 1, 5.0, 1, 0), ("orc_guard", 8, 1.2, 0, 4)],
  [("siege_brute", 2, 4.0, 1, 0), ("goblin_runner", 14, 0.55, 0, 4), ("dark_shaman", 1, 4.0, 1, 8)],
  [("orc_guard", 10, 1.0, 0, 0), ("siege_brute", 2, 4.0, 1, 4), ("harpy", 6, 1.3, "air", 6)],
  [("stone_troll", 2, 5.0, 0, 0), ("orc_guard", 8, 1.1, 1, 4), ("goblin_archer", 4, 1.6, 0, 8)],
  [("siege_brute", 3, 3.5, 0, 0), ("cursed_beast", 3, 2.5, 1, 4), ("orc_guard", 8, 1.0, 0, 8)],
  [("stone_troll", 2, 4.5, 1, 0), ("siege_brute", 3, 3.5, 0, 4), ("goblin_runner", 18, 0.45, 1, 8)],
  [("orc_guard", 14, 0.9, 0, 0), ("siege_brute", 3, 3.5, 1, 4), ("dark_shaman", 2, 4.0, 0, 6), ("harpy", 8, 1.1, "air", 8)],
  [("stone_troll", 3, 4.5, 0, 0), ("siege_brute", 4, 3.2, 1, 4), ("orc_guard", 12, 0.9, 0, 8)],
  [("siege_brute", 5, 3.0, 0, 0), ("stone_troll", 3, 4.5, 1, 4), ("orc_guard", 14, 0.85, 1, 8), ("cursed_beast", 4, 2.2, 0, 10)],
 ],
}
# ashen_02 and 03 reuse the shape of 01 with more waves and routes
PLANS["ashen_02"] = PLANS["ashen_01"][:6] + [
  [("stone_troll", 2, 4.5, 1, 0), ("orc_guard", 10, 1.0, 0, 4), ("dark_shaman", 2, 4.0, 1, 6)],
  [("siege_brute", 3, 3.5, 1, 0), ("goblin_runner", 20, 0.45, 0, 4), ("harpy", 8, 1.1, "air", 6)],
] + PLANS["ashen_01"][6:] + [
  [("siege_brute", 5, 3.0, 1, 0), ("orc_guard", 16, 0.8, 0, 4), ("dark_shaman", 3, 3.5, 1, 8), ("harpy", 10, 1.0, "air", 10)],
  [("stone_troll", 4, 4.0, 0, 0), ("siege_brute", 5, 3.0, 1, 4), ("cursed_beast", 5, 2.0, 0, 8), ("goblin_archer", 8, 1.3, 1, 10)],
]
PLANS["ashen_03"] = PLANS["ashen_02"] + [
  [("orc_guard", 18, 0.75, 0, 0), ("siege_brute", 5, 3.0, 2, 4), ("stone_troll", 3, 4.5, 1, 6), ("harpy", 12, 0.9, "air", 8)],
  [("boss", 1, 1.0, 0, 6), ("orc_guard", 12, 1.0, 0, 0), ("siege_brute", 4, 3.5, 2, 8), ("stone_troll", 3, 4.5, 1, 10), ("dark_shaman", 3, 4.0, 0, 12), ("cursed_beast", 4, 2.4, 2, 14), ("goblin_runner", 24, 0.4, 1, 16)],
]
for i, lid in enumerate(["ashen_01", "ashen_02", "ashen_03"]):
    sk = json.load(open(f"{D}/{lid}_sketch.json"))
    ground = [r for r, v in sk["routes"].items() if not v.get("air")]
    waves = []
    plan = PLANS[lid]
    for w, groups in enumerate(plan):
        groups = list(groups)
        # magic-resistant cursed beasts every other wave: armour alone would make
        # an all-arcane defence the answer to everything
        if w >= 2 and w % 2 == 0 and not any(g[0] == "boss" for g in groups):
            groups.append(("cursed_beast", 2 + w // 4, 2.3, w // 2 + 1, 5))
        out = []
        boss = False
        for enemy, n, interval, route, delay in groups:
            if enemy == "boss":
                boss = True
                out.append({"enemy": "warlord", "count": 1, "interval": 1.0, "route": ground[route % len(ground)], "delay": delay})
                continue
            grow = 1.0 + 0.04 * w
            c = max(1, round(n * diff[i] * grow)) if n > 1 else n
            g = {"enemy": enemy, "count": c, "interval": interval, "route": "air" if route == "air" else ground[route % len(ground)]}
            if delay:
                g["delay"] = delay
            out.append(g)
        wv = {"groups": out}
        if boss:
            wv = {"boss": True, "groups": out}
        waves.append(wv)
    # keep plots clear of the lava bank: push any slot nearer than 11 m outwards
    import numpy as np
    sys.path.insert(0, "tools")
    from design_slots import chaikin, seg_dist
    river = chaikin(sk["world"]["river"])
    slots = []
    for s in SLOTS[lid]:
        p = np.array(s, float)
        for _ in range(40):
            d = seg_dist(p, river)
            if d >= 11.0:
                break
            g = np.array([seg_dist(p + [0.1, 0], river) - seg_dist(p - [0.1, 0], river), seg_dist(p + [0, 0.1], river) - seg_dist(p - [0, 0.1], river)])
            p = p + g / (np.linalg.norm(g) + 1e-9) * 0.25
        roads = [chaikin(v["points"]) for v in sk["routes"].values() if not v.get("air")]
        if min(seg_dist(p, r) for r in roads) < 4.5:
            p = np.array(s, float)  # pushed onto a road: keep the designed spot
        slots.append([round(float(p[0]), 1), round(float(p[1]), 1)])
    lvl = {"id": lid, "name_key": f"level.{lid}.name", "region": "ashen", "start_gold": GOLD[lid], "lives": 20,
           "towers": ["archer", "ballista", "cannon", "frost", "arcane", "venom"], "abilities": ["meteor", "frost_nova", "barrier"],
           "routes": sk["routes"], "build_slots": slots, "world": sk["world"], "waves": waves}
    with open(f"data/levels/{lid}.json", "w", encoding="utf-8", newline="\n") as f:
        f.write("{\n")
        keys = list(lvl.keys())
        for k in keys:
            if k == "waves":
                f.write('  "waves": [\n' + ",\n".join("    " + json.dumps(wv) for wv in lvl["waves"]) + "\n  ]\n")
            else:
                f.write(f'  "{k}": {json.dumps(lvl[k])},\n')
        f.write("}\n")
    print(lid, len(waves), "waves")
