'use strict';
const test = require('node:test');
const assert = require('node:assert');
const crypto = require('crypto');
const { answer, parseSpot, durationMinutes, spoken } = require('../lambda/answer');
const { lock, unlock } = require('../lambda/relay');

const made = Date.UTC(2026, 11, 4, 15, 0) / 1000; // 10:00 in Fishers
const at = (minutesAfter) => (made + minutesAfter * 60) * 1000;

function pick(title, score, rooms = [], extra = {}) {
  const lead = `Do this now: ${title}. It takes about 20 minutes.`;
  return { taskIDs: [title], title, minutes: 20, score, rooms, lead, text: lead + ' It’s at the top of your list.', ...extra };
}

function snapshot(overrides = {}) {
  const cells = [];
  for (const place of ['home', 'phone', 'computer', 'office', 'errand']) {
    for (const minutes of [10, 15, 20, 30, 45, 60, 90, 120, 180]) {
      cells.push({ place, minutes, picks: [] });
    }
  }
  const home20 = cells.find((c) => c.place === 'home' && c.minutes === 20);
  home20.picks = [pick('Call the bank', 333), pick('Sort the toy bins', 223, ['family room']), pick('Answer letters', 233)];
  const home30 = cells.find((c) => c.place === 'home' && c.minutes === 30);
  home30.picks = [pick('Fold laundry', 300, ['laundry room'])];
  return {
    version: 1, made, timeZone: 'America/Indiana/Indianapolis', defaultPlace: 'home',
    boundaries: [{ at: made + 40 * 60, label: 'work starts' }],
    cells,
    rooms: { 'family room': ['family room', 'den', 'tv room'], 'laundry room': ['laundry room', 'mudroom'], office: ['home office'], yard: ['yard', 'backyard'] },
    roomPlaces: { 'family room': 'home', 'laundry room': 'home', office: 'computer', yard: 'home' },
    taskCount: 4,
    active: null,
    ...overrides,
  };
}

test('durations from Alexa', () => {
  assert.strictEqual(durationMinutes('PT20M'), 20);
  assert.strictEqual(durationMinutes('PT1H30M'), 90);
  assert.strictEqual(durationMinutes('PT1.5H'), 90);
  assert.strictEqual(durationMinutes('PT2H'), 120);
  assert.strictEqual(durationMinutes(null), null);
  assert.strictEqual(durationMinutes('garbage'), null);
});

test('spoken minutes match the app', () => {
  assert.strictEqual(spoken(1), '1 minute');
  assert.strictEqual(spoken(135), '2 hours and 15 minutes');
});

test('spots', () => {
  const s = snapshot();
  assert.deepStrictEqual(parseSpot('the family room', s), { place: 'home', room: 'family room' });
  assert.deepStrictEqual(parseSpot('family room', s), { place: 'home', room: 'family room' });
  assert.deepStrictEqual(parseSpot('office', s), { place: 'computer', room: 'office' });
  assert.deepStrictEqual(parseSpot('at work', s), { place: 'office', room: null });
  assert.deepStrictEqual(parseSpot('out', s), { place: 'errand', room: null });
  assert.deepStrictEqual(parseSpot('in the backyard', s), { place: 'home', room: 'yard' });
  assert.strictEqual(parseSpot('', s), null);
});

test('top pick for the time and place', () => {
  const r = answer(snapshot(), { minutes: 20, room: 'home' }, at(1));
  assert.strictEqual(r.pick.title, 'Call the bank');
  assert.strictEqual(r.text, 'Do this now: Call the bank. It takes about 20 minutes. It’s at the top of your list.');
  assert.strictEqual(r.more, true);
});

test('minutes round down to a bucket', () => {
  assert.strictEqual(answer(snapshot(), { minutes: 25 }, at(1)).pick.title, 'Call the bank');
  assert.strictEqual(answer(snapshot(), { minutes: 44 }, at(1)).pick.title, 'Fold laundry');
});

test('the room boost lifts within a tier and replaces the reason', () => {
  const r = answer(snapshot(), { minutes: 20, room: 'family room' }, at(1));
  assert.strictEqual(r.pick.title, 'Call the bank'); // 333 still beats 223 + 60
  const second = answer(snapshot(), { minutes: 20, room: 'family room', skip: 1 }, at(1));
  assert.strictEqual(second.pick.title, 'Sort the toy bins'); // 283 beats 233
  assert.strictEqual(second.text, 'Do this now: Sort the toy bins. It takes about 20 minutes. It’s in the family room.');
});

test('no time said: until the next thing', () => {
  const r = answer(snapshot(), {}, at(10)); // 30 minutes until work
  assert.strictEqual(r.minutes, 30);
  assert.ok(r.text.startsWith('You have 30 minutes until work starts. Do this now: Fold laundry.'), r.text);
  const late = answer(snapshot(), {}, at(120)); // past every boundary
  assert.strictEqual(late.minutes, 30);
});

test('next skips the running session', () => {
  const s = snapshot({ active: { taskIDs: ['Call the bank'], title: 'Call the bank', endsAt: made + 15 * 60 } });
  assert.strictEqual(answer(s, { minutes: 20, next: true }, at(1)).pick.title, 'Answer letters');
  assert.strictEqual(answer(s, { minutes: 20 }, at(1)).pick.title, 'Call the bank');
});

test('nothing fits, empty list, end of the list', () => {
  const s = snapshot();
  assert.strictEqual(answer(s, { minutes: 60, room: 'at work' }, at(1)).text,
    'Nothing on your list fits in 1 hour at the office. Try giving yourself more time, or another place.');
  assert.strictEqual(answer(s, { minutes: 30, skip: 1 }, at(1)).text, 'That’s everything that fits right now.');
  assert.ok(answer(snapshot({ taskCount: 0 }), { minutes: 30, room: 'at work' }, at(1)).text.startsWith('Your list is empty'));
});

test('an old snapshot says so', () => {
  const r = answer(snapshot(), { minutes: 20 }, at(5 * 60));
  assert.ok(r.text.endsWith('as of 5 hours ago, so open Do This Now to bring it up to date.'), r.text);
});

test('lock and unlock match CryptoKit’s combined format', () => {
  const key = crypto.randomBytes(32).toString('base64');
  const sealed = lock(Buffer.from('{"hi":1}'), key);
  assert.strictEqual(sealed.length, 12 + 8 + 16);
  assert.strictEqual(unlock(sealed, key).toString(), '{"hi":1}');
  const other = crypto.randomBytes(32).toString('base64');
  assert.throws(() => unlock(sealed, other));
});
