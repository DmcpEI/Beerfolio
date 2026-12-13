import Foundation

enum CountText {
    static func beers(_ n: Int) -> String { "\(n) " + (n == 1 ? "beer" : "beers") }
    static func countries(_ n: Int) -> String { "\(n) " + (n == 1 ? "country" : "countries") }
    static func tastings(_ n: Int) -> String { "\(n) " + (n == 1 ? "tasting" : "tastings") }
}

extension String {
    var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var key: String {
        clean.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
    }
    var decimalValue: Double? { Double(clean.replacingOccurrences(of: ",", with: ".")) }
}

struct Pin: Codable, Equatable {
    var latitude: Double
    var longitude: Double
    var valid: Bool { (-90...90).contains(latitude) && (-180...180).contains(longitude) }
}

struct Tasting: Codable, Identifiable, Equatable {
    var id = UUID()
    var score = 70
    var date: Date? = Date()
    var place = ""
    var point: Pin?
    var notes = ""
    var serving = ""
    var again = ""
    var photo: Data?
    var importedLine: String?
    var value: Double { Double(score) / 10 }
}

enum Cover: Codable, Equatable {
    case automatic, catalog, personal(UUID)
}

struct Beer: Identifiable, Codable, Equatable {
    var id = UUID()
    var name = ""
    var brewery = ""
    var style = ""
    var family = ""
    var country = ""
    var city = ""
    var breweryPoint: Pin?
    var abv: Double?
    var ibu: Double?
    var color = ""
    var ingredients = ""
    var about = ""
    var favorite = false
    var codes: [String] = []
    var sourceCode: String?
    var referenceID: Int?
    var referenceBreweryID: Int?
    var usesReference: Bool { referenceID != nil || referenceBreweryID != nil }
    var imageURL: URL?
    var label: Data?
    var cover = Cover.automatic
    // New entries are inserted first. Undated imports retain their relative order.
    var tastings: [Tasting] = []
    var updated = Date()

    var history: [Tasting] {
        tastings.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }
    var rating: Double { history.first?.value ?? 0 }
    var photos: [Tasting] { tastings.filter { $0.photo != nil } }
    var picture: Data? {
        switch cover {
        case .catalog: if let label { return label }
        case .personal(let id):
            if let data = tastings.first(where: { $0.id == id })?.photo { return data }
        case .automatic: break
        }
        return photos.first?.photo ?? label
    }
    mutating func record(_ entry: Tasting) {
        if let i = tastings.firstIndex(where: { $0.id == entry.id }) {
            if entry.photo != nil && entry.photo != tastings[i].photo { cover = .personal(entry.id) }
            tastings[i] = entry
        } else {
            tastings.insert(entry, at: 0)
            if entry.photo != nil { cover = .personal(entry.id) }
        }
        if case .personal(let id) = cover, !photos.contains(where: { $0.id == id }) { cover = .automatic }
        updated = Date()
    }
    mutating func fillDetails(from match: Beer) {
        if referenceID == nil { referenceID = match.referenceID }
        if referenceBreweryID == nil { referenceBreweryID = match.referenceBreweryID }
        for path in [\Beer.name, \.brewery, \.style, \.family, \.color, \.ingredients, \.about] {
            if self[keyPath: path].clean.isEmpty { self[keyPath: path] = match[keyPath: path] }
        }
        if country.isEmpty { country = match.country }
        if city.isEmpty && country == match.country { city = match.city }
        if abv == nil { abv = match.abv }
        if ibu == nil { ibu = match.ibu }
    }
    mutating func enrich(from match: Beer) {
        fillDetails(from: match)
        for code in match.codes where !codes.contains(code) {
            codes.append(code)
        }
        if match.imageURL != nil || imageURL == nil {
            if imageURL != match.imageURL { label = nil }
            imageURL = match.imageURL
            sourceCode = match.sourceCode
        }
    }
    func matches(_ other: Beer) -> Bool {
        !Set(codes).isDisjoint(with: other.codes) || (!name.key.isEmpty && name.key == other.name.key)
    }
    func validate() throws {
        guard !name.clean.isEmpty, !tastings.isEmpty, (0...100).contains(abv ?? 0),
              (ibu ?? 0).isFinite, (ibu ?? 0) >= 0, breweryPoint?.valid != false,
              country.isEmpty || Geography.points[country] != nil,
              Set(tastings.map(\.id)).count == tastings.count,
              tastings.allSatisfy({ (0...100).contains($0.score) && $0.point?.valid != false }),
              codes.allSatisfy({ Barcode.parse($0) == $0 }),
              sourceCode.map({ codes.contains($0) }) ?? true,
              imageURL.map(Catalog.isImageURL) ?? true else {
            throw Problem("Check the name, score, coordinates and beer details for “\(name)”.")
        }
    }
}

struct Problem: LocalizedError {
    let message: String
    init(_ text: String) { message = text }
    var errorDescription: String? { message }
}

extension Array where Element == Beer {
    var mean: Double { isEmpty ? 0 : reduce(0.0) { $0 + $1.rating } / Double(count) }
    var ranked: [Beer] { sorted { $0.rating > $1.rating } }
    func validated() throws -> [Beer] {
        guard Set(map(\.id)).count == count else { throw Problem("Duplicate beer IDs in backup.") }
        for beer in self { try beer.validate() }
        return self
    }
}

struct PlaceGroup: Identifiable {
    var id: String
    var name: String
    var pin: Pin?
    var beers: [Beer] = []

    static func groups(_ beers: [Beer], tasted: Bool, breweries: Bool = false) -> [PlaceGroup] {
        var groups = [String: PlaceGroup]()
        for beer in beers {
            if !tasted {
                let key = breweries ? [beer.brewery, beer.city, beer.country].joined(separator: "|") : beer.country
                let name = breweries ? [beer.brewery, beer.city].filter { !$0.isEmpty }.joined(separator: " · ") : Geography.name(key)
                let point = breweries ? beer.breweryPoint : Geography.points[key]
                guard !name.isEmpty, point != nil else { continue }
                groups[key, default: PlaceGroup(id: key, name: name, pin: point)].beers.append(beer)
            } else {
                let entries = Dictionary(grouping: beer.tastings.filter { !$0.place.key.isEmpty }, by: { $0.place.key })
                for (key, history) in entries {
                    var copy = beer
                    copy.tastings = history
                    let point = history.compactMap(\.point).first
                    groups[key, default: PlaceGroup(id: key, name: history[0].place, pin: point)].beers.append(copy)
                    if groups[key]?.pin == nil { groups[key]?.pin = point }
                }
            }
        }
        return groups.values.sorted {
            $0.beers.count == $1.beers.count ? $0.name < $1.name : $0.beers.count > $1.beers.count
        }
    }
}

struct NoteRow: Identifiable {
    let id = UUID()
    let original: String
    var name = ""
    var score = ""
    var included = true
    var mergeID: UUID?
    var separate = false
    var combine = false
    var match: Beer?
    var lookupMessage = ""
    var tenths: Int? {
        guard let n = score.decimalValue, n >= 0, n <= 10,
              abs((n * 10).rounded() - n * 10) < 0.000001 else { return nil }
        return Int((n * 10).rounded())
    }
    var valid: Bool { !name.clean.isEmpty && tenths != nil }
    static func parse(_ text: String) -> [NoteRow] {
        let pattern = #"^(.+?)(?:\s+|[–—:;=\-]\s*|\s*\(\s*)([0-9]+(?:[.,][0-9]+)?)\s*(?:/\s*10)?\s*\)?\s*$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return text.split(whereSeparator: \.isNewline).compactMap { line in
            let raw = String(line)
            let s = raw.clean.replacingOccurrences(of: #"^[•*–-]\s+"#, with: "", options: .regularExpression)
            if s.isEmpty { return nil }
            guard let m = regex.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
                  let a = Range(m.range(at: 1), in: s), let b = Range(m.range(at: 2), in: s) else {
                return NoteRow(original: raw, name: s)
            }
            return NoteRow(original: raw, name: String(s[a]).clean, score: String(s[b]))
        }
    }
    static func applying(_ rows: [NoteRow], to collection: [Beer]) throws -> [Beer] {
        var result = collection
        for row in rows where row.included {
            guard let score = row.tenths, row.valid else { throw Problem("Check “\(row.original)”.") }
            var item = row.match ?? Beer()
            item.name = row.name.clean
            let possible = result.filter { $0.matches(item) }
            let sameBatch = result.first { candidate in
                candidate.name.key == item.name.key && !collection.contains(where: { $0.id == candidate.id })
            }
            if let id = row.mergeID ?? (row.combine ? sameBatch?.id : nil),
               let i = result.firstIndex(where: { $0.id == id }) {
                var current = result.remove(at: i)
                if row.match != nil { current.enrich(from: item) }
                item = current
            } else if !row.separate && !possible.isEmpty {
                throw Problem("Review the duplicate “\(item.name)”. Choose an existing beer or keep it separate.")
            }
            item.record(Tasting(score: score, date: nil, importedLine: row.original))
            result.insert(item, at: 0)
        }
        return try result.validated()
    }
}

struct Archive: Codable {
    var version = 1
    var beers: [Beer]
    func data() throws -> Data { try JSONEncoder().encode(self) }
    static func read(_ data: Data) throws -> [Beer] {
        let archive = try JSONDecoder().decode(Self.self, from: data)
        guard archive.version == 1 else { throw Problem("Unsupported backup version.") }
        return try archive.beers.validated()
    }
    var csv: Data {
        func quote(_ field: String) -> String {
            let prefix = field.clean.first.map { "=+-@".contains($0) } == true ? "'" : ""
            return "\"" + prefix + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        var lines = ["Beer,Brewery,Style,Country,ABV,Rating,Date,Place,Serving,Again,Notes,Original,Product codes"]
        for b in beers {
            for t in b.history {
                let fields = [b.name, b.brewery, b.style, Geography.name(b.country), b.abv.map { String($0) } ?? "",
                              String(t.value), t.date?.ISO8601Format() ?? "", t.place, t.serving, t.again, t.notes,
                              t.importedLine ?? "", b.codes.joined(separator: " ")]
                lines.append(fields.map(quote).joined(separator: ","))
            }
        }
        return Data(lines.joined(separator: "\r\n").utf8)
    }
}
