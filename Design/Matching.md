# Testing local suggestions

14 December 2026 · iPhone simulator and Mac checks

## What runs on the phone

A small neural network ranks possible archive matches using name similarity, word overlap, spacing and agreement with the brewery name. It has eight inputs, eight hidden units and one output. The bundled JSON is 1,257 bytes with 8-bit weights. The app evaluates the model locally in Swift. The score is a ranking signal, not a probability of correctness.

The training script generates 18,000 string pairs using invented names and simulated errors. It uses no downloaded beer records, ratings, photos or personal data. To reproduce the weights, run `python3 Tools/train_matcher.py` with NumPy installed. Normal builds already include the weights.

The archive is a separate, optional source of historical facts. The model rejects weak matches and near ties. Additional rules check variants and existing details. It can miss a beer if the spelling differs too much, if the right candidate is missing from the search results, or if several breweries use similar names. It cannot identify an unknown barcode without a name or label.

Apple Vision reads available photos locally. Text rules look for evidence of individual fields. A label can supply bitterness, color and ingredients even when the archive has no match. Only selected fields move to the draft. The owner can edit them before saving. Local suggestions make no network request. Catalog search and remote image loading remain separate.

## Retrieval test

Run `Tests/run.sh --benchmark` after building the private index. The test selects 200 multiword names deterministically by archive ID and length. It uses the same beers in three scenarios. The expected answer is the original archive ID, or no match for an invented variant.

| Input | Existing rules, correct IDs | With review, correct IDs | Wrong ID or false match | No result with review |
| --- | ---: | ---: | ---: | ---: |
| Name alone | 0 | 124 | 0 | 76 |
| One letter replaced, correct brewery supplied | 0 | 59 | 0 | 141 |
| Added “0.0 Test Edition” | — | — | 0 | 200 |

The existing automatic rules require a brand or brewery and exact spelling. These cases specifically test their gaps. This measures the entire suggestion pipeline, including search and filters. It does not isolate the neural network's contribution. The small test leaves real-world error rates unknown. A correct archive ID can still contain outdated details.

## Catalog coverage

Six saved Open Food Facts search pages yielded 277 distinct packages after excluding the original development examples. We used this sample to refine the filters, including rejecting ambiguous regional producers. These counts describe the development sample. The live pages change over time.

| Available details | Catalog only | With existing rules | If all archive suggestions were accepted |
| --- | ---: | ---: | ---: |
| Country | 31 | 53 | 64 |
| Style | 136 | 150 | 155 |
| ABV | 104 | 118 | 126 |
| All three | 15 | 42 | 52 |

Ten more packages could have all three fields. This is potential coverage. The test does not verify each field against a current package. It excludes any additional evidence from camera photos.

## What the sources disagree about

A few producer pages illustrate why a person should review the suggestions.

- [Whitewater Hoppelhammer](https://www.whitewaterbrewery.com/our-drinks/) and [Unibroue Blanche de Chambly](https://www.unibroue.com/bieres/classiques/blanche-de-chambly) list strengths of 6% and 5% respectively, consistent with the historical matches.
- [Coreff Dramm Hud](https://www.brasserie-coreff.com/bieres/dramm-hud/) lists 7.5% and describes a strong ale. The archive has the same strength but calls the style French Bière de Garde.
- [Birra Moretti Zero](https://www.birramoretti.com/global/en/our-beers/birra-moretti-zero/) specifies less than 0.05% ABV. The historical number loses the inequality. The app now withholds archive strengths at or below 0.5% and ignores recognized upper bounds on labels. A clearly printed exact zero can still be entered.

These were manual spot checks. The app does not fetch brewery pages or train on them.

## Before expanding training

Check real packages on the iPhone 13 Pro Max, including alcohol-free variants, unfamiliar breweries, imports and beers missing from the archive. Record correct, incorrect and missing values per field on a fresh set. Compare the ranker to the same candidate search with rules alone. Use those errors to decide whether to improve retrieval, update the source data or train with additional appropriately licensed examples.
