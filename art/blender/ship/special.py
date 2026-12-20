# The ship hull's special faces and cores (docs/systems/ship_builder.md, "The
# outside from pieces"): windows, the door, the windscreen, exhausts, ports,
# vents and tank shells, each in its 16 borders, and the engine's and the
# cannon's cores. Made from numbers like the plain skin, whose sizes, borders,
# radius and colour they take from skin.py, so that they meet it exactly;
# exported as .glb to godot/assets/models/ship/.
#
# Run in a background Blender (5.x), from the repository's root:
#   blender --background --factory-startup --python art/blender/ship/special.py
#
# Coordinates are Godot's, in each piece's own frame (as in skin.py):
# - a face: its middle at the origin, its plate at z = 0, out along -Z, so that
#   +Z goes into the cell; whatever is set in sits at a depth, z > 0;
# - a core: the cell's middle at the origin, facing -Z: the engine's exhaust is
#   at z = +1, the cannon's port and muzzle at z = -1.
import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import skin  # noqa: E402  (beside this file)

SIDE = (skin.CELL[0], skin.CELL[1])  # a side face: 2 m by 2.6 m
CAP = (skin.CELL[0], skin.CELL[2])   # a top or bottom face: 2 m by 2 m
HALF = skin.CELL[2] / 2              # from a cell's middle to its front or back face
ROUND = 8                            # segments in a quarter circle, for openings and barrels
OUT = (0.0, 0.0, -1.0)               # a face's outward normal


def _srgb(code):
    return tuple(int(code[i:i + 2], 16) / 255 for i in (1, 3, 5))


# Colours from docs/art.md: name -> (sRGB, roughness, metallic).
MATERIALS = {
    "hull": (skin.HULL, skin.ROUGHNESS, 0.1),       # off-white panels, as the plain skin
    "trim": (_srgb("#a9a7a1"), 0.5, 0.0),            # light warm grey paint
    "machinery": (_srgb("#2e3033"), 0.4, 0.7),       # dark grey metal
    "glass": (_srgb("#1c2530"), 0.1, 0.0),
    # the engine's nozzle inside: dark and dull, so that it does not shine
    # with the sky, as polished machinery would
    "nozzle": (_srgb("#2e3033"), 0.7, 0.2),
}
# The game lights only surfaces whose material is called glow (exterior.gd),
# with its own colour; these are for Blender's previews.
GLOW = {"exhaust": _srgb("#ffb060"), "vent": _srgb("#99bfff")}

# The inside's openings (godot/core/ship_layout.gd), from the cell's middle
# height: the face lines up with them.
WINDOW = (1.6, -0.5, 1.0)  # width (the wall less WINDOW_SIDE each side), bottom, top
DOOR = (1.2, 0.9)          # width, top; it starts at the floor, the cell's bottom


class Part:
    """Polygons of one material, and the surface's true normal at a point."""
    def __init__(self, polygons, material, normal_of):
        self.polygons, self.material, self.normal_of = polygons, material, normal_of


# --- shapes: closed outlines of points, and the bands between them

def outline(w, h, r, z=0.0, cx=0.0, cy=0.0, steps=skin.STEPS):
    """A rounded rectangle (a circle when w = h = 2r; a plain one when r = 0),
    as 4 * (steps + 1) points, anticlockwise from the right of its top right
    corner: outlines of any size have the same number, point for point."""
    points = []
    for k, (sx, sy) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        mx, my = cx + sx * (w / 2 - r), cy + sy * (h / 2 - r)
        for i in range(steps + 1):
            a = math.pi / 2 * (k + i / steps)
            points.append((mx + r * math.cos(a), my + r * math.sin(a), z))
    return points


def circle(r, z=0.0, steps=ROUND):
    return outline(2 * r, 2 * r, r, z, steps=steps)


def _same(p, q):
    return all(abs(a - b) < 1e-9 for a, b in zip(p, q))


def _clean(polygon):
    """The polygon without points repeated one after the other."""
    out = []
    for p in polygon:
        if not out or not _same(out[-1], p):
            out.append(p)
    while len(out) > 1 and _same(out[0], out[-1]):
        out.pop()
    return out


def band(a, b):
    """The surface between two outlines with as many points: a quad (or a
    triangle where points meet) between each pair of neighbours."""
    polygons = []
    for i in range(len(a)):
        j = (i + 1) % len(a)
        polygon = _clean([a[i], a[j], b[j], b[i]])
        if len(polygon) >= 3:
            polygons.append(polygon)
    return polygons


# --- normals

def unit(v):
    length = math.sqrt(sum(c * c for c in v)) or 1.0
    return tuple(c / length for c in v)


def flat(n):
    return lambda p: n


def toward_axis(w, h, r, cx=0.0, cy=0.0, out=0.0):
    """The walls of a rounded rectangle's opening, facing its middle; out tilts
    them that much towards -Z (1: 45 degrees, for a chamfer). Negative: facing
    away from the middle, as a barrel's side."""
    hx, hy = w / 2 - r, h / 2 - r

    def normal(p):
        x, y = p[0] - cx, p[1] - cy
        d = unit((x - max(-hx, min(hx, x)), y - max(-hy, min(hy, y)), 0.0))
        return unit((-d[0], -d[1], -out))
    return normal


def away_from_axis(p):
    return unit((p[0], p[1], 0.0))


# --- the parts faces share

def plate(size, borders, hole, steps=skin.STEPS):
    """The plain face (skin.face, so its borders match) with an opening: the
    band between its rectangle and the outline hole, of 4 * (steps + 1) points."""
    corners = skin.face(size[0], size[1], borders)[0]
    x0, y0, x1, y1 = corners[0][0], corners[0][1], corners[2][0], corners[2][1]
    outer = outline(x1 - x0, y1 - y0, 0.0, 0.0, (x0 + x1) / 2, (y0 + y1) / 2, steps)
    return Part(band(outer, hole), "hull", flat(OUT))


def recess(w, h, r, cy, chamfer, depth, wall, back):
    """An opening set into the face: a chamfer of hull round its lip, walls of
    material wall down to depth, and a flat back of material back (none: open).
    Returns the lip's outline, for the plate, and the parts."""
    lip = outline(w + 2 * chamfer, h + 2 * chamfer, r + chamfer, 0.0, 0.0, cy)
    rim = outline(w, h, r, chamfer, 0.0, cy)
    bottom = outline(w, h, r, depth, 0.0, cy)
    parts = [Part(band(lip, rim), "hull", toward_axis(w, h, r, 0.0, cy, 1.0)),
             Part(band(rim, bottom), wall, toward_axis(w, h, r, 0.0, cy))]
    if back:
        parts.append(Part([_clean(bottom)], back, flat(OUT)))
    return lip, parts


# --- the special faces, by their borders

def window(borders):
    """Dark glass in a grey frame, set 8 cm in, where the inside's window is."""
    width, low, high = WINDOW
    lip, parts = recess(width, high - low, 0.08, (low + high) / 2, 0.03, 0.08, "trim", "glass")
    return [plate(SIDE, borders, lip)] + parts


def windscreen(borders):
    """The cockpit's window ahead, as the inside's, in a dark frame, its glass
    leaning back: 6 cm in at the bottom, 30 cm at the top."""
    width, low, high = WINDOW
    cy = (low + high) / 2
    near, far = 0.06, 0.30

    def depth(y):
        return near + (far - near) * (y - low) / (high - low)
    lip = outline(width + 0.08, high - low + 0.12, 0.14, 0.0, 0.0, cy)
    rim = outline(width, high - low, 0.08, 0.04, 0.0, cy)
    glass = [(x, y, depth(y)) for x, y, _ in outline(width, high - low, 0.08, 0.0, 0.0, cy)]
    lean = (far - near) / (high - low)
    return [plate(SIDE, borders, lip),
            Part(band(lip, rim), "machinery", toward_axis(width, high - low, 0.08, 0.0, cy, 1.0)),
            Part(band(rim, glass), "machinery", toward_axis(width, high - low, 0.08, 0.0, cy)),
            Part([_clean(glass)], "glass", flat(unit((0.0, lean, -1.0))))]


def door(borders):
    """A grey door, 5 cm in, in a dark frame, as wide and as high as the
    inside's; split down the middle. Its bottom is a sill just above the
    face's lower border: the floor is at the cell's bottom, where the hull is
    rounded when nothing is below."""
    width, top = DOOR
    bottom = skin.face(SIDE[0], SIDE[1], borders)[0][0][1] + 0.06
    cy = (bottom + top) / 2
    lip, parts = recess(width, top - bottom, 0.05, cy, 0.02, 0.05, "machinery", "trim")
    split = [(-0.01, bottom, 0.045), (-0.01, top, 0.045), (0.01, top, 0.045), (0.01, bottom, 0.045)]
    return [plate(SIDE, borders, lip)] + parts + [Part([split], "machinery", flat(OUT))]


# The engine's nozzle: from its throat, deep in the cell, to its mouth, just
# inside the exhaust face; the exhaust's opening is 1.6 m across.
EXHAUST = 0.8         # m, the opening's radius
MOUTH = (0.76, 0.1)   # m: the nozzle's radius at its mouth, and the mouth's depth in the face
THROAT = (0.3, 1.0)   # m: the same at its throat


def exhaust(borders):
    """An open nozzle: a dark collar inside the opening, down to the nozzle's
    mouth (the engine core), and the glow at its throat."""
    lip = circle(EXHAUST + 0.03)
    rim = circle(EXHAUST, 0.03)
    collar = circle(EXHAUST, MOUTH[1])
    return [plate(SIDE, borders, lip, ROUND),
            Part(band(lip, rim), "hull", toward_axis(0, 0, 0, out=1.0)),
            Part(band(rim, collar), "machinery", toward_axis(0, 0, 0)),
            Part(band(collar, circle(MOUTH[0], MOUTH[1])), "machinery", flat(OUT)),
            Part([_clean(circle(THROAT[0] + 0.02, THROAT[1]))], "glow", flat(OUT))]


# The cannon: its barrel turns about a pivot 0.4 m ahead of the cell's middle
# (core/turret.gd: up to 45 degrees any way), in a ball mount there.
PIVOT = 0.4     # m ahead of the cell's middle
BARREL = 0.6    # m from the pivot to the barrel's mouth
BALL = 0.3      # m, the mount's radius
PORT = (0.6, HALF - PIVOT - 0.1)  # m: the port's opening radius, and its well's depth


def port(borders):
    """The cannon's opening: a dark ring standing 4 cm out, and a round well,
    the cannon's mount coming through its back. Wide enough for the barrel
    turned 45 degrees any way: its mouth is then 0.42 m off the axis, 0.18 m
    inside the face, the edge of its tip 0.5 m off."""
    r, depth = PORT
    return [plate(SIDE, borders, circle(r + 0.06), ROUND),
            Part(band(circle(r + 0.06), circle(r + 0.04, -0.04)), "machinery",
                 lambda p: unit((*away_from_axis(p)[:2], -0.5))),
            Part(band(circle(r + 0.04, -0.04), circle(r, -0.04)), "machinery", flat(OUT)),
            Part(band(circle(r, -0.04), circle(r, depth)), "machinery", toward_axis(0, 0, 0)),
            Part(band(circle(r, depth), circle(BALL - 0.04, depth)), "machinery", flat(OUT))]  # under the ball's flat faces, with no gap


def vent(borders):
    """A thruster's vent, as wide and high as today's panel (half the face's
    width, 0.3 of its half height each way): dark slats with the glow behind."""
    w, h = SIDE[0] * 0.5, SIDE[1] * 0.3
    lip, parts = recess(w, h, 0.05, 0.0, 0.02, 0.12, "machinery", "glow")
    slats = []
    for y in (-0.22, 0.0, 0.22):
        a, b, near, far = y - 0.05, y + 0.05, 0.03, 0.09
        slats.append(Part([[(-w / 2, a, near), (-w / 2, b, near), (w / 2, b, near), (w / 2, a, near)]],
                "machinery", flat(OUT)))
        slats.append(Part([[(-w / 2, b, near), (-w / 2, b, far), (w / 2, b, far), (w / 2, b, near)]],
                "machinery", flat((0.0, 1.0, 0.0))))
        slats.append(Part([[(-w / 2, a, near), (-w / 2, a, far), (w / 2, a, far), (w / 2, a, near)]],
                "machinery", flat((0.0, -1.0, 0.0))))
    return [plate(SIDE, borders, lip)] + parts + slats


# A tank's curve: set into the face within a flat rim, the deepest at its
# sides, coming up to the plate in its middle.
TANK = 0.78        # m from the face's middle to the curve's sides
TANK_DEPTH = 0.25  # m, at its sides
BANDS = (0.66, 0.74)  # m from the middle height: a dark band round the tank, up and down


def _tank_normal(p):
    """Out of the cap's dome: half an ellipsoid TANK across and TANK_DEPTH deep."""
    return unit((p[0] / TANK ** 2, p[1] / TANK ** 2, (p[2] - TANK_DEPTH) / TANK_DEPTH ** 2))


def shell(borders):
    """The side of an upright tank: a curve across the face, in light grey with
    two dark bands, in a dark well inside a flat rim."""
    high = SIDE[1] / 2 - skin.RADIUS - 0.07
    across = []
    for i in range(17):
        t = math.pi * (i / 16 - 0.5)
        across.append((TANK * math.sin(t), TANK_DEPTH * (1.0 - math.cos(t))))
    rows = [(-high, -BANDS[1], "trim"), (-BANDS[1], -BANDS[0], "machinery"), (-BANDS[0], BANDS[0], "trim"),
            (BANDS[0], BANDS[1], "machinery"), (BANDS[1], high, "trim")]

    def normal(p):  # the curve's along x only: it is upright
        return unit((p[0] / TANK ** 2, 0.0, (p[2] - TANK_DEPTH) / TANK_DEPTH ** 2))
    parts = [plate(SIDE, borders, outline(2 * TANK, 2 * high, 0.0))]
    for a, b, material in rows:
        polygons = [[(x0, a, z0), (x0, b, z0), (x1, b, z1), (x1, a, z1)]
                for (x0, z0), (x1, z1) in zip(across, across[1:])]
        parts.append(Part(polygons, material, normal))
    for y, facing in ((high, -1.0), (-high, 1.0)):
        polygons = [_clean([(x0, y, 0.0), (x1, y, 0.0), (x1, y, z1), (x0, y, z0)])
                for (x0, z0), (x1, z1) in zip(across, across[1:])]
        parts.append(Part([p for p in polygons if len(p) >= 3], "machinery", flat((0.0, facing, 0.0))))
    for x, facing in ((TANK, -1.0), (-TANK, 1.0)):
        parts.append(Part([[(x, -high, 0.0), (x, high, 0.0), (x, high, TANK_DEPTH), (x, -high, TANK_DEPTH)]],
                "machinery", flat((facing, 0.0, 0.0))))
    return parts


def shell_cap(borders):
    """The top or bottom of a tank: a round dome in a dark well, with a dark
    band, as on the sides."""
    rings = 8
    dome = []  # from the rim in to the middle
    for k in range(rings + 1):
        t = math.pi / 2 * (1.0 - k / rings)
        dome.append(circle(TANK * math.sin(t), TANK_DEPTH * (1.0 - math.cos(t))))
    parts = [plate(CAP, borders, circle(TANK), ROUND),
             Part(band(circle(TANK), circle(TANK, TANK_DEPTH)), "machinery", toward_axis(0, 0, 0))]
    for k in range(rings):
        parts.append(Part(band(dome[k], dome[k + 1]), "machinery" if k == 3 else "trim", _tank_normal))
    return parts


# --- the cores

def engine():
    """The nozzle, from its throat (behind the exhaust's glow) to its mouth
    (just inside the exhaust's collar): a bell of dull dark metal, seen from inside."""
    rings = 10
    length = THROAT[1] - MOUTH[1]

    def at(t):  # t from 0 at the throat to 1 at the mouth: radius, z
        return THROAT[0] + (MOUTH[0] - THROAT[0]) * t ** 1.6, HALF - THROAT[1] + length * t

    def normal(p):  # facing its axis and its mouth
        t = max(0.0, min(1.0, (p[2] - (HALF - THROAT[1])) / length))
        slope = 1.6 * (MOUTH[0] - THROAT[0]) * t ** 0.6 / length  # radius per metre along
        out = unit((p[0], p[1], 0.0))
        n = unit((-1.0, slope))
        return unit((out[0] * n[0], out[1] * n[0], n[1]))
    loops = [circle(*at(k / rings)) for k in range(rings + 1)]
    return [Part(sum((band(a, b) for a, b in zip(loops, loops[1:])), []), "nozzle", normal)]


def cannon():
    """The cannon's fixed mount: the front half of a grey ball about the pivot,
    coming through the back of the port's well. The barrel is a model of its
    own (cannon_barrel), which the game turns."""
    centre, rings = -PIVOT, 8
    ball = []  # from its front pole back to its middle
    for k in range(rings + 1):
        t = math.pi / 2 * k / rings
        ball.append(circle(BALL * math.sin(t), centre - BALL * math.cos(t), 4))
    return [Part(sum((band(a, b) for a, b in zip(ball, ball[1:])), []), "trim",
                lambda p: unit((p[0], p[1], p[2] - centre)))]


def cannon_barrel():
    """The barrel, its origin at the pivot, pointing -Z: from inside the ball
    (its back end hidden there whichever way it turns) to its mouth BARREL
    ahead, with a collar where it leaves the ball, a wider tip and a bore."""
    back, mouth = -0.1, -BARREL
    tip = mouth + 0.15
    barrel, collar, wide, bore = 0.075, 0.12, 0.1, 0.045
    near, far = -0.26, -0.34  # the collar, from inside the ball (0.13 m across there) to ahead of it
    return [Part(band(circle(collar, near, 4), circle(collar, far, 4)), "machinery", away_from_axis),
            Part(band(circle(collar, far, 4), circle(barrel, far, 4)), "machinery", flat(OUT)),
            Part(band(circle(barrel, back, 4), circle(barrel, tip, 4)), "machinery", away_from_axis),
            Part(band(circle(barrel, tip, 4), circle(wide, tip, 4)), "machinery", flat((0.0, 0.0, 1.0))),
            Part(band(circle(wide, tip, 4), circle(wide, mouth, 4)), "machinery", away_from_axis),
            Part(band(circle(wide, mouth, 4), circle(bore, mouth, 4)), "machinery", flat(OUT)),
            Part(band(circle(bore, mouth, 4), circle(bore, mouth + 0.06, 4)), "machinery", toward_axis(0, 0, 0)),
            Part([_clean(circle(bore, mouth + 0.06, 4))], "machinery", flat(OUT))]


# --- whole pieces of the hull

# An inside corner's fillet: how far along each edge it runs, from sharp at the
# corner to the edge's full rounding.
FILLET = 4 * skin.RADIUS
FILLET_STEPS = 8


def _fillet_radius(x):
    """The fillet's rounding at x along the edge: 0 at the corner, RADIUS at
    FILLET, reaching it level, so that it carries on into the edge smoothly."""
    return skin.RADIUS * math.sin(math.pi / 2 * min(1.0, x / FILLET))


def _fillet_normal(p):
    """Out of the fillet along +X (its faces out along +Y and +Z): flat on top
    and on the side, and between, the normal of the circle of radius r(x)
    about (y, z) = (-r, -r), leaning towards +X as r grows."""
    x, y, z = p
    r = max(_fillet_radius(x), 1e-4)
    slope = skin.RADIUS * math.pi / (2 * FILLET) * math.cos(math.pi / 2 * min(1.0, x / FILLET))
    if x >= FILLET:
        slope = 0.0
    if z < -r - 1e-6:
        return (0.0, 1.0, 0.0)
    if y < -r - 1e-6:
        return (0.0, 0.0, 1.0)
    # The surface (y + r)^2 + (z + r)^2 = r^2, r a function of x: its gradient.
    return unit((slope * ((y + r) + (z + r) - r), y + r, z + r))


def inside_corner():
    """Fills the notch where two rounded edges end against a cell, at right
    angles: the edge along +X (faces out along +Y, +Z) and the one along +Z
    (out along +Y, +X), from the corner at the origin. Each edge's rounding
    narrows from RADIUS to nothing on its way to the corner, so that it meets
    the cell's square corner there; the same both ways (X and Z swapped)."""
    r = skin.RADIUS
    arm = []  # along +X: from the top at z = -RADIUS round to the side at y = -RADIUS
    for k in range(FILLET_STEPS + 1):
        x = FILLET * k / FILLET_STEPS
        f = _fillet_radius(x)
        section = [(x, 0.0, -r)]
        for i in range(skin.STEPS + 1):
            a = math.pi / 2 * i / skin.STEPS
            section.append((x, -f + f * math.cos(a), -f + f * math.sin(a)))
        arm.append(section + [(x, -r, 0.0)])
    polygons = sum((band(a, b)[:-1] for a, b in zip(arm, arm[1:])), [])  # the last joins the ends: not a surface
    swap = lambda p: (p[2], p[1], p[0])
    return [Part(polygons, "hull", _fillet_normal),
            Part([[swap(p) for p in polygon] for polygon in polygons], "hull",
                 lambda p: swap(_fillet_normal(swap(p))))]


# The nose: a whole cell, tapering from the cell behind's section, at its back,
# to a rounded tip low ahead.
NOSE_TIP = -0.45     # m: the tip's height, from the cell's middle
NOSE_ROWS = 20       # sections from its back to its tip, closer together towards it
NOSE_CAP = 0.97      # of the way to the tip: from there on a trim cap


def _nose_section(u):
    """The nose's section u of the way from its back (0) to its tip (1): its
    half width, top, bottom and corners' radius. Each comes in level from the
    back (no kink with the cell behind) and closes round at the tip (as a
    quarter ellipse); the top falls sooner than the sides and the bottom."""
    def close(power):
        return math.sqrt(max(0.0, 1.0 - u ** power))
    half_width = SIDE[0] / 2 * close(1.4)
    top = NOSE_TIP + (SIDE[1] / 2 - NOSE_TIP) * close(1.4)
    bottom = NOSE_TIP - (SIDE[1] / 2 + NOSE_TIP) * close(2.6)
    smallest = min(half_width, (top - bottom) / 2)
    ease = u * u * (3.0 - 2.0 * u)
    radius = min(smallest, skin.RADIUS + (smallest - skin.RADIUS) * ease)
    return half_width, top, bottom, radius


def _nose_points(u):
    """Section u's outline, as outline() (so as many points as the cell
    behind's rounded section), and the angle of each point round its corner."""
    half_width, top, bottom, radius = _nose_section(u)
    z = HALF - 2 * HALF * u
    points = outline(2 * half_width, top - bottom, radius, z, 0.0, (top + bottom) / 2)
    angles = [math.pi / 2 * (k + i / skin.STEPS) for k in range(4) for i in range(skin.STEPS + 1)]
    return points, angles


def nose():
    """A cell's whole outside, as a nose: at its back the cell behind's
    section exactly (2 m by 2.6 m, its long edges rounded by RADIUS), then
    tapering forward to a rounded tip, a trim cap on it."""
    us = [math.sin(math.pi / 2 * k / NOSE_ROWS) for k in range(NOSE_ROWS)]  # it curves most near the tip
    us.insert(next(i for i, u in enumerate(us) if u > NOSE_CAP), NOSE_CAP)
    rows = [_nose_points(u)[0] for u in us]
    tip = (0.0, NOSE_TIP, -HALF)
    normals = {}
    for u, points in zip(us, rows):
        later, earlier = _nose_points(min(1.0, u + 1e-4))[0], _nose_points(max(0.0, u - 1e-4))[0]
        for p, a, b, angle in zip(points, earlier, later, _nose_points(u)[1]):
            along = [q - s for q, s in zip(b, a)]  # towards the tip
            round_ = (-math.sin(angle), math.cos(angle), 0.0)  # anticlockwise round the section
            n = unit((along[1] * round_[2] - along[2] * round_[1], along[2] * round_[0] - along[0] * round_[2],
                    along[0] * round_[1] - along[1] * round_[0]))
            normals[tuple(round(v, 6) for v in p)] = n
    normals[tuple(round(v, 6) for v in tip)] = (0.0, 0.0, -1.0)

    def normal(p):
        found = normals.get(tuple(round(v, 6) for v in p))
        return found if found else unit((p[0], p[1] - NOSE_TIP * 0.5, p[2] - 0.6))  # for which way a polygon faces
    rows.append([tip] * len(rows[0]))
    cap = us.index(NOSE_CAP)
    bands = [band(a, b) for a, b in zip(rows, rows[1:])]
    return [Part(sum(bands[:cap], []), "hull", normal), Part(sum(bands[cap:], []), "trim", normal)]


FACES = {"window": window, "door": door, "windscreen": windscreen, "exhaust": exhaust, "port": port,
        "vent": vent, "shell": shell, "shell_cap": shell_cap}


def all_pieces():
    """Every special face and core: name -> (parts, the glow's colour or None).
    The names are those of ShipHull.other_models()."""
    pieces = {"engine": (engine(), None), "cannon": (cannon(), None), "cannon_barrel": (cannon_barrel(), None),
            "inside_corner": (inside_corner(), None), "nose": (nose(), None)}
    for kind, build in FACES.items():
        for n in range(16):
            borders = "".join("1" if n & (8 >> bit) else "0" for bit in range(4))
            pieces["%s_%s" % (kind, borders)] = (build(borders), GLOW.get(kind))
    return pieces


# --- Blender

def make(name, parts, scene, glow=None):
    """A mesh object of the parts in Godot's axes, a material each. Each
    polygon is turned to face the way its part's normal says, and each point
    takes that normal: smooth within a part, a crease between parts."""
    vertices, normals, faces, materials, index, names = [], [], [], [], {}, []
    for number, part in enumerate(parts):
        if part.material not in names:
            names.append(part.material)
        for polygon in part.polygons:
            middle = [sum(p[i] for p in polygon) / len(polygon) for i in range(3)]
            want = part.normal_of(middle)
            if sum(a * b for a, b in zip(skin._normal(polygon), want)) < 0.0:
                polygon = polygon[::-1]
            face_indices = []
            for p in polygon:
                key = (number,) + tuple(round(v, 6) for v in p)
                if key not in index:
                    index[key] = len(vertices)
                    vertices.append(skin.to_blender(p))
                    normals.append(skin.to_blender(part.normal_of(p)))
                face_indices.append(index[key])
            faces.append(face_indices)
            materials.append(names.index(part.material))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.polygons.foreach_set("use_smooth", [True] * len(faces))
    mesh.polygons.foreach_set("material_index", materials)
    mesh.normals_split_custom_set_from_vertices(normals)
    for material in names:
        if material == "glow":
            mesh.materials.append(skin.material("glow", glow, 0.5, 0.0, glow=3.0))
        else:
            mesh.materials.append(skin.material(material, *MATERIALS[material]))
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    return obj


def export(out=skin.OUT, pieces=None):
    """Makes and exports pieces (name -> (parts, the glow's colour or None)),
    every special face and core by default, in a background Blender only (as
    skin.export)."""
    if not bpy.app.background:
        raise RuntimeError("run in the background: blender --background --factory-startup --python <script>")
    os.makedirs(out, exist_ok=True)
    scene = bpy.context.scene
    made = []
    for name, (parts, glow) in (pieces or all_pieces()).items():
        obj = make(name, parts, scene, glow)
        for other in scene.objects:
            other.select_set(other == obj)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + ".glb"), export_format="GLB",
                use_selection=True, export_yup=True, export_apply=True)
        mesh = obj.data
        bpy.data.objects.remove(obj)
        bpy.data.meshes.remove(mesh)
        made.append(name)
    return made


if __name__ == "__main__":
    print("made %d pieces" % len(export()))
