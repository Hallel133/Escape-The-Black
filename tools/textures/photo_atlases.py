"""Builds the foliage atlases from photographed leaves and grass (ambientCG,
CC0; downloaded into assets/pbr/<set>/diff.png by tools/assets/fetch_assets.py):
each source atlas is cut into single leaves (by their alpha), and those
leaves are laid out in the same arrangement the tree models expect:

  leaves, bush_leaves, kapok_leaves   clusters of leaves over the whole card
  palm_frond                          a rib along X with long leaflets
  fern_frond, tree_fern_frond         a photographed fern frond along X
  grass_blades                        blades standing on the bottom edge

    python3 tools/textures/photo_atlases.py
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance
from scipy import ndimage

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
PBR = os.path.join(ROOT, "assets", "pbr")
OUT = os.path.join(ROOT, "assets", "textures")
rng = np.random.default_rng(2024)


def sprites(set_name, min_px=400):
    """Cuts a photo atlas into its separate leaves (connected alpha blobs)."""
    path = os.path.join(PBR, set_name, "diff.png")
    if not os.path.exists(path):
        return []
    img = Image.open(path).convert("RGBA")
    a = np.asarray(img)[..., 3] > 40
    labels, n = ndimage.label(a)
    out = []
    for sl in ndimage.find_objects(labels):
        h = sl[0].stop - sl[0].start
        w = sl[1].stop - sl[1].start
        if h * w < min_px:
            continue
        crop = img.crop((sl[1].start, sl[0].start, sl[1].stop, sl[0].stop))
        out.append(crop)
    return out


def tint(img, factor, sat=1.0):
    rgb = img.convert("RGB")
    rgb = ImageEnhance.Brightness(rgb).enhance(factor)
    rgb = ImageEnhance.Color(rgb).enhance(sat)
    rgb.putalpha(img.getchannel("A"))
    return rgb


def bleed(img):
    """Spreads colour into the transparent pixels so mipmaps don't fringe."""
    arr = np.asarray(img).astype(np.float32)
    alpha = arr[..., 3] > 8
    if not alpha.any():
        return img
    idx = ndimage.distance_transform_edt(~alpha, return_distances=False, return_indices=True)
    rgb = arr[..., :3][idx[0], idx[1]]
    out = np.dstack([rgb, arr[..., 3]]).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def save(name, img):
    bleed(img).save(os.path.join(OUT, name + ".png"), optimize=True)
    print("atlas:", name, img.size)


def scatter(name, pool, count, size=1024, scale=(0.18, 0.3), shade=(0.55, 1.0), sat=1.0):
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    for i in range(count):
        leaf = pool[rng.integers(len(pool))]
        target = rng.uniform(*scale) * size
        k = target / max(leaf.size)
        sp = leaf.resize((max(2, int(leaf.width * k)), max(2, int(leaf.height * k))), Image.LANCZOS)
        sp = sp.rotate(rng.uniform(0, 360), expand=True, resample=Image.BICUBIC)
        # Deeper in the cluster (drawn first) is darker.
        sp = tint(sp, shade[0] + (shade[1] - shade[0]) * (i / count), sat)
        x = int(rng.uniform(0.08, 0.92) * size - sp.width / 2)
        y = int(rng.uniform(0.08, 0.92) * size - sp.height / 2)
        img.alpha_composite(sp, (max(0, min(size - sp.width, x)), max(0, min(size - sp.height, y))))
    save(name, img)


def palm_frond(pool):
    W, H = 2048, 512
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cy = H / 2
    d.line([(0, cy), (W, cy)], fill=(70, 62, 34, 255), width=9)
    n = 40
    for i in range(n):
        t = (i + 0.5) / n
        x = t * W * 0.97
        length = (0.2 + 0.8 * math.sin(math.pi * min(1.0, t * 1.1)) ** 0.7) * H * 0.5
        for side in (1, -1):
            leaf = pool[rng.integers(len(pool))]
            # The blade lies along its long side; point it out from the rib.
            if leaf.height > leaf.width:
                leaf = leaf.rotate(90, expand=True)
            k = length / leaf.width
            sp = leaf.resize((max(2, int(leaf.width * k)), max(2, int(leaf.height * k * 2.6))), Image.LANCZOS)
            ang = side * (90 - 35 + rng.uniform(-6, 6))
            sp = sp.rotate(ang, expand=True, resample=Image.BICUBIC)
            sp = tint(sp, rng.uniform(0.7, 1.05), 0.95)
            px = int(x - sp.width / 2 + math.cos(math.radians(ang)) * 0)
            py = int(cy - sp.height / 2 - side * length * 0.42)
            img.alpha_composite(sp, (max(0, min(W - sp.width, px)), max(0, min(H - sp.height, py))))
    save("palm_frond", img.resize((1024, 256), Image.LANCZOS))


def fern(name, pool, shade):
    W, H = 2048, 512
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    big = max(pool, key=lambda s: s.width * s.height)
    sp = big if big.width >= big.height else big.rotate(90, expand=True)
    sp = sp.resize((W, max(2, int(H * 0.95))), Image.LANCZOS)
    img.alpha_composite(tint(sp, shade, 1.0), (0, int((H - sp.height) / 2)))
    save(name, img.resize((1024, 256), Image.LANCZOS))


def grass(pool):
    S = 1024
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    for i in range(70):
        blade = pool[rng.integers(len(pool))]
        if blade.width > blade.height:
            blade = blade.rotate(90, expand=True)
        h = rng.uniform(0.45, 0.98) * S
        k = h / blade.height
        sp = blade.resize((max(2, int(blade.width * k * rng.uniform(0.8, 1.3))), int(h)), Image.LANCZOS)
        sp = tint(sp, rng.uniform(0.65, 1.05), 1.0)
        x = int(rng.uniform(0.03, 0.97) * S - sp.width / 2)
        img.alpha_composite(sp, (max(0, min(S - sp.width, x)), S - sp.height))
    save("grass_blades", img)


def main():
    jungle = sprites("leaves_jungle")
    broad = sprites("leaves_broad")
    fernp = sprites("leaves_fern")
    blades = sprites("blades_long")
    grassp = sprites("grass_blades") + sprites("grass_tufts")
    if not (jungle and broad):
        print("no photo leaves found (run tools/assets/fetch_assets.py foliage first)")
        return 1
    leafy = jungle + broad
    scatter("leaves", leafy, 70, scale=(0.2, 0.32), shade=(0.45, 0.95), sat=0.9)
    scatter("bush_leaves", leafy, 95, scale=(0.16, 0.26), shade=(0.45, 0.9), sat=0.85)
    scatter("kapok_leaves", broad + jungle, 110, scale=(0.14, 0.24), shade=(0.4, 0.85), sat=0.8)
    if blades:
        palm_frond(blades)
    if fernp:
        fern("fern_frond", fernp, 0.9)
        fern("tree_fern_frond", fernp, 0.75)
    if grassp:
        grass(grassp)
    return 0


if __name__ == "__main__":
    sys.exit(main())
