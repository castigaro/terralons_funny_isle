"""Generate the Mangrove Marsh set dressing of level 6 (offline, deterministic, standard library only).

Usage: python tools/place_mangrove_decor.py [--check] [--report] [--out FILE]

Reads scenes/levels/layouts/l6_mangrove_marsh.layout.txt and the zones, home points, spawn, event anchors and pen
gates (with their slots) of scenes/levels/l6_mangrove_marsh.tscn and writes scenes/levels/decor/l6_mangrove_decor.tscn
(root MangroveDecor, y-sorted, instanced once under Actors of the level). Every prop is a walk-through SwayProp
(footprint_radius 0) with a texture of assets/graphics/mangrove-derived/ (tools/derive_mangrove_art.gd):

- Tree: mangrove trees standing in the water on their stilt roots, on water cells next to the coast (outer ring,
  inlets and ponds), canopy fade on so a crown never hides play.
- Roots: root clumps with a cut stump on coast cells of the mud.
- Reeds: cattail reeds at the water's edge, on coast cells and on water cells next to the coast.

No sprite rectangle touches a zone rectangle grown by ZONE_MARGIN, and every base keeps POINT_CLEARANCE from the
home points, the spawn, the event anchors, the gates and their slots. Bases of one layer keep MIN_SPACING. Decor
carries no physics node. Tune the parameters below, never the .tscn by hand. --check exits 1 when the committed
scene differs from the generator output; --report prints counts.
Exit codes: 0 ok, 1 --check found a difference.
"""
import argparse
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from common import REPO  # noqa: E402
from validate_level_art import parse_nodes  # noqa: E402

LEVEL_SCENE = "scenes/levels/l6_mangrove_marsh.tscn"
LAYOUT = "scenes/levels/layouts/l6_mangrove_marsh.layout.txt"
OUT = "scenes/levels/decor/l6_mangrove_decor.tscn"
CELL = 128
LAND = ".,#"
ZONE_MARGIN = 32
POINT_CLEARANCE = 110
SWAY_SCENE = "res://scenes/levels/props/sway_prop.tscn"
ART = "res://assets/graphics/mangrove-derived/%s.png"
# Layer: (texture, png width, height, scale range, shadow width share, occlusion fade, min spacing, keep every n-th).
LAYERS = {
    "Tree": ("mangrove_tree", 424, 375, (0.5, 0.62), 0.6, True, 330, 2),
    "Roots": ("mangrove_roots", 300, 210, (0.38, 0.48), 0.8, False, 300, 3),
    "Reeds": ("reeds", 168, 243, (0.42, 0.55), 0.7, False, 200, 3),
}
# Trees stand this far into the water from the cell centre towards the open water (px).
TREE_SHIFT = 26
SIDES = ((0, -1), (0, 1), (-1, 0), (1, 0))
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
    """Zones {id: (x0, y0, x1, y1)} and points {name: (x, y)} (home points, spawn, anchors, gates and slots)."""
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
    return {"zones": zones, "points": points}


def _hash(x: int, y: int, salt: int = 0) -> int:
    return (((x + salt * 31) * 73856093) ^ ((y + salt * 17) * 19349663)) & 0x7FFFFFFF


def _unit(x: int, y: int, salt: int) -> float:
    return (_hash(x, y, salt) % 1000) / 1000.0


def coast_land(rows: list) -> list:
    """Land cells with water on a side or a diagonal, row by row."""
    return [(x, y) for y in range(len(rows)) for x in range(len(rows[y]))
            if is_land(rows, x, y) and any(not is_land(rows, x + dx, y + dy) for dx, dy in NEIGHBOURS)]


def coast_water(rows: list) -> list:
    """Water cells inside the layout with land on a side, row by row; with the direction away from that land."""
    out = []
    for y in range(len(rows)):
        for x in range(len(rows[y])):
            if is_land(rows, x, y):
                continue
            land = [(dx, dy) for dx, dy in SIDES if is_land(rows, x + dx, y + dy)]
            if land:
                ax = -sum(dx for dx, _ in land)
                ay = -sum(dy for _, dy in land)
                out.append((x, y, ax, ay))
    return out


def sprite_rect(base, layer: str, scale: float):
    _tex, w, h = LAYERS[layer][0], LAYERS[layer][1], LAYERS[layer][2]
    bx, by = base
    return (bx - w * scale / 2.0, by - h * scale, bx + w * scale / 2.0, by)


def _overlaps(a, b) -> bool:
    return a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3]


def _free(base, rect, level: dict) -> bool:
    for zx0, zy0, zx1, zy1 in level["zones"].values():
        if _overlaps(rect, (zx0 - ZONE_MARGIN, zy0 - ZONE_MARGIN, zx1 + ZONE_MARGIN, zy1 + ZONE_MARGIN)):
            return False
    for px, py in level["points"].values():
        if (base[0] - px) ** 2 + (base[1] - py) ** 2 < POINT_CLEARANCE ** 2:
            return False
    return True


def _spaced(base, placed: list, spacing: float) -> bool:
    return all((base[0] - p[0]) ** 2 + (base[1] - p[1]) ** 2 >= spacing ** 2 for p in placed)


def place(rows: list, level: dict) -> dict:
    """{layer: [(name, (x, y), scale, flip)]} in a deterministic order."""
    out = {name: [] for name in LAYERS}
    candidates = {
        "Tree": [(x, y, (x * CELL + CELL / 2 + ax * TREE_SHIFT, y * CELL + CELL / 2 + ay * TREE_SHIFT + CELL / 2))
                 for x, y, ax, ay in coast_water(rows)],
        "Roots": [(x, y, (x * CELL + CELL / 2, y * CELL + CELL * 0.75)) for x, y in coast_land(rows)],
        "Reeds": [(x, y, (x * CELL + CELL / 2 + (_unit(x, y, 5) - 0.5) * 60, y * CELL + CELL * 0.8))
                  for x, y in coast_land(rows)]
                 + [(x, y, (x * CELL + CELL / 2, y * CELL + CELL * 0.4)) for x, y, _ax, _ay in coast_water(rows)],
    }
    taken = []
    for salt, layer in enumerate(LAYERS, start=1):
        _tex, _w, _h, scales, _share, _fade, spacing, every = LAYERS[layer]
        pool = sorted(candidates[layer], key=lambda c: (_hash(c[0], c[1], salt), c[0], c[1]))
        for i, (x, y, base) in enumerate(pool):
            if i % every:
                continue
            scale = round(scales[0] + (scales[1] - scales[0]) * _unit(x, y, salt + 10), 3)
            base = (round(base[0]), round(base[1]))
            rect = sprite_rect(base, layer, scale)
            if not _free(base, rect, level) or not _spaced(base, [p[1] for p in out[layer]], spacing):
                continue
            if layer != "Tree" and not _spaced(base, taken, 90):
                continue
            out[layer].append(("%s%03d" % (layer, len(out[layer]) + 1), base, scale, _unit(x, y, salt + 20) < 0.5))
            taken.append(base)
    return out


def generate(root: Path = REPO) -> str:
    layout = place(read_layout(root), read_level(root))
    lines = ['[gd_scene load_steps=%d format=3]' % (2 + len(LAYERS)), '',
             '[ext_resource type="PackedScene" path="%s" id="1_sway"]' % SWAY_SCENE]
    for layer, spec in LAYERS.items():
        lines.append('[ext_resource type="Texture2D" path="%s" id="t_%s"]' % (ART % spec[0], spec[0]))
    lines += ['', '[node name="MangroveDecor" type="Node2D"]', 'y_sort_enabled = true']
    for layer, props in layout.items():
        tex, _w, _h, _scales, share, fade, _spacing, _every = LAYERS[layer]
        for name, (x, y), scale, flip in props:
            lines += ['', '[node name="%s" parent="." groups=["prop"] instance=ExtResource("1_sway")]' % name,
                      'position = Vector2(%d, %d)' % (x, y), 'texture = ExtResource("t_%s")' % tex,
                      'sprite_scale = %s' % scale, 'shadow_width_share = %s' % share]
            if fade:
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
    if opts.check:
        current = (REPO / OUT).read_text(encoding="utf-8") if (REPO / OUT).is_file() else ""
        if current != text:
            print("%s is out of date: rerun python tools/place_mangrove_decor.py" % OUT)
            return 1
        print("%s is up to date" % OUT)
        return 0
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text, encoding="utf-8", newline="\n")
    print("WROTE %s" % target)
    return 0


if __name__ == "__main__":
    sys.exit(main())
