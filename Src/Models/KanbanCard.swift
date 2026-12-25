// -------------------------------------------------------------------------------------------------
// @file       KanbanCard.swift
// @brief      Canonical Card, Note, and divider records
// @details    Retains content, scheduling, checklists, media, reactions, locks, and compatibility
//             fields and optional edit history independently of any one presentation
//
// -------------------------------------------------------------------------------------------------
import Foundation


///
/// Card outcome
///
/// @section    Purpose
///     Record how an activity ended or whether it remains open
///
enum CardOutcome: String, CaseIterable, Codable, Sendable
{
    case completed, missed, skipped, canceled, open

    ///
    /// @fcn        CardOutcome.title
    /// @brief      Resolve title for CardOutcome
    /// @details    Maps each case to its title, including `completed`, `missed` and `skipped`
    ///
    /// @return     (String) title
    ///
    var title: String {
        switch self {
        case .completed: "Completed"
        case .missed: "Missed"
        case .skipped: "Skipped"
        case .canceled: "Canceled"
        case .open: "Still open"
        }
    }

    ///
    /// @fcn        CardOutcome.symbol
    /// @brief      Resolve symbol for CardOutcome
    /// @details    Maps each case to its symbol, including `completed`, `missed` and `skipped`
    ///
    /// @return     (String) symbol
    ///
    var symbol: String {
        switch self {
        case .completed: "checkmark.circle"
        case .missed: "clock"
        case .skipped: "arrowshape.turn.up.right"
        case .canceled: "nosign"
        case .open: "circle"
        }
    }
}

///
/// Represents a retained Card, Note, or section divider
///
/// @section    Purpose
///     Preserves identity, writing, checklists, scheduling, attachments, appearance, and
///     compatibility fields; optional editing lock protects content without changing its
///     presentation kind
///
struct KanbanCard: Identifiable, Hashable, Codable, Sendable
{
    #if DEBUG
    var previewID: UUID? = nil
    #endif
    let id:                    Int              /* Stable numeric identifier for the card             */
    var metadata: CardMetadata?
    var editHistory: [CardEditRecord]? = nil    /* Saved content changes; absent on legacy records    */
    var completionEvents: [ItemCompletionEvent]? = nil /* Experiences; absent on legacy data */
    // nil means unmarked. An empty note records a miss without a reason.
    private(set) var missedNote: String? = nil

    ///
    /// @fcn        KanbanCard.isMissed
    /// @brief      Check whether KanbanCard is missed
    /// @details    Evaluates `missedNote != nil`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var isMissed: Bool { missedNote != nil }
    // Existing completion and Missed records remain authoritative. Only the two
    // additional decisions need a new field on disk.
    private(set) var decision: CardOutcome?

    ///
    /// @fcn        KanbanCard.outcome
    /// @brief      Resolve the Card's recorded outcome
    /// @details    Checks completion and missed status before resolving other decisions
    ///
    /// @return     (CardOutcome) outcome
    ///
    var outcome: CardOutcome {
        if isTitleChecked { return .completed }
        if isMissed { return .missed }
        return decision ?? .open
    }

    ///
    /// @fcn        KanbanCard.closedWithoutCompletion
    /// @brief      Check the closed without completion condition for KanbanCard
    /// @details    Evaluates `isMissed || decision != nil`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var closedWithoutCompletion: Bool { isMissed || decision != nil }

    ///
    /// @fcn        KanbanCard.isOutsideActivePlan
    /// @brief      Check whether KanbanCard is outside active plan
    /// @details    Evaluates `isInactive || closedWithoutCompletion`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var isOutsideActivePlan: Bool { isInactive || closedWithoutCompletion }

    ///
    /// @fcn        KanbanCard.setOutcome(_:note:)
    /// @brief      Set outcome for KanbanCard
    /// @details    Requires `!isEditingLocked, !isSectionDivider` before continuing
    ///
    /// @param[in]  value  Input value
    /// @param[in]  note   Note (String?)
    ///
    /// @return     (Void) No return value
    ///
    mutating func setOutcome(_ value: CardOutcome, note: String? = nil)
    {
        guard !isEditingLocked, !isSectionDivider else { return }
        guard value != outcome || (value == .open && isInactive) else { return }
        isTitleChecked = value == .completed
        missedNote = value == .missed ? (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines) : nil
        decision = value == .skipped || value == .canceled ? value : nil
        if value == .open { isInactive = false }
    }


    ///
    /// @fcn        KanbanCard.copyResolution(from:)
    /// @brief      Copy resolution for KanbanCard
    /// @details    Sets `missedNote` and `decision` before returning
    ///
    /// @param[in]  source  Source (KanbanCard)
    ///
    /// @return     (Void) No return value
    ///
    mutating func copyResolution(from source: KanbanCard)
    {
        missedNote = source.missedNote
        decision = source.decision
    }


    ///
    /// @fcn        KanbanCard.setMissedNote(_:)
    /// @brief      Set missed note
    /// @details    Requires `!isTitleChecked, !isSectionDivider, !isEditingLocked` before
    ///             continuing
    ///
    /// @param[in]  note  Note (String?)
    ///
    /// @return     (Void) No return value
    ///
    mutating func setMissedNote(_ note: String?)
    {
        guard !isTitleChecked, !isSectionDivider, !isEditingLocked else { return }
        if note != nil { decision = nil }
        missedNote = note?.trimmingCharacters(in: .whitespacesAndNewlines)
    }


    ///
    /// @fcn        KanbanCard.clearResolution
    /// @brief      Clear resolution for KanbanCard
    /// @details    Sets `missedNote` and `decision` before returning
    ///
    /// @return     (Void) No return value
    ///
    mutating func clearResolution() { missedNote = nil; decision = nil }


    private var inactive: Bool? = nil

    ///
    /// @fcn        KanbanCard.isInactive
    /// @brief      Check whether KanbanCard is inactive
    /// @details    Sets `inactive` before returning
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var isInactive: Bool
    {
        get { inactive == true }
        set { inactive = newValue ? true : nil }
    }
    var planReminder: PlanItemReminder? = nil
    var todayFocusTitle: String? = nil

    ///
    /// @fcn        KanbanCard.resolvedTodayFocusTitle
    /// @brief      Resolve resolved today focus title for KanbanCard
    /// @details    Uses `todayFocusTitle?.trimmingCharacters`
    ///
    /// @return     (String) resolved today focus title
    ///
    var resolvedTodayFocusTitle: String
    {
        let title = todayFocusTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return title.isEmpty ? word : title
    }

    var word:                  String           /* Display word shown as the card's title             */
    var listTitle:             String           /* Name of the list where the card resides            */
    var isDivider:             Bool             /* Whether this item is a movable section divider     */

    ///
    /// @fcn        KanbanCard.isTitleChecked
    /// @brief      Check whether KanbanCard is title checked
    /// @details    Uses `completionEvents?.indices.last`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var isTitleChecked: Bool
    {
        didSet
        {
            if isTitleChecked && !oldValue && !isSectionDivider
            {
                clearResolution()
                completionEvents = (completionEvents ?? []) + [
                    ItemCompletionEvent(completedAt: .now)
                ]
            }
            else if !isTitleChecked && oldValue && !isSectionDivider
            {
                if completionEvents?.isEmpty != false
                {
                    completionEvents = [ItemCompletionEvent(completedAt: nil)]
                }
                if let index = completionEvents?.indices.last
                {
                    completionEvents?[index].reopenedAt = .now
                }
            }
        }
    }
    private var editingLocked: Bool? = nil      /* Missing means editable for older saved records     */

    ///
    /// @fcn        KanbanCard.isEditingLocked
    /// @brief      Check whether KanbanCard is editing locked
    /// @details    Sets `editingLocked` before returning
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var isEditingLocked: Bool           /* Editing Locked state */
    {
        get
        {
            editingLocked == true
        }

        set
        {
            editingLocked = newValue ? true : nil
        }
    }

    var members:  [CardAssignee]        /* Registered and manual card assignments    */
    var labelIDs: [String]              /* Stable IDs of labels assigned to the card */

    // A generated activity retains its intention independently of its live schedule.
    var routineOrigin: RoutineOrigin?
    var startSchedule = PlenactSchedule()

    ///
    /// @fcn        KanbanCard.startDate
    /// @brief      Start date for KanbanCard
    /// @details    Sets `startSchedule.date` before returning
    ///
    /// @return     (Date?) start date when available
    ///
    var startDate: Date? {
        get { startSchedule.date }
        set { startSchedule.date = newValue }
    }
    var locationOptions: [String]?
    var location:            String?                    /* Optional place name or address opened in the preferred maps app */
    var finishSchedule = PlenactSchedule()

    ///
    /// @fcn        KanbanCard.dueDate
    /// @brief      Resolve due date for KanbanCard
    /// @details    Sets `finishSchedule.date` before returning
    ///
    /// @return     (Date?) due date when available
    ///
    var dueDate: Date? {
        get { finishSchedule.date }
        set { finishSchedule.date = newValue }
    }
    let createdAt:           Date?                      /* Unknown for records created before timestamp support            */
    var descriptionOverride: String?                    /* Optional user-edited description                                */

    ///
    /// @fcn        KanbanCard.startDateKind
    /// @brief      Start date kind
    /// @details    Sets `startSchedule.kind` before returning
    ///
    /// @return     (CardDateKind) start date kind
    ///
    var startDateKind: CardDateKind {
        get { startSchedule.kind }
        set { startSchedule.kind = newValue }
    }

    ///
    /// @fcn        KanbanCard.dueDateKind
    /// @brief      Resolve due date kind for KanbanCard
    /// @details    Sets `finishSchedule.kind` before returning
    ///
    /// @return     (CardDateKind) due date kind
    ///
    var dueDateKind: CardDateKind {
        get { finishSchedule.kind }
        set { finishSchedule.kind = newValue }
    }
    var showsDueDateInList:  Bool                       /* Due Date In List visibility                                     */
    var sectionLayout:       CardSectionLayout?         /* Section layout                                                  */
    var subtitleOverride:    String?                    /* Optional user-edited board subtitle                             */

    var checklists:               [KanbanChecklist]     /* List of checklists associated with the card */
    var showsReactionsInPreviews: Bool? = nil           /* Reactions In Previews visibility            */

    ///
    /// @fcn        KanbanCard.previewReactions
    /// @brief      Resolve preview reactions for KanbanCard
    /// @details    Returns `showsReactionsInPreviews != false && !isSectionDivider ? reactions ??
    ///             [] : []`
    ///
    /// @return     ([ItemEmojiReaction]) preview reactions
    ///
    var previewReactions:         [ItemEmojiReaction]           /* Preview reactions */
    {
        showsReactionsInPreviews != false && !isSectionDivider ? reactions ?? [] : []
    }

    var reactions:         [ItemEmojiReaction]? = nil           /* Stored item reactions                                   */
    var comments:          [KanbanComment]                      /* Comments posted to the card's activity                  */
    var attachments:       [KanbanAttachment]?                  /* Photo attachments stored with the card                  */
    var coverAttachmentID: UUID?                                /* Explicitly chosen photo; nil disables this card's cover */
    var appearance:        ItemAppearance? = nil                /* Resolved appearance choices                             */

    var dismissedActivityIDs:     Set<String>                   /* Generated activity entries removed by the user        */
    var listDisplayFormat:        ItemDisplayFormat? = nil      /* Explicit override; nil preserves legacy rendering     */
    private var itemPresentation: ItemPresentation?             /* Optional persisted item kind for legacy compatibility */


    ///
    /// @fcn        KanbanCard.acceptsContentUpdate(_:)
    /// @brief      Reject content changes to a locked item while allowing an explicit unlock
    /// @details    Editable items accept normal owner updates. A locked item accepts an unchanged
    ///             snapshot or a snapshot differing only by its cleared lock flag, preventing stale
    ///             editors from modifying content as part of unlocking. Structural movement uses
    ///             replacingLocation and retains the lock
    ///
    /// @param[in]  updated  Proposed complete card value for this owner
    ///
    /// @return     (Bool) whether the proposed edit respects the current lock
    ///
    func acceptsContentUpdate(_ updated: KanbanCard) -> Bool
    {
        guard isEditingLocked else
        {
            return true
        }

        var unlocked = self     /* Unlocked operation value */

        unlocked.isEditingLocked = false

        var candidate = updated         /* Candidate under validation */

        candidate.editHistory = editHistory

        return candidate == self || candidate == unlocked
    }


    ///
    /// @fcn        KanbanCard.presentation
    /// @brief      Missing presentation remains a Card; the default needs no new persisted key
    /// @details    Sets `itemPresentation` and `listDisplayFormat` before returning
    ///
    /// @return     (ItemPresentation) presentation
    ///
    var presentation: ItemPresentation          /* Current presentation style                        */
    {                                           /* Effective item kind with the legacy Card fallback */
        get
        {
            itemPresentation ?? .card
        }

        set
        {
            itemPresentation = newValue == .card ? nil : newValue

            if listDisplayFormat == .card || listDisplayFormat == .note
            {
                listDisplayFormat = newValue == .note ? .note : .card
            }
        }
    }


    ///
    /// @fcn        KanbanCard.displayFormat
    /// @brief      Explicit choices override historical dash titles without modifying retained
    ///             content
    /// @details    Uses `Self.isDividerTitle`
    ///
    /// @return     (ItemDisplayFormat) display format
    ///
    var displayFormat: ItemDisplayFormat        /* Display format */
    {
        get
        {
            listDisplayFormat
            ?? ((isDivider || Self.isDividerTitle(word)) ? .divider : (presentation == .note ? .note : .card))
        }

        set
        {
            if newValue == .card || newValue == .note || newValue == .title || newValue == .text
            {
                presentation = newValue == .card ? .card : .note
            }

            if newValue == .divider { clearResolution() }
            listDisplayFormat = newValue
        }
    }


    ///
    /// @fcn        KanbanCard.replacingLocation(id:listTitle:creationDate:)
    /// @brief      Rebuild the same complete card under a destination-local identity and List title
    /// @details    Retains all supporting fields and the selected Card/Note presentation
    ///
    /// @param[in]  id            Identity allocated by the destination collection
    /// @param[in]  listTitle     Name of the destination List
    /// @param[in]  creationDate  Creation date (Date?)
    ///
    /// @return     (KanbanCard) complete record with only its location identity changed
    ///
    func replacingLocation(id: Int, listTitle: String, creationDate: Date? = nil) -> KanbanCard
    {
        var result = KanbanCard(
            id: id,
            word: word,
            listTitle: listTitle,
            isDivider: isDivider,
            isTitleChecked: isTitleChecked,
            startDate: startDate,
            dueDate: dueDate,
            checklists: checklists,
            comments: comments,
            members: members,
            labelIDs: labelIDs,
            attachments: attachments,
            coverAttachmentID: coverAttachmentID,
            dismissedActivityIDs: dismissedActivityIDs,
            descriptionOverride: descriptionOverride,
            subtitleOverride: subtitleOverride,
            todayFocusTitle: todayFocusTitle,
            presentation: presentation,
            createdAt: creationDate ?? createdAt,
            appearance: appearance,
            listDisplayFormat: listDisplayFormat,
            sectionLayout: sectionLayout,
            showsDueDateInList: showsDueDateInList,
            startDateKind: startDateKind,
            dueDateKind: dueDateKind,
            reactions: reactions,
            showsReactionsInPreviews: showsReactionsInPreviews,
            isEditingLocked: isEditingLocked,
            editHistory: editHistory,
            location: location, locationOptions: locationOptions, completionEvents: completionEvents, planReminder: planReminder,
            isInactive: isInactive
        )
        if creationDate != nil, var rule = result.planReminder?.recurrence {
            rule.completed.removeAll()
            rule.responseID = nil
            rule.recordsResponses = nil
            rule.responseDelay = nil
            result.planReminder?.recurrence = rule
        }
        result.metadata = creationDate == nil ? metadata : metadata?.copied
        if creationDate == nil { result.copyResolution(from: self) }
        result.routineOrigin = creationDate == nil ? routineOrigin : nil
        result.startSchedule = startSchedule
        result.finishSchedule = finishSchedule
        return result
    }


    ///
    /// @fcn        KanbanCard.coverAttachment
    /// @brief      Resolve the explicitly selected photo without automatic fallback
    /// @details    Missing attachments, nonphotos, and dividers do not produce a cover
    ///
    /// @return     (KanbanAttachment?) selected photo metadata
    ///
    var coverAttachment: KanbanAttachment?              /* Cover attachment                                             */
    {                                                   /* Valid featured photo resolved from this record's attachments */
        guard !isSectionDivider, let coverAttachmentID
        else
        {               /* Identity of the requested featured attachment                */
            return nil
        }


        return attachments?.first
        {
            $0.id == coverAttachmentID && $0.kind == .photo
        }
    }


    ///
    /// @fcn        KanbanCard.attachmentsExcludingCover
    /// @brief      Resolve attachments excluding cover for KanbanCard
    /// @details    Sets `displayedCoverID` before returning
    ///
    /// @return     ([KanbanAttachment]) attachments excluding cover
    ///
    var attachmentsExcludingCover: [KanbanAttachment]           /* Attachments excluding cover                      */
    {                                                           /* Gallery records without the valid featured cover */
        let displayedCoverID = coverAttachment?.id      /* Featured attachment omitted from the gallery     */

        return (attachments ?? []).filter
        {
            $0.id != displayedCoverID
        }
    }


    ///
    /// @fcn        KanbanCard.galleryPhotos
    /// @brief      Resolve gallery photos for KanbanCard
    /// @details    Uses `attachmentsExcludingCover.filter`
    ///
    /// @return     ([KanbanAttachment]) gallery photos
    ///
    var galleryPhotos: [KanbanAttachment]       /* Gallery photos */
    {
        attachmentsExcludingCover.filter
        {
            $0.kind == .photo
        }
    }


    ///
    /// @fcn        KanbanCard.setPhotoCaption(_:for:)
    /// @brief      Update a particular photo attachment's caption
    /// @details    Validates the photo identity and normalizes caption input before changing the
    ///             attachment array; invalid targets throw
    ///
    /// @param[in]  caption  Proposed photo caption text
    /// @param[in]  id       Stable draft or objective identity
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Explicit failures include `CocoaError(.validationMissingMandatoryProperty)`.
    ///             Errors from throwing dependencies propagate unless handled within this operation
    ///
    mutating func setPhotoCaption(_ caption: String, for id: UUID) throws
    {
        guard var current = attachments,
        let index = current.firstIndex(where:
            {
                $0.id == id && $0.kind == .photo
            })
        else
        {
            throw CocoaError(.validationMissingMandatoryProperty)
        }

        let text =                                                      /* Text being processed */
            caption.trimmingCharacters(in: .whitespacesAndNewlines)

        current[index].caption = text.isEmpty ? nil : text
        attachments = current
    }


    ///
    /// @fcn        KanbanCard.reorderGalleryPhotos(_:)
    /// @brief      Apply a validated photo-gallery order
    /// @details    Requires the supplied photo IDs to match the gallery contents and preserves
    ///             nonphoto attachments
    ///
    /// @param[in]  orderedIDs  Photo identities in the requested complete gallery order
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Explicit failures include `CocoaError(.validationMissingMandatoryProperty)`.
    ///             Errors from throwing dependencies propagate unless handled within this operation
    ///
    mutating func reorderGalleryPhotos(_ orderedIDs: [UUID]) throws
    {
        let photos = galleryPhotos      /* Photo selections or gallery entries */

        guard orderedIDs.count == photos.count,
        Set(orderedIDs).count == orderedIDs.count,
        Set(orderedIDs) == Set(photos.map(\.id)),
        var current = attachments
        else
        {
            throw CocoaError(.validationMissingMandatoryProperty)
        }

        let byID = Dictionary(uniqueKeysWithValues: photos.map          /* By ID                      */
            {
                ($0.id, $0)
            })
        let slots = current.indices.filter                              /* Available layout positions */
        {
            current[$0].kind == .photo && current[$0].id != coverAttachment?.id
        }

        for (slot, id) in zip(slots, orderedIDs)
        {
            guard let photo = byID[id] else
            {
                throw CocoaError(.validationMissingMandatoryProperty)
            }

            current[slot] = photo
        }

        attachments = current
    }


    ///
    /// @fcn        KanbanCard.setCover(_:)
    /// @brief      Select an attached photo or disable the cover without removing media
    /// @details    Rejects nonphoto/missing identities and preserves the prior selection on error
    ///
    /// @param[in]  id  Attached photo identity, or nil to remove the cover
    ///
    /// @return     (Void) select an attached photo or disable the cover without removing media
    ///
    /// @throws     Validation error for an unavailable photo or divider
    ///
    mutating func setCover(_ id: UUID?) throws
    {
        if let id
        {                               /* Requested attachment identity to validate as a cover */
            guard !isSectionDivider,
            attachments?.contains(where:
                {
                    $0.id == id && $0.kind == .photo
                }) == true
            else
            {
                throw CocoaError(.validationMissingMandatoryProperty)
            }
        }


        coverAttachmentID = id
    }


    ///
    /// @fcn        KanbanCard.useLibraryCover(_:)
    /// @brief      Attach and select a bundled illustration without replacing personal photos
    /// @details    Reuses an existing matching attachment; repeat selection does not create
    ///             duplicates
    ///
    /// @param[in]  image  Explicit user-selected library illustration
    ///
    /// @return     (Void) attach and select a bundled illustration without replacing personal
    ///             photos
    ///
    /// @throws     Validation error for a divider; original card remains unchanged
    ///
    mutating func useLibraryCover(_ image: ExampleCoverImage) throws
    {
        guard !isSectionDivider else
        {
            throw CocoaError(.validationMissingMandatoryProperty)
        }


        let attachment =        /* Owned attachment content */
        attachments?.first
        {
            $0.exampleImage == image && $0.kind == .photo
        }                                                       /* Existing photo matching the requested example cover */

        ?? KanbanAttachment(mediaKind: .photo, exampleImage: image)

        if !(attachments ?? []).contains(where:
            {
                $0.id == attachment.id
            })
        {
            if attachments == nil
            {
                attachments = []
            }

            attachments?.append(attachment)
        }


        try setCover(attachment.id)
    }


    ///
    /// @fcn        KanbanCard.removeAttachment(_:)
    /// @brief      Remove attachment metadata and clear only its selected cover
    /// @details    Does not delete files or automatically select another attached photo
    ///
    /// @param[in]  id  Attachment identity belonging to this card
    ///
    /// @return     (Void) remove attachment metadata and clear only its selected cover
    ///
    mutating func removeAttachment(_ id: UUID)
    {
        attachments?.removeAll
        {
            $0.id == id
        }

        if coverAttachmentID == id
        {
            coverAttachmentID = nil
        }

        if appearance?.headerPhoto?.attachmentID == id
        {
            var updated = appearance ?? ItemAppearance()
            updated.headerPhoto = nil
            appearance = updated.isEmpty ? nil : updated
        }
    }


    ///
    /// @fcn        KanbanCard.isSectionDivider
    /// @brief      Determine whether this card represents a section divider
    /// @details    Explicit display format overrides the legacy divider flag and dash title
    ///
    /// @return     (Bool) whether the card should render and behave as a divider
    ///
    /// @post       Card state remains unchanged
    ///
    var isSectionDivider: Bool          /* Section Divider state                                 */
    {                                   /* Effective separator display, including legacy records */
        displayFormat == .divider
    }


    ///
    /// @fcn        KanbanCard.namedDividerHeading(_:)
    /// @brief      Extract a heading from supported named-divider syntax
    /// @details    Trims input, requires at least three supported dash characters followed by
    ///             whitespace, and returns the remaining nonempty heading without changing the
    ///             title
    ///
    /// @param[in]  title  Candidate card title
    ///
    /// @return     (String?) trimmed section heading, or nil when named-divider syntax does not
    ///             match
    ///
    static func namedDividerHeading(_ title: String) -> String?
    {
        let trimmed =                                                   /* Trimmed operation value */
            title.trimmingCharacters(in: .whitespacesAndNewlines)

        guard let space = trimmed.firstIndex(where:
            {
                $0.isWhitespace
            }) else
        {
            return nil
        }

        let marker = trimmed[..<space]                          /* Marker operation value */
        let dashes = CharacterSet(charactersIn: "-‐‑‒–—―−")     /* Dashes operation value */

        guard marker.count >= 3, marker.unicodeScalars.allSatisfy(
            {
                dashes.contains($0)
            }) else
        {
            return nil
        }

        let heading =                                                           /* Section heading text */
            trimmed[space...].trimmingCharacters(in: .whitespacesAndNewlines)

        return heading.isEmpty ? nil : heading
    }


    ///
    /// @fcn        KanbanCard.isSectionHeader
    /// @brief      Check whether KanbanCard is section header
    /// @details    Evaluates `isSectionDivider && (appearance?.sectionHeader ?? (sectionHeading !=
    ///             nil))`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var isSectionHeader: Bool
    {
        isSectionDivider && (appearance?.sectionHeader ?? (sectionHeading != nil))
    }

    ///
    /// @fcn        KanbanCard.visibleSectionHeading
    /// @brief      Resolve visible section heading for KanbanCard
    /// @details    Returns `isSectionHeader && appearance?.showsSectionTitle != false ?
    ///             sectionHeading : nil`
    ///
    /// @return     (String?) visible section heading when available
    ///
    var visibleSectionHeading: String?
    {
        isSectionHeader && appearance?.showsSectionTitle != false ? sectionHeading : nil
    }

    ///
    /// @fcn        KanbanCard.sectionHeading
    /// @brief      Resolve section heading for KanbanCard
    /// @details    Requires `isSectionDivider` before continuing
    ///
    /// @return     (String?) section heading when available
    ///
    var sectionHeading: String?         /* Section heading */
    {
        guard isSectionDivider else
        {
            return nil
        }

        if let heading = Self.namedDividerHeading(word)
        {
            return heading
        }

        let trimmed =                                                   /* Trimmed operation value */
            word.trimmingCharacters(in: .whitespacesAndNewlines)

        return trimmed.isEmpty || Self.isDividerTitle(trimmed) ? nil : trimmed
    }


    ///
    /// @fcn        KanbanCard.isDividerTitle(_:)
    /// @brief      Recognize the divider entry syntax
    /// @details    Trims the input before checking the dash-based syntax used to create plain and
    ///             named dividers
    ///
    /// @param[in]  title  Display title or proposed title text
    ///
    /// @return     (Bool) true for named-divider syntax or a supported plain dash separator
    ///
    static func isDividerTitle(_ title: String) -> Bool
    {
        if namedDividerHeading(title) != nil
        {
            return true
        }

        let trimmedTitle   = title.trimmingCharacters(in: .whitespacesAndNewlines)      /* Title without surrounding spaces */
        let dashCharacters = CharacterSet(charactersIn: "-‐‑‒–—―−")                     /* Accepted divider dash characters */

        guard !trimmedTitle.isEmpty,
        trimmedTitle.unicodeScalars.allSatisfy(
            {
                dashCharacters.contains($0)
            })
        else
        {
            return false
        }


        return trimmedTitle.unicodeScalars.count >= 2 || trimmedTitle.contains("–") || trimmedTitle.contains(
            "—"
        )
        || trimmedTitle.contains("―")
    }


    ///
    /// @fcn        KanbanCard.init(id:word:listTitle:isDivider:isTitleChecked:startDate:dueDate:checklists:comments:members:labelIDs:attachments:coverAttachmentID:dismissedActivityIDs:descriptionOverride:subtitleOverride:todayFocusTitle:presentation:createdAt:appearance:listDisplayFormat:sectionLayout:showsDueDateInList:startDateKind:dueDateKind:reactions:showsReactionsInPreviews:isEditingLocked:editHistory:location:locationOptions:completionEvents:planReminder:isInactive:)
    /// @brief      Initialize a kanban card with its core identity and state
    /// @details    Creates a board card with a stable identifier, displayed word, list membership,
    ///             and the per-card title checkbox state used in the detail view
    ///
    /// @param[in]  id                        Stable numeric identifier for the card
    /// @param[in]  word                      Display word shown as the card's title
    /// @param[in]  listTitle                 Name of the list where the card resides
    /// @param[in]  isDivider                 Whether this item is a section divider
    /// @param[in]  isTitleChecked            Whether the card's main title checkbox is selected
    /// @param[in]  startDate                 Optional start date for the card
    /// @param[in]  dueDate                   Optional due date for the card
    /// @param[in]  checklists                Checklist groups; nil selects the seeded defaults
    /// @param[in]  comments                  Activity comments associated with the card
    /// @param[in]  members                   Registered and manual card assignments
    /// @param[in]  labelIDs                  Stable identifiers of assigned labels
    /// @param[in]  attachments               Optional photo attachment metadata
    /// @param[in]  coverAttachmentID         Explicit cover photo identity; nil keeps the card
    ///                                       text-only
    /// @param[in]  dismissedActivityIDs      Generated activity entries dismissed by the user
    /// @param[in]  descriptionOverride       Optional user-edited description
    /// @param[in]  subtitleOverride          Optional user-edited Board subtitle
    /// @param[in]  todayFocusTitle           Today focus title (String?)
    /// @param[in]  presentation              Card or writing-first Note interface
    /// @param[in]  createdAt                 Known creation time; nil preserves unknown legacy
    ///                                       dates
    /// @param[in]  appearance                Optional item-specific appearance overrides
    /// @param[in]  listDisplayFormat         Optional explicit List preview format, leaving nil to
    ///                                       inherit the item presentation
    /// @param[in]  sectionLayout             Optional retained ordering and visibility of detail
    ///                                       sections
    /// @param[in]  showsDueDateInList        Optional per-item due-date preview override
    /// @param[in]  startDateKind             Optional date-only or date-and-time interpretation of
    ///                                       the start value
    /// @param[in]  dueDateKind               Optional date-only or date-and-time interpretation of
    ///                                       the due value
    /// @param[in]  reactions                 Retained authored emoji reactions for the item
    /// @param[in]  showsReactionsInPreviews  Optional override controlling reaction summaries in
    ///                                       List previews
    /// @param[in]  isEditingLocked           Whether content editing is protected until explicitly
    ///                                       unlocked
    /// @param[in]  editHistory               Edit history ([CardEditRecord]?)
    /// @param[in]  location                  Optional place name or address; blank values mean no
    ///                                       location
    /// @param[in]  locationOptions           Location options ([String]?)
    /// @param[in]  completionEvents          Completion events ([ItemCompletionEvent]?)
    /// @param[in]  planReminder              Plan reminder (PlanItemReminder?)
    /// @param[in]  isInactive                Is inactive (Bool)
    ///
    /// @return     (KanbanCard) configured card instance
    ///
    /// @pre        Supplied values are valid for the caller's Board state
    /// @post       The card retains supplied values; nil checklists receive the default groups
    ///
    init(
        id:                       Int,
        word:                     String,
        listTitle:                String,
        isDivider:                Bool                 = false,
        isTitleChecked:           Bool                 = false,
        startDate:                Date?                = nil,
        dueDate:                  Date?                = nil,
        checklists:               [KanbanChecklist]?   = nil,
        comments:                 [KanbanComment]      = [],
        members:                  [CardAssignee]       = [],
        labelIDs:                 [String]             = [],
        attachments:              [KanbanAttachment]?  = nil,
        coverAttachmentID:        UUID?                = nil,
        dismissedActivityIDs:     Set<String>          = [],
        descriptionOverride:      String?              = nil,
        subtitleOverride:         String?              = nil,
        todayFocusTitle:           String?              = nil,
        presentation:             ItemPresentation     = .card,
        createdAt:                Date?                = nil,
        appearance:               ItemAppearance?      = nil,
        listDisplayFormat:        ItemDisplayFormat?   = nil,
        sectionLayout:            CardSectionLayout?   = nil,
        showsDueDateInList:       Bool?                = nil,
        startDateKind:            CardDateKind         = .date,
        dueDateKind:              CardDateKind         = .date,
        reactions:                [ItemEmojiReaction]? = nil,
        showsReactionsInPreviews: Bool?                = nil,
        isEditingLocked:          Bool                 = false,
        editHistory:              [CardEditRecord]?    = nil,
        location:                 String?              = nil,
        locationOptions:          [String]?            = nil,
        completionEvents:         [ItemCompletionEvent]? = nil,
        planReminder:             PlanItemReminder? = nil,
        isInactive:               Bool = false
    )
    {
        self.inactive = isInactive ? true : nil
        self.planReminder = planReminder
        self.completionEvents = completionEvents?.isEmpty == true ? nil : completionEvents
        self.editHistory = editHistory
        self.location = CardLocation.normalized(location)
        let choices = CardLocationChoices.values(active: location, alternatives: locationOptions ?? [])
        self.locationOptions = choices.count > 1 ? choices : nil
        self.editingLocked = isEditingLocked ? true : nil
        self.showsReactionsInPreviews = showsReactionsInPreviews
        self.reactions = reactions?.isEmpty == true ? nil : reactions
        self.id = id                                                    /* Stable numeric identifier for the card             */
        self.word = word                                                /* Display word shown as the card's title             */
        self.listTitle = listTitle                                      /* Name of the list where the card resides            */
        self.isDivider = isDivider                                      /* Whether this item renders as a section divider     */
        self.isTitleChecked = isTitleChecked                            /* Whether the card's main title checkbox is selected */
        self.startSchedule.date = startDate                                      /* Optional start date for the card                   */
        self.startSchedule.kind = startDateKind
        self.finishSchedule.kind = dueDateKind
        self.showsDueDateInList = showsDueDateInList ?? Self.defaultDueDateVisibility()
        self.finishSchedule.date = dueDate                                                          /* Optional due date for the card                     */
        self.createdAt = createdAt
        self.comments = comments                        /* Array of comments associated with the card */
        self.members = members                          /* Names of users assigned to the card        */
        self.labelIDs = labelIDs                        /* Stable IDs of labels assigned to the card  */
        self.attachments = attachments                  /* Photo attachment metadata for the card     */
        self.coverAttachmentID = coverAttachmentID
        self.dismissedActivityIDs = dismissedActivityIDs        /* Set of activity IDs that were dismissed by user */
        self.descriptionOverride = descriptionOverride          /* Optional user-edited description                */
        self.todayFocusTitle = todayFocusTitle
        self.subtitleOverride = subtitleOverride                /* Optional user-edited subtitle                   */

        let retainedPresentation =                              /* Retained presentation */
        [.note, .title, .text].contains(listDisplayFormat)
        ? ItemPresentation.note : (listDisplayFormat == .card ? .card : presentation)

        self.itemPresentation = retainedPresentation == .card ? nil : retainedPresentation
        self.appearance = appearance?.isEmpty == true ? nil : appearance
        self.sectionLayout = sectionLayout
        self.listDisplayFormat = listDisplayFormat
        self.checklists =
        checklists ?? [
            KanbanChecklist(
                title: "Focus",
                items: [
                                            "Gather the important bits", "Make it look intentional",
                                            "Celebrate the surprisingly good result"
                ], completed: id % 4),
            KanbanChecklist(
                title: "Plan", items: ["Choose the next useful step", "Stop building",
                    "Start producing"],
                completed: 1),
            KanbanChecklist(title: "Routine", items: ["Home", "Gym", "Work"])
        ]
    }


    ///
    /// @fcn        KanbanCard.init(from:)
    /// @brief      Decode current typed assignments or migrate legacy member strings
    /// @details    Existing `[String]` members become manual assignees; typed directory references
    ///             retain their stable user IDs
    ///
    /// @param[in]  decoder  Decoder containing a current or previously saved Board card
    ///
    /// @return     (KanbanCard) decoded card with preserved member assignments
    ///
    /// @throws     DecodingError when required card identity or content is invalid
    ///
    init(from decoder: Decoder) throws
    {
        let container = try decoder.container(keyedBy: CodingKeys.self)         /* Card fields                        */
        let decodedMembers: [CardAssignee]                                      /* Typed or migrated card assignments */

        if let typedMembers = try? container.decode([CardAssignee].self, forKey: .members)
        {                                                                                       /* Current typed representation */
            decodedMembers = typedMembers       /* Keep registered identity references */
        }
        else
        {
            let legacyMembers = try container.decodeIfPresent([String].self, forKey: .members) ?? []    /* Legacy names */

            decodedMembers = legacyMembers.map(CardAssignee.manual)     /* Migrate old names as manual entries */
        }


        self.init(
            id: try container.decode(Int.self, forKey: .id),
            word: try container.decode(String.self, forKey: .word),
            listTitle: try container.decode(String.self, forKey: .listTitle),
            isDivider: try container.decodeIfPresent(Bool.self, forKey: .isDivider) ?? false,
            isTitleChecked: try container.decodeIfPresent(Bool.self, forKey: .isTitleChecked) ?? false,
            startDate: try container.decodeIfPresent(Date.self, forKey: .startDate),
            dueDate: try container.decodeIfPresent(Date.self, forKey: .dueDate),
            checklists: try container.decodeIfPresent([KanbanChecklist].self, forKey: .checklists),
            comments: try container.decodeIfPresent([KanbanComment].self, forKey: .comments) ?? [],
            members: decodedMembers,
            labelIDs: try container.decodeIfPresent([String].self, forKey: .labelIDs) ?? [],
            attachments: try container.decodeIfPresent([KanbanAttachment].self, forKey: .attachments),
            coverAttachmentID: try container.decodeIfPresent(UUID.self, forKey: .coverAttachmentID),
            dismissedActivityIDs: try container.decodeIfPresent(Set<String>.self, forKey: .dismissedActivityIDs) ?? [],
            descriptionOverride: try container.decodeIfPresent(String.self, forKey: .descriptionOverride),
            subtitleOverride: try container.decodeIfPresent(String.self, forKey: .subtitleOverride),
            todayFocusTitle: try container.decodeIfPresent(String.self, forKey: .todayFocusTitle),
            presentation: try container.decodeIfPresent(ItemPresentation.self, forKey: .itemPresentation) ?? .card,
            createdAt: try container.decodeIfPresent(Date.self, forKey: .createdAt),
            appearance: try container.decodeIfPresent(ItemAppearance.self, forKey: .appearance),
            listDisplayFormat: try container.decodeIfPresent(ItemDisplayFormat.self, forKey: .listDisplayFormat),
            sectionLayout: try container.decodeIfPresent(CardSectionLayout.self, forKey: .sectionLayout),
            showsDueDateInList: try container.decodeIfPresent(Bool.self, forKey: .showsDueDateInList) ?? true,
            startDateKind: try container.decodeIfPresent(CardDateKind.self, forKey: .startDateKind) ?? .date,
            dueDateKind: try container.decodeIfPresent(CardDateKind.self, forKey: .dueDateKind) ?? .date,
            reactions: try container.decodeIfPresent([ItemEmojiReaction].self, forKey: .reactions),
            showsReactionsInPreviews: try container.decodeIfPresent(Bool.self, forKey: .showsReactionsInPreviews),
            isEditingLocked: try container.decodeIfPresent(Bool.self, forKey: .editingLocked) ?? false,
            location: try container.decodeIfPresent(String.self, forKey: .location),
            locationOptions: try container.decodeIfPresent([String].self, forKey: .locationOptions)
        )

        routineOrigin = try container.decodeIfPresent(RoutineOrigin.self, forKey: .routineOrigin)
        startSchedule.intent = try container.decodeIfPresent(PlenactSchedule.Intent.self, forKey: .startIntent) ?? .init()
        guard startSchedule.intent.valid(date: startDate, kind: startDateKind) else {
            throw DecodingError.dataCorruptedError(forKey: .startIntent, in: container, debugDescription: "Invalid schedule")
        }
        finishSchedule.intent = try container.decodeIfPresent(PlenactSchedule.Intent.self, forKey: .finishIntent) ?? .init()
        guard finishSchedule.intent.valid(date: dueDate, kind: dueDateKind) else {
            throw DecodingError.dataCorruptedError(forKey: .finishIntent, in: container, debugDescription: "Invalid schedule")
        }
        missedNote = try container.decodeIfPresent(String.self, forKey: .missedNote)
        decision = try container.decodeIfPresent(CardOutcome.self, forKey: .decision)
        if let decision, (decision != .skipped && decision != .canceled) || isMissed || isTitleChecked {
            throw DecodingError.dataCorruptedError(forKey: .decision, in: container,
                debugDescription: "Conflicting or invalid Card outcome")
        }
        if isMissed && isTitleChecked {
            throw DecodingError.dataCorruptedError(forKey: .missedNote, in: container,
                debugDescription: "A completed item cannot also be missed")
        }
        inactive = try container.decodeIfPresent(Bool.self, forKey: .inactive) == true ? true : nil
        planReminder = try container.decodeIfPresent(PlanItemReminder.self, forKey: .planReminder)
        editHistory = try container.decodeIfPresent([CardEditRecord].self, forKey: .editHistory)
        #if DEBUG
        previewID = try container.decodeIfPresent(UUID.self, forKey: .previewID)
        #endif
        metadata = try CardMetadata.extract(from: &editHistory)
        let markers = (editHistory ?? []).filter
        {
            $0.changes.contains { $0.field == Self.completionField }
        }
        if !markers.isEmpty
        {
            guard markers.count == 1, let marker = markers.first, marker.changes.count == 1,
                  let data = marker.changes.first?.newValue else
            {
                throw DecodingError.dataCorruptedError(forKey: .editHistory, in: container,
                    debugDescription: "Invalid completion metadata")
            }
            let payload = try JSONDecoder().decode(CompletionHistoryPayload.self, from: data)
            let events = payload.events
            guard !events.isEmpty, Set(events.map(\.id)).count == events.count else
            {
                throw DecodingError.dataCorruptedError(forKey: .editHistory, in: container,
                    debugDescription: "Invalid completion identities")
            }
            completionEvents = events
            editHistory = editHistory?.filter { $0.id != marker.id }
            if editHistory?.isEmpty == true && !payload.hadHistory { editHistory = nil }
        }
    }


    ///
    /// @fcn        KanbanCard.encode(to:)
    /// @brief      Preserve completion context inside the existing opaque history interchange
    ///             payload
    /// @details    No new top-level native or canonical schema key is introduced
    ///
    /// @param[in]  encoder  Destination for the encoded representation
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Propagates errors from the throwing calls in encode
    ///
    func encode(to encoder: Encoder) throws
    {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encodeIfPresent(decision, forKey: .decision)
        try values.encodeIfPresent(missedNote, forKey: .missedNote)
        try values.encodeIfPresent(inactive, forKey: .inactive)
        try values.encodeIfPresent(planReminder, forKey: .planReminder)
        try values.encodeIfPresent(id, forKey: .id)
        try values.encodeIfPresent(try persistedHistory(), forKey: .editHistory)
        try values.encodeIfPresent(word, forKey: .word)
        try values.encodeIfPresent(listTitle, forKey: .listTitle)
        try values.encodeIfPresent(isDivider, forKey: .isDivider)
        try values.encodeIfPresent(isTitleChecked, forKey: .isTitleChecked)
        try values.encodeIfPresent(routineOrigin, forKey: .routineOrigin)
        try values.encodeIfPresent(startSchedule.intent.stored, forKey: .startIntent)
        try values.encodeIfPresent(finishSchedule.intent.stored, forKey: .finishIntent)
        try values.encodeIfPresent(startDate, forKey: .startDate)
        try values.encodeIfPresent(dueDate, forKey: .dueDate)
        try values.encodeIfPresent(location, forKey: .location)
        try values.encodeIfPresent(locationOptions, forKey: .locationOptions)
        try values.encodeIfPresent(showsDueDateInList, forKey: .showsDueDateInList)
        try values.encodeIfPresent(startDateKind, forKey: .startDateKind)
        try values.encodeIfPresent(dueDateKind, forKey: .dueDateKind)
        try values.encodeIfPresent(createdAt, forKey: .createdAt)
        try values.encodeIfPresent(checklists, forKey: .checklists)
        try values.encodeIfPresent(reactions, forKey: .reactions)
        try values.encodeIfPresent(showsReactionsInPreviews, forKey: .showsReactionsInPreviews)
        try values.encodeIfPresent(editingLocked, forKey: .editingLocked)
        try values.encodeIfPresent(comments, forKey: .comments)
        try values.encodeIfPresent(members, forKey: .members)
        try values.encodeIfPresent(labelIDs, forKey: .labelIDs)
        try values.encodeIfPresent(attachments, forKey: .attachments)
        try values.encodeIfPresent(coverAttachmentID, forKey: .coverAttachmentID)
        try values.encodeIfPresent(dismissedActivityIDs, forKey: .dismissedActivityIDs)
        try values.encodeIfPresent(descriptionOverride, forKey: .descriptionOverride)
        try values.encodeIfPresent(todayFocusTitle, forKey: .todayFocusTitle)
        try values.encodeIfPresent(subtitleOverride, forKey: .subtitleOverride)
        #if DEBUG
        try values.encodeIfPresent(previewID, forKey: .previewID)
        #endif
        try values.encodeIfPresent(itemPresentation, forKey: .itemPresentation)
        try values.encodeIfPresent(listDisplayFormat, forKey: .listDisplayFormat)
        try values.encodeIfPresent(appearance, forKey: .appearance)
        try values.encodeIfPresent(sectionLayout, forKey: .sectionLayout)
    }


    ///
    /// Existing persisted Card fields; completion metadata travels in opaque History
    ///
    /// @section    Purpose
    ///     Map KanbanCard properties to their persisted field names
    ///
    private enum CodingKeys: String, CodingKey
    {
        case decision
        case missedNote
        case inactive
        case planReminder
        case id
        case editHistory
        #if DEBUG
        case previewID
        #endif
        case word
        case listTitle
        case isDivider
        case isTitleChecked
        case startDate
        case dueDate
        case location
        case locationOptions
        case showsDueDateInList
        case routineOrigin
        case startIntent
        case startDateKind
        case finishIntent
        case dueDateKind
        case createdAt
        case checklists
        case reactions
        case showsReactionsInPreviews
        case editingLocked
        case comments
        case members
        case labelIDs
        case attachments
        case coverAttachmentID
        case dismissedActivityIDs
        case descriptionOverride
        case todayFocusTitle
        case subtitleOverride
        case itemPresentation
        case listDisplayFormat
        case appearance
        case sectionLayout
    }


    ///
    /// @fcn        KanbanCard.startDateLabel
    /// @brief      Provide the start-date badge text
    /// @details    Human-readable label for the card's start date Formats the optional start date
    ///             for compact Board display
    ///
    /// @return     (String) formatted date, or "Today" when no start date is set
    ///
    /// @post       Card dates are unchanged
    ///
    var startDateLabel: String          /* Start date label                 */
    {                                   /* Start-date badge text or default */
        if let timing = startSchedule.intent.when { return startSchedule.intent.label(nil) ?? timing.expression.title }
        guard let startDate else
        {                               /* No explicit start date */
            return ""
        }


        let label = startDateKind.label(for: startDate)
        return startSchedule.intent.label(label) ?? label
    }


    ///
    /// @fcn        KanbanCard.dueDateLabel
    /// @brief      Provide the due-date badge text
    /// @details    Human-readable label for the card's due date Formats the optional due date for
    ///             compact Board display
    ///
    /// @return     (String) formatted date, or "Tomorrow" when no due date is set
    ///
    /// @post       Card dates are unchanged
    ///
    var dueDateLabel: String    /* Due date label                 */
    {                           /* Due-date badge text or default */
        if let timing = finishSchedule.intent.when { return finishSchedule.intent.label(nil) ?? timing.expression.title }
        guard let dueDate else
        {                       /* No explicit due date */
            return ""
        }


        let label = dueDateKind.label(for: dueDate)
        return finishSchedule.intent.label(label) ?? label
    }


    /// Shared formatter used to render card date labels
    private static let dateFormatter: DateFormatter =           /* Date formatter                     */
    {                                                           /* Shared date-only display formatter */
        let formatter = DateFormatter()         /* Formatter used for card date labels */

        formatter.dateStyle = .medium
        formatter.timeStyle = .none

        return formatter
    }()


    ///
    /// @fcn        KanbanCard.subtitle
    /// @brief      Resolve the card's supporting Board text
    /// @details    Short supporting copy shown beneath the card title Uses the edited subtitle when
    ///             present and otherwise derives sample text
    ///
    /// @return     (String) supporting text shown beneath the card title
    ///
    /// @post       Card state is unchanged
    ///
    var subtitle: String        /* Supporting item text                  */
    {                           /* Supporting card text or user override */
        if let subtitleOverride
        {                               /* Explicitly edited subtitle            */
            return subtitleOverride
        }


        return [
                        "A small idea with suspiciously large ambitions",
                            "Make progress before the coffee gets cold",
                        "A practical plan, lightly seasoned with chaos",
                            "One more useful thing for today's board",
                        "Future success, pending a snack break"
        ] [id % 5]
    }


    ///
    /// @fcn        KanbanCard.checklistItems
    /// @brief      Return action titles from the first checklist
    /// @details    Checklist labels used by the card detail presentation Provides the compact
    ///             card-summary checklist surface
    ///
    /// @return     ([String]) action titles, or an empty array when no checklist exists
    ///
    /// @post       Checklist state is unchanged
    ///
    var checklistItems: [String]                        /* Checklist items                 */
    {                                                   /* Titles from the first checklist */
        checklists.first?.items.map(\.title) ?? []
    }


    ///
    /// @fcn        KanbanCard.completedChecklistItems
    /// @brief      Count completed actions in the first checklist
    /// @details    Number of checklist items shown as complete for this sample card Derives the
    ///             compact card progress count from its checklist records
    ///
    /// @return     (Int) completed action count, or zero when no checklist exists
    ///
    /// @post       Checklist state is unchanged
    ///
    var completedChecklistItems: Int            /* Completed checklist items                */
    {                                           /* Completion count for the first checklist */
        checklists.first?.completed ?? 0
    }


    ///
    /// @fcn        KanbanCard.commentCount
    /// @brief      Count the card's comments
    /// @details    Number of sample comments shown on the board card Reports the number of
    ///             user-authored comment records
    ///
    /// @return     (Int) number of comments associated with the card
    ///
    /// @post       Comment state is unchanged
    ///
    var commentCount: Int       /* Comment count               */
    {                           /* Number of activity comments */
        comments.count
    }


    ///
    /// @fcn        KanbanCard.hasDueDate
    /// @brief      Determine whether the card has a due date
    /// @details    Indicates whether the sample card displays a due-date badge Exposes due-date
    ///             presence for Board badge presentation
    ///
    /// @return     (Bool) whether a due date is set
    ///
    /// @post       Card state is unchanged
    ///
    var hasDueDate: Bool        /* Due Date availability */
    {
        dueDate != nil
    }


    ///
    /// @fcn        KanbanCard.listDueDateLabel
    /// @brief      The badge is derived only from a stored due date and this card's saved display
    ///             preference
    /// @details    Returns `showsDueDateInList && hasDueDate ? dueDateLabel : nil`
    ///
    /// @return     (String?) list due date label when available
    ///
    var listDueDateLabel: String?       /* List due date label */
    {
        showsDueDateInList && hasDueDate ? dueDateLabel : nil
    }


    ///
    /// @fcn        KanbanCard.dueDateBadge(on:calendar:)
    /// @brief      Build the due-date badge for this card's context
    /// @details    Uses the represented list date and calendar to decide whether a due badge is
    ///             meaningful; returns nil when it should be omitted
    ///
    /// @param[in]  listDate  Calendar date represented by the owning list, when available
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    ///
    /// @return     ((label: String, systemImage: String)?) due label and symbol, or nil when the
    ///             list context already supplies the date
    ///
    /// @note       Omit a date already supplied by the owning list, while retaining any explicit
    ///             time
    ///
    func dueDateBadge(on listDate: Date?, calendar: Calendar = .current) -> (label: String, systemImage: String)?
    {
        guard showsDueDateInList, let dueDate else
        {
            return nil
        }

        let matchesListDay =                            /* Matches list day */
        dueDateKind.includesDate && listDate.map
        {
            calendar.isDate(dueDate, inSameDayAs: $0)
        }
        == true

        if matchesListDay || dueDateKind == .time
        {
            guard dueDateKind.includesTime else
            {
                return nil
            }

            return (CardDateKind.time.label(for: dueDate), "clock")
        }

        return (dueDateLabel, "calendar")
    }


    ///
    /// @fcn        KanbanCard.usesTimeOnlySchedule(on:calendar:)
    /// @brief      Determine whether schedule badges can omit the date
    /// @details    Compares stored schedule precision and the represented list day before choosing
    ///             time-only presentation
    ///
    /// @param[in]  listDate  Calendar date represented by the owning list, when available
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    ///
    /// @return     (Bool) true when schedule labels can omit a redundant calendar date in this list
    ///             context
    ///
    func usesTimeOnlySchedule(on listDate: Date?, calendar: Calendar = .current) -> Bool
    {
        guard !hasScheduleDetails, let listDate else
        {
            return false
        }

        let dates =                                                             /* Dates used by this operation */
            [(startDate, startDateKind), (dueDate, dueDateKind)].compactMap
        {
            date, kind in
            date.map
            {
                ($0, kind)
            }
        }

        return !dates.isEmpty
        && dates.allSatisfy
        {
            $0.1 == .dateAndTime && calendar.isDate($0.0, inSameDayAs: listDate)
        }
    }


    ///
    /// @fcn        KanbanCard.scheduleBadges(on:calendar:)
    /// @brief      Build the applicable start and due schedule badges
    /// @details    Uses date precision and list context to retain useful schedule information
    ///             without redundant date text
    ///
    /// @param[in]  listDate  Calendar date represented by the owning list, when available
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    ///
    /// @return     ([CardScheduleBadge]) applicable start and due badges for the represented list
    ///             date
    ///
    /// @note       Presentation-only schedule labels for dated and undated List previews
    ///
    func scheduleBadges(on listDate: Date?, calendar: Calendar = .current) -> [CardScheduleBadge]
    {
        guard showsDueDateInList else
        {
            return []
        }

        if let window = expectedWindow {
            return [.init(title: "Expected", value: window.label(on: listDate, calendar: calendar),
                          systemImage: "clock.badge.questionmark")]
        }
        if hasScheduleDetails {
            var badges: [CardScheduleBadge] = []
            if startSchedule.isSet { badges.append(.init(title: "Start", value: startDateLabel, systemImage: "calendar")) }
            if finishSchedule.isSet { badges.append(.init(title: "Finish", value: dueDateLabel, systemImage: "calendar.badge.clock")) }
            return badges
        }
        var entries: [(title: String, date: Date, kind: CardDateKind)] =        /* Entries being processed */
            []

        if let startDate
        {
            entries.append(("Start", startDate, startDateKind))
        }

        if let dueDate
        {
            entries.append(("Finish", dueDate, dueDateKind))
        }

        // A date-only schedule adds no information when every date is already the list's day
        if let listDate, !entries.isEmpty,
        entries.allSatisfy(
            {
                $0.kind == .date && calendar.isDate($0.date, inSameDayAs: listDate)
            })
        {
            return []
        }

        let sameDayTimes =                                              /* Same day times */
            usesTimeOnlySchedule(on: listDate, calendar: calendar)

        if sameDayTimes
        {
            return entries.map
            {
                CardScheduleBadge(
                    title: $0.title, value: CardDateKind.time.label(for: $0.date),
                    systemImage: $0.title == "Start" ? "clock" : "checkmark.circle",
                    showsContext: entries.count > 1)
            }
        }

        if entries.count == 2
        {
            return entries.map
            {
                CardScheduleBadge(
                    title: $0.title == "Start" ? "Start date" : "Due date",
                    value: $0.kind.label(for: $0.date), systemImage: $0.kind == .time ? "clock" :
                        "calendar"
                    )
            }
        }

        if dueDate == nil, let startDate
        {
            return [
                CardScheduleBadge(
                    title: "Start date", value: startDateKind.label(for: startDate),
                    systemImage: startDateKind == .time ? "clock" : "calendar", showsContext: false)
            ]
        }

        guard let badge = dueDateBadge(on: listDate, calendar: calendar) else
        {
            return []
        }

        return [CardScheduleBadge(title: "", value: badge.label, systemImage: badge.systemImage)]
    }


    ///
    /// @fcn        KanbanCard.defaultDueDateVisibility(from:)
    /// @brief      Read the default due-date badge preference
    /// @details    Loads the stored display preferences and uses their due-date visibility setting
    ///             for new presentation decisions
    ///
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (Bool) configured default visibility of due-date badges
    ///
    static func defaultDueDateVisibility(from defaults: UserDefaults = .standard) -> Bool
    {
        PlanPreferencesStore.load(from: defaults).showsDueDatesOnNewCards
    }


    ///
    /// @fcn        KanbanCard.descriptionText
    /// @brief      Missing descriptions stay empty in editors, previews, and template copies
    /// @details    Falls back to an empty string when the description override is absent
    ///
    /// @return     (String) description text
    ///
    var descriptionText: String { descriptionOverride ?? "" }
}


///
/// One completion experience, retained even when its item is reopened
///
/// @section    Purpose
///     Keep optional reflection separate from editable writing and template content
///
struct ItemCompletionEvent: Codable, Hashable, Identifiable, Sendable
{
    let id: UUID
    let completedAt: Date? /* Nil means a legacy completion time was never recorded */
    var rating: Int? = nil
    var reflection: String? = nil
    var reopenedAt: Date? = nil /* Recorded only when this completion is explicitly unchecked */

    ///
    /// @fcn        ItemCompletionEvent.init(id:completedAt:)
    /// @brief      Create an unrated completion without inventing a legacy timestamp
    /// @details    Sets `id` and `completedAt` during construction
    ///
    /// @param[in]  id           Identifier of the target
    /// @param[in]  completedAt  Completed at (Date?)
    ///
    /// @return     (ItemCompletionEvent) Initialized instance
    ///
    init(id: UUID = UUID(), completedAt: Date?)
    {
        self.id = id
        self.completedAt = completedAt
    }


    ///
    /// Coding keys for ItemCompletionEvent
    ///
    /// @section    Purpose
    ///     Map ItemCompletionEvent properties to their persisted field names
    ///
    private enum CodingKeys: String, CodingKey
    {
        case id, completedAt, rating, reflection, reopenedAt
    }

    ///
    /// @fcn        ItemCompletionEvent.init(from:)
    /// @brief      Reject corrupted ratings rather than presenting them as valid completion
    ///             feedback
    /// @details    Reads the encoded representation and reconstructs ItemCompletionEvent from its
    ///             stored values
    ///
    /// @param[in]  decoder  Decoder positioned at the stored value
    ///
    /// @return     (ItemCompletionEvent) Initialized instance
    ///
    /// @throws     Reports `DecodingError.dataCorruptedError`
    ///
    init(from decoder: Decoder) throws
    {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        completedAt = try values.decodeIfPresent(Date.self, forKey: .completedAt)
        rating = try values.decodeIfPresent(Int.self, forKey: .rating)
        reflection = try values.decodeIfPresent(String.self, forKey: .reflection)
        reopenedAt = try values.decodeIfPresent(Date.self, forKey: .reopenedAt)
        if let rating, !(1...5).contains(rating)
        {
            throw DecodingError.dataCorruptedError(forKey: .rating, in: values,
                                                  debugDescription: "Invalid completion rating")
        }
    }
}

extension KanbanCard
{
    private static let completionField = "plenact.completionEvents.v1"

    ///
    /// Preserve the distinction between absent and explicitly empty legacy revision history
    ///
    /// @section    Purpose
    ///     Preserve completion events and whether the source contained a history
    ///
    private struct CompletionHistoryPayload: Codable
    {
        let events: [ItemCompletionEvent]
        let hadHistory: Bool
    }

    ///
    /// @fcn        KanbanCard.persistedHistory
    /// @brief      Add one deterministic metadata carrier for native and portable serialization
    ///             only
    /// @details    Uses `metadata.carrier` and `encoder.encode`
    ///
    /// @return     ([CardEditRecord]?) User revisions plus opaque completion context; the UI never
    ///             treats it as a revision
    ///
    /// @throws     Propagates errors from the throwing calls in persistedHistory
    ///
    func persistedHistory() throws -> [CardEditRecord]?
    {
        var history = editHistory
        if let metadata {
            history = (history ?? []) + [try metadata.carrier(hadHistory: editHistory != nil)]
        }
        guard let events = completionEvents, let first = events.first else { return history }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let change = CardEditChange(field: Self.completionField, previousValue: nil,
                                    newValue: try encoder.encode(CompletionHistoryPayload(
                                        events: events, hadHistory: editHistory != nil)))
        let carrier = CardEditRecord(id: first.id, timestamp: Date(timeIntervalSince1970: 0),
                                     changes: [change])
        return (history ?? []) + [carrier]
    }


    ///
    /// @fcn        KanbanCard.completionReflections
    /// @brief      Saved experiences appear newest first; unreflected check-offs do not clutter
    ///             Activity
    /// @details    Uses `reversed` and `trimmingCharacters`
    ///
    /// @return     ([ItemCompletionEvent]) completion reflections
    ///
    var completionReflections: [ItemCompletionEvent]
    {
        (completionEvents ?? []).reversed().filter
        {
            $0.rating != nil || $0.reflection?.trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty == false
        }
    }

    ///
    /// @fcn        KanbanCard.completionActivity
    /// @brief      Completion feedback and later unchecks retain occurrence order without
    ///             duplicating feedback
    /// @details    Uses `entries.append`
    ///
    /// @return     ([ItemCompletionActivityEntry]) completion activity
    ///
    var completionActivity: [ItemCompletionActivityEntry]
    {
        (completionEvents ?? []).reversed().flatMap { event in
            var entries: [ItemCompletionActivityEntry] = []
            if event.reopenedAt != nil
            {
                entries.append(ItemCompletionActivityEntry(event: event, kind: .markedIncomplete))
            }
            let hasFeedback = event.rating != nil || event.reflection?
                .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            if event.completedAt != nil || hasFeedback
            {
                entries.append(ItemCompletionActivityEntry(
                    event: event, kind: hasFeedback ? .reflection : .completed))
            }
            return entries
        }
    }

    ///
    /// @fcn        KanbanCard.visibleCompletionActivity
    /// @brief      Hiding an Activity row never removes its underlying completion or feedback
    /// @details    Uses `completionActivity.filter` and `dismissedActivityIDs.contains`
    ///
    /// @return     ([ItemCompletionActivityEntry]) visible completion activity
    ///
    var visibleCompletionActivity: [ItemCompletionActivityEntry]
    {
        completionActivity.filter { !dismissedActivityIDs.contains($0.visibilityID) }
    }

    ///
    /// @fcn        KanbanCard.setCompletionActivityHidden(_:hidden:)
    /// @brief      Hide or restore one exact completion Activity row while retaining audit data
    /// @details    Uses `completionActivity.first`, `dismissedActivityIDs.insert` and
    ///             `dismissedActivityIDs.remove`
    ///
    /// @param[in]  entryID  Entry ID (String)
    /// @param[in]  hidden   Hidden (Bool)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    mutating func setCompletionActivityHidden(_ entryID: String, hidden: Bool) -> Bool
    {
        guard !isEditingLocked, let entry = completionActivity.first(where: { $0.id == entryID })
        else { return false }
        if hidden { dismissedActivityIDs.insert(entry.visibilityID) }
        else { dismissedActivityIDs.remove(entry.visibilityID) }
        return true
    }


    ///
    /// @fcn        KanbanCard.currentCompletion
    /// @brief      The latest completion can be reflected on only while the item remains checked
    /// @details    Returns `isTitleChecked ? completionEvents?.last : nil`
    ///
    /// @return     (ItemCompletionEvent?) current completion when available
    ///
    var currentCompletion: ItemCompletionEvent?
    {
        isTitleChecked ? completionEvents?.last : nil
    }

    ///
    /// @fcn        KanbanCard.removeEarlierCompletion(_:)
    /// @brief      Remove only the unchanged historical event; never remove the active completion
    ///             or unlock content
    /// @details    Uses `completionEvents?.firstIndex`, `completionEvents?.remove` and
    ///             `dismissedActivityIDs.filter`
    ///
    /// @param[in]  event  Event (ItemCompletionEvent)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    mutating func removeEarlierCompletion(_ event: ItemCompletionEvent) -> Bool
    {
        guard !isEditingLocked, !isSectionDivider, currentCompletion?.id != event.id,
              let index = completionEvents?.firstIndex(where: { $0.id == event.id }),
              completionEvents?[index] == event else { return false }
        completionEvents?.remove(at: index)
        if completionEvents?.isEmpty == true { completionEvents = nil }
        dismissedActivityIDs = Set(dismissedActivityIDs.filter {
            !$0.hasPrefix("completion/" + event.id.uuidString + "/")
        })
        return true
    }


    ///
    /// @fcn        KanbanCard.setCompletionReflection(eventID:rating:text:)
    /// @brief      Save optional context for the expected completion; reject stale or invalid
    ///             drafts
    /// @details    Requires `rating != nil || !trimmed.isEmpty` before continuing
    ///
    /// @param[in]  eventID  Event ID (UUID?)
    /// @param[in]  rating   Rating (Int?)
    /// @param[in]  text     Text to process
    ///
    /// @return     (Bool) True when accepted. Earlier completions and their timestamps remain
    ///             untouched
    ///
    mutating func setCompletionReflection(eventID: UUID?, rating: Int?, text: String) -> Bool
    {
        guard isTitleChecked, !isSectionDivider, !isEditingLocked,
              currentCompletion?.id == eventID,
              rating.map({ (1...5).contains($0) }) ?? true,
              text.count <= 2_000 else { return false }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if completionEvents?.isEmpty != false
        {
            guard rating != nil || !trimmed.isEmpty else { return true }
            completionEvents = [ItemCompletionEvent(completedAt: nil)]
        }
        guard let index = completionEvents?.indices.last else { return false }
        completionEvents?[index].rating = rating
        completionEvents?[index].reflection = trimmed.isEmpty ? nil : trimmed
        return true
    }
}


///
/// Derived Activity entries retain separate identities for feedback and its later uncheck
///
/// @section    Purpose
///     Represent a completion transition for display in Activity
///
struct ItemCompletionActivityEntry: Identifiable
{
    ///
    /// Kind for ItemCompletionActivityEntry
    ///
    /// @section    Purpose
    ///     Distinguish a completed event from a reopened item
    ///
    enum Kind: String
    {
        case completed, reflection, markedIncomplete
    }
    let event: ItemCompletionEvent
    let kind: Kind
    // Adding or clearing feedback updates one completion row instead of replacing its identity

    ///
    /// @fcn        ItemCompletionActivityEntry.id
    /// @brief      Identify ItemCompletionActivityEntry values
    /// @details    Combines the event UUID with the completion transition
    ///
    /// @return     (String) id
    ///
    var id: String
    {
        event.id.uuidString + "/" + (kind == .markedIncomplete ? "markedIncomplete" : "completion")
    }

    ///
    /// @fcn        ItemCompletionActivityEntry.timestamp
    /// @brief      Resolve timestamp for ItemCompletionActivityEntry
    /// @details    Returns `kind == .markedIncomplete ? event.reopenedAt : event.completedAt`
    ///
    /// @return     (Date?) timestamp when available
    ///
    var timestamp: Date? { kind == .markedIncomplete ? event.reopenedAt : event.completedAt }

    ///
    /// @fcn        ItemCompletionActivityEntry.visibilityID
    /// @brief      Resolve visibility ID for ItemCompletionActivityEntry
    /// @details    Prefixes the event identity to distinguish completion rows in Activity
    ///
    /// @return     (String) visibility ID
    ///
    var visibilityID: String { "completion/" + id }
}


extension KanbanCard
{
    ///
    /// @fcn        KanbanCard.templateScheduleHasElapsed(at:calendar:on:)
    /// @brief      Classify only a newly applied template instance; ordinary overdue items never
    ///             auto-deactivate
    /// @details    Requires `!isSectionDivider` before continuing
    ///
    /// @param[in]  now       Reference time for comparisons
    /// @param[in]  calendar  Calendar used for local date calculations
    /// @param[in]  day       Planning day to use
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func templateScheduleHasElapsed(at now: Date, calendar: Calendar, on day: Date? = nil) -> Bool
    {
        guard !isSectionDivider else { return false }

        ///
        /// @fcn        KanbanCard.templateScheduleHasElapsed.resolved(_:_:)
        /// @brief      Resolve resolved for templateScheduleHasElapsed
        /// @details    Uses `kind.includesDate`, `calendar.dateComponents` and `calendar.date`
        ///
        /// @param[in]  value  Input value
        /// @param[in]  kind   Kind (CardDateKind)
        ///
        /// @return     ((Date, CardDateKind)?) resolved when available
        ///
        func resolved(_ value: Date?, _ kind: CardDateKind) -> (Date, CardDateKind)?
        {
            guard let value else { return nil }
            if kind.includesDate { return (value, kind) }
            guard let day else { return nil }
            let parts = calendar.dateComponents([.hour, .minute, .second], from: value)
            guard let mapped = calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0,
                second: parts.second ?? 0, of: day) else { return nil }
            return (mapped, .dateAndTime)
        }


        let endpoint = resolved(dueDate, dueDateKind) ?? resolved(startDate, startDateKind)
        guard let (date, kind) = endpoint else { return false }
        if kind.includesTime { return date < now }
        return calendar.startOfDay(for: date) < calendar.startOfDay(for: now)
    }
}
