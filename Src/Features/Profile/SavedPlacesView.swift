import SwiftUI

/// Edits the parent Account draft; only its Save action publishes the profile.
struct SavedPlacesView: View
{
    @Binding var places: [SavedPlace]
    let maps: PreferredMapsApp
    let canSave: Bool
    let onSave: () -> Void
    @State private var editing: SavedPlace?

    var body: some View
    {
        List
        {
            Section
            {
                if places.isEmpty
                {
                    Label("Keep your familiar places close", systemImage: "mappin.and.ellipse").font(.headline)
                    Text("Save Home, Work, or any place you return to. Give each one a name and address")
                        .foregroundStyle(.secondary)
                }
                ForEach(places)
                {
                    place in
                    HStack(spacing: 12)
                    {
                        Button { editing = place } label:
                        {
                            VStack(alignment: .leading, spacing: 5)
                            {
                                Text(place.name).font(.headline).foregroundStyle(Color.primary)
                                Text(place.address).font(.subheadline).foregroundStyle(Color.secondary)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityLabel("Edit " + place.name)
                        if let url = maps.placeURL(for: place.address)
                        {
                            Link(destination: url) { Image(systemName: "map").frame(width: 44, height: 44) }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Open " + place.name + " in " + maps.title)
                        }
                    }
                }
                .onDelete { places.remove(atOffsets: $0) }
                .onMove { places.move(fromOffsets: $0, toOffset: $1) }
                Button("Add saved place", systemImage: "plus")
                { editing = SavedPlace(name: "", address: "") }
                    .accessibilityIdentifier("account.savedPlaces.add")
            }
            header: { Text("Your places") }
            footer:
            {
                Text("Tap a place to edit it. Use Edit to reorder or remove places. Save keeps your changes in your profile. Choose these addresses from a Card or Note’s Locations; changing a saved place leaves existing items as they are")
            }
        }
        .navigationTitle("Saved places")
        .navigationBarTitleDisplayMode(.inline)
        .modifier(StudioFormWallpaper(destination: .settings))
        .toolbar
        {
            ToolbarItem(placement: .topBarTrailing) { EditButton().disabled(places.isEmpty) }
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: onSave).disabled(!canSave) }
        }
        .sheet(item: $editing)
        {
            place in
            SavedPlaceEditor(place: place, isNew: !places.contains(where: { $0.id == place.id }))
            {
                updated in
                if let index = places.firstIndex(where: { $0.id == updated.id }) { places[index] = updated }
                else { places.append(updated) }
            }
        }
    }
}

private struct SavedPlaceEditor: View
{
    @State var place: SavedPlace
    let isNew: Bool
    let onAccept: (SavedPlace) -> Void
    private let original: SavedPlace

    init(place: SavedPlace, isNew: Bool, onAccept: @escaping (SavedPlace) -> Void)
    {
        _place = State(initialValue: place)
        self.original = place
        self.isNew = isNew
        self.onAccept = onAccept
    }
    @Environment(\.dismiss) private var dismiss

    var body: some View
    {
        NavigationStack
        {
            Form
            {
                Section("Name")
                {
                    TextField("Home, Work, or a name of your own", text: $place.name)
                        .textInputAutocapitalization(.words)
                        .accessibilityLabel("Place name")
                        .accessibilityIdentifier("savedPlace.name")
                }
                Section
                {
                    TextField("Enter the full address or place", text: $place.address, axis: .vertical)
                        .lineLimit(3 ... 6)
                        .textContentType(.fullStreetAddress)
                        .textInputAutocapitalization(.words).autocorrectionDisabled()
                        .accessibilityLabel("Place address")
                        .accessibilityIdentifier("savedPlace.address")
                }
                header: { Text("Address") }
                footer: { Text("Include the town or city to help Maps find the right place") }
            }
            .navigationTitle(isNew ? "New saved place" : "Edit saved place")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction)
                {
                    Button(isNew ? "Add" : "Update") { onAccept(place.normalized); dismiss() }
                        .disabled(!place.isValid)
                }
            }
        }
        .interactiveDismissDisabled(place != original)
        .presentationDetents([.large])
    }
}
