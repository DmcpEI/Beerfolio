import Foundation

enum Barcode {
    static func parse(_ raw: String) -> String? {
        var code = raw.clean
        if let url = URL(string: code), ["http","https"].contains(url.scheme?.lowercased() ?? "") {
            let parts = url.pathComponents
            guard let index = parts.firstIndex(of: "01"), parts.indices.contains(index + 1) else { return nil }
            code = parts[index + 1]
        }
        code = code.replacingOccurrences(of: " ", with: "")
        guard [8,12,13,14].contains(code.count), code.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        let sum = code.utf8.reversed().enumerated().reduce(0) {
            $0 + Int($1.element - 48) * ($1.offset.isMultiple(of: 2) ? 1 : 3)
        }
        guard sum % 10 == 0 else { return nil }
        if code.count == 14 && code.hasPrefix("0") { code.removeFirst() }
        if code.count == 12 { code = "0" + code }
        return code
    }
}

private actor SearchLimit {
    private var recent = [Date]()
    func check() throws {
        recent.removeAll { Date().timeIntervalSince($0) >= 60 }
        guard recent.count < 10 else { throw Problem("Please wait a minute before searching again.") }
        recent.append(Date())
    }
}

enum Catalog {
    static let credit = "Open Food Facts · ODbL · Photos CC BY-SA"
    static let license = URL(string: "https://world.openfoodfacts.org/terms-of-use")!
    private static let languages = ["en", "pt", "fr", "de", "nl", "es", "it", "pl"]
    private static let limit = SearchLimit()

    // Search-a-licious indexes category IDs case-sensitively. Older records can
    // have a translated category under the English namespace.
    private static let beerCategories = [
        "en:beers", "en:non-alcoholic-beers", "en:alcohol-free-beers",
        "en:Cervejas", "en:Cervezas", "en:Bières", "en:Biere", "en:Bieren", "en:Birre", "en:Piwa"
    ]
    private static let categoryFilter = beerCategories.map { "categories:\"\($0)\"" }.joined(separator: " OR ")

    private static func categoryKey(_ tag: String) -> String {
        String(tag.split(separator: ":", maxSplits: 1).last ?? "").key
    }

    private static let beerKeys = Set(beerCategories.map(categoryKey))

    // Search returns category arrays. The product endpoint also uses
    // categories_tags, categories_hierarchy and comma-separated categories.
    private static func categoryTags(_ product: [String: Any]) -> [String] {
        for field in ["categories_tags", "categories_hierarchy", "categories"] {
            if let tags = product[field] as? [String], !tags.isEmpty { return tags }
            if let raw = product[field] as? String, !raw.clean.isEmpty {
                return raw.components(separatedBy: ",").map(\.clean)
            }
        }
        return []
    }

    private static func isBeer(_ tags: [String]) -> Bool {
        let keys = Set(tags.map(categoryKey))
        return !keys.isDisjoint(with: beerKeys)
            && keys.isDisjoint(with: ["root beers", "ginger beers", "sodas", "soft drinks"])
    }
    static func isImageURL(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host?.lowercased() else { return false }
        return host == "images.openfoodfacts.org" || host == "static.openfoodfacts.org"
    }
    private static func fetch(_ url: URL, retry: Bool = false) async throws -> Data {
        if url.host == "search.openfoodfacts.org" { try await limit.check() }
        var request = URLRequest(url: url, timeoutInterval: 18)
        request.setValue("Beerfolio/1.0 (personal iPhone beer library)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let status = (response as? HTTPURLResponse)?.statusCode else { throw Problem("No catalog response.") }
        switch status {
        case 200...299: return data
        case 404: throw Problem("No product found. Search by name or enter the beer manually.")
        case 429: throw Problem("The catalog is busy. Try again in a minute.")
        case 500...599 where retry:
            try await Task.sleep(for: .seconds(1))
            return try await fetch(url)
        default: throw Problem("Catalog unavailable (\(status)). You can still add a beer manually.")
        }
    }
    static func photo(_ url: URL) async throws -> Data {
        guard isImageURL(url) else { throw Problem("Unsupported image source.") }
        let data = try await fetch(url)
        guard data.count <= 8_000_000 else { throw Problem("Photo too large.") }
        return data
    }
    static func search(_ term: String) async throws -> [Beer] {
        let term = term.clean
        if let code = Barcode.parse(term) { return [try await lookup(code)] }
        guard term.key.count >= 2 else { throw Problem("Enter a beer or brewery name.") }
        let archive = BeerReference.shared.search(term)
        do {
            let online = try await onlineSearch(term)
            let matched = Set(online.compactMap(\.referenceID))
            return online + archive.filter { !matched.contains($0.referenceID ?? -1) }
        } catch {
            if Task.isCancelled || archive.isEmpty { throw error }
            return archive
        }
    }

    private static func onlineSearch(_ term: String) async throws -> [Beer] {
        var components = URLComponents(string: "https://search.openfoodfacts.org/search")!
        components.queryItems = [
            URLQueryItem(name: "q", value: "\(term.key) (\(categoryFilter))"),
            URLQueryItem(name: "page_size", value: "20"),
            URLQueryItem(name: "langs", value: languages.joined(separator: ","))
        ]
        guard let url = components.url else { throw Problem("Invalid search text.") }
        let hits = try decode(try await fetch(url, retry: true), reference: .shared)
        guard !hits.isEmpty else { throw Problem("No confirmed beer matches. Try the brewery name or enter the beer manually.") }
        let query = term.key
        func priority(_ b: Beer) -> Int {
            (b.name.key == query ? 8 : 0) + (b.imageURL != nil ? 2 : 0)
                + (b.abv != nil ? 1 : 0) + (b.style.isEmpty ? 0 : 1) + (b.country.isEmpty ? 0 : 1)
        }
        return hits.sorted { priority($0) > priority($1) }
    }
    static func lookup(_ code: String) async throws -> Beer {
        guard let code = Barcode.parse(code) else { throw Problem("Unrecognized product code.") }
        // Get all localized fields, including languages absent from the search preferences.
        let url = URL(string: "https://world.openfoodfacts.org/api/v3/product/\(code).json")!
        let products = try decode(try await fetch(url, retry: true), reference: .shared)
        guard let beer = products.first(where: { $0.codes.contains(code) }) else {
            throw Problem("The catalog couldn’t confirm a beer for this code. Search by name or enter it manually.")
        }
        return beer
    }

    // Both endpoints can have an empty default name and populated translations.
    private static func firstText(_ product: [String: Any], _ keys: [String]) -> String? {
        for key in keys {
            if let text = (product[key] as? String)?.clean, !text.isEmpty { return text }
        }
        return nil
    }

    private static let countryNames: [String: Set<String>] = {
        var names = [String: Set<String>]()
        for language in languages {
            let locale = Locale(identifier: language)
            for code in Geography.countries {
                if let name = locale.localizedString(forRegionCode: code) {
                    names[name.key, default: []].insert(code)
                }
            }
        }
        return names
    }()

    // Markets, ingredient origins and barcode prefixes do not locate the brewery.
    static func origin(_ places: Any?) -> String {
        let parts = (places as? [String]) ?? (places as? String)?.components(separatedBy: ",") ?? []
        let countries = parts.reduce(into: Set<String>()) { result, part in
            result.formUnion(countryNames[part.key] ?? [])
        }
        return countries.count == 1 ? countries.first! : ""
    }

    static func decode(_ data: Data, reference: BeerReference? = nil) throws -> [Beer] {
        typealias Product = [String: Any]
        guard let json = try JSONSerialization.jsonObject(with: data) as? Product else {
            throw Problem("Unexpected catalog response.")
        }
        let products = (json["hits"] as? [Product]) ?? (json["product"] as? Product).map { [$0] } ?? []
        var result = [Beer]()
        for product in products {
            guard let raw = product["code"] as? String, let code = Barcode.parse(raw),
                  !result.contains(where: { $0.codes.contains(code) }) else { continue }
            // Validate before matching a name to the archive. An unrelated
            // product must never inherit beer details from a similar name.
            let tags = categoryTags(product)
            guard isBeer(tags) else { continue }
            let names = ["product_name"] + languages.map { "product_name_" + $0 }
            let translated = product.keys.filter { key in
                key.hasPrefix("product_name_") && key != "product_name_lc" && [2,3].contains(key.dropFirst("product_name_".count).count)
            }.sorted()
            let name = firstText(product, names + translated) ?? ""
            var b = Beer(name: name, codes: [code], sourceCode: code)
            if let brand = (product["brands"] as? [String])?.first {
                let display = String(brand.split(separator: ":").last ?? "").replacingOccurrences(of: "-", with: " ").clean
                b.brewery = display == display.lowercased() ? display.capitalized : display
            } else if let brands = product["brands"] as? String {
                b.brewery = brands.clean
            }
            // A brand alone may cover multiple beers. Show the label for review.
            if b.name.isEmpty { b.name = b.brewery }
            guard !b.name.isEmpty else { continue }
            if let photo = product["image_front_url"] as? String, let url = URL(string: photo), isImageURL(url) { b.imageURL = url }
            b.ingredients = firstText(product, ["ingredients_text_en", "ingredients_text"]) ?? ""
            b.country = origin(product["manufacturing_places"])
            let nutrients = product["nutriments"] as? Product
            if let rawABV = nutrients?["alcohol_100g"] ?? nutrients?["alcohol_value"],
               let value = String(describing: rawABV).decimalValue, (0...100).contains(value) { b.abv = value }
            let generic = firstText(product, ["generic_name_en","generic_name"]) ?? ""
            let label = LabelFacts(text: name + " " + generic)
            b.abv = b.abv ?? label.abv
            b.ibu = label.ibu
            let category = LabelFacts.style(tags.joined(separator: " "))
            b.style = label.style
            b.family = BeerReference.family(b.style.isEmpty ? category : b.style)
            if let reference, !name.isEmpty {
                b = reference.completing(b)
            }
            if b.style.isEmpty { b.style = category }
            result.append(b)
        }
        return result
    }
}

/// Only use explicit units and brewing statements, never a nutrition percentage or importer address.
struct LabelFacts {
    let abv: Double?
    let ibu: Double?
    let style: String
    let country: String

    init(text: String) {
        let lower = text.lowercased()
        func number(_ patterns: [String], limit: Double) -> Double? {
            var found = Set<Double>()
            for pattern in patterns {
                guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
                for m in regex.matches(in: lower, range: NSRange(lower.startIndex..., in: lower)) {
                    guard let range = Range(m.range(at: 1), in: lower),
                          let n = String(lower[range]).decimalValue, (0...limit).contains(n) else { continue }
                    let prefix = String(lower[..<range.lowerBound].suffix(32))
                    if prefix.range(of: #"(?:[<>≤≥]|less than|under|menos de|moins de|up to|até)\s*$"#,
                                    options: .regularExpression) == nil { found.insert(n) }
                }
            }
            return found.count == 1 ? found.first : nil
        }
        abv = number([#"\b(\d{1,2}(?:[.,]\d{1,2})?)\s*%\s*(?:alc|vol|abv)"#,
                      #"\b(?:alc(?:ohol)?|abv)\.?\s*[:.]?\s*(\d{1,2}(?:[.,]\d{1,2})?)\s*%"#], limit: 100)
        ibu = number([#"\b(\d{1,3}(?:[.,]\d+)?)\s*ibus?\b"#,
                      #"\bibus?\s*[:.]?\s*(\d{1,3}(?:[.,]\d+)?)\b"#], limit: 999)
        style = Self.style(text)
        var locations = [String]()
        for line in lower.components(separatedBy: .newlines) {
            for marker in ["brewed in ", "brewed and bottled in ", "produzida em ", "fabricada em ",
                           "elaborada en ", "brassée en ", "gebrouwen in ", "gebraut in "] {
                if let range = line.range(of: marker) {
                    locations.append(String(line[range.upperBound...].prefix { !",.;•|".contains($0) }).clean)
                }
            }
        }
        country = Catalog.origin(locations)
    }

    static func style(_ raw: String) -> String {
        let text = " " + raw.key + " "
        let styles = [("hazy ipa","Hazy IPA"),("double ipa","Double IPA"),("imperial stout","Imperial Stout"),
                      ("ipa","IPA"),("india pale ale","IPA"),("stout","Stout"),("pilsner","Pilsner"),
                      ("pilsener","Pilsner"),("pils","Pilsner"),("porter","Porter"),("witbier","Witbier"),
                      ("wheat beer","Wheat beer"),("weissbier","Weissbier"),("weizen","Weissbier"),
                      ("hefeweizen","Hefeweizen"),("tripel","Tripel"),("dubbel","Dubbel"),("pale ale","Pale ale"),
                      ("pale lager","Pale Lager"),("blonde ale","Blonde ale"),("triple ale","Tripel"),
                      ("kellerbier","Kellerbier"),("helles","Helles"),("marzen","Märzen"),("kolsch","Kölsch"),
                      ("schwarzbier","Schwarzbier"),("doppelbock","Doppelbock"),("altbier","Altbier"),
                      ("saison","Saison"),("lambic","Lambic"),("gueuze","Gueuze"),("kriek","Kriek"),
                      ("radler","Radler"),("sour","Sour"),("lager","Lager"),("ale","Ale")]
        return styles.first { text.contains(" \($0.0) ") || text.contains(" \($0.0)s ") }?.1 ?? ""
    }
}
