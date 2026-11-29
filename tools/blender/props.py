"""Rocks, barrel, crate, skulls, bones, campfire, standing stones, monolith."""
import math

from mathutils import Euler, Vector

from common import (bevel, box_uv, color_mat, cube, cylinder, displace, ico, join, lib_mat, mesh_object, rng,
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
    charred = lib_mat("lib_charred", "charred")
    # A teepee of charred logs over a bed of embers. The flames themselves are
    # drawn in the game (assets/shaders/fire.gdshader).
    for k in range(6):
        a = 2 * math.pi * k / 6 + 0.2
        foot = Vector((math.cos(a) * 0.5, math.sin(a) * 0.5, 0.05))
        tip = Vector((math.cos(a) * 0.08, math.sin(a) * 0.08, 0.62))
        log = tube("fire_log_%d" % k, [tuple(foot), tuple(foot.lerp(tip, 0.5)), tuple(tip)], [0.07, 0.065, 0.045], 10, coll, 1.2)
        parts.append(set_mat(log, charred))
    for k in range(3):
        a = math.pi * k / 3 + 0.5
        d = Vector((math.cos(a), math.sin(a), 0))
        log = tube("fire_base_%d" % k, [tuple(-d * 0.6 + Vector((0, 0, 0.07))), tuple(d * 0.6 + Vector((0, 0, 0.09)))], [0.075, 0.07], 10, coll, 1.2)
        parts.append(set_mat(log, charred))
    coal = cylinder("coals", 0.48, 0.05, 20, coll, (0, 0, 0.025))
    box_uv(coal, 0.6)
    parts.append(set_mat(coal, lib_mat("lib_embers", "embers")))
    for k in range(14):
        a = k * 2.4
        r = 0.15 + 0.3 * ((k * 37) % 10) / 10
        ember = cube("ember", (0.07, 0.06, 0.04), (math.cos(a) * r, math.sin(a) * r, 0.06), coll, 0.01)
        ember.rotation_euler = Euler((0.3 * k, 0.2, a))
        box_uv(ember, 0.2)
        parts.append(set_mat(ember, lib_mat("lib_embers", "embers")))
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


def _lathe(name, profile, coll, segments=40):
    """Revolves a (radius, height) profile around Z."""
    verts, faces = [], []
    n = len(profile)
    for s in range(segments):
        a = 2 * math.pi * s / segments
        for r, z in profile:
            verts.append((r * math.cos(a), r * math.sin(a), z))
    for s in range(segments):
        s2 = (s + 1) % segments
        for i in range(n - 1):
            faces.append((s * n + i, s2 * n + i, s2 * n + i + 1, s * n + i + 1))
    return mesh_object(name, verts, faces, coll, smooth=True)


def toilet(coll):
    """An old squat-backed porcelain toilet (the bunker latrine): a lathed
    pedestal and bowl, an oval rim, a cracked seat and lid, a high cistern
    on the wall with its down pipe and pull chain. Front = -Y (+Z in Godot)."""
    porcelain = lib_mat("lib_porcelain", None, color=(0.86, 0.84, 0.78, 1))
    seat_mat = color_mat("toilet_seat", (0.16, 0.12, 0.09), 0.5)
    metal = lib_mat("lib_rust_metal", "rust_metal")
    parts = []
    # Pedestal flaring into the bowl (profile: radius, height).
    ped = _lathe("toilet_pedestal", [(0.0, 0.0), (0.17, 0.0), (0.15, 0.06), (0.12, 0.2), (0.14, 0.3),
                                     (0.2, 0.36), (0.22, 0.4), (0.215, 0.41), (0.17, 0.4), (0.08, 0.3), (0.0, 0.28)], coll)
    ped.scale = (1.0, 1.3, 1.0)
    parts.append(set_mat(ped, porcelain))
    # Seat and lid (lid raised against the cistern pipe).
    seat = _lathe("toilet_seat", [(0.15, 0.415), (0.225, 0.415), (0.228, 0.432), (0.15, 0.432)], coll)
    seat.scale = (1.0, 1.3, 1.0)
    parts.append(set_mat(seat, seat_mat))
    lid = _lathe("toilet_lid", [(0.0, 0.0), (0.225, 0.0), (0.225, 0.018), (0.0, 0.018)], coll)
    lid.scale = (1.0, 1.3, 1.0)
    lid.rotation_euler = (math.radians(-100), 0, 0)
    lid.location = (0, 0.29, 0.43)
    parts.append(set_mat(lid, seat_mat))
    # Back block and the down pipe to a high cistern.
    back = cube("toilet_back", (0.3, 0.12, 0.16), (0, 0.24, 0.35), coll, 0.02)
    parts.append(set_mat(back, porcelain))
    pipe = cylinder("toilet_pipe", 0.025, 1.1, 12, coll, (0, 0.3, 0.95))
    parts.append(set_mat(pipe, metal))
    tank = cube("toilet_cistern", (0.46, 0.16, 0.26), (0, 0.33, 1.6), coll, 0.02)
    parts.append(set_mat(tank, porcelain))
    chain = cylinder("toilet_chain", 0.004, 0.5, 6, coll, (0.2, 0.25, 1.25))
    parts.append(set_mat(chain, metal))
    handle = cube("toilet_handle", (0.03, 0.03, 0.08), (0.2, 0.25, 0.98), coll)
    parts.append(set_mat(handle, seat_mat))
    return join(parts, "toilet")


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
    wreck, patch, nails = boat_wreck(coll)
    out.append(("boat_wreck", wreck))
    out.append(("wreck_patch", patch))
    out.append(("wreck_nails", nails))
    out.append(("boat_intact", boat_intact(coll)))
    out.append(("flashlight", flashlight(coll)))
    out.append(("toilet", toilet(coll)))
    return out


# The hull of the boat you came in: a loft of U-shaped sections along Y.
HULL_SECTIONS, HULL_PER = 14, 9
HULL_LENGTH, HULL_BEAM, HULL_DEPTH = 5.2, 1.9, 0.95
# The cells of the hole stove in on the port side (-X), up the side.
HULL_HOLES = [(4, 1), (5, 0), (6, 0), (5, 1), (6, 1), (7, 1)]


def _hull_verts():
    sections, per = HULL_SECTIONS, HULL_PER
    length, beam, depth = HULL_LENGTH, HULL_BEAM, HULL_DEPTH
    verts = []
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
    return verts


def _set_origin(obj, point):
    """Moves an object's origin to `point` without moving its geometry."""
    p = Vector(point)
    for v in obj.data.vertices:
        v.co -= p
    obj.data.update()
    obj.location = p
    return obj


def boat_intact(coll):
    """The same boat before the storm broke it (the intro): whole mast and
    sail, and the planks that the lightning blows out of the port side, as
    separate parts the game can break off: `hull`, `plank_0..5`, `mast_top`
    (its origin is the point where it snaps)."""
    from common import mesh_object, realize
    wood = lib_mat("lib_planks", "planks")
    sections, per = HULL_SECTIONS, HULL_PER
    verts = _hull_verts()
    faces, uvs = [], []
    for i in range(sections):
        for j in range(per - 1):
            if (i, j) in HULL_HOLES:
                continue
            a = i * per + j
            faces.append((a, a + 1, a + per + 1, a + per))
            uvs += [(i / 3, j / 4), (i / 3, (j + 1) / 4), ((i + 1) / 3, (j + 1) / 4), ((i + 1) / 3, j / 4)]
    hull = mesh_object("intact_hull", verts, faces, coll, uvs, smooth=True)
    sol = hull.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = 0.05
    realize(hull)
    set_mat(hull, wood)
    parts = [hull]
    for y in (-0.6, 0.7):
        b = cube("intact_thwart", (1.4, 0.25, 0.05), (0, y, 0.55), coll, 0.01)
        box_uv(b, 1.0)
        parts.append(set_mat(b, wood))
    keel = cube("intact_keel", (0.1, HULL_LENGTH * 0.9, 0.15), (0, 0, 0.02), coll, 0.01)
    box_uv(keel, 1.0)
    parts.append(set_mat(keel, lib_mat("lib_planks_dark", "planks")))
    low = tube("intact_mast_low", [(0, -0.6, 0.1), (0, -0.6, 2.2)], [0.08, 0.072], 10, coll, 1.0)
    parts.append(set_mat(low, lib_mat("lib_bark", "bark")))
    parts += outboard_motor(coll, Vector((0, HULL_LENGTH / 2 + 0.08, 0.8)))
    hull = join(parts, "hull")
    # The planks over what becomes the hole, one object per plank.
    planks = []
    for k, (i, j) in enumerate(HULL_HOLES):
        a = i * per + j
        quad = [verts[a], verts[a + 1], verts[a + per + 1], verts[a + per]]
        pl = mesh_object("plank_%d" % k, quad, [(0, 1, 2, 3)], coll, [(0, 0), (0, 0.25), (0.33, 0.25), (0.33, 0)], smooth=False)
        s2 = pl.modifiers.new("Solidify", "SOLIDIFY")
        s2.thickness = 0.05
        realize(pl)
        set_mat(pl, wood)
        centre = sum((Vector(q) for q in quad), Vector()) / 4.0
        planks.append(_set_origin(pl, centre))
    # The top of the mast with its boom and sail; it snaps at 2.2 m.
    top = tube("intact_mast_top", [(0, -0.6, 2.2), (0, -0.6, 4.6)], [0.072, 0.05], 10, coll, 1.0)
    set_mat(top, lib_mat("lib_bark", "bark"))
    boom = tube("intact_boom", [(0, -0.6, 2.45), (0, 1.5, 2.3)], [0.05, 0.04], 8, coll, 1.0)
    set_mat(boom, lib_mat("lib_bark", "bark"))
    sverts, sfaces, suvs = [], [], []
    nu, nv = 6, 6
    for u in range(nu + 1):
        for v in range(nv + 1):
            fu, fv = u / nu, v / nv
            y = -0.55 + fu * 2.0 * (1.0 - fv * 0.9)
            z = 2.5 + fv * 2.0
            x = math.sin(fu * math.pi) * 0.18 * (1.0 - fv * 0.6)
            sverts.append((x, y, z))
    for u in range(nu):
        for v in range(nv):
            a = u * (nv + 1) + v
            sfaces.append((a, a + nv + 1, a + nv + 2, a + 1))
            suvs += [(u / nu, v / nv), ((u + 1) / nu, v / nv), ((u + 1) / nu, (v + 1) / nv), (u / nu, (v + 1) / nv)]
    sail = mesh_object("intact_sail", sverts, sfaces, coll, suvs, smooth=True)
    set_mat(sail, lib_mat("lib_sail", "sail"))
    mast_top = join([top, boom, sail], "mast_top")
    _set_origin(mast_top, (0, -0.6, 2.2))
    return [hull] + planks + [mast_top]


def boat_wreck(coll):
    """Small wooden sailboat, holed and dismasted. Bow points to -Y (+Z in Godot)."""
    from common import mesh_object
    rnd = rng(404)
    wood = lib_mat("lib_planks", "planks")
    sections, per = HULL_SECTIONS, HULL_PER
    length, beam, depth = HULL_LENGTH, HULL_BEAM, HULL_DEPTH
    verts = _hull_verts()
    faces, uvs = [], []
    holes = HULL_HOLES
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
    # Splintered plank ends sticking into the hole.
    hole_edge = set()
    for (i, j) in holes:
        for (di, dj) in ((0, 0), (1, 0), (0, 1), (1, 1)):
            hole_edge.add((i + di, j + dj))
    for (i, j) in sorted(hole_edge):
        a = i * per + j
        if a >= len(verts):
            continue
        base = Vector(verts[a])
        inward = (Vector((0, base.y, depth)) - base).normalized()
        for k in range(2):
            tip = base + inward * rnd.uniform(0.08, 0.2) + Vector((0, rnd.uniform(-0.12, 0.12), rnd.uniform(-0.08, 0.08)))
            sp = tube("wreck_shard", [tuple(base), tuple(tip)], [0.025, 0.003], 4, coll, 1.0, cap=False)
            parts.append(set_mat(sp, wood))
    parts += outboard_motor(coll, Vector((0, length / 2 + 0.08, 0.8)))
    wreck = join(parts, "boat_wreck")

    # Patch (planks over the hole) and its nails, in the hull's own shape.
    def lift(v, amount):
        v = Vector(v)
        c = Vector((0, v.y, depth))
        return v + (v - c).normalized() * amount
    pv, pf, pu = [], [], []
    for (i, j) in holes:
        a = i * per + j
        quad = [verts[a], verts[a + 1], verts[a + per + 1], verts[a + per]]
        base = len(pv)
        pv += [lift(q, 0.06) for q in quad]
        pf.append((base, base + 1, base + 2, base + 3))
        pu += [(0, 0), (0, 0.5), (0.5, 0.5), (0.5, 0)]
    patch = mesh_object("wreck_patch", pv, pf, coll, pu, smooth=False)
    sol = patch.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = 0.04
    realize(patch)
    box_uv(patch, 0.8)
    set_mat(patch, lib_mat("lib_planks_fresh", "planks"))
    # Nails in three groups: each hammer blow in the game drives one group in.
    groups = [[], [], []]
    nail_mat = color_mat("nail", (0.55, 0.55, 0.58), 0.3, 0.9)
    k = 0
    for (i, j) in holes:
        a = i * per + j
        for corner in (verts[a], verts[a + per + 1]):
            p = lift(corner, 0.11)
            n = cylinder("nail", 0.012, 0.03, 6, coll, tuple(p))
            groups[k % 3].append(set_mat(n, nail_mat))
            k += 1
    nail_objs = [join(g, "wreck_nails_%d" % gi) for gi, g in enumerate(groups)]
    # Beached: rolled onto its side a little (same for all of them).
    from common import apply_transform
    for o in [wreck, patch] + nail_objs:
        o.rotation_euler = Euler((0, 0.3, 0))
        apply_transform(o)
    return [wreck, patch, nail_objs]


def outboard_motor(coll, mount):
    """Old outboard motor clamped to the transom (pointing aft = +Y)."""
    grey = color_mat("motor_grey", (0.16, 0.17, 0.18), 0.45, 0.6)
    rust = lib_mat("lib_rust_metal", "rust_metal")
    cowl = cube("motor_cowl", (0.34, 0.42, 0.4), tuple(mount + Vector((0, 0.18, 0.3))), coll, 0.06)
    box_uv(cowl, 0.5)
    set_mat(cowl, rust)
    cap = cube("motor_cap", (0.3, 0.38, 0.08), tuple(mount + Vector((0, 0.18, 0.53))), coll, 0.03)
    set_mat(cap, grey)
    shaft = tube("motor_shaft", [tuple(mount + Vector((0, 0.2, 0.1))), tuple(mount + Vector((0, 0.2, -0.75)))], [0.05, 0.045], 10, coll)
    set_mat(shaft, grey)
    gear = tube("motor_gear", [tuple(mount + Vector((0, 0.05, -0.8))), tuple(mount + Vector((0, 0.4, -0.8)))], [0.07, 0.04], 10, coll)
    set_mat(gear, grey)
    parts = [cowl, cap, shaft, gear]
    for k in range(3):
        a = 2 * math.pi * k / 3
        blade = cube("motor_blade", (0.03, 0.02, 0.16), tuple(mount + Vector((math.cos(a) * 0.08, 0.42, -0.8 + math.sin(a) * 0.08))), coll, 0.005)
        blade.rotation_euler = Euler((0, a, 0.4))
        parts.append(set_mat(blade, grey))
    tiller = tube("motor_tiller", [tuple(mount + Vector((0, 0.0, 0.25))), tuple(mount + Vector((0.05, -0.6, 0.35)))], [0.025, 0.02], 8, coll)
    parts.append(set_mat(tiller, color_mat("rubber", (0.04, 0.04, 0.04), 0.9)))
    clamp = cube("motor_clamp", (0.2, 0.12, 0.2), tuple(mount + Vector((0, -0.02, 0.0))), coll, 0.01)
    parts.append(set_mat(clamp, grey))
    return parts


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
