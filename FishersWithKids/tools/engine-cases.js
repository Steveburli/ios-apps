#!/usr/bin/env node
// Writes Tests/FWKKitTests/Resources/engine-cases.json by running the site's own
// code (shared.js, island-open.js, island-kids.js, home.js) on its own data.
//   node tools/engine-cases.js <path to the FishersWithKids site folder>
// Rules the app adds on top of the site (see ENGINE.md) are applied here the
// same way FWKKit applies them: deck size, how far, home by, Never, recent
// picks and the Surprise me mix.
'use strict';
const fs = require('fs'), path = require('path'), vm = require('vm');
const site = process.argv[2];
if (!site) { console.error('Usage: node tools/engine-cases.js <site folder>'); process.exit(1); }
const src = (f) => fs.readFileSync(path.join(site, f), 'utf8');

// Ties break on the name's letters and digits, then the id: the same in Swift.
const key = (n) => n.toLowerCase().replace(/[^\p{L}\p{N} ]/gu, '');
const cmp = (a, b) => (a < b ? -1 : a > b ? 1 : 0);

function element() {
  const store = {};
  return new Proxy(function () {}, {
    get(t, k) {
      if (k in store) return store[k];
      if (k === 'classList') return { add() {}, remove() {}, toggle() {}, contains: () => false };
      if (k === 'style') return { setProperty() {} };
      if (k === Symbol.toPrimitive) return () => '';
      if (k === 'then') return undefined;
      return element();
    },
    set(t, k, v) { store[k] = v; return true; },
    apply() { return element(); }
  });
}

async function boot() {
  const nothing = () => {};
  const window = { matchMedia: () => ({ matches: false, addEventListener: nothing }), addEventListener: nothing };
  const ctx = {
    window, console, URLSearchParams, Intl, Date, Math, JSON, Promise, Object, Array, String, Number, RegExp, isFinite, parseInt,
    document: element(), location: { hostname: 'localhost', search: '', pathname: '/', hash: '' }, history: { replaceState: nothing },
    navigator: {}, sessionStorage: { getItem: () => null }, MutationObserver: function () { return { observe: nothing }; },
    setTimeout: nothing, setInterval: nothing, clearInterval: nothing, requestAnimationFrame: nothing,
    fetch: (u) => {
      const file = path.join(site, u.split('?')[0]);
      return Promise.resolve({ ok: fs.existsSync(file), status: 200, json: async () => JSON.parse(fs.readFileSync(file, 'utf8')), text: async () => fs.readFileSync(file, 'utf8') });
    }
  };
  window.window = window;
  vm.createContext(ctx);
  const run = (code, name) => vm.runInContext(code, ctx, { filename: name });
  run(src('js/config.js'), 'config.js');
  run(src('js/shared.js'), 'shared.js');
  const bySlug = {};
  for (const f of JSON.parse(src('data/places.geojson')).features) bySlug[f.properties.slug] = window.FWK.normalize(f);
  const isl = window.fwkIsland = {
    world: 'fishers', startSearch: '', map: null, state: { places: Object.values(bySlug), bySlug, city: null },
    use: nothing, on: nothing, emit: nothing, refresh: nothing, setOrigin: nothing, filters: () => ({}), viewPadding: () => ({})
  };
  run(src('js/island-open.js'), 'island-open.js');
  run(src('js/island-kids.js'), 'island-kids.js');
  const home = src('js/home.js'), end = home.lastIndexOf('})();');
  run(home.slice(0, end) + 'window.__home = { S: S, score: score, status: status, ageFit: ageFit, napLine: napLine, drive: drive, quick: quick, SEARCHY: SEARCHY, weather: function (w) { weather = w; } };\n' + home.slice(end), 'home.js');
  await isl.open.load();
  await new Promise((r) => setImmediate(r));
  return { window, isl, home: window.__home, kids: window.fwkKids };
}

const FISHERS = { lat: 39.9626, lon: -85.9702 }, CARMEL = { lat: 39.965, lon: -86.146 }, NOBLESVILLE = { lat: 40.0351, lon: -86.0023 };
const C = (name, o) => Object.assign({ name, who: ['t'], what: 'playgrounds', when: 'today', date: '', part: '', where: FISHERS, today: '2026-06-13', minute: 581, badWeather: false, faith: '', free: false, indoors: false, stroller: false, maxDrive: null, homeBy: null, never: [], recent: [] }, o);
const CASES = [
  C('playgrounds, toddler, summer Saturday', {}),
  C('playgrounds, mixed ages', { who: ['t', 'g'] }),
  C('playgrounds, teen', { who: ['n'] }),
  C('playgrounds, no kids picked', { who: [] }),
  C('playgrounds from Carmel', { where: CARMEL }),
  C('splash pads in summer', { what: 'splash-pads', who: ['p'] }),
  C('splash pads in winter are shut', { what: 'splash-pads', today: '2027-01-09' }),
  C('indoor playgrounds, winter', { what: 'indoor-playgrounds', who: ['t', 'p'], today: '2027-01-09' }),
  C('library right now', { what: 'library', when: 'now', who: ['p'], today: '2026-12-30', minute: 660 }),
  C('library right now, late evening', { what: 'library', when: 'now', today: '2026-12-30', minute: 1215 }),
  C('library on MLK Day', { what: 'library', today: '2027-01-18', minute: 600 }),
  C('museum on New Year’s Day', { what: 'museum-history', today: '2027-01-01', minute: 600, who: ['g'] }),
  C('museum this week', { what: 'museum-history', when: 'week', who: ['g', 'w'], today: '2026-12-30' }),
  C('museum this weekend', { what: 'museum-history', when: 'weekend', who: ['p'], today: '2026-12-30' }),
  C('nature walk, Sunday evening, weekend', { what: 'nature-walk', when: 'weekend', today: '2027-01-10', minute: 1140 }),
  C('museum on a date in the morning', { what: 'museum-history', when: 'date', date: '2027-01-16', part: 'am', today: '2026-12-30' }),
  C('eat where they can play, rain', { what: 'eat-where-they-can-play', who: ['p', 'g'], badWeather: true }),
  C('playgrounds, cold day', { badWeather: true, today: '2027-01-09' }),
  C('treat from Noblesville', { what: 'get-a-treat', where: NOBLESVILLE, who: ['g'] }),
  C('swim in winter', { what: 'swim', today: '2027-01-09', who: ['g'] }),
  C('classes are nearest first', { what: 'classes', who: ['p'] }),
  C('worship, Lutheran', { what: 'worship', faith: 'Lutheran', who: ['p'] }),
  C('camping', { what: 'camp', who: ['g'], when: 'week' }),
  C('free only', { what: 'museum-history', free: true, who: ['g'] }),
  C('indoors and stroller', { what: 'library', indoors: true, stroller: true }),
  C('within 15 minutes', { maxDrive: 15 }),
  C('home by nap', { homeBy: 750, who: ['b', 't'] }),
  C('never and recent', { never: ['@0'], recent: ['@1', '@2'] }),
  C('surprise me, summer', { what: 'surprise', who: ['t', 'g'] }),
  C('surprise me, winter rain', { what: 'surprise', who: ['p'], today: '2027-01-09', badWeather: true }),
  C('surprise me, after recent picks', { what: 'surprise', who: ['g'], recent: ['@0', '@1', '@2', '@3'] })
];

async function main() {
  const { window, isl, home, kids } = await boot();
  const out = [];
  await kids.index();
  for (const c of CASES) {
    window.FWK.today = () => c.today;
    isl.open.clock = () => ({ date: c.today, day: new Date(c.today + 'T12:00:00Z').getUTCDay(), min: c.minute });
    const S = home.S;
    S.who = c.who.slice(); S.when = c.when; S.date = c.date; S.part = c.part;
    S.where = { kind: 'city', id: 'x', name: 'x', lat: c.where.lat, lon: c.where.lon };
    home.weather(c.badWeather ? { bad: true, wet: true, temp: 30 } : null);
    const cats = c.what === 'surprise' ? home.quick() : [c.what];
    const seen = new Set(), rows = [];
    for (const cat of cats) {
      S.what = cat;
      for (const p of await kids.places(cat)) {
        if (seen.has(p.id)) continue;
        if (cat === 'worship' && c.faith && !(p.wf && p.wf.o === c.faith)) continue;
        seen.add(p.id);
        rows.push(Object.assign(home.score(p, cat), { cat }));
      }
    }
    const searchy = home.SEARCHY.includes(c.what);
    rows.sort((a, b) => {
      if (a.fit.out !== b.fit.out) return a.fit.out ? 1 : -1;
      if (searchy) return (!b.st.open - !a.st.open) * -1 || (b.fit.rank - a.fit.rank) || (a.m - b.m) || cmp(key(a.p.name), key(b.p.name)) || cmp(a.p.id, b.p.id);
      return (b.st.open - a.st.open) || (b.fit.rank - a.fit.rank) || (b.s - a.s) || (a.m - b.m) || cmp(key(a.p.name), key(b.p.name)) || cmp(a.p.id, b.p.id);
    });
    // "@2" in never/recent means "the third place this request would rank", so cases survive data updates.
    const base = rows.filter((r) => r.st.open && !r.fit.out).map((r) => r.p.id);
    const pick = (list) => list.map((x) => (x[0] === '@' ? base[+x.slice(1)] : x));
    const never = pick(c.never), recent = pick(c.recent);
    const has = (p, t) => (p.tg || []).includes(t);
    let deck = rows.filter((r) => {
      const p = r.p;
      if (!r.st.open || r.fit.out || never.includes(p.id)) return false;
      if ((c.free && !has(p, 'free')) || (c.indoors && !has(p, 'indoors')) || (c.stroller && !has(p, 'stroller'))) return false;
      const m = home.drive(p);
      if (c.maxDrive !== null && (m === null || m > c.maxDrive)) return false;
      const from = c.when === 'now' || c.when === 'today' ? c.minute : 0;
      if (c.homeBy !== null && !searchy && m !== null && c.homeBy - (window.FWK_CONFIG.defaultDoorMinutes + 2 * m + 5 + 60) < from) return false;
      return true;
    });
    deck = deck.filter((r) => !recent.includes(r.p.id)).concat(deck.filter((r) => recent.includes(r.p.id)));
    if (c.what === 'surprise') {
      const mixed = [], count = {};
      while (mixed.length < 12) {
        const last = mixed.slice(-2).map((r) => r.cat);
        const i = deck.findIndex((r) => (count[r.cat] || 0) < 4 && !(last.length === 2 && last[0] === r.cat && last[1] === r.cat));
        if (i < 0) break;
        const [r] = deck.splice(i, 1);
        count[r.cat] = (count[r.cat] || 0) + 1;
        mixed.push(r);
      }
      deck = mixed;
    }
    deck = deck.slice(0, 12);
    out.push(Object.assign({}, c, {
      never, recent,
      expected: deck.map((r) => ({ id: r.p.id, open: r.st.open, status: r.st.text, drive: r.m === 999 ? null : r.m }))
    }));
  }
  const dir = path.join(__dirname, '../Packages/FWKKit/Tests/FWKKitTests/Resources');
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, 'engine-cases.json'), JSON.stringify({ cases: out }, null, 1) + '\n');
  for (const c of out) console.log(String(c.expected.length).padStart(3), c.name, '|', c.expected.slice(0, 2).map((e) => e.id + ' (' + e.status + ', ' + e.drive + ')').join(', '));
}
main().catch((e) => { console.error(e); process.exit(1); });
