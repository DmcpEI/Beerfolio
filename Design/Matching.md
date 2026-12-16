# Testing local suggestions

16 December 2026 · Offline tests on Mac

## What runs on the phone

A small neural network ranks possible archive matches using name similarity, word overlap, spacing and agreement with the brewery name. It has eight inputs, eight hidden units and one output. The bundled JSON is 1,257 bytes with 8-bit weights. The app evaluates the model locally in Swift. The score is a ranking signal, not a probability of correctness.

The training script generates 18,000 string pairs using invented names and simulated errors. It uses no downloaded beer records, ratings, photos or personal data. To reproduce the weights, run `python3 Tools/train_matcher.py` with NumPy installed. Normal builds already include the weights.

The archive is a separate, optional source of historical facts. The model rejects weak matches and near ties. Additional rules check variants and existing details. It can miss a beer if the spelling differs too much, if the right candidate is missing from the search results, or if several breweries use similar names. It cannot identify an unknown barcode without a name or label.

Apple Vision reads available photos locally. Text rules look for evidence of individual fields. A label can supply bitterness, color and ingredients even when the archive has no match. Only selected fields move to the draft. The owner can edit them before saving. Local suggestions make no network request. Catalog search and remote image loading remain separate.

## Offline matching test

**Fixing the search cutoff recovered 58 more full names out of 400.** The neural network showed no advantage over simpler scoring on these inputs.

Run `Tests/run.sh --benchmark` after [building the private index](../README.md#rebuild-the-private-reference). The benchmark tests the local suggestions used in **Suggest missing details**. It selects two groups of 200 archive IDs. Each group takes the first 200 IDs in ascending order with a multiword search key of 8 to 50 characters and a fixed remainder modulo 503. The groups have distinct IDs but can share names and breweries.

### What changed in search

A secondary lookup for a common suffix such as “pale ale” used to cancel the whole suggestion when it reached 12 exact hits. Now, if the full name is unique, Beerfolio checks all exact hits for the secondary term. It keeps the full name only if that beer is the sole eligible candidate. The same cutoff on the full name still stops the match.

| Name alone, correct archive IDs | Before (`c4bf5d2`) | After (`41c9893`) |
| --- | ---: | ---: |
| Original group (remainder 7) | 124/200 | 152/200 |
| Second group (remainder 137) | 114/200 | 144/200 |
| Combined | 238/400 (59.5%) | 296/400 (74%) |

The network weights and thresholds stayed fixed. Results for typos and invented variants were unchanged.

### Does the network help?

Each method sees the same candidates after search, conflict checks and variant rules. The simplest method accepts the only eligible beer and abstains otherwise. Trigram Dice measures overlap between sets of three-character sequences in the normalized names with spaces removed. The network and Dice both require a lead of at least 0.15 over the runner-up. The table shows results after the search fix.

| Method | Name alone, correct IDs | Typo with brewery, correct IDs | Invented variant, false suggestions |
| --- | ---: | ---: | ---: |
| Network, minimum 0.90 | 296/400 | 124/400 | 0/400 |
| Sole candidate | 296/400 | 125/400 | 0/400 |
| Trigram Dice, minimum 0.70 | 296/400 | 125/400 | 0/400 |
| Trigram Dice, minimum 0.80 | 296/400 | 125/400 | 0/400 |
| Trigram Dice, minimum 0.90 | 296/400 | 87/400 | 0/400 |

No method returned a wrong ID in either positive test. All remaining cases received no suggestion. Only 21 of the 1,200 inputs had multiple eligible candidates, all in the name-only test. Every method abstained on those 21. The shared rules eliminated all 400 invented variants before scoring.

The typo test replaces the last letter with x (or z for x) and supplies the correct brewery. The variant test appends “0.0 Test Edition” and supplies the brewery. These are controlled edits to names from the same archive used for lookup. Both groups informed the search fix. The results leave real label recognition, accuracy on unfamiliar products and the correctness of historical details unmeasured.

## Catalog coverage

Six saved Open Food Facts search pages yielded 276 distinct packages after excluding the original development examples. We used this sample to refine the filters, including rejecting ambiguous regional producers. These counts describe the development sample. The live pages change over time.

| Available details | Catalog only | With existing rules | If all archive suggestions were accepted |
| --- | ---: | ---: | ---: |
| Country | 31 | 53 | 64 |
| Style | 136 | 150 | 155 |
| ABV | 103 | 117 | 125 |
| All three | 15 | 42 | 52 |

Ten more packages could have all three fields. This is potential coverage. The test does not verify each field against a current package. It excludes any additional evidence from camera photos.

## What the sources disagree about

A few producer pages illustrate why a person should review the suggestions.

- [Whitewater Hoppelhammer](https://www.whitewaterbrewery.com/our-drinks/) and [Unibroue Blanche de Chambly](https://www.unibroue.com/bieres/classiques/blanche-de-chambly) list strengths of 6% and 5% respectively, consistent with the historical matches.
- [Coreff Dramm Hud](https://www.brasserie-coreff.com/bieres/dramm-hud/) lists 7.5% and describes a strong ale. The archive has the same strength but calls the style French Bière de Garde.
- [Birra Moretti Zero](https://www.birramoretti.com/global/en/our-beers/birra-moretti-zero/) specifies less than 0.05% ABV. The historical number loses the inequality. The app now withholds archive strengths at or below 0.5% and ignores recognized upper bounds on labels. A clearly printed exact zero can still be entered.

These were manual spot checks. The app does not fetch brewery pages or train on them.
