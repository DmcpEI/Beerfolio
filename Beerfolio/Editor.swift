import SwiftUI
import PhotosUI
import MapKit

struct Editor: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var library: Library
    @State private var beer: Beer
    @State private var entry: Tasting
    @State private var abv: String
    @State private var ibu: String
    @State private var camera = false
    #if os(iOS)
    @State private var readingLabel = false
    @State private var labelPhoto: Data?
    @State private var reading: LabelReading?
    #endif
    @State private var lookup = false
    @State private var reviewingDetails = false
    @State private var labelLines = [String]()
    @State private var labelName = ""
    @State private var placePicker = false
    @State private var breweryPicker = false
    @State private var maker: Beer?
    @State private var duplicate = false
    @State private var loading = false
    @State private var photo: PhotosPickerItem?
    @State private var issue: String?
    private let includeTasting: Bool
    private let onSave: (UUID) -> Void
    init(item: Beer, entry: Tasting? = nil, onSave: @escaping (UUID) -> Void = { _ in }) {
        _beer = State(initialValue: item)
        _entry = State(initialValue: entry ?? Tasting())
        _abv = State(initialValue: item.abv.map { String($0) } ?? "")
        _ibu = State(initialValue: item.ibu.map { String($0) } ?? "")
        includeTasting = entry != nil
        self.onSave = onSave
    }
    private var existing: Bool { library.beer(beer.id) != nil }
    private var draft: Beer {
        var current = beer
        current.abv = abv.decimalValue
        current.ibu = ibu.decimalValue
        return current
    }
    private var matches: [Beer] { library.beers.filter { $0.id != beer.id && $0.matches(beer) } }
    private var title: String {
        if !includeTasting { return "Edit beer" }
        if beer.tastings.contains(where: { $0.id == entry.id }) { return "Edit tasting" }
        return existing ? "Add tasting" : "Rate beer"
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if beer.picture != nil || beer.imageURL != nil {
                        CoverView(data: beer.picture, height: 128, remote: beer.imageURL)
                    }
                    LabeledContent("Beer") { TextField("Name", text: $beer.name).labelsHidden().multilineTextAlignment(.trailing) }
                    LabeledContent("Brewery") { TextField("Brewery or brand", text: $beer.brewery).labelsHidden().multilineTextAlignment(.trailing) }
                    LabeledContent("Style") { TextField("Optional", text: $beer.style).labelsHidden().multilineTextAlignment(.trailing) }
                    NavigationLink {
                        OriginPicker(selection: $beer.country)
                    } label: {
                        LabeledContent("Origin", value: beer.country.isEmpty ? "Unknown" : Geography.name(beer.country))
                    }
                    if beer.sourceCode != nil { Link(Catalog.credit, destination: Catalog.license).font(.caption) }
                    if let maker, beer.country.isEmpty, beer.referenceID == nil {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Possible brewery · check the label").font(.caption).foregroundStyle(.secondary)
                            Text(maker.brewery).font(.headline)
                            Text([maker.city, Geography.name(maker.country)].filter { !$0.isEmpty }.joined(separator: ", "))
                            Button("Use this origin") { beer.fillDetails(from: maker) }.buttonStyle(.borderless)
                        }
                    }
                    if beer.usesReference {
                        Link(BeerReference.credits, destination: BeerReference.source).font(.caption)
                        Text("This match includes historical details. Check the brewery, origin and strength against the label.").font(.footnote).foregroundStyle(.secondary)
                    }
                    Button {
                        if !abv.clean.isEmpty && abv.decimalValue == nil {
                            issue = "Check the alcohol percentage before looking for details."
                        } else if !ibu.clean.isEmpty && ibu.decimalValue == nil {
                            issue = "Check the bitterness before looking for details."
                        } else {
                            reviewingDetails = true
                        }
                    } label: {
                        Label("Suggest missing details", systemImage: "sparkles")
                    }.disabled(loading || beer.name.clean.isEmpty)
                    if beer.style.isEmpty || beer.country.isEmpty || abv.isEmpty {
                        Button { lookup = true } label: { Label("Find missing details", systemImage: "magnifyingglass") }
                    }
                    #if os(iOS)
                    Button { readingLabel = true; camera = true } label: {
                        Label("Read label details", systemImage: "text.viewfinder")
                    }.disabled(loading)
                    if loading && readingLabel { ProgressView("Reading on this iPhone…") }
                    #endif
                } footer: {
                    if existing && !beer.tastings.contains(where: { $0.id == entry.id }) && includeTasting {
                        Text("Already in your library · Last score \(beer.rating, specifier: "%.1f")/10")
                    } else if beer.country.isEmpty { Text("Choose the beer’s country of origin to include it on your map.") }
                }
                if includeTasting {
                    rating
                    photoInput
                    tastingDetails
                }
                details
                if !matches.isEmpty && !existing { Text("Possible duplicate. You’ll be able to review it before saving.").foregroundStyle(.secondary) }
            }
            #if os(macOS)
            .formStyle(.grouped).frame(minWidth: 420, minHeight: 550)
            #endif
            .navigationTitle(title)
            .task(id: beer.brewery) {
                maker = nil
                if beer.sourceCode != nil { maker = BeerReference.shared.brewerySuggestion(for: beer) }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { if !existing && !matches.isEmpty { duplicate = true } else { commit() } }
                        .disabled(loading || beer.name.clean.isEmpty)
                }
            }
            .confirmationDialog("Already in your library?", isPresented: $duplicate, titleVisibility: .visible) {
                ForEach(matches) { b in Button("Add tasting to \(b.name) · \(b.brewery)") { commit(merge: b) } }
                Button("Save as a separate beer") { commit() }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Check your entry", isPresented: Binding(get: { issue != nil }, set: { if !$0 { issue = nil } })) {
                Button("OK") { issue = nil }
            } message: { Text(issue ?? "") }
            .sheet(isPresented: $reviewingDetails) {
                SuggestionReview(draft: draft, labelLines: labelName == beer.name.key ? labelLines : [],
                                 photo: entry.photo ?? beer.picture) { choices in
                    var edited = draft
                    for choice in choices {
                        choice.apply(to: &edited)
                    }
                    if abv.clean.isEmpty, let value = edited.abv { abv = String(value) }
                    if ibu.clean.isEmpty, let value = edited.ibu { ibu = String(value) }
                    beer = edited
                }
            }
            .sheet(isPresented: $lookup) {
                CatalogPicker(query: beer.name) { match in
                    labelLines = []
                    beer.enrich(from: match)
                    if abv.isEmpty, let n = match.abv { abv = String(n) }
                    if ibu.isEmpty, let n = match.ibu { ibu = String(n) }
                }
            }
            .sheet(isPresented: $placePicker) {
                PlacePicker(term: entry.place) { name, pin in entry.place = name; entry.point = pin }
            }
            .sheet(isPresented: $breweryPicker) {
                PlacePicker(term: [beer.brewery, beer.city, Geography.name(beer.country)].joined(separator: " ")) { name, pin in
                    beer.breweryPoint = pin
                    if beer.city.isEmpty && beer.brewery.isEmpty { beer.city = name }
                }
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $camera, onDismiss: processLabel) {
                CameraScreen(scan: false) { _, data in
                    if readingLabel { labelPhoto = data }
                    else if let data { apply(data) }
                }
            }
            .sheet(item: $reading) { result in
                ReviewLabel(reading: result) { details in
                    labelLines = result.lines
                    var fields = details
                    if !beer.style.isEmpty { fields.family = "" }
                    beer.fillDetails(from: fields)
                    labelName = beer.name.key
                    if abv.isEmpty, let n = details.abv { abv = String(n) }
                    if ibu.isEmpty, let n = details.ibu { ibu = String(n) }
                }
            }
            #endif
        }
    }

    #if os(iOS)
    private func processLabel() {
        guard readingLabel, let data = labelPhoto else { readingLabel = false; return }
        labelPhoto = nil
        loading = true
        Task {
            defer { loading = false; readingLabel = false }
            do { reading = try await LabelReading.read(data) }
            catch { issue = error.localizedDescription }
        }
    }
    #endif
    private var rating: some View {
        Section("Your rating") {
            VStack {
                HStack {
                    Button { entry.score -= 1 } label: { Image(systemName: "minus.circle").frame(width: 44, height: 44) }
                        .disabled(entry.score == 0).accessibilityLabel("Decrease by 0.1")
                    Spacer()
                    Text(entry.value, format: .number.precision(.fractionLength(1))).font(.largeTitle.bold()).monospacedDigit()
                    Spacer()
                    Button { entry.score += 1 } label: { Image(systemName: "plus.circle").frame(width: 44, height: 44) }
                        .disabled(entry.score == 100).accessibilityLabel("Increase by 0.1")
                }.font(.title2).buttonStyle(.borderless)
                Slider(value: Binding(get: { Double(entry.score) }, set: { entry.score = Int($0.rounded()) }),
                       in: 0...100, step: 1) { Text("Your score") } minimumValueLabel: { Text("0") } maximumValueLabel: { Text("10") }
                    .accessibilityValue(Text("\(entry.value, specifier: "%.1f") out of ten"))
            }
        }
    }

    private var photoInput: some View {
        Section {
            if loading { ProgressView() }
            if let data = entry.photo {
                CoverView(data: data, height: 180)
                Button("Remove this photo", role: .destructive) { entry.photo = nil; photo = nil }
            }
            #if os(iOS)
            Button { camera = true } label: { Label("Take photo", systemImage: "camera") }.disabled(loading)
            #endif
            PhotosPicker(selection: $photo, matching: .images) { Label("Choose from Photos", systemImage: "photo") }
                .disabled(loading)
                .onChange(of: photo) { _, item in
                    guard let item else { return }
                    loading = true
                    Task {
                        defer { loading = false }
                        do {
                            guard let data = try await item.loadTransferable(type: Data.self) else { throw Problem("Unable to load photo.") }
                            apply(data)
                        } catch { issue = error.localizedDescription }
                    }
                }
        } header: { Text("Tasting photo") }
        footer: { Text("Your new photo becomes the cover. You can switch back to the catalog image at any time if one is available.") }
    }

    private var tastingDetails: some View {
        Section("Tasting details") {
            TextField("What stood out?", text: $entry.notes, axis: .vertical).lineLimit(2...8)
            Toggle("Known date", isOn: Binding(get: { entry.date != nil }, set: { entry.date = $0 ? Date() : nil }))
            if entry.date != nil {
                DatePicker("Tasted", selection: Binding(get: { entry.date ?? Date() }, set: { entry.date = $0 }),
                           displayedComponents: [.date, .hourAndMinute])
            }
            TextField("Where did you try it?", text: Binding(get: { entry.place }, set: { entry.place = $0; entry.point = nil }))
            Button { placePicker = true } label: {
                Label(entry.point == nil ? "Find place on map" : "Change map pin", systemImage: "mappin.and.ellipse")
            }
            Picker("Serving", selection: $entry.serving) {
                Text("Unspecified").tag("")
                ForEach(["Draft","Bottle","Can","Other"], id: \.self) { Text($0).tag($0) }
            }
            Picker("Would drink again", selection: $entry.again) {
                Text("Undecided").tag(""); Text("Yes").tag("Yes"); Text("No").tag("No")
            }
        }
    }

    private var details: some View {
        Section("Beer details") {
            Button { lookup = true } label: { Label("Look up label and details", systemImage: "magnifyingglass") }
            detailField("Alcohol (%)", $abv)
            detailField("Bitterness (IBU)", $ibu)
            detailField("Beer family", $beer.family)
            detailField("Color", $beer.color)
            detailField("Brewery city", $beer.city)
            Button { breweryPicker = true } label: {
                Label(beer.breweryPoint == nil ? "Find brewery on map" : "Change brewery pin", systemImage: "map")
            }
            if beer.breweryPoint != nil { Button("Clear brewery pin") { beer.breweryPoint = nil } }
            LabeledContent("Ingredients") { TextField("Optional", text: $beer.ingredients, axis: .vertical).labelsHidden() }
            LabeledContent("Description") { TextField("Optional", text: $beer.about, axis: .vertical).labelsHidden() }
            ForEach(beer.codes, id: \.self) { Text($0).font(.caption.monospaced()) }
        }
    }
    private func detailField(_ title: String, _ value: Binding<String>) -> some View {
        LabeledContent(title) { TextField("Optional", text: value).labelsHidden().multilineTextAlignment(.trailing) }
    }
    private func apply(_ data: Data) {
        do { entry.photo = try Pictures.compressed(data) } catch { issue = error.localizedDescription }
    }
    private func commit(merge: Beer? = nil) {
        do {
            beer.name = beer.name.clean
            beer.abv = abv.decimalValue
            beer.ibu = ibu.decimalValue
            if (!abv.clean.isEmpty && beer.abv == nil) || !(0...100).contains(beer.abv ?? 0) { throw Problem("ABV must be between 0 and 100.") }
            if (!ibu.clean.isEmpty && beer.ibu == nil) || !(beer.ibu ?? 0).isFinite || (beer.ibu ?? 0) < 0 { throw Problem("Use a nonnegative number for bitterness.") }
            var value = merge ?? beer
            if merge != nil { value.enrich(from: beer) }
            if let current = library.beer(value.id), current.imageURL == value.imageURL, value.label == nil { value.label = current.label }
            if includeTasting { value.record(entry) }
            try library.save(value)
            let id = value.id
            Task { await library.loadPhoto(id) }
            dismiss()
            onSave(id)
        } catch { issue = error.localizedDescription }
    }
}

private struct OriginPicker: View {
    @Binding var selection: String
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    var body: some View {
        let results = Geography.matching(query)
        List {
            if query.clean.isEmpty { option("") }
            ForEach(results, id: \.self) { code in option(code) }
        }
        .overlay { if results.isEmpty { ContentUnavailableView.search(text: query) } }
        .navigationTitle("Origin")
        #if os(iOS)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Country or code")
        #else
        .searchable(text: $query, prompt: "Country or code")
        #endif
    }
    private func option(_ code: String) -> some View {
        Button {
            selection = code
            dismiss()
        } label: {
            HStack {
                Text(code.isEmpty ? "Unknown" : Geography.name(code)).foregroundStyle(.primary)
                Spacer()
                if selection == code { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
            }.frame(minHeight: 36).contentShape(Rectangle())
        }.buttonStyle(.plain)
        .accessibilityAddTraits(selection == code ? .isSelected : [])
    }
}

struct PlacePicker: View {
    @Environment(\.dismiss) var dismiss
    @State var term: String
    @State private var locations: [MKMapItem] = []
    @State private var message = ""
    var picked: (String, Pin) -> Void
    var body: some View {
        NavigationStack {
            List {
                TextField("Place, city or address", text: $term).onSubmit(find)
                Button("Search Apple Maps", action: find).disabled(term.clean.isEmpty)
                if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
                ForEach(locations.indices, id: \.self) { i in
                    let item = locations[i]
                    Button {
                        let c = item.placemark.coordinate
                        let label = [item.name, item.placemark.locality, item.placemark.country]
                            .compactMap { $0 }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
                        picked(label.joined(separator: ", "), Pin(latitude: c.latitude, longitude: c.longitude))
                        dismiss()
                    } label: {
                        VStack(alignment: .leading) {
                            Text(item.name ?? term)
                            Text(item.placemark.title ?? "").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            #if os(macOS)
            .frame(minWidth: 380, minHeight: 400)
            #endif
            .navigationTitle("Choose a place").toolbar { Button("Cancel") { dismiss() } }
        }
    }
    private func find() {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = term
        message = "Searching…"
        Task {
            do {
                locations = try await MKLocalSearch(request: request).start().mapItems
                message = locations.isEmpty ? "No matches" : ""
            } catch { message = error.localizedDescription }
        }
    }
}
