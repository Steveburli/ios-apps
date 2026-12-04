'use strict';
// Picks the answer from a Do This Now snapshot. Mirrors the Kit's
// Engine.voiceAnswer (DoThisNowKit/Voice.swift): same room boost, same
// sentences. The phone already ranked everything; this only looks it up.

const ROOM_BOOST = 60;
const STALE_MS = 3 * 60 * 60 * 1000;

// Places that aren't rooms, same as Spot.places in Voice.swift. Checked after rooms.
const PLACE_WORDS = [
  ['computer', ['computer', 'desk', 'laptop']],
  ['office', ['office', 'at work', 'the office']],
  ['errand', ['errand', 'errands', 'out and about', 'in the car', 'car', 'store', 'town', 'shopping', 'out']],
  ['phone', ['on my phone', 'phone']],
  ['home', ['home', 'house', 'inside']],
];

const PLACE_LABELS = {
  home: 'at home', phone: 'on my phone', computer: 'on my computer',
  office: 'at the office', errand: 'out and about', anywhere: 'anywhere',
};

function words(text) {
  return String(text || '').toLowerCase().replace(/[’']/g, '')
    .split(/[^\p{L}\p{N}.]+/u).map((w) => w.replace(/^\.+|\.+$/g, '')).filter(Boolean);
}

function padded(text) {
  return ' ' + words(text).join(' ') + ' ';
}

/** {place, room} from a phrase like "the family room", using the snapshot's room words. */
function parseSpot(text, snapshot) {
  if (!text) return null;
  const hay = padded(text);
  if (hay.trim() === '') return null;
  // Alexa's ROOM slot hands back the room's key ("office" means the home office).
  const key = words(text).join(' ');
  if (snapshot.rooms && snapshot.rooms[key]) {
    return { place: (snapshot.roomPlaces || {})[key] || 'home', room: key };
  }
  let best = null;
  for (const [room, list] of Object.entries(snapshot.rooms || {})) {
    for (const w of list) {
      if (hay.includes(' ' + words(w).join(' ') + ' ') && (!best || w.length > best.length)) {
        best = { length: w.length, spot: { place: (snapshot.roomPlaces || {})[room] || 'home', room } };
      }
    }
  }
  if (best) return best.spot;
  for (const [place, list] of PLACE_WORDS) {
    for (const w of list) if (hay.includes(' ' + w + ' ')) return { place, room: null };
  }
  return null;
}

/** Minutes from an Alexa AMAZON.DURATION value like "PT20M", "PT1H30M", "PT1.5H". */
function durationMinutes(value) {
  if (!value) return null;
  const m = /^P(?:(\d+(?:\.\d+)?)D)?T?(?:(\d+(?:\.\d+)?)H)?(?:(\d+(?:\.\d+)?)M)?(?:(\d+(?:\.\d+)?)S)?$/.exec(value);
  if (!m) return null;
  const total = (+m[1] || 0) * 1440 + (+m[2] || 0) * 60 + (+m[3] || 0) + (+m[4] || 0) / 60;
  const rounded = Math.round(total);
  return rounded > 0 ? rounded : null;
}

/** "20 minutes", "1 hour", "1 hour and 15 minutes", like VoiceText.spoken. */
function spoken(minutes) {
  const m = Math.max(0, Math.round(minutes));
  if (m < 60) return m === 1 ? '1 minute' : `${m} minutes`;
  const h = Math.floor(m / 60), rest = m % 60;
  const hs = h === 1 ? '1 hour' : `${h} hours`;
  return rest === 0 ? hs : `${hs} and ${spoken(rest)}`;
}

function ago(ms) {
  const minutes = Math.round(ms / 60000);
  if (minutes < 90) return spoken(minutes);
  const hours = Math.round(minutes / 60);
  if (hours < 36) return `${hours} hours`;
  const days = Math.round(hours / 24);
  return days === 1 ? '1 day' : `${days} days`;
}

/**
 * The answer for a question.
 * query: { minutes?, room?, place?, next?, skip?, spot? } where spot is {place, room} already parsed.
 * Returns { text, pick, minutes, place, room, more } (more = there's another answer for "something else").
 */
function answer(snapshot, query = {}, now = Date.now()) {
  const madeMs = snapshot.made * 1000;
  const spot = query.spot || parseSpot(query.room || query.place, snapshot);
  const place = (spot && spot.place) || snapshot.defaultPlace || 'home';
  const room = spot ? spot.room : null;

  let minutes = query.minutes || null;
  let until = null;
  if (!minutes) {
    const next = (snapshot.boundaries || []).find((b) => b.at * 1000 - now >= 5 * 60000);
    if (next) {
      minutes = Math.max(5, Math.round((next.at * 1000 - now) / 60000));
      until = next.label;
    } else {
      minutes = 30;
    }
  }

  let skipIDs = new Set();
  const active = snapshot.active;
  if (query.next && active && active.endsAt * 1000 > now) {
    skipIDs = new Set(active.taskIDs);
    if (!query.minutes) minutes = Math.max(5, minutes - Math.round((active.endsAt * 1000 - now) / 60000));
  }

  const buckets = [...new Set(snapshot.cells.map((c) => c.minutes))].sort((a, b) => a - b);
  const bucket = buckets.filter((b) => b <= minutes).pop() || buckets[0];
  const cell = snapshot.cells.find((c) => c.place === place && c.minutes === bucket);

  let picks = (cell ? cell.picks : [])
    .filter((p) => !p.taskIDs.some((id) => skipIDs.has(id)))
    .map((p, index) => {
      const inRoom = room && (p.rooms || []).includes(room);
      return {
        ...p,
        index,
        score: p.score + (inRoom ? ROOM_BOOST : 0),
        say: inRoom ? `${p.lead} It’s in the ${room}.` : p.text,
      };
    });
  // Stable, like stableSorted.
  picks.sort((a, b) => b.score - a.score || a.index - b.index);

  const skip = query.skip || 0;
  const pick = picks[skip] || null;
  let text;
  if (pick) {
    text = pick.say;
    if (until && skip === 0) text = `You have ${spoken(minutes)} until ${until}. ` + text;
  } else if (!snapshot.taskCount) {
    text = 'Your list is empty. Add a few things in Do This Now or Reminders first.';
  } else if (skip > 0) {
    text = 'That’s everything that fits right now.';
  } else {
    const where = room ? `in the ${room}` : PLACE_LABELS[place] || 'there';
    text = `Nothing on your list fits in ${spoken(minutes)} ${where}. Try giving yourself more time, or another place.`;
  }
  if (now - madeMs > STALE_MS) {
    text += ` This is from your phone’s list as of ${ago(now - madeMs)} ago, so open Do This Now to bring it up to date.`;
  }
  return { text, pick, minutes, place, room, more: picks.length > skip + 1 };
}

module.exports = { answer, parseSpot, durationMinutes, spoken, ROOM_BOOST };
