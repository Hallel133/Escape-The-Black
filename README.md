# Escape The Black

A low-poly 3D survival horror game inspired by *Granny*, built with **Godot 4.4** (GDScript).
Runs on PC, web and phones.

Your broken boat washes up on an island where nothing has changed for ages.
A **caveman** lives here: a hunched, primal cannibal who eats anything that moves, breathes or lives.
He wears a horned skull mask with red eyes glowing through it, and carries a spiked bone club.
He hunts by sound and sight.
You have **5 days** to get off the island. Each time he catches you, you lose a day.

Status: **alpha**. The 3D models are built with Blender scripts and the textures with a Python script (see *Art pipeline*). Sounds are synthesized in code.

## Quick start (בעברית)
1. מתקינים את [Godot 4.4](https://godotengine.org/download) (גרסת Standard, לא .NET).
2. פותחים את Godot ← Import ← בוחרים את `project.godot` מהתיקייה הזאת.
3. לוחצים **F5** כדי לשחק.

## Three ways out

| Route | What you need |
|---|---|
| **Boat** (north dock) | Wooden Planks → Hammer (kept) → Fuel Can → pull the starter cord. The engine needs 8 s, it is loud, and you must stay close. |
| **Radio** (east hill) | Car Battery + Copper Wire on the radio, a Signal Booster on top of the antenna tower → transmit SOS → survive until rescue arrives (60 s). |
| **Ritual** (west stone circle) | 3 Strange Crystals in the monolith → begin the ritual (very loud) → stay inside the circle for 30 s. |

Helpers:
* **Rusty Key**: opens the shed.
* **Crowbar**: opens the boarded bunker and nailed crates.
* **Flare Gun**: stuns the caveman for about 20 s. One shot each, and there are two on the island.

Items are placed at random every run. The key and the crowbar are always somewhere in the open.

## The Fate Tree

Somewhere deep in the jungle (a different spot every run) stands one ancient tree with glowing
leaves and fireflies around it. You may pluck **one** leaf per game, and whatever it decides happens:

| Fate | Chance | What happens |
|---|---|---|
| Escape | 10% | A ship's light finds you: special ending. |
| Doom | 15% | He is suddenly right behind you. Eaten. Game over, no matter the day. |
| Vision | 25% | Beams of light over the items you still need, for 75 s. |
| Gift | 25% | The next item you need drops from the branches. |
| Blessing | 15% | He wanders far away, and you get one more day. |
| Curse | 10% | The tree screams: he comes running, and the dark deepens for the day. |

Weights live in `FATES` in `scripts/interact/fate_tree.gd`.

## Intro

A ~30 s cutscene: the broken boat drifts ashore in a storm, you wake up in the wreck, find a
flashlight and step onto the beach. Day 1 starts by the wreck. Any key or tap skips it.

## Controls

| | PC / Web | Phone / tablet |
|---|---|---|
| Move | WASD / arrows | left side: virtual joystick |
| Look | mouse (click to capture) | drag on the right side |
| Use / interact / fire flare | E or left click | USE |
| Drop item (noisy!) | G / Q | DROP |
| Flashlight | F | LIGHT |
| Crouch (quiet, harder to see) | Ctrl / C | CROUCH |
| Run (loud, uses stamina) | Shift | RUN (hold) |
| Pause | Esc / P | II |

Touch controls appear automatically on touch screens.

### Debug mode (Konami code)

Type **↑ ↑ ↓ ↓ ← → ← → B A** (in the menu or in game). On a phone: swipe up, up, down, down,
left, right, left, right, then tap twice. Then press **F1** / **`** (or the **DBG** button) for the panel:
god mode, freeze the caveman, noclip/fly, speed ×3, fullbright, show all items, skip the intro,
give any item, teleport (including the Fate Tree), change the day, finish an escape route,
summon/send away/stun the caveman, and trigger or force any Fate.

## Exporting

Install the export templates once: *Editor → Manage Export Templates → Download*. Presets are in `export_presets.cfg`.

* **Web**: Project → Export → Web, or from the command line:
  `godot --headless --export-release "Web" build/web/index.html`
  Serve the folder over HTTP to play, for example `python3 -m http.server -d build/web`, then open `http://localhost:8000`.
  The preset has threads turned off, so it works on any static host (GitHub Pages, itch.io) without special headers.
* **Windows / Linux**: use the `Windows` / `Linux` presets.
* **Android**: needs the Android SDK and a debug keystore set up in *Editor Settings → Export → Android*. Then use the `Android` preset.
* **iOS**: needs a Mac with Xcode. Add an iOS preset in the editor.

## Tests

```bash
# Headless smoke test: world, forest species, intro skip, Konami/debug, caveman AI, catch → next day,
# god mode, all 3 escapes, all 6 fates, one-leaf rule.
godot --headless --path . --import
godot --headless --path . res://tests/smoke_test.tscn

# Screenshots from fixed viewpoints (needs a display / GPU, or xvfb-run)
godot --path . res://tests/screenshots.tscn -- /tmp/shots          # desktop UI
godot --path . res://tests/screenshots.tscn -- /tmp/shots touch    # phone UI
godot --path . res://tests/intro_shots.tscn -- /tmp/intro          # frames from the intro
```

## Project layout

```
project.godot                 engine config (Compatibility renderer, autoloads, nav cell size)
export_presets.cfg            Web / Windows / Linux / Android
scenes/menu.tscn, main.tscn   tiny scenes; all content is built in code
scripts/autoload/
  game_state.gd               day, difficulty, escape progress, input map
  noise_bus.gd                every noise the caveman can hear
  assets.gd                   loads the .glb models, textures, shared materials
  sfx.gd                      procedural sound effects (no audio files)
scripts/world/
  island.gd                   terrain, landmarks, item spawns, traps, navmesh bake
  forest.gd                   jungle scattering (MultiMesh chunks + trunk colliders)
  lowpoly.gd                  helpers for code-built geometry (walls, boxes)
scripts/player/               first-person controller, touch controls
scripts/enemy/caveman.gd      caveman AI state machine + animations
scripts/interact/             pickups, doors, crates, hiding spots, traps, ladder, escape stations
scripts/ui/                   HUD (prompts, journal, vignette, letterbox, pause, end screens), menu, debug panel
scripts/intro/intro.gd        opening cutscene
scripts/interact/fate_tree.gd the Fate Tree and its six outcomes
scripts/main.gd               game loop: intro, caught → next day, endings
tests/                        smoke test, screenshot tool, model gallery
assets/textures/              generated textures (+ normal maps)
assets/models/                generated .glb models
assets/shaders/               terrain, foliage (wind), water
assets/source/                escape_assets.blend (all models, editable in Blender)
tools/textures/               texture generator (numpy + Pillow)
tools/blender/                Blender scripts that build every model
docs/GAME_DESIGN.md           design doc
```

## Art pipeline

Everything visual is generated, so you can tweak a number and rebuild:

```bash
# 1. Textures -> assets/textures/*.png
python3 tools/textures/make_textures.py

# 2. Models -> assets/models/*.glb and assets/source/escape_assets.blend
blender --background --python tools/blender/build_assets.py
#    (or: pip install bpy && python tools/blender/build_assets.py [vegetation props items caveman])

# 3. Let Godot import, then set texture import flags (VRAM + mipmaps + normal maps)
godot --headless --path . --import
python3 tools/textures/set_import_flags.py
godot --headless --path . --import

# Preview every model and the caveman animations
godot --path . res://tests/gallery.tscn -- /tmp/gallery
```

* Blender materials named `lib_*` (bark, leaves, skin, ...) are swapped at runtime for the shared
  textured materials in `scripts/autoload/assets.gd`. Other materials keep their Blender colours.
* You can also open `assets/source/escape_assets.blend` and edit by hand, then export a model as
  `.glb` into `assets/models/` with the same name. Godot picks it up automatically.
* The caveman's animations are named `idle`, `walk`, `run`, `search`, `stunned` and `attack`
  (exported from Blender as `*-loop` actions, which Godot imports as looping).
* To replace a sound, set `Sfx._streams["name"]` to a loaded `AudioStream`.
