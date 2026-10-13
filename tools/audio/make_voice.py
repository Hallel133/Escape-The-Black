"""Generates the narrator's voice lines with Kokoro TTS (offline, Apache-2.0
model) and a little "dark narrator" processing (slight pitch drop, warmth,
short room reverb). Output: assets/audio/voice/<id>.ogg

    pip install kokoro-onnx soundfile numpy
    # model files: https://github.com/thewh1teagle/kokoro-onnx/releases (model-files-v1.0)
    python tools/audio/make_voice.py --model kokoro-v1.0.onnx --voices voices-v1.0.bin [--voice bm_george]

Needs ffmpeg on PATH for the .ogg encoding.
"""
import argparse
import os
import subprocess
import tempfile

import numpy as np
import soundfile as sf

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "audio", "voice")

LINES = {
    "intro_storm": "For three nights, the storm followed you.",
    "intro_strike": "Then the sky split your mast in two.",
    "intro_sea": "And the sea... finally gave up on you.",
    "intro_alive": "Still alive.",
    "intro_hum": "Someone is humming. Somewhere in the trees.",
    "intro_boat": "The hull is holed. The old motor is dry. But she could float again.",
    "intro_torch": "A flashlight.",
    "intro_title": "Five days. Find a way off this island... before he finds you.",
    "end_boat": "The engine coughs, catches, and roars. You don't look back. Behind you, across the water, someone is still humming.",
    "end_radio": "Searchlights cut through the black. Hands pull you up, into the wind and the noise. Below, a figure in a bone mask watches you go.",
    "end_aliens": "The stones sing, and the sky answers. You rise into the light. Whatever came for you... it was not human.",
    "end_fate": "The leaf burns gold. A fishing boat's lamp sweeps the beach, and finds you. You never learn why the island let you go.",
    "end_doom": "The leaf turned black in your hand. You never heard him coming.",
    "end_gameover": "Five days. Five chances. The fire is lit... and he is humming.",
    "faint": "Your legs give way. The black closes in.",
    "end_raft": "The breakers let you go, and the tarp fills with wind. On the beach, a shape wades into the surf after you... and stops.",
    "end_beacon": "The old light burns again. A ship's boat grinds onto the sand, and strong hands pull you aboard. Behind you, the lamp gutters out... and the humming starts again.",
}


def process(x, sr):
    x = x.astype(np.float32)
    # Slight pitch/tempo drop (resample to 94%): deeper, slower narrator.
    factor = 0.94
    idx = np.arange(0, len(x), factor)
    x = np.interp(idx, np.arange(len(x)), x).astype(np.float32)
    # Warmth: gentle low-pass.
    y = np.zeros_like(x)
    a = 0.55
    for i in range(1, len(x)):
        y[i] = y[i - 1] + a * (x[i] - y[i - 1])
    # Short dark room reverb: decaying filtered noise impulse response.
    rng = np.random.default_rng(3)
    n = int(sr * 0.9)
    ir = rng.standard_normal(n).astype(np.float32) * np.exp(-np.arange(n) / (sr * 0.22))
    ir = np.convolve(ir, np.ones(8) / 8, mode="same")
    ir /= np.abs(ir).sum() * 0.06
    wet = np.convolve(y, ir)[: len(y) + n // 2]
    out = np.concatenate([y, np.zeros(n // 2, np.float32)]) * 0.85 + wet * 0.18
    out /= max(1e-6, np.abs(out).max())
    return out * 0.9


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", required=True)
    ap.add_argument("--voices", required=True)
    ap.add_argument("--voice", default="bm_george")
    ap.add_argument("--speed", type=float, default=0.92)
    ap.add_argument("only", nargs="*")
    args = ap.parse_args()
    from kokoro_onnx import Kokoro
    kokoro = Kokoro(args.model, args.voices)
    os.makedirs(OUT, exist_ok=True)
    for key, text in LINES.items():
        if args.only and key not in args.only:
            continue
        samples, sr = kokoro.create(text, voice=args.voice, speed=args.speed, lang="en-gb")
        audio = process(np.asarray(samples), sr)
        with tempfile.TemporaryDirectory() as tmp:
            wav = os.path.join(tmp, key + ".wav")
            sf.write(wav, audio, sr)
            subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", wav, "-c:a", "libvorbis", "-q:a", "5",
                            os.path.join(OUT, key + ".ogg")], check=True)
        print("voice: %-14s %.1fs" % (key, len(audio) / sr))


if __name__ == "__main__":
    main()
