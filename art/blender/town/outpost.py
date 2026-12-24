# The kit of sealed outposts, for people where the air cannot be breathed
# (docs/systems/towns.md, "Sealed outposts"): made and exported as the towns'
# kit is (kit.py, which this uses), to the same folder.
#
# Run in a background Blender (5.x), from the repository's root:
#   blender --background --factory-startup --python art/blender/town/outpost.py
#
# Every piece is at its real size, with its origin on the ground in its middle
# and its front, or its outer end, along +Z (Godot's axes). The sizes are those
# of godot/core/outpost_plan.gd, and godot/outpost_looks.gd says what is solid:
# change them there too.
import math
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit
from kit import Piece, _bar, _tube

HUB = 10.0       # m, the hub's wall
HUB_FOOT = 13.5  # m, the soil round it
HUB_WALL = 3.2   # m high
MODULE = 14.0    # m long
TUBE = 8.0       # m long
AIRLOCK = 4.0    # m long
SIDES = 24       # of the hub
# Inside. The floor is a little above the ground, and one can walk on it.
FLOOR = 0.1      # m
WELL_AT = 3.2    # m from a module's middle to its windows, if two on a side
DOOR = (0.85, 2.3)  # m, half a doorway's width, and its height
WALL_IN = 9.7    # m, the hub's wall from inside
DOME_IN = [(WALL_IN, HUB_WALL), (9.0, 4.8), (7.4, 6.5), (4.9, 7.75)]

kit.COLOURS.update({
    "soil": ((0x9a, 0x97, 0x92), 1.0, 0.0),   # the ground's colour, in the game
    "shell": ((0xe4, 0xe2, 0xdc), 0.6, 0.0),  # off-white panels
    "grow": ((0xc4, 0xe0, 0x9a), 0.3, 0.0),   # greenhouse glass, lit from inside
})

# The soil heaped over a module, across it: from one foot over the top to the other.
MOUND = [(-7.0, 0.0), (-5.3, 2.1), (-3.5, 3.6), (-1.3, 4.3), (1.3, 4.3), (3.5, 3.6), (5.3, 2.1), (7.0, 0.0)]


def _sweep(p, outline, z0, z1, material, caps="", cap_material=None):
    """An outline (x, y) drawn along Z; caps: which ends are closed, "z", "Z"."""
    inside = (0.0, 0.01, (z0 + z1) / 2)
    for (ax, ay), (bx, by) in zip(outline, outline[1:]):
        p.poly([(ax, ay, z0), (bx, by, z0), (bx, by, z1), (ax, ay, z1)], material, inside)
    for z, side in ((z0, "z"), (z1, "Z")):
        if side in caps:
            p.poly([(x, y, z) for x, y in outline], cap_material or material, inside)


def _arch(half, foot, top, steps=8):
    """A rounded outline: straight sides up to foot, then half an ellipse."""
    points = [(-half, 0.0)]
    for k in range(steps + 1):
        a = math.pi * (1 - k / steps)
        points.append((half * math.cos(a), foot + (top - foot) * math.sin(a)))
    return points + [(half, 0.0)]


def _inside(p, points, material, middle):
    """A polygon seen from the middle of a room."""
    q = Piece()
    q.poly(points, material, middle)
    p.polygons.append((q.polygons[0][0][::-1], material))


def _hoop(p, outer, inner, z0, z1, material):
    """A band along an outline (x, y), its ends open to what goes through it:
    inner is the same outline, smaller, where it meets what it is round."""
    _sweep(p, outer, z0, z1, material)
    for z, back in ((z0, z1), (z1, z0)):
        for a, b, c, d in zip(outer, outer[1:], inner[1:], inner):
            p.poly([(a[0], a[1], z), (b[0], b[1], z), (c[0], c[1], z), (d[0], d[1], z)], material,
                   ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, back))


def _doorway(p, half, top, z, material, back, foot=0.0):
    """A wall across Z with a doorway in it, seen from the side away from back
    (a z): half wide, up to top."""
    w, h = DOOR
    for x0, x1, y0, y1 in ((-half, -w, foot, h), (w, half, foot, h), (-half, half, h, top)):
        p.poly([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], material, ((x0 + x1) / 2, (y0 + y1) / 2, back))


def _reveal(p, z0, z1, material):
    """The sides, top and sill of a doorway through a wall."""
    w, h = DOOR
    middle = (0.0, 1.2, (z0 + z1) / 2)
    for a, b in (((-w, FLOOR), (-w, h)), ((-w, h), (w, h)), ((w, h), (w, FLOOR)), ((w, FLOOR), (-w, FLOOR))):
        _inside(p, [(a[0], a[1], z0), (b[0], b[1], z0), (b[0], b[1], z1), (a[0], a[1], z1)], material, middle)


def _end_wall(p, outline, z0, z1, material):
    """A wall across Z under an outline (from one foot over the top to the other),
    with a doorway in its middle."""
    w, h = DOOR
    _sweep(p, outline, z0, z1, material)

    def top(x):
        for (ax, ay), (bx, by) in zip(outline, outline[1:]):
            if ax < bx and ax <= x <= bx:
                return ay + (by - ay) * (x - ax) / (bx - ax)
    left = [q for q in outline if q[0] < -w - 0.001] + [(-w, top(-w)), (-w, 0.0)]
    right = [(w, 0.0), (w, top(w))] + [q for q in outline if q[0] > w + 0.001]
    over = [(-w, h), (-w, top(-w))] + [q for q in outline if -w < q[0] < w] + [(w, top(w)), (w, h)]
    for z, back in ((z0, z1), (z1, z0)):
        for part in (left, right, over):
            middle = [sum(q[i] for q in part) / len(part) for i in (0, 1)]
            p.poly([(x, y, z) for x, y in part], material, (middle[0], middle[1], back))
    _reveal(p, z0, z1, "metal")


def module():
    """A module under its soil, held at both ends by a printed wall."""
    p = Piece()
    # The soil, a little uneven: never above MOUND, which is what is solid.
    rows = 7
    z = lambda k: -6.6 + 13.2 * k / rows
    dent = lambda k, i: 1.0 if i in (0, len(MOUND) - 1) else 1.0 - 0.045 * (0.5 + 0.5 * math.sin(k * 2.3 + i * 1.7))
    at = lambda k, i: (MOUND[i][0], MOUND[i][1] * dent(k, i), z(k))
    for k in range(rows):
        for i in range(len(MOUND) - 1):
            a, b, c, d = at(k, i), at(k, i + 1), at(k + 1, i + 1), at(k + 1, i)
            p.poly([a, b, c], "soil", (0.0, 0.0, z(k)))
            p.poly([a, c, d], "soil", (0.0, 0.0, z(k)))
    wall = [(x * 1.035, y * 1.05) for x, y in MOUND]
    for z0, z1 in ((-7.0, -6.6), (6.6, 7.0)):
        _end_wall(p, wall, z0, z1, "concrete")
    # A rib round each end's opening, and the outpost's colour above it.
    for s in (-1, 1):
        lo, hi = sorted((s * 7.0, s * 7.12))
        for x in (-2.1, 1.8):
            p.box((x, 0.0, lo), (x + 0.3, 3.3, hi), "frame", "y")
        p.box((-2.1, 3.3, lo), (2.1, 3.6, hi), "trim", "")
    return p


def _door_frame(p, z, s):
    """Round a doorway in an end wall whose inner face is at z, s being which end."""
    w, h = DOOR
    lo, hi = sorted((z, z - s * 0.08))
    for side in (-1, 1):
        a, b = sorted((side * w, side * (w + 0.18)))
        p.box((a, FLOOR, lo), (b, h + 0.18, hi), "frame", "y")
    p.box((-w, h, lo), (w, h + 0.18, hi), "frame", "xX")


def _module_in(wells):
    """The inside of a module, bare, with a window on each side at each of these
    places along it: a niche through the soil, its glass drawn from outside only."""
    p = Piece()
    x, top, end = 2.8, 3.3, 6.58  # just off the end walls, seen from both sides
    n, y0, y1, deep = 1.05, 1.35, 3.08, 5.65  # a niche: half its width, its sill, top and glass
    middle = (0.0, 1.6, 0.0)
    _inside(p, [(-x, FLOOR, -end), (x, FLOOR, -end), (x, FLOOR, end), (-x, FLOOR, end)], "pad", middle)
    _inside(p, [(-x, top, -end), (x, top, -end), (x, top, end), (-x, top, end)], "shell", middle)
    for s in (-1, 1):
        wall = lambda a, b, low, high: _inside(p, [(s * x, low, a), (s * x, low, b), (s * x, high, b), (s * x, high, a)],
                "shell", middle)
        edges = [-end] + [z for c in wells for z in (c - n, c + n)] + [end]
        for a, b in zip(edges[::2], edges[1::2]):
            wall(a, b, FLOOR, top)
        for c in wells:
            wall(c - n, c + n, FLOOR, y0)
            wall(c - n, c + n, y1, top)
            around = ((c - n, y0), (c + n, y0), (c + n, y1), (c - n, y1))
            for k in range(4):
                (az, ay), (bz, by) = around[k], around[(k + 1) % 4]
                _inside(p, [(s * x, ay, az), (s * x, by, bz), (s * deep, by, bz), (s * deep, ay, az)],
                        "metal" if k == 0 else "shell", (s * 4.0, 2.2, c))
            lo, hi = sorted((s * (deep - 0.12), s * deep))
            p.box((lo, y0, c - 0.05), (hi, y1, c + 0.05), "frame", "yY")
        lo, hi = sorted((s * x, s * (x - 0.04)))
        p.box((lo, FLOOR, -end), (hi, 0.35, end), "metal", "yzZ")
        _doorway(p, x, top, s * end, "shell", s * 9.0, FLOOR)
        _door_frame(p, s * end, s)
        for z in (-3.3, 3.3):
            p.box((s * 1.3 - 0.1, top - 0.07, z - 1.3), (s * 1.3 + 0.1, top, z + 1.3), "light", "Y")
    return p


def module_in():
    """The inside of a module without windows."""
    return _module_in([])


def module_in_1():
    """With one on each side, in its middle."""
    return _module_in([0.0])


def module_in_2():
    """With two on each side."""
    return _module_in([-WELL_AT, WELL_AT])


def greenhouse_in():
    """The inside of the greenhouse, bare: one sees out through its glass."""
    p = Piece()
    end, middle = 6.75, (0.0, 1.6, 0.0)
    _inside(p, [(-4.95, FLOOR, -end), (4.95, FLOOR, -end), (4.95, FLOOR, end), (-4.95, FLOOR, end)], "pad", middle)
    for s in (-1, 1):
        _inside(p, [(s * 4.95, FLOOR, -end), (s * 4.95, 0.8, -end), (s * 4.95, 0.8, end), (s * 4.95, FLOOR, end)],
                "shell", middle)
        p.poly([(s * 4.95, 0.8, -end), (s * 5.2, 0.8, -end), (s * 5.2, 0.8, end), (s * 4.95, 0.8, end)], "metal", (0.0, 0.0, 0.0))
        _door_frame(p, s * end, s)
        # The end walls are the greenhouse's own, seen from both sides: only their
        # lamps' light is missing there, so they have a lining.
        lining = [(x * 0.985, y) for x, y in _arch(5.0, 0.8, 4.55, 8)]
        flat = Piece()
        _end_wall(flat, lining, *sorted((s * (end - 0.02), s * end)), "shell")
        for points, material in flat.polygons:
            if all(abs(q[2] - s * (end - 0.02)) < 1e-6 for q in points):
                p.polygons.append((points, material))
    # Lamps for the plants, hung under the ridge.
    for x in (-1.6, 1.6):
        p.box((x - 0.12, 3.6, -5.8), (x + 0.12, 3.68, 5.8), "light", "")
        for z in (-5.0, 0.0, 5.0):
            p.box((x - 0.02, 3.68, z - 0.02), (x + 0.02, 4.36, z + 0.02), "frame", "yY")
    return p


def light_well():
    """A window's way out through a module's soil, from its middle (the origin)
    towards +Z: glass 2 m wide, 5.9 m out."""
    p = Piece()
    x, y0, y1, z0, z1 = 1.25, 1.0, 3.1, 2.8, 5.9
    p.box((-x, y0, z0), (x, y1, z1 - 0.25), "concrete", "yz")
    p.box((-x - 0.12, y1, z0 + 0.3), (x + 0.12, y1 + 0.18, z1 + 0.15), "metal", "")
    for a, b in ((-x, -x + 0.2), (x - 0.2, x)):
        p.box((a, y0, z1 - 0.25), (b, y1, z1), "frame", "zY")
    p.box((-x + 0.2, y0, z1 - 0.25), (x - 0.2, y0 + 0.35, z1), "frame", "zxX")
    p.box((-0.05, y0 + 0.35, z1 - 0.24), (0.05, y1, z1 - 0.12), "frame", "zyY")
    p.poly([(-x + 0.2, y0 + 0.35, z1 - 0.24), (x - 0.2, y0 + 0.35, z1 - 0.24), (x - 0.2, y1, z1 - 0.24),
            (-x + 0.2, y1, z1 - 0.24)], "glass", (0.0, 2.0, 0.0))
    return p


def greenhouse():
    """A module that is not under soil: a glass barrel on a low wall, its lamps
    on inside, day and night."""
    p = Piece()
    glass = [(x, y) for x, y in _arch(5.0, 0.8, 4.6, 8) if y > 0.0]
    for s in (-1, 1):
        _sweep(p, [(s * 5.2, 0.0), (s * 5.2, 0.8)], -6.9, 6.9, "concrete")
    _sweep(p, glass, -6.9, 6.9, "grow")
    rib = [(x * 1.02, y * 1.02) for x, y in glass]
    within = [(x * 0.99, y * 0.99) for x, y in glass]
    for k in range(8):
        z = -6.8 + 13.6 * k / 7
        _hoop(p, rib, within, z - 0.09, z + 0.09, "shell")
        for (ax, ay), (bx, by) in zip(within, within[1:]):  # their inner side
            _inside(p, [(ax, ay, z - 0.09), (bx, by, z - 0.09), (bx, by, z + 0.09), (ax, ay, z + 0.09)], "shell",
                    (0.0, 1.0, z))
    for x, y in glass[1:-1]:
        _bar(p, (x * 1.005, y * 1.005, -6.9), (x * 1.005, y * 1.005, 6.9), 0.08, "shell")
    wall = [(x * 1.06, y * 1.05) for x, y in _arch(5.0, 0.8, 4.6, 8)]
    for z0, z1 in ((-7.0, -6.75), (6.75, 7.0)):
        _end_wall(p, wall, z0, z1, "concrete")
    # Soil against the foot of its sides.
    for s in (-1, 1):
        _sweep(p, [(s * 5.2, 0.7), (s * 7.0, 0.0)], -6.9, 6.9, "soil")
        for z in (-6.9, 6.9):
            p.poly([(s * 5.2, 0.0, z), (s * 5.2, 0.7, z), (s * 7.0, 0.0, z)], "soil", (s * 5.8, 0.2, 0.0))
    return p


def tube():
    """A way from one module to the next, soil against its foot."""
    p = Piece()
    h = TUBE / 2
    _sweep(p, _arch(1.55, 1.5, 2.95, 8), -h, h, "shell")
    rib = _arch(1.66, 1.5, 3.06, 8)
    for z in (-3.86, -2.0, 0.0, 2.0, 3.86):
        _hoop(p, rib, _arch(1.55, 1.5, 2.95, 8), z - 0.12, z + 0.12, "metal")
    for s in (-1, 1):
        _sweep(p, [(s * 1.5, 1.0), (s * 2.9, 0.0)], -h, h, "soil")
        for z in (-h, h):
            p.poly([(s * 1.5, 0.0, z), (s * 1.5, 1.0, z), (s * 2.9, 0.0, z)], "soil", (s * 1.9, 0.3, 0.0))
    return p


def tube_in():
    """The inside of a tube one can walk through."""
    p = Piece()
    h = TUBE / 2
    outline = [(-1.35, FLOOR)] + [(x, y) for x, y in _arch(1.35, 1.5, 2.6, 8) if y > 0.0] + [(1.35, FLOOR)]
    middle = (0.0, 1.3, 0.0)
    for (ax, ay), (bx, by) in zip(outline, outline[1:]):
        _inside(p, [(ax, ay, -h), (bx, by, -h), (bx, by, h), (ax, ay, h)], "shell", middle)
    _inside(p, [(-1.35, FLOOR, -h), (1.35, FLOOR, -h), (1.35, FLOOR, h), (-1.35, FLOOR, h)], "pad", middle)
    for s in (-1, 1):
        lo, hi = sorted((s * 1.35, s * 1.31))
        p.box((lo, FLOOR, -h), (hi, 0.35, h), "metal", "yzZ")
    for z in (-2.0, 0.0, 2.0):
        p.box((-0.12, 2.52, z - 0.6), (0.12, 2.6, z + 0.6), "light", "Y")
    return p


def airlock():
    """A way out: a chamber 4.4 m wide, its outer doorway at +Z, a lamp and a
    light over it. Its doors are apart (airlock_leaf): they move."""
    p = Piece()
    h = AIRLOCK / 2
    x, top = 2.2, 3.4
    outline = [(-x, 0.0), (-x, 2.7), (-x + 0.7, top), (x - 0.7, top), (x, 2.7), (x, 0.0)]
    z = h - 0.12
    _sweep(p, outline, -h, z, "shell")
    rim = [(a * 1.04, b * 1.03) for a, b in outline]
    for at in (-h + 0.15, 0.0, h - 0.3):
        _hoop(p, rim, outline, at - 0.12, at + 0.12, "metal")
    # Both end walls, from outside: the inner one meets the tube.
    _doorway(p, x, 2.7, z, "shell", 0.0)
    p.poly([(-x, 2.7, z), (-x + 0.7, top, z), (x - 0.7, top, z), (x, 2.7, z)], "shell", (0.0, 1.0, 0.0))
    _doorway(p, x, 2.7, -h, "shell", 0.0)
    p.poly([(-x, 2.7, -h), (-x + 0.7, top, -h), (x - 0.7, top, -h), (x, 2.7, -h)], "shell", (0.0, 1.0, 0.0))
    _reveal(p, 1.66, z, "metal")
    p.box((-1.15, 0.0, z), (-0.85, 2.6, h + 0.1), "frame", "yz")
    p.box((0.85, 0.0, z), (1.15, 2.6, h + 0.1), "frame", "yz")
    p.box((-0.85, 2.3, z), (0.85, 2.6, h + 0.1), "frame", "zxX")
    p.box((-0.6, 2.72, z), (0.6, 2.86, h + 0.18), "light", "z")
    p.box((1.35, 1.2, z), (1.7, 1.75, h), "frame", "z")
    p.box((1.44, 1.52, h), (1.61, 1.66, h + 0.02), "warning", "z")
    # A ramp up to its floor.
    ramp = [(1.3, FLOOR, z), (-1.3, FLOOR, z), (-1.3, 0.0, h + 1.0), (1.3, 0.0, h + 1.0)]
    p.poly(ramp, "metal", (0.0, -1.0, h))
    for s in (-1.3, 1.3):
        p.poly([(s, 0.0, z), (s, FLOOR, z), (s, 0.0, h + 1.0)], "metal", (0.0, 0.05, h))
    return p


def airlock_in():
    """The inside of an airlock's chamber, but for its doors."""
    p = Piece()
    x, top, z0, z1 = 1.9, 2.7, -1.66, 1.66
    middle = (0.0, 1.4, 0.0)
    for s in (-x, x):
        _inside(p, [(s, FLOOR, z0), (s, top, z0), (s, top, z1), (s, FLOOR, z1)], "shell", middle)
    _inside(p, [(-x, top, z0), (x, top, z0), (x, top, z1), (-x, top, z1)], "shell", middle)
    _inside(p, [(-x, FLOOR, z0), (x, FLOOR, z0), (x, FLOOR, z1), (-x, FLOOR, z1)], "pad", middle)
    _doorway(p, x, top, z1, "metal", 3.0, FLOOR)
    _doorway(p, x, top, z0, "metal", -3.0, FLOOR)
    _reveal(p, -2.0, z0, "metal")
    # Marks on the floor by both doors, handrails, and lights along the ceiling.
    for s in (-1, 1):
        lo, hi = sorted((s * 1.3, s * 1.45))
        p.box((-1.1, FLOOR, lo), (1.1, FLOOR + 0.004, hi), "trim", "y")
        lo, hi = sorted((s * 1.86, s * 1.81))
        p.box((lo, 1.0, -1.2), (hi, 1.06, 1.2), "trim", "")
        for z in (-1.1, 1.1):
            lo, hi = sorted((s * x, s * 1.84))
            p.box((lo, 1.0, z - 0.04), (hi, 1.06, z + 0.04), "frame", "")
        p.box((s * 1.2 - 0.1, top - 0.06, -1.1), (s * 1.2 + 0.1, top, 1.1), "light", "Y")
    return p


def airlock_leaf():
    """Half of an airlock's door: the edge that meets the other half at the
    origin, the rest of it along +X. It slides that way."""
    p = Piece()
    w, h = DOOR[0] + 0.03, DOOR[1] + 0.03
    p.box((0.0, FLOOR + 0.005, -0.05), (w, h, 0.05), "trim", "")
    for z0, z1, skip in ((-0.06, -0.05, "Z"), (0.05, 0.06, "z")):
        p.box((0.2, 1.4, z0), (0.62, 1.85, z1), "glass", skip)
        p.box((0.0, 0.95, z0 * 1.3), (w, 1.05, z1 * 1.3), "metal", "xX")
    return p


def _at_port(p, port, build):
    """What build makes along +Z, turned to one of the hub's six ports."""
    piece = Piece()
    build(piece)
    c, s = math.cos(math.pi * port / 3), math.sin(math.pi * port / 3)
    for points, material in piece.polygons:
        p.poly([(x * c + z * s, y, z * c - x * s) for x, y, z in points], material)


def _around(ring, k):
    """The k-th corner of the hub's ring (radius, height). A flat side is in the
    middle of each port: +Z's is between corners 5 and 6."""
    a = 2 * math.pi * (k + 0.5) / SIDES
    return (ring[0] * math.cos(a), ring[1], ring[0] * math.sin(a))


def _band(p, low, high, material, inside=False, skip=()):
    """The hub's sides from one ring to another, but for those in skip."""
    middle = (0.0, (low[1] + high[1]) / 2 - (0.0 if low[1] != high[1] else 1.0), 0.0)
    for k in range(SIDES):
        if k not in skip:
            points = [_around(low, k), _around(low, k + 1), _around(high, k + 1), _around(high, k)]
            (_inside if inside else p.poly)(*(([p] if inside else []) + [points, material, middle]))


PORT_SIDES = [k for k in range(SIDES) if (k - 5) % 4 == 0]  # the sides the arms meet:
# each has a tube, as outposts have five modules at least (outpost_rules.gd)


def hub():
    """The round hub: a wall with soil heaped against it, under a dome with a
    ring of windows, a collar at each of its six ports, where the arms meet it:
    its flat sides are nearer than its corners, and a tube starts at those.
    From inside, its windows are open to see through: only their outer face is
    drawn."""
    p = Piece()
    _band(p, (HUB_FOOT, 0.0), (HUB + 0.6, 2.3), "soil", skip=PORT_SIDES)
    _band(p, (HUB + 0.6, 2.3), (HUB, 2.42), "soil", skip=PORT_SIDES)
    _band(p, (HUB, 2.2), (HUB, HUB_WALL), "shell", skip=PORT_SIDES)
    y = HUB_WALL - 0.55
    _band(p, (HUB + 0.06, y), (HUB + 0.06, y + 0.3), "trim")
    _band(p, (HUB, y + 0.3), (HUB + 0.06, y + 0.3), "trim")
    for port in range(6):
        _at_port(p, port, lambda c: _hoop(c, _arch(1.8, 1.5, 3.16, 8), _arch(1.4, 1.5, 2.7, 8),
                HUB - 0.35, HUB + 0.1, "metal"))
        # The wall over the collar.
        _at_port(p, port, lambda c: c.poly([(-1.3, 2.95, 9.914), (1.3, 2.95, 9.914), (1.3, HUB_WALL, 9.914),
                (-1.3, HUB_WALL, 9.914)], "shell", (0.0, 3.0, 0.0)))
    # The dome: windows all round, then panels up to a cap.
    rings = [(HUB, HUB_WALL), (9.3, 4.9), (7.6, 6.7), (5.0, 8.0), (1.8, 8.7)]
    for k, ((r0, y0), (r1, y1)) in enumerate(zip(rings, rings[1:])):
        _tube(p, (0, y0, 0), r0, r1, y1 - y0, "glass" if k == 0 else "shell", SIDES)
    _tube(p, (0, 8.6, 0), 1.9, 1.7, 0.5, "metal", SIDES, "metal")
    _tube(p, (0, 9.1, 0), 0.25, 0.2, 0.5, "glow", 8, "glow")
    for low, high in zip(rings, rings[1:]):
        for k in range(0, SIDES, 2):
            _bar(p, _around(low, k), _around(high, k), 0.16, "metal")
        if low[1] > HUB_WALL:
            for k in range(SIDES):
                _bar(p, _around(low, k), _around(low, k + 1), 0.16, "metal")
    return p


def hub_in():
    """The inside of the hub, bare: a floor, a wall with a doorway at each port,
    windows all round and a ceiling."""
    p = Piece()
    up = (0.0, 3.0, 0.0)
    for k in range(SIDES):
        _inside(p, [(0.0, FLOOR, 0.0), _around((WALL_IN, FLOOR), k), _around((WALL_IN, FLOOR), k + 1)], "pad", up)
    _band(p, (WALL_IN, FLOOR), (WALL_IN, HUB_WALL), "shell", True, PORT_SIDES)
    _band(p, (WALL_IN - 0.03, FLOOR), (WALL_IN - 0.03, 0.35), "metal", True, PORT_SIDES)
    _band(p, (WALL_IN, HUB_WALL), (HUB, HUB_WALL), "metal", True)  # the windows' sill
    _band(p, DOME_IN[1], (9.3, 4.9), "metal", True)
    for low, high in zip(DOME_IN[1:], DOME_IN[2:]):
        _band(p, low, high, "shell", True)
    _inside(p, [_around(DOME_IN[-1], k) for k in range(SIDES)], "shell", up)
    # The ways out: the wall from both sides, and through it.
    flat = math.cos(math.pi / SIDES)
    inner, outer, half = WALL_IN * flat, HUB, WALL_IN * math.sin(math.pi / SIDES)

    def way(c):
        _doorway(c, half, HUB_WALL, inner, "shell", HUB + 5.0, FLOOR)
        _doorway(c, 1.36, 2.62, outer, "shell", 0.0, FLOOR)
        _reveal(c, inner, outer, "metal")
        _door_frame(c, inner, 1)
    for port in range(6):
        _at_port(p, port, way)
    # Lights: a ring on the ceiling.
    for k in range(0, SIDES, 2):
        a = 2 * math.pi * k / SIDES
        c, s = math.cos(a), math.sin(a)
        at = lambda r, t: (r * c - t * s, 7.72, r * s + t * c)
        _inside(p, [at(4.0, -0.7), at(4.0, 0.7), at(4.3, 0.7), at(4.3, -0.7)], "light", up)
    return p


def bank():
    """A 4 m length of soil bank along X, 5 m deep and 2.4 m high."""
    p = Piece()
    outline = [(-2.5, 0.0), (-0.5, 2.4), (0.5, 2.4), (2.5, 0.0)]
    for (az, ay), (bz, by) in zip(outline, outline[1:]):
        p.poly([(-2.0, ay, az), (-2.0, by, bz), (2.0, by, bz), (2.0, ay, az)], "soil", (0.0, 0.1, 0.0))
    for x in (-2.0, 2.0):
        p.poly([(x, y, z) for z, y in outline], "soil", (0.0, 0.1, 0.0))
    return p


def radiator():
    """A panel that sheds heat to the sky from both its faces, 6 m long (X)."""
    p = Piece()
    for x in (-2.4, 2.4):
        p.box((x - 0.25, 0.0, -0.4), (x + 0.25, 0.12, 0.4), "concrete", "y")
        p.box((x - 0.07, 0.12, -0.07), (x + 0.07, 1.0, 0.07), "frame", "yY")
    for y in (0.95, 4.55):
        p.box((-3.0, y, -0.11), (3.0, y + 0.2, 0.11), "metal", "")
    p.box((-2.95, 1.15, -0.035), (2.95, 4.55, 0.035), "shell", "yY")
    for k in range(9):
        x = -2.9 + 5.8 * k / 8
        p.box((x - 0.04, 1.15, -0.07), (x + 0.04, 4.55, 0.07), "metal", "yY")
    return p


def sun_panel():
    """Solar cells on a post, 5.6 m wide, leaning back from +Z by 40°."""
    p = Piece()
    p.box((-0.5, 0.0, -0.5), (0.5, 0.15, 0.5), "concrete", "y")
    p.box((-0.1, 0.15, -0.1), (0.1, 2.1, 0.1), "frame", "yY")
    c, s = math.cos(math.radians(50)), math.sin(math.radians(50))
    # u across, v up its slope, w out of its face
    at = lambda u, v, w: (u, 2.1 + v * s + w * c, -v * c + w * s)

    def plate(u0, u1, v0, v1, w0, w1, material, back):
        corners = lambda w: [at(u0, v0, w), at(u1, v0, w), at(u1, v1, w), at(u0, v1, w)]
        middle = at((u0 + u1) / 2, (v0 + v1) / 2, (w0 + w1) / 2)
        low, high = corners(w0), corners(w1)
        p.poly(high, material, middle)
        p.poly(low, back, middle)
        for k in range(4):
            p.poly([low[k], low[(k + 1) % 4], high[(k + 1) % 4], high[k]], back, middle)
    plate(-2.8, 2.8, -1.5, 1.5, 0.0, 0.07, "metal", "metal")
    for i in range(4):
        for j in range(2):
            u, v = -2.72 + 1.37 * i, -1.42 + 1.43 * j
            plate(u, u + 1.33, v, v + 1.39, 0.07, 0.085, "solar", "solar")
    return p


def sphere_tank():
    """A round tank for what must stay cold or under pressure, 5 m high."""
    p = Piece()
    r, y = 2.0, 2.9
    steps, rows = 16, 8
    at = lambda k, j: (r * math.sin(math.pi * j / rows) * math.cos(2 * math.pi * k / steps),
            y - r * math.cos(math.pi * j / rows), r * math.sin(math.pi * j / rows) * math.sin(2 * math.pi * k / steps))
    for j in range(rows):
        for k in range(steps):
            a, b, c, d = at(k, j), at(k + 1, j), at(k + 1, j + 1), at(k, j + 1)
            points = [a, b, c] if j == rows - 1 else [a, c, d] if j == 0 else [a, b, c, d]
            p.poly(points, "wall", (0.0, y, 0.0))
    _tube(p, (0, y - 0.12, 0), r + 0.04, r + 0.04, 0.24, "trim", steps, "trim", "trim")
    for x in (-1.5, 1.5):
        for z in (-1.5, 1.5):
            p.box((x - 0.3, 0.0, z - 0.3), (x + 0.3, 0.12, z + 0.3), "concrete", "y")
            _bar(p, (x, 0.12, z), (x * 0.88, y, z * 0.88), 0.16, "frame")
    p.box((-0.3, y + r - 0.1, -0.3), (0.3, y + r + 0.2, 0.3), "metal", "y")
    p.box((-0.1, 0.5, -0.1), (0.1, 1.0, 0.1), "metal", "Y")
    p.box((-0.1, 0.4, -0.1), (0.1, 0.6, 2.4), "metal", "")
    p.box((-0.35, 0.0, 2.1), (0.35, 1.1, 2.6), "shell", "y")
    return p


def dish():
    """A radio dish 5 m across, looking up along +Z at 45°."""
    p = Piece()
    _tube(p, (0, 0, 0), 1.1, 1.1, 0.25, "concrete", 12, "concrete")
    _tube(p, (0, 0.25, 0), 0.45, 0.35, 2.2, "shell", 10, "shell")
    p.box((-0.55, 2.2, -0.45), (0.55, 3.1, 0.35), "metal", "")
    c = math.sqrt(0.5)
    at = lambda u, v, w: (u, 3.0 + v * c + w * c, 0.2 - v * c + w * c)
    steps = 16
    rings = [(0.0, 0.0), (1.3, 0.2), (2.5, 0.85)]  # how wide, how far out
    spot = lambda k, ring: at(ring[0] * math.cos(2 * math.pi * k / steps), ring[0] * math.sin(2 * math.pi * k / steps), ring[1])
    behind, ahead = at(0, 0, -6.0), at(0, 0, 9.0)
    for inner, outer in zip(rings, rings[1:]):
        for k in range(steps):
            points = [spot(k, inner), spot(k, outer), spot(k + 1, outer), spot(k + 1, inner)]
            if inner[0] == 0.0:
                points = points[:3]
            p.poly(points, "shell", behind)
            p.poly(points, "metal", ahead)
    for k in (2, 7, 13):
        _bar(p, spot(k, rings[1]), at(0, 0, 2.3), 0.05, "frame")
    a, b = at(0, 0, 2.2), at(0, 0, 2.5)
    _bar(p, a, b, 0.25, "frame")
    return p


def marker():
    """A light on a post, 1 m high, along a path."""
    p = Piece()
    p.box((-0.12, 0.0, -0.12), (0.12, 0.05, 0.12), "frame", "y")
    p.box((-0.03, 0.05, -0.03), (0.03, 0.85, 0.03), "metal", "yY")
    p.box((-0.07, 0.85, -0.07), (0.07, 1.0, 0.07), "light", "")
    return p


PIECES = {
    "hub": hub, "module": module, "light_well": light_well, "greenhouse": greenhouse, "tube": tube,
    "tube_in": tube_in, "airlock": airlock, "airlock_in": airlock_in, "airlock_leaf": airlock_leaf, "hub_in": hub_in,
    "module_in": module_in, "module_in_1": module_in_1, "module_in_2": module_in_2, "greenhouse_in": greenhouse_in,
    "bank": bank, "radiator": radiator, "sun_panel": sun_panel,
    "sphere_tank": sphere_tank, "dish": dish, "marker": marker,
}

if __name__ == "__main__":
    for name, count in kit.export(pieces=PIECES).items():
        print("%-14s %4d triangles" % (name, count))
