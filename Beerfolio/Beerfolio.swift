import SwiftUI

@main
struct BeerfolioApp: App {
    @StateObject private var library = Library()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            Group {
                if let failure = library.startupError {
                    ContentUnavailableView("Unable to open library", systemImage: "externaldrive.badge.exclamationmark",
                                           description: Text(failure))
                } else {
                    Home().environmentObject(library)
                }
            }
            #if os(macOS)
            .frame(minWidth: 430, idealWidth: 490, minHeight: 610, idealHeight: 760)
            .formStyle(.grouped)
            .tint(Color(red: 0.72, green: 0.35, blue: 0.06))
            #endif
            .task(id: phase) { if phase == .active { await library.fillMissing() } }
            .alert("Couldn’t save", isPresented: Binding(get: { library.error != nil }, set: { if !$0 { library.error = nil } })) {
                Button("OK") { library.error = nil }
            } message: { Text(library.error ?? "") }
        }
        #if os(macOS)
        .defaultSize(width: 490, height: 760)
        .commands { CommandGroup(replacing: .newItem) {} }
        #endif
    }
}

struct Home: View {
    @State private var tab = 0
    @State private var path: [UUID] = []
    @State private var addPath: [UUID] = []
    var body: some View {
        TabView(selection: $tab) {
            NavigationStack(path: $path) {
                CollectionView { tab = 1 }
                    .navigationDestination(for: UUID.self) { Profile(id: $0) }
            }.tabItem { Label("Library", systemImage: "books.vertical") }.tag(0)
            NavigationStack(path: $addPath) {
                AddBeer { id in
                    path = [id]
                    tab = 0
                    addPath = []
                }
                .navigationDestination(for: UUID.self) { Profile(id: $0) }
            }.tabItem { Label("Add beer", systemImage: "plus.circle") }.tag(1)
            NavigationStack {
                Atlas().navigationDestination(for: UUID.self) { Profile(id: $0) }
            }.tabItem { Label("Map", systemImage: "map") }.tag(2)
            NavigationStack {
                Statistics().navigationDestination(for: UUID.self) { Profile(id: $0) }
            }.tabItem { Label("Statistics", systemImage: "chart.bar") }.tag(3)
        }
    }
}

struct CoverView: View {
    var data: Data?
    var height: CGFloat = 66
    var remote: URL? = nil
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: height > 120 ? 21 : 12).fill(Color.secondary.opacity(0.09))
            if let data, let cg = Pictures.decode(data, limit: Int(height * 3)) {
                Image(decorative: cg, scale: 1).resizable().scaledToFit()
            } else if let remote {
                AsyncImage(url: remote) { phase in
                    if let image = phase.image { image.resizable().scaledToFit() }
                    else if phase.error != nil { placeholder }
                    else { ProgressView() }
                }
            } else { placeholder }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: height > 120 ? 21 : 12))
        .accessibilityHidden(true)
    }
    private var placeholder: some View {
        Image(systemName: "mug").font(.system(size: min(42, height / 2.5))).foregroundStyle(.secondary)
    }
}

struct Score: View {
    let value: Double
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(value, format: .number.precision(.fractionLength(1))).font(.title3.bold()).monospacedDigit()
            Text("/10").font(.caption).foregroundStyle(.secondary)
        }.fixedSize()
    }
}

struct BeerRow: View {
    let beer: Beer
    var grid = false
    var catalog = false
    var body: some View {
        let layout = grid ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            CoverView(data: beer.picture, height: grid ? 148 : 66, remote: catalog ? beer.imageURL : nil)
                .frame(width: grid ? nil : 55)
            VStack(alignment: .leading, spacing: 4) {
                Text(beer.name).font(.headline).foregroundStyle(.primary)
                let details = [catalog ? beer.brewery : "", beer.style, Geography.name(beer.country),
                               catalog ? (beer.abv.map { "\($0.formatted())%" } ?? "") : ""]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
                if !details.isEmpty { Text(details).font(.subheadline).foregroundStyle(.secondary) }
                if catalog, let code = beer.sourceCode { Text(code).font(.caption2).foregroundStyle(.secondary) }
            }
            if !grid { Spacer(minLength: 0) }
            if !catalog { Score(value: beer.rating) }
        }.multilineTextAlignment(.leading).padding(.vertical, 4).contentShape(Rectangle())
    }
}

enum Order: String, CaseIterable {
    case recent = "Recently added", high = "Top rated", low = "Lowest rated", alphabet = "Name"
}

struct Filter {
    var country = "", brewery = "", style = ""
    var favorites = false
    var strength = 0
    var active: Bool { favorites || !country.isEmpty || !brewery.isEmpty || !style.isEmpty || strength != 0 }
    func accepts(_ b: Beer) -> Bool {
        guard (!favorites || b.favorite) && (country.isEmpty || country == b.country)
            && (brewery.isEmpty || brewery == b.brewery) && (style.isEmpty || style == b.style) else { return false }
        if strength == 0 { return true }
        guard let a = b.abv else { return false }
        return strength == 1 ? a < 4 : strength == 2 ? a >= 4 && a < 7 : a >= 7
    }
}

struct CollectionView: View {
    @EnvironmentObject var library: Library
    @AppStorage("showGrid") private var grid = false
    @State private var term = ""
    @State private var order = Order.recent
    @State private var filter = Filter()
    @State private var tools = false
    @State private var filtering = false
    var add: () -> Void
    var results: [Beer] {
        let list = library.beers.filter { b in
            filter.accepts(b) && (term.key.isEmpty || [b.name,b.style,b.brewery,Geography.name(b.country)].joined(separator: " ").key.contains(term.key))
        }
        switch order {
        case .recent: return list
        case .high: return list.ranked
        case .low: return list.sorted { $0.rating < $1.rating }
        case .alphabet: return list.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }
    var body: some View {
        let list = results
        VStack(spacing: 0) {
            if library.beers.isEmpty {
                ContentUnavailableView {
                    Label("Your first beer", systemImage: "mug")
                } description: {
                    Text("Scan the label, look up a beer or bring in your ratings from Notes.")
                } actions: {
                    Button("Add beer", action: add).buttonStyle(.borderedProminent)
                    Button("Import or restore") { tools = true }
                }
            } else {
                HStack {
                    let countryCount = Set(list.map(\.country).filter { !$0.isEmpty }).count
                    Text("\(CountText.beers(list.count)) · \(CountText.countries(countryCount))")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                }.padding(.horizontal)
                HStack {
                    Menu {
                        Picker("Sort", selection: $order) {
                            ForEach(Order.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                    } label: { Label(order.rawValue, systemImage: "arrow.up.arrow.down").font(.subheadline) }
                    Spacer()
                    Button { filtering = true } label: {
                        Image(systemName: filter.active ? "line.3.horizontal.decrease.circle.fill" : "slider.horizontal.3").frame(width: 44, height: 44)
                    }.accessibilityLabel("Filter library")
                    Button { grid.toggle() } label: {
                        Image(systemName: grid ? "list.bullet" : "square.grid.2x2").frame(width: 44, height: 44)
                    }.accessibilityLabel(grid ? "Show list" : "Show grid")
                }.padding(.horizontal)
                if list.isEmpty {
                    ContentUnavailableView.search
                    Button("Clear filters") { filter = Filter(); term = "" }
                } else if grid {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 142), spacing: 16)], alignment: .leading, spacing: 16) {
                            ForEach(list) { b in
                                NavigationLink(value: b.id) { BeerRow(beer: b, grid: true) }.buttonStyle(.plain)
                            }
                        }.padding(.horizontal)
                    }
                } else {
                    List(list) { b in
                        NavigationLink(value: b.id) { BeerRow(beer: b) }
                            .swipeActions { Button(b.favorite ? "Unfavorite" : "Favorite") { library.toggleFavorite(b) }.tint(.orange) }
                    }.listStyle(.plain)
                }
            }
        }
        .navigationTitle("Beerfolio")
        .searchable(text: $term, prompt: "Search your library")
        .toolbar { Button { tools = true } label: { Label("Import and backup", systemImage: "ellipsis.circle") } }
        .sheet(isPresented: $tools) { DataTools() }
        .sheet(isPresented: $filtering) { filters }
    }
    private var filters: some View {
        NavigationStack {
            Form {
                Toggle("Favorites only", isOn: $filter.favorites)
                Picker("Origin", selection: $filter.country) {
                    Text("All countries").tag("")
                    ForEach(Set(library.beers.map(\.country)).sorted().filter { !$0.isEmpty }, id: \.self) {
                        Text(Geography.name($0)).tag($0)
                    }
                }
                options("Style", \.style, $filter.style)
                options("Brewery", \.brewery, $filter.brewery)
                Picker("Alcohol", selection: $filter.strength) {
                    Text("Any ABV").tag(0)
                    Text("Under 4%").tag(1)
                    Text("4% to under 7%").tag(2)
                    Text("7% or more").tag(3)
                }
                Button("Reset filters") { filter = Filter() }
            }
            .navigationTitle("Filters")
            .toolbar { Button("Done") { filtering = false } }
        }.presentationDetents([.medium, .large])
    }
    private func options(_ title: String, _ path: KeyPath<Beer,String>, _ binding: Binding<String>) -> some View {
        Picker(title, selection: binding) {
            Text("All").tag("")
            ForEach(Set(library.beers.map { $0[keyPath: path] }).sorted().filter { !$0.isEmpty }, id: \.self) {
                Text($0).tag($0)
            }
        }
    }
}
