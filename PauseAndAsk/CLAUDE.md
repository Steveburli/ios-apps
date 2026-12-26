# Pause & Ask

A native SwiftUI podcast player (iOS 26+, iPhone, portrait, light and dark). While a show plays you can mark a spot as Interesting, type a note at a spot, or pause and ask a typed question. The answer is text, written by Apple's on-device model as a guess at how the speakers would answer.

## Layout

- `PauseAndAsk.xcodeproj` is an Xcode 16 synchronized-folder project (objectVersion 77). Files added under `PauseAndAsk/` join the app target automatically, so never edit `project.pbxproj` just to add a file.
- `Packages/PauseAndAskKit` holds Foundation-only logic plus XCTest:
  - `Models`: `Show`, `Episode` (its ID is the feed address, `|`, then the feed's own ID), `TranscriptLink`, and `Moment` (interesting, note or question, with the time, the words and the answer). Going back to a moment starts 10 seconds earlier.
  - `Library`: everything saved (recent shows, episodes with their place, moments). An episode taken off the list stays on file while a moment points at it. `LibraryStore` reads and writes `library.json`, and sets a damaged file aside instead of writing over it.
  - `Directory`: Apple's free iTunes Search API. `FeedParser`: RSS, up to 1,000 episodes, video left out.
  - `Transcript`: timed words plus which parts are done (`covered`, `gaps`). `AskWindow`: the last 10 minutes, cut into pieces of about 5 minutes, newest first. `TranscriptFormats`: WebVTT, SRT and Podcasting 2.0 JSON, recognized by what's in the file.
  - `AskPrompt`: the instructions, the prompt, the shorter retries, and tidying the answer.
  - `Text` (`Times`, `PlainText`) and `Decoding` (field-by-field loading, `StableID` for file names).
- `PauseAndAsk/App`: `AppModel` owns the library and ties together `Player`, `Downloads` and `Transcripts`.
- `PauseAndAsk/Listen`: search, recent episodes and shows, a show's episodes.
- `PauseAndAsk/Player`: `Player` (AVPlayer, Lock Screen controls, calls and headphones), `PlayerView`, `Timeline` (the line with a colored mark for each moment), `MiniPlayer`, `NoteSheet`.
- `PauseAndAsk/Ask`: `AskSession` (one visit to the Ask screen), `Transcripts` (feed transcript first, else the phone's own), `PhoneTranscriber` (`SpeechAnalyzer`), `Answerer` (Foundation Models), `AskView`.
- `PauseAndAsk/Moments`: My Moments.
- `PauseAndAsk/Support`: theme, covers, downloads (background session), web calls, screenshots.

## Commands

```bash
cd Packages/PauseAndAskKit && swift test
xcodebuild -project PauseAndAsk.xcodeproj -scheme PauseAndAsk -destination 'generic/platform=iOS Simulator' build
```

## Rules

- Every answer is shown with "AI guess. They didn't say this." Never show an answer without it, and never copy a real host's voice.
- Typed questions and text answers only (Steve's choice for version 1).
- Free only: no paid service, no server, no key in the app.
- Only our own words go in the model's instructions. Feed text, transcripts and questions go in the prompt.
- The model's window is 4,096 tokens for everything. `AskTests.testPromptFitsAndHoldsTheParts` checks the budget.
- Audio is downloaded, then played. Streaming and downloading separately can give two different sets of ads, and then moments and transcripts would land on the wrong spot.
- Only the last 10 minutes are turned into text, and only when Ask is opened, to save battery.
- Logic lives in the Kit with a test. Every saved type decodes field by field with defaults. Never rename a stored field, and never change `StableID`, or downloads get lost.
- `NSAllowsArbitraryLoads` is on because podcast feeds and audio sit on servers of every kind, some without https.
- Use only iOS 26.0 calls. Apple's web docs now show iOS 27 names (`LanguageModelError`, `AnalyzerInputConverter`) that this SDK doesn't have.
- Swift 5 language mode is deliberate.
- Commit, push, upload, or change signing and the bundle ID only when the user asks.

## How this repo is worked on

- Code is edited without a Swift compiler; the GitHub cloud Mac checks it: `gh workflow run build.yml --ref <branch> -f app=PauseAndAsk`, plus `-f screenshots=true` after a UI change. The `report-PauseAndAsk` artifact has `errors.txt`, `screens/` and `app-log.txt`.
- The screens named `live…` use the real internet: they search, read a real feed, download an episode and play it. Look for `LIVE` lines in `app-log.txt`.
- The Simulator has no speech model and no Apple Intelligence, so turning speech into text and writing answers can only be checked on a phone. Their screenshots are samples.
- TestFlight: push a tag `testflight-PauseAndAsk-<n>` (ask the user first). The App ID `com.steveburlison.pauseandask` and an app record named Pause & Ask must exist in App Store Connect.

## Status (2026-12-26)

Version 1 is written. The cloud build and Kit tests pass, and the live check searches, reads a real feed, downloads an episode, plays it, skips, and converts a minute of it for the speech model. It has not run on a phone yet, so turning speech into text and the AI answers are untested.

The Simulator's background download service keeps failing, so `Downloads` falls back to a normal download there. The live check therefore proves the fallback, not the background download.

Known limits: a feed's own transcript can be off by the length of any ads added to the audio; each question stands alone (the model doesn't see earlier ones); a word can be cut where two 5-minute pieces meet.

Not in version 1: summaries, whole-episode questions, spoken questions or answers, following shows, playback speed, a sleep timer.

## Next tasks, in order

1. First TestFlight build, once the user says yes. On the phone, check: how long listening back takes, whether answers are any good, background playback, a phone call in the middle, and headphones coming off.
2. Version 2 idea: Apple's larger model on Private Cloud Compute (free with daily limits, 32K tokens). It needs iOS 27, Xcode 27, the App Store Small Business Program and an entitlement from Apple.
