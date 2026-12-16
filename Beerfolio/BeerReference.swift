import Foundation
import SQLite3

/// An optional local index. No ratings, photos or personal data are sent to it.
struct BeerReference {
    static let source = URL(string: "https://www.kaggle.com/datasets/ehallmar/beers-breweries-and-beer-reviews")!
    static let credits = "Beer archive · Evan Hallmark"
    static let shared = BeerReference(path: ProcessInfo.processInfo.environment["BEERFOLIO_INDEX"]
        ?? Bundle.main.path(forResource: "reference", ofType: "sqlite", inDirectory: "BeerIndex"))
    let path: String?
    var available: Bool { path.map { FileManager.default.fileExists(atPath: $0) } ?? false }

    // A read-only connection per operation keeps concurrent searches independent.
    private func rows(_ clause: String, _ key: String, limit: Int, producersOnly: Bool = false) -> [Beer] {
        guard let path, !key.isEmpty else { return [] }
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return [] }
        let sql = producersOnly ? """
        SELECT id,'',name,city,country,'',NULL FROM producer WHERE search = ?1 OR brand = ?1 LIMIT 2
        """ : """
        SELECT b.id,b.name,p.name,p.city,p.country,b.style,b.abv
        FROM beer b JOIN producer p ON p.id=b.producer
        WHERE \(clause) ORDER BY b.retired, b.id LIMIT \(limit)
        """
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK,
              sqlite3_bind_text(statement, 1, key, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) == SQLITE_OK else { return [] }
        func string(_ i: Int32) -> String {
            sqlite3_column_text(statement, i).map { String(cString: $0) } ?? ""
        }
        var results = [Beer]()
        while sqlite3_step(statement) == SQLITE_ROW {
            let style = string(5)
            // The archive stores bare numbers. For low-alcohol beers, an upper
            // bound such as "<0.05%" can be indistinguishable from an exact ABV.
            let strength = sqlite3_column_double(statement, 6)
            let beer = Beer(name: string(1), brewery: string(2), style: style, family: Self.family(style),
                            country: string(4), city: string(3),
                            abv: strength > 0.5 ? strength : nil,
                            referenceID: producersOnly ? nil : Int(sqlite3_column_int64(statement, 0)),
                            referenceBreweryID: producersOnly ? Int(sqlite3_column_int64(statement, 0)) : nil)
            results.append(beer)
        }
        return results
    }

    static let exactSearchLimit = 12

    // SQLite LIMIT -1 reads every exact hit when checking for competing products.
    func exactMatches(_ term: String, limit: Int = -1) -> [Beer] {
        rows("b.search = ?1", term.key, limit: limit)
    }

    func search(_ term: String) -> [Beer] {
        let key = term.key
        guard key.count >= 2 else { return [] }
        // The key contains only letters, digits and spaces. GLOB uses the indexed prefix.
        var hits = exactMatches(key, limit: Self.exactSearchLimit)
        if hits.count < Self.exactSearchLimit {
            hits += rows("b.search GLOB ?1", key + "*", limit: 12)
            hits += rows("p.search GLOB ?1", key + "*", limit: 6)
        }
        var seen = Set<Int>()
        return hits.filter { item in
            guard let id = item.referenceID else { return false }
            return seen.insert(id).inserted
        }
    }

    static func family(_ style: String) -> String {
        let words = Set(style.key.split(separator: " "))
        if !words.isDisjoint(with: ["lager","pilsner","pilsener","bock","doppelbock","helles","schwarzbier"]) { return "Lager" }
        if !words.isDisjoint(with: ["ale","ipa","tripel","dubbel","stout","porter","witbier","weissbier","hefeweizen","quadrupel"]) { return "Ale" }
        return ""
    }

    static func productKey(_ name: String) -> String {
        // Remove an explicit package size only. Keep years, variant names, 0.0 and flavor words.
        name.replacingOccurrences(of: #"(?i)\s*(?:\d+\s*[x×]\s*)?\d+(?:[.,]\d+)?\s*(?:ml|cl|litres?|liters?|l|fl\.? oz)\s*$"#,
                                  with: "", options: .regularExpression).key
    }

    static func compatible(_ item: Beer, _ candidate: Beer) -> Bool {
        if let abv = item.abv, let other = candidate.abv,
           abs(abv - other) > 0.31 || (abv == 0) != (other == 0) { return false }
        if !item.country.isEmpty && !candidate.country.isEmpty && item.country != candidate.country { return false }
        if !item.family.isEmpty && !candidate.family.isEmpty && item.family != candidate.family { return false }
        let styles = ["ipa","stout","porter","witbier","pilsner","tripel","dubbel"]
        let style = item.style.key
        if styles.contains(style) && !candidate.style.isEmpty &&
            !candidate.style.key.contains(style) && !(style == "pilsner" && candidate.style.key.contains("pilsener")) { return false }
        return true
    }

    static func producerMatch(_ brand: String, _ brewer: String) -> Bool {
        let a = brand.key, b = brewer.key
        guard min(a.count, b.count) >= 4 else { return false }
        return (" " + b + " ").contains(" " + a + " ") || (" " + a + " ").contains(" " + b + " ")
    }

    /// Match the full product, never a partial search result or just a barcode prefix.
    func suggestion(for item: Beer) -> Beer? {
        let key = Self.productKey(item.name)
        let brands = item.brewery.split(separator: ",").map { String($0).key }.filter { !$0.isEmpty }
        let generic: Set<String> = ["beer","bier","biere","cerveja","cerveza","pale","ale","lager","blonde","blond",
                                    "light","ipa","stout","porter","pilsner","pils","tripel","double","golden","dry",
                                    "original","premium","strong","red","brown","white","dark","india","wheat","black"]
        guard key.count >= 3, !Set(key.components(separatedBy: " ")).isSubset(of: generic) else { return nil }
        var candidates = exactMatches(key, limit: 32)
        // Check both forms, even if a different brewery has the longer name.
        if let brand = brands.first, brand.count >= 4, key != brand {
            let alternate = key.hasPrefix(brand + " ") ? String(key.dropFirst(brand.count + 1)) : brand + " " + key
            let alternatives = exactMatches(alternate, limit: 32)
            if alternatives.count < 32 {
                candidates += alternatives.filter { Self.producerMatch(brand, $0.brewery) }
            }
        }
        guard candidates.count < 32 else { return nil }
        let viable = candidates.filter { Self.compatible(item, $0) }
        let confirmed = viable.filter { beer in brands.contains { Self.producerMatch($0, beer.brewery) } }
        if confirmed.count == 1 { return confirmed[0] }
        guard viable.count == 1, candidates.count == 1, key.contains(" "),
              brands.contains(where: { $0.count >= 3 && (key == $0 || key.hasPrefix($0 + " ") || key.hasSuffix(" " + $0)) })
        else { return nil }
        return viable.first
    }

    // A brand alone is insufficient to identify a beer. Offer a location for explicit review only.
    func brewerySuggestion(for item: Beer) -> Beer? {
        let brand = item.brewery.key
        guard item.country.isEmpty, item.referenceID == nil, brand.count >= 4,
              !item.brewery.contains(","), !["beer","biere","cerveja","lager","brewery","craft","original","premium"].contains(brand)
        else { return nil }
        let makers = rows("", brand, limit: 2, producersOnly: true)
        guard makers.count == 1, let maker = makers.first, !maker.country.isEmpty else { return nil }
        return maker
    }

    func completing(_ item: Beer) -> Beer {
        guard item.referenceID == nil, let other = suggestion(for: item) else { return item }
        var combined = item
        combined.fillDetails(from: other)
        if item.name.key == other.name.key { combined.name = other.name }
        // Open Food Facts supplies marketing brands, not necessarily brewery names.
        if item.sourceCode != nil { combined.brewery = other.brewery }
        return combined
    }
}
