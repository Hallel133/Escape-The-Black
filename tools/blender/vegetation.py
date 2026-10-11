"""Jungle trees, palms, dead trees, ferns, grass and bushes."""
import math

from mathutils import Euler, Vector

from common import (box_uv, card, join, lib_mat, rng, set_mat, skin_object, strip, tube)


def _branch(verts, edges, radii, start_idx, direction, length, r0, r1, segs, rnd, droop=0.0):
    """Adds a wobbly chain of vertices; returns the last vertex index."""
    prev = start_idx
    p = Vector(verts[start_idx])
    d = Vector(direction).normalized()
    for i in range(1, segs + 1):
        t = i / segs
        d = (d + Vector((rnd.uniform(-0.25, 0.25), rnd.uniform(-0.25, 0.25), rnd.uniform(-0.1, 0.15) - droop))).normalized()
        p = p + d * (length / segs)
        verts.append(tuple(p))
        radii.append(r0 + (r1 - r0) * t)
        edges.append((prev, len(verts) - 1))
        prev = len(verts) - 1
    return prev


def jungle_tree(name, seed, coll):
    rnd = rng(seed)
    h = rnd.uniform(7.5, 10.0)
    verts = [(0, 0, -0.4)]
    radii = [0.55]
    edges = []
    trunk_top = _branch(verts, edges, radii, 0, (rnd.uniform(-0.1, 0.1), rnd.uniform(-0.1, 0.1), 1), h * 0.6, 0.5, 0.3, 6, rnd)
    # Buttress roots spread from the lowest trunk vertex.
    base = 1
    for k in range(5):
        a = 2 * math.pi * k / 5 + rnd.uniform(-0.3, 0.3)
        verts.append((math.cos(a) * 0.7, math.sin(a) * 0.7, 0.1))
        radii.append(0.22)
        edges.append((base, len(verts) - 1))
        verts.append((math.cos(a) * 1.5, math.sin(a) * 1.5, -0.3))
        radii.append(0.07)
        edges.append((len(verts) - 2, len(verts) - 1))
    ends = []
    n_branches = rnd.randint(3, 5)
    for k in range(n_branches):
        a = 2 * math.pi * k / n_branches + rnd.uniform(-0.4, 0.4)
        d = (math.cos(a), math.sin(a), rnd.uniform(0.5, 1.1))
        before = len(verts)
        ends.append(_branch(verts, edges, radii, trunk_top, d, rnd.uniform(2.6, 3.8), 0.24, 0.07, 4, rnd))
        # Small side branch from the middle of this one.
        ends.append(_branch(verts, edges, radii, before + 1, (math.cos(a + 1.2), math.sin(a + 1.2), 0.6), 1.6, 0.09, 0.04, 2, rnd))
    ends.append(_branch(verts, edges, radii, trunk_top, (0, 0, 1), 2.0, 0.22, 0.08, 3, rnd))
    wood = skin_object(name + "_wood", verts, edges, radii, subdiv=1, coll=coll, decimate=0.35)
    box_uv(wood, 1.2)
    set_mat(wood, lib_mat("lib_bark", "bark"))

    leaves = []
    leaf_mat = lib_mat("lib_leaves", "leaves", alpha=True)
    for e in ends:
        c = Vector(verts[e])
        for i in range(rnd.randint(7, 10)):
            off = Vector((rnd.uniform(-1.4, 1.4), rnd.uniform(-1.4, 1.4), rnd.uniform(-0.6, 0.8)))
            rot = Euler((rnd.uniform(0.6, 1.4) * (1 if rnd.random() < 0.5 else -1), rnd.uniform(-0.4, 0.4), rnd.uniform(0, math.pi)))
            s = rnd.uniform(2.0, 3.0)
            leaves.append(set_mat(card(f"{name}_leaf", c + off, (s, s), rot, coll), leaf_mat))
    return join([wood] + leaves, name)


def palm(name, seed, coll):
    rnd = rng(seed)
    h = rnd.uniform(6.5, 9.0)
    lean = rnd.uniform(0.15, 0.4) * h
    pts, radii = [], []
    n = 12
    for i in range(n + 1):
        t = i / n
        pts.append((lean * t ** 2, 0, t * h - 0.3))
        radii.append(0.24 - 0.09 * t + (0.08 if i == 0 else 0))
    trunk = tube(name + "_trunk", pts, radii, sides=10, coll=coll, v_scale=0.5)
    set_mat(trunk, lib_mat("lib_palm_bark", "palm_bark"))
    top = Vector(pts[-1])
    parts = [trunk]
    frond_mat = lib_mat("lib_palm_frond", "palm_frond", alpha=True)
    count = rnd.randint(9, 12)
    for k in range(count):
        a = 2 * math.pi * k / count + rnd.uniform(-0.15, 0.15)
        up = rnd.uniform(-0.1, 0.5)
        d = (math.cos(a), math.sin(a), up)
        f = strip(f"{name}_frond", top, d, rnd.uniform(2.8, 3.6), rnd.uniform(0.9, 1.2), rnd.uniform(0.35, 0.6), 8, coll, fold=0.2, twist=rnd.uniform(-0.3, 0.3))
        parts.append(set_mat(f, frond_mat))
    # Coconuts.
    from common import uv_sphere
    nut = lib_mat("lib_palm_bark", "palm_bark")
    for k in range(rnd.randint(2, 4)):
        a = rnd.uniform(0, 2 * math.pi)
        s = uv_sphere(f"{name}_nut", 0.13, 10, 6, coll)
        s.location = top + Vector((math.cos(a) * 0.22, math.sin(a) * 0.22, -0.25))
        box_uv(s, 0.4)
        parts.append(set_mat(s, nut))
    return join(parts, name)


def dead_tree(name, seed, coll):
    rnd = rng(seed)
    verts = [(0, 0, -0.3)]
    radii = [0.4]
    edges = []
    top = _branch(verts, edges, radii, 0, (0.1, 0, 1), 5.5, 0.38, 0.18, 6, rnd)
    for k in range(5):
        a = 2 * math.pi * k / 5 + rnd.uniform(-0.5, 0.5)
        start = rnd.randint(3, len(verts) - 1)
        e = _branch(verts, edges, radii, start, (math.cos(a), math.sin(a), rnd.uniform(0.0, 0.8)), rnd.uniform(1.8, 3.2), 0.13, 0.03, 4, rnd, droop=0.08)
        _branch(verts, edges, radii, e - 1, (math.cos(a + 0.8), math.sin(a + 0.8), 0.4), 1.0, 0.05, 0.02, 2, rnd)
    wood = skin_object(name, verts, edges, radii, subdiv=1, coll=coll, decimate=0.3)
    box_uv(wood, 1.2)
    set_mat(wood, lib_mat("lib_dead_bark", "bark"))
    return wood


def fern(name, seed, coll):
    rnd = rng(seed)
    mat = lib_mat("lib_fern", "fern_frond", alpha=True)
    parts = []
    count = rnd.randint(8, 11)
    for k in range(count):
        a = 2 * math.pi * k / count + rnd.uniform(-0.2, 0.2)
        d = (math.cos(a), math.sin(a), rnd.uniform(0.6, 1.1))
        parts.append(set_mat(strip(f"{name}_f", (0, 0, 0.02), d, rnd.uniform(0.8, 1.2), rnd.uniform(0.35, 0.45), rnd.uniform(0.9, 1.3), 6, coll, fold=0.1), mat))
    return join(parts, name)


def grass_clump(name, seed, coll):
    rnd = rng(seed)
    mat = lib_mat("lib_grass", "grass_blades", alpha=True)
    parts = []
    for k in range(4):
        a = math.pi * k / 4 + rnd.uniform(-0.2, 0.2)
        h = rnd.uniform(0.45, 0.7)
        parts.append(set_mat(card(f"{name}_g", Vector((0, 0, h / 2)), (0.8, h), Euler((0, 0, a)), coll), mat))
    return join(parts, name)


def bush(name, seed, coll):
    rnd = rng(seed)
    mat = lib_mat("lib_bush_leaves", "bush_leaves", alpha=True)
    parts = []
    for i in range(34):
        a = rnd.uniform(0, 2 * math.pi)
        el = rnd.uniform(0.0, 1.2)
        r = rnd.uniform(0.6, 0.95)
        c = Vector((math.cos(a) * math.cos(el) * r * 1.2, math.sin(a) * math.cos(el) * r * 1.2, 0.55 + math.sin(el) * r * 0.9))
        rot = Euler((rnd.uniform(-1.2, 1.2), rnd.uniform(-1.2, 1.2), a))
        s = rnd.uniform(0.8, 1.15)
        parts.append(set_mat(card(f"{name}_l", c, (s, s), rot, coll), mat))
    twigs = skin_object(name + "_twigs", [(0, 0, 0), (0.3, 0.1, 0.7), (-0.3, -0.2, 0.6), (0.1, -0.35, 0.65)],
                        [(0, 1), (0, 2), (0, 3)], [0.06, 0.02, 0.02, 0.02], subdiv=0, coll=coll)
    box_uv(twigs, 1.0)
    set_mat(twigs, lib_mat("lib_bark", "bark"))
    return join([twigs] + parts, name)
