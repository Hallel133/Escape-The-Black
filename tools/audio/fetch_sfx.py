"""Downloads real recorded sound effects (all CC0, from OpenGameArt.org) and
turns them into the game's sounds in assets/audio/sfx/*.ogg: trimmed,
resampled to 44.1 kHz, levelled, looped seamlessly where they loop, and
layered with the generated ones where that helps (the island's night is
real surf + real crickets + real frogs and birds).

Run it AFTER tools/audio/make_sfx.py (it replaces some of those files):

    pip install soundfile scipy py7zr
    python3 tools/audio/fetch_sfx.py

The sources are listed in docs/CREDITS_ASSETS.md.
"""
import io
import os
import re
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request
import zipfile

import numpy as np
import soundfile as sf
from scipy import signal

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OUT = os.path.join(ROOT, "assets", "audio", "sfx")
CACHE = os.path.join(tempfile.gettempdir(), "etb_sfx_cache")
SR = 44100
UA = {"User-Agent": "Mozilla/5.0 (EscapeTheBlack sfx fetch)"}

PAGES = ["beach-ocean-waves", "crickets-ambient-noise-loopable", "birdcricketfrog-and-mosquito-sounds",
         "fire-crackling", "rain-long-thunder", "dripping-water-loop", "loopable-dungeon-ambience",
         "door-open-door-close-set", "metal-impact-sounds", "35-wooden-crackshitsdestructions",
         "6-short-water-splashes", "fantozzis-footsteps-grasssand-stone", "metal-footsteps-on-concrete",
         "heartbeat-single-sound", "breathing-tired", "horror-breathing", "monster-snarls",
         "cc0-deep-monster-roar", "squeaky-rat", "ambient-horror", "water-splash-and-sand-footsteps"]


def get(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120).read()


def download():
    import py7zr
    for p in PAGES:
        folder = os.path.join(CACHE, p)
        if os.path.exists(folder):
            continue
        os.makedirs(folder)
        page = get("https://opengameart.org/content/" + p).decode("utf-8", "replace")
        for f in sorted(set(re.findall(r'href="(https://opengameart\.org/sites/default/files/[^"]+)"', page))):
            name = urllib.parse.unquote(f.split("/")[-1])
            if name.lower().endswith((".png", ".jpg", ".gif", ".flp")):
                continue
            path = os.path.join(folder, name)
            open(path, "wb").write(get(f))
            if name.endswith(".zip"):
                zipfile.ZipFile(path).extractall(folder)
            elif name.endswith(".7z"):
                py7zr.SevenZipFile(path).extractall(folder)
        print("downloaded", p)


def find(page, pattern):
    for dirpath, _, files in os.walk(os.path.join(CACHE, page)):
        for f in sorted(files):
            if re.search(pattern, f, re.I) and f.lower().endswith((".flac", ".wav", ".ogg", ".mp3")):
                return os.path.join(dirpath, f)
    raise FileNotFoundError(page + "/" + pattern)


def load(path, mono=False):
    try:
        x, sr = sf.read(path, always_2d=True)
    except Exception:
        # Anything libsndfile can't read goes through ffmpeg.
        raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "wav", "-"], capture_output=True, check=True).stdout
        x, sr = sf.read(io.BytesIO(raw), always_2d=True)
    x = x.T.astype(np.float64)
    if sr != SR:
        g = np.gcd(sr, SR)
        x = signal.resample_poly(x, SR // g, sr // g, axis=1)
    if x.shape[0] == 1:
        x = np.vstack([x, x])
    x = x[:2]
    if mono:
        m = x.mean(axis=0)
        x = np.vstack([m, m])
    return x


def trim(x, start=0.0, length=None, threshold=0.02):
    """Cuts leading silence (and to `length` seconds after `start`)."""
    a = np.abs(x).max(axis=0)
    first = np.argmax(a > threshold * a.max()) if a.max() > 0 else 0
    s = max(0, first - int(0.005 * SR)) + int(start * SR)
    e = len(a) if length is None else min(len(a), s + int(length * SR))
    y = x[:, s:e].copy()
    n = min(int(0.02 * SR), y.shape[1] // 4)
    y[:, -n:] *= np.linspace(1, 0, n)
    return y


def loudest(x, seconds):
    """The `seconds`-long window with the most energy."""
    n = int(seconds * SR)
    if x.shape[1] <= n:
        return x
    e = np.convolve((x ** 2).mean(axis=0), np.ones(SR // 10), mode="same")
    starts = range(0, x.shape[1] - n, SR // 10)
    best = max(starts, key=lambda s: e[s:s + n].sum())
    return x[:, best:best + n]


def level(x, rms_db):
    rms = np.sqrt((x ** 2).mean()) + 1e-12
    y = x * (10 ** (rms_db / 20) / rms)
    peak = np.abs(y).max()
    return y / peak * 0.97 if peak > 0.97 else y


def loopify(x, fade=1.5):
    n = int(fade * SR)
    body = x[:, :-n].copy()
    k = np.linspace(0, 1, n)
    body[:, :n] = body[:, :n] * k + x[:, -n:] * (1 - k)
    return body


def fit(x, seconds):
    """Repeats (with crossfades) or cuts to exactly `seconds`."""
    n = int(seconds * SR)
    out = x
    while out.shape[1] < n + SR * 2:
        out = np.concatenate([out[:, :-SR // 2], out[:, -SR // 2:] * np.linspace(1, 0, SR // 2) + x[:, :SR // 2] * np.linspace(0, 1, SR // 2), x[:, SR // 2:]], axis=1)
    return out[:, :n + int(1.5 * SR)]


def mix(*parts):
    n = max(p.shape[1] for p in parts)
    out = np.zeros((2, n))
    for p in parts:
        out[:, :p.shape[1]] += p
    return out


def write(name, x):
    os.makedirs(OUT, exist_ok=True)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        tmp = f.name
    sf.write(tmp, np.clip(x, -1, 1).T.astype(np.float32), SR, subtype="PCM_16")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "5",
                    os.path.join(OUT, name + ".ogg")], check=True)
    os.unlink(tmp)
    print("sfx:", name, "%.2f s" % (x.shape[1] / SR))


def one(name, page, pattern, rms=-20.0, mono=True, length=None, start=0.0, pitch=1.0):
    x = load(find(page, pattern), mono)
    if pitch != 1.0:
        x = signal.resample(x, int(x.shape[1] / pitch), axis=1)
    write(name, level(trim(x, start, length), rms))


def build():
    # --- ambience -----------------------------------------------------------
    waves = np.concatenate([load(find("beach-ocean-waves", "wave_0%d" % i)) for i in (1, 2, 3, 4)], axis=1)
    crickets = load(find("crickets-ambient-noise-loopable", "crickets"))
    night = 36.0
    sea = level(fit(waves, night), -24)
    bugs = level(fit(crickets, night), -33)
    frogs = np.zeros((2, int((night + 1.5) * SR)))
    frog = load(find("birdcricketfrog-and-mosquito-sounds", "^frog"))
    bird = load(find("birdcricketfrog-and-mosquito-sounds", "birdNight"))
    for at, src, db in ((3.0, frog, -36), (11.0, bird, -40), (19.5, frog, -38), (28.0, frog, -37)):
        s = int(at * SR)
        y = level(src, db)[:, : frogs.shape[1] - s]
        frogs[:, s:s + y.shape[1]] += y
    write("ambient", loopify(mix(sea, bugs, frogs)))
    dungeon = load(find("loopable-dungeon-ambience", "dungeon"))
    drips = load(find("dripping-water-loop", "atmos"))
    write("sewer", loopify(mix(level(fit(dungeon, 30.0), -27), level(fit(drips, 30.0), -27))))
    fire = load(find("fire-crackling", r"fire-1\.wav"))
    write("fire", loopify(level(fit(fire, 12.0), -20), 1.0))
    write("thunder", level(trim(loudest(load(find("rain-long-thunder", "rain-thunder")), 8.0)), -16))
    # --- him ----------------------------------------------------------------
    one("roar", "cc0-deep-monster-roar", "monster_roar", -13, length=3.5)
    one("growl", "monster-snarls", r"monster-snarls_0", -16, length=2.0)
    one("grunt", "monster-snarls", r"monster-snarl-5", -18, length=1.2)
    one("monster_breath", "horror-breathing", r"horrorbreathing\.wav", -22, length=4.0)
    snarl = level(trim(load(find("monster-snarls", "attack")), 0, 1.8), -12)
    gen = os.path.join(OUT, "jumpscare.ogg")
    if os.path.exists(gen):
        # Layer a real attack snarl over the generated shriek.
        scream = load(gen)
        write("jumpscare", level(mix(scream, snarl * 1.2), -11))
    # --- you ------------------------------------------------------------------
    one("heartbeat", "heartbeat-single-sound", "heartbeat", -14, length=1.2)
    one("breath", "breathing-tired", "breathing", -24, length=3.0)
    for i, f in enumerate(["SandL1", "SandR1", "SandL2", "SandR2"]):
        one("step_sand_%d" % i, "fantozzis-footsteps-grasssand-stone", f + r"\.flac", -22, length=0.45)
    for i, f in enumerate(["StoneL1", "StoneR1", "StoneL2", "StoneR2"]):
        one("step_concrete_%d" % i, "fantozzis-footsteps-grasssand-stone", f + r"\.flac", -22, length=0.45)
    for i in range(4):
        one("step_metal_%d" % i, "metal-footsteps-on-concrete", "metal_steps_%02d" % (i * 3 + 1), -21, length=0.5)
        one("step_water_%d" % i, "6-short-water-splashes", "water_splash-0%d" % (i + 1), -25, length=0.6, pitch=1.15)
    # --- the world -------------------------------------------------------------
    one("splash", "water-splash-and-sand-footsteps", r"splash1_0", -16, length=1.5)
    one("creak", "door-open-door-close-set", r"DoorOpen03\.flac", -18, length=1.5)
    one("drop", "35-wooden-crackshitsdestructions", r"impactwood05", -16, length=0.8)
    one("fix", "35-wooden-crackshitsdestructions", r"impactwood12", -15, length=0.8)
    one("chop", "35-wooden-crackshitsdestructions", r"crack03", -15, length=0.8)
    one("twig", "35-wooden-crackshitsdestructions", r"crack07", -18, length=0.6, pitch=1.3)
    one("hammer_hit", "metal-impact-sounds", r"clink2", -15, length=0.9)
    one("cans", "metal-impact-sounds", r"clink1_0", -15, length=1.0)
    one("squeak", "squeaky-rat", r"Pain\.flac", -20, length=0.8)
    horror = load(find("ambient-horror", r"ambient_horror\.wav"))
    write("drone", loopify(level(fit(horror, 20.0), -24), 2.0))


def main():
    os.makedirs(CACHE, exist_ok=True)
    download()
    build()
    return 0


if __name__ == "__main__":
    sys.exit(main())
