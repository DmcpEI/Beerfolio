# Beerfolio
## Personal iPhone beer library · Design and build plan

**Goal** — Recognize a beer by its label, see how you rated it, and save a new tasting in a few taps. Aim for under ten seconds when a scan returns a clear match.

### The design

Use native iPhone typography, white space, near-black text and one amber accent. Let the beer labels supply most of the color. Use light and dark appearances, Dynamic Type, VoiceOver labels, and touch targets of at least 44 points. Start in English and prepare the interface for Portuguese.

| Screen | What you can do |
| --- | --- |
| Library | Search locally, switch between list and grid, filter favorites, styles, countries, breweries and alcohol range, and sort by rating, recency or name. |
| Beer profile | See the label, latest rating, brewery, style, origin, alcohol content and dated tasting history. Edit details, replace the image, mark a favorite or add a tasting. |
| Add beer | Scan, search online by beer or brewery, or enter manually. Review the match and score it from 0.0 to 10.0 in 0.1 steps. Only name and score are required. |
| Map | Start with countries of origin. Switch to tasting locations. Tap a count or the equivalent list row for that collection. |
| Statistics | Count beers and tastings separately. Show countries, breweries, top beers, styles, score distribution and trends. |

### How the collection works

- **Beer** — One record per beer. Store its name, brewery, country, city, family, style, ABV, bitterness, color, description, ingredients, package identifiers, favorite status and image when available. Keep unknown fields empty. Multiple package codes can identify one beer.
- **Tasting** — Each entry links to one beer. Store score as an integer from 0 to 100 and display one decimal place. Allow a date, place, serving type, notes, personal photo and “would drink again” preference. Never invent dates for imported entries.
- **Scores** — Show the latest score in the library. Keep every earlier score in the profile. Give each beer equal weight in the collection average. In Tasted mode, use the latest score for that beer at that place.
- **Photos** — Automatically fetch the product image after confirming a catalog match, when available and permitted. Cache the image with attribution. If offline, allow saving immediately and retry later. Use a neutral placeholder if neither image exists.
- **Cover choice** — Take a photo while tasting or select one from Photos. Use it as the cover, retain the catalog image, and let the user switch covers. Each tasting keeps its own photo. A new tasting without a photo leaves the existing cover alone. A catalog refresh never overrides a chosen photo. Keep personal photos out of catalog requests and include them in backups.
- **Map** — Count distinct beers per country or tasting place. Keep unconfirmed origins out of country totals. Never infer origin from a retail market or barcode prefix. Allow manual places without location access. Use brewery coordinates for closer zoom levels when known.

### Build sequence

1. **Validate lookup quality.** Test a representative set of local, imported and craft beers against [Open Food Facts](https://openfoodfacts.github.io/openfoodfacts-server/api/). Measure correct matches, missing photos, styles and origins separately. Evaluate a beer-specific catalog if needed. Review image licenses and attribution before use.
2. **Build the offline library.** Use SwiftUI and SwiftData in Xcode. Implement profiles, image storage, ratings and tasting history. Add local search, sorting, editing and a restorable backup before migrating data.
3. **Connect lookup and capture.** Use VisionKit for retail barcodes and product QR codes. Treat website-only QR codes as unconfirmed and offer search. Keep manual entry available with no network or camera access. Show likely duplicates before saving.
4. **Build the map and statistics.** Use MapKit and Swift Charts. Check that repeat tastings never inflate beer counts and that tasting in two places adds one beer to each place.
5. **Migrate Notes.** Paste entries, parse decimal points and commas, preview proposed matches, flag ambiguous names or scores and review duplicates. Preserve original text and scores. Confirm totals before and after import. Add CSV export and verify a full backup restores photos and history.
6. **Test on iPhone.** Check actual labels, small screens and landscape, large text, light and dark modes, screen reader controls, photo replacement, offline saving, camera denial and backup restoration. Choose a long-term installation method and evaluate optional private iCloud sync.

### Preview scope

Open Prototype.html in a browser. Wide screens show linked views of the same sample collection. On a phone, use the bottom tabs. The demo uses original illustrations, sample data and Natural Earth geography. Photo selection and edits stay in the current page session. Reload to reset. Search and scanning use sample records. Only sample places have map pins.

This section describes the earlier HTML mockup. See the repository README for the native app and testing instructions.
