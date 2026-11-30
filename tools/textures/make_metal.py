"""Generates a tileable brushed-steel PBR set for tools, handles, rungs and
fittings (Poly Haven has worn plates and rust, but no plain worked steel):

  assets/pbr/steel_brushed/{diff,nor,arm}.jpg

* brushing: fine grain along one direction (anisotropic noise)
* scratches: random thin grooves at all angles, a little shinier and deeper
* smudges and handling grime: duller, darker patches
* rust: a few small specks and pits (not metal, rough, orange-brown)

arm.jpg packs occlusion / roughness / metal like the Poly Haven sets, so
Godot's ORM material reads it as is. Tinted in the game for brass, copper
and blackened steel (scripts/autoload/assets.gd).

    python3 tools/textures/make_metal.py
"""
import os

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OUT = os.path.join(ROOT, "assets", "pbr", "steel_brushed")
N = 1024
rng = np.random.default_rng(1207)


def blur(x, sx, sy=None):
    return ndimage.gaussian_filter(x, (sx if sy is None else sy, sx), mode="wrap")


def norm(x):
    x = x - x.min()
    return x / max(x.max(), 1e-6)


def fbm(octaves=5, base=4):
    """Tileable fractal noise in 0..1."""
    out = np.zeros((N, N))
    amp = 1.0
    for o in range(octaves):
        cells = base * 2 ** o
        g = rng.random((cells, cells))
        up = np.kron(g, np.ones((N // cells, N // cells)))
        out += blur(up, N / cells * 0.5) * amp
        amp *= 0.5
    return norm(out)


def scratches(count, length, width, wrap=True):
    """Thin grooves; drawn at 9 offsets so they wrap across the tile edges."""
    img = Image.new("F", (N, N), 0.0)
    d = ImageDraw.Draw(img)
    for _ in range(count):
        x, y = rng.uniform(0, N, 2)
        ang = rng.uniform(0, np.pi) if rng.random() < 0.6 else rng.normal(0.0, 0.15)
        ln = rng.uniform(*length)
        # Slightly curved: three segments.
        pts = [(x, y)]
        for k in range(3):
            ang += rng.normal(0, 0.06)
            x += np.cos(ang) * ln / 3
            y += np.sin(ang) * ln / 3
            pts.append((x, y))
        depth = rng.uniform(0.35, 1.0)
        w = max(1, int(rng.uniform(*width)))
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                d.line([(px + ox, py + oy) for px, py in pts], fill=depth, width=w)
    return np.asarray(img)


def main():
    os.makedirs(OUT, exist_ok=True)
    # Brushing: noise smeared along X.
    grain = norm(blur(rng.random((N, N)), 22.0, 0.6))
    grain2 = norm(blur(rng.random((N, N)), 60.0, 1.2))
    brush = grain * 0.6 + grain2 * 0.4
    fine = scratches(900, (8, 60), (1, 1))
    big = scratches(70, (60, 300), (1, 3))
    scr = np.clip(fine * 0.5 + big, 0.0, 1.0)
    scr_soft = blur(scr, 0.7)
    smudge = fbm(5, 4)
    smudge = np.clip((smudge - 0.45) * 2.2, 0.0, 1.0)
    # Rust: a few small specks and pits, a bit more where it is grimy.
    speck_seed = fbm(4, 16) * 0.6 + smudge * 0.4 + rng.random((N, N)) * 0.08
    rust = np.clip((speck_seed - 0.71) * 9.0, 0.0, 1.0)
    rust = blur(rust, 1.0)
    rust_n = fbm(4, 32)

    # Height: brushing ridges, grooves cut in, rust raised and pitted.
    height = brush * 0.25 - scr_soft * 0.9 + rust * (0.4 + rust_n * 0.6) * 0.8
    # Normal map (OpenGL convention, +Y up), from the wrapped gradient.
    strength = 3.2
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5 * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5 * strength
    nz = np.ones_like(height)
    nrm = np.stack([-dx, dy, nz], axis=-1)
    nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)
    Image.fromarray(((nrm * 0.5 + 0.5) * 255).astype(np.uint8)).save(os.path.join(OUT, "nor.jpg"), quality=94)

    # Colour (sRGB): bright neutral steel, darker where smudged, scratches a
    # touch brighter, rust brown-orange.
    base = 0.70 + (brush - 0.5) * 0.08 + scr_soft * 0.06 - smudge * 0.16
    steel = np.stack([base * 0.985, base * 0.99, base * 1.0], axis=-1)
    rust_col = np.stack([0.42 + rust_n * 0.12, 0.22 + rust_n * 0.07, 0.11 + rust_n * 0.03], axis=-1)
    col = steel * (1 - rust[..., None]) + rust_col * rust[..., None]
    Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, "diff.jpg"), quality=94)

    # Occlusion / roughness / metal.
    ao = 1.0 - scr_soft * 0.25 - rust * 0.15
    rough = 0.3 + (brush - 0.5) * 0.08 + smudge * 0.28 + scr_soft * 0.1
    rough = rough * (1 - rust) + (0.88 + rust_n * 0.1) * rust
    metal = 1.0 - rust
    arm = np.stack([ao, rough, metal], axis=-1)
    Image.fromarray((np.clip(arm, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, "arm.jpg"), quality=94)
    print("steel_brushed: rust %.1f%%, roughness %.2f" % (rust.mean() * 100, rough.mean()))


if __name__ == "__main__":
    main()
