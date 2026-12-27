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

**Menu** (top bar) lists every feature by name, with search, and opens it where it lives. A new feature
gets a line in `MenuSection.all` (`App/Views/MenuView.swift`), so nothing is only findable by scrolling.

| Tab | What it does |
| --- | --- |
| **Plan** | Shortcuts to Plan my day, Plan a trip, Quests and Events. City, "Week N of M · K weekends left", money left this week. Today's timeline in the city's own time zone with sunset, a slow-day builder, wander blocks, Tonight suggestions within today's money, an evening check-in, Firsts and "Before you leave". |
| **Explore** | Five tabs. For you (match score plus a "Because…" line for every pick, Everyday vs Treat yourself); Browse (Everything with category, price and area filters and a map, or Student favourites, Going out and The scene); Map (neighbourhoods and their vibes); Deals (free and student offers); My places. Search is accent-insensitive, understands kinds of place and offers to switch city. |
| **My places** (in Explore) | Been (Loved, Fine or Meh; three good visits make it ★ Your spot), Want, Journal, Explored (neighbourhood map) and the My semester recap. |
| **Groups** | Your groups (with what you owe or are owed in each), New group, and a group's page: Plans, Costs, Places and People, with Invite from Contacts or by link. |
| **Money** | Setup, fast logging by category, pace and breakdown, a treat jar, honest rollover, the currency converter, and Export and back up (CSV, JSON backup and restore), which is in Settings too. |

Student favourites (spots that keep coming up with students abroad and on TikTok and Instagram, with why people love them) feed suggestions and Plan my day. There's also a 15-question taste quiz (many questions take up to three answers) with a short profile, an on-device recommender that
explains each pick, a four-step start (your profile, your city and part of town, budget and dates, then the taste quiz, now or later) with a Get started card on Plan, an optional
example semester with "Start with my own", sharing without accounts, opt-in local reminders, notifications from groups and a data-quality loop (flag a
wrong place, then export the notes with OpenStreetMap links).

Walking times are measured from your home base (the centre, or a neighbourhood you pick in
Settings) as straight-line distance × 1.3 at 80 m a minute, and shown as transit past 50
minutes. Some "cities" are regions (Thailand runs from Bangkok to Chiang Mai and the islands;
Sicily, Tuscany): past about 18 km a place shows its distance instead ("≈ 580 km away"), so
pick a home base in the part you're living in.

### Privacy

- No analytics or tracking, and no account unless you sign in. Apart from signing in, iCloud
  sync and groups, a once-a-day download of `PlaceData/deals.json` from this repo (a plain request that
  sends nothing about the person), the street map under Explore › Map (Apple Maps, for the
  area on screen) and the university and home town in the profile (what's typed goes to
  Apple's map search, which suggests matches; `ProfileSearch` in `GroupsView.swift`) the app makes no network calls. Place data is bundled with the app, so the
  rest works offline.
- Location is asked for only when someone taps "Show where I am" on the map or turns on
  "Learn from where I go", and it stays on the phone.
- Your data is one JSON file in the app's Application Support folder (`semester.json`). You
  can export it as a backup and restore it from Settings.
- A profile (name, photo, university, home) is optional and only goes to people in a group
  you make or join. What you add to a group goes to everyone in it, through iCloud, in
  encrypted fields; anyone with a group's invite link can join it.
- Inviting from Contacts uses Apple's contact picker, which runs outside the app: there's no
  Contacts permission, the app only gets the people you pick, uses their number or email to
  address the message you send, and keeps nothing.

### Earning from booking links

The trip planner's Booking.com links ("Prices" next to a stay, and "Find a room in …") can earn
a commission through the [Booking.com Affiliate Partner Programme](https://www.booking.com/affiliate-program/v2/index.html).
Once you're approved, put your partner ID in `project.yml`:

```yaml
BOOKING_AFFILIATE_ID: "1234567"
```

(or set it under the SemesterWallet target's Build Settings in Xcode), then build. Every
Booking.com link then carries `aid=<your ID>` and a `label` naming the button
(`semesterwallet-trip-stay` or `semesterwallet-trip-area`), so the partner dashboard shows
which placement earns. Nothing about the person is added to the link. With the ID set, the
trip planner says under the links that the app may earn a commission, and Settings' privacy
text says the same; with it empty the links are plain and neither line shows. Before you
ship, read the programme's terms on disclosure and on where links may appear, and add the
partnership to the App Store listing's privacy answers if it changes them.

### Accounts and sync

An account is Sign in with Apple or Sign in with Google (Settings › Account, or "Bring back a
saved semester" on the welcome screen). There's no server: signed in either way, the semester
and the journal photos sync through the person's own private iCloud database, in CloudKit
encrypted fields, so only their own devices can read them and nothing reaches the developer.
Because the data lives in iCloud, a Google account's semester shows up on phones signed in to
the same iCloud.

- Each account has its own zone in the container `iCloud.app.semesterwallet` (`ICloudStore.swift`):
  `Semester` for an Apple account, `Semester-google-<id>` for a Google one. A zone holds one
  `Semester` record (compressed JSON) and a `Photo` record per journal photo.
- Google sign-in (`GoogleAuth.swift`) is OAuth with PKCE in the system's web sign-in sheet, with
  no Google SDK. It asks only for `openid profile`, keeps the account's ID and first name, and
  drops the tokens.
- Two phones that changed things apart are merged item by item (`JSONMerge.swift`) against
  the version both last saw, so neither loses anything. An edit beats a delete, and when both
  changed the same field the more recent phone wins.
- What a phone learned from location (`detectedVisits`) and the switches that ask iOS for a
  permission (Learn from where I go, calendar, reminders) stay on that phone.
- Sign out keeps everything on the phone and in iCloud. Delete account removes the account's
  zone. Erase everything does both when signed in.

**Setting up Google sign-in.** Google sign-in only appears when the build has a client ID (build
setting `GOOGLE_CLIENT_ID`, read from Info.plist as `GoogleClientID`). To get one, in Google
Cloud Console:

1. Create a project. Under Google Auth Platform, fill in Branding (app name, support email) and
   set Audience to External. The app only uses the basic `openid` and `profile` scopes.
2. Under Clients, create an OAuth client of type **iOS** with the app's bundle ID, and copy
   its client ID (`….apps.googleusercontent.com`). An iOS client ID isn't a secret.
3. Publish the app (Audience › Publish app). While it's in Testing, only listed test users can
   sign in.

Then set `GOOGLE_CLIENT_ID` in `project.yml` and the project, or pass it to `xcodebuild`.

Before a TestFlight or App Store build, also deploy the CloudKit schema (including the
`GroupItem` record type) to production in CloudKit Console (debug builds use the development environment), and enable iCloud and Sign
in with Apple for the App ID.

### Profile and groups

Groups have their own tab, **Groups**: your groups, New group, and how friends see you. Tap
your picture in the top bar for **You**: your profile and Settings. A profile
is a name, an optional photo (cropped to a 320 px square), a university and where you're from.
It's kept with the semester, so it syncs and is backed up with it.

A group (a flat, a course, a weekend away) has four parts:

- **Plans**: stops anyone adds for a day. They show in everyone's Plan timeline in a blue
  line ("with Porto weekend · added by Sam") and count as busy time. From a place's page,
  "My week" can put a place on a group's week instead of your own.
- **Costs**: who paid what and who it's split between (equally). Balances work out who owes
  whom in as few payments as it takes; "Settle up" or "Mark paid" records the payment. Your
  share can also go into your own budget as an expense. Money › Who owes who lists what's
  open across groups.
- **Places**: a shared list anyone adds to from a place's page, with a vote each; the most
  wanted come first.
- **People**: everyone's profile. The maker can rename or delete the group; others can leave.

Groups need iCloud but not an app account. Each group is its own CloudKit zone in the maker's
private database, shared with a zone-wide `CKShare` (anyone with the link can join and add).
Members see it in their shared database. Everything is one record type, `GroupItem`, with the
kind and a JSON body in encrypted fields, so a change touches one small record (`Groups.swift`):
`info`, `member-<user>`, `plan-<id>`, `cost-<id>`, `place-<placeId>`, `vote-<placeId>-<user>`.
Groups work offline first: changes are saved on the phone (`groups.json`) and pushed on the
next sync, which runs when the app opens, after a change and on pull to refresh.

**Live updates** (`Groups.swift`, `GroupNews.swift`). Each phone asks iCloud for a silent push when a
`GroupItem` changes in its private or shared database, then syncs and compares its old copy with the new
one to say what friends did ("Sam added Dinner, Thu 31 Dec at 20:30"). With the app open that's a banner;
otherwise it's a notification, if the person turned them on under Groups (it's only offered once they have
a group). A group's page lists the latest changes, and the Groups tab shows a dot for unseen ones. Votes
and renames show in the group but don't notify. iOS decides when silent pushes arrive and drops them for an
app that was force-quit, so while Groups is on screen the app also checks every 15 seconds. This needs
the Push Notifications capability on the App ID, as well as iCloud.

**Invite** on a group's page offers two ways in. *From Contacts* opens Apple's contact picker
(pick several at once); the app then opens a Messages draft to them with the invite link (a
contact's mobile number first, then any number, then an email), or Mail when Messages isn't set
up, or the share sheet when neither is. *Share the invite link* goes straight to the share
sheet. Without iCloud, Invite is greyed out and the note under it says why.

Invite links open the app through `CKSharingSupported` and the scene delegate in
`Groups.swift`. Trying it end to end needs two iPhones signed in to different Apple IDs.

### Colours

`Theme.swift` holds both palettes; every text colour meets WCAG AA on its background.

| Role | Light | Dark |
| --- | --- | --- |
| Background (`paper`) | `#FFFFFF` | `#0A0F1E` |
| Sections (`paperRaised`) | `#F4F5F7` | `#121A2E` |
| Lines (`rule`) | `#E3E6EC` | `#222A40` |
| Text, navy-black (`ink`) | `#0B1533` | `#EEF0F6` |
| Secondary text (`inkSoft`) | `#5B6275` | `#A3AABC` |
| Klein Blue accent (`accent`) | `#002FA7` | `#8EA6FF` |
| Rose wash (`roseWash`) | `#F6E3E1` | `#3A2229` |
| Rose text, also warnings (`rose`) | `#8A3446` | `#F0A9B6` |

Klein Blue is for links, selection and the group line in the timeline. The rose wash with rose
text marks warm highlights (the sample-semester banner, today's pick, badges, avatars). Place
categories keep their own colour and icon each, so the list stays easy to scan. The dark
values are lifted versions of the same hues so they read on navy. The widgets use the same
palette.

### Budget method

The weekly figure uses a "remaining pot" method:
(semester budget − spent before this week − moved to the treat jar) ÷ days left × days in this week.
It's set when the week starts and doesn't move during the week. Weeks run Monday to Sunday
in the city's time zone; the first and last weeks are cut to the semester's dates, so
spending before day one comes out of the pot, not out of week 1. Prices are estimates and
the app labels them as such.

Amounts are stored in the city's own currency. Changing city to one with a different currency
converts the budget, spending, jar, event costs and trip fares at the reference rates in
`PlaceData/index.json` (`fxPerEur`), and Settings says so in a line ("1 EUR ≈ 390 HUF"). If the
sample semester is still showing, it's laid out again with the new city's places. Price
levels use the currency's sign where it has a one-character one (€€, £££, ¥¥, ฿฿, ₪₪); otherwise they're
words: cheap, mid-range, pricey, splurge. Amounts in dollars other than US dollars say whose
("A$37"), so a Sydney price never reads like the "≈ $16" home-currency hint beside it.

## Code map

```
App/
  SemesterWalletApp.swift   entry point, tab shell, URL handling
  Models.swift              places, expenses, plans, journal, store shape
  Stores.swift              persistence, place-data loading, backup/restore, CSV
  Sync.swift                accounts, the sync engine, sign-in buttons, Settings › Account
  ICloudStore.swift         a signed-in semester in the person's iCloud (CloudKit)
  GoogleAuth.swift          Sign in with Google (OAuth + PKCE, no SDK)
  JSONMerge.swift           three-way merge of two phones' semesters
  Groups.swift              profile, groups (CloudKit sharing), balances, invite links, live updates
  GroupNews.swift           what friends changed, in words
  Neighbourhoods.swift      neighbourhood shapes and vibes, worked out on the phone
  Budget.swift              weeks, pace, rollover, treat jar
  Recommender.swift         scoring, time-of-day fit, "Because…" reasons
  Taste.swift               quiz answers → profile and weights
  Time.swift                city clock (time zone, sunset)
  Money.swift               currencies, formatting, price tiers
  Context.swift             per-render context shared by views
  SampleData.swift          the optional example semester
  Share.swift               share links, reminders
  Theme.swift               colours, type, hairlines (light and dark)
  Views/                    one file per tab, plus place card, quiz, onboarding, settings, maps
                            (NeighbourhoodMapView.swift is Explore › Map, GroupsView.swift is
                            the Groups tab, You, the profile editor and a group's page)
  Assets.xcassets/Art       pen-and-ink drawings (city covers, welcome, empty journal)
  Assets.xcassets/TabIcons  the tab icons (vector SVG)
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
  grid, kept as vectors, so they stay sharp at any size and tint like text.
- **The welcome picture** (`WelcomeBanknote` in `Brand.swift`) is the brand's banknote: a rosette drawn in code
  around an example weekly figure, over `cover-madrid`. It draws itself once, and is simply there with
  Reduce Motion on. `RosetteFigure` is the same idea in the city and budget steps, with the picked city's name and
  then the weekly amount inside.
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
  quotas (generous for nightlife; selection is never by distance), derives up to 36
  neighbourhoods (mapped as points or as outlines, like Venice's sestieri; Tokyo's numbered
  blocks such as "Shibuya 3" count as one area), estimates prices with each city's cost multiplier, and parses opening hours.
  It writes `PlaceData/<id>.json`, `PlaceData/index.json`, `pipeline/reports/coverage.md`
  and `pipeline/reports/unmatched.json`.
- **Curated lists** are in `pipeline/curated/<id>.json`: names by group (clubs, bars, rooftops,
  beach, food, brunch, coffee, live), written for this project rather than copied from any
  guide. If a place is mapped under a different name, give alternatives with `|`. The first
  name is the one people know it by: `"Sobrino de Botín|Botín"`. Alternatives can be in the
  local script (`"Romantso|Ρομάντσο"`). Start a name with `=` to accept only an exact match,
  for names that would otherwise pick up a different place by prefix
  (`"=Connaught Bar"` must not become The Connaught Grill). Generic names (e.g. "Café
  Central") match only when the whole name is unique in the city; otherwise they're skipped
  and listed in the coverage report.
- **Student favourites** are in the same files, under `"favourites"`. Each entry names a
  mapped place by its id and name, says who loves it (`"buzz": "students"` for spots students
  abroad keep recommending, `"tiktok"` for ones big on TikTok and Instagram) and why, in one
  line. The build tags the place and always keeps it. If the map data changes and the id is
  gone, it looks for the name; a favourite it can't find is listed in the coverage report.
  A spot the map is missing (Bunkers del Carmel, Golden Gai) gets an `"add"` with its
  category, kind, position and price level, plus `"spend"` for a checked price per head in
  local money (Széchenyi Baths' ticket). Keep an entry's id when you edit it: saved lists
  refer to places by id. 39 cities have favourites so far (294 mapped places and 47 added).
- **Names in other scripts**: a place whose name isn't in Latin letters is shown by its
  `name:en` (or a `name:xx-Latn` value), else romanised (Greek follows ELOT 743), else another
  language's Latin-script name. The original goes in the record's `l` field; the place card
  shows it under the title (what the sign over the door says), search finds either, and
  Google Maps is searched with it. A place left with no readable name (in Tokyo, kanji with
  no romaji mapped) is skipped unless it's on the curated list, where the list's name is used.
- **Places to sleep**: hostels, guesthouses, apartments and hotels are kept apart from the
  places to go, in each city file's `stays` list, so they never turn up in suggestions or day
  plans. Up to 30 per trip style in a big city (20 mid, 12 small), best documented first:
  `s` is 0 shoestring (hostels), 1 comfortable (guesthouses, apartments, hotels up to 3★),
  2 treat (4★ and up, and hotels with no stars mapped). The trip planner suggests the
  neighbourhood nearest the middle of the plan and up to three stays of the chosen style near
  it, each with a Booking.com search for the trip's dates (prices and availability are never
  in the data; the links can carry an affiliate ID, see *Earning from booking links*). To add stays to cities already fetched, run `node pipeline/fetch.mjs --stays`
  (it downloads only the new pieces while the cached ones are still there), then build.
- **Neighbourhoods**: places are given the nearest neighbourhood within 3.5 km. On the phone,
  Explore › Map shades each one by its vibe (`App/Neighbourhoods.swift`): its shape is the part
  of the city nearer its centre than any other's, cut to a circle around its places, and its
  vibe is the kind of place that stands out there against the whole city (well-known places
  and student favourites count extra; the city's nightlife areas lean towards Nightlife). A
  neighbourhood with under six places is "Quiet & local"; a busy one where nothing stands out
  is "A bit of everything". A city can
  tune this in `pipeline/cities.mjs`:
  - `areaReach`, a shorter reach. Toledo uses 1.5 km because its old town has no neighbourhood
    mapped, and no name is better than the suburb across the river.
  - `areaPoints`, its own named points, where the mapped neighbourhoods are street blocks or
    missing: Kyoto (2,300 blocks such as "Nijuikkencho", so Gion, Pontochō, Kawaramachi and
    others instead), Chiang Mai (one mapped community, so Old City, Nimman and Night Bazaar),
    Bangkok's Khao San, Thonglor and Ari, Perth CBD, and Lisbon, whose mapped neighbourhoods
    are mostly the parishes abolished in 2012 (Encarnação, Mártires, Socorro), so Bairro Alto,
    Chiado, Baixa, Príncipe Real, Intendente, Arroios, Alcântara and Belém instead. Each point
    was checked against the places mapped around it.
  - `areaNamesEn`, English names where visitors use them: Malta's Sliema and Saint Julian's,
    not Tas-Sliema and San Ġiljan.
  - `areaRename`, for single names: Patong, not Pa Tong; Lisbon's Santa Justa is Rossio and
    Santos-o-Velho is Santos; Valletta for its districts; Vieil Antibes and Essaouira Medina
    where "Vieille Ville" and "Medina" wouldn't say which town; Tromsdalen, not
    "Tromsdalen - Romssavággi". A rename to `null` drops a name, such as one another name
    already covers.

  Thai "community" markers (a few streets each), stations and resorts aren't used as
  neighbourhoods, and a piece of a mapped neighbourhood ("The New North - South part") joins
  the whole.

  The app keeps a visit's neighbourhood by its place and the home base by where it is, so a
  rebuild that renames or renumbers a city's neighbourhoods doesn't move them. A home base
  saved before then points at the old list by number, and a planned wander keeps its
  neighbourhood's name, so `AreasBefore` in `App/Neighbourhoods.swift` keeps Lisbon's list
  from before its names changed and the app finds where each one is now.
- After building, rebuild the app so the new `PlaceData/` is bundled.

### Current coverage

67 cities are built and can be picked in the app:

| City | Places | Bars | Clubs | Neighbourhoods | Well known matched |
| --- | ---: | ---: | ---: | ---: | --- |
| London | 2,133 | 450 | 132 | 36 | 53 of 59 |
| Paris | 2,093 | 450 | 93 | 36 | 53 of 60 |
| Madrid | 2,143 | 450 | 143 | 36 | 54 of 56 |
| Barcelona | 2,077 | 450 | 75 | 36 | 50 of 58 |
| Seville | 1,201 | 280 | 24 | 36 | 34 of 43 |
| Valencia | 1,236 | 280 | 43 | 36 | 29 of 34 |
| Granada | 1,126 | 280 | 21 | 26 | 25 of 28 |
| Málaga | 1,026 | 167 | 22 | 36 | 22 of 34 |
| Marbella | 385 | 45 | 11 | 22 | 11 of 20 |
| San Sebastián | 914 | 280 | 9 | 29 | 26 of 31 |
| Toledo | 360 | 66 | 3 | 3 | 11 of 13 |
| Ibiza | 625 | 119 | 28 | 28 | 24 of 32 |
| Mallorca | 1,075 | 191 | 37 | 36 | 18 of 30 |
| Tenerife | 1,138 | 280 | 31 | 35 | 10 of 12 |
| Costa Brava | 485 | 87 | 5 | 24 | 6 of 12 |
| Rome | 1,967 | 374 | 43 | 21 | 42 of 58 |
| Florence | 1,200 | 246 | 15 | 21 | 36 of 49 |
| Milan | 2,057 | 450 | 55 | 36 | 48 of 56 |
| Bologna | 1,225 | 280 | 13 | 23 | 32 of 41 |
| Venice | 961 | 172 | 3 | 11 | 30 of 38 |
| Verona | 617 | 113 | 4 | 13 | 17 of 20 |
| Parma | 581 | 61 | 4 | 9 | 8 of 15 |
| Amalfi Coast | 415 | 62 | 2 | 22 | 14 of 23 |
| Cinque Terre | 436 | 64 | 3 | 21 | 15 of 17 |
| Dolomites | 587 | 130 | 7 | 19 | 10 of 21 |
| Tuscany | 1,087 | 138 | 8 | 25 | 15 of 19 |
| Sicily | 1,218 | 275 | 12 | 35 | 28 of 35 |
| Sardinia | 872 | 35 | 8 | 33 | 9 of 15 |
| Berlin | 2,129 | 450 | 126 | 36 | 53 of 59 |
| Munich | 2,020 | 450 | 51 | 36 | 41 of 54 |
| Amsterdam | 2,046 | 450 | 46 | 36 | 45 of 58 |
| Brussels | 1,258 | 280 | 38 | 36 | 38 of 45 |
| Dublin | 1,817 | 443 | 26 | 36 | 50 of 54 |
| Edinburgh | 1,236 | 280 | 28 | 36 | 50 of 55 |
| Lisbon | 1,960 | 361 | 48 | 36 | 49 of 57 |
| Porto | 1,195 | 219 | 36 | 36 | 41 of 51 |
| Prague | 2,071 | 450 | 69 | 25 | 45 of 57 |
| Vienna | 2,073 | 450 | 69 | 36 | 51 of 58 |
| Budapest | 2,041 | 450 | 37 | 36 | 45 of 55 |
| Kraków | 1,186 | 237 | 39 | 25 | 34 of 47 |
| Warsaw | 1,886 | 300 | 54 | 36 | 31 of 45 |
| Copenhagen | 2,028 | 450 | 54 | 32 | 51 of 56 |
| Stockholm | 1,851 | 275 | 30 | 36 | 44 of 56 |
| Athens | 1,930 | 335 | 72 | 36 | 29 of 49 |
| Mykonos | 174 | 22 | 6 | 18 | 14 of 31 |
| Hvar | 167 | 18 | 3 | 5 | 10 of 15 |
| Malta | 840 | 133 | 7 | 17 | 21 of 25 |
| Iceland | 535 | 62 | 13 | 18 | 34 of 43 |
| Tromsø | 189 | 21 | 3 | 11 | 11 of 15 |
| Interlaken | 244 | 26 | 5 | 14 | 10 of 13 |
| Chamonix | 156 | 36 | 0 | 5 | 8 of 15 |
| Lucerne | 527 | 71 | 10 | 16 | 13 of 16 |
| South of France | 1,235 | 270 | 25 | 36 | 34 of 49 |
| Albania | 1,061 | 280 | 16 | 36 | 8 of 13 |
| Morocco | 794 | 54 | 11 | 25 | 24 of 30 |
| Tel Aviv | 1,289 | 153 | 20 | 36 | 32 of 47 |
| Cape Town | 845 | 77 | 16 | 24 | 40 of 50 |
| Tokyo | 2,083 | 450 | 81 | 36 | 38 of 59 |
| Kyoto | 1,016 | 186 | 7 | 14 | 28 of 44 |
| Thailand | 2,050 | 450 | 121 | 36 | 48 of 66 |
| Bali | 903 | 166 | 21 | 17 | 46 of 53 |
| Sydney | 1,957 | 450 | 32 | 36 | 44 of 60 |
| Melbourne | 1,928 | 450 | 27 | 34 | 46 of 61 |
| Perth | 1,034 | 179 | 27 | 15 | 34 of 53 |
| Byron Bay | 142 | 14 | 2 | 1 | 13 of 21 |
| Cairns | 268 | 19 | 2 | 8 | 14 of 19 |
| Queenstown | 274 | 40 | 2 | 6 | 29 of 35 |

Most of the unmatched names are places that aren't mapped, are mapped without a `name` tag,
or are outside the city's download area (many of Athens's, Ibiza's and Marbella's misses are
beach clubs on the coast; the Dolomites' are mountain huts); `pipeline/reports/unmatched.json`
lists each one with the closest names found. Small places have few clubs (Venice 3, Amalfi 2,
Byron Bay 2, Chamonix none mapped at all): that's what's there, not a gap. Mykonos and Perth
miss many of their best-known bars and beach clubs because they're on beaches outside the
download area or not mapped. Byron Bay is one neighbourhood: the town is mapped as a single place.

The other 3 (Greek Islands, Dubrovnik and Zermatt) are set up, with areas, cost multipliers and
curated lists written, but their data isn't fetched yet: the server kept timing out on them. The city picker shows them under
"Coming soon". The public Overpass servers are slow at the moment and often answer with
timeouts (HTTP 504), so a full fetch takes many hours. Run `node pipeline/fetch.mjs` and leave
it running; you can stop and restart it at any time, then run `node pipeline/build.mjs` and
rebuild the app.

## Checks done

- Tested in the iOS Simulator on an iPhone 17 Pro and on a 375 × 812 iPhone 13 mini, in light
  and dark mode, from a fresh install through every tab, the place card, settings, CSV export
  and the quiz.
- Madrid's Going out includes Teatro Kapital, Ištar, Los Amantes, Medias Puri and Shôko
  (OSM spells it "Shoko"), all flagged Well known.
- Changing city converts money both ways (Madrid → Prague → Athens → Budapest), lays the
  sample semester out again for the new city, and shows forint and koruna price levels as
  words. An Athens place card shows the Greek name under the romanised one.
- Tokyo: Going out lists Womb, Kamiya Bar and Blue Note Tokyo as Well known, with Kabukichō,
  Udagawachō and Dōgenzaka as the nightlife areas; the Kamiya Bar card shows 神谷バー under
  the title and prices in yen ("≈ ¥2,500 a head"). Sydney shows "A$402.12 left this week".
- Thailand shows baht with the sign ("฿9,079 left this week", "≈ ฿410 a head · ฿฿฿"); a
  Chiang Mai jazz bar seen from Bangkok reads "≈ 590 km away". Kyoto's nightlife areas are
  Sanjō, Karasuma, Nishiki and Pontochō; Tel Aviv's are Florentin, Lev Tel Aviv and Old North,
  in shekels ("≈ ₪76 a head · ₪₪").
- The app's own log shows no errors.
