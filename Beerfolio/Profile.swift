import SwiftUI

struct Profile: View {
    @EnvironmentObject var library: Library
    @Environment(\.dismiss) var dismiss
    var id: UUID
    @State private var edit = false
    @State private var deleting = false
    @State private var tasting: Tasting?
    @State private var removeEntry: Tasting?
    var body: some View {
        if let beer = library.beer(id) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    CoverView(data: beer.picture, height: 245)
                    if !beer.photos.isEmpty { choices(beer) }
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(beer.name).font(.title.bold())
                            if !beer.brewery.isEmpty { Text(beer.brewery).foregroundStyle(.secondary) }
                        }
                        Spacer()
                        Score(value: beer.rating).foregroundStyle(Color.accentColor)
                    }
                    Divider()
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 135), alignment: .topLeading)], alignment: .leading, spacing: 15) {
                        fact("Style", beer.style)
                        fact("Origin", Geography.name(beer.country))
                        fact("Alcohol", beer.abv.map { "\($0)% ABV" } ?? "")
                        fact("Tastings", String(beer.tastings.count))
                        if let ibu = beer.ibu { fact("Bitterness", "\(ibu.formatted()) IBU") }
                        if !beer.family.isEmpty { fact("Family", beer.family) }
                        if !beer.city.isEmpty { fact("Brewery city", beer.city) }
                        if !beer.color.isEmpty { fact("Color", beer.color) }
                    }
                    if !beer.about.isEmpty { Text(beer.about) }
                    if !beer.ingredients.isEmpty { DisclosureGroup("Ingredients") { Text(beer.ingredients).font(.callout) } }
                    Button { tasting = Tasting() } label: {
                        Label("Add tasting", systemImage: "plus").frame(maxWidth: .infinity, minHeight: 34)
                    }.buttonStyle(.borderedProminent)
                    Text("Tasting history").font(.title2.bold())
                    ForEach(beer.history) { entry in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(entry.date?.formatted(date: .abbreviated, time: .omitted) ?? "Date unknown").font(.headline)
                                Spacer()
                                Score(value: entry.value)
                                Menu {
                                    Button("Edit tasting or photo") { tasting = entry }
                                    if beer.tastings.count > 1 {
                                        Button("Delete tasting", role: .destructive) { removeEntry = entry }
                                    }
                                } label: { Label("Tasting options", systemImage: "ellipsis.circle").labelStyle(.iconOnly).frame(width: 44, height: 44) }
                            }
                            let meta = [entry.place, entry.serving, entry.again.isEmpty ? "" : "Again? \(entry.again)"]
                                .filter { !$0.isEmpty }.joined(separator: " · ")
                            if !meta.isEmpty { Text(meta).font(.subheadline).foregroundStyle(.secondary) }
                            if !entry.notes.isEmpty { Text(entry.notes) }
                            if let photo = entry.photo { CoverView(data: photo, height: 180) }
                            if let line = entry.importedLine { Text(line).font(.caption).foregroundStyle(.secondary) }
                        }
                        Divider()
                    }
                    if let code = beer.sourceCode, let link = URL(string: "https://world.openfoodfacts.org/product/\(code)") {
                        Link(Catalog.credit, destination: link).font(.footnote)
                    }
                    if beer.usesReference { Link(BeerReference.credits, destination: BeerReference.source).font(.footnote) }
                    if beer.label == nil && beer.imageURL != nil {
                        Button("Retry label download") { Task { await library.loadPhoto(id) } }
                    }
                }.padding()
            }
            .toolbar {
                Button { library.toggleFavorite(beer) } label: {
                    Label(beer.favorite ? "Remove favorite" : "Favorite", systemImage: beer.favorite ? "heart.fill" : "heart")
                }
                Menu {
                    Button("Edit beer or find label") { edit = true }
                    if let latest = beer.history.first { Button("Edit latest photo") { tasting = latest } }
                    Button("Delete beer", role: .destructive) { deleting = true }
                } label: { Label("Beer options", systemImage: "ellipsis.circle") }
            }
            .sheet(isPresented: $edit) { Editor(item: beer) }
            .sheet(item: $tasting) { entry in Editor(item: beer, entry: entry) }
            .confirmationDialog("Delete this beer, all tastings and photos?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Delete beer", role: .destructive) {
                    do { try library.replace(library.beers.filter { $0.id != id }); dismiss() }
                    catch { library.error = error.localizedDescription }
                }
            }
            .confirmationDialog("Remove this tasting and its photo?", isPresented: Binding(get: { removeEntry != nil }, set: { if !$0 { removeEntry = nil } }),
                                titleVisibility: .visible, presenting: removeEntry) { entry in
                Button("Delete tasting", role: .destructive) {
                    var item = beer
                    item.tastings.removeAll { $0.id == entry.id }
                    if item.cover == .personal(entry.id) { item.cover = .automatic }
                    do { try library.save(item) } catch { library.error = error.localizedDescription }
                }
            }
        } else { ContentUnavailableView("Beer unavailable", systemImage: "mug") }
    }
    private func fact(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(detail.isEmpty ? "Unknown" : detail).font(.headline)
        }
    }
    private func choices(_ beer: Beer) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                if let label = beer.label { option(beer, .catalog, label, "Catalog") }
                ForEach(beer.photos) { t in
                    if let photo = t.photo { option(beer, .personal(t.id), photo, t.date?.formatted(date: .abbreviated, time: .omitted) ?? "My photo") }
                }
            }
        }
    }
    private func option(_ beer: Beer, _ choice: Cover, _ image: Data, _ name: String) -> some View {
        Button {
            var item = beer
            item.cover = choice
            do { try library.save(item) } catch { library.error = error.localizedDescription }
        } label: {
            VStack {
                CoverView(data: image).frame(width: 68)
                HStack(spacing: 3) {
                    if beer.picture == image { Image(systemName: "checkmark.circle.fill") }
                    Text(name)
                }.font(.caption)
            }
        }.accessibilityLabel("Use \(name) as cover")
    }
}
