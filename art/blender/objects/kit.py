# The loose objects beside a landed ship (godot/data/objects.json) and the stand
# of their rack, made from numbers and exported as .glb to
# godot/assets/models/objects/.
#
# Run in a background Blender (5.x), from the repository's root:
#   blender --background --factory-startup --python art/blender/objects/kit.py
# With "-- preview <out.png>" after it, it renders them instead, as exported,
# each on its stand; it fails if one is not the size in the data.
#
# Coordinates are Godot's (+Y up), in metres, the origin at the middle. Sizes
# and colours come from the data, as the game's collisions do: a model fills its
# box exactly, and details are cut into it, never added on.
#
# Materials are named: "ball", "crate", "heavy_block" and "sheet" in the data's
# colours; "ball_mark", "crate_frame" and "sheet_rib" their second ones; "trim"
# and "machinery" as the ship's.
import json
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "godot", "assets", "models", "objects")
sys.path.insert(0, os.path.join(ROOT, "art", "blender", "ship"))
import preview  # noqa: E402  (the ship's: its lights and camera)
import special  # noqa: E402  (its parts and its export)

Part, band, flat, unit = special.Part, special.band, special.flat, special.unit

STAND = (0.4, 0.9, 0.4)  # m, as loose_objects.gd has it
SLICES, RINGS = 20, 10   # the ball's, round and from pole to pole


def _data():
    with open(os.path.join(ROOT, "godot", "data", "objects.json"), encoding="utf-8") as file:
        return {kind["name"].replace(" ", "_"): kind for kind in json.load(file)}


DATA = _data()
special.MATERIALS.update({
    "ball": (special._srgb("#" + DATA["ball"]["color"]), 0.45, 0.0),
    "ball_mark": (special._srgb("#4c6478"), 0.45, 0.0),         # slate blue, to see it spin
    "crate": (special._srgb("#" + DATA["crate"]["color"]), 0.8, 0.0),
    "crate_frame": (special._srgb("#8a5c2c"), 0.8, 0.0),        # the same wood, darker
    "heavy_block": (special._srgb("#" + DATA["heavy_block"]["color"]), 0.45, 0.6),
    "sheet": (special._srgb("#" + DATA["sheet"]["color"]), 0.6, 0.0),
    "sheet_rib": (special._srgb("#b3a52f"), 0.6, 0.0),          # the same yellow, darker
})


def ball():
    """A ball with a slate band round it and a cap at each pole."""
    r = DATA["ball"]["size"][0] / 2
    rows = []
    for i in range(RINGS + 1):
        a = math.pi * i / RINGS
        rows.append([(r * math.sin(a) * math.cos(b), r * math.cos(a), r * math.sin(a) * math.sin(b))
                for b in (2 * math.pi * k / SLICES for k in range(SLICES))])
    marked = (0, RINGS // 2 - 1, RINGS // 2, RINGS - 1)
    polygons = {"ball": [], "ball_mark": []}
    for i, (a, b) in enumerate(zip(rows, rows[1:])):
        polygons["ball_mark" if i in marked else "ball"] += band(a, b)
    return [Part(found, material, unit) for material, found in polygons.items()]


def _box(size, middle, bevel, material, cuts=None):
    """A box with its edges cut off at 45 degrees. cuts: for an axis (0 to 2), on
    both its faces: (how far the cut is from the face's sides, how deep, the
    material at the bottom, how many bars across it, a bar's width)."""
    half = [s / 2 for s in size]
    parts = []

    def put(values):  # axis -> how far from the middle
        return tuple(middle[i] + values[i] for i in range(3))

    for axis in range(3):
        u, v = (axis + 1) % 3, (axis + 2) % 3
        for side in (-1.0, 1.0):
            def rect(a0, a1, b0, b1, depth=0.0):
                return [put({axis: side * (half[axis] - depth), u: a, v: b})
                        for a, b in ((a0, b0), (a1, b0), (a1, b1), (a0, b1))]

            def way(i, sign):
                return flat(tuple(sign if k == i else 0.0 for k in range(3)))
            a, b = half[u] - bevel, half[v] - bevel
            face = rect(-a, a, -b, b)
            if not cuts or axis not in cuts:
                parts.append(Part([face], material, way(axis, side)))
                continue
            edge, depth, below, bars, wide = cuts[axis]
            ca, cb = half[u] - edge, half[v] - edge
            parts.append(Part(band(face, rect(-ca, ca, -cb, cb)), material, way(axis, side)))
            parts.append(Part([rect(-ca, ca, -cb, cb, depth)], below, way(axis, side)))
            # The cut's walls, and the bars left standing across it, along u.
            edges = [-cb]
            for n in range(bars):
                at = -cb + 2 * cb * (n + 1) / (bars + 1)
                parts.append(Part([rect(-ca, ca, at - wide / 2, at + wide / 2)], material, way(axis, side)))
                edges += [at - wide / 2, at + wide / 2]
            edges.append(cb)

            def wall(a0, b0, a1, b1):
                return [put({axis: side * (half[axis] - d), u: p, v: q})
                        for p, q, d in ((a0, b0, 0.0), (a1, b1, 0.0), (a1, b1, depth), (a0, b0, depth))]
            for low, high in zip(edges[::2], edges[1::2]):
                parts += [Part([wall(-ca, low, ca, low)], material, way(v, 1.0)),
                        Part([wall(-ca, high, ca, high)], material, way(v, -1.0)),
                        Part([wall(-ca, low, -ca, high)], material, way(u, 1.0)),
                        Part([wall(ca, low, ca, high)], material, way(u, -1.0))]
    signs = (-1.0, 1.0)
    for axis in range(3):  # the edges along this axis
        u, v = (axis + 1) % 3, (axis + 2) % 3
        along = half[axis] - bevel
        for su in signs:
            for sv in signs:
                polygon = [put({axis: w, u: su * p, v: sv * q}) for w, p, q in (
                        (-along, half[u], half[v] - bevel), (along, half[u], half[v] - bevel),
                        (along, half[u] - bevel, half[v]), (-along, half[u] - bevel, half[v]))]
                n = {axis: 0.0, u: su, v: sv}
                parts.append(Part([polygon], material, flat(unit((n[0], n[1], n[2])))))
    for sx in signs:
        for sy in signs:
            for sz in signs:
                s = (sx, sy, sz)
                polygon = [put([s[i] * (half[i] - (0.0 if i == axis else bevel)) for i in range(3)])
                        for axis in range(3)]
                parts.append(Part([polygon], material, flat(unit(s))))
    return parts


MIDDLE = (0.0, 0.0, 0.0)


def crate():
    """A wooden crate: a dark frame, lighter boards set in it, a bar across."""
    cut = (0.055, 0.015, "crate", 1, 0.05)
    return _box(DATA["crate"]["size"], MIDDLE, 0.012, "crate_frame", {0: cut, 1: cut, 2: cut})


def heavy_block():
    """A solid metal weight: thick bevels, a dark hand hold in each side."""
    cut = (0.085, 0.035, "machinery", 0, 0.0)
    return _box(DATA["heavy_block"]["size"], MIDDLE, 0.025, "heavy_block", {0: cut, 2: cut})


def sheet():
    """A light panel: a rim and two ribs, thinner between them."""
    cut = (0.035, 0.008, "sheet_rib", 2, 0.02)
    return _box(DATA["sheet"]["size"], MIDDLE, 0.004, "sheet", {1: cut})


def stand():
    """The rack's stand: a grey top and foot as wide as its box, a dark post."""
    width, height, length = STAND
    top, foot, half = 0.06, 0.05, height / 2
    post = height - top - foot
    return (_box((width, top, length), (0.0, half - top / 2, 0.0), 0.012, "trim")
            + _box((width, foot, length), (0.0, foot / 2 - half, 0.0), 0.012, "trim")
            + _box((width - 0.12, post, length - 0.12), (0.0, foot - half + post / 2, 0.0), 0.02, "machinery"))


PIECES = {"ball": ball, "crate": crate, "heavy_block": heavy_block, "sheet": sheet, "stand": stand}


def _load(name):
    bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, name + ".glb"))
    return [obj for obj in bpy.context.selected_objects if obj.type == "MESH"][0]


def check(name, obj):
    """Fails if a model is not exactly its box; prints its triangles."""
    want = STAND if name == "stand" else DATA[name]["size"]
    points = [(v.co.x, v.co.z, -v.co.y) for v in obj.data.vertices]  # Blender's axes to Godot's
    for i in range(3):
        low, high = min(p[i] for p in points), max(p[i] for p in points)
        if abs(low + want[i] / 2) > 1e-4 or abs(high - want[i] / 2) > 1e-4:
            sys.exit("%s is %.4f to %.4f on axis %d, not %.4f across" % (name, low, high, i, want[i]))
    print("%s fits its box: %d triangles, %s" % (name, sum(len(p.vertices) - 2 for p in obj.data.polygons),
            ", ".join(m.name.split(".")[0] for m in obj.data.materials)))


def render(path):
    """Each object on its stand, 0.8 m apart as on the rack, and the same on the ground ahead."""
    scene = bpy.context.scene
    for obj in list(scene.objects):
        bpy.data.objects.remove(obj)
    ground = bpy.data.meshes.new("ground")
    ground.from_pydata([(-30, -30, 0), (30, -30, 0), (30, 30, 0), (-30, 30, 0)], [], [(0, 1, 2, 3)])
    ground.materials.append(special.skin.material("ground", special._srgb("#7d8a72"), 0.9, 0.0))
    scene.collection.objects.link(bpy.data.objects.new("ground", ground))
    for i, name in enumerate(DATA):
        x, height = 0.8 * i, DATA[name]["size"][1]
        under = _load("stand")
        under.location = (x, 0.0, STAND[1] / 2)
        on, below = _load(name), _load(name)
        on.location = (x, 0.0, STAND[1] + height / 2)
        below.location = (x, 0.9, height / 2)
        below.rotation_mode = "XYZ"
        below.rotation_euler = (0.0, 0.0, math.radians(25))
        check(name, on)
        if i == 0:
            check("stand", under)
    camera = preview.lights_and_camera()
    target = Vector((1.2, 0.45, 0.55))
    camera.location = target + Vector((-0.45, 1.0, 0.5)).normalized() * 5.0
    preview._look(camera, target)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if not args:
        special.export(OUT, {name: (build(), None) for name, build in PIECES.items()})
        print("made %d objects" % len(PIECES))
    elif len(args) == 2 and args[0] == "preview" and bpy.app.background:
        render(os.path.abspath(args[1]))
    else:
        sys.exit("usage: see the top of kit.py")
