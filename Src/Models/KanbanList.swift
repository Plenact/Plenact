// -------------------------------------------------------------------------------------------------
// @file       KanbanList.swift
// @brief      Canonical List records and item construction
// @details    Keeps active and archived content together and applies destination defaults only when
//             constructing new items. Retains per-Card field history at the content-update boundary
//
// -------------------------------------------------------------------------------------------------
import Foundation


// -------------------------------------- MARK: - List Model ------------------------------------ //


///
/// Represents one horizontally navigable kanban list
///
/// @section    Purpose
///     Group an ordered collection of cards with the list title and supporting board copy
///
struct KanbanList: Identifiable, Hashable, Codable, Sendable
{
    let id:                 Int                 /* Unique identifier for the kanban list               */
    private(set) var title: String              /* Title updated with retained card context            */
    var subtitleOverride:   String? = nil       /* nil preserves legacy generated copy; empty hides it */

    // Retire IDs with the owner snapshot even when only another collection links here.
    // Store numbers only. Legacy lists start with no reservations.
    var retiredCardIDs: Set<Int> = []

    ///
    /// @fcn        KanbanList.cards
    /// @brief      Records accepted content edits at the shared owner boundary, including nested
    ///             value edits
    /// @details    Uses `oldValue.map`, `cards.indices` and `old.checklists.map`
    ///
    /// @return     ([KanbanCard]) cards
    ///
    var cards: [KanbanCard]     /* Card records under consideration */
    {
        didSet
        {
            let previous = Dictionary(          /* Previous value for comparison */
                oldValue.map
                {
                    ($0.id, $0)
                },
                uniquingKeysWith:
                {
                    first, _ in
                    first
                }
            )

            for index in cards.indices
            {
                // Moves and restores carry existing records. Capture defaults only for newly authored checklists.
                if let old = previous[cards[index].id]
                {
                    if old.checklists != cards[index].checklists {
                        let existing = Set(old.checklists.map(\.id))
                        let choice = cards[index].appearance?.showsChecklistCompletedCount
                            ?? appearance?.showsChecklistCompletedCount ?? true
                        cards[index].checklists = cards[index].checklists.map { checklist in
                            existing.contains(checklist.id) ? checklist :
                                ChecklistCountCreationDefaults.checklists([checklist], parent: choice)[0]
                        }
                    }
                    cards[index] = cards[index].recordingEdits(from: old)
                }
            }
        }
    }

    var archivedCards:      [KanbanCard]        /* Cards retained in this list's archive     */
    var isArchived:         Bool = false        /* Whether this list is in the board archive */

    ///
    /// @fcn        KanbanList.singleListViewMode
    /// @brief      Resolve single list view mode for KanbanList
    /// @details    Returns `appearance?.listViewMode ?? .cards`
    ///
    /// @return     (SingleListViewMode) single list view mode
    ///
    var singleListViewMode: SingleListViewMode          /* Single list view mode */
    {
        appearance?.listViewMode ?? .cards
    }


    ///
    /// @fcn        KanbanList.setSingleListViewMode(_:)
    /// @brief      Change a list's single-list presentation mode
    /// @details    Stores the selected mode in the list appearance, preserving the other appearance
    ///             fields
    ///
    /// @param[in]  mode  Mode supplied to this operation
    ///
    /// @return     (Void) no return value
    ///
    mutating func setSingleListViewMode(_ mode: SingleListViewMode)
    {
        var value = appearance ?? ItemAppearance()      /* Value being processed */

        value.listViewMode = mode
        appearance = value
    }


    ///
    /// @fcn        KanbanList.defaultHeaderIcon(for:)
    /// @brief      Choose the standard icon associated with a list title
    /// @details    Recognizes Plenact's special list names and returns nil for an ordinary title
    ///             without a fixed default
    ///
    /// @param[in]  title  Display title or proposed title text
    ///
    /// @return     (PersonalCollectionIcon?) fixed special-list icon, or nil when no recognized
    ///             special-list default exists
    ///
    static func defaultHeaderIcon(for title: String) -> PersonalCollectionIcon?
    {
        switch title
        {
        case "On the Table":
            .tasks
        case "In the Queue":
            .project
        case BrewSpace.title:
            .brew
        case "Scheduled":
            .upcoming
        default:
            nil
        }
    }


    ///
    /// @fcn        KanbanList.fixedIconColor(for:)
    /// @brief      Resolve the fixed icon color for a special list
    /// @details    Maps recognized special-list titles to their established colors; ordinary titles
    ///             have no fixed color
    ///
    /// @param[in]  title  Display title or proposed title text
    ///
    /// @return     (ProfileColor?) established special-list color, or nil for an ordinary title
    ///
    static func fixedIconColor(for title: String) -> ProfileColor?
    {
        switch title
        {
        case "On the Table":
            ProfileColor(red: 0.48, green: 0.13, blue: 0.16)
        case "In the Queue":
            .teal
        case BrewSpace.title:
            BrewSpace.caramel
        case "Scheduled":
            .graphite
        default:
            nil
        }
    }


    ///
    /// @fcn        KanbanList.fixedHeaderIconColor(for:)
    /// @brief      Resolve the special list header's fixed icon color
    /// @details    Uses the title-based fixed-color rules for header presentation
    ///
    /// @param[in]  title  Display title or proposed title text
    ///
    /// @return     (ProfileColor?) fixed special-list header color, or nil when no fixed color
    ///             applies
    ///
    static func fixedHeaderIconColor(for title: String) -> ProfileColor?
    {
        // A warm highlight remains legible against On the Table's burgundy banner
        title == "On the Table" ? ProfileColor(red: 1, green: 0.84, blue: 0.55) : fixedIconColor(for: title)
    }


    ///
    /// @fcn        KanbanList.resolvedIconColor(collectionColor:)
    /// @brief      Resolve the displayed list icon color
    /// @details    Combines fixed special-list styling with appearance and collection-level color
    ///             choices
    ///
    /// @param[in]  collectionColor  Optional inherited collection icon color
    ///
    /// @return     (ProfileColor?) effective fixed, list, or inherited collection icon color, when
    ///             available
    ///
    func resolvedIconColor(collectionColor: ProfileColor? = nil) -> ProfileColor?
    {
        Self.fixedIconColor(for: title) ?? appearance?.iconColor ?? collectionColor
    }


    ///
    /// @fcn        KanbanList.hasFixedHeaderIcon
    /// @brief      Check whether KanbanList has fixed header icon
    /// @details    Evaluates `Self.defaultHeaderIcon(for: title) != nil`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var hasFixedHeaderIcon: Bool        /* Fixed Header Icon availability */
    {
        Self.defaultHeaderIcon(for: title) != nil
    }

    ///
    /// @fcn        KanbanList.showsIconInHeader
    /// @brief      The three built-in shortcut Lists always retain their header identity
    /// @details    Evaluates `hasFixedHeaderIcon || appearance?.showsIconInHeader == true`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var showsIconInHeader: Bool         /* Icon In Header visibility */
    {
        hasFixedHeaderIcon || appearance?.showsIconInHeader == true
    }


    ///
    /// @fcn        KanbanList.headerAppearance(collectionIcon:collectionColor:)
    /// @brief      Build the effective icon appearance for the list header
    /// @details    Combines list overrides, collection icon defaults, and special-list styling
    ///             without changing stored appearance
    ///
    /// @param[in]  collectionIcon   Optional inherited collection icon choice
    /// @param[in]  collectionColor  Optional inherited collection icon color
    ///
    /// @return     (ItemAppearance?) resolved list-header appearance using available list and
    ///             collection defaults
    ///
    func headerAppearance(collectionIcon: PersonalCollectionIcon? = nil, collectionColor: ProfileColor? = nil)
    -> ItemAppearance?
    {
        guard showsIconInHeader else
        {
            return nil
        }

        var value = appearance ?? ItemAppearance()      /* Value being processed */

        value.icon = appearance?.icon ?? collectionIcon ?? Self.defaultHeaderIcon(for: title) ?? .notes
        value.iconColor = Self.fixedHeaderIconColor(for: title) ?? resolvedIconColor(collectionColor: collectionColor)

        return value
    }


    ///
    /// @fcn        KanbanList.firstUncheckedTaskID
    /// @brief      Today focuses the first actionable Card in saved order without moving records
    /// @details    Requires `!isArchived` before continuing
    ///
    /// @return     (Int?) first unchecked task ID when available
    ///
    var firstUncheckedTaskID: Int?      /* First unchecked task ID */
    {
        guard !isArchived else
        {
            return nil
        }

        return cards.first
        {
            $0.displayFormat == .card && !$0.isTitleChecked && !$0.closedWithoutCompletion
        }?.id
    }


    var appearance: ItemAppearance? = nil       /* Resolved appearance choices                               */
    private var defaultItemPresentation:        /* Default item presentation                                 */
    ItemPresentation?                           /* Optional persisted default kind for newly created records */

    ///
    /// @fcn        KanbanList.newItemPresentation
    /// @brief      Applies only at creation; changing this preference never converts retained items
    /// @details    Sets `defaultItemPresentation` before returning
    ///
    /// @return     (ItemPresentation) new item presentation
    ///
    var newItemPresentation: ItemPresentation           /* New item presentation                                 */
    {                                                   /* Effective creation kind with the legacy Card fallback */
        get
        {
            defaultItemPresentation ?? .card
        }

        set
        {
            defaultItemPresentation = newValue == .card ? nil : newValue
        }
    }


    ///
    /// @fcn        KanbanList.makeItem(id:title:description:subtitle:createdAt:presentationOverride:actions:creationPreferences:origin:)
    /// @brief      Create an item using this list's default interface
    /// @details    Notes start with an empty body and no seeded checklists. Dividers remain Cards.
    ///             Existing Card creation keeps its established checklist defaults
    ///
    /// @param[in]  id                    Caller-allocated stable identity
    /// @param[in]  title                 Validated item title
    /// @param[in]  description           Optional supplied body
    /// @param[in]  subtitle              Supporting preview subtitle supplied by the creation draft
    /// @param[in]  createdAt             Creation time captured once for this new item
    /// @param[in]  presentationOverride  Explicit template kind; nil preserves the List default
    /// @param[in]  actions               Template actions; nil preserves ordinary Card checklist
    ///                                   defaults
    /// @param[in]  creationPreferences   Creation-only appearance and scheduling preferences
    ///                                   applied to new items
    /// @param[in]  origin                Origin (CardHistoryOrigin)
    ///
    /// @return     (KanbanCard) new record without modifying the list
    ///
    func makeItem(
        id:                   Int,
        title:                String,
        description:          String?                 = nil,
        subtitle:             String                  = "",
        createdAt:            Date                    = .now,
        presentationOverride: ItemPresentation?       = nil,
        actions:              [String]?               = nil,
        creationPreferences:  LocalProfilePreferences = PlanPreferencesStore.load(),
        origin:               CardHistoryOrigin       = .createdHere
    ) -> KanbanCard
    {
        let isDivider    = KanbanCard.isDividerTitle(title)     /* Whether the title creates a section separator */
        let presentation =                                      /* Current presentation style                    */
        isDivider
        ? ItemPresentation.card
        : (presentationOverride ?? newItemPresentation)         /* Item kind selected for the new record */
        let noteText = presentation == .note
            ? NoteCreationText.split(title, existingBody: description ?? "") : nil
        let descriptionText = presentation == .card && !isDivider
            ? CardCreationText.fromDescription(description ?? "") : nil
        let remainingDescription = descriptionText?.body ?? description
        let cardText = presentation == .card && !isDivider
            ? CardCreationText.split(title, existingBody: remainingDescription ?? "") : nil
        let itemTitle = noteText?.title ?? cardText?.title ?? title
        let itemDescription = noteText?.body ?? cardText?.body ?? remainingDescription
        let itemActions: [String]? = cardText != nil || descriptionText != nil
            ? (cardText?.actions ?? []) + (descriptionText?.actions ?? []) + (actions ?? [])
            : actions
        let numbered = cardText?.style == .numbered || descriptionText?.style == .numbered
        let checklistTitle = cardText?.checklistTitle ?? descriptionText?.checklistTitle
            ?? (numbered ? CardCreationText.defaultTitle : "Actions")
        let checklists: [KanbanChecklist]? =                    /* Owned checklist groups                */
        presentation == .note
        ? []
        : itemActions.map
        {
            titles in
            titles.isEmpty
            ? [] : [KanbanChecklist(title: checklistTitle, style: numbered ? .numbered : .standard, items: titles.map
                    {
                        KanbanChecklistItem(title: $0)
                    })]
        }


        var card = KanbanCard(          /* Card under consideration */
            id: id, word: KanbanCard.namedDividerHeading(itemTitle) ?? itemTitle, listTitle: self.title, isDivider: isDivider,
            checklists: checklists,
            descriptionOverride: presentation == .note ? (itemDescription ?? "") : itemDescription,
            subtitleOverride: subtitle.trimmingCharacters(in: .whitespacesAndNewlines),
            presentation: presentation,
            createdAt: createdAt
        )

        NewCardAppearanceDefaults.apply(to: &card, preferences: creationPreferences, origin: origin)
        return ChecklistCountCreationDefaults.card(card, parent: appearance?.showsChecklistCompletedCount ?? true)
    }


    ///
    /// @fcn        KanbanList.allCards
    /// @brief      Return active and archived cards together
    /// @details    Preserves active cards before archived cards in the combined snapshot
    ///
    /// @return     ([KanbanCard]) all cards retained by the list
    ///
    /// @post       The list's active and archived collections are unchanged
    ///
    var allCards: [KanbanCard]          /* All cards */
    {
        cards + archivedCards
    }                           /* Active and archived records retained by this list */


    ///
    /// @fcn        KanbanList.init(id:title:cards:archivedCards:newItemPresentation:creationPreferences:)
    /// @brief      Initialize a board list and its retained cards
    /// @details    Creates the list with active cards and an optional archived-card snapshot
    ///
    /// @param[in]  id                   Stable list identity
    /// @param[in]  title                Displayed list title
    /// @param[in]  cards                Active cards in the list
    /// @param[in]  archivedCards        Cards retained in this list's archive
    /// @param[in]  newItemPresentation  Interface for newly created items only
    /// @param[in]  creationPreferences  Creation preferences (LocalProfilePreferences)
    ///
    /// @return     (KanbanList) configured board list
    ///
    /// @post       The list is active; archive status defaults to false
    ///
    init(
        id:                  Int,
        title:               String,
        cards:               [KanbanCard],
        archivedCards:       [KanbanCard]     = [],
        newItemPresentation: ItemPresentation = .card,
        creationPreferences: LocalProfilePreferences = PlanPreferencesStore.load()
    )
    {
        self.id = id
        self.title = title
        self.cards = cards
        self.archivedCards = archivedCards
        self.defaultItemPresentation = newItemPresentation == .card ? nil : newItemPresentation
        var initialAppearance = ItemAppearance()
        initialAppearance.showsChecklistCompletedCount = creationPreferences.showsChecklistCompletedCount ?? true
        self.appearance = initialAppearance
    }


    ///
    /// Identifies persisted list fields used by the custom Codable implementation
    ///
    /// @section    Purpose
    ///     Preserve backward-compatible decoding when archived fields are absent
    ///
    private enum CodingKeys: String, CodingKey
    {
        case id, title, cards, archivedCards, retiredCardIDs, isArchived, defaultItemPresentation, subtitleOverride, appearance
    }


    ///
    /// @fcn        KanbanList.init(from:)
    /// @brief      Decode a current or older saved board list
    /// @details    Missing archive fields are initialized as empty and inactive
    ///
    /// @param[in]  decoder  Decoder containing the list snapshot
    ///
    /// @return     (KanbanList) decoded list with available archive data
    ///
    /// @throws     DecodingError when required list fields cannot be decoded
    ///
    init(from decoder: Decoder) throws
    {
        let container = try decoder.container(keyedBy: CodingKeys.self)         /* Keyed fields read from the persisted list */

        id = try container.decode(Int.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        subtitleOverride = try container.decodeIfPresent(String.self, forKey: .subtitleOverride)
        appearance = try container.decodeIfPresent(ItemAppearance.self, forKey: .appearance)

        if appearance?.isEmpty == true
        {
            appearance = nil
        }

        retiredCardIDs = try container.decodeIfPresent(Set<Int>.self, forKey: .retiredCardIDs) ?? []
        cards = try container.decode([KanbanCard].self, forKey: .cards)
        archivedCards = try container.decodeIfPresent([KanbanCard].self, forKey: .archivedCards) ?? []
        isArchived = try container.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
        defaultItemPresentation = try container.decodeIfPresent(ItemPresentation.self, forKey: .defaultItemPresentation)

        if defaultItemPresentation == .card
        {
            defaultItemPresentation = nil
        }
    }


    ///
    /// @fcn        KanbanList.encode(to:)
    /// @brief      Encode the list and any non-default archive state
    /// @details    Omits empty archived cards and a false archive flag from the encoded snapshot
    ///
    /// @param[in]  encoder  Encoder receiving the list snapshot
    ///
    /// @return     (Void) writes the list fields to the encoder
    ///
    /// @throws     EncodingError when list values cannot be encoded
    ///
    func encode(to encoder: Encoder) throws
    {
        var container = encoder.container(keyedBy: CodingKeys.self)     /* Keyed fields written for the persisted list */

        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encodeIfPresent(subtitleOverride, forKey: .subtitleOverride)
        try container.encodeIfPresent(appearance, forKey: .appearance)
        try container.encode(cards, forKey: .cards)
        if !retiredCardIDs.isEmpty {
            try container.encode(retiredCardIDs.sorted(), forKey: .retiredCardIDs)
        }
        try container.encodeIfPresent(defaultItemPresentation, forKey: .defaultItemPresentation)

        if !archivedCards.isEmpty
        {
            try container.encode(archivedCards, forKey: .archivedCards)
        }


        if isArchived
        {
            try container.encode(true, forKey: .isArchived)
        }
    }


    ///
    /// @fcn        KanbanList.archiveCompletedCards
    /// @brief      Move checked non-divider cards into the list archive
    /// @details    Leaves section dividers and unchecked cards in the active collection
    ///
    /// @return     (Void) updates this list's active and archived card arrays
    ///
    /// @post       Every checked non-divider card is retained in archivedCards
    ///
    mutating func archiveCompletedCards()
    {
        archivedCards.append(contentsOf: cards.filter
            {
                !$0.isSectionDivider && $0.isTitleChecked
            })
        cards.removeAll
        {
            !$0.isSectionDivider && $0.isTitleChecked
        }
    }


    ///
    /// @fcn        KanbanList.archiveCard(id:)
    /// @brief      Archive one active card by stable identity
    /// @details    Section dividers are not eligible for card archival
    ///
    /// @param[in]  cardID  Identity of the active card to archive
    ///
    /// @return     (Void) moves the matching card when present
    ///
    /// @post       Missing IDs and divider IDs leave the list unchanged
    ///
    mutating func archiveCard(id cardID: Int)
    {
        guard
        let index = cards.firstIndex(where:
            {                                           /* Position of the active card to archive */
                $0.id == cardID && !$0.isSectionDivider
            })
        else
        {
            return
        }


        archivedCards.append(cards.remove(at: index))
    }


    ///
    /// @fcn        KanbanList.restoreArchivedCard(id:)
    /// @brief      Restore one archived card to the active list
    /// @details    Appends the matching archived card to the active collection
    ///
    /// @param[in]  cardID  Identity of the archived card to restore
    ///
    /// @return     (Void) moves the matching card when present
    ///
    /// @post       A missing ID leaves the list unchanged
    ///
    mutating func restoreArchivedCard(id cardID: Int)
    {
        guard
        let index = archivedCards.firstIndex(where:
            {                                           /* Position of the archived card to restore */
                $0.id == cardID
            })
        else
        {
            return
        }


        cards.append(archivedCards.remove(at: index))
    }


    ///
    /// @fcn        KanbanList.subtitle
    /// @brief      Provide supporting copy for the list header
    /// @details    Uses saved supporting copy, then built-in List descriptions, then the legacy
    ///             identity-based subtitle
    ///
    /// @return     (String) supporting text shown beneath the list title
    ///
    /// @post       No list state is modified
    ///
    var subtitle: String        /* Supporting item text                */
    {                           /* Supporting text for the list header */
        if let subtitleOverride
        {
            return subtitleOverride
        }

        switch title
        {
        case "On the Table":
            return "Idea taking shape"
        case "In the Queue":
            return "Things you got started"
        case BrewSpace.title:
            return "Possibilities for another time"
        case "Scheduled":
            return "Upcoming activities"
        default:
            break
        }

        let subtitles = [       /* Supporting item text values */
                        "Ideas taking shape", "Ready for a little momentum", "Currently in progress",
                        "Nearly across the finish line", "Done, or at least confidently presented"
        ]                                                                                               /* List subtitle options */

        return subtitles[id % subtitles.count]
    }


    ///
    /// @fcn        KanbanList.edit(title:subtitle:)
    /// @brief      Validate and update editable list metadata
    /// @details    Rejects a blank proposed title before assigning the title and optional subtitle
    ///             override
    ///
    /// @param[in]  proposedTitle  Proposed list title, validated before assignment
    /// @param[in]  subtitle       Supporting subtitle text
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Explicit failures include `CocoaError(.validationMissingMandatoryProperty)`.
    ///             Errors from throwing dependencies propagate unless handled within this operation
    ///
    /// @note       Updates display metadata without replacing retained records or changing their
    ///             identities
    ///
    mutating func edit(title proposedTitle: String, subtitle: String?) throws
    {
        let trimmedTitle =                                                      /* Trimmed title */
            proposedTitle.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedTitle.isEmpty else
        {
            throw CocoaError(.validationMissingMandatoryProperty)
        }


        title = trimmedTitle
        subtitleOverride = subtitle?.trimmingCharacters(in: .whitespacesAndNewlines)

        for index in cards.indices
        {
            cards[index].listTitle = title
        }

        for index in archivedCards.indices
        {
            archivedCards[index].listTitle = title
        }
    }
}


///
/// Creates List items from multiline title input
///
/// @section    Purpose
///     Allocates owner-local identities, interprets divider syntax, and applies the requested
///     content, presentation, and creation defaults
///
extension KanbanList
{
    ///
    /// @fcn        KanbanList.makeItems(startingAt:titles:description:subtitle:presentation:actions:creationPreferences:origin:)
    /// @brief      Create a Card batch or one first-line-titled Note from multiline input
    /// @details    Allocates sequential IDs, interprets divider syntax, and applies supplied
    ///             content, actions, presentation, and creation preferences to the generated items
    ///
    /// @param[in]  id                   Starting numeric card ID or owner-local content identity
    /// @param[in]  titles               Multiline item-title input
    /// @param[in]  description          Optional description applied to the generated items
    /// @param[in]  subtitle             Supporting subtitle text
    /// @param[in]  presentation         Card, note, or board presentation selected by the caller
    /// @param[in]  actions              Action lines or contextual keyboard actions supplied by the
    ///                                  caller
    /// @param[in]  creationPreferences  User defaults to apply only to newly created items
    /// @param[in]  origin               Origin (CardHistoryOrigin)
    ///
    /// @return     ([KanbanCard]) newly allocated Card lines or one Note retaining subsequent lines
    ///             as its body
    ///
    func makeItems(
        startingAt id:       Int,
        titles:              String,
        description:         String?                 = nil,
        subtitle:            String                  = "",
        presentation:        ItemPresentation?       = nil,
        actions:             [String]?               = nil,
        creationPreferences: LocalProfilePreferences = PlanPreferencesStore.load(),
        origin:              CardHistoryOrigin       = .createdHere
    ) -> [KanbanCard]
    {
        if (presentation ?? newItemPresentation) == .note,
           !titles.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        {
            return [makeItem(id: id, title: titles.contains(where: \.isNewline)
                ? titles : titles.trimmingCharacters(in: .whitespacesAndNewlines),
                description: description, subtitle: subtitle,
                presentationOverride: .note, actions: actions, creationPreferences: creationPreferences,
                origin: origin)]
        }
        if (presentation ?? newItemPresentation) == .card,
           CardCreationText.split(titles) != nil
        {
            return [makeItem(id: id, title: titles, description: description, subtitle: subtitle,
                presentationOverride: .card, actions: actions, creationPreferences: creationPreferences,
                origin: origin)]
        }
        return MultilineEntry.titles(titles).enumerated().map
        {
            offset, title in
            makeItem(
                id: id + offset, title: title, description: description, subtitle: subtitle,
                presentationOverride: presentation, actions: actions, creationPreferences: creationPreferences, origin: origin)
        }
    }
}


extension KanbanList {
    ///
    /// @fcn        KanbanList.reservedCardMaximum(_:)
    /// @brief      Keep dangling Description and checklist links from being silently reassigned
    ///             when the highest numbered target is permanently deleted
    /// @details    Sets `maximum` before returning
    ///
    /// @param[in]  lists  Lists ([KanbanList])
    ///
    /// @return     (Int) reserved card maximum
    ///
    static func reservedCardMaximum(_ lists: [KanbanList]) -> Int {
        var maximum = -1
        visitReservedCardIDs(lists) { maximum = max(maximum, $0) }
        return maximum
    }


    ///
    /// @fcn        KanbanList.reservedCardIDs(_:)
    /// @brief      Moves can bring in any number, including a gap below the highest live ID
    /// @details    Uses `ids.insert`
    ///
    /// @param[in]  lists  Lists ([KanbanList])
    ///
    /// @return     (Set<Int>) reserved card I ds
    ///
    static func reservedCardIDs(_ lists: [KanbanList]) -> Set<Int> {
        var ids = Set<Int>()
        visitReservedCardIDs(lists) { ids.insert($0) }
        return ids
    }


    ///
    /// @fcn        KanbanList.visitReservedCardIDs(_:visit:)
    /// @brief      Handle visit reserved card I ds for KanbanList
    /// @details    Uses `checklist.items`, `item.retainedCardID` and `item.content`
    ///
    /// @param[in]  lists  Lists ([KanbanList])
    /// @param[in]  visit  Callback for visit
    ///
    /// @return     (Void) No return value
    ///
    private static func visitReservedCardIDs(_ lists: [KanbanList], visit: (Int) -> Void) {
        ///
        /// @fcn        KanbanList.visitReservedCardIDs.include(_:)
        /// @brief      Handle include for visitReservedCardIDs
        /// @details    Uses `visit`
        ///
        /// @param[in]  id  Identifier of the target
        ///
        /// @return     (Void) No return value
        ///
        func include(_ id: Int) {
            if id < Int.max - 10000 { visit(id) }
        }


        ///
        /// @fcn        KanbanList.visitReservedCardIDs.scan(_:)
        /// @brief      Handle scan for visitReservedCardIDs
        /// @details    Uses `checklist.items`, `item.retainedCardID` and `item.content`
        ///
        /// @param[in]  checklists  Checklists ([KanbanChecklist])
        ///
        /// @return     (Void) No return value
        ///
        func scan(_ checklists: [KanbanChecklist]) {
            for checklist in checklists {
                for item in checklist.items {
                    if let id = item.retainedCardID { include(id) }
                    if case .linkedCard(let id) = item.content { include(id) }
                    if let detail = item.retainedDetail { scan(detail.checklists) }
                }
            }
        }


        for list in lists {
            for id in list.retiredCardIDs { include(id) }
            for card in list.allCards {
                visit(card.id)
                scan(card.checklists)
                if let body = card.descriptionOverride, let runs = PlanRichText.runs(body) {
                    for run in runs {
                        if let link = run.destination, let id = DescriptionLink.targetNumber(link) { include(id) }
                    }
                }
            }
        }
    }
}
