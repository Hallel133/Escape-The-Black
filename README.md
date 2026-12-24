# Escape The Black

A low-poly 3D survival horror game inspired by *Granny*, built with **Godot 4.4** (GDScript).
Runs on PC, web and phones.

Your broken boat washes up on an island where nothing has changed for ages.
A **caveman** lives here: a hunched, primal cannibal who eats anything that moves, breathes or lives.
He wears a horned skull mask with red eyes glowing through it, and carries a spiked club.
He hunts by sound and sight.
You have **5 days** to get off the island. Each time he catches you, or you collapse, you lose a day.

Version **1.2** adds **co-op for two players** (one hosts, the other joins with a code), falls
that hurt by their height, a caveman with a physical body (a flare drops him as a ragdoll, he climbs
down into the sewer after you), real metal, and survivor characters for the players.

Version **1.3** adds the **dressing room**: design your own camper, and your co-op partner sees them.
Version **1.4** adds a **sewer map** that fills in as you walk and **chalk** to draw on the walls and
floor with (Easy and Normal), and if he catches you on the last day he takes his mask off.
Version **1.5** makes co-op a **party of up to four**, with the island balanced for it, marks where a fallen
player lies (Easy and Normal), and puts a **woman** in the dressing room.
Version **1.4.1** gives the photo face to him alone: campers always keep their own.

Since 1.1 the world is dressed with real, scanned assets: PBR textures and photogrammetry
models from Poly Haven, photographed leaves and grass from ambientCG, and recorded sounds from
OpenGameArt (all CC0, listed in `docs/CREDITS_ASSETS.md`). What isn't scanned (the trees' shapes,
the buildings, the caveman, the boat) is built with Blender scripts and wears the scanned materials.
The narrator is pre-rendered speech. Play goes through a loading screen that builds the island in
steps and compiles the shaders before you get control, so there is no freeze.

On PC the game renders with **Forward+**: volumetric fog (your flashlight beam shows in the mist),
SSAO, screen-space reflections, moon shadows, film grain and a lens that tears into static when he
gets you. The web and phone builds use the Compatibility renderer, the same game with lighter effects.

## Quick start (בעברית)
1. מתקינים את [Godot 4.4](https://godotengine.org/download) (גרסת Standard, לא .NET).
2. פותחים את Godot ← Import ← בוחרים את `project.godot` מהתיקייה הזאת.
3. לוחצים **F5** כדי לשחק.

## Five ways out

Each route is a chain of items, used in order at its station. The journal (top right) shows how far
along each route is and what it needs next.

| Route | Where | Steps |
|---|---|---|
| **Boat** | the wreck you washed up in (south beach) | Wooden Planks → Box of Nails → Hammer (kept) → Spark Plug → Fuel Can → pull the cord. The engine takes 10 s, is loud, and you must stay close. Then you climb in and motor out to sea. |
| **Radio** | radio shack (east hill) | Car Battery → Copper Wire → Radio Fuse, and a Signal Booster on top of the antenna tower → transmit SOS → survive 60 s until the helicopter comes. It lands by the shack and you fly out in it. |
| **Ritual** | stone circle (west) | 3 Strange Crystals → Bone Idol in the monolith → begin the ritual (very loud) → stay inside the circle for 30 s while lights in the sky come closer. The saucer's beam lifts you aboard. |
| **Raft** | west beach | 4 loads of bamboo (cut in the bamboo grove with the Machete, then carry each load over), Rope, Canvas Tarp → push off: you climb aboard and paddle out through the breakers (a bar shows how far). |
| **Lighthouse** | inside the ruined lighthouse (south-west) | Lighthouse Lens → Lamp Oil → light it with the Lighter → keep the flame alive (stay within 14 m) for 50 s until a ship arrives and picks you up from the beach. |

Helpers:
* **Rusty Key**: opens the shed.
* **Crowbar**: opens the boarded bunker and nailed crates.
* **Flare Gun**: fires a burning flare that really flies (with a muzzle flash, a trail of sparks and a
  burst of light where it lands). A hit stuns the caveman for about 20 s. One shot each, and there are
  two on the island.
* **Machete**: cuts bamboo. Taking the poles means putting the machete down.

Every action is animated in first person, and the step only counts when the animation finishes:
you tip the fuel can and pour, swing the hammer three times (each blow drives in more nails), push a
plug or fuse into place, chop bamboo, strike the lighter, take bites of food, pull the starter cord.
If he grabs you halfway, the step is not done.

Items are placed at random every run. The key and the crowbar are always somewhere in the open.
You carry **one** item at a time, unless the Fate Tree gives you a satchel.

## NIGHTMARE

The fourth difficulty. Pitch black: no moon, no sky, no fires, no lamps, no glowing mushrooms. Your
flashlight is the only light, and it eats **batteries** (a bar under the hunger bar): it lasts about
three minutes, browns out and stutters near the end, then dies. Batteries turn up around the island
(more every day); hold them and press Use to change them. He runs faster, hears further, and a flare
only stuns him for 7 s. The island shows what he did to the last people here: blood on wood and
stone, bodies hanging from dead trees, more skulls. And something whispers in the dark.

## The sewer and the other island

Two ways lead down from the main island, both opened with the **crowbar** (loudly):
a rusted grate hidden in a clearing in the jungle, and the loose latrine in the bunker.
Below is an old sewer, forty metres down: a maze of arched wet-brick tunnels with a water channel, a
steel grating walkway, rusted pipes and green fluorescent tubes (some flicker, some are dead), rats,
the dead and their notes. The maze is different every run. The **Sewer Key** lies in its farthest
dead end. If he was onto you, he climbs down after you and hunts you in the tunnels.

A long tunnel runs east under the sea to a shaft up onto **the other island**: small, silent and
dead. The last survivors' camp is there (a torn tent, a cold fire, graves) and a skeleton draped over
the branch of a huge dead tree. The Sewer Key opens the steel box nailed to its trunk; the laptop
inside shows their last log and then the credits, and you play on. He never comes up there, but
something watches you from the tree line. Some of the items you need may be lying there too.

**Map and chalk (Easy and Normal).** Down here a map comes up. It starts empty and shows only the
tunnels you have really walked through, where you are and which way you face. A stick of chalk waits
in its own box on the screen; it never lies on the ground and never leaves the sewer. Drawing is
freehand, on walls and on any dry floor, and every line is on the map too, exactly as you drew it (a
line on a wall is folded out from it). Lines and map stay when you climb out, when you lose a day and,
in co-op, for all of you: the others see a line grow while you draw it. In co-op they are also
saved on every device, so after a dropped connection the host can tick "Same island as last time" in
the lobby and everyone gets them back (the game itself starts again at day 1). A single-player run can't be
continued after leaving it, so there they last as long as the run. Hard and Nightmare have neither.

## Dressing room

Your camper stands at the side of the main menu, with **Dressing room** under them. Choose **Man** or **Woman**, then
change the face (6 shapes each, eyes, eyebrows, nose, mouth, skin), hair, facial hair, hat, glasses, build, clothes, boots and
backpack, with colours; drag to turn, or press **Random**. The look is saved in `user://look.json`.

The face under the Black's mask can be a photo: put a front-facing picture (about 112x144) at
`assets/textures/photo_face.png`. In NIGHTMARE he then walks around without the mask; otherwise he takes
it off if he catches you on the last day. The picture is not in the repository; without it he keeps the
mask on, and under it there is no face at all.

The pieces are built by `tools/blender/camper_parts.py` (all of them are in `assets/source/camper.blend`,
to look at or edit by hand) and listed in `scripts/player/look.gd`.

## Co-op (two to four players)

Main menu → **Co-op (2-4 players)**.
* **Host a game**: your computer runs the game (an ENet server on UDP port 7777, or the next free
  one). The join code appears in the lobby and in the pause menu (Esc), with a *Copy* button:
  * **Same network**: always works on your LAN.
  * **Internet**: shown when your router accepted the automatic port forward (UPnP). If it didn't,
    the menu says so: forward UDP port 7777 to your computer by hand, or both join the same
    ZeroTier / Tailscale network and use the "same network" code.
* **Join**: type the code (or an IP address, `1.2.3.4` or `1.2.3.4:7777`) and wait for the host to
  press Start. A room holds four and closes at Start. Everyone gets the same island and difficulty.
* You see each other as the campers you made in the dressing room, with your torches lighting the dark, and
  hear each other's footsteps. Items, doors, crates, stations, escape progress and the covers of
  the sewer are shared; health and hunger are your own. He hunts whoever he can see.
* **Caught or collapsed**: you go down instead of losing the day. The others have **30 seconds**
  to get to you and help you up (aim at you, Use). If nobody comes in time, or you're all down, the day
  is lost for everyone and you wake up together in his hut.
* **Where are they?** On Easy and Normal a mark with the distance leads to whoever is down (through the
  nearest shaft if they are in the sewer). Within 10 m it goes away: from there you search.
* **Three or four of you**: the island is balanced for the party. He runs a little faster and goes from one
  to the next much faster, hears and sees further and shakes off a flare sooner; there are more noise traps,
  and more food (and Batteries in Nightmare). See `GameState.party()` / `crowd()`.
* The pause menu doesn't stop the game in co-op. If someone leaves, the rest carry on; if the host leaves,
  the game ends for everyone.
* **In the browser** (the web build) co-op works between two to four browsers: host a room, the others
  open the game in their own browser and type the 6-character room code (any way: `ABC-123`,
  `abc123`, `abc-123`...). The browsers meet through free public "introduction" servers, used
  together so one being down or blocked doesn't matter: the PeerJS cloud (`wss://0.peerjs.com`,
  which only relays messages in the official PeerJS format, so the game speaks it) and ntfy.sh
  (ordinary HTTPS port). Then they play directly over WebRTC; the servers are only needed for the
  first seconds. The lobby says which step failed if it can't connect. A browser and a PC can't
  play together (the PC uses its own connection). Some strict networks (school/office, some mobile
  hotspots) may block the direct link.
  To use your own introduction server instead: `python3 tools/signaling/server.py --port 9000` on a
  host with a `wss://` address, and open the game with `?signal=wss://your.host/peerjs`.
  **Relay (for VPNs and strict networks):** when the two browsers can't connect directly, the game
  can go through a TURN relay. It reads the relay from `turn.json` next to the game on the site
  (the `netlify.app` branch): `{"metered": {"app": "yourname", "apiKey": "..."}}` for a free
  Metered.ca account (fresh credentials are fetched when you connect), or `{"iceServers": [...]}`
  written out. Without the file the game uses STUN only, as before. `?relay=1` forces relay-only
  (for testing).

## Health and hunger

Five hearts (quarter-heart steps) and a hunger bar, top left. When you are hurt the lost piece of
the heart drains away and the hearts shake. When he is close, the hearts pulse with your heartbeat,
faster the closer he gets (it starts under 16 m and stops beyond 21 m, so it does not flicker).
* Hunger drains over about 10 minutes (faster when you sprint). Below a quarter your stomach growls,
  and he can hear it. At zero you lose half a heart every 15 s. Above 70 % you slowly heal.
* Falls hurt by their height (measured from the top of the jump to where you land): nothing up to
  2 m, a quarter heart from 3 m, over a heart from 5 m, about three hearts from 7 m, and from more
  than about 10 m (the top of the radio tower) it kills you. Sand softens it a little, landing
  crouched too, water catches you. The harder the fall, the longer you lie there.
* Eat what grows on the island (it grows back every day): **bananas** by banana plants, **coconuts** under
  palms (loud to crack), **berries** on bushes, and **roasted meat** by his campfire, the most filling,
  right outside his hut.
* At zero hearts you collapse: you lose a day and wake up in his hut, weak and hungry.

## The Fate Tree

Somewhere deep in the jungle (a different spot every run) stands one ancient tree with glowing
leaves and fireflies around it. You may pluck **one** leaf per game, and whatever it decides happens:

| Fate | Chance | What happens |
|---|---|---|
| Escape | 8% | A ship's light finds you: special ending. |
| Doom | 15% | He is suddenly right behind you. Eaten. Game over, no matter the day. |
| Vision | 25% | Beams of light over the items you still need, for 75 s. |
| Gift | 22% | The next item you need drops from the branches. |
| Blessing | 15% | He wanders far away, and you get one more day. |
| Curse | 10% | The tree screams: he comes running, the dark deepens for the day, and it burns you (−2 hearts). |
| Satchel | 5% | The rarest leaf: it weaves itself into a satchel, so you can carry a second item. |

Weights live in `FATES` in `scripts/interact/fate_tree.gd`.

## Intro and endings

A narrated cutscene of about 50 s. Your boat, still whole, alone in a storm at sea. Lightning
strikes the mast: a flash, thunder, sparks; the sail catches fire, the top of the mast topples over
the side, planks burst out of the hull and she heels over. Holed, she drifts slowly in to the island
and slams onto the beach. You wake up in the wreck, find a flashlight, step onto the sand and look
back at the hole in the hull and the dry motor: that boat is escape #1. Any key or tap skips it.

Escapes are played out, not just shown. You stay in first person and can look around while the
vehicle really moves with you in it: the boat motors out past the surf, the raft rides the breakers,
the helicopter lands by the radio shack and takes off with you in the doorway, the saucer's beam
lifts you up and carries you away, the fishing boat picks you up from the beach. A small bar shows
how far you have got. Each ride ends with a short shot from outside, then the victory screen.
The Fate Tree's escape, being dragged into the dark, and his campfire when the five days are over
are cutscenes.

## Controls

| | PC / Web | Phone / tablet |
|---|---|---|
| Move | WASD / arrows | left side: virtual joystick |
| Jump | Space | JUMP |
| Look | mouse (click to capture) | drag on the right side |
| Use / interact / eat / fire flare | E or left click | USE |
| Drop item (noisy!) | G / Q | DROP |
| Swap hand and satchel | Tab / X | SWAP (once you have the satchel) |
| Flashlight | F | LIGHT |
| Sewer: chalk out / away (Easy, Normal) | 1 / R | CHALK |
| Sewer: draw with the chalk | hold the left mouse button and move the mouse | drag on the wall (LOOK / DRAW switches to looking around) |
| Sewer: the whole map | M | MAP |
| Crouch (quiet, harder to see) | Ctrl / C | CROUCH |
| Run (loud, uses stamina) | Shift | RUN (hold) |
| Pause | Esc / P | II |

Ladders are climbed with Use; the climb takes a few seconds. Touch controls appear automatically on touch screens.

### Debug mode (Konami code)

Type **↑ ↑ ↓ ↓ ← → ← → B A** (in the menu or in game). On a phone: swipe up, up, down, down,
left, right, left, right, then tap twice. Then press **F1** / **`** (or the **DBG** button) for the panel:
god mode, freeze the caveman, noclip/fly, speed ×3, fullbright, show all items, skip the intro,
give any item, teleport (including the Fate Tree, the raft and the bamboo grove), change the day,
finish any escape route, heal / hurt / starve, get the satchel, summon/send away/stun the caveman,
watch him take off the mask, and trigger or force any Fate.

## Exporting

Install the export templates once: *Editor → Manage Export Templates → Download*. Presets are in `export_presets.cfg`.

* **CrazyGames and Poki**: `GODOT=godot tools/portals/build.sh crazygames|poki <out_dir>` makes the zip to
  upload (about 34 MB). It carries the portal's SDK (`tools/portals/bridge.js`, `scripts/autoload/portal.gd`):
  ads between days, one "watch an ad for one more day" offer per run, playing / not playing events, the portal's
  mute, and on CrazyGames friends' invitations. These builds have no blood, no bodies, no photo and no debug
  panel; a click on Play goes straight into the game. Poki's has no co-op (its pages can't reach other servers).
  `TEST=1` builds are for `tools/portals/check.js`, which plays them in a browser and checks the portals' rules.
* **Web**: Project → Export → Web, or from the command line:
  `godot --headless --export-release "Web" build/web/index.html`
  Serve the folder over HTTP to play, for example `python3 -m http.server -d build/web`, then open `http://localhost:8000`.
  The preset has threads turned off, so it works on any static host (GitHub Pages, itch.io) without special headers.
  The web and Android presets leave out the scanned assets (`assets/pbr`, `assets/models/scan`) to keep
  the download small (~100 MB); the game falls back to its own generated textures and models there.
* **Windows / Linux**: use the `Windows` / `Linux` presets.
* **macOS**: use the `macOS` preset (a zip for Intel and Apple Silicon, signed ad hoc, not notarized: the first time,
  open it, then *System Settings → Privacy & Security → Open Anyway*).
* **Android**: needs the Android SDK and a debug keystore set up in *Editor Settings → Export → Android*. Then use the `Android` preset.
* **iOS**: needs a Mac with Xcode. Add an iOS preset in the editor.

## Tests

```bash
# Headless smoke test: world, forest, items, intro skip, island barrier (no dock), jumping,
# hard landings, solid roofs, fear heartbeat, flare flight, animated actions, Konami/debug,
# caveman AI, catch → next day, god mode, tower ladder climb, all 5 escape routes step by step,
# all 7 fates, satchel, hunger/eating/starving/falls/fainting, narration files, riding every
# escape vehicle (you stay in the seat while it moves), every ending cutscene, the sewer (crowbar
# entrances, the maze joins up, he follows you down), the other island (the key, the box, the
# laptop and credits), rendered sounds and audio buses, NIGHTMARE (darkness, batteries).
godot --headless --path . --import
godot --headless --path . res://tests/smoke_test.tscn
# The sewer map and the chalk (with a display, "-- shots <dir>" takes pictures); HARD has none of it;
# being caught on the last day
godot --headless --path . res://tests/chalk_test.tscn
godot --headless --path . res://tests/chalk_test.tscn -- hard
godot --headless --path . res://tests/last_day_test.tscn
# Whose face the photo is (NIGHTMARE; with a display and a path: a picture)
godot --headless --path . res://tests/black_face_test.tscn
# Co-op end to end: a host and a client game on this machine play through the shared parts
# (codes, same world, moves, items, doors, progress, the caveman, down/revive, a lost day, leaving)
GODOT=godot tools/run_net_test.sh
# Four players (relayed between clients, being caught on a ladder or falling, the mark, leaving)
GODOT=godot tools/run_party_test.sh
# The debug panel's unmasking, and back to the game
godot --headless --path . res://tests/unmask_debug_test.tscn
# Co-op in the browser: Chromium sessions (add 3 or 4 for a bigger party) host and join over WebRTC through a local signaling server
GODOT=godot tools/run_web_coop_test.sh
# The ragdoll on its own, the physical sewer covers, the survivor models and their animations
godot --headless --path . res://tests/ragdoll_test.tscn
godot --headless --path . res://tests/cover_test.tscn
godot --headless --path . res://tests/survivor_shots.tscn

# Pictures (need a display / GPU, or xvfb-run)
godot --path . res://tests/screenshots.tscn -- /tmp/shots [touch] [nightmare] [only=01,15]   # fixed viewpoints
godot --path . res://tests/sewer_shots.tscn -- /tmp/sewer [nightmare]          # the sewer, the other island, the laptop
godot --path . res://tests/jumpscare_shots.tscn -- /tmp/jumpscare              # frames of being caught
godot --path . res://tests/load_profile.tscn [-- staged /tmp/loading.png]      # loading time and hitches
godot --path . res://tests/intro_shots.tscn -- /tmp/intro [seconds ...]      # frames from the intro
godot --path . res://tests/action_shots.tscn -- /tmp/actions                  # hammering, pouring, the flare
godot --path . res://tests/ending_shots.tscn -- /tmp/endings [boat radio ...]  # frames from the endings
godot --path . res://tests/menu_shot.tscn -- /tmp/menu.png                     # the main menu
godot --path . res://tests/gallery.tscn -- /tmp/gallery [caveman]              # models + caveman animations
godot --path . res://tests/model_views.tscn -- /tmp/views ufo,helicopter       # any model from 5 sides
godot --path . res://tests/menu_shot.tscn -- /tmp/dress.png dress:Face          # the dressing room (or lobby, nightmare)
godot --path . res://tests/camper_shots.tscn -- /tmp/camper                    # every face, beard, hat, clothes...
godot --path . res://tests/survivor_shots.tscn -- /tmp/survivors               # both survivors, every animation
godot --path . --fixed-fps 30 res://tests/unmask_shots.tscn -- /tmp/unmask      # him taking off the mask
godot --path . res://tests/body_shots.tscn -- /tmp/body                        # ragdoll, getting up, climbing in
godot --path . res://tests/metal_shots.tscn -- /tmp/metal                      # metals by flashlight
godot --path . res://tests/coop_shots.tscn -- host /tmp/coop                   # co-op, both screens (and:
godot --path . res://tests/coop_shots.tscn -- client /tmp/coop <port>          #  the client, with the host's port)
# On a slow (software) renderer add --fixed-fps 30 so frames land on the same moments.
```

## Project layout

```
project.godot                 engine config (Forward+ on PC, Compatibility on web/phones, autoloads, nav cell size)
export_presets.cfg            Web / Windows / Linux / Android / macOS
scenes/menu.tscn, main.tscn   tiny scenes; all content is built in code
scripts/autoload/
  game_state.gd               day, difficulty, escape routes (ROUTES) and progress, health, hunger, input map
  noise_bus.gd                every noise the caveman can hear
  assets.gd                   loads the .glb models, textures, shared materials, the logo
  sfx.gd                      procedural sound effects + the narrator's lines
scripts/world/
  island.gd                   terrain, landmarks, item spawns, food, traps, navmesh bake
  forest.gd                   jungle scattering (MultiMesh chunks + trunk colliders)
  campfire.gd                 animated campfire (flame shader, sparks, smoke, light, crackle)
  lowpoly.gd                  helpers for code-built geometry (walls, colliders)
  underground.gd              the sewer maze (random every run, own navmesh), shafts up and down
  sewer_marks.gd              the walked tiles and chalk lines: on the wall, over the network, in the save
                              (player/chalk.gd draws them, ui/sewer_map.gd shows them)
  far_island.gd               the other island: terrain, dead camp, skeleton tree, the watcher
  rat.gd                      sewer rats
scripts/player/               first-person controller (jump, falls, riding vehicles), ladder climbing,
                              actions.gd (animated item actions), touch controls, survival (hunger/health)
scripts/fx/flare.gd           the flare gun's projectile
scripts/enemy/caveman.gd      caveman AI state machine + animations
scripts/interact/             pickups, food, doors, crates, hiding spots, traps, ladder, bamboo,
                              the five escape stations, the Fate Tree
scripts/ui/                   HUD (hearts, hunger, battery, journal, lens effects, letterbox, end screens),
                              menu, debug panel, terminal_screen.gd (the laptop's log and the credits)
scripts/intro/                intro.gd (opening cutscene), endings.gd (ending cutscenes)
scripts/main.gd               game loop: intro, caught/fainted → next day, endings
tests/                        smoke test, picture tools
assets/textures/              generated textures (+ normal maps); forest floor from a photo
assets/models/                generated .glb models
assets/ui/                    HUD art cut out of the reference image
assets/audio/voice/           narrator lines (.ogg)
assets/shaders/               terrain, foliage (wind), water, fire
assets/source/                escape_assets.blend (all models, editable in Blender)
tools/textures/               texture generator (numpy + Pillow)
tools/blender/                Blender scripts that build every model
tools/ui/                     slice_ui.py (hearts + hunger bar), extract_logo.py (title lettering)
tools/audio/make_voice.py     narrator (Kokoro TTS)
docs/GAME_DESIGN.md           design doc
```

## Art pipeline

Everything visual is generated, so you can tweak a number and rebuild:

```bash
# 1. Textures -> assets/textures/*.png   (or only some: make_textures.py rope bark)
python3 tools/textures/make_textures.py

# 2. Models -> assets/models/*.glb and assets/source/escape_assets.blend
blender --background --python tools/blender/build_assets.py
#    (or: pip install bpy && python tools/blender/build_assets.py [vegetation props items caveman buildings vehicles])

# 3. HUD art and the title logo, cut out of the reference images
python3 tools/ui/slice_ui.py
python3 tools/ui/extract_logo.py path/to/key_art.webp     # -> assets/ui/logo.png

# 4. Narrator (Kokoro TTS, model files from the kokoro-onnx GitHub releases; needs ffmpeg)
pip install kokoro-onnx soundfile
python3 tools/audio/make_voice.py --model kokoro-v1.0.onnx --voices voices-v1.0.bin [line ids]

# 5. Sounds, ambience and tension music -> assets/audio/sfx/*.ogg (numpy, scipy, soundfile, ffmpeg)
python3 tools/audio/make_sfx.py [ambient sewer jumpscare steps ...]
#    then the recorded CC0 sounds from OpenGameArt on top (pip install py7zr)
python3 tools/audio/fetch_sfx.py

# 5b. Scanned assets (CC0): PBR textures + models from Poly Haven, leaf/grass photos from ambientCG
python3 tools/assets/fetch_assets.py              # -> assets/pbr/, assets/models/scan/ (+ docs/CREDITS_ASSETS.md)
python tools/assets/process_models.py             # (bpy) decimate, shrink textures, one mesh on its origin
python3 tools/textures/photo_atlases.py           # leaves, palm fronds, ferns, grass from the photos
python3 tools/textures/make_textures.py blood_pbr # NIGHTMARE blood over the scanned wood and stone

# 6. Let Godot import, then set texture import flags (VRAM + mipmaps + normal maps)
godot --headless --path . --import
python3 tools/textures/set_import_flags.py
godot --headless --path . --import
```

* Blender materials named `lib_*` (bark, leaves, skin, ...) are swapped at runtime for the shared
  textured materials in `scripts/autoload/assets.gd` (scanned PBR sets from `assets/pbr` when they
  are there). Other materials keep their Blender colours.
* `Assets.SCAN_FOR` swaps scanned models in for game models by name (rocks, stumps, logs, ferns,
  the fire pit, the jerrycan, crowbar, hammer, ...), also inside the forest's MultiMeshes.
  `LowPoly.prop()` places any scan by its Poly Haven id.
* You can also open `assets/source/escape_assets.blend` and edit by hand, then export a model as
  `.glb` into `assets/models/` with the same name. Godot picks it up automatically.
* The caveman's animations are named `idle`, `walk`, `run`, `search`, `stunned`, `attack`, `sniff`,
  `roar`, `lunge` and `grab`
  (exported from Blender as `*-loop` actions, which Godot imports as looping).
* If `assets/ui/logo.png` exists, the menu and the intro show it instead of the text title.
* To replace a sound, set `Sfx._streams["name"]` to a loaded `AudioStream`.
