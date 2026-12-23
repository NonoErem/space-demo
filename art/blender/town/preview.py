# Puts sample buildings together from the exported kit, as the game does, and
# renders each from the front and to the left, with a person for scale.
# The pieces' places come from the game (godot/tools/town_pieces.gd).
#
# From the repository's root (Godot's paths are from godot/, hence ../):
#   godot --headless --path godot --script res://tools/town_pieces.gd -- ../town.json
#   blender --background --factory-startup --python art/blender/town/preview.py -- town.json art/previews/building
# It writes <out>_<kind>.png for each kind, and <out>_row.png with them all.
# It clears the scene it runs in, so it runs in a background Blender only.
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
MODELS = os.path.normpath(os.path.join(HERE, "..", "..", "..", "godot", "assets", "models", "town"))
# Godot's axes (+Y up) to Blender's (+Z up).
TO_BLENDER = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
PAINTED = ("wall", "roof", "cloth")  # materials that take the building's colour


def _mesh(name, cache):
    if name not in cache:
        bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, name + ".glb"))
        imported = [obj for obj in bpy.context.selected_objects if obj.type == "MESH"]
        cache[name] = imported[0].data
        for obj in bpy.context.selected_objects:
            bpy.data.objects.remove(obj)
    return cache[name]


def _painted(mesh, colour, cache):
    """The mesh with its wall and roof materials in that colour (#rrggbb)."""
    if not colour:
        return mesh
    key = (mesh.name, colour)
    if key not in cache:
        copy = mesh.copy()
        linear = tuple((int(colour[i:i + 2], 16) / 255) ** 2.2 for i in (1, 3, 5)) + (1.0,)
        for slot, mat in enumerate(copy.materials):
            if mat.name.split(".")[0] in PAINTED:
                painted = mat.copy()
                painted.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = linear
                copy.materials[slot] = painted
        cache[key] = copy
    return cache[key]


def build(pieces):
    scene = bpy.context.scene
    for obj in list(scene.objects):
        bpy.data.objects.remove(obj)
    meshes, painted = {}, {}
    kinds = {}
    for piece in pieces:
        mesh = _painted(_mesh(piece["model"], meshes), piece["colour"], painted)
        b, o = piece["basis"], piece["origin"]
        at = Matrix(((b[0], b[3], b[6], o[0]), (b[1], b[4], b[7], o[1]), (b[2], b[5], b[8], o[2]), (0, 0, 0, 1)))
        obj = bpy.data.objects.new(piece["model"], mesh)
        obj.matrix_world = TO_BLENDER @ at @ TO_BLENDER.inverted()
        scene.collection.objects.link(obj)
        kinds.setdefault(piece["kind"], []).append(obj)
    return kinds


def _box(objects):
    points = [obj.matrix_world @ Vector(c) for obj in objects for c in obj.bound_box]
    low = Vector((min(p.x for p in points), min(p.y for p in points), min(p.z for p in points)))
    high = Vector((max(p.x for p in points), max(p.y for p in points), max(p.z for p in points)))
    return low, high


def ground_and_person(scene, low, high):
    """A green ground under everything, and a person 1.8 m tall in front."""
    size = max(high.x - low.x, high.y - low.y) + 200
    bpy.ops.mesh.primitive_plane_add(size=size, location=((low.x + high.x) / 2, (low.y + high.y) / 2, -0.01))
    ground = bpy.context.active_object
    green = bpy.data.materials.new("ground")
    green.use_nodes = True
    green.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.08, 0.2, 0.06, 1)
    ground.data.materials.append(green)
    return ground


def person(scene, at):
    bpy.ops.mesh.primitive_cylinder_add(radius=0.25, depth=1.8, location=(at.x, at.y, 0.9), vertices=12)
    body = bpy.context.active_object
    coat = bpy.data.materials.new("coat")
    coat.use_nodes = True
    coat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.8, 0.25, 0.01, 1)
    body.data.materials.append(coat)
    return body


def lights_and_camera(scene):
    for name, energy, angles in (("sun", 3.5, (50, 10, -35)), ("fill", 0.8, (60, 0, 150))):
        light = bpy.data.objects.new(name, bpy.data.lights.new(name, "SUN"))
        light.data.energy = energy
        light.data.angle = math.radians(5)
        light.rotation_euler = tuple(math.radians(a) for a in angles)
        scene.collection.objects.link(light)
    world = bpy.data.worlds.new("sky")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.45, 0.6, 0.85, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
    scene.world = world
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.data.lens = 35
    camera.data.clip_end = 2000
    scene.collection.objects.link(camera)
    scene.camera = camera
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = 1280, 800
    scene.view_settings.view_transform = "Standard"
    return camera


def shoot(scene, camera, low, high, out, distance=1.0):
    middle = (low + high) / 2
    size = (high - low).length
    # The front is Godot's +Z, Blender's -Y: from ahead, to the left and a little up.
    way = Vector((-0.55, -1.0, 0.32)).normalized()
    camera.location = middle + way * size * 1.5 * distance
    camera.rotation_euler = (middle - camera.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = out
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    if not bpy.app.background:
        raise RuntimeError("run in the background: it clears the scene (see the top of preview.py)")
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(args) != 2:
        sys.exit("usage: blender --background --factory-startup --python preview.py -- <town.json> <out prefix>")
    with open(args[0]) as file:
        kinds = build(json.load(file)["pieces"])
    out = os.path.abspath(args[1])
    os.makedirs(os.path.dirname(out), exist_ok=True)
    scene = bpy.context.scene
    everything = [obj for objs in kinds.values() for obj in objs]
    low, high = _box(everything)
    ground_and_person(scene, low, high)
    camera = lights_and_camera(scene)
    for kind, objects in kinds.items():
        k_low, k_high = _box(objects)
        body = person(scene, Vector((k_low.x - 1.0, k_low.y - 3.0, 0.0)))
        for obj in everything:
            obj.hide_render = obj not in objects
        shoot(scene, camera, k_low, k_high, "%s_%s.png" % (out, kind))
        bpy.data.objects.remove(body)
    for obj in everything:
        obj.hide_render = False
    if len(kinds) > 1:
        shoot(scene, camera, low, high, "%s_row.png" % out, 0.7)
