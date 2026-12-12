# Semester Wallet

*Make the most of your semester, not just your money.*

A native iPhone app (SwiftUI, iOS 17+) for students on a semester abroad. It has two equal
jobs: a budget that works, and help living the semester well. Everything stays on the phone.

## Run it

You need Xcode 26 (built and tested with 26.6) and, only if you change `project.yml`,
[XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
open SemesterWallet.xcodeproj
```

Pick an iPhone simulator and press Run. To install on your own phone, choose your team under
*Signing & Capabilities* (or set `DEVELOPMENT_TEAM` in `project.yml` and run `xcodegen generate`).

The Xcode project is generated from `project.yml`. After adding or removing source files,
regenerate it:

```bash
xcodegen generate
```

## What's in it

| Tab | What it does |
| --- | --- |
| **Plan** | City, "Week N of M · K weekends left", money left this week. Today's timeline in the city's own time zone with sunset, a slow-day builder, wander blocks, Tonight suggestions within today's money, an evening check-in, Firsts and "Before you leave". |
| **Discover** | For you (match score plus a "Because…" line for every pick), Everyday vs Treat yourself, Browse with category chips, price filters, an area picker and a map, The scene, Going out (best known first, with sub-filters and nightlife areas), Events, and accent-insensitive search that understands kinds of place and offers to switch city. |
| **Lists** | Been (Loved, Fine or Meh; three good visits make it ★ Your spot), Want, Journal, Explored (neighbourhood map) and the My semester recap. |
| **Money** | Setup, fast logging by category, pace and breakdown, a treat jar, honest rollover, CSV export, and JSON backup and restore. |

There's also a 10-question taste quiz with a one-line profile, an on-device recommender that
explains each pick, sample data on first run with "Start with my own", onboarding under a
minute, sharing without accounts, opt-in local reminders and a data-quality loop (flag a
wrong place, then export the notes with OpenStreetMap links).

### Privacy

- No accounts, analytics, tracking or network calls. Place data is bundled with the app, so
  it works offline.
- Your data is one JSON file in the app's Application Support folder (`semester.json`). You
  can export it as a backup and restore it from Settings.
- Sharing a day's plan, a place or your Want list sends readable text plus a
  `semesterwallet://share?d=…` link that carries the data itself (base64url-encoded JSON), so
  no server is involved. The semester recap shares as an image.
- Links out (Google Maps, OpenStreetMap) open only when you tap them. Reminders are local
  notifications and are off until you turn them on.

### Budget method

The weekly figure uses a "remaining pot" method:
(semester budget − spent before this week − moved to the treat jar) ÷ days left × days in this week.
It's set when the week starts and doesn't move during the week. Weeks run Monday to Sunday
in the city's time zone; the first and last weeks are cut to the semester's dates, so
spending before day one comes out of the pot, not out of week 1. Prices are estimates and
the app labels them as such.

## Code map

```
App/
  SemesterWalletApp.swift   entry point, tab shell, URL handling
  Models.swift              places, expenses, plans, journal, store shape
  Stores.swift              persistence, place-data loading, backup/restore, CSV
  Budget.swift              weeks, pace, rollover, treat jar
  Recommender.swift         scoring, time-of-day fit, "Because…" reasons
  Taste.swift               quiz answers → profile and weights
  Time.swift                city clock (time zone, sunset)
  Money.swift               currencies, formatting, price tiers
  Context.swift             per-render context shared by views
  SampleData.swift          first-run sample semester
  Share.swift               share links, reminders
  Theme.swift               colours, type, hairlines (light and dark)
  Views/                    one file per tab, plus place card, quiz, onboarding, settings, maps
  Assets.xcassets/Art       pen-and-ink drawings (city covers, welcome, empty journal)
  Assets.xcassets/TabIcons  the four tab icons (vector SVG)
PlaceData/                  bundled city JSON (built by the pipeline below)
pipeline/                   offline OpenStreetMap pipeline (Node 22)
pipeline/art/inkify.swift   turns a generated drawing into tintable line art
```

## Illustrations and icons

The drawings and tab icons were generated with Higgsfield (GPT Image) as pen-and-ink
line art, then cleaned up so the app can draw them in its own ink colour:

- **Drawings** (`Assets.xcassets/Art`) are template images: black lines on transparency.
  `InkArt` (in `Components.swift`) tints them with `Theme.ink`, so they're dark on paper in
  light mode and pale on ink in dark mode. They're decorative, so VoiceOver skips them.
- **Tab icons** (`Assets.xcassets/TabIcons`) are single-weight SVG strokes on a 24-point
  grid, kept as vectors, so they stay sharp at any size and tint like text. The welcome
  screen reuses three of them.
- **A city cover** appears at the top of Plan only when an image named `cover-<city id>`
  exists, so a city without one just starts at "Today". Only `cover-madrid` exists today.

To add a drawing, generate it as black ink line art on a plain white background, then:

```
swift pipeline/art/inkify.swift generated.png App/Assets.xcassets/Art/cover-lisbon.imageset/cover-lisbon.png 1200
```

That turns white into transparency (darkness becomes the alpha), scales it to the width
given and trims the empty margin. Give the image set a `Contents.json` with
`"template-rendering-intent": "template"` (copy one from `cover-madrid.imageset`).

## Place data pipeline

The data comes from OpenStreetMap through the Overpass API. It's fetched and built offline,
and the result ships inside the app. Data © OpenStreetMap contributors, ODbL. The app credits
this wherever it shows places.

```bash
node pipeline/fetch.mjs                  # fetch every city not yet cached
node pipeline/fetch.mjs madrid lisbon     # fetch only these cities, in this order
node pipeline/fetch.mjs --force madrid    # fetch again even if cached

node pipeline/build.mjs                  # build every cached city into PlaceData/
node pipeline/build.mjs madrid            # build one city
node pipeline/build.mjs --partial         # also build cities still downloading, from the pieces so far
```

- **Fetch** splits each city into small queries (nightlife and culture per area, cafés and
  restaurants in tiles of about 3 km). Each piece is cached in `pipeline/cache/parts/<id>/` as
  it arrives, so a stopped run picks up where it left off. It's polite: one request at a time,
  a pause between requests, backoff with jitter on errors, and a descriptive User-Agent. Set
  `OVERPASS_URL` to use a different Overpass server.
- **Build** classifies places into the app's categories, removes duplicates and closed
  venues, scores popularity, matches the curated "well known" lists, applies per-category
  quotas (generous for nightlife; selection is never by distance), derives 20 to 40
  neighbourhoods, estimates prices with each city's cost multiplier, and parses opening hours.
  It writes `PlaceData/<id>.json`, `PlaceData/index.json`, `pipeline/reports/coverage.md`
  and `pipeline/reports/unmatched.json`.
- **Curated lists** are in `pipeline/curated/<id>.json`: names by group (clubs, bars, rooftops,
  beach, food, brunch, coffee, live), written for this project rather than copied from any
  guide. If a place is mapped under a different name, give alternatives with `|`. The first
  name is the one people know it by: `"Sobrino de Botín|Botín"`. Names too generic to match
  safely (e.g. "Café Central") are skipped and listed in the coverage report.
- After building, rebuild the app so the new `PlaceData/` is bundled.

### Current coverage

| City | State |
| --- | --- |
| Madrid | Complete: 2,142 places, 450 bars, 142 clubs, 36 neighbourhoods, 53 of 56 curated names matched. |
| The other 69 | Set up (areas, cost multipliers and curated lists are written), but the data isn't fetched yet. The app lists them under "Place data on the way". |

The public Overpass servers are slow at the moment and mostly answer with timeouts (HTTP
504), so a full fetch of all 70 cities takes many hours. Run `node pipeline/fetch.mjs` and
leave it running; you can stop and restart it at any time.

## Checks done

- Tested in the iOS Simulator on an iPhone 17 Pro and on a 375 × 812 iPhone 13 mini, in light
  and dark mode, from a fresh install through every tab, the place card, settings, CSV export
  and the quiz.
- Madrid's Going out includes Teatro Kapital, Ištar, Los Amantes, Medias Puri and Shôko
  (OSM spells it "Shoko"), all flagged Well known.
- The app's own log shows no errors.
