"""Builds every 3D model in the game with Blender and exports .glb files to
assets/models/. Also saves assets/source/escape_assets.blend so you can open
and tweak everything in the Blender editor.

Run with Blender (any 4.2+ / 5.x):
    blender --background --python tools/blender/build_assets.py
or with the pip `bpy` module:
    python tools/blender/build_assets.py [group ...]
Groups: vegetation props items caveman buildings vehicles survivors (default: all).
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402

import common  # noqa: E402

GROUPS = ["vegetation", "props", "items", "caveman", "buildings", "vehicles", "survivors"]


def build_vegetation(coll):
    import vegetation as v
    out = []
    for i, seed in enumerate((11, 23, 37)):
        out.append(("tree_jungle_%d" % i, v.jungle_tree("tree_jungle_%d" % i, seed, coll)))
    for i, seed in enumerate((5, 9)):
        out.append(("tree_palm_%d" % i, v.palm("tree_palm_%d" % i, seed, coll)))
    out.append(("tree_dead_0", v.dead_tree("tree_dead_0", 41, coll)))
    out.append(("tree_jungle_3", v.jungle_tree_vines("tree_jungle_3", 53, coll)))
    out.append(("tree_jungle_4", v.jungle_tree_vines("tree_jungle_4", 61, coll)))
    for i, seed in enumerate((71, 83)):
        out.append(("tree_kapok_%d" % i, v.kapok("tree_kapok_%d" % i, seed, coll)))
    out.append(("tree_banyan_0", v.banyan("tree_banyan_0", 97, coll)))
    for i, seed in enumerate((101, 113)):
        out.append(("tree_mangrove_%d" % i, v.mangrove("tree_mangrove_%d" % i, seed, coll)))
    for i, seed in enumerate((127, 131)):
        out.append(("tree_fern_%d" % i, v.tree_fern("tree_fern_%d" % i, seed, coll)))
    for i, seed in enumerate((137, 139)):
        out.append(("banana_%d" % i, v.banana_plant("banana_%d" % i, seed, coll)))
    out.append(("bamboo_0", v.bamboo_cluster("bamboo_0", 149, coll)))
    out.append(("tree_dead_1", v.dead_tree("tree_dead_1", 157, coll)))
    out.append(("fallen_log_0", v.fallen_log("fallen_log_0", 163, coll)))
    out.append(("stump_0", v.stump("stump_0", 167, coll)))
    out.append(("mushrooms_0", v.glow_mushrooms("mushrooms_0", 173, coll)))
    out.append(("fate_tree", v.fate_tree("fate_tree", coll)))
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
    flat = []
    for _, objs in out:
        for o in (objs if isinstance(objs, list) else [objs]):
            flat += o if isinstance(o, list) else [o]
    return flat


def build_items(coll):
    import items as it
    out = it.build_all(coll)
    for name, obj in out:
        common.export_glb([obj], "item_" + name)
    food = it.build_food(coll)
    for name, obj in food:
        common.export_glb([obj], name)
    return [o for _, o in out + food]


def build_buildings(coll):
    import buildings as b
    out = b.build_all(coll)
    for name, obj in out:
        common.export_glb([obj], name)
    return [o for _, o in out]


def build_vehicles(coll):
    import vehicles as v
    out = v.build_all(coll)
    for name, obj in out:
        common.export_glb([obj], name)
    return [o for _, o in out]


def build_caveman(coll):
    import caveman as c
    objs = c.build(coll)
    common.export_glb(objs, "caveman", animations=True)
    return objs


def build_survivors(coll):
    import survivor as sv
    objs = sv.build(coll, "camper")
    common.export_glb(objs, "camper", animations=True)
    # On its own too, so the character is easy to open and reshape.
    src = os.path.join(common.ROOT, "assets", "source")
    os.makedirs(src, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(src, "camper.blend"), compress=True, copy=True)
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
