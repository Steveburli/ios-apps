# OMM: App Store listing

> **Steve, here's where each part goes** (appstoreconnect.apple.com → Apps → OMM):
> **App Information** (left sidebar) holds the name, subtitle, categories and age rating. **App Privacy** (left sidebar) holds the privacy answers and the privacy policy URL.
> **1.0 Prepare for Submission** (left sidebar, under iOS App) holds the promotional text, description, keywords, support URL and screenshots. For **What to Test**, open the **TestFlight** tab and click the build.
> On GitHub, each gray box has a copy button at its top right. Paste exactly what's inside the box.

## 1. App name

*Where: App Information → Name*

```text
OMM: Old Man Maintenance
```

**24 / 30 characters**

## 2. Subtitle

*Where: App Information → Subtitle*

```text
Supersets for 28 muscle groups
```

**30 / 30 characters**

## 3. Promotional text

*Where: 1.0 Prepare for Submission → Promotional Text. You can change this any time without sending a new version for review.*

```text
OMM picks what to train next and fits it to the time you have. Three supersets, a rest timer that does the math, and 28 muscle groups to cross off.
```

**147 / 170 characters**

## 4. Description

*Where: 1.0 Prepare for Submission → Description*

```text
OMM picks what to train next and fits it to the time you have.

It's a strength program for anyone who wants to keep every muscle group in shape without planning workouts. OMM stands for Old Man Maintenance, but you don't have to be old, or a man.

HOW A WORKOUT WORKS
Open the app and the next workout is already picked: one upper-body, one lower-body and one core group, starting with what you trained least recently. Change any of them with a tap. Set how long you have, from 9 to 90 minutes, and start.

Do the three exercises back to back, then rest. That's one superset. Three of them and you're done. OMM sets the rests so the workout fits your time.

Each group has ten exercises: five with no equipment and five for the gym. Tap the one you're doing and log the weight and reps right there.

KNOW WHAT TO LIFT
Before each lift you see your last weight and reps, with a simple suggestion: go up 5 pounds, stay, or go down. The reason is right under it.

CROSS OFF ALL 28
Upper-body groups cross off after one workout, lower-body groups after two, and core groups after four. The home screen shows about how many days are left at your pace.

ALSO INSIDE
• Cardio tab: weekly goals, a steady timer, spoken interval timers and a triathlon planner
• Stretch tab: a routine made for what you just trained, or build your own
• Lock-screen alerts when your rest is over
• Pick up a workout where you left off if the app closes
• Optional extras in Settings: one-tap logging for a circuit you do often, and reminders that spread a workout across your workday

YOUR DATA STAYS ON YOUR PHONE
No account and no ads. Your progress and weights are saved only on your iPhone, and nothing is sent anywhere.

Weights are in pounds. Check with your doctor before starting a new exercise program.
```

**1,786 / 4,000 characters**

## 5. Keywords

*Where: 1.0 Prepare for Submission → Keywords. Words already in the name and subtitle are left out, because Apple searches those anyway.*

```text
workout,exercise,strength,gym,fitness,training,timer,weights,dumbbell,abs,routine,program,bodyweight
```

**100 / 100 bytes** (Apple counts this limit in bytes; plain letters and commas are 1 byte each)

## 6. Category

*Where: App Information → Category*

- **Primary:** Health & Fitness
- **Secondary:** Lifestyle

## 7. Age rating

*Where: App Information → Age Ratings → Set Up Age Ratings (or Edit). Apple's questionnaire changed in 2025, so the names below follow its current sections.*

| Section | Answer |
|---|---|
| In-App Controls | Parental Controls: **No**. Age Assurance: **No**. |
| Capabilities | Unrestricted Web Access, User-Generated Content, Social Media, Messaging and Chat, Advertising: all **No** |
| Mature Themes | All **None** |
| Medical or Wellness | Medical or Treatment Information: **None**. Health or Wellness Topics: **Yes** (if it asks how often, **Frequent**) |
| Sexuality or Nudity | All **None** |
| Violence | All **None**, including Guns or Other Weapons |
| Chance-Based Activities | Gambling: **No**. Simulated Gambling: **None**. Contests: **None**. Loot Boxes: **No**. |
| Age Categories and Override | **Not Applicable** |

**Expected rating: 9+** (Steve is fine with 9+). Why: the whole app is exercise recommendations, and Apple names "exercise recommendations" as an example of Health or Wellness Topics, which it rates 9+. Everything else is absent.

## 8. App Privacy (the "nutrition label")

*Where: App Privacy → Get Started*

**Answer:** "No, we do not collect data from this app." Click **Save**, then **Publish** if the button appears.

**Why:** Apple says data is "collected" only when it leaves the phone in a way that lets you or a partner access it, and that "data that is processed only on device is not 'collected'." OMM keeps everything (progress, weights, reps, cardio log, routines and settings) in the app's own storage on the iPhone. It has no account, no analytics, no ads and no other company's code, and it never connects to the internet. The rest-timer notification is scheduled on the phone itself. The app's privacy manifest already declares that no data is collected, so the two agree.

If you ever add sign-in, syncing, analytics or crash reporting from another company, this answer has to change.

## 9. Privacy policy URL

*Where: App Privacy → Privacy Policy → Edit*

```text
https://steveburlison.com/omm/privacy/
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
Thanks for testing OMM! The best test is one full, short workout. It takes about 10 minutes.

1. On the home screen, slide Workout Duration all the way down to 9 min, then tap Start Workout. Allow notifications if asked.
2. Tap the exercise you're doing and enter a weight and reps.
3. Tap Next Set. It should go straight to the next exercise with no rest.
4. After the third exercise, tap Start Rest. The rest should be 2:15.
5. Lock your phone and wait. A notification should arrive when the rest is over.
6. Now close OMM completely (swipe it away) and open it again. The home screen should offer Resume Workout, and it should go back to the same set with your numbers still there.
7. Start the next rest and tap Skip Rest. The same set should stay on screen.
8. After the last set, tap Finish. The weight form should show what you did, already filled in. Tap Save & Continue.
9. Tap the gear. Reset Program is now at the bottom of Settings.

Please let me know about:
- anything that crashes or freezes
- a rest that starts between exercises instead of after all three
- a workout that doesn't come back after closing the app
- a timer or notification at the wrong time
- anything that's cut off, hard to read or confusing
```

**1,226 / 4,000 characters**

## 12. Screenshots (6.9-inch, 1320 × 2868)

*Where: 1.0 Prepare for Submission → Previews and Screenshots → iPhone 6.9" Display. Drag them in this order. Apple resizes them for smaller iPhones.*

They're on Steve's PC in `Projects\iOS Apps\Screenshots\OMM`, taken by the cloud build.

| Order | File | What it shows |
|---|---|---|
| 1 | `01-home.png` | The next workout already picked, and the grid with some groups crossed out |
| 2 | `02-superset.png` | Mid-superset: the exercise you're doing, logged, and straight on to the next |
| 3 | `03-rest.png` | Resting after the superset, with the exercise lists |
| 4 | `04-weights.png` | The weight form, filled in with what you did |
| 5 | `05-cardio.png` | The Cardio tab with this week's goals |
| 6 | `06-stretch.png` | The Stretch tab with a routine for today |

## 13. App Review notes

*Where: 1.0 Prepare for Submission → App Review Information → Notes. Turn off "Sign-in required". Add your own name, phone and email in the contact boxes.*

```text
No account or login is needed. All data stays on the device.

Background audio: OMM uses the audio background mode for its interval timer (Cardio tab > Start > Intervals). While an interval timer runs, a voice announces each part, the halfway point and a countdown, so people can follow it with the phone locked. The audio session starts with the timer and ends when the timer ends.

To hear it: open the Cardio tab, tap Start, choose Intervals, pick Norwegian 4x4, tap Start Intervals and lock the phone.

Notifications are local only: when a rest is over, and optional workday reminders that are off by default.
```

**613 / 4,000 characters**
