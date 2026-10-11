"""Shared helpers for the procedural Blender asset build."""
import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TEX_DIR = os.path.join(ROOT, "assets", "textures")
MODEL_DIR = os.path.join(ROOT, "assets", "models")


# --- scene ------------------------------------------------------------------

def reset_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.armatures, bpy.data.actions, bpy.data.curves):
        for block in list(coll):
            if block.users == 0:
                coll.remove(block)


def scene():
    return bpy.context.scene


def new_collection(name):
    coll = bpy.data.collections.new(name)
    scene().collection.children.link(coll)
    return coll


def link(obj, coll=None):
    (coll or scene().collection).objects.link(obj)
    return obj


def mesh_object(name, verts, faces, coll=None, uvs=None, smooth=False):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
    me.update()
    if uvs is not None:
        layer = me.uv_layers.new(name="UVMap")
        i = 0
        for poly in me.polygons:
            for li in poly.loop_indices:
                layer.data[li].uv = uvs[i]
                i += 1
    obj = bpy.data.objects.new(name, me)
    link(obj, coll)
    set_smooth(obj, smooth)
    return obj


def set_smooth(obj, smooth=True):
    for p in obj.data.polygons:
        p.use_smooth = smooth


def realize(obj):
    """Applies all modifiers by replacing the mesh with the evaluated one."""
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=True, depsgraph=dg)
    old = obj.data
    obj.modifiers.clear()
    obj.data = me
    if old.users == 0:
        bpy.data.meshes.remove(old)
    return obj


def apply_transform(obj):
    # matrix_basis is always current (matrix_world only updates after a
    # depsgraph evaluation). Assets are built without parents.
    obj.data.transform(obj.matrix_basis)
    obj.matrix_basis = Matrix.Identity(4)


def join(objs, name):
    """Joins meshes (materials are merged) into the first object."""
    objs = [o for o in objs if o is not None]
    for o in objs:
        apply_transform(o)
        # Same UV layer name everywhere, or join() splits UVs across layers.
        if len(o.data.uv_layers) == 0:
            o.data.uv_layers.new(name="UVMap")
        o.data.uv_layers[0].name = "UVMap"
    target = objs[0]
    if len(objs) > 1:
        with bpy.context.temp_override(active_object=target, selected_editable_objects=objs, selected_objects=objs):
            bpy.ops.object.join()
    target.name = name
    target.data.name = name
    return target


# --- materials --------------------------------------------------------------

def _principled(mat):
    if hasattr(mat, "use_nodes"):
        try:
            mat.use_nodes = True
        except Exception:
            pass
    for n in mat.node_tree.nodes:
        if n.type == "BSDF_PRINCIPLED":
            return n
    return mat.node_tree.nodes.new("ShaderNodeBsdfPrincipled")


def lib_mat(name, texture=None, alpha=False, color=(1, 1, 1, 1)):
    """Material shared with the game. Names starting with `lib_` are replaced
    in Godot by the textured materials in scripts/world/asset_lib.gd; the
    texture here is only for previewing in Blender."""
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    bsdf = _principled(mat)
    bsdf.inputs["Base Color"].default_value = color
    if texture:
        path = os.path.join(TEX_DIR, texture + ".png")
        img = bpy.data.images.load(path, check_existing=True)
        tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
        tex.image = img
        mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        if alpha:
            mat.node_tree.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
            if hasattr(mat, "blend_method"):
                mat.blend_method = "CLIP"
    return mat


def color_mat(name, color, roughness=0.6, metallic=0.0, emission=0.0):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    bsdf = _principled(mat)
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission > 0:
        bsdf.inputs["Emission Color"].default_value = (*color, 1)
        bsdf.inputs["Emission Strength"].default_value = emission
    return mat


def set_mat(obj, mat):
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    return obj


# --- UVs --------------------------------------------------------------------

def box_uv(obj, scale=1.0, offset=(0.0, 0.0)):
    """Box projection in object space; `scale` metres per texture tile."""
    me = obj.data
    if len(me.uv_layers) == 0:
        me.uv_layers.new(name="UVMap")
    me.uv_layers[0].name = "UVMap"
    bm = bmesh.new()
    bm.from_mesh(me)
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            c = loop.vert.co
            if az >= ax and az >= ay:
                u, v = c.x, c.y
            elif ax >= ay:
                u, v = c.y, c.z
            else:
                u, v = c.x, c.z
            loop[uv].uv = (u / scale + offset[0], v / scale + offset[1])
    bm.to_mesh(me)
    bm.free()


# --- geometry builders ------------------------------------------------------

def skin_object(name, verts, edges, radii, subdiv=1, coll=None, root=0, decimate=1.0):
    """Organic tube network (trees, limbs) using the Skin modifier."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [tuple(e) for e in edges], [])
    obj = bpy.data.objects.new(name, me)
    link(obj, coll)
    obj.modifiers.new("Skin", "SKIN")
    if len(me.skin_vertices) == 0:
        me.skin_vertices.new()
    data = me.skin_vertices[0].data
    for i, r in enumerate(radii):
        rx, ry = (r, r) if not isinstance(r, (tuple, list)) else r
        data[i].radius = (rx, ry)
        data[i].use_root = i == root
    if subdiv > 0:
        sub = obj.modifiers.new("Subsurf", "SUBSURF")
        sub.levels = subdiv
        sub.render_levels = subdiv
    if decimate < 1.0:
        dec = obj.modifiers.new("Decimate", "DECIMATE")
        dec.ratio = decimate
    realize(obj)
    set_smooth(obj, True)
    return obj


def tube(name, points, radii, sides=8, coll=None, v_scale=1.0, cap=True):
    """Tube along points with proper cylindrical UVs (u around, v along)."""
    verts, faces, uvs = [], [], []
    n = len(points)
    up = Vector((0, 0, 1))
    frames = []
    for i, p in enumerate(points):
        p = Vector(p)
        if i == 0:
            t = Vector(points[1]) - p
        elif i == n - 1:
            t = p - Vector(points[i - 1])
        else:
            t = Vector(points[i + 1]) - Vector(points[i - 1])
        t.normalize()
        ref = up if abs(t.dot(up)) < 0.95 else Vector((1, 0, 0))
        side = t.cross(ref).normalized()
        nrm = side.cross(t).normalized()
        frames.append((p, side, nrm))
    length = [0.0]
    for i in range(1, n):
        length.append(length[-1] + (Vector(points[i]) - Vector(points[i - 1])).length)
    for i, (p, side, nrm) in enumerate(frames):
        for s in range(sides + 1):
            a = 2 * math.pi * s / sides
            verts.append(p + (side * math.cos(a) + nrm * math.sin(a)) * radii[i])
    for i in range(n - 1):
        for s in range(sides):
            a = i * (sides + 1) + s
            b = a + sides + 1
            faces.append((a, a + 1, b + 1, b))
            uvs += [(s / sides, length[i] * v_scale), ((s + 1) / sides, length[i] * v_scale),
                    ((s + 1) / sides, length[i + 1] * v_scale), (s / sides, length[i + 1] * v_scale)]
    if cap:
        for idx, i in ((0, 0), (1, n - 1)):
            ring = [i * (sides + 1) + s for s in range(sides)]
            faces.append(tuple(reversed(ring)) if idx == 0 else tuple(ring))
            p, side, nrm = frames[i]
            for s in (reversed(range(sides)) if idx == 0 else range(sides)):
                a = 2 * math.pi * s / sides
                uvs.append((0.5 + 0.5 * math.cos(a), 0.5 + 0.5 * math.sin(a)))
    obj = mesh_object(name, verts, faces, coll, uvs, smooth=True)
    return obj


def card(name, center, size, rot, coll=None, uv_rect=(0, 0, 1, 1)):
    """Single alpha-cut quad (leaves)."""
    w, h = size
    m = Matrix.Translation(center) @ rot.to_matrix().to_4x4()
    corners = [(-w / 2, 0, -h / 2), (w / 2, 0, -h / 2), (w / 2, 0, h / 2), (-w / 2, 0, h / 2)]
    verts = [m @ Vector(c) for c in corners]
    u0, v0, u1, v1 = uv_rect
    uvs = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
    return mesh_object(name, verts, [(0, 1, 2, 3)], coll, uvs)


def strip(name, base, direction, length, width, droop, segments=8, coll=None, fold=0.15, twist=0.0):
    """Curved frond strip (palm leaves, ferns). UV: u along length, v across."""
    d = Vector(direction).normalized()
    side = d.cross(Vector((0, 0, 1)))
    if side.length < 1e-4:
        side = Vector((1, 0, 0))
    side.normalize()
    verts, faces, uvs = [], [], []
    for i in range(segments + 1):
        t = i / segments
        p = Vector(base) + d * (t * length) + Vector((0, 0, -droop * (t ** 2) * length))
        p += Vector((0, 0, math.sin(t * math.pi) * length * 0.12))
        s = side * math.cos(twist * t) + Vector((0, 0, 1)) * math.sin(twist * t)
        for j, k in enumerate((-1, 0, 1)):
            q = p + s * (k * width / 2)
            if k == 0:
                q += Vector((0, 0, fold * width))
            verts.append(q)
    for i in range(segments):
        for j in range(2):
            a = i * 3 + j
            faces.append((a, a + 1, a + 4, a + 3))
            u0, u1 = i / segments, (i + 1) / segments
            v0, v1 = j / 2, (j + 1) / 2
            uvs += [(u0, v0), (u0, v1), (u1, v1), (u1, v0)]
    return mesh_object(name, verts, faces, coll, uvs, smooth=True)


def displace(obj, amount, scale, seed=0, flatten_below=None):
    """Noise displacement along the vertex normals."""
    me = obj.data
    off = Vector((seed * 13.1, seed * 7.7, seed * 3.3))
    for v in me.vertices:
        n = noise.fractal(v.co * scale + off, 0.6, 2.0, 4)
        v.co += v.normal * n * amount
        if flatten_below is not None and v.co.z < flatten_below:
            v.co.z = flatten_below
    me.update()


def bevel(obj, width=0.01, segments=2):
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    realize(obj)
    return obj


def cube(name, size, loc=(0, 0, 0), coll=None, bevel_w=0.0):
    sx, sy, sz = (v / 2 for v in size)
    verts = [(-sx, -sy, -sz), (sx, -sy, -sz), (sx, sy, -sz), (-sx, sy, -sz),
             (-sx, -sy, sz), (sx, -sy, sz), (sx, sy, sz), (-sx, sy, sz)]
    faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    obj = mesh_object(name, verts, faces, coll)
    obj.location = loc
    if bevel_w > 0:
        bevel(obj, bevel_w, 2)
    return obj


def ico(name, radius=1.0, subdiv=3, coll=None):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=radius)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    link(obj, coll)
    set_smooth(obj, True)
    return obj


def uv_sphere(name, radius=1.0, segs=16, rings=10, coll=None):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=radius)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    link(obj, coll)
    set_smooth(obj, True)
    return obj


def cylinder(name, radius, depth, sides=16, coll=None, loc=(0, 0, 0), r2=None):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=radius, radius2=radius if r2 is None else r2, depth=depth)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    link(obj, coll)
    obj.location = loc
    return obj


def torus(name, major, minor, maj_segs=24, min_segs=8, coll=None):
    verts, faces = [], []
    for i in range(maj_segs):
        a = 2 * math.pi * i / maj_segs
        c = Vector((math.cos(a) * major, math.sin(a) * major, 0))
        out = Vector((math.cos(a), math.sin(a), 0))
        for j in range(min_segs):
            b = 2 * math.pi * j / min_segs
            verts.append(c + out * math.cos(b) * minor + Vector((0, 0, math.sin(b) * minor)))
    for i in range(maj_segs):
        for j in range(min_segs):
            a = i * min_segs + j
            b = ((i + 1) % maj_segs) * min_segs + j
            c2 = ((i + 1) % maj_segs) * min_segs + (j + 1) % min_segs
            d = i * min_segs + (j + 1) % min_segs
            faces.append((a, b, c2, d))
    obj = mesh_object(name, verts, faces, coll, smooth=True)
    return obj


# --- export -----------------------------------------------------------------

def export_glb(objs, filename, animations=False):
    os.makedirs(MODEL_DIR, exist_ok=True)
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    path = os.path.join(MODEL_DIR, filename + ".glb")
    kwargs = dict(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_image_format="NONE",
        export_animations=animations,
        export_skins=animations,
    )
    if animations:
        kwargs["export_animation_mode"] = "ACTIONS"
    bpy.ops.export_scene.gltf(**kwargs)
    for o in objs:
        o.select_set(False)
    tris = sum(len(p.vertices) - 2 for o in objs if o.type == "MESH" for p in o.data.polygons)
    print(f"  exported {filename}.glb  (~{tris} tris)")
    return path


def rng(seed):
    return random.Random(seed)
