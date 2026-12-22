// Writes godot/data/game_data.json from the web build's data tables, so balance numbers are never hand-copied.
// Re-run after changing index.html:  node tools/extract_data.mjs
import fs from 'node:fs';
import path from 'node:path';
import { loadGame, toJSON, ROOT } from './webgame.mjs';

const g = loadGame();
const get = name => g.x(name);

// HTML in tips and descriptions → Godot RichTextLabel BBCode
const bb = s => typeof s !== 'string' ? s : s
  .replace(/<b[^>]*>/g, '[b]').replace(/<\/b>/g, '[/b]').replace(/<br\s*\/?>/g, '\n').replace(/<[^>]+>/g, '');
const deep = v => Array.isArray(v) ? v.map(deep)
  : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, deep(x)]))
  : bb(v);

const UPGRADES = get('UPGRADES').map(u => ({ ...u, desc: Array.from({ length: u.cost.length + 1 }, (_, l) => u.desc(l)) }));
const SKINS = Object.fromEntries(Object.entries(get('SKINS')).map(([k, s]) => [k, { name: s.name, cost: s.cost, flame: !!s.flame, art: s.svg ? `skin-${k}` : 'tile-sword' }]));

const data = deep({
  MAXL: get('MAXL'), SLIDE: get('SLIDE'), MANA_MAX: get('MANA_MAX'), BOLT_DMG: get('BOLT_DMG'),
  WEAK_X: get('WEAK_X'), RESIST_X: get('RESIST_X'), BAG_SIZE: get('BAG_SIZE'), OH_CAP: get('OH_CAP'),
  SPEND_TIER: get('SPEND_TIER'), SPENT: get('SPENT'),
  GEM_START: get('GEM_START'), FIRST_CLEAR_BONUS: get('FIRST_CLEAR_BONUS'), COST: get('COST'), FREE: get('FREE'),
  AD_GEMS: get('AD_GEMS'), AD_PER_DAY: get('AD_PER_DAY'),
  TYPE: get('TYPE'), EL: get('EL'), OPP: get('OPP'),
  TILE_KINDS: get('TILE_KINDS'), DEFAULT_BAG: get('DEFAULT_BAG'),
  RARITY: get('RARITY'), CHESTS: get('CHESTS'), SLOTNAME: get('SLOTNAME'), GEAR: get('GEAR'),
  WORLDS: get('WORLDS'), RELICS: get('RELICS'),
  ITEM_INFO: get('ITEM_INFO'), MARKET: get('MARKET'), UPGRADES, SKINS, TILE_SKINS: get('TILE_SKINS'), STARTER: get('STARTER'),
});

const out = path.join(ROOT, 'godot/data/game_data.json');
fs.mkdirSync(path.dirname(out), { recursive: true });
fs.writeFileSync(out, toJSON(data, 1) + '\n');
console.log('wrote', path.relative(ROOT, out), (fs.statSync(out).size / 1024).toFixed(1) + ' KiB');
