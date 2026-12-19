# Puts a ship's hull together from the exported pieces, as the game does, and
# renders it from the front, from the back and close up, to check that the pieces meet.
# The pieces' places come from the game (godot/tools/hull_pieces.gd).
#
# From the repository's root (Godot's paths are from godot/, hence ../):
#   godot --headless --path godot --script res://tools/hull_pieces.gd -- res://data/ships/starter.json ../pieces.json
#   blender --background --factory-startup --python art/blender/ship/preview.py -- pieces.json art/previews/starter
# It clears the scene it runs in, so it runs in a background Blender only.
#
# A face with no model of its own is drawn plain, and a core with none left
# out, as in the game (godot/exterior.gd).
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
MODELS = os.path.normpath(os.path.join(HERE, "..", "..", "..", "godot", "assets", "models", "ship"))
# Godot's axes (+Y up) to Blender's (+Z up).
TO_BLENDER = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def _mesh(name, cache):
    if name not in cache:
        path = os.path.join(MODELS, name + ".glb")
        if not os.path.exists(path):
            cache[name] = None
        else:
            bpy.ops.import_scene.gltf(filepath=path)
            imported = [obj for obj in bpy.context.selected_objects if obj.type == "MESH"]
            if not imported:
                raise RuntimeError("no mesh in " + path)
            cache[name] = imported[0].data
            for obj in bpy.context.selected_objects:
                bpy.data.objects.remove(obj)
    return cache[name]


def build(pieces):
    scene = bpy.context.scene
    for obj in list(scene.objects):
        bpy.data.objects.remove(obj)
    cache = {}
    for piece in pieces:
        mesh = _mesh(piece["model"], cache)
        if mesh is None and piece["plain"]:
            mesh = _mesh(piece["plain"], cache)
        if mesh is None:
            continue
        b, o = piece["basis"], piece["origin"]
        at = Matrix(((b[0], b[3], b[6], o[0]), (b[1], b[4], b[7], o[1]), (b[2], b[5], b[8], o[2]), (0, 0, 0, 1)))
        obj = bpy.data.objects.new(piece["model"], mesh)
        obj.matrix_world = TO_BLENDER @ at @ TO_BLENDER.inverted()
        scene.collection.objects.link(obj)


def _look(camera, target):
    direction = target - camera.location
    camera.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def lights_and_camera():
    """A sun, a fill light, a grey sky and a camera, set to render; returns the camera."""
    scene = bpy.context.scene
    for name, energy, angles in (("sun", 3.0, (40, 10, -30)), ("fill", 1.0, (60, 0, 150))):
        light = bpy.data.objects.new(name, bpy.data.lights.new(name, "SUN"))
        light.data.energy = energy
        light.data.angle = math.radians(10)  # soft shadows
        light.rotation_euler = tuple(math.radians(a) for a in angles)
        scene.collection.objects.link(light)
    world = bpy.data.worlds.new("sky")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.35, 0.38, 0.42, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
    scene.world = world
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.data.lens = 40
    scene.collection.objects.link(camera)
    scene.camera = camera
    for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            scene.render.engine = engine
            break
        except TypeError:
            continue
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    return camera


def render(out):
    scene = bpy.context.scene
    points = [obj.matrix_world @ Vector(c) for obj in scene.objects for c in obj.bound_box]
    if not points:
        raise RuntimeError("no models found in %s: run skin.py first" % MODELS)
    low = Vector((min(p.x for p in points), min(p.y for p in points), min(p.z for p in points)))
    high = Vector((max(p.x for p in points), max(p.y for p in points), max(p.z for p in points)))
    middle, size = (low + high) / 2, (high - low).length
    camera = lights_and_camera()
    # Front is Blender's +Y (Godot's -Z): from ahead and to the left, then from behind and to the right.
    # The close view: a third of the way out, at the front left, nearer.
    near = Vector((low.x + (high.x - low.x) * 0.3, high.y - (high.y - low.y) * 0.3, high.z))
    for name, way, target, distance in (("front", Vector((-0.8, 1.0, 0.6)), middle, 1.3),
            ("back", Vector((0.9, -1.0, 0.5)), middle, 1.3), ("close", Vector((-0.6, 1.0, 0.9)), near, 0.35)):
        camera.location = target + way.normalized() * size * distance
        _look(camera, target)
        scene.render.filepath = "%s_%s.png" % (out, name)
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    if not bpy.app.background:
        raise RuntimeError("run in the background: it clears the scene (see the top of preview.py)")
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(args) != 2:
        sys.exit("usage: blender --background --factory-startup --python preview.py -- <pieces.json> <out prefix>")
    with open(args[0]) as file:
        build(json.load(file)["pieces"])
    os.makedirs(os.path.dirname(os.path.abspath(args[1])), exist_ok=True)
    render(os.path.abspath(args[1]))
