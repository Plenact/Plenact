// -------------------------------------------------------------------------------------------------
// @file       CardActivity.swift
// @brief      Card comments, generated activity, and emoji controls
// @details    Presents retained and derived activity while delegating mutations and authored
//             reactions to the current item owner
//
// -------------------------------------------------------------------------------------------------
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers


// --------------------------------------- MARK: - Activity ------------------------------------- //


///
/// Displays one activity event associated with the card
///
/// @section    Purpose
///     Render a compact activity entry with actor styling, event text, and timestamp
///
struct ActivityRow: View
{
    let text:       String              /* The main text content of the activity row */
    let actorColor: Color               /* The icon color for the activity actor     */
    let onDelete:   () -> Void          /* Activity deletion callback                */


    ///
    /// @fcn        ActivityRow.body
    /// @brief      Build the activity event row
    /// @details    Places generated activity copy beside the actor symbol inside a shared
    ///             swipe-delete row
    ///
    /// @return     (some View) rendered activity row
    ///
    /// @post       Deletion delegates to onDelete rather than removing a stored event directly
    ///
    /// @note       Today at 7:00 AM is fixed display copy, not a timestamp from persisted activity
    ///
    var body: some View                         /* Activity layout                       */
    {                                           /* Generated activity text and timestamp */
        ActivitySwipeRow(onDelete: onDelete)
        {
            HStack(alignment: .top, spacing: 10)
            {
                Image(systemName: "person.crop.circle.fill")
                .foregroundStyle(actorColor)

                VStack(alignment: .leading, spacing: 3)
                {
                    Text(text)
                    .font(.subheadline)

                    Text("Today at 7:00 AM")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
        }
    }
}


///
/// Renders a posted card comment and its authoring time in the activity feed
///
/// @section    Purpose
///     Present comment text and author context with a consistent activity timestamp
///
struct CommentActivityRow: View
{
    let comment:     KanbanComment      /* The comment data rendered by the row           */
    let memberColor: Color              /* The assigned icon color for the comment author */
    let onDelete:    () -> Void         /* The action invoked when the comment is deleted */

    ///
    /// @fcn        CommentActivityRow.body
    /// @brief      Present a stored comment with author styling and creation time
    /// @details    Combines author/body text and formats the persisted timestamp using abbreviated
    ///             date and shortened time inside the shared swipe-delete container
    ///
    /// @return     (some View) deletable comment activity row
    ///
    /// @post       Rendering does not modify the comment; deletion delegates to onDelete
    ///
    var body: some View                         /* Comment Activity layout           */
    {                                           /* Posted comment and authoring time */
        ActivitySwipeRow(onDelete: onDelete)
        {
            HStack(alignment: .top, spacing: 10)
            {
                Image(systemName: "person.crop.circle.fill")
                .foregroundStyle(memberColor)

                VStack(alignment: .leading, spacing: 3)
                {
                    (Text(comment.author).fontWeight(.semibold) + Text(" ") + Text(PlanRichText.display(comment.body)))
                    .font(.subheadline)

                    Text(comment.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
        }
    }
}


// -------------------------------------- MARK: - Previews -------------------------------------- //


///
/// Adds a trailing delete action revealed by swiping an activity row
///
/// @section    Purpose
///     Reuse one accessible swipe-to-delete presentation for card activity entries
///
struct ActivitySwipeRow<Content: View>: View
{
    let onDelete:                        () -> Void             /* The action invoked when the row is deleted     */
    let deletionAccessibilityLabel:      String                 /* Accessibility label for the swipe action       */
    let actionSymbol: String
    let actionColor: Color
    let isDestructive: Bool
    @ViewBuilder let content:            () -> Content          /* The content view rendered inside the swipe row */
    @State private var horizontalOffset: CGFloat = 0            /* The current horizontal offset of the swipe row */


    ///
    /// @fcn        ActivitySwipeRow.init(onDelete:deletionAccessibilityLabel:actionSymbol:actionColor:isDestructive:content:)
    /// @brief      Configure a reusable trailing destructive action
    /// @details    Retains the deletion callback, accessibility label, and content builder
    ///
    /// @param[in]  onDelete                    Delete action invoked by the exposed button or a
    ///                                         full left swipe
    /// @param[in]  deletionAccessibilityLabel  Accessible description for the delete action
    /// @param[in]  actionSymbol                Action symbol (String)
    /// @param[in]  actionColor                 Action color (Color)
    /// @param[in]  isDestructive               Is destructive (Bool)
    /// @param[in]  content                     Row content shown above the destructive background
    ///
    /// @return     (ActivitySwipeRow) configured activity row
    ///
    /// @post       Content construction and deletion are deferred until rendering/interaction
    ///
    init(
        onDelete:                   @escaping () -> Void,
        deletionAccessibilityLabel: String = "Delete activity",
        actionSymbol: String = "trash",
        actionColor: Color = .red,
        isDestructive: Bool = true,
        @ViewBuilder content:       @escaping () -> Content
    )
    {
        self.onDelete = onDelete
        self.deletionAccessibilityLabel = deletionAccessibilityLabel
        self.actionSymbol = actionSymbol
        self.actionColor = actionColor
        self.isDestructive = isDestructive
        self.content = content
    }


    ///
    /// @fcn        ActivitySwipeRow.body
    /// @brief      Wrap content in a custom horizontal swipe-to-delete surface
    /// @details    Clamps leftward translation to a 72-point button width and ignores
    ///             vertical-dominant gestures. Release beyond 36 points reveals the button; beyond
    ///             120 points deletes directly
    ///
    /// @return     (some View) clipped content over an accessible destructive button
    ///
    /// @post       Deletion invokes onDelete without a separate confirmation dialog; smaller
    ///             horizontal releases animate closed or open according to the threshold
    ///
    var body: some View                 /* Activity Swipe layout              */
    {                                   /* Swipe-to-delete activity container */
        ZStack(alignment: .trailing)
        {
            Button(role: isDestructive ? .destructive : nil, action: onDelete)
            {
                Image(systemName: actionSymbol)
                .foregroundStyle(.white)
                .frame(width: 72)
                .frame(maxHeight: .infinity)
                .background(actionColor)
            }

            .buttonStyle(.plain)
            .accessibilityLabel(deletionAccessibilityLabel)
            .frame(width: -horizontalOffset, alignment: .trailing)
            .clipped()
            .allowsHitTesting(horizontalOffset < 0)
            .accessibilityHidden(horizontalOffset == 0)

            content()
            .padding(.vertical, 7)
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .offset(x: horizontalOffset)
            .simultaneousGesture(

                DragGesture(minimumDistance: 12)
                .onChanged
                {
                    value in
                    guard abs(value.translation.width) > abs(value.translation.height) else
                    {
                        return
                    }

                    horizontalOffset = min(0, max(-72, value.translation.width))
                }

                .onEnded
                {
                    value in
                    guard abs(value.translation.width) > abs(value.translation.height) else
                    {
                        return
                    }

                    withAnimation(.easeOut(duration: 0.2))
                    {
                        if value.translation.width < -120
                        {
                            onDelete()
                        }
                        else
                        {
                            horizontalOffset = value.translation.width < -36 ? -72 : 0
                        }
                    }
                }
            )
        }

        .clipped()
        .accessibilityAction(named: Text(deletionAccessibilityLabel)) { onDelete() }
    }
}


///
/// Presents authored emoji reactions and reaction actions
///
/// @section    Purpose
///     Groups matching emoji for display and delegates toggling or adding to the owner using the
///     current author identity
///
struct ItemReactionStrip: View
{
    let reactions:      [ItemEmojiReaction]     /* Stored item reactions  */
    let authorID:       UUID?                   /* Author ID              */
    let onToggle:       (String) -> Void        /* Toggle item completion */
    let onAdd:          ()       -> Void        /* Add callback           */

    ///
    /// @fcn        ItemReactionStrip.emojis
    /// @brief      Resolve emojis for ItemReactionStrip
    /// @details    Uses `reactions.reduce`
    ///
    /// @return     ([String]) emojis
    ///
    private var emojis: [String]        /* Available emoji choices */
    {
        reactions.reduce(into: [])
        {
            if !$0.contains($1.emoji)
            {
                $0.append($1.emoji)
            }
        }
    }

    ///
    /// @fcn        ItemReactionStrip.body
    /// @brief      Build the item reaction strip interface
    /// @details    Includes “Add reaction” in the rendered content
    ///
    /// @return     (some View) item reaction strip content
    ///
    var body: some View         /* Item Reaction Strip layout */
    {
        ScrollView(.horizontal)
        {
            HStack(spacing: 8)
            {
                ForEach(emojis, id: \.self)
                {
                    emoji in

                    let matching = reactions.filter     /* Values matching the query */
                    {
                        $0.emoji == emoji
                    }

                    let mine = matching.contains        /* Mine operation value */
                    {
                        $0.authorID == authorID
                    }

                    Button
                    {
                        onToggle(emoji)
                    }
                    label:
                    {
                        HStack(spacing: 4)
                        {
                            Text(emoji).font(.title3)
                            if matching.count > 1
                            {
                                Text("\(matching.count)").font(.caption)
                            }
                        }
                        .padding(.horizontal, 10).frame(minHeight: 44)
                        .background(
                            mine ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.1), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        """
                        \(emoji), \(matching.count) reaction\(
                            matching.count == 1 ? "" : "s"
                        )
                        """
                    )
                    .accessibilityHint(mine ? "Remove your reaction" : "Add your reaction")
                }

                Button(action: onAdd)
                {
                    Label("Add reaction", systemImage: "face.smiling").font(.subheadline).frame(minHeight: 44)
                }
                .buttonStyle(.plain).foregroundStyle(.tint)
                .accessibilityIdentifier("item.addReaction")
            }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }
}


///
/// Presents suggested and custom emoji choices
///
/// @section    Purpose
///     Reports a selected reaction through the callback and dismisses without writing Card state
///     directly
///
struct ItemReactionPicker: View
{
    let selected: Set<String>                           /* Current selection              */
    let onChoose: (String) -> Void                      /* Choose callback                */
    @Environment(\.dismiss) private var dismiss         /* Close the current presentation */
    @State private var custom = ""                      /* User-defined configuration     */
    private let choices       = [                       /* Available user selections      */
            "❤️", "👍", "🎉", "😊", "✨", "💪", "🔥", "🙌", "🤔", "🙏", "👏", "😂", "😍", "🥰", "🌱",
                "☀️",
                "😅",
                "😮",
                "😔",
                "💡",
                "🎯",
                "🫶",
            "😎", "✅"
    ]


    ///
    /// @fcn        ItemReactionPicker.choose(_:)
    /// @brief      Submit a chosen emoji and close the picker
    /// @details    Invokes the supplied emoji callback and then dismisses; validation and
    ///             persistence belong to the callback's owner
    ///
    /// @param[in]  emoji  Emoji text proposed for a reaction or check-in mood
    ///
    /// @return     (Void) no return value
    ///
    private func choose(_ emoji: String)
    {
        onChoose(emoji);
        dismiss()
    }


    ///
    /// @fcn        ItemReactionPicker.body
    /// @brief      Build the item reaction picker interface
    /// @details    Includes “Another emoji”, “Type or paste one emoji” and “Use emoji” in the
    ///             rendered content
    ///
    /// @return     (some View) item reaction picker content
    ///
    var body: some View         /* Item Reaction Picker layout */
    {
        NavigationStack
        {
            Form
            {
                Section
                {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 48))], spacing: 12)
                    {
                        ForEach(choices, id: \.self)
                        {
                            emoji in
                            Button
                            {
                                choose(emoji)
                            }
                            label:
                            {
                                Text(emoji).font(.largeTitle).frame(width: 48, height: 48)
                                .background(
                                    selected.contains(emoji) ? Color.accentColor.opacity(0.15) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(emoji)
                            .accessibilityHint(selected.contains(emoji) ? "Remove your reaction" :
                                "Add your reaction"
                            )
                        }
                    }
                }
                footer:
                {
                    Text(
                        """
                        Choose what feels right. Tap one of your reactions again to remove it. \
                        Reactions do not change importance, bookmarks, or completion
                        """
                    )
                }

                Section("Another emoji")
                {
                    TextField("Type or paste one emoji", text: $custom).textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    Button("Use emoji")
                    {
                        if let emoji = ItemEmojiReaction.validatedEmoji(custom)
                        {
                            choose(emoji)
                        }
                    }
                    .disabled(ItemEmojiReaction.validatedEmoji(custom) == nil)
                }
            }
            .navigationTitle("Add reaction").navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button("Cancel")
                    {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}


///
/// Displays a noninteractive reaction summary
///
/// @section    Purpose
///     Keeps Card preview opening, reordering, and swipe gestures available rather than adding
///     reaction mutation controls
///
struct ItemReactionPreview: View
{
    let card:           KanbanCard      /* Card under consideration */

    ///
    /// @fcn        ItemReactionPreview.emojis
    /// @brief      Resolve emojis for ItemReactionPreview
    /// @details    Uses `card.previewReactions.reduce`
    ///
    /// @return     ([String]) emojis
    ///
    private var emojis: [String]        /* Available emoji choices */
    {
        card.previewReactions.reduce(into: [])
        {
            if !$0.contains($1.emoji)
            {
                $0.append($1.emoji)
            }
        }
    }

    ///
    /// @fcn        ItemReactionPreview.body
    /// @brief      Build the item reaction preview interface
    /// @details    Composes `ViewThatFits`, `Array` and `Text` for ItemReactionPreview
    ///
    /// @return     (some View) item reaction preview content
    ///
    var body: some View         /* Item Reaction Preview layout */
    {
        if !emojis.isEmpty
        {
            ViewThatFits(in: .horizontal)
            {
                summary(emojis)
                summary(Array(emojis.prefix(3)), remaining: max(0, emojis.count - 3))
                Text("😊 \(card.previewReactions.count)").font(.caption)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                "Reactions: "
                + emojis.map
                {
                    emoji in
                                                        """
                                                        \(emoji), \(
                                                            card.previewReactions.filter {
                                                                $0.emoji == emoji
                                                            }.count
                                                        )
                                                        """
                } .joined(separator: ", "))
        }
    }


    ///
    /// @fcn        ItemReactionPreview.summary(_:remaining:)
    /// @brief      Build a compact emoji and reaction-count preview
    /// @details    Displays each distinct visible emoji, its count when greater than one, and an
    ///             additional-emoji count when the supplied remaining value is positive
    ///
    /// @param[in]  values     Values to summarize in their supplied order
    /// @param[in]  remaining  Number of additional reactions omitted from the visible emoji summary
    ///
    /// @return     (some View) a compact emoji and reaction-count preview
    ///
    private func summary(_ values: [String], remaining: Int = 0) -> some View
    {
        HStack(spacing: 6)
        {
            ForEach(values, id: \.self)
            {
                emoji in
                HStack(spacing: 2)
                {
                    Text(emoji)

                    let count = card.previewReactions.filter    /* Number of entries */
                    {
                        $0.emoji == emoji
                    } .count

                    if count > 1
                    {
                        Text("\(count)").font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }

            if remaining > 0
            {
                Text("+\(remaining)").font(.caption).foregroundStyle(.secondary)
            }
        } .font(.subheadline).fixedSize()
    }
}


///
/// Optional, deliberately nonblocking completion context for Cards and Notes
///
/// @section    Purpose
///     Edit only the current completion, and review previous experiences without overwriting them
///
struct CompletionReflectionSheet: View
{
    let card: KanbanCard
    let onSave: (UUID?, Int?, String) -> Bool
    let onDelete: ((ItemCompletionEvent) -> Bool)?
    @State private var pendingDeletion: ItemCompletionEvent?
    @State private var removedEvents: Set<UUID> = []
    @State private var deletionFailed = false
    @Environment(\.dismiss) private var dismiss
    @State private var rating: Int
    @State private var reflection: String
    @State private var failed = false
    private let eventID: UUID?
    private let ratingLabels = [
        "Not rated", "Not as hoped", "A little rough", "Okay", "Well", "Really well"
    ]

    ///
    /// @fcn        CompletionReflectionSheet.init(card:onSave:onDelete:)
    /// @brief      Start a draft from the current event without mutating its owner
    /// @details    Sets `card`, `onSave` and `onDelete` during construction
    ///
    /// @param[in]  card      Card to process
    /// @param[in]  onSave    Callback for on save
    /// @param[in]  onDelete  Callback for on delete
    ///
    /// @return     (CompletionReflectionSheet) Initialized instance
    ///
    init(card: KanbanCard, onSave: @escaping (UUID?, Int?, String) -> Bool,
         onDelete: ((ItemCompletionEvent) -> Bool)? = nil)
    {
        self.card = card
        self.onSave = onSave
        self.onDelete = onDelete
        eventID = card.currentCompletion?.id
        _rating = State(initialValue: card.currentCompletion?.rating ?? 0)
        _reflection = State(initialValue: card.currentCompletion?.reflection ?? "")
    }


    ///
    /// @fcn        CompletionReflectionSheet.body
    /// @brief      Present an optional reflection, explicit Save, and retained past completions
    /// @details    Includes “Completion time not recorded”, “How did it go?” and “Rating
    ///             (optional)” in the rendered content
    ///
    /// @return     (some View) completion reflection sheet content
    ///
    var body: some View
    {
        NavigationStack
        {
            Form
            {
                Section
                {
                    Text(card.word).font(.headline)
                    if let date = card.currentCompletion?.completedAt
                    {
                        LabeledContent("Completed", value: date.formatted(date: .abbreviated,
                                                                         time: .shortened))
                    }
                    else if card.isTitleChecked
                    {
                        Text("Completion time not recorded").foregroundStyle(.secondary)
                    }
                }
                if card.isTitleChecked && !card.isEditingLocked
                {
                    Section("How did it go?")
                    {
                        Picker("Rating (optional)", selection: $rating)
                        {
                            ForEach(0..<ratingLabels.count, id: \.self)
                            { value in
                                Text(value == 0 ? ratingLabels[value] :
                                     "\(value)/5 · \(ratingLabels[value])").tag(value)
                            }
                        }
                        Text("This is about your experience. A rating is always optional")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Section("Reflection (optional)")
                    {
                        TextEditor(text: $reflection).frame(minHeight: 120)
                            .accessibilityLabel("Completion reflection")
                        Text("A few words about what happened, what changed, or how you felt")
                            .font(.footnote).foregroundStyle(.secondary)
                        if reflection.count > 2_000
                        {
                            Text("Please keep your reflection to 2,000 characters")
                                .foregroundStyle(.red)
                        }
                    }
                }
                if !pastEvents.isEmpty
                {
                    Section(card.isTitleChecked && !card.isEditingLocked
                            ? "Earlier completions" : "Completion history")
                    {
                        ForEach(pastEvents) { event in
                            VStack(alignment: .leading, spacing: 6)
                            {
                                Text(event.completedAt?.formatted(
                                    date: .abbreviated, time: .shortened)
                                     ?? "Completion time not recorded").font(.subheadline)
                                if let value = event.rating, (1...5).contains(value)
                                {
                                    Text("\(value)/5 · \(ratingLabels[value])")
                                }
                                if let text = event.reflection { Text(text) }
                                if event.rating == nil && event.reflection == nil
                                {
                                    Text("No reflection added").foregroundStyle(.secondary)
                                }
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false)
                            {
                                if !card.isEditingLocked, onDelete != nil
                                {
                                    Button("Delete", role: .destructive) { pendingDeletion = event }
                                        .accessibilityLabel("Delete earlier completion")
                                }
                            }
                        }
                    }
                }
                if deletionFailed
                {
                    Text("Could not delete this completion. It may have changed, or saving failed. Please reopen and try again")
                        .foregroundStyle(.red).accessibilityIdentifier("completion.deleteFailure")
                }
                if failed
                {
                    Text("Could not save. Your draft is retained. Please try again")
                        .foregroundStyle(.red).accessibilityIdentifier("completion.saveFailure")
                }
            }
            .navigationTitle(card.isTitleChecked ? "How did it go?" : "Completion history")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button(card.isTitleChecked && !card.isEditingLocked ? "Cancel" : "Done")
                    {
                        dismiss()
                    }
                }
                if card.isTitleChecked && !card.isEditingLocked
                {
                    ToolbarItem(placement: .confirmationAction)
                    {
                        Button("Save")
                        {
                            if onSave(eventID, rating == 0 ? nil : rating, reflection) { dismiss() }
                            else { failed = true }
                        }
                        .disabled(reflection.count > 2_000)
                        .accessibilityIdentifier("completion.save")
                    }
                }
            }
        }
        .confirmationDialog("Delete this earlier completion?", isPresented: Binding(
            get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
            titleVisibility: .visible)
        {
            Button("Delete completion", role: .destructive)
            {
                guard let event = pendingDeletion else { return }
                if onDelete?(event) == true
                {
                    removedEvents.insert(event.id)
                    deletionFailed = false
                }
                else { deletionFailed = true }
                pendingDeletion = nil
            }
            Button("Cancel", role: .cancel) { pendingDeletion = nil }
        }
        message: { Text("This removes that completion record, including its rating and reflection. Your item's current completion state stays unchanged") }
    }

    ///
    /// @fcn        CompletionReflectionSheet.pastEvents
    /// @brief      Current completion remains in the editor; reopening exposes every retained event
    ///             as history
    /// @details    Uses `removedEvents.contains`
    ///
    /// @return     ([ItemCompletionEvent]) past events
    ///
    private var pastEvents: [ItemCompletionEvent]
    {
        (card.completionEvents ?? []).reversed().filter
        {
            !removedEvents.contains($0.id) && (card.isEditingLocked || $0.id != card.currentCompletion?.id)
        }
    }
}


///
/// A user-initiated check-off eligible for a gentle optional reflection invitation
///
/// @section    Purpose
///     Retain the completed item while a reflection is requested
///
struct CompletionReflectionRequest: Identifiable, Equatable
{
    /// One timeout and fade for Focus, Day/List, Week/Board, and detail invitations
    static let displayDuration: Duration = .seconds(2)
    static let fadeDuration: Double = 0.2

    let listID: Int
    let cardID: Int
    let id: UUID

    ///
    /// @fcn        CompletionReflectionRequest.init(before:after:listID:)
    /// @brief      Suggest only a newly accepted completion, never an existing checkmark or failed
    ///             save
    /// @details    Sets `listID` during construction
    ///
    /// @param[in]  before  Before (KanbanCard)
    /// @param[in]  after   After (KanbanCard)
    /// @param[in]  listID  List ID (Int)
    ///
    /// @return     (CompletionReflectionRequest?) Initialized instance or nil if initialization
    ///             fails
    ///
    init?(before: KanbanCard, after: KanbanCard, listID: Int)
    {
        guard before.id == after.id, !before.isTitleChecked, after.isTitleChecked,
              !after.isEditingLocked, !after.isSectionDivider,
              let event = after.currentCompletion else { return nil }
        self.listID = listID
        cardID = after.id
        id = event.id
    }


    ///
    /// @fcn        CompletionReflectionRequest.card(in:)
    /// @brief      Resolve the exact live item so moving, deleting, or unchecking cannot target
    ///             another item
    /// @details    Uses `lists.first`
    ///
    /// @param[in]  lists  Lists ([KanbanList])
    ///
    /// @return     (KanbanCard?) card when available
    ///
    func card(in lists: [KanbanList]) -> KanbanCard?
    {
        lists.first { $0.id == listID }?.cards.first { $0.id == cardID }
    }


    ///
    /// @fcn        CompletionReflectionRequest.save(in:eventID:rating:text:)
    /// @brief      Merge only reflection fields into the still-matching completion
    /// @details    Uses `lists.firstIndex` and `updated.setCompletionReflection`
    ///
    /// @param[in,out] lists    Lists (inout [KanbanList])
    /// @param[in]     eventID  Event ID (UUID?)
    /// @param[in]     rating   Rating (Int?)
    /// @param[in]     text     Text to process
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func save(in lists: inout [KanbanList], eventID: UUID?, rating: Int?, text: String) -> Bool
    {
        guard eventID == id, let owner = lists.firstIndex(where: { $0.id == listID }),
              let index = lists[owner].cards.firstIndex(where: { $0.id == cardID }) else { return false }
        var updated = lists[owner].cards[index]
        guard updated.currentCompletion?.id == id,
              updated.setCompletionReflection(eventID: id, rating: rating, text: text) else { return false }
        lists[owner].cards[index] = updated
        return true
    }


    ///
    /// @fcn        CompletionReflectionRequest.save(in:eventID:rating:text:)
    /// @brief      Respect owner bindings that refuse an update, keeping the editor draft on
    ///             failure
    /// @details    Requires `save(in: &updated, eventID: eventID, rating: rating, text: text)`
    ///             before continuing
    ///
    /// @param[in]  lists    Lists (Binding<[KanbanList]>)
    /// @param[in]  eventID  Event ID (UUID?)
    /// @param[in]  rating   Rating (Int?)
    /// @param[in]  text     Text to process
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    @MainActor
    func save(in lists: Binding<[KanbanList]>, eventID: UUID?, rating: Int?, text: String) -> Bool
    {
        var updated = lists.wrappedValue
        guard save(in: &updated, eventID: eventID, rating: rating, text: text) else { return false }
        lists.wrappedValue = updated
        return card(in: lists.wrappedValue)?.currentCompletion == card(in: updated)?.currentCompletion
    }


    ///
    /// @fcn        CompletionReflectionRequest.deleteEarlier(in:event:)
    /// @brief      Delete earlier for CompletionReflectionRequest
    /// @details    Requires `updated.removeEarlierCompletion(event)` before continuing
    ///
    /// @param[in,out] lists  Lists (inout [KanbanList])
    /// @param[in]     event  Event (ItemCompletionEvent)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func deleteEarlier(in lists: inout [KanbanList], event: ItemCompletionEvent) -> Bool
    {
        guard let owner = lists.firstIndex(where: { $0.id == listID && !$0.isArchived }),
              let item = lists[owner].cards.firstIndex(where: { $0.id == cardID }),
              lists[owner].cards[item].currentCompletion?.id == id else { return false }
        var updated = lists[owner].cards[item]
        guard updated.removeEarlierCompletion(event) else { return false }
        lists[owner].cards[item] = updated
        return true
    }


    ///
    /// @fcn        CompletionReflectionRequest.deleteEarlier(in:event:)
    /// @brief      Delete earlier for CompletionReflectionRequest
    /// @details    Requires `deleteEarlier(in: &updated, event: event)` before continuing
    ///
    /// @param[in]  lists  Lists (Binding<[KanbanList]>)
    /// @param[in]  event  Event (ItemCompletionEvent)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    @MainActor
    func deleteEarlier(in lists: Binding<[KanbanList]>, event: ItemCompletionEvent) -> Bool
    {
        var updated = lists.wrappedValue
        guard deleteEarlier(in: &updated, event: event) else { return false }
        lists.wrappedValue = updated
        guard let saved = card(in: lists.wrappedValue) else { return false }
        return saved.currentCompletion?.id == id && saved.completionEvents?.contains(where: { $0.id == event.id }) != true
    }

}

///
/// A nonmodal invitation; dismissing or ignoring it never changes completion or stored feedback
///
/// @section    Purpose
///     Offer a prompt associated with completion
///
struct CompletionReflectionSuggestion: ViewModifier
{
    @Binding var request: CompletionReflectionRequest?
    let currentCard: (CompletionReflectionRequest) -> KanbanCard?
    let onSave: (CompletionReflectionRequest, UUID?, Int?, String) -> Bool
    var onDelete: ((CompletionReflectionRequest, ItemCompletionEvent) -> Bool)? = nil
    var additionalBottomInset: CGFloat = 0
    var onUndo: ((CompletionReflectionRequest) -> Void)? = nil
    @Environment(\.workspaceBottomBarHeight) private var toolbarHeight
    @State private var editorRequest: CompletionReflectionRequest?

    ///
    /// @fcn        CompletionReflectionSuggestion.body(content:)
    /// @brief      Offer an optional editor above existing navigation, without changing list
    ///             geometry
    /// @details    Includes “How did it go?”, “Optional reflection · ” and “Undo” in the rendered
    ///             content
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) completion reflection suggestion content
    ///
    func body(content: Content) -> some View
    {
        content
            .overlay(alignment: .bottom)
            {
                if let request, let card = currentCard(request),
                   card.currentCompletion?.id == request.id
                {
                    HStack(spacing: 8)
                    {
                        Button
                        {
                            editorRequest = request
                            self.request = nil
                        }
                        label:
                        {
                            HStack(spacing: 10)
                            {
                                Image(systemName: "text.bubble")
                                VStack(alignment: .leading, spacing: 3)
                                {
                                    Text("How did it go?").font(.subheadline.bold())
                                    Text("Optional reflection · " + card.word)
                                        .font(.caption).lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("completion.reflectionSuggestion")
                        if let onUndo {
                            Button("Undo") { onUndo(request) }
                                .frame(minWidth: 44, minHeight: 44)
                                .accessibilityLabel("Undo completion")
                        }
                        Button
                        {
                            self.request = nil
                        }
                        label:
                        {
                            Image(systemName: "xmark").frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                        .accessibilityLabel("Skip reflection")
                    }
                    .padding(12)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                    .frame(maxWidth: 480)
                    .padding(.horizontal, 16)
                    .padding(.bottom, additionalBottomInset)
                    .modifier(WorkspaceNoticePlacement(fallback: toolbarHeight + 12))
                    .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: CompletionReflectionRequest.fadeDuration), value: request?.id)
            .onChange(of: liveCompletionID)
            { _, value in
                if let request, value != request.id { self.request = nil }
            }
            .task(id: request?.id)
            {
                guard let id = request?.id, !UIAccessibility.isVoiceOverRunning else { return }
                do { try await Task.sleep(for: onUndo == nil ? CompletionReflectionRequest.displayDuration : .seconds(5)) }
                catch { return }
                if request?.id == id && !UIAccessibility.isVoiceOverRunning { request = nil }
            }
            .sheet(item: $editorRequest)
            { selected in
                if let card = currentCard(selected), card.currentCompletion?.id == selected.id
                {
                    CompletionReflectionSheet(card: card,
                        onSave: { eventID, rating, text in onSave(selected, eventID, rating, text) },
                        onDelete: onDelete.map { delete in { event in delete(selected, event) } })
                }
                else
                {
                    VStack
                    {
                        ContentUnavailableView("Completion no longer available",
                                               systemImage: "checkmark.circle")
                        Button("Done") { editorRequest = nil }.padding()
                    }
                }
            }
            .onDisappear { request = nil }
    }


    ///
    /// @fcn        CompletionReflectionSuggestion.liveCompletionID
    /// @brief      Live state invalidates the banner immediately after Undo, deletion, or reopening
    /// @details    Uses `request.flatMap`
    ///
    /// @return     (UUID?) live completion ID when available
    ///
    private var liveCompletionID: UUID?
    {
        request.flatMap { currentCard($0)?.currentCompletion?.id }
    }
}

extension View
{
    ///
    /// @fcn        View.completionReflectionSuggestion(request:lists:additionalBottomInset:)
    /// @brief      Attach the shared invitation to a live Week or personal List owner binding
    /// @details    Composes `CompletionReflectionSuggestion` for View
    ///
    /// @param[in]  request                Request (Binding<CompletionReflectionRequest?>)
    /// @param[in]  lists                  Lists (Binding<[KanbanList]>)
    /// @param[in]  additionalBottomInset  Additional bottom inset (CGFloat)
    ///
    /// @return     (some View) completion reflection suggestion view
    ///
    func completionReflectionSuggestion(
        request: Binding<CompletionReflectionRequest?>, lists: Binding<[KanbanList]>,
        additionalBottomInset: CGFloat = 0) -> some View
    {
        modifier(CompletionReflectionSuggestion(request: request,
            currentCard: { $0.card(in: lists.wrappedValue) },
            onSave: { selected, eventID, rating, text in
                selected.save(in: lists, eventID: eventID, rating: rating, text: text)
            }, onDelete: { selected, event in selected.deleteEarlier(in: lists, event: event) },
            additionalBottomInset: additionalBottomInset))
    }
}


///
/// A retained completion experience in the item's Activity feed, without inventing actor or time
///
/// @section    Purpose
///     Present one change in completion history
///
struct CompletionActivityRow: View
{
    let entry: ItemCompletionActivityEntry
    let onHide: () -> Void

    ///
    /// @fcn        CompletionActivityRow.event
    /// @brief      Resolve event for CompletionActivityRow
    /// @details    Returns `entry.event`
    ///
    /// @return     (ItemCompletionEvent) event
    ///
    private var event: ItemCompletionEvent { entry.event }

    ///
    /// @fcn        CompletionActivityRow.title
    /// @brief      Resolve title for CompletionActivityRow
    /// @details    Uses `entry.kind`
    ///
    /// @return     (String) title
    ///
    private var title: String
    {
        switch entry.kind
        {
        case .completed: "Marked complete"
        case .reflection: "Completion reflection"
        case .markedIncomplete: "Marked incomplete"
        }
    }

    ///
    /// @fcn        CompletionActivityRow.symbol
    /// @brief      Resolve symbol for CompletionActivityRow
    /// @details    Uses `entry.kind`
    ///
    /// @return     (String) symbol
    ///
    private var symbol: String
    {
        switch entry.kind
        {
        case .completed: "checkmark.circle.fill"
        case .reflection: "checkmark.bubble.fill"
        case .markedIncomplete: "arrow.uturn.backward"
        }
    }

    ///
    /// @fcn        CompletionActivityRow.body
    /// @brief      Render saved feedback and its actual completion time without changing the event
    /// @details    Composes `ActivitySwipeRow`, `HStack` and `Image` for CompletionActivityRow
    ///
    /// @return     (some View) completion activity row content
    ///
    var body: some View
    {
        ActivitySwipeRow(onDelete: onHide, deletionAccessibilityLabel: "Hide activity entry",
                         actionSymbol: "eye.slash", actionColor: .orange, isDestructive: false)
        {
            HStack(alignment: .top, spacing: 10)
            {
                Image(systemName: symbol)
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 4)
                {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                    if entry.kind == .reflection, let rating = event.rating
                    {
                        Text("How it went: \(rating)/5").font(.subheadline)
                    }
                    if entry.kind == .reflection, let text = event.reflection,
                       !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    {
                        Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    }
                    Text(entry.timestamp.map
                    {
                        (entry.kind == .markedIncomplete ? "Unchecked " : "Completed ")
                            + $0.formatted(date: .abbreviated, time: .shortened)
                    } ?? "Completion time not recorded")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
        }
        .accessibilityIdentifier("activity.completion." + entry.id)
    }
}
