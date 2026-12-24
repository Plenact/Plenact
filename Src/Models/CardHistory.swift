// -------------------------------------------------------------------------------------------------
// @file       CardHistory.swift
// @brief      Reversible Card field history, attribution, and revision restoration
// @details    Keeps history comparisons and undo validation with the canonical Card model. List
//             mutations continue to record edits through these unchanged helpers
//
// -------------------------------------------------------------------------------------------------
import Foundation


///
/// One persisted field change with reversible JSON values
///
/// @section    Purpose
///     Retains only changed fields; nil denotes an absent optional key rather than an encoded value
///
struct CardEditChange: Codable, Hashable, Sendable
{
    let field:         String           /* Native input field */
    let previousValue: Data?            /* Previous value     */
    let newValue:      Data?            /* New value          */
}


///
/// Card history author
///
/// @section    Purpose
///     Stable attribution for a locally authored Card action
///
struct CardHistoryAuthor: Codable, Hashable, Sendable
{
    let id: UUID                /* Stable local author identity           */
    let name: String?           /* Display name at the time of the action */

    ///
    /// @fcn        CardHistoryAuthor.label
    /// @brief      Resolve label for CardHistoryAuthor
    /// @details    Falls back to Local author when the name is absent
    ///
    /// @return     (String) label
    ///
    var label: String { name ?? "Local author" }

    ///
    /// @fcn        CardHistoryAuthor.local(in:)
    /// @brief      Resolve stable local author attribution from the saved profile
    /// @details    Combines the local reaction identity with the optional saved profile display
    ///             name
    ///
    /// @param[in]  defaults  Preferences domain supplying the saved values
    ///
    /// @return     (Self) result produced from the current inputs and state
    ///
    static func local(in defaults: UserDefaults = .standard) -> Self
    {
        let name = LocalProfileStore.load(from: defaults)?.displayName.trimmingCharacters(in: .whitespacesAndNewlines)

        return Self(id: LocalReactionIdentity.forUserAction(in: defaults), name: name?.isEmpty == false ? name : nil)
    }
}


///
/// Card history origin
///
/// @section    Purpose
///     Distinguish local creation, copied content, and template creation in Card history
///
enum CardHistoryOrigin: Codable, Hashable, Sendable
{
    case createdHere
    case copy(String)
    case template(String)

    ///
    /// @fcn        CardHistoryOrigin.label
    /// @brief      Resolve label for CardHistoryOrigin
    /// @details    Maps each case to its label, including `createdHere`, `copy` and `template`
    ///
    /// @return     (String) label
    ///
    var label: String
    {
        switch self
        {
        case .createdHere: "Created here"
        case .copy(let title): "Copied from “\(title)”"
        case .template(let title): "Made from “\(title)”"
        }
    }
}


///
/// Card history context
///
/// @section    Purpose
///     Retain author, creation origin, Undo attribution, and history-clearing metadata
///
struct CardHistoryContext: Codable, Hashable, Sendable
{
    let author: CardHistoryAuthor?      /* Author when known                  */
    var origin: CardHistoryOrigin?      /* Creation event when present        */
    var undid: String?                  /* Summary of the revision undone     */
    var historyCleared: Bool?           /* Retains only last-edit attribution */
}


///
/// One saved Card update containing related field edits
///
/// @section    Purpose
///     Groups a single accepted update under a stable identity and timestamp without recursively
///     copying prior history. The opaque history payload also carries author and origin metadata
///
struct CardEditRecord: Codable, Hashable, Identifiable, Sendable
{
    let id:        UUID                 /* Record UUID             */
    let timestamp: Date                 /* Stored event timestamp  */
    let changes:   [CardEditChange]     /* Requested content edits */


    let context: CardHistoryContext?    /* Absent for historical records */

    // Keep metadata in the existing opaque history payload used by native and portable stores
    private static let contextField = "plenact.historyContext"

    ///
    /// Coding keys for CardEditRecord
    ///
    /// @section    Purpose
    ///     Keep the persisted Card revision identity, timestamp, and changes keys stable
    ///
    private enum CodingKeys: String, CodingKey
    {
        case id, timestamp, changes
    }

    ///
    /// @fcn        CardEditRecord.init(id:timestamp:changes:context:)
    /// @brief      Initialize the stored values and dependencies
    /// @details    Assigns the supplied values to the new instance
    ///
    /// @param[in]  id         Stable identity of the revision or return request
    /// @param[in]  timestamp  Timestamp of the stored revision
    /// @param[in]  changes    Field changes retained by this revision
    /// @param[in]  context    Framework context or retained revision attribution
    ///
    /// @return     (CardEditRecord) initialized instance
    ///
    init(id: UUID, timestamp: Date, changes: [CardEditChange], context: CardHistoryContext? = nil)
    {
        self.id = id
        self.timestamp = timestamp
        self.changes = changes
        self.context = context
    }


    ///
    /// @fcn        CardEditRecord.init(from:)
    /// @brief      Initialize the stored values and dependencies
    /// @details    Assigns the supplied values to the new instance
    ///
    /// @param[in]  decoder  Decoder supplying the persisted record
    ///
    /// @return     (CardEditRecord) initialized instance
    ///
    /// @throws     Propagates errors from validation, decoding, persistence, or throwing callbacks
    ///
    init(from decoder: Decoder) throws
    {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let stored = try container.decode([CardEditChange].self, forKey: .changes)

        id = try container.decode(UUID.self, forKey: .id)
        timestamp = try container.decode(Date.self, forKey: .timestamp)
        if let bytes = stored.last(where: { $0.field == Self.contextField })?.newValue,
           let decoded = try? JSONDecoder().decode(CardHistoryContext.self, from: bytes)
        {
            context = decoded
            changes = stored.filter { $0.field != Self.contextField }
        }
        else
        {
            context = nil
            changes = stored
        }
    }


    ///
    /// @fcn        CardEditRecord.storedChanges
    /// @brief      Encode history context alongside the stored field changes
    /// @details    Appends encoded attribution context without nesting earlier revision records
    ///
    /// @return     ([CardEditChange]) result produced from the current inputs and state
    ///
    /// @throws     Propagates errors from validation, decoding, persistence, or throwing callbacks
    ///
    func storedChanges() throws -> [CardEditChange]
    {
        guard let context else
        {
            return changes
        }

        let encoder = JSONEncoder()

        encoder.outputFormatting = [.sortedKeys]
        return changes + [CardEditChange(field: Self.contextField, previousValue: nil,
            newValue: try encoder.encode(context))]
    }


    ///
    /// @fcn        CardEditRecord.encode(to:)
    /// @brief      Encode the revision identity, timestamp, and retained changes
    /// @details    Uses the established Codable keys and includes context with the stored changes
    ///
    /// @param[in]  encoder  Encoder receiving the persisted record
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Propagates errors from validation, decoding, persistence, or throwing callbacks
    ///
    func encode(to encoder: Encoder) throws
    {
        var container = encoder.container(keyedBy: CodingKeys.self)

        try container.encode(id, forKey: .id)
        try container.encode(timestamp, forKey: .timestamp)
        try container.encode(storedChanges(), forKey: .changes)
    }


    ///
    /// @fcn        CardEditRecord.summary
    /// @brief      Describe saved changes using user-facing field names
    /// @details    Groups related technical fields, such as a date and its precision, into one
    ///             label
    ///
    /// @return     (String) concise list of changed areas for the history timeline
    ///
    var summary: String         /* Aggregate operation results */
    {
        let names = [                                                                                   /* Names used by this operation */
            "metadata": "Keywords & metadata", "creationPlace": "Creation location",
            "word": "Title", "todayFocusTitle": "Today’s Focus title", "subtitleOverride":
                "Subtitle",
                "descriptionOverride":
                "Description",
            "completionEvents": "Completion reflection",
            "isTitleChecked": "Completion", "planReminder": "Reminders", "startDate": "Start date", "startDateKind": "Start date",
            "startIntent": "Start timing", "finishIntent": "Finish timing",
            "location": "Location", "locationOptions": "Location options", "dueDate": "Due date", "dueDateKind": "Due date", "checklists":
                "Checklists",
            "members": "Members", "labelIDs": "Labels", "attachments": "Attachments",
            "coverAttachmentID": "Cover image", "editingLocked": "Editing lock", "inactive": "Active status",
            "missedNote": "Missed", "decision": "Outcome",
            "appearance": "Appearance", "reactions": "Reactions",
            "showsDueDateInList": "Date visibility", "showsReactionsInPreviews":
                "Reaction visibility",
            "sectionLayout": "Section layout", "itemPresentation": "Card type",
            "listDisplayFormat": "Display format", "isDivider": "Divider",
            "dismissedActivityIDs": "Activity visibility"
        ]
        var labels: [String] = []       /* Available label definitions */

        for change in changes
        {
            let label = names[change.field] ?? "Card details"           /* Resolved display label */

            if !labels.contains(label)
            {
                labels.append(label)
            }
        }
        if context?.undid != nil
        {
            return "Undo · " + labels.joined(separator: ", ")
        }

        return labels.joined(separator: ", ") + " updated"
    }
}


///
/// Builds nonrecursive edit records from complete canonical Card values
///
/// @section    Purpose
///     Preserves prior history across reconstructed editor snapshots and excludes list context,
///     identity, and creation metadata from content comparisons
///
extension KanbanCard
{
    ///
    /// @fcn        KanbanCard.hasOnlyWritingChanges(from:)
    /// @brief      Compare writing fields while requiring all other editable Card state to remain
    ///             unchanged
    /// @details    Requires `old.checklists.count == checklists.count` before continuing
    ///
    /// @param[in]  old  Previous content snapshot
    ///
    /// @return     (Bool) True only when writing changes and no other editable state changes
    ///
    func hasOnlyWritingChanges(from old: KanbanCard) -> Bool
    {
        guard old.checklists.count == checklists.count else { return false }
        var normalized: [KanbanChecklist] = []
        for index in checklists.indices
        {
            let previous = old.checklists[index]
            let current = checklists[index]
            guard previous.id == current.id, previous.items.count == current.items.count
            else { return false }
            var items = previous.items
            for item in items.indices
            {
                guard items[item].id == current.items[item].id else { return false }
                items[item].title = current.items[item].title
            }
            normalized.append(KanbanChecklist(
                id: previous.id, title: previous.title, subtitle: previous.subtitle,
                style: previous.style, showsCompletedCount: previous.showsCompletedCount, items: items))
        }
        var comparison = old
        comparison.word = word
        comparison.subtitleOverride = subtitleOverride
        comparison.descriptionOverride = descriptionOverride
        comparison.editHistory = editHistory
        comparison.checklists = normalized
        return comparison == self
    }


    ///
    /// @fcn        KanbanCard.recordingEdits(from:at:author:undoing:)
    /// @brief      Append one history entry only when editable content changed
    /// @details    Compares encoded fields without history, keeps the owner's existing entries, and
    ///             recognizes an already prepared detail-editor entry to prevent duplication.
    ///             Consecutive autosaves to the same writing fields within three seconds share one
    ///             entry retaining the original value and latest text; other edits stay distinct.
    ///             New insertions and decoding do not call this comparison. Failure to encode
    ///             preserves prior history without preventing the content update
    ///
    /// @param[in]  previous  Canonical value before this accepted update
    /// @param[in]  date      Timestamp assigned to this update
    /// @param[in]  author    Author (CardHistoryAuthor?)
    /// @param[in]  revision  Revision (CardEditRecord?)
    ///
    /// @return     (KanbanCard) proposed content carrying its accumulated edit history
    ///
    func recordingEdits(
        from previous:    KanbanCard,
        at date:          Date               = .now,
        author:           CardHistoryAuthor? = nil,
        undoing revision: CardEditRecord?    = nil) -> KanbanCard
    {
        var result = self       /* Accumulated output value */

        result.editHistory = previous.editHistory

        var old = previous      /* Previous operation state    */
        var new = self          /* Replacement operation state */

        old.editHistory = nil
        new.editHistory = nil
        old.listTitle = new.listTitle

        if old == new
        {
            // Accept the exact clear-history snapshot while retaining history on ordinary saves
            if !previous.revisions.isEmpty, editHistory == previous.clearingRevisionHistory().editHistory
            {
                result.editHistory = editHistory
            }
            return result
        }
        guard let oldData = try? JSONEncoder().encode(old),
              let newData = try? JSONEncoder().encode(new),
              let before = try? JSONSerialization.jsonObject(with: oldData) as? [String: Any],
              let after = try? JSONSerialization.jsonObject(with: newData) as? [String: Any]
        else
        {
            return result
        }

        let excluded: Set<String>     =                                         /* Fields omitted by this projection */
            ["id", "listTitle", "createdAt", "editHistory"]
        let keys                      =                                         /* Keys used by this operation       */
            Set(before.keys).union(after.keys).subtracting(excluded).sorted()
        var changes: [CardEditChange] = []                                      /* Requested content edits           */

        for key in keys
        {
            let left  = before[key] as? NSObject        /* First comparison operand  */
            let right = after[key] as? NSObject         /* Second comparison operand */

            if left == right
            {
                continue
            }

            let previousValue = try? before[key].map    /* Previous value */
            {
                try JSONSerialization.data(withJSONObject: $0, options: [.fragmentsAllowed, .sortedKeys])
            }
            let newValue = try? after[key].map          /* New value */
            {
                try JSONSerialization.data(withJSONObject: $0, options: [.fragmentsAllowed, .sortedKeys])
            }

            changes.append(CardEditChange(field: key, previousValue: previousValue, newValue: newValue))
        }
        // Never duplicate the creation location into recoverable revision data.
        if previous.metadata != metadata {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            var prior = previous.metadata
            var next = metadata
            if prior?.creationPlace != next?.creationPlace {
                changes.append(.init(field: "creationPlace", previousValue: nil, newValue: nil))
            }
            prior?.creationPlace = nil
            next?.creationPlace = nil
            if prior?.nonempty != next?.nonempty {
                changes.append(.init(field: "metadata",
                    previousValue: try? prior?.nonempty.map { try encoder.encode($0) },
                    newValue: try? next?.nonempty.map { try encoder.encode($0) }))
            }
        }
        if previous.completionEvents != completionEvents,
           previous.isTitleChecked == isTitleChecked
        {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            changes.append(CardEditChange(field: "completionEvents",
                previousValue: try? previous.completionEvents.map { try encoder.encode($0) },
                newValue: try? completionEvents.map { try encoder.encode($0) }))
        }
        guard !changes.isEmpty else
        {
            return result
        }

        let retained = previous.editHistory ?? []       /* State retained for recovery */

        if let prepared = editHistory,
           prepared.count == retained.count + 1,
           Array(prepared.dropLast()) == retained,
           prepared.last?.changes == changes
        {
            result.editHistory = prepared
        }
        else if revision == nil, let last = retained.last,
                last.context?.undid == nil, last.context?.author == (author ?? .local()),
                date.timeIntervalSince(last.timestamp) >= 0,
                date.timeIntervalSince(last.timestamp) <= 3,
                Set(changes.map(\.field)) == Set(last.changes.map(\.field)),
                Set(changes.map(\.field)).isSubset(of: ["word", "subtitleOverride",
                    "descriptionOverride", "checklists"]),
                hasOnlyWritingChanges(from: previous)
        {
            // Autosaved typing is one readable update rather than an entry per keystroke
            let merged = changes.map    /* Combined content after */
            {
                change in
                CardEditChange(
                    field: change.field,
                    previousValue: last.changes.first
                    {
                        $0.field == change.field
                    }?.previousValue,
                    newValue: change.newValue
                )
            }

            result.editHistory = Array(retained.dropLast()) + [
                CardEditRecord(id: last.id, timestamp: date, changes: merged, context: last.context)
            ]
        }
        else
        {
            let context = CardHistoryContext(author: author ?? .local(), undid: revision?.summary)

            result.editHistory = retained + [CardEditRecord(id: UUID(), timestamp: date,
                changes: changes, context: context)]
        }
        return result
    }
}


/// @section Purpose
///     Expose Card creation and revision history and support explicit revision-history clearing
extension KanbanCard
{
    ///
    /// @fcn        KanbanCard.creationHistory
    /// @brief      Resolve creation history for KanbanCard
    /// @details    Uses `editHistory?.first`
    ///
    /// @return     (CardEditRecord?) creation history when available
    ///
    var creationHistory: CardEditRecord?
    {
        editHistory?.first { $0.context?.origin != nil }
    }

    ///
    /// @fcn        KanbanCard.revisions
    /// @brief      Resolve revisions for KanbanCard
    /// @details    Filters out history entries that record origin or history clearing
    ///
    /// @return     ([CardEditRecord]) revisions
    ///
    var revisions: [CardEditRecord]
    {
        (editHistory ?? []).filter { $0.context?.origin == nil && $0.context?.historyCleared != true }
    }

    ///
    /// @fcn        KanbanCard.lastEditHistory
    /// @brief      Resolve last edit history for KanbanCard
    /// @details    Uses `editHistory?.last`
    ///
    /// @return     (CardEditRecord?) last edit history when available
    ///
    var lastEditHistory: CardEditRecord?
    {
        editHistory?.last { $0.context?.origin == nil }
    }

    ///
    /// @fcn        KanbanCard.clearingRevisionHistory
    /// @brief      Clear earlier revisions while retaining the latest edit attribution
    /// @details    Retains the most recent revision metadata and removes earlier recoverable values
    ///
    /// @return     (KanbanCard) result produced from the current inputs and state
    ///
    func clearingRevisionHistory() -> KanbanCard
    {
        guard let latest = revisions.last else
        {
            return self
        }

        var cleared = self
        let summary = CardEditRecord(id: latest.id, timestamp: latest.timestamp, changes: [],
            context: CardHistoryContext(author: latest.context?.author, historyCleared: true))

        cleared.editHistory = [creationHistory, summary].compactMap { $0 }
        return cleared
    }


    ///
    /// @fcn        KanbanCard.recordCreation(_:author:)
    /// @brief      Record the first creation event for an actionable item
    /// @details    Skips dividers and records that already have creation attribution
    ///
    /// @param[in]  origin  Source of the initial item creation
    /// @param[in]  author  Optional attribution for the new history event
    ///
    /// @return     (Void) no return value
    ///
    mutating func recordCreation(_ origin: CardHistoryOrigin, author: CardHistoryAuthor? = nil)
    {
        guard !isSectionDivider, creationHistory == nil, let createdAt else
        {
            return
        }

        let context = CardHistoryContext(author: author ?? .local(), origin: origin)
        let event = CardEditRecord(id: UUID(), timestamp: createdAt, changes: [], context: context)

        editHistory = [event] + (editHistory ?? [])
    }
}


///
/// Card revision undo error
///
/// @section    Purpose
///     Distinguish revision conflicts from unavailable recoverable content
///
enum CardRevisionUndoError: Error
{
    case conflict
    case unavailable
}


/// @section Purpose
///     Select recoverable revision fields and apply conflict-checked revision Undo
extension CardEditRecord
{
    ///
    /// @fcn        CardEditRecord.undoableChanges
    /// @brief      Resolve undoable changes for CardEditRecord
    /// @details    Uses `changes.filter`
    ///
    /// @return     ([CardEditChange]) undoable changes
    ///
    var undoableChanges: [CardEditChange]
    {
        changes.filter
        {
            ["metadata", "word", "todayFocusTitle", "missedNote", "decision", "subtitleOverride", "descriptionOverride", "startDate",
                "startDateKind", "startIntent", "finishIntent",
             "dueDate", "dueDateKind", "location", "locationOptions", "planReminder"].contains($0.field)
        }
    }

    ///
    /// @fcn        CardEditRecord.undo(on:replacingConflicts:author:at:)
    /// @brief      Restore the selected revision or deletion through its accepted save boundary
    /// @details    Checks the selected recovery record and retains it when restoration is rejected
    ///
    /// @param[in]  card                Complete Card or Note record
    /// @param[in]  replacingConflicts  Whether confirmed conflicting field values may be replaced
    /// @param[in]  author              Optional attribution for the new history event
    /// @param[in]  date                Date represented by this operation
    ///
    /// @return     (KanbanCard) result produced from the current inputs and state
    ///
    /// @throws     Propagates errors from validation, decoding, persistence, or throwing callbacks
    ///
    func undo(
        on card:            KanbanCard,
        replacingConflicts: Bool               = false,
        author:             CardHistoryAuthor? = nil,
        at date:            Date               = .now) throws -> KanbanCard
    {
        let changes = undoableChanges

        let revisions = card.revisions

        guard !card.isEditingLocked, let index = revisions.firstIndex(of: self), !changes.isEmpty else
        {
            throw CardRevisionUndoError.unavailable
        }

        if !replacingConflicts
        {
            var affected = Set(changes.map(\.field))
            for pair: Set<String> in [["decision", "missedNote", "isTitleChecked"], ["startDate", "startDateKind", "startIntent"], ["dueDate", "dueDateKind", "finishIntent"]]
            {
                if !affected.isDisjoint(with: pair)
                {
                    affected.formUnion(pair)
                }
            }

            if revisions.dropFirst(index + 1).contains(where: { entry in
                entry.changes.contains { affected.contains($0.field) }
            })
            {
                throw CardRevisionUndoError.conflict
            }
        }

        var restored = card
        let decoder = JSONDecoder()
        let null = Data("null".utf8)

        ///
        /// @fcn        CardEditRecord.undo.restore(_:_:)
        /// @brief      Restore a field value after checking its current value for conflicts
        /// @details    Decodes the expected value before restoring the previous value or reporting
        ///             a conflict
        ///
        /// @param[in]  change   Mutation or stored field change to apply
        /// @param[in]  current  Current field value checked before restoration
        ///
        /// @return     (Value) result produced from the current inputs and state
        ///
        /// @throws     Propagates errors from validation, decoding, persistence, or throwing
        ///             callbacks
        ///
        func restore<Value: Codable & Equatable>(_ change: CardEditChange, _ current: Value) throws -> Value
        {
            let expected = try decoder.decode(Value.self, from: change.newValue ?? null)

            guard replacingConflicts || current == expected else
            {
                throw CardRevisionUndoError.conflict
            }

            return try decoder.decode(Value.self, from: change.previousValue ?? null)
        }


        for change in changes
        {
            switch change.field
            {
            case "word":
                restored.word = try restore(change, card.word)
            case "decision":
                guard !card.isTitleChecked, !card.isSectionDivider else { throw CardRevisionUndoError.conflict }
                if let decision = try restore(change, card.decision) {
                    guard decision == .skipped || decision == .canceled else { throw CardRevisionUndoError.conflict }
                    restored.setOutcome(decision)
                } else { restored.clearResolution() }
            case "missedNote":
                guard !card.isTitleChecked, !card.isSectionDivider else { throw CardRevisionUndoError.conflict }
                restored.setMissedNote(try restore(change, card.missedNote))
            case "metadata":
                var current = card.metadata
                current?.creationPlace = nil
                var value = try restore(change, current?.nonempty)
                if let place = card.metadata?.creationPlace {
                    if value == nil { value = CardMetadata(id: card.metadata?.id ?? UUID()) }
                    value?.creationPlace = place
                }
                restored.metadata = value
            case "todayFocusTitle":
                restored.todayFocusTitle = try restore(change, card.todayFocusTitle)
            case "subtitleOverride":
                restored.subtitleOverride = try restore(change, card.subtitleOverride)
            case "descriptionOverride":
                restored.descriptionOverride = try restore(change, card.descriptionOverride)
            case "planReminder":
                restored.planReminder = try restore(change, card.planReminder)
            case "startDate":
                restored.startDate = try restore(change, card.startDate)
            case "startDateKind":
                restored.startDateKind = try restore(change, card.startDateKind)
            case "dueDate":
                restored.dueDate = try restore(change, card.dueDate)
            case "dueDateKind":
                restored.dueDateKind = try restore(change, card.dueDateKind)
            case "location":
                restored.location = try restore(change, card.location)
            case "locationOptions":
                restored.locationOptions = try restore(change, card.locationOptions)
            default:
                break
            }
        }

        // Restore the intent after legacy date setters have run, independent of key order.
        for change in changes {
            if change.field == "startIntent" {
                restored.startSchedule.intent = try restore(change, card.startSchedule.intent.stored) ?? .init()
            } else if change.field == "finishIntent" {
                restored.finishSchedule.intent = try restore(change, card.finishSchedule.intent.stored) ?? .init()
            }
        }
        guard restored.startSchedule.intent.valid(date: restored.startDate, kind: restored.startDateKind),
              restored.finishSchedule.intent.valid(date: restored.dueDate, kind: restored.dueDateKind)
        else { throw CardRevisionUndoError.conflict }
        guard restored != card else
        {
            throw CardRevisionUndoError.unavailable
        }

        return restored.recordingEdits(from: card, at: date, author: author, undoing: self)
    }
}
