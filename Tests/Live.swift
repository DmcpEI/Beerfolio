import Foundation
import ImageIO

@main struct Live {
    static func main() async {
        do { try await verify() }
        catch {
            print("Live verification failed. \(error.localizedDescription)")
            exit(1)
        }
    }

    static func verify() async throws {
        let coral = try await Catalog.search("Coral")
        let online = coral.filter { $0.sourceCode != nil }
        let unrelated = Set(["8410712000588", "8410712002018", "8720181327056", "15265975"])
        guard online.contains(where: { $0.name.key.contains("madeira") }),
              online.allSatisfy({ unrelated.isDisjoint(with: $0.codes) }) else {
            throw Problem("Coral search missed Madeira or returned a non-beer.")
        }
        print("Coral online matches:", online.map(\.name))
        for (code, term, country, abv) in [("5412186000098","Delirium Tremens","BE",8.5), ("5601164907492","Super Bock","PT",5.2)] {
            let item = try await Catalog.lookup(code)
            let hits = try await Catalog.search(term)
            guard hits.contains(where: { $0.sourceCode != nil }) else {
                throw Problem("Only the offline archive responded to \(term). Retry when the catalog is available.")
            }
            guard item.name == term, item.country == country, item.referenceID != nil, item.abv == abv,
                  !item.style.isEmpty, !item.ingredients.isEmpty, !item.city.isEmpty,
                  hits.contains(where: { $0.codes.contains(code) && $0.country == country }),
                  let url = item.imageURL else { throw Problem("Incomplete match for \(term)") }
            let label = try await Catalog.photo(url)
            guard let src = CGImageSourceCreateWithData(label as CFData, nil), CGImageSourceCreateImageAtIndex(src, 0, nil) != nil
                else { throw Problem("Bad photo for \(term)") }
            print("Barcode + name + photo:", code, item.name, item.style, item.country, abv, "ABV", label.count, "bytes")
        }
        for (code, country) in [("4008287054026","DE"),("5060006410024","JP"),("5060013160585","GB"),("9310441003005","JP"),("0040379023163","BE")] {
            let item = try await Catalog.lookup(code)
            print("Other barcode", code, item.name, item.country, item.style, item.abv as Any, item.referenceID as Any)
            guard item.country == country, item.sourceCode == code, item.abv != nil,
                  !item.style.isEmpty else { throw Problem("Missing or conflicting fields for " + code) }
        }
        for term in ["Guinness", "Coral Cerveja", "Brewdog Punk IPA"] {
            do {
                let hits = try await Catalog.search(term)
                guard let first = hits.first, let code = first.sourceCode else { continue }
                print(term, hits.count, first.name, code)
                let match = try await Catalog.lookup(code)
                print("Scan:", match.name, match.style, "ABV:", match.abv as Any)
                if let url = match.imageURL ?? first.imageURL {
                    let bytes = try await Catalog.photo(url)
                    guard let src = CGImageSourceCreateWithData(bytes as CFData, nil), CGImageSourceGetCount(src) > 0 else {
                        throw Problem("Bad photo")
                    }
                    print("Photo:", bytes.count, "bytes")
                } else { print("No photo") }
            } catch { print(term, error) }
        }
    }
}
