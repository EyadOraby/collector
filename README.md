# Collector

Scan a coin or banknote, let Claude identify it, and keep your own notes on every piece.

**Web app:** https://eyadoraby.github.io/collector/ · **Android:** [latest APK](https://github.com/EyadOraby/collector/releases/tag/android)

## What it does

- **Scan** with the camera or pick a photo
- **Identify** the country, denomination, currency, year or era, material and what the piece shows, using Claude (`claude-opus-5-5`) with a JSON schema, so the answer always comes back as clean fields
- **Link it to Numista**: after identification, the app searches the [Numista](https://en.numista.com) catalogue and lists the likeliest matches; pick one to keep its issuer, years, composition, weight, size, catalogue references, pictures and link with the piece (empty fields are filled in from it)
- **Check and edit** every field, then add your own notes: where it came from, its condition, the story
- **Browse** coins and banknotes in a cabinet-style grid, with counts by kind and country
- **Search** by name, country, year or notes, and filter by coins, banknotes, one country or one era
- **Sort by age** (oldest or newest first, grouped under eras from ancient to 2000 onward) or by country. The era comes from the year or era field (decades, ranges, centuries, BC, and Hijri years marked AH all work) or, failing that, from the linked Numista entry
- **See where they come from** on a world map shaded by how many pieces each country has (Natural Earth outlines, public domain)
- **Publish a public gallery**: export `collection.json` for the [Coins and banknotes page](https://portfolio-alpha-sepia-82.vercel.app/#off-duty/coins-and-banknotes) on my portfolio, where anyone can browse the pieces on a world map. Country, denomination and kind are always in it; you choose whether to add the photo, year and era, currency, material, description and Numista link. Notes, keys and Numista's pictures are never in it
- **Back up** everything, notes included, to `collector-backup.json`, and **import** it on another device; pieces you already have are skipped

## Your keys stay on your device

Identification needs an Anthropic API key, and catalogue details need a Numista API key (request one at [numista.com/api](https://en.numista.com/api/) with a Numista account). Both are entered in Settings, stored on the device only (IndexedDB on the web), and sent only to `api.anthropic.com` and `api.numista.com`. There is no server in between. Without keys, the app still works and you fill in the details yourself.

## How it is built

- Flutter for Android and the web; Hive for entries and photos on the device
- `lib/data/identifier.dart`: one Messages API call with the photo, structured output, a fallback model if the request is declined, and plain-language errors
- `lib/data/numista.dart`: catalogue search (ranked by kind and year) and details from the Numista API v3, with plain-language errors
- `lib/data/era.dart`: reads a year from free text, places pieces in eras, sorts and groups them
- `lib/data/store.dart`: the collection, the keys, the backup and the public export (only the fields you chose) with JPEG thumbnails
- Tests cover both API clients (mocked), era parsing and sorting, storage, backup and the public export (no notes or keys), and the scan, identify, link and save flow
- CI checks formatting, analysis and tests on every pull request, then deploys the web app and builds the APK from `main`

## Run it

```sh
flutter pub get
flutter run -d chrome
```

MIT licence.
