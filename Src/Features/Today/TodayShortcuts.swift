// -------------------------------------------------------------------------------------------------
// @file       TodayShortcuts.swift
// @brief      Retained owner-qualified Today List shortcuts
// @details    Normalizes stored pins, edits their selection, and renders destinations against
//             currently available workspace owners
//
// -------------------------------------------------------------------------------------------------
import AVFoundation
import PhotosUI
import Speech
import SwiftUI
import UIKit


///
/// Persists the user's Today List shortcuts
///
/// @section    Purpose
///     Loads, normalizes, and resolves owner-qualified pins against available workspace collections
///
enum TodayListPins
{
    static let key = "Plenact.TodayListShortcuts.v1"    /* Lookup or persistence key */


    ///
    /// @fcn        TodayListPins.loadInitialCollections(from:)
    /// @brief      Load the initial collections needed by Today shortcuts
    /// @details    Reads the supplied preferences without discarding existing owner data and uses
    ///             the established starter path when appropriate
    ///
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     ([PersonalCollection]) existing collections or successfully saved first-install
    ///             tutorial owners
    ///
    /// @note       Seed only a fresh installation; saved empty collections or shortcut selections
    ///             stay empty
    ///
    static func loadInitialCollections(from defaults: UserDefaults = .standard) -> [PersonalCollection]
    {
        let existing  = PersonalCollectionStore.load(from: defaults)                                    /* Previously retained value */
        let savedKeys =                                                                                 /* Saved keys                */
            ["Plenact.PersonalCollections.v1", "Plenact.Board.v1", PlanningCalendarStore.key, key]

        guard savedKeys.allSatisfy(
            {
                defaults.object(forKey: $0) == nil
            }) else
        {
            return existing
        }


        let initial =                                           /* Initial operation state */
            ["On the Table", "In the Queue", "Scheduled"].map
        {
            DefaultListTutorial.makeStarter(title: $0)
        }


        do
        {
            try PersonalCollectionStore.saveChecked(initial, to: defaults)

            let pins = initial.map      /* Ordered pinned shortcuts */
            {
                WorkspaceListReference(ownerID: $0.id, listID: $0.lists[0].id)
            }

            defaults.set(encode(pins), forKey: key)
            return initial
        }
        catch
        {
            return existing
        }
    }


    ///
    /// @fcn        TodayListPins.normalized(_:)
    /// @brief      Deduplicate and limit Today shortcut references
    /// @details    Preserves the first occurrence of each owner-qualified list reference and
    ///             retains at most six pins
    ///
    /// @param[in]  pins  Owner-qualified Today shortcut list references
    ///
    /// @return     ([WorkspaceListReference]) first occurrences of up to six unique shortcut
    ///             references
    ///
    static func normalized(_ pins: [WorkspaceListReference]) -> [WorkspaceListReference]
    {
        var seen = Set<WorkspaceListReference>()        /* Identities already encountered */

        return Array(pins.filter
            {
                seen.insert($0).inserted
            } .prefix(6))
    }


    ///
    /// @fcn        TodayListPins.decode(_:)
    /// @brief      Decode stored Today shortcut references
    /// @details    Returns the normalized decoded references or an empty selection if decoding
    ///             fails; intentionally empty saved choices remain empty
    ///
    /// @param[in]  data  Encoded input or media bytes
    ///
    /// @return     ([WorkspaceListReference]) decoded normalized pins, or an empty array if the
    ///             data is unreadable
    ///
    static func decode(_ data: Data) -> [WorkspaceListReference]
    {
        normalized((try? JSONDecoder().decode([WorkspaceListReference].self, from: data)) ?? [])
    }


    ///
    /// @fcn        TodayListPins.encode(_:)
    /// @brief      Encode normalized Today shortcut references
    /// @details    Serializes the normalized selection for preferences storage, using the helper's
    ///             fallback bytes if encoding fails
    ///
    /// @param[in]  pins  Owner-qualified Today shortcut list references
    ///
    /// @return     (Data) encoded normalized pins, or empty Data if encoding fails
    ///
    static func encode(_ pins: [WorkspaceListReference]) -> Data
    {
        (try? JSONEncoder().encode(normalized(pins))) ?? Data()
    }
}


///
/// Edits the Today shortcut selection as a draft
///
/// @section    Purpose
///     Normalizes the initial pins and publishes the chosen references only through the caller's
///     save action
///
struct TodayShortcutEditor: View
{
    @State private var pins: [WorkspaceListReference]                   /* Ordered pinned shortcuts       */
    let owners:              [PersonalCollection]                       /* Qualified record owners        */
    let onSave:              ([WorkspaceListReference]) -> Void         /* Persist the edited value       */
    @Environment(\.dismiss) private var dismiss                         /* Close the current presentation */


    ///
    /// @fcn        TodayShortcutEditor.init(pins:owners:onSave:)
    /// @brief      Initialize the Today shortcut editor with normalized pins
    /// @details    Seeds the editable pin selection through the shared normalization helper and
    ///             retains the available owners and save callback
    ///
    /// @param[in]  pins    Owner-qualified Today shortcut list references
    /// @param[in]  owners  Canonical collection owners participating in the operation
    /// @param[in]  onSave  Checked save callback; its result or thrown error determines whether
    ///                     editing can finish
    ///
    /// @return     (TodayShortcutEditor) initialized instance
    ///
    init(
        pins:   [WorkspaceListReference],
        owners: [PersonalCollection],
        onSave: @escaping ([WorkspaceListReference]) -> Void
    )
    {
        _pins = State(initialValue: TodayListPins.normalized(pins))
        self.owners = owners;
        self.onSave = onSave
    }


    ///
    /// @fcn        TodayShortcutEditor.available
    /// @brief      Resolve available for TodayShortcutEditor
    /// @details    Returns `WorkspaceBrowseIndex.lists(in: owners)`
    ///
    /// @return     ([WorkspaceListDestination]) available
    ///
    private var available: [WorkspaceListDestination]           /* Available operation inputs */
    {
        WorkspaceBrowseIndex.lists(in: owners)
    }

    ///
    /// @fcn        TodayShortcutEditor.body
    /// @brief      Build the today shortcut editor interface
    /// @details    Includes “My shortcuts”, “Cancel” and “Done” in the rendered content
    ///
    /// @return     (some View) today shortcut editor content
    ///
    var body: some View         /* Pinned-shortcut editor */
    {
        NavigationStack
        {
            List
            {
                Section
                {
                    ForEach(pins)
                    {
                        reference in

                        let destination = available.first       /* Destination for the operation */
                        {
                            $0.reference == reference
                        }

                        VStack(alignment: .leading, spacing: 3)
                        {
                            Text(destination?.list.title ?? "Unavailable list")
                            Text(
                                destination?.owner.title ??
                                    "Archived or removed; remove this shortcut to free a space"
                            )
                            .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .onDelete
                    {
                        pins.remove(atOffsets: $0)
                    }
                    .onMove
                    {
                        pins.move(fromOffsets: $0, toOffset: $1)
                    }
                }
                header:
                {
                    Text("Pinned · \(pins.count) of 6")
                }
                footer:
                {
                    Text("Drag to reorder. Removing a shortcut keeps its list and cards")
                }

                ForEach(owners.filter(\.isActive))
                {
                    owner in
                    Section(owner.title)
                    {
                        ForEach(owner.lists.filter
                            {
                                !$0.isArchived
                            })
                        {
                            list in

                            let reference =                                                     /* Qualified record reference */
                                WorkspaceListReference(ownerID: owner.id, listID: list.id)

                            Button
                            {
                                guard pins.count < 6, !pins.contains(reference) else
                                {
                                    return
                                }

                                pins.append(reference)
                            }
                            label:
                            {
                                HStack
                                {
                                    Label(
                                        list.title, systemImage: list.appearance?.icon?.rawValue ?? owner.icon.rawValue)
                                    Spacer()
                                    Image(systemName: pins.contains(reference) ? "checkmark" :
                                        "plus.circle"
                                    )
                                }
                                .frame(minHeight: 44)
                            }
                            .disabled(pins.contains(reference) || pins.count >= 6)
                        }
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("My shortcuts")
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
                    Button("Done")
                    {
                        onSave(pins);
                        dismiss()
                    }
                }
            }
        }
    }
}


///
/// Presents pinned Lists as Today shortcuts
///
/// @section    Purpose
///     Uses a three-column grid and adapts icon size to the shortcut count while delegating
///     navigation to the caller
///
struct TodayShortcutGrid: View
{
    let pinned:                 [WorkspaceListDestination]              /* Ordered shortcut selection    */
    let onOpen:                 (WorkspaceListReference) -> Void        /* Open the selected destination */

    var onCreate: (WorkspaceListReference, ItemPresentation) -> Void = { _, _ in }

    ///
    /// @fcn        TodayShortcutGrid.usesLargeIcons
    /// @brief      Check whether TodayShortcutGrid uses large icons
    /// @details    Evaluates `pinned.count <= 3`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var usesLargeIcons: Bool    /* Uses large icons */
    {
        pinned.count <= 3
    }


    ///
    /// @fcn        TodayShortcutGrid.body
    /// @brief      Build the today shortcut grid interface
    /// @details    Includes “New Note” and “New Card” in the rendered content
    ///
    /// @return     (some View) today shortcut grid content
    ///
    var body: some View         /* Today Shortcut Grid layout */
    {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10)
        {
            ForEach(pinned)
            {
                destination in
                Button
                {
                    onOpen(destination.reference)
                }
                label:
                {
                    VStack(spacing: usesLargeIcons ? 12 : 8)
                    {
                        Group
                        {
                            if destination.owner.isBrew
                            {
                                PlenactTeapot(steaming: false)
                                    .frame(width: usesLargeIcons ? 52 : 32, height: usesLargeIcons ? 52 : 32)
                            }
                            else
                            {
                                Image(systemName: destination.list.appearance?.icon?.rawValue ?? destination.owner.icon.rawValue)
                                    .font(.system(size: usesLargeIcons ? 40 : 25, weight: .medium))
                            }
                        }
                        .foregroundStyle(
                            (destination.list.resolvedIconColor(collectionColor: destination.owner.color)?.color
                                ?? destination.owner.libraryIdentityColor)
                        )
                        .frame(width: usesLargeIcons ? 60 : 44, height: usesLargeIcons ? 60 : 44)
                        Text(destination.list.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                        .foregroundStyle(.primary).multilineTextAlignment(.center)
                        .offset(y: -3)
                        Text(
                            """
                            \(destination.list.cards.filter { !$0.isSectionDivider } .count) cards
                            """
                        ).font(.caption)
                        .foregroundStyle(.secondary)
                        .offset(y: -9)
                    }
                    .padding(.vertical, 12).padding(.horizontal, 4)
                    .frame(maxWidth: .infinity, minHeight: usesLargeIcons ? 150 : 130, alignment: .top)
                } .buttonStyle(.plain)
                .contextMenu
                {
                    Button("New Note", systemImage: "note.text")
                    {
                        onCreate(destination.reference, .note)
                    }
                    Button("New Card", systemImage: "rectangle")
                    {
                        onCreate(destination.reference, .card)
                    }
                }
                .accessibilityHint("Opens " + destination.owner.title + ", " + destination.list.title
                    + ". Touch and hold to create a Note or Card")
            }
        }
    }
}


///
/// Today shortcut transition
///
/// @section    Purpose
///     Holds the outgoing screen over the destination until its first frame is ready to dissolve
///
@MainActor
enum TodayShortcutTransition
{
    ///
    /// @fcn        TodayShortcutTransition.capture
    /// @brief      Render the foreground key window for the outgoing Today shortcut transition
    /// @details    Uses `windows.first` and `window.drawHierarchy`
    ///
    /// @return     (UIImage?) Rendered outgoing screen, or nil if capture is unavailable
    ///
    static func capture() -> UIImage?
    {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
            .flatMap(\.windows)
        guard let window = windows.first(where: { $0.isKeyWindow }),
              !window.bounds.isEmpty else { return nil }
        var rendered = false
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image
        {
            _ in
            rendered = window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
        }
        return rendered ? image : nil
    }
}

///
/// Today shortcut fade curtain
///
/// @section    Purpose
///     Bridge the captured outgoing Today screen into a one-shot native fade overlay
///
struct TodayShortcutFadeCurtain: UIViewRepresentable
{
    let image: UIImage
    let onFinished: () -> Void

    ///
    /// @fcn        TodayShortcutFadeCurtain.makeUIView(context:)
    /// @brief      Create the snapshot curtain and attach its completion callback
    /// @details    Sets `view`, `view.contentMode` and `view.clipsToBounds` before returning
    ///
    /// @param[in]  context  SwiftUI bridge context containing the retained coordinator
    ///
    /// @return     (CurtainView) Configured native view
    ///
    func makeUIView(context: Context) -> CurtainView
    {
        let view = CurtainView(image: image)
        view.contentMode = .scaleToFill
        view.clipsToBounds = true
        view.onFinished = onFinished
        return view
    }


    ///
    /// @fcn        TodayShortcutFadeCurtain.updateUIView(_:context:)
    /// @brief      Keep the initial snapshot and one-shot fade intact during SwiftUI updates
    /// @details    Leaves the existing curtain in place during SwiftUI updates
    ///
    /// @param[in]  uiView   Existing one-shot curtain; intentionally unchanged
    /// @param[in]  context  SwiftUI bridge context containing the retained coordinator
    ///
    /// @return     (Void) No return value
    ///
    func updateUIView(_ uiView: CurtainView, context: Context) {}


    ///
    /// Curtain view for TodayShortcutFadeCurtain
    ///
    /// @section    Purpose
    ///     Fade an attached Today snapshot once and signal when the transition can release it
    ///
    final class CurtainView: UIImageView
    {
        var onFinished: (() -> Void)?
        private var started = false

        ///
        /// @fcn        TodayShortcutFadeCurtain.CurtainView.didMoveToWindow
        /// @brief      Start the curtain fade once attached and release the snapshot when it
        ///             finishes
        /// @details    Requires `window != nil, !started` before continuing
        ///
        /// @return     (Void) No return value
        ///
        override func didMoveToWindow()
        {
            super.didMoveToWindow()
            guard window != nil, !started else { return }
            started = true
            // Allow the full-screen destination and its snapshot to reach the display first
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05)
            {
                [weak self] in
                guard let self, self.window != nil else { return }
                UIView.animate(withDuration: 0.35, delay: 0, options: .curveEaseInOut)
                {
                    self.alpha = 0
                }
                completion:
                {
                    [weak self] _ in
                    guard let self, self.window != nil else { return }
                    self.image = nil
                    self.onFinished?()
                }
            }
        }
    }
}


///
/// Today shortcut creation
///
/// @section    Purpose
///     Keep a shortcut's owner-qualified destination and requested editor together
///
struct TodayShortcutCreation: Identifiable
{
    let id = UUID()
    let reference: WorkspaceListReference
    let presentation: ItemPresentation

    ///
    /// @fcn        TodayShortcutCreation.save(_:access:)
    /// @brief      Resolve the live destination and publish the entire capture through its checked
    ///             owner
    /// @details    Requires `maximum < Int.max` before continuing
    ///
    /// @param[in]  capture  Capture (QuickCaptureSubmission)
    /// @param[in]  access   Access (PlanningCalendarAccess)
    ///
    /// @return     (Bool) True only when the current owner accepts the new items
    ///
    func save(_ capture: QuickCaptureSubmission, access: PlanningCalendarAccess) -> Bool
    {
        let week = access.document.weeks.first { $0.id == reference.ownerID }
        guard var owner = week?.collection ?? access.library.first(where: {
            $0.id == reference.ownerID && $0.isActive
        }), let index = owner.lists.firstIndex(where: {
            $0.id == reference.listID && !$0.isArchived
        }), capture.listID == reference.listID else { return false }
        let maximum = KanbanList.reservedCardMaximum(owner.lists)
        guard maximum < Int.max else { return false }
        let nextID = maximum + 1
        guard let items = ListItemCreation.items(capture, in: owner.lists[index],
            startingAt: nextID, calendar: access.document.calendar) else { return false }
        owner.lists[index].cards.append(contentsOf: items)
        if let first = items.first { DaySections.reveal(first.id, in: &owner.lists[index].cards) }
        let saved: Bool
        if var week
        {
            week.collection = owner
            saved = access.saveWeek(week)
        }
        else { saved = access.saveLibrary(owner) }
        if saved { ActivityRecentStore.rememberCreated(items, ownerID: reference.ownerID) }
        return saved
    }
}

///
/// Today shortcut composer
///
/// @section    Purpose
///     Reuse the existing Card composer and automatic Note editor for a pinned List
///
struct TodayShortcutComposer: View
{
    let request: TodayShortcutCreation
    @Environment(\.planningCalendarAccess) private var access

    ///
    /// @fcn        TodayShortcutComposer.body
    /// @brief      Present only the selected active List and keep its checked creation routing
    /// @details    Includes “This List was archived or removed” in the rendered content
    ///
    /// @return     (some View) today shortcut composer content
    ///
    var body: some View
    {
        if let access,
           let owner = WorkspaceBrowseIndex.owners(document: access.document,
               library: access.library).first(where: { $0.id == request.reference.ownerID }),
           let list = owner.lists.first(where: {
               $0.id == request.reference.listID && !$0.isArchived
           })
        {
            QuickNoteComposer(
                lists: .constant([list]), initialListID: list.id,
                automaticNoteOwnerID: owner.id, includesSchedulingLists: false,
                initialPresentation: request.presentation,
                creationCalendar: access.document.calendar,
                onSaveCapture: { request.save($0, access: access) }
            ) { _, _, _, _, _, _ in }
            .databaseActivityOverlay()
        }
        else
        {
            ContentUnavailableView("List unavailable", systemImage: "tray",
                description: Text("This List was archived or removed"))
        }
    }
}
