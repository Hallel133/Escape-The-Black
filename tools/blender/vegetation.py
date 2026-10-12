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


# --- richer forest -----------------------------------------------------------

def _vines(points, rnd, coll, count=2):
    """Hanging vine cards from branch points."""
    mat = lib_mat("lib_vines", "vines", alpha=True)
    out = []
    for p in points:
        for k in range(count):
            length = rnd.uniform(1.8, 3.5)
            a = rnd.uniform(0, math.pi)
            c = Vector(p) + Vector((rnd.uniform(-0.6, 0.6), rnd.uniform(-0.6, 0.6), -length / 2))
            out.append(set_mat(card("vine", c, (0.9, length), Euler((0, 0, a)), coll), mat))
    return out


def _canopy(name, centers, rnd, coll, mat, count=(7, 10), size=(2.0, 3.0), spread=1.4, flat=False):
    out = []
    for c in centers:
        c = Vector(c)
        for i in range(rnd.randint(*count)):
            off = Vector((rnd.uniform(-spread, spread), rnd.uniform(-spread, spread), rnd.uniform(-0.5, 0.7)))
            tilt = rnd.uniform(0.0, 0.4) if flat else rnd.uniform(0.6, 1.4)
            rot = Euler((tilt * (1 if rnd.random() < 0.5 else -1), rnd.uniform(-0.4, 0.4), rnd.uniform(0, math.pi)))
            if flat:
                rot = Euler((math.pi / 2 + rnd.uniform(-0.35, 0.35), rnd.uniform(-0.3, 0.3), rnd.uniform(0, math.pi)))
            s = rnd.uniform(*size)
            out.append(set_mat(card(f"{name}_leaf", c + off, (s, s), rot, coll), mat))
    return out


def jungle_tree_vines(name, seed, coll):
    """Jungle tree with vines hanging from its branches."""
    tree = jungle_tree(name, seed, coll)
    rnd = rng(seed + 500)
    zmax = max(v.co.z for v in tree.data.vertices)
    pts = []
    for k in range(5):
        a = rnd.uniform(0, 2 * math.pi)
        r = rnd.uniform(1.2, 2.8)
        pts.append((math.cos(a) * r, math.sin(a) * r, zmax * rnd.uniform(0.55, 0.75)))
    return join([tree] + _vines(pts, rnd, coll, 2), name)


def kapok(name, seed, coll):
    """Very tall, straight trunk, huge buttress fins, flat umbrella crown."""
    rnd = rng(seed)
    h = rnd.uniform(12.0, 15.0)
    verts, radii, edges = [(0, 0, -0.4)], [0.75], []
    top = _branch(verts, edges, radii, 0, (0, 0, 1), h * 0.75, 0.6, 0.38, 7, rnd)
    for k in range(6):
        a = 2 * math.pi * k / 6 + rnd.uniform(-0.2, 0.2)
        verts.append((math.cos(a) * 0.9, math.sin(a) * 0.9, 1.2))
        radii.append((0.12, 0.45))
        edges.append((1, len(verts) - 1))
        verts.append((math.cos(a) * 2.4, math.sin(a) * 2.4, -0.3))
        radii.append(0.06)
        edges.append((len(verts) - 2, len(verts) - 1))
    ends = []
    for k in range(5):
        a = 2 * math.pi * k / 5 + rnd.uniform(-0.3, 0.3)
        ends.append(_branch(verts, edges, radii, top, (math.cos(a), math.sin(a), rnd.uniform(0.15, 0.45)), rnd.uniform(3.5, 5.0), 0.25, 0.06, 4, rnd))
    wood = skin_object(name + "_wood", verts, edges, radii, subdiv=1, coll=coll, decimate=0.3)
    box_uv(wood, 1.2)
    set_mat(wood, lib_mat("lib_kapok_bark", "bark"))
    crown = [Vector(verts[e]) for e in ends] + [Vector(verts[top]) + Vector((0, 0, 1.0))]
    leaves = _canopy(name, crown, rnd, coll, lib_mat("lib_kapok_leaves", "kapok_leaves", alpha=True), (9, 12), (2.4, 3.4), 1.8, flat=True)
    return join([wood] + leaves, name)


def banyan(name, seed, coll):
    """Wide strangler fig: long level limbs propped up by hanging aerial roots."""
    rnd = rng(seed)
    verts, radii, edges = [(0, 0, -0.4)], [1.0], []
    top = _branch(verts, edges, radii, 0, (0, 0, 1), 4.5, 0.85, 0.55, 4, rnd)
    ends, root_pts = [], []
    for k in range(6):
        a = 2 * math.pi * k / 6 + rnd.uniform(-0.25, 0.25)
        start = len(verts)
        end = _branch(verts, edges, radii, top - rnd.randint(0, 1), (math.cos(a), math.sin(a), rnd.uniform(0.05, 0.3)), rnd.uniform(5.0, 6.5), 0.35, 0.1, 5, rnd)
        ends.append(end)
        for idx in range(start + 1, end, 2):
            root_pts.append(idx)
    for idx in root_pts:
        p = Vector(verts[idx])
        verts.append((p.x + rnd.uniform(-0.2, 0.2), p.y + rnd.uniform(-0.2, 0.2), -0.3))
        radii.append(rnd.uniform(0.05, 0.12))
        edges.append((idx, len(verts) - 1))
    for k in range(7):
        a = 2 * math.pi * k / 7
        verts.append((math.cos(a) * 1.6, math.sin(a) * 1.6, -0.3))
        radii.append(0.15)
        edges.append((1, len(verts) - 1))
    wood = skin_object(name + "_wood", verts, edges, radii, subdiv=1, coll=coll, decimate=0.3)
    box_uv(wood, 1.2)
    set_mat(wood, lib_mat("lib_bark", "bark"))
    crown = [Vector(verts[e]) + Vector((0, 0, 0.6)) for e in ends] + [Vector(verts[top]) + Vector((0, 0, 1.2))]
    leaves = _canopy(name, crown, rnd, coll, lib_mat("lib_leaves", "leaves", alpha=True), (10, 13), (2.4, 3.2), 2.2)
    vines = _vines([Vector(verts[e]) for e in ends[:3]], rnd, coll, 1)
    return join([wood] + leaves + vines, name)


def mangrove(name, seed, coll):
    """Shore tree standing on arched stilt roots."""
    rnd = rng(seed)
    verts, radii, edges = [(0, 0, 1.3)], [0.3], []
    top = _branch(verts, edges, radii, 0, (0, 0, 1), rnd.uniform(3.5, 4.5), 0.28, 0.15, 4, rnd)
    for k in range(8):
        a = 2 * math.pi * k / 8 + rnd.uniform(-0.2, 0.2)
        r = rnd.uniform(1.4, 2.2)
        verts.append((math.cos(a) * r * 0.5, math.sin(a) * r * 0.5, 1.5))
        radii.append(0.08)
        edges.append((0, len(verts) - 1))
        verts.append((math.cos(a) * r, math.sin(a) * r, -0.4))
        radii.append(0.06)
        edges.append((len(verts) - 2, len(verts) - 1))
    ends = []
    for k in range(4):
        a = 2 * math.pi * k / 4 + rnd.uniform(-0.4, 0.4)
        ends.append(_branch(verts, edges, radii, top, (math.cos(a), math.sin(a), 0.6), rnd.uniform(1.8, 2.6), 0.12, 0.04, 3, rnd))
    wood = skin_object(name + "_wood", verts, edges, radii, subdiv=1, coll=coll, decimate=0.35)
    box_uv(wood, 1.0)
    set_mat(wood, lib_mat("lib_dead_bark", "bark"))
    leaves = _canopy(name, [Vector(verts[e]) for e in ends], rnd, coll, lib_mat("lib_bush_leaves", "bush_leaves", alpha=True), (6, 8), (1.6, 2.2), 1.1)
    return join([wood] + leaves, name)


def tree_fern(name, seed, coll):
    rnd = rng(seed)
    h = rnd.uniform(2.5, 4.0)
    bend = rnd.uniform(-0.4, 0.4)
    pts = [(bend * (i / 8) ** 2, 0, -0.2 + h * i / 8) for i in range(9)]
    trunk = tube(name + "_trunk", pts, [0.17] + [0.13] * 7 + [0.15], 9, coll, 0.8)
    set_mat(trunk, lib_mat("lib_fern_trunk", "palm_bark"))
    top = Vector(pts[-1])
    parts = [trunk]
    mat = lib_mat("lib_tree_fern", "tree_fern_frond", alpha=True)
    count = rnd.randint(11, 14)
    for k in range(count):
        a = 2 * math.pi * k / count + rnd.uniform(-0.15, 0.15)
        parts.append(set_mat(strip(f"{name}_f", top, (math.cos(a), math.sin(a), rnd.uniform(0.2, 0.7)), rnd.uniform(1.9, 2.5), rnd.uniform(0.5, 0.65), rnd.uniform(0.6, 0.9), 8, coll, fold=0.1), mat))
    return join(parts, name)


def banana_plant(name, seed, coll):
    rnd = rng(seed)
    h = rnd.uniform(1.4, 2.0)
    stem = tube(name + "_stem", [(0, 0, -0.1), (0, 0, h * 0.5), (0.02, 0, h)], [0.14, 0.11, 0.09], 10, coll, 1.0)
    set_mat(stem, lib_mat("lib_banana_stem", "bamboo"))
    parts = [stem]
    mat = lib_mat("lib_banana_leaf", "banana_leaf", alpha=True)
    count = rnd.randint(7, 9)
    for k in range(count):
        a = 2 * math.pi * k / count + rnd.uniform(-0.3, 0.3)
        base = Vector((0, 0, h * rnd.uniform(0.75, 1.0)))
        parts.append(set_mat(strip(f"{name}_l", base, (math.cos(a), math.sin(a), rnd.uniform(0.5, 1.2)), rnd.uniform(1.5, 2.1), rnd.uniform(0.55, 0.7), rnd.uniform(0.5, 1.0), 8, coll, fold=0.12, twist=rnd.uniform(-0.4, 0.4)), mat))
    return join(parts, name)


def bamboo_cluster(name, seed, coll):
    rnd = rng(seed)
    parts = []
    stem_mat = lib_mat("lib_bamboo", "bamboo")
    leaf_mat = lib_mat("lib_bamboo_leaves", "leaves", alpha=True)
    for k in range(rnd.randint(12, 18)):
        x, y = rnd.uniform(-1.0, 1.0), rnd.uniform(-1.0, 1.0)
        h = rnd.uniform(6.0, 9.0)
        lx, ly = rnd.uniform(-0.6, 0.6), rnd.uniform(-0.6, 0.6)
        pts = [(x + lx * (i / 6) ** 2, y + ly * (i / 6) ** 2, -0.2 + h * i / 6) for i in range(7)]
        r = rnd.uniform(0.045, 0.075)
        culm = tube(f"{name}_culm", pts, [r] * 7, 7, coll, 0.8)
        parts.append(set_mat(culm, stem_mat))
        for j in range(3):
            c = Vector(pts[4 + j % 3]) + Vector((rnd.uniform(-0.5, 0.5), rnd.uniform(-0.5, 0.5), 0))
            parts.append(set_mat(card(f"{name}_lf", c, (1.4, 1.4), Euler((rnd.uniform(-1, 1), 0, rnd.uniform(0, math.pi))), coll), leaf_mat))
    return join(parts, name)


def fallen_log(name, seed, coll):
    from common import uv_sphere
    rnd = rng(seed)
    length = rnd.uniform(4.0, 6.0)
    pts = [(-length / 2 + length * i / 6, rnd.uniform(-0.1, 0.1), 0.3 + rnd.uniform(-0.05, 0.05)) for i in range(7)]
    log = tube(name + "_log", pts, [0.36, 0.38, 0.36, 0.35, 0.33, 0.32, 0.3], 12, coll, 0.6)
    set_mat(log, lib_mat("lib_bark", "bark"))
    parts = [log]
    moss = lib_mat("lib_moss", "moss")
    for k in range(5):
        m = uv_sphere(f"{name}_moss", 1.0, 12, 6, coll)
        m.scale = (rnd.uniform(0.4, 0.8), 0.3, 0.08)
        m.location = (rnd.uniform(-length / 2.5, length / 2.5), 0, 0.64)
        box_uv(m, 0.5)
        parts.append(set_mat(m, moss))
    # A broken branch stub.
    stub = tube(name + "_stub", [(0.6, 0, 0.5), (0.9, 0.2, 1.1)], [0.12, 0.05], 7, coll, 1.0)
    parts.append(set_mat(stub, lib_mat("lib_bark", "bark")))
    return join(parts, name)


def stump(name, seed, coll):
    rnd = rng(seed)
    verts = [(0, 0, -0.2), (0, 0, 0.6)]
    radii = [0.55, 0.45]
    edges = [(0, 1)]
    for k in range(5):
        a = 2 * math.pi * k / 5 + rnd.uniform(-0.3, 0.3)
        verts.append((math.cos(a) * 0.9, math.sin(a) * 0.9, -0.25))
        radii.append(0.1)
        edges.append((0, len(verts) - 1))
    for k in range(4):
        a = 2 * math.pi * k / 4 + rnd.uniform(-0.3, 0.3)
        verts.append((math.cos(a) * 0.2, math.sin(a) * 0.2, rnd.uniform(0.8, 1.1)))
        radii.append(0.06)
        edges.append((1, len(verts) - 1))
    wood = skin_object(name, verts, edges, radii, subdiv=1, coll=coll, decimate=0.5)
    box_uv(wood, 1.0)
    return set_mat(wood, lib_mat("lib_bark", "bark"))


def glow_mushrooms(name, seed, coll):
    from common import color_mat, cylinder, uv_sphere
    rnd = rng(seed)
    cap = color_mat("mushroom_glow", (0.3, 0.9, 0.75), 0.4, emission=1.2)
    stem = color_mat("mushroom_stem", (0.7, 0.72, 0.6), 0.8)
    parts = []
    for k in range(rnd.randint(5, 8)):
        x, y = rnd.uniform(-0.35, 0.35), rnd.uniform(-0.35, 0.35)
        h = rnd.uniform(0.08, 0.22)
        s = cylinder(f"{name}_s", 0.015, h, 8, coll, (x, y, h / 2))
        parts.append(set_mat(s, stem))
        c = uv_sphere(f"{name}_c", rnd.uniform(0.04, 0.08), 12, 6, coll)
        c.scale = (1, 1, 0.45)
        c.location = (x, y, h)
        parts.append(set_mat(c, cap))
    return join(parts, name)


def fate_tree(name, coll):
    """The one ancient tree: pale, twisted, crowned with glowing leaves."""
    rnd = rng(666)
    verts, radii, edges = [(0, 0, -0.5)], [1.1], []
    prev = 0
    # Twisting trunk.
    for i in range(1, 8):
        t = i / 7
        a = t * 4.0
        verts.append((math.cos(a) * 0.5 * t, math.sin(a) * 0.5 * t, t * 6.5))
        radii.append(1.0 - 0.6 * t)
        edges.append((prev, len(verts) - 1))
        prev = len(verts) - 1
    top = prev
    for k in range(9):
        a = 2 * math.pi * k / 9 + rnd.uniform(-0.2, 0.2)
        verts.append((math.cos(a) * 1.4, math.sin(a) * 1.4, 0.3))
        radii.append(0.3)
        edges.append((1, len(verts) - 1))
        verts.append((math.cos(a + 0.4) * 3.2, math.sin(a + 0.4) * 3.2, -0.3))
        radii.append(0.08)
        edges.append((len(verts) - 2, len(verts) - 1))
    ends = []
    for k in range(7):
        a = 2 * math.pi * k / 7 + rnd.uniform(-0.3, 0.3)
        start = rnd.randint(4, 7)
        e = _branch(verts, edges, radii, start, (math.cos(a), math.sin(a), rnd.uniform(0.2, 0.9)), rnd.uniform(3.0, 4.5), 0.3, 0.05, 5, rnd, droop=0.05)
        ends.append(e)
        ends.append(_branch(verts, edges, radii, e - 2, (math.cos(a + 1.0), math.sin(a + 1.0), 0.3), 1.6, 0.08, 0.03, 3, rnd))
    wood = skin_object(name + "_wood", verts, edges, radii, subdiv=1, coll=coll, decimate=0.45)
    box_uv(wood, 1.0)
    set_mat(wood, lib_mat("lib_pale_bark", "bark"))
    leaves = _canopy(name, [Vector(verts[e]) for e in ends], rnd, coll, lib_mat("lib_fate_leaves", "fate_leaves", alpha=True), (5, 7), (1.4, 2.2), 1.0)
    return join([wood] + leaves, name)
