# Outbox

A private iPhone app (SwiftUI, iOS 18+, iPhone, portrait, light and dark) for writing texts to friends when the thought hits, seeing who's due for a message and why, and sending each one with a tap. Built on 2026-12-13 from Steve's brief "Outbox v1" (Google Drive, `Outbox-build-brief-v1.md`; full plan in the Claude Doc "Outbox: a text-drafting app for being a better friend"). Steve chose tap to send, Apple's on-device AI, and the name Outbox. In his words: "This doesn't mean having AI communicate with my friends."

## Hard rules

- The app never sends a message by itself. Sending is always `MFMessageComposeViewController`, filled in with recipients and body; Steve taps Send (`Sending/MessageComposer`).
- AI runs only when Steve taps an AI button. It never sends, schedules or reads replies. It sees only `DraftContext`: the type, the recipients' first names, their open follow-up notes, and the draft. Never other people's data.
- No server, no account, no analytics. Everything is on the phone (SwiftData). Normal iCloud device backup is fine.
- No Contacts permission. `CNContactPickerViewController` picks one number or email at a time (`Sending/ContactPicker`).
- Commit, push, upload to TestFlight, or change signing and the bundle ID only when Steve asks.

## Layout

- `Outbox.xcodeproj` is an Xcode 16 synchronized-folder project (objectVersion 77). Files added under `Outbox/` join the target automatically, so never edit `project.pbxproj` just to add a file. `FoundationModels` is weak-linked (`OTHER_LDFLAGS`) so the app runs on iOS 18.
- `Packages/OutboxKit` holds Foundation-only logic plus XCTest:
  - `Kinds`: `Cadence` (days: 7, 14, 30, 91, 182), `Closeness` (weights 1.5, 1.2, 1.0), `MessageType`, `DraftStatus`, `LogKind`, `MonthDay` (birthday without a year; Feb 29 falls on Feb 28 in other years).
  - `Ranking`: `Ranker.score` is the Today ranking, one pure function. Overdue ratio (days since last contact, or since added, over cadence days; counts only above 0.8) × closeness weight; +2.0 birthday within 3 days (+3.0 on the day); +1.5 an open follow-up dated today or tomorrow (or one that slipped past, still open); +1.0 a draft `ready` for 2+ days; +1.5 a scheduled draft whose time passed. The reason text is the biggest contributor (ties: birthday, follow-up, missed, ready, overdue). `Ranker.today` drops snoozed and zero scores and keeps 5. `TypeSuggester` turns the reasons into a type and a one-line hint (birthday → birthday; follow-up → followUp, or congrats if good news; overdue → checkIn, more than 2× → makePlan; ready and missed drafts are skipped for the next reason).
  - `Phrases` and `TextBits`: "3 weeks", "Birthday Thursday", "Was due at 7 PM", "Tonight at 7 PM", first lines, first names.
  - `Scheduling`: `QuietHours` (default 9 PM to 8 AM; `adjust` moves a time to when they end), `ReminderTimes` and `Scheduler.quickPicks` (tonight, tomorrow morning, Saturday; moved out of quiet hours, past or duplicate picks dropped, named from where they land).
  - `DraftPrompts`: `DraftContext`, the prompt text for each AI button, and cleanup of the model's answers.
- `Outbox/App`: `Models` (SwiftData `Person`, `FollowUp`, `Draft`, `ContactLog`; enums stored as raw strings, every field has a default; relationships are set after insert through `AppModel.insertDraft`, `log`, `addFollowUp`), `AppModel` (the store and every button's action), `AppSettings` (UserDefaults: quiet hours, quick-pick times, AI on/off), `OutboxApp` (tabs Today, People, Settings; `AppDelegate` turns a reminder tap into `composeFromNotification`, straight into Messages).
- `Outbox/Today`: "Still to send" (missed scheduled drafts, with Send), "Reach out today" cards (Write, Snooze 1 day / 1 week, We talked), Scheduled (soonest first), Drafts (newest first). + opens a blank draft.
- `Outbox/Write`: `WriteView` (To, body, type chip, rule-based hint, AI buttons, Ready to send toggle that sets `readySince`, Save draft / Schedule / Send now; saves as you type, a draft with no words is thrown away on close), `ScheduleSheet` (quick picks and a date picker that asks before a time inside quiet hours) and `RecipientPicker`.
- `Outbox/Sending`: `MessageComposer` (`.sent` marks the draft sent, logs `sentViaApp` for each recipient and sets `lastReachedAt`; cancel keeps the draft; failed keeps it and says so), `Notifier` (one local notification per scheduled draft, identifier = draft id, title "Text Maya", body = first line; resynced on edit, removed on delete or send, and all resynced when the app becomes active), `ContactPicker`, and `Presenter` (presents UIKit screens from the top view controller, sheets included).
- `Outbox/AI/DraftHelper`: the `DraftHelper` protocol and `OnDeviceDraftHelper` (Foundation Models, `@Generable` `OpenerList` with three openers and `SendCheck`). `DraftHelpers.current()` returns nil when the model isn't available, and the AI section is hidden. A Claude version would conform to `DraftHelper` and be returned there.
- `Outbox/People`: People sorted by score, person page (details, cadence, closeness, birthday, follow-ups, history), add by hand, follow-up sheet.
- `Outbox/Settings` and `Outbox/Support` (theme, screenshots with made-up friends and `SampleDraftHelper`).

## Commands

```bash
cd Packages/OutboxKit && swift test
xcodebuild -project Outbox.xcodeproj -scheme Outbox -destination 'generic/platform=iOS Simulator' build
```

OutboxKit also builds and tests on Linux (for example `docker run --rm -v "$PWD":/pkg -w /pkg swift:6.2-noble swift test` inside `Packages/OutboxKit`).

## Rules

- Scoring, type suggestion, quiet hours and prompts live in the Kit, with tests. Views only call them.
- Never rename a stored SwiftData property or a raw value of a stored enum.
- Swift 5 language mode is deliberate.

## How this repo is worked on

- Code is edited without a Swift compiler for iOS; the GitHub cloud Mac checks it. `.github/workflows/build.yml` runs `swift test` for OutboxKit and an unsigned Simulator build on every push to `main` (or Run workflow on a branch). The `report-Outbox` artifact has `errors.txt`, `screens/` (`-screenshots today|write|schedule|people|person|settings`, plus a dark Today), `app-log.txt` and any crash reports.
- TestFlight: push a tag `testflight-Outbox-<n>`, or Run workflow on `testflight.yml` (ask Steve first). Before the first upload, an app record named Outbox for `com.steveburlison.outbox` must exist in App Store Connect; the workflow creates the App ID and profile.

## Status (2026-12-13)

Version 1 is written but not yet compiled for iOS or run on a phone. OutboxKit's 41 tests pass on Linux (Swift 6.2). Nothing is committed.

Not in version 1 (per the brief): hands-off sending through a Shortcuts automation or App Intent, widgets, share-sheet and Action button capture, and a Claude version of the AI helper.

## Next tasks, in order

1. Get the GitHub build green (push to a branch and Run workflow, or merge to `main`, when Steve says so). Look at the screenshots.
2. Create the app record, then a TestFlight build (ask first). On the phone, check the brief's "Done means": add from Contacts and by hand, cadence and closeness, a dated follow-up; Today's ranking and reasons, snooze, We talked; Send now opens Messages filled in, Send logs it, Cancel keeps the draft; Schedule → notification → tap → Messages filled in; AI buttons on an Apple Intelligence iPhone and hidden elsewhere.
