"""Rocks, barrel, crate, skulls, bones, campfire, standing stones, monolith."""
import math

from mathutils import Euler, Vector

from common import (bevel, box_uv, color_mat, cube, cylinder, displace, ico, join, lib_mat, rng,
                    set_mat, skin_object, torus, tube, uv_sphere)


def rock(name, seed, coll, scale=(1.3, 1.0, 0.8), amount=0.35, subdiv=4):
    r = ico(name, 1.0, subdiv, coll)
    for v in r.data.vertices:
        v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2]))
    r.data.update()
    displace(r, amount, 0.9, seed, flatten_below=-0.25 * scale[2])
    displace(r, amount * 0.25, 3.0, seed + 100)
    box_uv(r, 2.0)
    return set_mat(r, lib_mat("lib_rock", "rock"))


def barrel(coll):
    # Lathe profile: bulging staves.
    pts, radii = [], []
    for i in range(9):
        t = i / 8
        pts.append((0, 0, t * 1.15))
        radii.append(0.4 + 0.07 * math.sin(math.pi * t))
    body = tube("barrel_body", pts, radii, sides=18, coll=coll, v_scale=1.0)
    # Rotate UVs so planks run vertically (staves).
    uv = body.data.uv_layers[0].data
    for d in uv:
        d.uv = (d.uv[1] * 0.9, d.uv[0] * 4.0)
    set_mat(body, lib_mat("lib_planks", "planks"))
    parts = [body]
    band = lib_mat("lib_rust_metal", "rust_metal")
    for z in (0.12, 0.42, 0.73, 1.03):
        t = z / 1.15
        b = torus("barrel_band", 0.4 + 0.07 * math.sin(math.pi * t) + 0.01, 0.022, 24, 6, coll)
        b.location.z = z
        box_uv(b, 0.5)
        parts.append(set_mat(b, band))
    return join(parts, "barrel")


def crate(coll):
    wood = lib_mat("lib_planks", "planks")
    dark = lib_mat("lib_planks_dark", "planks")
    body = cube("crate_box", (1.0, 0.8, 0.8), (0, 0, 0.4), coll, 0.01)
    box_uv(body, 0.8)
    set_mat(body, wood)
    trims = []
    for x in (-0.47, 0.47):
        for y in (-0.37, 0.37):
            t = cube("crate_post", (0.08, 0.08, 0.82), (x, y, 0.41), coll, 0.01)
            trims.append(set_mat(t, dark))
    for z in (0.04, 0.76):
        for y in (-0.41, 0.41):
            t = cube("crate_rail", (1.0, 0.04, 0.09), (0, y, z), coll, 0.008)
            trims.append(set_mat(t, dark))
    for t in trims:
        box_uv(t, 0.8)
    crate_body = join([body] + trims, "crate_body")
    lid = cube("crate_lid", (1.04, 0.84, 0.07), (0, 0, 0.84), coll, 0.01)
    box_uv(lid, 0.8)
    set_mat(lid, wood)
    slats = []
    for x in (-0.35, 0.35):
        s = cube("crate_slat", (0.1, 0.9, 0.06), (x, 0, 0.9), coll, 0.008)
        box_uv(s, 0.8)
        slats.append(set_mat(s, dark))
    # Diagonal brace and nails.
    brace = cube("crate_brace", (1.05, 0.08, 0.05), (0, 0, 0.9), coll, 0.008)
    brace.rotation_euler = Euler((0, 0, 0.62))
    box_uv(brace, 0.8)
    slats.append(set_mat(brace, dark))
    crate_lid = join([lid] + slats, "crate_lid")
    return [crate_body, crate_lid]


def skull(name, coll, scale=1.0):
    bone = lib_mat("lib_bone", "bone")
    dark = color_mat("socket_dark", (0.02, 0.015, 0.01), 1.0)
    cranium = uv_sphere(name + "_cranium", 0.12 * scale, 16, 10, coll)
    for v in cranium.data.vertices:
        v.co.y *= 1.15
        if v.co.z < -0.03 * scale:
            v.co.z *= 0.6
    cranium.data.update()
    jaw = cube(name + "_jaw", (0.14 * scale, 0.1 * scale, 0.07 * scale), (0, -0.08 * scale, -0.08 * scale), coll, 0.02 * scale)
    parts = [cranium, jaw]
    for p in parts:
        box_uv(p, 0.3)
        set_mat(p, bone)
    for sx in (-1, 1):
        e = uv_sphere(name + "_eye", 0.035 * scale, 10, 6, coll)
        e.location = (0.045 * sx * scale, -0.115 * scale, 0.0)
        parts.append(set_mat(e, dark))
    nose = uv_sphere(name + "_nose", 0.018 * scale, 8, 5, coll)
    nose.location = (0, -0.135 * scale, -0.04 * scale)
    parts.append(set_mat(nose, dark))
    return join(parts, name)


def skull_post(coll):
    stick = tube("post_stick", [(0, 0, -0.1), (0.02, 0.01, 0.8), (-0.01, 0, 1.6)], [0.045, 0.04, 0.03], 7, coll, 1.0)
    set_mat(stick, lib_mat("lib_bark", "bark"))
    s = skull("post_skull", coll)
    s.location = (0, 0, 1.72)
    s.rotation_euler = Euler((0.15, 0, 0))
    # Feathers / rags tied below.
    rag = cube("post_rag", (0.12, 0.02, 0.3), (0.05, 0, 1.38), coll)
    rag.rotation_euler = Euler((0, 0.3, 0.2))
    box_uv(rag, 0.5)
    set_mat(rag, lib_mat("lib_fur", "fur"))
    return join([stick, s, rag], "skull_post")


def long_bone(name, length, coll, r=0.025):
    shaft = tube(name, [(0, 0, 0), (0, 0, length)], [r, r * 0.85], 8, coll, 2.0)
    parts = [shaft]
    for z in (0.0, length):
        for sx in (-1, 1):
            k = uv_sphere(name + "_knob", r * 1.4, 8, 6, coll)
            k.location = (sx * r * 0.8, 0, z)
            parts.append(k)
    for p in parts:
        box_uv(p, 0.3)
        set_mat(p, lib_mat("lib_bone", "bone"))
    return join(parts, name)


def bones(coll, seed=3):
    rnd = rng(seed)
    parts = []
    for i in range(6):
        b = long_bone("bone_%d" % i, rnd.uniform(0.3, 0.5), coll)
        b.rotation_euler = Euler((math.pi / 2, 0, rnd.uniform(0, math.pi)))
        b.location = (rnd.uniform(-0.5, 0.5), rnd.uniform(-0.5, 0.5), 0.03)
        parts.append(b)
    # Rib cage arcs.
    for i in range(5):
        arc = []
        for k in range(7):
            a = math.pi * k / 6
            arc.append((math.cos(a) * 0.22, 0.6 + i * 0.07, math.sin(a) * 0.18))
        rib = tube("rib_%d" % i, arc, [0.012] * 7, 5, coll, 1.0)
        box_uv(rib, 0.3)
        parts.append(set_mat(rib, lib_mat("lib_bone", "bone")))
    s = skull("bones_skull", coll)
    s.location = (-0.3, 0.4, 0.1)
    s.rotation_euler = Euler((0.3, 0.2, 2.2))
    parts.append(s)
    return join(parts, "bones")


def campfire(coll):
    parts = []
    for k in range(9):
        a = 2 * math.pi * k / 9
        r = rock("fire_stone_%d" % k, k, coll, (0.22, 0.18, 0.14), 0.08, subdiv=2)
        r.location = (math.cos(a) * 0.85, math.sin(a) * 0.85, 0.06)
        parts.append(r)
    bark = lib_mat("lib_bark", "bark")
    for k in range(4):
        a = math.pi * k / 4 + 0.3
        d = Vector((math.cos(a), math.sin(a), 0))
        log = tube("fire_log_%d" % k, [tuple(-d * 0.55 + Vector((0, 0, 0.06))), tuple(d * 0.55 + Vector((0, 0, 0.22)))], [0.07, 0.06], 8, coll, 1.0)
        parts.append(set_mat(log, bark))
    embers = color_mat("embers", (1.0, 0.2, 0.02), 0.9, emission=2.0)
    for k in range(3):
        flame = cylinder("flame_%d" % k, 0.22 - k * 0.05, 0.5 + k * 0.15, 7, coll, (0, 0, 0.35 + k * 0.08), r2=0.0)
        flame.rotation_euler = Euler((0, 0, k * 0.6))
        parts.append(set_mat(flame, color_mat("flame", (1.0, 0.35, 0.05), 1.0, emission=2.5)))
    coal = cylinder("coals", 0.4, 0.06, 12, coll, (0, 0, 0.03))
    parts.append(set_mat(coal, embers))
    return join(parts, "campfire")


def standing_stone(coll, seed=7):
    s = cube("standing_stone", (1.0, 0.6, 2.6), (0, 0, 1.2), coll)
    # Subdivide by re-building as ico-ish: use a displaced, scaled ico.
    s2 = ico("standing_stone", 1.0, 4, coll)
    for v in s2.data.vertices:
        v.co = Vector((v.co.x * 0.55, v.co.y * 0.35, v.co.z * 1.35 + 1.2))
        v.co.z = max(v.co.z, -0.2)
    s2.data.update()
    displace(s2, 0.12, 1.5, seed)
    box_uv(s2, 2.0)
    set_mat(s2, lib_mat("lib_rock", "rock"))
    from bpy import data
    data.objects.remove(s, do_unlink=True)
    s2.name = "standing_stone"
    return s2


def monolith(coll):
    m = cube("monolith_core", (1.3, 0.7, 4.2), (0, 0, 2.1), coll, 0.05)
    box_uv(m, 2.0)
    set_mat(m, lib_mat("lib_obsidian", "rock", color=(0.15, 0.13, 0.18, 1)))
    parts = [m]
    glyph = color_mat("glyph", (0.45, 0.25, 0.9), 0.4, emission=0.7)
    rnd = rng(77)
    for i in range(9):
        g = cube("glyph_%d" % i, (rnd.uniform(0.08, 0.25), 0.02, rnd.uniform(0.05, 0.18)), (rnd.uniform(-0.45, 0.45), -0.355, 2.6 + i * 0.16), coll)
        parts.append(set_mat(g, glyph))
    # Three hollows for the crystals.
    hollow = color_mat("hollow", (0.02, 0.02, 0.03), 1.0)
    for i in range(3):
        h = cylinder("hollow_%d" % i, 0.1, 0.04, 12, coll, (-0.38 + i * 0.38, -0.36, 1.9))
        h.rotation_euler = Euler((math.pi / 2, 0, 0))
        parts.append(set_mat(h, hollow))
    obj = join(parts, "monolith")
    return obj


def log_prop(coll):
    log = tube("log", [(-1.2, 0, 0.18), (0, 0.05, 0.2), (1.2, 0, 0.16)], [0.2, 0.22, 0.18], 10, coll, 1.0)
    return set_mat(log, lib_mat("lib_bark", "bark"))


def build_all(coll):
    out = []
    for i, (seed, sc) in enumerate(((1, (1.3, 1.0, 0.8)), (2, (1.0, 1.0, 1.0)), (3, (1.6, 1.1, 0.6)))):
        out.append(("rock_%d" % i, rock("rock_%d" % i, seed, coll, sc)))
    out.append(("barrel", barrel(coll)))
    out.append(("crate", crate(coll)))
    out.append(("skull_post", skull_post(coll)))
    out.append(("bones", bones(coll)))
    out.append(("campfire", campfire(coll)))
    out.append(("standing_stone", standing_stone(coll)))
    out.append(("monolith", monolith(coll)))
    out.append(("log", log_prop(coll)))
    return out
