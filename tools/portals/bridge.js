// Escape The Black on a game portal: one small object (window.etb) for the
// game's Portal autoload, over the CrazyGames or the Poki SDK. It must never
// stop the game: no SDK, an ad blocker or an error all mean "play on".
// Also unpacks the game's two big files, which are stored compressed.
window.etb = (() => {
  const KIND = '@KIND@';
  const cg = () => window.CrazyGames && window.CrazyGames.SDK;
  const poki = () => window.PokiSDK;
  const info = { mute: '0', invite: '', instant: '0', device: '', reward: '0' };
  let hear = null, ok = false, adOpen = false;
  const tell = (event, value) => { if (hear) hear(event, value === undefined ? '' : String(value)); };
  const safe = (f) => { try { return f(); } catch (e) { console.warn('portal:', e && e.message ? e.message : e); } };

  const room = (p) => (p && typeof p.room === 'string' && /^[A-Za-z0-9-]{6,7}$/.test(p.room)) ? p.room : '';

  async function start() {
    // (The CrazyGames SDK adds things to the page's body.)
    if (!document.body) await new Promise((r) => document.addEventListener('DOMContentLoaded', r, { once: true }));
    if (KIND === 'crazygames') {
      if (!cg()) return;
      await cg().init();
      ok = true;
      const g = cg().game;
      safe(() => { info.mute = g.settings.muteAudio ? '1' : '0'; });
      safe(() => g.addSettingsChangeListener((s) => { info.mute = s.muteAudio ? '1' : '0'; tell('mute', info.mute); }));
      safe(() => { info.invite = room(g.inviteParams); });
      safe(() => { info.instant = g.isInstantMultiplayer ? '1' : '0'; });
      safe(() => g.addJoinRoomListener((p) => { const r = room(p); if (r) tell('join', r); }));
      safe(() => { info.device = cg().user.systemInfo.device.type || ''; });
      safe(() => g.loadingStart());
      info.reward = '1';
      safe(() => cg().ad.hasAdblock().then((b) => { if (b) info.reward = '0'; }).catch(() => {}));
    } else {
      if (!poki()) return;
      safe(() => { info.device = poki().getDeviceInfo().category || ''; });
      await poki().init();
      ok = true;
      info.reward = '1';
    }
  }
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  const ready = Promise.race([start().catch((e) => console.warn('portal:', e && e.message ? e.message : e)), wait(4000)]);

  // index.wasm and index.pck are stored gzipped as index.*.bin; the engine
  // starts only once the SDK has had its chance.
  const realFetch = window.fetch.bind(window);
  window.fetch = async (what, opts) => {
    const url = typeof what === 'string' ? what : (what && what.url) || '';
    const m = /(?:^|\/)index\.(wasm|pck)$/.exec(url.split('?')[0]);
    if (!m) return realFetch(what, opts);
    const r = await realFetch('index.' + m[1] + '.bin', opts);
    if (!r.ok) return r;
    await ready;
    return new Response(r.body.pipeThrough(new DecompressionStream('gzip')), {
      status: 200, headers: { 'Content-Type': m[1] === 'wasm' ? 'application/wasm' : 'application/octet-stream' } });
  };

  // The portal's page around the game must not scroll or open menus.
  window.addEventListener('wheel', (e) => e.preventDefault(), { passive: false });
  window.addEventListener('keydown', (e) => { if (['ArrowUp', 'ArrowDown', ' ', 'Tab'].includes(e.key)) e.preventDefault(); });
  document.addEventListener('contextmenu', (e) => e.preventDefault());

  const over = (shown) => { if (adOpen) { adOpen = false; tell('ad_over', shown ? '1' : '0'); } };
  return {
    listen(cb) { hear = cb; },
    info(key) { return info[key] || ''; },
    loaded() { if (ok) safe(() => KIND === 'poki' ? poki().gameLoadingFinished() : cg().game.loadingStop()); },
    playing(on) {
      if (!ok) return;
      safe(() => KIND === 'poki' ? (on ? poki().gameplayStart() : poki().gameplayStop())
        : (on ? cg().game.gameplayStart() : cg().game.gameplayStop()));
    },
    won() {
      if (ok && KIND === 'crazygames') { safe(() => cg().game.happytime()); safe(() => cg().game.reportGameCompletedPercentage(100)); }
    },
    room(code, open) {
      if (!ok || KIND !== 'crazygames') return;
      safe(() => code ? cg().game.updateRoom({ roomId: code, isJoinable: !!open, inviteParams: { room: code } }) : cg().game.leftRoom());
    },
    ad(what) {
      adOpen = true;
      const done = (shown) => setTimeout(() => over(shown), 0);
      if (!ok) return done(false);
      const started = () => { if (adOpen) tell('ad_started'); };
      try {
        if (KIND === 'poki') {
          const p = what === 'rewarded' ? poki().rewardedBreak(started) : poki().commercialBreak(started);
          p.then((r) => done(what === 'rewarded' ? r === true : true)).catch(() => done(false));
        } else {
          cg().ad.requestAd(what, { adStarted: started, adFinished: () => done(true),
            adError: (e) => {
              if (e && /adblock|adsDisabled/.test(String(e.code))) info.reward = '0';
              done(false);
            } });
        }
      } catch (e) { console.warn('portal:', e); done(false); }
    },
  };
})();
