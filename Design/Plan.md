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

### On-device AI for missing beer details

**First version implemented.** The optional **Suggest missing details** action in the beer editor ranks historical products with a small quantized model trained on invented name pairs. It also checks recognized label text and the current draft. The model is bundled because it takes about 1.3 KB. Without the model or the private archive, name and label extraction still work. No hosted AI is used.

Each suggested field shows its source. Competing values appear as alternatives, with nothing preselected. Applying selected fields only updates blanks in the draft. The owner can correct them before saving. See [measurements and limitations](Matching.md).

### Next steps

1. **Test on the iPhone 13 Pro Max.** Measure time to first suggestion, peak memory and battery use with and without a photo. Verify camera behavior, cancellation, offline use and the saved record after relaunch.
2. **Check a fresh set of labels.** Separate problems caused by outdated or missing facts from incorrect matches. Consider additional training on properly licensed beer data only if it improves matching. Keep photos, label text, notes, ratings, locations and library history private.
3. **Offer separate online research.** Only when requested, search for official brewery product pages using the beer and brewery names or a product code. Show what will be sent first. Retrieve public information, cache the source URL and retrieval date, and analyze the text on the phone. Treat page text as data and ignore embedded instructions. Offline mode must make no network requests.
4. **Show evidence for each field.** Verify the exact product and variant. Prefer the package and current brewery specifications over historical records. Suggest brewery, origin, style, ABV, IBU, color and ingredients only when the source supports them. Show conflicts side by side and leave unsupported values blank. Never estimate strength or bitterness from style.
5. **Let the owner decide.** Show each proposed value with a label excerpt or source link. Allow individual acceptance, correction or dismissal before saving. Preserve existing edits, barcode associations, photos, ratings and tasting history. Only confirmed origins belong on the map.

**Release checks.** Compare against today's rules on a separate set of verified labels, including local beers, unfamiliar breweries, alcohol-free variants and similar names. Report correct, incorrect and missing values per field separately. Require better coverage without a higher incorrect suggestion rate. Test airplane mode, unavailable sources, conflicting information, cancellation and memory pressure on the target iPhone. Verify that dismissing suggestions changes nothing and that no model input leaves the device.

### Preview scope

Open Prototype.html in a browser. Wide screens show linked views of the same sample collection. On a phone, use the bottom tabs. The demo uses original illustrations, sample data and Natural Earth geography. Photo selection and edits stay in the current page session. Reload to reset. Search and scanning use sample records. Only sample places have map pins.

This section describes the earlier HTML mockup. See the repository README for the native app and testing instructions.
