"""The camper: the two players in co-op, as the other one sees them.

One 17-bone rig (the caveman's proportions of bones, so the ragdoll limits
fit), animated in code, with every piece of the character creator on it
(camper_parts.py): heads, hair, clothes, gear. The game shows the pieces of
each player's look. Faces -Y in Blender (+Z in Godot). The right hand holds
the flashlight in every movement animation, as in first person.

Animations: idle, walk, run, crouch_idle, crouch_walk, fall, climb,
downed, relax (all looping), jump, land, interact, revive, get_up.
"""
import math

import bpy
from mathutils import Quaternion, Vector

from camper_parts import build_parts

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


def V(name):
    return Vector(J[name])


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
    add(p, "upperarm.R", X, -16 + bob)
    add(p, "upperarm.R", Y, -4)
    add(p, "upperarm.R", Z, 6)
    # Twist first (the hand grips the torch from the side, thumb up), then
    # bend the elbow.
    p.setdefault("forearm.R", []).insert(0, (Z, -80))
    add(p, "forearm.R", X, -72)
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


def relax_pose(t):
    """Standing around (the menu, the dressing room): the torch hangs."""
    p = stand(1)
    b = math.sin(2 * math.pi * t * 2)
    s = math.sin(2 * math.pi * t)
    add(p, "chest", X, 1.4 * b)
    add(p, "chest", Z, 2.5 * s)
    add(p, "neck", Z, 7 * s)
    add(p, "head", Y, 2 * s)
    add(p, "hips", Y, 1.5 * s)
    add(p, "upperarm.L", X, 4 + 1.5 * b)
    add(p, "upperarm.L", Y, -10)
    add(p, "forearm.L", X, -14)
    add(p, "upperarm.R", X, 2 - 1.5 * b)
    add(p, "upperarm.R", Y, 12)
    add(p, "forearm.R", X, -26)
    p["hips_offset"] = (0.004 * s, 0, -0.003 + 0.002 * b)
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
    "relax-loop": (relax_pose, 120, 30),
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


# How far each joint is from the outside of the body (it can't sink lower).
SOLID = [("foot." + s, "head", .088) for s in "LR"] + [("foot." + s, "tail", .018) for s in "LR"] + [("shin." + s, "head", .065) for s in "LR"] \
    + [("thigh." + s, "head", .11) for s in "LR"] + [("upperarm." + s, "head", .07) for s in "LR"] + [("spine", "head", .10)]
# On the ground: resting on it exactly. Moving: only kept from sinking in.
RESTING = ("idle", "relax", "crouch_idle", "revive", "get_up", "land", "interact", "downed")
MOVING = ("walk", "run", "crouch_walk")


def to_ground(arm, name):
    """Lifts or lowers the hips so the lowest part of him is on the floor."""
    kind = name.replace("-loop", "")
    if kind not in RESTING + MOVING:
        return
    bpy.context.view_layer.update()
    low = min(getattr(arm.pose.bones[b], end).z - r for b, end, r in SOLID)
    if kind in RESTING or low < 0:
        rest = arm.data.bones["hips"].matrix_local.to_3x3()
        arm.pose.bones["hips"].location += rest.inverted() @ Vector((0, 0, -low))


def bake_actions(arm):
    arm.animation_data_create()
    for name, (fn, frames, keys) in ANIMS.items():
        act = bpy.data.actions.new(name)
        act.use_fake_user = True
        arm.animation_data.action = act
        for k in range(keys + 1):
            t = k / keys
            apply_pose(arm, fn(t % 1.0 if name.endswith("loop") else t))
            to_ground(arm, name)
            for pb in arm.pose.bones:
                pb.keyframe_insert("rotation_quaternion", frame=1 + t * frames)
            arm.pose.bones["hips"].keyframe_insert("location", frame=1 + t * frames)
        track = arm.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 1, act)
        strip.name = name
        arm.animation_data.action = None
    apply_pose(arm, {})


def build(coll, name="camper"):
    arm = make_armature(coll, name)
    parts, lens = build_parts(coll, J)
    for p in parts:
        p.parent = arm
        p.modifiers.new("Armature", "ARMATURE").object = arm
    bake_actions(arm)
    # For SurvivorBody.TORCH_REST (Godot's axes: Y up, +Z forward).
    print("  torch lens at Vector3(%.3f, %.3f, %.3f)" % (lens.x, lens.z, -lens.y))
    return [arm] + parts
