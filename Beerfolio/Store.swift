import Foundation
import Combine
import ImageIO
import UniformTypeIdentifiers
#if os(iOS)
import SwiftData

@Model
final class SavedBeer {
    @Attribute(.unique) var key: UUID
    @Attribute(.externalStorage) var payload: Data
    init(key: UUID, payload: Data) {
        self.key = key
        self.payload = payload
    }
}
#endif

enum Pictures {
    static func decode(_ data: Data, limit: Int = 1100) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: limit]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
    static func compressed(_ data: Data) throws -> Data {
        guard let image = decode(data) else { throw Problem("This photo could not be opened.") }
        let output = NSMutableData()
        guard let writer = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw Problem("Could not prepare the photo.")
        }
        CGImageDestinationAddImage(writer, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        guard CGImageDestinationFinalize(writer) else { throw Problem("Could not save this photo.") }
        return output as Data
    }
}

@MainActor
final class Library: ObservableObject {
    @Published private(set) var beers = [Beer]()
    @Published var error: String?
    @Published private(set) var startupError: String?
    private var fetching = Set<UUID>()
    #if os(iOS)
    private var container: ModelContainer?
    #else
    private let file: URL
    #endif

    init(folder: URL = URL.applicationSupportDirectory.appending(path: "Beerfolio")) {
        #if !os(iOS)
        file = folder.appending(path: "library.json")
        #endif
        do {
            #if os(iOS)
            let db = try ModelContainer(for: SavedBeer.self)
            db.mainContext.autosaveEnabled = false
            let rows = try db.mainContext.fetch(FetchDescriptor<SavedBeer>())
            beers = try rows.map { try PropertyListDecoder().decode(Beer.self, from: $0.payload) }.validated()
            container = db
            #else
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: file.path) { beers = try Archive.read(Data(contentsOf: file)) }
            #endif
            beers.sort { $0.updated > $1.updated }
        } catch { startupError = error.localizedDescription }
    }

    func beer(_ id: UUID) -> Beer? { beers.first { $0.id == id } }

    func replace(_ values: [Beer]) throws {
        if let startupError { throw Problem(startupError) }
        let values = try values.validated()
        #if os(iOS)
        guard let db = container else { throw Problem("Storage is unavailable.") }
        let context = db.mainContext
        do {
            let old = Dictionary(uniqueKeysWithValues: beers.map { ($0.id, $0) })
            let rows = try context.fetch(FetchDescriptor<SavedBeer>())
            var records = Dictionary(uniqueKeysWithValues: rows.map { ($0.key, $0) })
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            for b in values {
                let row = records.removeValue(forKey: b.id)
                if old[b.id] == b && row != nil { continue }
                let data = try encoder.encode(b)
                if let row { row.payload = data }
                else { context.insert(SavedBeer(key: b.id, payload: data)) }
            }
            for row in records.values { context.delete(row) }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        #else
        try Archive(beers: values).data().write(to: file, options: .atomic)
        #endif
        beers = values.sorted { $0.updated > $1.updated }
    }

    func save(_ item: Beer) throws {
        try replace([item] + beers.filter { $0.id != item.id })
    }

    func toggleFavorite(_ item: Beer) {
        var changed = item
        changed.favorite.toggle()
        do { try save(changed) } catch { self.error = error.localizedDescription }
    }

    func loadPhoto(_ id: UUID) async {
        guard let b = beer(id), b.label == nil, let url = b.imageURL, fetching.insert(id).inserted else { return }
        defer { fetching.remove(id) }
        do {
            let data = try await Catalog.photo(url)
            guard Pictures.decode(data, limit: 32) != nil,
                  var current = beer(id), current.imageURL == url, current.label == nil else { return }
            current.label = data
            try save(current)
        } catch {
            // A missing label never blocks saving. Retry when the app becomes active.
        }
    }

    func fillMissing() async {
        for b in beers where b.imageURL != nil && b.label == nil {
            if Task.isCancelled { return }
            await loadPhoto(b.id)
        }
    }
}
