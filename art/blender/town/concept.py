# Concept pictures for the buildings and infrastructure proposal: not game
# models, only a look to agree on. Two scenes, in metres, Blender's axes (+Z up):
# - "cradle": a street of Hamlet made modern prefab, with the services a
#   spaceport town needs (pad, fuel, power, water, a mast);
# - "airless": an outpost where the air cannot be breathed (Ember): sealed
#   domes and modules under regolith, tubes, radiators, solar, a far pad.
#
# From the repository's root:
#   blender --background --factory-startup --python art/blender/town/concept.py -- art/previews/concept
# It writes <out>_cradle.png and <out>_airless.png. It clears the scene it runs in.
import math
import sys

import bpy

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["concept"]
OUT = ARGS[0]


def lin(hex_colour):
    c = [int(hex_colour[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92 for v in c) + (1.0,)


MATERIALS = {}


def mat(name, colour, rough=0.8, metal=0.0, glow=0.0):
    if name in MATERIALS:
        return MATERIALS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = lin(colour)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    if glow:
        p.inputs["Emission Color"].default_value = lin(colour)
        p.inputs["Emission Strength"].default_value = glow
    MATERIALS[name] = m
    return m


def _finish(obj, material, bevel):
    obj.data.materials.append(material)
    if bevel:
        mod = obj.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 3
        mod.limit_method = "ANGLE"
    for poly in obj.data.polygons:
        poly.use_smooth = False
    return obj


def box(centre, size, material, bevel=0.0, rot=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=centre, rotation=(0, 0, rot))
    obj = bpy.context.active_object
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(obj, material, bevel)


def cyl(centre, radius, depth, material, rot=(0, 0, 0), verts=32, bevel=0.0, top=None):
    if top is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=centre, rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=radius, radius2=top, depth=depth, location=centre, rotation=rot)
    obj = bpy.context.active_object
    _finish(obj, material, bevel)
    for poly in obj.data.polygons:
        poly.use_smooth = len(poly.vertices) == 4
    return obj


def dome(centre, radius, material, squash=1.0):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=radius, location=centre)
    obj = bpy.context.active_object
    obj.scale = (1, 1, squash)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(material)
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATERIALS.clear()


def person(x, y, z, colour):
    cyl((x, y, z + 0.75), 0.22, 1.5, mat("person_" + colour, colour, 0.7))
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.15, location=(x, y, z + 1.65))
    bpy.context.active_object.data.materials.append(mat("person_" + colour, colour, 0.7))


def setup(sky, sun_angles, sun_energy, fill, camera, target, lens):
    scene = bpy.context.scene
    for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            scene.render.engine = engine
            break
        except TypeError:
            continue
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    world = bpy.data.worlds.new("sky")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = lin(sky)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = fill
    scene.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = sun_energy
    sun.data.angle = math.radians(1.0)
    sun.rotation_euler = tuple(math.radians(a) for a in sun_angles)
    scene.collection.objects.link(sun)
    cam = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    cam.data.lens = lens
    cam.data.clip_end = 3000
    scene.collection.objects.link(cam)
    scene.camera = cam
    from mathutils import Vector
    cam.location = Vector(camera)
    cam.rotation_euler = (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()


# ---------------------------------------------------------------- Cradle

WALL = "#e4e2dc"
WALL2 = "#d9cbb2"
GREY = "#a9a7a1"
DARK = "#2e3033"
ROOF = "#3a3d42"
GLASS = "#1c2530"
TRIM = "#e8800d"
CONCRETE = "#bdb9b0"
PLINTH = "#8e8a82"


def window(x, y, z, facing, width=1.6, height=1.5):
    """A window on a wall facing -y (facing=-1) or +y (1): a frame proud of the
    wall and glass set back, so it has depth."""
    d = 0.12 * facing
    box((x, y + d / 2, z), (width + 0.2, abs(d), height + 0.2), mat("frame", GREY, 0.5, 0.2))
    box((x, y + d, z), (width, 0.04, height), mat("glass", GLASS, 0.1, 0.0))


def prefab_house(x, y, w, d, wall, storeys=1):
    """A house of factory modules on a concrete plinth: seams every module,
    a low metal roof with solar panels, a deep door canopy, steps and a path."""
    plinth = 0.5
    h = 3.2 * storeys
    box((x, y, plinth / 2), (w + 0.4, d + 0.4, plinth), mat("plinth", PLINTH, 0.9))
    box((x, y, plinth + h / 2), (w, d, h), mat("wall_" + wall, wall, 0.85), bevel=0.25)
    # a darker band at the foot: splashes and dust
    box((x, y, plinth + 0.2), (w + 0.02, d + 0.02, 0.4), mat("foot", "#b8b2a6", 0.9), bevel=0.2)
    # module seams, every 3 m
    n = int(w // 3)
    for k in range(1, n + 1):
        sx = x - w / 2 + k * w / (n + 1)
        box((sx, y - d / 2 - 0.01, plinth + h / 2), (0.08, 0.04, h - 0.1), mat("seam", "#9d9a93", 0.7))
    # windows on the front (-y)
    for k in range(storeys):
        z = plinth + 1.55 + 3.2 * k
        for sx in (x - w / 2 + 1.8, x + w / 2 - 1.8) if k == 0 else (x - w / 4, x + w / 4):
            window(sx, y - d / 2, z, -1, width=2.2 if k == 0 else 1.6)
    # roof: low monopitch, overhanging, dark metal, with solar panels
    rise = 0.9
    roof = box((x, y + 0.3, plinth + h + rise / 2 + 0.1), (w + 1.2, d + 1.8, 0.25), mat("roof", ROOF, 0.6, 0.4), rot=0)
    roof.rotation_euler = (math.atan2(rise, d), 0, 0)
    box((x, y + 0.3, plinth + h + rise / 2), (w, d, rise), mat("wall_" + wall, wall, 0.85))
    panel = mat("solar", "#1a2236", 0.25, 0.5)
    for k in range(3):
        p = box((x - w / 3 + k * w / 3, y + 0.2, plinth + h + rise / 2 + 0.3), (w / 3 - 0.3, d - 0.4, 0.06), panel)
        p.rotation_euler = (math.atan2(rise, d), 0, 0)
    # door, canopy, steps, path to the street
    box((x, y - d / 2 - 0.05, plinth + 1.1), (1.2, 0.1, 2.2), mat("trim", TRIM, 0.6))
    box((x, y - d / 2 - 0.6, plinth + 2.55), (2.0, 1.2, 0.15), mat("trim", TRIM, 0.6), bevel=0.05)
    box((x, y - d / 2 - 0.5, plinth * 0.5), (1.8, 0.6, plinth), mat("plinth", PLINTH, 0.9))
    box((x, y - d / 2 - 0.95, plinth * 0.25), (1.8, 0.3, plinth * 0.5), mat("plinth", PLINTH, 0.9))
    path_len = y - d / 2 - 1.1 - 7.6
    box((x, 7.6 + path_len / 2, 0.06), (1.6, path_len, 0.1), mat("concrete", CONCRETE, 0.9))
    # a water butt and a heat pump at the side
    cyl((x + w / 2 + 0.6, y - d / 4, 0.6), 0.45, 1.2, mat("metal", GREY, 0.5, 0.4))
    box((x + w / 2 + 0.6, y + d / 4, 0.55), (0.7, 1.2, 1.1), mat("metal", GREY, 0.5, 0.4), bevel=0.05)


def flats(x, y, w, d, storeys):
    plinth = 0.6
    h = 3.3 * storeys
    box((x, y, plinth / 2), (w + 0.4, d + 0.4, plinth), mat("plinth", PLINTH, 0.9))
    box((x, y, plinth + h / 2), (w, d, h), mat("wall_" + WALL, WALL, 0.85), bevel=0.3)
    # a structural frame: columns and floor slabs proud of the panels
    for k in range(storeys + 1):
        box((x, y - d / 2 - 0.1, plinth + 3.3 * k), (w + 0.2, 0.3, 0.3), mat("frame_light", GREY, 0.6, 0.2))
    bays = int(w // 3.6)
    for k in range(bays + 1):
        box((x - w / 2 + k * w / bays, y - d / 2 - 0.1, plinth + h / 2), (0.35, 0.3, h), mat("frame_light", GREY, 0.6, 0.2))
    for s in range(storeys):
        for k in range(bays):
            cx = x - w / 2 + (k + 0.5) * w / bays
            if s == 0 and k == bays // 2:
                box((cx, y - d / 2 - 0.05, plinth + 1.15), (1.6, 0.1, 2.3), mat("glass", GLASS, 0.1))
                box((cx, y - d / 2 - 0.9, plinth + 2.8), (3.0, 1.8, 0.15), mat("trim", TRIM, 0.6))
                continue
            window(cx, y - d / 2 - 0.05, plinth + 1.6 + 3.3 * s, -1, width=2.4, height=1.7)
            if s > 0 and k % 2 == 0:
                # a balcony: slab and glass rail
                box((cx, y - d / 2 - 0.75, plinth + 3.3 * s + 0.1), (3.0, 1.3, 0.18), mat("frame_light", GREY, 0.6, 0.2))
                box((cx, y - d / 2 - 1.38, plinth + 3.3 * s + 0.65), (3.0, 0.04, 0.9), mat("rail", "#9fb4c4", 0.1, 0.0))
    top = plinth + h
    box((x, y, top + 0.45), (w + 0.1, d + 0.1, 0.9), mat("parapet", GREY, 0.7), bevel=0.05)
    # roof plant: stair house, air handlers, a mast, panels
    box((x - w / 4, y + d / 6, top + 1.4), (3.5, 4.0, 2.8), mat("wall_" + WALL, WALL, 0.85), bevel=0.1)
    for k in range(2):
        box((x + 1.5 + k * 2.8, y + d / 5, top + 0.9), (2.2, 1.6, 1.4), mat("metal", GREY, 0.5, 0.4), bevel=0.05)
        cyl((x + 1.5 + k * 2.8, y + d / 5, top + 1.65), 0.55, 0.1, mat("dark", DARK, 0.5, 0.6))
    cyl((x + w / 2 - 1.5, y + d / 2 - 1.5, top + 4.5), 0.08, 9.0, mat("metal", GREY, 0.5, 0.4), verts=8)
    cyl((x + w / 2 - 1.5, y + d / 2 - 1.5, top + 9.2), 0.18, 0.4, mat("beacon", "#ff4030", 0.5, glow=4.0), verts=12)
    panel = mat("solar", "#1a2236", 0.25, 0.5)
    for k in range(3):
        p = box((x + w / 4, y - d / 4 + k * 1.7, top + 0.8), (w / 2.5, 1.4, 0.06), panel)
        p.rotation_euler = (math.radians(20), 0, 0)


def lamp(x, y, facing):
    pole = mat("dark", DARK, 0.5, 0.6)
    cyl((x, y, 3.0), 0.08, 6.0, pole, verts=10)
    box((x, y + facing * 0.7, 6.0), (0.18, 1.5, 0.12), pole)
    box((x, y + facing * 1.3, 5.92), (0.35, 0.6, 0.06), mat("lamp", "#ffd9a0", 0.5, glow=3.0))


def cradle():
    clear()
    ground = box((0, 0, -0.5), (600, 600, 1.0), mat("grass", "#5f7f3c", 0.95))
    # the street: carriageway, kerbs, pavements, a service trench line
    box((0, 0, 0.02), (240, 10, 0.04), mat("road", "#3a3c40", 0.9))
    for k in range(-9, 10):
        box((k * 12, 0, 0.045), (4.0, 0.15, 0.01), mat("line", "#d8d4c8", 0.8))
    for side in (-1, 1):
        box((0, side * 5.1, 0.08), (240, 0.25, 0.16), mat("kerb", "#9a968e", 0.9))
        box((0, side * 6.4, 0.07), (240, 2.4, 0.14), mat("concrete", CONCRETE, 0.9))
        for k in range(-4, 5):
            lamp(k * 25 + 6, side * 5.6, -side)
    # utility cabinets and a buried line's markers
    for k in (-1, 1):
        box((k * 31, 7.9, 0.65), (1.0, 0.5, 1.3), mat("metal", GREY, 0.5, 0.4), bevel=0.04)
    # north: homes and flats
    prefab_house(-26, 14, 9.6, 8.0, WALL)
    prefab_house(-12, 15, 8.4, 9.0, WALL2, storeys=2)
    prefab_house(1, 14, 9.0, 8.0, "#c7b394")
    flats(22, 17, 18.0, 12.0, 4)
    for tx, ty in ((-19, 20), (-5.5, 22), (8, 20)):
        cyl((tx, ty, 1.5), 0.2, 3.0, mat("bark", "#6b5236", 0.9), verts=8)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=2.6, location=(tx, ty, 4.6))
        bpy.context.active_object.data.materials.append(mat("leaves", "#2f5a26", 0.9))
    # south: the spaceport's edge: the pad, its blast walls, fuel, a cargo yard
    pad = cyl((14, -42, 0.15), 18.0, 0.3, mat("pad", "#8e8c86", 0.85), verts=64)
    cyl((14, -42, 0.31), 15.0, 0.02, mat("trim", TRIM, 0.6), verts=64)
    cyl((14, -42, 0.32), 14.4, 0.02, mat("pad", "#8e8c86", 0.85), verts=64)
    box((14, -42, 0.33), (10, 1.0, 0.02), mat("line", "#d8d4c8", 0.8))
    box((14, -42, 0.33), (1.0, 10, 0.02), mat("line", "#d8d4c8", 0.8))
    for k in range(16):
        a = 2 * math.pi * k / 16
        cyl((14 + 18.6 * math.cos(a), -42 + 18.6 * math.sin(a), 0.4), 0.15, 0.8, mat("lamp", "#ffd9a0", 0.5, glow=3.0), verts=8)
    for k in range(7):
        a = math.radians(48 + k * 14)
        box((14 + 24 * math.cos(a), -42 + 24 * math.sin(a), 2.0), (6.0, 0.6, 4.0), mat("blast", "#a39f97", 0.9),
            bevel=0.1, rot=a + math.pi / 2)
    tank = mat("tank", "#e4e2dc", 0.5, 0.1)
    for k in range(3):
        cyl((-30 + k * 4.2, -32, 2.2), 1.7, 11.0, tank, rot=(math.radians(90), 0, 0), bevel=0.3)
        for s in (-3.5, 3.5):
            box((-30 + k * 4.2, -32 + s, 0.4), (2.6, 0.5, 0.8), mat("concrete", CONCRETE, 0.9))
    box((-26, -32, 0.1), (16, 16, 0.2), mat("concrete", CONCRETE, 0.9))
    box((-26, -40.2, 0.6), (16, 0.2, 1.2), mat("dark", DARK, 0.5, 0.6))  # bund wall
    # the fuel line to the pad on a low rack
    pipe = mat("pipe", "#c0bcb2", 0.4, 0.6)
    cyl((-11.5, -32, 1.4), 0.18, 13.0, pipe, rot=(0, math.radians(90), 0), verts=12)
    for k in range(4):
        box((-16 + k * 3.5, -32, 0.7), (0.15, 0.6, 1.4), mat("dark", DARK, 0.5, 0.6))
    for k, colour in enumerate(("#2f6fd6", "#e8800d", "#a9a7a1", "#5a7a8a", "#a9a7a1")):
        box((-14 + (k % 3) * 6.4, -64 - (k // 3) * 2.7, 1.3), (6.1, 2.45, 2.6), mat("box_" + colour, colour, 0.7, 0.3), bevel=0.04)
    # far: power yard (solar rows, a substation), water tank, comms mast
    for row in range(6):
        for k in range(5):
            p = box((-70 + k * 9, 40 + row * 6, 1.4), (8.4, 3.2, 0.08), mat("solar", "#1a2236", 0.25, 0.5))
            p.rotation_euler = (math.radians(25), 0, 0)
    box((-35, 50, 1.2), (5, 4, 2.4), mat("metal", GREY, 0.5, 0.4), bevel=0.05)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        cyl((48 + 3 * math.cos(a), 45 + 3 * math.sin(a), 5.0), 0.2, 10.0, mat("dark", DARK, 0.5, 0.6), verts=8)
    cyl((48, 45, 12.5), 5.0, 5.0, tank, bevel=0.2)
    dome((48, 45, 15.0), 5.0, tank, squash=0.25)
    cyl((70, 30, 17.5), 0.35, 35.0, mat("metal", GREY, 0.5, 0.4), verts=12, top=0.15)
    for k, h in enumerate((18, 25, 31)):
        d = dome((70 + 1.2, 30, h), 1.2, mat("dish", "#e4e2dc", 0.5), squash=0.35)
        d.rotation_euler = (0, math.radians(80), k * 2.0)
    cyl((70, 30, 35.4), 0.2, 0.4, mat("beacon", "#ff4030", 0.5, glow=4.0), verts=12)
    person(-26, 8.6, 0.14, TRIM)
    person(2.5, 6.8, 0.14, "#2f6fd6")
    person(6, -30, 0.3, TRIM)
    setup("#8fb3df", (55, 0, -35), 4.0, 0.9, (-70, -100, 42), (2, -4, 0), 28)
    bpy.context.scene.render.filepath = OUT + "_cradle.png"
    bpy.ops.render.render(write_still=True)


# ---------------------------------------------------------------- Airless

SAND = "#a8603a"
REGOLITH = "#8c5236"


def module(x, y, length, rot):
    """A habitat module: a pressure cylinder lying on saddles, under a
    regolith shell against radiation, with its end caps showing."""
    shell = mat("regolith", REGOLITH, 0.95)
    hull = mat("hull", "#e4e2dc", 0.5, 0.1)
    cyl((x, y, 2.6), 2.4, length, hull, rot=(math.radians(90), 0, rot), bevel=0.4)
    s = cyl((x, y, 1.6), 3.6, length - 1.0, shell, rot=(math.radians(90), 0, rot), verts=24)
    s.scale = (1.0, 1.0, 1.0)
    box((x, y, 0.4), (7.4, length - 1.0, 0.8), shell, rot=rot)


def airless():
    clear()
    box((0, 0, -0.5), (1200, 1200, 1.0), mat("sand", SAND, 0.95))
    shell = mat("regolith", REGOLITH, 0.95)
    hull = mat("hull", "#e4e2dc", 0.5, 0.1)
    glass = mat("glass", GLASS, 0.1)
    # the main dome: a pressure shell half under a berm, a band of windows
    dome((0, 0, 0), 13.0, hull, squash=0.75)
    cyl((0, 0, 2.5), 17.5, 5.0, shell, top=12.6, verts=64)
    band = cyl((0, 0, 6.6), 11.4, 1.0, glass, verts=64, top=10.5)
    # modules and tubes
    module(-30, -4, 18, math.radians(90))
    module(6, 30, 16, 0.0)
    tube = mat("tube", "#c9c6bf", 0.5, 0.2)
    rib = mat("rib", "#8e8c86", 0.5, 0.5)
    cyl((-17, -2, 2.4), 1.5, 10, tube, rot=(0, math.radians(90), 0))
    for k in range(4):
        cyl((-21 + k * 2.8, -2, 2.4), 1.7, 0.35, rib, rot=(0, math.radians(90), 0))
    cyl((3, 18, 2.4), 1.5, 9, tube, rot=(math.radians(90), 0, 0))
    for k in range(3):
        cyl((3, 15.5 + k * 2.8, 2.4), 1.7, 0.35, rib, rot=(math.radians(90), 0, 0))
    # the airlock, towards the pad, with its suit lamp
    box((9, -15, 1.9), (5, 5, 3.8), hull, bevel=0.4)
    box((9, -17.55, 1.3), (1.4, 0.1, 2.2), mat("trim", TRIM, 0.6))
    box((9, -17.6, 2.9), (0.5, 0.15, 0.2), mat("lamp", "#ffd9a0", 0.5, glow=5.0))
    box((9, -12, 2.4), (3, 3, 2.4), tube)
    # radiators: white fins edge-on to the sun, on a frame
    for k in range(6):
        box((-26 + k * 2.6, 22, 5.0), (0.08, 6.0, 7.0), mat("radiator", "#f0eee8", 0.3))
    box((-19.5, 22, 1.0), (16, 0.5, 0.5), mat("dark", DARK, 0.5, 0.6))
    # a solar field on trackers
    for row in range(5):
        for k in range(7):
            cyl((40 + k * 8, 8 + row * 9, 1.4), 0.12, 2.8, mat("dark", DARK, 0.5, 0.6), verts=8)
            p = box((40 + k * 8, 8 + row * 9, 2.9), (7.2, 4.0, 0.08), mat("solar", "#1a2236", 0.25, 0.5))
            p.rotation_euler = (math.radians(35), 0, 0)
    # a mast with dishes
    cyl((-12, 14, 9.0), 0.25, 18.0, mat("metal", GREY, 0.5, 0.4), verts=12)
    d = dome((-11, 14, 15.5), 1.5, mat("dish", "#e4e2dc", 0.5), squash=0.35)
    d.rotation_euler = (0, math.radians(70), math.radians(-30))
    # the pad, far off for its blast, behind a ring berm, a track to it
    cyl((40, -75, 0.15), 20.0, 0.3, mat("pad", "#8e8c86", 0.85), verts=64)
    cyl((40, -75, 0.31), 17.0, 0.02, mat("trim", TRIM, 0.6), verts=64)
    cyl((40, -75, 0.32), 16.4, 0.02, mat("pad", "#8e8c86", 0.85), verts=64)
    bpy.ops.mesh.primitive_torus_add(major_radius=29, minor_radius=3.2, location=(40, -75, 0.4))
    berm = bpy.context.active_object
    berm.scale = (1, 1, 0.8)
    berm.data.materials.append(shell)
    for k in range(12):
        a = 2 * math.pi * k / 12
        cyl((40 + 21 * math.cos(a), -75 + 21 * math.sin(a), 0.4), 0.15, 0.8, mat("lamp", "#ffd9a0", 0.5, glow=4.0), verts=8)
    track = mat("track", "#7a4428", 0.95)
    for side in (-1.2, 1.2):
        box((24.5 + side, -44, 0.02), (0.6, 56, 0.02), track, rot=math.radians(28))
    # a rover parked by the airlock
    box((16, -20, 1.3), (2.6, 5.0, 1.6), hull, bevel=0.3)
    box((16, -18, 1.9), (2.3, 1.2, 0.8), glass)
    for wx in (-1.4, 1.4):
        for wy in (-1.7, 1.7):
            cyl((16 + wx, -20 + wy, 0.5), 0.5, 0.4, mat("dark", DARK, 0.5, 0.6), rot=(0, math.radians(90), 0), verts=16)
    person(12, -19, 0.0, "#e4e2dc")
    person(13, -18.6, 0.0, TRIM)
    setup("#06070a", (68, 0, 40), 5.0, 0.15, (-62, -112, 38), (12, -32, 0), 24)
    bpy.context.scene.render.filepath = OUT + "_airless.png"
    bpy.ops.render.render(write_still=True)


cradle()
airless()
