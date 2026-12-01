# Escape The Black — web version (v1.2)

This branch holds only the exported web build of the game (Godot 4.4, single player).
The game's source is on the other branches.

## Hosting on Netlify
1. Netlify → **Add new site → Import an existing project → GitHub**, pick this repository.
2. Branch to deploy: **`netlify.app`**.
3. Build command: *(empty)*, publish directory: **`.`** (also set in `netlify.toml`).

Every push to this branch redeploys the site. No special headers are needed (threads are off).

## Playing locally
Browsers block games opened straight from a file, so serve the folder:
`python3 -m http.server`, then open http://localhost:8000.

Co-op needs the desktop build; browsers can't open its connection.
