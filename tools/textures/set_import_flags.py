"""Sets Godot import options for assets/textures/*.png after Godot has created
the .import files (run `godot --headless --import` first, then this, then
import again):
  * VRAM compression + mipmaps for every texture (needed for 3D, mobile, web)
  * normal-map compression for *_n.png
"""
import glob
import os
import re

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "textures")

for path in glob.glob(os.path.join(ROOT, "*.png.import")):
    s = open(path).read()
    s = re.sub(r"compress/mode=\d", "compress/mode=2", s)
    s = re.sub(r"mipmaps/generate=\w+", "mipmaps/generate=true", s)
    is_normal = path.endswith("_n.png.import")
    s = re.sub(r"compress/normal_map=\d", "compress/normal_map=%d" % (1 if is_normal else 2), s)
    open(path, "w").write(s)
    print("patched", os.path.basename(path))

# HUD art (assets/ui): keep it lossless but give it mipmaps, because it is
# drawn much smaller than the source images.
UI = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "ui")
for path in glob.glob(os.path.join(UI, "*.png.import")):
    s = open(path).read()
    s = re.sub(r"mipmaps/generate=\w+", "mipmaps/generate=true", s)
    open(path, "w").write(s)
    print("patched", os.path.basename(path))

# Scanned PBR sets (assets/pbr/<set>/diff, nor, arm): VRAM + mipmaps, the
# normal maps compressed as normal maps; the foliage atlases keep alpha.
PBR = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "pbr")
for path in glob.glob(os.path.join(PBR, "*", "*.import")):
    s = open(path).read()
    s = re.sub(r"compress/mode=\d", "compress/mode=2", s)
    s = re.sub(r"mipmaps/generate=\w+", "mipmaps/generate=true", s)
    is_normal = os.path.basename(path).startswith("nor.")
    s = re.sub(r"compress/normal_map=\d", "compress/normal_map=%d" % (1 if is_normal else 2), s)
    open(path, "w").write(s)
    print("patched", os.path.relpath(path, PBR))

