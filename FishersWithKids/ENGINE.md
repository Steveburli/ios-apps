# The plan engine

The app ranks places with the website's own rules (`js/home.js`, `js/island-kids.js`, `js/island-open.js`, `js/shared.js`, F12 and later). This file writes them down. `tools/engine-cases.js` runs the site's code on the site's data and writes the expected results to `Packages/FWKKit/Tests/FWKKitTests/Resources/engine-cases.json`; FWKKit must pass every case.

Source used: the FishersWithKids folder, branch `fwk/all-together`, commit `f4d7d48` (it contains `fwk/routes` 21e5c59).

## Which places count

1. A category's places come from `data/kids/<category>.json`, plus `data/kids/indy/<category>.json` when it exists and the category is camping.
2. A place must be on the Fishers island (`island = "fishers"`). Camping also takes `"indy"` and `"none"` (farther campgrounds).
3. Every switch named in `on`, and in `catOn[category]`, must be on in `kids-switches.json`.
4. Worship: a picked faith keeps places whose `wf.o` matches, or `wf.l` for a language.

## Open then

Each place gets 2 (posted hours say open), 1 (can't tell) or 0 (no). 0 is dropped.

| Step | Result |
|---|---|
| A label says closed for or until, permanently or temporarily closed, reopens, or closed for the season | 0, with the label |
| Splash pads when no day asked about is May 15 to Oct 14 | 0, "Closed for the winter" |
| The place's island twin (`ref`) is closed (`closed_until`), or off-season and the first day is today | 0, "Closed then" |
| No twin, or no hours for it in `hours.json` | 1, "Hours not confirmed, check before you go" |
| No open block overlaps any day asked about | 0, "Not open then" |
| Otherwise | 2: "Open now", "Open today", "Open Sat, Sun", "Open every day", "Open Sat, Jan 16" |

"Right now" needs the block to cover now plus the drive plus 60 minutes.

Hours (`hours.json`): a place listed in `parks` is open sunrise to sunset every day. `from`/`until` limit the dates, `on` overrides one date, `spans` swap the week for a date range, `firstFriday` replaces the first Friday. On holidays (Jan 1, Jul 4, Dec 24, 25, 31, Easter, Memorial Day, Labor Day, Thanksgiving, and MLK and Presidents' Day for libraries) a place without `everyDay` or an `on` entry counts as unknown. Times are Fishers time.

Days asked about: now and today run from the current minute to midnight. This week is seven days. This weekend is Saturday and Sunday, or just today on a Sunday before 5 PM. A picked date is the whole day, or morning 6–12, afternoon 12–5, evening 5–10. The app's "Tomorrow" is a picked date.

## Drive

`max(3, round(4.1 × miles^0.75))` minutes, straight-line miles. Campgrounds marked `island: "none"` use their stored `drive`.

## Ages

Kids are letters: `b` under 1, `t` 1–2, `p` 3–5, `g` 6–10, `w` 11–12, `n` 13–17.

- No kids picked, or no `age_bands`: neutral (0).
- `age_hard_limit` true and a picked kid is missing from `age_bands`: dropped.
- Fit rank: every kid 2, some 1, none −1. With two or more kids, every kid and separate toddler and big-kid areas in `age_zones`: 3.

## Order

1. Open (2 before 1).
2. Fit rank, highest first.
3. Score, highest first: `(stars or 3) × sure − drive/8`, where `sure` is 1 for high confidence, 0.6 for low, 0.8 otherwise, and 0.6 when unrated. Bad weather adds 2 to places tagged `indoors`, for Right now and Today only. Bad weather is rain or snow, below 35°F or above 90°F.
4. Shorter drive, then the name's letters, digits and spaces in lower case, then the id.

Daycare, drop-off care, classes, haircuts, worship and volunteering are searches: open first, then fit, then nearest.

## What the app adds (not on the website)

These come from FWK-APP-SPEC.md; `engine-cases.js` applies them the same way.

- The deck is the first 12.
- How far: drop places over 15 or 30 minutes.
- Home by: drop a place when `home by − (12 door + 2 × drive + 5 + 60)` is earlier than now (Right now, Today) or midnight (other days). Searches ignore it.
- Refine: Free, Indoors and Stroller-friendly keep places tagged `free`, `indoors`, `stroller`.
- Never: swiped-away places are dropped.
- Recent: places picked in the last 14 days go to the back.
- Surprise me: the five quick answers together (playgrounds, the season's indoor playgrounds or splash pads, eat and play, library, museums), at most 2 in a row and 4 in all from one category. A place in two of them counts for the first.
- "Right now" means leaving now, so a place with known hours must cover the drive plus 60 minutes.

## Nap Math on a card

Home for nap (12:30), dinner (5:30) or bedtime (7:30): the first one reachable gives "Leave by", rounded down to 5 minutes, using `12 + 2 × drive + 5 + 60` minutes. From now for Right now and Today, from midnight for other days. Searches show none.

## Half a day

Within 10 minutes of the pick: eat-and-play and treat places that are open then and allowed by age rules, ordered by `(stars or 3) − drive/5`. Not for searches or food picks.
