#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
export BEERFOLIO_MODEL="$PWD/Beerfolio/BeerIndex/Matcher.json"
export BEERFOLIO_INDEX="$PWD/Beerfolio/BeerIndex/reference.sqlite"
xcrun --sdk macosx swiftc -swift-version 5 -module-cache-path "${SWIFT_MODULECACHE_PATH:-$temp/modules}" \
  Beerfolio/{BeerReference,MatchModel,Catalog,Models,Geography}.swift Tests/Coverage.swift -o "$temp/check"
if [ "$#" -gt 0 ]; then
  "$temp/check" "$@"
else
  for page in 1 40 80 120 160 200; do
    if [ "$page" != 1 ]; then sleep 6.5; fi
    curl -fsS --retry 2 --retry-delay 7 --max-time 30 -A 'Beerfolio/1.0 (personal beer library)' -G https://search.openfoodfacts.org/search \
      --data-urlencode 'q=categories:"en:beers"' --data-urlencode "page=$page" \
      --data-urlencode 'page_size=50' --data-urlencode 'langs=en,pt,fr,de,nl,es,it,pl' -o "$temp/$page.json"
  done
  "$temp/check" "$temp"/*.json
fi
