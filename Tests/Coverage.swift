import Foundation

@main
struct Coverage {
    static func main() async throws {
        guard BeerReference.shared.available else { throw Problem("Build the reference first with Tools/build_index.py.") }
        var codes = Set<String>(), raw = [Beer](), matched = [Beer]()
        let excluded = ["5412186000098","5412186002900","5412186000043","5601164907492"]
        for file in CommandLine.arguments.dropFirst() {
            let data = try Data(contentsOf: URL(fileURLWithPath: file))
            let items = try Catalog.decode(data)
            let after = try Catalog.decode(data, reference: .shared)
            for (original, item) in zip(items,after) {
                guard let code = item.sourceCode, !excluded.contains(code), codes.insert(code).inserted else { continue }
                raw.append(original)
                matched.append(item)
                if item.usesReference { print(code, original.name, original.brewery, "->", item.brewery, item.country, item.style) }
            }
        }
        for (title, items) in [("catalog",raw),("combined",matched)] {
            let complete = items.filter { !$0.country.isEmpty && !$0.style.isEmpty && $0.abv != nil }
            print(title, items.count, "country", items.filter { !$0.country.isEmpty }.count,
                  "style", items.filter { !$0.style.isEmpty }.count, "ABV", items.filter { $0.abv != nil }.count,
                  "all three", complete.count, "reference",items.filter { $0.usesReference }.count)
        }
        print("Additional brewery locations for manual review", matched.filter { BeerReference.shared.brewerySuggestion(for: $0) != nil }.count)
    }
}
