// One-time Alexa setup for Do This Now. Run on the PC:  node setup.mjs
// Makes a random token and key, then writes (none of these are committed):
//   ../relay/config.php          the token's SHA-256, for the relay on Bluehost
//   ../skill/lambda/secrets.js   address, token and key, for the Alexa skill
//   out/setup-code.html          the QR code the phone scans in Settings > Alexa
// Run it again and it reuses the same secrets. Add --new to make new ones
// (then re-upload config.php, update the skill and scan again on the phone).
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import QRCode from 'qrcode';

const here = path.dirname(fileURLToPath(import.meta.url));
const relayURL = process.env.DTN_RELAY_URL || 'https://steveburlison.com/dtn-relay/';
const outDir = path.join(here, 'out');
const savedFile = path.join(outDir, 'secrets.json');
fs.mkdirSync(outDir, { recursive: true });

let secrets;
if (fs.existsSync(savedFile) && !process.argv.includes('--new')) {
  secrets = JSON.parse(fs.readFileSync(savedFile, 'utf8'));
  console.log('Using the secrets made before (add --new for fresh ones).');
} else {
  secrets = {
    relayURL,
    token: crypto.randomBytes(32).toString('base64url'),
    key: crypto.randomBytes(32).toString('base64'),
  };
  fs.writeFileSync(savedFile, JSON.stringify(secrets, null, 2));
  console.log('Made a new token and key.');
}

const sha = crypto.createHash('sha256').update(secrets.token).digest('hex');
fs.writeFileSync(path.join(here, '..', 'relay', 'config.php'),
  `<?php\n// Made by alexa/tools/setup.mjs. Never commit this file.\nreturn ['token_sha256' => '${sha}'];\n`);
fs.writeFileSync(path.join(here, '..', 'skill', 'lambda', 'secrets.js'),
  `// Made by alexa/tools/setup.mjs. Never commit this file.\nmodule.exports = ${JSON.stringify(secrets, null, 2)};\n`);

const code = JSON.stringify({ dtnAlexa: 1, k: secrets.key, t: secrets.token, u: secrets.relayURL });
const qr = await QRCode.toDataURL(code, { errorCorrectionLevel: 'M', margin: 2, width: 420 });
fs.writeFileSync(path.join(outDir, 'setup-code.html'), `<!doctype html><meta charset="utf-8"><title>Do This Now: Alexa setup code</title>
<body style="font-family:system-ui;text-align:center;padding:32px">
<h1>Do This Now: Alexa setup code</h1>
<p>On your iPhone: Do This Now, Settings, Alexa, <b>Scan the setup code</b>.</p>
<img src="${qr}" alt="Setup code" width="420" height="420">
<p style="color:#a00">This code unlocks your list. Close this page when you're done, and don't share it.</p>
</body>`);
console.log('Wrote ../relay/config.php, ../skill/lambda/secrets.js and out/setup-code.html');
