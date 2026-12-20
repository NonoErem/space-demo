# The town's building kit: the pieces every building of a town is put
# together from (docs/systems/towns.md, "Drawing"), made from numbers and
# exported as .glb to godot/assets/models/town/.
#
# Run in a background Blender (5.x), from the repository's root:
#   blender --background --factory-startup --python art/blender/town/kit.py
#
# A building's size varies, so no piece is a whole building: walls stay plain
# boxes in the game, and these are put on them, tiled to the size. Each piece
# is stretched by the game only in ways that keep its windows and doors right
# (docs/systems/towns.md says which).
#
# Coordinates are Godot's (+Y up), in metres. Two kinds of frame:
# - a piece on a wall (window, door, band...): its origin on the wall's face
#   at the bottom middle of the piece, out along +Z, as a building's front;
# - a piece on a building (roof, gable, cab...): its origin at the middle of
#   the top of the walls, front along +Z.
#
# Materials are named; the game sets them (godot/town_looks.gd): "wall" and
# "roof" take each building's own colour, the others one colour for the town.
import math
import os

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "godot", "assets", "models", "town")

# The colours in Blender only (docs/art.md); the game sets its own.
COLOURS = {
    "wall": ((0xe4, 0xe2, 0xdc), 0.9, 0.0),
    "roof": ((0x3a, 0x3d, 0x42), 0.6, 0.3),   # metal, dark
    "trim": ((0xe8, 0x80, 0x0d), 0.6, 0.0),   # the culture's colour: doors, awnings, signs
    "frame": ((0x2e, 0x30, 0x33), 0.5, 0.3),  # window and door frames
    "glass": ((0x1c, 0x25, 0x30), 0.1, 0.0),  # lit warm from inside, in the game
    "metal": ((0xa9, 0xa7, 0xa1), 0.6, 0.2),  # sills, bands, shutters, copings
    "wood": ((0x8a, 0x6a, 0x4a), 0.8, 0.0),
    "glow": ((0xff, 0xb0, 0x60), 0.5, 0.0),   # the tower's beacon, the pad's lights
    "concrete": ((0x9a, 0x96, 0x8e), 0.9, 0.0),  # buildings' bases and steps
    "light": ((0xff, 0xd9, 0xa0), 0.5, 0.0),  # street lamps, lit warm
    "pad": ((0x5a, 0x5c, 0x61), 0.85, 0.0),   # the landing pad
    "marking": ((0xe4, 0xe2, 0xdc), 0.8, 0.0),  # paint on the pad
    "solar": ((0x1f, 0x2c, 0x45), 0.25, 0.3),  # solar cells
    "foot": ((0x4a, 0x4c, 0x50), 0.9, 0.0),   # a darker foot along the walls
}
# Roofs' shapes, as the game's (godot/town_looks.gd), which makes them solid:
GABLE_RISE = 0.09  # a gable roof's ridge above the walls, per metre of width (about 10°)
ARCH_RISE = 0.35   # a hangar's barrel roof's top, per metre of width
SHED_RISE = 0.14   # a one-way roof's rise per metre of depth, up to the front (about 8°)
SHED_LIFT = 0.02   # its top above the walls at the back wall, per metre of depth
SHED_T = 0.012     # its thickness, per metre of depth
OUT_Z = 0.0       # a wall's face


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

    def box(self, low, high, material, skip=""):
        """An axis-aligned box; skip: faces left out, of "xXyYzZ" (lower case
        for the low side): those against a wall or the ground, never seen."""
        x0, y0, z0 = low
        x1, y1, z1 = high
        faces = {
            "x": [(x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0)],
            "X": [(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)],
            "y": [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)],
            "Y": [(x0, y1, z0), (x0, y1, z1), (x1, y1, z1), (x1, y1, z0)],
            "z": [(x0, y0, z0), (x0, y1, z0), (x1, y1, z0), (x1, y0, z0)],
            "Z": [(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)],
        }
        for side, points in faces.items():
            if side not in skip:
                self.poly(points, material)

    def frame(self, x0, x1, y0, y1, bar, out, material="frame", glass=0.02, inside=False):
        """A rectangular frame round an opening, standing out of the wall, with
        glass across it just off the wall; inside: in a surround, which hides
        its outer faces (they would flicker against the surround's)."""
        self.box((x0 - bar, y0 - bar, 0), (x1 + bar, y0, out), material, "z" + ("xXy" if inside else ""))
        self.box((x0 - bar, y1, 0), (x1 + bar, y1 + bar, out), material, "z" + ("xXY" if inside else ""))
        self.box((x0 - bar, y0, 0), (x0, y1, out), material, "zyY" + ("x" if inside else ""))
        self.box((x1, y0, 0), (x1 + bar, y1, out), material, "zyY" + ("X" if inside else ""))
        if glass is not None:
            self.poly([(x0, y0, glass), (x1, y0, glass), (x1, y1, glass), (x0, y1, glass)], "glass")


# --- the pieces on walls

def _surround(p, x0, x1, y0, y1, side, out=0.14):
    """A deep surround round a window, standing out of the wall: its inner
    faces are the window's reveal, so that it sits back in a shadow."""
    p.box((x0 - side, y0 - side, 0), (x1 + side, y0, out), "metal", "z")
    p.box((x0 - side, y1, 0), (x1 + side, y1 + side, out), "metal", "z")
    p.box((x0 - side, y0, 0), (x0, y1, out), "metal", "zyY")
    p.box((x1, y0, 0), (x1 + side, y1, out), "metal", "zyY")


def window():
    """A house's or a flat's window: 1.6 m wide from 0.8 to 2.3 m above its
    storey's floor (docs/art.md), a bar down the middle, set back in a deep
    surround 1.88 m wide, 0.14 m out."""
    p = Piece()
    p.frame(-0.8, 0.8, 0.8, 2.3, 0.08, 0.06, inside=True)
    p.box((-0.025, 0.8, 0), (0.025, 2.3, 0.05), "frame", "zyY")
    _surround(p, -0.88, 0.88, 0.72, 2.38, 0.06)
    return p


def window_tall():
    """A tall window for a hall's high storeys: 1.2 m wide, 0.5 to 2.9 m, with
    a bar across near the top, in a deep surround."""
    p = Piece()
    p.frame(-0.6, 0.6, 0.5, 2.9, 0.09, 0.07, inside=True)
    p.box((-0.6, 2.25, 0), (0.6, 2.31, 0.05), "frame", "zxX")
    _surround(p, -0.69, 0.69, 0.41, 2.99, 0.06)
    return p


def strip():
    """A 3 m length of a band of high windows, 0.8 m tall: put end to end, the
    ends' half bars make whole ones."""
    p = Piece()
    p.box((-1.5, -0.08, 0), (1.5, 0.0, 0.06), "frame", "zxX")
    p.box((-1.5, 0.8, 0), (1.5, 0.88, 0.06), "frame", "zxX")
    for x0, x1 in ((-1.5, -1.46), (1.46, 1.5), (-0.03, 0.03)):
        p.box((x0, 0.0, 0), (x1, 0.8, 0.05), "frame", "zyY")
    p.poly([(-1.5, 0, 0.02), (1.5, 0, 0.02), (1.5, 0.8, 0.02), (-1.5, 0.8, 0.02)], "glass")
    return p


def shopfront():
    """A 3 m bay of a shop's front: glass from 0.4 to 2.6 m over a metal
    plate, a bar across at 2.1 m."""
    p = Piece()
    p.frame(-1.38, 1.38, 0.4, 2.6, 0.1, 0.08)
    p.box((-1.48, 0.0, 0), (1.48, 0.3, 0.06), "metal", "z")
    p.box((-1.38, 2.08, 0), (1.38, 2.14, 0.06), "frame", "zxX")
    return p


def balcony():
    """A flat's French balcony: a glass door to the floor and a rail 0.3 m out."""
    p = Piece()
    p.frame(-0.7, 0.7, 0.0, 2.3, 0.08, 0.06)
    p.box((-0.025, 0.0, 0), (0.025, 2.3, 0.05), "frame", "zyY")
    p.box((-1.1, -0.12, 0), (1.1, 0.0, 0.34), "metal", "z")
    p.box((-1.1, 0.95, 0.27), (1.1, 1.02, 0.34), "frame", "")
    for x in (-1.06, -0.35, 0.35, 1.06):
        p.box((x - 0.03, 0.0, 0.28), (x + 0.03, 0.95, 0.33), "frame", "yY")
    return p


def door():
    """A house's door, 1.2 m by 2.1 m (docs/art.md), in the town's colour, a
    small window in it and a canopy over it."""
    p = Piece()
    p.box((-0.6, 0.0, 0), (0.6, 2.1, 0.04), "trim", "zy")
    p.poly([(-0.15, 1.35, 0.045), (0.15, 1.35, 0.045), (0.15, 1.85, 0.045), (-0.15, 1.85, 0.045)], "glass")
    p.box((-0.7, 0.0, 0), (-0.6, 2.2, 0.08), "frame", "zy")
    p.box((0.6, 0.0, 0), (0.7, 2.2, 0.08), "frame", "zy")
    p.box((-0.7, 2.1, 0), (0.7, 2.2, 0.08), "frame", "zxX")
    p.box((-0.95, 2.4, 0), (0.95, 2.5, 0.7), "metal", "z")
    p.box((-0.8, -0.02, 0), (0.8, 0.12, 0.45), "metal", "zy")
    return p


def door_glass():
    """A public building's door: two glass leaves, 2 m by 2.4 m, under a
    canopy in the town's colour."""
    p = Piece()
    p.frame(-1.0, 1.0, 0.0, 2.4, 0.1, 0.08)
    p.box((-0.03, 0.0, 0), (0.03, 2.4, 0.06), "frame", "zyY")
    p.box((-1.6, 2.7, 0), (1.6, 2.85, 1.1), "trim", "z")
    return p


def shutter():
    """A roller shutter, 3.6 m by 3.6 m, its box above it."""
    p = Piece()
    p.box((-1.8, 0.0, 0), (1.8, 3.6, 0.03), "metal", "zy")
    for k in range(1, 12):
        y = k * 0.3
        p.box((-1.8, y - 0.02, 0.03), (1.8, y + 0.02, 0.05), "metal", "zxX")
    p.box((-1.95, 0.0, 0), (-1.8, 3.6, 0.1), "frame", "zy")
    p.box((1.8, 0.0, 0), (1.95, 3.6, 0.1), "frame", "zy")
    p.box((-1.95, 3.6, 0), (1.95, 3.95, 0.3), "frame", "z")
    return p


def _plank(p, a, b, width, z0, z1, material):
    """A plank from a to b (x, y), across the wall."""
    dx, dy = b[0] - a[0], b[1] - a[1]
    length = math.hypot(dx, dy)
    nx, ny = -dy / length * width / 2, dx / length * width / 2
    corners = [(a[0] + nx, a[1] + ny), (a[0] - nx, a[1] - ny), (b[0] - nx, b[1] - ny), (b[0] + nx, b[1] + ny)]
    p.poly([(x, y, z1) for x, y in corners], material)
    for k in range(4):
        (x0, y0), (x1, y1) = corners[k], corners[(k + 1) % 4]
        p.poly([(x0, y0, z0), (x1, y1, z0), (x1, y1, z1), (x0, y0, z1)], material)


def barn_door():
    """A farm's barn door: two wooden leaves, 3.2 m by 3.2 m, braced with an X."""
    p = Piece()
    p.box((-1.6, 0.0, 0), (1.6, 3.2, 0.04), "wood", "zy")
    for x0, x1 in ((-1.6, 0.0), (0.0, 1.6)):
        _plank(p, (x0 + 0.1, 0.1), (x1 - 0.1, 3.1), 0.16, 0.04, 0.08, "metal")
        _plank(p, (x0 + 0.1, 3.1), (x1 - 0.1, 0.1), 0.16, 0.04, 0.08, "metal")
    p.box((-1.75, 0.0, 0), (-1.6, 3.35, 0.1), "metal", "zy")
    p.box((1.6, 0.0, 0), (1.75, 3.35, 0.1), "metal", "zy")
    p.box((-1.75, 3.2, 0), (1.75, 3.35, 0.1), "metal", "zxX")
    p.box((-0.02, 0.0, 0.04), (0.02, 3.2, 0.06), "frame", "zy")
    return p


def hangar_panel():
    """A 2 m wide, 1 m tall length of a hangar's sliding door: stretched up to
    the door's height, set side by side across it."""
    p = Piece()
    p.box((-1.0, 0.0, 0), (1.0, 1.0, 0.05), "metal", "zyY")
    for x0, x1 in ((-1.0, -0.96), (0.96, 1.0), (-0.05, 0.05)):
        p.box((x0, 0.0, 0.05), (x1, 1.0, 0.09), "frame", "zyY")
    return p


def awning():
    """A 1 m length of an awning in the town's colour, 1.1 m out and dropping
    0.37 m, with a skirt: stretched along the front it shades."""
    p = Piece()
    t = 0.05
    a, b = (0.0, 0.0), (1.1, -0.37)  # (z, y), at the wall and at its edge
    for x0, x1 in ((-0.5, 0.5),):
        p.poly([(x0, a[1] + t, a[0]), (x0, b[1] + t, b[0]), (x1, b[1] + t, b[0]), (x1, a[1] + t, a[0])], "trim")
        p.poly([(x0, a[1], a[0]), (x1, a[1], a[0]), (x1, b[1], b[0]), (x0, b[1], b[0])], "trim")
    p.box((-0.5, b[1] - 0.25, b[0] - 0.03), (0.5, b[1] + t, b[0]), "trim", "xX")
    return p


def seam():
    """A joint between a prefab building's wall panels: a line 4 cm wide,
    1.5 cm out, 1 m tall, stretched up the wall."""
    p = Piece()
    p.box((-0.02, 0.0, 0), (0.02, 1.0, 0.015), "metal", "zyY")
    return p


def foot():
    """A 1 m length of a darker foot along the bottom of a wall, 0.4 m tall and
    2 cm out: stretched along the wall, its ends under the corner posts."""
    p = Piece()
    p.box((-0.5, 0.0, 0), (0.5, 0.4, 0.02), "foot", "zyxX")
    return p


def band():
    """A 1 m length of a band between storeys, 0.2 m tall and 0.08 m out."""
    p = Piece()
    p.box((-0.5, 0.0, 0), (0.5, 0.2, 0.08), "metal", "zxX")
    return p


def parapet():
    """A 1 m length of a flat roof's low wall, on top of the wall it carries
    on: 0.7 m up and 0.3 m thick inside the wall's face, under a metal coping."""
    p = Piece()
    p.box((-0.5, 0.0, -0.3), (0.5, 0.7, 0.0), "wall", "y")
    p.box((-0.5, 0.7, -0.3), (0.5, 0.78, 0.05), "metal", "")
    return p


def corner():
    """A building's corner post, 1 m tall, on the corner itself: 0.08 m out of
    either face, its top closed. Stretched to the walls' height, or under a
    one-way roof to its underside."""
    p = Piece()
    p.box((-0.08, 0.0, -0.08), (0.08, 1.0, 0.08), "metal", "y")
    return p


def sign():
    """A place to visit's sign over its door: a board in the town's colour on
    two arms, 2.4 m by 0.7 m, its middle 0.35 m out."""
    p = Piece()
    p.box((-1.2, 0.0, 0.2), (1.2, 0.7, 0.32), "trim", "")
    p.box((-1.0, 0.25, 0), (-0.9, 0.45, 0.2), "frame", "zZ")
    p.box((0.9, 0.25, 0), (1.0, 0.45, 0.2), "frame", "zZ")
    p.box((-1.15, 0.05, 0.325), (1.15, 0.12, 0.335), "glow", "z")
    return p


# --- the pieces on buildings

def roof_gable():
    """A pitched roof for walls 1 m wide and 1 m deep, its ridge along Z: the
    game scales it by the width up and across, and by the depth along, so its
    slopes stay as made. Eaves and ends overhang, with a light edge."""
    p = Piece()
    t = 0.015    # thickness, upright
    over = 0.04  # past the walls, across: as far as the solid roof (town_looks.gd's OVER)
    ends = 0.54  # half its length: the ends overhang by 4% of the depth, as the solid roof
    # Its top on the solid roof's slopes, its underside below them.
    ridge = (0.0, GABLE_RISE - t)
    for side in (-1, 1):
        eave = (side * (0.5 + over), -over * GABLE_RISE / 0.5 - t)
        top = [(eave[0], eave[1] + t), (0.0, ridge[1] + t)]
        p.poly([(top[0][0], top[0][1], -ends), (top[1][0], top[1][1], -ends),
                (top[1][0], top[1][1], ends), (top[0][0], top[0][1], ends)], "roof", (0.0, -5.0, 0.0))
        p.poly([(eave[0], eave[1], -ends), (eave[0], eave[1], ends),
                (ridge[0], ridge[1], ends), (ridge[0], ridge[1], -ends)], "metal", (0.0, 5.0, 0.0))
        p.poly([(eave[0], eave[1], -ends), (top[0][0], top[0][1], -ends),
                (top[0][0], top[0][1], ends), (eave[0], eave[1], ends)], "metal", (0.0, 0.0, 0.0))
        for z in (-ends, ends):
            p.poly([(eave[0], eave[1], z), (ridge[0], ridge[1], z), (0.0, ridge[1] + t, z),
                    (top[0][0], top[0][1], z)], "metal", (0.0, 0.1, 0.0))
        # Standing seams down the slope, 16 along it.
        for k in range(1, 16):
            z = -ends + 2 * ends * k / 16
            _seam(p, (top[0][0], top[0][1], z), (0.0, ridge[1] + t, z), (0.0, 0.0, 1.0), 0.002, 0.0015)
    # A cap along the ridge, its sides down to the slopes, its ends closed.
    w, high = 0.012, ridge[1] + t + 0.002
    low = ridge[1] + t - 2 * GABLE_RISE * w
    for z in (-ends, ends):
        p.poly([(-w, low, z), (w, low, z), (w, high, z), (-w, high, z)], "frame", (0.0, high, 0.0))
    p.poly([(-w, high, -ends), (-w, high, ends), (w, high, ends), (w, high, -ends)], "frame", (0.0, 0.0, 0.0))
    for x in (-w, w):
        p.poly([(x, low, -ends), (x, low, ends), (x, high, ends), (x, high, -ends)], "frame", (0.0, high, 0.0))
    return p


def gable():
    """The walls' triangles under a pitched roof, at both ends: in the walls'
    colour, as wide and deep as the walls (scaled as roof_gable)."""
    p = Piece()
    for z in (-0.5, 0.5):
        p.poly([(-0.5, 0.0, z), (0.5, 0.0, z), (0.0, GABLE_RISE, z)], "wall", (0.0, 0.01, 0.0))
    return p


def _seam(p, a, b, across, half, up, material="frame"):
    """A seam standing up from a roof, from a to b on its top: half as wide
    either side, across it, and up out of it."""
    lift = lambda q, s: (q[0] + across[0] * s, q[1] + up, q[2] + across[2] * s)
    side = lambda q, s: (q[0] + across[0] * s, q[1], q[2] + across[2] * s)
    middle = [(a[i] + b[i]) / 2 for i in range(3)]
    below = (middle[0], middle[1] - 1.0, middle[2])
    p.poly([lift(a, -half), lift(b, -half), lift(b, half), lift(a, half)], material, below)
    for s in (-half, half):
        p.poly([side(a, s), side(b, s), lift(b, s), lift(a, s)], material, middle)


def _shed_top(z):
    """A one-way roof's top at z, for walls 1 m deep."""
    return SHED_LIFT + SHED_RISE * (z + 0.5)


def roof_shed():
    """A one-way roof, rising to the front, for walls 1 m wide and 1 m deep:
    the game scales it by the width across, and by the depth up and along, so
    its slope stays as made. It overhangs by 4% of the width at the sides and
    5% of the depth at the front and back, as the solid roof; standing seams
    run down it."""
    p = Piece()
    ends, over = 0.54, 0.55
    top = [(-ends, _shed_top(-over), -over), (ends, _shed_top(-over), -over), (ends, _shed_top(over), over),
           (-ends, _shed_top(over), over)]
    under = [(x, y - SHED_T, z) for x, y, z in top]
    middle = (0.0, _shed_top(0.0) - SHED_T / 2, 0.0)
    p.poly(top, "roof", (0.0, -5.0, 0.0))
    p.poly(under, "metal", (0.0, 5.0, 0.0))
    for k in range(4):
        p.poly([under[k], under[(k + 1) % 4], top[(k + 1) % 4], top[k]], "metal", middle)
    for k in range(1, 14):
        x = -ends + 2 * ends * k / 14
        _seam(p, (x, _shed_top(-over), -over), (x, _shed_top(over), over), (1.0, 0.0, 0.0), 0.002, 0.0025)
    return p


def gable_shed():
    """The walls under a one-way roof, up to its underside: in the walls'
    colour, as wide and deep as the walls (scaled as roof_shed)."""
    p = Piece()
    inside = (0.0, 0.01, 0.0)
    under = lambda z: _shed_top(z) - SHED_T
    for x in (-0.5, 0.5):
        p.poly([(x, 0.0, -0.5), (x, 0.0, 0.5), (x, under(0.5), 0.5), (x, under(-0.5), -0.5)], "wall", inside)
    for z in (-0.5, 0.5):
        p.poly([(-0.5, 0.0, z), (0.5, 0.0, z), (0.5, under(z), z), (-0.5, under(z), z)], "wall", inside)
    return p


def _slab(p, top, thick, material, edges="frame"):
    """A thin slab under a flat four-sided top, as thick upright."""
    under = [(x, y - thick, z) for x, y, z in top]
    middle = tuple(sum(q[i] for q in top) / 4 for i in range(3))
    middle = (middle[0], middle[1] - thick / 2, middle[2])
    p.poly(top, material, (middle[0], middle[1] - 5.0, middle[2]))
    p.poly(under, edges, (middle[0], middle[1] + 5.0, middle[2]))
    for k in range(4):
        p.poly([under[k], under[(k + 1) % 4], top[(k + 1) % 4], top[k]], edges, middle)


def solar():
    """A solar panel, 1 m by 1.6 m (along Z) and 5 cm thick, lying flat, its
    origin at the middle of its underside: the game lays it on its roof."""
    p = Piece()
    _slab(p, [(-0.5, 0.05, -0.8), (0.5, 0.05, -0.8), (0.5, 0.05, 0.8), (-0.5, 0.05, 0.8)], 0.05, "solar")
    for z in (-0.27, 0.27):
        p.poly([(-0.48, 0.055, z - 0.008), (-0.48, 0.055, z + 0.008), (0.48, 0.055, z + 0.008),
                (0.48, 0.055, z - 0.008)], "metal", (0.0, 0.0, z))
    return p


SOLAR_TILT = math.radians(15)


def solar_row():
    """A row of four panels on a flat roof, 4.2 m long, tilted 15° to face the
    front (+Z) on a frame: their low edge 0.3 m up, their high one 0.71 m.
    Its origin on the roof under its middle; 1.55 m deep."""
    p = Piece()
    dz, dy = 0.8 * math.cos(SOLAR_TILT), 0.8 * math.sin(SOLAR_TILT)
    y = 0.3 + dy + 0.04
    for k in range(4):
        x0 = -2.1 + k * 1.05 + 0.025
        x1 = x0 + 1.0
        _slab(p, [(x0, y + dy, -dz), (x1, y + dy, -dz), (x1, y - dy, dz), (x0, y - dy, dz)], 0.04, "solar")
    for x in (-2.07, 0.0, 2.07):
        p.box((x - 0.03, 0.0, dz - 0.12), (x + 0.03, y - dy - 0.04 + 0.03, dz - 0.06), "frame", "y")
        p.box((x - 0.03, 0.0, -dz + 0.06), (x + 0.03, y + dy - 0.04, -dz + 0.12), "frame", "y")
    return p


def plant():
    """What cools a building, on its flat roof: a unit 1.8 m by 1.2 m and 1 m
    high, its two fans on top, and a vent pipe beside it, 1.6 m high. Its
    origin on the roof under the unit's middle; 2.3 m long in all."""
    p = Piece()
    p.box((-0.9, 0.0, -0.6), (0.9, 1.0, 0.6), "metal", "y")
    for x in (-0.45, 0.45):
        p.box((x - 0.38, 1.0, -0.38), (x + 0.38, 1.05, 0.38), "frame", "y")
    p.box((-0.92, 0.0, -0.62), (0.92, 0.12, 0.62), "frame", "y")
    p.box((1.1, 0.0, -0.1), (1.3, 1.5, 0.1), "metal", "y")
    p.box((1.05, 1.5, -0.15), (1.35, 1.6, 0.15), "frame", "")
    return p


def _arch_points(steps, grow=0.0):
    """A circular arc from (-0.5, 0) through (0, ARCH_RISE) to (0.5, 0),
    pushed out from its middle by grow."""
    r = (0.25 + ARCH_RISE ** 2) / (2 * ARCH_RISE)
    cy = ARCH_RISE - r
    half = math.asin(0.5 / r)
    return [((r + grow) * math.sin(-half + 2 * half * k / steps), cy + (r + grow) * math.cos(-half + 2 * half * k / steps))
            for k in range(steps + 1)], (0.0, cy)


def roof_arch():
    """A hangar's barrel roof, scaled as roof_gable: as wide as the walls, 6%
    longer, its top 35% of its width up, with ribs across it."""
    p = Piece()
    steps = 14
    # Its top on the arc as high as the solid roof, its underside below it.
    outer, centre = _arch_points(steps)
    inner, _ = _arch_points(steps, -0.022)
    ribs, _ = _arch_points(steps, 0.004)
    middle = (centre[0], centre[1], 0.0)
    ends = 0.53
    for k in range(steps):
        (a, b), (c, d) = outer[k], outer[k + 1]
        p.poly([(a, b, -ends), (c, d, -ends), (c, d, ends), (a, b, ends)], "roof", middle)
        (a2, b2), (c2, d2) = inner[k], inner[k + 1]
        # The underside, seen from below where it overhangs: towards the middle.
        far = (2 * (a2 + c2) - centre[0] * 3, 2 * (b2 + d2) - centre[1] * 3, 0.0)
        p.poly([(a2, b2, -ends), (c2, d2, -ends), (c2, d2, ends), (a2, b2, ends)], "metal", far)
        for z in (-ends, ends):
            p.poly([(a2, b2, z), (c2, d2, z), (c, d, z), (a, b, z)], "metal", (0.0, 0.0, 0.0))
        # Ribs across the roof, a little proud of it.
        (a, b), (c, d) = ribs[k], ribs[k + 1]
        for z0 in (-0.35, -0.12, 0.12, 0.35):
            p.poly([(a, b, z0 + 0.003), (c, d, z0 + 0.003), (c, d, z0 - 0.003), (a, b, z0 - 0.003)], "metal", middle)
    for k in (0, steps):
        (a, b), (a2, b2) = outer[k], inner[k]
        p.poly([(a2, b2, -ends), (a, b, -ends), (a, b, ends), (a2, b2, ends)], "metal", (0.0, ARCH_RISE, 0.0))
    return p


def gable_arch():
    """The walls under a barrel roof, at both ends."""
    p = Piece()
    inner, _ = _arch_points(14, -0.022)
    for z in (-0.5, 0.5):
        p.poly([(x, y, z) for x, y in inner], "wall", (0.0, 0.1, 0.0))
    return p


def plinth():
    """A building's base, or one of the steps up to its door: a 1 m box of
    concrete standing on the origin, scaled to it."""
    p = Piece()
    p.box((-0.5, 0.0, -0.5), (0.5, 1.0, 0.5), "concrete", "y")
    return p


# --- the pieces of the streets and the pad

def lamp():
    """A street lamp, 6 m tall, on a base, its arm reaching 1.35 m out over
    the street (+Z), its head lit underneath. The origin at its foot."""
    p = Piece()
    p.box((-0.15, 0.0, -0.15), (0.15, 0.4, 0.15), "metal", "y")
    p.box((-0.07, 0.4, -0.07), (0.07, 6.0, 0.07), "frame", "y")
    p.box((-0.05, 5.86, 0.07), (0.05, 5.96, 0.8), "frame", "z")
    p.box((-0.14, 5.82, 0.8), (0.14, 6.0, 1.35), "metal", "y")
    p.poly([(-0.12, 5.81, 0.82), (0.12, 5.81, 0.82), (0.12, 5.81, 1.33), (-0.12, 5.81, 1.33)], "light", (0.0, 6.0, 1.0))
    return p


PAD_TOP = 0.04  # m: the pad's top above the ground


def _ring(p, r0, r1, material, steps=64):
    """A flat ring at the pad's top, from radius r0 (0 for a disc) to r1."""
    for k in range(steps):
        a0, a1 = 2 * math.pi * k / steps, 2 * math.pi * (k + 1) / steps
        outer = [(r1 * math.cos(a0), PAD_TOP, r1 * math.sin(a0)), (r1 * math.cos(a1), PAD_TOP, r1 * math.sin(a1))]
        if r0 <= 0.0:
            p.poly([(0.0, PAD_TOP, 0.0), outer[1], outer[0]], material, (0.0, -1.0, 0.0))
        else:
            inner = [(r0 * math.cos(a0), PAD_TOP, r0 * math.sin(a0)), (r0 * math.cos(a1), PAD_TOP, r0 * math.sin(a1))]
            p.poly([inner[0], inner[1], outer[1], outer[0]], material, (0.0, -1.0, 0.0))


def pad():
    """The landing pad, 1 m in radius, scaled across to its radius by the game
    but not up: a slab 4 cm high, a ring in the town's colour, a light edge and
    a cross where ships set down, 1 cm proud."""
    p = Piece()
    _ring(p, 0.0, 0.8, "pad")
    _ring(p, 0.8, 0.86, "trim")
    _ring(p, 0.86, 0.95, "pad")
    _ring(p, 0.95, 1.0, "marking")
    steps = 64
    for k in range(steps):
        a0, a1 = 2 * math.pi * k / steps, 2 * math.pi * (k + 1) / steps
        p.poly([(math.cos(a0), 0.0, math.sin(a0)), (math.cos(a1), 0.0, math.sin(a1)),
                (math.cos(a1), PAD_TOP, math.sin(a1)), (math.cos(a0), PAD_TOP, math.sin(a0))], "pad", (0.0, PAD_TOP / 2, 0.0))
    for x, z in ((0.3, 0.025), (0.025, 0.3)):
        p.box((-x, PAD_TOP, -z), (x, PAD_TOP + 0.01, z), "marking", "y")
    return p


def pad_light():
    """A light set in the pad's edge: a low metal housing, 0.4 m across, its
    top lit; 2 cm above the pad."""
    p = Piece()
    p.box((-0.2, 0.0, -0.2), (0.2, PAD_TOP + 0.015, 0.2), "frame", "yY")
    p.box((-0.14, 0.0, -0.14), (0.14, PAD_TOP + 0.02, 0.14), "glow", "y")
    p.poly([(-0.2, PAD_TOP + 0.015, -0.2), (-0.2, PAD_TOP + 0.015, 0.2), (0.2, PAD_TOP + 0.015, 0.2),
            (0.2, PAD_TOP + 0.015, -0.2)], "frame", (0.0, 0.0, 0.0))
    return p


def block():
    """A building's walls: a 1 m box standing on the origin, scaled to them."""
    p = Piece()
    p.box((-0.5, 0.0, -0.5), (0.5, 1.0, 0.5), "wall", "y")
    return p


def slab():
    """A flat roof: a 1 m box, its top at the origin, scaled to the walls."""
    p = Piece()
    p.box((-0.5, -1.0, -0.5), (0.5, 0.0, 0.5), "roof", "y")
    return p


def rooftop():
    """What stands on a flat roof: the stairs' little house and a cooling unit.
    4.6 m by 2.6 m, 2.8 m high, its middle on the roof."""
    p = Piece()
    p.box((-2.3, 0.0, -1.3), (0.4, 2.6, 1.3), "wall", "y")
    p.box((-2.4, 2.6, -1.4), (0.5, 2.8, 1.4), "metal", "")
    p.box((-1.4, 0.0, 1.3), (-0.5, 2.1, 1.34), "frame", "yz")
    p.box((0.9, 0.0, -0.7), (2.3, 1.0, 0.7), "metal", "y")
    p.poly([(1.15, 1.01, -0.45), (1.15, 1.01, 0.45), (2.05, 1.01, 0.45), (2.05, 1.01, -0.45)], "frame")
    return p


def tower_cab():
    """The control tower's glass cab, for a tower 8.5 m wide, scaled with its
    width: a floor band, glass leaning out all round, a roof, a mast and a
    beacon. From 0 to 4.2 m above its origin, the mast to 8.2 m."""
    p = Piece()
    h = 4.25
    p.box((-h, 0.0, -h), (h, 0.5, h), "metal", "y")
    top = 3.3
    low, high = h - 0.25, h - 0.05  # the glass leans out as it goes up
    for k in range(4):
        def turn(x, y, z, k=k):
            for _ in range(k):
                x, z = z, -x
            return (x, y, z)
        p.poly([turn(-low, 0.5, low), turn(low, 0.5, low), turn(high, top, high), turn(-high, top, high)],
               "glass", (0.0, 1.9, 0.0))
        _post(p, turn(low, 0.5, low), turn(high, top, high), 0.14)
        _post(p, turn(0.0, 0.5, low), turn(0.0, top, high), 0.07)
    p.box((-h - 0.12, top, -h - 0.12), (h + 0.12, top + 0.45, h + 0.12), "metal", "")
    p.box((-0.6, top + 0.45, -0.6), (0.6, top + 0.9, 0.6), "frame", "y")
    p.box((1.6, top + 0.45, -1.7), (1.7, top + 4.6, -1.6), "frame", "y")
    p.box((1.5, top + 4.6, -1.8), (1.8, top + 4.9, -1.5), "glow", "")
    return p


def _post(p, a, b, w):
    """A square post from a to b, its sides facing away from its line."""
    h = w / 2
    middle = [(a[i] + b[i]) / 2 for i in range(3)]
    for (x0, z0), (x1, z1) in (((-h, -h), (h, -h)), ((h, -h), (h, h)), ((h, h), (-h, h)), ((-h, h), (-h, -h))):
        p.poly([(a[0] + x0, a[1], a[2] + z0), (a[0] + x1, a[1], a[2] + z1),
                (b[0] + x1, b[1], b[2] + z1), (b[0] + x0, b[1], b[2] + z0)], "frame", middle)


def _normal(points):
    """A flat polygon's normal by its winding (Newell's method)."""
    n = [0.0, 0.0, 0.0]
    for k in range(len(points)):
        p, q = points[k], points[(k + 1) % len(points)]
        n[0] += (p[1] - q[1]) * (p[2] + q[2])
        n[1] += (p[2] - q[2]) * (p[0] + q[0])
        n[2] += (p[0] - q[0]) * (p[1] + q[1])
    return n


PIECES = {
    "window": window, "window_tall": window_tall, "strip": strip, "shopfront": shopfront,
    "balcony": balcony, "door": door, "door_glass": door_glass, "shutter": shutter,
    "barn_door": barn_door, "hangar_panel": hangar_panel, "awning": awning, "band": band,
    "parapet": parapet, "corner": corner, "sign": sign, "roof_gable": roof_gable, "gable": gable,
    "block": block, "roof_arch": roof_arch, "gable_arch": gable_arch, "slab": slab, "rooftop": rooftop,
    "tower_cab": tower_cab, "plinth": plinth, "lamp": lamp, "pad": pad, "pad_light": pad_light,
    "roof_shed": roof_shed, "gable_shed": gable_shed, "solar": solar, "solar_row": solar_row,
    "plant": plant, "seam": seam, "foot": foot,
}


# --- Blender

def material(name):
    """A one-sided material of a flat colour, made or found."""
    found = bpy.data.materials.get(name)
    if found:
        return found
    colour, roughness, metallic = COLOURS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = True
    shader = m.node_tree.nodes.get("Principled BSDF")
    linear = (*[(c / 255) ** 2.2 for c in colour], 1.0)
    shader.inputs["Base Color"].default_value = linear
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    if name in ("glass", "glow", "light"):
        light = (1.0, 0.7, 0.36, 1.0) if name == "glass" else linear
        shader.inputs["Emission Color"].default_value = light
        shader.inputs["Emission Strength"].default_value = 0.12 if name == "glass" else 4.0
    return m


def make(name, piece, scene):
    """A mesh object from a piece, flat shaded, one material slot per name."""
    vertices, faces, slots, indices = [], [], [], []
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


def export(out=OUT):
    """Makes and exports every piece, in a background Blender only."""
    if not bpy.app.background:
        raise RuntimeError("run in the background: blender --background --factory-startup --python kit.py")
    os.makedirs(out, exist_ok=True)
    scene = bpy.context.scene
    for obj in list(scene.objects):
        bpy.data.objects.remove(obj)
    made = {}
    for name, build in PIECES.items():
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


if __name__ == "__main__":
    for name, count in export().items():
        print("%-14s %4d triangles" % (name, count))
