# Beerfolio

A private iPhone library for beer ratings, label photos, tasting notes and maps. Requires iOS 17 or later. Uses SwiftUI, SwiftData, MapKit, VisionKit and Swift Charts. No third-party packages or API keys.

<p align="center">
  <img src="Design/Screenshots/library.webp" width="31%" alt="Beerfolio library showing Coral Puro Malte, Delirium Tremens, Super Bock and their sample ratings">
  <img src="Design/Screenshots/profile.webp" width="31%" alt="Coral Puro Malte profile with its bottle photo, brewery, style, alcohol content and tasting history">
  <img src="Design/Screenshots/statistics.webp" width="31%" alt="Statistics for ten beers across seven countries, with a chart of the latest ratings">
</p>

<details>
<summary>Dark mode · Photo grid, beer map and on-device suggestions</summary>

<p align="center">
  <img src="Design/Screenshots/grid-dark.webp" width="31%" alt="Library grid with photos of bottles and cans in dark mode">
  <img src="Design/Screenshots/map-dark.webp" width="31%" alt="Beer map showing European origins and average ratings by country">
  <img src="Design/Screenshots/review-dark.webp" width="31%" alt="Reviewing the suggested brewery, origin, style and alcohol content for Delirium Tremens">
</p>

</details>

Captured in the iPhone 17 simulator with real beers and sample tastings. Product photos by [Open Food Facts contributors](Design/Screenshots/Credits.md) under [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/).

## Try it

- **Start from Notes.** Open the Library menu, choose **Paste from Notes** and paste a line such as `Coral Puro Malte - 8,7`. Check the name and score before importing.
- **Rate a beer again.** Open its profile and select **Add tasting**. A new photo becomes the cover. Earlier ratings and photos stay in the tasting history.
- **Explore your map.** Choose **Map → Origin** and tap a country to see its beers. Switch to **Tasted** to see the places where you drank them.

### Suggest missing details

1. Choose **Add beer → Enter manually** and enter a full name, such as `Delirium Tremens`. For an archive match, first [build the private reference](#rebuild-the-private-reference). A photo of the label can also supply evidence on its own.
2. Tap **Suggest missing details**. Beerfolio checks the current entry, label text and available photo on the device. A small neural network ranks possible matches from the optional historical archive. This action works offline.
3. Check each source against your package. Select only the values you want. If two sources disagree, choose at most one value for that field.
4. Tap **Apply**, edit the draft if needed and **Save**. **Cancel** leaves the draft unchanged.

The matcher cannot invent facts or resolve every unknown barcode. A beer may have changed since the historical record was created. See the [test results and limitations](Design/Matching.md).

## Run on your iPhone

1. Install [Xcode](https://apps.apple.com/app/xcode/id497799835) with iOS support and open `Beerfolio.xcodeproj`.
2. Connect your iPhone. Choose the Beerfolio target and open **Signing & Capabilities**. Choose your Apple account's team and leave automatic signing enabled. If the identifier is taken, replace it with a unique one.
3. Choose your iPhone as the destination and press **Run**. Follow [Apple’s device setup instructions](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices) if prompted. For first tests, an iPhone simulator also works with manual search.
4. Use **Add beer**. Tap a highlighted camera code or type a product number such as `5601164907492`. Review the product, choose its country and adjust the score. A camera is required only for scanning and taking photos.

An [Apple Personal Team](https://developer.apple.com/help/account/basics/about-your-developer-account) uses short-lived signing profiles. Keep a backup before reinstalling, changing the bundle identifier or switching devices.

## Using Beerfolio

- **Library** supports list and grid layouts, search, favorites, style, country, strength and brewery filters. Each beer shows the latest dated score. Earlier tastings remain in its profile.
- **Photos** come from the matched catalog record when available. Take a photo or choose one from Photos to make it the cover. Tap a thumbnail under the cover to switch. A new tasting without a photo leaves the cover alone. Use the tasting menu to edit an older photo. Personal photos are downsampled and stored locally.
- **Search** asks the online catalog for beers, including alcohol-free beers. Beerfolio checks the category again before showing a result or matching a barcode to a beer. This can hide genuine beers with missing or incorrect categories. Try the local beer archive or enter the beer manually. If a valid barcode has no match, choose **Find by name and keep barcode**. Pick a beer and save it to remember that code locally for future scans.
- **Map** starts with approximate country locations. Check the suggested origin or select it yourself. Suggestions use brewery records or a single identifiable country in the manufacturing address. Sales markets, ingredient origins and barcode prefixes do not determine origin. Use **Find place on map** for a tasting pin or **Find brewery on map** for the brewery. Typed locations without coordinates appear in the Tasted list.
- **Import & backup** is in the Library toolbar. Paste one line per rating, for example `Super Bock - 7,5` or `Guinness 8.6/10`. Check names, scores and matches. Uncheck unrelated lines. Unknown dates remain blank. Online matching is optional and sends only the names in selected valid rows. Review the parsed text before searching. Repeated names can be combined or saved separately.
- **Save full backup** creates JSON containing photos and history. Treat it as private. Restoring replaces the current library after confirmation. CSV is a separate spreadsheet export. Mac preview and phone data are separate. A backup can transfer the collection between them. There is no iCloud sync.

## Data sources

Search uses Open Food Facts Search-a-licious and product lookup uses the v3 product API. [Open Food Facts license information](https://openfoodfacts.github.io/openfoodfacts-server/api/tutorials/license-be-on-the-legal-side/) covers database attribution and image reuse. The catalog can have gaps or ambiguous results. Website-only QR codes are never opened automatically. Online search, remote labels and Apple Maps require connectivity. The saved library works offline.

Country markers use approximate coordinates based on public-domain IANA zone.tab data. Place searches use Apple Maps. The app does not request GPS access.

### Matching beers

A barcode identifies a package. A local name match is a suggestion about the beer inside it. The app checks the selected barcode against the returned product, reads localized names, and looks for explicit ABV, style and manufacturing information. Each product goes through the same matching rules.

- **Beer archive** offers historical name and brewery matches, including offline. This archive contains no barcode mapping. Matching compares the full name and brand or brewery. The app rejects conflicting origins, strengths and beer families. It keeps strength from the barcode when available. Generic names and ambiguous matches require review.
- **Possible brewery** offers a brewery location separately. Verify it against the bottle before choosing **Use this origin**. A similarly named producer may be unrelated.
- **Read label details** in the editor takes a temporary picture. Apple Vision reads text on the phone. Check any detected ABV, IBU, style and explicit brewing location. Tap a text line to choose a name. Apply fills blank fields only. The temporary picture does not become the cover.
- **Find missing details** lets you review candidates for a partial record. When a package has no match, **Find by name and keep barcode** links a confirmed selection when you save it. Scanning that code later checks your library first. Opening a library leaves existing saved details unchanged.
- Online catalog records, historical styles and labels can disagree. A producer may have changed names or recipes. Compare suggestions against the actual package. The app does not infer a numerical IBU from style.

### Rebuild the private reference

The reference is generated locally from [Evan Hallmark’s historical beer and brewery archive](https://www.kaggle.com/datasets/ehallmar/beers-breweries-and-beer-reviews). Only the beer and brewery files are used. The data card lists an unknown license. Keep this generated index in the personal build and out of Git. Check reuse rights before any public distribution.

On a fresh clone, run `python3 Tools/build_index.py` from the repository root before building with Xcode or running archive tests. This uses Python 3 and curl. The script checks the source hashes, creates an indexed SQLite file and replaces it only after verification. The app still builds without the file and uses the online catalog and manual entry. The pinned snapshot is historical and does not update by itself.

## Checks

From the repository root on a Mac with Swift installed, run `Tests/run.sh` for offline checks. Run `Tests/run.sh --live` for additional public product lookups. The offline checks use a temporary file store and verify the binary payload used in the phone's SwiftData records.

Run `Tests/run.sh --benchmark` to compare the neural network, trigram similarity and a single-candidate rule on the same 400 archive beers. The [offline results](Design/Matching.md#offline-matching-test) show how search and scoring each affected matches.

Use `Tests/coverage.sh` to compare field presence for six pages of the Open Food Facts beer category. To repeat a test offline on saved search responses or individual product responses, pass the response file paths to that script. It excludes the original four example barcodes, counts only unique decoded records and reports brewery suggestions separately. These are coverage measures. Accuracy needs independent label checks.

With full Xcode, build the shared scheme for a simulator using

```sh
xcodebuild -project Beerfolio.xcodeproj -scheme Beerfolio \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

Before relying on the app, verify a physical scan, camera permission denial, Photos selection, switching covers, a relaunch, map pins and a backup restore with a small test library. The simulator cannot verify live camera behavior.

The original [design brief](Design/Plan.md) and [browser prototype](Design/Prototype.html) are reference material. The prototype uses fictional sample data.
