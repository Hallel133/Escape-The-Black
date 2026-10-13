"""The pickup items and the food. Origin at the bottom so they sit on the ground."""
import math

from mathutils import Euler, Vector

from common import (bevel, box_uv, color_mat, cube, cylinder, join, lib_mat, rng, set_mat, torus, tube, uv_sphere)


def _wood():
    return lib_mat("lib_planks", "planks")


def hammer(coll):
    handle = tube("hammer_handle", [(0, -0.2, 0.03), (0, 0.0, 0.032), (0, 0.2, 0.03)], [0.022, 0.02, 0.018], 8, coll, 2.0)
    set_mat(handle, _wood())
    head = cube("hammer_head", (0.2, 0.05, 0.05), (0, 0.21, 0.035), coll, 0.008)
    set_mat(head, color_mat("steel", (0.45, 0.46, 0.48), 0.35, 0.9))
    claw = cube("hammer_claw", (0.08, 0.04, 0.035), (-0.12, 0.21, 0.045), coll, 0.006)
    claw.rotation_euler = Euler((0, 0.5, 0))
    set_mat(claw, color_mat("steel", (0.45, 0.46, 0.48), 0.35, 0.9))
    return join([handle, head, claw], "hammer")


def planks(coll):
    parts = []
    for i in range(3):
        p = cube("plank_%d" % i, (1.0, 0.18, 0.04), (0, (i - 1) * 0.05, 0.02 + i * 0.042), coll, 0.006)
        p.rotation_euler = Euler((0, 0, (i - 1) * 0.08))
        box_uv(p, 1.0)
        parts.append(set_mat(p, _wood()))
    return join(parts, "planks")


def fuel(coll):
    red = color_mat("jerry_red", (0.62, 0.06, 0.04), 0.5)
    body = cube("jerry_body", (0.32, 0.16, 0.44), (0, 0, 0.22), coll, 0.025)
    set_mat(body, red)
    parts = [body]
    for sx in (-1, 1):
        rib = cube("jerry_x", (0.04, 0.012, 0.42), (0, -0.081, 0.22), coll, 0.004)
        rib.rotation_euler = Euler((0, 0.6 * sx, 0))
        parts.append(set_mat(rib, red))
    handle = cube("jerry_handle", (0.2, 0.05, 0.03), (-0.02, 0, 0.47), coll, 0.008)
    parts.append(set_mat(handle, red))
    spout = cylinder("jerry_spout", 0.025, 0.08, 10, coll, (0.11, 0, 0.47))
    parts.append(set_mat(spout, color_mat("black_plastic", (0.05, 0.05, 0.05), 0.7)))
    return join(parts, "fuel")


def battery(coll):
    body = cube("bat_body", (0.34, 0.18, 0.2), (0, 0, 0.1), coll, 0.012)
    set_mat(body, color_mat("black_plastic", (0.05, 0.05, 0.05), 0.7))
    lid = cube("bat_lid", (0.35, 0.19, 0.03), (0, 0, 0.2), coll, 0.006)
    set_mat(lid, color_mat("grey_plastic", (0.2, 0.2, 0.21), 0.6))
    label = cube("bat_label", (0.2, 0.002, 0.08), (0, -0.091, 0.1), coll)
    set_mat(label, color_mat("bat_label", (0.85, 0.7, 0.1), 0.6))
    pos = cylinder("bat_pos", 0.022, 0.04, 10, coll, (0.11, 0, 0.235))
    set_mat(pos, color_mat("term_red", (0.8, 0.08, 0.05), 0.4, emission=0.4))
    neg = cylinder("bat_neg", 0.022, 0.04, 10, coll, (-0.11, 0, 0.235))
    set_mat(neg, color_mat("term_blue", (0.08, 0.15, 0.8), 0.4, emission=0.4))
    return join([body, lid, label, pos, neg], "battery")


def wire(coll):
    pts, radii = [], []
    for i in range(80):
        a = i * 0.5
        r = 0.12 + 0.02 * math.sin(i * 0.9)
        pts.append((math.cos(a) * r, math.sin(a) * r, 0.015 + i * 0.0012))
        radii.append(0.008)
    coil = tube("wire_coil", pts, radii, 5, coll, 1.0)
    set_mat(coil, color_mat("copper", (0.72, 0.4, 0.2), 0.3, 1.0))
    tail = tube("wire_tail", [(0.12, 0, 0.1), (0.25, 0.05, 0.02), (0.35, -0.02, 0.01)], [0.008] * 3, 5, coll)
    set_mat(tail, color_mat("copper", (0.72, 0.4, 0.2), 0.3, 1.0))
    return join([coil, tail], "wire")


def booster(coll):
    grey = color_mat("booster_grey", (0.4, 0.42, 0.43), 0.5, 0.6)
    body = cube("boost_body", (0.26, 0.2, 0.15), (0, 0, 0.075), coll, 0.012)
    set_mat(body, grey)
    parts = [body]
    for i in range(5):
        f = cube("boost_fin", (0.008, 0.2, 0.05), (-0.1 + i * 0.05, 0, 0.17), coll)
        parts.append(set_mat(f, grey))
    ant = tube("boost_ant", [(0.09, 0.06, 0.15), (0.09, 0.06, 0.55)], [0.008, 0.005], 6, coll)
    parts.append(set_mat(ant, color_mat("steel", (0.45, 0.46, 0.48), 0.35, 0.9)))
    tip = uv_sphere("boost_tip", 0.015, 8, 5, coll)
    tip.location = (0.09, 0.06, 0.56)
    parts.append(set_mat(tip, color_mat("led_red", (1.0, 0.05, 0.02), 0.3, emission=1.5)))
    led = uv_sphere("boost_led", 0.018, 8, 5, coll)
    led.location = (-0.08, -0.1, 0.1)
    parts.append(set_mat(led, color_mat("led_green", (0.1, 1.0, 0.2), 0.3, emission=1.5)))
    return join(parts, "booster")


def crystal(coll):
    mat = color_mat("crystal", (0.55, 0.2, 1.0), 0.1, emission=0.9)
    parts = []
    specs = [(0, 0, 0.0, 0.07, 0.36), (0.07, 0.03, 0.4, 0.045, 0.22), (-0.06, 0.04, -0.45, 0.04, 0.2),
             (0.02, -0.07, 0.3, 0.035, 0.16), (-0.04, -0.05, -0.2, 0.03, 0.13)]
    for i, (x, y, tilt, r, h) in enumerate(specs):
        shaft = cylinder("cry_%d" % i, r, h, 6, coll, (0, 0, h / 2))
        tip = cylinder("cry_tip_%d" % i, r, r * 2.2, 6, coll, (0, 0, h + r * 1.1), r2=0.0)
        p = join([shaft, tip], "cry_%d" % i)
        p.location = (x, y, 0)
        p.rotation_euler = Euler((tilt, tilt * 0.5, i))
        parts.append(set_mat(p, mat))
    base = uv_sphere("cry_base", 0.08, 8, 5, coll)
    base.scale = (1, 1, 0.4)
    parts.append(set_mat(base, lib_mat("lib_rock", "rock")))
    return join(parts, "crystal")


def key(coll):
    brass = color_mat("brass", (0.75, 0.55, 0.2), 0.35, 1.0)
    ring = torus("key_ring", 0.035, 0.009, 20, 6, coll)
    ring.rotation_euler = Euler((math.pi / 2, 0, 0))
    ring.location = (0, -0.1, 0.045)
    shaft = tube("key_shaft", [(0, -0.065, 0.045), (0, 0.11, 0.045)], [0.008, 0.008], 6, coll)
    parts = [ring, shaft]
    for i, h in enumerate((0.03, 0.02, 0.035)):
        t = cube("key_tooth", (0.008, 0.012, h), (0, 0.075 + i * 0.015, 0.045 - h / 2), coll)
        parts.append(t)
    for p in parts:
        set_mat(p, brass)
    return join(parts, "key")


def crowbar(coll):
    pts = [(0, -0.36, 0.025), (0, 0.25, 0.025), (0, 0.33, 0.04), (0, 0.37, 0.09), (0, 0.34, 0.14), (0, 0.29, 0.15)]
    bar = tube("crowbar_bar", pts, [0.016] * len(pts), 8, coll)
    set_mat(bar, color_mat("crowbar_red", (0.65, 0.08, 0.06), 0.45, 0.5))
    tip = cube("crowbar_tip", (0.04, 0.05, 0.012), (0, -0.39, 0.02), coll, 0.004)
    tip.rotation_euler = Euler((0.3, 0, 0))
    set_mat(tip, color_mat("steel", (0.45, 0.46, 0.48), 0.35, 0.9))
    return join([bar, tip], "crowbar")


def flaregun(coll):
    orange = color_mat("flare_orange", (0.95, 0.4, 0.04), 0.5, emission=0.3)
    barrel = cylinder("fg_barrel", 0.03, 0.26, 14, coll, (0, -0.03, 0.12))
    barrel.rotation_euler = Euler((math.pi / 2, 0, 0))
    body = cube("fg_body", (0.06, 0.1, 0.08), (0, 0.13, 0.11), coll, 0.01)
    grip = cube("fg_grip", (0.05, 0.06, 0.14), (0, 0.17, 0.04), coll, 0.012)
    grip.rotation_euler = Euler((-0.35, 0, 0))
    guard = torus("fg_guard", 0.03, 0.006, 12, 5, coll)
    guard.rotation_euler = Euler((0, math.pi / 2, 0))
    guard.location = (0, 0.11, 0.05)
    parts = [barrel, body, grip, guard]
    for p in parts:
        set_mat(p, orange)
    muzzle = cylinder("fg_muzzle", 0.022, 0.01, 12, coll, (0, -0.165, 0.12))
    muzzle.rotation_euler = Euler((math.pi / 2, 0, 0))
    parts.append(set_mat(muzzle, color_mat("black_plastic", (0.05, 0.05, 0.05), 0.7)))
    return join(parts, "flaregun")


STEEL = ((0.45, 0.46, 0.48), 0.35, 0.9)


def nails(coll):
    """A small cardboard box of nails, a few spilling out."""
    box = cube("nails_box", (0.16, 0.1, 0.07), (0, 0, 0.035), coll, 0.004)
    set_mat(box, color_mat("cardboard", (0.55, 0.42, 0.25), 0.9))
    label = cube("nails_label", (0.1, 0.002, 0.04), (0, -0.051, 0.035), coll)
    parts = [box, set_mat(label, color_mat("nails_label", (0.8, 0.12, 0.08), 0.6))]
    steel = color_mat("steel", *STEEL)
    for i in range(7):
        a = i * 0.9
        n = tube("nail", [(0.1 + math.cos(a) * 0.04, math.sin(a) * 0.05, 0.006), (0.16 + math.cos(a) * 0.06, math.sin(a) * 0.08, 0.006)], [0.004, 0.003], 5, coll)
        head = cylinder("nail_head", 0.007, 0.003, 8, coll, (0.1 + math.cos(a) * 0.04, math.sin(a) * 0.05, 0.006))
        head.rotation_euler = Euler((0, math.pi / 2, a))
        parts += [set_mat(n, steel), set_mat(head, steel)]
    return join(parts, "nails")


def sparkplug(coll):
    steel = color_mat("steel", *STEEL)
    ceramic = color_mat("ceramic", (0.92, 0.9, 0.86), 0.25)
    parts = [set_mat(tube("plug_thread", [(0, 0, 0.0), (0, 0, 0.03)], [0.009, 0.009], 10, coll), steel)]
    hexn = cylinder("plug_hex", 0.014, 0.018, 6, coll, (0, 0, 0.04))
    parts.append(set_mat(hexn, steel))
    parts.append(set_mat(tube("plug_body", [(0, 0, 0.05), (0, 0, 0.1)], [0.01, 0.007], 12, coll), ceramic))
    parts.append(set_mat(tube("plug_top", [(0, 0, 0.1), (0, 0, 0.115)], [0.005, 0.005], 8, coll), steel))
    plug = join(parts, "sparkplug")
    plug.rotation_euler = Euler((math.pi / 2, 0, 0.4))
    plug.location = (0, 0, 0.016)
    return plug


def fuse(coll):
    """Old glass cartridge fuse with brass caps (and a spare in a paper sleeve)."""
    brass = color_mat("brass", (0.75, 0.55, 0.2), 0.35, 1.0)
    glass = color_mat("fuse_glass", (0.75, 0.85, 0.85), 0.05, emission=0.15)
    parts = []
    for k, y in enumerate((-0.025, 0.025)):
        body = tube("fuse_glass", [(-0.04, y, 0.013), (0.04, y, 0.013)], [0.011, 0.011], 12, coll)
        parts.append(set_mat(body, glass))
        for x in (-0.045, 0.045):
            parts.append(set_mat(tube("fuse_cap", [(x - 0.008, y, 0.013), (x + 0.008, y, 0.013)], [0.013, 0.013], 12, coll), brass))
        parts.append(set_mat(tube("fuse_wire", [(-0.04, y, 0.013), (0.04, y, 0.013)], [0.0012, 0.0012], 4, coll), brass))
    sleeve = cube("fuse_sleeve", (0.13, 0.11, 0.004), (0, 0, 0.002), coll)
    parts.append(set_mat(sleeve, color_mat("paper", (0.82, 0.78, 0.66), 0.95)))
    return join(parts, "fuse")


def idol(coll):
    """A squat stone idol with a bone crown and glowing eyes."""
    from common import skin_object
    verts = [(0, 0, 0.0), (0, 0, 0.1), (0, 0, 0.2), (0, 0, 0.27), (0.07, 0, 0.14), (-0.07, 0, 0.14)]
    edges = [(0, 1), (1, 2), (2, 3), (1, 4), (1, 5)]
    radii = [0.07, 0.075, 0.065, 0.045, 0.03, 0.03]
    body = skin_object("idol_body", verts, edges, radii, 2, coll)
    set_mat(body, lib_mat("lib_obsidian", "rock"))
    parts = [body]
    for x in (-0.025, 0.025):
        e = uv_sphere("idol_eye", 0.011, 8, 5, coll)
        e.location = (x, -0.058, 0.215)
        parts.append(set_mat(e, color_mat("idol_eye", (1.0, 0.25, 0.05), 0.3, emission=3.0)))
    for i in range(5):
        a = math.pi * (0.15 + 0.7 * i / 4)
        h = tube("idol_horn", [(math.cos(a) * 0.04, 0.0, 0.26), (math.cos(a) * 0.07, 0.0, 0.33 + 0.02 * math.sin(a))], [0.008, 0.002], 5, coll)
        parts.append(set_mat(h, lib_mat("lib_bone", "bone")))
    return join(parts, "idol")


def machete(coll):
    blade_mat = color_mat("machete_blade", (0.5, 0.5, 0.52), 0.3, 0.9)
    verts, faces = [], []
    pts = [(-0.02, 0.0), (0.42, 0.0), (0.52, 0.035), (0.48, 0.06), (-0.02, 0.045)]
    for z in (0.008, 0.016):
        for (x, y) in pts:
            verts.append((x, y, z))
    n = len(pts)
    faces.append(tuple(range(n)))
    faces.append(tuple(reversed(range(n, 2 * n))))
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, n + j, n + i))
    from common import mesh_object
    blade = mesh_object("machete_blade", verts, faces, coll)
    set_mat(blade, blade_mat)
    grip = cube("machete_grip", (0.15, 0.035, 0.03), (-0.1, 0.022, 0.016), coll, 0.008)
    set_mat(grip, color_mat("machete_grip", (0.12, 0.08, 0.05), 0.8))
    guard = cube("machete_guard", (0.012, 0.06, 0.03), (-0.025, 0.022, 0.016), coll, 0.003)
    set_mat(guard, color_mat("steel", *STEEL))
    return join([blade, grip, guard], "machete")


def rope(coll):
    """A coil of thick rope."""
    pts, radii = [], []
    for i in range(70):
        a = i * 0.42
        r = 0.13 + 0.025 * (i // 15)
        pts.append((math.cos(a) * r, math.sin(a) * r, 0.02 + 0.012 * math.sin(i * 0.7)))
        radii.append(0.018)
    coil = tube("rope_coil", pts, radii, 6, coll, 6.0)
    set_mat(coil, lib_mat("lib_rope", "rope"))
    tail = tube("rope_tail", [pts[-1], (0.3, 0.05, 0.02), (0.38, -0.08, 0.018)], [0.018] * 3, 6, coll, 6.0)
    set_mat(tail, lib_mat("lib_rope", "rope"))
    return join([coil, tail], "rope")


def tarp(coll):
    """A folded canvas tarp tied with string."""
    body = cube("tarp_body", (0.5, 0.35, 0.12), (0, 0, 0.06), coll, 0.03)
    from common import displace
    body.modifiers.new("sub", "SUBSURF").levels = 2
    from common import realize
    realize(body)
    displace(body, 0.012, 0.15, seed=4)
    box_uv(body, 1.5)
    set_mat(body, lib_mat("lib_sail", "sail"))
    parts = [body]
    for x in (-0.12, 0.12):
        t = torus("tarp_tie", 0.19, 0.006, 16, 4, coll)
        t.rotation_euler = Euler((math.pi / 2, 0, math.pi / 2))
        t.scale = (0.4, 1.0, 1.0)
        t.location = (x, 0, 0.06)
        parts.append(set_mat(t, color_mat("string", (0.3, 0.25, 0.15), 0.9)))
    return join(parts, "tarp")


def lens(coll):
    """A Fresnel lighthouse lens panel: ribbed glass in a brass frame."""
    brass = color_mat("brass", (0.75, 0.55, 0.2), 0.35, 1.0)
    glass = color_mat("lens_glass", (0.7, 0.9, 1.0), 0.02, emission=0.35)
    parts = []
    for i in range(5):
        r = 0.04 + i * 0.045
        ring = torus("lens_ring", r, 0.014, 32, 6, coll)
        ring.scale = (1, 1, 1.6 - i * 0.15)
        parts.append(set_mat(ring, glass))
    disc = cylinder("lens_core", 0.04, 0.03, 20, coll)
    parts.append(set_mat(disc, glass))
    frame = torus("lens_frame", 0.25, 0.016, 32, 6, coll)
    parts.append(set_mat(frame, brass))
    obj = join(parts, "lens")
    obj.rotation_euler = Euler((math.pi / 2, 0, 0))
    obj.location = (0, 0, 0.27)
    stand = cube("lens_stand", (0.3, 0.12, 0.03), (0, 0, 0.015), coll, 0.005)
    set_mat(stand, brass)
    return join([obj, stand], "lens")


def oil(coll):
    """A tin of lamp oil."""
    tin = color_mat("oil_tin", (0.15, 0.3, 0.2), 0.5, 0.6)
    body = cylinder("oil_body", 0.08, 0.22, 18, coll, (0, 0, 0.11))
    set_mat(body, tin)
    label = cylinder("oil_label", 0.081, 0.1, 18, coll, (0, 0, 0.1))
    set_mat(label, color_mat("oil_label", (0.85, 0.75, 0.4), 0.7))
    cap = cylinder("oil_cap", 0.025, 0.03, 10, coll, (0.03, 0, 0.235))
    set_mat(cap, color_mat("steel", *STEEL))
    handle = torus("oil_handle", 0.05, 0.006, 12, 4, coll)
    handle.rotation_euler = Euler((math.pi / 2, 0, 0))
    handle.location = (-0.02, 0, 0.24)
    set_mat(handle, color_mat("steel", *STEEL))
    return join([body, label, cap, handle], "oil")


def lighter(coll):
    """A battered brass petrol lighter, lid open."""
    brass = color_mat("brass", (0.75, 0.55, 0.2), 0.35, 1.0)
    body = cube("lighter_body", (0.038, 0.014, 0.04), (0, 0, 0.02), coll, 0.004)
    lid = cube("lighter_lid", (0.038, 0.014, 0.018), (0.024, 0, 0.05), coll, 0.004)
    lid.rotation_euler = Euler((0, 1.2, 0))
    chimney = cube("lighter_chimney", (0.02, 0.012, 0.016), (-0.004, 0, 0.048), coll, 0.002)
    wheel = cylinder("lighter_wheel", 0.005, 0.006, 10, coll, (-0.01, 0, 0.06))
    wheel.rotation_euler = Euler((math.pi / 2, 0, 0))
    for p in (body, lid, chimney, wheel):
        set_mat(p, brass)
    return join([body, lid, chimney, wheel], "lighter")


def bamboo(coll):
    """A bundle of three freshly cut bamboo poles."""
    parts = []
    for i, (y, z) in enumerate(((-0.05, 0.05), (0.05, 0.05), (0.0, 0.13))):
        pole = tube("bamboo_pole", [(-1.2, y, z), (1.2, y, z)], [0.045, 0.04], 10, coll, 1.0)
        parts.append(set_mat(pole, lib_mat("lib_bamboo", "bamboo")))
        for k in range(5):
            node = torus("bamboo_node", 0.045, 0.006, 12, 4, coll)
            node.rotation_euler = Euler((0, math.pi / 2, 0))
            node.location = (-0.95 + k * 0.48, y, z)
            parts.append(set_mat(node, lib_mat("lib_bamboo", "bamboo")))
    for x in (-0.6, 0.6):
        t = torus("bamboo_tie", 0.1, 0.008, 12, 4, coll)
        t.rotation_euler = Euler((0, math.pi / 2, 0))
        t.location = (x, 0, 0.08)
        parts.append(set_mat(t, lib_mat("lib_rope", "rope")))
    return join(parts, "bamboo")


# --- food ----------------------------------------------------------------

def food_banana(coll):
    """A hand of five ripe bananas."""
    yellow = color_mat("banana", (0.85, 0.7, 0.15), 0.6)
    parts = []
    for i in range(5):
        a = (i - 2) * 0.18
        pts = []
        for k in range(7):
            t = k / 6
            pts.append((math.sin(a) * 0.03 + t * 0.2 * math.cos(a), math.cos(a) * 0.03 + t * 0.2 * math.sin(a), 0.035 + 0.05 * math.sin(t * math.pi) * 0.8 + 0.01 * (i % 2)))
        radii = [0.008, 0.02, 0.024, 0.025, 0.023, 0.018, 0.006]
        b = tube("banana", pts, radii, 7, coll)
        parts.append(set_mat(b, yellow))
    stem = tube("banana_stem", [(-0.02, 0, 0.035), (-0.06, 0, 0.05)], [0.015, 0.012], 6, coll)
    parts.append(set_mat(stem, color_mat("banana_stem", (0.3, 0.25, 0.1), 0.8)))
    return join(parts, "food_banana")


def food_coconut(coll):
    """Two coconuts, one in its green husk."""
    brown = color_mat("coconut", (0.32, 0.2, 0.1), 0.95)
    c1 = uv_sphere("coconut", 0.09, 14, 10, coll)
    c1.location = (0, 0, 0.085)
    c1.scale = (1, 1, 0.92)
    from common import displace, realize
    realize(c1)
    displace(c1, 0.008, 0.05, seed=2)
    set_mat(c1, brown)
    c2 = uv_sphere("coconut_husk", 0.11, 14, 10, coll)
    c2.location = (0.17, 0.05, 0.1)
    c2.scale = (1, 0.9, 0.95)
    realize(c2)
    displace(c2, 0.01, 0.08, seed=3)
    set_mat(c2, color_mat("coconut_husk", (0.35, 0.42, 0.15), 0.8))
    return join([c1, c2], "food_coconut")


def food_berries(coll):
    """A cluster of dark berries on a leafy twig."""
    berry = color_mat("berry", (0.35, 0.03, 0.12), 0.25)
    parts = []
    r = rng(17)
    for i in range(16):
        b = uv_sphere("berry", r.uniform(0.014, 0.02), 8, 6, coll)
        b.location = (r.uniform(-0.06, 0.06), r.uniform(-0.05, 0.05), 0.02 + r.uniform(0, 0.04))
        parts.append(set_mat(b, berry))
    twig = tube("berry_twig", [(-0.12, 0, 0.02), (0, 0, 0.05), (0.1, 0.02, 0.03)], [0.006, 0.005, 0.003], 5, coll)
    parts.append(set_mat(twig, lib_mat("lib_bark", "bark")))
    leaf_mat = color_mat("berry_leaf", (0.12, 0.3, 0.08), 0.7)
    for k in range(3):
        leaf = uv_sphere("berry_leaf", 0.045, 8, 4, coll)
        leaf.scale = (1.0, 0.45, 0.08)
        leaf.location = (-0.08 + k * 0.08, 0.05 * (1 if k % 2 else -1), 0.04)
        leaf.rotation_euler = Euler((0, 0, k * 1.1))
        parts.append(set_mat(leaf, leaf_mat))
    return join(parts, "food_berries")


def food_meat(coll):
    """A haunch of meat roasting on a stick over two forked supports."""
    meat = color_mat("roast", (0.38, 0.16, 0.07), 0.55)
    from common import skin_object
    haunch = skin_object("meat", [(-0.15, 0, 0.55), (0.0, 0, 0.56), (0.13, 0, 0.55)], [(0, 1), (1, 2)], [0.08, 0.1, 0.06], 2, coll)
    set_mat(haunch, meat)
    bone = tube("meat_bone", [(0.12, 0, 0.55), (0.26, 0, 0.56)], [0.02, 0.025], 8, coll)
    set_mat(bone, lib_mat("lib_bone", "bone"))
    spit = tube("meat_spit", [(-0.5, 0, 0.56), (0.5, 0, 0.56)], [0.012, 0.012], 6, coll)
    set_mat(spit, lib_mat("lib_bark", "bark"))
    parts = [haunch, bone, spit]
    for x in (-0.45, 0.45):
        for s in (-1, 1):
            leg = tube("meat_fork", [(x + s * 0.08, 0, 0.0), (x, 0, 0.58)], [0.015, 0.012], 5, coll)
            parts.append(set_mat(leg, lib_mat("lib_bark", "bark")))
    return join(parts, "food_meat")


def fp_hand(coll):
    """The player's right hand and forearm as seen in first person. The grip
    is at the origin (items sit on top of the fist); the forearm runs back
    towards the camera (-Y here, +Z in Godot) and down."""
    from common import skin_object
    skin = color_mat("fp_skin", (0.72, 0.53, 0.41), 0.6)
    sleeve = color_mat("fp_sleeve", (0.16, 0.2, 0.17), 0.9)
    # Palm and the back of the hand.
    palm = cube("fp_palm", (0.085, 0.09, 0.035), (0.0, -0.01, -0.03), coll, 0.015)
    palm.rotation_euler = Euler((0.0, 0.25, 0.0))
    parts = [set_mat(palm, skin)]
    # Four fingers curled over the grip, and the thumb along the side.
    for i in range(4):
        x = -0.03 + i * 0.02
        pts = [(x, 0.035, -0.025), (x, 0.06, -0.0), (x, 0.045, 0.022), (x, 0.015, 0.02)]
        f = tube("fp_finger", pts, [0.0105, 0.0098, 0.009, 0.008], 6, coll, 1.0)
        parts.append(set_mat(f, skin))
    thumb = tube("fp_thumb", [(-0.04, -0.03, -0.035), (-0.05, 0.01, -0.005), (-0.035, 0.04, 0.012)], [0.012, 0.011, 0.009], 6, coll, 1.0)
    parts.append(set_mat(thumb, skin))
    wrist = tube("fp_wrist", [(0.005, -0.055, -0.04), (0.02, -0.16, -0.08)], [0.03, 0.033], 10, coll, 1.0)
    parts.append(set_mat(wrist, skin))
    arm = tube("fp_sleeve", [(0.02, -0.15, -0.078), (0.05, -0.32, -0.14), (0.08, -0.55, -0.22)], [0.045, 0.05, 0.055], 12, coll, 2.0)
    parts.append(set_mat(arm, sleeve))
    cuff = torus("fp_cuff", 0.046, 0.008, 16, 5, coll)
    cuff.rotation_euler = Euler((math.pi / 2 + 0.35, 0, 0))
    cuff.location = (0.02, -0.15, -0.078)
    parts.append(set_mat(cuff, sleeve))
    return join(parts, "fp_hand")


def build_all(coll):
    return [(f.__name__, f(coll)) for f in (hammer, planks, fuel, battery, wire, booster, crystal, key, crowbar, flaregun,
                                             nails, sparkplug, fuse, idol, machete, rope, tarp, lens, oil, lighter, bamboo)]


def build_food(coll):
    return [(f.__name__, f(coll)) for f in (food_banana, food_coconut, food_berries, food_meat)]
