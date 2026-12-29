/*
 * Map My Argument: the move to mapmyargument.com (December 2026).
 *
 * The site used to live on GitHub Pages. Maps are kept per web address, so the page left
 * there (web-old/index.html) sends people here with everything that browser had saved after
 * the #, plus whatever the link they opened was carrying: #moved=<packed store>&then=<old hash>.
 * The old copy is never deleted, and coming through again changes nothing.
 */
(function (root) {
  "use strict";

  const SITE = "https://mapmyargument.com/";
  const OLD_ORIGIN = "https://steveburli.github.io";
  const Deflate = typeof module !== "undefined" && module.exports ? require("./deflate.js") : root.MMADeflate;

  function pack(text) {
    let bin = "";
    for (const b of Deflate.deflate(new TextEncoder().encode(text))) bin += String.fromCharCode(b);
    return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  }

  function unpack(code) {
    const bin = atob(code.replace(/-/g, "+").replace(/_/g, "/"));
    return new TextDecoder().decode(Deflate.inflate(Uint8Array.from(bin, (c) => c.charCodeAt(0))));
  }

  const list = (x) => (Array.isArray(x) ? x.filter((v) => v && typeof v === "object") : []);

  /** Is there anything in a saved store worth carrying over? */
  function worthMoving(s) {
    return !!s && typeof s === "object" &&
      !!(list(s.maps).length || list(s.friends).length || list(s.rates).length || s.draft || s.name || Object.keys(s.trust || {}).length);
  }

  /** Where the old page sends someone, given its saved store (text, or null) and its #hash. */
  function leaving(raw, hash) {
    const rest = String(hash || "").replace(/^#/, "");
    let code = "";
    try { if (worthMoving(JSON.parse(raw))) code = pack(raw); } catch (e) { /* nothing readable to carry */ }
    if (!code) return SITE + (rest ? "#" + rest : "");
    return SITE + "#moved=" + code + "&then=" + rest;
  }

  /** Reads a #moved=… hash (without its #). `store` is null if the saved part is damaged. */
  function arriving(hash) {
    const found = /^moved=([A-Za-z0-9_-]*)(?:&then=([\s\S]*))?$/.exec(hash);
    if (!found) return null;
    let store = null;
    try { const s = JSON.parse(unpack(found[1])); if (worthMoving(s)) store = s; } catch (e) { /* cut off on the way */ }
    let mark = 5381;
    for (let i = 0; i < found[1].length; i++) mark = ((mark * 33) ^ found[1].charCodeAt(i)) >>> 0;
    return { store, then: found[2] || "", mark: found[1].length + "." + mark };
  }

  /** Adds the old store to the one here. Where both have the same thing, the one here wins. */
  function merge(here, old) {
    const add = (mine, theirs, id) => mine.concat(list(theirs).filter((t) => !mine.some((m) => id(m) === id(t))));
    const byId = (m) => m.id, byMap = (r) => (r.theirs || {}).id;
    const draft = here.draft || old.draft || null;
    return {
      ...here,
      maps: add(here.maps, old.maps, byId), friends: add(here.friends, old.friends, byId),
      rates: add(here.rates, list(old.rates).filter((r) => r.theirs && r.mine), byMap),
      trust: { ...(old.trust || {}), ...here.trust }, name: here.name || old.name || "",
      draft, draftStep: here.draft ? here.draftStep : old.draftStep || 0, last: here.last || old.last || "",
    };
  }

  const api = { SITE, OLD_ORIGIN, leaving, arriving, merge };
  if (typeof module !== "undefined" && module.exports) module.exports = api;
  root.MMAMove = api;
})(typeof globalThis !== "undefined" ? globalThis : this);
