import Foundation

/// A small neural ranker trained on synthetic string pairs. It cannot generate beer facts.
struct MatchModel: Decodable {
    private struct Layer<T: Decodable>: Decodable {
        let scale: Double
        let weights: T
    }
    private let hidden: Layer<[[Int8]]>
    private let output: Layer<[Int8]>

    static let bundled: MatchModel? = {
        let path = ProcessInfo.processInfo.environment["BEERFOLIO_MODEL"]
            ?? Bundle.main.path(forResource: "Matcher", ofType: "json", inDirectory: "BeerIndex")
        guard let path, let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let model = try? JSONDecoder().decode(Self.self, from: data),
              model.hidden.weights.count == 8, model.hidden.weights.allSatisfy({ $0.count == 9 }),
              model.output.weights.count == 9 else { return nil }
        return model
    }()

    // Mirrors Tools/train_matcher.py. The last coefficient is the bias.
    private func features(_ query: String, _ candidate: String, _ brewer: String, _ brand: String) -> [Double] {
        func tokens(_ text: String) -> Set<Substring> { Set(text.split(separator: " ")) }
        func grams(_ text: String) -> Set<Substring> {
            Set(text.indices.dropLast(2).map { text[$0...].prefix(3) })
        }
        func ratio(_ a: Int, _ b: Int) -> Double { Double(a) / Double(max(1, b)) }
        let a = tokens(query), b = tokens(candidate), x = tokens(brewer), y = tokens(brand)
        let q = query.filter { $0 != " " }, c = candidate.filter { $0 != " " }
        let u = grams(q), v = grams(c), extra = a.subtracting(b)
        let common = a.intersection(b).count
        return [ratio(common, a.count), ratio(common, b.count),
                ratio(2 * u.intersection(v).count, u.count + v.count), q == c ? 1 : 0,
                ratio(x.intersection(y).count, x.count), x.isEmpty ? 0 : 1,
                ratio(extra.intersection(y).count, extra.count),
                ratio(min(q.count, c.count), max(q.count, c.count)), 1]
    }

    struct Candidate {
        let beer: Beer
        fileprivate let features: [Double]
        var trigramDice: Double { features[2] }
    }

    private func score(_ candidate: Candidate) -> Double {
        func dot(_ x: [Double], _ w: [Int8]) -> Double {
            zip(x, w).reduce(0) { $0 + $1.0 * Double($1.1) }
        }
        let h = hidden.weights.map { tanh(dot(candidate.features, $0) * hidden.scale) }
        return 1 / (1 + exp(-dot(h + [1], output.weights) * output.scale))
    }

    /// Keep all variant words, strengths and years. Only allow one substituted letter
    /// in a long name when an independent brewery name also agrees.
    private func sameVariant(_ query: String, _ name: String, _ maker: String, confirmed: Bool) -> Bool {
        let q = query.replacingOccurrences(of: " ", with: "")
        let c = name.replacingOccurrences(of: " ", with: "")
        if q == c { return true }
        if query.hasSuffix(" " + name) {
            let prefix = String(query.dropLast(name.count + 1))
            if BeerReference.producerMatch(prefix, maker) { return true }
        }
        guard confirmed, q.count >= 8, q.count == c.count,
              LabelFacts.style(query) == LabelFacts.style(name) else { return false }
        let differences = zip(q, c).filter { $0 != $1 }
        return differences.count == 1 && differences[0].0.isLetter && differences[0].1.isLetter
    }

    func match(_ item: Beer, in archive: BeerReference) -> Beer? {
        bestMatch(candidates(for: item, in: archive))
    }

    func bestMatch(_ candidates: [Candidate]) -> Beer? {
        Self.select(candidates, minimum: 0.90, scoring: score)
    }

    static func select(_ candidates: [Candidate], minimum: Double, scoring: (Candidate) -> Double) -> Beer? {
        let ranked = candidates.map { ($0.beer, scoring($0)) }.sorted { $0.1 > $1.1 }
        guard let best = ranked.first, best.1 >= minimum,
              ranked.count == 1 || best.1 - ranked[1].1 >= 0.15 else { return nil }
        return best.0
    }

    func candidates(for item: Beer, in archive: BeerReference) -> [Candidate] {
        guard archive.available else { return [] }
        let original = BeerReference.productKey(item.name)
        var words = original.components(separatedBy: " ")
        if words.count >= 3, ["beer","bier","biere","cerveja","cerveza"].contains(words[0]) { words.removeFirst() }
        let query = words.joined(separator: " ")
        let generic = Set("beer bier biere cerveja cerveza pale ale lager blonde blond light ipa stout porter pilsner pils tripel double golden dry original premium strong red brown white dark india wheat black hazy imperial alcohol free zero".split(separator: " "))
        guard (4...120).contains(query.count), query.split(separator: " ").contains(where: {
            !generic.contains($0) && $0.contains(where: \.isLetter)
        }) else { return [] }

        var terms = [query]
        if query != original { terms.append(original) }
        if words.count > 1 {
            let suffix = words.dropFirst().joined(separator: " ")
            if suffix.count >= 4, !generic.contains(Substring(suffix)) { terms.append(suffix) }
            terms.append(words.joined())
        }
        if item.brewery.clean.count >= 4 { terms.append(item.brewery) }
        if query.count >= 8 { terms.append(String(query.prefix(6))) }
        var seen = Set<Int>()
        var eligible = [Candidate]()
        var visited = Set<String>()
        let compactQuery = words.joined()
        var uniqueFullID: Int?
        var requiresExactMatch = false
        for term in terms where visited.insert(term.key).inserted {
            let key = term.key
            let isFullQuery = key.filter { $0 != " " } == compactQuery
            var results = archive.search(term)
            let exact = results.filter { $0.name.key == key }
            if key == original, exact.count == 1 { uniqueFullID = exact[0].referenceID }
            if exact.count >= BeerReference.exactSearchLimit {
                // A crowded suffix like "pale ale" can hide a competing brewery.
                // Check the entire exact set, and only retain a unique full name.
                guard !isFullQuery, key != original, uniqueFullID != nil else { return [] }
                requiresExactMatch = true
                results = archive.exactMatches(key)
                guard results.count >= exact.count else { return [] }
            }
            if item.referenceID == nil, item.country.isEmpty, isFullQuery,
               Set(exact.map(\.country)).count > 1 { return [] }
            for beer in results {
                guard let id = beer.referenceID, seen.insert(id).inserted,
                      item.referenceID == nil || item.referenceID == id,
                      BeerReference.compatible(item, beer) else { continue }
                let name = beer.name.key, maker = beer.brewery.key
                let brands = item.brewery.components(separatedBy: ",").map(\.key).filter { !$0.isEmpty }
                let confirmed = brands.first { BeerReference.producerMatch($0, maker) }
                guard confirmed != nil || brands.isEmpty || brands.contains(where: {
                    $0.count >= 3 && (query == $0 || query.hasPrefix($0 + " "))
                }) else { continue }
                // A short brand plus a style is often sold by unrelated producers.
                if words.count == 2, generic.contains(Substring(words[1])),
                   item.abv == nil, item.country.isEmpty, confirmed == nil,
                   !BeerReference.producerMatch(words[0], maker) { continue }
                guard (words.count > 1 || confirmed != nil || item.referenceID == id),
                      sameVariant(query, name, maker, confirmed: confirmed != nil)
                        || (original != query && original == name) else { continue }
                let inputs = features(original == name ? original : query, name, confirmed ?? "", maker)
                eligible.append(Candidate(beer: beer, features: inputs))
            }
        }
        if requiresExactMatch {
            guard eligible.count == 1, eligible[0].beer.referenceID == uniqueFullID else { return [] }
        }
        return eligible
    }
}
