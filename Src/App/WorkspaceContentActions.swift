// -------------------------------------------------------------------------------------------------
// @file       WorkspaceContentActions.swift
// @brief      Workspace content creation and restoration actions
// @details    Restores Boards, targets canonical Cards, and creates content through the existing
//             owner and recovery boundaries
//
// -------------------------------------------------------------------------------------------------
import AVFoundation
import PhotosUI
import Speech
import SwiftUI


///
/// AppRootView behavior grouped separately from stored view state
///
/// @section    Purpose
///     Keep owner-scoped operations with the existing view while retaining its state and lifecycle
///
extension AppRootView
{
    ///
    /// @fcn        AppRootView.restoreBoard(_:)
    /// @brief      Reactivate an archived board under a unique title
    /// @details    Computes the restored collection snapshot and saves it before updating the UI;
    ///             archived Week copies remain separate from the current Week workspace
    ///
    /// @param[in]  id  Archived collection identity
    ///
    /// @return     (Void) updates collections after successful persistence
    ///
    /// @post       Missing/nonarchived IDs do nothing; save failures leave state unchanged and show
    ///             an error
    ///
    func restoreBoard(_ id: UUID)
    {
        guard
        let index = collections.firstIndex(where:
            {                                           /* Position of the archived Board to restore */
                $0.id == id && $0.isArchived == true
            })
        else
        {
            return
        }


        var updated = collections       /* Directory snapshot carrying the restored Board */

        updated[index].restore(existingTitles: ["Week Board"] + collections.filter
            {
                $0.id != id
            } .map(\.title))
        do
        {
            try PersonalCollectionStore.saveChecked(updated)

            collections = updated
        }
        catch
        {
            DatabaseActivity.shared.report(
                "Could not restore the board: \(error.localizedDescription)"
            )
        }
    }


    ///
    /// @fcn        AppRootView.openBoardCard(listID:cardID:)
    /// @brief      Request a list and card detail destination in Week
    /// @details    Remembers the list and supplies stable targets for ContentView to validate and
    ///             open
    ///
    /// @param[in]  listID  Containing Week list identity
    /// @param[in]  cardID  Card identity to open within the list
    ///
    /// @return     (Void) selects Week and updates both navigation targets
    ///
    /// @post       No card or list content is modified
    ///
    func openBoardCard(listID: Int, cardID: Int)
    {
        displayedPlanningWeek = nil

        rememberLastViewedList(listID)

        boardTargetCardID = cardID
        boardTargetListID = listID
        selectedDestination = .board
    }


    ///
    /// @fcn        AppRootView.rememberLastViewedList(_:)
    /// @brief      Persist an existing Week list as the last-viewed destination
    /// @details    Avoids redundant preference writes and ignores IDs absent from the complete
    ///             snapshot
    ///
    /// @param[in]  listID  List identity reported by navigation or the Board viewport
    ///
    /// @return     (Void) updates the last-viewed preference when necessary
    ///
    /// @post       Board content and current navigation remain unchanged
    ///
    func rememberLastViewedList(_ listID: Int)
    {
        guard
        lists.contains(where:
            {
                $0.id == listID
            }), LastViewedListStore.load() != listID
        else
        {
            return
        }


        LastViewedListStore.save(listID)
    }


    ///
    /// @fcn        AppRootView.toggleCardCompletion(in:cardID:)
    /// @brief      Toggle completion of a card in the shared Week snapshot
    /// @details    Locates list and active-card indices by ID; root state observation handles
    ///             persistence
    ///
    /// @param[in]  listID  Containing list identity
    /// @param[in]  cardID  Active card identity
    ///
    /// @return     (Void) flips the title-completion flag
    ///
    /// @post       Missing list/card identities leave state unchanged
    ///
    func toggleCardCompletion(in listID: Int, cardID: Int)
    {
        guard
        let listIndex = lists.firstIndex(where:
            {                                   /* Position of the card's containing Week list */
                $0.id == listID
            }),
        let cardIndex = lists[listIndex].cards.firstIndex(where:
            {
                $0.id == cardID
            })
        else
        {               /* Position of the requested Week card */
            return
        }


        guard !lists[listIndex].cards[cardIndex].isEditingLocked else
        {
            return
        }

        lists[listIndex].cards[cardIndex].isTitleChecked.toggle()
    }


    ///
    /// @fcn        AppRootView.addWeekList
    /// @brief      Append a uniquely identified blank Week list and reveal it
    /// @details    Reserves IDs across active and archived lists and chooses an unused
    ///             case-insensitive New List title, adding a numeric suffix when necessary
    ///
    /// @return     (Void) appends the list and selects Week with a pending list target
    ///
    /// @post       Existing list/card contents remain unchanged; root observation saves the new
    ///             snapshot
    ///
    func addWeekList()
    {
        let nextListID     = (lists.map(\.id).max() ?? -1) + 1          /* Board-wide next list ID    */
        let existingTitles = Set(lists.map                              /* Existing titles            */
            {
                $0.title.lowercased()
            })                          /* Existing normalized titles */
        var title  = "New List"                                         /* First candidate list title */
        var suffix = 2                                                  /* Duplicate-title suffix     */

        while existingTitles.contains(title.lowercased())
        {
            title = "New List \(suffix)"
            suffix += 1
        }


        lists.append(KanbanList(id: nextListID, title: title, cards: []))

        displayedPlanningWeek = nil
        boardTargetListID = nextListID
        selectedDestination = .board
    }


    ///
    /// @fcn        AppRootView.addCard(to:title:description:subtitle:presentation:actions:attachments:schedule:checkedSave:origin:location:locationOptions:iconAppearance:metadata:)
    /// @brief      Create full capture content in the active Week List
    /// @details    Builds destination-local items with the submitted presentation, writing,
    ///             actions, attachments, and schedule. Explicit checked saves, media, or scheduling
    ///             persist calendar and Board snapshots through a recovery transaction before
    ///             publication; failure returns false and retains the draft
    ///
    /// @param[in]  listID           Existing destination list identity
    /// @param[in]  title            Card title supplied by the composer or quick capture
    /// @param[in]  description      Optional supporting text; empty text becomes nil
    /// @param[in]  subtitle         Supporting preview subtitle supplied by the creation draft
    /// @param[in]  presentation     Card or Note presentation requested for the new item
    /// @param[in]  actions          Optional checklist action titles supplied by the capture mode
    /// @param[in]  attachments      Retained media attachment records committed for the new item
    /// @param[in]  schedule         Optional validated start and stop values applied during
    ///                              creation
    /// @param[in]  checkedSave      Whether creation must complete checked persistence before
    ///                              publishing the result
    /// @param[in]  origin           Origin (CardHistoryOrigin)
    /// @param[in]  location         Optional active map location; nil keeps the item unlocated
    /// @param[in]  locationOptions  Optional saved alternatives for the selected location
    /// @param[in]  iconAppearance   Optional explicit icon choice; other appearance stays inherited
    /// @param[in]  metadata         Metadata (CardMetadata?)
    ///
    /// @return     (Bool) true when valid content was accepted and published; false for an
    ///             unavailable destination or failed checked save
    ///
    @discardableResult
    func addCard(
        to listID:    Int,
        title:        String,
        description:  String,
        subtitle:     String,
        presentation: ItemPresentation?     = nil,
        actions:      [String]?             = nil,
        attachments:  [KanbanAttachment]    = [],
        schedule:     QuickCaptureSchedule? = nil,
        checkedSave:  Bool                  = true,
        origin:       CardHistoryOrigin     = .createdHere,
        location: String? = nil,
        locationOptions: [String] = [],
        iconAppearance: ItemAppearance? = nil,
        metadata: CardMetadata? = nil
    ) -> Bool
    {
        guard
        let listIndex = lists.firstIndex(where:
            {                                   /* Destination list index */
                $0.id == listID
            })
        else
        {
            return false
        }


        let nextCardID = KanbanList.reservedCardMaximum(lists) + 1                 /* Board-wide next card ID       */
        var updatedList = lists[listIndex]      /* Mutable destination-list copy */

        var created = updatedList.makeItems(    /* Newly created value */
            startingAt: nextCardID, titles: title, description: description.isEmpty ? nil : description,
            subtitle: subtitle, presentation: presentation, actions: actions, origin: origin
        )

        guard !created.isEmpty, schedule?.isValid() != false else
        {
            return false
        }

        for index in created.indices
        {
            schedule?.apply(to: &created[index])
            CardLocationChoices.apply(active: location, alternatives: locationOptions,
                to: &created[index])
            CreationIconSelection.apply(iconAppearance, to: &created[index])
            created[index].metadata = metadata?.forCapture()
        }

        if !attachments.isEmpty
        {
            created[0].attachments = attachments;

            created[0].coverAttachmentID = attachments.first(where:
                {
                    $0.kind == .photo
                })?.id
        }

        updatedList.cards.append(contentsOf: created)
        if let first = created.first
        {
            DaySections.reveal(first.id, in: &updatedList.cards)
        }

        var updatedLists = lists        /* Updated lists */

        updatedLists[listIndex] = updatedList

        if checkedSave || !attachments.isEmpty || schedule != nil
        {
            guard var document = calendarDocument,
            let weekIndex = document.weeks.firstIndex(where:
                {
                    $0.startKey == document.currentWeekKey
                })
            else
            {
                return false
            }

            document.weeks[weekIndex].collection.lists = updatedLists

            do
            {
                try DailyReviewTransaction.perform
                {
                    try PlanningCalendarStore.save(document)
                    try KanbanBoardPersistence.saveListsChecked(updatedLists)
                }

                calendarDocument = document
            }
            catch
            {
                if UserDefaults.standard.object(forKey: DailyReviewTransaction.key) != nil
                {
                    workspaceRecoveryError =
                        "The capture could not be saved. Retry recovery before continuing"
                }

                return false
            }
        }

        lists = updatedLists
        ActivityRecentStore.rememberCreated(created, ownerID: calendarDocument?.weeks.first {
            $0.startKey == calendarDocument?.currentWeekKey
        }?.id)

        if let card = created.last
        {
            // Composer dismissal owns keyboard focus. A global resign here re-enters Today during save.
            CreatedContentReveal.shared.request(listID: listID, card: card)
            openBoardList(listID)
        }

        return true
    }
}


/// @section Purpose
///     Resolve Week toolbar date context and save a draft into its chosen destination
extension AppRootView
{
    ///
    /// @fcn        AppRootView.centerNewWeek
    /// @brief      Resolve center new week for AppRootView
    /// @details    Uses `calendarDocument?.weeks.first`
    ///
    /// @return     (DatedPlanningWeek?) center new week when available
    ///
    var centerNewWeek: DatedPlanningWeek?
    {
        calendarDocument?.weeks.first(where: { $0.id == centerNewWeekID })
    }

    ///
    /// @fcn        AppRootView.centerNewDay(_:)
    /// @brief      Resolve the selected List's date within the toolbar creation Week
    /// @details    Uses `week.dayListIDs.first` and `PlanningDate.date`
    ///
    /// @param[in]  listID  Owner-local List identifier
    ///
    /// @return     (Date?) Focused List date, or nil when the creation Week has no matching day
    ///
    func centerNewDay(_ listID: Int) -> Date?
    {
        guard let week = centerNewWeek,
              let key = week.dayListIDs.first(where: { $0.value == listID })?.key else { return nil }
        return PlanningDate.date(key, calendar: calendarDocument?.calendar ?? .current)
    }


    ///
    /// @fcn        AppRootView.saveToolbarCapture(_:destinationDay:)
    /// @brief      Save a toolbar draft to its chosen Week and reveal the saved List only after
    ///             acceptance
    /// @details    Requires `savePlanningWeek(result.week)` before continuing
    ///
    /// @param[in]  capture         Complete unsaved Card or Note submission
    /// @param[in]  destinationDay  Destination day (Date?)
    ///
    /// @return     (Bool) True only after creation is saved and its destination revealed
    ///
    func saveToolbarCapture(_ capture: QuickCaptureSubmission, destinationDay: Date?) -> Bool
    {
        if destinationDay == nil && centerNewWeekID == nil
        {
            return addCard(to: capture.listID, title: capture.title, description: capture.body,
                subtitle: capture.subtitle, presentation: capture.presentation, actions: capture.actions,
                attachments: capture.attachments, schedule: capture.schedule,
                checkedSave: true, origin: capture.origin,
                location: capture.location, locationOptions: capture.locationOptions,
                iconAppearance: capture.iconAppearance, metadata: capture.metadata)
        }
        guard let document = calendarDocument,
              let source = centerNewWeek ?? (centerNewWeekID == nil
                ? document.weeks.first { $0.startKey == document.currentWeekKey } : nil)
        else { return false }
        do
        {
            let result = try WeekToolbarCaptureCreation.make(capture, source: source,
                selectedDay: destinationDay, document: document)
            guard savePlanningWeek(result.week) else { return false }
            ActivityRecentStore.rememberCreated(result.createdCards, ownerID: result.week.id)
            displayedPlanningWeek = result.week.startKey == document.currentWeekKey ? nil : result.week
            displayedPlanningListID = result.listID
            boardTargetListID = result.week.startKey == document.currentWeekKey ? result.listID : nil
            boardTargetCardID = nil
            weekRootRequest += 1
            selectedDestination = .board
            if let card = result.week.collection.lists.first(where: { $0.id == result.listID })?
                .cards.last
            {
                CreatedContentReveal.shared.request(listID: result.listID, card: card)
            }
            return true
        }
        catch
        {
            DatabaseActivity.shared.report("Could not create this item. Your draft remains open")
            return false
        }
    }
}

/// @section Purpose
///     Create and edit a new Note through its exact live Week or personal owner
extension AppRootView
{
    ///
    /// @fcn        AppRootView.saveNewNoteOwner(_:)
    /// @brief      Save personal-owner content before publishing it to the workspace
    /// @details    Uses `collections.firstIndex`, `PersonalCollectionStore.saveChecked` and
    ///             `DatabaseActivity.shared.report`
    ///
    /// @param[in]  owner  Owner (PersonalCollection)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private func saveNewNoteOwner(_ owner: PersonalCollection) -> Bool
    {
        guard let index = collections.firstIndex(where: { $0.id == owner.id }) else { return false }
        var snapshot = collections
        snapshot[index] = owner
        do
        {
            try PersonalCollectionStore.saveChecked(snapshot)
            collections = snapshot
            return true
        }
        catch
        {
            DatabaseActivity.shared.report("Could not save this Note. Your editor remains open")
            return false
        }
    }


    ///
    /// @fcn        AppRootView.makeNewNoteSession(ownerID:listID:title:body:subtitle:)
    /// @brief      Persist one new blank Note, allocating its identity inside the intended owner
    /// @details    Requires a value from `personal ?? week?.collection` before continuing
    ///
    /// @param[in]  ownerID   Owner ID (UUID?)
    /// @param[in]  listID    List ID (Int?)
    /// @param[in]  title     Text to display as the title
    /// @param[in]  body      Body (String)
    /// @param[in]  subtitle  Subtitle (String)
    ///
    /// @return     (NewNoteSession?) make new note session when available
    ///
    func makeNewNoteSession(ownerID: UUID?, listID: Int?, title: String,
                            body: String, subtitle: String) -> NewNoteSession?
    {
        let week = ownerID.flatMap { id in
            calendarDocument?.weeks.first { $0.id == id || $0.collection.id == id }
        } ?? (ownerID == nil ? calendarDocument?.weeks.first {
            $0.startKey == calendarDocument?.currentWeekKey
        } : nil)
        let personal = ownerID.flatMap { id in collections.first { $0.id == id && $0.isActive } }
        guard var owner = personal ?? week?.collection else { return nil }
        let destinationID = listID ?? (personal?.kind == .list
            ? owner.lists.first(where: { !$0.isArchived })?.id
            : TodayListSelection.currentDayList(in: owner.lists, date: .now,
                calendar: calendarDocument?.calendar ?? .current)?.id)
        guard let destinationID, let index = owner.lists.firstIndex(where: {
            !$0.isArchived && $0.id == destinationID
        }) else { return nil }
        let maximum = KanbanList.reservedCardMaximum(owner.lists)
        guard maximum < Int.max else { return nil }
        let writing = NoteCreationText.split(title, existingBody: body)
        var card = KanbanCard(id: maximum + 1, word: writing?.title ?? title, listTitle: owner.lists[index].title,
                              checklists: [], descriptionOverride: writing?.body ?? body, subtitleOverride: subtitle,
                              presentation: .note, createdAt: .now)
        NewCardAppearanceDefaults.apply(to: &card, preferences: PlanPreferencesStore.load(),
                                        origin: .createdHere)
        card = ChecklistCountCreationDefaults.card(card,
            parent: owner.lists[index].appearance?.showsChecklistCompletedCount ?? true)
        owner.lists[index].cards.append(card)
        let identity = week?.id ?? owner.id
        if var week
        {
            week.collection = owner
            guard savePlanningWeek(week) else { return nil }
        }
        else if !saveNewNoteOwner(owner) { return nil }
        ActivityRecentStore.rememberCreated([card], ownerID: identity)
        let bookmarks = Binding<Set<Int>>(get: {
            collections.first { $0.id == identity }?.savedCardIDs
                ?? calendarDocument?.weeks.first { $0.id == identity }?.collection.savedCardIDs ?? []
        }, set: { selected in
            if var week = calendarDocument?.weeks.first(where: { $0.id == identity })
            {
                week.collection.savedCardIDs = selected
                _ = savePlanningWeek(week)
            }
            else if var owner = collections.first(where: { $0.id == identity })
            {
                owner.savedCardIDs = selected
                _ = saveNewNoteOwner(owner)
            }
        })
        let initialDay = week?.dayListIDs.first { $0.value == destinationID }.flatMap {
            PlanningDate.date($0.key, calendar: calendarDocument?.calendar ?? .current)
        }
        return NewNoteSession(ownerID: identity, card: card, savedIDs: bookmarks, initialDay: initialDay)
        {
            edited, destination, deleting in
            saveNewNote(edited, ownerID: destination, deleting: deleting)
        }
    }


    ///
    /// @fcn        AppRootView.saveNewNote(_:ownerID:deleting:)
    /// @brief      Update or remove only the confirmed new identity in the latest owner snapshot
    /// @details    Uses `calendarDocument?.weeks.first`, `collections.first` and
    ///             `owner.lists.firstIndex`
    ///
    /// @param[in]  card      Card to process
    /// @param[in]  ownerID   Owner ID (UUID)
    /// @param[in]  deleting  Deleting (Bool)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private func saveNewNote(_ card: KanbanCard, ownerID: UUID, deleting: Bool) -> Bool
    {
        var week = calendarDocument?.weeks.first { $0.id == ownerID }
        guard var owner = week?.collection ?? collections.first(where: { $0.id == ownerID }),
              owner.isActive,
              let list = owner.lists.firstIndex(where: {
                  !$0.isArchived && $0.cards.contains { $0.id == card.id && $0.createdAt == card.createdAt }
              }), let item = owner.lists[list].cards.firstIndex(where: { $0.id == card.id })
        else
        {
            DatabaseActivity.shared.report("This Note is no longer available in its original list")
            return false
        }
        if deleting
        {
            owner.lists[list].cards.remove(at: item)
            owner.savedCardIDs.remove(card.id)
        }
        else { owner.lists[list].cards[item] = card }
        let saved: Bool
        if week != nil
        {
            week!.collection = owner
            saved = savePlanningWeek(week!)
        }
        else { saved = saveNewNoteOwner(owner) }
        if saved && deleting
        {
            ActivityRecentStore.forget(LibraryRecentItem(collectionID: ownerID, cardID: card.id))
        }
        return saved
    }
}
