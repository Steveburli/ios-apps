# Do This Now on Alexa: plan

*Written 2026-12-04. **Steve picked Option A (Bluehost relay) the same day.** It is built and tested on the PC (see `alexa/README.md` for the setup steps); nothing has been uploaded or signed up for yet.*

## What you asked for

"Alexa, what should I do now?", "what should I do next?" and "I'm in the family room and I have 20 minutes, what should I do?" Alexa looks at your priority list, how long each thing takes and where you are, and says the one best thing.

## How the app picks a task today

- **Tasks** come mostly from iPhone Reminders. Each reminder that passes your filters becomes a Do This Now task, with its priority setting the starting tier.
- **"Tell me what to do"** runs the recommender in `DoThisNowKit/Engine.swift`. It scores each task by tier and its spot in the tier, deadline and how mad you'd be if it slipped, how long it's waited, and whether you can finish it in the time you have. It only offers tasks that can be done where you are (Home, Computer, Phone, Office, Out and about), and it bundles errands into a trip and little house jobs into a sweep.
- **Time you have** is either what you pick or "until the next thing on my day" (work, an event, a meeting, a block, dinner, bed).
- **How long things take** comes from the Track tab: your last 20 timings with outliers left out, then the task's own estimate, then a guess from the words in the title.

## The hard part: the data is on your phone

Alexa runs in Amazon's cloud. Do This Now keeps your tasks only on your iPhone (only trips sync, through iCloud). Alexa can't reach your phone, iPhone Reminders or iCloud, and it can't run Siri Shortcuts. "Alexa → Shortcuts" isn't possible.

So the phone has to send something to a place on the internet that an Alexa skill can read. The phone does all the thinking ahead of time: for each place and for 10, 15, 20, 30, 45, 60, 90, 120 and 180 minutes, it ranks the best five answers and writes the sentence to say. That bundle is the **snapshot** (already built, see "What's built" below). The skill only looks up the right answer, which keeps it tiny and makes it give the same answer the app would.

```
iPhone (Do This Now)  --snapshot, locked-->  small relay  <--reads--  Alexa skill  <--talks-->  Echo
```

### What Alexa can and can't do

- **Your own skill stays private.** A custom skill you leave in "development" works on every Echo signed in to your Amazon account, with no Amazon review and nobody else able to use it.
- **The exact words.** A custom skill needs a name in the sentence: "Alexa, ask Do This Now what I should do." To say just "Alexa, what should I do now?" you add an Alexa Routine with that phrase that opens the skill (Routine action "Custom" with the text "open do this now"; check it works with a development skill when we test).
- **Rooms for free.** Each Echo has its own device ID, so the skill can learn "the family room Echo" once and treat a question asked there as "I'm in the family room."
- **Follow-ups.** After an answer, "something else" gives the next one, and "I have 20 minutes" or "I'm in the kitchen" narrows it.
- **Freshness.** The answer is only as new as the last snapshot. The app sends one whenever you change something, when you leave the app, and whenever iOS lets it refresh in the background (a few times a day). A reminder added on your Mac or by Julia shows up after the phone app next runs. If the snapshot is more than 3 hours old, Alexa says so.

## The options

All three use an **Alexa-hosted skill**: Amazon runs the skill's code for free (it includes a small server and storage), so no AWS account is needed for the skill itself. You'd need a free **Amazon Developer** account, signed in with your personal Amazon account (the one your Echos use). The choice is where the relay lives.

### Option A: relay on your Bluehost hosting (recommended)

A single small PHP file in its own folder on steveburlison.com (outside WordPress, so Coming Soon doesn't block it). The phone sends the locked snapshot to it; the skill reads it with a secret key.

- **Cost:** $0 more (you already pay for Bluehost).
- **Accounts:** Amazon Developer (free). Nothing new on Bluehost.
- **Privacy:** the snapshot is locked (AES-GCM encryption) on the phone with a key only the app and the skill know, so the file on Bluehost is unreadable. Amazon hears the question and the answer, like any Alexa skill.
- **Work:** about a day. Lowest moving parts.
- **Downside:** Bluehost is shared hosting, so a slow day there means a slow answer.

### Option B: relay on Cloudflare (free tier)

A tiny Cloudflare Worker with key-value storage.

- **Cost:** $0 (the free tier covers this many times over).
- **Accounts:** Amazon Developer plus a new Cloudflare account.
- **Privacy:** same locked snapshot as A.
- **Work:** about a day. Faster and more reliable than Bluehost, one more account to keep.

### Option C: all on your own AWS account

Skill code on AWS Lambda, snapshot in DynamoDB, an API Gateway address the phone sends to.

- **Cost:** about $0 inside AWS's free tier, but AWS needs a credit card and bills if something runs away (we'd set a $1 budget alert).
- **Accounts:** Amazon Developer plus a new AWS account.
- **Privacy:** same locked snapshot.
- **Work:** about two days. More setup and more to maintain.
- **Upside:** it doubles as hands-on AWS practice for your career plan's AWS skills (Lambda, DynamoDB, API Gateway, IAM), and it could be a portfolio piece.

### Not recommended

- **iCloud (CloudKit) as the relay:** Alexa could only read iCloud's public database, which would mean putting your tasks there, and it's the most complicated to set up.
- **Alexa reading Reminders directly:** Alexa has no way into iCloud Reminders.
- **Moving tasks into Alexa's own lists:** you'd lose tiers, Track timings and the whole recommender.

## What's built (on this branch, no accounts needed)

- **The "what to do" logic for voice** (`DoThisNowKit/Voice.swift`). It takes the minutes you have and where you are, including rooms ("family room", "kitchen", "garage", "yard", "home office" and more), runs the same recommender as "Tell me what to do", lifts tasks whose title or notes mention that room above others in the same tier (not above a higher tier), and writes the sentence to say. It understands "20 minutes", "twenty-five mins", "half an hour", "an hour and a half" and so on, and "next" skips the task you're in the middle of.
- **The snapshot** (`DoThisNowKit/VoiceSnapshot.swift`), the ranked bundle the skill would read, plus today's coming fixed points so "until the next thing" still works later.
- **Siri, today:** a "What should I do now?" action. Say "Hey Siri, ask Do This Now what to do" or "What should I do in Do This Now". In the Shortcuts app you can set the minutes and the place, so you can make your own "I'm in the family room" shortcut. It needs no account and works as soon as it's in a TestFlight build.
- **Tests** for all of the above (`Tests/VoiceTests.swift`).

Tip: to make the room boost work, put the room in a reminder's title or notes ("Sort toy bins, family room").

## Built for Option A (2026-12-04)

- `alexa/relay/`: the one-file PHP relay. It only accepts requests carrying the secret token and stores the locked snapshot where the web can't reach it.
- `alexa/skill/`: the Alexa-hosted skill (Node.js) and its voice model: "what should I do", "what's next", "I'm in the kitchen and I have 20 minutes", "something else", "this is the family room" (remembers each Echo's room). 11 tests pass, and a run with the real Alexa SDK answered correctly.
- `alexa/tools/setup.mjs`: makes the token and key, the relay's `config.php`, the skill's `secrets.js` and the QR code for the phone.
- In the app: Settings > Alexa (scan the code, Send now, Turn off). It sends a locked snapshot after changes, when leaving the app and on background refresh. Not compiled yet (no Swift on the PC).

## What happens after you pick

1. You make the free Amazon Developer account (and the Cloudflare or AWS account for B or C). I'll walk you through it.
2. I build the relay and the skill, and in the app: a Settings > Alexa switch (off by default), the encryption key, and sending the snapshot.
3. You try it on an Echo, and I set up the Routine for "Alexa, what should I do now?"
4. Before the App Store release, the privacy page needs a line about this, since tasks would leave the phone (locked) when the switch is on.

Later, if you want it: "Alexa, I did it" to tick the task off from the kitchen.
