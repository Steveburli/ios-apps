# Do This Now: App Store listing

> **Steve, here's where each part goes** (appstoreconnect.apple.com → Apps → Do This Now):
> **App Information** (left sidebar) holds the name, subtitle, categories and age rating. **App Privacy** (left sidebar) holds the privacy answers and the privacy policy URL.
> **1.0 Prepare for Submission** (left sidebar, under iOS App) holds the promotional text, description, keywords, support URL and screenshots. For **What to Test**, open the **TestFlight** tab and click the build.
> On GitHub, each gray box has a copy button at its top right. Paste exactly what's inside the box.

## 1. App name

*Where: App Information → Name*

```text
Do This Now: One Next Step
```

**26 / 30 characters**

## 2. Subtitle

*Where: App Information → Subtitle*

```text
Task picker and day planner
```

**27 / 30 characters**

## 3. Promotional text

*Where: 1.0 Prepare for Submission → Promotional Text. You can change this any time without sending a new version for review.*

```text
Too much on your list? Answer a few quick questions about your time, place and mood, and Do This Now picks the one thing to do next. Then it times it for you.
```

**158 / 170 characters**

## 4. Description

*Where: 1.0 Prepare for Submission → Description*

```text
Too much on your list and no idea where to start? Do This Now picks one thing for you to do right now, based on your priorities, how much time you have, where you are and how you feel.

HOW IT WORKS
Open the app and answer a few quick questions. How much time do you have? Where are you: at home, on your phone, at your computer, at the office or out and about? Are you focused or multitasking? Is the TV on? If you like, also say whether you feel like sitting or moving, and whether you want to get outside or stay cozy.

Tap Tell me what to do, and you get one answer: Do this. The app shows why it picked that task, such as a deadline coming up or time left on a weekly goal. Tap Start to run a timer. Pause it, add 15 minutes, and finish when you're done. Not feeling it? Tap Not now to get a reminder later, or to see something else. Already did it? Say when, and the app takes it from there.

YOUR PRIORITIES
Add one-time tasks, recurring goals (like 3 hours a week, in blocks of at least 30 minutes) and errands. Drag them between four priority levels. Give a task a deadline and say how mad you'll be if it slips. Mark what needs focus, what works while multitasking, what gets you outside and what you can do in the same room as the TV.

Errands that go together get bundled into one trip, and small tasks can be cleared together in one block. When a task keeps stalling, the app checks in and asks whether to loosen the goal, push you on it, lower its priority or let it go. When computer work piles up, it can suggest taking it to a coffee shop or library.

PLAN YOUR DAY
The Day view lays out your day the way things really behave. Work hours are a rock that nothing moves. Tasks are soft and flow around everything else. Events have a solid core you drag to choose when you arrive, plus extra time that can be squeezed. Sleep moves too, but it complains. Make something a must-do and see what it bumps, see what won't fit, and pick a quicker dinner to win time back.

FEATURES
• One clear suggestion at a time, with the reasons behind it
• A timer that sends a notification when your time is up, even with the phone locked
• Reminders for anything you put off
• One-time tasks, weekly goals and errands
• Four priority levels you can drag between
• Swipe a task to mark it done or let it go
• A day planner for work, events, tasks, dinner and sleep
• Example tasks, so you can try it before adding your own
• Light and dark mode

PRIVATE BY DESIGN
There's no account to create, and there are no ads or tracking. Your tasks, timings and settings are saved on your device, and none of it goes to the person who made this app. If you plan a trip, it syncs through your own iCloud, and people you invite can see it. Place searches and travel times come from Apple Maps.
```

**2,778 / 4,000 characters**

## 5. Keywords

*Where: 1.0 Prepare for Submission → Keywords. Words already in the name and subtitle are left out, because Apple searches those anyway.*

```text
todo,priorities,focus,procrastination,productivity,schedule,timer,errands,goals,decide,overwhelm
```

**96 / 100 bytes** (Apple counts this limit in bytes; plain letters and commas are 1 byte each)

## 6. Category

*Where: App Information → Category*

- **Primary:** Productivity
- **Secondary:** Lifestyle

## 7. Age rating

*Where: App Information → Age Ratings → Set Up Age Ratings (or Edit). Apple's questionnaire changed in 2025, so the names below follow its current sections.*

| Section | Answer |
|---|---|
| In-App Controls | Parental Controls: **No**. Age Assurance: **No**. |
| Capabilities | Unrestricted Web Access, User-Generated Content, Social Media, Messaging and Chat, Advertising: all **No** |
| Mature Themes | All **None** |
| Medical or Wellness | Medical or Treatment Information: **None**. Health or Wellness Topics: **No**. |
| Sexuality or Nudity | All **None** |
| Violence | All **None**, including Guns or Other Weapons |
| Chance-Based Activities | Gambling: **No**. Simulated Gambling: **None**. Contests: **None**. Loot Boxes: **No**. |
| Age Categories and Override | **Not Applicable** |

**Expected rating: 4+.** Why: it's a private to-do list and day planner with no web browsing and no mature content. The only thing people can share is a trip, and only with someone they invite. The only words in it are the ones you and they type.

## 8. App Privacy (the "nutrition label")

*Where: App Privacy → Get Started*

**Answer:** "No, we do not collect data from this app." Click **Save**, then **Publish** if the button appears.

**Why:** Apple says data is "collected" only when it leaves the phone in a way that lets you or a partner access it, and that "data that is processed only on device is not 'collected'." Do This Now saves your tasks, events, timings and settings in a file on the device. It has no account, no analytics, no ads and no other company's code. Three things use the internet, and you can't see any of them:

- **Trips** sync through each person's own iCloud, and the people they invite can see them.
- **Place searches and travel times** (for trips, and for places that start timers) go to Apple Maps.
- **Reminders** you finish or change in the app are updated in Apple Reminders, which may sync through the person's own account.

Where someone is, their calendar, their Apple Watch daylight and what the camera scans are only used on the device. The app's Settings screen, the description above and the privacy page need to keep saying the same thing.

If you ever add texting or web-page replies, Alexa, sign-in, analytics or crash reporting from another company, this answer has to change.

## 9. Privacy policy URL

*Where: App Privacy → Privacy Policy → Edit*

```text
https://steveburlison.com/do-this-now/privacy/
```

**The page needs this new text before you submit.** The live page still describes Google Tasks, which was removed on October 30, 2026, and says nothing leaves the phone. The page's file is in the hub site's folder (`apps/do-this-now/privacy/index.html`), not in this repo. Replace everything between the date and "Questions":

```text
Do This Now has no accounts, ads, analytics or tracking, and there is no Do This Now server. Your tasks, timings and settings are saved on your device, and none of it goes to the person who made this app. If you back up your device, that backup includes the app's data. Deleting the app erases what's saved on the device, but not your reminders or trips in iCloud.

Trips
If you plan a trip, it syncs through your own iCloud. People you invite can see it and, if you let them, change it, along with the name you type when you rank your picks. The person who made this app can't see your trips.

Apple Maps
When you search for a place, or the app works out travel times between a trip's stops, the search or the stops' locations go to Apple Maps.

Where you are
If you allow location, the app uses it to see what still fits on a trip, to work out sunrise and sunset, to save a place you choose, and to start and stop timers when you arrive at or leave places you choose, even when the app is closed. Where you are stays on your device.

Reminders and Calendar
If you connect Reminders, the app reads your unfinished reminders and marks them done when you finish them. Those changes sync through whichever account your reminders use. If you lock your work meetings, the app reads the calendars you pick and never changes them.

Apple Health
If you allow it, the app reads your Apple Watch's Time in Daylight for the sunlight card. It only reads, and it stays on your device.

Camera
The camera is used only to scan the barcode or QR code that turns off your wake-up alarm. The app keeps the code's text so it can recognize it later. It doesn't take or save photos or video.
```

## 10. Support URL

*Where: 1.0 Prepare for Submission → Support URL*

```text
https://steveburlison.com/app-support/
```

One shared help page for all the apps, with a section for each app and a way to contact you. It has to be online before you submit for review.

## 11. TestFlight "What to Test"

*Where: TestFlight tab → click the build → What to Test*

```text
Thanks for testing Do This Now! Start by tapping "Try it with example tasks" on the first screen, so there's something to play with. Allow notifications when asked.

NOW TAB
1. Answer the questions (time, place, focused or multitasking, TV), then tap Tell me what to do.
2. On the "Do this." screen, tap Not now and choose 15 min. Leave the app, and a reminder notification should arrive about 15 minutes later. Also try "Just show me something else".
3. Get a new pick and tap Already done, then choose when you did it.
4. Get another pick and tap Start. Try Pause, Resume and +15 min, then Finished it.

TASKS TAB
5. Move tasks between priority levels: tap Reorder, or touch and hold a task, then drag it.
6. Swipe a task right to mark it done, and another left to let it go.
7. Tap a task to edit it, change something and save.
8. If a check-in card appears, try one of its buttons.

DAY TAB
9. Find the example soccer game (it's set for this evening). Drag its solid purple part to change when you arrive, and watch the rest of the day move.
10. Tap a task on the timeline and choose "Must do today". Keep doing this with more tasks until bedtime gets pushed. Sleep should complain in a bubble on the timeline, a "Bedtime pushed" card should appear, and you should hear a groan if your ringer is on.
11. Try the dinner options under "Get time back".

LOCKED-PHONE TEST
12. Add a task that takes 5 minutes (the shortest), set it to Top priority, then tap Tell me what to do. If it isn't picked, tap Not now, then "Just show me something else" until it is. Tap Start, lock your phone and wait. A "Time's up" notification should arrive after 5 minutes.

When you're done, Settings (top of the screen) can remove the examples or erase everything.

Please let me know about:
- anything that crashes or freezes
- a pick that seems wrong for the answers you gave
- a timer or notification that's off
- text that's cut off or hard to read, in light or dark mode
- anything that's confusing
```

**1,985 / 4,000 characters**

## 12. Screenshots (6.9-inch, 1320 × 2868)

*Where: 1.0 Prepare for Submission → Previews and Screenshots → iPhone 6.9" Display. Drag them in this order. Apple resizes them for smaller iPhones.*

The cloud build saves them in the `report-DoThisNow` artifact under `screens/` (open the latest **Build** run on GitHub's Actions tab and scroll down to **Artifacts**). They're kept for 14 days, and **Run workflow** on the Build workflow makes a fresh set. I couldn't download them from here, so this order comes from `DoThisNow/DoThisNow/Support/Screenshots.swift` and `scripts/ci-screenshots.sh`. All of them use the example tasks.

| Order | File | What it shows | Caption idea |
|---|---|---|---|
| 1 | `02-pick.png` | The "Do this." answer, with the reasons it was picked | One answer: do this |
| 2 | `01-now.png` | The quick questions about time, place and focus | Answer a few quick questions |
| 3 | `03-doing.png` | The timer running on the picked task | Time it, pause it, finish it |
| 4 | `05-day.png` | The day planner with work, tasks, an event and sleep | Plan a day that fits |
| 5 | `04-tasks.png` | Priorities, sorted into levels | Drag tasks into priority order |
| 6 (optional) | `06-now-dark.png` | The questions screen in dark mode | Easy on the eyes at night |

The pick comes first because it shows what the app is for in one look. App Store Connect has no caption box. A caption only shows if it's added onto the picture itself. The plain screenshots are fine to upload as they are, and the captions are there in case you make framed versions later.
