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
        _sweep(p, wall, z0, z1, "concrete", "zZ")
    # A rib round each end's opening, and the outpost's colour above it.
    for s in (-1, 1):
        lo, hi = sorted((s * 7.0, s * 7.12))
        for x in (-2.1, 1.8):
            p.box((x, 0.0, lo), (x + 0.3, 3.3, hi), "frame", "y")
        p.box((-2.1, 3.3, lo), (2.1, 3.6, hi), "trim", "")
    return p


def light_well():
    """A window's way out through a module's soil, from its middle (the origin)
    towards +Z: glass 2 m wide, 5.9 m out."""
    p = Piece()
    x, y0, y1, z0, z1 = 1.25, 1.0, 3.1, 2.8, 5.9
    p.box((-x, y0, z0), (x, y1, z1 - 0.25), "concrete", "yz")
    p.box((-x - 0.12, y1, z0), (x + 0.12, y1 + 0.18, z1 + 0.15), "metal", "")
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
    _sweep(p, [(-5.2, 0.0), (-5.2, 0.8), (5.2, 0.8), (5.2, 0.0)], -6.9, 6.9, "concrete")
    _sweep(p, glass, -6.9, 6.9, "grow")
    rib = [(x * 1.02, y * 1.02) for x, y in glass]
    for k in range(8):
        z = -6.8 + 13.6 * k / 7
        _sweep(p, rib, z - 0.09, z + 0.09, "shell", "zZ")
    for x, y in glass[1:-1]:
        _bar(p, (x * 1.005, y * 1.005, -6.9), (x * 1.005, y * 1.005, 6.9), 0.08, "shell")
    wall = [(x * 1.06, y * 1.05) for x, y in _arch(5.0, 0.8, 4.6, 8)]
    for z0, z1 in ((-7.0, -6.75), (6.75, 7.0)):
        _sweep(p, wall, z0, z1, "concrete", "zZ")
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
        _sweep(p, rib, z - 0.12, z + 0.12, "metal", "zZ")
    for s in (-1, 1):
        _sweep(p, [(s * 1.5, 1.0), (s * 2.9, 0.0)], -h, h, "soil")
        for z in (-h, h):
            p.poly([(s * 1.5, 0.0, z), (s * 1.5, 1.0, z), (s * 2.9, 0.0, z)], "soil", (s * 1.9, 0.3, 0.0))
    return p


def airlock():
    """A way out: a chamber 4.4 m wide with its outer door at +Z, a lamp and a
    light over it."""
    p = Piece()
    h = AIRLOCK / 2
    x, top = 2.2, 3.4
    outline = [(-x, 0.0), (-x, 2.7), (-x + 0.7, top), (x - 0.7, top), (x, 2.7), (x, 0.0)]
    _sweep(p, outline, -h, h - 0.12, "shell", "zZ")
    rim = [(a * 1.04, b * 1.03) for a, b in outline]
    for z in (-h + 0.15, 0.0, h - 0.3):
        _sweep(p, rim, z - 0.12, z + 0.12, "metal", "zZ")
    z = h - 0.12
    p.box((-1.15, 0.0, z), (-0.85, 2.6, h + 0.1), "frame", "yz")
    p.box((0.85, 0.0, z), (1.15, 2.6, h + 0.1), "frame", "yz")
    p.box((-0.85, 2.3, z), (0.85, 2.6, h + 0.1), "frame", "zxX")
    p.box((-0.85, 0.0, z), (0.85, 2.3, z + 0.08), "trim", "yz")
    p.box((-0.3, 1.35, z + 0.08), (0.3, 1.8, z + 0.11), "glass", "z")
    p.box((-0.5, 0.95, z + 0.08), (0.5, 1.05, z + 0.16), "metal", "z")
    p.box((-0.6, 2.72, z), (0.6, 2.86, h + 0.18), "light", "z")
    p.box((1.35, 1.2, z), (1.7, 1.75, h), "frame", "z")
    p.box((1.44, 1.52, h), (1.61, 1.66, h + 0.02), "warning", "z")
    p.box((-1.3, 0.0, h), (1.3, 0.12, h + 1.0), "metal", "yz")
    return p


def hub():
    """The round hub: a wall with soil heaped against it, under a dome with a
    ring of windows, a collar at each of its six ports, where the arms meet it:
    its flat sides are nearer than its corners, and a tube starts at those."""
    p = Piece()
    _tube(p, (0, 0, 0), HUB_FOOT, HUB + 0.6, 2.3, "soil", SIDES)
    _tube(p, (0, 2.3, 0), HUB + 0.6, HUB, 0.12, "soil", SIDES)
    _tube(p, (0, 2.2, 0), HUB, HUB, HUB_WALL - 2.2, "shell", SIDES)
    _tube(p, (0, HUB_WALL - 0.55, 0), HUB + 0.06, HUB + 0.06, 0.3, "trim", SIDES, "trim", "trim")
    for port in range(6):
        collar = Piece()
        _sweep(collar, _arch(1.8, 1.5, 3.16, 8), HUB - 0.35, HUB + 0.1, "metal", "zZ")
        c, s = math.cos(math.pi * port / 3), math.sin(math.pi * port / 3)
        for points, material in collar.polygons:
            p.poly([(x * c + z * s, y, z * c - x * s) for x, y, z in points], material)
    # The dome: windows all round, then panels up to a cap.
    rings = [(HUB, HUB_WALL), (9.3, 4.9), (7.6, 6.7), (5.0, 8.0), (1.8, 8.7)]
    for k, ((r0, y0), (r1, y1)) in enumerate(zip(rings, rings[1:])):
        _tube(p, (0, y0, 0), r0, r1, y1 - y0, "glass" if k == 0 else "shell", SIDES)
    _tube(p, (0, 8.6, 0), 1.9, 1.7, 0.5, "metal", SIDES, "metal")
    _tube(p, (0, 9.1, 0), 0.25, 0.2, 0.5, "glow", 8, "glow")
    turn = lambda r, k: (r * math.cos(2 * math.pi * (k + 0.5) / SIDES), r * math.sin(2 * math.pi * (k + 0.5) / SIDES))
    for (r0, y0), (r1, y1) in zip(rings, rings[1:]):
        for k in range(0, SIDES, 2):
            (ax, az), (bx, bz) = turn(r0, k), turn(r1, k)
            _bar(p, (ax, y0, az), (bx, y1, bz), 0.16, "metal")
        if y0 > HUB_WALL:
            for k in range(SIDES):
                (ax, az), (bx, bz) = turn(r0, k), turn(r0, k + 1)
                _bar(p, (ax, y0, az), (bx, y0, bz), 0.16, "metal")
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
    "airlock": airlock, "bank": bank, "radiator": radiator, "sun_panel": sun_panel,
    "sphere_tank": sphere_tank, "dish": dish, "marker": marker,
}

if __name__ == "__main__":
    for name, count in kit.export(pieces=PIECES).items():
        print("%-14s %4d triangles" % (name, count))
