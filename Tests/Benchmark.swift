import Foundation
import SQLite3

/// Use the same archive for candidate retrieval and to check IDs. These are
/// retrieval checks, not independent verification of any product details.
@main
struct Benchmark {
    static func main() throws {
        guard let model = MatchModel.bundled, let path = BeerReference.shared.path else { throw Problem("Missing resources") }
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        var rows: OpaquePointer?
        defer { sqlite3_finalize(rows) }
        let sql = """
        SELECT b.id, b.name, p.name FROM beer b JOIN producer p ON p.id=b.producer
        WHERE b.id % 503 = 7 AND length(b.search) BETWEEN 8 AND 50 AND b.search LIKE '% %'
        ORDER BY b.id LIMIT 200
        """
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
              sqlite3_prepare_v2(db, sql, -1, &rows, nil) == SQLITE_OK else { throw Problem("Cannot read archive") }
        var samples = [(Int, String, String)]()
        while sqlite3_step(rows) == SQLITE_ROW {
            samples.append((Int(sqlite3_column_int64(rows, 0)), String(cString: sqlite3_column_text(rows, 1)),
                            String(cString: sqlite3_column_text(rows, 2))))
        }
        guard samples.count == 200 else { throw Problem("Unexpected test archive") }
        for kind in ["name only", "one changed letter with brewery", "unlisted variant"] {
            var baseline = [0,0,0], review = [0,0,0]
            for (id, name, brewery) in samples {
                var item = Beer(name: name)
                if kind.hasPrefix("one") {
                    guard let i = name.lastIndex(where: \.isLetter) else { continue }
                    item.name.replaceSubrange(i...i, with: name[i].lowercased() == "x" ? "z" : "x")
                    item.brewery = brewery
                } else if kind == "unlisted variant" {
                    item.name += " 0.0 Test Edition"
                    item.brewery = brewery
                }
                func result(_ candidate: Beer?) -> Int {
                    guard let candidate else { return 2 }
                    return candidate.referenceID == id && kind != "unlisted variant" ? 0 : 1
                }
                let previous = BeerReference.shared.suggestion(for: item)
                baseline[result(previous)] += 1
                review[result(previous ?? model.match(item, in: .shared))] += 1
            }
            print(kind, "· correct / wrong / no result · rules", baseline, "· with review", review)
        }
    }
}
