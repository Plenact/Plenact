// -------------------------------------------------------------------------------------------------
// @file       MetadataEditor.swift
// @brief      Card and Note metadata editing
// @details    Connects custom fields and keyword entry with optional creation-place capture
//
// -------------------------------------------------------------------------------------------------

import SwiftUI
import CoreLocation
import MapKit

///
/// Metadata editor
///
/// @section    Purpose
///     Edit supplementary fields separately from the visible item description
///
struct MetadataEditor: View {
    ///
    /// Scope for MetadataEditor
    ///
    /// @section    Purpose
    ///     Limit editing to the requested group of fields
    ///
    enum Scope: String {
        case combined = "Keywords & Metadata"
        case keywords = "Keywords"
        case metadata = "Metadata"

        ///
        /// @fcn        MetadataEditor.Scope.result(draft:entry:existing:)
        /// @brief      Resolve result for Scope
        /// @details    Uses `CardMetadata.unique`, `entry.components` and `draft.fields.filter`
        ///
        /// @param[in]  draft     Draft (CardMetadata)
        /// @param[in]  entry     Entry (String)
        /// @param[in]  existing  Existing (CardMetadata?)
        ///
        /// @return     (CardMetadata?) result when available
        ///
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

    ///
    /// @fcn        MetadataEditor.init(existing:editable:itemTitle:scope:save:)
    /// @brief      Initialize MetadataEditor
    /// @details    Sets `scope`, `itemTitle`, `editable` and `save` during construction
    ///
    /// @param[in]  existing   Existing (CardMetadata?)
    /// @param[in]  editable   Editable (Bool)
    /// @param[in]  itemTitle  Item title (String?)
    /// @param[in]  scope      Scope (Scope)
    /// @param[in]  save       Callback for save
    ///
    /// @return     (MetadataEditor) Initialized instance
    ///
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


    ///
    /// @fcn        MetadataEditor.result
    /// @brief      Resolve result for MetadataEditor
    /// @details    Returns `scope.result(draft: draft, entry: entry, existing: existing)`
    ///
    /// @return     (CardMetadata?) result when available
    ///
    private var result: CardMetadata? {
        scope.result(draft: draft, entry: entry, existing: existing)
    }

    ///
    /// @fcn        MetadataEditor.keywordsSection
    /// @brief      Present keywords section in MetadataEditor
    /// @details    Includes “Leave out double quotes.”, “Starbucks, mentorship, coffee” and “No
    ///             keywords” in the rendered content
    ///
    /// @return     (some View) keywords section view
    ///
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

    ///
    /// @fcn        MetadataEditor.metadataSections
    /// @brief      Present metadata sections in MetadataEditor
    /// @details    Includes “Name”, “Value” and “Add field” in the rendered content
    ///
    /// @return     (some View) metadata sections view
    ///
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

    ///
    /// @fcn        MetadataEditor.body
    /// @brief      Build the metadata editor interface
    /// @details    Includes “Save”, “Keyword” and “Cancel” in the rendered content
    ///
    /// @return     (some View) metadata editor content
    ///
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

///
/// Creation precision
///
/// @section    Purpose
///     Control how much location detail is retained at creation
///
enum CreationPrecision: String, CaseIterable {
    case off = "Off", city = "City only", approximate = "Approximate", precise = "Precise"
    static let key = "Plenact.Metadata.CreationPrecision"
    static let editor = "Plenact.Metadata.ShowInNew"

    ///
    /// @fcn        CreationPrecision.coordinates(_:)
    /// @brief      Resolve coordinates for CreationPrecision
    /// @details    Requires `self == .approximate || self == .precise` before continuing
    ///
    /// @param[in]  coordinate  Coordinate (CLLocationCoordinate2D)
    ///
    /// @return     (String?) coordinates when available
    ///
    func coordinates(_ coordinate: CLLocationCoordinate2D) -> String? {
        guard self == .approximate || self == .precise else { return nil }
        return String(format: self == .approximate ? "%.2f, %.2f" : "%.5f, %.5f",
                      locale: Locale(identifier: "en_US_POSIX"), coordinate.latitude, coordinate.longitude)
    }


    ///
    /// @fcn        CreationPrecision.legacyCity(_:)
    /// @brief      Resolve legacy city for CreationPrecision
    /// @details    Returns `try? await
    ///             CLGeocoder().reverseGeocodeLocation(location).first?.locality`
    ///
    /// @param[in]  location  Location (CLLocation)
    ///
    /// @return     (String?) legacy city when available
    ///
    @available(iOS, introduced: 17, obsoleted: 26)
    private func legacyCity(_ location: CLLocation) async -> String? {
        try? await CLGeocoder().reverseGeocodeLocation(location).first?.locality
    }


    ///
    /// @fcn        CreationPrecision.resolve(_:)
    /// @brief      Apply the selected creation-location precision
    /// @details    Requires `self != .off` before continuing
    ///
    /// @param[in]  coordinate  Coordinate (CLLocationCoordinate2D)
    ///
    /// @return     (String?) resolve when available
    ///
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
    ///
    /// @fcn        String.nilIfBlankPlace
    /// @brief      Resolve nil if blank place for String
    /// @details    Returns `isEmpty ? nil : self`
    ///
    /// @return     (String?) nil if blank place when available
    ///
    var nilIfBlankPlace: String? { isEmpty ? nil : self }
}

///
/// Only created when enabled. A single foreground fix, never a prerequisite for saving.
///
/// @section    Purpose
///     Offer optional metadata entry while composing an item
///
struct CaptureMetadataControl: View {
    let value: CardMetadata?
    let save: (CardMetadata?) -> Bool
    @AppStorage(CreationPrecision.editor) private var enabled = false
    @AppStorage(CreationPrecision.key) private var precision = CreationPrecision.off
    @State private var editing = false

    ///
    /// @fcn        CaptureMetadataControl.body
    /// @brief      Build the capture metadata control interface
    /// @details    Includes “Keywords & Metadata” and “Cancel” in the rendered content
    ///
    /// @return     (some View) capture metadata control content
    ///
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

///
/// Capture place reader
///
/// @section    Purpose
///     Read the creation location on request for a new item
///
struct CapturePlaceReader: View {
    let receive: (String) -> Void
    @AppStorage(CreationPrecision.key) private var precision = CreationPrecision.off
    @State private var requested = false
    @StateObject private var locator = CardMapLocationLocator()

    ///
    /// @fcn        CapturePlaceReader.body
    /// @brief      Build the capture place reader interface
    /// @details    Requires `!requested` before continuing
    ///
    /// @return     (some View) capture place reader content
    ///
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
