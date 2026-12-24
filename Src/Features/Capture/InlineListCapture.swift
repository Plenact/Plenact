// -------------------------------------------------------------------------------------------------
// @file       InlineListCapture.swift
// @brief      Inline List creation and full-composer handoff
// @details    Supports keyboard quick creation and plus-button expansion with prefilled writing
//             while retaining rejected or cancelled drafts
//
// -------------------------------------------------------------------------------------------------
import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import UniformTypeIdentifiers


///
/// Retains the editable fields of a List-scoped creation draft
///
/// @section    Purpose
///     Stores unsaved title, description, and supporting creation values separately from committed
///     List content
///
struct ListCreationDraft: Codable, Equatable
{
    var title       = ""        /* User-facing title           */
    var subtitle    = ""        /* Supporting item text        */
    var description = ""        /* Supporting item description */


    ///
    /// @fcn        ListCreationDraft.key(collectionID:listID:)
    /// @brief      Build the storage key for a destination's creation draft
    /// @details    Includes the collection UUID or current-week sentinel and the numeric list ID to
    ///             keep drafts separate
    ///
    /// @param[in]  collectionID  UUID of the collection owning the referenced content
    /// @param[in]  listID        Numeric list identity within its owner
    ///
    /// @return     (String) owner-and-list-qualified creation-draft preferences key
    ///
    static func key(collectionID: UUID?, listID: Int) -> String
    {
                "plenact.creationDraft.\(collectionID?.uuidString ?? "currentWeek").\(listID)"
    }


    ///
    /// @fcn        ListCreationDraft.load(key:defaults:)
    /// @brief      Restore a destination-specific creation draft
    /// @details    Returns an empty draft when the key has no data or its encoded value cannot be
    ///             decoded
    ///
    /// @param[in]  key       Storage key or stable lookup key used by this operation
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (Self) constructed value
    ///
    static func load(key: String, defaults: UserDefaults = .standard) -> Self
    {
        guard let data = defaults.data(forKey: key), let draft = try? JSONDecoder().decode(Self.self, from: data) else
        {
            return Self()
        }

        return draft
    }


    ///
    /// @fcn        ListCreationDraft.save(key:defaults:)
    /// @brief      Persist the current creation draft
    /// @details    Writes encoded draft data under the supplied key only when encoding succeeds
    ///
    /// @param[in]  key       Storage key or stable lookup key used by this operation
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (Void) no return value
    ///
    func save(key: String, defaults: UserDefaults = .standard)
    {
        if let data = try? JSONEncoder().encode(self)
        {
            defaults.set(data, forKey: key)
        }
    }


    ///
    /// @fcn        ListCreationDraft.clear(key:defaults:)
    /// @brief      Remove a completed or cancelled creation draft
    /// @details    Deletes only the specified draft key from the supplied preferences store
    ///
    /// @param[in]  key       Storage key or stable lookup key used by this operation
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (Void) no return value
    ///
    static func clear(key: String, defaults: UserDefaults = .standard)
    {
        defaults.removeObject(forKey: key)
    }
}


///
/// Retains the live List creation composer model
///
/// @section    Purpose
///     Keeps editable content stable across sheet reconstruction and persists draft changes
///     independently of final item creation
///
final class ListCreationDraftModel: ObservableObject
{
    private let key: String             /* Lookup or persistence key */
    private var acceptsEdits = true     /* Accepts edits             */

    ///
    /// @fcn        ListCreationDraftModel.title
    /// @brief      Resolve title for ListCreationDraftModel
    /// @details    Uses `save`
    ///
    /// @return     (String) title
    ///
    @Published var title: String        /* User-facing title */
    {
        didSet
        {
            save()
        }
    }

    ///
    /// @fcn        ListCreationDraftModel.subtitle
    /// @brief      Resolve subtitle for ListCreationDraftModel
    /// @details    Uses `save`
    ///
    /// @return     (String) subtitle
    ///
    @Published var subtitle: String     /* Supporting item text */
    {
        didSet
        {
            save()
        }
    }

    ///
    /// @fcn        ListCreationDraftModel.description
    /// @brief      Resolve description for ListCreationDraftModel
    /// @details    Uses `save`
    ///
    /// @return     (String) description
    ///
    @Published var description: String          /* Supporting item description */
    {
        didSet
        {
            save()
        }
    }


    ///
    /// @fcn        ListCreationDraftModel.init(key:)
    /// @brief      Load editable creation fields for a destination key
    /// @details    Retains the key and initializes title, subtitle, and description from the saved
    ///             draft
    ///
    /// @param[in]  key  Storage key or stable lookup key used by this operation
    ///
    /// @return     (ListCreationDraftModel) initialized instance
    ///
    init(key: String)
    {
        self.key = key

        let saved = ListCreationDraft.load(key: key)    /* Saved state under review */

        title = saved.title
        subtitle = saved.subtitle
        description = saved.description
    }


    ///
    /// @fcn        ListCreationDraftModel.beginSession
    /// @brief      Reload draft fields before accepting editor changes
    /// @details    Temporarily suspends edits during restoration so field assignments do not
    ///             persist intermediate values
    ///
    /// @return     (Void) no return value
    ///
    func beginSession()
    {
        acceptsEdits = false

        let saved = ListCreationDraft.load(key: key)    /* Saved state under review */

        title = saved.title
        subtitle = saved.subtitle
        description = saved.description
        acceptsEdits = true
    }


    ///
    /// @fcn        ListCreationDraftModel.finishSession
    /// @brief      Clear a finished draft and reject delayed editor callbacks
    /// @details    Stops accepting edits before clearing fields and storage, preventing keyboard
    ///             dismissal from recreating the draft
    ///
    /// @return     (Void) no return value
    ///
    func finishSession()
    {
        // Dismissal can deliver a final text-editor callback after Add or Cancel
        acceptsEdits = false
        title = ""
        subtitle = ""
        description = ""

        ListCreationDraft.clear(key: key)
    }


    ///
    /// @fcn        ListCreationDraftModel.binding(_:)
    /// @brief      Bind a creation field while the session accepts edits
    /// @details    Reads through the supplied reference key path and ignores writes after the
    ///             session has finished
    ///
    /// @param[in]  field  Selected editable field or field key path
    ///
    /// @return     (Binding<String>) field binding that ignores writes after the creation session
    ///             has finished
    ///
    func binding(_ field: ReferenceWritableKeyPath<ListCreationDraftModel, String>) -> Binding<String>
    {
        Binding(
            get:
            {
                self[keyPath: field]
            },
            set:
            {
                value in
                guard self.acceptsEdits else
                {
                    return
                }

                self[keyPath: field] = value
            })
    }


    ///
    /// @fcn        ListCreationDraftModel.save
    /// @brief      Persist editable draft fields during an active session
    /// @details    Returns without writing once edits are disabled, preserving the
    ///             completed-session cleanup
    ///
    /// @return     (Void) no return value
    ///
    private func save()
    {
        guard acceptsEdits else
        {
            return
        }

        ListCreationDraft(title: title, subtitle: subtitle, description: description).save(key: key)
    }
}


///
/// Provides quick inline creation and full-composer access
///
/// @section    Purpose
///     Keyboard submission creates typed titles in place; multiline paste creates an ordered Card
///     batch or one titled Note The adjacent plus opens the full composer with retained writing
///     prefilled
///
struct InlineListCapture: View
{
    @AppStorage(DayAddButtonStyle.key) private var addButtonStyle = DayAddButtonStyle.raised.rawValue
    let list:           KanbanList                                              /* List under consideration  */
    @Binding var draft: InlineListCaptureDraft                                  /* Local editing draft       */
    var textColor:      Color = .primary                                        /* Text color                */
    var isPresented           = true                                            /* Presentation visibility   */
    @Environment(\.accessibilityReduceMotion) private var reduceMotion          /* Reduced-motion preference */
    let onCreate:                      (QuickCaptureSubmission) -> Bool         /* Create callback           */
    let onOpenComposer:                ()                       -> Void         /* Open composer callback    */
    var docksAddButton = false
    var keepsFocusAfterSubmit = true
    var onChoosePresentation: ((ItemPresentation) -> Void)? = nil
    @FocusState private var isFocused: Bool                                     /* Native editor focus state */

    ///
    /// @fcn        InlineListCapture.body
    /// @brief      Build the inline list capture interface
    /// @details    Includes “New Card” and “New Note” in the rendered content
    ///
    /// @return     (some View) inline list capture content
    ///
    var body: some View         /* Inline List Capture layout */
    {
        HStack(spacing: 8)
        {
            TextField(
                "Add a \(list.newItemPresentation.title.lowercased()) to \(list.title)…", text: $draft.title,
                prompt: Text(
                    "Add a \(list.newItemPresentation.title.lowercased()) to \(list.title)…"
                ).foregroundStyle(
                    textColor), axis: .vertical
            )
            .lineLimit(1 ... 6)
            .foregroundStyle(textColor)
            .textInputAutocapitalization(.sentences)
            .submitLabel(.done)
            .focused($isFocused)
            .onSubmit
            {
                createInline()
            }
            .onChange(of: draft.title)
            {
                previous, current in
                // Preserve pasted separators until canonical creation can interpret them
                // Submit once; editing a rejected draft must not save per key
                if current.filter(\.isNewline).count > previous.filter(\.isNewline).count
                {
                    createInline()
                }
            }
            .accessibilityIdentifier("list.inlineCapture.title")
            Button
            {
                isFocused = false

                onOpenComposer()
            }
            label:
            {
                DayAddButtonArtwork(style: DayAddButtonStyle.resolved(addButtonStyle),
                    isFloating: false, itemTitle: list.newItemPresentation.title)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                "Add \(list.newItemPresentation.title.lowercased()) to \(list.title)"
            )
            .accessibilityHint("Opens the full editor with your entered title")
            .accessibilityIdentifier("list.inlineCapture.add")
            .anchorPreference(key: InlineCaptureAddButtonBounds.self, value: .bounds)
            {
                docksAddButton ? $0 : nil
            }
            .opacity(docksAddButton ? 0 : 1)
            .allowsHitTesting(!docksAddButton)
            .accessibilityHidden(docksAddButton)
            .contextMenu
            {
                if let onChoosePresentation
                {
                    Button("New Card", systemImage: "rectangle")
                    {
                        isFocused = false
                        onChoosePresentation(.card)
                    }
                    Button("New Note", systemImage: "note.text")
                    {
                        isFocused = false
                        onChoosePresentation(.note)
                    }
                }
            }
        }
        .frame(minHeight: 44)
        .offset(y: reduceMotion || isPresented ? 0 : -120)
        .opacity(isPresented ? 1 : 0)
        .animation(.easeInOut(duration: reduceMotion ? 0.2 : 1.9), value: isPresented)
        .protectsAppReturn(isPresented && (isFocused || !draft.title.isEmpty))
        .allowsHitTesting(isPresented)
        .accessibilityHidden(!isPresented)
        .onChange(of: isPresented)
        {
            _, visible in
            if !visible
            {
                isFocused = false
            }
        }
        .onChange(of: list.id)
        {
            _, _ in

            draft = InlineListCaptureDraft()
            isFocused = false
        }
    }


    ///
    /// @fcn        InlineListCapture.createInline
    /// @brief      Save a title directly into the current List
    /// @details    Optionally retains focus for successive captures and retains writing if saving
    ///             fails
    ///
    /// @return     (Void) requests creation without opening a detail view
    ///
    private func createInline()
    {
        guard draft.submit(to: list, onCreate: onCreate) else
        {
            return
        }

        // Keep the owner's reveal request so the new row scrolls into view after submission
        isFocused = keepsFocusAfterSubmit
    }
}


///
/// Retains pending inline item writing
///
/// @section    Purpose
///     Clears the draft only after the canonical List creation callback accepts the new item,
///     leaving failed submissions editable
///
struct InlineListCaptureDraft
{
    var title = ""      /* User-facing title */


    ///
    /// @fcn        InlineListCaptureDraft.submit(to:onCreate:)
    /// @brief      Submit a nonblank title through the existing List creation path
    /// @details    Uses the destination's Card or Note default and clears only after a successful
    ///             save. Empty submissions never invoke creation or open another view
    ///
    /// @param[in]  list      Destination List and its default item presentation
    /// @param[in]  onCreate  Checked canonical creation callback
    ///
    /// @return     (Bool) true when the item was saved and the draft cleared
    ///
    mutating func submit(to list: KanbanList, onCreate: (QuickCaptureSubmission) -> Bool) -> Bool
    {
        let trimmed =                                                   /* Trimmed operation value */
            title.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmed.isEmpty else
        {
            return false
        }

        let capture = QuickCaptureSubmission(           /* Pending new-item capture */
            listID: list.id, title: list.newItemPresentation == .note && title.contains(where: \.isNewline) ? title : trimmed, body: "",
            subtitle: "", presentation: list.newItemPresentation, actions: nil, attachments: [], schedule: nil)

        guard onCreate(capture) else
        {
            return false
        }

        title = ""

        return true
    }
}


///
/// Opens full-featured creation scoped to a List
///
/// @section    Purpose
///     Reuses the central New composer with destination context and an optional initial title
///     rather than an outdated separate editor
///
struct ListItemComposer: View
{
    let list:         KanbanList                                /* List under consideration */
    let draftKey:     String                                    /* Draft key                */
    var initialTitle: String = ""                               /* Initial title            */
    var initialPresentation: ItemPresentation? = nil
    let onCreate:     (QuickCaptureSubmission) -> Bool          /* Create callback          */

    ///
    /// @fcn        ListItemComposer.body
    /// @brief      Build the list item composer interface
    /// @details    Composes `QuickNoteComposer` and `QuickCaptureSubmission` for ListItemComposer
    ///
    /// @return     (some View) list item composer content
    ///
    var body:         some View         /* List Item Composer layout */
    {
        QuickNoteComposer(
            lists: .constant([list]), initialListID: list.id, initialTitle: initialTitle,
            draftKey: draftKey, initialPresentation: initialPresentation ?? list.newItemPresentation,
            onSaveCapture: onCreate
        )
        {
            id, title, body, subtitle, presentation, actions in

            _ = onCreate(
                QuickCaptureSubmission(
                    listID: id, title: title, body: body,
                    subtitle: subtitle, presentation: presentation ?? list.newItemPresentation,
                    actions: actions, attachments: [], schedule: nil))
        }
    }
}


///
/// Creates a complete item draft in its intended owner
///
/// @section    Purpose
///     Uses destination-local allocation and full capture content without mutating an unrelated
///     Board or calendar Week
///
enum ListItemCreation
{
    ///
    /// @fcn        ListItemCreation.items(_:in:startingAt:calendar:)
    /// @brief      Build full-featured cards or notes from a capture submission
    /// @details    Validates the active destination, title, and schedule; applies scheduling to
    ///             each created item and attaches imported media and its photo cover to the first
    ///             item
    ///
    /// @param[in]  capture   Full capture submission including presentation, text, schedule, and
    ///                       attachments
    /// @param[in]  list      List supplying the current content and metadata
    /// @param[in]  id        Starting numeric card ID or owner-local content identity
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    ///
    /// @return     ([KanbanCard]?) generated items, or nil when input or destination validation
    ///             fails
    ///
    static func items(
        _ capture:     QuickCaptureSubmission,
        in list:       KanbanList,
        startingAt id: Int,
        calendar:      Calendar = .current
    ) -> [KanbanCard]?
    {
        guard capture.listID == list.id, !list.isArchived,
        !capture.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
        capture.schedule?.isValid(calendar: calendar) != false
        else
        {
            return nil
        }

        var cards = list.makeItems(                     /* Card records under consideration */
            startingAt: id, titles: capture.title,
            description: capture.body, subtitle: capture.subtitle,
            presentation: capture.presentation, actions: capture.actions, origin: capture.origin)

        guard !cards.isEmpty else
        {
            return nil
        }

        for index in cards.indices
        {
            capture.schedule?.apply(to: &cards[index], calendar: calendar)
            CardLocationChoices.apply(active: capture.location,
                alternatives: capture.locationOptions, to: &cards[index])
            CreationIconSelection.apply(capture.iconAppearance, to: &cards[index])
            cards[index].metadata = capture.metadata?.forCapture()
        }

        cards[0].attachments = capture.attachments.isEmpty ? nil : capture.attachments
        cards[0].coverAttachmentID = capture.attachments.first
        {
            $0.kind == .photo
        }?.id

        return cards
    }
}


///
/// Inline capture add button bounds
///
/// @section    Purpose
///     Geometry for the Day capture button's transition between its row and viewport dock
///
struct InlineCaptureAddButtonBounds: PreferenceKey
{
    ///
    /// @fcn        InlineCaptureAddButtonBounds.defaultValue
    /// @brief      Resolve default value for InlineCaptureAddButtonBounds
    /// @details    Returns `nil`
    ///
    /// @return     (Anchor<CGRect>?) default value when available
    ///
    static var defaultValue: Anchor<CGRect>? { nil }

    ///
    /// @fcn        InlineCaptureAddButtonBounds.reduce(value:nextValue:)
    /// @brief      Retain the latest available inline Add-button anchor for overlay positioning
    /// @details    Sets `value` before returning
    ///
    /// @param[in,out] value      Accumulated inline Add-button anchor
    /// @param[in]     nextValue  Provider of the next available anchor
    ///
    /// @return     (Void) No return value
    ///
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?)
    {
        value = nextValue() ?? value
    }
}


///
/// Shared visual choices for inline and floating Day creation, independent of creation actions
///
/// @section    Purpose
///     Select the visual treatment of the Day creation control
///
enum DayAddButtonStyle: String, CaseIterable, Identifiable
{
    case teal, frosted, capsule, outlined, raised, makeRoom
    static let key = "Plenact.DayAddButton.style.v1"

    ///
    /// @fcn        DayAddButtonStyle.id
    /// @brief      Identify DayAddButtonStyle values
    /// @details    Returns `rawValue`
    ///
    /// @return     (String) id
    ///
    var id: String { rawValue }

    ///
    /// @fcn        DayAddButtonStyle.resolved(_:)
    /// @brief      Resolve resolved for DayAddButtonStyle
    /// @details    Returns `Self(rawValue: value) ?? .raised`
    ///
    /// @param[in]  value  Input value
    ///
    /// @return     (Self) resolved
    ///
    static func resolved(_ value: String) -> Self { Self(rawValue: value) ?? .raised }


    ///
    /// @fcn        DayAddButtonStyle.title
    /// @brief      Resolve title for DayAddButtonStyle
    /// @details    Maps each case to its title, including `teal`, `frosted` and `capsule`
    ///
    /// @return     (String) title
    ///
    var title: String {
        switch self {
        case .teal: "Soft teal circle"
        case .frosted: "Frosted circle"
        case .capsule: "Add Card capsule"
        case .outlined: "Quiet outlined circle"
        case .raised: "Raised teal button"
        case .makeRoom: "Make room tab"
        }
    }

    ///
    /// @fcn        DayAddButtonStyle.width(floating:)
    /// @brief      Resolve width for DayAddButtonStyle
    /// @details    Maps each case to its width, including `capsule` and `makeRoom`
    ///
    /// @param[in]  floating  Floating (Bool)
    ///
    /// @return     (CGFloat) width
    ///
    func width(floating: Bool) -> CGFloat {
        switch self {
        case .capsule: floating ? 124 : 106
        case .makeRoom: floating ? 140 : 52
        default: floating ? 48 : 44
        }
    }
}

///
/// Day add button artwork
///
/// @section    Purpose
///     Draw the symbol used to add an item to a day
///
struct DayAddButtonArtwork: View
{
    let style: DayAddButtonStyle
    let isFloating: Bool
    var itemTitle = "Card"
    @Environment(\.colorScheme) private var scheme

    ///
    /// @fcn        DayAddButtonArtwork.diameter
    /// @brief      Resolve diameter for DayAddButtonArtwork
    /// @details    Returns `isFloating ? 48 : 32`
    ///
    /// @return     (CGFloat) diameter
    ///
    private var diameter: CGFloat { isFloating ? 48 : 32 }
    private let teal = Color(red: 0.28, green: 0.47, blue: 0.51)
    private let ink = Color(red: 0.08, green: 0.25, blue: 0.28)
    private let cream = Color(red: 1, green: 0.96, blue: 0.86)

    ///
    /// @fcn        DayAddButtonArtwork.body
    /// @brief      Build the day add button artwork interface
    /// @details    Includes “Add ” and “Make room” in the rendered content
    ///
    /// @return     (some View) day add button artwork content
    ///
    var body: some View
    {
        ZStack
        {
            switch style
            {
            case .teal:
                Circle().fill(teal).frame(width: diameter, height: diameter)
                    .shadow(color: .black.opacity(0.15), radius: 3, y: 2)
            case .raised:
                ZStack {
                    Circle().fill(Color(red: 0.19, green: 0.35, blue: 0.39)).offset(y: 2)
                    Circle().fill(LinearGradient(colors: [Color(red: 0.47, green: 0.65, blue: 0.68), teal],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
                    Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1)
                }
                .frame(width: diameter, height: diameter)
                .shadow(color: .black.opacity(0.22), radius: 3, y: 3)
            case .frosted:
                if isFloating {
                    Circle().fill(.regularMaterial)
                        .overlay(Circle().fill(cream.opacity(scheme == .dark ? 0.2 : 0.6)))
                        .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.7))
                        .frame(width: diameter, height: diameter)
                        .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
                }
            case .outlined:
                Circle().fill(Color(.systemBackground).opacity(isFloating ? 0.95 : 0.3))
                    .overlay(Circle().strokeBorder(teal.opacity(0.85), lineWidth: 1))
                    .frame(width: diameter, height: diameter)
            case .capsule:
                Capsule().fill(.regularMaterial)
                    .overlay(Capsule().fill(cream.opacity(scheme == .dark ? 0.2 : 0.65)))
                    .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 0.7))
                    .frame(height: 44).shadow(color: .black.opacity(0.12), radius: 3, y: 2)
            case .makeRoom:
                UnevenRoundedRectangle(topLeadingRadius: 24, bottomLeadingRadius: 24,
                    bottomTrailingRadius: isFloating ? 0 : 20, topTrailingRadius: isFloating ? 0 : 20)
                    .fill(Color(red: 0.98, green: 0.76, blue: 0.34))
                    .frame(height: 44).shadow(color: .black.opacity(0.14), radius: 3, y: 2)
            }
            HStack(spacing: 7)
            {
                Image(systemName: "plus").font(.system(size: 20, weight: .semibold))
                if style == .capsule { Text("Add " + itemTitle).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7) }
                if style == .makeRoom && isFloating { Text("Make room").font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7) }
            }
            .foregroundStyle(style == .teal || style == .raised ? Color.white :
                (style == .makeRoom ? ink : (scheme == .dark ? Color.primary : ink)))
        }
        .frame(width: style.width(floating: isFloating), height: isFloating ? 48 : 44)
        .accessibilityHidden(true)
    }
}


///
/// The shortcut and picker write the same draft value. Each button owns its entire column.
///
/// @section    Purpose
///     Offer list destinations without opening the full picker
///
struct CaptureListShortcuts: View
{
    let choices: [SchedulingCaptureDestination.Shortcut]
    let selected: SchedulingCaptureDestination.Selection?
    let select: (SchedulingCaptureDestination.Selection) -> Void

    ///
    /// @fcn        CaptureListShortcuts.body
    /// @brief      Build the capture list shortcuts interface
    /// @details    Composes `HStack`, `ForEach` and `Button` for CaptureListShortcuts
    ///
    /// @return     (some View) capture list shortcuts content
    ///
    var body: some View
    {
        HStack(spacing: 4)
        {
            ForEach(choices)
            { choice in
                let active = selected == choice.selection
                let tint = KanbanList.fixedIconColor(for: choice.title)?.color ?? Color.accentColor
                Button { select(choice.selection) } label: {
                    ZStack
                    {
                        if choice.title == BrewSpace.title
                        {
                            PlenactTeapot(steaming: active).frame(width: 32, height: 32)
                        }
                        else if let icon = KanbanList.defaultHeaderIcon(for: choice.title)
                        {
                            Image(systemName: icon.rawValue).font(.system(size: 23, weight: .medium))
                        }
                    }
                    .foregroundStyle(tint)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(tint.opacity(active ? 0.13 : 0), in: RoundedRectangle(cornerRadius: 13))
                    .overlay {
                        if active { RoundedRectangle(cornerRadius: 13).strokeBorder(tint, lineWidth: 1.5) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(choice.title)
                .accessibilityHint("Choose this List for the new Card")
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityIdentifier("capture.list." + choice.title)
            }
        }
    }
}

///
/// Rounded pot, pierced handle and a little brass finial. Steam lifts once on selection.
///
/// @section    Purpose
///     Draw the teapot used to represent Up for Brew
///
struct PlenactTeapot: View
{
    let steaming: Bool
    var tint: Color = BrewSpace.caramel.color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion


    ///
    /// @fcn        PlenactTeapot.body
    /// @brief      Build the Plenact teapot interface
    /// @details    Composes `Canvas`, `Path` and `CGRect` for PlenactTeapot
    ///
    /// @return     (some View) Plenact teapot content
    ///
    var body: some View
    {
        Canvas { context, size in
            context.scaleBy(x: size.width / 32, y: size.height / 32)
            let clay = GraphicsContext.Shading.color(tint)
            context.stroke(Path(ellipseIn: CGRect(x: 21, y: 13, width: 9.5, height: 11)),
                           with: clay, lineWidth: 2.5)
            var pot = Path()
            pot.move(to: CGPoint(x: 10, y: 13))
            pot.addQuadCurve(to: CGPoint(x: 7, y: 18), control: CGPoint(x: 8, y: 15))
            pot.addCurve(to: CGPoint(x: 0, y: 11), control1: CGPoint(x: 5, y: 17), control2: CGPoint(x: 5, y: 10))
            pot.addCurve(to: CGPoint(x: 7, y: 24), control1: CGPoint(x: 3, y: 15), control2: CGPoint(x: 1, y: 22))
            pot.addQuadCurve(to: CGPoint(x: 12, y: 29), control: CGPoint(x: 8, y: 28))
            pot.addLine(to: CGPoint(x: 21, y: 29))
            pot.addCurve(to: CGPoint(x: 23, y: 13), control1: CGPoint(x: 28, y: 27), control2: CGPoint(x: 28, y: 19))
            pot.closeSubpath()
            context.fill(pot, with: clay)
            var lid = Path()
            lid.move(to: CGPoint(x: 9, y: 11.5))
            lid.addQuadCurve(to: CGPoint(x: 24, y: 11.5), control: CGPoint(x: 16.5, y: 4))
            context.fill(lid, with: clay)
            context.fill(Path(ellipseIn: CGRect(x: 14.5, y: 4, width: 4, height: 4)),
                         with: .color(Color(red: 0.94, green: 0.65, blue: 0.18)))
        }
        .overlay(alignment: .topLeading) {
            Path { path in
                for x in [CGFloat(2.5), 6.5] {
                    path.move(to: CGPoint(x: x, y: 8))
                    path.addCurve(to: CGPoint(x: x, y: 2), control1: CGPoint(x: x - 3, y: 6),
                                  control2: CGPoint(x: x + 3, y: 4))
                }
            }
            .stroke(tint, style: StrokeStyle(lineWidth: 1.45, lineCap: .round))
            .keyframeAnimator(initialValue: CGFloat.zero, trigger: steaming) { steam, rise in
                steam.offset(y: -2 * rise).opacity(0.85 - 0.4 * rise)
            } keyframes: { _ in
                CubicKeyframe(steaming && !reduceMotion ? CGFloat(1) : 0, duration: 0.7)
                CubicKeyframe(CGFloat.zero, duration: 0.6)
            }
        }
        .accessibilityHidden(true)
    }
}
