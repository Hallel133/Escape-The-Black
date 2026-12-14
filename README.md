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

## Co-op in the browser
Menu → **Co-op (2 players)** → *Host a game* gives a 6-letter room code (like ABC-123).
Your partner opens the same site in their own browser, goes to Co-op and types the code (any way: ABC-123, abc123...) and presses Enter or Join. The host then presses Start.
The two browsers meet through free public introduction servers (PeerJS and ntfy.sh, both at once)
and then play directly (WebRTC). A browser can't play with the PC version. Some strict networks (school/office) may block
the direct link.
