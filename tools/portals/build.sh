#!/bin/bash
# Builds the upload for a game portal: tools/portals/build.sh crazygames|poki <out_dir>
#   GODOT=/path/to/godot. Needs python3 and zip.
# TEST=1: a build for tools/portals/check.js (days can be lost on command); never upload it.
# Works on a copy of the project (never the project itself): 512 px textures,
# no scanned assets, no photo, the portal's SDK in the page, big files gzipped.
set -e
KIND=$1; OUT=$(realpath -m "$2"); GODOT=${GODOT:-godot}
case "$KIND" in
  crazygames) SDK=https://sdk.crazygames.com/crazygames-sdk-v3.js ;;
  poki) SDK=https://game-cdn.poki.com/scripts/v2/poki-sdk.js ;;
  *) echo "crazygames or poki?"; exit 1 ;;
esac
cd "$(dirname "$0")/../.."
STAGE=${STAGE:-${TMPDIR:-/tmp}/etb-portal-$KIND}
mkdir -p "$STAGE" "$OUT"
python3 - "$STAGE" <<'PY'
import os, shutil, sys
stage = sys.argv[1]
skip = {'.git', 'build', 'tests', 'docs', 'tools', 'assets/pbr', 'assets/models/scan', 'assets/source'}
for n in os.listdir(stage):  # keep the import cache of the last build
    if n != '.godot':
        p = os.path.join(stage, n)
        shutil.rmtree(p) if os.path.isdir(p) else os.remove(p)
def ignore(d, names):
    rel = os.path.relpath(d, '.')
    return [n for n in names if os.path.normpath(os.path.join(rel, n)) in skip or n == '.godot' or n.startswith('photo_face')]
shutil.copytree('.', stage, ignore=ignore, dirs_exist_ok=True)
PY
SDK=$SDK KIND=$KIND python3 - "$STAGE" tools/portals/bridge.js <<'PY'
import glob, os, re, sys
stage, bridge = sys.argv[1:]
for p in glob.glob(stage + '/assets/textures/*.import'):
    s = open(p).read()
    open(p, 'w').write(s.replace('process/size_limit=0', 'process/size_limit=512'))
js = open(bridge).read().replace('@KIND@', os.environ['KIND'])
head = '''<style>body{-webkit-user-select:none;user-select:none;-webkit-touch-callout:none;touch-action:none}</style>
<script src="%s"></script>
<script>
%s</script>''' % (os.environ['SDK'], js)
p = stage + '/export_presets.cfg'
s = open(p).read()
s = s.replace('custom_features=""', 'custom_features="%s"' % (os.environ['KIND'] + (",portal_test" if os.environ.get("TEST") else "")), 1)
s = s.replace('html/head_include=""', 'html/head_include="%s"' % head.replace('\\', '\\\\').replace('"', '\\"'), 1)
open(p, 'w').write(s)
PY
"$GODOT" --headless --path "$STAGE" --import > "$STAGE/import.log" 2>&1
rm -rf "$OUT/$KIND"; mkdir -p "$OUT/$KIND"
"$GODOT" --headless --path "$STAGE" --export-release Web "$OUT/$KIND/index.html" > "$STAGE/export.log" 2>&1
cd "$OUT/$KIND"
for f in wasm pck; do gzip -9 -n -c "index.$f" > "index.$f.bin"; rm "index.$f"; done
rm -f "../EscapeTheBlack-$KIND.zip"; zip -q -r "../EscapeTheBlack-$KIND.zip" .
ls -l; du -sh .; ls -l "../EscapeTheBlack-$KIND.zip"
