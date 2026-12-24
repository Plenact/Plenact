// -------------------------------------------------------------------------------------------------
// @file       ChecklistViews.swift
// @brief      Typed checklist action presentation and editing
// @details    Coordinates completion, nested details, linked destinations, text entry, and
//             action-type drafts through owner callbacks
//
// -------------------------------------------------------------------------------------------------
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers


// --------------------------------------- MARK: - Action Detail ------------------------------- //


///
/// Presents reduced card-like context owned by one checklist action
///
/// @section    Purpose
///     Edit an action's description, nested checklist completion, and comments without creating an
///     independent Board card or allowing recursive Action Details
///
struct ChecklistActionDetailView: View
{
    let title:           String                                         /* Owning action title */
    let currentUserName: String                                         /* Comment author name */
    let onSave:          (KanbanChecklistActionDetail) -> Void          /* Save callback       */

    @Environment(\.dismiss) private var dismiss         /* Sheet dismissal     */

    @State private var detailID:        UUID                    /* Stable detail ID  */
    @State private var descriptionText: String                  /* Description draft */
    @State private var checklists:      [KanbanChecklist]       /* Nested actions    */
    @State private var comments:        [KanbanComment]         /* Detail comments   */
    @State private var commentDraft = ""                        /* New comment draft */


    ///
    /// @fcn        ChecklistActionDetailView.init(title:detail:currentUserName:onSave:)
    /// @brief      Initialize the reduced Action Detail editor
    /// @details    Copies persisted values into local draft state so Cancel remains non-destructive
    ///
    /// @param[in]  title            Owning checklist action title
    /// @param[in]  detail           Persisted reduced detail content
    /// @param[in]  currentUserName  Name used for newly posted comments
    /// @param[in]  onSave           Callback receiving the completed detail snapshot
    ///
    /// @return     (ChecklistActionDetailView) configured reduced detail editor
    ///
    /// @post       The source detail and parent card remain unchanged until explicit Save
    ///
    init(
        title:           String,
        detail:          KanbanChecklistActionDetail,
        currentUserName: String,
        onSave:          @escaping (KanbanChecklistActionDetail) -> Void
    )
    {
        self.title = title
        self.currentUserName = currentUserName
        self.onSave = onSave

        _detailID = State(initialValue: detail.id)
        _descriptionText = State(initialValue: detail.description)
        _checklists = State(initialValue: detail.checklists)
        _comments = State(initialValue: detail.comments)
    }


    ///
    /// @fcn        ChecklistActionDetailView.toggleItem(checklistID:itemID:)
    /// @brief      Toggle one nested standard action
    /// @details    Updates completion by stable checklist and item identity
    ///
    /// @param[in]  checklistID  Stable nested checklist identity
    /// @param[in]  itemID       Stable nested action identity
    ///
    /// @return     (Void) updates local Action Detail draft state
    ///
    /// @post       Missing checklist/item IDs do nothing; no parent snapshot is emitted until Save
    ///
    private func toggleItem(checklistID: UUID, itemID: UUID)
    {
        guard
        let checklistIndex = checklists.firstIndex(where:
            {                                                   /* Nested checklist containing the action to toggle */
                $0.id == checklistID
            })
        else
        {
            return
        }


        let checklist = checklists[checklistIndex]      /* Nested checklist snapshot */

        guard
        let itemIndex = checklist.items.firstIndex(where:
            {                                                   /* Nested action whose completion state is toggled */
                $0.id == itemID
            })
        else
        {
            return
        }


        var items = checklist.items     /* Mutable nested actions */

        items[itemIndex].isCompleted.toggle()

        checklists[checklistIndex] = KanbanChecklist(
            id: checklist.id,
            title: checklist.title, subtitle: checklist.subtitle, style: checklist.style, showsCompletedCount: checklist.showsCompletedCount,
            items: items
        )
    }


    ///
    /// @fcn        ChecklistActionDetailView.postComment
    /// @brief      Append the current non-empty comment draft
    /// @details    Trims surrounding whitespace and attributes the comment to the current actor
    ///
    /// @return     (Void) updates local comments and clears a valid draft
    ///
    /// @post       Blank input leaves the draft unchanged; comments remain local until Save
    ///
    private func postComment()
    {
        let trimmedDraft = commentDraft.trimmingCharacters(in: .whitespacesAndNewlines)         /* Normalized comment */

        guard !PlanRichText.plain(trimmedDraft).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else
        {
            return
        }


        comments.append(KanbanComment(author: currentUserName, body: trimmedDraft))

        commentDraft = ""
    }


    ///
    /// @fcn        ChecklistActionDetailView.body
    /// @brief      Build the reduced Action Detail form
    /// @details    Presents description, nested completion, comments, and explicit Save/Cancel
    ///             actions
    ///
    /// @return     (some View) reduced detail editing sheet
    ///
    /// @post       Save emits a detail snapshot retaining its ID, then dismisses. Cancel discards
    ///             draft description, completion, and comment edits
    ///
    var body: some View         /* Checklist detail editor           */
    {                           /* Reduced Action Detail editor form */
        NavigationStack
        {
            Form
            {
                Section("Description")
                {
                    RichTextEditor(placeholder: "Description", text: $descriptionText)
                }


                ForEach(checklists)
                {
                    checklist in
                    Section(checklist.title)
                    {
                        if let subtitle = checklist.subtitle
                        {
                            Text(subtitle).font(.caption).foregroundStyle(.secondary)
                        }
                        ForEach(checklist.items)
                        {
                            item in
                            Button
                            {
                                toggleItem(checklistID: checklist.id, itemID: item.id)
                            }
                            label:
                            {
                                Label(
                                    item.title,
                                    systemImage: item.isCompleted ? "checkmark.square.fill" :
                                        "square"
                                )
                                .foregroundStyle(item.isCompleted ? .secondary : .primary)
                            }

                            .buttonStyle(.plain)
                            .accessibilityLabel(
                                item.isCompleted ? "Mark \(item.title) incomplete" :
                                    "Mark \(item.title) complete"
                                )
                        }
                    }
                }


                Section("Comments")
                {
                    if comments.isEmpty
                    {
                        Text("No comments yet")
                        .foregroundStyle(.secondary)
                    }


                    ForEach(comments)
                    {
                        comment in
                        VStack(alignment: .leading, spacing: 3)
                        {
                            Text(comment.author)
                            .font(.caption.weight(.semibold))
                            Text(PlanRichText.display(comment.body))
                        }
                    }


                    HStack
                    {
                        RichTextEditor(
                            placeholder: "Add comment", text: $commentDraft, minimumHeight: 24, verticalInset: 2)

                        Button(action: postComment)
                        {
                            Image(systemName: "paperplane.fill")
                        }

                        .disabled(
                            PlanRichText.plain(commentDraft).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        )
                        .accessibilityLabel("Post action comment")
                    }
                }
            }

            .navigationTitle(title)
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
                        onSave(
                            KanbanChecklistActionDetail(
                                id: detailID,
                                description: descriptionText,
                                checklists: checklists,
                                comments: comments
                            ))
                        dismiss()
                    }
                }
            }
        }

        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}


// --------------------------------------- MARK: - Checklist ------------------------------------ //


///
/// Displays a checklist group and its completion count
///
/// @section    Purpose
///     Present checklist progress together with each item and its completion state
///
/// @note       Completion is supplied by the parent so this view remains presentation-focused
///
struct ChecklistBlock: View
{
    @AppStorage(CardContentExpansionPolicy.key) private var expandsSectionsOnAdd = true
    let checklist: KanbanChecklist                                                                      /* The checklist data rendered by the block                                */
    let workspace: StepWorkspace?
    let onReplace: (KanbanChecklist) -> Bool
    let onCreateStep: (String, UUID?) -> Bool
    @State private var circular = false
    @State private var showsPicker = false
    @State private var showsCreation = false
    @State private var createName = ""
    @State private var replacing: UUID?
    @State private var failed = false
    @State private var opened: PlanningSearchResult?

    ///
    /// @fcn        ChecklistBlock.replace(_:)
    /// @brief      Submit the edited checklist and flag a rejected replacement
    /// @details    Sets `failed` before returning
    ///
    /// @param[in]  value  Input value
    ///
    /// @return     (Void) No return value
    ///
    private func replace(_ value: KanbanChecklist)
    {
        if !onReplace(value) { failed = true }
    }


    ///
    /// @fcn        ChecklistBlock.moveItem(_:by:)
    /// @brief      Move item for ChecklistBlock
    /// @details    Uses `value.items.swapAt`
    ///
    /// @param[in]  index  Position in the collection
    /// @param[in]  delta  Delta (Int)
    ///
    /// @return     (Void) No return value
    ///
    private func moveItem(_ index: Int, by delta: Int)
    {
        var value = checklist
        value.items.swapAt(index, index + delta)
        replace(value)
    }


    ///
    /// @fcn        ChecklistBlock.offerCreation(_:)
    /// @brief      Offer creation for ChecklistBlock
    /// @details    Sets `createName`, `replacing` and `showsCreation` before returning
    ///
    /// @param[in]  item  Item (KanbanChecklistItem?)
    ///
    /// @return     (Void) No return value
    ///
    private func offerCreation(_ item: KanbanChecklistItem? = nil)
    {
        createName = item?.title ?? ""
        replacing = item?.id
        showsCreation = true
    }


    ///
    /// @fcn        ChecklistBlock.stepActions
    /// @brief      Present step actions in ChecklistBlock
    /// @details    Includes “Link existing” and “New Card” in the rendered content
    ///
    /// @return     (some View) step actions view
    ///
    @ViewBuilder private var stepActions: some View
    {
        if checklist.style == .steps, workspace != nil
        {
            HStack
            {
                Button("Link existing", systemImage: "link") { replacing = nil; showsPicker = true }
                Spacer()
                Button("New Card", systemImage: "plus.rectangle") { offerCreation() }
            }
            .font(.subheadline).buttonStyle(.borderless).padding(.vertical, 8)
        }
    }

    ///
    /// @fcn        ChecklistBlock.itemMenu(_:index:)
    /// @brief      Present item menu in ChecklistBlock
    /// @details    Includes “Convert to Card”, “Link existing Card or Note” and “Unlink step” in
    ///             the rendered content
    ///
    /// @param[in]  item   Item (KanbanChecklistItem)
    /// @param[in]  index  Position in the collection
    ///
    /// @return     (some View) item menu view
    ///
    @ViewBuilder private func itemMenu(_ item: KanbanChecklistItem, index: Int) -> some View
    {
        if checklist.style == .steps
        {
            if item.type == .standard, workspace != nil
            {
                Button("Convert to Card", systemImage: "rectangle.stack.badge.plus") { offerCreation(item) }
                Button("Link existing Card or Note", systemImage: "link") { replacing = item.id; showsPicker = true }
            }
            if item.type == .linkedCard
            {
                Button("Unlink step", systemImage: "link.badge.plus") {
                    var value = checklist
                    if let target = workspace?.target(item) { value.items[index].title = target.card.word }
                    value.items[index].content = .standard
                    value.items[index].retainedCardID = nil
                    value.items[index].linkedCollectionID = nil
                    replace(value)
                }
            }
        }
        if index > 0 { Button("Move up", systemImage: "arrow.up") { moveItem(index, by: -1) } }
        if index + 1 < checklist.items.count { Button("Move down", systemImage: "arrow.down") { moveItem(index, by: 1) } }
        if checklist.style == .steps
        {
            Button("Remove step", systemImage: "trash", role: .destructive) { onDeleteItem(index) }
        }
    }


    var onChangeCompletedCount: ((Bool) -> Void)? = nil
    let linkedCardsByID:                                                                                /* Linked cards by ID                                                      */
    [Int: KanbanCard]                                                                                   /* Linked cards keyed by stable ID                                         */
    let onDelete:     ()       -> Void                                                                  /* The action invoked when the checklist is deleted                        */
    let onAddItem:    (String) -> Void                                                                  /* The action invoked when a new item is added                             */
    let onToggleItem: (Int)    -> Void                                                                  /* The action invoked when an item is toggled                              */
    let onUpdateItem:                                                                                   /* Update item callback                                                    */
    (Int, String)           -> Void                                                                     /* The action invoked when item text is edited                             */
    let onDeleteItem: (Int) -> Void                                                                     /* The action invoked when an item is deleted                              */
    let onOpenActionDetail:                                                                             /* Open action detail callback                                             */
    (UUID)                         -> Void                                                              /* The action invoked for reduced detail                                   */
    let onRename:         (String) -> Void                                                              /* The action invoked when the checklist title is renamed                  */
    var onEditHeading: ((String, String) -> Void)? = nil
    let onToggleAllItems: ()       -> Void                                                              /* The action invoked when all items are toggled                           */
    let onMove:                                                                                         /* Move the selected item                                                  */
    (ChecklistMoveDirection) -> Void                                                                    /* The action invoked when the checklist is moved                          */
    let canMoveUp:                Bool                                                                  /* Whether the checklist can be moved up in the list                       */
    let canMoveDown:              Bool                                                                  /* Whether the checklist can be moved down in the list                     */
    let focusFirstItem:           Bool                                                                  /* Whether the first item should be focused when the checklist is rendered */
    let onFirstItemFocused:       ()                     -> Void                                        /* The action invoked when the first item receives focus                   */
    var onChangeType:             ((KanbanChecklistItem) -> Bool)? = nil                                /* Change type callback                                                    */
    var showsRowBackground = true
    @State private var requestedType                               = ChecklistItemType.standard         /* Requested type                                                          */

    @State private var typeDraft: KanbanChecklistItem?          /* Type draft */

    @State private var newItemText        = ""          /* Pending checklist item text                                     */
    @State private var confirmsDeletion   = false       /* Confirms deletion                                               */
    @State private var isRenaming         = false       /* Whether the checklist title is currently being renamed          */
    @State private var subtitleDraft      = ""
    @State private var titleDraft         = ""          /* The draft text for the checklist title being edited             */
    @State private var hideCompletedItems = false       /* Checklist completed-item filter                                 */
    @State private var isCollapsed        = false       /* Whether the checklist's items are currently collapsed from view */

    ///
    /// @fcn        ChecklistBlock.manuallyChecked
    /// @brief      Find checklist entries that accept manual completion
    /// @details    Excludes linked Cards from Steps because the linked item controls their
    ///             completion
    ///
    /// @return     ([KanbanChecklistItem]) manually checked
    ///
    private var manuallyChecked: [KanbanChecklistItem]
    {
        checklist.items.filter { checklist.style != .steps || $0.type != .linkedCard }
    }

    ///
    /// @fcn        ChecklistBlock.allItemsAreCompleted
    /// @brief      Determine whether every item in the checklist is complete
    /// @details    Requires a non-empty checklist and a completion entry for each item
    ///
    /// @return     (Bool) true when all checklist items are complete
    ///
    /// @pre        Checklist items and completion indices represent the current checklist state
    /// @post       No checklist state is modified
    ///
    private var allItemsAreCompleted: Bool      /* All items are completed              */
    {                                           /* Non-empty checklist completion state */
        /// Check if all items in the checklist are completed
        !manuallyChecked.isEmpty && manuallyChecked.allSatisfy(\.isCompleted)
    }


    ///
    /// @fcn        ChecklistBlock.visibleItems
    /// @brief      Return checklist items visible under the current display filter
    /// @details    Preserves each item's original index while omitting completed items when Hide
    ///             Completed is enabled
    ///
    /// @return     ([(offset: Int, element: KanbanChecklistItem)]) visible item and original-index
    ///             pairs
    ///
    /// @pre        Checklist data and Hide Completed state are current
    /// @post       Checklist data and completion state remain unchanged
    ///
    private var visibleItems: [(offset: Int, element: KanbanChecklistItem)]     /* Visible items    */
    {                                                                           /* Filtered actions */
        /// Filter the checklist items based on the hideCompletedItems flag
        checklist.items.enumerated().filter
        {
            item in
            !hideCompletedItems || !item.element.isCompleted
        }
    }


    ///
    /// @fcn        ChecklistBlock.actionRow(for:first:last:)
    /// @brief      Build the row behavior for one checklist action type
    /// @details    Keeps the main checklist body small while preserving shared completion and
    ///             deletion
    ///
    /// @param[in]  entry  Original item position and stable checklist action
    /// @param[in]  first  First (Bool)
    /// @param[in]  last   Last (Bool)
    ///
    /// @return     (some View) standard editor, linked-card navigation, or Action Detail button
    ///
    /// @pre        entry.offset refers to the original checklist index, not the filtered display
    ///             index
    /// @post       Row callbacks delegate completion/deletion by original index; only standard
    ///             actions receive text editing and first-item focus requests
    ///
    @ViewBuilder
    private func actionRow(for entry: (offset: Int, element: KanbanChecklistItem), first: Bool, last: Bool) -> some View
    {
        switch entry.element.content
        {
        case .webLink(let url):
            ChecklistItemRow(
                style: checklist.style, number: entry.offset + 1,
                first: first, continues: !last,
                item: entry.element.title, isCompleted: entry.element.isCompleted,
                webURL: url, onToggle:
                {
                    onToggleItem(entry.offset)
                },
                onUpdate:
                {
                    onUpdateItem(entry.offset, $0)
                }, onDelete:
                {
                    onDeleteItem(entry.offset)
                },
                showsBackground: showsRowBackground,
                shouldFocus: false, onFocusHandled:
                {
                })
        case .standard:
            ChecklistItemRow(
                style: checklist.style, number: entry.offset + 1,
                first: first, continues: !last,
                item: entry.element.title,
                isCompleted: entry.element.isCompleted,
                onToggle:
                {
                    onToggleItem(entry.offset)
                },
                onUpdate:
                {
                    text in
                    onUpdateItem(entry.offset, text)
                },
                onDelete:
                {
                    onDeleteItem(entry.offset)
                },
                showsBackground: showsRowBackground,
                shouldFocus: focusFirstItem && entry.offset == 0,
                onFocusHandled: onFirstItemFocused
            )

        case .linkedCard(let cardID):           /* Stable target card identity */
            ChecklistItemRow(
                style: checklist.style, number: entry.offset + 1,
                first: first, continues: !last,
                item: entry.element.title,
                isCompleted: entry.element.isCompleted,
                stepTarget: workspace?.target(entry.element), openStep: { opened = $0 },
                planningLinkID: entry.element.id,
                linkedCardID: cardID,
                linkedCollectionID: entry.element.linkedCollectionID,
                linkedCard: linkedCardsByID[cardID],
                onToggle:
                {
                    onToggleItem(entry.offset)
                },
                onUpdate:
                {
                    text in
                    onUpdateItem(entry.offset, text)
                },
                onDelete:
                {
                    onDeleteItem(entry.offset)
                },
                showsBackground: showsRowBackground,
                shouldFocus: false,
                onFocusHandled:
                {
                }
            )

        case .actionDetail:
            ChecklistItemRow(
                style: checklist.style, number: entry.offset + 1,
                first: first, continues: !last,
                item: entry.element.title,
                isCompleted: entry.element.isCompleted,
                onOpenDetail:
                {
                    onOpenActionDetail(entry.element.id)
                },
                onToggle:
                {
                    onToggleItem(entry.offset)
                },
                onUpdate:
                {
                    text in
                    onUpdateItem(entry.offset, text)
                },
                onDelete:
                {
                    onDeleteItem(entry.offset)
                },
                showsBackground: showsRowBackground,
                shouldFocus: false,
                onFocusHandled:
                {
                }
            )
        }
    }


    ///
    /// @fcn        ChecklistBlock.chooseType(_:for:)
    /// @brief      Change a checklist action type while retaining prior content
    /// @details    Reuses retained detail, Card, or URL values where available. Requests a type
    ///             editor when a destination is missing and opens action detail only after the
    ///             owner accepts the change
    ///
    /// @param[in]  type  Requested checklist action type
    /// @param[in]  item  Checklist item whose active type is changing; retained inactive content
    ///                   may be reused
    ///
    /// @return     (Void) updates the item through its owner or presents the required draft editor
    ///
    private func chooseType(_ type: ChecklistItemType, for item: KanbanChecklistItem)
    {
        var updated = item      /* Edited value to publish */

        switch type
        {
        case .standard:

            updated.content = .standard

        case .actionDetail:

            updated.content = .actionDetail(item.retainedDetail ?? KanbanChecklistActionDetail())

        case .linkedCard:
            if let id = item.retainedCardID, item.type != .linkedCard
            {
                updated.content = .linkedCard(cardID: id)
            }
            else
            {
                requestedType = type;
                typeDraft = item;

                return
            }

        case .webLink:
            if let url = item.retainedURL, item.type != .webLink
            {
                updated.content = .webLink(url)
            }
            else
            {
                requestedType = type;
                typeDraft = item;

                return
            }
        }

        if onChangeType?(updated) == true && type == .actionDetail
        {
            onOpenActionDetail(item.id)
        }
    }


    ///
    /// @fcn        ChecklistBlock.submitNewItems
    /// @brief      Submit nonempty checklist entry text
    /// @details    Uses the shared multiline parser to reject blank input, then invokes the add
    ///             callback and clears the editor text
    ///
    /// @return     (Void) no return value
    ///
    private func submitNewItems()
    {
        guard !MultilineEntry.titles(newItemText).isEmpty else
        {
            return
        }

        onAddItem(newItemText)

        newItemText = ""
    }


    ///
    /// @fcn        ChecklistBlock.body
    /// @brief      Build the checklist block interface
    /// @details    Includes “Hide Completed”, “Move to the Top” and “Move Up” in the rendered
    ///             content
    ///
    /// @return     (some View) checklist block content
    ///
    var body: some View                         /* Checklist controls and actions           */
    {                                           /* Checklist heading, rows, and action menu */
        VStack(alignment: .leading, spacing: 0)
        {
            HStack(spacing: 8)
            {
                Button
                {
                    titleDraft = checklist.title
                    subtitleDraft = checklist.subtitle ?? ""
                    isRenaming = true
                }
                label:
                {
                    VStack(alignment: .leading, spacing: 3)
                    {
                        Text(checklist.title).font(.subheadline.weight(.semibold))
                        if let subtitle = checklist.subtitle
                        {
                            Text(subtitle).font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("checklist.editHeading")
                .onLongPressGesture(minimumDuration: 0.5)
                {
                    titleDraft = checklist.title
                    subtitleDraft = checklist.subtitle ?? ""
                    isRenaming = true
                }

                .accessibilityHint("Edit this checklist title and subtitle")

                Spacer()

                if checklist.showsCompletedCount ?? true
                {
                    Text("\(checklist.completed)/\(checklist.items.count)")
                        .font(.caption).foregroundStyle(.secondary)
                        .accessibilityIdentifier("checklist.completedCount")
                }

                Button
                {
                    withAnimation(.easeInOut(duration: 0.2))
                    {
                        isCollapsed.toggle()
                    }
                }
                label:
                {
                    Image(systemName: isCollapsed ? "chevron.down" : "chevron.up")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                }

                .buttonStyle(.plain)
                .accessibilityLabel(isCollapsed ? "Expand checklist" : "Collapse checklist")

                Menu
                {
                    Menu("Checklist style", systemImage: "list.bullet")
                    {
                        ForEach(KanbanChecklist.Style.allCases, id: \.self) { style in
                            Button {
                                var value = checklist
                                if style == .steps, let workspace,
                                   value.items.contains(where: { item in
                                       guard let target = workspace.target(item) else { return false }
                                       return workspace.excluded.contains(target.id)
                                   })
                                { circular = true; return }
                                value.style = style
                                if style != .standard && value.hasBlankStarter { value.items = [] }
                                replace(value)
                            } label: {
                                if style == checklist.style { Label(style.title, systemImage: "checkmark") }
                                else { Text(style.title) }
                            }
                        }
                    }
                    Toggle("Hide Completed", isOn: $hideCompletedItems)
                    if let onChangeCompletedCount
                    {
                        Button((checklist.showsCompletedCount ?? true)
                               ? "Hide completed count" : "Show completed count")
                        {
                            onChangeCompletedCount(!(checklist.showsCompletedCount ?? true))
                        }
                    }


                    Button
                    {
                        onToggleAllItems()
                    }
                    label:
                    {
                        Label(
                            allItemsAreCompleted ? "Uncheck All" : "Check All",
                            systemImage: allItemsAreCompleted ? "square" : "checkmark.square")
                    }

                    .disabled(manuallyChecked.isEmpty)

                    Divider()

                    Button("Move to the Top", systemImage: "arrow.up.to.line")
                    {
                        onMove(.top)
                    }

                    .disabled(!canMoveUp)

                    Button("Move Up", systemImage: "arrow.up")
                    {
                        onMove(.up)
                    }

                    .disabled(!canMoveUp)

                    Button("Move Down", systemImage: "arrow.down")
                    {
                        onMove(.down)
                    }

                    .disabled(!canMoveDown)

                    Button("Move to the Bottom", systemImage: "arrow.down.to.line")
                    {
                        onMove(.bottom)
                    }

                    .disabled(!canMoveDown)

                    Divider()

                    Button
                    {
                        titleDraft = checklist.title
                        subtitleDraft = checklist.subtitle ?? ""
                        isRenaming = true
                    }
                    label:
                    {
                        Label("Rename", systemImage: "pencil")
                    }


                    Button(role: .destructive)
                    {
                        confirmsDeletion = true
                    }
                    label:
                    {
                        Label("Delete", systemImage: "trash")
                    }
                }
                label:
                {
                    Image(systemName: "ellipsis")
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                }

                .buttonStyle(.plain)
                .accessibilityLabel("Checklist actions")
            }

            .padding(.bottom, 6)

            if !isCollapsed
            {
                let visible = visibleItems
                ForEach(visible, id: \.element.id)
                {
                    entry in
                    HStack(spacing: 4)
                    {
                        actionRow(for: entry, first: entry.offset == visible.first?.offset,
                                  last: entry.offset == visible.last?.offset)
                        if checklist.style == .steps
                        {
                            Menu { itemMenu(entry.element, index: entry.offset) }
                            label: { Image(systemName: "ellipsis").frame(width: 36, height: 44) }
                            .accessibilityLabel("Step options")
                        }
                    }
                    .modifier(ChecklistRowDrag(group: checklist, itemID: entry.element.id, save: onReplace))
                    .contextMenu
                    {
                        itemMenu(entry.element, index: entry.offset)
                        if onChangeType != nil && checklist.style != .steps
                        {
                            ForEach(ChecklistItemType.allCases)
                            {
                                type in
                                Button
                                {
                                    chooseType(type, for: entry.element)
                                }
                                label:
                                {
                                    Label(
                                        type.title, systemImage: type == entry.element.type ?
                                            "checkmark" :
                                            "circle"
                                    )
                                }
                            }
                        }
                    }
                    .accessibilityActions
                    {
                        if onChangeType != nil && checklist.style != .steps
                        {
                            Button("Change item type")
                            {
                                requestedType = entry.element.type
                                typeDraft = entry.element
                            }
                        }
                    }
                }


                HStack
                {
                    ChecklistEntryTextView(text: $newItemText, onSubmit: submitNewItems)
                    .overlay(alignment: .topLeading)
                    {
                        if newItemText.isEmpty
                        {
                            Text(checklist.style == .steps ? "Add a simple step..." : "Add item...").font(.subheadline).foregroundStyle(.tertiary)
                                .padding(.top, 3).allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                    .accessibilityIdentifier("checklist.addItem")
                    .onChange(of: newItemText)
                    {
                        _, value in
                        if value.contains(where:
                            {
                                $0.isNewline
                            })
                        {
                            submitNewItems()
                        }
                    }

                    Button(action: submitNewItems)
                    {
                        Image(systemName: "plus.circle")
                    }
                    .disabled(MultilineEntry.titles(newItemText).isEmpty)
                    .accessibilityLabel("Add checklist items")
                }
                .font(.subheadline)
                .padding(.vertical, 6)
                stepActions
            }
        }
        .fullScreenCover(item: $opened) { StepDestination(result: $0) }
        .sheet(isPresented: $showsPicker) {
            if let workspace
            {
                StepPicker(workspace: workspace) { target in
                    var value = checklist
                    guard !workspace.excluded.contains(target.id),
                          value.linkStep(target.card, owner: target.collectionID, replacing: replacing)
                    else { return false }
                    return onReplace(value)
                }
            }
        }
        .alert("This would create a loop", isPresented: $circular) { Button("OK") {} }
            message: { Text("Remove the link back to this sequence before switching to Steps.") }
        .alert("Create a linked Card", isPresented: $showsCreation) {
            TextField("Card title", text: $createName)
            Button("Cancel", role: .cancel) {}
            Button("Create") { if !onCreateStep(createName, replacing) { failed = true } }
                .disabled(createName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: { Text("The new Card will appear in this same list. Removing the step keeps the Card.") }
        .alert("Couldn’t save this step", isPresented: $failed) {
            Button("OK") {}
        } message: { Text("Check that the item is editable and try again.") }
        .padding(.vertical, 6)
        .onChange(of: checklist.items.map(\.id)) { previous, current in
            if expandsSectionsOnAdd, !Set(current).subtracting(previous).isEmpty
            {
                isCollapsed = false
            }
        }
        .alert("Delete checklist?", isPresented: $confirmsDeletion)
        {
            Button("Cancel", role: .cancel)
            {
            }

            Button("Delete Checklist", role: .destructive, action: onDelete)
        }
        message:
        {
            Text("Delete “\(checklist.title)” and all of its items? This cannot be undone")
        }
        .sheet(item: $typeDraft)
        {
            item in
            ChecklistItemTypeEditor(item: item, initialType: requestedType, candidates: Array(linkedCardsByID.values))
            {
            updated in
                onChangeType?(updated) ?? false
            }
        }
        .alert("Edit Checklist", isPresented: $isRenaming)
        {
            TextField("Checklist title", text: $titleDraft).textInputAutocapitalization(.sentences)
            if onEditHeading != nil
            {
                TextField("Subtitle (optional)", text: $subtitleDraft).textInputAutocapitalization(.sentences)
                    .accessibilityIdentifier("checklist.subtitle")
            }
            Button("Cancel", role: .cancel)
            {
            }

            Button("Save")
            {
                if let onEditHeading { onEditHeading(titleDraft, subtitleDraft) }
                else { onRename(titleDraft) }
            }

            .disabled(titleDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        message:
        {
            Text("Enter a title and an optional subtitle for this checklist")
        }
    }
}


// --------------------------------------- MARK: - Checklist Item Row --------------------------- //


///
/// Displays one touch-friendly checklist item with a custom swipe-to-delete interaction
///
/// @section    Purpose
///     Provide reliable physical-device swipe behavior inside the card's custom ScrollView layout
///
struct ChecklistItemRow: View
{
    @Environment(\.planningCalendarAccess) private var planningAccess           /* Planning access      */
    let style: KanbanChecklist.Style
    let number: Int
    let first: Bool
    let continues: Bool
    let stepTarget: PlanningSearchResult?
    let openStep: ((PlanningSearchResult) -> Void)?
    let planningLinkID:     UUID?                                               /* Planning link ID     */
    let linkedCollectionID: UUID?                                               /* Linked collection ID */
    @Environment(\.cardMovementSource) private var linkedSourceID               /* Linked source ID     */

    let item:           String                  /* The editable item text               */
    let isCompleted:    Bool                    /* The current completion state         */
    let linkedCardID:   Int?                    /* Stable linked card ID, when present  */
    let linkedCard:     KanbanCard?             /* Resolved linked card, when available */
    var webURL:         URL? = nil              /* Web URL                              */
    let onOpenDetail:   (()      -> Void)?      /* Action Detail presentation callback  */
    let onToggle:       ()       -> Void        /* The action invoked by the checkbox   */
    let onUpdate:       (String) -> Void        /* The action invoked by text editing   */
    let onDelete:       ()       -> Void        /* The action invoked by delete         */
    let showsBackground: Bool
    let shouldFocus:    Bool                    /* Indicates whether the text field should receive focus         */
    let onFocusHandled: () -> Void              /* The action invoked when the text field focus has been handled */

    @State private var horizontalOffset:   CGFloat = 0          /* Current swipe translation */
    // UIKit reports focus through the binding; no SwiftUI .focused modifier owns this editor
    @State private var isTextFocused: Bool = false      /* Native editor focus state */


    ///
    /// @fcn        ChecklistItemRow.init(style:number:first:continues:item:isCompleted:stepTarget:openStep:planningLinkID:linkedCardID:linkedCollectionID:linkedCard:onOpenDetail:webURL:onToggle:onUpdate:onDelete:showsBackground:shouldFocus:onFocusHandled:)
    /// @brief      Initialize a standard, linked-card, or Action Detail checklist row
    /// @details    Optional navigation inputs determine the title control while completion and
    ///             deletion remain available for every action type
    ///
    /// @param[in]  style               Formatting style
    /// @param[in]  number              Number (Int)
    /// @param[in]  first               First (Bool)
    /// @param[in]  continues           Continues (Bool)
    /// @param[in]  item                Display title or editable standard-action text
    /// @param[in]  isCompleted         Current completion state
    /// @param[in]  stepTarget          Step target (PlanningSearchResult?)
    /// @param[in]  openStep            Callback for open step
    /// @param[in]  planningLinkID      Optional owner-qualified destination for a dated linked Card
    /// @param[in]  linkedCardID        Optional stable linked-card reference
    /// @param[in]  linkedCollectionID  Optional explicit collection owner for a linked Card's local
    ///                                 ID
    /// @param[in]  linkedCard          Resolved linked card, or nil for an unavailable destination
    /// @param[in]  onOpenDetail        Optional reduced Action Detail presentation callback
    /// @param[in]  webURL              Optional web-link destination for the checklist action
    /// @param[in]  onToggle            Completion action
    /// @param[in]  onUpdate            Standard-action text update callback
    /// @param[in]  onDelete            Record deletion callback
    /// @param[in]  showsBackground     Shows background (Bool)
    /// @param[in]  shouldFocus         Whether a standard editor requests focus on appearance
    /// @param[in]  onFocusHandled      Callback acknowledging the scheduled focus request
    ///
    /// @return     (ChecklistItemRow) configured action row
    ///
    /// @post       Initialization installs inputs without invoking any callbacks
    ///
    init(
        style:              KanbanChecklist.Style = .standard,
        number:             Int = 1,
        first:              Bool = true,
        continues:          Bool = false,
        item:               String,
        isCompleted:        Bool,
        stepTarget:         PlanningSearchResult? = nil,
        openStep:           ((PlanningSearchResult) -> Void)? = nil,
        planningLinkID:     UUID?       = nil,
        linkedCardID:       Int?        = nil,
        linkedCollectionID: UUID?       = nil,
        linkedCard:         KanbanCard? = nil,
        onOpenDetail:       (() -> Void)? = nil,
        webURL:             URL? = nil,
        onToggle:           @escaping ()       -> Void,
        onUpdate:           @escaping (String) -> Void,
        onDelete:           @escaping ()       -> Void,
        showsBackground:    Bool = true,
        shouldFocus:        Bool,
        onFocusHandled:     @escaping () -> Void
    )
    {
        self.style = style
        self.number = number
        self.first = first
        self.continues = continues
        self.stepTarget = stepTarget
        self.openStep = openStep
        self.item = item
        self.isCompleted = isCompleted
        self.planningLinkID = planningLinkID
        self.linkedCollectionID = linkedCollectionID
        self.linkedCardID = linkedCardID
        self.linkedCard = linkedCard
        self.onOpenDetail = onOpenDetail
        self.webURL = webURL
        self.onToggle = onToggle
        self.onUpdate = onUpdate
        self.onDelete = onDelete
        self.showsBackground = showsBackground
        self.shouldFocus = shouldFocus
        self.onFocusHandled = onFocusHandled
    }


    ///
    /// @fcn        ChecklistItemRow.body
    /// @brief      Present a typed checklist action with completion and horizontal deletion
    /// @details    Prioritizes linked-card navigation, then Action Detail, otherwise text editing.
    ///             Missing links show unavailable copy. Standard editors asynchronously handle
    ///             initial focus
    ///
    /// @return     (some View) clipped row over a 72-point destructive button
    ///
    /// @post       Horizontal drags beyond 36 points reveal deletion; only the trash button invokes
    ///             onDelete. Vertical-dominant drags are ignored; text/completion changes delegate
    ///             to callbacks
    ///
    /// @note       The parent must install a KanbanCard navigation destination for resolved links
    ///
    var body: some View                 /* Editable checklist row                           */
    {                                   /* Checklist action row and swipe-to-delete control */
        HStack(spacing: 10)
        {
            Button {
                if style == .steps, let stepTarget { openStep?(stepTarget) }
                else { onToggle() }
            } label: {
                if style == .steps
                {
                    ZStack {
                        Circle().fill(isCompleted ? Color.teal : Color.teal.opacity(0.13))
                        if isCompleted { Image(systemName: "checkmark").foregroundStyle(.white) }
                        else { Text(String(number)).foregroundStyle(.primary).minimumScaleFactor(0.5) }
                    }
                    .font(.subheadline.weight(.semibold)).frame(width: 30, height: 30)
                    .frame(width: 36, height: 44)
                }
                else
                {
                    Image(systemName: isCompleted ? "checkmark.square.fill" : "square")
                        .foregroundStyle(isCompleted ? .blue : .secondary)
                }
            }

            .buttonStyle(.plain)
            .disabled(style == .steps && linkedCardID != nil && stepTarget == nil)
            .accessibilityLabel(style == .steps && linkedCardID != nil ? "Open step \(number), \(isCompleted ? "complete" : "incomplete")" : (isCompleted ? "Mark item incomplete" : "Mark item complete"))
            .accessibilityActions
            {
                Button("Delete item", role: .destructive, action: onDelete)
            }

            if style == .numbered
            {
                Text("\(number).").monospacedDigit().font(.subheadline.weight(.medium)).foregroundStyle(.teal)
            }
            if style == .steps, linkedCardID != nil
            {
                if let stepTarget
                {
                    Button { openStep?(stepTarget) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(stepTarget.card.word).foregroundStyle(.primary)
                                    .strikethrough(isCompleted)
                                let count = stepTarget.card.checklistItems.count
                                if count > 0 {
                                    Text("\(stepTarget.card.stepCompletionCount(using: planningAccess, owner: stepTarget.collectionID)) of \(count) complete")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.teal)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                else { Text("\(item) · Unavailable").foregroundStyle(.secondary) }
            }
            else if let webURL
            {
                Link(destination: webURL)
                {
                    Image(systemName: "globe").frame(width: 32, height: 32)
                }
                .accessibilityLabel("Open website")
            }
            else if let linkedCardID
            {
                if let planningLinkID, planningAccess?.document.checklistLinkWeeks? [planningLinkID] != nil
                {
                    PlanningChecklistLink(itemID: planningLinkID, cardID: linkedCardID, title: item)
                }
                else if let owner = linkedCollectionID,
                owner
                != (linkedSourceID
                    ?? planningAccess?.document.weeks.first(where:
                        {
                            $0.startKey == planningAccess?.document.currentWeekKey
                        })?.id)
                {
                    PlanningChecklistLink(
                        itemID: planningLinkID ?? UUID(), cardID: linkedCardID, title: item, ownerID: owner)
                }
                else if let linkedCard
                {
                    NavigationLink(value: linkedCard)
                    {
                        Image(systemName: "link").frame(width: 28, height: 28).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open linked card: \(item)")
                }
                else
                {
                    Image(systemName: "link.badge.plus")
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .accessibilityLabel("Linked card \(linkedCardID) is unavailable")
                }
            }
            else if let onOpenDetail
            {
                Button(action: onOpenDetail)
                {
                    Image(systemName: "doc.text").frame(width: 28, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open action details: \(item)")
            }


            if style != .steps || linkedCardID == nil
            {
                ChecklistTextField(
                    text: Binding(get:
                        {
                            item
                        }, set: onUpdate),
                    focus: Binding(get:
                        {
                            isTextFocused
                        }, set:
                        {
                            isTextFocused = $0
                        })
                )
                .onAppear
                {
                    guard shouldFocus else
                    {
                        return
                    }

                    DispatchQueue.main.async
                    {
                        isTextFocused = true

                        onFocusHandled()
                    }
                }


            }
        }

        .padding(.vertical, 6)
        .padding(.horizontal, 2)
        .background(alignment: .leading) {
            if style == .steps {
                GeometryReader { proxy in
                    let length = max(0, proxy.size.height / 2 - 15)
                    if !first {
                        Rectangle().fill(.teal.opacity(0.35)).frame(width: 2, height: length).offset(x: 19)
                    }
                    if continues {
                        Rectangle().fill(.teal.opacity(0.35)).frame(width: 2, height: length)
                            .offset(x: 19, y: proxy.size.height / 2 + 15)
                    }
                }.allowsHitTesting(false)
            }
        }
        .background
        {
            if showsBackground
            {
                Rectangle().fill(.background)
            }
        }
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
                    horizontalOffset = value.translation.width < -36 ? -72 : 0
                }
            }
        )
        .background(alignment: .trailing)
        {
            Button(role: .destructive)
            {
                horizontalOffset = 0

                onDelete()
            }
            label:
            {
                Image(systemName: "trash")
                .foregroundStyle(.white)
                .frame(width: 72)
                .frame(maxHeight: .infinity)
                .background(.red)
            }

            .buttonStyle(.plain)
            .accessibilityLabel("Delete item")
            // Keep the delete button outside the row until the swipe exposes it
            .offset(x: 72 + horizontalOffset)
            .allowsHitTesting(horizontalOffset < 0)
            .accessibilityHidden(horizontalOffset == 0)
        }

        .clipped()
    }
}


///
/// Bridges checklist action text to native editing
///
/// @section    Purpose
///     Selects existing writing on initial entry, then permits ordinary caret changes and delegates
///     focus and submission through bindings
///
struct ChecklistTextField: UIViewRepresentable
{
    @Binding var text:  String          /* Text being processed  */
    @Binding var focus: Bool            /* Today Focus selection */


    ///
    /// @fcn        ChecklistTextField.makeCoordinator
    /// @brief      Create the native bridge coordinator
    /// @details    Creates the coordinator retained by SwiftUI for ChecklistTextField so its
    ///             delegate or observation state can span view updates
    ///
    /// @return     (Coordinator) retained native bridge coordinator
    ///
    func makeCoordinator() -> Coordinator
    {
        Coordinator(self)
    }


    ///
    /// @fcn        ChecklistTextField.makeUIView(context:)
    /// @brief      Create the native single-line checklist editor
    /// @details    Configures dynamic type, delegate callbacks, the Done return key, and horizontal
    ///             layout priorities appropriate for an editable row
    ///
    /// @param[in]  context  Framework-supplied update context and coordinator access
    ///
    /// @return     (UITextField) native checklist text field configured for single-line editing
    ///
    func makeUIView(context: Context) -> UITextField
    {
        let field = UITextField()       /* Native input field */

        field.autocapitalizationType = .sentences
        field.placeholder = "Item"
        field.font = .preferredFont(forTextStyle: .subheadline)
        field.adjustsFontForContentSizeCategory = true
        field.textColor = .label
        field.returnKeyType = .done
        field.accessibilityLabel = "Checklist item"

        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        field.delegate = context.coordinator

        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        return field
    }


    ///
    /// @fcn        ChecklistTextField.updateUIView(_:context:)
    /// @brief      Synchronize checklist text and requested focus
    /// @details    Updates text and defers native focus changes beyond the current SwiftUI update
    ///
    /// @param[in]  field    Native checklist text field delivering the delegate callback
    /// @param[in]  context  Framework-supplied update context and coordinator access
    ///
    /// @return     (Void) no return value
    ///
    func updateUIView(_ field: UITextField, context: Context)
    {
        context.coordinator.parent = self

        if field.text != text
        {
            field.text = text
        }

        context.coordinator.updateFocus(for: field)
    }


    ///
    /// @fcn        ChecklistTextField.sizeThatFits(_:uiView:context:)
    /// @brief      Measure a checklist editor at the proposed width
    /// @details    Returns nil without a width proposal and otherwise uses its intrinsic height
    ///             with a twenty-four-point minimum
    ///
    /// @param[in]  proposal  Parent layout proposal, including an optional available width
    /// @param[in]  uiView    Native editor whose fitting size is being measured
    /// @param[in]  context   Framework-supplied update context and coordinator access
    ///
    /// @return     (CGSize?) proposed width and intrinsic height of at least twenty-four points, or
    ///             nil without width
    ///
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextField, context: Context) -> CGSize?
    {
        guard let width = proposal.width else
        {
            return nil
        }

        return CGSize(width: width, height: max(24, uiView.intrinsicContentSize.height))
    }


    ///
    /// Handles checklist text-field editing and submission
    ///
    /// @section    Purpose
    ///     Publishes native text and focus changes through the representable's latest bindings and
    ///     supports initial selection behavior
    ///
    class Coordinator: NSObject, UITextFieldDelegate
    {
        var parent: ChecklistTextField          /* Latest representable bindings */
        private var focusUpdatePending = false


        ///
        /// @fcn        ChecklistTextField.Coordinator.init(_:)
        /// @brief      Retain the checklist representable for text-field callbacks
        /// @details    Stores the parent bindings used to publish native text and focus changes
        ///
        /// @param[in]  parent  Representable value supplying the delegate's current bindings and
        ///                     callbacks
        ///
        /// @return     (Coordinator) initialized instance
        ///
        init(_ parent: ChecklistTextField)
        {
            self.parent = parent
        }


        ///
        /// @fcn        ChecklistTextField.Coordinator.updateFocus(for:)
        /// @brief      Change native focus after SwiftUI finishes its current view-graph
        ///             transaction
        /// @details    Coalesces requests and rechecks the latest binding and mounted field so a
        ///             stale request cannot reclaim focus after dismissal or navigation
        ///
        /// @param[in]  field  Field (UITextField)
        ///
        /// @return     (Void) No return value
        ///
        func updateFocus(for field: UITextField)
        {
            guard parent.focus != field.isFirstResponder, !focusUpdatePending else { return }
            focusUpdatePending = true
            DispatchQueue.main.async
            {
                [weak self, weak field] in
                guard let self else { return }
                self.focusUpdatePending = false
                guard let field, field.window != nil else { return }
                if self.parent.focus && !field.isFirstResponder
                {
                    field.becomeFirstResponder()
                }
                else if !self.parent.focus && field.isFirstResponder
                {
                    field.resignFirstResponder()
                }
            }
        }


        ///
        /// @fcn        ChecklistTextField.Coordinator.changed(_:)
        /// @brief      Copy native checklist text into its SwiftUI binding
        /// @details    Normalizes a nil text-field value to an empty string on editing changes
        ///
        /// @param[in]  field  Native checklist text field delivering the delegate callback
        ///
        /// @return     (Void) no return value
        ///
        @objc func changed(_ field: UITextField)
        {
            parent.text = field.text ?? ""
        }


        ///
        /// @fcn        ChecklistTextField.Coordinator.textFieldDidBeginEditing(_:)
        /// @brief      Place the insertion cursor after the existing checklist text when editing
        ///             begins
        /// @details    Marks the parent as focused and defers a collapsed end selection until
        ///             native focus settles
        ///
        /// @param[in]  field  Native checklist text field delivering the delegate callback
        ///
        /// @return     (Void) no return value
        ///
        func textFieldDidBeginEditing(_ field: UITextField)
        {
            parent.focus = true

            DispatchQueue.main.async
            {
                [weak field] in
                guard let field, field.isFirstResponder else
                {
                    return
                }

                let end = field.endOfDocument           /* Range end */

                field.selectedTextRange = field.textRange(from: end, to: end)
            }
        }


        ///
        /// @fcn        ChecklistTextField.Coordinator.textFieldDidEndEditing(_:)
        /// @brief      Clear the checklist row's focus state
        /// @details    Updates the parent binding after native editing ends
        ///
        /// @param[in]  field  Native checklist text field delivering the delegate callback
        ///
        /// @return     (Void) no return value
        ///
        func textFieldDidEndEditing(_ field: UITextField)
        {
            parent.focus = false
        }


        ///
        /// @fcn        ChecklistTextField.Coordinator.textFieldShouldReturn(_:)
        /// @brief      Finish checklist editing from the return key
        /// @details    Ends native focus through the field's return-key handling and returns the
        ///             delegate's acceptance result
        ///
        /// @param[in]  field  Native checklist text field delivering the delegate callback
        ///
        /// @return     (Bool) true to accept the return-key request after ending editing
        ///
        func textFieldShouldReturn(_ field: UITextField) -> Bool
        {
            field.resignFirstResponder()
            return true
        }
    }
}


///
/// UITextView preserves native pasted separators before the shared checklist parser runs
///
/// @section    Purpose
///     Bridge the native control and its updates to SwiftUI
///
struct ChecklistEntryTextView: UIViewRepresentable
{
    @Binding var text: String
    let onSubmit: () -> Void

    ///
    /// @fcn        ChecklistEntryTextView.makeCoordinator
    /// @brief      Create the coordinator for ChecklistEntryTextView
    /// @details    Returns `Coordinator(self)`
    ///
    /// @return     (Coordinator) make coordinator
    ///
    func makeCoordinator() -> Coordinator { Coordinator(self) }


    ///
    /// @fcn        ChecklistEntryTextView.makeUIView(context:)
    /// @brief      Make the native view for ChecklistEntryTextView
    /// @details    Uses `view.setContentCompressionResistancePriority`
    ///
    /// @param[in]  context  Context supplied by the caller
    ///
    /// @return     (UITextView) make UI view
    ///
    func makeUIView(context: Context) -> UITextView
    {
        let view = UITextView()
        view.delegate = context.coordinator
        view.font = .preferredFont(forTextStyle: .subheadline)
        view.adjustsFontForContentSizeCategory = true
        view.backgroundColor = .clear
        view.textColor = .label
        view.textContainerInset = UIEdgeInsets(top: 3, left: 0, bottom: 3, right: 0)
        view.textContainer.lineFragmentPadding = 0
        view.isScrollEnabled = false
        view.returnKeyType = .done
        view.autocapitalizationType = .sentences
        view.accessibilityIdentifier = "checklist.addItem"
        view.accessibilityLabel = "Add checklist items"
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }


    ///
    /// @fcn        ChecklistEntryTextView.updateUIView(_:context:)
    /// @brief      Update the native view for ChecklistEntryTextView
    /// @details    Sets `context.coordinator.parent` and `view.text` before returning
    ///
    /// @param[in]  view     View (UITextView)
    /// @param[in]  context  Context supplied by the caller
    ///
    /// @return     (Void) No return value
    ///
    func updateUIView(_ view: UITextView, context: Context)
    {
        context.coordinator.parent = self
        if view.text != text { view.text = text }
    }


    ///
    /// @fcn        ChecklistEntryTextView.sizeThatFits(_:uiView:context:)
    /// @brief      Resolve size that fits for ChecklistEntryTextView
    /// @details    Uses `uiView.sizeThatFits`
    ///
    /// @param[in]  proposal  Proposal (ProposedViewSize)
    /// @param[in]  uiView    Ui view (UITextView)
    /// @param[in]  context   Context supplied by the caller
    ///
    /// @return     (CGSize?) size that fits when available
    ///
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize?
    {
        let width = proposal.width ?? 320
        return CGSize(width: width, height: max(28,
            uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height))
    }


    ///
    /// Coordinator for ChecklistEntryTextView
    ///
    /// @section    Purpose
    ///     Relay native editing and submission events to the checklist
    ///
    final class Coordinator: NSObject, UITextViewDelegate
    {
        var parent: ChecklistEntryTextView

        ///
        /// @fcn        ChecklistEntryTextView.Coordinator.init(_:)
        /// @brief      Initialize Coordinator
        /// @details    Sets `parent` during construction
        ///
        /// @param[in]  parent  Parent (ChecklistEntryTextView)
        ///
        /// @return     (Coordinator) Initialized instance
        ///
        init(_ parent: ChecklistEntryTextView) { self.parent = parent }


        ///
        /// @fcn        ChecklistEntryTextView.Coordinator.textViewDidChange(_:)
        /// @brief      Handle text view did change for Coordinator
        /// @details    Sets `parent.text` before returning
        ///
        /// @param[in]  view  View (UITextView)
        ///
        /// @return     (Void) No return value
        ///
        func textViewDidChange(_ view: UITextView) { parent.text = view.text }


        ///
        /// @fcn        ChecklistEntryTextView.Coordinator.textView(_:shouldChangeTextIn:replacementText:)
        /// @brief      Check the text view condition for Coordinator
        /// @details    Uses `parent.onSubmit`
        ///
        /// @param[in]  view   View (UITextView)
        /// @param[in]  range  Range (NSRange)
        /// @param[in]  text   Text to process
        ///
        /// @return     (Bool) Whether the condition holds
        ///
        func textView(_ view: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool
        {
            if text == "\n" { parent.onSubmit(); return false }
            return true
        }
    }
}


extension KanbanChecklistItem {
    ///
    /// @fcn        KanbanChecklistItem.stepOwner(_:overrides:)
    /// @brief      Resolve step owner for KanbanChecklistItem
    /// @details    Returns `overrides[id] ?? linkedCollectionID ?? fallback`
    ///
    /// @param[in]  fallback   Fallback (UUID?)
    /// @param[in]  overrides  Overrides ([UUID: UUID])
    ///
    /// @return     (UUID?) step owner when available
    ///
    func stepOwner(_ fallback: UUID?, overrides: [UUID: UUID]) -> UUID? {
        overrides[id] ?? linkedCollectionID ?? fallback
    }


    ///
    /// @fcn        KanbanChecklistItem.stepKey(_:overrides:)
    /// @brief      Resolve step key for KanbanChecklistItem
    /// @details    Sets `resolved` before returning
    ///
    /// @param[in]  owner      Owner (UUID)
    /// @param[in]  overrides  Overrides ([UUID: UUID])
    ///
    /// @return     (String?) step key when available
    ///
    func stepKey(_ owner: UUID, overrides: [UUID: UUID]) -> String? {
        guard case .linkedCard(let number) = content,
              let resolved = stepOwner(owner, overrides: overrides) else { return nil }
        return "\(resolved):\(number)"
    }
}

///
/// Bound retention to one open parent per calendar snapshot. The autoclosure avoids rebuilding
/// searchable items (including formatted Week titles) on a hit.
///
/// @section    Purpose
///     Reuse linked-step lookups while the source snapshot remains valid
///
final class StepWorkspaceCache {
    @MainActor private var last: StepWorkspace?

    ///
    /// @fcn        StepWorkspaceCache.graph(owner:cardID:sources:overrides:)
    /// @brief      Resolve graph for StepWorkspaceCache
    /// @details    Uses `PerformanceStack.sample`
    ///
    /// @param[in]  owner      Owner (UUID)
    /// @param[in]  cardID     Card ID (Int)
    /// @param[in]  sources    Callback for sources
    /// @param[in]  overrides  Overrides ([UUID: UUID])
    ///
    /// @return     (StepWorkspace) graph
    ///
    @MainActor
    func graph(owner: UUID, cardID: Int, sources: @autoclosure () -> [PlanningSearchResult],
               overrides: [UUID: UUID]) -> StepWorkspace {
        #if DEBUG
        PerformanceStack.sample("steps")
        #endif
        if let last, last.parentID == "\(owner):\(cardID)" { return last }
        let graph = StepWorkspace(owner: owner, cardID: cardID, sources: sources(), overrides: overrides)
        last = graph
        return graph
    }
}


///
/// Resolve owner-local IDs against live items, including older Week link overrides.
///
/// @section    Purpose
///     Resolve parent and child Cards across the available collections
///
struct StepWorkspace
{
    let owner: UUID
    let parentID: String
    let sources: [PlanningSearchResult]
    let targets: [String: PlanningSearchResult]
    let overrides: [UUID: UUID]
    private(set) var parents: [PlanningSearchResult] = []
    private(set) var excluded: Set<String> = []

    ///
    /// @fcn        StepWorkspace.init(owner:cardID:sources:overrides:)
    /// @brief      Initialize StepWorkspace
    /// @details    Sets `owner`, `parentID`, `overrides` and `targets` during construction
    ///
    /// @param[in]  owner      Owner (UUID)
    /// @param[in]  cardID     Card ID (Int)
    /// @param[in]  sources    Sources ([PlanningSearchResult])
    /// @param[in]  overrides  Overrides ([UUID: UUID])
    ///
    /// @return     (StepWorkspace) Initialized instance
    ///
    init(owner: UUID, cardID: Int, sources: [PlanningSearchResult], overrides: [UUID: UUID] = [:])
    {
        self.owner = owner
        self.parentID = "\(owner):\(cardID)"
        self.overrides = overrides
        var unique: [String: PlanningSearchResult] = [:]
        var duplicates: Set<String> = []
        for source in sources {
            if unique.updateValue(source, forKey: source.id) != nil { duplicates.insert(source.id) }
        }
        for id in duplicates { unique.removeValue(forKey: id) }
        self.targets = unique
        self.sources = duplicates.isEmpty ? sources : sources.filter { !duplicates.contains($0.id) }
        var incoming: [String: Set<String>] = [:]
        var direct: Set<String> = []
        for source in self.sources
        {
            var groups = source.card.checklists
            while let checklist = groups.popLast() {
                for item in checklist.items {
                    if case .actionDetail(let detail) = item.content {
                        groups.append(contentsOf: detail.checklists)
                    }
                    guard let key = item.stepKey(source.collectionID, overrides: overrides) else { continue }
                    incoming[key, default: []].insert(source.id)
                    if checklist.style == .steps, key == parentID, direct.insert(source.id).inserted
                    { parents.append(source) }
                }
            }
        }
        // Ancestors would create a cycle. Also terminate on malformed older graphs.
        var pending = [parentID]
        while let id = pending.popLast()
        {
            guard excluded.insert(id).inserted else { continue }
            pending.append(contentsOf: incoming[id] ?? [])
        }
    }


    ///
    /// @fcn        StepWorkspace.target(_:)
    /// @brief      Resolve target for StepWorkspace
    /// @details    Uses `item.stepKey`
    ///
    /// @param[in]  item  Item (KanbanChecklistItem)
    ///
    /// @return     (PlanningSearchResult?) target when available
    ///
    func target(_ item: KanbanChecklistItem) -> PlanningSearchResult?
    {
        item.stepKey(owner, overrides: overrides).flatMap { targets[$0] }
    }


    ///
    /// @fcn        StepWorkspace.displaying(_:)
    /// @brief      Resolve displaying for StepWorkspace
    /// @details    Requires `checklist.style == .steps` before continuing
    ///
    /// @param[in]  checklist  Checklist (KanbanChecklist)
    ///
    /// @return     (KanbanChecklist) displaying
    ///
    func displaying(_ checklist: KanbanChecklist) -> KanbanChecklist
    {
        guard checklist.style == .steps else { return checklist }
        var displayed = checklist
        displayed.items = checklist.items.map { original in
            guard let result = target(original) else { return original }
            var item = original
            item.isCompleted = result.card.isTitleChecked
            return item
        }
        return displayed
    }
}

extension KanbanChecklist
{
    ///
    /// @fcn        KanbanChecklist.hasBlankStarter
    /// @brief      Check whether KanbanChecklist has blank starter
    /// @details    Checks for a single untouched standard item with an empty title
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var hasBlankStarter: Bool
    {
        items.count == 1 && items[0].title.isEmpty && items[0].type == .standard &&
            !items[0].isCompleted && items[0].retainedDetail == nil && items[0].retainedURL == nil &&
            items[0].retainedCardID == nil
    }

    ///
    /// @fcn        KanbanChecklist.linkStep(_:owner:replacing:)
    /// @brief      Check the link step condition for KanbanChecklist
    /// @details    Requires `style == .steps` before continuing
    ///
    /// @param[in]  card   Card to process
    /// @param[in]  owner  Owner (UUID)
    /// @param[in]  id     Identifier of the target
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    mutating func linkStep(_ card: KanbanCard, owner: UUID, replacing id: UUID?) -> Bool
    {
        guard style == .steps else { return false }
        var item = KanbanChecklistItem(title: card.word)
        if let id
        {
            guard let index = items.firstIndex(where: { $0.id == id }),
                  items[index].type == .standard else { return false }
            item = items[index]
        }
        item.content = .linkedCard(cardID: card.id)
        item.linkedCollectionID = owner
        item.isCompleted = card.isTitleChecked
        if hasBlankStarter { items = [item] }
        else if let index = items.firstIndex(where: { $0.id == item.id }) { items[index] = item }
        else { items.append(item) }
        return true
    }
}

///
/// Step destination
///
/// @section    Purpose
///     Identify the owner and item targeted by a step
///
struct StepDestination: View
{
    let result: PlanningSearchResult
    @Environment(\.planningCalendarAccess) private var access
    @Environment(\.dismiss) private var dismiss

    ///
    /// @fcn        StepDestination.body
    /// @brief      Build the step destination interface
    /// @details    Includes “Item unavailable. Go back” in the rendered content
    ///
    /// @return     (some View) step destination content
    ///
    var body: some View
    {
        if let week = access?.document.weeks.first(where: { $0.id == result.collectionID })
        {
            PlanningCalendarWeekView(week: week, initialDayID: result.listID,
                initialCardID: result.card.id, onLeaveForHome: { dismiss() })
        }
        else if let collection = access?.library.first(where: { $0.isActive && $0.id == result.collectionID })
        {
            PlanningSearchLibraryView(collection: collection, initialListID: result.listID,
                initialCardID: result.card.id, onLeaveForHome: { dismiss() })
        }
        else { Button("Item unavailable. Go back") { dismiss() } }
    }
}

///
/// Step parents
///
/// @section    Purpose
///     Find checklists that refer to a particular Card
///
struct StepParents: View
{
    let parents: [PlanningSearchResult]
    @State private var selected: PlanningSearchResult?

    ///
    /// @fcn        StepParents.body
    /// @brief      Build the step parents interface
    /// @details    Includes “Part of” in the rendered content
    ///
    /// @return     (some View) step parents content
    ///
    var body: some View
    {
        if !parents.isEmpty
        {
            VStack(alignment: .leading, spacing: 6)
            {
                Text("Part of").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(parents) { parent in
                    Button { selected = parent } label: {
                        Label(parent.card.word, systemImage: "arrow.up.left").font(.subheadline)
                    }.buttonStyle(.borderless)
                }
            }
            .padding(.vertical, 6)
            .fullScreenCover(item: $selected) { StepDestination(result: $0) }
        }
    }
}

///
/// Step picker
///
/// @section    Purpose
///     Select the destination of a linked checklist step
///
private struct StepPicker: View
{
    let workspace: StepWorkspace
    let select: (PlanningSearchResult) -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var failed = false

    ///
    /// @fcn        StepPicker.body
    /// @brief      Build the step picker interface
    /// @details    Includes “Link a step”, “Cancel” and “OK” in the rendered content
    ///
    /// @return     (some View) step picker content
    ///
    var body: some View
    {
        NavigationStack
        {
            let options = workspace.sources.filter {
                !workspace.excluded.contains($0.id) && (search.isEmpty ||
                    ($0.card.word + " " + $0.listTitle + " " + $0.collectionTitle).localizedCaseInsensitiveContains(search))
            }
            List(options) { option in
                Button {
                    if select(option) { dismiss() } else { failed = true }
                } label: {
                    VStack(alignment: .leading, spacing: 4)
                    {
                        Label(option.card.word, systemImage: option.card.presentation == .note ? "note.text" : "rectangle")
                        Text("\(option.collectionTitle) · \(option.listTitle)").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .overlay { if options.isEmpty { ContentUnavailableView("No matching Cards or Notes", systemImage: "link") } }
            .navigationTitle("Link a step").navigationBarTitleDisplayMode(.inline)
            .searchHelp(search)
            .searchable(text: $search, prompt: "Find a Card or Note")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .alert("Couldn’t link this step", isPresented: $failed) { Button("OK") {} }
        }
    }
}


extension KanbanCard
{
    ///
    /// @fcn        KanbanCard.stepCompletionCount(using:owner:)
    /// @brief      Resolve only linked Steps for preview badges without building a workspace-wide
    ///             graph per tile
    /// @details    Uses `first.items`, `item.stepOwner` and `access.document.weeks.filter`
    ///
    /// @param[in]  access  Access (PlanningCalendarAccess?)
    /// @param[in]  owner   Owner (UUID?)
    ///
    /// @return     (Int) step completion count
    ///
    func stepCompletionCount(using access: PlanningCalendarAccess?, owner: UUID? = nil) -> Int
    {
        guard let access, let first = checklists.first, first.style == .steps else { return completedChecklistItems }
        var result = 0
        for item in first.items
        {
            var checked = item.isCompleted
            if case .linkedCard(let id) = item.content,
               let resolved = item.stepOwner(owner, overrides: access.document.checklistLinkWeeks ?? [:])
            {
                let candidates = access.document.weeks.filter { $0.id == resolved }.map(\.collection)
                    + access.library.filter { $0.id == resolved && $0.isActive }
                if candidates.count == 1 {
                    let matches = candidates[0].lists.lazy.filter { !$0.isArchived }
                        .flatMap(\.cards).filter { $0.id == id && !$0.isSectionDivider }.prefix(2)
                    if matches.count == 1, let target = matches.first { checked = target.isTitleChecked }
                }
            }
            if checked { result += 1 }
        }
        return result
    }
}


///
/// Checklist row drag
///
/// @section    Purpose
///     Track a row while it is repositioned within the checklist
///
private struct ChecklistRowDrag: ViewModifier
{
    let group: KanbanChecklist
    let itemID: UUID
    let save: (KanbanChecklist) -> Bool

    ///
    /// @fcn        ChecklistRowDrag.body(content:)
    /// @brief      Apply the checklist row drag modifier
    /// @details    Composes `UUID` and `String` for ChecklistRowDrag
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) checklist row drag content
    ///
    func body(content: Content) -> some View
    {
        if group.style == .standard || group.items.count < 2 { content }
        else
        {
            let prefix = "plenact.checklist.\(group.id)."
            content.draggable(prefix + itemID.uuidString)
                .dropDestination(for: String.self) { tokens, _ in
                    guard tokens.count == 1, let token = tokens.first, token.hasPrefix(prefix),
                          let sourceID = UUID(uuidString: String(token.dropFirst(prefix.count))),
                          let from = group.items.firstIndex(where: { $0.id == sourceID }),
                          let to = group.items.firstIndex(where: { $0.id == itemID }), from != to
                    else { return false }
                    var next = group
                    let moved = next.items.remove(at: from)
                    next.items.insert(moved, at: to)
                    return save(next)
                }
        }
    }
}
