# Map My Argument

An iPhone app and a website that turn an argument into a building and stress-test it. Started 2026-11-25 from Steve's 2017 notes ("MapMyArgument.com"): physics-style argument maps where weak foundations make the tower lean and topple, sources counted I / II / IXI, belief clouds, termites for confidence without knowledge, wind and earthquake tests, perspective combat, and comparing maps with a friend.

## Layout

- `web/`: the website, plain HTML/CSS/JS with no build step and no server. `js/engine.js` (scoring, the reference), `js/catalog.js` (topics and the example maps, the single source for both apps), `js/tower.js` (the SVG building and its animations), `js/cartoon.js` (the two arguing figures), `js/app.js` (screens: home, build, map, rate, compare, how; picked by `#hash`). Maps are kept in localStorage (`mma.v1`).
- `Packages/ArgumentKit`: Foundation-only Swift logic plus XCTest. `Models.swift` (the same JSON shape as the website, decoded leniently), `Engine.swift`, `Compare.swift` (also `ShareCode`), `Catalog.swift` (generated).
- `MapMyArgument.xcodeproj` is an Xcode 16 synchronized-folder project (objectVersion 77). Files added under `MapMyArgument/` join the app target automatically; never edit `project.pbxproj` just to add a file.
- `MapMyArgument/App`: `Store` (@Observable; saves maps, source trust, name and the unfinished draft as JSON in UserDefaults under `maps.v1`; owns the navigation path, the map being rated and the open comparison).
- `MapMyArgument/Map`: `TowerView` (the building, drawn in the website's 640 × 560 coordinates and scaled), `MapScreen` (tests, diagnostics, outline, knowledge chart, sharing).
- `MapMyArgument/Build`: `BuildFlow` (the seven-step survey) and `ClaimEditor`. `MapMyArgument/Compare`: `RateFlow`, `CompareView`, `HowView`. `MapMyArgument/Home`.
- `tools/make-fixtures.mjs` writes the shared engine cases; `tools/gen-swift-catalog.mjs` writes `Catalog.swift` from `web/js/catalog.js`.

## Commands

```bash
node --test MapMyArgument/web/tests/*.test.mjs        # website engine + shared cases
node MapMyArgument/tools/make-fixtures.mjs            # after a deliberate rule change
node MapMyArgument/tools/gen-swift-catalog.mjs        # after editing web/js/catalog.js
cd MapMyArgument/Packages/ArgumentKit && swift test
xcodebuild -project MapMyArgument/MapMyArgument.xcodeproj -scheme MapMyArgument -destination 'generic/platform=iOS Simulator' build
```

## Rules

- The two engines must agree. Change `web/js/engine.js` first, regenerate the fixtures, then change the Swift engine until `swift test` passes. ENGINE.md lists every number.
- Share codes (`MMA1.` + base64url JSON) must stay readable by both apps. Add fields with defaults; never rename one.
- Opponents act only on what the person entered (source kinds, leans they assigned, premises they marked "would reject"). The app never decides on its own what a political group believes.
- Nothing is sent anywhere. Sharing is a code the person copies or sends with the share sheet.
- Swift 5 language mode, iOS 18, iPhone portrait, light and dark.
- `-screenshots <screen>` opens one screen with sample data: home, build, survey, map, test, combat, system, rate, compare, how (`Support/Screenshots.swift`).
- Commit, push, or change signing and the bundle ID only when the user asks.

## Status (2026-11-25)

First version of both, plus belief systems (2026-12-02). The website was clicked through end to end in a headless browser (build, stress tests, opponent, share, rate on a second "phone", compare, linking two maps). The latest cloud Mac build passed: 16 Swift tests including the shared engine cases, the Simulator build with no Swift warnings, and 11 screenshots. Nobody has looked at those screenshots yet, and the app hasn't run on a real iPhone.

## Belief systems (2026-12-02)

A reason can rest on another of your maps (`Claim.link`). It gets that map's score as support, and every stress
test runs on the maps underneath too (`linkScores` in both engines). The map screen says what a map rests on and
what rests on it; the tower draws a linked map as a small building under the pillar, labeled with its score. A
shared code keeps the link, but the friend usually doesn't have that map, so it holds nothing up for them.

## The argument as a cartoon, and revising (2026-12-02)

An opponent's attack plays as two stick figures (you and them) trading lines in speech bubbles: `web/js/cartoon.js`
and `Map/ArguingScene.swift`, which share the same script (your protest when a premise is knocked out, your last
word when the tower stands or topples). The words still come from the engine's combat lines; the full transcript
stays below. After any test, each claim that fell offers Shore it up (edit), I'm less sure now (−20%), Drop it, and
Rethink my position when the tower toppled, which is the notes' "decide after if you want to revise your position".

## Next up (planned 2026-12-03, not started)

1. **Friends push back, not just rate.** In the rating flow (web `js/app.js` `viewRate` step 1, app `Compare/RateFlow.swift`), let the friend object to any claim: an optional text, plus chips for common fallacies that fill in the start of it. Store each objection as a counter on that claim in the friend's rating map (`receive()` / `Store.receive` currently clears counters, which is fine; the friend adds new ones). In the comparison (web `viewCompare`, app `CompareView`), show their objections on the matched claims, and when it's my own map (`canAdopt`) offer "Add to my map as a counter-argument", which appends an unanswered counter (strength 3, skip duplicates by text) to my claim. No engine change, so the shared fixtures stay as they are. Put the fallacy list in `web/js/catalog.js` as `FALLACIES` and extend `tools/gen-swift-catalog.mjs` to write `Catalog.fallacies`:
   - Cherry-picked: This only counts the facts that agree.
   - Correlation, not causation: Two things happening together doesn't mean one causes the other.
   - Just an anecdote: One story isn't a trend.
   - Appeal to authority: Someone important saying so isn't evidence.
   - Slippery slope: It doesn't follow that one step leads all the way to the worst case.
   - Straw man: That argues against a weaker version of the other side.
   - False choice: There are more than two options here.
   - Circular: This assumes what it's trying to prove.
2. **App Store listing**: `MapMyArgument/APP-STORE-LISTING.md` in the same format as `MutualSwipe/APP-STORE-LISTING.md` (name with backups, subtitle, promotional text, description, keywords, privacy answers: no data collected, What to Test).
3. **Put the website online**: the repo is public and GitHub Pages is off. Add a workflow that deploys `MapMyArgument/web` to Pages on pushes to `main` that touch it, plus a `privacy.html` the App Store listing can link to. Steve has to turn Pages on (Settings → Pages → Source: GitHub Actions) and decide on the mapmyargument.com domain; ask before anything goes public.

## Ideas not built yet

- Public polling: "how strong is this from the perspective of others", filtered by group. Needs a server to collect ratings.
- Matching with a stranger who disagrees, shared maps on the site, posting to social networks.
- Universal links so `mapmyargument.com/#m=…` opens the app.
