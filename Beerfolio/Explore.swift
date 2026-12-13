import SwiftUI
import MapKit
import Charts

struct Atlas: View {
    @EnvironmentObject var library: Library
    @Environment(\.colorScheme) var scheme
    @State private var mode = 0
    @State private var selected: String?
    @State private var camera = MapCameraPosition.rect(.world)
    var body: some View {
        let groups = PlaceGroup.groups(library.beers, tasted: mode == 1, breweries: mode == 2)
        List {
            Picker("Map view", selection: $mode) {
                Text("Origin").tag(0)
                Text("Tasted").tag(1)
                Text("Breweries").tag(2)
            }.pickerStyle(.segmented)
                .onChange(of: mode) { _, _ in selected = nil; camera = .rect(.world) }
            Map(position: $camera) {
                ForEach(groups) { group in
                    if let p = group.pin {
                        Annotation(group.name, coordinate: CLLocationCoordinate2D(latitude: p.latitude, longitude: p.longitude)) {
                            Button { selected = group.id } label: {
                                Text("\(group.beers.count)").font(.headline).monospacedDigit()
                                    .frame(minWidth: 34, minHeight: 34)
                                    .background(Color.accentColor, in: Circle())
                                    .foregroundStyle(scheme == .dark ? Color.black : Color.white)
                                    .overlay(Circle().stroke(.background, lineWidth: 2))
                                    .frame(minWidth: 44, minHeight: 44)
                            }.buttonStyle(.plain)
                                .accessibilityLabel("\(group.name), \(CountText.beers(group.beers.count))")
                        }
                    }
                }
            }.mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
                .frame(height: 310).clipShape(RoundedRectangle(cornerRadius: 18))
                .listRowSeparator(.hidden)
            if groups.isEmpty {
                Text(mode == 0 ? "Choose an origin in Edit beer to put it on the map." :
                    mode == 1 ? "Add a place when recording a tasting. Choose Find place on map to add a pin." :
                    "Choose Find brewery on map when editing a beer to add a pin.")
                    .foregroundStyle(.secondary)
            } else {
                Section(mode == 0 ? "Countries" : mode == 1 ? "Tasting places" : "Breweries") {
                    ForEach(groups) { group in
                        Button { selected = group.id } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(group.name).font(.headline)
                                    Text("\(CountText.beers(group.beers.count))\(group.pin == nil ? " · No pin" : "")")
                                        .foregroundStyle(.secondary).font(.caption)
                                }
                                Spacer()
                                Score(value: group.beers.mean)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }
        }.listStyle(.plain)
            .navigationTitle("Beer map")
            .toolbar {
                Button { camera = .rect(.world) } label: { Label("Show world", systemImage: "globe") }
            }
            .navigationDestination(isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } })) {
                if let group = groups.first(where: { $0.id == selected }) {
                    List {
                        Text("\(CountText.beers(group.beers.count)) · \(group.beers.mean, specifier: "%.1f") average")
                            .foregroundStyle(.secondary)
                        ForEach(group.beers.ranked) { b in NavigationLink(value: b.id) { BeerRow(beer: b) } }
                    }.navigationTitle(group.name).listStyle(.plain)
                }
            }
    }
}

struct Statistics: View {
    @EnvironmentObject private var library: Library
    var body: some View {
        let beers = library.beers
        let entries = beers.flatMap(\.tastings)
        let groups = PlaceGroup.groups(beers, tasted: false)
        let styles = Dictionary(grouping: beers.filter { !$0.style.isEmpty }, by: \.style)
        let dated = entries.compactMap(\.date)
        let months = Dictionary(grouping: dated) { Calendar.current.dateInterval(of: .month, for: $0)?.start ?? $0 }
        Group {
            if beers.isEmpty {
                ContentUnavailableView("Your statistics", systemImage: "chart.bar", description: Text("Add your first beer to see your scores and favorite styles."))
            } else {
                List {
                    Section {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 20) {
                            number("Beers", "\(beers.count)")
                            number("Tastings", "\(entries.count)")
                            number("Average", beers.mean.formatted(.number.precision(.fractionLength(1))))
                            number("Countries", "\(groups.count)")
                            number("Breweries", "\(Set(beers.map { $0.brewery.key }.filter { !$0.isEmpty }).count)")
                            number("Styles", "\(styles.count)")
                        }.padding(.vertical, 8)
                    }
                    Section("Latest rating per beer") {
                        Chart(0...10, id: \.self) { score in
                            BarMark(x: .value("Score", String(score)),
                                    y: .value("Beers", beers.filter { Int($0.rating) == score }.count))
                                .cornerRadius(4)
                        }.frame(height: 155)
                        Text("Scores are grouped by their whole number.").font(.caption).foregroundStyle(.secondary)
                    }
                    Section("Top rated") {
                        ForEach(beers.ranked.prefix(5)) { b in NavigationLink(value: b.id) { BeerRow(beer: b) } }
                    }
                    if !styles.isEmpty {
                        Section("Styles") {
                            ForEach(styles.keys.sorted { styles[$0]!.count > styles[$1]!.count }, id: \.self) { key in
                                HStack {
                                    Text(key); Spacer()
                                    Text("\(styles[key]!.count)").foregroundStyle(.secondary)
                                    Score(value: styles[key]!.mean)
                                }
                            }
                        }
                    }
                    if !months.isEmpty {
                        Section("Tastings by month") {
                            Chart(months.keys.sorted(), id: \.self) { month in
                                BarMark(x: .value("Month", month, unit: .month), y: .value("Tastings", months[month]!.count))
                            }.frame(height: 150)
                            if dated.count < entries.count { Text("Undated tastings are excluded.").font(.caption) }
                        }
                    }
                }
            }
        }.navigationTitle("Statistics")
    }
    private func number(_ label: String, _ value: String) -> some View {
        VStack {
            Text(value).font(.title2.bold()).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }
}
