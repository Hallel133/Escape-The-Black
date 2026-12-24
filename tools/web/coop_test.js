// Browser co-op end to end: separate Chromium sessions open the web build, one
// hosts room TEST42 and the others join it (page hooks ?coop=host|join; the last
// argument is how many players, 2 to 4),
// through the signaling server given; prints both consoles' "coop:" lines.
// Run with tools/run_web_coop_test.sh.
const { chromium } = require('playwright');
(async () => {
  const [port, sig, out, players = '2'] = process.argv.slice(2);
  const guests = Array.from({ length: Number(players) - 1 }, (_, i) => 'join' + (i || ''));
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--autoplay-policy=no-user-gesture-required'] });
  const logs = { host: [] };
  for (const g of guests) logs[g] = [];
  const open = async (role) => {
    const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 } });
    const page = await ctx.newPage();
    page.on('console', m => { const t = m.text(); if (t.startsWith('coop:') || /error/i.test(t)) logs[role].push(t); });
    page.on('pageerror', e => logs[role].push('pageerror: ' + e.message));
    await page.goto(`http://localhost:${port}/index.html?coop=${role.startsWith('join') ? 'join' : role}&party=${players}&code=TEST42&signal=${encodeURIComponent(sig)}`);
    return page;
  };
  const host = await open('host');
  await host.waitForTimeout(15000);
  const join = await open('join');
  for (const g of guests.slice(1)) await open(g);
  // Until all see each other and the joiners see the caveman (slow machines: up to 280 s).
  const seen = (r, what) => logs[r].some(l => l.includes(what));
  const ready = () => seen('host', 'partner pose') && guests.every(g => seen(g, 'partner pose') && seen(g, 'caveman snapshot'));
  for (let i = 0; i < 280 && !ready(); i++)
    await join.waitForTimeout(1000);
  await join.waitForTimeout(3000);
  await host.screenshot({ path: out + '/web_host.png', timeout: 90000 }).catch(e => console.log('no picture: ' + e.message.split('\n')[0]));
  await join.screenshot({ path: out + '/web_join.png', timeout: 90000 }).catch(e => console.log('no picture: ' + e.message.split('\n')[0]));
  // The host walks forward for a while; the joiner should see it move.
  await host.mouse.click(640, 360);
  await host.keyboard.down('KeyW'); await host.waitForTimeout(2500); await host.keyboard.up('KeyW');
  await join.waitForTimeout(4000);
  await join.screenshot({ path: out + '/web_join_after_walk.png', timeout: 90000 }).catch(e => console.log('no picture: ' + e.message.split('\n')[0]));
  for (const r of ['host', ...guests]) { console.log('== ' + r); console.log(logs[r].filter(l => !l.includes('GPU stall')).slice(-14).join('\n')); }
  await browser.close();
})();
