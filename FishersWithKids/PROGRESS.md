# FishersWithKids app: progress (Lane P)

Run on 2026-12-30. Branch `fwk-app` in `Steveburli/ios-apps`. Session model Sonnet 5.6; P7 by a Haiku helper.
Minutes aren't listed per item: the items were built together.

| Item | Result | Where | Model |
|---|---|---|---|
| P0 engine written down, 31 cases from the site's code | Done | `ENGINE.md`, `tools/engine-cases.js` | Sonnet |
| P1 app skeleton and real data | Done. Skeleton came from an earlier cloud session; sample places replaced | `tools/export-data` | Sonnet |
| P2 sentence builder | Done | `Sentence/` | Sonnet |
| P3 engine, deck, cards | Done; all 31 cases give the site's cards in the site's order | `Packages/FWKKit` | Sonnet |
| P4 two rounds, hand-off, compare | Done | `Deck/`, `Results/` | Sonnet |
| P5 itinerary, directions, calendar, share, outings | Done | `Outing/` | Sonnet |
| P6 data updates | App side done. Site branch `fwk/app-data` (local, not uploaded) has `data/version.json` | `Updates.swift` | Sonnet |
| P7 privacy, listing | Done. `privacy.html` on `fwk/app-data` (not uploaded) | `APP-STORE-LISTING.md` | Haiku, checked by Sonnet |
| P8 checks | Done: build and 16 tests pass, 16 screenshots read against the spec | runs 52851953098, 52852441032 | Sonnet |
| P9 TestFlight | Waiting for Steve's yes | | |

**READY FOR TESTFLIGHT**

Not checked: opening with no connection on a real phone (the data is bundled and every network call may fail quietly, but it wasn't run offline), and tapping through both rounds by hand (the screenshot run drives both rounds through the app's own code).

## Choices made, and differences from the spec

- Data comes from `fwk/all-together`, which holds `fwk/routes` plus the newer camping and drive-time fixes. `fwk/app-data` is based on it too.
- Look Around is Apple's. The site's Look Around page isn't live yet.
- No place has a photo in the data, so every card shows the colored placeholder.
- `scripts/ci-screenshots.sh` also lists FishersWithKids, one shared file beyond the two workflow lists.
- Weather comes from Open-Meteo with the spot rounded to one decimal.
- The repo is public, so the bundled data (including age ratings and walking routes the live site doesn't show yet) is public.

## For Steve

- Say whether to send build 1 to TestFlight, and whether the App Store Connect app record exists.
- Before submitting for review: upload `privacy.html`, and check Open-Meteo's log terms for the App Privacy answer.
- Upload `data/version.json` together with the newer site data, never on its own.
