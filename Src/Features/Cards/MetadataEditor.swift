import SwiftUI
import CoreLocation
import MapKit

struct MetadataEditor: View {
    enum Scope: String {
        case combined = "Keywords & Metadata"
        case keywords = "Keywords"
        case metadata = "Metadata"

        func result(draft: CardMetadata, entry: String, existing: CardMetadata?) -> CardMetadata? {
            var value = draft
            if self == .metadata {
                value.keywords = existing?.keywords ?? []
            } else {
                value.keywords = CardMetadata.unique(draft.keywords + entry.components(separatedBy: CharacterSet(charactersIn: ",\n")))
            }
            if self == .keywords {
                value.fields = existing?.fields ?? []
                value.creationPlace = existing?.creationPlace
            } else {
                value.fields = draft.fields.filter { !$0.name.isEmpty || !$0.value.isEmpty }
            }
            return value.nonempty
        }
    }

    let scope: Scope
    @State private var existing: CardMetadata?
    let latest: CardMetadata?
    let itemTitle: String?
    let editable: Bool
    let save: (CardMetadata?) -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var draft: CardMetadata
    @State private var entry = ""
    @State private var failed = false
    @State private var renaming = false
    @State private var original = ""
    @State private var replacement = ""

    init(existing: CardMetadata?, editable: Bool, itemTitle: String? = nil, scope: Scope = .combined,
         save: @escaping (CardMetadata?) -> Bool) {
        self.scope = scope
        _existing = State(initialValue: existing)
        latest = existing
        self.itemTitle = itemTitle
        self.editable = editable
        self.save = save
        _draft = State(initialValue: existing ?? CardMetadata())
    }

    private var result: CardMetadata? {
        scope.result(draft: draft, entry: entry, existing: existing)
    }

    private var keywordsSection: some View {
        Section {
            ForEach(draft.keywords, id: \.self) { word in
                HStack {
                    if editable {
                        Button {
                            original = word
                            replacement = word
                            renaming = true
                        } label: {
                            Text(word).foregroundStyle(.primary).frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }.buttonStyle(.borderless).accessibilityHint("Rename this keyword on this item")
                    } else { Text(word) }
                    Spacer()
                    if editable {
                        Button("Remove \(word)", systemImage: "minus.circle") { draft.keywords.removeAll { $0 == word } }
                            .labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                }
            }
            if editable {
                if entry.contains("\"") { Text("Leave out double quotes.").font(.caption).foregroundStyle(.secondary) }
                TextField("Starbucks, mentorship, coffee", text: $entry)
                    .textInputAutocapitalization(.never).submitLabel(.done)
                    .onSubmit { guard !entry.contains("\"") else { return }; draft.keywords = result?.keywords ?? []; entry = "" }
            } else if draft.keywords.isEmpty { Text("No keywords").foregroundStyle(.secondary) }
        } header: { Text("Keywords") } footer: {
            Text(editable ? "Separate keywords with commas. Tap a keyword to rename it on this item." :
                "Editing is unavailable for this item.")
        }
    }

    @ViewBuilder
    private var metadataSections: some View {
        Section {
            ForEach($draft.fields) { $field in
                VStack(alignment: .leading) {
                    TextField("Name", text: $field.name).font(.subheadline.bold())
                    TextField("Value", text: $field.value, axis: .vertical)
                }.disabled(!editable).deleteDisabled(!editable)
            }.onDelete { if editable { draft.fields.remove(atOffsets: $0) } }
            if editable {
                Button("Add field", systemImage: "plus") { draft.fields.append(.init()) }
            }
        } header: { Text("Custom fields") } footer: {
            Text("For example, use Project for the name and Plenact for the value. Both are searchable.")
        }
        if let place = draft.creationPlace {
            Section("Creation location") {
                Text(place)
                if editable { Button("Remove location", role: .destructive) { draft.creationPlace = nil } }
            }
        }
    }

    var body: some View {
        Form {
            if let itemTitle {
                Section { Text(itemTitle).font(.headline) } header: { Text(editable ? "Editing" : "Viewing") }
            }
            if scope != .metadata { keywordsSection }
            if scope != .keywords { metadataSections }
            Section { Text("Changes are included in this item’s edit history and exported data.").font(.footnote).foregroundStyle(.secondary) }
        }
        .navigationTitle(scope.rawValue).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if editable {
                Button("Save") {
                    var changes = result
                    if existing?.creationPlace == nil, let place = latest?.creationPlace {
                        changes = changes ?? latest
                        changes?.creationPlace = place
                    }
                    if save(changes) { dismiss() } else { failed = true }
                }.disabled(result == existing || result?.valid == false || entry.contains("\""))
            }
        }
        .alert("Rename keyword", isPresented: $renaming) {
            TextField("Keyword", text: $replacement)
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                draft.keywords = CardMetadata.unique(draft.keywords.map { $0 == original ? replacement : $0 })
            }.disabled(CardMetadata.key(replacement).isEmpty || replacement.contains(",") || replacement.contains("\""))
        } message: { Text("Only this item will change.") }
        .alert("Couldn’t save changes", isPresented: $failed) { Button("OK") {} }
    }
}

enum CreationPrecision: String, CaseIterable {
    case off = "Off", city = "City only", approximate = "Approximate", precise = "Precise"
    static let key = "Plenact.Metadata.CreationPrecision"
    static let editor = "Plenact.Metadata.ShowInNew"

    func coordinates(_ coordinate: CLLocationCoordinate2D) -> String? {
        guard self == .approximate || self == .precise else { return nil }
        return String(format: self == .approximate ? "%.2f, %.2f" : "%.5f, %.5f",
                      locale: Locale(identifier: "en_US_POSIX"), coordinate.latitude, coordinate.longitude)
    }

    @available(iOS, introduced: 17, obsoleted: 26)
    private func legacyCity(_ location: CLLocation) async -> String? {
        try? await CLGeocoder().reverseGeocodeLocation(location).first?.locality
    }

    func resolve(_ coordinate: CLLocationCoordinate2D) async -> String? {
        guard self != .off else { return nil }
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let city: String?
        if #available(iOS 26, *) {
            city = try? await MKReverseGeocodingRequest(location: location)?.mapItems.first?.addressRepresentations?.cityName
        } else { city = await legacyCity(location) }
        return [city, coordinates(coordinate)].compactMap { $0 }.joined(separator: " ").nilIfBlankPlace
    }
}

private extension String {
    var nilIfBlankPlace: String? { isEmpty ? nil : self }
}

/// Only created when enabled. A single foreground fix, never a prerequisite for saving.
struct CaptureMetadataControl: View {
    let value: CardMetadata?
    let save: (CardMetadata?) -> Bool
    @AppStorage(CreationPrecision.editor) private var enabled = false
    @AppStorage(CreationPrecision.key) private var precision = CreationPrecision.off
    @State private var editing = false
    var body: some View {
        if enabled || precision != .off || value != nil {
            Button { editing = true } label: {
                Label("Keywords & Metadata", systemImage: "number")
            }.sheet(isPresented: $editing) {
                NavigationStack {
                    MetadataEditor(existing: value, editable: true, save: save)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { editing = false } } }
                }
            }
        }
    }
}

struct CapturePlaceReader: View {
    let receive: (String) -> Void
    @AppStorage(CreationPrecision.key) private var precision = CreationPrecision.off
    @State private var requested = false
    @StateObject private var locator = CardMapLocationLocator()
    var body: some View {
        if precision != .off {
            Color.clear.frame(width: 0, height: 0)
                .onAppear {
                    guard !requested else { return }
                    requested = true
                    locator.find()
                }
                .task(id: locator.coordinate) {
                    guard let result = locator.coordinate else { return }
                    let policy = precision
                    guard let resolved = await policy.resolve(result.coordinate),
                          !Task.isCancelled, policy == precision else { return }
                    receive(resolved)
                }
                .onDisappear { locator.cancel() }
        }
    }
}
