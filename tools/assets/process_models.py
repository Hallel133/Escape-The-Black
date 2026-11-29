"""Turns the downloaded Poly Haven glTF folders (tools/assets/fetch_assets.py)
into compact game-ready models:

  * sets that hold several variants side by side keep only the biggest one
  * heavy scans are decimated to a triangle budget
  * textures are shrunk to what the object needs (hand items 512 px)
  * everything is joined into one mesh, transforms applied, origin at the
    bottom centre (it stands on the ground where it is placed)
  * written as assets/models/scan/<id>/<id>.gltf + .bin + JPEG textures
    (separate files, so Godot doesn't keep a second copy of the images)

    pip install bpy
    python tools/assets/process_models.py [model ids...]
"""
import os
import shutil
import sys

import bpy
import mathutils

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SCAN = os.path.join(ROOT, "assets", "models", "scan")

# Triangle budget per model (default 20k).
BUDGET = {
    "boulder_01": 9000, "stone_01": 3000, "rock_07": 4000, "rock_09": 3000,
    "rock_moss_set_01": 9000, "rock_moss_set_02": 9000,
    "tree_stump_01": 7000, "tree_stump_02": 7000, "dead_tree_trunk": 10000, "dead_tree_trunk_02": 12000,
    "shrub_02": 12000, "shrub_03": 6000, "nettle_plant": 8000, "weed_plant_02": 6000, "fern_02": 6000,
    "vintage_radio_transceiver": 16000, "old_bed_frame": 16000, "rubber_boots": 8000,
    "wooden_lantern_01": 6000, "metal_jerrycan": 8000, "bananas": 8000, "binoculars": 6000,
    "old_gas_mask": 8000, "lambis_shell": 4000, "street_rat": 6000, "caged_hanging_light": 10000,
    "dry_branches_medium_01": 8000, "modular_industrial_pipes_01": 10000,
}
SMALL = {"crowbar_01", "cross_pein_hammer", "machete", "vintage_lighter", "small_oil_can_01",
         "vintage_flashlight", "bananas", "binoculars", "can_rusted", "lambis_shell", "medical_box",
         "ammo_box", "fishermans_hat", "old_gas_mask", "rubber_boots", "hatchet", "street_rat",
         "wooden_bucket_01", "propane_tank", "classic_laptop", "wooden_lantern_01", "stone_01",
         "rock_07", "rock_09", "industrial_wall_lamp", "power_box_01", "portable_searchlight"}


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def tris(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def world_box(o):
    pts = [o.matrix_world @ mathutils.Vector(c) for c in o.bound_box]
    lo = mathutils.Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = mathutils.Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi


def overlaps(a, b, pad):
    return all(a[0][i] - pad <= b[1][i] and b[0][i] - pad <= a[1][i] for i in range(3))


def pick_variant(meshes):
    """Poly Haven often lays variants out in a row: keep the biggest one and
    the parts touching it."""
    if len(meshes) < 2:
        return meshes
    boxes = {o: world_box(o) for o in meshes}

    def vol(b):
        d = b[1] - b[0]
        return max(1e-6, d.x) * max(1e-6, d.y) * max(1e-6, d.z)

    main = max(meshes, key=lambda o: vol(boxes[o]))
    keep = [main]
    grown = True
    while grown:
        grown = False
        for o in meshes:
            if o in keep:
                continue
            if any(overlaps(boxes[o], boxes[k], 0.02) for k in keep):
                keep.append(o)
                grown = True
    return keep


def process(mid):
    folder = os.path.join(SCAN, mid)
    gltf = os.path.join(folder, mid + ".gltf")
    if not os.path.exists(gltf) or os.path.exists(os.path.join(folder, ".processed")):
        return
    clear()
    bpy.ops.import_scene.gltf(filepath=gltf)
    for o in bpy.context.scene.objects:
        o.select_set(False)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    keep = pick_variant(meshes)
    for o in list(bpy.context.scene.objects):
        if o.type == "MESH" and o not in keep:
            bpy.data.objects.remove(o, do_unlink=True)
    meshes = keep
    for o in meshes:
        if o.data.users > 1:
            o.data = o.data.copy()
    total = sum(tris(o) for o in meshes)
    budget = BUDGET.get(mid, 20000)
    if total > budget:
        ratio = max(0.01, budget / total)
        for o in meshes:
            m = o.modifiers.new("decimate", "DECIMATE")
            m.ratio = ratio
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=m.name)
    size = 512 if mid in SMALL else 1024
    for img in bpy.data.images:
        if img.size[0] > size:
            img.scale(size, size * img.size[1] // max(1, img.size[0]))
    # Join, bake transforms, origin at the bottom centre.
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    co = [v.co for v in obj.data.vertices]
    lo = mathutils.Vector((min(v.x for v in co), min(v.y for v in co), min(v.z for v in co)))
    hi = mathutils.Vector((max(v.x for v in co), max(v.y for v in co), max(v.z for v in co)))
    shift = mathutils.Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    for v in obj.data.vertices:
        v.co -= shift
    obj.location = (0, 0, 0)
    for o in list(bpy.context.scene.objects):
        if o != obj:
            bpy.data.objects.remove(o, do_unlink=True)
    obj.name = mid
    after = tris(obj)
    tmp = folder + "_out"
    shutil.rmtree(tmp, ignore_errors=True)
    os.makedirs(tmp)
    bpy.ops.export_scene.gltf(filepath=os.path.join(tmp, mid + ".gltf"), export_format="GLTF_SEPARATE",
                              export_image_format="JPEG", export_jpeg_quality=86, export_apply=True,
                              export_animations=False)
    shutil.rmtree(folder)
    os.rename(tmp, folder)
    open(os.path.join(folder, ".processed"), "w").write("ok\n")
    mb = sum(os.path.getsize(os.path.join(folder, f)) for f in os.listdir(folder)) / 1e6
    print("processed %-30s %7d -> %6d tris, %d px, %.2f x %.2f x %.2f m, %.1f MB" % (
        mid, total, after, size, hi.x - lo.x, hi.y - lo.y, hi.z - lo.z, mb))


def main():
    ids = sys.argv[1:] or sorted(d for d in os.listdir(SCAN) if os.path.isdir(os.path.join(SCAN, d)))
    for mid in ids:
        process(mid)


if __name__ == "__main__":
    main()
