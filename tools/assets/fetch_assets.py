"""Downloads the game's real-world (CC0) assets:

  * scanned PBR texture sets from Poly Haven  -> assets/pbr/<set>/{diff,nor,arm}.jpg
  * photogrammetry / hand-made models from Poly Haven (glTF, 1k textures)
                                              -> assets/models/scan/<id>/
  * photographed leaf and grass atlases from ambientCG
                                              -> assets/pbr/<set>/{diff.png (with alpha),nor.png}

    python3 tools/assets/fetch_assets.py            # everything (skips what is already there)
    python3 tools/assets/fetch_assets.py textures   # or: models, foliage

Everything here is CC0 (public domain): Poly Haven (polyhaven.com) and
ambientCG (ambientcg.com). docs/CREDITS.md lists what was used.
"""
import io
import json
import os
import sys
import urllib.request
import zipfile

from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
PBR = os.path.join(ROOT, "assets", "pbr")
SCAN = os.path.join(ROOT, "assets", "models", "scan")

# Game material name -> (Poly Haven texture set, resolution).
TEXTURES = {
    "sand": ("coast_sand_01", "2k"),
    "grass": ("leafy_grass", "2k"),
    "forest_floor": ("forest_leaves_02", "2k"),
    "rock": ("mossy_rock", "2k"),
    "cliff": ("rock_face_03", "1k"),
    "bark": ("bark_brown_02", "1k"),
    "palm_bark": ("palm_tree_bark", "1k"),
    "dead_bark": ("bark_willow_02", "1k"),
    "planks": ("weathered_planks", "1k"),
    "planks_dark": ("wood_planks_dirt", "1k"),
    "logs": ("rough_wood", "1k"),
    "thatch": ("thatch_roof_angled", "1k"),
    "corrugated": ("rusty_corrugated_iron", "1k"),
    "rust_metal": ("rusty_metal_02", "1k"),
    "pipe_rust": ("rusty_metal_03", "1k"),
    "stone_wall": ("rustic_stone_wall", "1k"),
    "concrete": ("concrete_wall_008", "1k"),
    "sewer_concrete": ("concrete_floor_damaged_01", "1k"),
    "brick_wet": ("mossy_brick", "1k"),
    "tile_dirty": ("dirty_tiles", "1k"),
    "canvas": ("hessian_230", "1k"),
    "leather": ("brown_leather", "1k"),
    "charred": ("burned_ground_01", "1k"),
    "mud": ("mud_forest", "1k"),
    "lichen_rock": ("lichen_rock", "1k"),
    # metals (v1.2): bare scratched steel, worn plate, painted and rusted
    "steel_scratched": ("metal_plate", "1k"),
    "steel_worn": ("metal_plate_02", "1k"),
    "painted_metal": ("rusty_painted_metal", "1k"),
    "green_metal": ("green_metal_rust", "1k"),
    "metal_grate": ("metal_grate_rusty", "1k"),
}

# The metallic channel (blue of arm.jpg). Poly Haven's "arm" leaves it black,
# so metals would render like plastic: sets that come with a Metal map get
# it written in; the rusted and painted ones get it derived from the photo
# (bare grey steel is metal, rust and paint are not).
METAL_MAP = {"steel_scratched", "steel_worn", "metal_grate"}
METAL_DERIVED = {"corrugated", "rust_metal", "pipe_rust", "painted_metal", "green_metal"}

# Models (Poly Haven ids). Small props and items as they come; heavy scans
# are decimated afterwards (tools/assets/process_models.py).
MODELS = [
    # items
    "metal_jerrycan", "crowbar_01", "cross_pein_hammer", "machete", "vintage_lighter",
    "small_oil_can_01", "vintage_flashlight", "classic_laptop", "vintage_radio_transceiver",
    "bananas", "propane_tank", "binoculars",
    # props
    "Barrel_01", "barrel_03", "wooden_crate_01", "wooden_crate_02", "old_military_crate",
    "stone_fire_pit", "water_manhole_cover", "mounted_fluorescent_lights", "street_rat",
    "old_bed_frame", "lifebuoy", "wooden_lantern_01", "can_rusted", "trashbag", "old_tyre",
    "wooden_bucket_01", "rubber_boots", "old_gas_mask", "metal_tool_chest", "power_box_01",
    "modular_industrial_pipes_01", "industrial_wall_lamp", "hatchet", "rusted_spade_01",
    "medical_box", "lambis_shell", "vintage_suitcase", "wooden_ladder", "ammo_box",
    "fishermans_hat", "portable_searchlight", "caged_hanging_light",
    # nature
    "fern_02", "shrub_03", "weed_plant_02", "dry_branches_medium_01", "rock_07", "rock_09",
    "rock_moss_set_01", "rock_moss_set_02", "boulder_01", "stone_01", "tree_stump_01",
    "tree_stump_02", "dead_tree_trunk", "dead_tree_trunk_02", "nettle_plant", "shrub_02",
]

# ambientCG photo atlases (colour + opacity) for leaves and grass cards.
FOLIAGE = {
    "leaves_broad": "Leaf001",
    "leaves_jungle": "LeafSet026",
    "leaves_fern": "LeafSet019",
    "blades_long": "Foliage008",
    "grass_blades": "Foliage001",
    "grass_tufts": "Foliage006",
    "leaves_dry": "LeafSet030",
}

UA = {"User-Agent": "EscapeTheBlack-asset-fetch/1.1"}


def get(url):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=120) as r:
        return r.read()


def get_json(url):
    return json.loads(get(url))


def credit(lines, kind, name, source, url):
    lines.append("| %s | %s | %s | %s |" % (kind, name, source, url))


def fetch_textures(credits):
    for game, (ph, res) in TEXTURES.items():
        out = os.path.join(PBR, game)
        credit(credits, "texture", game, "Poly Haven: " + ph, "https://polyhaven.com/a/" + ph)
        if os.path.exists(os.path.join(out, "arm.jpg")):
            continue
        os.makedirs(out, exist_ok=True)
        files = get_json("https://api.polyhaven.com/files/" + ph)
        for key, dst in (("Diffuse", "diff.jpg"), ("nor_gl", "nor.jpg"), ("arm", "arm.jpg")):
            if key not in files:
                print("  missing", key, "for", ph)
                continue
            url = files[key][res]["jpg"]["url"]
            open(os.path.join(out, dst), "wb").write(get(url))
        print("texture:", game, "<-", ph, res)
    for game in sorted(METAL_MAP | METAL_DERIVED):
        metal_channel(game, *TEXTURES[game])


def metal_channel(game, ph, res):
    """Writes the metallic mask into the blue channel of the set's arm.jpg."""
    import numpy as np
    from PIL import Image
    out = os.path.join(PBR, game)
    arm_path = os.path.join(out, "arm.jpg")
    arm = np.asarray(Image.open(arm_path).convert("RGB")).astype(np.float32) / 255.0
    if game in METAL_MAP:
        files = get_json("https://api.polyhaven.com/files/" + ph)
        url = files["Metal"][res]["png" if "png" in files["Metal"][res] else "jpg"]["url"]
        import io
        metal = np.asarray(Image.open(io.BytesIO(get(url))).convert("L").resize(
            (arm.shape[1], arm.shape[0]), Image.BILINEAR)).astype(np.float32) / 255.0
    else:
        diff = np.asarray(Image.open(os.path.join(out, "diff.jpg")).convert("RGB").resize(
            (arm.shape[1], arm.shape[0]), Image.BILINEAR)).astype(np.float32) / 255.0
        mx, mn = diff.max(axis=2), diff.min(axis=2)
        sat = (mx - mn) / np.maximum(mx, 1e-3)
        rough = arm[..., 1]
        # Grey (unsaturated), not black, and not chalky-rough: exposed steel.
        grey = np.clip((0.32 - sat) / 0.18, 0.0, 1.0)
        lit = np.clip((mx - 0.12) / 0.15, 0.0, 1.0)
        smooth = np.clip((0.92 - rough) / 0.3, 0.0, 1.0)
        metal = grey * lit * smooth
        from PIL import ImageFilter
        metal = np.asarray(Image.fromarray((metal * 255).astype(np.uint8)).filter(
            ImageFilter.GaussianBlur(1.2))).astype(np.float32) / 255.0
    arm[..., 2] = metal
    Image.fromarray((arm * 255.0 + 0.5).astype(np.uint8)).save(arm_path, quality=92)
    print("metal:", game, "%.0f%% metal" % (metal.mean() * 100.0))


def fetch_models(credits):
    for mid in MODELS:
        out = os.path.join(SCAN, mid)
        credit(credits, "model", mid, "Poly Haven", "https://polyhaven.com/a/" + mid)
        if os.path.exists(out) and any(f.endswith(".gltf") for f in os.listdir(out)):
            continue
        files = get_json("https://api.polyhaven.com/files/" + mid)
        g = files.get("gltf", {})
        res = "1k" if "1k" in g else sorted(g.keys())[0]
        entry = g[res]["gltf"]
        os.makedirs(out, exist_ok=True)
        open(os.path.join(out, mid + ".gltf"), "wb").write(get(entry["url"]))
        for rel, inc in entry.get("include", {}).items():
            p = os.path.join(out, rel)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            open(p, "wb").write(get(inc["url"]))
        print("model:", mid, res)


def fetch_foliage(credits):
    for game, acg in FOLIAGE.items():
        out = os.path.join(PBR, game)
        credit(credits, "foliage atlas", game, "ambientCG: " + acg, "https://ambientcg.com/a/" + acg)
        if os.path.exists(os.path.join(out, "diff.png")):
            continue
        data = get_json("https://ambientcg.com/api/v2/full_json?id=%s&include=downloadData" % acg)
        asset = data["foundAssets"][0]
        dls = asset["downloadFolders"]["default"]["downloadFiletypeCategories"]["zip"]["downloads"]
        pick = [d for d in dls if d["attribute"] == "1K-PNG"] or [d for d in dls if d["attribute"] == "2K-PNG"]
        z = zipfile.ZipFile(io.BytesIO(get(pick[0]["fullDownloadPath"])))
        names = z.namelist()
        color = next(n for n in names if n.endswith("_Color.png"))
        opacity = next((n for n in names if n.endswith("_Opacity.png")), None)
        normal = next((n for n in names if n.endswith("_NormalGL.png")), None)
        os.makedirs(out, exist_ok=True)
        img = Image.open(io.BytesIO(z.read(color))).convert("RGBA")
        if opacity:
            img.putalpha(Image.open(io.BytesIO(z.read(opacity))).convert("L"))
        img.save(os.path.join(out, "diff.png"), optimize=True)
        if normal:
            Image.open(io.BytesIO(z.read(normal))).convert("RGB").save(os.path.join(out, "nor.png"), optimize=True)
        print("foliage:", game, "<-", acg)


def main():
    what = sys.argv[1:] or ["textures", "models", "foliage"]
    credits = ["| Kind | Used as | Source | Link |", "|---|---|---|---|"]
    if "textures" in what:
        fetch_textures(credits)
    if "foliage" in what:
        fetch_foliage(credits)
    if "models" in what:
        fetch_models(credits)
    if set(what) == {"textures", "models", "foliage"}:
        path = os.path.join(ROOT, "docs", "CREDITS_ASSETS.md")
        open(path, "w").write("# Third-party assets (CC0)\n\nAll of these are public domain (CC0).\n\n" + "\n".join(credits) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
