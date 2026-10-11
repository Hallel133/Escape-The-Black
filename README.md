# Escape The Black

A low-poly 3D survival horror game inspired by *Granny*, built with **Godot 4.4** (GDScript).
Runs on PC, web and phones.

You wake up in a hut on an island where nothing has changed for ages.
The **Hermit** lives here: a feral cannibal castaway with a bone mask and a rusty machete.
He hunts by sound and sight.
You have **5 days** to get off the island. Each time he catches you, you lose a day.

Status: **alpha**. Everything is built from code: low-poly meshes, synthesized sounds, and the navmesh. There are no asset files.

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
* **Flare Gun**: stuns the Hermit for about 20 s. One shot each, and there are two on the island.

Items are placed at random every run. The key and the crowbar are always somewhere in the open.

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
# Headless smoke test: world build, items, Hermit AI states, catch → next day, all 3 escapes.
godot --headless --path . --import
godot --headless --path . res://tests/smoke_test.tscn

# Screenshots from fixed viewpoints (needs a display / GPU, or xvfb-run)
godot --path . res://tests/screenshots.tscn -- /tmp/shots          # desktop UI
godot --path . res://tests/screenshots.tscn -- /tmp/shots touch    # phone UI
```

## Project layout

```
project.godot                 engine config (Compatibility renderer, autoloads, nav cell size)
export_presets.cfg            Web / Windows / Linux / Android
scenes/menu.tscn, main.tscn   tiny scenes; all content is built in code
scripts/autoload/
  game_state.gd               day, difficulty, escape progress, input map
  noise_bus.gd                every noise the Hermit can hear
  sfx.gd                      procedural sound effects (no audio files)
scripts/world/
  island.gd                   terrain, landmarks, props, item spawns, traps, navmesh bake
  lowpoly.gd                  flat-shaded mesh helpers + Hermit/item models
scripts/player/               first-person controller, touch controls
scripts/enemy/hermit.gd       Hermit AI state machine
scripts/interact/             pickups, doors, crates, hiding spots, traps, ladder, escape stations
scripts/ui/                   HUD (prompts, journal, vignette, pause, end screens), main menu
scripts/main.gd               game loop: intro, caught → next day, endings
tests/                        smoke test + screenshot tool
docs/GAME_DESIGN.md           design doc
```

To replace placeholder art, change the functions in `scripts/world/lowpoly.gd`
(for example `hermit_model()` and `item_model()`) so they instance imported `.glb` scenes.
To replace a sound, set `Sfx._streams["name"]` to a loaded `AudioStream`.
