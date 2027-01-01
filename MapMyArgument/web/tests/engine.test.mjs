// Tests for the scoring engine. Run from the repo root:
//   node --test MapMyArgument/web/tests/
import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";
import zlib from "node:zlib";

const require = createRequire(import.meta.url);
const here = dirname(fileURLToPath(import.meta.url));
const M = require(join(here, "../js/engine.js"));
const C = require(join(here, "../js/catalog.js"));
const D = require(join(here, "../js/deflate.js"));
const Move = require(join(here, "../js/move.js"));
const cases = JSON.parse(readFileSync(join(here, "../../Packages/ArgumentKit/Tests/ArgumentKitTests/Fixtures/engine-cases.json"), "utf8"));

const close = (a, b, msg) => assert.ok(Math.abs(a - b) < 1e-6, `${msg}: ${a} vs ${b}`);

const claim = (id, extra) => ({
  id, parent: null, text: id, importance: 3, confidence: 60, familiarity: 3, cloud: false, votes: 0,
  sources: [], counters: [], disputedBy: [], ...extra,
});
const src = (id, kind, extra) => ({ id, title: id, url: "", kind, lean: "neutral", ...extra });
const map = (claims, trust) => M.normalize({ topic: "t", thesis: "t", trust: trust || {}, claims });

test("the shared cases still match the engine (rerun tools/make-fixtures.mjs after a deliberate change)", () => {
  for (const c of cases.maps) {
    const e = M.evaluateIn(c.map, c.world);
    const x = c.expect.evaluate;
    close(e.score, x.score, c.name + " score");
    assert.equal(e.grade, x.grade, c.name);
    close(e.lean, x.lean, c.name + " lean");
    assert.deepEqual(e.flags, x.flags, c.name);
    for (const [id, r] of Object.entries(x.claims)) {
      close(e.claims[id].strength, r.strength, `${c.name}/${id} strength`);
      assert.equal(e.claims[id].status, r.status, `${c.name}/${id}`);
    }
    for (const p of M.PERSPECTIVES) {
      const o = M.combat(c.map, p.id, c.world);
      close(o.after, c.expect.combat[p.id].after, `${c.name} vs ${p.id}`);
      assert.deepEqual([...o.fallen].sort(), c.expect.combat[p.id].fallen);
    }
  }
});

test("more independent sources make a claim stronger, up to three (IXI)", () => {
  const m = map([
    claim("one", { sources: [src("a", "study")] }),
    claim("two", { sources: [src("a", "study"), src("b", "study")] }),
    claim("three", { sources: [src("a", "study"), src("b", "study"), src("c", "study")] }),
    claim("four", { sources: [src("a", "study"), src("b", "study"), src("c", "study"), src("d", "study")] }),
  ], { study: "trust" });
  const r = M.evaluate(m).claims;
  assert.equal(r.one.tier, "I");
  assert.equal(r.two.tier, "II");
  assert.equal(r.three.tier, "IXI");
  assert.ok(r.one.strength < r.two.strength && r.two.strength < r.three.strength);
  close(r.three.strength, r.four.strength, "a fourth source adds nothing");
});

test("sources with the same title count once", () => {
  const m = map([claim("c", { sources: [src("a", "study", { title: "Report" }), src("b", "study", { title: "report " })] })]);
  assert.equal(M.evaluate(m).claims.c.tier, "I");
});

test("distrusted sources hold nothing up", () => {
  const m = map([claim("c", { sources: [src("a", "social")] })], { social: "distrust" });
  const r = M.evaluate(m).claims.c;
  assert.equal(r.strength, 0);
  assert.ok(r.unsupported);
});

test("being sure without knowing much brings termites", () => {
  const solid = map([claim("c", { confidence: 90, familiarity: 4, sources: [src("a", "study")] })]);
  const hollow = map([claim("c", { confidence: 90, familiarity: 1, sources: [src("a", "study")] })]);
  const a = M.evaluate(solid).claims.c, b = M.evaluate(hollow).claims.c;
  assert.ok(b.termites && !a.termites);
  close(b.strength, a.strength * M.K.termiteFactor, "termites eat 30%");
  assert.equal(M.knowledgeReport(hollow)[0].verdict, "termites");
});

test("more important claims have more weight to carry", () => {
  const light = map([claim("c", { importance: 1, sources: [src("a", "study")] })]);
  const heavy = map([claim("c", { importance: 5, sources: [src("a", "study")] })]);
  assert.ok(M.evaluate(light).claims.c.stability > M.evaluate(heavy).claims.c.stability);
});

test("a sub-claim holds its parent up; once it falls it doesn't", () => {
  const m = map([
    claim("top", {}),
    claim("under", { parent: "top", importance: 5, confidence: 100, sources: [src("a", "study"), src("b", "study"), src("c", "study")] }),
  ], { study: "trust" });
  const r = M.evaluate(m).claims;
  assert.ok(r.top.strength > 0);
  const knocked = M.evaluate(m, { removed: ["under"], fall: true }).claims;
  assert.equal(knocked.top.fallen, true);
});

test("the wind blows belief clouds away", () => {
  const m = map([claim("c", { cloud: true, importance: 5 }), claim("d", { sources: [src("a", "study"), src("b", "study")] })], { study: "trust" });
  const w = M.windTest(m);
  assert.deepEqual(w.fallen, ["c"]);
  assert.deepEqual(w.blownAway, ["c"]);
  assert.ok(w.after < w.before);
});

test("an earthquake collapses termite-eaten claims", () => {
  const m = map([claim("c", { confidence: 95, familiarity: 1, sources: [src("a", "study"), src("b", "study"), src("c", "study")] })], { study: "trust" });
  assert.deepEqual(M.earthquakeTest(m).fallen, ["c"]);
});

test("an opponent throws out the sources it doesn't trust and the premises it rejects", () => {
  const m = map([
    claim("c", { sources: [src("a", "news", { lean: "left" }), src("b", "news", { lean: "right" })] }),
    claim("d", { disputedBy: ["conservative"], sources: [src("e", "study")] }),
  ], { news: "trust", study: "trust" });
  const o = M.combat(m, "conservative");
  assert.deepEqual(o.steps[0].items, [{ claim: "c", source: "a" }]);
  assert.deepEqual(o.steps[1].items, ["d"]);
  assert.ok(o.fallen.includes("d"));
  const lines = M.combatLines(m, o);
  assert.ok(lines.some((l) => l.text.includes("left-leaning")));
});

test("the skeptic won't accept a single source", () => {
  const m = map([claim("c", { sources: [src("a", "study")] })], { study: "trust" });
  const o = M.combat(m, "skeptic");
  assert.equal(o.result.claims.c.sourceCount, 0);
});

test("an empty map is an empty lot, not a toppled tower", () => {
  const e = M.evaluate(map([]));
  assert.equal(e.grade, "empty");
  assert.equal(e.toppled, false);
});

test("a claim that names itself as its parent is treated as a top-level claim", () => {
  const e = M.evaluate(map([claim("c", { parent: "c" })]));
  assert.equal(e.claims.c.depth, 0);
});

test("comparing a friend's rating starts with the disagreements at the foundations", () => {
  const cmp = M.compare(C.EXAMPLE, C.EXAMPLE_FRIEND);
  assert.equal(cmp.disagreeCount, 3);
  assert.deepEqual(cmp.onlyTheirs, ["sam-renew"]);
  const deep = M.normalize({ claims: [claim("top"), claim("base", { parent: "top", confidence: 90 })] });
  const other = M.normalize({ claims: [claim("top", { confidence: 10 }), claim("base", { parent: "top", confidence: 10 })] });
  assert.deepEqual(M.compare(deep, other).queue.map((i) => i.mine), ["base", "top"]);
});

test("independent maps match claims by wording", () => {
  close(M.similarity("Commuting wastes hours every week", "Commuting wastes many hours every week"), 5 / 6, "jaccard");
  assert.equal(M.similarity("", "x"), 0);
});

/** A map as a friend gets it: source and counter ids and the owner's own bookkeeping aren't sent. */
function asSent(m) {
  return { ...m, counted: [], created: "", updated: "", trust: Object.fromEntries(Object.entries(m.trust).filter(([, t]) => t !== "unfamiliar")),
    claims: m.claims.map((c) => ({ ...c, sources: c.sources.map((s) => ({ ...s, id: "" })), counters: c.counters.map((x) => ({ ...x, id: "" })) })) };
}

test("a friend's objections line up with the claims they're about", () => {
  const mine = M.normalize({ id: "m", claims: [
    { id: "a", text: "A", counters: [{ text: "Already there" }] }, { id: "b", text: "B" }, { id: "c", text: "C" },
  ] });
  const rating = M.decodeMap(M.encodeMap({ id: "r", basedOn: "m", claims: [
    { id: "b", text: "B", counters: [{ text: " One story isn't a trend. " }] },
    { id: "a", text: "A", counters: [{ text: "already there" }] },
    { id: "c", text: "C", counters: [{ text: "  " }] },
    { id: "own", text: "Mine", counters: [{ text: "Not about your map" }] },
  ] }));
  assert.deepEqual(M.objections(mine, rating), [
    { claim: "a", text: "already there", known: true }, { claim: "b", text: "One story isn't a trend.", known: false },
  ]);
  assert.deepEqual(M.objections(mine, { ...rating, basedOn: "" }), []);
});

test("a fallacy starts an objection, swaps and comes off without losing their words", () => {
  const [one, two] = C.FALLACIES;
  let t = M.toggleFallacy("my point", one, C.FALLACIES);
  assert.equal(t, `${one.label}: ${one.text} my point`);
  assert.equal(M.fallacyOf(t, C.FALLACIES).id, one.id);
  t = M.toggleFallacy(t, two, C.FALLACIES);
  assert.equal(t, `${two.label}: ${two.text} my point`);
  assert.equal(M.toggleFallacy(t, two, C.FALLACIES), "my point");
});

test("share codes round-trip, including non-English text", () => {
  const m = M.normalize({ ...C.EXAMPLE, thesis: "Café ☕ means “coffee”" });
  const back = M.decodeMap("Here's my map: https://example.com/#m=" + M.encodeMap(m) + " (from the app)");
  assert.deepEqual(asSent(back), asSent(m));
  assert.equal(M.evaluate(back).score, M.evaluate(m).score);
  assert.throws(() => M.decodeMap("hello"), /isn't a Map My Argument/);
  assert.throws(() => M.decodeMap("MMA2.!!!"), /empty/);
});

test("every field a friend needs survives a share code, set away from its default", () => {
  const m = M.normalize({ id: "m", topic: "t", thesis: "th", stance: "against", author: "A", basedOn: "b", trust: { study: "trust", news: "distrust" },
    claims: [{ id: "c1", text: "one", importance: 5, confidence: 0, familiarity: 1, cloud: true, votes: 4, disputedBy: ["skeptic"], link: "other",
      sources: [{ title: "s", url: "https://example.com", kind: "study", lean: "left" }], counters: [{ text: "x", strength: 1, answered: true }] },
      { id: "c2", parent: "c1", text: "two" }] });
  assert.deepEqual(asSent(M.decodeMap(M.encodeMap(m))), asSent(m));
});

test("codes are short enough for a text message, and cut-off ones say so", () => {
  const code = M.encodeMap(C.EXAMPLE);
  assert.ok(code.length < 1500, `the example is ${code.length} characters`);
  assert.throws(() => M.decodeMap(code.slice(0, code.length >> 1)), /missing/);
});

test("codes from the first version still open", () => {
  const old = "MMA1." + Buffer.from(JSON.stringify(M.normalize(C.EXAMPLE))).toString("base64url");
  assert.deepEqual(M.decodeMap(old), M.normalize(C.EXAMPLE));
});

test("packing matches the standard DEFLATE both ways", () => {
  const texts = ["", "a", "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", "Café ☕ " + JSON.stringify(C.EXAMPLE), JSON.stringify(C.TOPICS).repeat(3)];
  let seed = 7;
  const noise = Uint8Array.from({ length: 5000 }, () => (seed = (seed * 1103515245 + 12345) & 0x7fffffff) >> 16 & 255);
  for (const bytes of [...texts.map((t) => new TextEncoder().encode(t)), noise]) {
    assert.deepEqual(new Uint8Array(zlib.inflateRawSync(D.deflate(bytes))), bytes);
    for (const level of [0, 1, 9]) assert.deepEqual(D.inflate(zlib.deflateRawSync(bytes, { level })), bytes);
    assert.deepEqual(D.inflate(zlib.deflateRawSync(bytes, { strategy: zlib.constants.Z_FIXED })), bytes);
  }
  assert.throws(() => D.inflate(zlib.deflateRawSync(Buffer.alloc(100000)), 5000), /too big/);
});

test("normalize repairs bad input", () => {
  const m = M.normalize({ stance: "maybe", claims: [{ importance: 99, confidence: -5, sources: [{ kind: "tabloid", lean: "up" }], disputedBy: ["martian", "skeptic"] }] });
  assert.equal(m.stance, "unsure");
  assert.equal(m.claims[0].importance, 5);
  assert.equal(m.claims[0].confidence, 0);
  assert.equal(m.claims[0].sources[0].kind, "news");
  assert.equal(m.claims[0].sources[0].lean, "neutral");
  assert.deepEqual(m.claims[0].disputedBy, ["skeptic"]);
});

test("a reason can rest on another map, and gets that map's score", () => {
  const under = map([claim("u", { importance: 1, confidence: 100, sources: [src("a", "study"), src("b", "study"), src("c", "study")] })], { study: "trust" });
  under.id = "under";
  const top = map([claim("t", { link: "under" })]);
  const alone = M.evaluate(top).claims.t;
  assert.equal(alone.linkMissing, true);
  assert.ok(alone.unsupported);
  const r = M.evaluateIn(top, [under]).claims.t;
  assert.equal(r.linkMissing, false);
  close(r.linked, M.evaluate(under).score, "linked score");
  assert.ok(r.strength > alone.strength);
});

test("a stress test shakes the maps underneath too", () => {
  const under = map([claim("u", { importance: 5, cloud: true })]);
  under.id = "under";
  const top = map([claim("t", { importance: 5, link: "under" })]);
  const w = M.windTest(top, [under]);
  assert.ok(w.after < w.before);
  assert.deepEqual(w.fallen, ["t"]);
});

test("maps that rest on each other in a loop hold nothing up through the loop", () => {
  const a = map([claim("a1", { link: "b" })]); a.id = "a";
  const b = map([claim("b1", { link: "a" })]); b.id = "b";
  const scores = M.linkScores(a, [a, b], { kind: "plain" });
  assert.deepEqual(Object.keys(scores), ["b"]);
  assert.equal(M.evaluateIn(b, [a, b]).claims.b1.linked, 0);
});

// ---------------------------------------------------------------- the move to mapmyargument.com

const empty = { maps: [], friends: [], rates: [], trust: {}, name: "", draft: null, draftStep: 0, last: "" };
const hashOf = (url) => url.slice(url.indexOf("#") + 1);

test("every place that names the site's address agrees", () => {
  const read = (p) => readFileSync(join(here, p), "utf8");
  assert.ok(read("../../Packages/ArgumentKit/Sources/ArgumentKit/Compare.swift").includes(`site = "${Move.SITE}"`));
  assert.ok(read("../index.html").includes(`${Move.SITE}img/share.png`));
  assert.ok(read("../../web-old/index.html").includes(`href="${Move.SITE}"`));
});

test("an old link with nothing saved goes to the new address with its map intact", () => {
  const link = "#m=" + M.encodeMap(C.EXAMPLE);
  assert.equal(Move.leaving(null, link), Move.SITE + link);
  assert.equal(Move.leaving(JSON.stringify(empty), link), Move.SITE + link);
  assert.equal(Move.leaving("{broken", link), Move.SITE + link);
  assert.equal(Move.leaving(null, ""), Move.SITE);
});

test("saved maps and the opened link both survive the move", () => {
  const saved = { ...empty, maps: [M.normalize(C.EXAMPLE)], name: "Zoë 🏛️", trust: { news: "trust" } };
  const link = "m=" + M.encodeMap(C.EXAMPLE_FRIEND);
  const got = Move.arriving(hashOf(Move.leaving(JSON.stringify(saved), "#" + link)));
  assert.deepEqual(got.store, JSON.parse(JSON.stringify(saved)));
  assert.equal(got.then, link);
  assert.equal(Move.arriving(link), null);
  assert.equal(Move.arriving("moved=AAAA&then=map").store, null, "damaged codes carry nothing");
  assert.equal(Move.arriving("moved=AAAA&then=map").then, "map");
});

test("moving in keeps what's already here", () => {
  const a = { id: "a", topic: "here" }, b = { id: "b", topic: "old" };
  const draft = { id: "d", topic: "mine" };
  const out = Move.merge({ ...empty, maps: [a], name: "New", draft, draftStep: 2, trust: { news: "trust" } },
    { ...empty, maps: [{ id: "a", topic: "older" }, b], name: "Old", draft: { id: "e" }, draftStep: 5, trust: { news: "distrust", blog: "trust" } });
  assert.deepEqual(out.maps, [a, b]);
  assert.equal(out.name, "New");
  assert.equal(out.draft, draft);
  assert.equal(out.draftStep, 2);
  assert.deepEqual(out.trust, { news: "trust", blog: "trust" });
  assert.deepEqual(Move.merge({ ...empty }, { maps: [null, b] }).maps, [b], "a store from an early version, or a damaged one");
});
