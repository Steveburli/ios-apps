# Hooking up the real place data (PC step)

The app ships with 40 **made-up** sample places. Do these steps on Steve's PC to swap in the real ones. No Swift changes are needed if the files match this format.

## 1. Where the files go

Replace everything under `FishersWithKids/Packages/FWKKit/Sources/FWKKit/Resources/data/` with:

```
data/
  kids/index.json
  kids/<category>.json      one per category listed in index.json
  routes/pairs.json         optional
  routes/routes.json        optional
  routes/trails.json        optional
```

The loader is `FolderPlaceSource` in `Sources/FWKKit/Catalog.swift`. It was written from the file names alone, without seeing the PC's files. **Compare the PC's real JSON with the formats below first.** Where they differ, either write an export script on the PC that produces this format, or change the decoding in `Catalog.swift` and `Models.swift`.

## 2. `kids/index.json`

```json
{"version": 1, "sample": false,
 "categories": [{"id": "playground", "title": "Playground", "file": "playground.json"}]}
```

Set `"sample": false`. While it's true the app shows "Sample places. They aren't real".

## 3. `kids/<category>.json`

```json
{"category": "playground", "places": [{ "...": "one object per place" }]}
```

| Field | Required | Values |
|---|---|---|
| `id` | yes | Unique across all files, and never changed later (Never places and outings are saved by id) |
| `name` | yes | |
| `category` | yes | `playground`, `splash_pad`, `indoor_play`, `library`, `museum`, `farm`, `eat_play`, `treat` |
| `lat`, `lon` | yes | Decimal degrees |
| `address` | no | Used in Share and the calendar event |
| `hours` | no | `{"confirmed": true, "months": [5,6,7,8,9], "days": {"mon": ["09:00","20:00"]}}`. A missing day is closed. `months` empty or missing means all year. `confirmed: true` only when checked against the place's own listing. No `hours` at all reads as "Hours not listed". |
| `cost` | no | `free`, `$`, `$$`, `$$$`. Anything else reads as "Cost not listed". |
| `cost_note` | no | "About $12 a child, adults free" |
| `indoor_outdoor` | no | `indoor`, `outdoor`, `both` (default `outdoor`) |
| `stars` | no | 0 to 5 |
| `age_bands` | no | List of `baby`, `toddler`, `preschool`, `grade_school`, `tween`, `teen`. Empty shows "Ages not confirmed". |
| `age_hard_limit` | no | `{"min": 5, "max": 10, "note": "Ages 5–10 only"}`, in years. Only for a rule the place states. It **removes** the place from decks. |
| `age_source` | no | Where the ages came from |
| `parking`, `restrooms` | no | Short text |
| `stroller_friendly` | no | `true` / `false` (default false) |
| `parent_tip` | no | One or two sentences. Original or permitted wording only. |
| `pairs_well_with` | no | List of place ids |
| `videos` | no | Up to 3 of `{"title": "…", "creator": "…", "url": "https://…"}`. Only `https` links show. They open in the browser and are never embedded. |
| `visit_minutes` | no | Typical stay (default 75) |
| `photo` | no | Name of an image in the app's asset catalog. Only photos Steve has the right to use. |

## 4. `routes/`

```json
pairs.json   {"pairs":  [{"place": "id-a", "with": ["id-b", "id-c"]}]}
routes.json  {"routes": [{"id": "rt-1", "title": "Books, then a treat", "stops": ["id-a", "id-b"]}]}
trails.json  {"trails": [{"id": "tl-1", "name": "Loop", "lat": 39.96, "lon": -86.01, "miles": 1.1, "note": "Paved"}]}
```

## 5. Checklist

1. Put the files in place and delete the sample files that aren't replaced.
2. Check every `age_bands` / `age_hard_limit` value against its `age_source`.
3. Check hours, especially seasonal places, and set `confirmed` honestly.
4. Replace every `example.com` video link with a real, credited one, or remove it.
5. Update the tests that assume sample data: `CatalogTests.testBundledSampleLoads` (expects `sample: true`, 38+ places, every category, hours on every place, at least one place with no ages, trails and routes, all within 15 miles of Fishers) and `testSampleFillsADeckOnASaturdayAndInWinter` (expects 12 cards). `testMissingFieldsReadAsUnknown` and the other test files use their own data.
6. Run `gh workflow run build.yml --ref <branch> -f app=FishersWithKids -f screenshots=true` and look at the screens.
7. Update `APP-STORE-LISTING.md` if it mentions counts, categories or towns that changed.

## Also not from the data files

- **Towns and ZIP codes** are a list in `Sources/FWKKit/Query.swift` (`Town`). Add any the real data needs.
- **Weather** is a manual "Bad weather out" switch (on by default December to February). There is no forecast.
- **Drive times** are estimates from straight-line distance (`GeoPoint.driveMinutes`). Spot-check a few against Apple Maps.
