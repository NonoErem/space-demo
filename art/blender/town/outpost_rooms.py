# What furnishes the rooms of a sealed outpost (docs/systems/towns.md, "Sealed
# outposts"): made and exported as the outpost itself is (outpost.py), to the
# same folder.
#
# Run in a background Blender (5.x), from the repository's root:
#   blender --background --factory-startup --python art/blender/town/outpost_rooms.py
#
# Every piece is at its real size and stands on the floor. What stands against a
# wall has its origin in the middle of its back and its front along +Z; what
# stands free, in its middle. godot/room_looks.gd says where each goes and what of
# it is solid: change sizes there too. "wall" is painted by the game, a colour
# for each copy.
import math
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit
from kit import Piece, _bar, _tube

kit.COLOURS.update({
    "shell": ((0xe4, 0xe2, 0xdc), 0.6, 0.0),    # off-white panels
    "soil": ((0x9a, 0x97, 0x92), 1.0, 0.0),     # the ground's colour, in the game
    "leaf": ((0x5f, 0x8f, 0x3c), 0.8, 0.0),     # what grows
    "fruit": ((0xb8, 0x35, 0x22), 0.5, 0.0),
    "display": ((0x7f, 0xc4, 0xd8), 0.4, 0.0),  # lit screens
})


def _legs(p, x0, x1, z0, z1, top, w=0.05, material="frame"):
    for x in (x0, x1 - w):
        for z in (z0, z1 - w):
            p.box((x, 0.0, z), (x + w, top, z + w), material, "yY")


def _stool(p, x, z, height=0.45):
    _tube(p, (x, 0.0, z), 0.16, 0.16, 0.03, "frame", 8, "frame")
    _tube(p, (x, 0.03, z), 0.03, 0.03, height - 0.08, "metal", 6)
    _tube(p, (x, height - 0.05, z), 0.18, 0.18, 0.05, "trim", 10, "trim", "trim")


def _chair(p, x, z):
    """Its back away from the wall."""
    _tube(p, (x, 0.0, z), 0.2, 0.2, 0.04, "frame", 6, "frame")
    _tube(p, (x, 0.04, z), 0.03, 0.03, 0.38, "metal", 6)
    p.box((x - 0.23, 0.42, z - 0.22), (x + 0.23, 0.5, z + 0.22), "foot", "")
    p.box((x - 0.2, 0.55, z + 0.17), (x + 0.2, 0.95, z + 0.22), "foot", "")
    p.box((x - 0.03, 0.42, z + 0.22), (x + 0.03, 0.8, z + 0.25), "metal", "z")


def _screen(p, x, y, z, w, h):
    """A lit screen facing +Z, its middle there."""
    p.box((x - w / 2, y - h / 2, z - 0.03), (x + w / 2, y + h / 2, z), "frame", "")
    a, b = w / 2 - 0.02, h / 2 - 0.02
    p.poly([(x - a, y - b, z + 0.004), (x + a, y - b, z + 0.004), (x + a, y + b, z + 0.004), (x - a, y + b, z + 0.004)],
           "display", (x, y, z - 1.0))


def bunk():
    """Two beds, one over the other, 2 m long."""
    p = Piece()
    x, deep = 1.0, 0.95
    for a in (-x, x - 0.06):
        for z in (0.0, deep - 0.06):
            p.box((a, 0.0, z), (a + 0.06, 1.95, z + 0.06), "frame", "y")
    for y in (0.3, 1.25):
        p.box((-x + 0.06, y, 0.02), (x - 0.06, y + 0.1, deep - 0.01), "shell", "")
        p.box((-x + 0.08, y + 0.1, 0.04), (x - 0.08, y + 0.24, deep - 0.06), "marking", "y")
        p.box((-0.45, y + 0.12, 0.03), (x - 0.07, y + 0.27, deep - 0.03), "wall", "y")  # the blanket
        p.box((-x + 0.12, y + 0.24, 0.16), (-x + 0.45, y + 0.34, deep - 0.2), "marking", "y")
        p.box((-x + 0.2, y + 0.6, 0.0), (-x + 0.5, y + 0.65, 0.05), "light", "z")
    p.box((-x + 0.06, 0.02, 0.05), (-0.03, 0.27, deep - 0.05), "metal", "y")  # drawers
    p.box((0.03, 0.02, 0.05), (x - 0.06, 0.27, deep - 0.05), "metal", "y")
    p.box((-0.3, 1.49, deep - 0.05), (x - 0.06, 1.53, deep - 0.01), "metal", "")  # a rail
    for a in (0.55, 0.85):  # a ladder
        p.box((a, 0.0, deep), (a + 0.04, 1.6, deep + 0.04), "metal", "y")
    for y in (0.35, 0.7, 1.05, 1.4):
        p.box((0.59, y, deep), (0.85, y + 0.03, deep + 0.04), "metal", "xX")
    return p


def lockers():
    """Four tall doors, 1.6 m wide."""
    p = Piece()
    p.box((-0.8, 0.0, 0.0), (0.8, 0.1, 0.48), "foot", "yz")
    p.box((-0.8, 0.1, 0.0), (0.8, 2.0, 0.5), "shell", "z")
    for k in range(4):
        x = -0.8 + 0.4 * k
        p.box((x + 0.02, 0.14, 0.5), (x + 0.38, 1.96, 0.52), "metal", "z")
        p.box((x + 0.06, 1.62, 0.52), (x + 0.34, 1.74, 0.525), "trim", "z")
        p.box((x + 0.31, 0.95, 0.52), (x + 0.34, 1.15, 0.55), "frame", "z")
    return p


def galley():
    """A kitchen, 2.3 m wide: a counter with a sink and a hob, cupboards over it."""
    p = Piece()
    x = 1.15
    p.box((-x, 0.0, 0.0), (x, 0.1, 0.55), "foot", "yz")
    p.box((-x, 0.1, 0.0), (x, 0.88, 0.6), "shell", "z")
    p.box((-x, 0.88, 0.0), (x, 0.92, 0.64), "metal", "z")
    for k in range(4):
        a = -x + 0.575 * k
        p.box((a + 0.02, 0.14, 0.6), (a + 0.555, 0.84, 0.62), "marking", "z")
        p.box((a + 0.18, 0.74, 0.62), (a + 0.42, 0.77, 0.64), "frame", "z")
    p.box((-0.95, 0.92, 0.12), (-0.4, 0.925, 0.52), "frame", "y")  # the sink
    p.box((-0.7, 0.92, 0.05), (-0.66, 1.18, 0.09), "metal", "y")
    p.box((-0.7, 1.15, 0.09), (-0.66, 1.18, 0.28), "metal", "")
    p.box((0.3, 0.92, 0.1), (0.95, 0.93, 0.54), "frame", "y")  # the hob, a pot on it
    _tube(p, (0.48, 0.93, 0.32), 0.12, 0.12, 0.16, "metal", 10, "foot")
    _tube(p, (0.78, 0.93, 0.32), 0.09, 0.09, 0.01, "warning", 10, "warning")
    p.box((-x, 1.5, 0.0), (x, 2.1, 0.36), "shell", "z")
    for k in range(4):
        a = -x + 0.575 * k
        p.box((a + 0.02, 1.53, 0.36), (a + 0.555, 2.07, 0.38), "trim" if k % 2 else "marking", "z")
    p.box((-1.0, 1.47, 0.1), (1.0, 1.5, 0.2), "light", "Y")
    for k in range(3):
        _tube(p, (0.02 + 0.09 * k - 0.15, 0.92, 0.2), 0.035, 0.04, 0.1, "wall", 8, "frame")
    return p


def wall_table():
    """A table with its end to the wall, a stool on each side and mugs on it."""
    p = Piece()
    p.box((-0.8, 0.7, 0.0), (0.8, 0.75, 0.8), "wood", "z")
    p.box((-0.75, 0.0, 0.7), (-0.69, 0.7, 0.76), "frame", "yY")
    p.box((0.69, 0.0, 0.7), (0.75, 0.7, 0.76), "frame", "yY")
    for x in (-1.02, 1.02):
        _stool(p, x, 0.4)
    for x, z in ((-0.45, 0.35), (0.5, 0.5)):
        _tube(p, (x, 0.75, z), 0.035, 0.04, 0.09, "wall", 8, "frame")
    p.box((-0.12, 0.75, 0.3), (0.12, 0.77, 0.6), "wall", "y")
    return p


def desk():
    """A desk with a screen, low enough for a window over it, and a chair."""
    p = Piece()
    p.box((-0.8, 0.7, 0.0), (0.8, 0.74, 0.65), "metal", "z")
    p.box((-0.78, 0.0, 0.02), (-0.35, 0.7, 0.6), "shell", "yYz")
    for y in (0.08, 0.3, 0.5):
        p.box((-0.76, y, 0.6), (-0.37, y + 0.17, 0.615), "marking", "z")
    p.box((0.72, 0.0, 0.05), (0.78, 0.7, 0.6), "frame", "yY")
    p.box((0.08, 0.74, 0.14), (0.14, 0.86, 0.18), "frame", "yY")
    _screen(p, 0.11, 1.03, 0.2, 0.62, 0.36)
    p.box((-0.12, 0.74, 0.34), (0.34, 0.755, 0.5), "frame", "y")
    p.box((-0.68, 0.74, 0.2), (-0.42, 0.79, 0.5), "wall", "y")
    _chair(p, 0.15, 0.88)
    return p


def lab_bench():
    """A bench with a microscope, dishes of dust and a screen, 2.2 m wide, low
    enough for a window over it."""
    p = Piece()
    x = 1.1
    p.box((-x, 0.0, 0.0), (x, 0.08, 0.62), "foot", "yz")
    p.box((-x, 0.08, 0.0), (x, 0.86, 0.68), "shell", "z")
    p.box((-x, 0.86, 0.0), (x, 0.9, 0.74), "frame", "z")
    for k in range(4):
        a = -x + 0.55 * k
        p.box((a + 0.02, 0.12, 0.68), (a + 0.53, 0.82, 0.7), "marking", "z")
        p.box((a + 0.18, 0.72, 0.7), (a + 0.37, 0.745, 0.72), "frame", "z")
    # The microscope.
    p.box((-0.75, 0.9, 0.22), (-0.5, 0.94, 0.52), "metal", "y")
    p.box((-0.67, 0.94, 0.22), (-0.58, 1.22, 0.3), "metal", "y")
    p.box((-0.68, 1.16, 0.3), (-0.57, 1.24, 0.46), "shell", "")
    _tube(p, (-0.625, 1.0, 0.41), 0.025, 0.035, 0.16, "frame", 8, None, "frame")
    _bar(p, (-0.625, 1.2, 0.44), (-0.625, 1.32, 0.52), 0.06, "frame")
    for i in range(3):
        for k in range(2):
            _tube(p, (-0.2 + 0.17 * i, 0.9, 0.3 + 0.18 * k), 0.065, 0.07, 0.025, "metal", 8, "soil")
    _screen(p, 0.68, 1.12, 0.2, 0.55, 0.34)
    p.box((0.64, 0.9, 0.13), (0.72, 0.96, 0.17), "frame", "y")
    p.box((0.45, 0.9, 0.38), (0.9, 0.915, 0.54), "marking", "y")
    return p


def glovebox():
    """A closed box to handle samples in without air: its window, two ports for
    the hands, a light within."""
    p = Piece()
    _legs(p, -0.75, 0.75, 0.05, 0.8, 0.85, 0.07)
    p.box((-0.75, 0.85, 0.0), (0.75, 1.0, 0.82), "metal", "z")
    p.box((-0.75, 1.0, 0.0), (0.75, 1.75, 0.35), "shell", "yz")
    p.box((-0.75, 1.0, 0.35), (-0.68, 1.75, 0.82), "shell", "yz")
    p.box((0.68, 1.0, 0.35), (0.75, 1.75, 0.82), "shell", "yz")
    p.box((-0.68, 1.68, 0.35), (0.68, 1.75, 0.82), "shell", "xXz")
    p.box((-0.6, 1.64, 0.45), (0.6, 1.68, 0.6), "light", "Y")
    for x, r in ((-0.35, 0.1), (0.0, 0.13), (0.38, 0.09)):
        _tube(p, (x, 1.0, 0.55), r, r * 0.4, r * 1.1, "soil", 6, "soil")
    p.box((-0.68, 1.0, 0.78), (0.68, 1.28, 0.82), "metal", "xXy")
    for x in (-0.28, 0.28):
        ring = [(x + 0.11 * math.cos(math.pi * k / 6), 1.14 + 0.11 * math.sin(math.pi * k / 6)) for k in range(12)]
        for (ax, ay), (bx, by) in zip(ring, ring[1:] + ring[:1]):
            p.poly([(ax, ay, 0.82), (bx, by, 0.82), (bx, by, 0.88), (ax, ay, 0.88)], "frame", (x, 1.14, 0.85))
        p.poly([(a, b, 0.88) for a, b in ring], "foot", (x, 1.14, 0.0))
    p.box((0.75, 1.15, 0.2), (1.0, 1.55, 0.65), "metal", "x")  # its own small airlock
    p.box((1.0, 1.2, 0.25), (1.02, 1.5, 0.6), "trim", "x")
    return p


def shelf():
    """Shelves of boxes and rocks, 1.8 m wide."""
    p = Piece()
    x, deep = 0.9, 0.42
    for a in (-x, x - 0.05):
        p.box((a, 0.0, 0.0), (a + 0.05, 2.0, deep), "frame", "yz")
    for y in (0.1, 0.72, 1.34, 1.95):
        p.box((-x + 0.05, y, 0.0), (x - 0.05, y + 0.04, deep), "metal", "xXz")
    for y, kinds in ((0.14, "bbr"), (0.76, "rbb"), (1.38, "brb")):
        for k, kind in enumerate(kinds):
            at = -0.55 + 0.55 * k
            if kind == "b":
                high = 0.3 + 0.08 * ((k * 5 + int(y * 10)) % 3)
                p.box((at - 0.22, y, 0.04), (at + 0.22, y + high, deep - 0.04), "wall" if k != 1 else "shell", "yz")
                p.box((at - 0.1, y + high - 0.12, deep - 0.04), (at + 0.1, y + high - 0.06, deep - 0.035), "marking", "z")
            else:
                for dx, r in ((-0.13, 0.11), (0.1, 0.14)):
                    _tube(p, (at + dx, y, 0.2), r, r * 0.45, r * 1.3, "soil", 6, "soil")
    return p


def rack():
    """A rack of freight, 2.4 m wide and 2.4 m high, three boxes to a shelf."""
    p = Piece()
    x, deep = 1.2, 0.85
    for a in (-x, x - 0.08):
        for z in (0.0, deep - 0.08):
            p.box((a, 0.0, z), (a + 0.08, 2.4, z + 0.08), "trim", "y")
    for row, y in enumerate((0.12, 0.9, 1.68)):
        p.box((-x + 0.08, y - 0.06, 0.02), (x - 0.08, y, deep - 0.02), "metal", "xXz")
        for k in range(3):
            if (row, k) == (1, 2):
                for dx in (-0.17, 0.17):  # bottles of gas in place of a box
                    _tube(p, (0.72 + dx, y, 0.45), 0.13, 0.13, 0.5, "shell", 10)
                    _tube(p, (0.72 + dx, y + 0.5, 0.45), 0.13, 0.05, 0.08, "shell", 10, "frame")
                continue
            at = -0.72 + 0.72 * k
            wide = 0.3 + 0.03 * ((row + k) % 2)
            high = 0.42 + 0.09 * ((row * 2 + k) % 3)
            p.box((at - wide, y, 0.08), (at + wide, y + high, deep - 0.06), "wall" if (row + k) % 3 else "shell", "yz")
            p.box((at - wide - 0.01, y + high * 0.7, 0.07), (at + wide + 0.01, y + high * 0.7 + 0.04, deep - 0.05), "frame", "yz")
            p.box((at - 0.12, y + 0.08, deep - 0.06), (at + 0.12, y + 0.22, deep - 0.055), "marking", "z")
    return p


def crates():
    """Boxes left on the floor, 1.1 m high."""
    p = Piece()
    for (x0, y0, z0), (x1, y1, z1), mat in (((-0.65, 0.0, 0.05), (0.1, 0.6, 0.8), "wall"),
                                            ((0.15, 0.0, 0.1), (0.7, 0.45, 0.75), "metal"),
                                            ((-0.55, 0.6, 0.12), (0.0, 1.1, 0.7), "shell")):
        p.box((x0, y0, z0), (x1, y1, z1), mat, "yz")
        for y in (y0 + 0.06, y1 - 0.1):
            p.box((x0 - 0.01, y, z0 - 0.01), (x1 + 0.01, y + 0.04, z1 + 0.01), "frame", "z")
    return p


def workbench():
    """A heavy bench with a vice, and tools on a board over it, 2.4 m wide."""
    p = Piece()
    x = 1.2
    _legs(p, -x + 0.05, x - 0.05, 0.05, 0.7, 0.86, 0.09)
    p.box((-x, 0.86, 0.0), (x, 0.94, 0.75), "wood", "z")
    p.box((-x + 0.14, 0.25, 0.06), (x - 0.14, 0.29, 0.68), "metal", "")
    p.box((-0.9, 0.29, 0.12), (-0.35, 0.6, 0.6), "trim", "y")
    p.box((0.0, 0.29, 0.12), (0.7, 0.5, 0.6), "foot", "y")
    p.box((-x, 1.05, 0.0), (x, 1.95, 0.04), "foot", "z")
    for k, (w, h) in enumerate(((0.05, 0.42), (0.12, 0.3), (0.04, 0.5), (0.2, 0.2), (0.05, 0.36), (0.09, 0.45), (0.04, 0.3))):
        at = -1.0 + 0.33 * k
        p.box((at - w / 2, 1.8 - h, 0.04), (at + w / 2, 1.8, 0.07), "metal" if k % 3 else "trim", "z")
        p.box((at - 0.025, 1.8 - h - 0.14, 0.04), (at + 0.025, 1.8 - h, 0.08), "frame", "z")
    # The vice.
    p.box((0.7, 0.94, 0.45), (0.92, 1.08, 0.6), "metal", "y")
    p.box((0.7, 0.94, 0.66), (0.92, 1.08, 0.74), "metal", "")
    p.box((0.79, 0.98, 0.6), (0.83, 1.02, 0.8), "frame", "")
    # A motor in parts.
    _tube(p, (-0.5, 0.94, 0.4), 0.14, 0.14, 0.18, "metal", 12, "frame")
    _tube(p, (-0.5, 1.12, 0.4), 0.04, 0.04, 0.09, "shell", 8, "shell")
    p.box((-0.15, 0.94, 0.3), (0.2, 1.0, 0.5), "foot", "y")
    return p


def printer():
    """A machine that prints parts out of dust, lit behind its window."""
    p = Piece()
    x, deep = 0.95, 0.95
    p.box((-x, 0.0, 0.0), (x, 0.12, deep - 0.05), "foot", "yz")
    p.box((-x, 0.12, 0.0), (x, 0.8, deep), "shell", "z")
    p.box((-x, 1.75, 0.0), (x, 2.05, deep), "shell", "z")
    p.box((-x, 0.8, 0.0), (-0.75, 1.75, deep), "shell", "yYz")
    p.box((0.25, 0.8, 0.0), (x, 1.75, deep), "shell", "yYz")
    p.box((-0.75, 0.8, 0.0), (0.25, 1.75, 0.1), "frame", "xXyYz")
    p.box((-0.7, 1.7, 0.3), (0.2, 1.75, 0.5), "light", "Y")
    p.box((-0.6, 0.8, 0.2), (0.1, 0.86, 0.8), "metal", "y")
    _tube(p, (-0.25, 0.86, 0.5), 0.2, 0.12, 0.26, "soil", 12, "soil")
    _tube(p, (-0.25, 1.12, 0.5), 0.02, 0.05, 0.12, "frame", 8, "frame", "glow")
    p.box((-0.75, 1.24, 0.45), (0.25, 1.32, 0.55), "metal", "xX")
    _screen(p, 0.6, 1.4, deep + 0.03, 0.44, 0.3)
    p.box((0.42, 1.05, deep), (0.78, 1.14, deep + 0.02), "trim", "z")
    p.box((-0.6, 0.25, deep), (0.6, 0.65, deep + 0.02), "metal", "z")
    for k in range(5):
        p.box((-0.5, 0.31 + 0.06 * k, deep + 0.02), (0.5, 0.33 + 0.06 * k, deep + 0.03), "frame", "z")
    return p


def _trough(p, half, deep):
    p.box((-half, 0.0, -deep), (half, 0.08, deep), "foot", "y")
    for s in (-1, 1):
        lo, hi = sorted((s * deep, s * (deep - 0.05)))
        p.box((-half, 0.08, lo), (half, 0.5, hi), "shell", "y")
        lo, hi = sorted((s * half, s * (half - 0.05)))
        p.box((lo, 0.08, -deep + 0.05), (hi, 0.5, deep - 0.05), "shell", "yzZ")
        p.box((-half + 0.4, 0.2, s * deep - (0.03 if s < 0 else 0.0)), (half - 0.4, 0.26, s * deep + (0.03 if s > 0 else 0.0)),
              "metal", "")
    p.poly([(-half + 0.05, 0.44, -deep + 0.05), (half - 0.05, 0.44, -deep + 0.05), (half - 0.05, 0.44, deep - 0.05),
            (-half + 0.05, 0.44, deep - 0.05)], "foot", (0.0, 0.0, 0.0))


def _leaves(p, x, y, z, r, h, turn):
    """A tuft: leaves leaning out all round, seen from both sides."""
    for k in range(5):
        a = turn + 2 * math.pi * k / 5
        c, s = math.cos(a), math.sin(a)
        w = r * 0.55
        root = (x, y, z)
        out = (x + c * r, y + h, z + s * r)
        left = (x + c * r * 0.55 - s * w, y + h * 0.65, z + s * r * 0.55 + c * w)
        right = (x + c * r * 0.55 + s * w, y + h * 0.65, z + s * r * 0.55 - c * w)
        for points in ((root, left, out), (root, out, right)):
            p.poly(points, "leaf")
            p.poly(points[::-1], "leaf")


def crop_low():
    """A trough 5 m long along X, 1 m wide: lettuces, in three rows."""
    p = Piece()
    _trough(p, 2.5, 0.5)
    for i in range(13):
        for k in range(3):
            size = 0.15 + 0.03 * ((i * 7 + k * 3) % 4) / 3
            _leaves(p, -2.28 + 0.38 * i, 0.44, -0.3 + 0.3 * k, size, size * 0.95, i * 1.3 + k)
    return p


def crop_tall():
    """The same with plants 1.7 m high on wires, in fruit."""
    p = Piece()
    _trough(p, 2.5, 0.5)
    for x in (-2.4, 0.0, 2.4):
        p.box((x - 0.025, 0.44, -0.025), (x + 0.025, 1.8, 0.025), "metal", "y")
    for y in (0.95, 1.75):
        p.box((-2.4, y, -0.008), (2.4, y + 0.016, 0.008), "metal", "xX")
    for i in range(10):
        x = -2.25 + 0.5 * i
        p.box((x - 0.012, 0.44, -0.012), (x + 0.012, 1.72, 0.012), "leaf", "y")
        for k in range(5):
            y = 0.55 + 0.25 * k
            _leaves(p, x, y, 0.0, 0.3 - 0.03 * k, 0.14, i * 0.9 + k * 0.7)
        for k in range(4):
            a = i * 2.1 + k * 1.9
            _tube(p, (x + 0.16 * math.cos(a), 0.72 + 0.23 * k, 0.16 * math.sin(a)), 0.035, 0.03, 0.06, "fruit", 5, "fruit", "fruit")
    return p


def round_table():
    """A table for four, with its stools: 1.25 m from its middle to their edges."""
    p = Piece()
    _tube(p, (0.0, 0.0, 0.0), 0.32, 0.32, 0.04, "frame", 12, "frame")
    _tube(p, (0.0, 0.04, 0.0), 0.06, 0.06, 0.66, "metal", 8)
    _tube(p, (0.0, 0.7, 0.0), 0.7, 0.7, 0.05, "wood", 20, "wood", "wood")
    for k in range(4):
        a = math.pi * (k / 2 + 0.25)
        _stool(p, 1.05 * math.cos(a), 1.05 * math.sin(a))
        if k != 2:
            x, z = 0.45 * math.cos(a), 0.45 * math.sin(a)
            _tube(p, (x, 0.75, z), 0.12, 0.13, 0.015, "marking", 10, "marking")
            _tube(p, (x * 1.0 + 0.17, 0.75, z), 0.035, 0.04, 0.09, "trim", 8, "frame")
    return p


def console():
    """Where the outpost is run from: a desk 2.3 m wide, screens over it and two
    chairs."""
    p = Piece()
    x = 1.15
    p.box((-x, 0.0, 0.0), (x, 0.7, 0.3), "shell", "yYz")
    p.box((-x, 0.7, 0.0), (x, 0.76, 0.75), "metal", "z")
    for a in (-x, x - 0.05):
        p.box((a, 0.0, 0.3), (a + 0.05, 0.7, 0.7), "frame", "yYz")
    p.box((-x, 1.0, 0.0), (x, 2.05, 0.1), "frame", "z")
    for a, w in ((-0.78, 0.72), (0.0, 0.78), (0.78, 0.72)):
        _screen(p, a, 1.3, 0.14, w, 0.46)
    _screen(p, 0.0, 1.8, 0.14, 2.2, 0.4)
    for a in (-0.6, 0.6):
        p.box((a - 0.26, 0.76, 0.4), (a + 0.26, 0.78, 0.6), "frame", "y")
        _chair(p, a, 1.0)
    for k in range(6):
        p.box((-0.16 + 0.06 * k, 0.76, 0.45), (-0.13 + 0.06 * k, 0.78, 0.48), "warning" if k == 2 else "glow", "y")
    return p


def med_bed():
    """A sickbed along the wall with its monitor, 2.1 m wide."""
    p = Piece()
    p.box((-0.8, 0.0, 0.2), (0.8, 0.12, 0.75), "foot", "y")
    p.box((-0.35, 0.12, 0.3), (0.35, 0.55, 0.65), "metal", "yY")
    p.box((-1.02, 0.55, 0.08), (1.02, 0.65, 0.9), "metal", "")
    p.box((-1.0, 0.65, 0.1), (1.0, 0.77, 0.88), "marking", "y")
    p.box((-0.3, 0.66, 0.08), (0.98, 0.79, 0.9), "wall", "y")
    p.box((-0.95, 0.77, 0.25), (-0.6, 0.86, 0.75), "shell", "y")
    p.box((-0.9, 1.15, 0.0), (0.6, 1.3, 0.08), "shell", "z")
    p.box((-0.85, 1.12, 0.02), (0.1, 1.15, 0.07), "light", "Y")
    _screen(p, 0.35, 1.6, 0.14, 0.6, 0.42)
    p.box((-0.8, 1.45, 0.0), (-0.35, 1.9, 0.12), "marking", "z")  # a cabinet with a cross
    p.box((-0.61, 1.53, 0.12), (-0.54, 1.82, 0.125), "warning", "z")
    p.box((-0.72, 1.64, 0.12), (-0.43, 1.71, 0.126), "warning", "z")
    return p


def suit_rack():
    """Three pressure suits on their stands, 2.3 m wide."""
    p = Piece()
    p.box((-1.15, 0.0, 0.0), (1.15, 0.1, 0.55), "foot", "yz")
    p.box((-1.15, 0.1, 0.0), (1.15, 2.1, 0.06), "metal", "yz")
    p.box((-1.15, 2.1, 0.0), (1.15, 2.16, 0.5), "metal", "z")
    p.box((-1.0, 2.07, 0.2), (1.0, 2.1, 0.3), "light", "Y")
    for x in (-0.8, 0.0, 0.8):
        p.box((x - 0.22, 1.0, 0.06), (x + 0.22, 1.55, 0.18), "metal", "z")  # its pack
        for s in (-1, 1):
            a, b = sorted((x + s * 0.02, x + s * 0.19))
            p.box((a, 0.22, 0.2), (b, 0.88, 0.4), "shell", "yY")
            p.box((a, 0.1, 0.18), (b, 0.24, 0.48), "frame", "y")
            a, b = sorted((x + s * 0.24, x + s * 0.36))
            p.box((a, 0.85, 0.22), (b, 1.48, 0.38), "shell", "")
            p.box((a, 0.75, 0.23), (b, 0.85, 0.37), "frame", "Y")
        p.box((x - 0.24, 0.88, 0.17), (x + 0.24, 1.52, 0.43), "shell", "")
        p.box((x - 0.245, 1.08, 0.165), (x + 0.245, 1.2, 0.435), "trim", "")
        _tube(p, (x, 1.52, 0.3), 0.15, 0.2, 0.1, "shell", 10)
        _tube(p, (x, 1.62, 0.3), 0.2, 0.2, 0.13, "shell", 10)
        _tube(p, (x, 1.75, 0.3), 0.2, 0.09, 0.12, "shell", 10, "shell")
        p.box((x - 0.13, 1.6, 0.4), (x + 0.13, 1.78, 0.51), "solar", "z")
    return p


def sofa():
    """2.2 m wide, a shelf of books over it."""
    p = Piece()
    x = 1.1
    p.box((-x, 0.0, 0.02), (x, 0.15, 0.8), "frame", "yz")
    p.box((-x, 0.15, 0.0), (x, 0.85, 0.22), "wall", "yz")
    for s in (-1, 1):
        a, b = sorted((s * x, s * (x - 0.18)))
        p.box((a, 0.15, 0.22), (b, 0.6, 0.85), "wall", "yz")
    for a, b in ((-0.91, -0.01), (0.01, 0.91)):
        p.box((a, 0.15, 0.22), (b, 0.45, 0.83), "wall", "yz")
    p.box((-0.8, 0.45, 0.22), (-0.45, 0.78, 0.36), "trim", "yz")
    p.box((-0.9, 1.5, 0.0), (0.9, 1.54, 0.24), "wood", "z")
    for k in range(11):
        high = 0.2 + 0.03 * ((k * 5) % 4)
        p.box((-0.8 + 0.08 * k, 1.54, 0.02), (-0.73 + 0.08 * k, 1.54 + high, 0.2), ("wall", "marking", "foot", "trim")[k % 4], "y")
    _tube(p, (0.6, 1.54, 0.12), 0.08, 0.1, 0.12, "shell", 8, "foot")
    _leaves(p, 0.6, 1.66, 0.12, 0.17, 0.2, 0.4)
    return p


PIECES = {
    "bunk": bunk, "lockers": lockers, "galley": galley, "wall_table": wall_table, "desk": desk,
    "lab_bench": lab_bench, "glovebox": glovebox, "shelf": shelf, "rack": rack, "crates": crates,
    "workbench": workbench, "printer": printer, "crop_low": crop_low, "crop_tall": crop_tall,
    "round_table": round_table, "console": console, "med_bed": med_bed, "suit_rack": suit_rack, "sofa": sofa,
}

if __name__ == "__main__":
    for name, count in kit.export(pieces=PIECES).items():
        print("%-14s %4d triangles" % (name, count))
