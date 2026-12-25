import { hex, open, planID, seal } from './box.js';

const page = document.getElementById('page');
const LIMIT = 1000;

/** Makes an element. Everything from the plan goes in as text, never as HTML. */
function el(tag, props = {}, ...kids) {
  const node = Object.assign(document.createElement(tag), props);
  node.append(...kids.filter((kid) => kid != null));
  return node;
}

class Refused extends Error {
  constructor(status) { super(`status ${status}`); this.status = status; }
}

async function ask(body) {
  const answer = await fetch('api.php', {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
    cache: 'no-store', signal: AbortSignal.timeout(20000),
  });
  if (!answer.ok) throw new Refused(answer.status);
  return answer.json();
}

function notice(title, words, retry) {
  page.replaceChildren(el('h1', { textContent: title }), el('p', { className: 'lead', textContent: words }));
  if (retry) page.append(el('div', { className: 'actions' }, el('button', { className: 'main', textContent: 'Try again', onclick: start })));
}

function timeOf(seconds) {
  return new Date(seconds * 1000).toLocaleString([], { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' });
}

function sentRow(words, at) {
  return el('li', {}, el('p', { textContent: words }), el('small', { textContent: `Sent ${timeOf(at)}` }));
}

function itemRow(item, replies, id, secret) {
  const sent = el('ul', { className: 'sent', hidden: replies.length === 0 });
  sent.append(...replies.map((reply) => sentRow(reply.text, reply.at)));

  const box = el('textarea', { id: `reply-${item.id}`, maxLength: LIMIT, rows: 3 });
  const error = el('p', { className: 'error', hidden: true });
  error.setAttribute('role', 'alert');
  const send = el('button', { className: 'main', textContent: 'Send' });
  const form = el('form', { hidden: true },
    el('label', { htmlFor: box.id, textContent: 'What do you think?' }), box, error,
    el('div', { className: 'actions' }, send, el('button', { type: 'button', textContent: 'Cancel', onclick: () => show(false) })));
  const reply = el('button', { type: 'button', onclick: () => show(true) });
  reply.setAttribute('aria-label', `Reply about ${item.title}`);
  reply.textContent = replies.length ? 'Add more' : 'Reply';

  function show(on) {
    form.hidden = !on;
    reply.hidden = on;
    if (on) box.focus(); else reply.focus();
  }

  // Kept until it's sent, so pressing Send again after a dropped connection can't send it twice.
  let pending = null;
  form.onsubmit = async (event) => {
    event.preventDefault();
    const words = box.value.trim();
    error.hidden = true;
    if (!words) {
      error.textContent = 'Type something first.';
      error.hidden = false;
      box.focus();
      return;
    }
    if (pending?.words !== words) pending = { words, rid: hex(crypto.getRandomValues(new Uint8Array(8))) };
    send.disabled = box.readOnly = true;
    send.textContent = 'Sending…';
    try {
      const answer = await ask({ do: 'reply', id, rid: pending.rid, box: await seal({ item: item.id, text: words }, 'reply', secret) });
      sent.append(sentRow(words, answer.at));
      sent.hidden = false;
      box.value = '';
      pending = null;
      reply.textContent = 'Add more';
      show(false);
    } catch (problem) {
      const gone = problem.status === 404 || problem.status === 410;
      error.textContent = gone ? 'This plan has closed, so the reply didn’t go through. Text it instead.'
        : problem.status === 429 ? 'This plan can’t take any more replies. Text it instead.'
          : 'That didn’t send. Your words are still here, so check your signal and press Send again.';
      error.hidden = false;
    } finally {
      send.disabled = box.readOnly = false;
      send.textContent = 'Send';
    }
  };

  return el('li', {},
    el('div', { className: 'row' },
      el('div', { className: 'what' }, el('span', { className: 'title', textContent: item.title }),
        item.when ? el('span', { className: 'when', textContent: item.when }) : null),
      reply),
    sent, form);
}

async function start() {
  const secret = location.hash.slice(1).toLowerCase();
  if (!/^[0-9a-f]{32}$/.test(secret)) {
    notice('This link isn’t complete', 'Part of it is missing. Open it again from the text message, or ask for a new one.');
    return;
  }
  try {
    const id = await planID(secret);
    const held = await ask({ do: 'read', id });
    const plan = await open(held.box, 'plan', secret);
    const replies = [];
    for (const reply of held.replies) {
      try {
        replies.push({ ...(await open(reply.box, 'reply', secret)), at: reply.at });
      } catch { /* not one of ours */ }
    }
    document.title = plan.heading;
    page.replaceChildren(el('h1', { textContent: plan.heading }),
      el('p', { className: 'lead', textContent: 'Tap Reply on anything you want to weigh in on.' }));
    if (plan.message) page.append(el('p', { className: 'message', textContent: plan.message }));
    for (const day of plan.days) {
      page.append(el('h2', { textContent: day.name }),
        el('ul', { className: 'items' }, ...day.items.map((item) =>
          itemRow(item, replies.filter((reply) => reply.item === item.id), id, secret))));
    }
    page.append(el('p', { className: 'foot', textContent: 'Your replies show up in my app as notes. Nothing changes until I’ve read them.' }));
  } catch (problem) {
    if (problem.status === 404 || problem.status === 410) {
      notice('This plan has closed', 'Plans close a day after they end. Ask for a new link if you still want to weigh in.');
    } else if (problem.name === 'OperationError' || problem instanceof SyntaxError) {
      notice('This plan won’t open', 'Something in it is damaged. Ask for a new link.');
    } else {
      notice('Couldn’t load the plan', 'Check your signal, then try again.', true);
    }
  }
}

window.addEventListener('hashchange', start);
start();
