# The ship hull's plain skin: every face, edge and corner piece the game asks
# for (docs/systems/ship_builder.md, "The outside from pieces"), made from
# numbers and exported as .glb to godot/assets/models/ship/.
#
# Run in a background Blender (5.x), from the repository's root:
#   blender --background --factory-startup --python art/blender/ship/skin.py
#
# Coordinates here are Godot's (+Y up, -Z forward), in metres, in each piece's
# own frame; to_blender() turns them into Blender's (+Z up) just before the
# mesh is made, and the glTF exporter turns them back.
import math
import os

import bpy

CELL = (2.0, 2.6, 2.0)  # m, as ShipDesign.CELL: as wide as long, so CELL[0] serves both
RADIUS = 0.15           # m: every rounded edge, corner and border
STEPS = 6               # segments in a quarter circle
HULL = (0xe4 / 255, 0xe2 / 255, 0xdc / 255)  # off-white panels (docs/art.md)
ROUGHNESS = 0.55

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "godot", "assets", "models", "ship")


def to_blender(p):
    x, y, z = p
    return (x, -z, y)


# --- the pieces, as lists of polygons (each a list of points), outer side out

def face(width, height, borders):
    """A flat face, its middle at the origin, out along -Z. borders: four
    digits for +Y, +X, -Y, -X: 1 stops short by RADIUS for an edge piece."""
    top, right, bottom, left = (int(c) for c in borders)
    x0 = -width / 2 + (RADIUS if left else 0.0)
    x1 = width / 2 - (RADIUS if right else 0.0)
    y0 = -height / 2 + (RADIUS if bottom else 0.0)
    y1 = height / 2 - (RADIUS if top else 0.0)
    return [[(x0, y0, 0.0), (x0, y1, 0.0), (x1, y1, 0.0), (x1, y0, 0.0)]]


def _arc(i):
    """Point i of the edge's quarter circle, in X and Z: from the +X face to the
    +Z face, about the line (-RADIUS, -RADIUS)."""
    a = math.pi / 2 * i / STEPS
    return (-RADIUS + RADIUS * math.cos(a), -RADIUS + RADIUS * math.sin(a))


def edge(length, ends):
    """A rounded edge along Y, its middle at the origin, the faces it joins out
    along +X and +Z. ends: at -Y then +Y, c (a corner piece there: stop short),
    n (carries on), i (against a cell: closed)."""
    y0 = -length / 2 + (RADIUS if ends[0] == "c" else 0.0)
    y1 = length / 2 - (RADIUS if ends[1] == "c" else 0.0)
    polygons = []
    for i in range(STEPS):
        (ax, az), (bx, bz) = _arc(i), _arc(i + 1)
        polygons.append([(ax, y0, az), (ax, y1, az), (bx, y1, bz), (bx, y0, bz)])
    # A closed end: what the rounding left out, between the arc and the
    # block's square corner, filled flat where the cell beside it stands. It is
    # seen from the rounded-off side, so it faces back along the edge.
    for y, end in ((y0, ends[0]), (y1, ends[1])):
        if end == "i":
            arc = [(_arc(i)[0], y, _arc(i)[1]) for i in range(STEPS + 1)]
            polygons.append(Facing(arc + [(0.0, y, 0.0)], (0.0, 2.0 * y, 0.0)))
    return polygons


class Facing(list):
    """A polygon that faces away from its own point, not the piece's inside."""
    def __init__(self, points, away_from):
        super().__init__(points)
        self.away_from = away_from


def corner():
    """A rounded corner at the origin, its three faces out along +X, +Y, +Z:
    an eighth of a sphere about (-RADIUS, -RADIUS, -RADIUS)."""
    c = -RADIUS

    def point(lat, lon):  # lat from +Y, lon from +X towards +Z
        a, b = math.pi / 2 * lat / STEPS, math.pi / 2 * lon / STEPS
        return (c + RADIUS * math.sin(a) * math.cos(b), c + RADIUS * math.cos(a),
                c + RADIUS * math.sin(a) * math.sin(b))
    polygons = []
    for lat in range(STEPS):
        for lon in range(STEPS):
            quad = [point(lat, lon), point(lat + 1, lon), point(lat + 1, lon + 1), point(lat, lon + 1)]
            if lat == 0:
                quad = [quad[0], quad[1], quad[2]]  # at the pole
            polygons.append(quad)
    return polygons


# --- Blender

def material(name, colour, roughness, metallic, glow=0.0):
    """A one-sided material of a flat colour (sRGB, 0 to 1), made or reset;
    glow: how bright it shines by itself in Blender (the game sets its own)."""
    material = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    material.use_nodes = True
    material.use_backface_culling = True  # one-sided: only the outside is ever seen
    shader = material.node_tree.nodes.get("Principled BSDF")
    linear = (*[c ** 2.2 for c in colour], 1.0)  # sRGB to linear
    shader.inputs["Base Color"].default_value = linear
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    if glow > 0.0:
        shader.inputs["Emission Color"].default_value = linear
        shader.inputs["Emission Strength"].default_value = glow
    return material


def _material():
    return material("hull", HULL, ROUGHNESS, 0.1)


def _normal(polygon):
    """A flat polygon's normal, by its winding, from all its points (Newell's
    method): right for polygons that are not convex, as a closed edge end."""
    n = [0.0, 0.0, 0.0]
    for k in range(len(polygon)):
        p, q = polygon[k], polygon[(k + 1) % len(polygon)]
        n[0] += (p[1] - q[1]) * (p[2] + q[2])
        n[1] += (p[2] - q[2]) * (p[0] + q[0])
        n[2] += (p[0] - q[0]) * (p[1] + q[1])
    length = math.sqrt(sum(c * c for c in n)) or 1.0
    return [c / length for c in n]


def _outward(polygon, inside):
    """The polygon turned so that its normal points away from inside."""
    n = _normal(polygon)
    middle = [sum(p[i] for p in polygon) / len(polygon) for i in range(3)]
    out = [middle[i] - inside[i] for i in range(3)]
    return polygon if sum(n[i] * out[i] for i in range(3)) >= 0.0 else polygon[::-1]


def make(name, polygons, inside, scene, normal_of):
    """A mesh object from polygons in Godot's axes; inside: a point inside the
    block, for which way each polygon faces; normal_of(point): the surface's
    true normal there, so that pieces meet without a seam in the shading. A
    Facing polygon (a closed end) keeps points and a flat normal of its own."""
    vertices, normals, faces, index = [], [], [], {}
    for number, polygon in enumerate(polygons):
        own = isinstance(polygon, Facing)
        points = _outward(polygon, polygon.away_from if own else inside)
        flat = _normal(points)
        face_indices = []
        for p in points:
            key = tuple(round(v, 6) for v in p) + ((number,) if own else ())
            if key not in index:
                index[key] = len(vertices)
                vertices.append(to_blender(p))
                normals.append(to_blender(flat if own else normal_of(p)))
            face_indices.append(index[key])
        faces.append(face_indices)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.polygons.foreach_set("use_smooth", [True] * len(faces))
    mesh.normals_split_custom_set_from_vertices(normals)
    mesh.materials.append(_material())
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    return obj


def all_pieces():
    """Every plain skin piece: name -> (polygons, a point inside, normal_of)."""
    c = -RADIUS

    def unit(v):
        length = math.sqrt(sum(x * x for x in v)) or 1.0
        return [x / length for x in v]
    flat = lambda p: (0.0, 0.0, -1.0)  # a face: straight out
    round_edge = lambda p: unit((p[0] - c, 0.0, p[2] - c))  # away from the edge's axis
    round_corner = lambda p: unit((p[0] - c, p[1] - c, p[2] - c))  # away from the sphere's middle
    pieces = {"corner": (corner(), (-1.0, -1.0, -1.0), round_corner)}
    for n in range(16):
        borders = "".join("1" if n & (8 >> bit) else "0" for bit in range(4))
        pieces["side_" + borders] = (face(CELL[0], CELL[1], borders), (0.0, 0.0, 1.0), flat)
        pieces["cap_" + borders] = (face(CELL[0], CELL[2], borders), (0.0, 0.0, 1.0), flat)
    for kind, length in (("edge_upright", CELL[1]), ("edge_flat", CELL[0])):
        for first in "cni":
            for second in "cni":
                ends = first + second
                pieces["%s_%s" % (kind, ends)] = (edge(length, ends), (-1.0, 0.0, -1.0), round_edge)
    return pieces


def export(out=OUT):
    """Makes and exports every piece. In a background Blender only (exporting
    from a scene not on screen can crash a Blender with a window): it works in
    the scene there, and takes out what it made."""
    if not bpy.app.background:
        raise RuntimeError("run in the background: blender --background --factory-startup --python skin.py")
    os.makedirs(out, exist_ok=True)
    scene = bpy.context.scene
    made = []
    for name, (polygons, inside, normal_of) in all_pieces().items():
        obj = make(name, polygons, inside, scene, normal_of)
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
