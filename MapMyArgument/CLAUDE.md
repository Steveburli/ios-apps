# Map My Argument

An iPhone app and a website that turn an argument into a building and stress-test it. Started 2026-11-25 from Steve's 2017 notes ("MapMyArgument.com"): physics-style argument maps where weak foundations make the tower lean and topple, sources counted I / II / IXI, belief clouds, termites for confidence without knowledge, wind and earthquake tests, perspective combat, and comparing maps with a friend.

## Layout

- `web/`: the website, plain HTML/CSS/JS with no build step and no server. `js/engine.js` (scoring, the reference), `js/catalog.js` (topics and the example maps, the single source for both apps), `js/tower.js` (the SVG building and its animations), `js/cartoon.js` (the two arguing figures), `js/app.js` (screens: home, build, map, rate, compare, how; picked by `#hash`). Maps are kept in localStorage (`mma.v1`).
- `web-old/`: the forwarding page at the old GitHub address.
- `Packages/ArgumentKit`: Foundation-only Swift logic plus XCTest. `Models.swift` (the same JSON shape as the website, decoded leniently), `Engine.swift`, `Compare.swift` (also `ShareCode`), `Catalog.swift` (generated).
- `MapMyArgument.xcodeproj` is an Xcode 16 synchronized-folder project (objectVersion 77). Files added under `MapMyArgument/` join the app target automatically; never edit `project.pbxproj` just to add a file. On Windows, new files under `MapMyArgument/Build` need `git add -f`: the repo's `build/` ignore rule matches that folder there.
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
- Share codes (`MMA2.` + base64url of DEFLATE-packed JSON, with default values left out) must stay readable by both apps, and so must the older `MMA1.` (plain JSON). Add fields with defaults, in `slim` in both `engine.js` and `Compare.swift`; never rename one or change a default.
- Opponents act only on what the person entered (source kinds, leans they assigned, premises they marked "would reject"). The app never decides on its own what a political group believes.
- Nothing is sent anywhere. Sharing is a link with the whole map after the `#` (browsers never send that part to the server), which the person sends themself.
- Swift 5 language mode, iOS 18, iPhone portrait, light and dark.
- `-screenshots <screen>` opens one screen with sample data: home, build, survey, map, test, combat, system, edit, friend, rate, compare, how (`Support/Screenshots.swift`).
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

## Sharing by link, safe edits and From friends (2026-12-24)

From the Dec 10 committee review's top fixes 1 to 3, plus Steve's picks (website for sharing, app for building; a two-person tool first):

- **Links.** Both apps send a message with `site#m=MMA2.…`. A friend opens it on the website, sees the tower and rates it with no app. Their answer comes back as a link too. If the owner's map isn't in that browser, the site's `answer` view offers `mapmyargument://open#m=…` (the app's URL scheme, `Config/Info.plist`) or copying the link. `web/js/deflate.js` packs codes because the browser's own CompressionStream is asynchronous and copying has to happen inside the tap.
- **Tests stay in view.** Starting a test scrolls the tower to the top and hides the buttons until it's over; the next test rebuilds the tower by itself.
- **Edits.** Changing a position or sources (`viewEdit`, `EditMap`) works on the map itself. The draft is only ever a new map, and starting over asks first.
- **From friends.** Friends' maps live in their own list (`friends`), read-only. Ratings in progress (`rates` / `ratings`) are saved as you go.
- **Checked:** 18 Swift tests, 24 website tests, the cloud build and all its screenshots, and a two-person click-through of the website at phone size. Not yet on a real iPhone.

## The website's address (moved to mapmyargument.com, 2026-12-29)

- **New home:** https://mapmyargument.com on Steve's Bluehost account (site id 19260621, "Empty Environment", folder `~/public_html/website_2f716bca`, server IP 50.6.253.4). The domain is registered at Namecheap and uses nameservers `ns1.bluehost.com` and `ns2.bluehost.com`. `Move.SITE` in `web/js/move.js` and `ShareCode.site` in `Compare.swift` name it; a website test checks that they agree.
- **State on 2026-12-29:** live. The nameservers point at Bluehost, AutoSSL issued the certificate (bare domain and www), http and www redirect to https://mapmyargument.com, and the two-person test passes there. The forwarding page below was published at the old address on 2026-12-31 (workflow run 53080035762) and checked in real Chrome: an old `#m=` link opens here, and a saved map and an unfinished one carry over once. GitHub lets browsers keep the old page for 10 minutes, so a change there shows up late for someone who was just on it.
- **Old address:** https://steveburli.github.io/ios-apps/map-my-argument/ must keep working: links already sent and the first iPhone build (202612290253) use it. `web-old/` is a forwarding page for it, published by hand with `.github/workflows/mapmyargument-site.yml` ("Map My Argument old address"), only once the new address works over https. It needs the repo to stay public (free GitHub plan).
- **Saved maps** are kept per web address, so the forwarding page sends them along: `#moved=<packed store>&then=<old hash>`. `web/js/move.js` packs, reads and merges; `moveIn` in `app.js` saves them once (`moved` in the store), so a map deleted at the new address doesn't come back. They're added by themselves only when the browser says the visitor came from the old site; otherwise the home page asks.
- **Uploading a change** (after Steve says yes): commit, `git archive --format=zip HEAD:MapMyArgument/web . ':(exclude)tests'`, then Bluehost → Websites → Map My Argument → Files & Access → File Manager: upload to `~/mma-upload` and extract into the folder above.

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
## Ideas not built yet

- Public polling: "how strong is this from the perspective of others", filtered by group. Needs a server to collect ratings.
- Matching with a stranger who disagrees, shared maps on the site, posting to social networks.
- Universal links so `mapmyargument.com/#m=…` opens the app.
