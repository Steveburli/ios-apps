// The promises the app and the page rely on. Runs against the stand-in, or
// against the real api.php when BASE says where it is:
//   node --test web/tests/*.test.mjs
//   BASE=http://localhost:8141 node --test web/tests/*.test.mjs
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { after, before, test } from 'node:test';
import { open, planID, seal } from '../plan/box.js';
import { standIn } from '../standin.mjs';

let base = process.env.BASE;
let server;
before(async () => {
  if (base) return;
  server = standIn();
  await new Promise((done) => server.listen(0, '127.0.0.1', done));
  base = `http://127.0.0.1:${server.address().port}`;
});
after(() => server?.close());

const KEY = 'c'.repeat(64);
const soon = (seconds = 3600) => Math.floor(Date.now() / 1000) + seconds;
const newHex = (bytes) => randomBytes(bytes).toString('hex');

async function ask(body, raw) {
  const answer = await fetch(`${base}/api.php`, { method: 'POST', body: raw ?? JSON.stringify(body) });
  return { status: answer.status, ...(await answer.json()) };
}

async function share(extra = {}) {
  const secret = newHex(16);
  const id = await planID(secret);
  const answer = await ask({ do: 'share', key: KEY, id, expires: soon(), box: await seal({ heading: 'Hi' }, 'plan', secret), ...extra });
  return { secret, id, answer };
}

const replyTo = async ({ id, secret }, words, rid = newHex(8)) =>
  ask({ do: 'reply', id, rid, box: await seal({ item: 'i1', text: words }, 'reply', secret) });

test('a plan goes up, is read, answered and picked up', async () => {
  const plan = await share();
  assert.equal(plan.answer.status, 200);
  const held = await ask({ do: 'read', id: plan.id });
  assert.deepEqual(await open(held.box, 'plan', plan.secret), { heading: 'Hi' });
  assert.deepEqual(held.replies, []);

  const sent = await replyTo(plan, 'Do the gutters first — é ❤️');
  assert.equal(sent.status, 200);
  assert.ok(Math.abs(sent.at - soon(0)) < 10);
  const taken = await ask({ do: 'take', key: KEY, id: plan.id });
  assert.equal(taken.replies.length, 1);
  assert.equal(taken.replies[0].at, sent.at);
  assert.deepEqual(await open(taken.replies[0].box, 'reply', plan.secret), { item: 'i1', text: 'Do the gutters first — é ❤️' });
});

test('sending the same reply again keeps one', async () => {
  const plan = await share();
  const rid = newHex(8);
  await replyTo(plan, 'Yes', rid);
  assert.equal((await replyTo(plan, 'Yes', rid)).status, 200);
  assert.equal((await ask({ do: 'read', id: plan.id })).replies.length, 1);
});

test('replies sent at the same moment all arrive', async () => {
  const plan = await share();
  await Promise.all(Array.from({ length: 20 }, (_, n) => replyTo(plan, `Reply ${n}`)));
  const { replies } = await ask({ do: 'take', key: KEY, id: plan.id });
  assert.equal(new Set(replies.map((reply) => reply.id)).size, 20);
});

test('only the first app can share, pick up or take down', async () => {
  const plan = await share();
  const other = 'd'.repeat(64);
  assert.equal((await share({ key: other })).answer.status, 403);
  assert.equal((await ask({ do: 'take', key: other, id: plan.id })).status, 403);
  assert.equal((await ask({ do: 'stop', key: other, id: plan.id })).status, 403);
  assert.equal((await ask({ do: 'take', id: plan.id })).status, 400);
  assert.equal((await ask({ do: 'read', id: plan.id })).status, 200);
});

test('a closed plan refuses her but still hands the app its replies', async () => {
  const plan = await share({ expires: soon(2) });
  await replyTo(plan, 'Just in time');
  await new Promise((done) => setTimeout(done, 3100));
  assert.equal((await ask({ do: 'read', id: plan.id })).status, 410);
  assert.equal((await replyTo(plan, 'Too late')).status, 410);
  assert.equal((await ask({ do: 'take', key: KEY, id: plan.id })).replies.length, 1);
});

test('a plan taken down is gone', async () => {
  const plan = await share();
  assert.equal((await ask({ do: 'stop', key: KEY, id: plan.id })).status, 200);
  assert.equal((await ask({ do: 'read', id: plan.id })).status, 404);
  assert.equal((await replyTo(plan, 'Hello?')).status, 404);
  assert.equal((await ask({ do: 'take', key: KEY, id: plan.id })).status, 404);
});

test('a plan is never overwritten', async () => {
  const plan = await share();
  assert.equal((await ask({ do: 'share', key: KEY, id: plan.id, expires: soon(), box: 'A'.repeat(60) })).status, 409);
});

test('bad requests are turned away', async () => {
  const { id } = await share();
  assert.equal((await ask(null, 'not json')).status, 400);
  assert.equal((await ask({ do: 'read', id: '../owner' })).status, 400);
  assert.equal((await ask({ do: 'read', id: newHex(16) })).status, 404);
  assert.equal((await ask({ do: 'nothing', id })).status, 400);
  assert.equal((await ask({ do: 'reply', id, rid: newHex(8), box: '<script>' })).status, 400);
  assert.equal((await ask({ do: 'reply', id, rid: 'x', box: 'A'.repeat(60) })).status, 400);
  assert.equal((await ask({ do: 'reply', id, rid: newHex(8), box: 'A'.repeat(8004) })).status, 413);
  assert.equal((await share({ expires: soon(17 * 86400) })).answer.status, 400);
  assert.equal((await share({ expires: soon(-5) })).answer.status, 400);
  assert.equal((await fetch(`${base}/api.php`)).status, 405);
});

test('the longest reply the page allows fits', async () => {
  const plan = await share();
  assert.equal((await replyTo(plan, '❤️'.repeat(500))).status, 200);
});

test('boxes match the app: a wrong secret, or a reply passed off as a plan, stays shut', async () => {
  // The same box is in PlanShareTests.swift.
  const secret = '00112233445566778899aabbccddeeff';
  const box = await seal({ a: 1 }, 'reply', secret);
  await assert.rejects(open(box, 'plan', secret));
  await assert.rejects(open(box, 'reply', '0'.repeat(32)));
  assert.equal(await planID(secret), '10d606999e003843cf2f8ccfad815275');
});
