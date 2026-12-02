"""A tiny signaling server for browser co-op, speaking the same protocol as
the public PeerJS server (wss://0.peerjs.com) the game uses by default.

It only introduces two players: it passes OFFER / ANSWER / CANDIDATE
messages between them while their browsers set up a direct WebRTC link,
then they don't need it any more. Run your own if the public one is down:

    pip install websockets
    python3 tools/signaling/server.py --port 9000

and open the game with ?signal=ws://YOUR-HOST:9000/peerjs (from an https
page like Netlify the server needs https too: put it behind a host that
gives it a wss:// address, e.g. Render or Fly.io).

Protocol (PeerJS server):
  connect   /peerjs?key=...&id=<id>&token=<t>   -> {"type": "OPEN"}
            (id already connected                -> {"type": "ID-TAKEN"})
  client    {"type": "HEARTBEAT"}               (keeps the socket alive)
  client    {"type": X, "dst": <id>, "payload": ...}
  server -> the dst peer: {"type": X, "src": <sender id>, "payload": ...}
            (dst not connected: {"type": "EXPIRE", "src": <dst>} to the sender)
"""
import argparse
import asyncio
import json
from urllib.parse import parse_qs, urlparse

import websockets

clients = {}


async def handle(ws):
    path = ws.request.path if hasattr(ws, "request") else ws.path
    q = parse_qs(urlparse(path).query)
    peer_id = (q.get("id") or [""])[0]
    if not peer_id:
        await ws.send(json.dumps({"type": "ERROR", "payload": {"msg": "No id"}}))
        return
    if peer_id in clients:
        await ws.send(json.dumps({"type": "ID-TAKEN", "payload": {"msg": "ID is taken"}}))
        return
    clients[peer_id] = ws
    print("open", peer_id, flush=True)
    await ws.send(json.dumps({"type": "OPEN"}))
    try:
        async for raw in ws:
            try:
                msg = json.loads(raw)
            except ValueError:
                continue
            t = msg.get("type")
            if t == "HEARTBEAT":
                continue
            dst = msg.get("dst")
            out = {"type": t, "src": peer_id, "payload": msg.get("payload")}
            if dst in clients:
                await clients[dst].send(json.dumps(out))
            elif t in ("OFFER", "ANSWER", "CANDIDATE"):
                await ws.send(json.dumps({"type": "EXPIRE", "src": dst, "payload": {"msg": "Could not send message to peer " + str(dst)}}))
    finally:
        clients.pop(peer_id, None)
        print("close", peer_id, flush=True)


async def main(port):
    async with websockets.serve(handle, "0.0.0.0", port):
        print("signaling on port", port, flush=True)
        await asyncio.Future()


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=9000)
    asyncio.run(main(ap.parse_args().port))
