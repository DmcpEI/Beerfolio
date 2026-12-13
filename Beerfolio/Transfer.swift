import SwiftUI
import UniformTypeIdentifiers

struct ExportFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText] }
    let bytes: Data
    init(_ data: Data) { bytes = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw Problem("Unable to read this file.") }
        bytes = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}

struct DataTools: View {
    @EnvironmentObject var library: Library
    @Environment(\.dismiss) var dismiss
    @State private var document: ExportFile?
    @State private var csv = false
    @State private var exporting = false
    @State private var importing = false
    @State private var restored: [Beer]?
    @State private var errorText: String?
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { ImportNotes() } label: { Label("Paste from Notes", systemImage: "doc.on.clipboard") }
                } footer: { Text("Review names, ratings and duplicates before adding anything.") }
                Section {
                    Button { export(false) } label: { Label("Save full backup", systemImage: "square.and.arrow.up") }
                    Button { importing = true } label: { Label("Restore backup", systemImage: "arrow.counterclockwise") }
                    Button { export(true) } label: { Label("Export spreadsheet (CSV)", systemImage: "tablecells") }
                } header: { Text("Your data") }
                footer: {
                    Text("The JSON backup includes photos, locations and tasting history. Keep it private. CSV is a summary for spreadsheets. Save a backup before reinstalling the app.")
                }
                Section("About Beerfolio") {
                    Text("Your library is stored on this device. Beer searches and product codes go to Open Food Facts. Personal photos stay on your device unless you export them.")
                    Link(Catalog.credit, destination: Catalog.license)
                    if BeerReference.shared.available {
                        Link(BeerReference.credits, destination: BeerReference.source)
                        Text("Archive matches are historical. The archive is searched on this device. Check details against the label.")
                    }
                }.font(.footnote)
            }
            .navigationTitle("Import & backup")
            #if os(macOS)
            .frame(minWidth: 410, minHeight: 540)
            #endif
            .toolbar { Button("Done") { dismiss() } }
            .fileExporter(isPresented: $exporting, document: document, contentType: csv ? .commaSeparatedText : .json,
                          defaultFilename: csv ? "Beerfolio-tastings" : "Beerfolio-backup") { result in
                if case .failure(let e) = result { errorText = e.localizedDescription }
                document = nil
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get()
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let data = try Data(contentsOf: url)
                    restored = try Archive.read(data)
                } catch { errorText = error.localizedDescription }
            }
            .confirmationDialog("Replace \(CountText.beers(library.beers.count)) with \(restored?.count ?? 0) from this backup?",
                                isPresented: Binding(get: { restored != nil }, set: { if !$0 { restored = nil } }),
                                titleVisibility: .visible, presenting: restored) { values in
                Button("Replace library", role: .destructive) {
                    do { try library.replace(values); dismiss() } catch { errorText = error.localizedDescription }
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in Text("This overwrites your current library, including photos. Make a backup first.") }
            .alert("Unable to transfer data", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("OK") { errorText = nil }
            } message: { Text(errorText ?? "") }
        }
    }
    private func export(_ asCSV: Bool) {
        do {
            csv = asCSV
            let archive = Archive(beers: library.beers)
            if asCSV { document = ExportFile(archive.csv) }
            else { document = try ExportFile(archive.data()) }
            exporting = true
        } catch { errorText = error.localizedDescription }
    }
}

struct ImportNotes: View {
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var rows = [NoteRow]()
    @State private var issue: String?
    @State private var confirmed = false
    @State private var done = false
    @State private var matching: Task<Void, Never>?
    @State private var progress = ""
    private var included: [NoteRow] { rows.filter(\.included) }
    var body: some View {
        Form {
            if rows.isEmpty {
                Section("One beer and score per line") {
                    TextEditor(text: $text).frame(minHeight: 180)
                    Text("Super Bock - 7,5\nGuinness 8.6/10\nDuvel (9)").foregroundStyle(.secondary).font(.callout)
                }
                Button("Review entries") { rows = NoteRow.parse(text) }.disabled(text.clean.isEmpty)
            } else {
                Section {
                    Text("\(included.count) of \(rows.count) entries selected")
                    Text("Check every score. Dates stay unknown. Optional online matching sends the selected beer names, one at a time, to Open Food Facts.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if matching != nil {
                        ProgressView(progress)
                        Button("Stop matching") { matching?.cancel() }
                    } else {
                        Button("Find matching labels online") { matchNames() }.disabled(included.isEmpty)
                        Button("Edit pasted text") { rows = [] }
                    }
                }
                ForEach($rows) { $row in
                    ImportLine(row: $row, repeated: included.filter { $0.name.key == row.name.key }.count > 1)
                        .disabled(matching != nil)
                }
            }
        }
        .navigationTitle("Import Notes")
        .toolbar {
            if !rows.isEmpty {
                Button("Import") { confirmed = true }.disabled(matching != nil || included.isEmpty || !included.allSatisfy(\.valid))
            }
        }
        .confirmationDialog("Add \(CountText.tastings(included.count)) to your library?", isPresented: $confirmed, titleVisibility: .visible) {
            Button("Import \(CountText.tastings(included.count))") {
                do {
                    let next = try NoteRow.applying(rows, to: library.beers)
                    try library.replace(next)
                    done = true
                    Task { await library.fillMissing() }
                } catch { issue = error.localizedDescription }
            }
        }
        .alert("Review entries", isPresented: Binding(get: { issue != nil }, set: { if !$0 { issue = nil } })) {
            Button("OK") { issue = nil }
        } message: { Text(issue ?? "") }
        .alert("Import complete", isPresented: $done) {
            Button("Done") { dismiss() }
        } message: { Text("Added \(CountText.tastings(included.count)). Your library now has \(CountText.beers(library.beers.count)).") }
        .onDisappear { matching?.cancel() }
    }

    private func matchNames() {
        let pending = rows.indices.filter { rows[$0].included && rows[$0].valid && rows[$0].match == nil }
        matching = Task { @MainActor in
            defer { matching = nil }
            for (offset, i) in pending.enumerated() {
                if Task.isCancelled { return }
                progress = "Looking up \(offset + 1) of \(pending.count)"
                if offset > 0 {
                    do { try await Task.sleep(for: .seconds(6.2)) } catch { return }
                }
                let name = rows[i].name
                do {
                    let options = try await Catalog.search(name)
                    guard !Task.isCancelled else { return }
                    let exact = options.filter { $0.name.key == name.key }
                    if exact.count == 1 {
                        rows[i].match = exact[0]
                        rows[i].lookupMessage = "Review this match before importing."
                    } else {
                        rows[i].lookupMessage = "No unique match. Choose Find label to review results."
                    }
                } catch {
                    if Task.isCancelled { return }
                    rows[i].lookupMessage = error.localizedDescription
                }
            }
        }
    }
}

struct ImportLine: View {
    @EnvironmentObject private var library: Library
    @Binding var row: NoteRow
    let repeated: Bool
    @State private var lookup = false
    var candidates: [Beer] {
        var item = row.match ?? Beer()
        item.name = row.name
        return library.beers.filter { $0.matches(item) }
    }
    var body: some View {
        Section {
            Toggle(row.original, isOn: $row.included).font(.footnote)
            if row.included {
                TextField("Beer name", text: $row.name)
                    .onChange(of: row.name) { _, _ in
                        row.mergeID = nil; row.separate = false; row.combine = false
                        row.match = nil; row.lookupMessage = ""
                    }
                HStack {
                    Text("Score")
                    TextField("0–10", text: $row.score).multilineTextAlignment(.trailing)
                }
                if !row.valid { Text("Enter a name and a score from 0 to 10, to one decimal place.").foregroundStyle(.red).font(.caption) }
                if !row.lookupMessage.isEmpty { Text(row.lookupMessage).font(.caption).foregroundStyle(.secondary) }
                if let match = row.match {
                    BeerRow(beer: match, catalog: true)
                    Button("Unlink catalog match") { row.match = nil; row.mergeID = nil; row.lookupMessage = "" }
                } else {
                    Button("Find label") { lookup = true }.disabled(row.name.clean.isEmpty)
                }
                if repeated && candidates.isEmpty {
                    Button {
                        row.combine = true; row.separate = false; row.mergeID = nil
                    } label: {
                        Label("Combine with earlier rows of this name", systemImage: row.combine ? "checkmark.circle.fill" : "circle")
                    }
                }
                if !candidates.isEmpty || repeated {
                    ForEach(candidates) { b in
                        Button {
                            row.mergeID = b.id; row.separate = false; row.combine = false
                        } label: {
                            Label("Add to \(b.name) · \(b.brewery)", systemImage: row.mergeID == b.id ? "checkmark.circle.fill" : "circle")
                        }
                    }
                    Button { row.separate = true; row.mergeID = nil; row.combine = false } label: {
                        Label("Keep as a separate beer", systemImage: row.separate ? "checkmark.circle.fill" : "circle")
                    }
                }
            }
        }
        .sheet(isPresented: $lookup) {
            CatalogPicker(query: row.name) { row.match = $0; row.mergeID = nil; row.lookupMessage = "" }
        }
    }
}
