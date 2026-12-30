# FishersWithKids

A native SwiftUI (iOS 18+, iPhone, portrait, light and dark) app that helps parents in Fishers, Indiana decide where to take their kids. They fill in a sentence, both parents swipe a short deck by passing the phone, and the app shows what they agree on and a plan for the outing. Everything stays on the phone: no accounts, sign-in or analytics.

The place data is the website's own, bundled by `tools/export-data`. The plan engine is a port of the site's; see `ENGINE.md`.

## Layout

- `FishersWithKids.xcodeproj` is an Xcode 16 synchronized-folder project. Never edit `project.pbxproj` just to add a file.
- `Packages/FWKKit` holds Foundation-only logic plus XCTest:
  - `Models`, `Catalog` (reads the site's files from `Resources/data`, or a downloaded copy), `Updates`
  - `Hours`: opening hours, ported from the site's `island-open.js`
  - `Query`: who/what/when/where, Indiana time, the sentence, towns
  - `Ranker`: the engine (`Engine`): what's dropped, the order, the Surprise me mix, Widen it
  - `Votes`: Love / Like / Nope / Never (same saved values as Mutual) and the results tiers
  - `Outing`: Nap Math, visit times, second stop, share text
- `FishersWithKids/`: `App/`, `Sentence/`, `Deck/` (swipe stack copied from Mutual, hand-off), `Results/`, `Outing/`, `Support/`.

Code copied from Mutual and Fishers Guide is a copy, not a link.

## Data

- Refresh the bundled copy: `node tools/export-data <site folder>` (today: the site's `fwk/all-together` branch).
- Remake the engine cases from the same folder: `node tools/engine-cases.js <site folder>`. They must pass in `EngineCasesTests`.
- The app downloads changed files listed in `https://fisherswithkids.com/data/version.json`, made with `node tools/data-version.js <site folder>` and uploaded with the data. Until it's there, the app uses its bundled copy.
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
