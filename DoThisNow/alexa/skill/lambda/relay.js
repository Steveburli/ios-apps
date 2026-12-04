'use strict';
// Fetches the locked snapshot from the relay and unlocks it.
// The phone seals it with CryptoKit AES.GCM; `.combined` is
// 12-byte nonce + ciphertext + 16-byte tag, which is what this reads.

const https = require('https');
const crypto = require('crypto');

function unlock(sealed, keyBase64) {
  const key = Buffer.from(keyBase64, 'base64');
  if (key.length !== 32) throw new Error('The key must be 32 bytes.');
  if (sealed.length < 12 + 16 + 1) throw new Error('Snapshot too short.');
  const nonce = sealed.subarray(0, 12);
  const tag = sealed.subarray(sealed.length - 16);
  const body = sealed.subarray(12, sealed.length - 16);
  const decipher = crypto.createDecipheriv('aes-256-gcm', key, nonce);
  decipher.setAuthTag(tag);
  return Buffer.concat([decipher.update(body), decipher.final()]);
}

/** The same format, for tests and the setup check. */
function lock(plain, keyBase64) {
  const key = Buffer.from(keyBase64, 'base64');
  const nonce = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv('aes-256-gcm', key, nonce);
  const body = Buffer.concat([cipher.update(plain), cipher.final()]);
  return Buffer.concat([nonce, body, cipher.getAuthTag()]);
}

function get(url, token, timeoutMs = 4000) {
  return new Promise((resolve, reject) => {
    const req = https.get(url, { headers: { 'X-DTN-Token': token }, timeout: timeoutMs }, (res) => {
      const chunks = [];
      res.on('data', (c) => chunks.push(c));
      res.on('end', () => {
        const body = Buffer.concat(chunks);
        if (res.statusCode === 200) resolve(body);
        else reject(Object.assign(new Error(`Relay said ${res.statusCode}`), { status: res.statusCode }));
      });
    });
    req.on('timeout', () => req.destroy(new Error('Relay timed out')));
    req.on('error', reject);
  });
}

let cache = null; // { at, snapshot } kept while the skill's container stays warm.

async function loadSnapshot(secrets, now = Date.now()) {
  if (cache && now - cache.at < 20000) return cache.snapshot;
  const sealed = await get(secrets.relayURL, secrets.token);
  const snapshot = JSON.parse(unlock(sealed, secrets.key).toString('utf8'));
  cache = { at: now, snapshot };
  return snapshot;
}

module.exports = { unlock, lock, loadSnapshot };
