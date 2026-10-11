"""Builds every 3D model in the game with Blender and exports .glb files to
assets/models/. Also saves assets/source/escape_assets.blend so you can open
and tweak everything in the Blender editor.

Run with Blender (any 4.2+ / 5.x):
    blender --background --python tools/blender/build_assets.py
or with the pip `bpy` module:
    python tools/blender/build_assets.py [group ...]
Groups: vegetation props items caveman (default: all).
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402

import common  # noqa: E402

GROUPS = ["vegetation", "props", "items", "caveman"]


def build_vegetation(coll):
    import vegetation as v
    out = []
    for i, seed in enumerate((11, 23, 37)):
        out.append(("tree_jungle_%d" % i, v.jungle_tree("tree_jungle_%d" % i, seed, coll)))
    for i, seed in enumerate((5, 9)):
        out.append(("tree_palm_%d" % i, v.palm("tree_palm_%d" % i, seed, coll)))
    out.append(("tree_dead_0", v.dead_tree("tree_dead_0", 41, coll)))
    out.append(("fern_0", v.fern("fern_0", 3, coll)))
    out.append(("grass_0", v.grass_clump("grass_0", 4, coll)))
    out.append(("bush_0", v.bush("bush_0", 6, coll)))
    for name, obj in out:
        common.export_glb([obj], name)
    return [o for _, o in out]


def build_props(coll):
    import props as p
    out = p.build_all(coll)
    for name, objs in out:
        common.export_glb(objs if isinstance(objs, list) else [objs], name)
    return [o for _, objs in out for o in (objs if isinstance(objs, list) else [objs])]


def build_items(coll):
    import items as it
    out = it.build_all(coll)
    for name, obj in out:
        common.export_glb([obj], "item_" + name)
    return [o for _, o in out]


def build_caveman(coll):
    import caveman as c
    objs = c.build(coll)
    common.export_glb(objs, "caveman", animations=True)
    return objs


def main(argv):
    groups = [g for g in argv if g in GROUPS] or GROUPS
    common.reset_scene()
    built = {}
    for g in groups:
        print("building", g)
        coll = common.new_collection(g)
        built[g] = globals()["build_" + g](coll)
    # Spread everything out on a grid so the .blend is easy to browse.
    x = 0.0
    for g, objs in built.items():
        y = 0.0
        for o in objs:
            if o.parent is None:
                o.location.x += x
                o.location.y += y
                y += 12.0
        x += 14.0
    if set(groups) == set(GROUPS):
        src = os.path.join(common.ROOT, "assets", "source")
        os.makedirs(src, exist_ok=True)
        path = os.path.join(src, "escape_assets.blend")
        bpy.ops.wm.save_as_mainfile(filepath=path, relative_remap=True, compress=True)
        bpy.ops.file.make_paths_relative()
        bpy.ops.wm.save_mainfile(compress=True)
        print("saved", path)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    main(args)
