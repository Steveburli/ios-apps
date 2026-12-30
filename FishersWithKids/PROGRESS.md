# FishersWithKids: progress

## Build status

**Not yet compiled.** Cloud build runs were queued for hours without being given a Mac (2026-12-30). The code has only been checked by reading it. Update this section once `build.yml` is green.

## Done (written, not yet verified by a build)

- App in `FishersWithKids/`: sentence builder, Refine row, "Same as last time?", 12-card deck, two-round pass the phone, Hidden places, results, side-by-side compare, itinerary (directions, half day with Swap, Look Around, share, calendar), Our outings, `-screenshots` mode, app icon.
- `Packages/FWKKit` with XCTest cases for ranking, votes, the sentence, loading and outings.
- 40 made-up sample places, `DATA-HOOKUP.md`, `APP-STORE-LISTING.md`, `CLAUDE.md`, privacy manifest, location usage sentence.
- `FishersWithKids` added to `build.yml` and `testflight.yml`, and to `scripts/ci-screenshots.sh` (needed for screenshots).

## Choices made that you might change

- Weather is a manual "Bad weather out" switch (on by default December to February). There's no forecast; WeatherKit would be the next step.
- Drive times are estimates from straight-line distance.
- "Other" on the Who screen lets you type ages.
- A kid is one age band, so two kids in the same band count once.

## Left for the PC data hookup

Follow `DATA-HOOKUP.md`: compare the real JSON with the expected format, replace `Resources/data`, set `"sample": false`, replace the sample video links, update the two sample-data tests.

## TestFlight steps that wait for Steve

1. Wait for a green build and look through the screenshots.
2. Decide whether to merge `fwk-app`.
3. In App Store Connect, create the app record for `com.steveburlison.fisherswithkids` (the TestFlight workflow creates the App ID, but not the app record; if the App ID isn't there yet, the first run creates it and the upload fails until the record exists).
4. Push the tag `testflight-FishersWithKids-1`.
5. Paste "What to Test" from `APP-STORE-LISTING.md`. It warns testers that the places are made up.
6. Before any App Store submission: real data, a privacy policy page, a support page section, and screenshots.
