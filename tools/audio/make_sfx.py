"""Renders the game's sound effects, ambience and tension music to
assets/audio/sfx/*.ogg (44.1 kHz, mostly stereo).

    python3 tools/audio/make_sfx.py            # everything
    python3 tools/audio/make_sfx.py sewer roar  # only some

Everything is synthesised (numpy + scipy): layered oscillators and filtered
noise, real convolution reverb with generated room impulses, stereo
placement, seamless loops. Needs ffmpeg (libvorbis) for the .ogg files.
The game loads these over its own simpler built-in sounds (scripts/
autoload/sfx.gd), which stay as the fallback.
"""
import os
import subprocess
import sys
import tempfile

import numpy as np
import soundfile as sf
from scipy import signal

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "audio", "sfx")
rng = np.random.default_rng(1337)


# --- building blocks -------------------------------------------------------------

def t_axis(seconds):
    return np.arange(int(seconds * SR)) / SR


def noise(seconds):
    return rng.standard_normal(int(seconds * SR))


def _sos(kind, f, order=2):
    nyq = SR / 2
    if kind == "band":
        return signal.butter(order, [max(f[0], 10) / nyq, min(f[1], nyq * 0.95) / nyq], btype="band", output="sos")
    return signal.butter(order, min(f, nyq * 0.95) / nyq, btype=kind, output="sos")


def lp(x, f, order=2):
    return signal.sosfilt(_sos("low", f, order), x, axis=-1)


def hp(x, f, order=2):
    return signal.sosfilt(_sos("high", f, order), x, axis=-1)


def bp(x, lo, hi, order=2):
    return signal.sosfilt(_sos("band", (lo, hi), order), x, axis=-1)


def env(n, attack, decay, hold=0.0):
    t = np.arange(n) / SR
    e = np.where(t < attack, t / max(attack, 1e-4), np.exp(-(t - attack - hold).clip(0) / max(decay, 1e-4)))
    return e


def sine(freq, seconds, phase=0.0):
    """Sine with a frequency that may be an array (glides)."""
    n = int(seconds * SR)
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,)) if np.ndim(freq) else np.full(n, float(freq))
    return np.sin(2 * np.pi * np.cumsum(f) / SR + phase)


def saw(freq, seconds):
    n = int(seconds * SR)
    f = np.broadcast_to(np.asarray(freq, dtype=float), (n,)) if np.ndim(freq) else np.full(n, float(freq))
    ph = np.cumsum(f) / SR
    return 2.0 * (ph % 1.0) - 1.0


def glide(f0, f1, seconds, curve=1.0):
    k = np.linspace(0, 1, int(seconds * SR)) ** curve
    return f0 + (f1 - f0) * k


def stereo(x, pan=0.0, width=0.0, delay_ms=0.0):
    """Mono -> stereo: equal-power pan, plus optional decorrelated width."""
    l = x * np.cos((pan + 1) * np.pi / 4)
    r = x * np.sin((pan + 1) * np.pi / 4)
    if delay_ms > 0:
        d = int(delay_ms / 1000 * SR)
        r = np.concatenate([np.zeros(d), r])[: len(x)]
    out = np.vstack([l, r])
    if width > 0:
        out = out * (1 - width) + np.vstack([x, -x]) * 0.0 + width * np.vstack([l, np.roll(r, 37)])
    return out


def mix(length, *parts):
    """Sums stereo/mono parts (shorter ones zero-padded) to `length` samples."""
    out = np.zeros((2, length))
    for p in parts:
        if p.ndim == 1:
            p = stereo(p)
        n = min(length, p.shape[1])
        out[:, :n] += p[:, :n]
    return out


def place(dst, src, at):
    """Adds stereo `src` into stereo `dst` starting at sample `at` (clipped)."""
    if src.ndim == 1:
        src = stereo(src)
    n = min(src.shape[1], dst.shape[1] - at)
    if n > 0 and at >= 0:
        dst[:, at:at + n] += src[:, :n]


def impulse(seconds, damp=4000.0, early=0.012):
    """A synthetic room: decaying noise, darker as it fades, stereo."""
    n = int(seconds * SR)
    t = np.arange(n) / SR
    ir = np.zeros((2, n))
    for c in range(2):
        tail = rng.standard_normal(n) * np.exp(-6.9 * t / seconds)
        dark = lp(tail, damp * 0.35)
        ir[c] = tail * np.exp(-3 * t / seconds) + dark * (1 - np.exp(-3 * t / seconds))
        # Early reflections.
        for k in range(8):
            i = int((early + rng.random() * 0.06) * SR)
            if i < n:
                ir[c, i] += rng.uniform(-0.8, 0.8) * (1 - k / 10)
    ir[:, 0] = 1.0
    return ir / np.abs(ir).sum(axis=1, keepdims=True).max() * 30


def reverb(x, seconds=1.6, wet=0.3, damp=4000.0):
    if x.ndim == 1:
        x = stereo(x)
    ir = impulse(seconds, damp)
    wet_sig = np.vstack([signal.fftconvolve(x[c], ir[c])[: x.shape[1] + ir.shape[1]] for c in range(2)])
    out = np.zeros_like(wet_sig)
    out[:, : x.shape[1]] += x * (1 - wet)
    out += wet_sig / max(np.abs(wet_sig).max(), 1e-9) * np.abs(x).max() * wet
    return out


def loopify(x, fade=1.0):
    """Seamless loop: the tail is crossfaded into the head."""
    n = int(fade * SR)
    body = x[:, :-n].copy()
    tail = x[:, -n:]
    k = np.linspace(0, 1, n)
    body[:, :n] = body[:, :n] * k + tail * (1 - k)
    return body


def write(name, x, peak=0.89, loop=False):
    if x.ndim == 1:
        x = stereo(x)
    x = x / max(np.abs(x).max(), 1e-9) * peak
    # Fade-out guard for one-shots.
    if not loop:
        n = min(256, x.shape[1])
        x[:, -n:] *= np.linspace(1, 0, n)
    os.makedirs(OUT, exist_ok=True)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        tmp = f.name
    sf.write(tmp, x.T.astype(np.float32), SR, subtype="PCM_16")
    dst = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "5", dst], check=True)
    os.unlink(tmp)
    print("sfx:", name, "%.2f s" % (x.shape[1] / SR))


# --- ambience -------------------------------------------------------------------

def _crickets(seconds, count=5, quiet=0.05):
    n = int(seconds * SR)
    out = np.zeros((2, n))
    for c in range(count):
        f = rng.uniform(3800, 5600)
        pan = rng.uniform(-0.9, 0.9)
        rate = rng.uniform(0.55, 1.3)
        t = rng.uniform(0, rate)
        while t < seconds - 0.2:
            pulses = rng.integers(2, 5)
            for p in range(pulses):
                d = 0.018
                chirp = sine(f + rng.uniform(-40, 40), d) * np.hanning(int(d * SR))
                place(out, stereo(chirp * quiet, pan), int((t + p * 0.034) * SR))
            t += rate * rng.uniform(0.8, 1.2)
    return out


def ambient():
    """Night on the island: surf rolling in, wind in the palms, crickets,
    the odd frog and a far-off bird."""
    sec = 34.0
    n = int(sec * SR)
    surf = np.zeros(n)
    t = 0.0
    while t < sec:
        period = rng.uniform(6.5, 9.5)
        swell = lp(noise(period), 500) * env(int(period * SR), period * 0.45, period * 0.25)
        crash = hp(noise(2.5), 900) * env(int(2.5 * SR), 0.08, 0.9) * 0.6
        i = int(t * SR)
        m = min(len(swell), n - i)
        surf[i:i + m] += swell[:m]
        j = int((t + period * 0.45) * SR)
        m = min(len(crash), n - j)
        if m > 0:
            surf[j:j + m] += lp(crash, 3500)[:m]
        t += period
    wind = bp(noise(sec), 180, 900) * (0.5 + 0.5 * np.sin(2 * np.pi * t_axis(sec) / 11.0 + 1.0)) * 0.5
    insects = _crickets(sec, 6, 0.06)
    frogs = np.zeros((2, n))
    for k in range(5):
        at = rng.uniform(1, sec - 2)
        f = rng.uniform(140, 260)
        croak = sum(sine(f * h, 0.35) / h for h in (1, 2, 3)) * (0.5 + 0.5 * np.sign(sine(26, 0.35))) * env(int(0.35 * SR), 0.01, 0.15)
        place(frogs, stereo(lp(croak, 1200) * 0.12, rng.uniform(-1, 1)), int(at * SR))
    for k in range(2):
        at = rng.uniform(4, sec - 4)
        call = sine(glide(1300, 700, 0.6, 0.6), 0.6) * env(int(0.6 * SR), 0.05, 0.25) * 0.05
        place(frogs, reverb(call, 1.5, 0.6), int(at * SR))
    x = mix(n, stereo(lp(surf, 2200) * 0.45, -0.3, delay_ms=8), stereo(wind, 0.4, delay_ms=12), insects, frogs)
    write("ambient", loopify(x, 1.5), 0.7, loop=True)


def sewer():
    """In the tunnels: water running in the channel, drips echoing, the buzz
    of a fluorescent tube, a pipe groaning somewhere far off."""
    sec = 26.0
    n = int(sec * SR)
    flow = bp(noise(sec), 120, 700) * (0.6 + 0.4 * lp(np.abs(noise(sec)), 3)) * 0.35
    gurgle = bp(noise(sec), 300, 1200) * (lp(noise(sec), 6) > 0.6) * 0.15
    buzz_t = t_axis(sec)
    buzz = (np.sign(np.sin(2 * np.pi * 100 * buzz_t)) * 0.02 + np.sin(2 * np.pi * 200 * buzz_t) * 0.01) * (0.8 + 0.2 * np.sin(2 * np.pi * 0.3 * buzz_t))
    drips = np.zeros((2, n))
    t = 0.3
    while t < sec - 1:
        f = rng.uniform(900, 2400)
        d = 0.12
        plink = sine(glide(f * 1.6, f, d, 0.3), d) * env(int(d * SR), 0.001, 0.03)
        place(drips, stereo(plink * rng.uniform(0.1, 0.3), rng.uniform(-0.9, 0.9)), int(t * SR))
        t += rng.uniform(0.25, 1.6)
    groan = np.zeros(n)
    for k in range(2):
        at = rng.uniform(2, sec - 6)
        g = saw(glide(42, 58, 4.0), 4.0) * env(int(4.0 * SR), 1.2, 1.4)
        g = bp(g, 60, 500) * 0.25
        i = int(at * SR)
        groan[i:i + len(g)] += g[: n - i]
    dry = mix(n, stereo(flow, -0.2, delay_ms=9), stereo(gurgle, 0.3), stereo(buzz, 0.5), drips, stereo(groan, -0.6))
    wet = reverb(dry, 2.8, 0.55, 2500)[:, :n]
    write("sewer", loopify(wet, 1.5), 0.7, loop=True)


def wind():
    """The dead island: a cold wind howling through bare branches, the sea
    far off, a branch creaking."""
    sec = 26.0
    n = int(sec * SR)
    t = t_axis(sec)
    base = noise(sec)
    howl = np.zeros(n)
    # Sweep a resonant band up and down: the howl.
    hop = 2048
    for i in range(0, n, hop):
        k = i / SR
        centre = max(140.0, 520 + 280 * np.sin(2 * np.pi * k / 7.3) + 140 * np.sin(2 * np.pi * k / 2.9))
        seg = base[max(0, i - 4096): i + hop]
        b, a = signal.iirpeak(centre, 9.0, SR)
        y = signal.lfilter(b, a, seg)[-min(hop, n - i):]
        howl[i:i + len(y)] = y
    gusts = 0.4 + 0.6 * lp(np.abs(noise(sec)), 0.4) / 0.3
    howl *= np.clip(gusts, 0.2, 1.6) * 0.5
    rumble = lp(noise(sec), 300) * 0.3
    creak = np.zeros(n)
    at = rng.uniform(5, sec - 5)
    c = saw(glide(180, 120, 1.2) + 30 * np.sin(2 * np.pi * 9 * t_axis(1.2)), 1.2) * env(int(1.2 * SR), 0.2, 0.5)
    i = int(at * SR)
    creak[i:i + len(c)] += bp(c, 200, 1800) * 0.25
    x = mix(n, stereo(howl, 0.3, delay_ms=14), stereo(rumble, -0.5), stereo(creak, 0.6))
    write("wind", loopify(reverb(x, 1.8, 0.25)[:, :n], 1.5), 0.7, loop=True)


# --- music ------------------------------------------------------------------------

def drone():
    """Tension bed: a low clustered drone that breathes, a glassy tone high
    above. The game raises it as he gets closer."""
    sec = 16.0
    t = t_axis(sec)
    low = sum(np.sin(2 * np.pi * f * t + rng.random() * 6) * a for f, a in ((55.0, 1.0), (58.27, 0.7), (82.41, 0.5), (110.0, 0.25)))
    pad = lp(saw(55.0 + 0.3 * np.sin(2 * np.pi * 0.11 * t), sec) + saw(61.7, sec) * 0.7, 380) * 0.35
    breathe = 0.65 + 0.35 * np.sin(2 * np.pi * t / 8.0)
    glass = (np.sin(2 * np.pi * 1318.5 * t) + 0.5 * np.sin(2 * np.pi * 1396.9 * t)) * (0.5 + 0.5 * np.sin(2 * np.pi * t / 16.0)) * 0.04
    x = mix(len(t), stereo((low * 0.5 + pad) * breathe, -0.2, delay_ms=11), stereo(glass, 0.5, delay_ms=23))
    write("drone", loopify(reverb(x, 3.5, 0.45)[:, : len(t)], 2.0), 0.6, loop=True)


def chase():
    """Chase loop, 120 bpm: pounding low drums, a ticking metallic pulse and
    dissonant string stabs."""
    bpm = 120
    beat = 60 / bpm
    sec = beat * 16
    n = int(sec * SR)
    out = np.zeros((2, n))
    for b in range(16):
        at = int(b * beat * SR)
        d = 0.5
        kick = sine(glide(110, 38, d, 0.25), d) * env(int(d * SR), 0.002, 0.18)
        kick += lp(noise(d), 900) * env(int(d * SR), 0.001, 0.03) * 0.5
        place(out, stereo(kick * (1.0 if b % 4 in (0, 3) else 0.7)), at)
        if b % 2 == 1:
            place(out, stereo(np.tanh(kick * 2) * 0.5, 0.0), at + int(beat * 0.5 * SR))
        tick = hp(noise(0.05), 5000) * env(int(0.05 * SR), 0.001, 0.012) * 0.25
        place(out, stereo(tick, 0.6 if b % 2 else -0.6), at + int(beat * 0.5 * SR))
    for bar in range(4):
        at = int(bar * 4 * beat * SR)
        d = 1.2
        root = [55.0, 55.0, 58.27, 51.91][bar] * 4
        stab = sum(saw(root * r, d) for r in (1.0, 1.0595, 1.4983)) * env(int(d * SR), 0.01, 0.4)
        place(out, stereo(bp(stab, 200, 2500) * 0.35, 0.0, delay_ms=9), at)
    write("chase", loopify(reverb(out, 1.2, 0.2)[:, :n], 0.05), 0.75, loop=True)


# --- him -----------------------------------------------------------------------

def jumpscare():
    """The catch: a low slam, a screaming, tearing shriek (detuned saws
    diving, distorted), a metallic scrape, all at once."""
    sec = 1.9
    n = int(sec * SR)
    slam = sine(glide(90, 28, 0.9, 0.3), 0.9) * env(int(0.9 * SR), 0.001, 0.35) * 1.4
    burst = lp(noise(0.4), 1500) * env(int(0.4 * SR), 0.001, 0.06)
    slam[: len(burst)] += burst
    scream = np.zeros(n)
    for k in range(6):
        f0 = rng.uniform(780, 1150)
        vib = 1 + 0.06 * np.sin(2 * np.pi * rng.uniform(9, 14) * t_axis(sec))
        voice = saw(glide(f0, f0 * 0.42, sec, 0.8) * vib, sec)
        scream += bp(voice, 500, 4200) / 6
    scream = np.tanh(scream * 5.0) * env(n, 0.02, 0.7, 0.35)
    formant = bp(scream, 900, 1600) * 1.2 + bp(scream, 2400, 3400) * 0.8
    scrape = bp(noise(sec), 3000, 7000) * env(n, 0.01, 0.4) * (0.6 + 0.4 * np.sign(sine(43, sec))) * 0.45
    x = mix(n, stereo(slam), stereo(formant, -0.15, delay_ms=7), stereo(scrape, 0.25, delay_ms=3))
    write("jumpscare", reverb(np.tanh(x * 1.4), 0.9, 0.25), 0.98)


def roar():
    """His roar: a raw, rattling bellow through an open throat."""
    sec = 1.8
    n = int(sec * SR)
    f = glide(95, 70, sec, 0.7) * (1 + 0.04 * np.sin(2 * np.pi * 7 * t_axis(sec)))
    buzz = saw(f, sec) + 0.5 * saw(f * 1.01, sec)
    rasp = noise(sec) * 0.6
    src = (buzz + rasp) * env(n, 0.12, 0.6, 0.5)
    voice = bp(src, 300, 900) * 1.2 + bp(src, 1000, 1700) * 0.8 + bp(src, 2200, 3200) * 0.4 + lp(src, 200) * 0.6
    write("roar", reverb(np.tanh(voice * 2.5), 1.4, 0.3), 0.95)


def growl():
    sec = 1.1
    n = int(sec * SR)
    f = 72 + 8 * np.sin(2 * np.pi * 3.0 * t_axis(sec))
    src = saw(f, sec) * (0.6 + 0.4 * np.abs(np.sin(2 * np.pi * 11 * t_axis(sec)))) + noise(sec) * 0.3
    v = bp(src, 200, 800) + bp(src, 900, 1500) * 0.5
    write("growl", reverb(np.tanh(v * 2.0) * env(n, 0.08, 0.35, 0.3), 0.8, 0.2), 0.9)


def grunt():
    sec = 0.55
    n = int(sec * SR)
    src = saw(glide(110, 85, sec), sec) + noise(sec) * 0.4
    write("grunt", bp(src, 250, 1300) * env(n, 0.02, 0.18), 0.8)


def sniff():
    sec = 0.9
    n = int(sec * SR)
    out = np.zeros(n)
    for k in range(3):
        d = 0.12
        s = bp(noise(d), 2000, 5500) * env(int(d * SR), 0.04, 0.03)
        i = int(k * 0.22 * SR)
        out[i:i + len(s)] += s
    write("sniff", out, 0.6)


def cave_step():
    """His heavy bare footfall."""
    sec = 0.35
    n = int(sec * SR)
    thud = sine(glide(70, 40, sec, 0.4), sec) * env(n, 0.002, 0.07)
    crunch = bp(noise(sec), 500, 2500) * env(n, 0.001, 0.03) * 0.5
    write("cave_step", thud + crunch, 0.85)


def whisper():
    """A breathy, unintelligible whisper, played backwards."""
    sec = 2.2
    n = int(sec * SR)
    src = noise(sec)
    out = np.zeros(n)
    syl = 0.0
    while syl < sec - 0.3:
        d = rng.uniform(0.12, 0.3)
        f1, f2 = rng.uniform(400, 900), rng.uniform(1200, 2600)
        seg = src[int(syl * SR): int((syl + d) * SR)]
        s = bp(seg, f1 * 0.8, f1 * 1.2) + bp(seg, f2 * 0.85, f2 * 1.15) * 0.8 + hp(seg, 4000) * 0.4
        s *= np.hanning(len(s))
        out[int(syl * SR): int(syl * SR) + len(s)] += s
        syl += d + rng.uniform(0.02, 0.12)
    x = stereo(out[::-1], -0.6, delay_ms=18)
    write("whisper", reverb(x, 2.0, 0.5), 0.6)


def heartbeat():
    sec = 0.8
    n = int(sec * SR)
    out = np.zeros(n)
    for at, amp in ((0.0, 1.0), (0.2, 0.7)):
        d = 0.25
        b = sine(glide(62, 38, d, 0.5), d) * env(int(d * SR), 0.004, 0.06) * amp
        b += lp(noise(d), 180) * env(int(d * SR), 0.002, 0.03) * 0.4 * amp
        out[int(at * SR): int(at * SR) + len(b)] += b
    write("heartbeat", out, 0.9)


def thunder():
    """A close crack splitting into a long rolling rumble."""
    sec = 7.0
    n = int(sec * SR)
    crack = hp(noise(0.5), 1200) * env(int(0.5 * SR), 0.001, 0.08)
    rumble = lp(noise(sec), 160) * env(n, 0.15, 2.2) * (0.6 + 0.4 * lp(np.abs(noise(sec)), 2) / 0.2)
    roll = lp(noise(sec), 600) * env(n, 0.05, 1.0) * 0.4
    x = mix(n, stereo(crack, 0.2), stereo(rumble, -0.3, delay_ms=20), stereo(roll, 0.4, delay_ms=7))
    write("thunder", reverb(x, 3.0, 0.4), 0.95)


# --- footsteps -------------------------------------------------------------------

def _step(kind, k):
    d = 0.32
    n = int(d * SR)
    var = rng.uniform(0.9, 1.1)
    if kind == "sand":
        grains = noise(d) * (rng.random(n) < 0.35)
        s = lp(grains, 2200 * var) * env(n, 0.01, 0.06) + lp(noise(d), 300) * env(n, 0.003, 0.03) * 0.6
    elif kind == "grass":
        s = bp(noise(d), 1200 * var, 6000) * env(n, 0.015, 0.06) * 0.7 + lp(noise(d), 250) * env(n, 0.003, 0.02) * 0.5
    elif kind == "wood":
        s = sine(130 * var, d) * env(n, 0.001, 0.05) + bp(noise(d), 500, 1400) * env(n, 0.001, 0.025) * 0.7
        s += sine(620 * var, d) * env(n, 0.001, 0.03) * 0.25
    elif kind == "metal":
        s = sum(sine(f * var, d) * env(n, 0.001, dec) * a for f, dec, a in ((523, 0.12, 0.5), (1310, 0.08, 0.35), (2270, 0.05, 0.25), (3400, 0.03, 0.2)))
        s += bp(noise(d), 2000, 6000) * env(n, 0.001, 0.01) * 0.6
        s += lp(noise(d), 200) * env(n, 0.002, 0.02) * 0.5
    elif kind == "water":
        s = bp(noise(d), 400 * var, 3000) * env(n, 0.01, 0.08)
        for b in range(3):
            f = rng.uniform(500, 1400)
            bub = sine(glide(f, f * 1.6, 0.05), 0.05) * env(int(0.05 * SR), 0.002, 0.015) * 0.3
            i = int(rng.uniform(0.04, 0.16) * SR)
            s[i:i + len(bub)] += bub
    else:  # concrete
        s = hp(noise(d), 900) * env(n, 0.001, 0.02) * 0.8 + lp(noise(d), 220) * env(n, 0.002, 0.03) * 0.6
    write("step_%s_%d" % (kind, k), s, 0.8)


def steps():
    for kind in ("sand", "grass", "wood", "metal", "water", "concrete"):
        for k in range(4):
            _step(kind, k)


# --- props and UI ------------------------------------------------------------------

def squeak():
    sec = 0.45
    out = np.zeros(int(sec * SR))
    for k in range(3):
        d = 0.07
        f = rng.uniform(3000, 4200)
        c = sine(glide(f, f * 1.25, d) + 300 * np.sin(2 * np.pi * 40 * t_axis(d)), d) * np.hanning(int(d * SR))
        i = int(k * 0.13 * SR)
        out[i:i + len(c)] += c
    write("squeak", out, 0.6)


def scrape():
    """Something heavy dragged over stone: stick-slip grinding."""
    sec = 1.1
    n = int(sec * SR)
    stick = 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * (35 + 15 * np.sin(2 * np.pi * 1.3 * t_axis(sec))) * t_axis(sec)))
    s = bp(noise(sec), 350, 2600) * stick * env(n, 0.05, 0.4, 0.5)
    s += lp(noise(sec), 160) * env(n, 0.05, 0.4, 0.5) * 0.6
    write("scrape", reverb(s, 0.7, 0.25), 0.85)


def beep():
    sec = 0.32
    n = int(sec * SR)
    out = np.zeros(n)
    for at in (0.0, 0.16):
        d = 0.1
        b = np.sign(sine(1200, d)) * 0.3 * env(int(d * SR), 0.002, 0.05, 0.04)
        out[int(at * SR): int(at * SR) + len(b)] += b
    write("beep", lp(out, 5000), 0.5)


def flash_dead():
    """The flashlight dying: a sputter of crackles, a weak click."""
    sec = 0.7
    n = int(sec * SR)
    crackle = noise(sec) * (rng.random(n) < 0.02) * env(n, 0.001, 0.25)
    click = hp(noise(0.02), 3000) * env(int(0.02 * SR), 0.0005, 0.004)
    out = hp(crackle, 1500)
    i = int(0.5 * SR)
    out[i:i + len(click)] += click * 2
    write("flash_dead", out, 0.6)


JOBS = [ambient, sewer, wind, drone, chase, jumpscare, roar, growl, grunt, sniff, cave_step, whisper,
        heartbeat, thunder, steps, squeak, scrape, beep, flash_dead]


def main():
    only = sys.argv[1:]
    for job in JOBS:
        if only and job.__name__ not in only:
            continue
        job()
    return 0


if __name__ == "__main__":
    sys.exit(main())
