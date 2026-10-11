"""The ten pickup items. Origin at the bottom so they sit on the ground."""
import math

from mathutils import Euler, Vector

from common import (bevel, box_uv, color_mat, cube, cylinder, join, lib_mat, set_mat, torus, tube, uv_sphere)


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


def build_all(coll):
    return [(f.__name__, f(coll)) for f in (hammer, planks, fuel, battery, wire, booster, crystal, key, crowbar, flaregun)]
