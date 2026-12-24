// -------------------------------------------------------------------------------------------------
// @file       PlanReminderRouting.swift
// @brief      Open or complete the exact saved owner without interrupting an existing editor
// @details    Resolves a reminder destination and presents its item from the workspace root
//
// -------------------------------------------------------------------------------------------------
import SwiftUI

extension AppRootView
{
    ///
    /// @fcn        AppRootView.processPendingPlanReminder
    /// @brief      Handle process pending plan reminder for AppRootView
    /// @details    Uses `planItemReminders.pending`, `Task.sleep` and
    ///             `access.searchableItems.first`
    ///
    /// @return     (Void) No return value
    ///
    @MainActor
    func processPendingPlanReminder() async
    {
        while !Task.isCancelled, let response = planItemReminders.pending
        {
            guard canOpenPlanReminder else
            {
                do { try await Task.sleep(for: .milliseconds(300)) }
                catch { return }
                continue
            }
            guard let access = planningCalendarAccess,
                  let item = access.searchableItems.first(where: { response.target.matches($0) }) else
            {
                planItemReminders.pending = nil
                DatabaseActivity.shared.report("This Plan item was moved, archived, or removed. Open your Plan to find its current location")
                return
            }
            planItemReminders.pending = nil
            if item.card.closedWithoutCompletion { return }
            if item.card.isInactive
            {
                DatabaseActivity.shared.report("This item is inactive. Activate it from its Card or Note to receive reminders")
                return
            }
            if response.completes && (item.card.planReminder?.recurrence?.frequency ?? .once) == .once
            {
                guard !item.card.isEditingLocked else
                {
                    DatabaseActivity.shared.report("This item is locked. Open it and unlock editing before marking it complete")
                    return
                }
                if !item.card.isTitleChecked
                {
                    guard completeReminderItem(item, access: access) else
                    {
                        DatabaseActivity.shared.report("Could not mark this item complete. Your saved Plan has been retained")
                        return
                    }
                }
            }
            else
            {
                reminderOpenedItem = item
            }
            await planItemReminders.refresh()
            return
        }
    }


    ///
    /// @fcn        AppRootView.completeReminderItem(_:access:)
    /// @brief      Check the complete reminder item condition for AppRootView
    /// @details    Uses `access.document.weeks.first`, `week.collection.lists.firstIndex` and
    ///             `access.saveWeek`
    ///
    /// @param[in]  item    Item (PlanningSearchResult)
    /// @param[in]  access  Access (PlanningCalendarAccess)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    @MainActor
    private func completeReminderItem(_ item: PlanningSearchResult, access: PlanningCalendarAccess) -> Bool
    {
        if var week = access.resolveWeek?(item.collectionID)
            ?? access.document.weeks.first(where: { $0.id == item.collectionID })
        {
            guard let list = week.collection.lists.firstIndex(where: { $0.id == item.listID }),
                  let card = week.collection.lists[list].cards.firstIndex(where: {
                      $0.id == item.card.id && $0.createdAt == item.card.createdAt
                  }) else { return false }
            week.collection.lists[list].cards[card].isTitleChecked = true
            return access.saveWeek(week)
        }
        if var owner = access.library.first(where: { $0.id == item.collectionID && $0.isActive })
        {
            guard let list = owner.lists.firstIndex(where: { $0.id == item.listID }),
                  let card = owner.lists[list].cards.firstIndex(where: {
                      $0.id == item.card.id && $0.createdAt == item.card.createdAt
                  }) else { return false }
            owner.lists[list].cards[card].isTitleChecked = true
            return access.saveLibrary(owner)
        }
        return false
    }
}

///
/// Plan reminder destination
///
/// @section    Purpose
///     Locate the planning item referenced by a reminder
///
struct PlanReminderDestination: View
{
    let item: PlanningSearchResult
    let onDone: () -> Void
    @Environment(\.planningCalendarAccess) private var access

    ///
    /// @fcn        PlanReminderDestination.body
    /// @brief      Build the plan reminder destination interface
    /// @details    Includes “Back to my Plan” in the rendered content
    ///
    /// @return     (some View) plan reminder destination content
    ///
    var body: some View
    {
        Group
        {
            if let week = access?.document.weeks.first(where: { $0.id == item.collectionID })
            {
                PlanningCalendarWeekView(week: week, initialDayID: item.listID,
                    initialCardID: item.card.id, onLeaveForHome: onDone)
            }
            else if let owner = access?.library.first(where: { $0.id == item.collectionID && $0.isActive })
            {
                PlanningSearchLibraryView(collection: owner, initialListID: item.listID,
                    initialCardID: item.card.id, onLeaveForHome: onDone)
            }
            else
            {
                VStack(spacing: 20)
                {
                    ContentUnavailableView("Item unavailable", systemImage: "bell.slash")
                    Button("Back to my Plan", action: onDone)
                }
            }
        }
    }
}


///
/// Bound reminder presentation and lifecycle modifiers outside the root's large view expression
///
/// @section    Purpose
///     Present a reminder target through the workspace navigation
///
struct PlanReminderRootPresentation: ViewModifier
{
    @Binding var openedItem: PlanningSearchResult?
    let generation: UUID
    let access: () -> PlanningCalendarAccess?
    let onPending: () async -> Void
    @ObservedObject private var reminders = PlanReminderNotifications.shared

    ///
    /// @fcn        PlanReminderRootPresentation.body(content:)
    /// @brief      Apply the plan reminder root presentation modifier
    /// @details    Composes `PlanReminderDestination` for PlanReminderRootPresentation
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) plan reminder root presentation content
    ///
    func body(content: Content) -> some View
    {
        content
            .task(id: reminders.pending?.id) { await onPending() }
            .onChange(of: generation) { _, _ in reminders.requestRefresh() }
            .fullScreenCover(item: $openedItem)
            { item in
                PlanReminderDestination(item: item) { openedItem = nil }
                    .environment(\.planningCalendarAccess, access())
            }
    }
}
