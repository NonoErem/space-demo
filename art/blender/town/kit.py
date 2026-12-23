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
# What stands on the ground (lamps, the services' tanks, masts...) has its
# origin at its foot, in its middle, its front along +Z.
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
    "warning": ((0xff, 0x3b, 0x2a), 0.5, 0.0),  # red lights on what stands high
    "snow": ((0xee, 0xf2, 0xf5), 0.9, 0.0),  # on roofs, sills and beside walls
    "cloth": ((0xef, 0xe3, 0xcb), 0.9, 0.0),  # shade sails, each in its colour
}
# Roofs' shapes, as the game's (godot/town_looks.gd), which makes them solid:
GABLE_RISE = 0.09  # a gable roof's ridge above the walls, per metre of width (about 10°)
ARCH_RISE = 0.35   # a hangar's barrel roof's top, per metre of width
STEEP_RISE = 0.36  # a steep roof's ridge, per metre of width (about 36°), its snow included
STEEP_WALLS = 0.028  # how far under it the walls stop, per metre of width
STEEP_SNOW = 0.022  # how thick the snow on it is, straight up, per metre of width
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

def _surround(p, x0, x1, y0, y1, side, out=0.14, material="metal"):
    """A deep surround round a window, standing out of the wall: its inner
    faces are the window's reveal, so that it sits back in a shadow."""
    p.box((x0 - side, y0 - side, 0), (x1 + side, y0, out), material, "z")
    p.box((x0 - side, y1, 0), (x1 + side, y1 + side, out), material, "z")
    p.box((x0 - side, y0, 0), (x0, y1, out), material, "zyY")
    p.box((x1, y0, 0), (x1 + side, y1, out), material, "zyY")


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


# --- the pieces for hot, dry places (town_looks.gd, CLIMATES)

def window_deep():
    """A small window of a thick-walled house: 0.8 m by 1.1 m, 1 m above its
    floor, deep in a surround of the wall's own colour 1.2 m wide, wooden
    slats over it, 0.45 m out and above head height, to keep the sun off."""
    p = Piece()
    p.frame(-0.36, 0.36, 1.04, 2.06, 0.04, 0.04, inside=True)
    _surround(p, -0.4, 0.4, 1.0, 2.1, 0.2, 0.15, "wall")
    for k in range(4):
        z = 0.15 + k * 0.08
        p.box((-0.6, 2.24, z), (0.6, 2.28, z + 0.05), "wood", "")
    for x in (-0.5, 0.5):
        p.box((x - 0.03, 2.18, 0.0), (x + 0.03, 2.24, 0.45), "wood", "z")
    return p


def window_slit():
    """A hall's tall window in a thick wall: 0.5 m wide, 0.7 to 2.9 m, deep in
    a surround of the wall's own colour 0.9 m wide."""
    p = Piece()
    p.frame(-0.21, 0.21, 0.74, 2.86, 0.04, 0.04, inside=True)
    _surround(p, -0.25, 0.25, 0.7, 2.9, 0.2, 0.15, "wall")
    return p


def screen():
    """A wooden lattice over a flat's tall window, 1.6 m wide, 0.3 to 2.4 m:
    shade, and air through it."""
    p = Piece()
    p.poly([(-0.72, 0.38, 0.02), (0.72, 0.38, 0.02), (0.72, 2.32, 0.02), (-0.72, 2.32, 0.02)], "glass")
    p.box((-0.8, 0.3, 0), (0.8, 0.38, 0.14), "wood", "z")
    p.box((-0.8, 2.32, 0), (0.8, 2.4, 0.14), "wood", "z")
    for x0, x1 in ((-0.8, -0.72), (0.72, 0.8)):
        p.box((x0, 0.38, 0), (x1, 2.32, 0.14), "wood", "zyY")
    for k in range(1, 8):
        x = -0.72 + 1.44 * k / 8
        p.box((x - 0.02, 0.38, 0.07), (x + 0.02, 2.32, 0.1), "wood", "yY")
    for k in range(1, 9):
        y = 0.38 + 1.94 * k / 9
        p.box((-0.72, y - 0.02, 0.1), (0.72, y + 0.02, 0.13), "wood", "xX")
    return p


def portal():
    """The thick wall round a house's door, in the wall's own colour: 0.28 m
    wide and 0.15 m out. Stretched round a public building's glass door."""
    p = Piece()
    for x0, x1 in ((-1.0, -0.72), (0.72, 1.0)):
        p.box((x0, 0.0, 0), (x1, 2.22, 0.15), "wall", "zyY")
    p.box((-1.0, 2.22, 0), (1.0, 2.39, 0.15), "wall", "z")
    return p


def pilaster():
    """A thick-walled building's corner, 1 m tall, stretched to its walls: it
    leans out from 0.04 m past both walls at the top to 0.15 m at the foot,
    0.5 m along each. Made for the front right corner (+X, +Z), turned for
    the others."""
    p = Piece()
    foot, head, back = 0.15, 0.04, -0.5
    low = [(back, 0.0, foot), (foot, 0.0, foot), (foot, 0.0, back)]
    high = [(back, 1.0, head), (head, 1.0, head), (head, 1.0, back)]
    inside = (-0.25, 0.5, -0.25)
    for k in range(2):
        p.poly([low[k], low[k + 1], high[k + 1], high[k]], "wall", inside)
    p.poly([(back, 0.0, 0.0), low[0], high[0], (back, 1.0, 0.0)], "wall", inside)
    p.poly([(0.0, 0.0, back), low[2], high[2], (0.0, 1.0, back)], "wall", inside)
    p.poly([(back, 1.0, back), high[2], high[1], high[0]], "wall", (0.0, 0.0, 0.0))
    return p


def parapet_plain():
    """A 1 m length of a thick-walled building's low wall, as parapet, its top
    worn round and in the wall's own colour."""
    p = Piece()
    section = [(0.0, 0.0), (0.0, 0.66), (-0.05, 0.75), (-0.15, 0.78), (-0.25, 0.75), (-0.3, 0.66), (-0.3, 0.0)]
    middle = (0.0, 0.4, -0.15)
    for (z0, y0), (z1, y1) in zip(section, section[1:]):
        p.poly([(-0.5, y0, z0), (0.5, y0, z0), (0.5, y1, z1), (-0.5, y1, z1)], "wall", middle)
    for x in (-0.5, 0.5):
        p.poly([(x, y, z) for z, y in section], "wall", middle)
    return p


def pergola():
    """Shade on a flat roof, 4.2 m by 3 m: solar panels on four posts, their
    front edge 2.3 m up and their back one 2.6 m. Its origin on the roof."""
    p = Piece()
    lift = lambda z: 2.45 - 0.1 * z
    for k in range(4):
        x0 = -2.1 + k * 1.05 + 0.02
        x1 = x0 + 1.01
        _slab(p, [(x0, lift(-1.5), -1.5), (x1, lift(-1.5), -1.5), (x1, lift(1.5), 1.5), (x0, lift(1.5), 1.5)], 0.05, "solar")
    for x in (-1.95, 1.95):
        _bar(p, (x, lift(-1.45) - 0.1, -1.45), (x, lift(1.45) - 0.1, 1.45), 0.1, "frame")
        for z in (-1.35, 1.35):
            p.box((x - 0.05, 0.0, z - 0.05), (x + 0.05, lift(z) - 0.1, z + 0.05), "frame", "yY")
    return p


def roof_tank():
    """A building's own water, on its roof: a pale tank 1.4 m across and
    1.4 m high on a low stand, a ring in the town's colour."""
    p = Piece()
    p.box((-0.6, 0.0, -0.6), (0.6, 0.25, 0.6), "frame", "y")
    steps = 14
    ring = [2 * math.pi * k / steps for k in range(steps)]
    at = lambda r, y, a: (r * math.cos(a), y, r * math.sin(a))
    levels = [(0.7, 0.25, "marking"), (0.7, 1.15, "trim"), (0.7, 1.3, "marking"), (0.62, 1.5, "marking"), (0.2, 1.65, None)]
    for (r0, y0, mat), (r1, y1, _) in zip(levels, levels[1:]):
        for k in range(steps):
            a, b = ring[k], ring[(k + 1) % steps]
            p.poly([at(r0, y0, a), at(r0, y0, b), at(r1, y1, b), at(r1, y1, a)], mat, (0.0, 0.8, 0.0))
    p.poly([at(0.2, 1.65, a) for a in ring], "marking", (0.0, 0.0, 0.0))
    p.poly([at(0.7, 0.25, a) for a in ring], "marking", (0.0, 5.0, 0.0))
    return p


SAIL_LOW, SAIL_HIGH = 4.3, 5.5  # m, a shade sail's corners (service_looks.gd)


def sail():
    """A shade sail over a street, 1 m by 1 m, stretched across and along it
    but not up: two opposite corners high, two low, its edges drawn in.
    One sheet, smooth, that the game shows from both sides; its cloth takes
    each copy's colour."""
    p = Piece()
    n = 8
    half, rise = 0.5, (SAIL_HIGH - SAIL_LOW) / 2
    def at(i, k):
        u, v = 2.0 * i / n - 1.0, 2.0 * k / n - 1.0
        x = u * (1.0 - 0.16 * (1.0 - v * v) * abs(u))  # edges drawn in between corners
        z = v * (1.0 - 0.16 * (1.0 - u * u) * abs(v))
        sag = 0.15 * (1.0 - u * u) * (1.0 - v * v)
        return (x * half, SAIL_LOW + rise + rise * u * v - sag, z * half)
    for i in range(n):
        for k in range(n):
            quad = [at(i, k), at(i + 1, k), at(i + 1, k + 1), at(i, k + 1)]
            for three in (quad[:3], [quad[0], quad[2], quad[3]]):
                p.poly(three, "cloth", (0.0, -50.0, 0.0))
    return p


def sail_post():
    """A shade sail's post, 0.14 m across and 1 m tall, stretched up."""
    p = Piece()
    p.box((-0.07, 0.0, -0.07), (0.07, 1.0, 0.07), "frame", "y")
    return p


# --- the pieces for cold, snowy places (town_looks.gd, CLIMATES)

def window_cold():
    """A small window that keeps the heat in: 0.9 m by 0.95 m, 1.05 m above
    its floor, in a wide pale surround, snow on its sill."""
    p = Piece()
    p.frame(-0.4, 0.4, 1.1, 1.95, 0.05, 0.05, inside=True)
    _surround(p, -0.45, 0.45, 1.05, 2.0, 0.12, 0.12, "marking")
    p.box((-0.42, 1.05, 0.05), (0.42, 1.13, 0.14), "snow", "")
    return p


def porch():
    """A little pitched roof over a door, 2.5 m wide and 1.05 m out, its eaves
    2.6 m up, on two brackets, with snow on it. For a house's door: a glass
    door has a canopy of its own."""
    p = Piece()
    half, low, high, out = 1.25, 2.6, 3.1, 1.05
    for s in (-1, 1):
        top = [(s * half, low, 0.0), (s * half, low, out), (0.0, high, out), (0.0, high, 0.0)]
        _slab(p, top, 0.08, "wood", "wood")
        edge = s * half * 0.88
        rise = low + (high - low) * 0.12
        _slab(p, [(edge, rise + 0.12, 0.0), (edge, rise + 0.12, out - 0.03), (0.0, high + 0.12, out - 0.03),
                  (0.0, high + 0.12, 0.0)], 0.12, "snow", "snow")
        x = s * 1.05
        p.box((x - 0.05, low - 0.1, 0.0), (x + 0.05, low, 0.95), "wood", "")
        _bar(p, (x, 1.85, 0.03), (x, low - 0.06, 0.85), 0.09, "wood")
    return p


def heater():
    """What takes heat from the air for a building, hung on its back wall above
    the snow and people's heads: a unit 1.2 m wide and 0.9 m high on two
    brackets, two fans in its front, snow on top; 0.55 m out. Its origin at
    its foot, on the wall."""
    p = Piece()
    for x in (-0.45, 0.45):
        p.box((x - 0.03, -0.08, 0.0), (x + 0.03, 0.0, 0.5), "frame", "")
    p.box((-0.6, 0.0, 0.04), (0.6, 0.9, 0.54), "marking", "")
    p.box((-0.58, 0.9, 0.06), (0.58, 0.98, 0.52), "snow", "y")
    for x in (-0.29, 0.29):
        ring = [(x + 0.24 * math.cos(math.pi * k / 6), 0.46 + 0.24 * math.sin(math.pi * k / 6), 0.55) for k in range(12)]
        p.poly(ring, "frame", (x, 0.46, 0.0))
    return p


def flue():
    """A building's metal flue, 0.3 m across, through a steep roof: 1.5 m of it
    above the origin, on the snow, and 0.6 m below; a cap over it."""
    p = Piece()
    p.box((-0.15, -0.6, -0.15), (0.15, 1.3, 0.15), "metal", "y")
    p.box((-0.09, 1.3, -0.09), (0.09, 1.4, 0.09), "frame", "yY")
    p.box((-0.22, 1.4, -0.22), (0.22, 1.5, 0.22), "metal", "")
    return p


def drift():
    """Snow that slid from a steep roof, along the foot of the wall below it:
    1 m long, stretched along it, 0.7 m high and 0.8 m out, thin at its ends."""
    p = Piece()
    section = [(0.0, 0.7), (0.22, 0.64), (0.48, 0.4), (0.8, 0.0)]  # (z, y)
    n = 12
    def ring(k):
        x = k / n - 0.5
        s = max(0.02, (1.0 - abs(2.0 * x) ** 5) * (0.88 + 0.12 * math.cos(9.0 * x)))
        return [(x, y * s, z * (0.4 + 0.6 * s)) for z, y in section]
    for k in range(n):
        a, b = ring(k), ring(k + 1)
        for j in range(len(section) - 1):
            p.poly([a[j], b[j], b[j + 1]], "snow", (0.0, -5.0, -5.0))
            p.poly([a[j], b[j + 1], a[j + 1]], "snow", (0.0, -5.0, -5.0))
    return p


def _steep(x):
    """A steep roof's top at x, for walls 1 m wide."""
    return STEEP_RISE * (1.0 - 2.0 * abs(x))


def roof_steep():
    """A steep gable roof with its snow, for walls 1 m wide and 1 m deep,
    scaled as roof_gable: metal, showing along the eaves where the snow has
    slid off. It overhangs by 4% all round; its top, snow included, as high as
    the solid roof."""
    p = Piece()
    ends = 0.54
    metal = lambda x: _steep(x) - STEEP_SNOW
    under = lambda x: metal(x) - 0.012
    # The snow's lower edge, wavy, at 12 places along the roof.
    edge = [0.445, 0.43, 0.45, 0.47, 0.44, 0.42, 0.435, 0.465, 0.45, 0.425, 0.44, 0.46, 0.45]
    for s in (-1, 1):
        inside = (0.0, 0.0, 0.0)
        p.poly([(s * 0.54, metal(0.54), -ends), (s * 0.54, metal(0.54), ends), (0.0, metal(0.0), ends),
                (0.0, metal(0.0), -ends)], "roof", inside)
        p.poly([(s * 0.54, under(0.54), -ends), (s * 0.54, under(0.54), ends), (0.0, under(0.0), ends),
                (0.0, under(0.0), -ends)], "metal", (s * 2.0, 5.0, 0.0))
        p.poly([(s * 0.54, under(0.54), -ends), (s * 0.54, under(0.54), ends), (s * 0.54, metal(0.54), ends),
                (s * 0.54, metal(0.54), -ends)], "metal", inside)
        for z in (-ends, ends):
            p.poly([(s * 0.54, under(0.54), z), (s * 0.54, metal(0.54), z), (0.0, metal(0.0), z), (0.0, under(0.0), z)],
                   "metal", inside)
        for k in range(len(edge) - 1):
            z0, z1 = (-ends + 2 * ends * j / (len(edge) - 1) for j in (k, k + 1))
            z0, z1 = max(z0, -ends + 0.008), min(z1, ends - 0.008)
            x0, x1 = (edge[k], edge[k + 1]) if s > 0 else (edge[-1 - k], edge[-2 - k])
            p.poly([(s * x0, _steep(x0), z0), (s * x1, _steep(x1), z1), (0.0, _steep(0.0), z1), (0.0, _steep(0.0), z0)],
                   "snow", inside)
            p.poly([(s * x0, _steep(x0), z0), (s * x1, _steep(x1), z1), (s * (x1 + 0.012), metal(x1 + 0.012), z1),
                    (s * (x0 + 0.012), metal(x0 + 0.012), z0)], "snow", inside)
            for z, x, last in ((z0, x0, k == 0), (z1, x1, k == len(edge) - 2)):
                if last:
                    p.poly([(s * x, _steep(x), z), (0.0, _steep(0.0), z), (0.0, metal(0.0), z), (s * x, metal(x), z)],
                           "snow", inside)
    return p


def gable_steep():
    """The walls' triangles under a steep roof, at both ends. The walls stop
    STEEP_WALLS short of their full height, inside the metal of the roof, which
    is lower there than the snow would be; these start from there."""
    p = Piece()
    down = STEEP_WALLS
    for z in (-0.5, 0.5):
        p.poly([(-0.5, -down, z), (0.5, -down, z), (0.0, STEEP_RISE - down, z)], "wall", (0.0, 0.01, 0.0))
    return p


def roof_arch_snow():
    return roof_arch(True)


def slab_snow():
    """A flat roof under snow, as slab."""
    p = Piece()
    p.box((-0.5, -1.0, -0.5), (0.5, 0.0, 0.5), "snow", "y")
    return p


def parapet_snow():
    """A flat roof's low wall, as parapet, snow lying along its top."""
    p = Piece()
    p.box((-0.5, 0.0, -0.3), (0.5, 0.7, 0.0), "wall", "yY")
    section = [(0.04, 0.7), (0.02, 0.8), (-0.08, 0.86), (-0.22, 0.86), (-0.32, 0.8), (-0.34, 0.7)]
    middle = (0.0, 0.72, -0.15)
    for (z0, y0), (z1, y1) in zip(section, section[1:]):
        p.poly([(-0.5, y0, z0), (0.5, y0, z0), (0.5, y1, z1), (-0.5, y1, z1)], "snow", middle)
    p.poly([(-0.5, 0.7, -0.34), (0.5, 0.7, -0.34), (0.5, 0.7, 0.04), (-0.5, 0.7, 0.04)], "snow", (0.0, 5.0, 0.0))
    for x in (-0.5, 0.5):
        p.poly([(x, y, z) for z, y in section], "snow", middle)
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


def roof_arch(snow=False):
    """A hangar's barrel roof, scaled as roof_gable: as wide as the walls, 6%
    longer, its top 35% of its width up, with ribs across it; or with snow
    over its middle, where it does not slide off."""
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
        p.poly([(a, b, -ends), (c, d, -ends), (c, d, ends), (a, b, ends)],
               "snow" if snow and 3 <= k < steps - 3 else "roof", middle)
        (a2, b2), (c2, d2) = inner[k], inner[k + 1]
        # The underside, seen from below where it overhangs: towards the middle.
        far = (2 * (a2 + c2) - centre[0] * 3, 2 * (b2 + d2) - centre[1] * 3, 0.0)
        p.poly([(a2, b2, -ends), (c2, d2, -ends), (c2, d2, ends), (a2, b2, ends)], "metal", far)
        for z in (-ends, ends):
            p.poly([(a2, b2, z), (c2, d2, z), (c, d, z), (a, b, z)], "metal", (0.0, 0.0, 0.0))
        if snow and 3 <= k < steps - 3:
            continue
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


# --- the services' yards (godot/service_looks.gd puts them together, and says
# which box or cylinder of each is solid)

def _tube(p, foot, r0, r1, height, material, steps=16, top=None, bottom=None):
    """A round piece standing on foot, from radius r0 to r1 over its height;
    top, bottom: the material of a flat end, or None for open."""
    x, y, z = foot
    turn = lambda r, k: (x + r * math.cos(2 * math.pi * (k + 0.5) / steps), z + r * math.sin(2 * math.pi * (k + 0.5) / steps))
    low = [turn(r0, k) for k in range(steps)]
    high = [turn(r1, k) for k in range(steps)]
    middle = (x, y + height / 2, z)
    for k in range(steps):
        a, b, c, d = low[k], low[(k + 1) % steps], high[(k + 1) % steps], high[k]
        if r1 <= 0.0:
            p.poly([(a[0], y, a[1]), (b[0], y, b[1]), (x, y + height, z)], material, (x, y, z))
        else:
            # A cone's inside is on its axis, at the height its sides point from.
            p.poly([(a[0], y, a[1]), (b[0], y, b[1]), (c[0], y + height, c[1]), (d[0], y + height, d[1])],
                   material, middle)
    if top is not None:
        p.poly([(q[0], y + height, q[1]) for q in high], top, (x, y, z))
    if bottom is not None:
        p.poly([(q[0], y, q[1]) for q in low], bottom, (x, y + height, z))


def _bar(p, a, b, w, material):
    """A square bar from a to b, any way it goes, its ends open."""
    way = [b[i] - a[i] for i in range(3)]
    length = math.sqrt(sum(c * c for c in way))
    way = [c / length for c in way]
    up = (0.0, 1.0, 0.0) if abs(way[1]) < 0.9 else (1.0, 0.0, 0.0)
    cross = lambda u, v: [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]]
    side = cross(way, up)
    size = math.sqrt(sum(c * c for c in side))
    side = [c / size * w / 2 for c in side]
    other = [c * w / 2 for c in cross(way, [c / (w / 2) for c in side])]
    middle = [(a[i] + b[i]) / 2 for i in range(3)]
    ring = lambda q: [tuple(q[i] + side[i] * s + other[i] * t for i in range(3)) for s, t in ((1, 1), (1, -1), (-1, -1), (-1, 1))]
    low, high = ring(a), ring(b)
    for k in range(4):
        p.poly([low[k], low[(k + 1) % 4], high[(k + 1) % 4], high[k]], material, middle)


FENCE_HEIGHT = 2.2


def fence():
    """A 2.5 m length of a yard's fence, 2.2 m high: upright bars between two
    rails, a post at its left end only (the next length's, or a gate's, ends
    it). Stretched a little along its length to fit."""
    p = Piece()
    p.box((-1.29, 0.0, -0.04), (-1.21, FENCE_HEIGHT + 0.05, 0.04), "frame", "y")
    for y in (0.18, FENCE_HEIGHT - 0.2):
        p.box((-1.21, y, -0.02), (1.21, y + 0.05, 0.02), "frame", "xX")
    for k in range(1, 12):
        x = -1.25 + 2.5 * k / 12
        p.box((x - 0.014, 0.08, -0.012), (x + 0.014, FENCE_HEIGHT, 0.012), "metal", "yY")
    return p


GATE = 5.0  # m, as town_plan.gd's


def gate():
    """A yard's gate, standing open: two posts 5 m apart and two leaves turned
    into the yard (-Z). The origin on the ground in its middle."""
    p = Piece()
    for side in (-1, 1):
        x = side * GATE / 2
        p.box((x - 0.09, 0.0, -0.09), (x + 0.09, 2.6, 0.09), "frame", "y")
        p.box((x - 0.1, 2.35, -0.1), (x + 0.1, 2.5, 0.1), "trim", "")
        for y in (0.15, 1.1, FENCE_HEIGHT - 0.2):
            p.box((x - 0.025, y, -2.4), (x + 0.025, y + 0.06, -0.09), "frame", "Z")
        for k in range(1, 11):
            z = -0.09 - 2.31 * k / 10
            p.box((x - 0.012, 0.1, z), (x + 0.012, FENCE_HEIGHT - 0.1, z + 0.028), "metal", "y")
    return p


def reactor():
    """A small reactor in one prefab unit, 9 m by 8 m and 6 m high: a round
    vessel under a dome, and the bank of fins that cools it."""
    p = Piece()
    p.box((-4.5, 0.0, -4.0), (4.5, 0.35, 4.0), "concrete", "y")
    x = -1.8
    _tube(p, (x, 0.35, 0.0), 2.5, 2.5, 4.0, "wall", 20)
    _tube(p, (x, 3.3, 0.0), 2.54, 2.54, 0.35, "trim", 20, "trim", "trim")
    for y, r0, r1, h in ((4.35, 2.5, 2.05, 0.75), (5.1, 2.05, 1.2, 0.5), (5.6, 1.2, 0.0, 0.2)):
        _tube(p, (x, y, 0.0), r0, r1, h, "metal", 20)
    _tube(p, (x, 0.35, 0.0), 2.62, 2.62, 0.4, "foot", 20, "foot")
    # Its door, at the front, and a vent on top.
    p.box((x - 0.7, 0.35, 2.3), (x + 0.7, 2.75, 2.95), "metal", "yz")
    p.box((x - 0.5, 0.35, 2.95), (x + 0.5, 2.45, 2.98), "frame", "yz")
    p.box((x - 0.35, 5.5, -0.35), (x + 0.35, 6.0, 0.35), "frame", "y")
    # The fins, between a header at their foot and one at their top.
    for y in (0.6, 5.2):
        p.box((1.7, y, -3.7), (4.3, y + 0.35, 3.7), "frame", "")
    for k in range(15):
        z = -3.5 + 7.0 * k / 14
        p.box((1.75, 0.95, z - 0.03), (4.25, 5.2, z + 0.03), "metal", "yY")
    for z in (-2.9, 2.9):
        p.box((2.8, 0.35, z - 0.15), (3.2, 0.6, z + 0.15), "frame", "yY")
    # Pipes from the vessel to the fins.
    for y, z in ((0.78, -1.0), (0.78, 1.0), (5.38, 0.0)):
        p.box((x + 1.0, y - 0.15, z - 0.15), (1.7, y + 0.15, z + 0.15), "metal", "xX")
    return p


def battery():
    """A container of batteries, 6 m by 2.4 m and 2.7 m high, doors along its
    front, vents at the back and fans on top. Also the hut of the mast and of
    the cargo yard."""
    p = Piece()
    p.box((-3.0, 0.15, -1.2), (3.0, 2.6, 1.2), "wall", "y")
    p.box((-2.9, 0.0, -1.1), (2.9, 0.15, 1.1), "foot", "yY")
    for k in range(5):
        x = -2.9 + 5.8 * k / 4
        p.box((x - 0.02, 0.3, 1.2), (x + 0.02, 2.5, 1.22), "frame", "z")
    p.box((-2.88, 2.2, 1.2), (2.88, 2.32, 1.215), "trim", "zxX")
    for x in (-1.45, 0.0, 1.45):
        p.box((x - 0.5, 0.6, -1.23), (x + 0.5, 1.8, -1.2), "frame", "Z")
        p.box((x - 0.4, 2.6, -0.4), (x + 0.4, 2.7, 0.4), "frame", "y")
    return p


def transformer():
    """A transformer, 3 m by 2.6 m and 3.4 m high: a tank with cooling ribs on
    both sides, three insulators on top."""
    p = Piece()
    p.box((-1.5, 0.0, -1.3), (1.5, 0.25, 1.3), "concrete", "y")
    p.box((-0.8, 0.25, -0.95), (0.8, 2.3, 0.95), "metal", "y")
    for side in (-1, 1):
        for k in range(7):
            z = -0.85 + 1.7 * k / 6
            x0, x1 = sorted((side * 0.8, side * 1.35))
            p.box((x0, 0.5, z - 0.03), (x1, 2.1, z + 0.03), "foot", "x" if side > 0 else "X")
    for z in (-0.6, 0.0, 0.6):
        _tube(p, (0.0, 2.3, z), 0.16, 0.12, 0.8, "wood", 8)
        _tube(p, (0.0, 3.1, z), 0.05, 0.05, 0.3, "frame", 6, "frame")
    return p


def water_tank():
    """A raised water tank of 300 m3 on one leg, 18 m high and 8.6 m across,
    a ring in the town's colour round it, a red light on top."""
    p = Piece()
    _tube(p, (0.0, 0.0, 0.0), 2.0, 1.3, 1.6, "concrete", 24)
    _tube(p, (0.0, 1.6, 0.0), 1.3, 1.3, 8.9, "wall", 24)
    _tube(p, (0.0, 10.5, 0.0), 1.3, 4.3, 2.4, "wall", 24)
    _tube(p, (0.0, 12.9, 0.0), 4.3, 4.3, 4.0, "wall", 24)
    _tube(p, (0.0, 13.3, 0.0), 4.34, 4.34, 0.5, "trim", 24, "trim", "trim")
    _tube(p, (0.0, 16.9, 0.0), 4.3, 0.0, 0.7, "metal", 24)
    p.box((-0.12, 17.45, -0.12), (0.12, 17.9, 0.12), "warning", "y")
    p.box((-0.5, 0.0, 1.55), (0.5, 2.3, 2.05), "metal", "yz")
    p.box((-0.4, 0.0, 2.05), (0.4, 2.1, 2.08), "frame", "yz")
    return p


def fuel_tank():
    """A fuel tank, 9 m across and 9 m high, a low cone and a vent on top, a
    ring in the town's colour, a ladder up its front."""
    p = Piece()
    _tube(p, (0.0, 0.0, 0.0), 4.5, 4.5, 8.0, "wall", 28)
    _tube(p, (0.0, 0.0, 0.0), 4.55, 4.55, 0.3, "foot", 28, "foot")
    _tube(p, (0.0, 6.4, 0.0), 4.54, 4.54, 0.5, "trim", 28, "trim", "trim")
    _tube(p, (0.0, 8.0, 0.0), 4.55, 0.0, 0.7, "metal", 28)
    _tube(p, (0.0, 7.95, 0.0), 4.55, 4.55, 0.05, "metal", 28, None, "metal")
    # Seams round it, where its plates are joined.
    for y in (2.1, 4.2):
        _tube(p, (0.0, y, 0.0), 4.52, 4.52, 0.05, "metal", 28)
    for x in (-0.3, 0.3):
        p.box((x - 0.03, 0.3, 4.55), (x + 0.03, 8.9, 4.61), "frame", "y")
    for k in range(20):
        p.box((-0.27, 0.6 + 0.38 * k, 4.56), (0.27, 0.63 + 0.38 * k, 4.6), "frame", "xX")
    _tube(p, (0.0, 8.6, 0.0), 0.3, 0.3, 0.4, "frame", 8, "frame")
    return p


def pump():
    """The fuel yard's pumps on their skid, 2.4 m by 3.4 m and 1.5 m high, the
    pipe from the tanks coming in on the left, 0.6 m up, and one going down
    to run under the street."""
    p = Piece()
    p.box((-1.2, 0.0, -1.7), (1.2, 0.2, 1.7), "foot", "y")
    for z in (-0.95, 0.95):
        p.box((-0.55, 0.2, z - 0.35), (0.75, 1.0, z + 0.35), "trim", "y")
        p.box((-0.4, 1.0, z - 0.2), (0.3, 1.25, z + 0.2), "frame", "y")
        p.box((-0.95, 0.5, z - 0.1), (-0.55, 0.7, z + 0.1), "metal", "xX")
        p.box((0.75, 0.5, z - 0.1), (0.9, 0.7, z + 0.1), "metal", "xX")
    p.box((-1.15, 0.45, -1.2), (-0.9, 0.75, 1.2), "metal", "")
    p.box((0.9, 0.45, -1.2), (1.15, 0.75, 1.2), "metal", "")
    p.box((0.92, 0.2, 1.2), (1.13, 0.7, 1.45), "metal", "yz")
    p.box((-0.35, 0.2, -0.3), (0.35, 1.5, 0.3), "metal", "y")
    p.box((-0.25, 0.9, 0.3), (0.25, 1.35, 0.32), "frame", "z")
    return p


def pipe():
    """A 1 m length of pipe along X, 0.3 m across, its middle at the origin:
    stretched along its length."""
    p = Piece()
    r, steps = 0.15, 8
    at = lambda k: (r * math.cos(2 * math.pi * (k + 0.5) / steps), r * math.sin(2 * math.pi * (k + 0.5) / steps))
    for k in range(steps):
        (y0, z0), (y1, z1) = at(k), at(k + 1)
        p.poly([(-0.5, y0, z0), (0.5, y0, z0), (0.5, y1, z1), (-0.5, y1, z1)], "metal", (0.0, 0.0, 0.0))
    for x in (-0.5, 0.5):
        p.poly([(x, *at(k)) for k in range(steps)], "metal", (0.0, 0.0, 0.0))
    return p


def rail():
    """A 1 m length of a crane's rail, 6 cm high: stretched along its length."""
    p = Piece()
    p.box((-0.5, 0.0, -0.06), (0.5, 0.06, 0.06), "frame", "yxX")
    return p


def container():
    """A freight container, 12.2 m by 2.44 m and 2.6 m high, in its own colour:
    ribbed sides, dark corners, doors at one end (+X)."""
    p = Piece()
    x, z, h = 6.1, 1.22, 2.6
    p.box((-x + 0.05, 0.05, -z + 0.05), (x - 0.05, h - 0.03, z - 0.05), "wall", "")
    for k in range(14):
        c = -x + 0.55 + (2 * x - 1.1) * k / 13
        for side in (-1, 1):
            z0, z1 = sorted((side * (z - 0.05), side * (z - 0.01)))
            p.box((c - 0.18, 0.2, z0), (c + 0.18, h - 0.2, z1), "wall", "yYz" if side > 0 else "yYZ")
    for side in (-1, 1):
        for end in (-1, 1):
            cx, cz = end * (x - 0.08), side * (z - 0.08)
            p.box((cx - 0.08, 0.0, cz - 0.08), (cx + 0.08, h, cz + 0.08), "frame", "")
        z0, z1 = sorted((side * (z - 0.1), side * z))
        for y in (0.0, h - 0.16):
            p.box((-x + 0.16, y, z0), (x - 0.16, y + 0.16, z1), "wall", "xX")
    for c in (-0.75, -0.3, 0.3, 0.75):
        p.box((x - 0.05, 0.15, c - 0.03), (x - 0.01, h - 0.15, c + 0.03), "metal", "x")
    return p


CRANE_SPAN = 15.0  # m between its rails


def crane():
    """A gantry crane on rails 15 m apart (along X), 11.6 m high and 6 m long:
    four legs, two girders across, a trolley with the frame that lifts
    containers, and a cab."""
    p = Piece()
    reach = CRANE_SPAN / 2
    for z in (-reach, reach):
        for x in (-2.6, 2.6):
            _bar(p, (x, 0.5, z), (x * 0.55, 10.0, z), 0.42, "trim")
            p.box((x - 0.4, 0.06, z - 0.25), (x + 0.4, 0.6, z + 0.25), "frame", "")
        p.box((-2.6, 0.62, z - 0.18), (2.6, 1.0, z + 0.18), "trim", "")
        p.box((-1.9, 6.0, z - 0.12), (1.9, 6.25, z + 0.12), "trim", "")
    for x in (-1.4, 1.4):
        p.box((x - 0.25, 10.0, -reach - 0.4), (x + 0.25, 10.9, reach + 0.4), "trim", "")
    for z in (-reach, reach):
        p.box((-1.15, 10.2, z - 0.2), (1.15, 10.7, z + 0.2), "trim", "xX")
    p.box((-1.5, 10.9, -2.2), (1.5, 11.6, 0.2), "metal", "")
    for x in (-0.9, 0.9):
        for z in (-1.8, -0.2):
            p.box((x - 0.03, 7.3, z - 0.03), (x + 0.03, 10.9, z + 0.03), "frame", "yY")
    p.box((-1.2, 7.0, -2.1), (1.2, 7.3, 0.1), "frame", "")
    p.box((0.4, 8.3, reach - 2.6), (1.9, 9.95, reach - 0.9), "wall", "")
    p.box((0.38, 8.8, reach - 2.62), (1.92, 9.5, reach - 0.88), "glass", "yY")
    return p


MAST_HEIGHT = 40.0


def mast():
    """A radio mast, 40 m high, on four legs 3.2 m apart at its foot and
    0.7 m at its top: braced steel, two dishes, aerials, and red lights."""
    p = Piece()
    top, levels = 36.0, 10
    half = lambda y: 1.6 + (0.35 - 1.6) * y / top
    corners = ((-1, -1), (1, -1), (1, 1), (-1, 1))
    at = lambda k, y: (corners[k % 4][0] * half(y), y, corners[k % 4][1] * half(y))
    for x, z in corners:
        p.box((x * 1.6 - 0.3, 0.0, z * 1.6 - 0.3), (x * 1.6 + 0.3, 0.3, z * 1.6 + 0.3), "concrete", "y")
    for k in range(4):
        _bar(p, at(k, 0.0), at(k, top), 0.16, "metal")
    for level in range(levels):
        # Shorter towards the top, as it gets narrower.
        y0 = top * (1 - (1 - level / levels) ** 1.25)
        y1 = top * (1 - (1 - (level + 1) / levels) ** 1.25)
        for k in range(4):
            a, b = (k, k + 1) if (level + k) % 2 == 0 else (k + 1, k)
            _bar(p, at(a, y0), at(b, y1), 0.07, "metal")
            _bar(p, at(k, y1), at(k + 1, y1), 0.07, "metal")
    _bar(p, (0.0, top - 0.5, 0.0), (0.0, MAST_HEIGHT, 0.0), 0.12, "frame")
    p.box((-0.16, MAST_HEIGHT, -0.16), (0.16, MAST_HEIGHT + 0.35, 0.16), "warning", "")
    for x, z in ((half(20.0), half(20.0)), (-half(20.0), -half(20.0))):
        p.box((x - 0.14, 20.0, z - 0.14), (x + 0.14, 20.3, z + 0.14), "warning", "")
    # Aerials near the top, one on each side.
    for k in range(4):
        x, z = ((0.0, 1.0), (1.0, 0.0), (0.0, -1.0), (-1.0, 0.0))[k]
        r = half(33.5) + 0.2
        p.box((x * r - 0.13, 32.4, z * r - 0.13), (x * r + 0.13, 34.6, z * r + 0.13), "wall", "")
    # Dishes, facing out along +Z and +X, each a drum with a dark face.
    for y, along in ((25.0, 2), (28.5, 0)):
        r = half(y)
        _drum(p, y, r + 0.1, r + 0.55, 0.8, along)
    return p


def _drum(p, y, near, far, radius, along, steps=14):
    """A drum on its side, from near to far along +Z (along = 2) or +X (0)."""
    def point(a, d):
        u, v = radius * math.cos(a), y + radius * math.sin(a)
        return (u, v, d) if along == 2 else (d, v, u)
    middle = (0.0, y, (near + far) / 2) if along == 2 else ((near + far) / 2, y, 0.0)
    ring = [2 * math.pi * k / steps for k in range(steps)]
    for k in range(steps):
        a, b = ring[k], ring[(k + 1) % steps]
        p.poly([point(a, near), point(b, near), point(b, far), point(a, far)], "wall", middle)
    p.poly([point(a, far) for a in ring], "metal", middle)
    p.poly([point(a, near) for a in ring], "wall", middle)


def cabinet():
    """A street cabinet for the cables under it, 1.2 m wide, 0.5 m deep and
    1.2 m high, two doors in its front."""
    p = Piece()
    p.box((-0.6, 0.0, -0.25), (0.6, 0.12, 0.25), "concrete", "y")
    p.box((-0.55, 0.12, -0.2), (0.55, 1.12, 0.2), "metal", "y")
    p.box((-0.59, 1.12, -0.24), (0.59, 1.2, 0.24), "foot", "")
    p.box((-0.01, 0.2, 0.2), (0.01, 1.05, 0.21), "frame", "z")
    p.box((-0.45, 0.85, 0.2), (-0.2, 1.0, 0.21), "trim", "z")
    return p


def fuel_point():
    """Where ships are fuelled, by the pad: a housing 2.4 m wide, 1 m deep and
    1.9 m high, two hose reels in its front, a lamp over them."""
    p = Piece()
    p.box((-1.2, 0.0, -0.5), (1.2, 0.2, 0.5), "concrete", "y")
    p.box((-1.1, 0.2, -0.45), (1.1, 1.75, 0.25), "wall", "y")
    p.box((-1.15, 1.75, -0.5), (1.15, 1.9, 0.45), "trim", "")
    p.box((-1.0, 0.3, 0.25), (1.0, 1.6, 0.27), "frame", "z")
    for x in (-0.5, 0.5):
        ring = [2 * math.pi * k / 14 for k in range(14)]
        for r, z0, z1, mat in ((0.42, 0.27, 0.42, "foot"), (0.16, 0.42, 0.46, "trim")):
            circle = [(x + r * math.cos(a), 0.92 + r * math.sin(a)) for a in ring]
            for k in range(14):
                a, b = circle[k], circle[(k + 1) % 14]
                p.poly([(*a, z0), (*b, z0), (*b, z1), (*a, z1)], mat, (x, 0.92, (z0 + z1) / 2))
            p.poly([(*q, z1) for q in circle], mat, (x, 0.92, 0.0))
    p.poly([(-0.9, 1.745, 0.28), (0.9, 1.745, 0.28), (0.9, 1.745, 0.42), (-0.9, 1.745, 0.42)], "light", (0.0, 3.0, 0.3))
    return p


def blast_wall():
    """A 3 m length of the low wall round the pad, 1.2 m high and 0.5 m thick
    at its foot, leaning back on both sides; a stripe in the town's colour
    on the side of the pad (+Z)."""
    p = Piece()
    x = 1.47
    # Its section, (z, y), from the front's foot over the top to the back's.
    section = [(0.25, 0.0), (0.25, 0.2), (0.13, 0.5), (0.1, 1.2), (-0.1, 1.2), (-0.13, 0.5), (-0.25, 0.2), (-0.25, 0.0)]
    for k in range(len(section) - 1):
        (z0, y0), (z1, y1) = section[k], section[k + 1]
        p.poly([(-x, y0, z0), (x, y0, z0), (x, y1, z1), (-x, y1, z1)], "concrete", (0.0, 0.5, 0.0))
    for side in (-1, 1):
        # In three, as its section is not convex.
        for low, high in ((0, 1), (1, 2), (2, 3)):
            (z0, y0), (z1, y1) = section[low], section[high]
            p.poly([(side * x, y0, -z0), (side * x, y0, z0), (side * x, y1, z1), (side * x, y1, -z1)], "concrete",
                   (0.0, 0.5, 0.0))
    slope = lambda y: 0.13 + (0.1 - 0.13) * (y - 0.5) / 0.7 + 0.006
    p.poly([(-x, 0.9, slope(0.9)), (x, 0.9, slope(0.9)), (x, 1.08, slope(1.08)), (-x, 1.08, slope(1.08))], "trim",
           (0.0, 0.9, 0.0))
    return p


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
    "fence": fence, "gate": gate, "reactor": reactor, "battery": battery, "transformer": transformer,
    "water_tank": water_tank, "fuel_tank": fuel_tank, "pump": pump, "pipe": pipe, "rail": rail,
    "container": container, "crane": crane, "mast": mast, "cabinet": cabinet, "fuel_point": fuel_point,
    "blast_wall": blast_wall,
    "window_deep": window_deep, "window_slit": window_slit, "screen": screen, "portal": portal,
    "pilaster": pilaster, "parapet_plain": parapet_plain, "pergola": pergola, "roof_tank": roof_tank,
    "sail": sail, "sail_post": sail_post,
    "window_cold": window_cold, "porch": porch, "heater": heater, "flue": flue, "drift": drift,
    "roof_steep": roof_steep, "gable_steep": gable_steep, "roof_arch_snow": roof_arch_snow,
    "slab_snow": slab_snow, "parapet_snow": parapet_snow,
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
    m.use_backface_culling = name != "cloth"
    shader = m.node_tree.nodes.get("Principled BSDF")
    linear = (*[(c / 255) ** 2.2 for c in colour], 1.0)
    shader.inputs["Base Color"].default_value = linear
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    if name in ("glass", "glow", "light", "warning", "grow"):
        light = (1.0, 0.7, 0.36, 1.0) if name == "glass" else linear
        shader.inputs["Emission Color"].default_value = light
        shader.inputs["Emission Strength"].default_value = 0.12 if name == "glass" else 4.0
    return m


# Pieces with slopes that the game stretches unevenly, and about how much (X, Y,
# Z). Godot multiplies the normals of a MultiMesh's copies by their stretch,
# where a slope's should be divided by it: theirs are divided by it twice here,
# so that they come out right in the game.
STRETCHED = {"sail": (8.0, 1.0, 6.0), "pilaster": (1.0, 10.0, 1.0), "drift": (8.0, 1.0, 1.0)}


def _correct_normals(mesh, stretch):
    """The mesh's normals, made for the game's stretch (STRETCHED)."""
    x, y, z = stretch
    by = (x * x, z * z, y * y)  # in Blender's axes
    normals = []
    for corner in mesh.corner_normals:
        n = [corner.vector[i] / by[i] for i in range(3)]
        size = math.sqrt(sum(c * c for c in n))
        normals.append([c / size for c in n])
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.normals_split_custom_set(normals)
    mesh.update()


def make(name, piece, scene):
    """A mesh object from a piece, flat shaded but for cloth, one material slot
    per name."""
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
    mesh.polygons.foreach_set("use_smooth", [names[k] == "cloth" for k in slots])
    mesh.update()
    if name in STRETCHED:
        _correct_normals(mesh, STRETCHED[name])
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    return obj


def triangles(piece):
    return sum(len(points) - 2 for points, _ in piece.polygons)


def export(out=OUT, pieces=None):
    """Makes and exports every piece (PIECES unless given), in a background Blender only."""
    if not bpy.app.background:
        raise RuntimeError("run in the background: blender --background --factory-startup --python kit.py")
    os.makedirs(out, exist_ok=True)
    scene = bpy.context.scene
    for obj in list(scene.objects):
        bpy.data.objects.remove(obj)
    made = {}
    for name, build in (pieces or PIECES).items():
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
