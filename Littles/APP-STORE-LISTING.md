# Littles: App Store listing

> **Steve, here's where each part goes** (appstoreconnect.apple.com → Apps → Littles):
> **App Information** (left sidebar) holds the name, subtitle, categories and age rating. **App Privacy** (left sidebar) holds the privacy answers and the privacy policy URL.
> **1.0 Prepare for Submission** (left sidebar, under iOS App) holds the promotional text, description, keywords, support URL and screenshots. For **What to Test**, open the **TestFlight** tab and click the build.
> On GitHub, each gray box has a copy button at its top right. Paste exactly what's inside the box.
>
> Littles is in TestFlight for the family now. Sections 1–10 are only needed if you decide to put it on the App Store; section 11 is useful right away.

## 1. App name

*Where: App Information → Name*

```text
Littles: Family Log
```

**19 / 30 characters**

Backups, in this order, if App Store Connect says the name is taken:

| Name | Characters | Note |
|---|---|---|
| Littles: Baby & Kid Tracker | 27 / 30 | Says what it does; "tracker" is a common search word |
| Littles: Kids Log & Planner | 27 / 30 | Leans on the schedule and meal planning |
| Littles Family Tracker | 22 / 30 | Plain |

## 2. Subtitle

*Where: App Information → Subtitle*

```text
Baby log, first foods, school
```

**29 / 30 characters**

## 3. Promotional text

*Where: 1.0 Prepare for Submission → Promotional Text. You can change this any time without a new review.*

```text
One app for the baby and the big kid: bottles, diapers and naps, what to feed them, things to do together, the preschool schedule and every milestone.
```

**150 / 170 characters**

## 4. Description

*Where: 1.0 Prepare for Submission → Description*

```text
Littles keeps everything about your kids in one place, from the first bottle to the first day of preschool. Every screen adjusts to each child's age, so a baby and a preschooler each get what fits them.

TODAY
One tap logs a bottle, nursing, a diaper, a nap, a meal, the potty, medicine, a temperature and more. See how long since the last feed, when the next is likely, and today's totals. Nap and nursing timers show on the Lock Screen and Dynamic Island. Bedtime and morning picture charts give little ones a routine they can follow.

FOOD
A first-foods guide with how to serve each food at 6–8 months, 9–11 months and 12 months and up, with choking and allergen notes. Track progress toward 100 foods, keep the nine common allergens in rotation, and get a few ideas for what to feed today. A weekly meal plan builds the grocery list, recipes cover several first foods at once, and "Tonight's dinner" shows how to serve the family meal to each child.

PLAY
Things to do that fit both kids' ages, the time you have, and inside or out. Activities matched to the milestones each child is working on, plus parks, libraries and splash pads nearby with today's weather.

SCHEDULE
Preschool days, drop-off and pickup with reminders, classes and naps. A "leave in 15 minutes" countdown with what to pack. Import the school calendar, paste in the daycare's daily report, keep teachers' numbers handy and track party RSVPs.

GROW
Milestone checklists from 2 months to 5 years, growth charts with WHO percentiles, vaccines and checkups, teeth, a sick-day log with when to call the doctor, and a two-week report to share with your pediatrician. Save firsts and funny quotes, and send a monthly recap to the grandparents.

ALSO
• Siri and Shortcuts: "Log a bottle for Griffin in Littles"
• Apple Watch app for one-tap logging
• Share with a partner or sitter by sending a sync file
• Metric or US units, and a dim red night mode for 3 AM feeds
• No account, no ads, no tracking. Everything stays on your iPhone.

Littles offers general information, not medical advice. Always follow your pediatrician's guidance.
```

**2,102 / 4,000 characters**

## 5. Keywords

*Where: 1.0 Prepare for Submission → Keywords*

```text
baby,tracker,feeding,bottle,diaper,sleep,solids,allergen,toddler,preschool,milestones,potty,growth
```

**98 / 100 bytes**

## 6. Category

*Where: App Information → Category*

- **Primary:** Lifestyle
- **Secondary:** Health & Fitness

Medical would invite stricter review (App Review Guideline 1.4.1, apps giving health guidance), and Littles is a family log, not a medical device.

## 7. Age rating

*Where: App Information → Age Ratings → Set Up Age Ratings (or Edit)*

| Section | Answer |
|---|---|
| In-App Controls | Parental Controls: **No**. Age Assurance: **No**. |
| Capabilities | Unrestricted Web Access: **No**. User-Generated Content: **No**. Social Media: **No**. Messaging and Chat: **No**. Advertising: **No**. |
| Mature Themes | All **None** |
| Medical or Wellness | Medical or Treatment Information: **Infrequent**. Health or Wellness Topics: **Yes**. |
| Sexuality or Nudity | All **None** |
| Violence | All **None** |
| Chance-Based Activities | All **No** / **None** |
| Age Categories and Override | **Not Applicable** |

**The judgment call:** Littles shows general guidance about fevers, vaccines, allergens and fever-medicine timing. That's why I'd answer Infrequent for medical or treatment information rather than None. App Store Connect shows the resulting rating when you finish. If it comes out higher than you'd like, None is defensible too, since nothing in the app tells you to treat anything; it only says when to call the doctor.

## 8. App Privacy (the "nutrition label")

*Where: App Privacy → Get Started*

**Answer:** "No, we do not collect data from this app."

**Why:**
- Everything is saved in a file on the iPhone. There's no account, server, analytics, ads or other company's code. The privacy manifest inside the app says the same.
- Sync files only leave the phone when you send one yourself (AirDrop, Messages), and they go to whoever you send them to, not to you.
- The weather on the Nearby page sends a location rounded to about 1 km to Open-Meteo (a free weather service) to get that day's forecast. Apple's definition of "collect" excludes data used only to answer the request in real time, and the app doesn't store it anywhere. Place search uses Apple Maps, which Apple covers itself.

**If you want to be extra careful:** declare **Location → Coarse Location**, used for **App Functionality**, **not linked** to the user, **not** used for tracking. That's accurate too and doesn't hurt anything.

## 9. Privacy policy URL

*Where: App Privacy → Privacy Policy → Edit*

```text
https://steveburlison.com/littles/privacy/
```

That page has to be online before you submit. Text you can use for it:

```text
Littles privacy policy

Littles saves everything you enter (your children's names, birthdays, logs, photos, schedules and notes) in a file on your iPhone. It has no account and no server, and it doesn't send your data to the developer or anyone else.

If you make a sync file to share with a partner or caregiver, it goes only where you send it.

The Nearby page uses your location, rounded to about a kilometer, to search Apple Maps for places and to get the day's weather from Open-Meteo. Neither is stored by Littles.

Littles has no ads, no analytics and no tracking. Deleting the app deletes its data.

Questions: use the contact link on steveburlison.com/app-support/.
```

## 10. Support URL

*Where: 1.0 Prepare for Submission → Support URL*

```text
https://steveburlison.com/app-support/
```

Add a Littles section to the shared support page before submitting.

## 11. TestFlight "What to Test"

*Where: TestFlight tab → click the build → What to Test*

```text
Thanks for testing Littles!

FIRST
1. Enter each child's birthday on the welcome screen and allow notifications.
2. Tap the Family button (two people, top right of Today). Set each child as boy or girl for growth percentiles, your drive time to preschool, and potty training if you're doing it.

TODAY
3. Log a bottle, a diaper and a meal. Tap an entry in the log to change it.
4. Tap Sleep, then lock the phone: the nap timer should be on the Lock Screen. Tap Wake when they're up.
5. Ask Siri: "Log a bottle for (name) in Littles" and "When did (name) last eat in Littles".

EVERYWHERE ELSE
6. Food: open Meal plan, Recipes and Tonight. Log a meal with a reaction to see it on the allergen card.
7. Play: try Places to go nearby, and open an activity.
8. Schedule: add preschool days with a pickup reminder, then + → Import a school calendar.
9. Grow: tick off milestones, add a measurement, mark a vaccine, and make the pediatrician report.
10. Apple Watch: open Littles on the watch and log a diaper; it should show up on the phone.
11. Partner phone: Family → Make a sync file → send it; open it in Littles on the other phone.

Please tell me about anything that crashes, looks wrong in dark mode or night mode, or feels like too many taps.
```

## 12. Screenshots (6.9-inch, 1320 × 2868)

*Where: 1.0 Prepare for Submission → Previews and Screenshots → iPhone 6.9" Display*

The cloud build saves them in the `report-Littles` artifact under `screens/` (Actions tab → latest **Build** run → **Artifacts**; kept 14 days). They use sample data: Griffin (8 months) and Blake (3 years). I couldn't open them from here, so this order comes from `scripts/ci-screenshots.sh`.

| Order | File | What it shows | Caption idea |
|---|---|---|---|
| 1 | `01-today.png` | Today for the baby: since-last tiles, quick-log buttons, totals | Every bottle, diaper and nap in one tap |
| 2 | `04-food.png` | First 100 foods ring, allergens and what to feed today | First foods, without the guesswork |
| 3 | `06-mealplan.png` | A week of meals that keeps allergens in rotation | A meal plan that keeps allergens going |
| 4 | `10-schedule.png` | The preschool week with pack list | Preschool days, pickups and what to pack |
| 5 | `08-play.png` | Things to do that fit both kids | Things to do with both kids |
| 6 | `12-grow.png` | The milestone checklist | Milestones from 2 months to 5 years |
| 7 | `14-health.png` | Vaccines, checkups and the doctor report | Ready for every checkup |
| 8 | `20-today-dark.png` | Today in dark mode | Dark mode for night feeds |
