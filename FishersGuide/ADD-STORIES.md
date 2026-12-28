# Writing stories for the wider tour

The wider area is Fishers, the towns around it and north Indianapolis. Steve writes or collects the stories.

For each place, give Claude these five things:

1. Name:
2. Address, or a spot on the map:
3. Kind (history, nature, arts, entertainment or landmark):
4. The story, as you'd say it out loud to a passenger (3 to 6 sentences):
5. Where the facts came from (a link or a book):

Claude adds them to `Packages/GuideKit/Sources/GuideKit/Resources/FishersTour.json`. The app only listens for
places within 25 km, so a much longer list stays quick.
