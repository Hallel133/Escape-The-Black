# Escape The Black — web version (v1.4.1)

This branch holds only the exported web build of the game (Godot 4.4).
The game's source is on the other branches.

## Hosting on Netlify
1. Netlify → **Add new site → Import an existing project → GitHub**, pick this repository.
2. Branch to deploy: **`netlify.app`**.
3. Build command: *(empty)*, publish directory: **`.`** (also set in `netlify.toml`).

Every push to this branch redeploys the site. No special headers are needed (threads are off).

## Playing locally
Browsers block games opened straight from a file, so serve the folder:
`python3 -m http.server`, then open http://localhost:8000.

## The sewer (Easy and Normal)
A map fills in as you walk and `1` takes out the chalk: hold the left mouse button (or drag a finger) to draw on the walls; `M` opens the map.

## Dressing room
Your camper stands at the side of the menu: press **Dressing room** to design them. Your co-op partner sees your look.

## Co-op in the browser
Menu → **Co-op (2 players)** → *Host a game* gives a 6-letter room code (like ABC-123).
Your partner opens the same site in their own browser, goes to Co-op and types the code (any way: ABC-123, abc123...) and presses Enter or Join. The host then presses Start.
The two browsers meet through free public introduction servers (PeerJS and ntfy.sh, both at once)
and then play directly (WebRTC). A browser can't play with the PC version. Some strict networks (school/office) may block
the direct link.

## Relay server (when a VPN or a strict network blocks the direct link)
If the lobby says "Found each other, but couldn't connect directly", the game can go through a
relay instead. Set one up once:
1. Sign up for free at **metered.ca** → *TURN Server* → create an app (pick a name, e.g.
   `escapetheblack`; your app address becomes `escapetheblack.metered.live`).
2. In the app's dashboard, copy its **API key**.
3. On GitHub, open this branch's **`turn.json`** → the pencil (Edit) → fill in:
   `"app": "escapetheblack"` and `"apiKey": "<the key>"` → **Commit changes**.
Netlify redeploys by itself; the game then uses the relay whenever a direct link fails.
(The key is visible to anyone who opens the site's files - that is how browser games use relays.
You can restrict or regenerate it any time in the Metered dashboard.)

