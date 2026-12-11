# A sheet of the special faces (special.py), one of each kind in a row with
# the cores behind their open faces, as the game puts them, rendered straight
# on, from an angle, and close up. Also checks that every special model keeps
# within its cell's block (docs/systems/ship_builder.md, Rules), and fails if not.
#
# From the repository's root, after special.py:
#   blender --background --factory-startup --python art/blender/ship/sheet.py -- art/previews/special
# It clears the scene it runs in, so it runs in a background Blender only.
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import preview  # noqa: E402  (beside this file)
import special  # noqa: E402

KINDS = list(special.FACES)
APART = 2.4  # m between faces in the row
OUT_BY = 0.05  # m a face may stand out of its block


def _load(name):
    bpy.ops.import_scene.gltf(filepath=os.path.join(preview.MODELS, name + ".glb"))
    meshes = [obj for obj in bpy.context.selected_objects if obj.type == "MESH"]
    if not meshes:
        raise RuntimeError("no mesh in %s.glb: run special.py first" % name)
    return meshes[0]


def check():
    """The special models that leave their block, in Godot's axes: a face may
    stand OUT_BY out of it, a core's barrel reach its face."""
    wrong = []
    for name in special.all_pieces():
        obj = _load(name)
        points = [(v.co.x, v.co.z, -v.co.y) for v in obj.data.vertices]  # Blender's axes to Godot's
        if name in ("engine", "cannon"):
            low = (-special.HALF, -special.SIDE[1] / 2, -special.HALF)
            high = (special.HALF, special.SIDE[1] / 2, special.HALF)
        else:
            size = special.CAP if name.startswith("shell_cap") else special.SIDE
            low = (-size[0] / 2, -size[1] / 2, -OUT_BY)
            high = (size[0] / 2, size[1] / 2, 2 * special.HALF)
        if any(p[i] < low[i] - 1e-4 or p[i] > high[i] + 1e-4 for p in points for i in range(3)):
            wrong.append(name)
        mesh = obj.data
        bpy.data.objects.remove(obj)
        bpy.data.meshes.remove(mesh)
    return wrong


def build(borders):
    """The row, along Blender's +X, the faces out along +Y."""
    for obj in list(bpy.context.scene.objects):
        bpy.data.objects.remove(obj)
    for i, kind in enumerate(KINDS):
        _load("%s_%s" % (kind, borders)).location = (i * APART, 0.0, 0.0)
        # A core's middle is a cell's (HALF in from the face): the engine's
        # exhaust is behind it, the cannon's port ahead.
        if kind == "exhaust":
            core = _load("engine")
            core.rotation_mode = "XYZ"  # the glTF importer leaves objects turned by quaternions
            core.rotation_euler = (0.0, 0.0, math.pi)
        elif kind == "port":
            core = _load("cannon")
        else:
            continue
        core.location = (i * APART, -special.HALF, 0.0)


def render(out):
    scene = bpy.context.scene
    camera = scene.camera
    middle = Vector(((len(KINDS) - 1) * APART / 2, 0.0, 0.0))
    scene.render.resolution_x, scene.render.resolution_y = 1600, 600
    for name, way, distance in (("straight", Vector((0.0, 1.0, 0.02)), 14.0),
            ("angled", Vector((-0.45, 0.8, 0.3)), 14.0)):
        camera.location = middle + way.normalized() * distance
        preview._look(camera, middle)
        scene.render.filepath = "%s_%s.png" % (out, name)
        bpy.ops.render.render(write_still=True)
    scene.render.resolution_x, scene.render.resolution_y = 1000, 700
    for kind, way in (("exhaust", (-0.6, 1.0, 0.3)), ("port", (0.7, 1.0, 0.4)), ("windscreen", (0.2, 1.0, -0.6)),
            ("shell", (-0.8, 1.0, 0.5))):
        target = Vector((KINDS.index(kind) * APART, 0.0, 0.0))
        camera.location = target + Vector(way).normalized() * 3.5
        preview._look(camera, target)
        scene.render.filepath = "%s_%s.png" % (out, kind)
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    if not bpy.app.background:
        raise RuntimeError("run in the background: it clears the scene (see the top of sheet.py)")
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(args) != 1:
        sys.exit("usage: blender --background --factory-startup --python sheet.py -- <out prefix>")
    wrong = check()
    if wrong:
        sys.exit("out of their blocks: %s" % ", ".join(wrong))
    print("all %d special models within their blocks" % len(special.all_pieces()))
    build("1111")
    preview.lights_and_camera()
    out = os.path.abspath(args[0])
    os.makedirs(os.path.dirname(out), exist_ok=True)
    render(out)
