"""Writes the Frostpeak levels (2026-11-15):

    frostpeak_01  Frozen Pass      road, two routes over a frozen river (two bridges)
    frostpeak_02  Snowbound Ruins  open field: a buried watchtower wall, two entrances
    frostpeak_03  Summit Gate      road, three routes, the Warlord at the end

    python tools/levels/make_frostpeak_levels.py

Pure Python (no numpy). Road slots are picked like tools/design_slots.py: the
spots beside the roads that cover the most road within tower range. Waves lean
on what frost cannot stop: slow-immune cursed beasts, regenerating trolls and
harpy flights, so a frost-only defence does not carry the region. Tune with
tools/balance_report.gd / tools/maze_report.gd.
"""
import json
import math
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "data", "levels")
ALL_TOWERS = ["archer", "ballista", "cannon", "frost", "arcane", "venom"]
ABILITIES = ["meteor", "frost_nova", "barrier"]


# ----------------------------------------------------------------- geometry

def chaikin(pts, n=2):
    pts = [tuple(map(float, p)) for p in pts]
    for _ in range(n):
        out = [pts[0]]
        for a, b in zip(pts[:-1], pts[1:]):
            out.append((a[0] * 0.75 + b[0] * 0.25, a[1] * 0.75 + b[1] * 0.25))
            out.append((a[0] * 0.25 + b[0] * 0.75, a[1] * 0.25 + b[1] * 0.75))
        out.append(pts[-1])
        pts = out
    return pts


def seg_dist(p, a, b):
    vx, vz = b[0] - a[0], b[1] - a[1]
    L = vx * vx + vz * vz
    t = 0.0 if L == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * vx + (p[1] - a[1]) * vz) / L))
    return math.hypot(p[0] - a[0] - vx * t, p[1] - a[1] - vz * t)


def line_dist(p, pts):
    return min(seg_dist(p, pts[i], pts[i + 1]) for i in range(len(pts) - 1))


def sample(poly, step):
    out = []
    for a, b in zip(poly[:-1], poly[1:]):
        L = math.hypot(b[0] - a[0], b[1] - a[1])
        n = max(1, int(L / step))
        for i in range(n):
            t = i / n
            out.append(((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t), ((b[0] - a[0]) / L, (b[1] - a[1]) / L)))
    return out


def design_slots(routes, river, objective, n_slots, rng_range=11.0):
    ground = [chaikin(r["points"]) for r in routes.values() if not r.get("air")]
    riv = chaikin(river)
    cands = []
    for poly in ground:
        for p, d in sample(poly, 1.5):
            nrm = (-d[1], d[0])
            for off in (6.0, 7.5, -6.0, -7.5):
                c = (p[0] + nrm[0] * off, p[1] + nrm[1] * off)
                if abs(c[0]) > 54 or abs(c[1]) > 54:
                    continue
                if min(line_dist(c, g) for g in ground) < 5.2:
                    continue
                if line_dist(c, riv) < 11.0:  # clear of the river bank
                    continue
                if math.hypot(c[0] - objective[0], c[1] - objective[1]) < 20:
                    continue
                cands.append(c)
    pts = [p for g in ground for p, _ in sample(g, 1.0)]
    scored = []
    for c in cands:
        scored.append((sum(1 for p in pts if math.hypot(p[0] - c[0], p[1] - c[1]) < rng_range), c))
    scored.sort(key=lambda x: -x[0])
    chosen = []
    for s, c in scored:
        if all(math.hypot(c[0] - q[0], c[1] - q[1]) >= 7.0 for q in chosen):
            chosen.append(c)
        if len(chosen) >= n_slots:
            break
    return [[round(c[0], 1), round(c[1], 1)] for c in chosen]


# ------------------------------------------------------------------- output

def g(enemy, count, interval, route, delay=None):
    d = {"enemy": enemy, "count": count, "interval": interval, "route": route}
    if delay:
        d["delay"] = delay
    return d


def write(level):
    path = os.path.join(ROOT, level["id"] + ".json")
    lines = ["{"]
    for k, v in level.items():
        if k == "waves":
            continue
        if k == "field":
            f = v
            fl = ['    "rect": %s, "cell": %s, "gate": %s' % (json.dumps(f["rect"]), f["cell"], json.dumps(f["gate"])),
                  '    "spawns": %s' % json.dumps(f["spawns"]),
                  '    "goals": %s' % json.dumps(f["goals"]),
                  '    "blocked": %s' % json.dumps(f["blocked"])]
            lines.append('  "field": {')
            lines.append(",\n".join(fl))
            lines.append("  },")
        else:
            lines.append("  %s: %s," % (json.dumps(k), json.dumps(v)))
    lines.append('  "waves": [')
    lines.append(",\n".join("    " + json.dumps(w) for w in level["waves"]))
    lines.append("  ]")
    lines.append("}")
    with open(path, "w", encoding="utf8", newline="\n") as fh:
        fh.write("\n".join(lines) + "\n")
    print("wrote", path, len(level["waves"]), "waves")


def scale(waves, factor, grow=0.04):
    """Counts above one grow with the factor and the wave number."""
    out = []
    for w, wave in enumerate(waves):
        groups = []
        for grp in wave["groups"]:
            grp = dict(grp)
            if grp["count"] > 1:
                grp["count"] = max(1, round(grp["count"] * factor * (1.0 + grow * w)))
            groups.append(grp)
        nw = {"groups": groups}
        if wave.get("boss"):
            nw = {"boss": True, "groups": groups}
        out.append(nw)
    return out


def road_level(lid, seed, routes, river, bridges, gold, n_slots, waves, focus=(0, -4), time=None):
    objective = [routes[next(iter(routes))]["points"][-1][0], 54]
    world = {"size": 132, "seed": seed, "biome": "frostpeak", "river": river, "bridges": bridges,
             "objective": {"pos": objective}, "camera": {"focus": list(focus), "bounds": [-50, -50, 50, 40]}}
    if time:
        world["time"] = time  # WorldBuilder.TIMES
    return {"id": lid, "name_key": "level.%s.name" % lid, "region": "frostpeak", "start_gold": gold, "lives": 20,
            "towers": ALL_TOWERS, "abilities": ABILITIES, "routes": routes,
            "build_slots": design_slots(routes, river, objective, n_slots), "world": world, "waves": waves}


# --------------------------------------------------- Frostpeak 1: Frozen Pass

def frostpeak_01():
    tail = [[-2, 16], [-6, 24], [4, 34], [0, 44]]
    routes = {
        "north": {"points": [[-6, -66], [-10, -48], [4, -36], [12, -22], [2, -6], [-10, 6]] + tail},
        "east": {"points": [[66, -34], [50, -28], [40, -14], [32, 2], [14, 10]] + tail},
        "air": {"points": [[66, -34], [6, 0], [0, 44]], "air": True},
    }
    river = [[-150, -4], [-66, -8], [-30, -2], [0, -6], [30, -2], [66, -8], [150, -4]]
    N, E, A = "north", "east", "air"
    waves = [
        {"groups": [g("goblin_runner", 10, 0.8, N), g("orc_guard", 4, 1.6, E, 4)]},
        {"groups": [g("harpy", 6, 1.4, A), g("goblin_runner", 10, 0.7, E, 3)]},
        {"groups": [g("cursed_beast", 2, 2.6, N), g("orc_guard", 6, 1.3, E, 3)]},
        {"groups": [g("stone_troll", 1, 5.0, N), g("goblin_archer", 5, 1.6, E, 3), g("harpy", 5, 1.4, A, 6)]},
        {"groups": [g("cursed_beast", 3, 2.4, E), g("goblin_runner", 16, 0.5, N, 3), g("dark_shaman", 1, 4.0, N, 8)]},
        {"groups": [g("stone_troll", 2, 5.0, E), g("orc_guard", 8, 1.1, N, 4), g("harpy", 8, 1.2, A, 6)]},
        {"groups": [g("cursed_beast", 4, 2.2, N), g("siege_brute", 2, 4.0, E, 4), g("goblin_runner", 18, 0.45, E, 8)]},
        {"groups": [g("harpy", 12, 0.9, A), g("stone_troll", 2, 4.5, N, 4), g("dark_shaman", 2, 4.0, E, 8)]},
        {"groups": [g("cursed_beast", 5, 2.0, E), g("orc_guard", 12, 0.9, N, 3), g("goblin_archer", 6, 1.4, E, 8)]},
        {"groups": [g("stone_troll", 3, 4.5, N), g("cursed_beast", 4, 2.2, E, 4), g("harpy", 12, 0.9, A, 6), g("goblin_runner", 22, 0.4, N, 10)]},
        {"groups": [g("siege_brute", 3, 3.5, E), g("stone_troll", 3, 4.5, N, 4), g("cursed_beast", 5, 2.0, N, 8), g("dark_shaman", 3, 3.5, E, 10)]},
        {"groups": [g("cursed_beast", 7, 1.8, N), g("stone_troll", 4, 4.0, E, 4), g("harpy", 16, 0.8, A, 6), g("orc_guard", 14, 0.85, E, 8)]},
    ]
    write(road_level("frostpeak_01", 81, routes, river, [{"route": "north"}, {"route": "east"}], 600, 16,
                     scale(waves, FACTOR["frostpeak_01"])))


# ----------------------------------------------- Frostpeak 2: Snowbound Ruins

def frostpeak_02():
    rect = [-35, -28, 35, 28]  # 20 x 16 cells
    # Two runs of a buried watchtower wall: one hangs from the north edge, one
    # rises from the south, each broken once, so the walk bends like an S;
    # boulders lie about. Two entrances: west and north.
    wall = [[7, r] for r in range(0, 10) if r != 4] + [[12, r] for r in range(6, 16) if r != 12]
    ruins = [[4, 11], [15, 3], [16, 12], [3, 4]]
    rocks = [[2, 13], [17, 1], [9, 12], [10, 3], [5, 7]]
    blocked = [[c, r, "wall"] for c, r in wall] + [[c, r, "ruin"] for c, r in ruins] + rocks
    W, N = "west", "north"
    waves = [
        {"groups": [g("goblin_runner", 18, 0.25, W)]},
        {"groups": [g("goblin_runner", 18, 0.25, N), g("orc_guard", 4, 1.8, W, 5)]},
        {"groups": [g("harpy", 6, 1.5, N), g("orc_guard", 6, 1.2, W, 3)]},
        {"groups": [g("cursed_beast", 2, 2.6, W), g("goblin_runner", 24, 0.25, N, 3)]},
        {"groups": [g("stone_troll", 1, 5.0, N), g("siege_brute", 2, 4.0, W, 3), g("goblin_runner", 21, 0.25, N, 8)]},
        {"groups": [g("cursed_beast", 2, 2.4, N), g("orc_guard", 10, 1.0, W, 3), g("goblin_runner", 24, 0.25, N, 6)]},
        {"groups": [g("stone_troll", 2, 5.0, W), g("siege_brute", 3, 3.5, N, 4), g("dark_shaman", 2, 4.0, N, 8)]},
        {"groups": [g("cursed_beast", 2, 2.2, W), g("siege_brute", 3, 3.5, N, 4), g("orc_guard", 10, 0.9, N, 8)]},
        {"groups": [g("stone_troll", 3, 4.5, N), g("siege_brute", 5, 3.0, W, 3), g("cursed_beast", 2, 2.2, N, 8), g("orc_guard", 12, 0.85, W, 10)]},
        {"groups": [g("cursed_beast", 3, 1.9, W), g("stone_troll", 3, 4.5, N, 4), g("harpy", 5, 1.2, W, 6), g("siege_brute", 4, 3.2, N, 8), g("goblin_runner", 36, 0.25, W, 10)]},
    ]
    level = {
        "id": "frostpeak_02", "name_key": "level.frostpeak_02.name", "region": "frostpeak",
        "mode": "open_field", "start_gold": 400, "lives": 20, "towers": ALL_TOWERS, "abilities": ABILITIES,
        "field": {"rect": rect, "cell": 3.5, "gate": [46, 0],
                  "spawns": {"west": {"cells": [[0, 7], [0, 8]], "entry": [-52, 0]},
                             "north": {"cells": [[3, 0], [4, 0]], "entry": [-20, -44]}},
                  "goals": [[19, 7], [19, 8]], "blocked": blocked},
        "world": {"size": 132, "seed": 82, "biome": "frostpeak", "time": "morning",
                  "objective": {"pos": [56, 0]}, "camera": {"focus": [2, 0], "bounds": [-50, -46, 54, 46]}},
        "waves": scale(waves, FACTOR["frostpeak_02"]),
    }
    write(level)


# ---------------------------------------------------- Frostpeak 3: Summit Gate

def frostpeak_03():
    tail = [[8, 14], [-2, 26], [4, 36], [0, 44]]
    routes = {
        "west": {"points": [[-66, -8], [-48, -14], [-34, -4], [-18, -2], [-8, -10], [4, -2]] + tail},
        "north": {"points": [[10, -66], [14, -50], [2, -38], [8, -24], [-8, -10], [4, -2]] + tail},
        "east": {"points": [[66, -20], [50, -26], [38, -12], [24, -14], [16, 0]] + tail},
        "air": {"points": [[66, -20], [8, 0], [0, 44]], "air": True},
    }
    river = [[-24, -150], [-20, -66], [-26, -30], [-20, 0], [-25, 30], [-21, 66], [-24, 150]]
    W, N, E, A = "west", "north", "east", "air"
    waves = [
        {"groups": [g("orc_guard", 6, 1.4, N), g("goblin_runner", 10, 0.7, W, 3)]},
        {"groups": [g("harpy", 8, 1.2, A), g("cursed_beast", 2, 2.6, E, 3)]},
        {"groups": [g("stone_troll", 1, 5.0, W), g("orc_guard", 8, 1.2, E, 3), g("goblin_runner", 12, 0.5, N, 6)]},
        {"groups": [g("cursed_beast", 3, 2.4, N), g("goblin_archer", 6, 1.5, W, 3), g("harpy", 6, 1.3, A, 6)]},
        {"groups": [g("stone_troll", 2, 5.0, E), g("dark_shaman", 2, 4.0, N, 4), g("goblin_runner", 18, 0.45, W, 6)]},
        {"groups": [g("siege_brute", 2, 4.0, N), g("cursed_beast", 4, 2.2, W, 4), g("harpy", 10, 1.0, A, 6)]},
        {"groups": [g("stone_troll", 3, 4.5, W), g("orc_guard", 12, 0.9, E, 3), g("dark_shaman", 2, 4.0, N, 8)]},
        {"groups": [g("cursed_beast", 5, 2.0, E), g("siege_brute", 3, 3.5, W, 4), g("goblin_runner", 22, 0.4, N, 8)]},
        {"groups": [g("harpy", 16, 0.8, A), g("stone_troll", 3, 4.5, N, 4), g("cursed_beast", 4, 2.2, W, 8)]},
        {"groups": [g("siege_brute", 4, 3.2, E), g("orc_guard", 14, 0.85, W, 3), g("dark_shaman", 3, 3.5, N, 8), g("goblin_archer", 8, 1.3, E, 10)]},
        {"groups": [g("stone_troll", 4, 4.0, N), g("cursed_beast", 6, 1.9, E, 4), g("harpy", 14, 0.85, A, 6), g("goblin_runner", 26, 0.4, W, 10)]},
        {"groups": [g("cursed_beast", 7, 1.8, W), g("siege_brute", 4, 3.2, N, 4), g("stone_troll", 4, 4.0, E, 8), g("orc_guard", 16, 0.8, N, 10)]},
        {"groups": [g("stone_troll", 5, 3.8, E), g("cursed_beast", 7, 1.8, N, 4), g("harpy", 18, 0.8, A, 6), g("dark_shaman", 4, 3.2, W, 10)]},
        {"boss": True, "groups": [g("ancient_dragon", 1, 1.0, A, 6), g("orc_guard", 14, 1.0, N), g("stone_troll", 4, 4.5, W, 8),
                                  g("cursed_beast", 6, 2.2, E, 10), g("harpy", 14, 0.9, A, 12), g("goblin_runner", 24, 0.4, W, 14)]},
    ]
    write(road_level("frostpeak_03", 83, routes, river, [{"route": "west"}], 640, 18,
                     scale(waves, FACTOR["frostpeak_03"]), focus=(0, -6), time="evening"))


# wave size factors per level (tuned with the balance bot)
FACTOR = {"frostpeak_01": 1.55, "frostpeak_02": 1.2, "frostpeak_03": 1.75}

if __name__ == "__main__":
    frostpeak_01()
    frostpeak_02()
    frostpeak_03()
