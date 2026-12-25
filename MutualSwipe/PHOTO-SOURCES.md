# Ready-made deck photos

**Place photos: none.** Until December 24, 2026, 50 cards in the Indianapolis decks used a photo from each place's own website. They were removed before App Store submission because nobody had asked the places for permission (App Review Guideline 5.2). Those cards now show their color and initial. The files and the list of where each came from are in git history, in this file's version at tag `testflight-MutualSwipe-12`.

To use a place's photo again, get its OK in writing first. Then add the image as `MutualSwipe/Starter/Photos/starter-<card id>.jpg` (750×500), put `photo: true` on that card in `Packages/MutualKit/Sources/MutualKit/Starter.swift`, update the photo test in `StarterTests`, and note who said yes here.

## HelloFresh dinners (December 2026)

Still bundled, and **not cleared for the App Store**: Steve decides before submission.

The 29 `starter-hf-*.jpg` photos are each recipe's own photo from its public HelloFresh page (the page's `og:image`, fetched at 1200 px wide from img.hellofresh.com), center-cropped to 750×500. They are for the family's own use. The card's link is the page the photo came from, so the table is the deck itself: `Decks/HelloFresh dinners.csv` (Title → Link).
