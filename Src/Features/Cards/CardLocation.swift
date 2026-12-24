// -------------------------------------------------------------------------------------------------
// @file       CardLocation.swift
// @brief      Optional Card locations and app-wide map-provider selection
// @details    Stores a place name or address without geocoding, opens a place search in the chosen
//             maps provider, and keeps location edits in a checked Save/Cancel draft. Optional
//             Apple Maps search fills that draft without committing the Card
//
// -------------------------------------------------------------------------------------------------
import SwiftUI


///
/// Selects the maps provider used by every saved Card location
///
/// @section    Purpose
///     Uses official HTTPS place-search links so Maps owns place resolution and subsequent actions.
///     Google links open its app when available and its website otherwise; no API key is required
///
enum PreferredMapsApp: String, Codable, CaseIterable, Identifiable, Sendable
{
    case apple, google

    ///
    /// @fcn        PreferredMapsApp.id
    /// @brief      Identify PreferredMapsApp values
    /// @details    Returns `rawValue`
    ///
    /// @return     (String) id
    ///
    var id: String      /* Record or view identity */
    {
        rawValue
    }


    ///
    /// @fcn        PreferredMapsApp.title
    /// @brief      Resolve title for PreferredMapsApp
    /// @details    Distinguishes Apple Maps from Google Maps
    ///
    /// @return     (String) title
    ///
    var title: String           /* User-facing title */
    {
        self == .apple ? "Apple Maps" : "Google Maps"
    }



    ///
    /// @fcn        PreferredMapsApp.placeURL(for:)
    /// @brief      Build a provider-controlled place-search link for a saved location
    /// @details    Treats all entered text as one encoded query, including punctuation and Unicode.
    ///             Never requests directions or navigation and returns nil for an empty location
    ///
    /// @param[in]  location  Optional user-entered place name or address
    ///
    /// @return     (URL?) official provider URL containing the normalized location query
    ///
    func placeURL(for location: String?) -> URL?
    {
        guard let query = CardLocation.normalized(location) else
        {
            return nil
        }

        var components = URLComponents()        /* Parsed value components */

        components.scheme = "https"
        components.host = self == .apple ? "maps.apple.com" : "www.google.com"
        components.path = self == .apple ? "/" : "/maps/search/"
        components.queryItems = self == .apple
        ? [URLQueryItem(name: "q", value: query)]
        : [URLQueryItem(name: "api", value: "1"), URLQueryItem(name: "query", value: query)]
        // Preserve literal plus signs when a provider decodes form-style query parameters
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of:
            "+", with:
            "%2B"
        )

        return components.url
    }
}



///
/// Normalizes optional place text without imposing an address format
///
/// @section    Purpose
///     Accepts place names and addresses, trims accidental outer whitespace, and treats empty text
///     as removal. Cards created before location support continue to have no location
///
enum CardLocation
{
    ///
    /// @fcn        CardLocation.normalized(_:)
    /// @brief      Convert a location draft into optional persisted place text
    /// @details    Preserves internal punctuation and line breaks while discarding empty drafts
    ///
    /// @param[in]  value  Optional unnormalized place text
    ///
    /// @return     (String?) trimmed location, or nil when absent or blank
    ///
    static func normalized(_ value: String?) -> String?
    {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else
        {
            return nil
        }

        return trimmed
    }


    ///
    /// @fcn        CardLocation.display(_:)
    /// @brief      Shorten display labels only. Keep the original query for Maps, editing and
    ///             storage
    /// @details    Uses `value.range` and `address.split`
    ///
    /// @param[in]  value  Input value
    ///
    /// @return     (String) display
    ///
    static func display(_ value: String) -> String
    {
        guard let suffix = value.range(of: #"[,\r\n]\s*United States\s*$"#,
                                       options: [.regularExpression, .caseInsensitive]),
              let address = normalized(String(value[..<suffix.lowerBound])) else { return value }

        // Maps sometimes supplies the numbered street as both the name and first address line.
        let parts = address.split(separator: ",", maxSplits: 2, omittingEmptySubsequences: false)
        if parts.count == 3, parts[0].first?.isNumber == true,
           String(parts[0]).caseInsensitiveCompare(parts[1].trimmingCharacters(in: .whitespaces)) == .orderedSame
        {
            return String(address[parts[1].startIndex...]).trimmingCharacters(in: .whitespaces)
        }
        return address
    }
}



///
/// Displays a tappable location independently of its editing control
///
/// @section    Purpose
///     Reads the current app-wide maps preference at display time. Locked and read-only Cards
///     retain their location link while hiding editing controls
///
struct CardLocationRow: View
{
    let location: String?               /* Resolved place metadata */
    var optionCount = 1
    var canEdit            = false      /* Edit availability       */
    var onEdit: () -> Void =            /* Edit callback           */
    {
    }

    @AppStorage(PlanPreferencesStore.key) private var preferencesData =                 /* Preferences data */
        Data()
    @AppStorage(LocalProfileStore.storageKey) private var profileData = Data()          /* Profile data     */


    ///
    /// @fcn        CardLocationRow.body
    /// @brief      Render a saved place link or an Add location affordance
    /// @details    Keeps the link and pencil as separate accessible actions and supports multiline
    ///             addresses without changing the stored Card when a place is opened
    ///
    /// @return     (some View) an optional metadata row with provider-aware place navigation
    ///
    var body: some View         /* Card Location layout */
    {
        let maps = PlanPreferencesStore.resolved(                                               /* Preferred maps provider */
            preferencesData: preferencesData, profileData: profileData).preferredMapsApp

        if let location = CardLocation.normalized(location), let url = maps.placeURL(for: location)
        {
            let label = CardLocation.display(location)
            HStack(spacing: 10)
            {
                Image(systemName: "mappin.and.ellipse")
                .frame(width: 22)
                .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 3)
                {
                    Text(optionCount > 1 ? "Location · \(optionCount) options" : "Location")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    if optionCount > 1 && canEdit
                    {
                        Button(action: onEdit) { Text(label).lineLimit(3) }
                            .buttonStyle(.plain).foregroundStyle(.blue)
                            .accessibilityLabel("Choose location, active: " + label)
                            .accessibilityIdentifier("card.location.choose")
                    }
                    else
                    {
                        Link(label, destination: url)
                        .lineLimit(3)
                        .accessibilityHint("Opens in \(maps.title)")
                        .accessibilityIdentifier("card.location.open")
                    }
                }

                Spacer(minLength: 0)
                if optionCount > 1, canEdit
                {
                    Link(destination: url)
                    {
                        Image(systemName: "map").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Open active location in " + maps.title)
                }
                if canEdit
                {
                    Button(action: onEdit)
                    {
                        Image(systemName: "pencil")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Edit location")
                    .accessibilityIdentifier("card.location.edit")
                }
            }
            .frame(minHeight: 44)
        }

        else if canEdit
        {
            Button(action: onEdit)
            {
                Label("Add location", systemImage: "mappin.and.ellipse")
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("card.location.add")
        }
    }
}



///
/// Edits a place name or address as a checked local draft
///
/// @section    Purpose
///     Saves only after explicit confirmation, supports removing an existing location, and retains
///     the draft when the owning Card cannot accept an update
///
struct CardLocationEditorSheet: View
{
    let onSave: (String?) -> Bool                       /* Persist the edited value       */
    private let hasLocation: Bool                       /* Location availability          */
    @State private var text: String                     /* Text being processed           */
    @State private var saveFailed = false               /* Save failed                    */
    @Environment(\.dismiss) private var dismiss         /* Close the current presentation */


    ///
    /// @fcn        CardLocationEditorSheet.init(location:onSave:)
    /// @brief      Initialize a location draft from the current Card value
    /// @details    Keeps editing local until Save or Remove is explicitly accepted by the owner
    ///
    /// @param[in]  location  Existing optional place text
    /// @param[in]  onSave    Callback accepting or rejecting the submitted location
    ///
    /// @return     (CardLocationEditorSheet) initialized location editor
    ///
    init(location: String?, onSave: @escaping (String?) -> Bool)
    {
        self.onSave = onSave
        self.hasLocation = CardLocation.normalized(location) != nil
        self._text = State(initialValue: location ?? "")
    }


    ///
    /// @fcn        CardLocationEditorSheet.save(_:)
    /// @brief      Submit a normalized draft and dismiss only after acceptance
    /// @details    A rejected update retains the text and explains that the Card was not changed
    ///
    /// @param[in]  value  Place text to retain, or nil to remove the location
    ///
    /// @return     (Void) dismisses the accepted draft or presents failure feedback
    ///
    private func save(_ value: String?)
    {
        if onSave(CardLocation.normalized(value))
        {
            dismiss()
        }

        else
        {
            saveFailed = true
        }
    }


    ///
    /// @fcn        CardLocationEditorSheet.body
    /// @brief      Present the optional place field with Save, Cancel, and Remove actions
    /// @details    Accepts manual text or an Apple Maps place selection without device-location
    ///             permission. Map selection fills this draft; Save remains the content boundary
    ///
    /// @return     (some View) native form for editing the Card's location
    ///
    var body: some View         /* Card Location Editor layout */
    {
        NavigationStack
        {
            Form
            {
                Section("Place or address")
                {
                    TextField("Enter a place or address", text: $text, axis: .vertical)
                    .lineLimit(2 ... 5)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("card.location.field")

                    NavigationLink
                    {
                        CardLocationSearchView(query: text)
                        {
                            text = $0
                        }
                        .presentationDetents([.large])
                    }
                    label:
                    {
                        Label("Find on map", systemImage: "map")
                    }
                    .accessibilityIdentifier("card.location.findOnMap")
                }

                if hasLocation
                {
                    Button("Remove location", role: .destructive)
                    {
                        save(nil)
                    }
                }
            }
            .navigationTitle("Location")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button("Cancel")
                    {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Save")
                    {
                        save(text)
                    }
                }
            }
            .alert("Couldn’t save location", isPresented: $saveFailed)
            {
                Button("OK", role: .cancel)
                {
                }
            }

            message:
            {
                Text("This Card could not be updated. It may have been locked or removed")
            }
        }
    }
}



///
/// Edits the shared maps preference within either settings draft
///
/// @section    Purpose
///     Keeps provider selection consistent between Account settings and Plan settings, using their
///     existing Save and Cancel behavior rather than changing a preference on selection
///
struct MapsAppSettingsSection: View
{
    @Binding var selection: PreferredMapsApp    /* Current selection state */


    ///
    /// @fcn        MapsAppSettingsSection.body
    /// @brief      Offer Apple Maps and Google Maps as the app-wide place-link provider
    /// @details    Apple Maps is the default; the selected provider owns all subsequent map actions
    ///
    /// @return     (some View) a settings section bound to the surrounding preference draft
    ///
    var body: some View         /* Maps App Settings layout */
    {
        Section("Maps")
        {
            Picker("Preferred maps app", selection: $selection)
            {
                ForEach(PreferredMapsApp.allCases)
                {
                maps in
                    Text(maps.title).tag(maps)
                }
            }
        }
    }
}



///
/// Card location choices
///
/// @section    Purpose
///     One active place remains the map destination; alternatives are normalized and deduplicated
///
enum CardLocationChoices
{
    ///
    /// @fcn        CardLocationChoices.apply(active:alternatives:to:)
    /// @brief      Store a normalized active location and any distinct saved alternatives on an
    ///             item
    /// @details    Uses `CardLocation.normalized`
    ///
    /// @param[in]     active        Selected location, or nil for no location
    /// @param[in]     alternatives  Optional alternate choices
    /// @param[in,out] card          Item receiving the chosen location values
    ///
    /// @return     (Void) No return value
    ///
    static func apply(active: String?, alternatives: [String], to card: inout KanbanCard)
    {
        card.location = CardLocation.normalized(active)
        let choices = values(active: card.location, alternatives: alternatives)
        card.locationOptions = choices.count > 1 ? choices : nil
    }


    ///
    /// @fcn        CardLocationChoices.selecting(_:alternatives:)
    /// @brief      Copy an address into a location draft without retaining a mutable profile
    ///             reference
    /// @details    Uses `CardLocation.normalized`
    ///
    /// @param[in]  place         Place (SavedPlace)
    /// @param[in]  alternatives  Alternatives ([String])
    ///
    /// @return     ((active: String?, options: [String])) selecting
    ///
    static func selecting(_ place: SavedPlace, alternatives: [String]) -> (active: String?, options: [String])
    {
        let address = CardLocation.normalized(place.address)
        return (address, values(active: nil, alternatives: alternatives + [address].compactMap { $0 }))
    }


    ///
    /// @fcn        CardLocationChoices.values(active:alternatives:)
    /// @brief      Normalize and deduplicate location choices case-insensitively, placing the
    ///             active location first
    /// @details    Uses `CardLocation.normalized`, `result.contains` and `result.append`
    ///
    /// @param[in]  active        Currently selected map location, if any
    /// @param[in]  alternatives  Saved alternate location strings
    ///
    /// @return     ([String]) Normalized unique choices with the active location first
    ///
    static func values(active: String?, alternatives: [String]) -> [String]
    {
        var result: [String] = []
        for value in ([active].compactMap { $0 } + alternatives)
        {
            guard let value = CardLocation.normalized(value),
                  !result.contains(where: { $0.caseInsensitiveCompare(value) == .orderedSame })
            else { continue }
            result.append(value)
        }
        return result
    }
}

///
/// Card location options sheet
///
/// @section    Purpose
///     Edit saved location choices locally and select one active map destination through checked
///     Save
///
struct CardLocationOptionsSheet: View
{
    private let suppliedSavedPlaces: [SavedPlace]?
    @AppStorage(LocalProfileStore.storageKey) private var profileData = Data()
    @State private var showsSavedPlaces = false

    ///
    /// @fcn        CardLocationOptionsSheet.savedPlaces
    /// @brief      Resolve saved places for CardLocationOptionsSheet
    /// @details    Uses `JSONDecoder`, `decode` and `filter`
    ///
    /// @return     ([SavedPlace]) saved places
    ///
    private var savedPlaces: [SavedPlace]
    {
        (suppliedSavedPlaces ?? (try? JSONDecoder().decode(LocalProfile.self, from: profileData))?.savedPlaces ?? [])
            .filter(\.isValid)
    }
    let onSave: (String?, [String]) -> Bool
    @State private var active: String?
    @State private var options: [String]
    @State private var editing: LocationDraft?
    @State private var failed = false
    @Environment(\.dismiss) private var dismiss

    ///
    /// Location draft for CardLocationOptionsSheet
    ///
    /// @section    Purpose
    ///     Identify a nested location editor and retain the option it is replacing, if any
    ///
    private struct LocationDraft: Identifiable
    {
        let id = UUID()
        let original: String?
    }

    ///
    /// @fcn        CardLocationOptionsSheet.init(location:options:savedPlaces:onSave:)
    /// @brief      Seed an isolated location draft and retain the checked callback used by Save
    /// @details    Sets `suppliedSavedPlaces` and `onSave` during construction
    ///
    /// @param[in]  location     Initial active location string
    /// @param[in]  options      Initial saved location choices
    /// @param[in]  savedPlaces  Saved places ([SavedPlace]?)
    /// @param[in]  onSave       Checked callback; false keeps the draft open
    ///
    /// @return     (CardLocationOptionsSheet) Initialized CardLocationOptionsSheet
    ///
    init(location: String?, options: [String], savedPlaces: [SavedPlace]? = nil,
         onSave: @escaping (String?, [String]) -> Bool)
    {
        self.suppliedSavedPlaces = savedPlaces
        self.onSave = onSave
        _active = State(initialValue: CardLocation.normalized(location))
        _options = State(initialValue: CardLocationChoices.values(active: location, alternatives: options))
    }


    ///
    /// @fcn        CardLocationOptionsSheet.save
    /// @brief      Require an active choice for nonempty options and dismiss only after Save is
    ///             accepted
    /// @details    Requires `options.isEmpty || active != nil` before continuing
    ///
    /// @return     (Void) No return value
    ///
    private func save()
    {
        guard options.isEmpty || active != nil else { return }
        if onSave(active, options) { dismiss() }
        else { failed = true }
    }


    ///
    /// @fcn        CardLocationOptionsSheet.body
    /// @brief      Build the card location options sheet interface
    /// @details    Includes “Use saved place ”, “Manage saved places” and “Saved places” in the
    ///             rendered content
    ///
    /// @return     (some View) card location options sheet content
    ///
    var body: some View
    {
        NavigationStack
        {
            List
            {
                Section
                {
                    if savedPlaces.isEmpty
                    {
                        Text("Save Home, Work, or another familiar address to choose it here")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    ForEach(savedPlaces)
                    {
                        place in
                        Button
                        {
                            let choice = CardLocationChoices.selecting(place, alternatives: options)
                            active = choice.active
                            options = choice.options
                            save()
                        }
                        label:
                        {
                            HStack(spacing: 12)
                            {
                                Image(systemName: active == CardLocation.normalized(place.address)
                                    ? "checkmark.circle.fill" : "mappin.and.ellipse")
                                    .foregroundStyle(.teal)
                                VStack(alignment: .leading, spacing: 4)
                                {
                                    Text(place.name).font(.headline).foregroundStyle(Color.primary)
                                    Text(CardLocation.display(place.address)).font(.caption).foregroundStyle(Color.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Use saved place " + place.name + ", " + CardLocation.display(place.address))
                    }
                    Button("Manage saved places", systemImage: "mappin.and.ellipse")
                    { showsSavedPlaces = true }
                        .accessibilityHint("Add, edit, reorder, or remove the places saved in your profile")
                        .accessibilityIdentifier("card.locations.manageSavedPlaces")
                }
                header: { Text("Saved places") }
                footer:
                {
                    if !savedPlaces.isEmpty
                    { Text("Choosing a saved place copies its address into this item") }
                }
                Section("Choose where")
                {
                    ForEach(options, id: \.self)
                    {
                        option in
                        HStack
                        {
                            Button
                            {
                                active = option
                                save()
                            }
                            label:
                            {
                                HStack
                                {
                                    Image(systemName: option == active ? "checkmark.circle.fill" : "circle")
                                    Text(CardLocation.display(option)).foregroundStyle(.primary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Use " + CardLocation.display(option))
                            Button { editing = LocationDraft(original: option) }
                            label: { Image(systemName: "pencil").frame(width: 44, height: 44) }
                            .buttonStyle(.plain).accessibilityLabel("Edit " + CardLocation.display(option))
                        }
                    }
                    .onDelete
                    {
                        indices in
                        if indices.contains(where: { options[$0] == active }) { active = nil }
                        options.remove(atOffsets: indices)
                    }
                    Button("Add location option", systemImage: "plus")
                    {
                        editing = LocationDraft(original: nil)
                    }
                }
                if !options.isEmpty && active == nil
                {
                    Text("Choose a replacement for the location you removed")
                        .foregroundStyle(.secondary)
                }
                Text("Swipe left on an option to remove it. Only the active location is used for maps")
                    .font(.footnote).foregroundStyle(.secondary)
                if failed
                {
                    Text("The location could not be saved. Your choices are still here")
                        .foregroundStyle(.red)
                }
            }
            .navigationTitle("Locations")
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Save", action: save).disabled(!options.isEmpty && active == nil)
                }
            }
        }
        .sheet(isPresented: $showsSavedPlaces) { SavedPlacesManager() }
        .sheet(item: $editing)
        {
            draft in
            CardLocationEditorSheet(location: draft.original)
            {
                value in
                let value = CardLocation.normalized(value)
                if let original = draft.original
                {
                    options.removeAll { $0 == original }
                    if active == original { active = value }
                }
                if let value
                {
                    let wasEmpty = options.isEmpty
                    options = CardLocationChoices.values(active: nil, alternatives: options + [value])
                    if wasEmpty && active == nil { active = value }
                }
                return true
            }
        }
    }
}
