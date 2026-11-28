"""Generate the Bamboo Hot Springs set dressing of level 8 (offline, deterministic, standard library only).

Usage: python tools/place_bamboo_decor.py [--check] [--report] [--out FILE]

Reads scenes/levels/layouts/l8_bamboo_hot_springs.layout.txt and the zones, home points, spawn, event anchors, pen
gates (with their slots) and geyser vents of scenes/levels/l8_bamboo_hot_springs.tscn and writes
scenes/levels/decor/l8_bamboo_decor.tscn (root BambooDecor, y-sorted, instanced once under Actors of the level). Every
prop is a walk-through prop without physics, textured from assets/graphics/bamboo-derived/
(tools/derive_bamboo_art.gd):

- Bamboo: tall bamboo stands (SwayProp with canopy fade) on land cells.
- Clumps: low bamboo clumps (SwayProp) on land cells.
- Rims: mossy stone rims (DecorProp) on the land cells around the inland steam pools.
- Steam: slow steam drift (CPUParticles2D, white puffs) over every inland pool, drawn above the actors.

No standing prop's sprite rectangle touches a zone rectangle grown by ZONE_MARGIN, every base keeps POINT_CLEARANCE
from the home points, the spawn, the event anchors, the gates and their slots, VENT_CLEARANCE from every geyser vent
and PATH_CLEARANCE from the walking paths (spawn to every gate). Bases of one layer keep their min spacing. Tune the
parameters below, never the .tscn by hand. --check exits 1 when the committed scene differs from the generator
output; --report prints counts. Exit codes: 0 ok, 1 --check found a difference.
"""
import argparse
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from common import REPO  # noqa: E402
from validate_level_art import parse_nodes  # noqa: E402

LEVEL_SCENE = "scenes/levels/l8_bamboo_hot_springs.tscn"
LAYOUT = "scenes/levels/layouts/l8_bamboo_hot_springs.layout.txt"
OUT = "scenes/levels/decor/l8_bamboo_decor.tscn"
CELL = 128
LAND = ".,#"
ZONE_MARGIN = 32
POINT_CLEARANCE = 120
VENT_CLEARANCE = 200
PATH_CLEARANCE = 150
PENS = ("bath_house", "moss_garden", "bamboo_pen", "cool_grotto")
SWAY_SCENE = "res://scenes/levels/props/sway_prop.tscn"
DECOR_SCENE = "res://scenes/levels/props/decor_prop.tscn"
PUFF = "res://assets/graphics/smoke/PNG/White puff/whitePuff05.png"
ART = "res://assets/graphics/bamboo-derived/%s.png"
# Texture key: (resource path, png width, height).
TEXTURES = {
    "bamboo_stalks": (ART % "bamboo_stalks", 264, 472),
    "bamboo_clump": (ART % "bamboo_clump", 214, 302),
    "pool_rim": (ART % "pool_rim", 217, 102),
}
# Scattered layer: (texture, scale range, min spacing, keep every n-th candidate, max count, candidate cells).
LAYERS = {
    "Bamboo": ("bamboo_stalks", (0.52, 0.64), 420, 2, 16, "edge"),
    "Clumps": ("bamboo_clump", (0.5, 0.62), 330, 2, 16, "land"),
    "Rims": ("pool_rim", (0.6, 0.72), 170, 1, 14, "pool"),
}
NEIGHBOURS = tuple((dx, dy) for dy in (-1, 0, 1) for dx in (-1, 0, 1) if dx or dy)

VEC_RE = re.compile(r"Vector2\(([-0-9.]+), ([-0-9.]+)\)")
SUB_RE = re.compile(r'^\[sub_resource type="RectangleShape2D" id="([^"]+)"\]\s*\nsize = Vector2\(([-0-9.]+), ([-0-9.]+)\)',
                    re.M)


def read_layout(root: Path = REPO) -> list:
    text = (Path(root) / LAYOUT).read_text(encoding="utf-8").replace("\r", "")
    return [row for row in text.split("\n") if row.strip() != ""]


def is_land(rows: list, x: int, y: int) -> bool:
    if y < 0 or y >= len(rows) or x < 0 or x >= len(rows[y]):
        return False
    return rows[y][x] in LAND


def _vec(raw: str):
    match = VEC_RE.search(raw or "")
    return (float(match.group(1)), float(match.group(2))) if match else (0.0, 0.0)


def read_level(root: Path = REPO) -> dict:
    """Zones {id: (x0, y0, x1, y1)}, points {name: (x, y)} (home points, spawn, anchors, gates and slots), vents
    {name: (x, y)} and gates {name: (x, y)}."""
    text = (Path(root) / LEVEL_SCENE).read_text(encoding="utf-8")
    sizes = {m.group(1): (float(m.group(2)), float(m.group(3))) for m in SUB_RE.finditer(text)}
    zones, points, zone_pos, gates, vents = {}, {}, {}, {}, {}
    for node in parse_nodes(text):
        attrs, props = node["attrs"], node["props"]
        parent = attrs.get("parent", "")
        name = attrs.get("name", "")
        if parent == "Zones":
            zone_pos[name] = _vec(props.get("position"))
        elif parent.startswith("Zones/") and "shape" in props:
            zone = parent.split("/", 1)[1]
            sub = re.search(r'SubResource\("([^"]+)"\)', props["shape"]).group(1)
            w, h = sizes[sub]
            cx, cy = zone_pos[zone]
            zones[zone] = (cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2)
        elif parent in ("HomePoints", "EventAnchors") or (parent == "Markers" and name == "Spawn"):
            points["%s/%s" % (parent, name)] = _vec(props.get("position"))
        elif parent == "Vents":
            vents[name] = _vec(props.get("position"))
        elif parent == "Actors" and props.get("script", "") == 'ExtResource("14_pen")':
            gates[name] = _vec(props.get("position"))
            points["Actors/%s" % name] = gates[name]
        elif parent.startswith("Actors/") and parent.split("/", 1)[1] in gates and name.startswith("Slot"):
            gx, gy = gates[parent.split("/", 1)[1]]
            sx, sy = _vec(props.get("position"))
            points["%s/%s" % (parent, name)] = (gx + sx, gy + sy)
    return {"zones": zones, "points": points, "vents": vents, "gates": gates}


def paths(level: dict) -> list:
    """Walking paths as segments: the spawn to every gate."""
    spawn = level["points"]["Markers/Spawn"]
    return [(spawn, gate) for _name, gate in sorted(level["gates"].items())]


def _hash(x: int, y: int, salt: int = 0) -> int:
    return (((x + salt * 31) * 73856093) ^ ((y + salt * 17) * 19349663)) & 0x7FFFFFFF


def _unit(x: int, y: int, salt: int) -> float:
    return (_hash(x, y, salt) % 1000) / 1000.0


def pool_cells(rows: list) -> list:
    """Inland water cells: water cells not connected to the map border through water (4-neighbours)."""
    h, w = len(rows), max(len(r) for r in rows)
    sea = set()
    todo = [(x, y) for y in range(h) for x in range(w) if (x in (0, w - 1) or y in (0, h - 1)) and not is_land(rows, x, y)]
    while todo:
        x, y = todo.pop()
        if (x, y) in sea or x < 0 or y < 0 or x >= w or y >= h or is_land(rows, x, y):
            continue
        sea.add((x, y))
        todo += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
    return [(x, y) for y in range(h) for x in range(w) if not is_land(rows, x, y) and (x, y) not in sea]


def pools(rows: list) -> list:
    """Inland pools as sorted lists of cells (4-connected groups)."""
    left = set(pool_cells(rows))
    out = []
    while left:
        start = min(left, key=lambda c: (c[1], c[0]))
        group, todo = [], [start]
        while todo:
            c = todo.pop()
            if c not in left:
                continue
            left.discard(c)
            group.append(c)
            x, y = c
            todo += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
        out.append(sorted(group, key=lambda c: (c[1], c[0])))
    return sorted(out, key=lambda g: (g[0][1], g[0][0]))


def candidates(rows: list, kind: str) -> list:
    land = [(x, y) for y in range(len(rows)) for x in range(len(rows[y])) if is_land(rows, x, y)]
    if kind == "land":
        return land
    if kind == "pool":
        water = set(pool_cells(rows))
        return [(x, y) for x, y in land if any((x + dx, y + dy) in water for dx, dy in NEIGHBOURS)]
    return [(x, y) for x, y in land if any(not is_land(rows, x + dx, y + dy) for dx, dy in NEIGHBOURS)]


def sprite_rect(base, texture: str, scale: float):
    _path, w, h = TEXTURES[texture]
    bx, by = base
    return (bx - w * scale / 2.0, by - h * scale, bx + w * scale / 2.0, by)


def _overlaps(a, b) -> bool:
    return a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3]


def _grown(zone):
    zx0, zy0, zx1, zy1 = zone
    return (zx0 - ZONE_MARGIN, zy0 - ZONE_MARGIN, zx1 + ZONE_MARGIN, zy1 + ZONE_MARGIN)


def _seg_dist(p, a, b) -> float:
    ax, ay = a
    bx, by = b
    px, py = p
    dx, dy = bx - ax, by - ay
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / float(dx * dx + dy * dy or 1)))
    qx, qy = ax + t * dx - px, ay + t * dy - py
    return (qx * qx + qy * qy) ** 0.5


def _free(base, rect, level: dict) -> bool:
    for zone in level["zones"].values():
        if _overlaps(rect, _grown(zone)):
            return False
    for px, py in level["points"].values():
        if (base[0] - px) ** 2 + (base[1] - py) ** 2 < POINT_CLEARANCE ** 2:
            return False
    for vx, vy in level["vents"].values():
        if (base[0] - vx) ** 2 + (base[1] - vy) ** 2 < VENT_CLEARANCE ** 2:
            return False
    return all(_seg_dist(base, a, b) >= PATH_CLEARANCE for a, b in paths(level))


def _spaced(base, placed: list, spacing: float) -> bool:
    return all((base[0] - p[0]) ** 2 + (base[1] - p[1]) ** 2 >= spacing ** 2 for p in placed)


def place(rows: list, level: dict) -> dict:
    """{layer: [(name, texture, (x, y), scale, flip)]} in a deterministic order."""
    out = {}
    taken = []
    for salt, layer in enumerate(LAYERS, start=1):
        tex, scales, spacing, every, limit, kind = LAYERS[layer]
        out[layer] = []
        pool = sorted(candidates(rows, kind), key=lambda c: (_hash(c[0], c[1], salt), c[0], c[1]))
        for i, (x, y) in enumerate(pool):
            if i % every or len(out[layer]) >= limit:
                continue
            scale = round(scales[0] + (scales[1] - scales[0]) * _unit(x, y, salt + 10), 3)
            base = (round(x * CELL + CELL / 2 + (_unit(x, y, salt + 5) - 0.5) * 40), round(y * CELL + CELL * 0.8))
            rect = sprite_rect(base, tex, scale)
            if not _free(base, rect, level) or not _spaced(base, [p[2] for p in out[layer]], spacing):
                continue
            if not _spaced(base, taken, 140):
                continue
            out[layer].append(("%s%03d" % (layer, len(out[layer]) + 1), tex, base, scale, _unit(x, y, salt + 20) < 0.5))
            taken.append(base)
    return out


def steam_spots(rows: list) -> list:
    """One steam drift per inland pool: (name, centre, half extents)."""
    out = []
    for i, group in enumerate(pools(rows), start=1):
        xs = [c[0] for c in group]
        ys = [c[1] for c in group]
        cx = (min(xs) + max(xs) + 1) * CELL / 2.0
        cy = (min(ys) + max(ys) + 1) * CELL / 2.0
        out.append(("Steam%02d" % i, (round(cx), round(cy)), ((max(xs) - min(xs) + 1) * CELL / 2.0 - 24,
                                                               (max(ys) - min(ys) + 1) * CELL / 2.0 - 24)))
    return out


def generate(root: Path = REPO) -> str:
    rows = read_layout(root)
    layout = place(rows, read_level(root))
    used = sorted({p[1] for props in layout.values() for p in props})
    lines = ['[gd_scene load_steps=%d format=3]' % (5 + len(used)), '',
             '[ext_resource type="PackedScene" path="%s" id="1_sway"]' % SWAY_SCENE,
             '[ext_resource type="PackedScene" path="%s" id="2_decor"]' % DECOR_SCENE,
             '[ext_resource type="Texture2D" path="%s" id="t_puff"]' % PUFF]
    for tex in used:
        lines.append('[ext_resource type="Texture2D" path="%s" id="t_%s"]' % (TEXTURES[tex][0], tex))
    lines += ['', '[sub_resource type="Gradient" id="SteamRamp"]',
              'offsets = PackedFloat32Array(0, 0.35, 1)',
              'colors = PackedColorArray(0.93, 0.98, 0.96, 0, 0.93, 0.98, 0.96, 0.4, 0.93, 0.98, 0.96, 0)',
              '', '[node name="BambooDecor" type="Node2D"]', 'y_sort_enabled = true',
              '', '[node name="Steam" type="Node2D" parent="."]', 'z_index = 2', 'z_as_relative = false']
    for name, (x, y), (ex, ey) in steam_spots(rows):
        lines += ['', '[node name="%s" type="CPUParticles2D" parent="Steam"]' % name, 'position = Vector2(%d, %d)' % (x, y),
                  'amount = 7', 'lifetime = 3.0', 'preprocess = 3.0', 'texture = ExtResource("t_puff")',
                  'emission_shape = 3', 'emission_rect_extents = Vector2(%s, %s)' % (ex, ey),
                  'direction = Vector2(0, -1)', 'spread = 20.0', 'gravity = Vector2(4, -10)',
                  'initial_velocity_min = 10.0', 'initial_velocity_max = 22.0', 'scale_amount_min = 0.3',
                  'scale_amount_max = 0.5', 'color_ramp = SubResource("SteamRamp")']
    for layer, props in layout.items():
        for name, tex, (x, y), scale, flip in props:
            if layer == "Rims":
                lines += ['', '[node name="%s" parent="." groups=["prop"] instance=ExtResource("2_decor")]' % name,
                          'position = Vector2(%d, %d)' % (x, y), 'texture = ExtResource("t_%s")' % tex,
                          'sprite_scale = %s' % scale]
                if flip:
                    lines.append('scale = Vector2(-1, 1)')
                continue
            lines += ['', '[node name="%s" parent="." groups=["prop"] instance=ExtResource("1_sway")]' % name,
                      'position = Vector2(%d, %d)' % (x, y), 'texture = ExtResource("t_%s")' % tex,
                      'sprite_scale = %s' % scale, 'shadow_width_share = 0.6']
            if layer == "Bamboo":
                lines.append('occlusion_fade = true')
            if flip:
                lines.append('flip_h = true')
    return "\n".join(lines) + "\n"


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--report", action="store_true")
    parser.add_argument("--out", default="")
    opts = parser.parse_args(argv)
    text = generate()
    target = Path(opts.out) if opts.out else REPO / OUT
    if opts.report:
        layout = place(read_layout(), read_level())
        for layer, props in layout.items():
            print("%s: %d" % (layer, len(props)))
        print("Steam: %d" % len(steam_spots(read_layout())))
    if opts.check:
        current = (REPO / OUT).read_text(encoding="utf-8") if (REPO / OUT).is_file() else ""
        if current != text:
            print("%s is out of date: rerun python tools/place_bamboo_decor.py" % OUT)
            return 1
        print("%s is up to date" % OUT)
        return 0
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text, encoding="utf-8", newline="\n")
    print("WROTE %s" % target)
    return 0


if __name__ == "__main__":
    sys.exit(main())
