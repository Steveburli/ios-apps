# Mutual (Mutual Swipe)

A native SwiftUI (iOS 18+, iPhone, portrait, light and dark) version of the user's "Mutual Swipe" Claude artifact. People swipe on shared decks of options: date nights, recipes, movies, restaurants, trips, anything. Then the app shows what everyone agrees on. The artifact stored data with claude.ai. This version stores it in **iCloud with CloudKit sharing**. The artifact's "Ask Claude for ideas" panel is left out of version 1.

## How sharing works

- A **group** is one CloudKit record zone. The owner's private database holds it, and it's shared as a whole with a zone-wide `CKShare`. Everyone in a group sees all of its decks.
- Record types and fields are listed in `Sync/Records.swift`:
  - `Group` (record name `group`)
  - `Deck`
  - `Card` (`deck` reference, `.deleteSelf`)
  - `Player`
  - `Pick` (`card` reference, `.deleteSelf`)
  - `Answer` (`deck` reference, `.deleteSelf`)
  - `Photo` (`card` reference, `.deleteSelf`; the image is an Asset)
- A **Photo** is one picture on a card, named `photo_<id>`. Anyone in the group can add up to 6 per card (`CardPhotos.limit`) from their photo library or camera, or remove one. Photos are shrunk to 1280 px and kept as files in Application Support/card-photos (`Sync/PhotoFiles`). A card shows its added photos first, else its ready-made deck photo (only the HelloFresh deck has any, see `PHOTO-SOURCES.md`); on the swipe card, tapping the left or right of the photo flips between them. The card sheet has "Find photos in Google Maps", which opens a search for the place so you can browse its Vibe and Food & Drink photos.
- A **Pick** is one person's vote on one card, stored as its own record named `pick_<card>_<player>`. Two people swiping at once never overwrite each other.
- **Vetting and rounds.** A deck's first pass is its vetting: plain picks with no `roundID`. A **round** (`Deck.roundID`) is a quick pick for right now. Its votes are separate picks named `pick_<card>_<player>_r<round>`, the down swipe reads "Not tonight", and starting a new round saves the winner to `roundHistory`, then deletes the old round's picks. `Rounds.plan` picks the round's cards: a vetted deck uses the cards everyone liked. A chain (`roundChain`) goes on to other decks, narrowed by each winner's title (`roundFilter`). "Never, for good" sets `Card.retiredAt`, which hides the card everywhere until someone brings it back.
- **Deck questions.** `Deck.questions` (a String List of small JSON strings, `FormQuestion`) is a short form people answer before they swipe: text, pick one, yes/no, date, "Your ideas", or "When you're busy" (`BusyTime` list saved as JSON in the answer: day, start and end minutes, `BusyLevel` light/home/full (saved as "light", "home", "full"), note; `Sheets/BusyField` is the picker; text typed before a question became this kind still shows). `MutualKit/Forms.swift` has the logic and the ready-made Trip, Dinner out and Night out sets. Each person's answers are one `Answer` record named `answer_<deck>_<player>`. Anyone can fill in anyone's answers (`filledBy`); they count as confirmed only when the person saves their own (`confirmedAt`). Confirming turns each "Your ideas" line into a card with a Love from that person (an idea matching an existing card's title just gets the Love), and `ideasMade` remembers them so a deleted idea card isn't made again. Everyone in the group sees all answers. A deck with questions opens the form once per launch until the person confirms.
- Deleting a deck cascades through the references on the server. Picks reference their card, not the deck, which keeps them under CloudKit's limit of 750 `.deleteSelf` references per target.
- **Players** are names inside a group, not iCloud identities. That keeps the artifact's pass-the-phone mode working. Each phone remembers "who's swiping" per group in UserDefaults (`Session`).
- **Picking a name** (Dec 2026): on a phone that hasn't picked a name in a shared group, "Who's swiping?" leads with "Add your name". Picking or typing a name this phone hasn't used (`Session.knows`, kept in UserDefaults) asks first, because swipes would replace that person's votes.
- **Join code** (Dec 2026): "QR code" sets the share's `publicPermission` to read/write for 24 hours (`SwipeGroup.openUntil`, on the owner's phone only). `CloudStore.closeExpiredJoinCodes` runs after each refresh and in a background app refresh. iCloud removes everyone who joined with the code when `publicPermission` goes back to `.none`, so if anyone did (`joinedByCode`), the owner is asked instead of it closing by itself. Not tried between real phones yet.
- `Sync/CloudStore` is local-first. A JSON cache lives in Application Support, and two `CKSyncEngine`s do the syncing: one for the private database (groups you own) and one for the shared database (groups shared with you). Conflicts resolve as last writer wins: on `serverRecordChanged` it takes the server's change tag and saves again.
- The owner invites people with `UICloudSharingController` (`Sync/SharingPresenter`). Invitees tap the iCloud link. `SceneDelegate` receives the `CKShare.Metadata` and `CloudStore.accept` joins the group.
- Signing out of iCloud wipes the local cache, so the next person on the phone doesn't see the last person's decks.

## Layout

- `MutualSwipe.xcodeproj` is an Xcode 16 synchronized-folder project. Never edit `project.pbxproj` just to add a file.
- `Packages/MutualKit` holds Foundation-only logic plus tests:
  - the models
  - `DeckState` (the artifact's `classify` and `deckState`, ported exactly)
  - `CardText` (cleaning, link safety, the initial letter, the color hash, "Paste a list" parsing)
- `MutualSwipe/` holds the app: `App/` (entry point, `AppDelegate`/`SceneDelegate`, `Session`), `Sync/`, `Home/`, `Deck/` (the Swipe, Results, Overlap and Cards tabs), `Sheets/`, and `Support/Theme`.
- **Plans** (itinerary cards): `Card.plan` is an `Itinerary` (stops with times and places, photo references, an area), saved as JSON in the Card's `itinerary` field. Photos added from a phone are JPEGs in Application Support/PlanPhotos, synced as the `photos` asset list in the same order as the plan's `photo:` entries. `ItineraryText` (MutualKit) turns pasted text into stops; `Plan/` in the app holds the card face (photos page sideways only in the photo area), the map, the editor and `PlanBuilder`, which reads a pasted link, keeps only the outline, finds each place with MapKit and takes photos from each place's own website.
- **Ready-made decks** are in `MutualKit/Starter.swift` (Indianapolis places) and `StarterMovies.swift` ("Home Movie": 113 streaming movies over 80% on Rotten Tomatoes, grouped by service, each linking to a JustWatch search). `StarterMovies.swift` was generated from `Decks/Home Movie.csv`, so change both together. `StarterHelloFresh.swift` ("HelloFresh dinners": 29 kid-friendly HelloFresh dinners grouped by Chicken, Pork and Beef, each with a short recipe in its details, a bundled photo and a link to its HelloFresh page) was generated from `Decks/HelloFresh dinners.csv`; card titles are unique because Share results and Burlison’s Pantry match cards by title.
- `Journey` (in MutualKit) is "Plan something new": the questions, the categories to swipe, and which ready-made Indianapolis places fit the answers. `MutualSwipe/Journey/` holds its screens and `NearbyPlaces` (Apple Maps search with when-in-use location, filling gaps up to 8 places per category; far from Indianapolis it uses Maps only). A journey ends as a normal deck whose blurb starts "Planned in Mutual", so it adds no iCloud fields. Joining a group from a link opens its newest planned deck.
- **Home tabs** (Dec 2026): `DeckCategory` (MutualKit) is the scrolling row over "Your decks": All, Meals, Movies, Household, Day outings, Travel, Purchases. A deck's tab comes from its `kind` (new kinds `outings`, `household`, `purchases`; dates sort under Day outings, "Ideas" decks only under All), so it adds no iCloud fields; older app versions read an unknown kind as Ideas. Long-press a deck to move it to a tab, long-press a tab to hide it (per phone). Each kind has its own round question and quick-facts hint.
- **Admin and players** (Dec 2026): the person who made a group (`SwipeGroup.isOwned`) is its admin and keeps every tool. Everyone else gets `PlayerHome`: only decks with a round running ("opened to the group"; the admin's round button reads "Open to the group" once the group is shared), each opening straight into swiping with no tabs or round bar, and a "thank you plus what everyone likes so far" screen at the end. A player's down swipe is "Not for me" and is stored as a plain Nope, so it never takes a card out of anyone else's stack. Admins can turn on "Preview as a player" (bottom of home, per phone). Decks made by "Plan something new" open to the group right away. No iCloud fields were added.
- `Config/MutualSwipe.entitlements` holds iCloud (CloudKit), the container `iCloud.com.steveburlison.mutualswipe`, and `aps-environment`. `Config/Info.plist` sets `CKSharingSupported` and the `remote-notification` background mode.

## Commands

```bash
cd Packages/MutualKit && swift test
xcodebuild -project MutualSwipe.xcodeproj -scheme MutualSwipe -destination 'generic/platform=iOS Simulator' build
```

## One-time iCloud setup (in a browser, no Mac needed)

TestFlight and App Store builds use CloudKit's **Production** environment. That environment only accepts record types that were deployed to it, so this setup has to be done before the first TestFlight build can save anything.

1. **Create the container.** On developer.apple.com → Certificates, Identifiers & Profiles → **Identifiers**, switch the filter to **iCloud Containers** and press **+**. Name it `iCloud.com.steveburlison.mutualswipe`.
2. **Set up the App ID.** Under **Identifiers → App IDs**, open (or create) `com.steveburlison.mutualswipe`. Turn on **iCloud** (choose CloudKit, then **Configure** and tick the container) and **Push Notifications**, then save.
3. **Make the record types.** In the CloudKit Console (icloud.developer.apple.com), choose the container, go to **Development → Schema → Record Types**, and create these exactly (the names are case sensitive):

   | Record type | Fields (type) |
   |---|---|
   | `Group` | `name` (String), `createdAt` (Date/Time) |
   | `Deck` | `title` (String), `kind` (String), `blurb` (String), `createdAt` (Date/Time); version 2 adds `decided` (String List), `decidedAt` (Date/Time), `decidedBy` (String), `spinCardID` (String), `spinAt` (Date/Time); version 2 build B adds `roundID` (String), `roundQuestion` (String), `roundStartedAt` (Date/Time), `roundCards` (String List), `roundFilter` (String List), `roundChain` (String List), `roundHistory` (String List); deck questions add `questions` (String List) |
   | `Card` | `deck` (Reference), `deckID` (String), `title` (String), `subtitle` (String), `details` (String), `tags` (String List), `link` (String), `order` (Double), `createdAt` (Date/Time); build B adds `retiredAt` (Date/Time), `retiredBy` (String); the calendar build adds `startsAt` (Date/Time); plans add `itinerary` (String) and `photos` (Asset List) |
   | `Player` | `name` (String), `color` (Int(64)), `createdAt` (Date/Time) |
   | `Pick` | `card` (Reference), `deckID` (String), `cardID` (String), `playerID` (String), `vote` (String), `updatedAt` (Date/Time); build B adds `roundID` (String) |
   | `Answer` | `deck` (Reference), `deckID` (String), `playerID` (String), `values` (String), `filledBy` (String), `confirmedAt` (Date/Time), `updatedAt` (Date/Time), `ideasMade` (String List) |
   | `Photo` (card photos, Nov 2026) | `card` (Reference), `deckID` (String), `cardID` (String), `order` (Double), `addedBy` (String), `createdAt` (Date/Time), `image` (Asset) |

4. **Deploy.** In the console, press **Deploy Schema Changes** to copy them to **Production**.

After any change to `Sync/Records.swift`, update this table and redeploy. Production can gain record types and fields, but it can never rename or remove them.

## Rules

- Never rename a CloudKit record type or field after the schema is deployed. Add new fields instead.
- Keep `DeckState` identical to the artifact's results logic, and change it only together with a test.
- Swift 5 language mode is deliberate.
- Commit, push, or change signing, the bundle ID or the container ID only when the user asks.

## How this repo is worked on

- Code is edited on the user's Windows PC, which has no Swift compiler.
- `.github/workflows/build.yml` checks one app on a GitHub cloud Mac when you start it: `gh workflow run build.yml --ref <branch> -f app=MutualSwipe`, plus `-f screenshots=true` after a UI change. It never starts by itself, to save cloud Mac minutes. It runs `swift test` for the package and does an unsigned Simulator build. Read results with `gh run list`, then `gh run download <run id> -n report-MutualSwipe`.
- Unsigned builds have no iCloud entitlement, so the cloud build only proves the app compiles. Real iCloud testing happens in TestFlight.
- Each report also holds `screens/` (App Store-size Simulator screenshots: the app is launched with `-screenshots <screen>`, which opens one screen with sample data, see `MutualSwipe/Support/Screenshots.swift`), `app-log.txt`, and any crash reports. Look at the screenshots after UI changes.
- TestFlight uploads run in the cloud too: push a tag `testflight-MutualSwipe-<n>` and `.github/workflows/testflight.yml` signs and uploads (logs in the `testflight-logs-MutualSwipe` artifact). It needs the four signing secrets, the same as the say-it-back repo. `./scripts/ship.sh MutualSwipe` on the user's Mac is only a fallback.

## Status (2026-10-20)

The cloud build is green: the app compiles with no errors or warnings, every logic test passes, and the Simulator screenshots (which use sample data, with iCloud off) have been checked. The team ID (`DSH38XJG4K`) and the app icon are in place. iCloud sync and sharing haven't been tried on a real device yet.

The one-time iCloud setup above is done. The container exists, the App ID has iCloud (CloudKit, 1 container) and Push on, and the five record types match the table and are deployed to Production. The app uses no CloudKit queries, so no indexes were added.

## Next tasks, in order

1. Keep the GitHub build green after every change.
2. Ship a TestFlight build (tag `testflight-MutualSwipe-<n>`; ask the user first). On one phone, they should:
   - create a deck and add cards, both one at a time and with **Paste a list**
   - add two names and swipe as each person
   - check the Results tiers, undo, **Clear my swipes** and **Delete deck**
3. Sync check: add a second Apple ID as a TestFlight tester on another iPhone. Invite that phone from **Groups → Invite people**, accept the link there, swipe on both phones, and confirm Results update within about 30 seconds.
4. Take the App Store screenshots and submit for review.

## Ideas for later

- Bring back "Ask Claude for ideas" through a small server that holds the Anthropic API key.
- Live Activities or widgets for "3 new matches".
- iCloud identity names for players, so you don't type your name on each phone.

## Skipping cards others rejected (2026-12-17)

The swipe screen shows a filter button next to "N left" once someone else has rejected a card still in your stack. Its two choices: only skip Nevers (always on, as before) or skip every Nope too (`@AppStorage("skipOthersRejects")`, one setting for the phone). `DeckState.rejectedByOthers` and `skippingRejects()` in MutualKit; skipped cards stay in the deck and in Results.

## Names for votes and results (2026-12-24)

On screen the votes are **Love / Like / Nope / Never** and the results are **All love it / All like it / Worth a pitch / Split / Out**. Use only these words. Two exceptions: the down swipe reads "Not tonight" in a round and "Not for me" for a player. The code still says `perfect`, `match`, `debate`, `split`, `trash`, and the saved vote values are unchanged. **Share results** still writes the old names (`Verdict.exportName`), because Burlison's Pantry reads them.

Rounds stay hidden until someone has swiped the whole deck once (`Rounds.unlocked`). In a shared group the button is always there as "Open to the group", because that's what puts a deck on players' phones; before the first full swipe its sheet leaves out rounds and chains.

## Share deck (2026-12-23)

Results has **Share deck** once two people have matches. It writes the cards everyone loves or likes as a `mutual-deck` JSON file (`MutualKit/DeckFile`, read by Fishers Guide's `PlaceDeck`; change both together). `Support/DeckShare` looks up places without a location in Apple Maps when sharing, except for movie, recipe, household and purchase decks.
