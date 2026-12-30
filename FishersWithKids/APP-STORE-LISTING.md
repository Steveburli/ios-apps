# FishersWithKids: App Store listing

> **Draft.** The app still uses made-up sample places. **Do not submit for review** until `DATA-HOOKUP.md` is done.

> **Steve, here's where each part goes** (appstoreconnect.apple.com → Apps → FishersWithKids):
> **App Information** (left sidebar) holds the name, subtitle, categories and age rating. **App Privacy** (left sidebar) holds the privacy answers and the privacy policy URL.
> **1.0 Prepare for Submission** (left sidebar, under iOS App) holds the promotional text, description, keywords, support URL and screenshots. For **What to Test**, open the **TestFlight** tab and click the build.
> On GitHub, each gray box has a copy button at its top right. Paste exactly what's inside the box.

## 1. App name

*Where: App Information → Name*

```text
FishersWithKids
```

**15 / 30 characters**

## 2. Subtitle

*Where: App Information → Subtitle*

```text
Pick a kid outing together
```

**26 / 30 characters**

## 3. Promotional text

*Where: 1.0 Prepare for Submission → Promotional Text*

```text
Say who's coming and when. Swipe a short deck, pass the phone, and go where you both want to go.
```

**96 / 170 characters**

## 4. Description

*Where: 1.0 Prepare for Submission → Description*

```text
Where should we take the kids? FishersWithKids answers it in a few taps, for families around Fishers, Indiana.

BUILD ONE SENTENCE
"I want to take my toddler and grade-schooler to a playground tomorrow starting from Fishers." Tap big buttons to fill it in. Tap any word to change it.

GET A SHORT DECK
Up to 12 places, best first: open when you're going, within your drive, and fitting your kids. Narrow it to free, indoor or stroller-friendly places, or set the time you need to be home.

PASS THE PHONE
Swipe Love, Like, Nope or Never. Then hand the phone to your spouse, who swipes your shortlist without seeing your votes. See what you both love.

COMPARE AND GO
Put the matches side by side: age fit, drive, when to leave, nap timing, cost and weather. Pick one and get a simple plan with directions, a second stop for a half day, and a calendar event.

YOUR FAMILY'S ANSWERS STAY ON YOUR PHONE
No account, no sign-in, no ads and no analytics. Your answers, hidden places and past outings are saved only on your iPhone.

Hours, prices and age rules change. Check with a place before you drive over.
```

**1,103 / 4,000 characters**

## 5. Keywords

*Where: 1.0 Prepare for Submission → Keywords. Words already in the name and subtitle are left out.*

```text
playground,splash pad,family,children,toddler,things to do,weekend,indiana,library,museum,farm
```

**94 / 100 bytes**

## 6. Category

*Where: App Information → Category*

- **Primary:** Lifestyle
- **Secondary:** Travel

## 7. Age rating

*Where: App Information → Age Ratings*

The app is for parents, not for children. Answer **No** / **None** to every question (no web access inside the app, no user content, no messaging, no ads). **Expected rating: 4+.** Don't choose the Kids category.

## 8. App Privacy

*Where: App Privacy → Get Started*

**Answer:** "No, we do not collect data from this app."

**Why:** Apple counts data as collected only when it leaves the phone in a way the developer or a partner can access. The ages picked, the sentence, swipes, hidden places and past outings are saved only on the iPhone. There is no account, server, analytics, ads or other company's code. Location is asked for only when someone taps Near me and is used on the phone for drive times. Maps, Look Around, directions and ZIP lookup are Apple's own services, and the developer receives nothing from them. Video links open in the browser. The privacy manifest declares no collected data, so the two agree.

If sync, a server, analytics, crash reporting or a weather service is ever added, check this answer again.

**Location purpose string (already in the app):** "FishersWithKids uses your location for drive times from where you are. It stays on your iPhone."

## 9. Privacy policy URL

*Where: App Privacy → Privacy Policy → Edit. This page doesn't exist yet; put it online first.*

```text
https://steveburlison.com/fisherswithkids/privacy/
```

## 10. Support URL

*Where: 1.0 Prepare for Submission → Support URL. Add a FishersWithKids section to the page.*

```text
https://steveburlison.com/app-support/
```

## 11. TestFlight "What to Test"

*Where: TestFlight tab → click the build → What to Test*

```text
Thanks for trying FishersWithKids! IMPORTANT: every place in this build is made up. Please don't drive to one.

1. Pick two ages, tap Surprise me, Today, then Fishers. Tap Show my deck.
2. Swipe a few cards (up Love, right Like, left Nope, down Never). Tap a card to flip it. Try Undo.
3. When asked, hand the phone to someone else and let them swipe.
4. On the results, tap Compare side by side, then More on one place.
5. Tap Pick this one. Try Directions, Add to calendar, Share and Swap.
6. Start over and check that "Same as last time?" appears.
7. Try Near me, ZIP code and pick on a map as starting points.
8. Open Hidden places and restore something you swiped down.

Please tell me about:
- anything that crashes, freezes or is cut off
- a screen where it wasn't clear what to tap
- anything you wanted to know before choosing a place
```

**843 / 4,000 characters**

## 12. Screenshots (6.9-inch, 1320 × 2868)

*Take these after the real data is in.* The cloud build saves them in the report's `screens/` folder.

| Order | File | What it shows |
|---|---|---|
| 1 | `06-deck.png` | A card in the deck |
| 2 | `05-review.png` | The finished sentence and Refine |
| 3 | `09-handoff.png` | Hand the phone to your spouse |
| 4 | `11-results.png` | What you both loved |
| 5 | `12-compare.png` | Side by side |
| 6 | `14-itinerary.png` | The plan |

## 13. App Review notes

*Where: 1.0 Prepare for Submission → App Review Information → Notes. Turn off "Sign-in required".*

```text
No account or login is needed. All data stays on the device. Location (When In Use) is requested only if you tap Near me on the starting-point screen; you can pick a town instead. The app is for parents choosing a family outing around Fishers, Indiana.
```
