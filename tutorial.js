/* World 1 is the tutorial. This file holds its fights, the lesson script, the one-time trait cards and the coach
   that runs them. index.html calls DSTutorial.create(api) once and then:
     allow(kind, val)  may the player do this now?  kind: swipe | arm | smash | pair | bolt
     event(kind, val)  something happened, move the lesson on
   A step with `only` accepts just that action. A step without it leaves the player free. */
window.DSTutorial = (() => {
'use strict';
const x = (k, n) => Array(n).fill(k);
/* setup: starting board, one row per string. a sword, p potion, f fire, i ice + tier, b boulder, . empty
   spawns: the first tiles to appear, in order, as [cell, type, tier]; after that the bag takes over */
const STAGES = [
  [ { wi: 0, lesson: 'swipe', hp: 20, atk: 0, cd: Infinity, types: ['attack'], bag: ['sword1'],
      setup: ['. . . .', 'a1 . . a1', '. . . .', '. . . .'], spawns: [[15, 'sword', 2], [4, 'sword', 1], [6, 'sword', 1]] },
    { wi: 1, lesson: 'attack', hp: 32, atk: 4, cd: 4, types: ['attack'], bag: ['sword1'],
      setup: ['a1 . a1 .', '. . . .', '. . a2 .', '. . . .'], spawns: [[6, 'sword', 1], [13, 'sword', 1]] },
    { wi: 3, lesson: 'potion', hp: 34, atk: 5, cd: 4, startHp: 22, bag: [...x('sword1', 6), ...x('potion1', 3)],
      setup: ['. . . .', '. . . .', 'p1 . . p1', '. a1 . .'], spawns: [[0, 'potion', 2], [14, 'sword', 1]] } ],
  [ { wi: 2, lesson: 'weak', hp: 48, atk: 4, cd: 4, bag: [...x('sword1', 4), ...x('fire1', 4), ...x('potion1', 2)],
      setup: ['. . . .', 'f1 . . f1', '. a1 . .', '. . . .'], spawns: [[12, 'fire', 1]] },
    { wi: 1, lesson: 'resist', hp: 48, atk: 5, cd: 4, bag: [...x('sword1', 3), ...x('fire1', 2), ...x('ice1', 3), ...x('potion1', 2)],
      setup: ['f1 . . f1', '. i1 . .', '. . . .', '. i1 . .'], spawns: [[4, 'sword', 1]] },
    { wi: 0, lesson: 'smash', hp: 36, atk: 4, cd: 4, weak: null, bag: [...x('sword1', 7), ...x('potion1', 3)],
      setup: ['. . . .', 'a2 b a2 .', '. . . .', '. p1 . .'] },
    { wi: 3, lesson: 'pairs', hp: 52, atk: 5, cd: 4, startHp: 28, charges: { blades: 1, potions: 1 }, bag: [...x('sword1', 7), ...x('potion1', 3)],
      setup: ['. . . .', '. . . .', '. . . .', 'a1 p1 a1 .'], spawns: [[3, 'sword', 1]] } ],
  [ { wi: 0, lesson: 'relic', hp: 36, atk: 4, cd: 4 },
    { wi: 1, lesson: 'relicuse', hp: 44, atk: 5, cd: 4 },
    { wi: 2, lesson: 'gear', hp: 52, atk: 5, cd: 4 },
    { wi: 3, lesson: 'gearuse', hp: 58, atk: 6, cd: 4 },
    { wi: 4, lesson: 'boss', hp: 84, atk: 6, cd: 4, abilities: ['enrage'] } ],
];
const ORDER = STAGES.flat().map(r => r.lesson);
const FIRST_RELICS = ['whetstone', 'leech', 'drum'];   // all three visibly trigger in the very next fight
const LESSON_GEAR = 'chain';

const sw = d => ({ kind: 'swipe', val: d });
const LESSONS = {
  swipe: [
    { text: '<b>Swipe right.</b> Every tile slides, and two matching swords merge into a hit.', only: sw('right'), tiles: [4, 7] },
    { text: '<b>Swipe down.</b> Two 2s make a 3. Bigger numbers hit harder.', only: sw('down'), tiles: [7, 15] },
    { text: 'Your turn. Match swords with the same number until the ant falls.' } ],
  attack: [
    { text: 'This one fights back. It attacks in <b>4 swipes</b>. <b>Swipe left</b> to hit first.', only: sw('left'), tiles: [0, 2], at: '#intent' },
    { text: 'Every swipe counts down, so make each one hit. <b>Swipe up.</b>', only: sw('up'), tiles: [0, 8], at: '#intent' },
    { text: 'Merge on several swipes in a row to build a <b>combo</b> for extra damage.', until: { ev: 'attacked' } },
    { text: 'That hit cost you <b>4 health</b>, and the countdown starts again. Finish it.', at: '#hBar' } ],
  potion: [
    { text: 'You are hurt. Potions merge like swords, but they <b>heal you</b>. <b>Swipe left.</b>', only: sw('left'), tiles: [8, 11], at: '#hBar' },
    { text: 'Bigger potions heal more. <b>Swipe up.</b>', only: sw('up'), tiles: [0, 8], at: '#hBar' },
    { text: 'Now you choose: swords to win sooner, potions to last longer.' } ],
  weak: [
    { text: 'The beetle is <b>weak to fire</b>. Fire hits it 3 times as hard. <b>Swipe right.</b>', only: sw('right'), tiles: [4, 7], at: '#eTraits' },
    { text: 'You have fire tiles for this fight. Two fires hit hardest. Fire with a sword works too, at less strength.' } ],
  resist: [
    { text: 'The spider <b>resists fire</b>. <b>Swipe right</b> and watch how little it does.', only: sw('right'), tiles: [0, 3], at: '#eTraits' },
    { text: 'Its weakness is <b>ice</b>. <b>Swipe down</b> and compare.', only: sw('down'), tiles: [7, 15], at: '#eTraits' },
    { text: 'Check the icons under the name first, then merge what hurts it most.' } ],
  smash: [
    { text: 'A boulder is in the way, and boulders never merge. Tap <b>Smash</b>.', only: { kind: 'arm' }, at: '#itSmash' },
    { text: 'Now tap the <b>boulder</b>.', only: { kind: 'smash', val: 5 }, tiles: [5], armed: true },
    { text: 'The way is clear. <b>Swipe left.</b>', only: sw('left'), tiles: [4, 6] },
    { text: 'You get one free <b>Smash</b> in every fight. It never uses up a swipe.' } ],
  pairs: [
    { text: 'Tap <b>Blades</b> to drop two strong swords side by side.', only: { kind: 'pair', val: 'sword' }, at: '#itBlades', place: [5, 6] },
    { text: '<b>Swipe left</b> to merge them.', only: sw('left'), tiles: [5, 6] },
    { text: 'You are hurt, so tap <b>Potions</b> for two strong potions.', only: { kind: 'pair', val: 'potion' }, at: '#itPotions', place: [9, 10] },
    { text: '<b>Swipe left</b> to drink them.', only: sw('left'), tiles: [9, 10] },
    { text: 'Those were free. Save them for hard fights once you have more.' } ],
  relic: [ { text: 'Win this fight to earn your first <b>relic</b>.' } ],
  relicuse: [ { text: 'Your relic is up here. It <b>flashes</b> when it works. Tap it to read it.', at: '#relicBar' } ],
  gear: [ { text: 'The beetle is carrying <b>gear</b>. Beat it to borrow it.' } ],
  gearuse: [
    { text: 'This Chainmail takes <b>1 off every hit</b>. Watch the next attack.', at: '#hBar', until: { ev: 'attacked' } },
    { text: 'It hit for 1 less. This one is <b>on loan</b>. Gear you win after the tutorial is yours to keep.', at: '#hBar' } ],
  boss: [ { text: 'Use everything you know. She hits harder each time, so do not wait.' } ],
};
/* the one thing a guided step wants, said again when the player tries something else */
const DO = { arm: () => 'Tap Smash.', smash: () => 'Tap the boulder.', swipe: v => `Swipe ${v}.`, pair: v => `Tap ${v === 'sword' ? 'Blades' : 'Potions'}.` };
const RECAP = {   // shown when a tutorial stage is restarted after this lesson was learned
  swipe: 'Match swords to hit the ant.', attack: 'Win before the countdown wears you down.', potion: 'Merge potions to heal.',
  weak: 'Weak to fire.', resist: 'Weak to ice, resists fire.', smash: 'Smash the boulder to clear the way.', pairs: 'Blades and Potions are free in this fight.',
  relic: 'Win to choose a relic.', relicuse: 'Relics last until the stage ends.', gear: 'Beat the beetle to borrow its armor.', gearuse: 'Armor takes damage off every hit.', boss: 'She hits harder after every attack.',
};
/* one-time cards, also used for tap-to-explain */
const TRAITS = {
  armored:  ['Armored', 'Weak hits bounce off. Merge up to the number shown, or higher, to hurt it. Storm ignores armor.'],
  poison:   ['Poison', 'After it hits, you lose 1 health every swipe. Merge potions to cure it.'],
  curse:    ['Curse', 'Its attack knocks your best attack tile down one number. Use your big tiles before it strikes.'],
  drain:    ['Drain', 'It heals from the damage it deals to you. Extra healing on your health bar soaks hits and stops this.'],
  enrage:   ['Enrage', 'Its attack grows by 1 every time it hits. Finish it quickly.'],
  burn:     ['Burn', 'After it hits, you lose 2 health a swipe for 3 swipes. Merge potions to put it out.'],
  regen:    ['Regrowth', 'It heals a little every swipe. Keep hitting it, or use venom to stop it.'],
  ward:     ['Ward', 'Each attack gives it a shield that soaks your hits. Storm ignores it.'],
  spikes:   ['Spikes', 'Every hit you land costs you 1 health. A few big hits beat many small ones.'],
  summon:   ['Boulders', 'Every third attack drops a boulder on your board. Smash or bomb it.'],
  dodge:    ['Dodge', 'It avoids 1 hit in 5. Storm never misses.'],
  manaburn: ['Mana burn', 'Its attack empties your mana. Cast your bolt before it strikes.'],
  clockwork:['Clockwork', 'It jams your board with gears that vanish after 3 swipes.'],
  ice:      ['Ice blocks', 'Tiles cannot pass. Slide tiles into a block 3 times to break it, or hit it once with fire.'],
  boulder:  ['Boulders', 'They slide but never merge. Smash or bomb them.'],
  clock:    ['Clock blocks', 'They block the way for 3 swipes, then vanish.'],
  pool:     ['Whirlpools', 'Each swipe, a whirlpool swallows the first tile that slides into it. Keep your best tiles away.'],
};
/* the same mechanics in a few words: stays above the board during the first fight that has them */
const SHORT = {
  armored: '<b>Armored:</b> only the number shown, or higher, hurts it.', poison: '<b>Poison</b> drains you every swipe. Merge potions to cure it.',
  curse: '<b>Curse</b> weakens your best attack tile when it strikes.', drain: '<b>Drain:</b> it heals from the damage it deals you.',
  enrage: '<b>Enrage:</b> every attack hits harder. Finish it quickly.', burn: '<b>Burn</b> hurts for 3 swipes. Merge potions to put it out.',
  regen: '<b>Regrowth</b> heals it every swipe. Venom stops it.', ward: '<b>Ward</b> soaks your hits. Storm ignores it.',
  spikes: '<b>Spikes:</b> each hit costs you 1 health. Hit big.', summon: '<b>Boulders</b> drop on every third attack.',
  dodge: '<b>Dodge:</b> it avoids 1 hit in 5. Storm never misses.', manaburn: '<b>Mana burn</b> empties your mana. Cast your bolt first.',
  clockwork: '<b>Clockwork</b> jams your board with gears for 3 swipes.', ice: '<b>Ice blocks</b> break after 3 bumps, or 1 fire hit.',
  boulder: '<b>Boulders</b> slide but never merge. Smash them.', clock: '<b>Clock blocks</b> vanish after 3 swipes.',
  pool: '<b>Whirlpools</b> swallow the first tile that slides in.',
};
const HELP = {
  weak: ['Weakness', 'Hits of this element do 3 times the damage.'],
  resist: ['Resistance', 'Hits of this element do half the damage.'],
  intent: ['Next attack', 'The big number is how many swipes until it attacks. The small one is how much it hits for.'],
  overheal: ['Overheal', 'Healing past full health. It soaks hits before your health does.'],
  boss: ['Boss', 'The last fight of a world.'],
  poisoned: ['Poisoned or burning', 'You lose health every swipe. Merge potions to cure it.'],
  defence: ['Protection', 'Active effects from your defensive tiles.'],
};

function create(api) {
  const { $, store, hint } = api, KEY = 'dswipe_tut';
  let tut; try { tut = JSON.parse(store.get(KEY) || 'null'); } catch (e) { tut = null; }
  const save = () => store.set(KEY, JSON.stringify(tut));
  if (!tut || !Array.isArray(tut.done)) {
    const old = api.hasProgress();       // played before the tutorial existed: nothing is forced or locked
    tut = { v: 1, done: old ? ORDER.slice() : [], traits: old ? api.metTraits() : [], open: old };
    save();
  }
  if (!Array.isArray(tut.traits)) tut.traits = [];
  let steps = null, i = 0, count = 0, lesson = null, modal = false, idle = 0, tipTimer = 0, offTimer = 0;
  const hand = $('#coachHand');
  const step = () => steps && steps[i];
  const learned = l => tut.done.includes(l);
  const active = () => !learned('boss');
  const clearMarks = () => { document.querySelectorAll('.coach-ring').forEach(e => e.classList.remove('coach-ring')); hand.className = 'hidden'; clearTimeout(idle); clearTimeout(offTimer); };
  function showHand(dir) { hand.className = 'go-' + dir; }
  function show() {
    clearMarks();
    const s = step(); if (!s) return;
    hint(s.text, true);
    if (s.at) $(s.at)?.classList.add('coach-ring');
    for (const c of s.tiles || []) api.tileAt(c)?.classList.add('coach-ring');
    if (s.only?.kind === 'swipe') showHand(s.only.val); else armIdle();
  }
  function armIdle() {                   // free play: after 6 quiet seconds show a useful swipe
    clearTimeout(idle);
    if (!active() || !api.inWorld1()) return;
    idle = setTimeout(() => { if (step()?.only || modal || !api.ready()) return armIdle(); const d = api.bestDir(); if (d) showHand(d); }, 6000);
  }
  function offScript(o) {                // wrong move in a guided step: nothing happens on the board, say why, then bring the lesson text back
    hint(`Follow along for now. You can experiment soon. <b>${DO[o.kind](o.val)}</b>`, true); api.nudge();
    clearTimeout(offTimer); offTimer = setTimeout(show, 4000);
  }
  function advance() { i++; count = 0; show(); }
  return {
    ORDER, FIRST_RELICS, LESSON_GEAR, learned, active,
    get state() { return { lesson, i, step: step(), tut }; },
    /* has this lesson been reached? decides which controls are on screen */
    reached: (l, room) => learned(l) || !room?.lesson || ORDER.indexOf(room.lesson) >= ORDER.indexOf(l),
    shopOpen: () => tut.open || api.stage2Done(),
    start(room, seen = []) {
      lesson = room.lesson || null; i = 0; count = 0;
      steps = lesson && !learned(lesson) ? LESSONS[lesson] : null;
      if (steps) show(); else {
        const fresh = seen.filter(k => SHORT[k] && !tut.traits.includes(k)).slice(0, 2);     // two lines at most
        clearMarks(); hint(fresh.map(k => SHORT[k]).join('<br>') || active() && RECAP[lesson] || ''); armIdle();
      }
    },
    stop() { steps = null; lesson = null; modal = false; clearMarks(); },
    allow(kind, val) {
      if (modal) return false;
      const o = step()?.only;
      if (!o || (o.kind === kind && (o.val == null || o.val === val))) { hand.className = 'hidden'; clearTimeout(offTimer); return true; }
      offScript(o); return false;
    },
    event(kind, val) {
      const s = step();
      if (s?.armed && kind === 'disarm') { i--; show(); return; }   // smash was cancelled (pause menu): ask for it again
      const u = s && (s.until || (s.only && { ev: s.only.kind }));
      if (u && u.ev === kind) { advance(); return; }
      if (kind === 'swipe') { if (s && !s.only) armIdle(); else if (!s) armIdle(); }
    },
    place: type => { const s = step(); return s?.only?.kind === 'pair' && s.only.val === type ? s.place : null; },
    finish(l) { if (l && !learned(l)) { tut.done.push(l); save(); } steps = null; clearMarks(); },
    skip() { tut.done = ORDER.slice(); tut.open = true; save(); steps = null; clearMarks(); hint(''); },
    replay() { tut.done = []; save(); },
    /* cards for anything this fight introduces; resolves when the player has read them */
    intro(keys) {
      const fresh = [...new Set(keys)].filter(k => TRAITS[k] && !tut.traits.includes(k));
      if (!fresh.length) return Promise.resolve();
      return new Promise(done => {
        modal = true; const o = $('#traitCard');
        o.innerHTML = `<h2>New here</h2>${fresh.map(k => `<div class="tcard"><b>${TRAITS[k][0]}</b><span>${TRAITS[k][1]}</span></div>`).join('')}<button class="btn" id="tOk">GOT IT</button>`;
        o.classList.remove('hidden');
        $('#tOk').onclick = () => { o.classList.add('hidden'); modal = false; tut.traits.push(...fresh); save(); done(); };
      });
    },
    explain(el, key) {
      const D = TRAITS[key] || HELP[key] || api.tileHelp(key); if (!D) return;
      const tip = $('#helpTip'), app = $('#app').getBoundingClientRect(), r = el.getBoundingClientRect();
      tip.innerHTML = `<b>${D[0]}</b>${D[1]}`; tip.classList.remove('hidden');
      const w = tip.offsetWidth, below = r.bottom - app.top + 8;
      tip.style.left = Math.max(10, Math.min(app.width - w - 10, r.left - app.left + r.width / 2 - w / 2)) + 'px';
      tip.style.top = (below + tip.offsetHeight > app.height ? r.top - app.top - tip.offsetHeight - 8 : below) + 'px';
      clearTimeout(tipTimer); tipTimer = setTimeout(() => tip.classList.add('hidden'), 4500);
    },
    hideTip() { $('#helpTip').classList.add('hidden'); },
  };
}
return { STAGES, LESSONS, TRAITS, create };
})();
