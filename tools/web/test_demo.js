// Drives docs/demo/index.html in headless Chrome with real browser input (Playwright keyboard, mouse, wheel, touch events) and reads the camera back through window.__cam().
// usage: NODE_PATH=... node tools/web/test_demo.js [docs_dir] [--break]     (--break: serve a copy with planted bugs, to show the test can fail)
const { chromium } = require('playwright'), http = require('http'), fs = require('fs'), path = require('path');
const dir = path.resolve(process.argv[2] && !process.argv[2].startsWith('--') ? process.argv[2] : path.join(__dirname, '../../docs'));
const broken = process.argv.includes('--break');
const MIME = { '.html': 'text/html', '.json': 'application/json', '.jpg': 'image/jpeg', '.svg': 'image/svg+xml', '.gz': 'application/gzip' };
const srv = http.createServer((q, r) => {
  let f = path.join(dir, decodeURIComponent(q.url.split('?')[0])); if (fs.statSync(f, { throwIfNoEntry: false })?.isDirectory()) f = path.join(f, 'index.html');
  if (!fs.existsSync(f)) { r.writeHead(404); return r.end(); }
  let b = fs.readFileSync(f);
  if (broken && f.endsWith(path.join('demo', 'index.html'))) b = Buffer.from(b.toString()
    .replace('if (keys.KeyD || keys.ArrowRight) { px -= Math.cos(yaw) * sp * dt;', 'if (keys.KeyD || keys.ArrowRight) { px += Math.cos(yaw) * sp * dt;')
    .replace('keys.ShiftLeft || keys.ShiftRight ? 8 : 1', 'keys.ShiftLeft || keys.ShiftRight ? 3 : 1')
    .replace('if (e.code === "KeyN") toggleNames();', ''));
  r.writeHead(200, { 'content-type': MIME[path.extname(f)] || 'application/octet-stream' }); r.end(b);
});
(async () => {
  await new Promise(r => srv.listen(0, '127.0.0.1', r));
  const url = `http://127.0.0.1:${srv.address().port}/demo/index.html`;
  const b = await chromium.launch({ channel: 'chrome', args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const p = await b.newPage({ viewport: { width: 1280, height: 720 }, hasTouch: true });
  const errs = []; p.on('console', m => m.type() === 'error' && errs.push(m.text())); p.on('pageerror', e => errs.push(e.message));
  await p.goto(url + '?cam=25000,25000,3000,180,-10');
  await p.waitForFunction(() => window.__ready === true, null, { timeout: 60000 });
  const rows = []; let fails = 0;
  const check = (n, ok, d = '') => { rows.push((ok ? 'ok   ' : 'FAIL ') + n + (d ? '  ' + d : '')); if (!ok) fails++; };
  const cam = () => p.evaluate(() => window.__cam());
  // hold the keys until the demo has simulated `ms` of its own time (the frame rate under software GL is low and uneven), so speeds are measured as metres per simulated second
  const hold = async (keys, ms) => { const a = await cam(); for (const k of keys) await p.keyboard.down(k); let c = await cam(); for (let i = 0; i < 400 && c.T - a.T < ms / 1000; i++) { await p.waitForTimeout(25); c = await cam(); } for (const k of keys.slice().reverse()) await p.keyboard.up(k); await p.waitForTimeout(80); return [a, c]; };
  const dist = (a, c) => Math.hypot(c.x - a.x, c.y - a.y), spd = (a, c) => dist(a, c) / Math.max(c.T - a.T, 1e-3);
  check('the page starts in free mode through ?cam= and loads without console errors', (await cam()).mode === 'free' && errs.length === 0, errs.join('; '));
  let [a, c] = await hold(['KeyW'], 500);
  check('W moves forward (north) and down along the pitch, at the base speed', c.y < a.y - 5 && c.alt < a.alt && Math.abs(spd(a, c) / a.speed - Math.cos(a.pitch)) < 0.15, `${spd(a, c).toFixed(0)} m/s (speed ${a.speed.toFixed(0)}), alt ${a.alt.toFixed(0)} -> ${c.alt.toFixed(0)}`);
  [a, c] = await hold(['KeyS'], 500); check('S moves back', c.y > a.y + 5);
  [a, c] = await hold(['KeyD'], 400); check('D strafes east', c.x > a.x + 5);
  [a, c] = await hold(['KeyA'], 400); check('A strafes west', c.x < a.x - 5);
  [a, c] = await hold(['KeyE'], 400); check('E goes up', c.alt > a.alt + 5, `${a.alt.toFixed(0)} -> ${c.alt.toFixed(0)}`);
  [a, c] = await hold(['KeyQ'], 400); check('Q goes down', c.alt < a.alt - 5);
  [a, c] = await hold(['KeyD'], 400); const base = spd(a, c);
  [a, c] = await hold(['ShiftLeft', 'KeyD'], 400); const fast = spd(a, c);
  [a, c] = await hold(['ControlLeft', 'KeyD'], 400); const lud = spd(a, c);
  check('Shift is 8 times faster', Math.abs(fast / base - 8) < 0.8, 'x' + (fast / base).toFixed(1));
  check('Ctrl is 40 times faster', Math.abs(lud / base - 40) < 4, 'x' + (lud / base).toFixed(1));
  await p.mouse.move(640, 360); const s0 = (await cam()).speed;
  for (let i = 0; i < 3; i++) { await p.mouse.wheel(0, -100); await p.waitForTimeout(60); }
  const s1 = (await cam()).speed, notches = Math.log(s1 / s0) / Math.log(1.2); check('wheel up raises the speed by 1.2 a notch (2 or 3 notches land: the browser may merge wheel events)', notches > 1.8 && Math.abs(notches - Math.round(notches)) < 0.1, `${s0.toFixed(0)} -> ${s1.toFixed(0)} = ${notches.toFixed(2)} notches`);
  for (let i = 0; i < 6; i++) { await p.mouse.wheel(0, 100); await p.waitForTimeout(60); }
  check('wheel down lowers it', (await cam()).speed < s1);
  // mouse look needs pointer lock. Headless Chrome refuses the lock itself, so report the lock state of the click honestly and then make the page believe it holds
  // the lock (document.pointerLockElement is the canvas), which tests the mouse handler: the lock request is only the click.
  await p.mouse.click(640, 360); await p.waitForTimeout(300);
  const reqd = await p.evaluate(() => typeof document.getElementById('gl').requestPointerLock === 'function');
  await p.evaluate(() => Object.defineProperty(document, 'pointerLockElement', { get: () => document.getElementById('gl'), configurable: true }));
  const lock = (await cam()).locked && reqd;
  const y0 = (await cam()).yaw; await p.evaluate(() => { for (let i = 0; i < 10; i++) window.dispatchEvent(new MouseEvent('mousemove', { movementX: 20, movementY: 0 })); });
  const y1 = (await cam()).yaw;
  check('with the pointer locked, 200 px of mouse motion turn the camera by 0.5 rad to the right', lock && Math.abs((y0 - y1) - 0.5) < 0.02, `yaw ${y0.toFixed(2)} -> ${y1.toFixed(2)}`);
  const pp0 = (await cam()).pitch; await p.evaluate(() => { for (let i = 0; i < 300; i++) window.dispatchEvent(new MouseEvent('mousemove', { movementX: 0, movementY: -40 })); });
  check('pitch stops short of straight up', (await cam()).pitch <= 1.56 && (await cam()).pitch > pp0);
  const n0 = (await cam()).names; await p.keyboard.press('KeyN'); await p.waitForTimeout(80); const n1 = (await cam()).names; await p.keyboard.press('KeyN'); await p.waitForTimeout(80);
  check('N toggles names and back', n0 !== n1 && (await cam()).names === n0, `${n0} -> ${n1}`);
  await p.keyboard.press('KeyO'); await p.waitForTimeout(150); const o = await cam(); check('O jumps to the overview', o.alt > 30000 && o.pitch < -0.9, `alt ${o.alt.toFixed(0)}`);
  await p.keyboard.press('KeyT'); await p.waitForTimeout(150); check('T starts the auto tour and moves the camera by itself', (await cam()).mode === 'tour');
  const t0 = await cam(); let t1 = t0; for (let i = 0; i < 400 && t1.T - t0.T < 0.7; i++) { await p.waitForTimeout(25); t1 = await cam(); } check('the tour flies without input (over 0.7 s of its own time)', dist(t0, t1) > 20, `${dist(t0, t1).toFixed(0)} m in ${(t1.T - t0.T).toFixed(2)} s`);
  await p.click('#bTour'); check('the button takes control back', (await cam()).mode === 'free');
  await p.click('#bNames'); await p.waitForTimeout(80); check('the Names button toggles', (await cam()).names !== n0); await p.click('#bNames');
  // street names follow their streets: near a city some labels are rotated, none upside down, and the far ones are fainter than the near ones
  await p.goto(url + '?cam=44480,5300,200,150,-25'); await p.waitForFunction(() => window.__ready === true, null, { timeout: 60000 }); await p.waitForTimeout(1200);
  const labs = await p.evaluate(() => [...document.querySelectorAll('.lab')].filter(e => e.style.display === 'block' && /rotate\(/.test(e.style.transform)).map(e => ({ t: e.textContent, a: parseFloat(e.style.transform.match(/rotate\(([-0-9.]+)rad/)[1]), o: parseFloat(e.style.opacity) })));
  check('street names are rotated along their streets (at least 4 near the city)', labs.length >= 4 && labs.some(l => Math.abs(l.a) > 0.15), `${labs.length} rotated, angles ${labs.slice(0, 5).map(l => l.a.toFixed(2)).join(' ')}`);
  check('no street name is upside down or end-on (angle within 1.2 rad)', labs.every(l => Math.abs(l.a) <= 1.2));
  check('street names fade with distance (opacity between 0.05 and 1, not all equal)', labs.every(l => l.o >= 0.05 && l.o <= 1) && new Set(labs.map(l => l.o.toFixed(2))).size > 1, `opacities ${labs.slice(0, 6).map(l => l.o.toFixed(2)).join(' ')}`);
  // touch pads: touchstart on the forward pad moves the camera, touchend stops it
  await p.setViewportSize({ width: 390, height: 800 }); await p.waitForTimeout(200);
  await p.evaluate(() => { document.querySelector('.pad').style.display = 'flex'; });
  const m0 = await cam(); await p.dispatchEvent('#pF', 'touchstart'); for (let i = 0; i < 400 && (await cam()).T - m0.T < 0.4; i++) await p.waitForTimeout(25); await p.dispatchEvent('#pF', 'touchend'); await p.waitForTimeout(100);
  const m1 = await cam(); check('the on-screen forward pad moves the camera (touch)', dist(m0, m1) > 5, `${dist(m0, m1).toFixed(0)} m`);
  const m2 = await cam(); for (let i = 0; i < 400 && (await cam()).T - m2.T < 0.3; i++) await p.waitForTimeout(25); check('and stops on touchend', dist(m2, await cam()) < 2);
  const over = await p.evaluate(() => document.documentElement.scrollWidth > document.documentElement.clientWidth);
  check('no horizontal overflow at 390 px', !over);
  check('no console errors during the whole run', errs.length === 0, errs.join('; '));
  console.log(rows.join('\n')); console.log(`${rows.length} checks, ${fails} failed`);
  await b.close(); srv.close(); process.exit(fails ? 1 : 0);
})().catch(e => { console.error(e); process.exit(2); });
