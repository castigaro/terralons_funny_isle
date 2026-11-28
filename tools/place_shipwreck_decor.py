"""Generate the Shipwreck Cove set dressing of level 7 (offline, deterministic, standard library only).

Usage: python tools/place_shipwreck_decor.py [--check] [--report] [--out FILE]

Reads scenes/levels/layouts/l7_shipwreck_cove.layout.txt and the zones, home points, spawn, event anchors and pen
gates (with their slots) of scenes/levels/l7_shipwreck_cove.tscn and writes scenes/levels/decor/l7_shipwreck_decor.tscn
(root ShipwreckDecor, y-sorted, instanced once under Actors of the level). Every prop is a walk-through DecorProp
without physics, textured from assets/graphics/shipwreck-derived/ (tools/derive_shipwreck_art.gd) or the theme
driftwood:

- Wreck: the stranded hull and a hull fragment on water cells of the wreck bay next to the coast (fixed spots
  below), with the flat water reflection.
- Rigging: fallen masts with ropes on coast cells.
- Barrels and Crates: barrel piles, single barrels and crates on coast cells.
- Driftwood: driftwood logs on coast cells.
- Deck: feathered deck board patches on the grass (",") cells, in the child node Deck that draws with the ground
  (z index -2) below every actor, ring and marker; patches overlap so no hard rectangle shows.

No standing prop's sprite rectangle touches a zone rectangle grown by ZONE_MARGIN, and every standing base keeps
POINT_CLEARANCE from the home points, the spawn, the event anchors, the gates and their slots. Deck patches keep off
the pen zones only. Bases of one layer keep their min spacing. Tune the parameters below, never the .tscn by hand.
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

LEVEL_SCENE = "scenes/levels/l7_shipwreck_cove.tscn"
LAYOUT = "scenes/levels/layouts/l7_shipwreck_cove.layout.txt"
OUT = "scenes/levels/decor/l7_shipwreck_decor.tscn"
CELL = 128
LAND = ".,#"
GRASS = ","
ZONE_MARGIN = 32
POINT_CLEARANCE = 110
PENS = ("rock_pool", "lifeboat", "hen_crate", "galley")
DECOR_SCENE = "res://scenes/levels/props/decor_prop.tscn"
ART = "res://assets/graphics/shipwreck-derived/%s.png"
THEME = "res://assets/graphics/theme-derived/%s.png"
# Texture key: (resource path, png width, height).
TEXTURES = {
    "wreck_hull": (ART % "wreck_hull", 354, 257),
    "wreck_fragment": (ART % "wreck_fragment", 178, 242),
    "rigging": (ART % "rigging", 318, 160),
    "barrel_pile": (ART % "barrel_pile", 154, 126),
    "barrel": (ART % "barrel", 104, 104),
    "crate": (ART % "crate", 106, 106),
    "deck_planks": (ART % "deck_planks", 320, 224),
    "driftwood_0": (THEME % "driftwood_0@2", 124, 87),
    "driftwood_1": (THEME % "driftwood_1@2", 108, 89),
}
# Wreck pieces at fixed bases in the wreck bay: (texture, base x, base y, scale, flip).
WRECK = [
    ("wreck_hull", 3540, 560, 1.35, False),
    ("wreck_fragment", 2980, 330, 0.95, True),
]
# Scattered layer: (textures, scale range, min spacing, keep every n-th candidate, max count).
LAYERS = {
    "Rigging": (("rigging",), (0.62, 0.72), 900, 5, 3),
    "Barrels": (("barrel_pile", "barrel"), (0.6, 0.72), 360, 3, 10),
    "Crates": (("crate",), (0.6, 0.7), 420, 4, 6),
    "Driftwood": (("driftwood_0", "driftwood_1"), (0.7, 0.85), 420, 4, 8),
}
DECK_SCALE = (0.76, 0.9)
DECK_STRIDE = 1
# Deck patch bases wander this far (px) from the cell centre so the overlapping patches show no grid.
DECK_JITTER = (56, 40)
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


def grass_cells(rows: list) -> list:
    return [(x, y) for y in range(len(rows)) for x in range(len(rows[y])) if rows[y][x] == GRASS]


def sprite_rect(base, texture: str, scale: float):
    _path, w, h = TEXTURES[texture]
    bx, by = base
    return (bx - w * scale / 2.0, by - h * scale, bx + w * scale / 2.0, by)


def _overlaps(a, b) -> bool:
    return a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3]


def _grown(zone):
    zx0, zy0, zx1, zy1 = zone
    return (zx0 - ZONE_MARGIN, zy0 - ZONE_MARGIN, zx1 + ZONE_MARGIN, zy1 + ZONE_MARGIN)


def _free(base, rect, level: dict) -> bool:
    for zone in level["zones"].values():
        if _overlaps(rect, _grown(zone)):
            return False
    for px, py in level["points"].values():
        if (base[0] - px) ** 2 + (base[1] - py) ** 2 < POINT_CLEARANCE ** 2:
            return False
    return True


def _deck_free(rect, level: dict) -> bool:
    return not any(_overlaps(rect, _grown(level["zones"][z])) for z in PENS if z in level["zones"])


def _spaced(base, placed: list, spacing: float) -> bool:
    return all((base[0] - p[0]) ** 2 + (base[1] - p[1]) ** 2 >= spacing ** 2 for p in placed)


def place(rows: list, level: dict) -> dict:
    """{layer: [(name, texture, (x, y), scale, flip)]} in a deterministic order."""
    out = {"Wreck": [], "Deck": []}
    for i, (tex, x, y, scale, flip) in enumerate(WRECK, start=1):
        out["Wreck"].append(("Wreck%03d" % i, tex, (x, y), scale, flip))
    taken = [p[2] for p in out["Wreck"]]
    coast = coast_land(rows)
    for salt, layer in enumerate(LAYERS, start=1):
        textures, scales, spacing, every, limit = LAYERS[layer]
        out[layer] = []
        pool = sorted(coast, key=lambda c: (_hash(c[0], c[1], salt), c[0], c[1]))
        for i, (x, y) in enumerate(pool):
            if i % every or len(out[layer]) >= limit:
                continue
            tex = textures[_hash(x, y, salt + 3) % len(textures)]
            scale = round(scales[0] + (scales[1] - scales[0]) * _unit(x, y, salt + 10), 3)
            base = (round(x * CELL + CELL / 2 + (_unit(x, y, salt + 5) - 0.5) * 40), round(y * CELL + CELL * 0.8))
            rect = sprite_rect(base, tex, scale)
            if not _free(base, rect, level) or not _spaced(base, [p[2] for p in out[layer]], spacing):
                continue
            if not _spaced(base, taken, 150):
                continue
            out[layer].append(("%s%03d" % (layer, len(out[layer]) + 1), tex, base, scale, _unit(x, y, salt + 20) < 0.5))
            taken.append(base)
    for i, (x, y) in enumerate(grass_cells(rows)):
        if i % DECK_STRIDE:
            continue
        _path, _w, h = TEXTURES["deck_planks"]
        scale = round(DECK_SCALE[0] + (DECK_SCALE[1] - DECK_SCALE[0]) * _unit(x, y, 41), 3)
        base = (round(x * CELL + CELL / 2 + (_unit(x, y, 43) - 0.5) * DECK_JITTER[0]),
                round(y * CELL + CELL / 2 + h * scale / 2 + (_unit(x, y, 47) - 0.5) * DECK_JITTER[1]))
        if not _deck_free(sprite_rect(base, "deck_planks", scale), level):
            continue
        out["Deck"].append(("Deck%03d" % (len(out["Deck"]) + 1), "deck_planks", base, scale, _unit(x, y, 53) < 0.5))
    return out


def generate(root: Path = REPO) -> str:
    layout = place(read_layout(root), read_level(root))
    used = sorted({p[1] for props in layout.values() for p in props})
    lines = ['[gd_scene load_steps=%d format=3]' % (2 + len(used)), '',
             '[ext_resource type="PackedScene" path="%s" id="1_decor"]' % DECOR_SCENE]
    for tex in used:
        lines.append('[ext_resource type="Texture2D" path="%s" id="t_%s"]' % (TEXTURES[tex][0], tex))
    lines += ['', '[node name="ShipwreckDecor" type="Node2D"]', 'y_sort_enabled = true',
              '', '[node name="Deck" type="Node2D" parent="."]', 'z_index = -2', 'z_as_relative = false']
    for layer, props in layout.items():
        parent = "Deck" if layer == "Deck" else "."
        for name, tex, (x, y), scale, flip in props:
            _path, _w, h = TEXTURES[tex]
            lines += ['', '[node name="%s" parent="%s" groups=["prop"] instance=ExtResource("1_decor")]' % (name, parent),
                      'position = Vector2(%d, %d)' % (x, y), 'texture = ExtResource("t_%s")' % tex,
                      'sprite_scale = %s' % scale]
            if layer == "Deck":
                lines.append('shadow_style = 2')
            elif layer == "Wreck":
                lines += ['shadow_base_y = %s' % round(-h * scale * 0.3, 1), 'shadow_style = 1']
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
    if opts.check:
        current = (REPO / OUT).read_text(encoding="utf-8") if (REPO / OUT).is_file() else ""
        if current != text:
            print("%s is out of date: rerun python tools/place_shipwreck_decor.py" % OUT)
            return 1
        print("%s is up to date" % OUT)
        return 0
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text, encoding="utf-8", newline="\n")
    print("WROTE %s" % target)
    return 0


if __name__ == "__main__":
    sys.exit(main())
