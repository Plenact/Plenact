// -------------------------------------------------------------------------------------------------
// @file       ContentLifecycleActions.swift
// @brief      Confirmed content archive and deletion presentation
// @details    Delegates mutations to canonical owners and retains confirmation state separately
//             from the source records
//
// -------------------------------------------------------------------------------------------------
import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import UniformTypeIdentifiers


///
/// Provides consistent archive/delete context actions for canonical projection rows
///
/// @section    Purpose
///     Keep Search, labels, Calendar, and list pickers from owning duplicate content Installs the
///     native trailing Delete action. The owner saves the deletion
///
struct ListItemSwipeDelete: ViewModifier
{
    let enabled: Bool
    let onRequest: () -> Void

    ///
    /// @fcn        ListItemSwipeDelete.body(content:)
    /// @brief      Compose the decorated content and its interaction controls
    /// @details    Builds the modifier surface from its current state and forwards actions to the
    ///             owner
    ///
    /// @param[in]  content  Original view receiving the modifier
    ///
    /// @return     (some View) view displaying the current content and controls
    ///
    func body(content: Content) -> some View
    {
        content.swipeActions(edge: .trailing, allowsFullSwipe: false)
        {
            if enabled
            {
                Button(action: onRequest)
                {
                    Label("Delete", systemImage: "trash")
                }
                .tint(.red)
                .accessibilityIdentifier("list.item.swipeDelete")
            }
        }
    }
}


///
/// Adds confirmed archive and delete actions to content
///
/// @section    Purpose
///     Delegates mutations to the owner, retains destructive confirmation state, and dismisses
///     snapshot presentations after accepted removal
///
struct ContentLifecycleActions: ViewModifier
{
    let title:     String                               /* Canonical content name used for confirmation              */
    let kind:      String                               /* Card or List                                              */
    let onArchive: (() -> Bool)?                        /* Checked archive; false keeps the projection open */
    let onDelete:  ()  -> Bool                          /* Owner reports saved removal of the confirmed record       */
    var showsContextMenu = true
    @State private var confirmsDelete = false           /* Permanent removal confirmation                            */
    @Environment(\.dismiss) private var dismiss         /* Close snapshot projections after mutation                 */


    ///
    /// @fcn        ContentLifecycleActions.body(content:)
    /// @brief      Add accessible lifecycle actions and permanent deletion confirmation
    /// @details    Delegates mutations to the canonical owner and closes the snapshot projection
    ///
    /// @param[in]  content  Projection row to decorate
    ///
    /// @return     (some View) contextual archive/delete actions
    ///
    func body(content: Content) -> some View
    {
        content
        .contextMenu
        {
            if showsContextMenu
            {
                if let onArchive
                {                                                           /* Archive action offered by the menu's owner */
                    Button("Archive \(kind)", systemImage: "archivebox")
                    {
                        if onArchive() { dismiss() }
                    }
                }


                Button("Delete \(kind)", systemImage: "trash", role: .destructive)
                {
                    confirmsDelete = true
                }
            }
        }
        .accessibilityActions
        {
            if let onArchive
            {                                   /* Checked archive action offered to VoiceOver */
                Button("Archive \(kind)")
                {
                    if onArchive() { dismiss() }
                }
            }


            Button("Delete \(kind)")
            {
                confirmsDelete = true
            }
        }

        .confirmationDialog("Delete \(title)?", isPresented: $confirmsDelete, titleVisibility: .visible)
        {
            Button("Delete \(kind)", role: .destructive)
            {
                if onDelete()
                {
                    dismiss()
                }
            }

            Button("Cancel", role: .cancel)
            {
            }
        }
        message:
        {
            Text(
                """
                Permanently deletes this \(kind.lowercased()) and its contents and bookmarks. This \
                cannot be undone. Other retained copies are unchanged
                """
            )
        }
    }
}


///
/// List swipe undo
///
/// @section    Purpose
///     Retains recent removals and protects deleted media for newest-first Undo
///
struct ListSwipeUndo
{
    private(set) var deletions: [Deletion] = []

    ///
    /// Deletion for ListSwipeUndo
    ///
    /// @section    Purpose
    ///     Retain the deleted Card, List position, adjacent identities, bookmark, and Undo token
    ///
    struct Deletion
    {
        let token = UUID()
        let card: KanbanCard
        let listID: Int
        let index: Int
        let previousID: Int?
        let nextID: Int?
        let wasBookmarked: Bool
        let media: Set<String>
        let cleanMedia: ((Set<String>) -> Void)?
        var ownerID: UUID? = nil
        var archived = false

        ///
        /// @fcn        ListSwipeUndo.Deletion.actionTitle
        /// @brief      Resolve action title for Deletion
        /// @details    Selects Archived or Deleted according to the recorded operation
        ///
        /// @return     (String) action title
        ///
        var actionTitle: String { archived ? "Archived" : "Deleted" }
        var precedingIDs: [Int] = []
        var followingIDs: [Int] = []

        ///
        /// @fcn        ListSwipeUndo.Deletion.restoring(in:bookmarks:)
        /// @brief      Merge a deleted item into its original List without overwriting later edits
        /// @details    Checks destination availability and identity uniqueness, then uses
        ///             neighboring Cards to recover position
        ///
        /// @param[in]  lists  Current ordered Lists, including retained archive records
        /// @param[in]  saved  Current saved item identities
        ///
        /// @return     (([KanbanList], Set<Int>)?) result produced from the current inputs and
        ///             state
        ///
        func restoring(in lists: [KanbanList], bookmarks saved: Set<Int>) -> ([KanbanList], Set<Int>)?
        {
            var snapshot = lists
            guard let listIndex = snapshot.firstIndex(where: { $0.id == self.listID && !$0.isArchived })
            else { return nil }

            var card = self.card
            if archived
            {
                // Only undo our own archive. Keep any edits made to the retained record.
                guard let index = snapshot[listIndex].archivedCards.firstIndex(where: {
                    $0.id == self.card.id && $0.createdAt == self.card.createdAt
                }) else { return nil }
                card = snapshot[listIndex].archivedCards.remove(at: index)
            }
            guard !snapshot.contains(where: { $0.allCards.contains(where: { $0.id == self.card.id }) })
            else
            {
                return nil
            }

            let cards = snapshot[listIndex].cards
            let next = (followingIDs + [nextID].compactMap { $0 }).lazy.compactMap { id in
                cards.firstIndex { $0.id == id }
            }.first
            let previous = (precedingIDs + [previousID].compactMap { $0 }).lazy.compactMap { id in
                cards.firstIndex { $0.id == id }
            }.first
            let index = next ?? previous.map { $0 + 1 } ?? min(self.index, cards.count)
            card.listTitle = snapshot[listIndex].title
            snapshot[listIndex].retiredCardIDs.remove(card.id)
            snapshot[listIndex].cards.insert(card, at: index)

            var bookmarks = saved
            if !archived && self.wasBookmarked
            {
                bookmarks.insert(card.id)
            }

            return (snapshot, bookmarks)
        }
    }

    ///
    /// @fcn        ListSwipeUndo.delete(_:from:bookmarks:reduceMotion:cleanMedia:ownerID:save:)
    /// @brief      Save a swipe deletion and retain its item and media for Undo
    /// @details    Protects media before saving and appends an Undo snapshot only after accepted
    ///             deletion
    ///
    /// @param[in]  card          Complete Card or Note record
    /// @param[in]  list          List containing the affected item
    /// @param[in]  bookmarks     Current saved item identities
    /// @param[in]  reduceMotion  Whether animations should be reduced
    /// @param[in]  cleanMedia    Cleanup callback for released attachment filenames
    /// @param[in]  ownerID       Owner scope when a surface deletes from multiple collections
    /// @param[in]  save          Callback that saves deletion and reports acceptance
    ///
    /// @return     (Void) no return value
    ///
    mutating func delete(_ card: KanbanCard, from list: KanbanList, bookmarks: Set<Int>,
                         reduceMotion: Bool, cleanMedia: ((Set<String>) -> Void)?,
                         ownerID: UUID? = nil, save: (Int) -> Bool)
    {
        _ = remove(card, from: list, bookmarks: bookmarks, archiving: false,
                   reduceMotion: reduceMotion, cleanMedia: cleanMedia, ownerID: ownerID, save: save)
    }


    ///
    /// @fcn        ListSwipeUndo.remove(_:from:bookmarks:archiving:reduceMotion:cleanMedia:ownerID:save:)
    /// @brief      Record an Undo only after the owner accepts the archive or deletion
    /// @details    Uses `cards.firstIndex`, `deletions.reversed` and `pending.restoring`
    ///
    /// @param[in]  card          Card to process
    /// @param[in]  list          List containing the affected items
    /// @param[in]  bookmarks     Bookmarks (Set<Int>)
    /// @param[in]  archiving     Archiving (Bool)
    /// @param[in]  reduceMotion  Reduce motion (Bool)
    /// @param[in]  cleanMedia    Callback for clean media
    /// @param[in]  ownerID       Owner ID (UUID?)
    /// @param[in]  save          Callback for save
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    mutating func remove(_ card: KanbanCard, from list: KanbanList, bookmarks: Set<Int>,
                         archiving: Bool, reduceMotion: Bool, cleanMedia: ((Set<String>) -> Void)?,
                         ownerID: UUID? = nil, save: (Int) -> Bool) -> Bool
    {
        let cards = list.cards
        guard !list.isArchived,
              let index = cards.firstIndex(where: { $0.id == card.id && $0.createdAt == card.createdAt })
        else { return false }

        let current = cards[index]
        // Rebuild the sequence before pending deletions to retain neighbors for selective Undo
        var original = list
        for pending in deletions.reversed()
            where pending.listID == list.id && pending.ownerID == ownerID
        {
            if let restored = pending.restoring(in: [original], bookmarks: [])
            { original = restored.0[0] }
        }
        let originalIndex = original.cards.firstIndex { $0.id == current.id } ?? index
        let deletion = Deletion(
            card: current, listID: list.id, index: index,
            previousID: index > 0 ? cards[index - 1].id : nil,
            nextID: index + 1 < cards.count ? cards[index + 1].id : nil,
            wasBookmarked: bookmarks.contains(card.id),
            media: archiving ? [] : Set((current.attachments ?? []).flatMap(\.storedFileNames)),
            cleanMedia: archiving ? nil : cleanMedia, ownerID: ownerID, archived: archiving,
            precedingIDs: original.cards.prefix(originalIndex).reversed().map(\.id),
            followingIDs: original.cards.dropFirst(originalIndex + 1).map(\.id)
        )

        CardAttachmentStore.retainForUndo(deletion.media, token: deletion.token)
        // Animate the saved List mutation so UIKit can close the row gap with the swipe
        let accepted = withAnimation(reduceMotion ? nil : .smooth(duration: 0.35))
        {
            save(card.id)
        }
        guard accepted else
        {
            CardAttachmentStore.releaseUndoMedia(token: deletion.token)
            return false
        }

        withAnimation(.easeOut(duration: 0.2))
        {
            deletions.append(deletion)
        }
        return true
    }


    ///
    /// @fcn        ListSwipeUndo.undo(_:restore:)
    /// @brief      Restore the selected revision or deletion through its accepted save boundary
    /// @details    Checks the selected recovery record and retains it when restoration is rejected
    ///
    /// @param[in]  deletion  Retained item deletion to restore
    /// @param[in]  restore   Callback that saves restoration and reports acceptance
    ///
    /// @return     (Void) no return value
    ///
    @MainActor
    mutating func undo(_ deletion: Deletion, restore: (Deletion) -> Bool)
    {
        guard deletions.contains(where: { $0.token == deletion.token }) else { return }
        guard restore(deletion) else
        {
            DatabaseActivity.shared.report(
                "Could not restore this item. Your current content has been retained"
            )
            return
        }

        withAnimation(.easeOut(duration: 0.2))
        {
            deletions.removeAll { $0.token == deletion.token }
        }
        CardAttachmentStore.releaseUndoMedia(token: deletion.token)
    }


    ///
    /// @fcn        ListSwipeUndo.expire
    /// @brief      Release expired deletion snapshots and request unused-media cleanup
    /// @details    Clears pending snapshots, releases their media protection, and invokes each
    ///             cleanup callback
    ///
    /// @return     (Void) no return value
    ///
    mutating func expire()
    {
        let expired = deletions
        guard !expired.isEmpty else { return }

        withAnimation(.easeOut(duration: 0.2))
        {
            deletions.removeAll()
        }
        for deletion in expired
        {
            CardAttachmentStore.releaseUndoMedia(token: deletion.token)
            deletion.cleanMedia?(deletion.media)
        }
    }

}

///
/// List swipe undo banner
///
/// @section    Purpose
///     Present shared deletion Undo feedback and restore through the owner's checked callback
///
struct ListSwipeUndoBanner: ViewModifier
{
    @Binding var history: ListSwipeUndo
    @State private var showsHistory = false
    let accessibilityID: String
    var clearsWorkspaceToolbar = false
    let restore: (ListSwipeUndo.Deletion) -> Bool
    @Environment(\.workspaceBottomBarHeight) private var toolbarHeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    ///
    /// @fcn        ListSwipeUndoBanner.body(content:)
    /// @brief      Compose the decorated content and its interaction controls
    /// @details    Builds the modifier surface from its current state and forwards actions to the
    ///             owner
    ///
    /// @param[in]  content  Original view receiving the modifier
    ///
    /// @return     (some View) view displaying the current content and controls
    ///
    func body(content: Content) -> some View
    {
        content
            .overlay(alignment: .bottom)
            {
                if clearsWorkspaceToolbar, toolbarHeight > 0, !history.deletions.isEmpty
                {
                    swipeDeletionNotice
                        .modifier(WorkspaceNoticePlacement(fallback: toolbarHeight))
                }
                else
                {
                    swipeDeletionNotice
                }
            }
            .sheet(isPresented: $showsHistory)
            {
                deletionHistory
            }
            .onChange(of: history.deletions.isEmpty)
            {
                _, empty in
                if empty { showsHistory = false }
            }
            .task(id: showsHistory ? nil : history.deletions.last?.token)
            {
                guard !showsHistory, let token = history.deletions.last?.token else { return }
                do { try await Task.sleep(for: .seconds(5)) }
                catch { return }

                guard !Task.isCancelled, !showsHistory,
                      history.deletions.last?.token == token else { return }
                history.expire()
            }
    }


    ///
    /// @fcn        ListSwipeUndoBanner.includesArchives
    /// @brief      Check whether the deletion history contains archived items
    /// @details    Tests the archive flag on each recorded deletion until a match is found
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var includesArchives: Bool { history.deletions.contains { $0.archived } }

    ///
    /// @fcn        ListSwipeUndoBanner.deletionHistory
    /// @brief      Restore individual recent deletions without consuming the other pending records
    /// @details    Includes “Restore” and “Done” in the rendered content
    ///
    /// @return     (some View) deletion history view
    ///
    private var deletionHistory: some View
    {
        NavigationStack
        {
            List
            {
                Section
                {
                    ForEach(history.deletions.reversed(), id: \.token)
                    {
                        deletion in
                        Button
                        {
                            history.undo(deletion, restore: restore)
                        }
                        label:
                        {
                            HStack(spacing: 12)
                            {
                                VStack(alignment: .leading, spacing: 4)
                                {
                                    Text(deletion.card.word.isEmpty
                                        ? "Untitled" : deletion.card.word)
                                        .foregroundStyle(.primary)
                                    Text(deletion.card.presentation.title + " · "
                                        + deletion.card.listTitle + (includesArchives ? " · " + deletion.actionTitle : ""))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Label("Restore", systemImage: "arrow.uturn.backward")
                                    .font(.subheadline)
                            }
                            .padding(.vertical, 4)
                        }
                        .accessibilityIdentifier(
                            accessibilityID + ".restore." + deletion.token.uuidString)
                    }
                }
                footer:
                {
                    Text("Restore any item to its original List. Other items stay unchanged")
                }
            }
            .navigationTitle(includesArchives ? "Recently archived or deleted" : "Recently deleted")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Done") { showsHistory = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    ///
    /// @fcn        ListSwipeUndoBanner.swipeDeletionNotice
    /// @brief      Present swipe deletion notice in ListSwipeUndoBanner
    /// @details    Includes “Undo” in the rendered content
    ///
    /// @return     (some View) swipe deletion notice view
    ///
    @ViewBuilder
    private var swipeDeletionNotice: some View
    {
        if let deletion = history.deletions.last
        {
            HStack(spacing: 16)
            {
                Text("\(deletion.card.presentation.title) \(deletion.actionTitle.lowercased())")
                    .font(.subheadline.weight(.medium))
                Spacer(minLength: 8)
                Button(includesArchives ? "Recent archives and deletions" : "Recent deletions", systemImage: "clock.arrow.circlepath")
                {
                    showsHistory = true
                }
                .labelStyle(.iconOnly)
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityIdentifier(accessibilityID + ".history")
                Button("Undo")
                {
                    history.undo(deletion, restore: restore)
                }
                .font(.headline)
                .frame(minHeight: 44)
                .accessibilityIdentifier(accessibilityID)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(alignment: .top)
            {
                Rectangle()
                    .fill(.regularMaterial)
                    .ignoresSafeArea(.container, edges: .bottom)
            }
            .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
            .id(deletion.token)
            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        }
    }
}


///
/// The presenting screen keeps the banner alive after the detail editor closes.
///
/// @section    Purpose
///     Keep the affected item available to the detail undo action
///
struct DetailUndoContext
{
    let history: Binding<ListSwipeUndo>
    let lists: Binding<[KanbanList]>?
}

extension EnvironmentValues
{
    @Entry var detailUndoContext: DetailUndoContext? = nil
}

extension Notification.Name
{
    static let listSwipeActionsShouldReset = Notification.Name("Plenact.ListSwipeActionsShouldReset")
}

///
/// Recreate only the native List surface, retaining its owner's data, dialogs and Undo state.
/// SwiftUI exposes no binding for a native row's currently open swipe actions.
///
/// @section    Purpose
///     Close exposed swipe actions when the surrounding view changes
///
struct ResetListSwipeActions: ViewModifier
{
    @Environment(\.scenePhase) private var scenePhase
    @State private var generation = 0
    @State private var viewport = ListSwipeViewport()

    ///
    /// @fcn        ResetListSwipeActions.body(content:)
    /// @brief      Apply the reset list swipe actions modifier
    /// @details    Composes `ZStack` and `ListSwipeViewportProbe` for ResetListSwipeActions
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) reset list swipe actions content
    ///
    func body(content: Content) -> some View
    {
        ZStack
        {
            content
                .background(ListSwipeViewportProbe(viewport: viewport, generation: generation))
                .id(generation)
        }
            .onDisappear(perform: reset)
            .onChange(of: scenePhase) { _, phase in if phase != .active { reset() } }
            .onReceive(NotificationCenter.default.publisher(for: .listSwipeActionsShouldReset)) { event in
                if viewport.scroll?.window != nil {
                    (event.object as? SwipeResetRequest)?.needsRender = true
                }
                reset()
            }
    }


    ///
    /// @fcn        ResetListSwipeActions.reset
    /// @brief      Close the currently exposed list swipe actions
    /// @details    Uses `viewport.capture`
    ///
    /// @return     (Void) No return value
    ///
    private func reset()
    {
        generation &+= 1
        viewport.capture(generation: generation)
    }
}

///
/// Transient native viewport memory; nothing is written to user storage.
///
/// @section    Purpose
///     Retain the current scroll position during list interactions
///
@MainActor
private final class ListSwipeViewport
{
    weak var scroll: UIScrollView?
    private var pendingOffset: CGPoint?
    private(set) var generation = 0

    ///
    /// @fcn        ListSwipeViewport.capture(generation:)
    /// @brief      Capture for ListSwipeViewport
    /// @details    Sets `self.generation`, `pendingOffset` and `scroll` before returning
    ///
    /// @param[in]  generation  Generation (Int)
    ///
    /// @return     (Void) No return value
    ///
    func capture(generation: Int)
    {
        self.generation = generation
        if let scroll { pendingOffset = scroll.contentOffset }
        scroll = nil
    }


    ///
    /// @fcn        ListSwipeViewport.attach(_:)
    /// @brief      Connect viewport tracking to the scroll view
    /// @details    Requires a value from `pendingOffset` before continuing
    ///
    /// @param[in]  scroll  Scroll (UIScrollView)
    ///
    /// @return     (Void) No return value
    ///
    func attach(_ scroll: UIScrollView)
    {
        self.scroll = scroll
        guard let offset = pendingOffset else { return }
        scroll.layoutIfNeeded()
        let top = -scroll.adjustedContentInset.top
        let bottom = max(top, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
        scroll.setContentOffset(CGPoint(x: offset.x, y: min(bottom, max(top, offset.y))), animated: false)
        pendingOffset = nil
    }
}


///
/// List swipe viewport probe
///
/// @section    Purpose
///     Bridge the native control and its updates to SwiftUI
///
private struct ListSwipeViewportProbe: UIViewRepresentable
{
    let viewport: ListSwipeViewport
    let generation: Int

    ///
    /// Marker for ListSwipeViewportProbe
    ///
    /// @section    Purpose
    ///     Locate the native view used to capture the viewport
    ///
    final class Marker: UIView
    {
        var attach: ((UIView) -> Void)?

        ///
        /// @fcn        ListSwipeViewportProbe.Marker.didMoveToWindow
        /// @brief      Handle did move to window for Marker
        /// @details    Uses `super.didMoveToWindow`
        ///
        /// @return     (Void) No return value
        ///
        override func didMoveToWindow()
        {
            super.didMoveToWindow()
            if window != nil { attach?(self) }
        }
    }


    ///
    /// @fcn        ListSwipeViewportProbe.makeUIView(context:)
    /// @brief      Make the native view for ListSwipeViewportProbe
    /// @details    Sets `marker`, `marker.isUserInteractionEnabled` and `marker.attach` before
    ///             returning
    ///
    /// @param[in]  context  Context supplied by the caller
    ///
    /// @return     (Marker) make UI view
    ///
    func makeUIView(context: Context) -> Marker
    {
        let marker = Marker()
        marker.isUserInteractionEnabled = false
        marker.attach = { marker in locate(from: marker) }
        return marker
    }


    ///
    /// @fcn        ListSwipeViewportProbe.updateUIView(_:context:)
    /// @brief      Update the native view for ListSwipeViewportProbe
    /// @details    Uses `locate(from: marker)`
    ///
    /// @param[in]  marker   Marker (Marker)
    /// @param[in]  context  Context supplied by the caller
    ///
    /// @return     (Void) No return value
    ///
    func updateUIView(_ marker: Marker, context: Context) { locate(from: marker) }


    ///
    /// @fcn        ListSwipeViewportProbe.locate(from:)
    /// @brief      Handle locate for ListSwipeViewportProbe
    /// @details    Uses `viewport.attach`
    ///
    /// @param[in]  marker  Marker (UIView)
    ///
    /// @return     (Void) No return value
    ///
    private func locate(from marker: UIView)
    {
        DispatchQueue.main.async { [weak marker] in
            guard let marker, marker.window != nil, generation == viewport.generation else { return }
            var parent = marker.superview
            for _ in 0 ..< 10
            {
                guard let view = parent else { break }
                if let scroll = view as? UIScrollView
                {
                    if scroll is UICollectionView || scroll is UITableView { viewport.attach(scroll) }
                    return // Never select a sibling List beyond an enclosing scroll container.
                }
                if let scroll = descendant(in: view) { viewport.attach(scroll); return }
                parent = view.superview
            }
        }
    }


    ///
    /// @fcn        ListSwipeViewportProbe.descendant(in:)
    /// @brief      Resolve descendant for ListSwipeViewportProbe
    /// @details    Uses `view.subviews`
    ///
    /// @param[in]  view  View (UIView)
    ///
    /// @return     (UIScrollView?) descendant when available
    ///
    private func descendant(in view: UIView) -> UIScrollView?
    {
        if let scroll = view as? UIScrollView
        { return scroll is UICollectionView || scroll is UITableView ? scroll : nil }
        for child in view.subviews
        {
            if let scroll = descendant(in: child) { return scroll }
        }
        return nil
    }
}


///
/// Synchronous notification receivers flag only cleanup that needs a render interval.
///
/// @section    Purpose
///     Signal a request to close open swipe actions
///
@MainActor
final class SwipeResetRequest {
    var needsRender = false
}


///
/// One coordinator per navigation surface. Repeated taps replace only this surface's pending
/// request. Ordinary taps yield once to coalesce without an animation delay.
///
/// @section    Purpose
///     Coordinate navigation with the end of a swipe interaction
///
@MainActor
final class ListSwipeNavigation {
    private var pending: Task<Void, Never>?
    private var deadline: ContinuousClock.Instant?

    ///
    /// @fcn        ListSwipeNavigation.cancel
    /// @brief      Cancel the pending list navigation
    /// @details    Uses `pending?.cancel`
    ///
    /// @return     (Void) No return value
    ///
    func cancel() {
        pending?.cancel()
        pending = nil
        deadline = nil
    }


    ///
    /// @fcn        ListSwipeNavigation.perform(_:)
    /// @brief      Perform for ListSwipeNavigation
    /// @details    Uses `pending?.cancel`, `NotificationCenter.default.post` and
    ///             `request.needsRender`
    ///
    /// @param[in]  navigate  Callback for navigate
    ///
    /// @return     (Void) No return value
    ///
    func perform(_ navigate: @escaping @MainActor () -> Void) {
        pending?.cancel()
        let request = SwipeResetRequest()
        NotificationCenter.default.post(name: .listSwipeActionsShouldReset, object: request)
        if request.needsRender {
            deadline = .now.advanced(by: .milliseconds(UIAccessibility.isReduceMotionEnabled ? 50 : 260))
        }
        pending = Task { [weak self, deadline] in
            if let deadline {
                do { try await Task.sleep(until: deadline, clock: .continuous) }
                catch { return }
            }
            guard !Task.isCancelled, let self else { return }
            self.pending = nil
            self.deadline = nil
            navigate()
        }
    }
}
