import SwiftUI

struct AddBeer: View {
    @EnvironmentObject var library: Library
    @State private var query = ""
    @State private var draft: Beer?
    @State private var scanned: String?
    var saved: (UUID) -> Void
    var body: some View {
        CatalogSearch(query: $query, scanned: $scanned, showLibrary: true) { item in
            var candidate = item
            if let existing = library.beers.first(where: { !Set($0.codes).isDisjoint(with: item.codes) }) {
                candidate = existing
                candidate.enrich(from: item)
            }
            draft = candidate
        }
        .navigationTitle("Add beer")
        .sheet(item: $draft) { item in
            Editor(item: item, entry: Tasting(), onSave: { id in
                query = ""
                scanned = nil
                saved(id)
            })
        }
    }
}

struct CatalogPicker: View {
    @Environment(\.dismiss) var dismiss
    @State var query: String
    @State private var scan: String?
    var selected: (Beer) -> Void
    var body: some View {
        NavigationStack {
            CatalogSearch(query: $query, scanned: $scan, showLibrary: false) {
                selected($0)
                dismiss()
            }
            #if os(macOS)
            .frame(minWidth: 410, minHeight: 480)
            #endif
            .navigationTitle("Find a label")
                .toolbar { Button("Cancel") { dismiss() } }
        }
    }
}

struct CatalogSearch: View {
    @EnvironmentObject var library: Library
    @Binding var query: String
    @Binding var scanned: String?
    let showLibrary: Bool
    let selected: (Beer) -> Void
    @State private var results = [Beer]()
    @State private var searching = false
    @State private var camera = false
    @State private var status = ""
    @State private var linkCode: String?
    @FocusState private var enteringName: Bool
    @State private var pending = ""
    @State private var token = UUID()
    private var local: [Beer] {
        library.beers.filter {
            !query.clean.isEmpty && ($0.codes.contains(query.clean) || ($0.name + " " + $0.brewery).key.contains(query.key))
        }
    }
    var body: some View {
        List {
            Section {
                #if os(iOS)
                Button { camera = true } label: {
                    Label("Scan barcode or QR", systemImage: "barcode.viewfinder")
                        .frame(maxWidth: .infinity, minHeight: 36)
                }.buttonStyle(.borderedProminent)
                #endif
                if let code = linkCode {
                    HStack {
                        Text("Save a match to remember \(code) for future scans.").font(.footnote)
                        Spacer()
                        Button("Cancel") { linkCode = nil }.buttonStyle(.borderless)
                    }
                }
                HStack {
                    TextField("Beer, brewery or barcode", text: $query)
                        .focused($enteringName)
                        .submitLabel(.search).onSubmit { search() }
                        .autocorrectionDisabled()
                    Button("Search") { search() }.buttonStyle(.borderless)
                        .disabled(searching || query.clean.isEmpty)
                }
                if showLibrary {
                    Button { choose(manualDraft) } label: { Label("Enter manually", systemImage: "plus") }
                }
            } footer: {
                Text("Search sends only the name or product code you enter. Review each match before saving.")
            }
            if searching { ProgressView("Searching catalog…") }
            if !status.isEmpty {
                Section {
                    Text(status).foregroundStyle(.secondary)
                    if showLibrary, let code = Barcode.parse(query), local.isEmpty {
                        Button("Find by name and keep barcode") {
                            linkCode = code
                            query = ""
                            enteringName = true
                        }
                    }
                }
            }
            if showLibrary && !local.isEmpty {
                Section("Your library") {
                    ForEach(local) { b in Button { choose(b) } label: { BeerRow(beer: b) }.buttonStyle(.plain) }
                }
            }
            matches("Online matches", items: results.filter { $0.sourceCode != nil })
            matches("Beer archive · check the label", items: results.filter { $0.sourceCode == nil })
            Section {
                Link(Catalog.credit, destination: Catalog.license).font(.footnote)
                if BeerReference.shared.available { Link(BeerReference.credits, destination: BeerReference.source).font(.footnote) }
            }
        }
        .task {
            if !showLibrary && !query.clean.isEmpty && results.isEmpty {
                results = BeerReference.shared.search(query)
            }
        }
        .onChange(of: query) { _, value in
            if value != pending { token = UUID(); searching = false; status = ""; results = [] }
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $camera, onDismiss: handleScan) {
            CameraScreen(scan: true) { value, _ in scanned = value }
        }
        #endif
    }
    @ViewBuilder private func matches(_ title: String, items: [Beer]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items) { b in
                    Button { choose(b) } label: { BeerRow(beer: b, catalog: true) }.buttonStyle(.plain)
                }
            }
        }
    }
    private func choose(_ item: Beer) {
        var match = item
        if let code = linkCode, !match.codes.contains(code) { match.codes.append(code) }
        linkCode = nil
        selected(match)
    }
    private var manualDraft: Beer {
        if let code = Barcode.parse(query) { return Beer(codes: [code]) }
        return Beer(name: query.clean)
    }
    private func handleScan() {
        guard let raw = scanned else { return }
        scanned = nil
        linkCode = nil
        guard let code = Barcode.parse(raw) else {
            token = UUID(); searching = false; results = []
            status = "This code doesn’t identify a product. Try the striped barcode or search by name."
            return
        }
        query = code
        if showLibrary, let b = library.beers.first(where: { $0.codes.contains(code) }) {
            selected(b)
        } else { search() }
    }
    private func search() {
        guard !query.clean.isEmpty else { return }
        let id = UUID(), text = query
        if Barcode.parse(text) != nil { linkCode = nil }
        token = id; pending = text; results = []; status = ""; searching = true
        Task {
            do {
                let hits = try await Catalog.search(text)
                guard token == id else { return }
                results = hits
                if hits.count == 1, Barcode.parse(text) != nil { selected(hits[0]) }
            } catch {
                if token == id { status = error.localizedDescription }
            }
            if token == id { searching = false }
        }
    }
}
