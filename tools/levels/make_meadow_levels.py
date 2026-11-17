"""Writes the open-field levels Greenvale Meadow 3 (a creek with two fords; a few
harpies from wave 6 so a cannon-only maze is not the best answer) and
Meadow 4 (a ruined curtain wall and fallen stones, two entrances).

    python tools/levels/make_meadow_levels.py

Water cells are every cell whose centre lies within WATER_REACH of the creek
line, so the blocked cells match the creek the terrain carves (tested in
tests/test_meadows.gd). The waves are hand-written below; tune them with
`tools/maze_report.gd -- greenvale_meadow_03`.
"""
import json
import math
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "data", "levels")
CELL = 3.5
WATER_REACH = 2.3
# Cells this sharp-cornered line counts as creek but the game's rounded line
# (SimRoute rounds corners) leaves on the bank.
DRY = {(8, 11)}


def seg_dist(p, a, b):
    ax, az = a
    bx, bz = b
    px, pz = p
    vx, vz = bx - ax, bz - az
    L = vx * vx + vz * vz
    t = 0.0 if L == 0 else max(0.0, min(1.0, ((px - ax) * vx + (pz - az) * vz) / L))
    qx, qz = ax + vx * t, az + vz * t
    return math.hypot(px - qx, pz - qz)


def line_dist(p, pts):
    return min(seg_dist(p, pts[i], pts[i + 1]) for i in range(len(pts) - 1))


def centre(rect, c, r):
    return (rect[0] + (c + 0.5) * CELL, rect[1] + (r + 0.5) * CELL)


def g(enemy, count, interval, route, delay=None):
    d = {"enemy": enemy, "count": count, "interval": interval, "route": route}
    if delay is not None:
        d["delay"] = delay
    return d


def write(level):
    path = os.path.join(ROOT, level["id"] + ".json")
    f = level["field"]
    lines = ['{']
    head = {k: level[k] for k in ["id", "name_key", "region", "mode", "start_gold", "lives", "towers", "abilities"]}
    for k, v in head.items():
        lines.append('  %s: %s,' % (json.dumps(k), json.dumps(v)))
    lines.append('  "field": {')
    fl = []
    fl.append('    "rect": %s, "cell": %s, "gate": %s' % (json.dumps(f["rect"]), CELL, json.dumps(f["gate"])))
    fl.append('    "spawns": %s' % json.dumps(f["spawns"]))
    fl.append('    "goals": %s' % json.dumps(f["goals"]))
    if f.get("fords"):
        fl.append('    "fords": %s' % json.dumps(f["fords"]))
    fl.append('    "blocked": %s' % json.dumps(f["blocked"]))
    lines.append(",\n".join(fl))
    lines.append('  },')
    lines.append('  "world": %s,' % json.dumps(level["world"]))
    lines.append('  "waves": [')
    lines.append(",\n".join("    " + json.dumps(w) for w in level["waves"]))
    lines.append('  ]')
    lines.append('}')
    with open(path, "w", encoding="utf8", newline="\n") as fh:
        fh.write("\n".join(lines) + "\n")
    print("wrote", path)


# ------------------------------------------------------------------ Meadow 3: the creek

def meadow_03():
    rect = [-35, -28, 35, 28]  # 20 x 16 cells
    cols, rows = 20, 16
    # The creek comes out of the northern woods, bends through the middle of the
    # meadow and leaves to the south. Points far outside the map so it runs off-screen.
    creek = [[-6, -150], [-4, -60], [-2, -34], [3, -22], [5, -10], [1, 2], [-3, 12], [0, 24], [4, 34], [2, 60], [0, 150]]
    water = []
    for r in range(rows):
        for c in range(cols):
            if line_dist(centre(rect, c, r), creek) < WATER_REACH and (c, r) not in DRY:
                water.append((c, r))
    # Two fords: one in the north third, one in the south third.
    ford_rows = [3, 12]
    fords = [[c, r] for (c, r) in water if r in ford_rows]
    blocked = [[c, r, "water"] for (c, r) in water if r not in ford_rows]
    # A few rocks and shrubs on either bank.
    blocked += [[4, 4], [5, 4], [15, 11], [16, 11], [3, 12, "shrub"], [14, 3, "shrub"], [7, 9, "shrub"], [13, 7]]
    level = {
        "id": "greenvale_meadow_03", "name_key": "level.greenvale_meadow_03.name", "region": "greenvale",
        "mode": "open_field", "start_gold": 380, "lives": 20, "towers": ["archer", "ballista", "cannon", "frost"],
        "abilities": ["meteor", "frost_nova", "barrier"],
        "field": {"rect": rect, "gate": [46, 0],
                  "spawns": {"west": {"cells": [[0, 7], [0, 8]], "entry": [-52, 0]}},
                  "goals": [[19, 7], [19, 8]], "fords": fords, "blocked": blocked},
        "world": {"size": 132, "seed": 47, "biome": "greenvale", "river": creek, "creek": True,
                  "objective": {"pos": [56, 0]}, "camera": {"focus": [2, -2], "bounds": [-50, -46, 54, 42]}},
        "waves": [
            {"groups": [g("goblin_runner", 10, 1.0, "west")]},
            {"groups": [g("goblin_runner", 12, 0.8, "west"), g("orc_guard", 3, 2.2, "west", 6)]},
            {"groups": [g("orc_guard", 5, 1.4, "west"), g("goblin_runner", 10, 0.7, "west", 5)]},
            {"groups": [g("goblin_archer", 4, 2.0, "west", 4), g("goblin_runner", 12, 0.6, "west")]},
            {"groups": [g("goblin_archer", 3, 2.0, "west"), g("orc_guard", 6, 1.2, "west", 4), g("goblin_runner", 12, 0.6, "west", 10)]},
            {"groups": [g("stone_troll", 1, 1.0, "west"), g("harpy", 3, 2.0, "west", 6), g("goblin_runner", 18, 0.5, "west", 4)]},
            {"groups": [g("goblin_archer", 6, 1.5, "west", 6), g("orc_guard", 10, 0.9, "west"), g("goblin_runner", 14, 0.55, "west", 5)]},
            {"groups": [g("stone_troll", 2, 6.0, "west"), g("harpy", 4, 1.8, "west", 8), g("goblin_archer", 5, 1.8, "west", 4), g("goblin_runner", 18, 0.5, "west", 8)]},
            {"groups": [g("orc_guard", 14, 0.8, "west"), g("goblin_archer", 6, 1.3, "west", 6), g("goblin_runner", 22, 0.45, "west", 10)]},
            {"groups": [g("stone_troll", 3, 5.0, "west"), g("harpy", 5, 1.6, "west", 10), g("orc_guard", 14, 0.8, "west", 3), g("goblin_archer", 5, 1.6, "west", 8), g("goblin_runner", 24, 0.45, "west", 12)]},
        ],
    }
    write(level)


# ------------------------------------------------------- Meadow 4: the ruined wall

def meadow_04():
    rect = [-35, -28, 35, 28]  # 20 x 16 cells
    # An old curtain wall runs north-south through the meadow at column 9, broken
    # in three places; its fallen stones lie about. Two entrances: west and south.
    wall = [[9, r] for r in range(16) if r not in (2, 3, 8, 13)]
    # a stub of wall turning east at the north end (a corner tower's footing)
    wall += [[10, 0], [11, 0]]
    ruins = [[5, 5], [6, 11], [12, 4], [14, 9], [13, 13], [16, 6], [4, 9]]
    blocked = [[c, r, "wall"] for c, r in wall] + [[c, r, "ruin"] for c, r in ruins]
    blocked += [[2, 2, "shrub"], [17, 12, "shrub"], [15, 2]]
    level = {
        "id": "greenvale_meadow_04", "name_key": "level.greenvale_meadow_04.name", "region": "greenvale",
        "mode": "open_field", "start_gold": 420, "lives": 20, "towers": ["archer", "ballista", "cannon", "frost"],
        "abilities": ["meteor", "frost_nova", "barrier"],
        "field": {"rect": rect, "gate": [46, 0],
                  "spawns": {"west": {"cells": [[0, 6], [0, 7]], "entry": [-52, -5]},
                             "south": {"cells": [[4, 15], [5, 15]], "entry": [-17, 44]}},
                  "goals": [[19, 7], [19, 8]], "blocked": blocked},
        "world": {"size": 132, "seed": 58, "biome": "greenvale",
                  "objective": {"pos": [56, 0]}, "camera": {"focus": [2, 0], "bounds": [-50, -46, 54, 46]}},
        "waves": [
            {"groups": [g("goblin_runner", 10, 1.0, "west")]},
            {"groups": [g("goblin_runner", 14, 0.4, "south"), g("orc_guard", 3, 2.2, "west", 5)]},
            {"groups": [g("orc_guard", 8, 1.1, "west"), g("goblin_runner", 14, 0.35, "south", 4)]},
            {"groups": [g("harpy", 5, 1.8, "south", 4), g("goblin_runner", 18, 0.3, "west")]},
            {"groups": [g("goblin_archer", 4, 2.0, "south"), g("orc_guard", 10, 0.9, "west", 3), g("goblin_runner", 16, 0.3, "south", 10)]},
            {"groups": [g("stone_troll", 1, 1.0, "west"), g("goblin_runner", 24, 0.25, "south", 4)]},
            {"groups": [g("harpy", 6, 1.5, "west", 6), g("orc_guard", 12, 0.8, "south"), g("goblin_runner", 18, 0.3, "west", 4)]},
            {"groups": [g("stone_troll", 2, 6.0, "south"), g("goblin_archer", 5, 1.8, "west", 4), g("goblin_runner", 26, 0.25, "west", 8)]},
            {"groups": [g("orc_guard", 16, 0.7, "west"), g("harpy", 6, 1.3, "south", 6), g("goblin_runner", 28, 0.25, "south", 10)]},
            {"groups": [g("stone_troll", 3, 5.0, "west"), g("orc_guard", 16, 0.7, "south", 3), g("goblin_archer", 5, 1.6, "west", 8), g("goblin_runner", 30, 0.25, "south", 12)]},
        ],
    }
    write(level)


if __name__ == "__main__":
    meadow_03()
    meadow_04()
