# The float that opens under each landing leg when the ship comes down on deep
# water: an inflated pontoon under a mounting plate, one model for all four.
# Exported to godot/assets/models/ship/float.glb.
#
# Run in a background Blender (5.x), from the repository's root:
#   blender --background --factory-startup --python art/blender/ship/landing_float.py
# To render it alone, and four under a ship at the waterline (the pieces from
# godot/tools/hull_pieces.gd, as for preview.py; the hull's bottom, then the
# legs' middles, x,z each, as ShipHull gives them; for the starter):
#   blender --background --factory-startup --python art/blender/ship/landing_float.py -- \
#       pieces.json art/previews/float -2.6 -1,-5.374 1,-5.374 -1,4.626 1,4.626
#
# Coordinates are Godot's, in the ship's axes, in metres: the origin is the
# middle of its top, which touches the hull's bottom. The waterline is at
# WATER; the leg goes down through its middle.
import json
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import preview  # noqa: E402  (beside this file)
import special  # noqa: E402

Part, band, flat, outline, unit = special.Part, special.band, special.flat, special.outline, special.unit

WIDTH, DEPTH, LENGTH = 1.6, 1.5, 4.0  # m: the box it keeps inside, down from its origin
WATER = -0.3       # m: the waterline
STEPS = 5          # segments in a quarter of its section
TOP = -0.08        # m: the fabric's top, inside the plate
ROUND = 0.5        # m: the radius of its section's corners
CHAMBERS = 5       # inflated one by one, with a seam pulled in between
PINCH = 0.06       # m: how far a seam is pulled in
TIP = -0.5         # m: the height its ends close at: above its middle, so that its underside sweeps up
CLOSING = 0.6      # m: how long an end takes to close
STRAP = (0.1, 0.045)  # m: a strap's width, and how deep in it lies from the fabric's widest
PLATE = (1.0, 1.7, 0.2)  # m: the mounting plate's width, length (hidden under its cell) and thickness

special.MATERIALS["float"] = (special._srgb("#d2b56c"), 0.8, 0.0)  # coated fabric, a dull yellow


def _section(inset, closed, z):
    """The fabric's section at z: inset all round, and closed (0 to 1) towards
    its end's tip."""
    open_ = math.sqrt(max(0.0, 1.0 - closed * closed))
    half = (WIDTH / 2 - inset) * open_
    top = TIP + (TOP - inset - TIP) * open_
    bottom = TIP + (-DEPTH + inset - TIP) * open_
    smallest = min(half, (top - bottom) / 2)
    radius = min(smallest, ROUND + (smallest - ROUND) * closed)
    return outline(2 * half, top - bottom, radius, z, 0.0, (top + bottom) / 2, STEPS)


def _along(z):
    """The fabric's outline at z (0 to LENGTH / 2; the other half is the same)."""
    chamber = LENGTH / CHAMBERS
    middle = chamber * round(min(z, LENGTH / 2 - 1e-9) / chamber)
    t = (z - middle) / (chamber / 2)
    closed = max(0.0, (z - (LENGTH / 2 - CLOSING)) / CLOSING)
    # The last chamber has a seam on its inner side only: its outer side closes.
    inset = 0.0 if middle + chamber / 2 > LENGTH / 2 - 1e-6 and t > 0.0 else PINCH * t * t
    return _section(inset, min(1.0, closed), z)


def _loft(stations):
    """The fabric between stations (z, rising), smooth, as one part; none of
    them may lie across a seam."""
    rows = [_along(z) for z in stations]
    normals = {}
    low, high = stations[0], stations[-1]
    for z, points in zip(stations, rows):
        # How the surface goes along z, from this side of a seam only.
        back, ahead = _along(max(low + 1e-6, z - 1e-4)), _along(min(high - 1e-6, z + 1e-4))
        for k, (p, a, b) in enumerate(zip(points, back, ahead)):
            angle = math.pi / 2 * (k // (STEPS + 1) + (k % (STEPS + 1)) / STEPS)
            along = [q - s for q, s in zip(b, a)]
            out = (math.cos(angle), math.sin(angle))  # out of the section
            slope = (along[0] * out[0] + along[1] * out[1]) / along[2]
            normals[_key(p)] = unit((out[0], out[1], -slope))
    if high >= LENGTH / 2:
        normals[_key((0.0, TIP, high))] = (0.0, 0.0, 1.0)

    def normal(p):  # a polygon's middle has none of its own: away from the float's middle line
        return normals.get(_key(p)) or unit((p[0], p[1] - TIP, 0.2 * p[2]))
    return Part(sum((band(a, b) for a, b in zip(rows, rows[1:])), []), "float", normal)


def _key(p):
    return tuple(round(v, 6) for v in p)


def _mirrored(part):
    """The part, the other way along Z."""
    def swap(p):
        return (p[0], p[1], -p[2])
    return Part([[swap(p) for p in polygon] for polygon in part.polygons], part.material,
            lambda p: swap(part.normal_of(swap(p))))


def _strap(z):
    """A dark strap round the fabric, in the seam at z."""
    half, inset = STRAP[0] / 2, STRAP[1]
    near, far = _section(inset, 0.0, z - half), _section(inset, 0.0, z + half)

    def out(p):
        middle = (TOP - DEPTH) / 2
        x, y = WIDTH / 2 - ROUND, (DEPTH + TOP) / 2 - ROUND
        dx = p[0] - max(-x, min(x, p[0]))
        dy = p[1] - middle - max(-y, min(y, p[1] - middle))
        return unit((dx, dy, 0.0))
    return [Part(band(near, far), "machinery", out),
            Part(band(near, _section(PINCH, 0.0, z - half)), "machinery", flat((0.0, 0.0, -1.0))),
            Part(band(far, _section(PINCH, 0.0, z + half)), "machinery", flat((0.0, 0.0, 1.0)))]


def _plate():
    """The grey plate that holds it to the hull, its lower edge bevelled."""
    width, length, thick = PLATE
    bevel = 0.04

    def ring(y, grow):  # seen from above: an outline in X and Z
        return [(x, y, z) for x, z, _ in outline(width - 2 * grow, length - 2 * grow, 0.12, steps=STEPS)]
    top, side, low = ring(0.0, 0.0), ring(-thick + bevel, 0.0), ring(-thick, bevel)

    def out(down):
        def normal(p):
            hx, hz = width / 2 - 0.12, length / 2 - 0.12
            d = unit((p[0] - max(-hx, min(hx, p[0])), 0.0, p[2] - max(-hz, min(hz, p[2]))))
            return unit((d[0], -down, d[2]))
        return normal
    return [Part([top], "trim", flat((0.0, 1.0, 0.0))), Part(band(top, side), "trim", out(0.0)),
            Part(band(side, low), "trim", out(1.0)), Part([low], "trim", flat((0.0, -1.0, 0.0)))]


def landing_float():
    chamber = LENGTH / CHAMBERS
    parts = _plate()
    half = CHAMBERS // 2
    for n in range(-half, half):
        parts += _strap((n + 0.5) * chamber)
    parts.append(_loft_middle(chamber / 2))
    for n in range(1, half + 1):
        low, high = (n - 0.5) * chamber, (n + 0.5) * chamber
        if n < half:
            stations = [low + chamber * k / 4 for k in range(5)]
        else:  # the end: closer together towards its tip, where it curves most
            start = LENGTH / 2 - CLOSING
            stations = [low, (low + start) / 2] + [start + CLOSING * math.sin(math.pi / 2 * k / 7) for k in range(8)]
        side = _loft(stations)
        parts += [side, _mirrored(side)]
    return parts


def _loft_middle(half):
    """The chamber in the middle, both halves as one."""
    side = _loft([half * k / 2 for k in range(3)])
    other = _mirrored(side)
    return Part(side.polygons + other.polygons, "float",
            lambda p: side.normal_of(p) if p[2] >= 0.0 else other.normal_of(p))


def check(obj):
    """Fails if the model leaves its box; prints its size and its triangles."""
    points = [(v.co.x, v.co.z, -v.co.y) for v in obj.data.vertices]  # Blender's axes to Godot's
    low = [min(p[i] for p in points) for i in range(3)]
    high = [max(p[i] for p in points) for i in range(3)]
    box = ((-WIDTH / 2, -DEPTH, -LENGTH / 2), (WIDTH / 2, 0.0, LENGTH / 2))
    if any(low[i] < box[0][i] - 1e-4 or high[i] > box[1][i] + 1e-4 for i in range(3)):
        sys.exit("the float leaves its box: %s to %s" % (low, high))
    print("float from %s to %s, %d triangles" % ([round(v, 3) for v in low], [round(v, 3) for v in high],
            sum(len(p.vertices) - 2 for p in obj.data.polygons)))


def _shoot(path, target, way, distance):
    camera = bpy.context.scene.camera
    camera.location = Vector(target) + Vector(way).normalized() * distance
    preview._look(camera, Vector(target))
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def render(pieces, out, bottom, legs):
    """The float alone, then a ship on four of them, on flat blue water."""
    scene = bpy.context.scene
    preview.build([])
    mesh = preview._mesh("float", {})
    obj = bpy.data.objects.new("float", mesh)
    scene.collection.objects.link(obj)
    check(obj)
    preview.lights_and_camera()
    _shoot(out + "_alone.png", (0.0, 0.0, -0.6), (-1.0, 0.9, 0.7), 5.5)
    preview.build(pieces)
    preview.lights_and_camera()
    for x, z in legs:
        obj = bpy.data.objects.new("float", mesh)
        obj.location = (x, -z, bottom)  # Godot's axes to Blender's
        scene.collection.objects.link(obj)
    sea = bpy.data.meshes.new("sea")
    level = bottom + WATER
    sea.from_pydata([(-300, -300, level), (300, -300, level), (300, 300, level), (-300, 300, level)], [],
            [(0, 1, 2, 3)])
    sea.materials.append(special.skin.material("sea", special._srgb("#1f5673"), 0.25, 0.0))
    scene.collection.objects.link(bpy.data.objects.new("sea", sea))
    _shoot(out + "_ship.png", (0.0, 0.0, bottom + 1.5), (-0.8, 1.0, 0.45), 34.0)
    front = min(legs, key=lambda leg: (leg[1], leg[0]))
    eyes = (front[0], -front[1], bottom)
    _shoot(out + "_standing.png", eyes, (-1.0, 0.6, 0.3), 5.0)  # from about standing height


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if not args:
        special.export(pieces={"float": (landing_float(), None)})
        print("made the float")
    elif len(args) > 3 and bpy.app.background:
        with open(args[0]) as file:
            render(json.load(file)["pieces"], os.path.abspath(args[1]), float(args[2]),
                    [tuple(float(v) for v in leg.split(",")) for leg in args[3:]])
    else:
        sys.exit("usage: see the top of landing_float.py")
