#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
compiler=(xcrun --sdk macosx swiftc -swift-version 5 -module-cache-path "${SWIFT_MODULECACHE_PATH:-$temp/modules}")
sources=(Beerfolio/Models.swift Beerfolio/Catalog.swift Beerfolio/Geography.swift Beerfolio/BeerReference.swift Beerfolio/MatchModel.swift Beerfolio/Suggestions.swift)
export BEERFOLIO_MODEL="$PWD/Beerfolio/BeerIndex/Matcher.json"
export BEERFOLIO_INDEX="$PWD/Beerfolio/BeerIndex/reference.sqlite"
if [[ ! -s "$BEERFOLIO_INDEX" ]]; then
    echo "Build the private test index first with python3 Tools/build_index.py" >&2
    exit 1
fi
"${compiler[@]}" "${sources[@]}" Beerfolio/Store.swift Tests/Checks.swift -o "$temp/checks"
"$temp/checks"
if [[ "${1:-}" == "--live" ]]; then
    "${compiler[@]}" "${sources[@]}" Tests/Live.swift -o "$temp/catalog"
    "$temp/catalog"
fi

if [[ "${1:-}" == "--benchmark" ]]; then
    "${compiler[@]}" -O "${sources[@]}" Tests/Benchmark.swift -o "$temp/benchmark"
    "$temp/benchmark"
fi
