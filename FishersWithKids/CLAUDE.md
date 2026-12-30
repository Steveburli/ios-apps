# FishersWithKids

A native SwiftUI (iOS 18+, iPhone, portrait, light and dark) app that helps parents in Fishers, Indiana decide where to take their kids. They fill in a sentence, both parents swipe a short deck by passing the phone, and the app shows what they agree on and a plan for the outing. Everything stays on the phone: no accounts, sign-in or analytics.

**The place data is made-up sample data.** See `DATA-HOOKUP.md`. Don't ship to the App Store until it's replaced.

## Layout

- `FishersWithKids.xcodeproj` is an Xcode 16 synchronized-folder project. Never edit `project.pbxproj` just to add a file.
- `Packages/FWKKit` holds Foundation-only logic plus XCTest:
  - `Models`, `Catalog` (`PlaceSource` protocol, `FolderPlaceSource` reads `Resources/data`)
  - `Query`: who/what/when/where, time slots (Indiana time), the sentence, towns and ZIPs
  - `Ranker`: what's dropped, the order, the Surprise me mix, Widen it, leave-by
  - `Votes`: Love / Like / Nope / Never (same saved values as Mutual) and the results tiers
  - `Outing`: nap verdict, half-day second stop, share text
- `FishersWithKids/`: `App/` (entry, `AppModel`), `Sentence/`, `Deck/` (swipe stack copied from Mutual, hand-off), `Results/` (compare, detail), `Outing/` (itinerary, Look Around, calendar, past outings), `Support/`.

Code copied from Mutual and Fishers Guide is a copy, not a link. Changes there don't arrive here.

## Choices made in version 1

- A kid is one age band. "Age rule" means `age_hard_limit`; `age_bands` only affects order and the card's age lines.
- Order: confirmed hours, then suits every kid, then score (one star = 20 minutes of driving, plus an indoor boost in bad weather for Right now / Today).
- Days run 9 AM to 8 PM. Right now means leaving now.
- Naps: 1–3 PM for babies and toddlers, plus 9:30–10:30 for babies.
- UserDefaults keys: `fwk.never.v1`, `fwk.outings.v1`, `fwk.last.v1`.

## Rules

- Swift 5 language mode is deliberate.
- Location is When In Use only, asked for only when someone taps Near me.
- Keep vote names and saved values the same as Mutual's.
- Videos open in the browser. Never embed them.
- Commit, push, or change signing or the bundle ID only when the user asks. Never push a `testflight-` tag without being asked.

## How this repo is worked on

Code is edited without a local compiler. Check it on a cloud Mac:

```bash
gh workflow run build.yml --ref <branch> -f app=FishersWithKids                       # tests + Simulator build
gh workflow run build.yml --ref <branch> -f app=FishersWithKids -f screenshots=true   # after UI changes
```

Read `report-FishersWithKids` (`errors.txt`, `screens/`, `app-log.txt`). Screenshots use `-screenshots <screen>` (see `Support/Screenshots.swift`) with a fixed June Saturday.

## Status

See `PROGRESS.md`.
