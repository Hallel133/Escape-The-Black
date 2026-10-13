"""Cuts the HUD art (tools/ui/source_hud.webp) into game textures:
hunger bar frame (empty) + fill, and full / three-quarter / half / quarter /
empty hearts (health is counted in quarter hearts).

    python3 tools/ui/slice_ui.py
Writes assets/ui/*.png and assets/ui/ui_layout.json.
"""
import json
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "assets", "ui")
SRC = os.path.join(HERE, "source_hud.webp")


def remove_background(img):
    """White background -> transparent. Flood fill from the corners so white
    details inside the art (the fat on the meat) stay opaque."""
    rgb = np.asarray(img.convert("RGB")).astype(np.int32)
    whiteish = (rgb.min(axis=2) > 222).astype(np.uint8) * 255
    mask = Image.fromarray(whiteish, "L").copy()  # copy: arrays are read-only
    for corner in [(0, 0), (mask.width - 1, 0), (0, mask.height - 1), (mask.width - 1, mask.height - 1)]:
        ImageDraw.floodfill(mask, corner, 128, thresh=0)
    bg = (np.asarray(mask) == 128)
    alpha = np.where(bg, 0, 255).astype(np.uint8)
    # Soften the edge: partial alpha for near-white edge pixels.
    soft = np.asarray(Image.fromarray(alpha).filter(ImageFilter.GaussianBlur(0.8)))
    whiteness = (rgb.min(axis=2) - 160).clip(0, 95) / 95.0
    edge = (soft > 0) & (soft < 255)
    alpha = np.where(edge, (soft * (1.0 - 0.6 * whiteness)).astype(np.uint8), alpha)
    out = np.dstack([rgb.astype(np.uint8), alpha])
    return Image.fromarray(out, "RGBA")


def bbox(rgba, x0, y0, x1, y1):
    a = np.asarray(rgba)[y0:y1, x0:x1, 3]
    ys, xs = np.where(a > 8)
    return x0 + xs.min(), y0 + ys.min(), x0 + xs.max() + 1, y0 + ys.max() + 1


def main():
    os.makedirs(OUT, exist_ok=True)
    src = remove_background(Image.open(SRC))
    arr = np.asarray(src).copy()
    layout = {}

    # --- hunger bar -------------------------------------------------------
    fx0, fy0, fx1, fy1 = bbox(src, 0, 200, 970, 560)
    frame = arr[fy0:fy1, fx0:fx1].copy()
    # Red fill inside the channel.
    red = (frame[..., 0].astype(int) > 120) & (frame[..., 1].astype(int) < 70) & (frame[..., 2].astype(int) < 70)
    cols = np.where(red.sum(axis=0) > 20)[0]
    cols = cols[cols > 200]  # skip the meat icon
    rows = np.where(red[:, cols.min():cols.max()].sum(axis=1) > 50)[0]
    rx0, rx1, ry0, ry1 = cols.min(), cols.max() + 1, rows.min(), rows.max() + 1
    fill = frame[ry0 + 6:ry1 - 6, rx0 + 6:rx1 - 6].copy()
    # Empty the channel: paint over the red with the dark wood from its right side.
    dark_x0 = rx1 + 25
    dark_w = 220
    for x in range(rx0 - 2, rx1 + 3):
        sx = dark_x0 + (x - rx0) % dark_w
        frame[ry0 - 2:ry1 + 3, x, :3] = frame[ry0 - 2:ry1 + 3, sx, :3]
    channel_end = dark_x0 + dark_w + 70
    Image.fromarray(frame, "RGBA").save(os.path.join(OUT, "hunger_frame.png"), optimize=True)
    fill_img = Image.fromarray(fill, "RGBA").resize((channel_end - rx0, ry1 - ry0), Image.LANCZOS)
    fill_img.putalpha(255)
    fill_img.save(os.path.join(OUT, "hunger_fill.png"), optimize=True)
    layout["hunger"] = {"frame_size": [frame.shape[1], frame.shape[0]], "fill_offset": [int(rx0), int(ry0)], "fill_size": list(fill_img.size)}

    # --- hearts -------------------------------------------------------------
    hx0, hy0, hx1, hy1 = bbox(src, 970, 200, src.width, 560)
    strip = np.asarray(src)[hy0:hy1, hx0:hx1]
    alpha_cols = (strip[..., 3] > 30).sum(axis=0)
    w = (hx1 - hx0) / 5.0
    cuts = [0]
    for k in range(1, 5):
        c = int(k * w)
        lo, hi = c - 25, c + 25
        cuts.append(lo + int(np.argmin(alpha_cols[lo:hi])))
    cuts.append(hx1 - hx0)
    k = 2  # the middle heart is the cleanest
    heart = strip[:, cuts[k]:cuts[k + 1]].copy()
    hb = bbox(Image.fromarray(heart, "RGBA"), 0, 0, heart.shape[1], heart.shape[0])
    heart = heart[hb[1]:hb[3], hb[0]:hb[2]].copy()
    # The notch between the lobes is enclosed white: make it transparent too,
    # and drop the sliver of the neighbouring heart's leaf on the right edge.
    white = heart[..., :3].min(axis=2) > 215
    heart[white, 3] = 0
    heart[:, -8:, 3] = 0
    full = Image.fromarray(heart, "RGBA")
    full.save(os.path.join(OUT, "heart_full.png"), optimize=True)
    # Empty: the red flesh turns into a dark, dried husk; the twig frame stays.
    h = heart.astype(np.float32)
    redness = np.clip((h[..., 0] - np.maximum(h[..., 1], h[..., 2]) - 40) / 80.0, 0, 1)
    grey = h[..., :3].mean(axis=2, keepdims=True) * np.array([0.32, 0.24, 0.22])
    empty = h.copy()
    empty[..., :3] = h[..., :3] * (1 - redness[..., None]) + grey * redness[..., None]
    empty_img = Image.fromarray(empty.astype(np.uint8), "RGBA")
    empty_img.save(os.path.join(OUT, "heart_empty.png"), optimize=True)
    # Partial hearts fill from the left: a quarter, a half, three quarters.
    for name, frac in (("heart_q1", 0.25), ("heart_half", 0.5), ("heart_q3", 0.75)):
        part = empty.copy()
        cut = int(round(part.shape[1] * frac))
        part[:, :cut] = h[:, :cut]
        Image.fromarray(part.astype(np.uint8), "RGBA").save(os.path.join(OUT, name + ".png"), optimize=True)
    layout["heart_size"] = [full.width, full.height]

    with open(os.path.join(OUT, "ui_layout.json"), "w") as f:
        json.dump(layout, f, indent=2)
    print(json.dumps(layout))


if __name__ == "__main__":
    main()
