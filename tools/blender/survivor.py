"""The survivors: the two players in co-op, as the other one sees them.

A man of ordinary build (1.76 m) who has been on the island for weeks:
stubble, a worn jacket torn at the hem and the elbows, cargo trousers with
patched knees, laced boots, a backpack with a rolled bedroll and a coil of
rope. Two variants so you can tell each other apart in the dark:

  survivor_a  dark brown leather jacket, beanie, lighter skin
  survivor_b  olive canvas jacket, scarf, a dirty bandage on the left
              forearm, darker skin

Same 17-bone rig as the caveman (so the ragdoll limits fit), rigged and
animated in code. Faces -Y in Blender (+Z in Godot). The right hand holds
the flashlight in every movement animation, as in first person.

Animations: idle, walk, run, crouch_idle, crouch_walk, fall, climb,
downed (all looping), jump, land, interact, revive, get_up.
"""
import math
import random

import bmesh
import bpy
from mathutils import Euler, Quaternion, Vector

from common import (box_uv, color_mat, cube, cylinder, join, lib_mat, mesh_object, set_mat, skin_object, torus, tube, uv_sphere)

J = {
    "pelvis": (0, 0.0, 0.98),
    "spine": (0, 0.005, 1.14),
    "chest": (0, -0.005, 1.33),
    "neck": (0, 0.01, 1.51),
    "head": (0, 0.0, 1.6),
    "head_top": (0, -0.01, 1.8),
}
for s, x in (("L", 1), ("R", -1)):
    J["hip." + s] = (0.095 * x, 0.0, 0.94)
    J["knee." + s] = (0.1 * x, -0.015, 0.52)
    J["ankle." + s] = (0.1 * x, 0.02, 0.09)
    J["toe." + s] = (0.105 * x, -0.15, 0.02)
    J["shoulder." + s] = (0.185 * x, 0.01, 1.45)
    J["elbow." + s] = (0.255 * x, 0.03, 1.17)
    J["wrist." + s] = (0.3 * x, -0.0, 0.93)
    J["hand." + s] = (0.315 * x, -0.02, 0.82)

BONES = {
    "hips": ("pelvis", "spine", None),
    "spine": ("spine", "chest", "hips"),
    "chest": ("chest", "neck", "spine"),
    "neck": ("neck", "head", "chest"),
    "head": ("head", "head_top", "neck"),
}
for s in ("L", "R"):
    BONES["upperarm." + s] = ("shoulder." + s, "elbow." + s, "chest")
    BONES["forearm." + s] = ("elbow." + s, "wrist." + s, "upperarm." + s)
    BONES["hand." + s] = ("wrist." + s, "hand." + s, "forearm." + s)
    BONES["thigh." + s] = ("hip." + s, "knee." + s, "hips")
    BONES["shin." + s] = ("knee." + s, "ankle." + s, "thigh." + s)
    BONES["foot." + s] = ("ankle." + s, "toe." + s, "shin." + s)

VARIANTS = {
    "survivor_a": {"skin": "lib_human_skin_a", "jacket": "lib_jacket_leather", "hat": "beanie", "scarf": False, "bandage": False},
    "survivor_b": {"skin": "lib_human_skin_b", "jacket": "lib_jacket_olive", "hat": "hair", "scarf": True, "bandage": True},
}


def V(name):
    return Vector(J[name])


def L(a, b, t, off=(0, 0, 0)):
    return V(a).lerp(V(b), t) + Vector(off)


# --- body ---------------------------------------------------------------------

def _network():
    nodes, radii, edges = [], [], []

    def node(pos, r):
        nodes.append(tuple(pos))
        radii.append(r)
        return len(nodes) - 1

    def link(*ids):
        for a, b in zip(ids, ids[1:]):
            edges.append((a, b))

    return nodes, radii, edges, node, link


def body_mesh(coll, skin):
    """Torso, limbs, hands with fingers. Lean, not muscled: weeks of hunger."""
    nodes, radii, edges, node, link = _network()
    pelvis = node(V("pelvis") + Vector((0, 0.005, -0.02)), (0.15, 0.11))
    waist = node(L("pelvis", "spine", 0.7), (0.13, 0.095))
    ribs = node(V("spine") + Vector((0, 0, 0.06)), (0.15, 0.105))
    chest = node(V("chest") + Vector((0, 0.0, 0.0)), (0.17, 0.11))
    neck_base = node(L("chest", "neck", 0.65), 0.075)
    neck = node(V("neck") + Vector((0, 0.005, 0.03)), 0.055)
    link(pelvis, waist, ribs, chest, neck_base, neck)
    for s, x in (("L", 1), ("R", -1)):
        sh = node(V("shoulder." + s), 0.065)
        link(chest, sh)
        up = node(L("shoulder." + s, "elbow." + s, 0.45), 0.052)
        elbow = node(V("elbow." + s), 0.04)
        fore = node(L("elbow." + s, "wrist." + s, 0.3), 0.045)
        wrist = node(V("wrist." + s), 0.031)
        link(sh, up, elbow, fore, wrist)
        d = (V("hand." + s) - V("wrist." + s)).normalized()
        across = d.cross(Vector((0, 1, 0))).normalized()
        palm = node(L("wrist." + s, "hand." + s, 0.45), (0.036, 0.016))
        link(wrist, palm)
        knuckle = V("hand." + s)
        for k in range(4):
            off = (k - 1.5) * 0.019
            base = knuckle + across * off
            f1 = node(base, 0.0105)
            f2 = node(base + d * 0.04 + Vector((0, -0.008, 0)), 0.009)
            f3 = node(base + d * 0.07 + Vector((0, -0.02, 0)), 0.0075)
            link(palm, f1, f2, f3)
        t0 = node(L("wrist." + s, "hand." + s, 0.3) + Vector((0, -0.025, 0)), 0.012)
        t1 = node(L("wrist." + s, "hand." + s, 0.7) + Vector((0, -0.045, 0)), 0.009)
        link(wrist, t0, t1)
        hip = node(V("hip." + s), 0.095)
        link(pelvis, hip)
        thigh = node(L("hip." + s, "knee." + s, 0.4), 0.08)
        knee = node(V("knee." + s), 0.052)
        calf = node(L("knee." + s, "ankle." + s, 0.3, (0, 0.02, 0)), 0.055)
        ankle = node(V("ankle." + s), 0.035)
        link(hip, thigh, knee, calf, ankle)
        toe = node(V("toe." + s), 0.03)
        link(ankle, toe)
    # Under the clothes the body is a size smaller, so it never pokes
    # through the cloth (the hands, neck and face are what shows).
    shown = set(range(neck_base, neck + 1))
    for i, n in enumerate(nodes):
        if i in shown:
            continue
        p = Vector(n)
        near_hand = min((p - V("wrist.L")).length, (p - V("wrist.R")).length) < 0.13 and p.z < V("wrist.L").z + 0.02
        if not near_hand:
            r = radii[i]
            radii[i] = (r[0] * 0.84, r[1] * 0.84) if isinstance(r, tuple) else r * 0.84
    body = skin_object("sv_body", nodes, edges, radii, subdiv=2, coll=coll)
    box_uv(body, 0.4)
    return set_mat(body, skin)


def head_parts(coll, skin, variant):
    parts = []
    hc = V("head") + Vector((0, -0.015, 0.1))
    skull = uv_sphere("sv_head", 1.0, 28, 20, coll)
    for v in skull.data.vertices:
        x, y, z = v.co
        X, Y, Z = x * 0.077, y * 0.098, z * 0.115
        if z < -0.1:
            # Jaw: narrower towards the chin, the chin a little forward.
            k = (-z - 0.1) / 0.9
            X *= 1.0 - 0.35 * k
            if y < 0:
                Y -= 0.012 * k
        if y < -0.6 and abs(x) < 0.25 and -0.35 < z < 0.25:
            Y -= 0.004  # brow and cheekbones
        v.co = Vector((X, Y, Z))
    skull.data.update()
    skull.location = hc
    box_uv(skull, 0.3)
    parts.append(set_mat(skull, skin))
    # Nose: a small wedge.
    nose = uv_sphere("sv_nose", 1.0, 10, 8, coll)
    for v in nose.data.vertices:
        x, y, z = v.co
        v.co = Vector((x * 0.014, y * 0.02 - max(0.0, -z) * 0.006, z * 0.026))
    nose.data.update()
    nose.location = hc + Vector((0, -0.094, -0.012))
    parts.append(set_mat(nose, skin))
    # Ears.
    for sx in (-1, 1):
        ear = uv_sphere("sv_ear", 1.0, 10, 8, coll)
        for v in ear.data.vertices:
            x, y, z = v.co
            v.co = Vector((x * 0.009, y * 0.02, z * 0.03))
        ear.data.update()
        ear.location = hc + Vector((0.077 * sx, 0.005, 0.0))
        ear.rotation_euler = Euler((0, 0, -0.25 * sx))
        parts.append(set_mat(ear, skin))
    # Eyes: white, iris, set in under the brow.
    white = color_mat("sv_eye_white", (0.75, 0.72, 0.66), 0.25)
    iris = color_mat("sv_iris", (0.08, 0.05, 0.03), 0.2)
    brow = color_mat("sv_brow", (0.06, 0.045, 0.035), 0.9)
    for sx in (-1, 1):
        e = uv_sphere("sv_eye", 0.0115, 12, 8, coll)
        e.location = hc + Vector((0.031 * sx, -0.083, 0.018))
        parts.append(set_mat(e, white))
        ir = uv_sphere("sv_iris", 0.006, 10, 6, coll)
        ir.location = hc + Vector((0.031 * sx, -0.093, 0.018))
        parts.append(set_mat(ir, iris))
        b = cube("sv_brow", (0.03, 0.008, 0.006), tuple(hc + Vector((0.032 * sx, -0.091, 0.038))), coll)
        b.rotation_euler = Euler((0, 0.12 * sx, 0))
        parts.append(set_mat(b, brow))
    # Mouth: a dark line of lips.
    lips = cube("sv_lips", (0.034, 0.008, 0.006), tuple(hc + Vector((0, -0.088, -0.05))), coll)
    parts.append(set_mat(lips, color_mat("sv_lips", (0.22, 0.12, 0.1), 0.6)))
    # Stubble: a dark rough shell over the jaw and upper lip.
    stub = uv_sphere("sv_stubble", 1.0, 24, 16, coll)
    keep = []
    for v in stub.data.vertices:
        x, y, z = v.co
        keep.append(z < -0.42 and y < 0.3)
        X, Y, Z = x * 0.079, y * 0.1, z * 0.117
        if z < -0.1:
            k = (-z - 0.1) / 0.9
            X *= 1.0 - 0.35 * k
            if y < 0:
                Y -= 0.012 * k
        v.co = Vector((X, Y, Z))
    stub.data.update()
    _keep_verts(stub, keep)
    stub.location = hc
    parts.append(set_mat(stub, color_mat("sv_stubble", (0.04, 0.032, 0.026), 1.0)))
    if variant["hat"] == "beanie":
        cap = uv_sphere("sv_beanie", 1.0, 24, 14, coll)
        keep = []
        for v in cap.data.vertices:
            x, y, z = v.co
            keep.append(z > -0.05 or (y > 0.2 and z > -0.35))
            v.co = Vector((x * 0.086, y * 0.106, z * 0.112 + 0.012))
        cap.data.update()
        _keep_verts(cap, keep)
        cap.location = hc + Vector((0, 0.004, 0.012))
        box_uv(cap, 0.15)
        parts.append(set_mat(cap, lib_mat("lib_wool", None, color=(0.08, 0.08, 0.075, 1))))
        rim = torus("sv_beanie_rim", 0.085, 0.012, 24, 6, coll)
        rim.scale = (1.0, 1.2, 1.0)
        rim.location = hc + Vector((0, 0.004, 0.022))
        rim.rotation_euler = Euler((-0.12, 0, 0))
        parts.append(set_mat(rim, lib_mat("lib_wool")))
    else:
        hair = uv_sphere("sv_hair", 1.0, 24, 14, coll)
        keep = []
        for v in hair.data.vertices:
            x, y, z = v.co
            keep.append(z > 0.05 or (y > 0.1 and z > -0.5))
            v.co = Vector((x * 0.081, y * 0.102, z * 0.12 + 0.006))
        hair.data.update()
        _keep_verts(hair, keep)
        hair.location = hc
        parts.append(set_mat(hair, color_mat("sv_hair", (0.035, 0.024, 0.016), 0.7)))
    return parts


def _keep_verts(obj, keep):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not keep[v.index]], context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def _tear(obj, should_go, seed):
    """Rips the cloth: deletes the faces `should_go(center, rnd)` picks."""
    rnd = random.Random(seed)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    gone = [f for f in bm.faces if should_go(obj.matrix_world @ f.calc_center_median(), rnd)]
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


# --- clothes ---------------------------------------------------------------------

def jacket(coll, mat, seed):
    nodes, radii, edges, node, link = _network()
    hem = node(V("pelvis") + Vector((0, 0.008, -0.15)), (0.182, 0.137))
    waist = node(L("pelvis", "spine", 0.7), (0.165, 0.125))
    ribs = node(V("spine") + Vector((0, 0, 0.06)), (0.18, 0.13))
    chest = node(V("chest"), (0.198, 0.135))
    collar = node(L("chest", "neck", 0.75), 0.082)
    link(hem, waist, ribs, chest, collar)
    for s, x in (("L", 1), ("R", -1)):
        sh = node(V("shoulder." + s), 0.082)
        link(chest, sh)
        up = node(L("shoulder." + s, "elbow." + s, 0.45), 0.068)
        elbow = node(V("elbow." + s), 0.058)
        fore = node(L("elbow." + s, "wrist." + s, 0.45), 0.058)
        cuff = node(L("elbow." + s, "wrist." + s, 0.88), 0.048)
        link(sh, up, elbow, fore, cuff)
    jk = skin_object("sv_jacket", nodes, edges, radii, subdiv=2, coll=coll)
    hem_z = V("pelvis").z - 0.17
    elbows = [V("elbow.L"), V("elbow.R")]

    def rip(c, rnd):
        # Open cuffs and neck, a ragged hem, worn-through holes at the elbows.
        if c.z < hem_z + 0.03 + 0.035 * math.sin(c.x * 41.0) + 0.02 * rnd.random():
            return True
        if c.z > V("neck").z - 0.02:
            return True
        for s, w in (("L", V("wrist.L")), ("R", V("wrist.R"))):
            if (c - w).length < 0.065:
                return True
        for e in elbows:
            if (c - (e + Vector((0, 0.04, 0)))).length < 0.028 + 0.01 * rnd.random() and c.y > e.y:
                return True
        return False
    _tear(jk, rip, seed)
    box_uv(jk, 0.35)
    set_mat(jk, mat)
    parts = [jk]
    # Turned-up collar.
    col = torus("sv_collar", 0.078, 0.018, 20, 6, coll)
    col.scale = (1.05, 1.2, 1.0)
    col.location = L("chest", "neck", 0.8) + Vector((0, 0.008, 0))
    col.rotation_euler = Euler((0.25, 0, 0))
    parts.append(set_mat(col, mat))
    # Chest pockets with flaps.
    for x in (-0.085, 0.085):
        p = cube("sv_pocket", (0.075, 0.012, 0.085), (x, -0.135, 1.3), coll)
        parts.append(set_mat(p, mat))
    return parts


def trousers(coll, mat, patch, seed):
    nodes, radii, edges, node, link = _network()
    top = node(V("pelvis") + Vector((0, 0.005, 0.1)), (0.15, 0.11))
    belt = node(V("pelvis") + Vector((0, 0.005, 0.02)), (0.158, 0.118))
    seat = node(V("pelvis") + Vector((0, 0.01, -0.06)), (0.16, 0.12))
    link(top, belt, seat)
    for s, x in (("L", 1), ("R", -1)):
        hip = node(V("hip." + s) + Vector((0, 0, -0.03)), 0.105)
        link(seat, hip)
        thigh = node(L("hip." + s, "knee." + s, 0.45), 0.092)
        knee = node(V("knee." + s), 0.07)
        calf = node(L("knee." + s, "ankle." + s, 0.35, (0, 0.02, 0)), 0.068)
        low = node(L("knee." + s, "ankle." + s, 0.82), 0.06)
        link(hip, thigh, knee, calf, low)
    tr = skin_object("sv_trousers", nodes, edges, radii, subdiv=2, coll=coll)

    def rip(c, rnd):
        if c.z > V("pelvis").z + 0.06:
            return True
        return c.z < V("ankle.L").z + 0.05
    _tear(tr, rip, seed)
    box_uv(tr, 0.35)
    set_mat(tr, mat)
    parts = [tr]
    for s, x in (("L", 1), ("R", -1)):
        # Cargo pocket on the thigh, a patch sewn over each knee.
        pk = cube("sv_cargo", (0.02, 0.1, 0.13), tuple(L("hip." + s, "knee." + s, 0.5) + Vector((0.088 * x, 0, 0))), coll)
        parts.append(set_mat(pk, mat))
        kp = cube("sv_kneepatch", (0.085, 0.012, 0.095), tuple(V("knee." + s) + Vector((0, -0.07, 0.01))), coll)
        parts.append(set_mat(kp, patch))
    belt_r = torus("sv_belt", 0.155, 0.012, 24, 5, coll)
    belt_r.scale = (1.0, 0.76, 1.0)
    belt_r.location = V("pelvis") + Vector((0, 0.005, 0.02))
    parts.append(set_mat(belt_r, lib_mat("lib_boot")))
    return parts


def boots(coll, mat):
    parts = []
    for s, x in (("L", 1), ("R", -1)):
        nodes, radii, edges, node, link = _network()
        top = node(V("ankle." + s) + Vector((0, 0.005, 0.15)), 0.062)
        ankle = node(V("ankle." + s) + Vector((0, 0.005, 0.0)), 0.056)
        heel = node(V("ankle." + s) + Vector((0, 0.04, -0.05)), 0.046)
        ball = node(L("ankle." + s, "toe." + s, 0.65, (0, 0, -0.04)), (0.05, 0.038))
        toe = node(V("toe." + s) + Vector((0, -0.02, -0.005)), (0.045, 0.03))
        link(top, ankle, heel)
        link(ankle, ball, toe)
        b = skin_object("sv_boot", nodes, edges, radii, subdiv=2, coll=coll)
        for v in b.data.vertices:
            if v.co.z < 0.005:
                v.co.z = 0.005  # flat sole
        b.data.update()
        box_uv(b, 0.2)
        parts.append(set_mat(b, mat))
    return parts


def backpack(coll, canvas, strap):
    parts = []
    pack = cube("sv_pack", (0.3, 0.16, 0.42), (0, 0.17, 1.24), coll, bevel_w=0.035)
    box_uv(pack, 0.3)
    parts.append(set_mat(pack, canvas))
    flap = cube("sv_flap", (0.31, 0.12, 0.13), (0, 0.155, 1.42), coll, bevel_w=0.02)
    parts.append(set_mat(flap, canvas))
    side = cube("sv_side_pocket", (0.05, 0.12, 0.18), (0.17, 0.17, 1.17), coll, bevel_w=0.015)
    parts.append(set_mat(side, canvas))
    # Bedroll strapped on top, rope coiled on the side.
    roll = cylinder("sv_bedroll", 0.065, 0.42, 14, coll, (0, 0.18, 1.52))
    roll.rotation_euler = Euler((0, math.pi / 2, 0))
    box_uv(roll, 0.2)
    parts.append(set_mat(roll, lib_mat("lib_wool")))
    for x in (-0.13, 0.13):
        band = torus("sv_roll_strap", 0.068, 0.006, 14, 4, coll)
        band.location = (x, 0.18, 1.52)
        band.rotation_euler = Euler((0, math.pi / 2, 0))
        parts.append(set_mat(band, strap))
    rope = torus("sv_rope", 0.07, 0.014, 20, 6, coll)
    rope.location = (-0.17, 0.17, 1.2)
    rope.rotation_euler = Euler((0, math.pi / 2, 0))
    parts.append(set_mat(rope, lib_mat("lib_rope")))
    # Shoulder straps over the chest.
    for s, x in (("L", 1), ("R", -1)):
        pts = [(0.1 * x, 0.12, 1.44), (0.11 * x, 0.0, 1.5), (0.11 * x, -0.13, 1.42), (0.11 * x, -0.14, 1.25), (0.11 * x, 0.06, 1.08)]
        st = tube("sv_strap", pts, [0.017] * 5, 6, coll)
        parts.append(set_mat(st, lib_mat("lib_canvas_patch")))
    return parts


def extras(coll, variant):
    parts = []
    if variant["scarf"]:
        sc = torus("sv_scarf", 0.07, 0.03, 20, 8, coll)
        sc.scale = (1.05, 1.15, 0.9)
        sc.location = L("chest", "neck", 0.95) + Vector((0, 0.005, 0.01))
        sc.rotation_euler = Euler((0.2, 0, 0))
        box_uv(sc, 0.15)
        parts.append(set_mat(sc, lib_mat("lib_scarf")))
        tail = tube("sv_scarf_tail", [(0.05, -0.08, 1.52), (0.07, -0.13, 1.4), (0.08, -0.135, 1.27)], [0.028, 0.026, 0.022], 6, coll)
        tail.scale = (1.0, 0.5, 1.0)
        parts.append(set_mat(tail, lib_mat("lib_scarf")))
    if variant["bandage"]:
        a, b = V("elbow.L"), V("wrist.L")
        band = tube("sv_bandage", [tuple(a.lerp(b, 0.45)), tuple(a.lerp(b, 0.62))], [0.064, 0.06], 12, coll)
        parts.append(set_mat(band, lib_mat("lib_bandage")))
    return parts


def flashlight(coll):
    """In the right hand (rigid to it): a dented steel torch."""
    w, h = V("wrist.R"), V("hand.R")
    d = (h - w).normalized()
    grip = h + d * -0.02 + Vector((0, -0.02, 0))
    # At rest it hangs along the hand (pointing down): with the arm raised
    # in front of him it points where he walks.
    body = cylinder("sv_torch", 0.017, 0.2, 12, coll, tuple(grip + Vector((0, 0, -0.04))))
    head = cylinder("sv_torch_head", 0.026, 0.05, 12, coll, tuple(grip + Vector((0, 0, -0.15))))
    lens = cylinder("sv_torch_lens", 0.022, 0.004, 12, coll, tuple(grip + Vector((0, 0, -0.177))))
    steel = color_mat("steel", (0.45, 0.46, 0.48), 0.35, 0.9)
    return [set_mat(body, color_mat("torch_metal", (0.12, 0.12, 0.13), 0.35, 0.8)), set_mat(head, steel),
            set_mat(lens, color_mat("sv_torch_lens", (1.0, 0.95, 0.8), 0.1, emission=2.0))]


# --- rig ------------------------------------------------------------------------

def make_armature(coll, name):
    data = bpy.data.armatures.new(name + "_rig")
    arm = bpy.data.objects.new(name + "_rig", data)
    coll.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for bname, (h, t, parent) in BONES.items():
        eb = data.edit_bones.new(bname)
        eb.head = V(h)
        eb.tail = V(t)
        eb.roll = 0.0
    for bname, (h, t, parent) in BONES.items():
        if parent:
            data.edit_bones[bname].parent = data.edit_bones[parent]
            data.edit_bones[bname].use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    arm.select_set(False)
    return arm


def _seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a + ab * t)).length


def auto_weights(obj, bones=None, power=4.0, keep=2):
    bones = bones or list(BONES)
    segs = {b: (V(BONES[b][0]), V(BONES[b][1])) for b in bones}
    groups = {b: obj.vertex_groups.get(b) or obj.vertex_groups.new(name=b) for b in bones}
    for v in obj.data.vertices:
        p = obj.matrix_basis @ v.co
        d = sorted(((_seg_dist(p, *segs[b]), b) for b in bones))[:keep]
        ws = [(1.0 / (dist ** power + 1e-6), b) for dist, b in d]
        total = sum(w for w, _ in ws)
        for w, b in ws:
            groups[b].add([v.index], w / total, "REPLACE")


def rigid_weights(obj, bone):
    g = obj.vertex_groups.get(bone) or obj.vertex_groups.new(name=bone)
    g.add([v.index for v in obj.data.vertices], 1.0, "REPLACE")


# --- animation --------------------------------------------------------------------

def _rest_quat(arm, bone):
    return arm.data.bones[bone].matrix_local.to_quaternion()


def apply_pose(arm, pose):
    """pose: {bone: [(axis, degrees), ...], "hips_offset": (x, y, z), "hips_tilt": [(axis, deg)]}.
    Axes are in armature space at rest (X sideways, -Y forward, Z up)."""
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()
    for bone, rots in pose.items():
        if bone == "hips_offset":
            rest = arm.data.bones["hips"].matrix_local.to_3x3()
            arm.pose.bones["hips"].location = rest.inverted() @ Vector(rots)
            continue
        q_world = Quaternion()
        for axis, deg in rots:
            q_world = Quaternion(Vector(axis), math.radians(deg)) @ q_world
        r = _rest_quat(arm, bone)
        arm.pose.bones[bone].rotation_quaternion = r.inverted() @ q_world @ r


X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)


def add(pose, bone, axis, deg):
    pose.setdefault(bone, []).append((axis, deg))


def smooth(k):
    k = max(0.0, min(1.0, k))
    return k * k * (3 - 2 * k)


def lerp(a, b, k):
    return a + (b - a) * k


def torch_arm(p, bob=0.0):
    """Right arm forward, the flashlight pointing where he looks."""
    add(p, "upperarm.R", X, -38 + bob)
    add(p, "upperarm.R", Y, -4)
    add(p, "upperarm.R", Z, 12)
    # Twist first (the hand grips the torch from the side, thumb up), then
    # bend the elbow.
    p.setdefault("forearm.R", []).insert(0, (Z, -80))
    add(p, "forearm.R", X, -50)
    add(p, "hand.R", X, -2)


def stand(lean=3.0):
    p = {"spine": [(X, lean * 0.5)], "chest": [(X, lean * 0.5)], "neck": [(X, -lean * 0.6)],
         "upperarm.L": [(Y, 4)], "forearm.L": [(X, -10)]}
    return p


def idle_pose(t):
    p = stand(2)
    b = math.sin(2 * math.pi * t * 2)
    add(p, "chest", X, 1.5 * b)
    add(p, "neck", Z, 8 * math.sin(2 * math.pi * t))
    add(p, "hips", Y, 2 * math.sin(2 * math.pi * t))
    torch_arm(p, 2 * b)
    p["hips_offset"] = (0, 0, -0.005 + 0.004 * b)
    return p


def walk_pose(t, stride=26.0, lean=4.0, bob=0.03, swing=16.0, knee=40.0, crouch=0.0):
    p = stand(lean + crouch * 22)
    s = math.sin(2 * math.pi * t)
    c = math.cos(2 * math.pi * t)
    for side, sign in (("L", 1), ("R", -1)):
        ph = s * sign
        swing_fw = max(0.0, math.cos(2 * math.pi * t + (0 if sign > 0 else math.pi)))
        add(p, "thigh." + side, X, -stride * ph - 6 - crouch * 55)
        add(p, "shin." + side, X, 6 + knee * swing_fw + crouch * 85)
        add(p, "foot." + side, X, -6 * ph - crouch * 25)
    add(p, "upperarm.L", X, swing * s)
    add(p, "hips", Z, 5 * s)
    add(p, "chest", Z, -6 * s)
    torch_arm(p, 3 * c)
    p["hips_offset"] = (0, 0, -0.02 + bob * abs(c) - crouch * 0.33)
    return p


def run_pose(t):
    p = walk_pose(t, stride=42, lean=12, bob=0.06, swing=35, knee=85)
    add(p, "forearm.L", X, -60)
    return p


def crouch_idle_pose(t):
    p = stand(22)
    b = math.sin(2 * math.pi * t * 2)
    for side in ("L", "R"):
        add(p, "thigh." + side, X, -75)
        add(p, "shin." + side, X, 110)
        add(p, "foot." + side, X, -32)
    add(p, "chest", X, 2 * b)
    torch_arm(p, 2 * b)
    p["hips_offset"] = (0, 0.03, -0.38)
    return p


def crouch_walk_pose(t):
    return walk_pose(t, stride=18, lean=6, bob=0.02, swing=8, knee=30, crouch=1.0)


def jump_pose(t):
    """Push off: knees dip and spring, arms swing up."""
    dip = smooth(t / 0.3) * (1 - smooth((t - 0.3) / 0.25))
    ext = smooth((t - 0.35) / 0.4)
    p = stand(8 * dip)
    for side in ("L", "R"):
        add(p, "thigh." + side, X, -40 * dip - 25 * ext)
        add(p, "shin." + side, X, 70 * dip + 45 * ext)
        add(p, "foot." + side, X, -20 * dip + 25 * ext)
    add(p, "upperarm.L", X, -50 * ext + 20 * dip)
    torch_arm(p)
    p["hips_offset"] = (0, 0, -0.15 * dip)
    return p


def fall_pose(t):
    s = math.sin(2 * math.pi * t)
    p = stand(-4)
    for side, sign in (("L", 1), ("R", -1)):
        add(p, "thigh." + side, X, -25 - 12 * s * sign)
        add(p, "shin." + side, X, 40 + 15 * s * sign)
    add(p, "upperarm.L", X, -60)
    add(p, "upperarm.L", Y, 45)
    add(p, "forearm.L", X, -30)
    torch_arm(p, -10)
    return p


def land_pose(t):
    k = smooth(t / 0.25) * (1 - smooth((t - 0.35) / 0.65))
    p = stand(18 * k)
    for side in ("L", "R"):
        add(p, "thigh." + side, X, -55 * k)
        add(p, "shin." + side, X, 85 * k)
        add(p, "foot." + side, X, -28 * k)
    add(p, "upperarm.L", Y, 30 * k)
    torch_arm(p)
    p["hips_offset"] = (0, 0, -0.22 * k)
    return p


def interact_pose(t):
    """Reaches out with the left hand, works at something, pulls back."""
    reach = smooth(t / 0.3) * (1 - smooth((t - 0.75) / 0.25))
    work = math.sin(2 * math.pi * t * 4) * reach
    p = stand(4 + 16 * reach)
    add(p, "upperarm.L", X, -70 * reach + 5 * work)
    add(p, "upperarm.L", Y, -8 * reach)
    add(p, "forearm.L", X, -25 * reach - 10 * work)
    for side in ("L", "R"):
        add(p, "thigh." + side, X, -15 * reach)
        add(p, "shin." + side, X, 25 * reach)
    torch_arm(p)
    p["hips_offset"] = (0, 0, -0.04 * reach)
    return p


def climb_pose(t):
    p = {"spine": [(X, 5)], "neck": [(X, -18)]}
    for side, sign, sy in (("L", 1, 1), ("R", -1, -1)):
        ph = math.sin(2 * math.pi * t) * sign
        reach = 0.5 + 0.5 * ph
        add(p, "upperarm." + side, X, -125 - 35 * reach)
        add(p, "upperarm." + side, Y, 10 * sy)
        add(p, "forearm." + side, X, -55 + 35 * reach)
        lift = 0.5 - 0.5 * ph
        add(p, "thigh." + side, X, -25 - 55 * lift)
        add(p, "shin." + side, X, 35 + 70 * lift)
    p["hips_offset"] = (0, 0, 0.02 * math.sin(4 * math.pi * t))
    return p


def downed_pose(t):
    """On the ground on his side, curled, one hand reaching out for help."""
    b = math.sin(2 * math.pi * t)
    p = {"hips": [(Y, 82), (X, 10)], "spine": [(X, 18)], "chest": [(X, 10 + 3 * b)], "neck": [(X, -20), (Y, -15)],
         "head": [(Y, -10)]}
    add(p, "thigh.L", X, -55)
    add(p, "shin.L", X, 80)
    add(p, "thigh.R", X, -30)
    add(p, "shin.R", X, 50)
    add(p, "upperarm.R", X, -70 + 8 * b)
    add(p, "forearm.R", X, -20)
    add(p, "upperarm.L", X, -40)
    add(p, "forearm.L", X, -90)
    p["hips_offset"] = (0.0, 0.0, -0.8)
    return p


def revive_pose(t):
    """Kneeling by his partner, hauling him up by the arm, again and again."""
    pull = 0.5 + 0.5 * math.sin(2 * math.pi * t)
    p = stand(30 + 10 * pull)
    add(p, "thigh.L", X, -95)
    add(p, "shin.L", X, 95)
    add(p, "thigh.R", X, -10)
    add(p, "shin.R", X, 120)
    add(p, "foot.R", X, 30)
    for side in ("L", "R"):
        add(p, "upperarm." + side, X, -55 + 25 * pull)
        add(p, "forearm." + side, X, -30 - 20 * pull)
    p["hips_offset"] = (0, 0.05, -0.45)
    return p


def get_up_pose(t):
    """From the ground back up onto his feet."""
    u = smooth(t)
    p = {"hips": [(Y, lerp(82, 0, smooth(t / 0.5)))], "spine": [(X, lerp(40, 3, u))], "chest": [(X, lerp(15, 2, u))],
         "neck": [(X, lerp(-25, -2, u))]}
    for side, delay in (("L", 0.15), ("R", 0.3)):
        leg = smooth((t - delay) / 0.6)
        add(p, "thigh." + side, X, lerp(-80, 0, leg))
        add(p, "shin." + side, X, lerp(110, 0, leg))
    add(p, "upperarm.L", X, lerp(-60, 0, u))
    torch_arm(p)
    p["hips_offset"] = (0, 0, lerp(-0.7, -0.01, u))
    return p


ANIMS = {
    "idle-loop": (idle_pose, 72, 24),
    "walk-loop": (lambda t: walk_pose(t), 28, 28),
    "run-loop": (run_pose, 18, 18),
    "crouch_idle-loop": (crouch_idle_pose, 72, 18),
    "crouch_walk-loop": (crouch_walk_pose, 36, 24),
    "fall-loop": (fall_pose, 30, 15),
    "climb-loop": (climb_pose, 26, 26),
    "downed-loop": (downed_pose, 60, 15),
    "jump": (jump_pose, 18, 18),
    "land": (land_pose, 16, 16),
    "interact": (interact_pose, 40, 20),
    "revive-loop": (revive_pose, 30, 15),
    "get_up": (get_up_pose, 48, 24),
}


def bake_actions(arm):
    arm.animation_data_create()
    for name, (fn, frames, keys) in ANIMS.items():
        act = bpy.data.actions.new(name)
        act.use_fake_user = True
        arm.animation_data.action = act
        for k in range(keys + 1):
            t = k / keys
            apply_pose(arm, fn(t % 1.0 if name.endswith("loop") else t))
            for pb in arm.pose.bones:
                pb.keyframe_insert("rotation_quaternion", frame=1 + t * frames)
            arm.pose.bones["hips"].keyframe_insert("location", frame=1 + t * frames)
        track = arm.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 1, act)
        strip.name = name
        arm.animation_data.action = None
    apply_pose(arm, {})


def build(coll, name):
    v = VARIANTS[name]
    skin = lib_mat(v["skin"], None, color=(0.6, 0.45, 0.36, 1))
    arm = make_armature(coll, name)
    body = body_mesh(coll, skin)
    auto_weights(body)
    head = head_parts(coll, skin, v)
    for p in head:
        rigid_weights(p, "head")
    seed = 11 if name.endswith("a") else 23
    jk = jacket(coll, lib_mat(v["jacket"]), seed)
    for p in jk:
        auto_weights(p, ["hips", "spine", "chest", "neck", "upperarm.L", "upperarm.R", "forearm.L", "forearm.R"])
    tr = trousers(coll, lib_mat("lib_cargo"), lib_mat("lib_canvas_patch"), seed + 1)
    for p in tr:
        auto_weights(p, ["hips", "thigh.L", "thigh.R", "shin.L", "shin.R"])
    bt = boots(coll, lib_mat("lib_boot"))
    for p in bt:
        auto_weights(p, ["shin.L", "shin.R", "foot.L", "foot.R"], keep=1)
    pack = backpack(coll, lib_mat("lib_canvas"), lib_mat("lib_boot"))
    for p in pack:
        rigid_weights(p, "chest")
    ex = extras(coll, v)
    for p in ex:
        if p.name.startswith("sv_bandage"):
            rigid_weights(p, "forearm.L")
        else:
            auto_weights(p, ["chest", "neck"])
    torch = flashlight(coll)
    for p in torch:
        rigid_weights(p, "hand.R")
    mesh = join([body] + head + jk + tr + bt + pack + ex + torch, name)
    mesh.parent = arm
    mod = mesh.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    bake_actions(arm)
    return [arm, mesh]
