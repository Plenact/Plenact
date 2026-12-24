// -------------------------------------------------------------------------------------------------
// @file       TransferNotices.swift
// @brief      Transient content-transfer confirmations and guarded Undo
// @details    Hosts visible notices across presentations while limiting touch interception to the
//             interactive notice panel
//
// -------------------------------------------------------------------------------------------------
import SwiftUI


///
/// Describes a completed content transfer
///
/// @section    Purpose
///     Combines title, destination, and move-or-copy action into a confirmation message without
///     retaining mutable workspace content
///
struct TransferConfirmation: Equatable
{
    ///
    /// Distinguishes successful moves from copies
    ///
    /// @section    Purpose
    ///     Selects the verb in transfer confirmation messages without affecting the completed
    ///     operation
    ///
    enum Action
    {
        case moved, copied
    }

    let title:       String             /* User-facing title             */
    let destination: String             /* Destination for the operation */
    var action:      Action = .moved    /* Requested user operation      */

    ///
    /// @fcn        TransferConfirmation.message
    /// @brief      Resolve message for TransferConfirmation
    /// @details    Names the transferred item and destination and distinguishes a move from a copy
    ///
    /// @return     (String) message
    ///
    var message:     String     /* User-facing status message */
    {
                "\(action == .moved ? "Moved" : "Copied") ‘\(title)’ to \(destination)."
    }
}


///
/// Presents transfer confirmations above active editors
///
/// @section    Purpose
///     Restricts hit testing to actionable banners and the Undo panel so unrelated workspace
///     touches continue to reach their views
///
@MainActor
final class TransferConfirmationPresenter
{
    static let shared = TransferConfirmationPresenter()         /* Shared operation value     */
    weak var listPresenter: MovedItemListPresenter.Anchor?
    private var activeTarget: MovedItemTarget?
    private var undoAction: (() -> Bool)?

    ///
    /// @fcn        TransferConfirmationPresenter.bindEditor(ownerID:card:canRestore:didRestore:)
    /// @brief      A still-open editor must follow the restored identity, including on a second
    ///             move
    /// @details    Requires `canRestore(), restore()` before continuing
    ///
    /// @param[in]  ownerID     Owner ID (UUID)
    /// @param[in]  card        Card to process
    /// @param[in]  canRestore  Callback for can restore
    /// @param[in]  didRestore  Callback for did restore
    ///
    /// @return     (Void) No return value
    ///
    func bindEditor(ownerID: UUID, card: KanbanCard, canRestore: @escaping () -> Bool,
                    didRestore: @escaping () -> Void)
    {
        guard let activeTarget, activeTarget.ownerID == ownerID, activeTarget.matches(card),
              let restore = undoAction else { return }
        undoAction = {
            guard canRestore(), restore() else { return false }
            didRestore()
            return true
        }
    }


    ///
    /// @fcn        TransferConfirmationPresenter.visibleDock(in:)
    /// @brief      Resolve visible dock for TransferConfirmationPresenter
    /// @details    Sets `anchor` before returning
    ///
    /// @param[in]  window  Window (UIWindow?)
    ///
    /// @return     (WorkspaceNoticeDock?) visible dock when available
    ///
    private func visibleDock(in window: UIWindow?) -> WorkspaceNoticeDock?
    {
        guard let window, let anchor = listPresenter, anchor.workspaceWindow === window else { return nil }
        anchor.dock?.window = window
        return anchor.dock
    }


    private var window:      UIWindow?                          /* Scene window for rendering */
    private var dismissTask: Task<Void, Never>?                 /* Dismiss task               */
    private var undoOverlay: TransferUndoOverlay?               /* Undo overlay               */
    private var undoHost:    UIViewController?                  /* Undo host                  */


    ///
    /// @fcn        TransferConfirmationPresenter.dismiss
    /// @brief      Remove the current transfer feedback presentation
    /// @details    Cancels its maintenance task and clears the retained overlay, hosting
    ///             controller, and any transient feedback window
    ///
    /// @return     (Void) no return value
    ///
    func dismiss()
    {
        dismissTask?.cancel()
        activeTarget = nil
        undoAction = nil

        window?.isHidden = true
        window = nil

        undoOverlay?.removeFromSuperview()

        undoOverlay = nil
        undoHost = nil
    }


    ///
    /// @fcn        TransferConfirmationPresenter.showUndo(_:undo:)
    /// @brief      Show a persistent section-transfer Undo notice
    /// @details    Hosts the notice in the existing key window and keeps it above later
    ///             presentations; Undo uses the supplied checked callback and can report a failed
    ///             restoration
    ///
    /// @param[in]  confirmation  Transfer message and action metadata to present
    /// @param[in]  undo          Checked restoration callback; false keeps feedback available for a
    ///                           failed Undo
    ///
    /// @return     (Void) no return value
    ///
    /// @note       Unlike the transient confirmation, this remains available across navigation
    ///             until used or dismissed
    ///
    func showUndo(_ confirmation: TransferConfirmation, undo: @escaping () -> Bool)
    {
        guard
        let scene = UIApplication.shared.connectedScenes.compactMap(
            {
                $0 as? UIWindowScene
            })
        .first(where:
            {
                $0.activationState == .foregroundActive
            }),
        let mainWindow = scene.windows.first(where: \.isKeyWindow)
        else
        {
            return
        }

        dismiss()

        // Keep native drag sessions in their original window. A second, persistent
        // UIWindow can intercept the system's drag routing even when taps pass through
        let overlay = TransferUndoOverlay(frame: mainWindow.bounds)     /* Temporary display overlay */

        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.backgroundColor = .clear
        overlay.dock = visibleDock(in: mainWindow)
        overlay.accessibilityIdentifier = "section.move.undo.overlay"

        let host = UIHostingController(         /* SwiftUI rendering host */
            rootView: SectionUndoToast(
                message: confirmation.message, dock: overlay.dock,
                undo:
                {
                    [weak self] in

                    let succeeded = undo()      /* Successful operation result */

                    if succeeded
                    {
                        self?.dismiss()
                    }

                    return succeeded
                }, close:
                {
                    [weak self] in
                    self?.dismiss()
                },
                onFrame:
                {
                    [weak overlay] in

                    overlay?.touchRegion = $0
                }))

        host.view.backgroundColor = .clear
        host.view.frame = overlay.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]

        overlay.addSubview(host.view)
        mainWindow.addSubview(overlay)

        undoOverlay = overlay
        undoHost = host

        UIAccessibility.post(notification: .announcement, argument: confirmation.message +
            " Undo available"
        )

        // UIKit may add a presentation above the root view during navigation.
        // Retain the same panel and bring it above that presentation, without another window
        dismissTask = Task
        {
            [weak self, weak overlay, weak mainWindow] in
            while !Task.isCancelled
            {
                guard let self, let overlay, let mainWindow, self.undoOverlay === overlay else
                {
                    return
                }

                if mainWindow.subviews.last !== overlay
                {
                    mainWindow.bringSubviewToFront(overlay)
                }

                do
                {
                    try await Task.sleep(for: .milliseconds(250))
                }
                catch
                {
                    return
                }
            }
        }
    }


    ///
    /// @fcn        TransferConfirmationPresenter.show(_:target:undo:)
    /// @brief      Show a short-lived transfer confirmation
    /// @details    Replaces previous feedback with a temporary presentation that dismisses after
    ///             its display interval
    ///
    /// @param[in]  confirmation  Transfer message and action metadata to present
    /// @param[in]  target        Target (MovedItemTarget?)
    /// @param[in]  undo          Callback for undo
    ///
    /// @return     (Void) no return value
    ///
    func show(_ confirmation: TransferConfirmation, target: MovedItemTarget? = nil, undo: (() -> Bool)? = nil)
    {
        show(message: confirmation.message, target: confirmation.action == .moved ? target : nil,
             undo: confirmation.action == .moved ? undo : nil)
    }


    ///
    /// @fcn        TransferConfirmationPresenter.show(message:target:displaySettings:undo:)
    /// @brief      Show the same accessible success notice for other checked workspace actions
    /// @details    Uses `UIApplication.shared.connectedScenes.compactMap`, `scene.windows.first`
    ///             and `target.map`
    ///
    /// @param[in]  message  Message (String)
    /// @param[in]  target   Target (MovedItemTarget?)
    /// @param[in]  displaySettings  Use display-specific feedback and accessibility labels
    /// @param[in]  undo     Callback for undo
    ///
    /// @return     (Void) No return value
    ///
    func show(message: String, target: MovedItemTarget? = nil, displaySettings: Bool = false,
              undo: (() -> Bool)? = nil)
    {
        guard
        let scene = UIApplication.shared.connectedScenes.compactMap(
            {
                $0 as? UIWindowScene
            })
        .first(where:
            {
                $0.activationState == .foregroundActive
            })
        else
        {
            return
        }

        dismiss()

        let window = TransferConfirmationWindow(windowScene: scene)     /* Scene window for rendering */

        window.frame = scene.coordinateSpace.bounds
        window.windowLevel = .alert + 1
        window.dock = visibleDock(in: scene.windows.first(where: \.isKeyWindow))
        window.backgroundColor = .clear
        activeTarget = target
        undoAction = undo
        let reverse: (() -> Void)? = undo == nil ? nil : { [weak self, weak window] in
            guard let self, let window, self.window === window, let action = self.undoAction else { return }
            self.dismiss()
            if displaySettings {
                self.show(message: action() ? "Previous display settings restored" :
                    "Couldn’t undo. Check Display & Accessibility.")
            }
            else if action() { self.show(message: "Move undone") }
            else { self.show(message: "Couldn’t undo the move. Check the latest changes.") }
        }
        let open: (() -> Void)? = target.map
        { target in
            { [weak self, weak window, weak listPresenter] in
                guard let self, let window, self.window === window else { return }
                self.dismiss()
                listPresenter?.open(target)
            }
        }
        window.rootViewController = UIHostingController(
            rootView: TransferConfirmationToast(message: message, dock: window.dock, displaySettings: displaySettings,
                open: open, undo: reverse,
                onFrame: { [weak window] frame in window?.touchRegion = frame }))
        window.rootViewController?.view.backgroundColor = .clear
        self.window = window
        window.isHidden = false

        UIAccessibility.post(notification: .announcement, argument: message)

        dismissTask = Task
        {
            [weak self, weak window] in
            do
            {
                try await Task.sleep(for: TransferConfirmationToast.duration(hasUndo: reverse != nil) + .milliseconds(400))
            }
            catch
            {
                return
            }

            guard let self, let window, self.window === window else
            {
                return
            }

            self.dismiss()
        }
    }
}


///
/// Restricts Undo-overlay interaction to its notice panel
///
/// @section    Purpose
///     Passes touches outside the retained panel rectangle through to the existing application
///     interface
///
final class TransferUndoOverlay: UIView
{
    var dock: WorkspaceNoticeDock?
    var touchRegion: CGRect = .zero     /* Touch region */


    ///
    /// @fcn        TransferUndoOverlay.hitTest(_:with:)
    /// @brief      Restrict the Undo overlay to its hosted notice panel
    /// @details    Returns a normal child hit only inside the retained panel rectangle; touches
    ///             outside pass through to the existing application window
    ///
    /// @param[in]  point  Touch or drop location in the operation's coordinate space
    /// @param[in]  event  Optional UIKit event accompanying hit testing
    ///
    /// @return     (UIView?) hit-tested notice subview, or nil to pass touches outside the notice
    ///             through
    ///
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView?
    {
        guard touchRegion.contains(point), dock?.edge?.coversButton(point) != true else
        {
            return nil
        }

        return super.hitTest(point, with: event)
    }
}


///
/// Hosts a non-key transfer confirmation window
///
/// @section    Purpose
///     Restricts touches to the actionable notice without intercepting underlying interactions
///
final class TransferConfirmationWindow: UIWindow
{
    var dock: WorkspaceNoticeDock?
    var touchRegion:           CGRect = .zero           /* Touch region */

    ///
    /// @fcn        TransferConfirmationWindow.canBecomeKey
    /// @brief      Check whether TransferConfirmationWindow can become key
    /// @details    Evaluates `false`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    override var canBecomeKey: Bool     /* Become Key availability */
    {
        false
    }


    ///
    /// @fcn        TransferConfirmationWindow.hitTest(_:with:)
    /// @brief      Allow taps only inside an actionable confirmation
    /// @details    Returns nil so underlying application content continues receiving touches
    ///
    /// @param[in]  point  Touch or drop location in the operation's coordinate space
    /// @param[in]  event  Optional UIKit event accompanying hit testing
    ///
    /// @return     (UIView?) nil outside the actionable notice
    ///
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView?
    {
        guard touchRegion.contains(point), dock?.edge?.coversButton(point) != true else
        {
            return nil
        }

        return super.hitTest(point, with: event)
    }
}


///
/// Displays a transient successful-transfer notice
///
/// @section    Purpose
///     Animates the supplied message while respecting Reduce Motion and leaving application content
///     interactive
///
struct TransferConfirmationToast: View
{
    let message: String                                                         /* User-facing status message */
    var dock: WorkspaceNoticeDock? = nil

    ///
    /// @fcn        TransferConfirmationToast.duration(hasUndo:)
    /// @brief      Resolve duration for TransferConfirmationToast
    /// @details    Returns `.seconds(hasUndo ? 6 : 3)`
    ///
    /// @param[in]  hasUndo  Has undo (Bool)
    ///
    /// @return     (Duration) duration
    ///
    static func duration(hasUndo: Bool) -> Duration { .seconds(hasUndo ? 6 : 3) }


    var displaySettings = false
    var open: (() -> Void)? = nil
    var undo: (() -> Void)? = nil
    var onFrame: (CGRect) -> Void = { _ in }

    @State private var visible = false                                          /* Current visibility state   */
    @Environment(\.accessibilityReduceMotion) private var reduceMotion          /* Reduced-motion preference  */

    ///
    /// @fcn        TransferConfirmationToast.body
    /// @brief      Build the transfer confirmation toast interface
    /// @details    Label Undo for the saved operation and preserve the shared toolbar placement
    ///
    /// @return     (some View) transfer confirmation toast content
    ///
    var body: some View         /* Transfer Confirmation Toast layout */
    {
        VStack
        {
            Spacer()
            HStack(spacing: 0)
            {
                if let open
                {
                    Button(action: open) { panel.contentShape(Rectangle()) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(message)
                        .accessibilityHint("Show the moved item in its destination list")
                        .accessibilityIdentifier("transfer.showMovedItem")
                }
                else { panel }
                if let undo
                {
                    Rectangle().fill(.white.opacity(0.4)).frame(width: 1, height: 26)
                    Button(action: undo) {
                        Text("Undo").font(.subheadline.bold()).fixedSize()
                            .padding(.horizontal, 16).frame(minWidth: 44, minHeight: 48)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(displaySettings ? "Undo display changes" : "Undo move")
                    .accessibilityIdentifier(displaySettings ? "settings.undoDisplay" : "transfer.undoMove")
                }
            }
            .padding(.bottom, displaySettings ? 8 : 0)
            .foregroundStyle(.white)
            .frame(maxWidth: 520, alignment: .leading)
            .background(Color(red: 0.18, green: 0.39, blue: 0.29), in: RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                if open != nil || undo != nil { onFrame($0) }
            }
            .opacity(visible ? 1 : 0)
            .offset(y: reduceMotion || visible ? 0 : 8)
            .padding(.horizontal, 20)
        }
        .modifier(WorkspaceNoticePlacement(overlayDock: dock, fallback: 100))
        .allowsHitTesting((open != nil || undo != nil) && visible)
        .task
        {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2))
            {
                visible = true
            }

            do
            {
                try await Task.sleep(for: Self.duration(hasUndo: undo != nil))
            }
            catch
            {
                return
            }

            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3))
            {
                visible = false
                onFrame(.zero)
            }
        }
    }

    ///
    /// @fcn        TransferConfirmationToast.panel
    /// @brief      Present panel in TransferConfirmationToast
    /// @details    Composes `HStack`, `Image` and `Text` for TransferConfirmationToast
    ///
    /// @return     (some View) panel view
    ///
    private var panel: some View
    {
        HStack(alignment: .top, spacing: 12)
        {
            Image(systemName: "checkmark.circle.fill").font(.title3)
            Text(message).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            if open != nil
            {
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").accessibilityHidden(true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}


///
/// Presents the single-action section-move Undo notice
///
/// @section    Purpose
///     Delegates Undo and dismissal, reports its interactive frame, and displays failure without
///     discarding current content
///
struct SectionUndoToast: View
{
    let message: String                         /* User-facing status message */
    var dock: WorkspaceNoticeDock? = nil
    let undo:    ()       -> Bool               /* Restore the prior edit     */
    let close:   ()       -> Void               /* Close callback             */
    let onFrame: (CGRect) -> Void               /* Frame callback             */
    @State private var failed = false           /* Rejected operation result  */

    ///
    /// @fcn        SectionUndoToast.body
    /// @brief      Build the section undo toast interface
    /// @details    Includes “Undo” and “Dismiss move confirmation” in the rendered content
    ///
    /// @return     (some View) section undo toast content
    ///
    var body: some View         /* Section Undo Toast layout */
    {
        VStack
        {
            Spacer()
            VStack(alignment: .leading, spacing: 8)
            {
                Text(failed ? "Couldn't undo this move. Your current content has been retained" : message).font(
                    .subheadline.weight(.medium)
                ).fixedSize(horizontal: false, vertical: true)
                HStack
                {
                    Button("Undo", systemImage: "arrow.uturn.backward")
                    {
                        failed = !undo()
                    }
                    .font(.headline).frame(minHeight: 44)
                    .accessibilityIdentifier("section.move.undo")
                    Spacer()
                    Button(action: close)
                    {
                        Image(systemName: "xmark").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Dismiss move confirmation")
                }
            }
            .foregroundStyle(.white)
            .padding(16)
            .frame(maxWidth: 520, alignment: .leading)
            .background(Color(red: 0.18, green: 0.39, blue: 0.29), in: RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
            .onGeometryChange(for: CGRect.self)
            {
                $0.frame(in: .global)
            }
            action:
            {
                onFrame($0)
            }
            .padding(.horizontal, 20)
        }
        .modifier(WorkspaceNoticePlacement(overlayDock: dock, fallback: 100))
    }
}

///
/// Only the saved identity travels with a notice. Review decisions store the owner and item
/// identity but not the list ID, so resolve their current list when the banner is tapped.
///
/// @section    Purpose
///     Locate an item in its destination after a move
///
struct MovedItemTarget: Equatable
{
    let ownerID: UUID
    let listID: Int?
    let cardID: Int
    let createdAt: Date?

    ///
    /// @fcn        MovedItemTarget.init(ownerID:listID:card:)
    /// @brief      Initialize MovedItemTarget
    /// @details    Sets `ownerID` and `listID` during construction
    ///
    /// @param[in]  ownerID  Owner ID (UUID)
    /// @param[in]  listID   List ID (Int)
    /// @param[in]  card     Card to process
    ///
    /// @return     (MovedItemTarget) Initialized instance
    ///
    init(ownerID: UUID, listID: Int, card: KanbanCard)
    {
        self.ownerID = ownerID
        self.listID = listID
        cardID = card.id
        createdAt = card.createdAt
    }


    ///
    /// @fcn        MovedItemTarget.init(_:)
    /// @brief      Initialize MovedItemTarget
    /// @details    Uses `decision.action`
    ///
    /// @param[in]  decision  Decision (DailyReviewDecision?)
    ///
    /// @return     (MovedItemTarget?) Initialized instance or nil if initialization fails
    ///
    init?(_ decision: DailyReviewDecision?)
    {
        guard let decision else { return nil }
        switch decision.action
        {
        case .table, .queue, .brew, .tomorrow, .date: break
        case .keep, .keepTomorrow, .complete, .archive: return nil
        }
        ownerID = decision.result.ownerID
        listID = nil
        cardID = decision.result.cardID
        createdAt = decision.result.sourceCreatedAt
    }


    ///
    /// @fcn        MovedItemTarget.matches(_:)
    /// @brief      Check whether MovedItemTarget matches
    /// @details    Evaluates `card.id == cardID && card.createdAt == createdAt &&
    ///             !card.isSectionDivider`
    ///
    /// @param[in]  card  Card to process
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func matches(_ card: KanbanCard) -> Bool
    {
        card.id == cardID && card.createdAt == createdAt && !card.isSectionDivider
    }


    ///
    /// @fcn        MovedItemTarget.resolve(in:)
    /// @brief      Resolve for MovedItemTarget
    /// @details    Requires `owners.count == 1` before continuing
    ///
    /// @param[in]  access  Access (PlanningCalendarAccess)
    ///
    /// @return     (WorkspaceListReference?) resolve when available
    ///
    func resolve(in access: PlanningCalendarAccess) -> WorkspaceListReference?
    {
        let weeks = access.document.weeks.filter { $0.id == ownerID }.map(\.collection)
        let owners = weeks + access.library.filter { $0.id == ownerID && $0.isActive }
        guard owners.count == 1 else { return nil }
        let lists = owners[0].lists.filter { !$0.isArchived && $0.cards.contains(where: matches) }
        guard lists.count == 1, let list = lists.first, listID == nil || listID == list.id else { return nil }
        return WorkspaceListReference(ownerID: ownerID, listID: list.id)
    }
}

extension EnvironmentValues
{
    @Entry var movedItemReveal: MovedItemTarget? = nil
}

///
/// A move can originate inside a sheet or a full-screen editor. Present the normal List above that
/// screen without dismissing drafts, and keep its workspace environment live.
///
/// @section    Purpose
///     Bridge the native control and its updates to SwiftUI
///
struct MovedItemListPresenter: UIViewRepresentable
{
    @Environment(\.planningCalendarAccess) private var access
    @Environment(\.cardMovementAccess) private var movement
    @Environment(\.workspaceNoticeDock) private var dock

    ///
    /// Destination for MovedItemListPresenter
    ///
    /// @section    Purpose
    ///     Identify the list to reveal when a move notice is tapped
    ///
    struct Destination: View
    {
        let reference: WorkspaceListReference
        let target: MovedItemTarget
        var access: PlanningCalendarAccess
        var movement: CardMovementAccess

        ///
        /// @fcn        MovedItemListPresenter.Destination.body
        /// @brief      Build the destination interface
        /// @details    Composes `WorkspacePinnedListView` for Destination
        ///
        /// @return     (some View) destination content
        ///
        var body: some View
        {
            WorkspacePinnedListView(reference: reference, returnDestinationTitle: "previous view")
                .environment(\.movedItemReveal, target)
                .environment(\.planningCalendarAccess, access)
                .environment(\.cardMovementAccess, movement)
        }
    }

    ///
    /// Anchor for MovedItemListPresenter
    ///
    /// @section    Purpose
    ///     Connect the move notice to the current presentation window
    ///
    final class Anchor: UIView
    {
        // UIKit can temporarily detach the root view while a full-screen editor is open.
        weak var workspaceWindow: UIWindow?
        var dock: WorkspaceNoticeDock?
        var access: PlanningCalendarAccess?
        var movement = CardMovementAccess()

        ///
        /// @fcn        MovedItemListPresenter.Anchor.didMoveToWindow
        /// @brief      Handle did move to window for Anchor
        /// @details    Uses `super.didMoveToWindow`
        ///
        /// @return     (Void) No return value
        ///
        override func didMoveToWindow()
        {
            super.didMoveToWindow()
            if let window
            {
                workspaceWindow = window
                TransferConfirmationPresenter.shared.listPresenter = self
            }
        }


        ///
        /// @fcn        MovedItemListPresenter.Anchor.open(_:)
        /// @brief      Open for Anchor
        /// @details    Requires a value from `workspaceWindow?.rootViewController` before
        ///             continuing
        ///
        /// @param[in]  target  Target (MovedItemTarget)
        ///
        /// @return     (Void) No return value
        ///
        func open(_ target: MovedItemTarget)
        {
            guard var parent = workspaceWindow?.rootViewController else { return }
            while let next = parent.presentedViewController { parent = next }
            if let transition = parent.transitionCoordinator, parent.isBeingDismissed || parent.isBeingPresented
            {
                if transition.animate(alongsideTransition: nil, completion: { [weak self] _ in
                    Task { @MainActor in self?.open(target) }
                }) { return }
            }
            guard let access, let reference = target.resolve(in: access) else
            {
                DatabaseActivity.shared.report("This item is no longer available in its destination list")
                return
            }
            let destination = Destination(reference: reference, target: target, access: access, movement: movement)
            let controller = UIHostingController(rootView: destination)
            controller.modalPresentationStyle = .fullScreen
            parent.present(controller, animated: true)
        }
    }


    ///
    /// @fcn        MovedItemListPresenter.makeUIView(context:)
    /// @brief      Make the native view for MovedItemListPresenter
    /// @details    Returns `Anchor()`
    ///
    /// @param[in]  context  Context supplied by the caller
    ///
    /// @return     (Anchor) make UI view
    ///
    func makeUIView(context: Context) -> Anchor { Anchor() }


    ///
    /// @fcn        MovedItemListPresenter.updateUIView(_:context:)
    /// @brief      Update the native view for MovedItemListPresenter
    /// @details    Sets `view.access`, `view.movement` and `view.dock` before returning
    ///
    /// @param[in]  view     View (Anchor)
    /// @param[in]  context  Context supplied by the caller
    ///
    /// @return     (Void) No return value
    ///
    func updateUIView(_ view: Anchor, context: Context)
    {
        view.access = access
        view.movement = movement
        view.dock = dock
        guard let access else { return }
        var presented = view.workspaceWindow?.rootViewController?.presentedViewController
        while let controller = presented
        {
            if let host = controller as? UIHostingController<Destination>
            {
                var destination = host.rootView
                destination.access = access
                destination.movement = movement
                host.rootView = destination
            }
            presented = controller.presentedViewController
        }
    }
}
