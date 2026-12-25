// A local stand-in for the website, so the page can be tried on a PC with no
// PHP: serves web/plan and answers like api.php, from memory. The same tests
// (tests/api.test.mjs) run against both, so they can't drift apart.
//   node standin.mjs [port] [--sample]
import { createHash } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { extname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { planID, seal } from './plan/box.js';

const TYPES = { '.html': 'text/html; charset=utf-8', '.css': 'text/css', '.js': 'text/javascript' };
const FILES = new Set(['/index.html', '/plan.css', '/plan.js', '/box.js']);
const DAY = 86400;

export function standIn() {
  const plans = new Map();
  let owner = null;
  const isHex = (value, length) => typeof value === 'string' && new RegExp(`^[0-9a-f]{${length}}$`).test(value);
  const boxProblem = (box, max) => (typeof box !== 'string' || !/^[A-Za-z0-9+/]{38,}={0,2}$/.test(box) ? 400 : box.length > max ? 413 : 0);

  function respond(ask) {
    const now = Math.floor(Date.now() / 1000);
    if (!ask || typeof ask !== 'object' || !isHex(ask.id, 32)) return [400];
    const plan = plans.get(ask.id);
    const mark = isHex(ask.key, 64) ? createHash('sha256').update(ask.key).digest('hex') : null;
    switch (ask.do) {
      case 'share': {
        const bad = boxProblem(ask.box, 100000);
        if (bad) return [bad];
        if (!Number.isInteger(ask.expires) || ask.expires <= now || ask.expires > now + 16 * DAY || !mark) return [400];
        owner ??= mark;
        if (owner !== mark) return [403];
        if (plan) return [409];
        plans.set(ask.id, { expires: ask.expires, box: ask.box, replies: [] });
        return [200, { ok: true }];
      }
      case 'read':
        if (!plan) return [404];
        return plan.expires <= now ? [410] : [200, { box: plan.box, replies: plan.replies }];
      case 'reply': {
        const bad = boxProblem(ask.box, 8000);
        if (bad) return [bad];
        if (!isHex(ask.rid, 16)) return [400];
        if (!plan) return [404];
        if (plan.expires <= now) return [410];
        const again = plan.replies.find((reply) => reply.id === ask.rid);
        if (again) return [200, { at: again.at }];
        if (plan.replies.length >= 200) return [429];
        plan.replies.push({ id: ask.rid, at: now, box: ask.box });
        return [200, { at: now }];
      }
      case 'take':
        if (!mark) return [400];
        if (owner !== mark) return [403];
        return plan ? [200, { replies: plan.replies }] : [404];
      case 'stop':
        if (!mark) return [400];
        if (owner !== mark) return [403];
        plans.delete(ask.id);
        return [200, { ok: true }];
      default:
        return [400];
    }
  }

  return createServer(async (request, response) => {
    const path = new URL(request.url, 'http://x').pathname.replace(/\/$/, '/index.html');
    if (path === '/api.php') {
      let raw = '';
      for await (const part of request) raw += part;
      let ask = null;
      try { ask = JSON.parse(raw); } catch { /* answered below */ }
      const [status, body] = request.method === 'POST' ? respond(ask) : [405];
      response.writeHead(status, { 'Content-Type': 'application/json' }).end(JSON.stringify(body ?? { error: 'refused' }));
    } else if (FILES.has(path)) {
      response.writeHead(200, { 'Content-Type': TYPES[extname(path)], 'Cache-Control': 'no-store' })
        .end(await readFile(new URL(`./plan${path}`, import.meta.url)));
    } else {
      response.writeHead(404).end();
    }
  });
}

/** Puts up a made-up plan and returns the end of its link. */
export async function sample(base, { secret = '00112233445566778899aabbccddeeff', key = 'a'.repeat(64) } = {}) {
  const plan = {
    v: 1, heading: 'My plan for this weekend', message: 'Anything here you’d rather I did first?',
    days: [
      { name: 'Saturday, October 17', items: [
        { id: 'i1', title: 'Fix the porch light', when: '9:30 AM · 45m' },
        { id: 'i2', title: 'Clean out the gutters before it rains again', when: '1:00 PM · 1h 30m' },
        { id: 'i3', title: 'Pick up the dry cleaning', when: '' }] },
      { name: 'Sunday, October 18', items: [{ id: 'i4', title: 'Fold the laundry', when: '' }] },
      { name: 'Also on my list', items: [{ id: 'i5', title: 'Hang the picture frames', when: '' }] },
    ],
  };
  const answer = await fetch(`${base}/api.php`, { method: 'POST', body: JSON.stringify({
    do: 'share', key, id: await planID(secret), expires: Math.floor(Date.now() / 1000) + 2 * DAY, box: await seal(plan, 'plan', secret) }) });
  if (!answer.ok) throw new Error(`share answered ${answer.status}`);
  return `#${secret}`;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const port = Number(process.argv[2]) || 8140;
  standIn().listen(port, '127.0.0.1', async () => {
    console.log(`http://localhost:${port}/${process.argv.includes('--sample') ? await sample(`http://localhost:${port}`) : ''}`);
  });
}
