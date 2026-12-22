// Records golden test vectors from the web build for the Godot parity tests (godot/tests/golden/*.json).
//   rng.json    hashSeed + rand() sequences
//   moves.json  computeMove on random boards (walls, wilds, junk, diluted tiles)
//   runs.json   seeded fights in every room: the action taken each turn and the full state after it
// Re-run after changing game logic in index.html:  node tools/golden.mjs
import fs from 'node:fs';
import path from 'node:path';
import { loadGame, toJSON, ROOT } from './webgame.mjs';

const OUT = path.join(ROOT, 'godot/tests/golden');
fs.mkdirSync(OUT, { recursive: true });
const write = (f, v) => { fs.writeFileSync(path.join(OUT, f), toJSON(v) + '\n'); console.log('wrote', f, (fs.statSync(path.join(OUT, f)).size / 1024).toFixed(0) + ' KiB'); };

// generator-side PRNG (not the game's): makes the test inputs reproducible
let s0 = 12345;
const R = () => { s0 = (s0 * 1103515245 + 12345) & 0x7fffffff; return s0 / 0x80000000; };
const ri = n => Math.floor(R() * n);

/* ---------- rng ---------- */
{
  const g = loadGame(), out = [];
  for (const s of ['', 'a', 'abc', 'daily-2026-12-22', 'daily-2027-01-01#w3', 'zzzzzz', 'Ünïcödé', 'seed with spaces#w9']) {
    const h = g.x(`hashSeed(${JSON.stringify(s)})`);
    g.x(`RUN = { rng: ${h} }`);
    out.push({ seed: s, hash: h, seq: Array.from({ length: 24 }, () => g.x('rand()')) });
  }
  write('rng.json', out);
}

/* ---------- computeMove ---------- */
{
  const g = loadGame(), out = [];
  const kinds = ['sword', 'sword', 'potion', 'mana', 'fire', 'ice', 'storm', 'venom', 'wild', 'bomb', 'junk', 'aegis', 'thorn', 'herb', 'stone', 'vamp'];
  for (let c = 0; c < 400; c++) {
    const n = [4, 5, 6][ri(3)], walls = [], grid = [];
    for (let i = 0; i < n * n; i++) {
      if (R() < 0.08) { walls[i] = true; grid.push(null); continue; }
      if (R() < 0.45) { grid.push(null); continue; }
      const t = { id: i + 1, t: kinds[ri(kinds.length)], l: 1 + ri(c % 7 === 0 ? 10 : 3) };
      if (R() < 0.15 && t.t !== 'junk') t.d = 1;
      grid.push(t);
    }
    const dir = ['left', 'right', 'up', 'down'][ri(4)];
    g.x(`N = ${n}; WALL = ${JSON.stringify(walls)}; nextId = 1000;`);
    const res = g.x(`computeMove(${JSON.stringify(grid)}, ${JSON.stringify(dir)})`);
    out.push({ n, walls: walls.map(Boolean).concat(Array(n * n - walls.length).fill(false)).slice(0, n * n), grid, dir, res: JSON.parse(JSON.stringify(res)) });
  }
  write('moves.json', out);
}

/* ---------- full fights ---------- */
const RICH_BAG = ['sword1', 'mana1', 'fire1', 'ice1', 'storm1', 'venom1', 'wild1', 'bomb1', 'aegis1', 'potion1'];
const DEF_BAG = ['sword1', 'thorn1', 'herb1', 'stone1', 'vamp1', 'potion1', 'sword2', 'mana2', 'fire2', 'venom2'];
const snap = g => JSON.parse(JSON.stringify(g.x(`({
  grid: F.grid.map(t => t && [t.t, t.l, t.d ? 1 : 0]),
  hp: RUN.hp, maxHp: RUN.maxHp, oh: F.oh, poison: F.poison, burn: F.burn, combo: F.combo, mana: F.mana,
  thorns: F.thorns || 0, stone: F.stone ? [F.stone.amt, F.stone.left] : null, cleanse: F.cleanse || 0,
  e: { hp: F.enemy.hp, cd: F.enemy.cd, atk: F.enemy.atk, ward: F.enemy.ward || 0, burnT: F.enemy.burnT || 0, burnDmg: F.enemy.burnDmg || 0, venom: F.enemy.venom || 0, chill: F.enemy.chill || 0 },
  next: [F.next.t, F.next.l], rng: RUN.rng, over: F.over, swipes: F.swipes, undos: F.undos, smashes: F.smashes, snap: !!F.snap,
  stats: { swipes: RUN.stats.swipes, maxCombo: RUN.stats.maxCombo, biggest: RUN.stats.biggest, dmg: RUN.stats.dmg }
})`)));

async function fight(cfg) {
  const g = loadGame();
  g.x(`gear.drops = new Proxy({}, { get: () => 'gems' }); setGems(99999);`);
  g.x(`bag = ${JSON.stringify(cfg.bag)}; upg = { ...upg, ...${JSON.stringify(cfg.upg || {})} };`);
  if (cfg.gear) g.x(`gear.owned = ${JSON.stringify(cfg.gear)}; gear.equip = { rings: [${JSON.stringify(cfg.gear[0] || null)}, ${JSON.stringify(cfg.gear[1] || null)}], armor: ${JSON.stringify(cfg.gear[2] || null)} };`);
  g.x(`startRun(${JSON.stringify(cfg.seed)}, ${cfg.world})`); await g.settle();
  g.x(`RUN.relics = ${JSON.stringify(cfg.relics || [])}; startFight(${cfg.room})`); await g.settle();
  const steps = [{ act: 'start', s: snap(g) }];
  for (let k = 0; k < cfg.max && !g.x('F.over'); k++) {
    let act;
    if (g.x('F.mana >= MANA_MAX')) act = 'bolt';
    else if (k % 11 === 10 && g.x('!!F.snap && F.undos > 0')) act = 'undo';
    else if (k % 17 === 16 && g.x('!!adjPair()')) act = k % 2 ? 'blades' : 'potions';
    else if (k % 23 === 22 && g.x('F.smashes > 0 && F.grid.some(Boolean)')) act = 'smash:' + g.x('F.grid.findIndex(Boolean)');
    else {
      const dirs = ['left', 'up', 'right', 'down'], o = ri(4);
      act = dirs.map((_, i) => dirs[(o + i) % 4]).find(d => g.x(`computeMove(F.grid, '${d}').moved`)) || 'left';
    }
    if (act === 'bolt') g.x('castBolt()');
    else if (act === 'undo') g.x('undo()');
    else if (act === 'blades') g.x(`buyPair('sword')`);
    else if (act === 'potions') g.x(`buyPair('potion')`);
    else if (act.startsWith('smash:')) g.x(`smashMode = true; smashAt(${act.slice(6)})`);
    else g.x(`doSwipe('${act}')`);
    await g.settle();
    steps.push({ act, s: snap(g) });
  }
  return { ...cfg, steps };
}

{
  const runs = [], W = loadGame().x('WORLDS.map(w => w.rooms.length)');
  for (let w = 0; w < W.length; w++) for (let r = 0; r < W[w]; r++) {
    const v = (w + r) % 3;
    runs.push(await fight({ seed: `gold-${w}-${r}`, world: w, room: r, max: 70,
      bag: v === 0 ? RICH_BAG : v === 1 ? DEF_BAG : ['sword1', 'sword1', 'sword1', 'sword1', 'sword1', 'sword1', 'sword2', 'potion1', 'potion1', 'potion1'] }));
  }
  // gear, relics and upgrades
  runs.push(await fight({ seed: 'gear-a', world: 2, room: 2, max: 70, bag: RICH_BAG, upg: { sharp: 3, vigor: 2, brew: 1, tempo: 2, toolkit: 1 },
    gear: ['emberRing', 'frostRing', 'plate'], relics: ['whetstone', 'alchemist', 'drum', 'dice', 'leech'] }));
  runs.push(await fight({ seed: 'gear-b', world: 5, room: 3, max: 70, bag: DEF_BAG, upg: { sharp: 1, tempo: 3 },
    gear: ['fangRing', 'stormRing', 'dragonscale'], relics: ['spiked', 'hourglass', 'executioner', 'watch', 'hide'] }));
  runs.push(await fight({ seed: 'gear-c', world: 9, room: 4, max: 70, bag: RICH_BAG,
    gear: ['chronoRing', 'emberRing', 'mantisShell'], relics: ['executioner', 'spiked', 'leech'] }));
  for (const [i, w] of [[0, 1], [1, 4], [2, 7]]) runs.push(await fight({ seed: `mana-${i}`, world: w, room: 2, max: 90,
    bag: ['sword1', 'sword1', 'sword1', 'sword2', 'mana1', 'mana1', 'mana1', 'mana2', 'mana2', 'potion1'] }));
  write('runs.json', runs);
  const acts = runs.flatMap(r => r.steps.map(s => s.act.replace(/:.*/, '')));
  console.log('fights', runs.length, 'steps', acts.length, Object.entries(acts.reduce((m, a) => (m[a] = (m[a] || 0) + 1, m), {})).map(e => e.join('=')).join(' '),
    'won', runs.filter(r => r.steps.at(-1).s.e.hp <= 0).length, 'lost', runs.filter(r => r.steps.at(-1).s.over && r.steps.at(-1).s.e.hp > 0).length);
}
