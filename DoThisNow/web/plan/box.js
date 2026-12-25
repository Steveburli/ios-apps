// The same locks as the app's PlanBox.swift. The secret is the part of the link
// after the #, which browsers never send to the website.
const text = new TextEncoder();

async function sha256(words) {
  return new Uint8Array(await crypto.subtle.digest('SHA-256', text.encode(words)));
}

export function hex(bytes) {
  return Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');
}

export async function planID(secret) {
  return hex(await sha256(`dtn-plan-id:${secret}`)).slice(0, 32);
}

async function key(secret) {
  return crypto.subtle.importKey('raw', await sha256(`dtn-plan-key:${secret}`), 'AES-GCM', false, ['encrypt', 'decrypt']);
}

export async function seal(value, kind, secret) {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const locked = await crypto.subtle.encrypt({ name: 'AES-GCM', iv, additionalData: text.encode(kind) },
    await key(secret), text.encode(JSON.stringify(value)));
  return btoa(String.fromCharCode(...iv, ...new Uint8Array(locked)));
}

export async function open(box, kind, secret) {
  const all = Uint8Array.from(atob(box), (c) => c.charCodeAt(0));
  const plain = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: all.slice(0, 12), additionalData: text.encode(kind) },
    await key(secret), all.slice(12));
  return JSON.parse(new TextDecoder().decode(plain));
}
