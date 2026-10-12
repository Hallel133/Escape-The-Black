"""Vehicles for the endings: a rescue helicopter (rotors exported apart so
the game can spin them), the alien saucer, and a small fishing boat."""
import math

from mathutils import Euler, Vector

from common import (box_uv, color_mat, cube, cylinder, join, lib_mat, mesh_object, realize, set_mat, torus, tube,
                    uv_sphere)


def _lathe(name, profile, segs, coll, smooth=True):
    """Surface of revolution around Z from (radius, z) points."""
    verts, faces = [], []
    for r, z in profile:
        for k in range(segs):
            a = 2 * math.pi * k / segs
            verts.append((math.cos(a) * r, math.sin(a) * r, z))
    for i in range(len(profile) - 1):
        for k in range(segs):
            a = i * segs + k
            b = i * segs + (k + 1) % segs
            faces.append((a, b, b + segs, a + segs))
    return mesh_object(name, verts, faces, coll, smooth=smooth)


def _loft(name, sections, coll, smooth=True):
    """Hull through cross sections [(y, half_width, top_z, bottom_z)], each an
    oval ring of 16 points."""
    ring = 16
    verts, faces = [], []
    for y, w, top, bot in sections:
        cz, hz = (top + bot) / 2, (top - bot) / 2
        for k in range(ring):
            a = 2 * math.pi * k / ring
            verts.append((math.cos(a) * w, y, cz + math.sin(a) * hz))
    for i in range(len(sections) - 1):
        for k in range(ring):
            a = i * ring + k
            b = i * ring + (k + 1) % ring
            faces.append((a, b, b + ring, a + ring))
    faces.append(tuple(range(ring - 1, -1, -1)))
    last = (len(sections) - 1) * ring
    faces.append(tuple(range(last, last + ring)))
    return mesh_object(name, verts, faces, coll, smooth=smooth)


# --- helicopter ----------------------------------------------------------------

def helicopter(coll):
    """Search-and-rescue helicopter, nose to -Y (+Z in Godot). About 12 m long."""
    paint = color_mat("heli_orange", (0.85, 0.32, 0.06), 0.45, 0.3)
    white = color_mat("heli_white", (0.85, 0.86, 0.86), 0.4, 0.2)
    glass = color_mat("heli_glass", (0.05, 0.08, 0.1), 0.05, 0.6, emission=0.05)
    dark = color_mat("heli_dark", (0.08, 0.08, 0.09), 0.5, 0.6)
    body = _loft("heli_body", [
        (-2.9, 0.15, 1.2, 0.9), (-2.6, 0.6, 1.9, 0.5), (-1.9, 0.95, 2.35, 0.35), (-0.6, 1.05, 2.55, 0.3),
        (0.9, 1.05, 2.55, 0.32), (2.0, 0.85, 2.4, 0.55), (2.8, 0.45, 2.15, 1.1), (3.4, 0.25, 2.0, 1.45)], coll)
    set_mat(body, paint)
    parts = [body]
    # Wrap-around cockpit glass and side windows.
    canopy = _loft("heli_canopy", [(-2.75, 0.3, 1.75, 1.05), (-2.45, 0.72, 2.2, 0.85), (-1.7, 0.98, 2.38, 1.2), (-1.2, 0.99, 2.4, 1.45)], coll)
    canopy.scale = (1.02, 1.0, 1.0)
    parts.append(set_mat(canopy, glass))
    for sx in (-1, 1):
        for y in (-0.2, 0.7):
            w = cube("heli_window", (0.04, 0.7, 0.55), (sx * 1.04, y, 1.75), coll, 0.03)
            parts.append(set_mat(w, glass))
        door = cube("heli_door_stripe", (0.03, 2.6, 0.18), (sx * 1.06, 0.2, 1.1), coll)
        parts.append(set_mat(door, white))
    # Tail boom, fin and stabiliser.
    boom = tube("heli_boom", [(0, 3.2, 1.8), (0, 6.0, 2.0), (0, 8.6, 2.3)], [0.42, 0.28, 0.18], 14, coll)
    parts.append(set_mat(boom, paint))
    fin = cube("heli_fin", (0.1, 1.0, 1.5), (0, 8.7, 2.9), coll, 0.03)
    fin.rotation_euler = Euler((-0.35, 0, 0))
    parts.append(set_mat(fin, white))
    stab = cube("heli_stab", (1.8, 0.5, 0.06), (0, 8.1, 2.25), coll, 0.02)
    parts.append(set_mat(stab, white))
    # Engine hump, exhausts, rotor mast.
    hump = _loft("heli_hump", [(-0.9, 0.2, 2.6, 2.45), (-0.5, 0.55, 3.0, 2.45), (1.2, 0.55, 3.0, 2.45), (2.0, 0.3, 2.75, 2.45)], coll)
    parts.append(set_mat(hump, white))
    for sx in (-1, 1):
        ex = tube("heli_exhaust", [(sx * 0.45, 1.4, 2.75), (sx * 0.55, 2.2, 2.75)], [0.12, 0.13], 10, coll)
        parts.append(set_mat(ex, dark))
    mast = cylinder("heli_mast", 0.12, 0.6, 12, coll, (0, 0.2, 3.25))
    parts.append(set_mat(mast, dark))
    # Skids.
    for sx in (-1, 1):
        skid = tube("heli_skid", [(sx * 1.2, -2.3, 0.15), (sx * 1.25, -2.0, 0.05), (sx * 1.25, 2.2, 0.05), (sx * 1.2, 2.5, 0.15)], [0.06] * 4, 8, coll)
        parts.append(set_mat(skid, dark))
        for y in (-1.3, 1.2):
            strut = tube("heli_strut", [(sx * 1.25, y, 0.05), (sx * 0.85, y, 0.45)], [0.05, 0.05], 8, coll)
            parts.append(set_mat(strut, dark))
    # Winch arm over the door, nose light housing.
    winch = tube("heli_winch", [(1.0, -0.8, 2.3), (1.6, -0.8, 2.4)], [0.06, 0.05], 8, coll)
    parts.append(set_mat(winch, dark))
    lamp = uv_sphere("heli_lamp", 0.18, 12, 8, coll)
    lamp.location = (0, -2.3, 0.45)
    parts.append(set_mat(lamp, color_mat("heli_lamp", (1.0, 0.95, 0.8), 0.2, emission=4.0)))
    for sx, col in ((-1, (1.0, 0.05, 0.03)), (1, (0.05, 1.0, 0.1))):
        nav = uv_sphere("heli_nav", 0.07, 8, 6, coll)
        nav.location = (sx * 0.9, 8.1, 2.3)
        parts.append(set_mat(nav, color_mat("nav_%d" % sx, col, 0.3, emission=5.0)))
    return join(parts, "helicopter")


def heli_rotor(coll, blades=4, length=5.8, name="helicopter_rotor"):
    dark = color_mat("heli_dark", (0.08, 0.08, 0.09), 0.5, 0.6)
    hub = cylinder("rotor_hub", 0.22, 0.25, 12, coll)
    parts = [set_mat(hub, dark)]
    for k in range(blades):
        a = 2 * math.pi * k / blades
        b = cube("rotor_blade", (length, 0.32, 0.04), (math.cos(a) * length / 2, math.sin(a) * length / 2, 0.05), coll, 0.01)
        b.rotation_euler = Euler((0.04, 0, a))
        parts.append(set_mat(b, dark))
        tip = cube("rotor_tip", (0.3, 0.33, 0.045), (math.cos(a) * (length - 0.15), math.sin(a) * (length - 0.15), 0.05), coll)
        tip.rotation_euler = Euler((0, 0, a))
        parts.append(set_mat(tip, color_mat("rotor_tip", (0.9, 0.85, 0.2), 0.4)))
    return join(parts, name)


# --- the saucer ---------------------------------------------------------------

def ufo(coll):
    """Classic saucer, 12 m across: brushed hull, glowing dome, a ring of
    lights round the rim and a glowing ring underneath."""
    hull_mat = color_mat("ufo_hull", (0.55, 0.57, 0.6), 0.25, 0.9)
    seam = color_mat("ufo_seam", (0.15, 0.16, 0.18), 0.4, 0.8)
    profile = [(0.0, -0.9), (1.8, -0.85), (3.6, -0.6), (5.2, -0.25), (6.0, 0.0), (5.6, 0.25), (4.2, 0.6), (2.6, 0.95), (1.9, 1.05)]
    body = _lathe("ufo_body", profile, 48, coll)
    set_mat(body, hull_mat)
    parts = [body]
    for r, z in ((6.02, 0.0), (4.2, 0.62), (3.6, -0.6)):
        ring = torus("ufo_seam", r, 0.05, 48, 6, coll)
        ring.location = (0, 0, z)
        parts.append(set_mat(ring, seam))
    dome = _lathe("ufo_dome", [(1.95, 1.0), (1.9, 1.5), (1.5, 2.1), (0.9, 2.45), (0.0, 2.6)], 32, coll)
    parts.append(set_mat(dome, color_mat("ufo_dome", (0.4, 1.0, 0.75), 0.05, 0.2, emission=1.6)))
    # Rim lights.
    for k in range(16):
        a = 2 * math.pi * k / 16
        l = uv_sphere("ufo_light", 0.2, 10, 6, coll)
        l.location = (math.cos(a) * 5.75, math.sin(a) * 5.75, 0.12)
        col = (1.0, 0.85, 0.3) if k % 2 else (0.3, 1.0, 0.6)
        parts.append(set_mat(l, color_mat("ufo_light_%d" % (k % 2), col, 0.2, emission=8.0)))
    under = torus("ufo_under_glow", 1.9, 0.35, 40, 8, coll)
    under.location = (0, 0, -0.85)
    under.scale = (1, 1, 0.4)
    parts.append(set_mat(under, color_mat("ufo_under", (0.5, 1.0, 0.8), 0.2, emission=6.0)))
    # Three landing pads folded up.
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.5
        leg = tube("ufo_leg", [(math.cos(a) * 2.8, math.sin(a) * 2.8, -0.6), (math.cos(a) * 3.3, math.sin(a) * 3.3, -1.1)], [0.12, 0.08], 8, coll)
        parts.append(set_mat(leg, seam))
        pad = cylinder("ufo_pad", 0.4, 0.08, 12, coll, (math.cos(a) * 3.35, math.sin(a) * 3.35, -1.15))
        parts.append(set_mat(pad, seam))
    return join(parts, "ufo")


# --- fishing boat -------------------------------------------------------------

def fishing_boat(coll):
    """Small wooden fishing boat, bow to -Y, with a wheelhouse, a mast and a
    lantern, nets and floats. About 8 m long."""
    wood = lib_mat("lib_planks", "planks")
    paint = color_mat("boat_blue", (0.12, 0.25, 0.4), 0.6)
    white = color_mat("boat_white", (0.82, 0.8, 0.75), 0.6)
    secs = []
    for i in range(13):
        t = i / 12
        y = -4.0 + t * 8.0
        w = 1.4 * math.sin(math.pi * min(1.0, 0.06 + t * 0.98)) ** 0.6
        top = 1.5 + 0.5 * max(0.0, 0.3 - t) * 3
        secs.append((y, max(0.06, w), top, 0.0))
    hull = _loft("fb_hull", secs, coll)
    set_mat(hull, paint)
    box_uv(hull, 0.6)
    parts = [hull]
    deck = cube("fb_deck", (2.2, 6.4, 0.08), (0, 0.4, 1.35), coll)
    box_uv(deck, 0.8)
    parts.append(set_mat(deck, wood))
    stripe = _loft("fb_stripe", [(y, w * 1.01, top - 0.05, top - 0.25) for y, w, top, _ in secs[1:-1]], coll)
    parts.append(set_mat(stripe, white))
    house = cube("fb_house", (1.6, 1.8, 1.5), (0, 1.6, 2.1), coll, 0.04)
    box_uv(house, 0.8)
    parts.append(set_mat(house, white))
    roof = cube("fb_roof", (1.8, 2.0, 0.1), (0, 1.6, 2.9), coll, 0.02)
    parts.append(set_mat(roof, paint))
    glass = color_mat("fb_window", (1.0, 0.75, 0.4), 0.2, emission=2.5)
    for y in (0.95, 2.25):
        for sx in (-1, 1):
            win = cube("fb_win", (0.05, 0.45, 0.4), (sx * 0.81, y, 2.3), coll)
            parts.append(set_mat(win, glass))
    front = cube("fb_front_win", (1.2, 0.05, 0.45), (0, 0.69, 2.35), coll)
    parts.append(set_mat(front, glass))
    mast = tube("fb_mast", [(0, -1.4, 1.35), (0, -1.4, 5.5)], [0.08, 0.06], 10, coll)
    parts.append(set_mat(mast, lib_mat("lib_bark", "bark")))
    boom = tube("fb_boom", [(0, -1.4, 3.0), (0, -3.4, 2.4)], [0.05, 0.04], 8, coll)
    parts.append(set_mat(boom, lib_mat("lib_bark", "bark")))
    lantern = uv_sphere("fb_lantern", 0.16, 12, 8, coll)
    lantern.location = (0, -1.4, 5.35)
    parts.append(set_mat(lantern, color_mat("fb_lantern", (1.0, 0.8, 0.45), 0.2, emission=10.0)))
    net = uv_sphere("fb_net", 0.6, 12, 8, coll)
    net.scale = (1.0, 1.3, 0.45)
    net.location = (0.2, 3.0, 1.55)
    parts.append(set_mat(net, color_mat("fb_net", (0.25, 0.3, 0.22), 0.95)))
    for k in range(6):
        f = uv_sphere("fb_float", 0.11, 10, 6, coll)
        f.location = (-0.5 + k * 0.2, 2.6 + (k % 2) * 0.4, 1.75)
        parts.append(set_mat(f, color_mat("fb_float", (0.9, 0.4, 0.05), 0.5)))
    return join(parts, "fishing_boat")


def build_all(coll):
    out = [("helicopter", helicopter(coll)), ("helicopter_rotor", heli_rotor(coll)),
           ("helicopter_tail_rotor", heli_rotor(coll, 2, 0.9, "helicopter_tail_rotor")),
           ("ufo", ufo(coll)), ("fishing_boat", fishing_boat(coll))]
    return out
