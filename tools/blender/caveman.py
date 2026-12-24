"""The caveman: a hunched, wiry, muscled primal cannibal with a horned skull
mask, dark brown fur pelts, a matted beard and dreadlocks, and a spiked
hardwood club. Rigged and animated in code.

Faces -Y in Blender (+Z in Godot). Animations: idle, walk, run, search,
stunned (all looping) and attack.
"""
import math

import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

from common import (box_uv, color_mat, cube, cylinder, join, lib_mat, mesh_object, set_mat, skin_object, torus, tube, uv_sphere)

# Joint positions (Blender space, metres).
J = {
    "pelvis": (0, 0.0, 1.0),
    "spine": (0, -0.03, 1.22),
    "chest": (0, -0.13, 1.44),
    "neck": (0, -0.26, 1.58),
    "head": (0, -0.33, 1.66),
    "head_top": (0, -0.37, 1.9),
}
for s, x in (("L", 1), ("R", -1)):
    J["hip." + s] = (0.13 * x, 0.0, 0.97)
    J["knee." + s] = (0.16 * x, -0.1, 0.55)
    J["ankle." + s] = (0.17 * x, 0.03, 0.1)
    J["toe." + s] = (0.17 * x, -0.17, 0.03)
    J["shoulder." + s] = (0.27 * x, -0.16, 1.49)
    J["elbow." + s] = (0.39 * x, -0.2, 1.14)
    J["wrist." + s] = (0.44 * x, -0.3, 0.84)
    J["hand." + s] = (0.46 * x, -0.37, 0.69)

# bone name: (head joint, tail joint, parent)
BONES = {
    "hips": ("pelvis", "spine", None),
    "spine": ("spine", "chest", "hips"),
    "chest": ("chest", "neck", "spine"),
    "neck": ("neck", "head", "chest"),
    "head": ("head", "head_top", "neck"),
    "mask": ("head", "head_top", "head"),
}
for s in ("L", "R"):
    BONES["upperarm." + s] = ("shoulder." + s, "elbow." + s, "chest")
    BONES["forearm." + s] = ("elbow." + s, "wrist." + s, "upperarm." + s)
    BONES["hand." + s] = ("wrist." + s, "hand." + s, "forearm." + s)
    BONES["thigh." + s] = ("hip." + s, "knee." + s, "hips")
    BONES["shin." + s] = ("knee." + s, "ankle." + s, "thigh." + s)
    BONES["foot." + s] = ("ankle." + s, "toe." + s, "shin." + s)


def V(name):
    return Vector(J[name])


# --- mesh -------------------------------------------------------------------

def body_mesh(coll):
    """One skin-modifier network: torso, clavicles, muscled limbs, hands with
    fingers, feet with toes. Joint positions match the rig, so the existing
    animations still fit; the extra nodes only shape the muscles."""
    nodes, radii, edges = [], [], []

    def node(pos, r):
        nodes.append(tuple(pos))
        radii.append(r)
        return len(nodes) - 1

    def link(*ids):
        for a, b in zip(ids, ids[1:]):
            edges.append((a, b))

    def L(a, b, t, off=(0, 0, 0)):
        return V(a).lerp(V(b), t) + Vector(off)

    # Torso: narrow waist, deep ribcage, broad upper chest.
    pelvis = node(V("pelvis") + Vector((0, 0, -0.02)), 0.18)
    waist = node(L("pelvis", "spine", 0.6, (0, 0.01, 0)), 0.155)
    ribs = node(V("spine") + Vector((0, -0.01, 0.02)), 0.2)
    chest = node(V("chest") + Vector((0, 0.01, -0.02)), 0.235)
    neck_base = node(L("chest", "neck", 0.6), 0.1)
    neck = node(V("neck") + Vector((0, 0.0, 0.02)), 0.075)
    head = node(V("head"), 0.07)
    link(pelvis, waist, ribs, chest, neck_base, neck, head)

    for s, x in (("L", 1), ("R", -1)):
        # Clavicle and shoulder (deltoid).
        clav = node(Vector((0.13 * x, -0.17, 1.5)), 0.065)
        sh = node(V("shoulder." + s) + Vector((0.01 * x, 0, 0.01)), 0.095)
        link(chest, clav, sh)
        # Upper arm: biceps bulge, then thins to the elbow.
        bicep = node(L("shoulder." + s, "elbow." + s, 0.45, (0, -0.015, 0)), 0.078)
        low_arm = node(L("shoulder." + s, "elbow." + s, 0.85), 0.058)
        elbow = node(V("elbow." + s), 0.052)
        fore = node(L("elbow." + s, "wrist." + s, 0.28, (0, 0.005, 0)), 0.066)
        wrist = node(V("wrist." + s), 0.038)
        link(sh, bicep, low_arm, elbow, fore, wrist)
        # Hand: a flat palm, four fingers and a thumb, slightly curled.
        d = (V("hand." + s) - V("wrist." + s)).normalized()
        across = d.cross(Vector((x, 0, 0))).normalized()
        palm = node(L("wrist." + s, "hand." + s, 0.5), 0.042)
        knuckle = V("hand." + s)
        link(wrist, palm)
        for k in range(4):
            off = (k - 1.5) * 0.024
            base = knuckle + across * off
            f1 = node(base, 0.017)
            f2 = node(base + d * 0.045 + Vector((-0.012 * x, 0, 0)), 0.014)
            f3 = node(base + d * 0.08 + Vector((-0.03 * x, 0, -0.005)), 0.011)
            link(palm, f1, f2, f3)
        t0 = node(L("wrist." + s, "hand." + s, 0.35) - across * 0.035 + Vector((-0.02 * x, 0, 0)), 0.018)
        t1 = node(L("wrist." + s, "hand." + s, 0.75) - across * 0.06 + Vector((-0.03 * x, 0, 0)), 0.013)
        link(wrist, t0, t1)
        # Leg: glute, quad, knee, calf bulge at the back, ankle, heel, foot, toes.
        hip = node(V("hip." + s), 0.125)
        glute = node(V("hip." + s) + Vector((-0.01 * x, 0.07, -0.05)), 0.105)
        link(pelvis, hip)
        link(pelvis, glute)
        quad = node(L("hip." + s, "knee." + s, 0.4, (0, -0.01, 0)), 0.11)
        above_knee = node(L("hip." + s, "knee." + s, 0.85), 0.075)
        knee = node(V("knee." + s), 0.066)
        calf = node(L("knee." + s, "ankle." + s, 0.3, (0, 0.03, 0)), 0.078)
        shin = node(L("knee." + s, "ankle." + s, 0.75), 0.05)
        ankle = node(V("ankle." + s), 0.045)
        link(hip, quad, above_knee, knee, calf, shin, ankle)
        heel = node(V("ankle." + s) + Vector((0, 0.035, -0.06)), 0.04)
        link(ankle, heel)
        mid = node(L("ankle." + s, "toe." + s, 0.55, (0, 0, -0.035)), 0.05)
        ball = node(V("toe." + s) + Vector((0, 0.03, 0.0)), 0.045)
        link(ankle, mid, ball)
        for k in range(4):
            off = (k - 1.2) * 0.026 * x
            t = node(V("toe." + s) + Vector((off, -0.035, -0.005)), 0.016 if k else 0.02)
            link(ball, t)

    body = skin_object("caveman_body", nodes, edges, radii, subdiv=3, coll=coll)
    box_uv(body, 0.5)
    return set_mat(body, lib_mat("lib_skin", "skin"))


def head_parts(coll):
    skin = lib_mat("lib_skin", "skin")
    bone = lib_mat("lib_bone", "bone")
    hair = lib_mat("lib_hair", "hair")
    hc = V("head") + Vector((0, -0.04, 0.09))
    skull = uv_sphere("cm_skull", 1.0, 20, 14, coll)
    for v in skull.data.vertices:
        v.co = Vector((v.co.x * 0.12, v.co.y * 0.14, v.co.z * 0.15))
        if v.co.y < -0.05 and v.co.z < 0.0:
            v.co.y -= 0.03  # jaw juts forward
    skull.data.update()
    skull.location = hc
    box_uv(skull, 0.4)
    set_mat(skull, skin)
    parts = [skull]

    # Horned animal-skull mask over the face, with sunken eye sockets.
    mask = uv_sphere("cm_mask", 1.0, 28, 18, coll)
    eyes = [Vector((0.047 * sx, -0.168, 0.035)) for sx in (-1, 1)]
    for v in mask.data.vertices:
        x, y, z = v.co
        X, Y, Z = x * 0.125, y * 0.12, z * 0.165
        if z < 0:
            X *= 1.0 + z * 0.35          # narrower jaw
        if y < 0:
            Y += y * 0.07 * (1.0 - z)    # long snout, longest at the bottom
        Y = min(Y, 0.035)                # flat back: it is a mask
        p = Vector((X, Y, Z))
        for e in eyes:
            d = (p - e).length
            if d < 0.055:
                p += (Vector((0, 0.02, 0)) - p).normalized() * (0.055 - d) * 0.9
        if abs(X) < 0.02 and Z > 0.05 and y < 0:
            p.y -= 0.008                 # brow ridge
        v.co = p
    mask.data.update()
    mask.location = hc + Vector((0, -0.06, 0.0))
    box_uv(mask, 0.3)
    parts.append(set_mat(mask, bone))
    eye_glow = color_mat("cm_eyes", (1.0, 0.03, 0.0), 0.3, emission=1.6)
    socket = color_mat("socket_dark", (0.015, 0.01, 0.008), 1.0)
    for sx, e in zip((-1, 1), eyes):
        sk = uv_sphere("cm_socket", 0.027, 12, 8, coll)
        sk.location = hc + Vector((0, -0.06, 0)) + e + Vector((0, 0.05, 0))
        parts.append(set_mat(sk, socket))
        eye = uv_sphere("cm_eye", 0.012, 10, 6, coll)
        eye.location = hc + Vector((0, -0.06, 0)) + e + Vector((0, 0.025, 0))
        parts.append(set_mat(eye, eye_glow))
    for sx in (-1, 1):
        n = uv_sphere("cm_nostril", 0.008, 8, 6, coll)
        n.scale = (0.7, 1.0, 1.5)
        n.location = hc + Vector((0.009 * sx, -0.262, -0.07))
        parts.append(set_mat(n, socket))
    for sx in (-1, 1):
        # Thick curved horns sweeping back and up.
        pts = []
        for i in range(10):
            t = i / 9
            pts.append(tuple(hc + Vector((sx * (0.1 + 0.2 * t), 0.03 + 0.16 * t, 0.1 + 0.22 * math.sin(t * 2.4)))))
        horn = tube("cm_horn", pts, [0.045 * (1 - t * 0.9) for t in [i / 9 for i in range(10)]], 10, coll, 3.0)
        parts.append(set_mat(horn, bone))
    # Teeth along the mask's jaw.
    for i in range(8):
        x = -0.042 + i * 0.012
        tooth = cylinder("cm_tooth", 0.006, 0.04, 6, coll, hc + Vector((x, -0.255 + abs(x) * 0.8, -0.13)), r2=0.0)
        tooth.rotation_euler = Euler((math.pi, 0, 0))
        parts.append(set_mat(tooth, bone))
    # Matted beard hanging from under the mask's jaw.
    for i in range(11):
        x = (i - 5) * 0.016
        root = hc + Vector((x, -0.17 + abs(x) * 0.6, -0.15))
        length = 0.18 + 0.08 * math.cos(i * 1.3) - abs(x) * 0.8
        pts = [tuple(root), tuple(root + Vector((x * 0.2, -0.02, -length * 0.5))), tuple(root + Vector((x * 0.4, 0.0, -length)))]
        strand = tube("cm_beard", pts, [0.014, 0.012, 0.006], 6, coll, 2.0)
        parts.append(set_mat(strand, hair))
    # Dreadlocks.
    for i in range(22):
        a = math.pi * (0.1 + 0.8 * i / 21)
        root = hc + Vector((math.cos(a) * 0.12, 0.06 + math.sin(a) * 0.05, 0.08 - abs(math.cos(a)) * 0.05))
        length = 0.4 + 0.18 * math.sin(i * 1.7)
        pts = [tuple(root), tuple(root + Vector((math.cos(a) * 0.04, 0.06, -length * 0.5))), tuple(root + Vector((math.cos(a) * 0.07, 0.09, -length)))]
        lock = tube("cm_dread", pts, [0.018, 0.016, 0.01], 6, coll, 2.0)
        parts.append(set_mat(lock, hair))
    return parts


def clothing(coll):
    fur = lib_mat("lib_fur", "fur")
    bone = lib_mat("lib_bone", "bone")
    parts = []
    # Ragged loincloth: a skirt ring with a jagged hem.
    rings, segs = 4, 20
    verts, faces = [], []
    for r in range(rings):
        z = 1.08 - r * 0.12
        rad = 0.215 + r * 0.035
        for s in range(segs):
            a = 2 * math.pi * s / segs
            jag = (0.06 * math.sin(s * 2.7) + 0.04 * math.sin(s * 5.3)) if r == rings - 1 else 0.0
            verts.append((math.cos(a) * rad, math.sin(a) * rad * 0.8, z + jag))
    for r in range(rings - 1):
        for s in range(segs):
            a = r * segs + s
            b = r * segs + (s + 1) % segs
            faces.append((a, a + segs, b + segs, b))
    skirt = mesh_object("cm_loincloth", verts, faces, coll, smooth=True)
    box_uv(skirt, 0.5)
    parts.append(set_mat(skirt, fur))
    # Heavy fur mantle around the shoulders, and a pelt down the back.
    verts, faces = [], []
    segs, rings = 24, 5
    for r in range(rings):
        t = r / (rings - 1)
        for k in range(segs):
            a = 2 * math.pi * k / segs
            rx, ry = 0.15 + 0.13 * t, 0.13 + 0.1 * t
            jag = 0.045 * math.sin(k * 3.1) if r == rings - 1 else 0.0
            verts.append((math.cos(a) * rx, math.sin(a) * ry - 0.17, 1.6 - 0.13 * t + jag + (0.03 if math.sin(a) > 0 else 0.0) * t))
    for r in range(rings - 1):
        for k in range(segs):
            a = r * segs + k
            b = r * segs + (k + 1) % segs
            faces.append((a, a + segs, b + segs, b))
    mantle = mesh_object("cm_mantle", verts, faces, coll, smooth=True)
    box_uv(mantle, 0.4)
    parts.append(set_mat(mantle, fur))
    back = uv_sphere("cm_back_pelt", 1.0, 16, 10, coll)
    for v in back.data.vertices:
        v.co = Vector((v.co.x * 0.2, v.co.y * 0.06, v.co.z * 0.2))
    back.data.update()
    back.location = (0, 0.12, 1.34)
    back.rotation_euler = Euler((-0.35, 0, 0))
    box_uv(back, 0.4)
    parts.append(set_mat(back, fur))
    # Fur wraps on forearms and shins.
    for s in ("L", "R"):
        for a, b, r in (("elbow." + s, "wrist." + s, 0.07), ("knee." + s, "ankle." + s, 0.08)):
            p0, p1 = V(a), V(b)
            wrap = tube("cm_wrap", [tuple(p0.lerp(p1, 0.45)), tuple(p0.lerp(p1, 0.85))], [r, r * 0.85], 10, coll, 2.0)
            parts.append(set_mat(wrap, fur))
    # Necklace of teeth.
    neck = torus("cm_necklace", 0.15, 0.008, 20, 5, coll)
    neck.location = V("neck") + Vector((0, 0.0, -0.06))
    neck.rotation_euler = Euler((0.35, 0, 0))
    parts.append(set_mat(neck, color_mat("cord", (0.2, 0.14, 0.08), 0.9)))
    for i in range(9):
        a = math.pi * (1.15 + 0.7 * i / 8)
        t = cylinder("cm_fang", 0.012, 0.06, 6, coll, V("neck") + Vector((math.cos(a) * 0.15, math.sin(a) * 0.13 + 0.02, -0.11 + math.sin(a) * 0.04)), r2=0.0)
        t.rotation_euler = Euler((math.pi, 0, 0))
        parts.append(set_mat(t, bone))
    return parts


def claws(coll):
    """Long dark nails on hands and feet."""
    mat = color_mat("claw", (0.12, 0.1, 0.08), 0.5)
    out = []
    for s in ("L", "R"):
        for joint, bone, n, size in (("hand." + s, "hand." + s, 4, 0.06), ("toe." + s, "foot." + s, 3, 0.045)):
            tip = V(joint)
            back = V("wrist." + s) if bone.startswith("hand") else V("ankle." + s)
            d = (tip - back).normalized()
            side = d.cross(Vector((0, 0, 1)))
            if side.length < 0.1:
                side = Vector((1, 0, 0))
            side.normalize()
            for i in range(n):
                base = tip + side * ((i - (n - 1) / 2) * 0.025) - d * 0.01
                c = tube("cm_claw", [tuple(base), tuple(base + d * size + Vector((0, 0, -size * 0.4)))], [0.009, 0.001], 5, coll, 1.0, cap=False)
                set_mat(c, mat)
                out.append((c, bone))
    return out


def club(coll):
    """Heavy dark hardwood club studded with rusty spikes, held in the right hand."""
    bone = lib_mat("lib_club", "bark")
    grip = V("hand.R") + Vector((0, 0.0, 0.02))
    d = Vector((-0.08, -0.6, -0.4)).normalized()
    pts = [tuple(grip - d * 0.1 + Vector((0, 0, 0.0)))]
    radii = [0.03]
    for i in range(1, 7):
        t = i / 6
        pts.append(tuple(grip + d * (0.75 * t)))
        radii.append(0.03 + 0.05 * t ** 1.5 - (0.02 if i == 6 else 0.0))
    shaft = tube("cm_club", pts, radii, 12, coll, 3.0)
    parts = [set_mat(shaft, bone)]
    iron = color_mat("rusty_iron", (0.3, 0.18, 0.12), 0.8, 0.5)
    side = d.cross(Vector((0, 0, 1))).normalized()
    up = side.cross(d).normalized()
    for i in range(10):
        t = 0.55 + 0.4 * (i % 5) / 4
        a = i * 2.4
        out = side * math.cos(a) + up * math.sin(a)
        base = grip + d * (0.75 * t) + out * (0.03 + 0.05 * t ** 1.5) * 0.8
        spike = tube("cm_spike", [tuple(base), tuple(base + out * 0.07)], [0.012, 0.001], 5, coll, 1.0, cap=False)
        parts.append(set_mat(spike, iron))
    wrap = tube("cm_club_wrap", [tuple(grip - d * 0.08), tuple(grip + d * 0.1)], [0.036, 0.036], 10, coll)
    parts.append(set_mat(wrap, lib_mat("lib_fur", "fur")))
    return parts


# --- rig --------------------------------------------------------------------

def make_armature(coll):
    data = bpy.data.armatures.new("caveman_rig")
    arm = bpy.data.objects.new("caveman_rig", data)
    coll.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (h, t, parent) in BONES.items():
        eb = data.edit_bones.new(name)
        eb.head = V(h)
        eb.tail = V(t)
        eb.roll = 0.0
    for name, (h, t, parent) in BONES.items():
        if parent:
            eb = data.edit_bones[name]
            eb.parent = data.edit_bones[parent]
            eb.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    arm.select_set(False)
    return arm


def _seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a + ab * t)).length


def auto_weights(obj, bones=None, power=4.0, keep=2):
    """Distance-to-bone weights (smooth falloff between the nearest bones)."""
    bones = bones or [b for b in BONES if b != "mask"]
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


# --- animation ----------------------------------------------------------------

def _rest_quat(arm, bone):
    return arm.data.bones[bone].matrix_local.to_quaternion()


def apply_pose(arm, pose):
    """pose: {bone: [(axis, degrees), ...], "hips_offset": Vector}.
    Axes are in armature space at rest (X = sideways, Z = up)."""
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


def base_pose(lean=18.0):
    """Hunched stance shared by most animations."""
    return {
        "spine": [(X, lean * 0.5)],
        "chest": [(X, lean * 0.6)],
        "neck": [(X, -lean * 0.8)],
        "head": [(X, -lean * 0.3)],
        "upperarm.L": [(Y, 8)], "upperarm.R": [(Y, -8)],
        "forearm.L": [(X, -15)], "forearm.R": [(X, -15)],
    }


def add(pose, bone, axis, deg):
    pose.setdefault(bone, []).append((axis, deg))


def walk_pose(t, stride=28.0, lean=14.0, bob=0.04, arm_swing=18.0, club_up=False, knee=45.0):
    p = base_pose(lean)
    s = math.sin(2 * math.pi * t)
    c = math.cos(2 * math.pi * t)
    for side, sign in (("L", 1), ("R", -1)):
        phase = s * sign
        add(p, "thigh." + side, X, -stride * phase - 8)
        # Knee bends while the leg swings forward.
        swing = max(0.0, math.cos(2 * math.pi * t + (0 if sign > 0 else math.pi)))
        add(p, "shin." + side, X, 10 + knee * swing)
        add(p, "foot." + side, X, -8 * phase)
        if club_up and side == "R":
            add(p, "upperarm.R", X, -95)
            add(p, "forearm.R", X, -55)
        else:
            add(p, "upperarm." + side, X, arm_swing * phase)
    add(p, "hips", Z, 6 * s)
    add(p, "chest", Z, -8 * s)
    p["hips_offset"] = (0, 0, -0.05 + bob * abs(c))
    return p


def idle_pose(t):
    p = base_pose(16)
    breath = math.sin(2 * math.pi * t * 2)
    add(p, "chest", X, 3 * breath)
    add(p, "spine", X, 1.5 * breath)
    # Shoulders rise with each heavy breath; the head drifts, listening.
    for side, sy in (("L", 1), ("R", -1)):
        add(p, "upperarm." + side, Y, 3 * sy * breath)
    add(p, "neck", Z, 14 * math.sin(2 * math.pi * t + 0.6))
    add(p, "head", Z, 10 * math.sin(2 * math.pi * t * 2) * (1 if math.sin(2 * math.pi * t * 3) > 0.6 else 0.2))
    for side in ("L", "R"):
        add(p, "thigh." + side, X, -12)
        add(p, "shin." + side, X, 22)
        add(p, "upperarm." + side, X, 4 * breath)
    p["hips_offset"] = (0, 0, -0.07 + 0.01 * breath)
    return p


def search_pose(t):
    p = base_pose(22)
    add(p, "neck", Z, 35 * math.sin(2 * math.pi * t))
    add(p, "head", Z, 25 * math.sin(2 * math.pi * t))
    add(p, "head", X, -12 * max(0.0, math.sin(4 * math.pi * t)))  # sniffing upward
    for side in ("L", "R"):
        add(p, "thigh." + side, X, -18)
        add(p, "shin." + side, X, 30)
    add(p, "upperarm.R", X, -30)
    add(p, "forearm.R", X, -40)
    p["hips_offset"] = (0, 0, -0.1)
    return p


def stunned_pose(t):
    p = {"spine": [(X, 30)], "chest": [(X, 20 + 5 * math.sin(2 * math.pi * t))], "neck": [(X, 10)], "head": [(X, 15)]}
    for side, sx in (("L", 1), ("R", -1)):
        add(p, "thigh." + side, X, -85)
        add(p, "shin." + side, X, 120)
        add(p, "foot." + side, X, 40)
        add(p, "upperarm." + side, X, -110)
        add(p, "upperarm." + side, Y, -25 * sx)
        add(p, "forearm." + side, X, -100)
    add(p, "chest", Z, 6 * math.sin(2 * math.pi * t))
    p["hips_offset"] = (0, 0, -0.5)
    return p


def attack_pose(t):
    p = base_pose(18)
    # Wind up (0-0.45), smash (0.45-0.6), recover.
    if t < 0.45:
        k = t / 0.45
        arm, fore, lean = -60 - 110 * k, -40 - 30 * k, -10 * k
    elif t < 0.6:
        k = (t - 0.45) / 0.15
        arm, fore, lean = -170 + 190 * k, -70 + 60 * k, -10 + 45 * k
    else:
        k = (t - 0.6) / 0.4
        arm, fore, lean = 20 - 80 * k, -10 - 30 * k, 35 - 35 * k
    add(p, "upperarm.R", X, arm)
    add(p, "forearm.R", X, fore)
    add(p, "spine", X, lean)
    add(p, "upperarm.L", X, -20)
    for side in ("L", "R"):
        add(p, "thigh." + side, X, -20 if side == "L" else 10)
        add(p, "shin." + side, X, 25)
    p["hips_offset"] = (0, 0, -0.08)
    return p


def smooth(k):
    k = max(0.0, min(1.0, k))
    return k * k * (3 - 2 * k)


def sniff_pose(t):
    """Searching, nose up: short sharp sniffs, the head jerking from side to
    side, shoulders hunched, one hand pawing the air."""
    p = base_pose(26)
    sweep = math.sin(2 * math.pi * t)
    add(p, "neck", Z, 30 * sweep)
    add(p, "head", Z, 18 * sweep)
    # Three quick sniffs per cycle: the head jerks up and back.
    sniff = max(0.0, math.sin(6 * math.pi * t)) ** 3
    add(p, "head", X, -18 * sniff)
    add(p, "chest", X, -6 * sniff)
    for side in ("L", "R"):
        add(p, "thigh." + side, X, -26)
        add(p, "shin." + side, X, 42)
        add(p, "foot." + side, X, 10)
    add(p, "upperarm.L", X, -45 + 12 * math.sin(4 * math.pi * t))
    add(p, "forearm.L", X, -60)
    add(p, "upperarm.R", X, -15)
    p["hips_offset"] = (0, 0, -0.16)
    return p


def roar_pose(t):
    """Spotted you: rears up, head thrown back, arms flung wide, club high."""
    p = base_pose(18)
    up = smooth(t / 0.3) * (1.0 - smooth((t - 0.75) / 0.25))
    shake = math.sin(2 * math.pi * t * 9) * up
    add(p, "spine", X, -22 * up)
    add(p, "chest", X, -16 * up + 2 * shake)
    add(p, "neck", X, -20 * up)
    add(p, "head", X, -25 * up + 4 * shake)
    add(p, "upperarm.L", Y, 55 * up)
    add(p, "upperarm.L", X, -40 * up)
    add(p, "upperarm.R", X, -150 * up)
    add(p, "forearm.R", X, -30 * up)
    for side in ("L", "R"):
        add(p, "thigh." + side, X, -14)
        add(p, "shin." + side, X, 24)
    p["hips_offset"] = (0, 0, -0.07 + 0.05 * up)
    return p


def lunge_pose(t):
    """The pounce: drops low, then springs forward with both arms reaching."""
    p = base_pose(20)
    crouch = smooth(t / 0.25) * (1.0 - smooth((t - 0.25) / 0.2))
    leap = smooth((t - 0.25) / 0.25) * (1.0 - smooth((t - 0.7) / 0.3))
    add(p, "spine", X, 25 * crouch + 30 * leap)
    add(p, "chest", X, 10 * leap)
    add(p, "neck", X, -25 * leap)
    add(p, "head", X, -15 * leap)
    for side, sy in (("L", 1), ("R", -1)):
        add(p, "thigh." + side, X, -60 * crouch + 25 * leap * (1 if side == "L" else -1))
        add(p, "shin." + side, X, 80 * crouch + 20 * leap)
        add(p, "upperarm." + side, X, -20 * crouch - 85 * leap)
        add(p, "upperarm." + side, Y, 15 * sy * leap)
        add(p, "forearm." + side, X, -20 * leap)
    p["hips_offset"] = (0, 0, -0.07 - 0.3 * crouch + 0.08 * leap)
    return p


def grab_pose(t):
    """The catch: both claws come up and close on you, he pulls you in and
    his head lunges at your face."""
    p = base_pose(14)
    reach = smooth(t / 0.2)
    pull = smooth((t - 0.3) / 0.25)
    shake = math.sin(2 * math.pi * t * 7) * pull
    add(p, "spine", X, 18 * reach - 10 * pull)
    add(p, "chest", X, 8 * reach + 3 * shake)
    add(p, "neck", X, -35 * reach + 25 * pull)
    add(p, "head", X, -10 * reach + 18 * pull + 6 * shake)
    for side, sy in (("L", 1), ("R", -1)):
        add(p, "upperarm." + side, X, -95 * reach + 25 * pull)
        add(p, "upperarm." + side, Y, 20 * sy * reach - 30 * sy * pull)
        add(p, "forearm." + side, X, -15 * reach - 70 * pull)
        add(p, "thigh." + side, X, -22)
        add(p, "shin." + side, X, 30)
    p["hips_offset"] = (0, 0, -0.1 + 0.04 * reach)
    return p


def lerp(a, b, k):
    return a + (b - a) * k


def climb_pose(t):
    """On a ladder, facing the wall: hands go up rung over rung, knees come
    up high, one side then the other."""
    p = {"spine": [(X, 6)], "chest": [(X, 4)], "neck": [(X, -18)], "head": [(X, -8)]}
    for side, sign, sy in (("L", 1, 1), ("R", -1, -1)):
        ph = math.sin(2 * math.pi * t) * sign
        reach = 0.5 + 0.5 * ph
        add(p, "upperarm." + side, X, -120 - 40 * reach)
        add(p, "upperarm." + side, Y, 12 * sy)
        add(p, "forearm." + side, X, -55 + 35 * reach)
        add(p, "hand." + side, X, -20)
        lift = 0.5 - 0.5 * ph
        add(p, "thigh." + side, X, -25 - 55 * lift)
        add(p, "shin." + side, X, 35 + 70 * lift)
        add(p, "foot." + side, X, 10 - 20 * lift)
    add(p, "hips", Z, 5 * math.sin(2 * math.pi * t))
    p["hips_offset"] = (0, 0, 0.03 * math.sin(4 * math.pi * t))
    return p


def crouch_pose(t):
    """Sinking down into a hole: knees bend deep, the body folds forward and
    one claw reaches down to the rim to lower himself."""
    k = smooth(t)
    p = base_pose(lerp(16, 0, k))
    add(p, "spine", X, 32 * k)
    add(p, "chest", X, 14 * k)
    add(p, "neck", X, -25 * k)
    for side in ("L", "R"):
        add(p, "thigh." + side, X, -95 * k)
        add(p, "shin." + side, X, 125 * k)
        add(p, "foot." + side, X, 40 * k)
    add(p, "upperarm.L", X, -45 * k)
    add(p, "forearm.L", X, -10 * k)
    add(p, "upperarm.R", X, -25 * k)
    p["hips_offset"] = (0, -0.08 * k, -0.06 - 0.5 * k)
    return p


def get_up_pose(t):
    """From the ground (on knees and claws, after the flare dropped him) back
    up onto his feet: pushes off with the arms, one leg, then the other."""
    u = smooth(t)
    hands = smooth(t / 0.55)
    p = {
        "spine": [(X, lerp(70, 9, u))],
        "chest": [(X, lerp(28, 11, u)), (Z, 6 * math.sin(2 * math.pi * t * 2) * (1 - u))],
        "neck": [(X, lerp(-35, -13, u))],
        "head": [(X, lerp(-12, -5, u))],
    }
    for side, sy, delay in (("L", 1, 0.1), ("R", -1, 0.3)):
        leg = smooth((t - delay) / 0.65)
        add(p, "thigh." + side, X, lerp(-95, 0, leg))
        add(p, "shin." + side, X, lerp(128, 0, leg))
        add(p, "foot." + side, X, lerp(42, 0, leg))
        add(p, "upperarm." + side, X, lerp(-75, 0, hands))
        add(p, "upperarm." + side, Y, 8 * sy)
        add(p, "forearm." + side, X, lerp(-5, -15, hands))
    p["hips_offset"] = (0, lerp(0.1, 0, u), lerp(-0.62, -0.05, u))
    return p


def hit_pose(t):
    """Struck: he jerks back, head snapping up, arms flung out, a half step
    back on the right foot, then hunches again."""
    bump = smooth(t / 0.18) * (1 - smooth((t - 0.3) / 0.7))
    p = base_pose(lerp(16, -6, bump))
    add(p, "spine", X, -18 * bump)
    add(p, "neck", X, -20 * bump)
    add(p, "head", X, -25 * bump)
    for side, sy in (("L", 1), ("R", -1)):
        add(p, "upperarm." + side, Y, 35 * sy * bump)
        add(p, "upperarm." + side, X, -30 * bump)
    add(p, "thigh.R", X, 18 * bump)
    add(p, "shin.R", X, 12 * bump)
    add(p, "thigh.L", X, -10 * bump)
    add(p, "shin.L", X, 20 * bump)
    p["hips_offset"] = (0, 0.06 * bump, -0.05 - 0.04 * bump)
    return p


def frame(along, palm):
    """A rotation from two directions: along the hand, and out of its palm."""
    a = Vector(along).normalized()
    n = Vector(palm)
    n = (n - a * n.dot(a)).normalized()
    return Matrix((a, n, a.cross(n))).transposed()


def arm_to(arm, side, wrist, pole, hand_rot):
    """Puts the arm on `wrist` (armature space): the elbow bends towards
    `pole`, the hand turns by `hand_rot` (from its rest pose). The forearm
    takes half of the hand's twist, as a real one does."""
    pb = arm.pose.bones
    update = bpy.context.view_layer.update
    up, fore, hand = pb["upperarm." + side], pb["forearm." + side], pb["hand." + side]
    update()
    s = up.head.copy()
    a, b = up.bone.length, fore.bone.length
    d = Vector(wrist) - s
    dist = max(abs(a - b) + 0.02, min(a + b - 0.005, d.length))
    d.normalize()
    side_dir = Vector(pole) - d * Vector(pole).dot(d)
    side_dir.normalize()
    cos_a = (a * a + dist * dist - b * b) / (2 * a * dist)
    elbow = s + d * a * cos_a + side_dir * a * math.sqrt(max(0.0, 1 - cos_a * cos_a))

    def rest_dir(p):
        return (p.bone.tail_local - p.bone.head_local).normalized()

    def put(p, rot):
        m = (rot @ p.bone.matrix_local.to_3x3()).to_4x4()
        m.translation = p.head
        p.matrix = m
        update()
    r_up = rest_dir(up).rotation_difference(elbow - s).to_matrix()
    put(up, r_up)
    to = (s + d * dist - elbow).normalized()
    r_fore = (r_up @ rest_dir(fore)).rotation_difference(to).to_matrix() @ r_up
    q = (hand_rot @ r_fore.inverted()).to_quaternion()
    twist = 2 * math.atan2(Vector((q.x, q.y, q.z)).dot(to), q.w)
    twist = (twist + math.pi) % (2 * math.pi) - math.pi
    put(fore, Matrix.Rotation(twist * 0.5, 3, to) @ r_fore)
    put(hand, hand_rot)


# The unmasking: when he has hold of the mask, and when he starts pulling.
GRIP, PULL = 0.34, 0.46
_hold = {}


def unmask_body(t):
    """Crouched over you; his head tips to one side, then he shows his face."""
    down = smooth(t / 0.2)
    show = smooth((t - 0.7) / 0.25)
    p = base_pose(16)
    add(p, "spine", X, 20 * down)
    add(p, "chest", X, 8 * down)
    add(p, "neck", X, -16 * down)
    add(p, "head", X, -12 * down - 4 * show)
    add(p, "head", Y, 14 * show)
    for side in ("L", "R"):
        add(p, "thigh." + side, X, -78 * down)
        add(p, "shin." + side, X, 104 * down)
        add(p, "foot." + side, X, -26 * down)
    p["hips_offset"] = (0, 0.12 * down, -0.07 - 0.38 * down)
    return p


def unmask_pose(arm, t):
    """His left hand comes up from below, takes the mask by the edge of its
    jaw (elbow down and out), tugs twice, draws it forward off his face and
    down to his side, and holds it there."""
    p = unmask_body(t)
    if GRIP < t < PULL:
        add(p, "head", Z, 7 * math.sin((t - GRIP) / (PULL - GRIP) * 4 * math.pi))
    p["upperarm.L"] = [(Y, 8)]
    p["forearm.L"] = [(X, -15)]
    apply_pose(arm, p)
    bpy.context.view_layer.update()
    pb = arm.pose.bones
    hand = pb["hand.L"]
    rest = frame(hand.bone.tail_local - hand.bone.head_local, (-1, 0, 0))
    hang = (hand.head.copy(), (hand.matrix @ hand.bone.matrix_local.inverted()).to_3x3())
    head = pb["head"].matrix @ pb["head"].bone.matrix_local.inverted()
    turn = head.to_3x3()

    def key(wrist, along, palm):
        """Wrist, fingers and palm as if his head were at rest."""
        return (head @ (V("head") + Vector(wrist)), turn @ (frame(along, palm) @ rest.inverted()))
    near = key((0.30, -0.30, -0.30), (-0.45, 0.10, 0.90), (-0.9, 0.2, -0.3))
    grip = key((0.185, -0.20, -0.215), (-0.42, 0.08, 0.90), (-0.85, 0.30, -0.35))
    off = key((0.21, -0.45, -0.26), (-0.42, 0.02, 0.90), (-0.85, 0.30, -0.35))
    out = key((0.47, -0.44, -0.42), (-0.25, -0.10, 0.95), (-0.9, 0.25, -0.25))
    away = key((0.56, -0.28, -0.56), (-0.10, -0.25, 0.95), (-0.9, 0.35, -0.10))
    keys = [(0.0, hang), (0.10, hang), (0.25, near), (GRIP, grip), (PULL, grip), (PULL + 0.10, off), (0.70, out), (0.84, away), (1.0, away)]
    for (t0, a), (t1, b) in zip(keys, keys[1:]):
        if t <= t1:
            k = smooth((t - t0) / (t1 - t0))
            wrist = a[0].lerp(b[0], k)
            rot = a[1].to_quaternion().slerp(b[1].to_quaternion(), k).to_matrix()
            break
    if t > 0.10:
        arm_to(arm, "L", wrist, (0.75, 0.15, -0.65), rot)
    # From PULL on the mask goes where the hand goes.
    if t <= PULL:
        _hold["mask"] = hand.matrix.inverted() @ pb["mask"].matrix
        return
    pb["mask"].matrix = hand.matrix @ _hold["mask"]
    bpy.context.view_layer.update()


ANIMS = {
    "idle-loop": (idle_pose, 72, 24),
    "walk-loop": (lambda t: walk_pose(t), 24, 24),
    "run-loop": (lambda t: walk_pose(t, stride=42, lean=30, bob=0.07, arm_swing=35, club_up=True, knee=75), 16, 16),
    "search-loop": (search_pose, 72, 24),
    "stunned-loop": (stunned_pose, 48, 16),
    "attack": (attack_pose, 20, 10),
    "sniff-loop": (sniff_pose, 60, 30),
    "roar": (roar_pose, 18, 18),
    "lunge": (lunge_pose, 21, 14),
    "grab": (grab_pose, 42, 21),
    "climb-loop": (climb_pose, 26, 26),
    "crouch_enter": (crouch_pose, 24, 12),
    "get_up": (get_up_pose, 54, 27),
    "hit_react": (hit_pose, 15, 15),
    "unmask": (None, 150, 75),
}


def bake_actions(arm):
    arm.animation_data_create()
    for name, (fn, frames, keys) in ANIMS.items():
        act = bpy.data.actions.new(name)
        act.use_fake_user = True
        arm.animation_data.action = act
        turned = {}
        for k in range(keys + 1):
            t = k / keys
            frame = 1 + t * frames
            if name == "unmask":
                unmask_pose(arm, t)
                # (The short way round from key to key.)
                for b in arm.pose.bones:
                    if k and b.rotation_quaternion.dot(turned[b.name]) < 0:
                        b.rotation_quaternion = -b.rotation_quaternion
                    turned[b.name] = b.rotation_quaternion.copy()
                pb = arm.pose.bones["mask"]
                pb.keyframe_insert("location", frame=frame)
            else:
                apply_pose(arm, fn(t % 1.0 if name.endswith("loop") else t))
            for pb in arm.pose.bones:
                pb.keyframe_insert("rotation_quaternion", frame=frame)
            arm.pose.bones["hips"].keyframe_insert("location", frame=frame)
        track = arm.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 1, act)
        strip.name = name
        arm.animation_data.action = None
    apply_pose(arm, {})


def build(coll):
    arm = make_armature(coll)
    body = body_mesh(coll)
    auto_weights(body)
    # The mask comes off (once): it, the skull under it and the face that
    # shows then (photo_head, see camper_parts) are separate meshes.
    head = head_parts(coll)
    skull = [p for p in head if p.name.startswith("cm_skull")]
    dreads = [p for p in head if p.name.startswith("cm_dread")]
    mask = [p for p in head if p not in skull + dreads]
    for p in skull + dreads:
        rigid_weights(p, "head")
    for p in mask:
        rigid_weights(p, "mask")
    import camper_parts
    face = camper_parts.photo_head(coll, "face", (0, -0.355, 1.60), 1.45, neck=False)
    cloth = clothing(coll)
    for p in cloth:
        auto_weights(p, ["hips", "thigh.L", "thigh.R", "spine", "chest", "neck", "upperarm.L", "upperarm.R", "forearm.L", "forearm.R", "shin.L", "shin.R"], keep=2)
    weapon = club(coll)
    for p in weapon:
        rigid_weights(p, "hand.R")
    nails = []
    for c, bone in claws(coll):
        rigid_weights(c, bone)
        nails.append(c)
    mesh = join([body] + dreads + cloth + weapon + nails, "caveman")
    meshes = [mesh, join(mask, "mask"), join(skull, "skull"), face]
    for m in meshes:
        m.parent = arm
        mod = m.modifiers.get("Armature") or m.modifiers.new("Armature", "ARMATURE")
        mod.object = arm
    bake_actions(arm)
    return [arm] + meshes
