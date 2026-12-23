"""The pieces of the camper (the co-op player's character): 12 low-poly
heads, eyes, brows, noses, mouths, facial hair, hair, hats, clothes and
gear. Every piece is its own mesh on the same rig; the game shows the ones
in the player's look (scripts/player/look.gd) and paints them.

How it fits together:
  * Nothing is hidden under anything: the clothes ARE the body, and skin is
    only modelled where it shows. So nothing can poke through.
  * Every ring of every limb has its bone weights written down, instead of
    guessed from distances, so joints bend cleanly.
  * All head pieces are modelled on one neutral head. The game bends that
    head (and everything on it) into the 12 face shapes with one formula
    (FaceShape), so any nose, beard or hat fits any face.

Units are metres, facing -Y, Z up. Head pieces are modelled with the chin
at the origin and moved to HEAD_AT.
"""
import math
import random

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from common import color_mat, link

HEAD_AT = Vector((0, -0.005, 1.548))
HEAD_SCALE = 1.13  # a little big, like a toy: faces read better in the dark

# Material slots (painted by the game, see CamperPaint in look.gd).
SLOTS = {
    "c_skin": (0.78, 0.58, 0.46), "c_lip": (0.62, 0.38, 0.33), "c_hair": (0.12, 0.07, 0.045), "c_stubble": (0.45, 0.33, 0.27),
    "c_white": (0.86, 0.84, 0.8), "c_iris": (0.2, 0.32, 0.22), "c_pupil": (0.01, 0.01, 0.01), "c_mouth": (0.09, 0.02, 0.02),
    "c_top": (0.72, 0.28, 0.1), "c_top_dark": (0.45, 0.17, 0.07), "c_shirt": (0.5, 0.12, 0.1), "c_pants": (0.36, 0.31, 0.22),
    "c_pants_dark": (0.25, 0.21, 0.15), "c_hat": (0.2, 0.32, 0.28), "c_hat_dark": (0.13, 0.21, 0.18), "c_pack": (0.24, 0.32, 0.2),
    "c_pack_dark": (0.15, 0.2, 0.13), "c_boot": (0.26, 0.16, 0.09), "c_sole": (0.06, 0.055, 0.05), "c_strap": (0.1, 0.09, 0.08),
    "c_roll": (0.52, 0.36, 0.18), "c_metal": (0.5, 0.51, 0.53), "c_dark": (0.07, 0.07, 0.075), "c_lens": (1.0, 0.95, 0.8),
    "c_sock": (0.62, 0.58, 0.5), "c_photo": (0.8, 0.6, 0.5),
}


def slot(name):
    if name == "c_lens":
        return color_mat(name, SLOTS[name], 0.1, emission=2.0)
    return color_mat(name, SLOTS[name], 0.35 if name in ("c_metal", "c_white", "c_iris", "c_pupil") else 0.85, 0.9 if name == "c_metal" else 0.0)


def lerp(a, b, k):
    return a + (b - a) * k


def table(rows, x):
    """Linear interpolation in [(x, value), ...]."""
    if x <= rows[0][0]:
        return rows[0][1]
    for (x0, y0), (x1, y1) in zip(rows, rows[1:]):
        if x <= x1:
            return lerp(y0, y1, (x - x0) / (x1 - x0))
    return rows[-1][1]


class Part:
    """A mesh under construction: vertices with bone weights, flat faces."""

    def __init__(self, name, at=(0, 0, 0), bone=None):
        self.name = name
        self.at = Vector(at)
        self.bone = bone
        self.v, self.w, self.f, self.m, self.uv = [], [], [], [], []

    def vert(self, p, w=None):
        self.v.append(Vector(p))
        self.w.append(w or {self.bone: 1.0})
        return len(self.v) - 1

    def face(self, idx, mat, out_from=None, uv=None):
        """`out_from`: a point behind the face, so it always looks outwards."""
        idx = list(idx)
        if len(set(idx)) < 3:
            return
        pts = [self.v[i] for i in idx]
        if out_from is not None:
            n = Vector()
            for a, b in zip(pts, pts[1:] + pts[:1]):
                n += a.cross(b)
            c = sum(pts, Vector()) / len(pts)
            if n.dot(c - Vector(out_from)) < 0:
                idx.reverse()
                uv = list(reversed(uv)) if uv else uv
        self.f.append(idx)
        self.m.append(mat)
        self.uv.append(uv or [(0.0, 0.0)] * len(idx))

    def loft(self, rings, mat, cap=(True, True), closed=True, mats=None):
        """rings: [(points, weights)], same number of points each."""
        ids = [[self.vert(p, w) for p in pts] for pts, w in rings]
        mids = [sum((Vector(p) for p in pts), Vector()) / len(pts) for pts, _ in rings]
        n = len(ids[0])
        along = 0.0
        for r in range(len(ids) - 1):
            step = (mids[r + 1] - mids[r]).length
            around = 0.0
            for i in range(n if closed else n - 1):
                j = (i + 1) % n
                w = (self.v[ids[r][j]] - self.v[ids[r][i]]).length
                uv = [(around, along), (around + w, along), (around + w, along + step), (around, along + step)]
                around += w
                m = mats(r, i) if mats else mat
                self.face([ids[r][i], ids[r][j], ids[r + 1][j], ids[r + 1][i]], m, (mids[r] + mids[r + 1]) / 2, uv)
            along += step
        if cap[0]:
            self.face(ids[0], mats(0, 0) if mats else mat, mids[1])
        if cap[1]:
            self.face(ids[-1], mats(len(ids) - 2, 0) if mats else mat, mids[-2])
        return ids

    def box(self, center, size, mat, w=None, taper=1.0, rot=None):
        """A block with cut corners; `taper` narrows its top."""
        c, s = Vector(center), Vector(size) / 2
        cut = min(s) * 0.45
        pts = []
        for z, k in ((-s.z, 0.8), (-s.z + cut, 1.0), (s.z - cut, taper), (s.z, taper * 0.8)):
            x, y = s.x * k, s.y * k
            q = cut * k
            ring = [(x, -y + q), (x, y - q), (x - q, y), (-x + q, y), (-x, y - q), (-x, -y + q), (-x + q, -y), (x - q, -y)]
            ring = [Vector((a, b, z)) for a, b in ring]
            if rot:
                ring = [rot @ p for p in ring]
            pts.append(([c + p for p in ring], w))
        self.loft(pts, mat)

    def blob(self, center, radii, mat, w=None, segs=8, rows=5, jitter=0.0, seed=0, uneven=None):
        rnd = random.Random(seed)
        c = Vector(center)
        rx, ry, rz = radii if isinstance(radii, (tuple, list)) else (radii,) * 3
        rings = []
        for r in range(rows + 1):
            ph = math.pi * (r + 0.0) / rows
            ph = min(max(ph, 0.22), math.pi - 0.22)
            ring = []
            for i in range(segs):
                a = 2 * math.pi * (i + 0.5 * (r % 2)) / segs
                k = 1.0 + rnd.uniform(-jitter, jitter)
                ring.append(c + Vector((rx * math.sin(ph) * math.cos(a) * k, ry * math.sin(ph) * math.sin(a) * k, -rz * math.cos(ph) * k)))
            rings.append((ring, w))
        self.loft(rings, mat)

    def sweep(self, path, radii, mat, w=None, sides=5, flat=1.0, up=(0, 0, 1), weights=None, phase=0.0):
        """A tube along `path`; radii are (across, up) or one number."""
        path = [Vector(p) for p in path]
        rings = []
        for i, p in enumerate(path):
            d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
            side = d.cross(Vector(up))
            side = side.normalized() if side.length > 1e-4 else Vector((1, 0, 0))
            top = side.cross(d).normalized()
            r = radii[i] if isinstance(radii, (list, tuple)) else radii
            ra, rb = r if isinstance(r, (tuple, list)) else (r, r * flat)
            ring = [p + side * (ra * math.cos(a)) + top * (rb * math.sin(a))
                    for a in (2 * math.pi * k / sides + phase for k in range(sides))]
            rings.append((ring, weights[i] if weights else w))
        self.loft(rings, mat)

    def build(self, coll):
        used = sorted(set(self.m))
        me = bpy.data.meshes.new(self.name)
        k = HEAD_SCALE if self.at == HEAD_AT else 1.0
        me.from_pydata([tuple(p * k + self.at) for p in self.v], [], self.f)
        for m in used:
            me.materials.append(slot(m))
        for poly, m in zip(me.polygons, self.m):
            poly.material_index = used.index(m)
            poly.use_smooth = False
        layer = me.uv_layers.new(name="UVMap")
        for poly, uv in zip(me.polygons, self.uv):
            for li, c in zip(poly.loop_indices, uv):
                layer.data[li].uv = c
        me.update()
        obj = bpy.data.objects.new(self.name, me)
        link(obj, coll)
        for i, ws in enumerate(self.w):
            for b, k in ws.items():
                (obj.vertex_groups.get(b) or obj.vertex_groups.new(name=b)).add([i], k, "REPLACE")
        return obj


def ring(center, rx, ry, n=10, power=1.0, phase=0.0, d=None):
    """An n-sided ring; power < 1 makes it boxier. `d`: the direction it faces."""
    c = Vector(center)
    u, v = Vector((1, 0, 0)), Vector((0, 1, 0))
    if d is not None:
        d = Vector(d).normalized()
        u = (u - d * d.dot(u)).normalized()
        v = d.cross(u) * (1 if d.z > 0 else -1)
    out = []
    for i in range(n):
        a = 2 * math.pi * (i + phase) / n
        x, y = math.cos(a), math.sin(a)
        x = math.copysign(abs(x) ** power, x)
        y = math.copysign(abs(y) ** power, y)
        out.append(c + u * (rx * x) + v * (ry * y))
    return out


# --- the head ---------------------------------------------------------------------

# Half of the neutral head, chin up; each row front to back:
# middle, beside it, mouth/eye corner, cheek, jaw side, ear, behind it, back, middle.
HEAD = [
    [(0, -.076, .000), (.017, -.074, .000), (.033, -.058, .007), (.047, -.032, .022), (.056, -.004, .040), (.055, .020, .046), (.049, .044, .042), (.030, .064, .036), (0, .070, .036)],
    [(0, -.089, .012), (.018, -.086, .013), (.038, -.067, .021), (.054, -.038, .036), (.063, -.004, .056), (.062, .024, .060), (.055, .052, .058), (.034, .076, .056), (0, .083, .056)],
    [(0, -.088, .032), (.018, -.085, .032), (.040, -.071, .037), (.057, -.043, .050), (.067, -.004, .070), (.066, .027, .074), (.059, .058, .073), (.036, .084, .072), (0, .092, .072)],
    [(0, -.092, .049), (.018, -.089, .049), (.041, -.074, .052), (.060, -.047, .064), (.070, -.005, .083), (.069, .029, .087), (.062, .063, .087), (.038, .091, .087), (0, .100, .087)],
    [(0, -.093, .070), (.017, -.089, .071), (.045, -.078, .076), (.065, -.050, .085), (.0725, -.006, .099), (.071, .031, .102), (.065, .067, .102), (.040, .097, .102), (0, .106, .102)],
    [(0, -.091, .092), (.014, -.085, .093), (.044, -.0795, .096), (.0665, -.051, .102), (.0735, -.008, .113), (.072, .032, .116), (.066, .070, .117), (.041, .101, .118), (0, .110, .118)],
    [(0, -.091, .110), (.0135, -.081, .108), (.036, -.0725, .107), (.063, -.050, .112), (.0735, -.010, .124), (.073, .032, .127), (.067, .071, .130), (.042, .103, .132), (0, .112, .132)],
    [(0, -.094, .126), (.0135, -.083, .127), (.036, -.0745, .128), (.062, -.052, .127), (.073, -.012, .135), (.073, .032, .140), (.067, .072, .145), (.042, .104, .148), (0, .113, .148)],
    [(0, -.100, .139), (.019, -.0985, .141), (.043, -.089, .143), (.0625, -.061, .141), (.072, -.015, .148), (.073, .032, .156), (.067, .071, .162), (.042, .102, .165), (0, .111, .165)],
    [(0, -.099, .166), (.021, -.096, .167), (.044, -.081, .168), (.0595, -.053, .168), (.069, -.010, .172), (.071, .032, .178), (.064, .068, .183), (.040, .095, .185), (0, .103, .185)],
    [(0, -.084, .197), (.020, -.081, .197), (.038, -.067, .197), (.051, -.043, .198), (.058, -.006, .201), (.060, .030, .204), (.053, .061, .205), (.032, .081, .205), (0, .088, .205)],
    [(0, -.050, .222), (.013, -.048, .222), (.024, -.038, .223), (.031, -.022, .224), (.035, .002, .226), (.035, .027, .226), (.030, .046, .225), (.018, .058, .224), (0, .061, .224)],
    [(0, -.018, .233), (.006, -.017, .233), (.011, -.012, .2335), (.014, -.005, .234), (.016, .006, .234), (.016, .016, .234), (.013, .026, .234), (.008, .032, .2335), (0, .034, .2335)],
]


def _whole(row):
    half = [Vector(p) for p in row]
    return half + [Vector((-p.x, p.y, p.z)) for p in reversed(half[1:-1])]


def head(coll):
    p = Part("head", HEAD_AT, "head")
    rings = []
    # The neck: into the collar below, up behind the jaw.
    n = len(_whole(HEAD[0]))

    def neck_ring(rx, ry, cy, z, front_z=0.0):
        out = []
        for k in range(n):
            a = -math.pi / 2 + 2 * math.pi * k / n
            f = max(0.0, -math.sin(a))
            out.append(Vector((rx * math.cos(a), cy + ry * math.sin(a), z + front_z * f)))
        return out
    rings.append((neck_ring(.060, .058, .014, -.115), {"chest": 0.5, "neck": 0.5}))
    rings.append((neck_ring(.053, .053, .012, -.055), {"neck": 1.0}))
    rings.append((neck_ring(.051, .055, .012, -.002, .006), {"neck": 0.4, "head": 0.6}))
    for row in HEAD:
        rings.append((_whole(row), None))
    p.loft(rings, "c_skin", cap=(False, True))
    # Ears: a slab with a cut-in front.
    for s in (1, -1):
        out = [(.0, .0), (.010, .022), (.016, .044), (.004, .054), (-.012, .048), (-.014, .022), (-.006, .002)]
        a, b = [], []
        for y, z in out:
            a.append(Vector((s * .068, .016 + y, .080 + z)))
            b.append(Vector((s * (.083 + .010 * (y + .014) / .03), .019 + y * 1.05, .079 + z * 1.04)))
        p.loft([(a, None), (b, None)], "c_skin", cap=(False, True))
    return p.build(coll)


class Surface:
    """Where the neutral head's skin is, to put things on it."""

    def __init__(self):
        v, f = [], []
        rows = [_whole(r) for r in HEAD]
        n = len(rows[0])
        for r in rows:
            v += r
        for r in range(len(rows) - 1):
            for i in range(n):
                j = (i + 1) % n
                f.append((r * n + i, r * n + j, (r + 1) * n + j, (r + 1) * n + i))
        f.append(tuple(range(n)))
        f.append(tuple((len(rows) - 1) * n + i for i in range(n)))
        self.tree = BVHTree.FromPolygons(v, f)

    def front(self, x, z, off=0.0):
        """Straight on to the face at (x, z)."""
        hit = self.tree.ray_cast(Vector((x, -0.4, z)), Vector((0, 1, 0)))[0]
        return (hit or Vector((x, -0.02, z))) + Vector((0, -off, 0))

    def around(self, deg, z, off=0.0):
        """From the head's axis out (0 = front, + = his left), at height z."""
        a = math.radians(deg)
        d = Vector((math.sin(a), -math.cos(a), 0))
        c = Vector((0, 0.005, max(z, 0.004)))
        hit = self.tree.ray_cast(c + d * 0.4, -d)[0]
        return (hit or c + d * 0.06) + d * off + Vector((0, 0, min(0.0, z - 0.004)))

    def ball(self, deg, up, off=0.0):
        """From the middle of the skull out: `up` degrees above level."""
        a, e = math.radians(deg), math.radians(up)
        d = Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))
        c = Vector((0, 0.008, 0.125))
        hit = self.tree.ray_cast(c + d * 0.4, -d)[0]
        return (hit or c + d * 0.09) + d * off


S = Surface()


# --- eyes, brows, noses, mouths ------------------------------------------------------

def eyes(coll, name, w, up, low, tilt, lid, iris=0.0098, power=1.0):
    """w/up/low: half width, height above and below; tilt: outer corner up."""
    p = Part("eyes_" + name, HEAD_AT, "head")
    n = 12
    cx, cz, cy = .0330, .1165, -.0805
    for s in (1, -1):
        def at(x, z, fwd=0.0):
            # x: outwards from the middle of the eye.
            return Vector((s * (cx + x), cy + .32 * x + 9.0 * x * x + 6.0 * z * z - fwd, cz + z + tilt * x))

        def edge(a, k=1.0, grow=0.0):
            x, z = math.cos(a), math.sin(a)
            h = up if z > 0 else low
            return x * (w * k + grow), math.copysign(abs(z) ** power, z) * (h * k + grow)
        ref = Vector((s * cx, 0, cz))
        ang = [2 * math.pi * i / n for i in range(n)]
        mid = p.vert(at(0, 0, .003))
        white = [p.vert(at(*edge(a, .55), .002)) for a in ang]
        rim = [p.vert(at(*edge(a))) for a in ang]
        for i in range(n):
            j = (i + 1) % n
            p.face([mid, white[i], white[j]], "c_white", ref)
            p.face([white[i], rim[i], rim[j], white[j]], "c_white", ref)
        # The iris and pupil, cut off by the lids.
        for mat, r, f in (("c_iris", iris, .0042), ("c_pupil", iris * .48, .0050)):
            pts = []
            for a in ang:
                x, z = math.cos(a) * r, math.sin(a) * r
                h = (up if z > 0 else low) * max(0.0, 1 - (abs(x) / w) ** 2) ** .5 * .97
                pts.append(p.vert(at(x, max(-h, min(h, z)), f)))
            p.face(pts, mat, ref)
        # Lids: a folded band around it, the upper one heavier.
        for i in range(n):
            j = (i + 1) % n
            band = []
            for a in (ang[i], ang[j]):
                top = max(0.0, math.sin(a))
                g = .0030 + lid * top
                x0, z0 = edge(a)
                x1, z1 = edge(a, 1.0, g * .5)
                x2, z2 = edge(a, 1.0, g + .0035)
                band.append([p.vert(at(x0, z0, -.0005)), p.vert(at(x1, z1, .0035 + .003 * top)), p.vert(at(x2, z2, -.0075))])
            for k in range(2):
                p.face([band[0][k], band[1][k], band[1][k + 1], band[0][k + 1]], "c_skin", ref)
    return p.build(coll)


def brows(coll, name, pts, thick):
    """pts: [(x, z)] from the nose outwards; thick: heights along it."""
    p = Part("brows_" + name, HEAD_AT, "head")
    for s in (1, -1):
        path = [S.front(x, z, .001) for x, z in pts]
        path = [Vector((q.x * s, q.y, q.z)) for q in path]
        p.sweep(path, [(.0045 if t > .003 else .003, t) for t in thick], "c_hair", sides=4, phase=math.pi / 4)
    return p.build(coll)


def nose(coll, name, bridge, tip, wing, proj, tip_z, hump=0.0, base_z=.0715):
    p = Part("nose_" + name, HEAD_AT, "head")
    ref = Vector((0, -.07, .095))
    ids = {}
    for s, k in ((1, "l"), (-1, "r")):
        for key, pos in {
            "top": (bridge * .85, -.0960, .131), "top_out": (bridge + .006, -.083, .128),
            "mid": (bridge, -.1040 - hump, .106), "mid_out": (bridge + .008, -.086, .102),
            "tip": (tip, -proj, tip_z), "under": (tip * .85, -proj + .008, tip_z - .0095),
            "wing": (wing, -.1010, tip_z + .002), "wing_out": (wing + .003, -.0870, tip_z + .003),
            "base": (wing * .85, -.0960, base_z), "base_out": (wing + .001, -.0860, base_z + .001),
        }.items():
            ids[key + k] = p.vert((pos[0] * s, pos[1], pos[2]))

    def f(*names):
        p.face([ids[x] for x in names], "c_skin", ref)
    f("topl", "topr", "midr", "midl")
    f("midl", "midr", "tipr", "tipl")
    f("tipl", "tipr", "underr", "underl")
    f("underl", "underr", "baser", "basel")
    for k in "lr":
        f("top" + k, "mid" + k, "mid_out" + k, "top_out" + k)
        f("mid" + k, "tip" + k, "wing" + k)
        f("mid" + k, "wing" + k, "wing_out" + k, "mid_out" + k)
        f("tip" + k, "under" + k, "base" + k, "wing" + k)
        f("wing" + k, "base" + k, "base_out" + k, "wing_out" + k)
    return p.build(coll)


def mouth(coll, name, w, up, low, curve=0.0, gap=.0008, fwd=.0045):
    """curve: corners up (+) or down (-); gap: how open it is."""
    p = Part("mouth_" + name, HEAD_AT, "head")
    zc = .0475
    n = 6
    cols = []
    for i in range(-n, n + 1):
        k = i / n
        x = k * w
        side = 1 - abs(k) ** 1.7
        bend = curve * abs(k) ** 1.6
        bow = .0016 * math.exp(-((abs(k) - .28) / .18) ** 2) - .0012 * math.exp(-(k / .13) ** 2)
        z0 = zc + bend
        q = S.front(x, z0)
        up_e = z0 + gap * side + up * side + (bow if side > 0 else 0)
        lo_e = z0 - gap * side * 1.6 - low * side
        col = [Vector((x, q.y - .0003, up_e + .0006)), Vector((x, q.y - fwd * side - .0008, z0 + gap * side + up * side * .45)),
               Vector((x, q.y - .0015 * side - .0004, z0 + gap * side)), Vector((x, q.y + .001 - .0010 * side, z0)),
               Vector((x, q.y - .0015 * side - .0004, z0 - gap * side * 1.6)),
               Vector((x, q.y - fwd * 1.05 * side - .0008, z0 - gap * side * 1.6 - low * side * .5)), Vector((x, q.y - .0003, lo_e - .0006))]
        cols.append([p.vert(c) for c in col])
    ref = Vector((0, 0, zc))
    for a, b in zip(cols, cols[1:]):
        for r in range(6):
            p.face([a[r], b[r], b[r + 1], a[r + 1]], "c_mouth" if r in (2, 3) else "c_lip", ref)
    if gap > .004:
        # Teeth in an open mouth.
        for i in range(-2, 3):
            c = S.front(i * .0062, zc + gap * .62)
            p.box((c.x, c.y - .0006, c.z), (.0056, .003, gap * .62), "c_white")
    return p.build(coll)


# --- facial hair -----------------------------------------------------------------------

JAW = [(0, .002), (20, .004), (40, .018), (60, .036), (80, .050)]


def moustache(p, half, thick, droop=0.0, curl=0.0, out=.005, depth=1.0):
    """half: how far out it goes; thick: heights from the middle out."""
    for s in (1, -1):
        path, rad = [], []
        m = len(thick)
        for i, t in enumerate(thick):
            k = i / (m - 1)
            x = .0015 + half * k
            z = .0640 - droop * k ** 1.5
            q = S.front(min(x, .055), max(z, .03), out * (1 - .5 * k))
            q.x = x
            if curl and k > .6:
                c = (k - .6) / .4
                q.z += curl * c * c
                q.y -= .004 * c
            path.append(Vector((q.x * s, q.y, q.z if curl else z)))
            rad.append((t * .8 * depth, t))
        p.sweep(path, rad, "c_hair", sides=6)


def beard(p, thick, hang, edge=None, jag=0.0, steps=15, span=82, mat="c_hair", seed=1, point=0.0, width=1.0):
    """The beard shell: from its upper edge on the cheeks, over the jaw,
    down to `hang` below the chin and back in under it."""
    rnd = random.Random(seed)
    edge = edge or [(0, .036), (14, .037), (24, .056), (34, .063), (50, .060), (64, .078), (74, .104), (82, .126)]
    rows = []
    for i in range(steps):
        k = 2 * i / (steps - 1) - 1
        a = k * span
        ab = abs(a)
        zt = table(edge, ab)
        zj = min(table(JAW, ab), zt - .010)
        f = max(0.0, 1 - (ab / span) ** 2)            # 1 at the chin, 0 at the sideburn
        t = thick * (.45 + .55 * f)
        tooth = (1 if i % 2 else -1) * jag * f + rnd.uniform(-.3, .3) * jag
        lo = zj - hang * f ** (.8 + point) - tooth
        c = [S.around(a, zt, .0006), S.around(a, zt - .004, t * .75), S.around(a, lerp(zt, zj, .55), t * 1.05), S.around(a, zj + .002, t)]
        rim = S.around(a, max(zj, .004), t * .9)
        low = Vector((rim.x * lerp(1.0, .55 * width, f * min(1.0, hang / .05)), rim.y + .010 * f * min(1.0, hang / .05), lo - .002))
        mid = rim.lerp(low, .5) + Vector((rim.x * .10, -.006 * f, 0)) * min(1.0, hang / .03)
        inn = Vector((rim.x * .62, rim.y * .55, max(lo + hang * .35, zj - .004)))
        rows.append([p.vert(q) for q in c + [mid, low, inn]])
    for a, b in zip(rows, rows[1:]):
        for r in range(6):
            m = (p.v[a[r]] + p.v[b[r]]) / 2
            p.face([a[r], b[r], b[r + 1], a[r + 1]], mat, Vector((m.x * .35, m.y * .35, m.z + (.0 if r < 4 else .03))))
    return rows


def tuft(p, at, tip, r, seed=0):
    """A lock of hair: a crooked pyramid."""
    at, tip = Vector(at), Vector(tip)
    rnd = random.Random(seed)
    mid = at.lerp(tip, .45) + Vector((rnd.uniform(-.2, .2) * r, -r * .25, 0))
    p.sweep([at, mid, tip], [r, r * .85, r * .12], "c_hair", sides=4, up=(0, 1, 0), phase=.6)


def braid(p, at, length, r, links=5):
    at = Vector(at)
    for i in range(links):
        k = i / (links - 1)
        c = at + Vector(((.25 if i % 2 else -.25) * r, -.004, -length * k))
        rr = r * (1 - .35 * k)
        p.blob(c, (rr, rr, length / links * .72), "c_hair", segs=6, rows=4)
    p.blob(at + Vector((0, -.004, -length * 1.08)), (r * .55, r * .55, r * .5), "c_strap", segs=6, rows=3)
    tuft(p, at + Vector((0, -.004, -length * 1.1)), at + Vector((0, -.002, -length * 1.32)), r * .7)


def facial_hair(coll):
    out = []

    def part(name):
        p = Part("beard_" + name, HEAD_AT, "head")
        out.append(p)
        return p
    moustache(part("thin_mustache"), .028, [.0022, .0030, .0026, .0008], droop=.006, out=.003)
    moustache(part("thick_mustache"), .034, [.0050, .0072, .0066, .0035], droop=.011, out=.006)
    moustache(part("handlebar"), .050, [.0040, .0060, .0052, .0038, .0026, .0008], droop=.012, curl=.020, out=.006)
    strap = [(0, .015), (20, .016), (40, .031), (60, .052), (74, .096), (82, .124)]
    beard(part("chin_strap"), .0045, .002, edge=strap)
    p = part("goatee")
    beard(p, .010, .024, edge=[(0, .034), (16, .033), (24, .022)], steps=7, span=24, point=.3)
    moustache(p, .022, [.0022, .0032, .0024, .0008], droop=.006, out=.003)
    p = part("stubble")
    beard(p, .0042, .001, mat="c_stubble")
    moustache_shell(p)
    p = part("short_beard")
    beard(p, .0065, .006)
    moustache(p, .031, [.0034, .0050, .0050, .0046], droop=.012, out=.004)
    p = part("full_beard")
    beard(p, .0125, .030, jag=.002)
    moustache(p, .034, [.0045, .0066, .0068, .0060], droop=.014, out=.006)
    p = part("bushy_beard")
    beard(p, .0200, .050, jag=.006, width=1.35)
    for i, (a, z, l) in enumerate([(-62, .045, .030), (-44, .020, .042), (-26, .006, .046), (-9, -.004, .050), (9, -.002, .048), (26, .006, .046), (44, .020, .042), (62, .045, .030),
                                   (-36, .040, .032), (36, .040, .032), (-17, -.022, .046), (17, -.022, .046), (0, -.030, .046)]):
        b = S.around(a, z, .014)
        tuft(p, b, b + Vector((b.x * .22, -.008, -l)), .0135, i)
    moustache(p, .037, [.0060, .0085, .0085, .0060], droop=.016, out=.009)
    p = part("braided_beard")
    beard(p, .0095, .012)
    c = S.around(0, .004, .006)
    braid(p, c + Vector((0, .004, -.018)), .085, .0125, 6)
    for s in (1, -1):
        b = S.around(46 * s, .022, .008)
        braid(p, b + Vector((0, 0, -.008)), .062, .0085, 5)
    moustache(p, .033, [.0045, .0065, .0062, .0050], droop=.014, out=.006)
    p = part("long_beard")
    beard(p, .0150, .115, jag=.006, point=.15, width=1.15)
    for i, (x, l) in enumerate([(-.026, .070), (-.009, .092), (.009, .096), (.026, .072)]):
        tuft(p, (x, -.092, -.010), (x * .55, -.078, -.030 - l), .0105, i + 40)
    moustache(p, .036, [.0050, .0076, .0076, .0055], droop=.018, out=.008)
    p = part("wild_beard")
    beard(p, .0170, .060, jag=.012, width=1.4)
    rnd = random.Random(5)
    for i in range(26):
        a = -72 + 144 * i / 25
        f = 1 - (abs(a) / 80) ** 2
        z = table(JAW, abs(a)) + rnd.uniform(-.006, .026)
        b = S.around(a, z, .011)
        l = lerp(.022, .078, f) * rnd.uniform(.8, 1.2)
        tuft(p, b, b + Vector((b.x * rnd.uniform(.25, .65), -rnd.uniform(.0, .018), -l)), rnd.uniform(.008, .012), i)
    moustache(p, .040, [.0060, .0090, .0085, .0040], droop=.020, out=.009)
    return [q.build(coll) for q in out]


def moustache_shell(p):
    """Stubble on the upper lip."""
    cols = []
    for i in range(-5, 6):
        x = i / 5 * .033
        cols.append([p.vert(S.front(x, z, .0026)) for z in (.0700 - .010 * (i / 5) ** 2, .0555)])
    for a, b in zip(cols, cols[1:]):
        p.face([a[0], b[0], b[1], a[1]], "c_stubble", (0, 0, .06))


# --- hair and hats ------------------------------------------------------------------------

HAIRLINE = [(0, 36), (25, 34), (45, 24), (62, 6), (76, -8), (90, 4), (104, -14), (125, -32), (180, -38)]


HATLINE = [(0, 30), (60, 20), (90, 13), (180, -4)]


def scalp(p, off, line=HAIRLINE, segs=20, rows=5, jitter=0.0, seed=3, mat="c_hair", lift=None, hat=False):
    """Hair as a shell on the skull, from the hairline to the crown (or
    only to the rim of a hat)."""
    if hat:
        rows, lift = 3, None
    rnd = random.Random(seed)
    grid = []
    for i in range(segs):
        a = 360 * i / segs
        d = a if a <= 180 else 360 - a
        base = table(line, d)
        col = [p.vert(S.ball(a, base, .0004))]
        for r in range(rows):
            up = lerp(base + 3, max(base + 5, table(HATLINE, d) + 7) if hat else 82, r / (rows - 1))
            o = (min(off, .0095) if hat else off) * (.8 if r == 0 else 1.0) * (1 + rnd.uniform(-jitter, jitter))
            if lift:
                o += lift(d, up)
            col.append(p.vert(S.ball(a, up, o)))
        grid.append(col)
    ref = Vector((0, .008, .11))
    for i in range(segs):
        a, b = grid[i], grid[(i + 1) % segs]
        for r in range(rows):
            p.face([a[r], b[r], b[r + 1], a[r + 1]], mat, ref)
    if not hat:
        p.face([c[-1] for c in grid], mat, ref)


def hair(coll, hat=False):
    """`hat`: the same styles cut to fit under a hat (hathair_*)."""
    out = []

    def part(name):
        p = Part(("hathair_" if hat else "hair_") + name, HEAD_AT, "head")
        out.append(p)
        return p
    scalp(part("buzz"), .0062, hat=hat)
    p = part("short")
    scalp(p, .011, jitter=.18, lift=lambda d, up: .010 * max(0.0, 1 - d / 70) * max(0.0, up / 90), hat=hat)
    for i, a in enumerate(() if hat else (-38, -22, -6, 10, 26)):
        b = S.ball(a, 42, .008)
        tuft(p, b + Vector((0, .010, .006)), b + Vector((.010, -.016, .010)), .013, i)
    p = part("side_part")
    scalp(p, .012, jitter=.06, lift=lambda d, up: .012 * max(0.0, up / 90), hat=hat)
    sweepy = [S.ball(-24, 46, .012), S.ball(-2, 47, .022), S.ball(24, 43, .021), S.ball(48, 30, .013), S.ball(62, 14, .007)]
    if not hat:
        p.sweep(sweepy, [(.012, .010), (.017, .014), (.017, .014), (.013, .011), (.006, .005)], "c_hair", sides=6)
    p = part("curly")
    scalp(p, .012, hat=hat)
    rnd = random.Random(8)
    n = 74
    for i in range(n):
        # Curls spread evenly over the scalp (a golden spiral).
        up = math.degrees(math.asin(lerp(1.0, -.45, (i + .5) / n)))
        a = (i * 137.508) % 360
        d = a if a <= 180 else 360 - a
        if up < table(HAIRLINE, d) + 4 or (hat and up > table(HATLINE, d) - 6):
            continue
        r = rnd.uniform(.019, .026)
        p.blob(S.ball(a, up, .019 + .012 * max(0.0, up / 90)), r, "c_hair", segs=6, rows=4, jitter=.12, seed=i)
    p = part("long")
    scalp(p, .012, jitter=.05, hat=hat)
    # Falls behind the ears to the shoulders.
    cols = []
    for i in range(15):
        a = 78 + 204 * i / 14
        d = a if a <= 180 else 360 - a
        o = .016 if i % 2 else .011
        q = [S.ball(a, table(HATLINE, d) if hat else 30, .009 if hat else .012), S.ball(a, -8 if hat else 4, o + .004), S.ball(a, -24, o + .002)]
        e = q[-1]
        q += [Vector((e.x * 1.12, max(e.y, .012) * 1.02 + .006, .010)), Vector((e.x * 1.10, max(e.y, .012) * 1.02 + .010, -.045 - (.012 if i % 2 else 0))),
              Vector((e.x * .8, max(e.y, .012) * .8, -.040))]
        cols.append([p.vert(v) for v in q])
    for a, b in zip(cols, cols[1:]):
        for r in range(5):
            p.face([a[r], b[r], b[r + 1], a[r + 1]], "c_hair", (0, .015, p.v[a[r]].z + (.03 if r == 4 else 0)))
    p = part("ponytail")
    scalp(p, .009, jitter=.04, hat=hat)
    t = S.ball(180, -16 if hat else 20, .008)
    p.blob(t + Vector((0, .006, 0)), .013, "c_strap", segs=7, rows=4)
    p.sweep([t + Vector((0, .010, .004)), t + Vector((0, .038, .002)), t + Vector((0, .050, -.040)), t + Vector((0, .042, -.095)), t + Vector((0, .034, -.135))],
            [.011, .021, .023, .017, .003], "c_hair", sides=6, up=(1, 0, 0))
    p = part("bun")
    scalp(p, .009, jitter=.04, hat=hat)
    t = S.ball(180, 58, .010)
    if not hat:
        p.blob(t + Vector((0, .008, .014)), (.030, .028, .026), "c_hair", segs=8, rows=5, jitter=.07)
    p = part("braids")
    scalp(p, .009, jitter=.04, hat=hat)
    for s in (1, -1):
        b = S.around(100 * s, .058, .012)
        braid(p, b, .125, .0145, 7)
    return [q.build(coll) for q in out]


def crown(p, off, mat, line=HATLINE, segs=16, rows=4, top=0.0, band=None):
    grid = []
    for i in range(segs):
        a = 360 * i / segs
        d = a if a <= 180 else 360 - a
        base = table(line, d)
        col = [p.vert(S.ball(a, base, .001))]
        for r in range(rows + 1):
            up = lerp(base, 80, r / rows)
            col.append(p.vert(S.ball(a, up, off + top * max(0.0, math.sin(math.radians(max(0, up)))) ** 2)))
        grid.append(col)
    ref = Vector((0, .008, .13))
    for i in range(segs):
        a, b = grid[i], grid[(i + 1) % segs]
        for r in range(rows + 1):
            p.face([a[r], b[r], b[r + 1], a[r + 1]], band if band and r <= 1 else mat, ref)
    p.face([c[-1] for c in grid], mat, ref)
    return grid


def around_line(line, segs, off, dz=0.0):
    out = []
    for i in range(segs + 1):
        a = 360 * i / segs
        d = a if a <= 180 else 360 - a
        out.append(S.ball(a, table(line, d), off) + Vector((0, 0, dz)))
    return out


def hats(coll):
    out = []

    def part(name):
        p = Part("hat_" + name, HEAD_AT, "head")
        out.append(p)
        return p

    def band(p, line, off, r, mat, segs=16, dz=0.0):
        pts = around_line(line, segs, off, dz)
        ids = []
        for q in pts[:-1]:
            d = Vector((q.x, q.y, 0)).normalized()
            ids.append([p.vert(q + d * r[0] * x + Vector((0, 0, r[1] * z))) for x, z in ((0, -1), (1, -.55), (1, .55), (0, 1))])
        for a, b in zip(ids, ids[1:] + ids[:1]):
            for k in range(3):
                p.face([a[k], b[k], b[k + 1], a[k + 1]], mat, (0, 0, p.v[a[k]].z))
    p = part("beanie")
    crown(p, .015, "c_hat", top=.014)
    band(p, HATLINE, .013, (.008, .017), "c_hat_dark", dz=.006)
    p.blob((0, .008, .268), (.021, .021, .019), "c_hat_dark", segs=7, rows=4, jitter=.12)
    p = part("cap")
    crown(p, .013, "c_hat", top=.010)
    # The visor.
    rows = []
    for i in range(9):
        a = -56 + 112 * i / 8
        q = S.ball(a, table(HATLINE, abs(a)) + 2, .010)
        k = math.cos(math.radians(a * 1.45))
        f = q + Vector((q.x * .10, -.062 * max(k, 0.0), -.014 * max(k, 0.0) - .006 * abs(a) / 56))
        rows.append([p.vert(v) for v in (q + Vector((0, 0, .004)), f + Vector((0, 0, .002)), f - Vector((0, 0, .003)), q - Vector((0, 0, .003)))])
    for a, b in zip(rows, rows[1:]):
        m = (p.v[a[0]] + p.v[b[1]] + p.v[a[2]] + p.v[b[3]]) / 4
        for r in range(4):
            p.face([a[r], b[r], b[(r + 1) % 4], a[(r + 1) % 4]], "c_hat_dark", m)
    p.box(S.ball(0, 48, .016), (.040, .006, .026), "c_hat_dark")
    p.blob((0, .008, .245), (.007, .007, .004), "c_hat_dark", segs=6, rows=3)
    p = part("boonie")
    crown(p, .014, "c_hat", top=.012)
    band(p, HATLINE, .013, (.004, .008), "c_hat_dark", dz=.010)
    grid = []
    for i in range(16):
        a = 360 * i / 16
        d = a if a <= 180 else 360 - a
        q = S.ball(a, table(HATLINE, d) + 1, .010)
        o = Vector((q.x, q.y, 0)).normalized()
        wave = .006 * math.cos(math.radians(2 * a))
        r = q + o * .052 + Vector((0, 0, -.012 + wave))
        grid.append([p.vert(v) for v in (q + Vector((0, 0, .004)), r + Vector((0, 0, .003)), r - Vector((0, 0, .003)), q - Vector((0, 0, .003)))])
    for a, b in zip(grid, grid[1:] + grid[:1]):
        m = (p.v[a[0]] + p.v[b[1]] + p.v[a[2]] + p.v[b[3]]) / 4
        for r in range(3):
            p.face([a[r], b[r], b[r + 1], a[r + 1]], "c_hat", m)
    p = part("headlamp")
    line = [(0, 27), (60, 20), (90, 14), (180, 2)]
    band(p, line, .011, (.004, .009), "c_hat_dark")
    q = S.ball(0, 27, .017)
    p.box(q, (.046, .016, .030), "c_dark")
    lamp = [q + Vector((0, y, 0)) for y in (-.004, -.016)]
    p.loft([(ring(lamp[0], .012, .012, 8, d=(0, 1, .001)), None), (ring(lamp[1], .013, .013, 8, d=(0, 1, .001)), None)], "c_metal", cap=(False, False))
    ids = [p.vert(v) for v in ring(lamp[1] + Vector((0, .001, 0)), .0125, .0125, 8, d=(0, 1, .001))]
    p.face(ids, "c_lens", q + Vector((0, .05, 0)))
    return [q.build(coll) for q in out]


def glasses(coll):
    p = Part("glasses", HEAD_AT, "head")
    for s in (1, -1):
        pts = []
        for i in range(9):
            a = 2 * math.pi * i / 8
            pts.append(Vector((s * (.033 + .021 * math.cos(a)), -.0965 + .10 * abs(.021 * math.cos(a)), .1165 + .019 * math.sin(a))))
        p.sweep(pts, .0018, "c_dark", sides=4, up=(0, 1, 0))
        p.sweep([(s * .054, -.093, .121), (s * .072, -.060, .122), (s * .080, .018, .126)], .0019, "c_dark", sides=4)
    p.sweep([(.0125, -.0960, .121), (0, -.1010, .124), (-.0125, -.0960, .121)], .0018, "c_dark", sides=4)
    return p.build(coll)


# --- the photo head (NIGHTMARE) ---------------------------------------------------------------

def photo_head(coll, name="photo_head", at=None, scale=1.0, neck=True):
    """A crude, few-sided head with a photo pasted flat on the front, the
    way old games did it, under a block of curls. The photo is
    assets/textures/photo_face.png (the head stays plain without it)."""
    p = Part(name, at or HEAD_AT, "head")
    rows = [  # z, half width, front y (middle), front y (sides), back y
        (-.002, .030, -.070, -.060, .050), (.030, .056, -.097, -.058, .075), (.075, .074, -.108, -.055, .098),
        (.120, .080, -.106, -.054, .108), (.170, .079, -.104, -.052, .108), (.212, .062, -.078, -.040, .088)]
    grid = []
    for z, w, fy, sy, by in rows:
        grid.append([p.vert(q) for q in ((0, fy, z), (w * .80, sy - .012, z), (w, -.008, z), (w * .8, by * .75, z), (0, by, z),
                                         (-w * .8, by * .75, z), (-w, -.008, z), (-w * .80, sy - .012, z))])

    def uv(i):
        v = p.v[i]
        # Sides: the photo smears round towards the ears.
        x = v.x if v.y < -.03 else math.copysign(.084, v.x)
        return (.5 + x / .170, (v.z + .002) / .214)
    for a, b in zip(grid, grid[1:]):
        for i in range(8):
            j = (i + 1) % 8
            f = [a[i], a[j], b[j], b[i]]
            photo = i in (0, 1, 6, 7)
            p.face(f, "c_photo" if photo else "c_hair", (0, 0, p.v[a[i]].z + .01), [uv(k) for k in f] if photo else None)
    p.face(grid[0], "c_photo", (0, 0, .1), [(.5, .06)] * 8)
    p.face(grid[-1], "c_hair", (0, 0, .1))
    if neck:
        p.loft([(ring((0, .012, -.115), .058, .058, 6), {"chest": .5, "neck": .5}), (ring((0, .008, .020), .050, .050, 6), {"neck": .4, "head": .6})],
               "c_skin", cap=(False, False))
    for s in (1, -1):
        p.box((s * .084, .012, .098), (.014, .030, .048), "c_skin")
    rnd = random.Random(21)
    for i, (x, y, z, r) in enumerate([(0, -.050, .232, .052), (.052, -.040, .222, .046), (-.052, -.040, .222, .046), (.084, .004, .190, .044), (-.084, .004, .190, .044),
                                      (0, .020, .262, .058), (.050, .040, .245, .050), (-.050, .040, .245, .050), (.076, .058, .170, .046), (-.076, .058, .170, .046),
                                      (0, .092, .205, .058), (.040, .104, .150, .046), (-.040, .104, .150, .046)]):
        p.blob((x, y, z), r, "c_hair", segs=6, rows=4, jitter=.13, seed=i)
    if scale != 1.0:
        p.v = [v * scale for v in p.v]
    return p.build(coll)


# --- clothes ----------------------------------------------------------------------------------------

def body_w(z):
    """Bone weights of the trunk by height."""
    rows = [(.98, "hips"), (1.12, "spine"), (1.27, "chest"), (1.49, "chest"), (1.55, "neck")]
    if z <= rows[0][0]:
        return {"hips": 1.0}
    for (z0, b0), (z1, b1) in zip(rows, rows[1:]):
        if z <= z1:
            k = (z - z0) / (z1 - z0)
            return {b0: 1.0} if b0 == b1 else {b0: 1 - k, b1: k}
    return {"neck": 1.0}


def trunk(p, rows, mat, n=12, mats=None, cap=(True, False)):
    """rows: (z, half width, half depth, y)."""
    p.loft([(ring((0, y, z), rx, ry, n, .82, .5), body_w(z)) for z, rx, ry, y in rows], mat, cap=cap, mats=mats)


# Hem, belly, waist, ribs, chest, armpit, shoulders, neck.
TRUNK = [(.885, .187, .130, .004), (.98, .166, .118, .004), (1.08, .152, .110, .004), (1.18, .160, .114, .003), (1.29, .176, .122, .000),
         (1.39, .188, .120, .002), (1.448, .172, .098, .008), (1.488, .110, .082, .012), (1.502, .092, .076, .012)]


def grow(rows, k, dz=0.0):
    return [(z + dz, rx + k, ry + k, y) for z, rx, ry, y in rows]


def limb_rows(J, s, a, b, spec):
    """spec: (t along the bone, radius, weights)."""
    A, B = Vector(J[a + "." + s]), Vector(J[b + "." + s])
    d = (B - A).normalized()
    return [(ring(A + (B - A) * t if not isinstance(t, Vector) else t, r[0] if isinstance(r, tuple) else r, r[1] if isinstance(r, tuple) else r, 8, .9, .5, d), w)
            for t, r, w in spec]


def sleeve(p, J, s, mat, k=0.0, end=.93, cuff=None, short=False, cuff_mat=None):
    ua, fa = "upperarm." + s, "forearm." + s
    x = 1 if s == "L" else -1
    A, B, C = Vector(J["shoulder." + s]), Vector(J["elbow." + s]), Vector(J["wrist." + s])
    d1, d2 = (B - A).normalized(), (C - B).normalized()
    rows = [(ring(A + Vector((-.045 * x, 0, .034 + k)), .022, .040, 8, .9, .5, d1), {ua: .6, "chest": .4}),
            (ring(A + Vector((-.012 * x, 0, .018 + k * .5)), .052 + k, .058 + k, 8, .9, .5, d1), {ua: .8, "chest": .2}),
            (ring(A + d1 * .040, .062 + k, .064 + k, 8, .9, .5, d1), {ua: 1.0}),
            (ring(A + d1 * .13, .056 + k, .058 + k, 8, .9, .5, d1), {ua: 1.0})]
    if short:
        rows.append((ring(A + d1 * .165, .058 + k, .060 + k, 8, .9, .5, d1), {ua: 1.0}))
        p.loft(rows, mat, cap=(True, True))
        return
    L = (B - A).length
    M = (C - B).length
    rows += [(ring(A + d1 * (L - .045), .050 + k, .052 + k, 8, .9, .5, d1), {ua: .9, fa: .1}),
             (ring(B, .049 + k, .051 + k, 8, .9, .5, d1 + d2), {ua: .5, fa: .5}),
             (ring(B + d2 * .045, .048 + k, .050 + k, 8, .9, .5, d2), {ua: .1, fa: .9}),
             (ring(B + d2 * M * .6, .043 + k, .044 + k, 8, .9, .5, d2), {fa: 1.0}),
             (ring(B + d2 * M * (end - .10), .039 + k, .040 + k, 8, .9, .5, d2), {fa: 1.0})]
    p.loft(rows, mat, cap=(True, False))
    c = (cuff or .042) + k * .6
    p.loft([(ring(B + d2 * M * t, r, r, 8, .9, .5, d2), {fa: 1.0}) for t, r in ((end - .115, c * .94), (end - .09, c), (end - .01, c), (end, c * .72))],
           cuff_mat or mat, cap=(True, True))


def bare_arm(p, J, s, start=0.0):
    ua, fa = "upperarm." + s, "forearm." + s
    A, B, C = Vector(J["shoulder." + s]), Vector(J["elbow." + s]), Vector(J["wrist." + s])
    d1, d2 = (B - A).normalized(), (C - B).normalized()
    M = (C - B).length
    p.loft([(ring(A + d1 * .10, .044, .046, 8, 1, .5, d1), {ua: 1.0}), (ring(A + d1 * .20, .043, .046, 8, 1, .5, d1), {ua: 1.0}),
            (ring(B - d1 * .04, .038, .040, 8, 1, .5, d1), {ua: .9, fa: .1}), (ring(B, .038, .040, 8, 1, .5, d1 + d2), {ua: .5, fa: .5}),
            (ring(B + d2 * .06, .042, .042, 8, 1, .5, d2), {fa: 1.0}), (ring(B + d2 * M * .75, .032, .031, 8, 1, .5, d2), {fa: 1.0}),
            (ring(C, .025, .023, 8, 1, .5, d2), {fa: .7, "hand." + s: .3})], "c_skin", cap=(True, False))


def collar(p, mat, h=.050, r=.090, w=None, open_front=True, z=1.478):
    """A stand-up collar, open at the throat."""
    n = 11
    ids = []
    for i in range(n):
        a = math.radians(-90 + (22 if open_front else 0) + (316 if open_front else 360) * i / (n - 1 if open_front else n))
        d = Vector((math.cos(a), math.sin(a) * .92, 0))
        c = Vector((0, .012, z))
        k = .72 + .28 * (.5 + .5 * math.sin(a))
        ids.append([p.vert(c + d * r + Vector((0, 0, 0)), {"chest": 1.0}), p.vert(c + d * (r * .93) + Vector((0, 0, h * k)), w or {"chest": .6, "neck": .4}),
                    p.vert(c + d * (r * .80) + Vector((0, 0, h * k * .92)), w or {"chest": .6, "neck": .4}), p.vert(c + d * (r * .80), {"chest": 1.0})])
    pairs = list(zip(ids, ids[1:])) + ([] if open_front else [(ids[-1], ids[0])])
    for a, b in pairs:
        m = (p.v[a[0]] + p.v[a[2]] + p.v[b[0]] + p.v[b[2]]) / 4
        for k in range(3):
            p.face([a[k], b[k], b[k + 1], a[k + 1]], mat, m)
    if open_front:
        for e in (ids[0], ids[-1]):
            p.face(e, mat, Vector((0, .012, z + .02)) + Vector((0, .1, 0)))


def pocket(p, x, z, mat, size=(.066, .014, .070), y=None, w=None, flap=True):
    yy = y if y is not None else -.121
    p.box((x, yy, z), size, mat, w or body_w(z))
    if flap:
        p.box((x, yy - .004, z + size[2] * .42), (size[0] * 1.08, size[1], size[2] * .32), mat, w or body_w(z))


def zipper(p, rows, mat, out=.003):
    path = [(0, y - ry - out, z) for z, rx, ry, y in rows]
    p.loft([([Vector((x, q[1], q[2])) + Vector((0, dy, 0)) for x, dy in ((-.008, .004), (-.006, -.003), (.006, -.003), (.008, .004))], body_w(q[2])) for q in path],
           mat, cap=(False, False), closed=False)


def tops(coll, J):
    out = []

    def part(name):
        p = Part("top_" + name, bone="chest")
        out.append(p)
        return p
    # Puffer vest over a flannel shirt.
    p = part("vest")
    quilt = [(.900, .176, .124, .004), (.915, .190, .138, .004)]
    base = [(z, rx, ry, y) for z, rx, ry, y in TRUNK]
    zs = [.955, 1.025, 1.095, 1.165, 1.235, 1.305, 1.375]

    def at(z):
        return tuple(table([(r[0], r[i]) for r in base], z) for i in (1, 2, 3))
    for i, z in enumerate(zs):
        rx, ry, y = at(z)
        quilt.append((z, rx + .024, ry + .024, y))
        rx, ry, y = at(z + .034)
        quilt.append((z + .034, rx + .012, ry + .012, y))
    quilt += [(1.440, .176, .114, .006), (1.482, .124, .096, .010), (1.505, .100, .086, .012)]
    trunk(p, quilt, "c_top")
    zipper(p, [q for q in quilt if q[0] > .91], "c_top_dark", .002)
    collar(p, "c_top", .056, .096)
    for s in "LR":
        sleeve(p, J, s, "c_shirt", .0)
        pocket(p, .085 * (1 if s == "L" else -1), 1.02, "c_top_dark", (.080, .014, .070), -.134, flap=False)
    # Rain jacket: hood down on the back, storm flap, long hem.
    p = part("jacket")
    rows = grow(TRUNK, .010)
    rows[0] = (.850, .182, .134, .004)
    trunk(p, rows, "c_top")
    zipper(p, rows, "c_top_dark", .004)
    collar(p, "c_top", .060, .100)
    p.blob((0, .098, 1.475), (.100, .052, .060), "c_top_dark", {"chest": 1.0}, 8, 4)
    for s in "LR":
        x = 1 if s == "L" else -1
        sleeve(p, J, s, "c_top", .006, cuff_mat="c_top_dark")
        pocket(p, .088 * x, .995, "c_top", (.086, .018, .092), -.126)
        pocket(p, .080 * x, 1.300, "c_top", (.070, .014, .072), -.129)
    # Hoodie.
    p = part("hoodie")
    rows = grow(TRUNK, .006)
    trunk(p, rows, "c_top")
    p.loft([(ring((0, .004, z), rx, ry, 12, .82, .5), {"hips": 1.0}) for z, rx, ry in ((.868, .150, .108), (.880, .168, .124), (.915, .168, .124))], "c_top_dark")
    p.box((0, -.124, 1.030), (.190, .026, .105), "c_top_dark", body_w(1.03), taper=.82)
    p.sweep([(math.sin(math.radians(a)) * .088, .012 - math.cos(math.radians(a)) * .078, 1.505 + .010 * (1 - math.cos(math.radians(a)))) for a in range(0, 361, 36)],
            [(.021, .025)] * 11, "c_top_dark", {"chest": .7, "neck": .3}, sides=6)
    p.blob((0, .104, 1.455), (.094, .046, .070), "c_top", {"chest": 1.0}, 8, 4)
    for s in "LR":
        x = 1 if s == "L" else -1
        sleeve(p, J, s, "c_top", .004, cuff_mat="c_top_dark")
        p.sweep([(.026 * x, -.092, 1.480), (.030 * x, -.128, 1.410), (.028 * x, -.131, 1.350)], .0035, "c_strap", {"chest": 1.0}, sides=4)
    # Flannel shirt, sleeves rolled over the elbow.
    p = part("flannel")
    trunk(p, TRUNK, "c_shirt")
    zipper(p, TRUNK, "c_shirt", .002)
    collar(p, "c_shirt", .034, .092)
    for i in range(6):
        z = .94 + i * .092
        rx, ry, y = at(z)
        p.blob((0, y - ry - .006, z), (.005, .003, .005), "c_white", body_w(z), 6, 3)
    for s in "LR":
        x = 1 if s == "L" else -1
        sleeve(p, J, s, "c_shirt", 0)
        pocket(p, .080 * x, 1.310, "c_shirt", (.066, .010, .068), -.120)
    # T-shirt, bare arms.
    p = part("tshirt")
    trunk(p, TRUNK, "c_top")
    p.sweep([(math.sin(math.radians(a)) * .080, .012 - math.cos(math.radians(a)) * .070, 1.500) for a in range(0, 361, 36)],
            [(.010, .009)] * 11, "c_top_dark", {"chest": .8, "neck": .2}, sides=5)
    p.box((0, -.122, 1.300), (.090, .006, .070), "c_top_dark", body_w(1.30))
    for s in "LR":
        sleeve(p, J, s, "c_top", .002, short=True)
        bare_arm(p, J, s)
    return [q.build(coll) for q in out]


def leg(p, J, s, mat, k=0.0, end=.16, shorts=False):
    th, sh = "thigh." + s, "shin." + s
    x = 1 if s == "L" else -1
    A, B, C = Vector(J["hip." + s]), Vector(J["knee." + s]), Vector(J["ankle." + s])
    d1, d2 = (B - A).normalized(), (C - B).normalized()
    L = (B - A).length
    rows = [(ring(A + Vector((-.020 * x, 0, .040)), .040, .062, 8, .9, .5, d1), {th: .4, "hips": .6}),
            (ring(A + Vector((-.012 * x, 0, .010)), .064 + k, .092 + k, 8, .9, .5, d1), {th: .6, "hips": .4}),
            (ring(A + d1 * .05, .074 + k, .096 + k, 8, .9, .5, d1), {th: .9, "hips": .1}),
            (ring(A + d1 * L * .5, .072 + k, .082 + k, 8, .9, .5, d1), {th: 1.0})]
    if shorts:
        rows += [(ring(A + d1 * (L - .075), .078 + k, .084 + k, 8, .9, .5, d1), {th: 1.0})]
        p.loft(rows, mat)
        p.loft([(ring(A + d1 * (L - .13), .056, .062, 8, 1, .5, d1), {th: 1.0}), (ring(B - d1 * .045, .053, .057, 8, 1, .5, d1), {th: .9, sh: .1}),
                (ring(B, .051, .056, 8, 1, .5, d1 + d2), {th: .5, sh: .5}), (ring(B + d2 * .05, .047, .052, 8, 1, .5, d2), {th: .1, sh: .9}),
                (ring(B + d2 * .14 + Vector((0, .010, 0)), .050, .056, 8, 1, .5, d2), {sh: 1.0}), (ring(C + Vector((0, 0, .13)), .036, .038, 8, 1, .5, d2), {sh: 1.0})],
               "c_skin", cap=(True, False))
        p.loft([(ring(C + Vector((0, .002, z)), r, r * 1.04, 8, 1, .5, d2), {sh: 1.0}) for z, r in ((.08, .044), (.19, .047), (.20, .051), (.225, .051), (.23, .040))], "c_sock")
        return
    rows += [(ring(B - d1 * .055, .066 + k, .072 + k, 8, .9, .5, d1), {th: .9, sh: .1}), (ring(B, .064 + k, .072 + k, 8, .9, .5, d1 + d2), {th: .5, sh: .5}),
             (ring(B + d2 * .055, .062 + k, .068 + k, 8, .9, .5, d2), {th: .1, sh: .9}), (ring(B + d2 * .17 + Vector((0, .008, 0)), .061 + k, .068 + k, 8, .9, .5, d2), {sh: 1.0}),
             (ring(C + Vector((0, .004, end)), .060 + k, .064 + k, 8, .9, .5, d2), {sh: 1.0}), (ring(C + Vector((0, .004, end - .03)), .064 + k, .068 + k, 8, .9, .5, d2), {sh: 1.0}),
             (ring(C + Vector((0, .004, end - .045)), .046, .050, 8, .9, .5, d2), {sh: 1.0})]
    p.loft(rows, mat)


def bottoms(coll, J):
    out = []
    for name in ("cargo", "hiking", "shorts"):
        p = Part("pants_" + name, bone="hips")
        out.append(p)
        k = {"cargo": .006, "hiking": .0, "shorts": .006}[name]
        trunk(p, [(.838, .070, .080, .008), (.862, .132, .110, .008), (.92, .154, .112, .006), (.99, .150, .108, .004), (1.03, .142, .102, .004)], "c_pants", cap=(True, True))
        for s in "LR":
            x = 1 if s == "L" else -1
            leg(p, J, s, "c_pants", k, shorts=name == "shorts")
            H, K = Vector(J["hip." + s]), Vector(J["knee." + s])
            if name != "hiking":
                c = H.lerp(K, .52) + Vector((.079 * x, 0, 0))
                p.box(c, (.026, .100, .120), "c_pants_dark", {"thigh." + s: 1.0})
                p.box(c + Vector((.004 * x, 0, .052)), (.028, .106, .034), "c_pants", {"thigh." + s: 1.0})
            else:
                p.box(K + Vector((0, -.066, .012)), (.090, .020, .125), "c_pants_dark", {"thigh." + s: .5, "shin." + s: .5})
    return [q.build(coll) for q in out]


def boots(coll, J):
    out = []
    for name in ("hiking", "rubber"):
        p = Part("boots_" + name, bone="foot.L")
        out.append(p)
        mat = "c_boot"
        for s in "LR":
            A = Vector(J["ankle." + s])
            ft, sh = {"foot." + s: 1.0}, {"shin." + s: 1.0}
            top = .16 if name == "hiking" else .20
            p.loft([(ring(A + Vector((0, .006, z)), rx, ry, 8, .9, .5), w) for z, rx, ry, w in (
                (top, .046, .050, sh), (top - .004, .056, .061, sh), (top - .035, .055, .060, sh), (.055, .050, .056, {"shin." + s: .7, "foot." + s: .3}),
                (.000, .049, .060, ft), (-.050, .046, .060, ft))], mat, cap=(True, False))

            # The foot: heel to toe.
            def slab(z, w, y0, y1, grow_=0.0):
                c = A.x
                return [Vector((c + a * (w + grow_), A.y + lerp(y1, y0, t), z)) for a, t in (
                    (.55, 0), (.95, .10), (1.0, .32), (.80, .60), (.78, .92), (.45, 1.0), (-.45, 1.0), (-.78, .92), (-.80, .60), (-1.0, .32), (-.95, .10), (-.55, 0))]
            heel, toe = .068, -.205
            p.loft([(slab(.004, .050, heel, toe, .004), ft), (slab(.030, .050, heel, toe, .005), ft)], "c_sole")
            n = 12
            up = slab(.034, .048, heel, toe)
            mid = slab(.066, .046, heel - .004, toe + .008)
            hi = [Vector((lerp(A.x, q.x, .80), max(q.y, A.y - .070), .100)) if q.y < A.y - .05 else Vector((lerp(A.x, q.x, .92), q.y - .006, .108)) for q in slab(.1, .046, heel - .004, toe + .008)]
            p.loft([(up, ft), (mid, ft), (hi, ft)], mat)
            if name == "hiking":
                for i in range(4):
                    y = A.y - .060 - (.026 * i if i < 2 else 0)
                    z = .108 - .012 * i if i < 2 else .115 + .030 * (i - 1)
                    yy = y if i < 2 else A.y - .053
                    p.sweep([(A.x - .024, yy + .004, z - .004), (A.x, yy - .006, z), (A.x + .024, yy + .004, z - .004)], .0035, "c_sock", ft if i < 2 else {"shin." + s: .7, "foot." + s: .3}, sides=4)
            else:
                p.loft([(ring(A + Vector((0, .006, z)), .058, .063, 8, .9, .5), sh) for z in (top - .045, top - .030)], "c_sole", cap=(False, False))
    return [q.build(coll) for q in out]


def hands(coll, J):
    """Mitten-simple hands: a palm, four fingers and a thumb. The left is
    relaxed; the right is closed round the torch."""
    p = Part("hands", bone="hand.L")
    for s in "LR":
        x = 1 if s == "L" else -1
        hb = {"hand." + s: 1.0}
        W, H = Vector(J["wrist." + s]), Vector(J["hand." + s])
        d = (H - W).normalized()
        n = Vector((-x, 0, 0))
        n = (n - d * d.dot(n)).normalized()      # palm side (towards the body)
        f = d.cross(n)
        f = f if f.y < 0 else -f                  # towards the thumb (front)

        def block(c0, c1, a, b, a1=None, b1=None):
            """From c0 to c1; a across (f), b thick (n)."""
            c0, c1 = Vector(c0), Vector(c1)
            ax = (c1 - c0).normalized()
            t = (n - ax * ax.dot(n))
            t = t.normalized() if t.length > .2 else d
            u = ax.cross(t)
            rr = []
            for c, aa, bb in ((c0, a, b), (c1, a1 or a, b1 or b)):
                rr.append(([c + u * (aa * i) + t * (bb * j) for i, j in ((-1, -.6), (-.6, -1), (.6, -1), (1, -.6), (1, .6), (.6, 1), (-.6, 1), (-1, .6))], hb))
            p.loft(rr, "c_skin")
        p.loft([(ring(W - d * .035, .026, .024, 8, 1, .5, d), {"forearm." + s: 1.0}), (ring(W + d * .012, .023, .029, 8, 1, .5, d), hb)], "c_skin", cap=(False, True))
        block(W + d * .002, W + d * .088, .028, .015, .041, .0145)
        base = W + d * .085
        for i in range(4):
            o = f * (.030 - .0200 * i)
            long_ = (.036, .040, .037, .029)[i]
            if s == "L":
                a = base + o
                b = a + (d + n * .25).normalized() * long_
                c = b + (d + n * .9).normalized() * long_ * .8
            else:
                # Curled round the torch, which lies in the palm.
                a = base + o - d * .004
                b = a + (d * .75 + n * .75).normalized() * .034
                c = b + (n * .55 - d * .85).normalized() * .034
            block(a, b, .0093, .0098, .0090, .0092)
            block(b, c, .0090, .0092, .0070, .0072)
        t0 = W + d * .030 + f * .024
        if s == "L":
            t1 = t0 + (d * .65 + f * .75 + n * .25).normalized() * .038
            t2 = t1 + (d * .95 + f * .15 + n * .25).normalized() * .030
        else:
            t1 = t0 + (d * .60 + f * .45 + n * .80).normalized() * .036
            t2 = t1 + (d * .90 - f * .35 + n * .35).normalized() * .030
        block(t0, t1, .0125, .0115, .0100, .0098)
        block(t1, t2, .0100, .0098, .0080, .0076)
    return p.build(coll)


def torch(coll, J):
    """In the right palm, along the hand (it points where he walks)."""
    p = Part("torch", bone="hand.R")
    W, H = Vector(J["wrist.R"]), Vector(J["hand.R"])
    d = (H - W).normalized()
    n = Vector((1, 0, 0))
    n = (n - d * d.dot(n)).normalized()
    o = W + d * .040 + n * .033

    def tube(rows, mat, cap=(True, True)):
        p.loft([(ring(o + d * t, r, r, 8, 1, .5, d), None) for t, r in rows], mat, cap=cap)
    tube([(-.045, .012), (-.040, .0165), (.090, .0165)], "c_dark")
    tube([(.090, .0165), (.108, .027), (.142, .029)], "c_metal")
    tube([(.1425, .0265), (.1445, .0265)], "c_lens")
    p.box(o + d * .062 + n * .017, (.006, .010, .016), "c_top")
    return p.build(coll), o + d * .145


def packs(coll):
    out = []
    w = {"chest": 1.0}
    lo = {"chest": .65, "spine": .35}

    def straps(p, z=1.10):
        for x in (1, -1):
            path = [(.075 * x, .118, 1.470), (.092 * x, .060, 1.515), (.102 * x, -.030, 1.512), (.106 * x, -.104, 1.440), (.108 * x, -.142, 1.340),
                    (.120 * x, -.136, 1.240), (.158 * x, -.075, 1.150), (.170 * x, .040, z + .02), (.120 * x, .125, z)]
            ws = [w] * 6 + [lo] * 3
            p.sweep(path, [(.017, .006)] * 9, "c_strap", sides=4, weights=ws, up=(0, 0, 1), phase=math.pi / 4)
    p = Part("pack_expedition", bone="chest")
    p.box((0, .205, 1.275), (.300, .160, .440), "c_pack", w, taper=.92)
    p.box((0, .200, 1.515), (.285, .185, .080), "c_pack_dark", w, taper=.9)
    p.box((0, .300, 1.210), (.200, .060, .220), "c_pack_dark", w, taper=.92)
    for x in (1, -1):
        p.box((.168 * x, .205, 1.190), (.060, .110, .180), "c_pack_dark", w)
        p.sweep([(.085 * x, .300, 1.500), (.085 * x, .345, 1.330), (.085 * x, .325, 1.110)], [(.009, .003)] * 3, "c_strap", w, sides=4, up=(1, 0, 0), phase=math.pi / 4)
    # The bedroll underneath, a rope and a tin mug.
    p.loft([(ring((x, .225, 1.025), r, r, 9, 1, 0, (1, 0, .001)), w) for x, r in ((-.200, .045), (-.195, .060), (.195, .060), (.200, .045))], "c_roll")
    for x in (.11, -.11):
        p.loft([(ring((x + dx, .225, 1.025), .064, .064, 9, 1, 0, (1, 0, .001)), w) for dx in (-.010, .010)], "c_strap")
    p.sweep([(.206, .205 + .052 * math.cos(math.radians(a)), 1.340 + .052 * math.sin(math.radians(a))) for a in range(0, 361, 40)], .0115, "c_roll", w, sides=5, up=(1, 0, 0))
    p.loft([(ring((-.215, .250, z), r, r, 8, 1, .5), w) for z, r in ((1.300, .026), (1.302, .031), (1.355, .033))], "c_metal")
    p.sweep([(-.246, .250, 1.345), (-.262, .250, 1.330), (-.246, .250, 1.312)], .0035, "c_metal", w, sides=4, up=(0, 1, 0))
    straps(p, 1.12)
    out.append(p)
    p = Part("pack_daypack", bone="chest")
    p.box((0, .180, 1.300), (.250, .125, .330), "c_pack", w, taper=.80)
    p.box((0, .250, 1.235), (.180, .045, .160), "c_pack_dark", w, taper=.9)
    p.sweep([(-.030, .185, 1.460), (0, .190, 1.492), (.030, .185, 1.460)], .006, "c_strap", w, sides=4, up=(0, 1, 0))
    straps(p, 1.16)
    out.append(p)
    return [q.build(coll) for q in out]


def neckwear(coll):
    out = []
    w = {"chest": .45, "neck": .55}
    p = Part("neck_bandana", bone="neck")
    loop = [(math.sin(math.radians(a)) * .073, .012 - math.cos(math.radians(a)) * .070, 1.520 + .012 * (1 - math.cos(math.radians(a)))) for a in range(0, 361, 30)]
    p.sweep(loop, [(.014, .017)] * 13, "c_hat", w, sides=5)
    a, b, c = p.vert((-.062, -.052, 1.520), w), p.vert((.062, -.052, 1.520), w), p.vert((0, -.134, 1.430), {"chest": 1.0})
    m = p.vert((0, -.108, 1.505), w)
    for f in ([a, m, c], [m, b, c]):
        p.face(f, "c_hat", (0, .3, 1.5))
    out.append(p)
    p = Part("neck_scarf", bone="neck")
    for dz, r in ((0, .080), (.030, .074)):
        p.sweep([(math.sin(math.radians(a)) * r, .012 - math.cos(math.radians(a)) * r * .95, 1.512 + dz + .010 * math.sin(math.radians(a + 40))) for a in range(0, 361, 30)],
                [(.021, .020)] * 13, "c_hat" if dz else "c_hat_dark", w, sides=6)
    p.sweep([(.040, -.085, 1.510), (.052, -.140, 1.440), (.056, -.150, 1.340), (.058, -.146, 1.250)], [(.028, .010), (.031, .010), (.032, .009), (.034, .008)], "c_hat",
            sides=4, up=(0, 1, 0), phase=math.pi / 4, weights=[w, {"chest": 1.0}, {"chest": 1.0}, {"chest": .7, "spine": .3}])
    out.append(p)
    return [q.build(coll) for q in out]


def build_parts(coll, J):
    """Every piece, and where the torch's lens is."""
    out = [head(coll)]
    out += [eyes(coll, "round", .0165, .0112, .0095, .06, .0030), eyes(coll, "narrow", .0180, .0050, .0038, .04, .0050, .0086),
            eyes(coll, "almond", .0185, .0074, .0060, .14, .0040), eyes(coll, "angled", .0190, .0078, .0060, .36, .0035)]
    out += [brows(coll, "thin", [(.013, .1395), (.027, .1445), (.041, .1440), (.054, .1375)], [.0016, .0020, .0018, .0006]),
            brows(coll, "thick", [(.011, .1400), (.026, .1450), (.042, .1440), (.057, .1360)], [.0048, .0052, .0045, .0018]),
            brows(coll, "angry", [(.010, .1335), (.026, .1415), (.042, .1475), (.056, .1455)], [.0042, .0045, .0036, .0012]),
            brows(coll, "arched", [(.013, .1385), (.027, .1470), (.041, .1500), (.056, .1385)], [.0028, .0034, .0030, .0008])]
    out += [nose(coll, "straight", .0065, .0065, .0145, .1200, .0830), nose(coll, "button", .0060, .0080, .0150, .1140, .0875),
            nose(coll, "hooked", .0070, .0050, .0145, .1230, .0755, hump=.0075), nose(coll, "broad", .0090, .0110, .0215, .1190, .0820)]
    out += [mouth(coll, "neutral", .0250, .0058, .0072), mouth(coll, "smile", .0320, .0040, .0052, curve=.0085, gap=.0012),
            mouth(coll, "serious", .0225, .0042, .0060, curve=-.0030), mouth(coll, "open", .0235, .0050, .0060, curve=.001, gap=.0072)]
    out += facial_hair(coll) + hair(coll) + hair(coll, hat=True) + hats(coll) + [glasses(coll), photo_head(coll)]
    out += tops(coll, J) + bottoms(coll, J) + boots(coll, J) + [hands(coll, J)] + packs(coll) + neckwear(coll)
    t, lens = torch(coll, J)
    return out + [t], lens
