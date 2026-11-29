"""Generates every texture the game uses (tileable albedo + normal maps and
alpha-cut foliage atlases) into assets/textures/.

    python3 tools/textures/make_textures.py

Only needs numpy and Pillow. Deterministic: same output every run.
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "textures")
SIZE = 512
## Ground, walls and wood are made at this size (the Forward+ build shows
## the extra detail); foliage atlases stay at SIZE.
HI = 1024
HI_JOBS = {"ash_skin", "grass", "sand", "rock", "bark", "planks", "stone_wall", "concrete", "rust_metal",
           "brick_wet", "sewer_concrete", "grate", "pipe_rust", "tile_dirty", "blood_planks", "blood_stone"}


# --- noise helpers -----------------------------------------------------------

def fbm(seed, size=None, beta=2.2, ax=1.0, ay=1.0, low_cut=0.0):
    """Tileable fractal noise in [0, 1] made by filtering white noise in the
    frequency domain (power ~ 1/f^beta). ax/ay stretch it (bark streaks)."""
    size = size or SIZE
    rng = np.random.default_rng(seed)
    f = np.fft.fft2(rng.standard_normal((size, size)))
    fy = np.fft.fftfreq(size)[:, None] * ay
    fx = np.fft.fftfreq(size)[None, :] * ax
    r = np.sqrt(fx * fx + fy * fy)
    r[0, 0] = 1.0
    amp = 1.0 / r ** (beta / 2.0)
    if low_cut > 0:
        amp *= np.clip(r * size / low_cut, 0, 1)
    amp[0, 0] = 0.0
    n = np.real(np.fft.ifft2(f * amp))
    n -= n.min()
    return n / max(n.max(), 1e-9)


def ridged(seed, **kw):
    return 1.0 - np.abs(fbm(seed, **kw) * 2.0 - 1.0)


def lerp(a, b, t):
    return a + (b - a) * t


def colorize(t, stops):
    """Maps t in [0,1] through a list of (pos, (r,g,b)) stops."""
    t = np.clip(t, 0, 1)
    out = np.zeros(t.shape + (3,))
    pos = [p for p, _ in stops]
    for c in range(3):
        out[..., c] = np.interp(t, pos, [col[c] for _, col in stops])
    return out


def save_rgb(name, rgb):
    img = Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8), "RGB")
    img.save(os.path.join(OUT, name + ".png"), optimize=True)


def save_normal(name, height, strength=4.0):
    """OpenGL-style normal map (green = up), tileable."""
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5
    dy = (np.roll(height, 1, axis=0) - np.roll(height, -1, axis=0)) * 0.5
    n = np.dstack([-dx * strength * SIZE / 64, -dy * strength * SIZE / 64, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    save_rgb(name + "_n", n * 0.5 + 0.5)


def shade(rgb, height, amount=0.35):
    """Bakes a little height-based darkening into albedo (cavities)."""
    return rgb * (1.0 - amount + amount * height[..., None])


# --- ground ------------------------------------------------------------------

def grass():
    base = fbm(1, beta=2.0)
    fine = fbm(2, beta=0.8)
    blades = fbm(3, beta=1.0, ax=1.0, ay=0.15)
    t = base * 0.55 + fine * 0.25 + blades * 0.2
    rgb = colorize(t, [(0.0, (0.07, 0.11, 0.04)), (0.45, (0.16, 0.24, 0.08)), (0.75, (0.26, 0.33, 0.12)), (1.0, (0.38, 0.4, 0.2))])
    dry = fbm(4, beta=2.6)
    rgb = lerp(rgb, rgb * np.array([1.5, 1.2, 0.7]), np.clip((dry - 0.6) * 2.5, 0, 1)[..., None] * 0.5)
    save_rgb("grass", rgb)
    save_normal("grass", fine * 0.6 + blades * 0.4, 2.0)


PHOTO_FLOOR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "source", "forest_floor_photo.webp")


def make_tileable(arr, blend=0.18):
    """Seamless tiling: blend the image with a half-offset copy of itself,
    keeping the original in the middle and the (seam-free) shifted copy at the edges."""
    h, w = arr.shape[:2]
    shifted = np.roll(np.roll(arr, h // 2, axis=0), w // 2, axis=1)
    yy = np.abs(np.linspace(-1, 1, h))[:, None]
    xx = np.abs(np.linspace(-1, 1, w))[None, :]
    edge = np.maximum(yy, xx)
    m = np.clip((1.0 - edge) / blend, 0, 1)[..., None]
    return arr * m + shifted * (1 - m)


def forest_floor():
    if os.path.exists(PHOTO_FLOOR):
        # Photo of wet leaf litter (supplied with the game's art), made tileable.
        img = Image.open(PHOTO_FLOOR).convert("RGB")
        side = min(img.size)
        img = img.crop(((img.width - side) // 2, (img.height - side) // 2, (img.width + side) // 2, (img.height + side) // 2))
        img = img.resize((1024, 1024), Image.LANCZOS)
        arr = np.asarray(img).astype(np.float32) / 255.0
        arr = make_tileable(arr, 0.35)
        arr = np.clip(arr ** 0.85 * 1.15, 0, 1)  # lift the very dark photo a little
        Image.fromarray((arr * 255).astype(np.uint8)).save(os.path.join(OUT, "forest_floor.png"), optimize=True)
        lum = arr.mean(axis=2)
        lum = (lum - lum.min()) / (lum.max() - lum.min())
        small = np.asarray(Image.fromarray((lum * 255).astype(np.uint8)).resize((SIZE, SIZE), Image.LANCZOS)) / 255.0
        save_normal("forest_floor", small, 4.0)
        return
    base = fbm(10, beta=2.2)
    litter = fbm(11, beta=0.6)
    h = base * 0.5 + litter * 0.5
    rgb = colorize(h, [(0.0, (0.07, 0.05, 0.03)), (0.5, (0.18, 0.12, 0.07)), (0.8, (0.28, 0.2, 0.1)), (1.0, (0.36, 0.3, 0.14))])
    # Scattered dead leaves.
    img = Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8))
    d = ImageDraw.Draw(img)
    rng = np.random.default_rng(12)
    for _ in range(900):
        x, y = rng.integers(0, SIZE, 2)
        r = rng.integers(3, 9)
        c = tuple(int(v) for v in rng.choice([(70, 45, 20), (95, 60, 25), (50, 40, 18), (60, 70, 25)], 1)[0])
        a = rng.uniform(0, math.pi)
        pts = [(x + math.cos(a + k * math.pi / 2) * (r if k % 2 == 0 else r * 0.45), y + math.sin(a + k * math.pi / 2) * (r if k % 2 == 0 else r * 0.45)) for k in range(4)]
        for ox in (-SIZE, 0, SIZE):
            for oy in (-SIZE, 0, SIZE):
                d.polygon([(px + ox, py + oy) for px, py in pts], fill=c)
    rgb = np.asarray(img) / 255.0
    save_rgb("forest_floor", rgb)
    save_normal("forest_floor", h, 3.0)


def sand():
    base = fbm(20, beta=2.4)
    grain = np.random.default_rng(21).random((SIZE, SIZE))
    yy = np.arange(SIZE)[:, None] / SIZE
    xx = np.arange(SIZE)[None, :] / SIZE
    ripples = 0.5 + 0.5 * np.sin((yy * 9 + base * 1.5 + xx * 2) * 2 * math.pi)
    h = ripples * 0.4 + base * 0.4 + grain * 0.2
    rgb = colorize(base * 0.7 + grain * 0.3, [(0.0, (0.42, 0.37, 0.26)), (0.6, (0.6, 0.53, 0.38)), (1.0, (0.72, 0.65, 0.48))])
    save_rgb("sand", shade(rgb, ripples, 0.15))
    save_normal("sand", h, 1.5)


def rock():
    big = fbm(30, beta=2.6)
    cracks = ridged(31, beta=2.0) ** 6
    fine = fbm(32, beta=1.0)
    h = big * 0.5 + fine * 0.3 - cracks * 0.4
    h = (h - h.min()) / (h.max() - h.min())
    rgb = colorize(big * 0.6 + fine * 0.4, [(0.0, (0.16, 0.16, 0.16)), (0.5, (0.32, 0.31, 0.29)), (1.0, (0.5, 0.48, 0.44))])
    moss = np.clip((fbm(33, beta=2.4) - 0.55) * 3, 0, 1)
    rgb = lerp(rgb, np.array([0.13, 0.2, 0.08]), moss[..., None] * 0.7)
    rgb *= 1 - cracks[..., None] * 0.7
    save_rgb("rock", rgb)
    save_normal("rock", h, 5.0)


# --- wood / plants -----------------------------------------------------------

def bark():
    streak = fbm(40, beta=2.0, ax=0.08, ay=1.0)
    fine = fbm(41, beta=1.2, ax=0.3, ay=1.0)
    knots = ridged(42, beta=2.4) ** 8
    h = streak * 0.6 + fine * 0.4 - knots * 0.3
    furrows = (np.abs(np.sin((np.arange(SIZE)[None, :] / SIZE * 14 + streak * 2.0) * math.pi)) ** 0.5)
    h = h * 0.6 + furrows * 0.4
    rgb = colorize(h, [(0.0, (0.05, 0.035, 0.02)), (0.5, (0.18, 0.12, 0.08)), (1.0, (0.33, 0.26, 0.18))])
    moss = np.clip((fbm(43, beta=2.5) - 0.6) * 3, 0, 1)
    rgb = lerp(rgb, np.array([0.12, 0.17, 0.06]), moss[..., None] * 0.6)
    save_rgb("bark", rgb)
    save_normal("bark", h, 6.0)


def palm_bark():
    yy = np.arange(SIZE)[:, None] / SIZE
    xx = np.arange(SIZE)[None, :] / SIZE
    noise = fbm(50, beta=1.8)
    rings = np.abs(np.sin((yy * 8 + noise * 0.15) * math.pi))
    scales = np.abs(np.sin((xx * 6 + yy * 8) * math.pi)) * np.abs(np.sin((xx * 6 - yy * 8) * math.pi))
    h = rings ** 0.4 * 0.6 + scales * 0.25 + noise * 0.15
    rgb = colorize(h, [(0.0, (0.08, 0.06, 0.04)), (0.6, (0.3, 0.24, 0.16)), (1.0, (0.45, 0.38, 0.27))])
    save_rgb("palm_bark", rgb)
    save_normal("palm_bark", h, 5.0)


def planks():
    yy = np.arange(SIZE)[:, None] / SIZE
    rows = 4
    row = np.floor(yy * rows)
    grain = fbm(60, beta=2.0, ax=0.05, ay=1.0)
    rng = np.random.default_rng(61)
    tone = rng.uniform(0.75, 1.15, rows)[row.astype(int)]
    gap = (np.abs((yy * rows) % 1.0 - 0.5) > 0.47).astype(float)
    h = (grain * 0.7 + fbm(62, beta=1.0) * 0.3) * (1 - gap)
    rgb = colorize(grain, [(0.0, (0.14, 0.09, 0.05)), (0.5, (0.28, 0.19, 0.11)), (1.0, (0.4, 0.29, 0.17))]) * tone[..., None]
    rgb *= (1 - gap[..., None] * 0.85)
    rgb = lerp(rgb, rgb * 0.6, np.clip(fbm(63, beta=2.6) - 0.5, 0, 1)[..., None])
    save_rgb("planks", rgb)
    save_normal("planks", h, 4.0)


def thatch():
    straw = fbm(70, beta=1.6, ax=0.04, ay=1.0)
    layers = np.abs(np.sin(np.arange(SIZE)[:, None] / SIZE * 6 * math.pi + fbm(71) * 2))
    h = straw * 0.7 + layers * 0.3
    rgb = colorize(h, [(0.0, (0.1, 0.08, 0.04)), (0.5, (0.32, 0.26, 0.13)), (1.0, (0.5, 0.42, 0.24))])
    save_rgb("thatch", rgb)
    save_normal("thatch", h, 5.0)


def stone_wall():
    k = SIZE / 512
    rng = np.random.default_rng(80)
    img = Image.new("L", (SIZE, SIZE), 0)
    d = ImageDraw.Draw(img)
    rows = 6
    rh = SIZE / rows
    for r in range(rows):
        x = -rng.uniform(0, 80) * k
        while x < SIZE:
            w = rng.uniform(60, 130) * k
            v = int(rng.uniform(150, 255))
            box = [x + 3 * k, r * rh + 3 * k, x + w - 3 * k, (r + 1) * rh - 3 * k]
            for ox in (-SIZE, 0, SIZE):
                d.rounded_rectangle([box[0] + ox, box[1], box[2] + ox, box[3]], radius=10 * k, fill=v)
            x += w
    blocks = np.asarray(img.filter(ImageFilter.GaussianBlur(2 * k))) / 255.0
    noise = fbm(81, beta=1.6)
    h = blocks * 0.75 + noise * 0.25
    rgb = colorize(noise, [(0.0, (0.22, 0.21, 0.2)), (1.0, (0.5, 0.48, 0.45))]) * (0.35 + 0.65 * blocks[..., None])
    save_rgb("stone_wall", rgb)
    save_normal("stone_wall", h, 5.0)


def concrete():
    n = fbm(90, beta=2.4)
    fine = fbm(91, beta=0.9)
    stains = np.clip(fbm(92, beta=2.8, ax=1.0, ay=0.3) - 0.45, 0, 1)
    rgb = colorize(n * 0.6 + fine * 0.4, [(0.0, (0.28, 0.28, 0.27)), (1.0, (0.5, 0.5, 0.48))])
    rgb *= 1 - stains[..., None] * 0.6
    save_rgb("concrete", rgb)
    save_normal("concrete", fine * 0.5 + n * 0.5, 2.0)


def rust_metal():
    n = fbm(100, beta=2.2)
    rust = np.clip((fbm(101, beta=2.0) - 0.35) * 2, 0, 1)
    rgb = lerp(colorize(n, [(0.0, (0.25, 0.26, 0.27)), (1.0, (0.45, 0.46, 0.47))]),
               colorize(fbm(102, beta=1.0), [(0.0, (0.25, 0.1, 0.04)), (1.0, (0.5, 0.25, 0.1))]), rust[..., None])
    save_rgb("rust_metal", rgb)
    save_normal("rust_metal", n * 0.5 + rust * 0.5, 2.0)


# --- character ----------------------------------------------------------------

def skin():
    # Weathered skin, smeared with grey ash and ochre war paint.
    n = fbm(110, beta=2.0)
    pores = fbm(111, beta=0.7)
    rgb = colorize(n * 0.7 + pores * 0.3, [(0.0, (0.3, 0.24, 0.19)), (0.5, (0.41, 0.33, 0.26)), (1.0, (0.5, 0.41, 0.32))])
    ash = np.clip((fbm(112, beta=2.2, ax=0.4, ay=1.0) - 0.5) * 3, 0, 1)
    rgb = lerp(rgb, np.array([0.4, 0.39, 0.37]), ash[..., None] * 0.4)
    dirt = np.clip((fbm(113, beta=2.6) - 0.55) * 3, 0, 1)
    rgb = lerp(rgb, np.array([0.14, 0.1, 0.07]), dirt[..., None] * 0.75)
    # Ochre stripes.
    xx = np.arange(SIZE)[None, :] / SIZE
    stripes = (np.abs(np.sin((xx * 5 + fbm(114) * 0.3) * math.pi)) > 0.985) * (fbm(115, beta=2.8) > 0.62)
    rgb = lerp(rgb, np.array([0.38, 0.14, 0.07]), stripes[..., None] * 0.6)
    save_rgb("skin", rgb)
    save_normal("skin", pores * 0.6 + n * 0.4, 2.5)


def ash_skin():
    """His hide: caked in soot, ash and dried tar until it is nearly black.
    Grey ash collects in the creases, the tar cracks into plates, and old
    rust-red stains show through (not a skin tone: a coating)."""
    n = fbm(410, beta=2.1)
    pores = fbm(411, beta=0.7)
    plates = ridged(412, beta=1.6) ** 10
    rgb = colorize(n * 0.6 + pores * 0.4, [(0.0, (0.035, 0.032, 0.03)), (0.6, (0.07, 0.065, 0.06)), (1.0, (0.11, 0.1, 0.095))])
    ash = np.clip((fbm(413, beta=2.0, ax=1.0, ay=0.35) - 0.52) * 3.2, 0, 1)
    rgb = lerp(rgb, np.array([0.3, 0.29, 0.28]), ash[..., None] * 0.45)
    rgb = lerp(rgb, np.array([0.38, 0.37, 0.35]), plates[..., None] * 0.55)
    stains = np.clip((fbm(414, beta=2.6) - 0.62) * 3, 0, 1)
    rgb = lerp(rgb, np.array([0.17, 0.05, 0.03]), stains[..., None] * 0.6)
    save_rgb("ash_skin", rgb)
    save_normal("ash_skin", pores * 0.45 + n * 0.25 - plates * 0.6, 4.0)


def fur():
    strands = fbm(120, beta=1.2, ax=0.06, ay=1.0)
    clumps = fbm(121, beta=2.4)
    h = strands * 0.7 + clumps * 0.3
    rgb = colorize(h, [(0.0, (0.06, 0.04, 0.03)), (0.5, (0.2, 0.14, 0.09)), (1.0, (0.36, 0.27, 0.18))])
    save_rgb("fur", rgb)
    save_normal("fur", h, 6.0)


def hair():
    strands = fbm(130, beta=1.0, ax=0.03, ay=1.0)
    rgb = colorize(strands, [(0.0, (0.03, 0.03, 0.03)), (0.6, (0.12, 0.11, 0.1)), (1.0, (0.3, 0.29, 0.27))])
    save_rgb("hair", rgb)
    save_normal("hair", strands, 5.0)


def bone():
    n = fbm(140, beta=2.0)
    cracks = ridged(141, beta=2.6) ** 14
    rgb = colorize(n, [(0.0, (0.55, 0.5, 0.4)), (1.0, (0.86, 0.82, 0.7))])
    rgb *= 1 - cracks[..., None] * 0.6
    stains = np.clip((fbm(142, beta=2.6) - 0.55) * 3, 0, 1)
    rgb = lerp(rgb, np.array([0.4, 0.3, 0.2]), stains[..., None] * 0.4)
    save_rgb("bone", rgb)
    save_normal("bone", n - cracks * 0.5, 3.0)


# --- foliage atlases (RGBA, alpha cut) ----------------------------------------

SS = 2  # supersampling


def leaf_poly(cx, cy, length, width, angle, steps=10):
    pts = []
    for side in (1, -1):
        rng_ = range(steps + 1) if side == 1 else range(steps, -1, -1)
        for i in rng_:
            t = i / steps
            w = math.sin(math.pi * t) ** 0.8 * width * side
            x, y = t * length, w
            pts.append((cx + x * math.cos(angle) - y * math.sin(angle), cy + x * math.sin(angle) + y * math.cos(angle)))
    return pts


def save_rgba(name, img):
    img = img.resize((img.width // SS, img.height // SS), Image.LANCZOS)
    img.save(os.path.join(OUT, name + ".png"), optimize=True)


def leaves(name, seed, palette, count=70, size=SIZE):
    S = size * SS
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    rng = np.random.default_rng(seed)
    for _ in range(count):
        cx, cy = rng.uniform(0.12, 0.88, 2) * S
        ln = rng.uniform(0.14, 0.24) * S
        wd = ln * rng.uniform(0.22, 0.32)
        a = rng.uniform(0, 2 * math.pi)
        base = np.array(palette[rng.integers(len(palette))]) * rng.uniform(0.75, 1.15)
        col = tuple(int(c) for c in np.clip(base, 0, 255)) + (255,)
        d.polygon(leaf_poly(cx, cy, ln, wd, a), fill=col)
        vein = tuple(int(c * 0.6) for c in col[:3]) + (255,)
        d.line([(cx, cy), (cx + ln * math.cos(a), cy + ln * math.sin(a))], fill=vein, width=2 * SS)
    save_rgba(name, img)


def frond(name, seed, color, leaflets=26, droop=0.0):
    """Palm/fern frond: rib along X (left = base), leaflets on both sides."""
    W, H = SIZE * 2 * SS, SIZE // 2 * SS
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    rng = np.random.default_rng(seed)
    cy = H / 2
    d.line([(0, cy), (W, cy)], fill=tuple(int(c * 0.7) for c in color) + (255,), width=5 * SS)
    for i in range(leaflets):
        t = (i + 0.5) / leaflets
        x = t * W * 0.97
        ln = (0.15 + 0.85 * math.sin(math.pi * min(1.0, t * 1.1)) ** 0.7) * H * 0.48
        for side in (1, -1):
            a = side * (math.pi / 2 - 0.55 - rng.uniform(-0.1, 0.1)) + droop
            col = tuple(int(c * rng.uniform(0.8, 1.15)) for c in color) + (255,)
            d.polygon(leaf_poly(x, cy, ln, ln * 0.16, a, 8), fill=col)
    save_rgba(name, img)


def grass_blades():
    W, H = SIZE * SS, SIZE * SS
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    rng = np.random.default_rng(150)
    for _ in range(60):
        x = rng.uniform(0.05, 0.95) * W
        h = rng.uniform(0.45, 0.98) * H
        lean = rng.uniform(-0.2, 0.2) * H
        w = rng.uniform(0.012, 0.025) * W
        col = (int(rng.uniform(40, 80)), int(rng.uniform(70, 110)), int(rng.uniform(20, 40)), 255)
        d.polygon([(x - w, H), (x + w, H), (x + lean, H - h)], fill=col)
    save_rgba("grass_blades", img)


def banana_leaf():
    """Big tropical leaf: midrib along X, parallel veins, torn slits."""
    W, H = SIZE * 2 * SS, SIZE // 2 * SS
    clear = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    rng = np.random.default_rng(180)
    cy = H / 2
    top, bot = [], []
    for i in range(41):
        t = i / 40
        w = math.sin(math.pi * min(1.0, t * 1.05)) ** 0.6 * H * 0.47
        top.append((t * W, cy - w))
        bot.append((t * W, cy + w))
    mask = Image.new("L", (W, H), 0)
    dm = ImageDraw.Draw(mask)
    dm.polygon(top + bot[::-1], fill=255)
    # Torn slits from the edge towards the midrib.
    for _ in range(14):
        x = rng.uniform(0.1, 0.95) * W
        side = rng.choice([-1, 1])
        dm.polygon([(x, cy + side * H * 0.5), (x + 6 * SS, cy + side * H * 0.5), (x + H * 0.2, cy + side * H * 0.08)], fill=0)
    detail = Image.new("RGBA", (W, H), (52, 92, 30, 255))
    d = ImageDraw.Draw(detail)
    for i in range(70):
        x = (i + 0.5) / 70 * W
        col = (40, 75, 24, 255) if i % 2 else (62, 104, 36, 255)
        d.line([(x, cy), (x + H * 0.25, cy - H * 0.5)], fill=col, width=SS * 2)
        d.line([(x, cy), (x + H * 0.25, cy + H * 0.5)], fill=col, width=SS * 2)
    d.line(top, fill=(120, 100, 40, 255), width=8 * SS)
    d.line(bot, fill=(120, 100, 40, 255), width=8 * SS)
    d.line([(0, cy), (W, cy)], fill=(150, 160, 90, 255), width=7 * SS)
    img = Image.composite(detail, clear, mask)
    save_rgba("banana_leaf", img)


def bamboo():
    xx = np.arange(SIZE)[None, :] / SIZE
    yy = np.arange(SIZE)[:, None] / SIZE
    streak = fbm(190, beta=1.4, ax=0.05, ay=1.0)
    nodes = np.exp(-((yy * 3 % 1.0 - 0.5) ** 2) / 0.0006)
    h = streak * 0.6 + 0.4 - nodes * 0.5
    rgb = colorize(streak, [(0.0, (0.25, 0.3, 0.12)), (0.5, (0.42, 0.45, 0.2)), (1.0, (0.58, 0.55, 0.3))])
    rgb *= 1 - nodes[..., None] * 0.45
    rgb = lerp(rgb, np.array([0.3, 0.25, 0.12]), np.clip(fbm(191, beta=2.5) - 0.55, 0, 1)[..., None] * 1.5)
    save_rgb("bamboo", rgb)
    save_normal("bamboo", h, 4.0)


def moss():
    n = fbm(200, beta=1.6)
    fine = fbm(201, beta=0.6)
    h = n * 0.5 + fine * 0.5
    rgb = colorize(h, [(0.0, (0.05, 0.08, 0.02)), (0.5, (0.14, 0.22, 0.06)), (1.0, (0.28, 0.36, 0.1))])
    save_rgb("moss", rgb)
    save_normal("moss", h, 5.0)


def sail():
    xx = np.arange(SIZE)[None, :]
    yy = np.arange(SIZE)[:, None]
    weave = (np.sin(xx * 0.9) * np.sin(yy * 0.9)) * 0.5 + 0.5
    dirt = fbm(210, beta=2.4)
    rgb = colorize(dirt, [(0.0, (0.35, 0.32, 0.26)), (0.6, (0.6, 0.56, 0.47)), (1.0, (0.72, 0.68, 0.58))])
    rgb *= (0.88 + 0.12 * weave[..., None])
    stains = np.clip((fbm(211, beta=2.8) - 0.6) * 3, 0, 1)
    rgb = lerp(rgb, np.array([0.25, 0.2, 0.13]), stains[..., None] * 0.6)
    save_rgb("sail", rgb)
    save_normal("sail", weave * 0.3 + dirt * 0.7, 1.5)


def vines():
    """Hanging vine strands with small leaves; strands run top to bottom."""
    W, H = SIZE * SS, SIZE * SS
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    rng = np.random.default_rng(220)
    for k in range(9):
        x0 = (k + 0.5) / 9 * W + rng.uniform(-20, 20) * SS
        pts = []
        length = rng.uniform(0.6, 1.0) * H
        for i in range(30):
            t = i / 29
            pts.append((x0 + math.sin(t * 6 + k) * 10 * SS, t * length))
        d.line(pts, fill=(45, 50, 22, 255), width=3 * SS)
        for i in range(0, 30, 2):
            x, y = pts[i]
            a = rng.uniform(0, 2 * math.pi)
            col = (int(rng.uniform(35, 70)), int(rng.uniform(70, 110)), int(rng.uniform(20, 35)), 255)
            d.polygon(leaf_poly(x, y, 22 * SS, 7 * SS, a, 6), fill=col)
    save_rgba("vines", img)


def charred():
    cracks = ridged(230, beta=2.2) ** 5
    grain = fbm(231, beta=1.4, ax=0.08, ay=1.0)
    h = grain * 0.6 - cracks * 0.5 + 0.3
    rgb = colorize(grain, [(0.0, (0.02, 0.02, 0.02)), (0.6, (0.07, 0.06, 0.05)), (1.0, (0.16, 0.14, 0.12))])
    glow = np.clip((cracks - 0.25) * 3, 0, 1) * (fbm(232, beta=2.4) > 0.5)
    rgb = lerp(rgb, np.array([0.9, 0.3, 0.05]), glow[..., None] * 0.8)
    save_rgb("charred", rgb)
    save_normal("charred", h, 6.0)


def embers():
    n = fbm(240, beta=1.8)
    hot = np.clip((ridged(241, beta=2.0) - 0.55) * 3, 0, 1)
    rgb = colorize(n, [(0.0, (0.03, 0.02, 0.02)), (1.0, (0.12, 0.09, 0.07))])
    rgb = lerp(rgb, colorize(n, [(0.0, (0.7, 0.12, 0.02)), (1.0, (1.0, 0.55, 0.15))]), hot[..., None])
    save_rgb("embers", rgb)


def flame_noise():
    """Greyscale tileable noise the fire shader scrolls upward."""
    n = fbm(250, beta=1.6) * 0.6 + fbm(251, beta=1.0) * 0.4
    save_rgb("flame_noise", np.dstack([n, n, n]))


def rope():
    """Twisted fibre rope: diagonal strands with fine fibres."""
    y, x = np.mgrid[0:SIZE, 0:SIZE] / SIZE
    strands = 0.5 + 0.5 * np.sin((x * 6 + y * 10) * 2 * math.pi)
    fibres = fbm(270, beta=1.2, ax=1.0, ay=0.15)
    h = strands ** 0.6 * 0.75 + fibres * 0.25
    rgb = colorize(fibres * 0.5 + strands * 0.5, [(0.0, (0.2, 0.15, 0.08)), (0.6, (0.42, 0.33, 0.2)), (1.0, (0.58, 0.48, 0.32))])
    save_rgb("rope", shade(rgb, h, 0.45))
    save_normal("rope", h, 5.0)


def skin_detail():
    """Extra skin relief: veins and old scars, baked into skin_n."""
    pores = fbm(111, beta=0.7)
    veins = ridged(260, beta=2.6, ax=0.5, ay=1.0) ** 12
    scars = np.zeros((SIZE, SIZE))
    rng = np.random.default_rng(261)
    img = Image.new("L", (SIZE, SIZE), 0)
    d = ImageDraw.Draw(img)
    for _ in range(9):
        x, y = rng.uniform(0, SIZE, 2)
        a = rng.uniform(0, math.pi)
        ln = rng.uniform(30, 90)
        d.line([(x, y), (x + math.cos(a) * ln, y + math.sin(a) * ln)], fill=255, width=3)
    scars = np.asarray(img.filter(ImageFilter.GaussianBlur(1.5))) / 255.0
    h = pores * 0.5 + veins * 0.35 - scars * 0.4 + fbm(110, beta=2.0) * 0.3
    save_normal("skin", h, 4.0)


# --- the sewer ------------------------------------------------------------------

def _bricks(seed, rows=12, cols=6, mortar=0.06):
    """Running-bond brick heights (1 = brick face, 0 = mortar) plus a per-brick
    random tone, tileable."""
    yy = np.arange(SIZE)[:, None] / SIZE * rows
    xx = np.arange(SIZE)[None, :] / SIZE * cols
    row = np.floor(yy)
    xs = xx + (row % 2) * 0.5
    col = np.floor(xs) % cols
    fy = yy % 1.0
    fx = xs % 1.0
    edge = np.minimum(np.minimum(fy, 1 - fy) / (mortar * 2), np.minimum(fx, 1 - fx) / mortar)
    face = np.clip(edge, 0, 1) ** 0.6
    rng = np.random.default_rng(seed)
    tones = rng.uniform(0.7, 1.15, (rows, cols))
    tone = tones[row.astype(int) % rows, col.astype(int)]
    return face, tone


def brick_wet():
    """Old sewer brick: dark red-brown, mortar eaten away, green slime
    running down from the joints, wet black grime."""
    face, tone = _bricks(300)
    pits = fbm(301, beta=1.1)
    big = fbm(302, beta=2.5)
    h = face * (0.75 + pits * 0.25)
    rgb = colorize(big * 0.6 + pits * 0.4, [(0.0, (0.2, 0.09, 0.06)), (0.5, (0.33, 0.16, 0.1)), (1.0, (0.42, 0.24, 0.16))]) * tone[..., None]
    mortar = colorize(pits, [(0.0, (0.12, 0.12, 0.1)), (1.0, (0.3, 0.29, 0.25))])
    rgb = lerp(mortar, rgb, face[..., None])
    # Slime: vertical streaks.
    streak = fbm(303, beta=2.0, ax=1.0, ay=0.06)
    slime = np.clip((streak - 0.55) * 3.0, 0, 1) * np.clip((big - 0.3) * 2, 0, 1)
    rgb = lerp(rgb, np.array([0.1, 0.16, 0.05]), slime[..., None] * 0.75)
    grime = np.clip((fbm(304, beta=2.8) - 0.45) * 2, 0, 1)
    rgb *= 1 - grime[..., None] * 0.55
    save_rgb("brick_wet", rgb)
    save_normal("brick_wet", h, 5.0)


def sewer_concrete():
    """Stained sewer concrete: water lines, black mould, green algae low down."""
    n = fbm(310, beta=2.3)
    fine = fbm(311, beta=0.9)
    rgb = colorize(n * 0.6 + fine * 0.4, [(0.0, (0.2, 0.21, 0.19)), (1.0, (0.4, 0.4, 0.36))])
    mould = np.clip((fbm(312, beta=2.6) - 0.5) * 3, 0, 1)
    rgb = lerp(rgb, np.array([0.04, 0.05, 0.03]), mould[..., None] * 0.7)
    algae = np.clip((fbm(313, beta=1.8) - 0.45) * 2.5, 0, 1)
    rgb = lerp(rgb, np.array([0.12, 0.2, 0.06]), algae[..., None] * 0.5)
    yy = np.arange(SIZE)[:, None] / SIZE
    lines = (np.abs(np.sin((yy * 5 + n * 0.3) * math.pi)) > 0.97).astype(float)
    rgb *= 1 - lines[..., None] * 0.35
    save_rgb("sewer_concrete", rgb)
    save_normal("sewer_concrete", fine * 0.5 + n * 0.3 + mould * 0.2, 2.5)


def grate():
    """Square-mesh steel walkway grating with holes (alpha), rusty."""
    cells = 8
    yy = np.arange(SIZE)[:, None] / SIZE * cells
    xx = np.arange(SIZE)[None, :] / SIZE * cells
    bar = 0.16
    on = ((xx % 1.0) < bar) | ((yy % 1.0) < bar)
    rust = np.clip((fbm(320, beta=2.0) - 0.35) * 2, 0, 1)
    rgb = lerp(colorize(fbm(321, beta=1.2), [(0.0, (0.2, 0.2, 0.2)), (1.0, (0.38, 0.37, 0.35))]),
               colorize(fbm(322, beta=1.0), [(0.0, (0.22, 0.09, 0.04)), (1.0, (0.45, 0.22, 0.1))]), rust[..., None])
    alpha = on.astype(float)
    img = Image.fromarray(np.dstack([(np.clip(rgb, 0, 1) * 255), alpha[..., None] * 255]).astype(np.uint8), "RGBA")
    img.save(os.path.join(OUT, "grate.png"), optimize=True)
    save_normal("grate", np.clip(alpha * 0.8 + rust * 0.2, 0, 1), 3.0)


def pipe_rust():
    """Heavily rusted pipe metal: flaking, streaks running round it."""
    n = fbm(330, beta=2.0)
    flakes = np.clip((ridged(331, beta=1.4) - 0.6) * 3, 0, 1)
    streak = fbm(332, beta=2.0, ax=0.08, ay=1.0)
    rgb = colorize(n * 0.5 + streak * 0.5, [(0.0, (0.12, 0.06, 0.03)), (0.5, (0.3, 0.14, 0.06)), (1.0, (0.45, 0.24, 0.11))])
    rgb = lerp(rgb, np.array([0.25, 0.25, 0.24]), flakes[..., None] * 0.4)
    save_rgb("pipe_rust", rgb)
    save_normal("pipe_rust", n * 0.5 + flakes * 0.5, 3.0)


def tile_dirty():
    """Small white wall tiles, cracked and filthy (the bunker latrine)."""
    rows = 10
    yy = np.arange(SIZE)[:, None] / SIZE * rows
    xx = np.arange(SIZE)[None, :] / SIZE * rows
    fx, fy = xx % 1.0, yy % 1.0
    face = np.clip(np.minimum(np.minimum(fx, 1 - fx), np.minimum(fy, 1 - fy)) / 0.05, 0, 1)
    dirt = np.clip((fbm(340, beta=2.4) - 0.35) * 1.6, 0, 1)
    rgb = lerp(np.array([0.2, 0.19, 0.16]), np.array([0.72, 0.72, 0.66]), face[..., None])
    rgb = lerp(rgb, np.array([0.28, 0.22, 0.12]), dirt[..., None] * 0.75)
    cracks = ridged(341, beta=1.8) ** 14
    rgb *= 1 - cracks[..., None] * 0.6
    save_rgb("tile_dirty", rgb)
    save_normal("tile_dirty", face * 0.8 - cracks * 0.3, 3.0)


# --- nightmare ----------------------------------------------------------------

def _blood_mask(seed, amount=0.5):
    """Dried blood: splashes and drips (1 = blood)."""
    blobs = np.clip((fbm(seed, beta=2.6) - (1.0 - amount * 0.6)) * 5, 0, 1)
    drips = np.clip((fbm(seed + 1, beta=2.0, ax=1.0, ay=0.05) - 0.62) * 4, 0, 1) * np.clip(fbm(seed + 2, beta=2.6) * 2 - 0.6, 0, 1)
    return np.clip(blobs + drips, 0, 1)


def _blood_over(rgb, mask, seed):
    shade_ = fbm(seed, beta=1.2)
    blood = colorize(shade_, [(0.0, (0.12, 0.01, 0.01)), (0.6, (0.26, 0.02, 0.02)), (1.0, (0.36, 0.05, 0.03))])
    return lerp(rgb, blood, mask[..., None] * 0.92)


def blood_planks():
    planks()
    rgb = np.asarray(Image.open(os.path.join(OUT, "planks.png"))).astype(np.float32) / 255.0
    save_rgb("blood_planks", _blood_over(rgb, _blood_mask(350, 0.6), 352))


def blood_stone():
    stone_wall()
    rgb = np.asarray(Image.open(os.path.join(OUT, "stone_wall.png"))).astype(np.float32) / 255.0
    save_rgb("blood_stone", _blood_over(rgb, _blood_mask(360, 0.55), 362))


def blood_pbr():
    """NIGHTMARE versions of the scanned wood and stone (assets/pbr)."""
    global SIZE
    root = os.path.join(OUT, "..", "pbr")
    for name, seed in (("planks", 350), ("stone_wall", 360)):
        src = os.path.join(root, name, "diff.jpg")
        if not os.path.exists(src):
            continue
        img = Image.open(src).convert("RGB")
        SIZE = img.size[0]
        rgb = np.asarray(img.resize((SIZE, SIZE))).astype(np.float32) / 255.0
        out = _blood_over(rgb, _blood_mask(seed, 0.6), seed + 2)
        Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)).save(os.path.join(root, name, "diff_blood.jpg"), quality=88)
    SIZE = 512


def blood_smear():
    """A handprint-and-smear splatter with alpha, to slap on walls."""
    n = 512
    img = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(img)
    rng = np.random.default_rng(370)
    for i in range(40):
        x, y = rng.uniform(80, 430), rng.uniform(60, 300)
        r = rng.uniform(6, 40)
        d.ellipse([x - r, y - r * 0.8, x + r, y + r * 0.8], fill=255)
    for i in range(14):
        x = rng.uniform(100, 410)
        y0 = rng.uniform(150, 280)
        d.line([x, y0, x + rng.uniform(-6, 6), y0 + rng.uniform(80, 200)], fill=255, width=int(rng.uniform(3, 9)))
    mask = np.asarray(img.filter(ImageFilter.GaussianBlur(3))) / 255.0
    yy, xx = np.mgrid[0:n, 0:n] / n
    edge = np.clip(1.0 - np.maximum(np.abs(xx - 0.5), np.abs(yy - 0.5)) * 2.2, 0, 1)
    mask = np.clip((mask - 0.25) * 2.5, 0, 1) * np.clip(edge * 3, 0, 1)
    shade_ = fbm(371, size=n, beta=1.2)
    rgb = colorize(shade_, [(0.0, (0.15, 0.0, 0.0)), (1.0, (0.4, 0.03, 0.02))])
    img = Image.fromarray(np.dstack([rgb * 255, mask[..., None] * 230]).astype(np.uint8), "RGBA")
    img.save(os.path.join(OUT, "blood_smear.png"), optimize=True)


def _run(job):
    global SIZE
    SIZE = HI if job.__name__ in HI_JOBS else 512
    job()
    SIZE = 512
    print("texture:", job.__name__, SIZE if job.__name__ not in HI_JOBS else HI)


def main():
    os.makedirs(OUT, exist_ok=True)
    jobs = [grass, forest_floor, sand, rock, bark, palm_bark, planks, thatch, stone_wall,
            concrete, rust_metal, skin, fur, hair, bone, grass_blades, banana_leaf, bamboo, moss,
            sail, vines, charred, embers, flame_noise, rope, brick_wet, sewer_concrete, grate,
            pipe_rust, tile_dirty, blood_planks, blood_stone, blood_smear, blood_pbr, ash_skin]
    # `make_textures.py rope bark` rebuilds only those.
    only = sys.argv[1:]
    for job in jobs:
        if only and job.__name__ not in only:
            continue
        _run(job)
    if only:
        return 0
    leaves("leaves", 160, [(40, 70, 25), (55, 85, 30), (30, 55, 20), (70, 90, 35)])
    leaves("bush_leaves", 161, [(30, 52, 22), (45, 70, 28), (25, 45, 18)], count=90)
    frond("palm_frond", 170, (60, 95, 35), 30)
    frond("fern_frond", 171, (45, 85, 30), 22)
    skin_detail()
    frond("tree_fern_frond", 172, (38, 78, 34), 34)
    leaves("fate_leaves", 173, [(230, 120, 30), (200, 40, 25), (250, 170, 60), (170, 30, 40)], count=80)
    leaves("kapok_leaves", 174, [(35, 62, 30), (50, 80, 35), (28, 48, 24), (60, 75, 30)], count=110)
    print("texture: foliage atlases")


if __name__ == "__main__":
    sys.exit(main())
