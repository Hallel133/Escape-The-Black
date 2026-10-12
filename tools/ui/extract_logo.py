"""Cuts the blood-red "Escape the Black" lettering out of the key art and
saves it with a transparent background as assets/ui/logo.png.

    python3 tools/ui/extract_logo.py tools/ui/source_logo.webp

How: the letters are the only strongly red thing in the upper part of the
picture (the blood puddles are at the bottom). Redness = R - max(G, B) gives
a soft mask; small specks are dropped; the letters keep a dark halo (from a
blurred copy of the mask) so they read on any background.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "ui", "logo.png")


def extract(path, out=OUT, max_width=1400):
    img = Image.open(path).convert("RGB")
    a = np.asarray(img).astype(np.float32) / 255.0
    h, w, _ = a.shape
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    redness = r - np.maximum(g, b)
    mask = np.clip((redness - 0.08) / 0.18, 0.0, 1.0) * np.clip((r - 0.12) / 0.15, 0.0, 1.0)
    # Only the title band: ignore the bottom of the picture (blood puddles).
    mask[int(h * 0.62):, :] = 0.0
    # Drop isolated specks: keep pixels with enough red around them.
    m_img = Image.fromarray((mask * 255).astype(np.uint8))
    density = np.asarray(m_img.filter(ImageFilter.BoxBlur(6))).astype(np.float32) / 255.0
    mask *= np.clip((density - 0.06) / 0.1, 0.0, 1.0)
    ys, xs = np.nonzero(mask > 0.25)
    if len(xs) == 0:
        raise SystemExit("no red lettering found in " + path)
    pad = int(w * 0.02)
    x0, x1 = max(0, xs.min() - pad), min(w, xs.max() + pad)
    y0, y1 = max(0, ys.min() - pad), min(h, ys.max() + pad)
    # Dark halo around the letters (keeps the image's own black shading).
    m_img = Image.fromarray((mask * 255).astype(np.uint8))
    halo = np.asarray(m_img.filter(ImageFilter.GaussianBlur(w * 0.004))).astype(np.float32) / 255.0
    halo = np.clip(halo * 2.2, 0.0, 1.0) * 0.75
    alpha = np.maximum(mask, halo)
    # Halo pixels are darkened towards black; letter pixels keep their colour.
    rgb = a * mask[..., None] + a * 0.25 * (1.0 - mask[..., None])
    rgba = np.dstack([rgb, alpha])[y0:y1, x0:x1]
    # Un-premultiply so the colour is right where alpha is partial.
    al = rgba[..., 3:4]
    rgba[..., :3] = np.where(al > 0.01, rgba[..., :3] / np.maximum(al, 0.01) * np.minimum(al * 4.0, 1.0), 0.0)
    out_img = Image.fromarray((np.clip(rgba, 0, 1) * 255).astype(np.uint8), "RGBA")
    if out_img.width > max_width:
        out_img = out_img.resize((max_width, round(out_img.height * max_width / out_img.width)), Image.LANCZOS)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    out_img.save(out, optimize=True)
    print("logo: %s (%dx%d) from %s" % (out, out_img.width, out_img.height, path))


if __name__ == "__main__":
    extract(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "source_logo.webp"))
