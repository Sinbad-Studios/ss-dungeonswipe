/* One icon style everywhere: swaps emoji in game text for the painted icons before each paint.
   Emoji with no matching art are removed; the words beside them carry the meaning. */
(() => {
'use strict';
const ART = {
  '💎': 'gem', '🔥': 'tile-fire', '❄': 'tile-ice', '⚡': 'tile-storm', '🐍': 'tile-venom', '🌵': 'tile-thorn', '🌿': 'tile-herb', '🪨': 'tile-stone', '🛡': 'tile-aegis',
  '🩸': 'tile-vamp', '💣': 'tile-bomb', '🧪': 'tile-potion', '⚔': 'tile-sword', '🗡': 'tile-sword', '💠': 'tile-mana', '🃏': 'tile-wild', '🔨': 'skin-hammer', '🧰': 'skin-hammer',
  '🥁': 'relic-drum', '⚗': 'relic-alchemist', '❤': 'skin-potion-heart', '💖': 'skin-potion-heart', '🍖': 'skin-potion-apple', '✨': 'skin-potion-tea', '🗺': 'map', '🎁': 'gift',
  '🎒': 'nav-gear', '👝': 'nav-tiles', '🐞': 'world-6', '🏰': 'world-0', '🌋': 'world-2', '🌊': 'world-3', '🍄': 'world-4', '📚': 'world-8', '🌌': 'world-9',
};
const S = p => `<svg class="ico-svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${p}</svg>`;
const SVG = {
  '🔊': S('<path d="M4 9.5v5h4l5 4.500v-14L8 9.500z" fill="currentColor"/><path d="M16.500 9a4.200 4.200 0 0 1 0 6M19 6.500a8 8 0 0 1 0 11"/>'),
  '🔇': S('<path d="M4 9.500v5h4l5 4.500v-14L8 9.500z" fill="currentColor"/><path d="M17 9.500l4.500 5M21.500 9.500l-4.500 5"/>'),
  '🔒': S('<rect x="5" y="11" width="14" height="9" rx="2" fill="currentColor"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>'),
  '📺': S('<rect x="3" y="5" width="18" height="14" rx="3"/><path d="M10 9.500v5l4.500-2.500z" fill="currentColor"/>'),
  '☠': S('<path d="M12 4c-4.500 0-7 2.800-7 6.500 0 2.300 1.200 3.900 2.700 4.700V19h8.600v-3.800c1.500-.8 2.700-2.400 2.700-4.700C19 6.800 16.500 4 12 4z"/><path d="M9.300 11h.1M14.600 11h.1" stroke-width="3.600"/>'),
};
const EMOJI = /(?:[\u{1F300}-\u{1FAFF}]|[⚔⚗⚡❄❤☠✨⚙⏳⌚])\uFE0F?/gu;
const esc = s => s.replace(/&/g, '&amp;').replace(/</g, '&lt;');
const html = s => s.split(new RegExp(`(${EMOJI.source})`, 'gu')).map((part, i) => {
  if (i % 2 === 0) return esc(part);
  const k = part.replace('\uFE0F', '');
  return ART[k] ? `<img class="ico" src="icons/${ART[k]}.webp" alt="" draggable="false">` : SVG[k] || '';
}).join('');
function swap(n) { EMOJI.lastIndex = 0; if (!EMOJI.test(n.data)) return; const e = document.createElement('span'); e.className = 'gt'; e.innerHTML = html(n.data); n.replaceWith(e); }
function scan(root) {
  if (root.nodeType === 3) return swap(root);
  if (root.nodeType !== 1) return;
  const w = document.createTreeWalker(root, NodeFilter.SHOW_TEXT), all = []; while (w.nextNode()) all.push(w.currentNode);
  all.forEach(swap);
}
document.addEventListener('DOMContentLoaded', () => {
  const opt = { childList: true, subtree: true, characterData: true };
  new MutationObserver(ms => ms.forEach(m => { if (m.type === 'characterData') scan(m.target); else m.addedNodes.forEach(scan); })).observe(document.body, opt);
  scan(document.body.querySelector('#app')); scan(document.body.querySelector('#fx'));
});
})();
