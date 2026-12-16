import Foundation
import SQLite3

/// Compare scoring methods on the same eligible archive IDs for every input.
@main
struct Benchmark {
    struct Sample {
        let id: Int
        let name: String
        let brewery: String
    }

    static func samples(path: String, remainder: Int32) throws -> [Sample] {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        var rows: OpaquePointer?
        defer { sqlite3_finalize(rows) }
        let sql = """
        SELECT b.id, b.name, p.name FROM beer b JOIN producer p ON p.id=b.producer
        WHERE b.id % 503 = ?1 AND length(b.search) BETWEEN 8 AND 50 AND b.search LIKE '% %'
        ORDER BY b.id LIMIT 200
        """
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
              sqlite3_prepare_v2(db, sql, -1, &rows, nil) == SQLITE_OK,
              sqlite3_bind_int(rows, 1, remainder) == SQLITE_OK else { throw Problem("Cannot read archive") }
        var samples = [Sample]()
        while sqlite3_step(rows) == SQLITE_ROW {
            samples.append(Sample(id: Int(sqlite3_column_int64(rows, 0)),
                                  name: String(cString: sqlite3_column_text(rows, 1)),
                                  brewery: String(cString: sqlite3_column_text(rows, 2))))
        }
        guard samples.count == 200 else { throw Problem("Unexpected test archive") }
        return samples
    }

    enum Scenario: String, CaseIterable {
        case name = "Name only"
        case typo = "One changed letter with brewery"
        case variant = "Unlisted variant"

        func input(_ sample: Sample) throws -> Beer {
            var item = Beer(name: sample.name)
            switch self {
            case .name: break
            case .typo:
                guard let i = item.name.lastIndex(where: \.isLetter) else { throw Problem("No letter to change") }
                item.name.replaceSubrange(i...i, with: item.name[i].lowercased() == "x" ? "z" : "x")
                item.brewery = sample.brewery
            case .variant:
                item.name += " 0.0 Test Edition"
                item.brewery = sample.brewery
            }
            return item
        }
    }

    struct Counts {
        var correct = 0, wrong = 0, missing = 0

        mutating func record(_ match: Beer?, expected: Int?) {
            guard let match else { missing += 1; return }
            if let expected, match.referenceID == expected { correct += 1 } else { wrong += 1 }
        }
    }

    static func main() throws {
        guard let model = MatchModel.bundled, let path = BeerReference.shared.path else { throw Problem("Missing resources") }
        typealias Selector = ([MatchModel.Candidate]) -> Beer?
        var methods: [(String, Selector)] = [
            ("Network", model.bestMatch),
            ("Sole candidate", { $0.count == 1 ? $0.first?.beer : nil })
        ]
        for threshold in [0.70, 0.80, 0.90] {
            methods.append(("Trigram Dice \(threshold)", { candidates in
                MatchModel.select(candidates, minimum: threshold, scoring: \.trigramDice)
            }))
        }

        // Preserve the original sample (7) and add a second, disjoint group of IDs.
        for remainder: Int32 in [7, 137] {
            let group = try samples(path: path, remainder: remainder)
            print("Sample", remainder, "· correct ID / wrong suggestion / no suggestion")
            for scenario in Scenario.allCases {
                var counts = Array(repeating: Counts(), count: methods.count)
                var distribution = [0, 0, 0]
                for sample in group {
                    let item = try scenario.input(sample)
                    let expected = scenario == .variant ? nil : sample.id
                    let candidates = model.candidates(for: item, in: .shared)
                    distribution[min(candidates.count, 2)] += 1
                    for (i, method) in methods.enumerated() {
                        counts[i].record(method.1(candidates), expected: expected)
                    }
                }
                print(scenario.rawValue, "· eligible [none, one, multiple]", distribution)
                for ((name, _), result) in zip(methods, counts) {
                    print(name, result.correct, result.wrong, result.missing)
                }
            }
        }
    }
}
