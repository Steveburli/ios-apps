# iOS apps

Eight native iPhone apps (SwiftUI, iOS 18+; Pause & Ask needs iOS 26), each an Xcode project plus a small Swift package of tested logic:

| Folder | App | Bundle ID |
|---|---|---|
| `OMM/` | OMM: Old Man Maintenance, a superset workout program | `com.steveburlison.omm` |
| `DoThisNow/` | Do This Now, which picks the one thing to do now and includes a day planner | `com.steveburlison.dothisnow` |
| `MutualSwipe/` | Mutual, for swiping on shared decks with iCloud sharing | `com.steveburlison.mutualswipe` |
| `Littles/` | Littles, a family app for Griffin and Blake: baby log, first foods, activities, preschool schedule and milestones | `com.steveburlison.littles` |
| `Thoughts/` | Thoughts, a block-based notes app with nested pages and databases | `com.steveburlison.thoughts` |
| `MapMyArgument/` | Map My Argument, which turns an argument into a building and stress-tests it (plus its website in `MapMyArgument/web/`) | `com.steveburlison.mapmyargument` |
| `FishersGuide/` | Fishers Guide, a GPS-triggered driving tour of Fishers and Hamilton County | `com.steveburlison.fishersguide` |
| `PauseAndAsk/` | Pause & Ask, a podcast player where you mark good moments, or pause and ask a question about what was just said | `com.steveburlison.pauseandask` |

## How it's built

- **Code** is written and fixed on a Windows PC.
- **GitHub Actions** (`.github/workflows/build.yml`) checks one app on a cloud Mac when it's started, with `gh workflow run build.yml --ref <branch> -f app=OMM` or **Run workflow** on the Actions tab (tick screenshots after a UI change). It runs that app's logic tests and builds it for the iPhone Simulator. Those builds are unsigned. Each run leaves a `report-<App>` artifact whose `errors.txt` lists the compiler errors.
- **TestFlight uploads** also run on a cloud Mac (`.github/workflows/testflight.yml`). Push a tag named `testflight-<App>-<number>`, for example `testflight-OMM-1`, or use **Run workflow** on the Actions tab. It signs with an App Store Connect API key and a certificate key kept as encrypted repository secrets, never in the code. The secrets are the same four as in the say-it-back repo.
- **A Mac** is only a fallback, with `scripts/ship.sh` (below).

## Fallback: on the Mac (once)

1. Update Xcode from the Mac App Store, open it once, and add your Apple ID under **Xcode → Settings → Accounts**.
2. In Terminal:

   ```bash
   git clone https://github.com/Steveburli/ios-apps.git ~/Developer/ios-apps
   ```

## Fallback: on the Mac (each time an app is ready for TestFlight)

```bash
cd ~/Developer/ios-apps
./scripts/ship.sh OMM          # or DoThisNow, MutualSwipe, Littles, Thoughts, MapMyArgument, FishersGuide, or PauseAndAsk
```

It pulls the latest code, archives and signs the app with your Xcode account, and uploads it to App Store Connect. The build appears under TestFlight about 10–30 minutes later.

Each app's `CLAUDE.md` describes its layout, rules and current status.
