"""Cabins: the caveman's log hut, and plank shacks (radio shack, shed).

The game builds invisible colliders for the same walls (LowPoly.room with
show=false), so these models must keep the same footprint: walls centred on
x = +-w/2 and y = +-d/2, a 1.6 m doorway in the middle of the door side.
Origin at the floor centre. Door sides use Godot's compass: n = -Z in Godot
(+Y here), s = +Z in Godot (-Y here), e = +X, w = -X.
"""
import math

from mathutils import Euler, Vector

from common import (box_uv, color_mat, cube, join, lib_mat, mesh_object, rng, set_mat, tube)

DOOR_W = 1.6
DOOR_H = 2.1


def _walls(w, d):
    """(name, centre, length, along_x) for the four walls; Blender axes."""
    return [
        ("n", Vector((0, d / 2, 0)), w, True),
        ("s", Vector((0, -d / 2, 0)), w, True),
        ("e", Vector((w / 2, 0, 0)), d, False),
        ("w", Vector((-w / 2, 0, 0)), d, False),
    ]


def _span_pieces(length, has_door, z, door_h=DOOR_H):
    """Pieces [(start, end)] of a wall course at height z, leaving the doorway."""
    a, b = -length / 2 - 0.18, length / 2 + 0.18
    if not has_door or z > door_h:
        return [(a, b)]
    return [(a, -DOOR_W / 2), (DOOR_W / 2, b)]


def _frame_door(coll, centre, along_x, mat, h=DOOR_H):
    """Posts and a lintel around a doorway."""
    parts = []
    axis = Vector((1, 0, 0)) if along_x else Vector((0, 1, 0))
    for sgn in (-1, 1):
        p = centre + axis * sgn * (DOOR_W / 2 + 0.06) + Vector((0, 0, h / 2))
        post = cube("door_post", (0.14, 0.14, h), tuple(p), coll, 0.01)
        box_uv(post, 1.0)
        parts.append(set_mat(post, mat))
    lintel = cube("door_lintel", (DOOR_W + 0.4, 0.16, 0.16) if along_x else (0.16, DOOR_W + 0.4, 0.16), tuple(centre + Vector((0, 0, h + 0.08))), coll, 0.01)
    box_uv(lintel, 1.0)
    parts.append(set_mat(lintel, mat))
    return parts


def _shutters(coll, centre, along_x, out, mat, z=1.35):
    """A small window with closed shutters (the collider has no hole)."""
    parts = []
    axis = Vector((1, 0, 0)) if along_x else Vector((0, 1, 0))
    c = centre + out * 0.16 + Vector((0, 0, z))
    for sgn in (-1, 1):
        sh = cube("shutter", (0.42, 0.05, 0.75) if along_x else (0.05, 0.42, 0.75), tuple(c + axis * sgn * 0.22), coll, 0.01)
        box_uv(sh, 1.2)
        parts.append(set_mat(sh, mat))
    sill = cube("sill", (1.0, 0.16, 0.08) if along_x else (0.16, 1.0, 0.08), tuple(c + Vector((0, 0, -0.42))), coll, 0.01)
    box_uv(sill, 1.0)
    parts.append(set_mat(sill, mat))
    return parts


def _gable_roof(coll, w, d, h, rise, overhang, mat, ridge_mat):
    """Gable roof with the ridge along X: two thick slabs, a ridge beam and
    rafter ends poking out under the eaves."""
    parts = []
    half = d / 2 + overhang
    for sgn in (-1, 1):
        verts = [(-w / 2 - overhang, sgn * half, h - overhang * rise / (d / 2)), (w / 2 + overhang, sgn * half, h - overhang * rise / (d / 2)),
                 (w / 2 + overhang, 0, h + rise), (-w / 2 - overhang, 0, h + rise)]
        face = [(0, 1, 2, 3)] if sgn < 0 else [(3, 2, 1, 0)]
        slab = mesh_object("roof_slab", verts, face, coll)
        sol = slab.modifiers.new("Solidify", "SOLIDIFY")
        sol.thickness = 0.14
        from common import realize
        realize(slab)
        box_uv(slab, 0.7)
        parts.append(set_mat(slab, mat))
        # Ragged thatch fringe along the eave.
        r = rng(31 if sgn > 0 else 37)
        for k in range(int((w + 2 * overhang) / 0.12)):
            x = -w / 2 - overhang + k * 0.12 + r.uniform(-0.03, 0.03)
            z0 = h - overhang * rise / (d / 2)
            tuft = tube("thatch_tuft", [(x, sgn * half, z0), (x + r.uniform(-0.03, 0.03), sgn * (half + 0.08), z0 - r.uniform(0.12, 0.26))], [0.04, 0.01], 4, coll, 1.0, cap=False)
            parts.append(set_mat(tuft, mat))
    ridge = tube("ridge", [(-w / 2 - overhang - 0.1, 0, h + rise + 0.05), (w / 2 + overhang + 0.1, 0, h + rise + 0.05)], [0.11, 0.11], 10, coll, 1.0)
    parts.append(set_mat(ridge, ridge_mat))
    # Rafter ends and gable triangles of vertical boards.
    for x in [-w / 2 + i * (w / 5) for i in range(6)]:
        for sgn in (-1, 1):
            raf = tube("rafter", [(x, 0, h + rise - 0.1), (x, sgn * (half + 0.12), h - (overhang + 0.12) * rise / (d / 2) - 0.12)], [0.06, 0.06], 6, coll, 1.0)
            parts.append(set_mat(raf, ridge_mat))
    return parts


def _gable_ends(coll, w, d, h, rise, mat):
    parts = []
    for sx in (-1, 1):
        n = int(d / 0.22)
        for k in range(n):
            y = -d / 2 + (k + 0.5) * d / n
            top = h + rise * (1 - abs(y) / (d / 2)) - 0.05
            if top <= h + 0.02:
                continue
            board = cube("gable_board", (0.06, d / n - 0.015, top - h), (sx * w / 2, y, h + (top - h) / 2), coll, 0.005)
            box_uv(board, 1.0)
            parts.append(set_mat(board, mat))
    return parts


def _turn_uv(obj):
    """Swaps U and V, so plank grain follows a vertical board."""
    for loop in obj.data.uv_layers[0].data:
        u, v = loop.uv
        loop.uv = (v, u)


def log_cabin(name, coll, w, d, h, door_side, windows=("e", "w")):
    """Walls of stacked round logs with notched corners, a thatched gable roof."""
    bark = lib_mat("lib_bark", "bark")
    planks = lib_mat("lib_planks_dark", "planks")
    thatch = lib_mat("lib_thatch", "thatch")
    r = rng(sum(map(ord, name)))
    parts = []
    radius = 0.13
    courses = int(h / (radius * 1.9))
    for side, centre, length, along_x in _walls(w, d):
        for i in range(courses):
            z = radius + i * radius * 1.9 + (radius * 0.95 if along_x else 0.0)
            if z > h:
                break
            for a, b in _span_pieces(length, side == door_side, z):
                axis = Vector((1, 0, 0)) if along_x else Vector((0, 1, 0))
                p0 = centre + axis * a + Vector((0, 0, z))
                p1 = centre + axis * b + Vector((0, 0, z))
                rr = radius * r.uniform(0.9, 1.08)
                log = tube("log", [tuple(p0), tuple(p0.lerp(p1, 0.5) + Vector((0, 0, r.uniform(-0.01, 0.01)))), tuple(p1)], [rr, rr * 1.02, rr * 0.97], 9, coll, 1.2)
                parts.append(set_mat(log, bark))
        if side == door_side:
            parts += _frame_door(coll, centre, along_x, planks)
        elif side in windows:
            out = centre.normalized()
            parts += _shutters(coll, centre, along_x, out, planks)
    rise = 1.4
    parts += _gable_roof(coll, w, d, h, rise, 0.45, thatch, bark)
    parts += _gable_ends(coll, w, d, h, rise, planks)
    return join(parts, name)


def plank_shack(name, coll, w, d, h, door_side, windows=("e",), tint=None):
    """A frame of posts clad in vertical boards, with a rusty lean-to metal roof."""
    boards = lib_mat("lib_planks", "planks") if tint is None else lib_mat(tint, "planks")
    frame = lib_mat("lib_planks_dark", "planks")
    metal = lib_mat("lib_rust_metal", "rust_metal")
    r = rng(sum(map(ord, name)))
    parts = []
    bw = 0.22
    for side, centre, length, along_x in _walls(w, d):
        axis = Vector((1, 0, 0)) if along_x else Vector((0, 1, 0))
        out = centre.normalized()
        n = int((length + 0.2) / bw)
        for k in range(n):
            u = -length / 2 - 0.1 + (k + 0.5) * (length + 0.2) / n
            if side == door_side and abs(u) < DOOR_W / 2 + 0.02:
                z0, hh = DOOR_H, h - DOOR_H  # boards above the doorway
            else:
                z0, hh = 0.0, h
            if hh <= 0.05:
                continue
            board = cube("board", (bw - 0.015, 0.035, hh) if along_x else (0.035, bw - 0.015, hh), tuple(centre + axis * u + out * 0.11 + Vector((0, 0, z0 + hh / 2 + r.uniform(-0.02, 0.02)))), coll, 0.004)
            board.rotation_euler = Euler((0, r.uniform(-0.01, 0.01), 0))
            box_uv(board, 1.0)
            _turn_uv(board)  # grain runs up the board
            parts.append(set_mat(board, boards))
        if side == door_side:
            parts += _frame_door(coll, centre + out * 0.11, along_x, frame)
        elif side in windows:
            parts += _shutters(coll, centre, along_x, out, frame)
    for sx in (-1, 1):
        for sy in (-1, 1):
            post = cube("post", (0.16, 0.16, h + 0.1), (sx * (w / 2 + 0.05), sy * (d / 2 + 0.05), (h + 0.1) / 2), coll, 0.01)
            box_uv(post, 1.0)
            parts.append(set_mat(post, frame))
    # Corrugated lean-to roof, high on one side.
    nx, ny = 40, 6
    verts, faces = [], []
    ox, oy = w / 2 + 0.4, d / 2 + 0.5
    for j in range(ny + 1):
        y = -oy + 2 * oy * j / ny
        for i in range(nx + 1):
            x = -ox + 2 * ox * i / nx
            z = h + 0.15 + (y + oy) / (2 * oy) * 0.55 + 0.03 * math.sin(i * math.pi)
            verts.append((x, y, z))
    for j in range(ny):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + 1, a + nx + 2, a + nx + 1))
    roof = mesh_object("roof", verts, faces, coll, smooth=False)
    sol = roof.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = 0.03
    from common import realize
    realize(roof)
    box_uv(roof, 0.6)
    parts.append(set_mat(roof, metal))
    # Purlins under the roof.
    for y in (-d / 2, 0.0, d / 2):
        z = h + 0.1 + (y + oy) / (2 * oy) * 0.55
        beam = cube("purlin", (w + 0.6, 0.1, 0.1), (0, y, z), coll, 0.005)
        box_uv(beam, 1.0)
        parts.append(set_mat(beam, frame))
    return join(parts, name)


def build_all(coll):
    return [
        ("cabin_hut", log_cabin("cabin_hut", coll, 7.0, 6.0, 2.6, "s")),
        ("cabin_shack", plank_shack("cabin_shack", coll, 5.0, 4.0, 2.4, "w", windows=("n",))),
        ("cabin_shed", plank_shack("cabin_shed", coll, 4.0, 4.0, 2.4, "n", windows=("e",), tint="lib_planks_grey")),
    ]
