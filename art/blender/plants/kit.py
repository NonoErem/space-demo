# The plants and rocks that stand on a planet's ground by biome
# (docs/systems/biomes.md, steps 3 and 14), made from numbers and exported as .glb to
# godot/assets/models/plants/.
#
# Run in a background Blender (5.x), from the repository's root:
#   blender --background --factory-startup --python art/blender/plants/kit.py
# With "-- preview <out.png>" after it, it also renders them all in a row.
#
# Low-poly and faceted, in flat colours (docs/art.md): the game draws
# thousands of each, so each stays under a few hundred triangles. Their
# irregular shapes come from a fixed seed per kind, the same every run. The
# game varies each copy: its size, turn, lean and shade.
#
# Coordinates are Godot's (+Y up), in metres, at a usual size; the origin is at
# the foot, on the ground, the ground at y = 0. Parts go a little below it, so
# that a copy on a slope or leaning does not float.
#
# Materials are named: "bark", "leaves", "cactus", "sage", "rock", "ice", and
# those seen from both sides: "blade" (fronds, grass), "straw", "reed".
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "godot", "assets", "models", "plants")

# Colours (docs/art.md: flat, a little roughness); the game shades each copy.
COLOURS = {
    "bark": ((0x6b, 0x55, 0x42), 0.9),
    "leaves": ((0x4f, 0x7d, 0x3a), 0.8),
    "blade": ((0x6f, 0x93, 0x45), 0.8),
    "cactus": ((0x5d, 0x80, 0x52), 0.7),
    "rock": ((0x8a, 0x84, 0x7c), 0.9),
    "straw": ((0xb8, 0xa1, 0x5c), 0.9),
    "sage": ((0x83, 0x93, 0x78), 0.9),
    "reed": ((0x8c, 0x93, 0x4a), 0.8),
    "ice": ((0xd2, 0xe4, 0xee), 0.4),
}
TWO_SIDED = ("blade", "straw", "reed")


def to_blender(p):
    x, y, z = p
    return (x, -z, y)


class Piece:
    """Polygons in Godot's axes, each with a material name."""

    def __init__(self):
        self.polygons = []  # (points, material)

    def poly(self, points, material, away=None):
        """A polygon; away: a point it faces away from, else as wound."""
        points = list(points)
        if away is not None:
            n = _normal(points)
            middle = [sum(q[i] for q in points) / len(points) for i in range(3)]
            if sum(n[i] * (middle[i] - away[i]) for i in range(3)) < 0:
                points.reverse()
        self.polygons.append((points, material))

    def prism(self, a, b, r0, r1, sides, material, cap=True, turn=0.0):
        """A tapering column from a (radius r0) to b (radius r1), its sides
        facing out; capped at b."""
        axis = Vector(b) - Vector(a)
        up = axis.normalized()
        side = up.cross(Vector((0, 0, 1)) if abs(up.z) < 0.9 else Vector((1, 0, 0))).normalized()
        other = up.cross(side)
        ring0, ring1 = [], []
        for k in range(sides):
            t = turn + math.tau * k / sides
            d = side * math.cos(t) + other * math.sin(t)
            ring0.append(tuple(Vector(a) + d * r0))
            ring1.append(tuple(Vector(b) + d * r1))
        middle = tuple((Vector(a) + Vector(b)) / 2)
        for k in range(sides):
            n = (k + 1) % sides
            self.poly([ring0[k], ring0[n], ring1[n], ring1[k]], material, middle)
        if cap and r1 > 0:
            self.poly(ring1, material, a)

    def cone(self, base, top, radius, sides, material, turn=0.0, bottom=True):
        """A cone from a disc at base to a point at top."""
        ring = []
        for k in range(sides):
            t = turn + math.tau * k / sides
            ring.append((base[0] + radius * math.cos(t), base[1], base[2] + radius * math.sin(t)))
        for k in range(sides):
            self.poly([ring[k], ring[(k + 1) % sides], top], material, base)
        if bottom:
            self.poly(ring, material, top)

    def lump(self, centre, size, material, rng, rough=0.18, flat=1.0, detail=1):
        """A rough ball: an icosahedron, split `detail` times, each corner
        pushed in or out; size is (x, y, z) radii; flat squashes its bottom."""
        vertices, faces = _icosphere(detail)
        moved = {}
        for i, v in enumerate(vertices):
            s = 1.0 + rng.uniform(-rough, rough)
            p = Vector((v[0] * size[0] * s, v[1] * size[1] * s, v[2] * size[2] * s))
            if p.y < 0:
                p.y *= flat
            moved[i] = tuple(Vector(centre) + p)
        for f in faces:
            self.poly([moved[i] for i in f], material, centre)


def _icosphere(detail):
    t = (1 + 5 ** 0.5) / 2
    vs = [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t),
          (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]
    vs = [tuple(Vector(v).normalized()) for v in vs]
    fs = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2),
          (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5),
          (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    for _ in range(detail - 1):
        cache = {}

        def middle(a, b):
            key = (min(a, b), max(a, b))
            if key not in cache:
                cache[key] = len(vs)
                vs.append(tuple(((Vector(vs[a]) + Vector(vs[b])) / 2).normalized()))
            return cache[key]

        new = []
        for a, b, c in fs:
            ab, bc, ca = middle(a, b), middle(b, c), middle(c, a)
            new += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
        fs = new
    return vs, fs


def _normal(points):
    """A flat polygon's normal by its winding (Newell's method)."""
    n = [0.0, 0.0, 0.0]
    for k in range(len(points)):
        p, q = points[k], points[(k + 1) % len(points)]
        n[0] += (p[1] - q[1]) * (p[2] + q[2])
        n[1] += (p[2] - q[2]) * (p[0] + q[0])
        n[2] += (p[0] - q[0]) * (p[1] + q[1])
    return n


# --- trees

def conifer():
    """A pine of 12 m: a trunk and four stacked cones, narrower going up."""
    p = Piece()
    p.prism((0, -0.3, 0), (0, 3.0, 0), 0.3, 0.2, 6, "bark", cap=False)
    tiers = [(1.8, 3.0, 6.5), (4.2, 2.4, 8.2), (6.6, 1.8, 10.0), (8.9, 1.2, 12.0)]
    for i, (base, radius, top) in enumerate(tiers):
        p.cone((0, base, 0), (0, top, 0), radius, 8, "leaves", turn=i * 0.4)
    return p


def broadleaf():
    """A round-crowned tree of 10 m: a trunk forking into a crown of lumps."""
    rng = random.Random(2)
    p = Piece()
    p.prism((0, -0.3, 0), (0, 4.0, 0), 0.35, 0.25, 6, "bark", cap=False)
    p.prism((0, 3.6, 0), (1.2, 5.6, 0.3), 0.2, 0.12, 5, "bark", cap=False)
    p.prism((0, 3.6, 0), (-1.0, 5.4, -0.6), 0.2, 0.12, 5, "bark", cap=False)
    p.lump((0, 6.8, 0), (3.0, 2.6, 3.0), "leaves", rng, flat=0.7)
    p.lump((1.6, 6.0, 0.6), (1.8, 1.6, 1.8), "leaves", rng)
    p.lump((-1.4, 6.2, -0.9), (1.9, 1.7, 1.9), "leaves", rng)
    return p


def palm():
    """A palm of 9 m: a curved trunk and a crown of drooping fronds."""
    rng = random.Random(3)
    p = Piece()
    points = [(0.0, -0.3, 0.0)]
    for k in range(1, 7):
        h = 8.5 * k / 6
        points.append((0.9 * (h / 8.5) ** 2, h, 0.0))
    for k in range(6):
        p.prism(points[k], points[k + 1], 0.28 - 0.02 * k, 0.26 - 0.02 * k, 6, "bark", cap=(k == 5))
    top = Vector(points[-1])
    for k in range(8):
        t = math.tau * k / 8 + rng.uniform(-0.15, 0.15)
        out = Vector((math.cos(t), 0, math.sin(t)))
        side = Vector((-math.sin(t), 0, math.cos(t)))
        length = 3.4 + rng.uniform(-0.3, 0.3)
        mid = top + out * length * 0.5 + Vector((0, 0.5, 0))
        end = top + out * length + Vector((0, -1.3, 0))
        # A frond: a narrow leaf, wide in its middle, bent down at its end.
        p.poly([tuple(top), tuple(mid + side * 0.45), tuple(mid)], "blade")
        p.poly([tuple(top), tuple(mid), tuple(mid - side * 0.45)], "blade")
        p.poly([tuple(mid + side * 0.45), tuple(end), tuple(mid)], "blade")
        p.poly([tuple(mid), tuple(end), tuple(mid - side * 0.45)], "blade")
    return p


def acacia():
    """A savanna tree of 6 m: a leaning trunk forking into a wide, flat crown."""
    rng = random.Random(4)
    p = Piece()
    p.prism((0, -0.3, 0), (0.3, 2.6, 0), 0.25, 0.18, 6, "bark", cap=False)
    for end in ((1.8, 4.6, 0.6), (-1.4, 4.4, -0.4), (0.4, 4.8, -1.5)):
        p.prism((0.3, 2.4, 0), end, 0.15, 0.08, 5, "bark", cap=False)
    p.lump((0.2, 5.0, -0.3), (3.6, 0.7, 3.2), "leaves", rng, rough=0.12)
    return p


def cactus():
    """A desert cactus of 3.5 m: a ribbed column with two raised arms."""
    p = Piece()
    p.prism((0, -0.2, 0), (0, 3.3, 0), 0.28, 0.26, 8, "cactus", cap=False)
    p.cone((0, 3.3, 0), (0, 3.55, 0), 0.26, 8, "cactus", bottom=False)
    for side, low, high in ((1, 1.3, 2.6), (-1, 1.8, 2.9)):
        elbow = (0.75 * side, low, 0)
        p.prism((0.15 * side, low - 0.15, 0), elbow, 0.15, 0.15, 6, "cactus", cap=False)
        p.prism(elbow, (0.75 * side, high, 0), 0.16, 0.15, 6, "cactus", cap=False)
        p.cone((0.75 * side, high, 0), (0.75 * side, high + 0.15, 0), 0.15, 6, "cactus", bottom=False)
    return p


def spruce():
    """A taiga spruce of 14 m: six narrow tiers, nearly to the ground."""
    p = Piece()
    p.prism((0, -0.3, 0), (0, 1.8, 0), 0.25, 0.18, 6, "bark", cap=False)
    tiers = [(1.0, 1.9, 4.6), (3.0, 1.65, 6.4), (5.0, 1.4, 8.2), (7.0, 1.1, 10.0), (9.0, 0.85, 11.8), (10.9, 0.6, 14.0)]
    for i, (base, radius, top) in enumerate(tiers):
        p.cone((0, base, 0), (0, top, 0), radius, 7, "leaves", turn=i * 0.45)
    return p


def swamp_tree():
    """A swamp tree of 11 m: a foot spread on roots, and a wide crown with
    moss hanging from its edge."""
    rng = random.Random(12)
    p = Piece()
    p.prism((0, -0.3, 0), (0, 1.8, 0), 0.75, 0.35, 7, "bark", cap=False)
    p.prism((0, 1.8, 0), (0.2, 7.6, 0), 0.35, 0.2, 7, "bark", cap=False)
    for k in range(4):
        t = math.tau * k / 4 + 0.4
        p.prism((1.5 * math.cos(t), -0.3, 1.5 * math.sin(t)), (0.2 * math.cos(t), 1.6, 0.2 * math.sin(t)),
                0.16, 0.2, 4, "bark", cap=False)
    p.lump((0.2, 8.9, 0), (3.1, 1.7, 2.9), "leaves", rng, flat=0.5)
    p.lump((-1.9, 7.8, 0.8), (1.7, 0.9, 1.6), "leaves", rng, flat=0.5)
    p.lump((2.0, 7.6, -0.7), (1.6, 0.9, 1.7), "leaves", rng, flat=0.5)
    for x, z in ((-2.6, 1.4), (-1.6, -0.2), (-2.7, 0.3), (2.6, -1.4), (2.8, -0.2), (1.5, -1.5), (0.6, 1.7), (-0.5, -1.8)):
        t = rng.uniform(0, math.tau)
        across = Vector((math.cos(t), 0, math.sin(t))) * 0.35
        top = Vector((x, 7.9, z))
        p.poly([tuple(top - across), tuple(top + across), (x, 7.9 - rng.uniform(1.8, 3.0), z)], "reed")
    return p


def dead_tree():
    """A dead tree of 7 m: a bent, bare trunk, its top and branches broken."""
    p = Piece()
    p.prism((0, -0.3, 0), (0.15, 3.0, 0.1), 0.3, 0.2, 6, "bark", cap=False)
    p.prism((0.15, 2.9, 0.1), (-0.2, 5.2, 0.3), 0.2, 0.12, 5, "bark", cap=False)
    p.prism((-0.2, 5.1, 0.3), (0.2, 7.0, 0.1), 0.12, 0.03, 4, "bark")
    for a, b, r in (((0.1, 2.6, 0.1), (1.7, 4.2, 0.5), 0.12), ((0.0, 3.8, 0.2), (-1.6, 5.3, -0.3), 0.1),
            ((-0.1, 4.6, 0.2), (0.7, 5.9, 1.2), 0.08), ((1.1, 3.6, 0.35), (1.5, 4.9, -0.4), 0.06),
            ((-0.9, 4.6, -0.1), (-1.2, 5.1, 1.0), 0.05)):
        p.prism(a, b, r, r * 0.3, 4, "bark")
    return p


# --- trees seen from afar (300 m to 3 km): their outline in a few triangles,
# as tall and wide as the full ones

def _far(crowns, trunk=None):
    """Crowns (middle height, half height down, half height up, radius), each
    two cones foot to foot, or one if its half down is 0; trunk (height,
    radius)."""
    p = Piece()
    if trunk:
        p.prism((0, -0.5, 0), (0, trunk[0], 0), trunk[1], trunk[1], 3, "bark", cap=False)
    for middle, down, up, radius in crowns:
        p.cone((0, middle, 0), (0, middle + up, 0), radius, 5, "leaves", bottom=False)
        if down:
            p.cone((0, middle, 0), (0, middle - down, 0), radius, 5, "leaves", bottom=False)
    return p


def conifer_far():
    return _far([(1.5, 0, 10.5, 2.6)])


def spruce_far():
    return _far([(0.8, 0, 13.2, 1.7)])


def broadleaf_far():
    return _far([(6.4, 2.8, 3.2, 3.0)])


def palm_far():
    return _far([(8.0, 0.4, 1.0, 2.8)], (8.2, 0.25))


def acacia_far():
    return _far([(5.0, 0.6, 0.7, 3.4)], (4.6, 0.25))


def swamp_tree_far():
    return _far([(8.4, 1.4, 2.2, 3.2)], (7.4, 0.4))


# --- small plants

def shrub():
    """A bush of 1.2 m: a few leafy lumps."""
    rng = random.Random(5)
    p = Piece()
    p.lump((0, 0.5, 0), (0.8, 0.65, 0.8), "leaves", rng, flat=0.6)
    p.lump((0.5, 0.4, 0.3), (0.5, 0.45, 0.5), "leaves", rng, flat=0.6)
    p.lump((-0.4, 0.35, -0.4), (0.5, 0.4, 0.5), "leaves", rng, flat=0.6)
    return p


def bush():
    """A low, hardy bush of 0.5 m, for cold ground: one flat, rough lump."""
    rng = random.Random(6)
    p = Piece()
    p.lump((0, 0.15, 0), (0.8, 0.35, 0.7), "leaves", rng, rough=0.3, flat=0.3)
    return p


def sagebrush():
    """A grey-green bush of 0.7 m, of dry ground: a woody foot under two rough
    lumps."""
    rng = random.Random(13)
    p = Piece()
    p.lump((0, 0.38, 0), (0.55, 0.32, 0.5), "sage", rng, rough=0.3, flat=0.7)
    p.lump((0.35, 0.3, 0.25), (0.35, 0.28, 0.35), "sage", rng, rough=0.3, flat=0.7)
    p.prism((0, -0.1, 0), (0, 0.3, 0), 0.07, 0.07, 4, "bark", cap=False)
    return p


def reeds():
    """A clump of reeds of 1.8 m: tall, narrow blades, some with brown heads."""
    rng = random.Random(14)
    p = Piece()
    for k in range(11):
        t = math.tau * k / 11 + rng.uniform(-0.3, 0.3)
        out = Vector((math.cos(t), 0, math.sin(t)))
        side = Vector((-math.sin(t), 0, math.cos(t)))
        foot = out * rng.uniform(0.08, 0.35) + Vector((0, -0.05, 0))
        tip = foot + out * rng.uniform(0.05, 0.3) + Vector((0, rng.uniform(1.2, 1.85), 0))
        p.poly([tuple(foot - side * 0.05), tuple(foot + side * 0.05), tuple(tip)], "reed")
        if k % 4 == 0:
            p.prism(tuple(foot.lerp(tip, 0.8)), tuple(tip), 0.035, 0.035, 4, "bark")
    return p


def fern():
    """A fern of 0.8 m: fronds arching out from one spot."""
    rng = random.Random(15)
    p = Piece()
    for k in range(7):
        t = math.tau * k / 7 + rng.uniform(-0.2, 0.2)
        out = Vector((math.cos(t), 0, math.sin(t)))
        side = Vector((-math.sin(t), 0, math.cos(t)))
        length = rng.uniform(0.75, 1.0)
        foot = Vector((0, -0.05, 0))
        mid = out * length * 0.5 + Vector((0, rng.uniform(0.6, 0.8), 0))
        end = out * length + Vector((0, rng.uniform(0.25, 0.4), 0))
        p.poly([tuple(foot), tuple(mid + side * 0.16), tuple(mid - side * 0.16)], "blade")
        p.poly([tuple(mid - side * 0.16), tuple(mid + side * 0.16), tuple(end)], "blade")
    return p


def grass():
    """A tuft of grass of 0.6 m: blades leaning out from one spot."""
    return _tuft(7, "blade", 0.35)


def dry_grass():
    """A tuft of dry grass of 0.6 m: as grass, straw-coloured and wider."""
    return _tuft(16, "straw", 0.45)


def _tuft(seed, material, widest):
    """Seven blades leaning out from one spot, by up to `widest` m."""
    rng = random.Random(seed)
    p = Piece()
    for k in range(7):
        t = math.tau * k / 7 + rng.uniform(-0.3, 0.3)
        out = Vector((math.cos(t), 0, math.sin(t)))
        side = Vector((-math.sin(t), 0, math.cos(t)))
        foot = out * 0.06
        tip = out * rng.uniform(0.2, widest) + Vector((0, rng.uniform(0.45, 0.65), 0))
        p.poly([tuple(foot - side * 0.05 + Vector((0, -0.05, 0))), tuple(foot + side * 0.05 + Vector((0, -0.05, 0))),
                tuple(tip)], material)
    return p


# --- rocks

def boulder():
    """A boulder of 1.6 m: a rough, squat ball sunk a little in the ground."""
    rng = random.Random(8)
    p = Piece()
    p.lump((0, 0.55, 0), (1.1, 0.8, 0.9), "rock", rng, rough=0.22, detail=2)
    return p


def slab():
    """A slab of rock of 3 m across, 0.8 m high: flat, broken edges."""
    rng = random.Random(9)
    p = Piece()
    p.lump((0, 0.2, 0), (1.6, 0.6, 1.1), "rock", rng, rough=0.25, flat=0.4)
    return p


def spire():
    """A spire of rock of 4.5 m: a leaning, tapering column, its top broken."""
    rng = random.Random(10)
    p = Piece()
    p.prism((0, -0.4, 0), (0.25, 2.5, 0.1), 0.9, 0.6, 6, "rock", cap=False, turn=0.3)
    p.prism((0.25, 2.5, 0.1), (0.4, 4.2, 0.05), 0.6, 0.3, 6, "rock", cap=False, turn=0.5)
    p.lump((0.4, 4.3, 0.05), (0.35, 0.3, 0.35), "rock", rng, rough=0.3)
    return p


def pebbles():
    """A scatter of stones over 2 m, the largest 0.4 m."""
    rng = random.Random(11)
    p = Piece()
    for k in range(6):
        t = math.tau * k / 6 + rng.uniform(-0.4, 0.4)
        d = rng.uniform(0.2, 0.9)
        s = rng.uniform(0.12, 0.22)
        p.lump((d * math.cos(t), s * 0.5, d * math.sin(t)), (s * 1.2, s, s), "rock", rng, rough=0.25, flat=0.3)
    return p


def ice_block():
    """Broken ice of 1.5 m: slabs pushed up and tilted, as where floes meet."""
    rng = random.Random(17)
    p = Piece()
    for x, z, turn, tilt, half, tall in ((0.0, 0.0, 0.3, 0.5, 0.85, 1.5), (0.9, 0.5, 1.6, 0.75, 0.6, 0.9),
            (-0.8, 0.4, 2.7, 0.65, 0.65, 1.1), (0.2, -0.9, 4.2, 0.9, 0.5, 0.7)):
        wide = Vector((math.cos(turn), 0, math.sin(turn))) * half
        thick = Vector((-math.sin(turn), 0, math.cos(turn)))
        low = Vector((x, -0.2, z))
        high = low + thick * tall * math.tan(tilt) * 0.6 + Vector((0, tall + 0.2, 0))
        corners = []
        for at, narrow in ((low, 1.0), (high, 0.7)):
            drop = Vector((0, rng.uniform(0.0, 0.3) * tall if at is high else 0.0, 0))
            for s, t in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                corners.append(tuple(at + wide * s * narrow + thick * t * 0.14 - (drop if s > 0 else Vector())))
        middle = tuple((low + high) / 2)
        for k in range(4):
            n = (k + 1) % 4
            p.poly([corners[k], corners[n], corners[4 + n], corners[4 + k]], "ice", middle)
        p.poly(corners[4:], "ice", middle)
    return p


PIECES = {
    "conifer": conifer, "broadleaf": broadleaf, "palm": palm, "acacia": acacia, "cactus": cactus,
    "shrub": shrub, "bush": bush, "grass": grass,
    "boulder": boulder, "slab": slab, "spire": spire, "pebbles": pebbles,
    "spruce": spruce, "swamp_tree": swamp_tree, "dead_tree": dead_tree, "sagebrush": sagebrush, "reeds": reeds,
    "fern": fern, "dry_grass": dry_grass, "ice_block": ice_block,
}
FAR_PIECES = {
    "conifer_far": conifer_far, "broadleaf_far": broadleaf_far, "palm_far": palm_far, "acacia_far": acacia_far,
    "spruce_far": spruce_far, "swamp_tree_far": swamp_tree_far,
}


# --- Blender

def material(name):
    """A material of a flat colour, made or found; one-sided but for blades."""
    found = bpy.data.materials.get(name)
    if found:
        return found
    colour, roughness = COLOURS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = name not in TWO_SIDED
    shader = m.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*[(c / 255) ** 2.2 for c in colour], 1.0)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = 0.0
    return m


def make(name, piece, scene):
    """A mesh object from a piece, flat shaded, one material slot per name."""
    vertices, faces, slots = [], [], []
    index = {}
    names = []
    for points, mat in piece.polygons:
        if mat not in names:
            names.append(mat)
        face = []
        for q in points:
            key = (tuple(round(v, 6) for v in q), mat)
            if key not in index:
                index[key] = len(vertices)
                vertices.append(to_blender(q))
            face.append(index[key])
        faces.append(face)
        slots.append(names.index(mat))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    for mat in names:
        mesh.materials.append(material(mat))
    mesh.polygons.foreach_set("material_index", slots)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    return obj


def triangles(piece):
    return sum(len(points) - 2 for points, _ in piece.polygons)


def clear(scene):
    for obj in list(scene.objects):
        bpy.data.objects.remove(obj)


def export(out=OUT):
    """Makes and exports every piece, in a background Blender only."""
    if not bpy.app.background:
        raise RuntimeError("run in the background: blender --background --factory-startup --python kit.py")
    os.makedirs(out, exist_ok=True)
    scene = bpy.context.scene
    clear(scene)
    made = {}
    for name, build in (PIECES | FAR_PIECES).items():
        piece = build()
        obj = make(name, piece, scene)
        for other in scene.objects:
            other.select_set(other == obj)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + ".glb"), export_format="GLB",
                use_selection=True, export_yup=True, export_apply=True)
        mesh = obj.data
        bpy.data.objects.remove(obj)
        bpy.data.meshes.remove(mesh)
        made[name] = triangles(piece)
    return made


def preview(path):
    """Every piece in a row on a plain ground, with a 1.8 m person for scale,
    rendered from the front and a little above."""
    scene = bpy.context.scene
    clear(scene)
    x = 0.0
    widths = {"conifer": 6.5, "broadleaf": 8, "palm": 8, "acacia": 8, "cactus": 2.5, "shrub": 2.5, "bush": 2,
              "grass": 1.2, "boulder": 2.6, "slab": 3.6, "spire": 2.4, "pebbles": 2.4,
              "spruce": 4.5, "swamp_tree": 8, "dead_tree": 4, "sagebrush": 1.8, "reeds": 1.6, "fern": 2.2,
              "dry_grass": 1.2, "ice_block": 3}
    for name, build in PIECES.items():
        x += widths[name] / 2
        obj = make(name, build(), scene)
        obj.location = (x, 0, 0)
        x += widths[name] / 2 + 1.0
    person = make("person", _person(), scene)
    person.location = (-1.5, 0, 0)
    bpy.ops.mesh.primitive_plane_add(size=1, location=(x / 2, 0, 0))
    ground = bpy.context.active_object
    ground.scale = (x + 20, 40, 1)
    ground.data.materials.append(_plain("ground", (0.55, 0.5, 0.42)))
    bpy.ops.object.camera_add(location=(x / 2 - 1, -x * 0.98, 8), rotation=(math.radians(88), 0, 0))
    scene.camera = bpy.context.active_object
    scene.camera.data.lens = 32
    bpy.ops.object.light_add(type="SUN", rotation=(math.radians(50), math.radians(-20), math.radians(30)))
    bpy.context.active_object.data.energy = 4.0
    scene.world = bpy.data.worlds.new("sky")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.7, 0.9, 1)
    scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 2400
    scene.render.resolution_y = 480
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def _person():
    p = Piece()
    p.prism((0, 0, 0), (0, 1.5, 0), 0.22, 0.22, 6, "rock", cap=True)
    p.lump((0, 1.65, 0), (0.15, 0.17, 0.15), "rock", random.Random(1), rough=0.0)
    return p


def _plain(name, colour):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (*colour, 1.0)
    return m


if __name__ == "__main__":
    for name, count in export().items():
        print("%-10s %4d triangles" % (name, count))
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(args) == 2 and args[0] == "preview":
        preview(os.path.abspath(args[1]))
