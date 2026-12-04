# Do This Now on Alexa: setup

Option A from `../ALEXA-PLAN.md`, picked on 2026-12-04: a private Alexa-hosted skill, plus a one-file relay on steveburlison.com.

```
iPhone --locked snapshot--> steveburlison.com/dtn-relay/ <--reads-- Alexa skill <--> Echo
```

## What's here

| Folder | What it is | Where it goes |
|---|---|---|
| `relay/` | `index.php`, `.htaccess`, `data/.htaccess` | Bluehost: `public_html/dtn-relay/` (the folder that serves steveburlison.com), plus `config.php` from setup |
| `skill/lambda/` | The skill's code (`index.js`, `answer.js`, `relay.js`, `package.json`), plus `secrets.js` from setup | Alexa developer console, Code tab |
| `skill/skill-package/` | The voice model (`interactionModels/custom/en-US.json`) and `skill.json` | Alexa developer console, Build tab, JSON Editor |
| `skill/test/` | Tests: `node --test skill/test/answer.test.js` | stays here |
| `tools/setup.mjs` | Makes the secrets and the QR code | stays here |

Secrets (`relay/config.php`, `skill/lambda/secrets.js`, `tools/out/`) are git-ignored, because this repo is public. Keep `tools/out/secrets.json`: rerunning setup reuses it.

## Steps

1. **Secrets.** In `alexa/tools`: `npm install`, then `node setup.mjs`.
2. **Relay.** cPanel, File Manager, Show Hidden Files, then make `dtn-relay` in the steveburlison.com web folder and upload `index.php`, `.htaccess`, `config.php` and `data/.htaccess` (in a `data` folder). Check: opening https://steveburlison.com/dtn-relay/ in a browser says `{"error":"no"}`.
3. **Amazon Developer account** (Steve): sign in at developer.amazon.com with the same Amazon account the Echos use.
4. **Skill.** In the Alexa developer console: Create Skill, name "Do This Now", English (US), Experience: Other, Model: Custom, Hosting: **Alexa-hosted (Node.js)**, template: Start from scratch.
   - Build tab, Interaction Model, JSON Editor: paste `skill-package/interactionModels/custom/en-US.json`, then Save and Build.
   - Code tab: replace `index.js` and `package.json`, add `answer.js`, `relay.js` and `secrets.js`, then Deploy.
   - Test tab: switch testing to **Development**, then type "ask do this now what I should do".
5. **Phone.** Open `tools/out/setup-code.html` on the PC. On the iPhone: Do This Now, Settings, Alexa, Scan the setup code. "Last sent" should show "just now".
6. **Echo.** "Alexa, ask Do This Now what I should do." In each room with an Echo: "Alexa, tell Do This Now this is the family room."
7. **"Alexa, what should I do now?"** (no skill name): in the Alexa app, add a Routine with that phrase and the action Custom: "open do this now".

## Freshness

The phone sends after any change (20 seconds after things settle), when you leave the app, and on iOS background refresh (a few times a day, when iOS allows). Alexa says so when the copy is over 3 hours old.

## Changing things later

- The sentences and ranking come from the phone (Kit `Voice.swift`). The skill copies the room boost (60) and the "nothing fits" sentences; keep `skill/lambda/answer.js` in step with `Voice.swift`.
- New room words: add them to `Spot.roomWords` in `Voice.swift` (the phone sends them) and to the ROOM slot in `en-US.json`.
- New secrets: `node setup.mjs --new`, re-upload `config.php`, replace `secrets.js` in the skill, and scan again on the phone.
