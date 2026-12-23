// Plays a portal build in Chromium against a stand-in SDK that logs every
// call, and checks the rules both portals review:
//   node tools/portals/check.js crazygames|poki <TEST=1 build dir> <pictures dir> [real]
// `real`: load the portal's own SDK instead (it only shows that it starts).
const { chromium } = require('playwright');
const http = require('http'), fs = require('fs'), path = require('path');
const [kind, dir, out, real] = process.argv.slice(2);
const MIME = { '.html': 'text/html', '.js': 'text/javascript', '.png': 'image/png' };
const FAKE = {
  crazygames: `window.calls=[];const c=(n,a)=>{calls.push(n);console.log('SDK '+n+(a?' '+JSON.stringify(a):''))};
    window.CrazyGames={SDK:{init:async()=>c('init'),game:{settings:{muteAudio:false},addSettingsChangeListener:f=>window.setMute=m=>f({muteAudio:m}),
    inviteParams:null,isInstantMultiplayer:false,addJoinRoomListener(){},loadingStart:()=>c('loadingStart'),loadingStop:()=>c('loadingStop'),
    gameplayStart:()=>c('gameplayStart'),gameplayStop:()=>c('gameplayStop'),happytime:()=>c('happytime'),reportGameCompletedPercentage:p=>c('complete',p),
    updateRoom:p=>c('updateRoom',p),leftRoom:()=>c('leftRoom')},user:{systemInfo:{device:{type:'desktop'}}},
    ad:{hasAdblock:async()=>false,requestAd(t,cb){c('ad:'+t);setTimeout(()=>{cb.adStarted();c('adStarted');setTimeout(()=>{c('adFinished');cb.adFinished()},2500)},300)}}}};`,
  poki: `window.calls=[];const c=n=>{calls.push(n);console.log('SDK '+n)};const ad=(n,r)=>s=>new Promise(ok=>{c(n);setTimeout(()=>{s&&s();c('adStarted');setTimeout(()=>{c('adFinished');ok(r)},2500)},300)});
    window.PokiSDK={init:async()=>c('init'),getDeviceInfo:()=>({category:'desktop'}),gameLoadingFinished:()=>c('gameLoadingFinished'),
    gameplayStart:()=>c('gameplayStart'),gameplayStop:()=>c('gameplayStop'),commercialBreak:ad('ad:midgame'),rewardedBreak:ad('ad:rewarded',true)};`,
};
let bad = 0;
const check = (ok, what) => { console.log((ok ? '  ok   ' : '  FAIL ') + what); if (!ok) bad++; };
(async () => {
  fs.mkdirSync(out, { recursive: true });
  let bytes = 0;
  const server = http.createServer((q, r) => {
    const f = path.join(dir, decodeURIComponent(q.url.split('?')[0].replace(/\/$/, '/index.html')));
    if (!f.startsWith(path.resolve(dir)) || !fs.existsSync(f)) { r.writeHead(404); return r.end(); }
    const b = fs.readFileSync(f); bytes += b.length;
    r.writeHead(200, { 'Content-Type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(b);
  }).listen(0);
  const base = `http://localhost:${server.address().port}/`;
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const page = await (await browser.newContext({ viewport: { width: 800, height: 450 } })).newPage();
  const outside = new Set(), log = [];
  page.on('console', (m) => { log.push(m.text()); if (/SDK |SCRIPT ERROR|portal:|loading done|world built/.test(m.text())) console.log('   ' + m.text().slice(0, 160)); });
  page.on('pageerror', (e) => { if (!/Pointer Lock/i.test(e.message)) { log.push('SCRIPT ERROR ' + e.message); console.log('   pageerror ' + e.message); } });
  await page.route('**/*', (rt) => {
    const u = rt.request().url();
    if (u.startsWith(base) || u.startsWith('blob:') || u.startsWith('data:')) return rt.continue();
    if (/crazygames-sdk-v3\.js|poki-sdk\.js/.test(u) && !real) return rt.fulfill({ contentType: 'text/javascript', body: FAKE[kind] });
    if (!real) outside.add(u);
    return real ? rt.continue() : rt.abort();
  });
  const calls = () => page.evaluate(() => window.calls || []);
  const count = async (n) => (await calls()).filter((c) => c === n).length;
  // Slow machines: keep pressing until the game is ready for it.
  const plays = (n, s) => until(async () => { await page.keyboard.press('KeyW'); return await count('gameplayStart') === n; }, s);
  const until = async (f, s) => { for (let i = 0; i < s * 4; i++) { if (await f()) return true; await page.waitForTimeout(250); } return false; };
  const shot = (n) => page.screenshot({ path: `${out}/${kind}_${n}.png`, timeout: 60000 }).catch(() => {});
  await page.goto(base);
  if (real) {
    await until(async () => log.some((l) => /menu ready/.test(l)), 60);
    await page.waitForTimeout(3000);
    console.log('info: ' + JSON.stringify(await page.evaluate(() => ['mute', 'device', 'reward', 'instant'].map((k) => k + '=' + window.etb.info(k)))));
    for (const what of ['midgame', 'rewarded']) {
      const said = await page.evaluate((w) => new Promise((r) => {
        const t = []; setTimeout(() => r(t.concat('no end in 45 s')), 45000);
        window.etb.listen((e, v) => { t.push(e + '=' + v); if (e === 'ad_over') r(t); }); window.etb.ad(w);
      }), what);
      console.log(what + ': ' + said.join(', '));
      await shot('real_' + what);
    }
    await shot('real_menu'); await browser.close(); server.close(); return;
  }
  const loadedName = kind === 'poki' ? 'gameLoadingFinished' : 'loadingStop';
  check(await until(async () => await count(loadedName) === 1, 60), 'the menu opens and loading is reported');
  console.log(`   downloaded ${(bytes / 1048576).toFixed(1)} MB`);
  check(bytes < 50 * 1048576, 'under 50 MB');
  await page.waitForTimeout(1500); await shot('menu');
  check(await count('gameplayStart') === 0, 'the menu does not count as playing');
  await page.mouse.click(400, kind === 'poki' ? 232 : 208);  // Play
  check(await until(async () => log.some((l) => l.includes('loading done')), 200), 'one click starts the game');
  await page.waitForTimeout(9000);
  check(await count('gameplayStart') === 0, 'playing starts with the first input, not by itself');
  await page.keyboard.press('KeyW');
  check(await until(async () => await count('gameplayStart') === 1, 15), 'first input: gameplayStart');
  await shot('play');
  await page.keyboard.press('KeyP');
  check(await until(async () => await count('gameplayStop') === 1, 10), 'pause: gameplayStop');
  await page.waitForTimeout(800); await shot('pause');
  await page.keyboard.press('KeyP');
  if (kind === 'poki') {
    check(await until(async () => await count('ad:midgame') === 1, 10), 'resuming: commercialBreak');
    await page.waitForTimeout(4000); await page.mouse.click(400, 225);
  }
  await page.waitForTimeout(1500); await page.keyboard.press('KeyW');
  check(await until(async () => await count('gameplayStart') === 2, 10), 'resumed: gameplayStart');
  const before = await count('ad:midgame');
  // window.etbTest exists only in a TEST=1 build.
  await page.evaluate(() => window.etbTest('caught'));
  check(await until(async () => await count('ad:midgame') === before + 1, 25), 'a day lost: one ad break');
  await page.waitForTimeout(4500); await shot('after_ad');
  await page.mouse.click(400, 225); 
  check(await plays(3, 30), 'day 2: playing again');
  await page.evaluate(() => window.etbTest('last_day'));
  await page.waitForTimeout(11000);
  await shot('offer');
  check(await count('ad:rewarded') === 0, 'the reward ad waits for the player to choose it');
  await page.mouse.click(400, 286);
  check(await until(async () => await count('ad:rewarded') === 1, 10), 'chosen: rewarded ad');
  await page.waitForTimeout(4500); await page.mouse.click(400, 225);
  await page.waitForTimeout(1500); await shot('one_more_day');
  check(await plays(4, 30), 'reward given: one more day');
  const all = await calls();
  const g = all.filter((c) => c.startsWith('gameplay'));
  check(g.every((c, i) => i === 0 || c !== g[i - 1]), 'start and stop always alternate');
  let ad = false, inAd = false;
  for (const c of all) { if (c.startsWith('ad:')) ad = true; else if (c === 'adFinished') ad = false; else if (ad && c.startsWith('gameplay')) inAd = true; }
  check(!inAd, 'nothing is reported during an ad');
  check(outside.size === 0, 'no requests to other servers ' + [...outside].join(' '));
  check(!log.some((l) => l.includes('SCRIPT ERROR')), 'no script errors');
  console.log(bad ? 'FAIL' : 'PASS');
  await browser.close(); server.close(); process.exit(bad ? 1 : 0);
})();
