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
    out.append(("boat_wreck", boat_wreck(coll)))
    out.append(("flashlight", flashlight(coll)))
    return out


def boat_wreck(coll):
    """Small wooden sailboat, holed and dismasted. Bow points to -Y (+Z in Godot)."""
    from common import mesh_object
    rnd = rng(404)
    wood = lib_mat("lib_planks", "planks")
    # Lofted hull: U-shaped sections along Y.
    sections, per = 14, 9
    length, beam, depth = 5.2, 1.9, 0.95
    verts, faces, uvs = [], [], []
    for i in range(sections + 1):
        t = i / sections
        y = -length / 2 + t * length
        taper = math.sin(math.pi * min(1.0, 0.12 + t * 0.95)) ** 0.7  # pointy bow, wider stern
        w = beam / 2 * max(0.05, taper)
        for j in range(per):
            a = math.pi * j / (per - 1)          # 0..pi: one gunwale to the other
            x = -math.cos(a) * w
            z = depth - math.sin(a) * depth * (0.75 + 0.25 * taper)
            # Bow rises.
            z += 0.35 * max(0.0, 0.25 - t) * 4 * (1 - math.sin(a) * 0.3)
            verts.append((x, y, z))
    holes = [(5, 2), (6, 2), (6, 3), (9, 6), (10, 6)]
    for i in range(sections):
        for j in range(per - 1):
            if (i, j) in holes:
                continue
            a = i * per + j
            faces.append((a, a + 1, a + per + 1, a + per))
            uvs += [(i / 3, j / 4), (i / 3, (j + 1) / 4), ((i + 1) / 3, (j + 1) / 4), ((i + 1) / 3, j / 4)]
    hull = mesh_object("wreck_hull", verts, faces, coll, uvs, smooth=True)
    sol = hull.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = 0.05
    from common import realize
    realize(hull)
    set_mat(hull, wood)
    parts = [hull]
    # Thwarts (benches), keel and a snapped mast.
    for y in (-0.6, 0.7):
        b = cube("wreck_thwart", (1.4, 0.25, 0.05), (0, y, 0.55), coll, 0.01)
        box_uv(b, 1.0)
        parts.append(set_mat(b, wood))
    keel = cube("wreck_keel", (0.1, length * 0.9, 0.15), (0, 0, 0.02), coll, 0.01)
    box_uv(keel, 1.0)
    parts.append(set_mat(keel, lib_mat("lib_planks_dark", "planks")))
    mast = tube("wreck_mast", [(0, -0.6, 0.1), (0.05, -0.6, 1.6), (0.15, -0.6, 2.2)], [0.08, 0.07, 0.06], 10, coll, 1.0)
    parts.append(set_mat(mast, lib_mat("lib_bark", "bark")))
    # Splinters at the snap.
    for k in range(5):
        a = 2 * math.pi * k / 5
        sp = tube("wreck_splinter", [(0.15 + math.cos(a) * 0.04, -0.6 + math.sin(a) * 0.04, 2.2), (0.18 + math.cos(a) * 0.05, -0.6 + math.sin(a) * 0.05, 2.2 + rnd.uniform(0.1, 0.35))], [0.02, 0.002], 4, coll, 1.0, cap=False)
        parts.append(set_mat(sp, lib_mat("lib_bark", "bark")))
    # Fallen top half of the mast with a torn sail draped over the side.
    top = tube("wreck_mast_top", [(0.2, -0.3, 0.9), (1.4, 0.8, 0.3), (2.6, 1.6, -0.1)], [0.06, 0.055, 0.05], 8, coll, 1.0)
    parts.append(set_mat(top, lib_mat("lib_bark", "bark")))
    sverts, sfaces, suvs = [], [], []
    nu, nv = 8, 6
    for u in range(nu + 1):
        for v in range(nv + 1):
            fu, fv = u / nu, v / nv
            p = Vector((0.3 + fu * 2.2, -0.2 + fu * 1.6, 0.85 - fv * 1.3))
            p += Vector((fv * 0.6, -fv * 0.3, 0)) + Vector((0, 0, math.sin(fu * 5 + fv * 3) * 0.08))
            if p.z < -0.05:
                p.z = -0.05 + (p.z + 0.05) * 0.1
            sverts.append(p)
    torn = {(2, 3), (5, 4), (6, 5), (7, 5), (3, 5)}
    for u in range(nu):
        for v in range(nv):
            if (u, v) in torn:
                continue
            a = u * (nv + 1) + v
            sfaces.append((a, a + nv + 1, a + nv + 2, a + 1))
            suvs += [(u / nu, v / nv), ((u + 1) / nu, v / nv), ((u + 1) / nu, (v + 1) / nv), (u / nu, (v + 1) / nv)]
    sail_obj = mesh_object("wreck_sail", sverts, sfaces, coll, suvs, smooth=True)
    parts.append(set_mat(sail_obj, lib_mat("lib_sail", "sail")))
    # Ropes and a broken crate spilled on the sand.
    for k in range(3):
        pts = [(rnd.uniform(-0.6, 0.6), rnd.uniform(-1.5, 1.5), 0.6)]
        for i in range(4):
            pts.append((pts[-1][0] + rnd.uniform(-0.4, 0.4), pts[-1][1] + rnd.uniform(-0.4, 0.4), max(0.05, pts[-1][2] - 0.2)))
        parts.append(set_mat(tube("wreck_rope", pts, [0.02] * 5, 6, coll, 2.0), color_mat("rope", (0.22, 0.17, 0.1), 0.9)))
    c = cube("wreck_crate", (0.6, 0.5, 0.45), (-1.4, 1.6, 0.18), coll, 0.01)
    c.rotation_euler = Euler((0.3, 0.1, 0.6))
    box_uv(c, 0.8)
    parts.append(set_mat(c, wood))
    for k in range(4):
        p = cube("wreck_plank", (0.15, 1.2, 0.04), (rnd.uniform(-2.2, 2.2), rnd.uniform(-2.5, 2.5), 0.03), coll, 0.005)
        p.rotation_euler = Euler((0, 0, rnd.uniform(0, math.pi)))
        box_uv(p, 1.0)
        parts.append(set_mat(p, wood))
    wreck = join(parts, "boat_wreck")
    # Beached: rolled onto its side a little.
    wreck.rotation_euler = Euler((0, 0.22, 0))
    from common import apply_transform
    apply_transform(wreck)
    return wreck


def flashlight(coll):
    """Handheld torch. Lens points to -Y (+Z in Godot)."""
    body = tube("torch_body", [(0, 0.12, 0), (0, -0.06, 0)], [0.022, 0.022], 16, coll, 1.0)
    head = tube("torch_head", [(0, -0.06, 0), (0, -0.1, 0), (0, -0.13, 0)], [0.024, 0.034, 0.036], 16, coll, 1.0)
    metal = color_mat("torch_metal", (0.12, 0.12, 0.13), 0.35, 0.8)
    set_mat(body, metal)
    set_mat(head, metal)
    lens = cylinder("torch_lens", 0.031, 0.006, 16, coll, (0, -0.131, 0))
    lens.rotation_euler = Euler((math.pi / 2, 0, 0))
    set_mat(lens, color_mat("torch_lens", (1.0, 0.95, 0.8), 0.1, emission=1.0))
    switch = cube("torch_switch", (0.012, 0.02, 0.008), (0, 0.0, 0.024), coll, 0.002)
    set_mat(switch, color_mat("torch_switch", (0.6, 0.1, 0.05), 0.5))
    grip = []
    for i in range(5):
        g = torus("torch_grip", 0.023, 0.003, 16, 4, coll)
        g.rotation_euler = Euler((math.pi / 2, 0, 0))
        g.location = (0, 0.03 + i * 0.018, 0)
        grip.append(set_mat(g, color_mat("torch_rubber", (0.04, 0.04, 0.04), 0.9)))
    obj = join([body, head, lens, switch] + grip, "flashlight")
    return obj
