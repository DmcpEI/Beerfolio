import SwiftUI

struct SuggestionReview: View {
    @Environment(\.dismiss) private var dismiss
    let draft: Beer
    let labelLines: [String]
    let photo: Data?
    let apply: ([DetailSuggestion]) -> Void
    @State private var choices: [DetailSuggestion]?
    @State private var selected = Set<String>()
    @State private var unreadable = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("On device", systemImage: "lock.shield")
                            .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                        Text(draft.name).font(.title2.bold())
                        Text("Choose the details that match your label. You can edit them before saving.")
                            .foregroundStyle(.secondary)
                    }.padding(.vertical, 4)
                }
                if let choices {
                    if choices.isEmpty {
                        ContentUnavailableView("No suggestions", systemImage: "text.viewfinder",
                            description: Text("Check the full beer name and brewery, or try a clear photo of the back label."))
                    }
                    ForEach(DetailSuggestion.Field.allCases, id: \.self) { field in
                        let options = choices.filter { $0.field == field }
                        if !options.isEmpty {
                            Section {
                                ForEach(options) { option in
                                    row(option, options: options)
                                }
                            } header: {
                                Text(field.rawValue + (options.count > 1 ? " · Choose one" : ""))
                            }
                        }
                    }
                    Section {
                        if unreadable { Text("Couldn’t read this photo. Try a closer picture in good light.") }
                        if !BeerReference.shared.available || MatchModel.bundled == nil {
                            Text("Archive matching is unavailable in this build. You can still use the name and label.")
                        } else if choices.contains(where: { $0.archiveID != nil }) {
                            Text("Historical records can differ from today’s recipe or the country on your bottle.")
                            Link(BeerReference.credits, destination: BeerReference.source)
                        }
                    }.font(.footnote).foregroundStyle(.secondary)
                } else {
                    ProgressView("Checking local sources…")
                }
            }
            .navigationTitle("Suggestions")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(selected.isEmpty ? "Apply" : "Apply \(selected.count)") {
                        apply((choices ?? []).filter { selected.contains($0.id) })
                        dismiss()
                    }.disabled(selected.isEmpty)
                }
            }
            .task {
                var lines = labelLines
                #if os(iOS)
                if lines.isEmpty, let photo {
                    do { lines = try await LabelReading.read(photo).lines }
                    catch { unreadable = true }
                }
                #endif
                guard !Task.isCancelled else { return }
                let results = await Self.evaluate(draft, lines)
                if !Task.isCancelled { choices = results }
            }
        }
    }

    private nonisolated static func evaluate(_ draft: Beer, _ lines: [String]) async -> [DetailSuggestion] {
        Suggestions.review(draft, lines: lines)
    }

    private func row(_ option: DetailSuggestion, options: [DetailSuggestion]) -> some View {
        let checked = selected.contains(option.id)
        return Button {
            selected.subtract(options.map(\.id))
            if !checked { selected.insert(option.id) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .font(.title2).foregroundStyle(checked ? Color.accentColor : .secondary)
                VStack(alignment: .leading, spacing: 4) {
                    Text(option.display).font(.headline)
                    Text(option.evidence).font(.subheadline).foregroundStyle(.secondary)
                }.multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel("\(option.field.rawValue), \(option.display), \(option.evidence)")
            .accessibilityAddTraits(checked ? .isSelected : [])
    }
}
