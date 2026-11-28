"""Generate the Crystal Caves set dressing of level 9 (offline, deterministic, standard library only).

Usage: python tools/place_crystal_decor.py [--check] [--report] [--out FILE]

Reads scenes/levels/layouts/l9_crystal_caves.layout.txt and the zones, home points (banana peel homes included),
spawn, event anchors and pen gates (with their slots) of scenes/levels/l9_crystal_caves.tscn and writes
scenes/levels/decor/l9_crystal_decor.tscn (root CrystalDecor, y-sorted, instanced once under Actors of the level).
Every prop is a walk-through DecorProp without physics, textured from assets/graphics/crystal-derived/
(tools/derive_crystal_art.gd):

- Walls: dark cave rock walls on the land cells along the cave edge (next to the dark cave water).
- Crystals: crystal clusters (three colours) on land cells, each with a soft additive halo (CrystalGlow, pulse period
  of two seconds or more) in the Glows node, which sorts behind every actor.
- Rocks: small cave rocks on land cells.
- Pool glows: a large cyan halo (CrystalGlow) over every inland pool, so the dark cave water shimmers.

No prop's sprite rectangle touches a pen zone rectangle grown by ZONE_MARGIN, every base keeps POINT_CLEARANCE from the
home points, the spawn, the event anchors, the gates and their slots and PATH_CLEARANCE from the walking paths (spawn
to every gate). Bases of one layer keep their min spacing. Tune the parameters below, never the .tscn by hand.
--check exits 1 when the committed scene differs from the generator output; --report prints counts.
Exit codes: 0 ok, 1 --check found a difference.
"""
import argparse
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from common import REPO  # noqa: E402
from validate_level_art import parse_nodes  # noqa: E402

LEVEL_SCENE = "scenes/levels/l9_crystal_caves.tscn"
LAYOUT = "scenes/levels/layouts/l9_crystal_caves.layout.txt"
OUT = "scenes/levels/decor/l9_crystal_decor.tscn"
CELL = 128
LAND = ".,#"
ZONE_MARGIN = 32
POINT_CLEARANCE = 130
PATH_CLEARANCE = 150
# Pens keep clear of every prop; the event zones (stampede lane, slick, parrot and monkey spots) may hold walk-through
# props, so the middle of the cave does not stay bare.
PENS = ("crystal_pool", "glow_pool", "lantern_nook", "mine_cart", "frost_hollow")
DECOR_SCENE = "res://scenes/levels/props/decor_prop.tscn"
GLOW_SCRIPT = "res://scripts/levels/crystal_glow.gd"
ART = "res://assets/graphics/crystal-derived/%s.png"
# Texture key: (resource path, png width, height).
TEXTURES = {
    "cave_rock_wall": (ART % "cave_rock_wall", 294, 160),
    "cave_rock_small": (ART % "cave_rock_small", 146, 92),
    "crystal_cluster_a": (ART % "crystal_cluster_a", 210, 232),
    "crystal_cluster_b": (ART % "crystal_cluster_b", 208, 200),
    "crystal_cluster_c": (ART % "crystal_cluster_c", 181, 181),
    "crystal_glow": (ART % "crystal_glow", 192, 192),
}
CRYSTALS = ("crystal_cluster_a", "crystal_cluster_b", "crystal_cluster_c")
# Glow tint per crystal texture (r, g, b).
GLOW_TINT = {"crystal_cluster_a": (0.5, 0.95, 1.0), "crystal_cluster_b": (0.75, 0.6, 1.0),
             "crystal_cluster_c": (1.0, 0.6, 0.85)}
# Scattered layer: (texture or "crystal", scale range, min spacing, keep every n-th candidate, max count, cells).
LAYERS = {
    "Walls": ("cave_rock_wall", (0.62, 0.78), 300, 1, 26, "edge"),
    "Crystals": ("crystal", (0.5, 0.66), 270, 1, 30, "land"),
    "Rocks": ("cave_rock_small", (0.55, 0.7), 360, 3, 12, "land"),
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
    """Zones {id: (x0, y0, x1, y1)}, points {name: (x, y)} (home points, spawn, anchors, gates and slots) and gates
    {name: (x, y)}."""
    text = (Path(root) / LEVEL_SCENE).read_text(encoding="utf-8")
    sizes = {m.group(1): (float(m.group(2)), float(m.group(3))) for m in SUB_RE.finditer(text)}
    zones, points, zone_pos, gates = {}, {}, {}, {}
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
        elif parent == "Actors" and props.get("script", "") == 'ExtResource("14_pen")':
            gates[name] = _vec(props.get("position"))
            points["Actors/%s" % name] = gates[name]
        elif parent.startswith("Actors/") and parent.split("/", 1)[1] in gates and name.startswith("Slot"):
            gx, gy = gates[parent.split("/", 1)[1]]
            sx, sy = _vec(props.get("position"))
            points["%s/%s" % (parent, name)] = (gx + sx, gy + sy)
    return {"zones": zones, "points": points, "gates": gates}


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


def pool_glows(rows: list) -> list:
    """One halo per inland pool: (name, centre, scale) covering the pool."""
    out = []
    size = TEXTURES["crystal_glow"][1]
    for i, group in enumerate(pools(rows), start=1):
        xs = [c[0] for c in group]
        ys = [c[1] for c in group]
        cx = (min(xs) + max(xs) + 1) * CELL / 2.0
        cy = (min(ys) + max(ys) + 1) * CELL / 2.0
        sx = round((max(xs) - min(xs) + 1) * CELL * 1.1 / size, 3)
        sy = round((max(ys) - min(ys) + 1) * CELL * 1.1 / size, 3)
        out.append(("PoolGlow%02d" % i, (round(cx), round(cy)), (sx, sy)))
    return out


def candidates(rows: list, kind: str) -> list:
    land = [(x, y) for y in range(len(rows)) for x in range(len(rows[y])) if is_land(rows, x, y)]
    if kind == "land":
        return land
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
    for zone_id, zone in level["zones"].items():
        if zone_id in PENS and _overlaps(rect, _grown(zone)):
            return False
    for px, py in level["points"].values():
        if (base[0] - px) ** 2 + (base[1] - py) ** 2 < POINT_CLEARANCE ** 2:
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
            use = CRYSTALS[_hash(x, y, salt + 30) % len(CRYSTALS)] if tex == "crystal" else tex
            scale = round(scales[0] + (scales[1] - scales[0]) * _unit(x, y, salt + 10), 3)
            base = (round(x * CELL + CELL / 2 + (_unit(x, y, salt + 5) - 0.5) * 40), round(y * CELL + CELL * 0.8))
            rect = sprite_rect(base, use, scale)
            if not _free(base, rect, level) or not _spaced(base, [p[2] for p in out[layer]], spacing):
                continue
            if not _spaced(base, taken, 130):
                continue
            out[layer].append(("%s%03d" % (layer, len(out[layer]) + 1), use, base, scale, _unit(x, y, salt + 20) < 0.5))
            taken.append(base)
    return out


def glow_for(prop) -> dict:
    """Halo of a crystal prop: position, scale, tint, pulse rate (at most 0.45 Hz) and phase."""
    _name, tex, (x, y), scale, _flip = prop
    _path, _w, h = TEXTURES[tex]
    return {"pos": (x, round(y - h * scale * 0.35)), "scale": (round(scale * 1.9, 3), round(scale * 1.5, 3)),
            "tint": GLOW_TINT[tex], "hz": round(0.22 + 0.2 * _unit(x, y, 41), 3), "phase": round(6.283 * _unit(x, y, 43), 3)}


def generate(root: Path = REPO) -> str:
    rows = read_layout(root)
    layout = place(rows, read_level(root))
    used = sorted({p[1] for props in layout.values() for p in props} | {"crystal_glow"})
    lines = ['[gd_scene load_steps=%d format=3]' % (4 + len(used)), '',
             '[ext_resource type="PackedScene" path="%s" id="2_decor"]' % DECOR_SCENE,
             '[ext_resource type="Script" path="%s" id="3_glow"]' % GLOW_SCRIPT]
    for tex in used:
        lines.append('[ext_resource type="Texture2D" path="%s" id="t_%s"]' % (TEXTURES[tex][0], tex))
    lines += ['', '[sub_resource type="CanvasItemMaterial" id="Additive"]', 'blend_mode = 1',
              '', '[node name="CrystalDecor" type="Node2D"]', 'y_sort_enabled = true',
              '', '[node name="Glows" type="Node2D" parent="."]']
    for prop in layout["Crystals"]:
        glow = glow_for(prop)
        lines += ['', '[node name="Glow%s" type="Sprite2D" parent="Glows"]' % prop[0][len("Crystals"):],
                  'self_modulate = Color(%s, %s, %s, 1)' % glow["tint"], 'material = SubResource("Additive")',
                  'position = Vector2(%d, %d)' % glow["pos"], 'scale = Vector2(%s, %s)' % glow["scale"],
                  'texture = ExtResource("t_crystal_glow")', 'script = ExtResource("3_glow")',
                  'pulse_hz = %s' % glow["hz"], 'phase = %s' % glow["phase"]]
    for name, (x, y), (sx, sy) in pool_glows(rows):
        lines += ['', '[node name="%s" type="Sprite2D" parent="Glows"]' % name,
                  'self_modulate = Color(0.45, 0.85, 1.0, 1)', 'material = SubResource("Additive")',
                  'position = Vector2(%d, %d)' % (x, y), 'scale = Vector2(%s, %s)' % (sx, sy),
                  'texture = ExtResource("t_crystal_glow")', 'script = ExtResource("3_glow")',
                  'pulse_hz = 0.25', 'alpha_min = 0.3', 'alpha_max = 0.5', 'phase = %s' % round(1.7 * len(name) + x * 0.001, 3)]
    for _layer, props in layout.items():
        for name, tex, (x, y), scale, flip in props:
            lines += ['', '[node name="%s" parent="." groups=["prop"] instance=ExtResource("2_decor")]' % name,
                      'position = Vector2(%d, %d)' % (x, y), 'texture = ExtResource("t_%s")' % tex,
                      'sprite_scale = %s' % scale]
            if flip:
                lines.append('scale = Vector2(-1, 1)')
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
        print("Pool glows: %d" % len(pool_glows(read_layout())))
    if opts.check:
        current = (REPO / OUT).read_text(encoding="utf-8") if (REPO / OUT).is_file() else ""
        if current != text:
            print("%s is out of date: rerun python tools/place_crystal_decor.py" % OUT)
            return 1
        print("%s is up to date" % OUT)
        return 0
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text, encoding="utf-8", newline="\n")
    print("WROTE %s" % target)
    return 0


if __name__ == "__main__":
    sys.exit(main())
