// Pre-renders the web build's synthesized audio for the Godot port, using the game's own WebAudio code in headless
// Chromium (OfflineAudioContext), so the sounds stay identical:
//   godot/audio/sfx/<name>.wav       short effects, mono 16-bit
//   godot/audio/music/world-<n>.mp3  seamless loops (melody A then B), stereo
// Run: cd tools && npm install && node render_audio.mjs   (uses a Playwright Chromium; set CHROME=/path to override)
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { chromium } from 'playwright-core';
import { Mp3Encoder } from '@breezystack/lamejs';
import { ROOT } from './webgame.mjs';

const SR = 44100;
const OUT_SFX = path.join(ROOT, 'godot/audio/sfx'), OUT_MUS = path.join(ROOT, 'godot/audio/music');
fs.mkdirSync(OUT_SFX, { recursive: true }); fs.mkdirSync(OUT_MUS, { recursive: true });

// [file name, code run inside the game script, seconds]. Tile sounds are rendered at tier 1; Godot pitches them up per tier.
const TONE = (...a) => `tone(${a.join(',')})`;
const SFX = [
  ['swipe', 'sfx.swipe()', .2], ['whoosh', 'sfx.whoosh()', .3],
  ...['sword', 'fire', 'ice', 'storm', 'venom', 'potion', 'mana', 'wild', 'bomb', 'vamp', 'thorn', 'herb', 'aegis', 'stone'].map(t => [`tile-${t}`, `sfx.tile('${t}', 1)`, .8]),
  ['hit', 'sfx.hit(6, 1, null)', .6], ['hit-big', 'sfx.hit(14, 3, null)', .7],
  ...['fire', 'ice', 'storm', 'venom'].map(e => [`hit-${e}`, `sfx.hit(6, 1, '${e}')`, .9]),
  ['clang', 'sfx.clang()', .4], ['heal', 'sfx.heal()', .5], ['coin', 'sfx.coin()', .4], ['roar', 'sfx.roar()', .6],
  ['hurt', 'sfx.hurt()', .5], ['block', 'sfx.block()', .3], ['curse', 'sfx.curse()', .6], ['junk', 'sfx.junk()', .3],
  ['die', 'sfx.die()', .9], ['win', 'sfx.win()', .9], ['lose', 'sfx.lose()', 1.0],
  ['spiked', TONE(900, .05, "'square'", .04, 500), .2], ['ward', TONE(700, .2, "'sine'", .08, 1200), .4],
  ['manaburn', TONE(320, .25, "'sawtooth'", .06, 120), .4], ['undo', TONE(600, .12, "'sine'", .08, 300), .3],
  ['smash', `sfx.junk(); ${TONE(180, .15, "'square'", .1, 60)}`, .4], ['click', TONE(520, .05, "'triangle'", .05), .15],
  ['nope', TONE(160, .15, "'square'", .06), .3],
  ['loot', '[784, 988, 1318, 1568].forEach((f, i) => tone(f, .25, "triangle", .06, null, .1 + i * .07))', .8],
];

function wav(samples, sr, channels) {
  const n = samples[0].length, buf = Buffer.alloc(44 + n * channels * 2);
  buf.write('RIFF', 0); buf.writeUInt32LE(36 + n * channels * 2, 4); buf.write('WAVEfmt ', 8);
  buf.writeUInt32LE(16, 16); buf.writeUInt16LE(1, 20); buf.writeUInt16LE(channels, 22); buf.writeUInt32LE(sr, 24);
  buf.writeUInt32LE(sr * channels * 2, 28); buf.writeUInt16LE(channels * 2, 32); buf.writeUInt16LE(16, 34);
  buf.write('data', 36); buf.writeUInt32LE(n * channels * 2, 40);
  for (let i = 0; i < n; i++) for (let c = 0; c < channels; c++) buf.writeInt16LE(Math.max(-1, Math.min(1, samples[c][i])) * 32767 | 0, 44 + (i * channels + c) * 2);
  return buf;
}
function mp3(l, r, sr, kbps = 112) {
  const enc = new Mp3Encoder(2, sr, kbps), out = [];
  const toI16 = a => Int16Array.from(a, v => Math.max(-1, Math.min(1, v)) * 32767);
  const L = toI16(l), R = toI16(r);
  for (let i = 0; i < L.length; i += 1152) out.push(Buffer.from(enc.encodeBuffer(L.subarray(i, i + 1152), R.subarray(i, i + 1152))));
  out.push(Buffer.from(enc.flush()));
  return Buffer.concat(out);
}
function findChrome() {
  if (process.env.CHROME) return process.env.CHROME;
  const base = path.join(os.homedir(), 'Library/Caches/ms-playwright');
  for (const d of fs.existsSync(base) ? fs.readdirSync(base).sort().reverse() : []) {
    const p = path.join(base, d, 'chrome-headless-shell-mac-arm64/chrome-headless-shell');
    if (d.startsWith('chromium_headless_shell') && fs.existsSync(p)) return p;
    const p2 = path.join(base, d, 'chrome-headless-shell/chrome-headless-shell');
    if (d.startsWith('chromium_headless_shell') && fs.existsSync(p2)) return p2;
  }
  return undefined;   // let playwright find its own
}

// the game's script, patched to expose its closure (x) and the music player internals (M)
const html = fs.readFileSync(path.join(ROOT, 'index.html'), 'utf8');
const s0 = html.lastIndexOf('<script>') + 8, s1 = html.lastIndexOf('</script>');
let src = html.slice(s0, s1);
src = src.replace('  setInterval(tick, 40);', `  setInterval(tick, 40);
  window.__M = { P, playStep, setup: a => setup(a), get chains() { return chains; }, get bus() { return bus; },
    set out(v) { out = v; }, set step(v) { step = v; }, get step() { return step; }, set loop(v) { loop = v; }, reset() { bus = null; chains = []; } };`);
const tail = src.lastIndexOf('})();');
src = src.slice(0, tail) + 'window.__x = c => eval(c);\n' + src.slice(tail);
const page_html = html.slice(0, s0) + src + html.slice(s1).replace(/<script src="https:\/\/play\.sinbadstudios[^<]*<\/script>/g, '');

const browser = await chromium.launch({ executablePath: findChrome(), args: ['--autoplay-policy=no-user-gesture-required'] });
const page = await browser.newPage();
await page.route('**/*', r => {
  const u = new URL(r.request().url());
  if (u.pathname === '/index.html') return r.fulfill({ status: 200, contentType: 'text/html', body: page_html.replace(/<script src="https:\/\/play[^>]*><\/script>/g, '') });
  if (u.hostname === 'local.test') {
    const f = path.join(ROOT, decodeURIComponent(u.pathname));
    return fs.existsSync(f) ? r.fulfill({ status: 200, path: f }) : r.fulfill({ status: 404, body: '' });
  }
  return r.fulfill({ status: 200, contentType: 'text/css', body: '' });     // no network: fonts, shim, splash
});
await page.goto('http://local.test/index.html');
await page.waitForFunction(() => window.__x && window.__M);

for (const [name, code, secs] of SFX) {
  const ch = await page.evaluate(async ([code, secs, SR]) => {
    const ctx = new OfflineAudioContext(1, Math.ceil(SR * secs), SR);
    window.__ctx = ctx;
    window.__x('AC = window.__ctx; muted = false; NB = null;');
    window.__x(code);
    const buf = await ctx.startRendering();
    return Array.from(buf.getChannelData(0));
  }, [code, secs, SR]);
  // trim trailing silence, short fade at the end
  let end = ch.length; while (end > 1 && Math.abs(ch[end - 1]) < 1e-4) end--;
  const out = ch.slice(0, Math.min(ch.length, end + Math.round(SR * .01)));
  const f = Math.min(out.length, Math.round(SR * .005)); for (let i = 0; i < f; i++) out[out.length - 1 - i] *= i / f;
  fs.writeFileSync(path.join(OUT_SFX, `${name}.wav`), wav([out], SR, 1));
}
console.log('sfx', SFX.length);

const worlds = await page.evaluate(() => window.__x('MUSIC.length'));
for (let w = 0; w < worlds; w++) {
  const res = await page.evaluate(async ([w, SR]) => {
    const T = window.__x(`MUSIC[${w}]`), sd = 60 / T.bpm / 4, loopLen = 128 * sd;
    const ctx = new OfflineAudioContext(2, Math.ceil(SR * (loopLen * 4 + 1)), SR);
    window.__ctx = ctx; window.__x('AC = window.__ctx; NB = null;');
    const M = window.__M; M.reset(); M.setup(ctx);
    M.bus.gain.value = .34;
    M.out = M.chains[w];
    for (let loop = 0; loop < 4; loop++) for (let step = 0; step < 128; step++) {
      M.step = step; M.loop = loop;
      M.playStep(T, .05 + (loop * 128 + step) * sd);
    }
    const buf = await ctx.startRendering();
    // keep loops 2 and 3 (A then B): their start already carries the reverb tail of the loop before, so it wraps seamlessly
    const a = Math.round((.05 + 2 * loopLen) * SR), b = Math.round((.05 + 4 * loopLen) * SR);
    const L = buf.getChannelData(0), R = buf.getChannelData(1);
    const l = new Float32Array(b - a), r = new Float32Array(b - a);
    for (let i = 0; i < b - a; i++) { l[i] = L[a + i]; r[i] = R[a + i]; }
    return { l: Array.from(l), r: Array.from(r), secs: (b - a) / SR };
  }, [w, SR]);
  fs.writeFileSync(path.join(OUT_MUS, `world-${w}.mp3`), mp3(res.l, res.r, SR));
  console.log(`music world-${w}: ${res.secs.toFixed(1)} s`);
}
await browser.close();
