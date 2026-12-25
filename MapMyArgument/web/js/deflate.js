/*
 * Map My Argument: a small, synchronous raw DEFLATE (RFC 1951), so share links stay short.
 * The iPhone app reads and writes the same thing with Foundation's NSData compression.
 * Browsers have CompressionStream, but it only works asynchronously, and copying a link has
 * to happen right inside the tap.
 */
(function (root) {
  "use strict";

  const LEN_BASE = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258];
  const LEN_EXTRA = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0];
  const DIST_BASE = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577];
  const DIST_EXTRA = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13];
  const CL_ORDER = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15];

  // ---------------------------------------------------------------- unpacking

  /** Counts per code length and the symbols in code order, which is all decoding needs. */
  function table(lengths) {
    const count = new Uint16Array(16), offs = new Uint16Array(16), symbol = new Uint16Array(lengths.length);
    for (const l of lengths) count[l]++;
    count[0] = 0;
    for (let i = 1; i < 16; i++) offs[i] = offs[i - 1] + count[i - 1];
    lengths.forEach((l, s) => { if (l) symbol[offs[l]++] = s; });
    return { count, symbol };
  }

  const FIXED_LIT = [], FIXED_DIST = new Array(30).fill(5);
  for (let i = 0; i < 288; i++) FIXED_LIT.push(i < 144 ? 8 : i < 256 ? 9 : i < 280 ? 7 : 8);

  /** Unpacks raw DEFLATE bytes. Throws on damaged data, or on anything that unpacks past `limit` bytes. */
  function inflate(input, limit) {
    const max = limit || 4e6, out = [];
    let pos = 0, buf = 0, have = 0;
    const bits = (n) => {
      while (have < n) {
        if (pos >= input.length) throw new Error("ended early");
        buf |= input[pos++] << have;
        have += 8;
      }
      const v = buf & ((1 << n) - 1);
      buf >>>= n;
      have -= n;
      return v;
    };
    const symbol = (t) => {
      let code = 0, first = 0, index = 0;
      for (let len = 1; len < 16; len++) {
        code |= bits(1);
        const c = t.count[len];
        if (code - c < first) return t.symbol[index + (code - first)];
        index += c;
        first = (first + c) << 1;
        code <<= 1;
      }
      throw new Error("bad code");
    };
    let last = 0;
    while (!last) {
      last = bits(1);
      const type = bits(2);
      if (type === 0) {
        buf = 0; have = 0;
        const len = input[pos] | (input[pos + 1] << 8), inverse = input[pos + 2] | (input[pos + 3] << 8);
        pos += 4;
        if (!(len === (~inverse & 0xffff)) || pos + len > input.length || out.length + len > max) throw new Error("bad block");
        for (let i = 0; i < len; i++) out.push(input[pos++]);
        continue;
      }
      if (type === 3) throw new Error("bad block");
      let lit, dist;
      if (type === 1) {
        lit = table(FIXED_LIT); dist = table(FIXED_DIST);
      } else {
        const nLit = bits(5) + 257, nDist = bits(5) + 1, nCode = bits(4) + 4;
        const cl = new Array(19).fill(0);
        for (let i = 0; i < nCode; i++) cl[CL_ORDER[i]] = bits(3);
        const ct = table(cl), lengths = [];
        while (lengths.length < nLit + nDist) {
          const s = symbol(ct);
          if (s < 16) { lengths.push(s); continue; }
          if (s === 16 && !lengths.length) throw new Error("bad lengths");
          const value = s === 16 ? lengths[lengths.length - 1] : 0;
          let n = s === 16 ? 3 + bits(2) : s === 17 ? 3 + bits(3) : 11 + bits(7);
          while (n--) lengths.push(value);
        }
        if (lengths.length > nLit + nDist) throw new Error("bad lengths");
        lit = table(lengths.slice(0, nLit)); dist = table(lengths.slice(nLit));
      }
      for (;;) {
        const s = symbol(lit);
        if (s === 256) break;
        if (s < 256) {
          out.push(s);
        } else {
          if (s > 285) throw new Error("bad length");
          const len = LEN_BASE[s - 257] + bits(LEN_EXTRA[s - 257]);
          const d = symbol(dist);
          if (d > 29) throw new Error("bad distance");
          const back = DIST_BASE[d] + bits(DIST_EXTRA[d]);
          if (back > out.length) throw new Error("bad distance");
          for (let i = 0; i < len; i++) out.push(out[out.length - back]);
        }
        if (out.length > max) throw new Error("too big");
      }
    }
    return Uint8Array.from(out);
  }

  // ---------------------------------------------------------------- packing

  /** Code lengths (at most `maxBits`) for symbols used this often: Huffman, flattened until it fits. */
  function codeLengths(freq, maxBits) {
    let f = freq.slice();
    for (;;) {
      const lengths = new Array(f.length).fill(0);
      let nodes = [];
      f.forEach((n, s) => { if (n) nodes.push({ n, s: [s] }); });
      if (nodes.length === 1) { lengths[nodes[0].s[0]] = 1; return lengths; }
      while (nodes.length > 1) {
        nodes.sort((a, b) => a.n - b.n);
        const [a, b] = nodes.splice(0, 2);
        const s = a.s.concat(b.s);
        for (const x of s) lengths[x]++;
        nodes.push({ n: a.n + b.n, s });
      }
      if (Math.max(...lengths) <= maxBits) return lengths;
      f = f.map((n) => (n ? (n >> 1) + 1 : 0));
    }
  }

  /** The bits for each symbol, already reversed the way DEFLATE stores them. */
  function codes(lengths) {
    const count = new Array(17).fill(0), next = new Array(17).fill(0);
    for (const l of lengths) if (l) count[l]++;
    for (let i = 1, code = 0; i < 17; i++) { code = (code + (i > 1 ? count[i - 1] : 0)) << 1; next[i] = code; }
    return lengths.map((l) => {
      if (!l) return 0;
      let c = next[l]++, r = 0;
      for (let i = 0; i < l; i++) { r = (r << 1) | (c & 1); c >>= 1; }
      return r;
    });
  }

  function bucket(base, v) {
    let i = base.length - 1;
    while (base[i] > v) i--;
    return i;
  }

  /** Packs bytes as one DEFLATE block with its own Huffman codes. Meant for texts of a few thousand bytes. */
  function deflate(input) {
    // Find repeats: the last places each three-byte run was seen.
    const seen = new Map(), tokens = [];
    const key = (i) => input[i] | (input[i + 1] << 8) | (input[i + 2] << 16);
    const note = (i) => {
      if (i + 2 >= input.length) return;
      const k = key(i), at = seen.get(k);
      if (at) at.push(i); else seen.set(k, [i]);
    };
    const longest = (i) => {
      let len = 0, dist = 0;
      const at = i + 2 < input.length ? seen.get(key(i)) : null;
      for (let j = at ? at.length - 1 : -1, tries = 0; j >= 0 && tries < 200; j--, tries++) {
        if (i - at[j] > 32768) break;
        let n = 3;
        while (n < 258 && i + n < input.length && input[at[j] + n] === input[i + n]) n++;
        if (n > len) { len = n; dist = i - at[j]; }
      }
      return { len, dist };
    };
    for (let i = 0; i < input.length;) {
      const m = longest(i);
      note(i);
      // Skip this match if starting one byte later gives a longer one.
      if (m.len >= 3 && longest(i + 1).len <= m.len) {
        for (let k = 1; k < m.len; k++) note(i + k);
        tokens.push(m);
        i += m.len;
      } else {
        tokens.push({ lit: input[i] });
        i++;
      }
    }

    const litFreq = new Array(286).fill(0), distFreq = new Array(30).fill(0);
    litFreq[256] = 1;
    for (const t of tokens) {
      if (t.lit !== undefined) { litFreq[t.lit]++; continue; }
      t.l = bucket(LEN_BASE, t.len); t.d = bucket(DIST_BASE, t.dist);
      litFreq[257 + t.l]++; distFreq[t.d]++;
    }
    if (!distFreq.some(Boolean)) distFreq[0] = 1;
    const litLen = codeLengths(litFreq, 15), distLen = codeLengths(distFreq, 15);
    let nLit = 286, nDist = 30;
    while (nLit > 257 && !litLen[nLit - 1]) nLit--;
    while (nDist > 1 && !distLen[nDist - 1]) nDist--;

    // The code lengths themselves, run-length packed.
    const all = litLen.slice(0, nLit).concat(distLen.slice(0, nDist)), runs = [];
    for (let i = 0; i < all.length;) {
      let n = 1;
      while (i + n < all.length && all[i + n] === all[i]) n++;
      if (all[i] === 0 && n >= 3) {
        n = Math.min(n, 138);
        runs.push(n < 11 ? [17, n - 3, 3] : [18, n - 11, 7]);
        i += n;
      } else {
        runs.push([all[i], 0, 0]);
        i++; n--;
        while (n >= 3) { const r = Math.min(n, 6); runs.push([16, r - 3, 2]); i += r; n -= r; }
      }
    }
    const clFreq = new Array(19).fill(0);
    for (const r of runs) clFreq[r[0]]++;
    const clLen = codeLengths(clFreq, 7), clCode = codes(clLen);
    let nCode = 19;
    while (nCode > 4 && !clLen[CL_ORDER[nCode - 1]]) nCode--;

    const out = [];
    let buf = 0, have = 0;
    const put = (v, n) => {
      buf |= v << have;
      have += n;
      while (have >= 8) { out.push(buf & 255); buf >>>= 8; have -= 8; }
    };
    put(1, 1); put(2, 2);
    put(nLit - 257, 5); put(nDist - 1, 5); put(nCode - 4, 4);
    for (let i = 0; i < nCode; i++) put(clLen[CL_ORDER[i]], 3);
    for (const [s, v, n] of runs) { put(clCode[s], clLen[s]); if (n) put(v, n); }
    const litCode = codes(litLen), distCode = codes(distLen);
    for (const t of tokens) {
      if (t.lit !== undefined) { put(litCode[t.lit], litLen[t.lit]); continue; }
      put(litCode[257 + t.l], litLen[257 + t.l]);
      if (LEN_EXTRA[t.l]) put(t.len - LEN_BASE[t.l], LEN_EXTRA[t.l]);
      put(distCode[t.d], distLen[t.d]);
      if (DIST_EXTRA[t.d]) put(t.dist - DIST_BASE[t.d], DIST_EXTRA[t.d]);
    }
    put(litCode[256], litLen[256]);
    if (have) out.push(buf & 255);
    return Uint8Array.from(out);
  }

  const api = { deflate, inflate };
  if (typeof module !== "undefined" && module.exports) module.exports = api;
  root.MMADeflate = api;
})(typeof globalThis !== "undefined" ? globalThis : this);
