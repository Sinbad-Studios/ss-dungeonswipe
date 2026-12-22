// Loads the web build's game script (index.html) headless in Node, so the Godot port can be checked against it.
// The DOM is a do-nothing proxy and time is a virtual clock: awaits that wait N ms run in the same order as in a
// browser, but instantly. `game.x(code)` evaluates code inside the game's closure (read or assign its variables).
import fs from 'node:fs';
import vm from 'node:vm';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

function domProxy() {
  const target = function () {};
  const p = new Proxy(target, {
    get(_, k) {
      if (k === 'then') return undefined;                          // never look like a promise
      if (k === Symbol.toPrimitive) return () => 0;
      if (k === Symbol.iterator) return function* () {};
      if (k === 'finished') return Promise.resolve();
      if (k === 'length') return 0;
      return p;
    },
    set() { return true; },
    apply() { return p; },
    construct() { return p; },
    has() { return true; },
  });
  return p;
}

export function loadGame() {
  const html = fs.readFileSync(path.join(ROOT, 'index.html'), 'utf8');
  const start = html.lastIndexOf('<script>') + '<script>'.length, end = html.lastIndexOf('</script>');
  let src = html.slice(start, end);
  const tail = src.lastIndexOf('})();');
  src = 'globalThis.__game = ' + src.slice(0, tail) + 'return { x: c => eval(c) };\n' + src.slice(tail);

  // virtual clock
  let now = 0, seq = 0; const timers = [];
  const setTimeout = (fn, ms = 0) => { const t = { at: now + Math.max(0, ms), seq: seq++, fn }; timers.push(t); return t.seq; };
  const clearTimeout = id => { const i = timers.findIndex(t => t.seq === id); if (i >= 0) timers.splice(i, 1); };
  const flushMicro = () => new Promise(r => setImmediate(r));
  async function settle() {          // run every pending timer, in time order, until the game is idle
    for (let guard = 0; guard < 100000; guard++) {
      await flushMicro();
      if (!timers.length) return;
      timers.sort((a, b) => a.at - b.at || a.seq - b.seq);
      const t = timers.shift(); now = t.at; t.fn();
    }
    throw new Error('settle: too many timers');
  }

  const store = new Map();
  const D = domProxy();
  const sandbox = {
    console, Math, JSON, Date, Map, Set, Array, Object, String, Number, Promise, Symbol, Infinity, NaN, isFinite, parseInt, parseFloat, Error, URLSearchParams,
    setTimeout, clearTimeout, setInterval: () => 0, clearInterval: () => {},
    document: D, Image: function () { return D; }, MutationObserver: function () { return { observe() {} }; },
    addEventListener() {}, getComputedStyle: () => D, requestAnimationFrame: () => 0,
    location: { search: '' },
    localStorage: { getItem: k => (store.has(k) ? store.get(k) : null), setItem: (k, v) => store.set(k, String(v)), removeItem: k => store.delete(k) },
  };
  sandbox.window = sandbox; sandbox.globalThis = sandbox;
  vm.createContext(sandbox);
  vm.runInContext(src, sandbox, { filename: 'index.html' });
  const g = sandbox.__game;
  return { x: g.x, settle, store, get now() { return now; } };
}

// JSON with Infinity spelled as null (JSON has no Infinity)
export const toJSON = (v, space) => JSON.stringify(v, (k, x) => (x === Infinity ? null : x), space);
export { ROOT };
