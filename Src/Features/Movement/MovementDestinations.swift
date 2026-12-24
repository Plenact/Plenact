// -------------------------------------------------------------------------------------------------
// @file       MovementDestinations.swift
// @brief      Owner-qualified Card and section destination controls
// @details    Exposes checked movement capabilities and resolves List or dated destinations
//             independently of the initiating view
//
// -------------------------------------------------------------------------------------------------
import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import UniformTypeIdentifiers


///
/// Card move result
///
/// @section    Purpose
///     Carries the destination identity of a saved move back to the open editor
///
struct CardMoveResult
{
    let card: KanbanCard        /* Persisted destination record   */
    let ownerID: UUID           /* Destination collection or Week */
    let listID: Int             /* Destination List identity      */
    let isSaved: Bool           /* Destination bookmark state     */

    let day: Date?      /* Represented date for a dated List */


    ///
    /// @fcn        CardMoveResult.saveChange(using:_:)
    /// @brief      Save a change against the Card's current destination owner
    /// @details    Save a follow-up change against the destination's current snapshot Resolves the
    ///             current active destination before applying and persisting the supplied mutation
    ///
    /// @param[in]  access  Access supplied to this operation
    /// @param[in]  change  Mutation or stored field change to apply
    ///
    /// @return     (Bool) whether the operation or eligibility check succeeds
    ///
    func saveChange(
        using access: PlanningCalendarAccess,
        _ change:     (inout PersonalCollection, Int, Int) -> Void) -> Bool
    {
        ///
        /// @fcn        CardMoveResult.saveChange.apply(to:)
        /// @brief      Apply the requested change to the matching active destination record
        /// @details    Locates the destination Card by identity and rejects unavailable or stale
        ///             owners
        ///
        /// @param[in,out] collection  Collection supplied to this operation
        ///
        /// @return     (Bool) whether the operation or eligibility check succeeds
        ///
        func apply(to collection: inout PersonalCollection) -> Bool
        {
            guard collection.isActive,
                  let list = collection.lists.firstIndex(where: { $0.id == listID && !$0.isArchived }),
                  let item = collection.lists[list].cards.firstIndex(where:
                    { $0.id == card.id && $0.createdAt == card.createdAt }) else
            {
                return false
            }

            change(&collection, list, item)
            return true
        }


        if var week = access.document.weeks.first(where: { $0.id == ownerID })
        {
            return apply(to: &week.collection) && access.saveWeek(week)
        }

        guard var collection = access.library.first(where: { $0.id == ownerID }),
              apply(to: &collection) else
        {
            return false
        }

        return access.saveLibrary(collection)
    }
}


///
/// Exposes cross-owner Card and section movement operations
///
/// @section    Purpose
///     Carries available destinations and optional checked callbacks for List or dated movement
///     while leaving storage with the workspace owner
///
struct CardMovementAccess
{
    var destinations:      [CardMoveDestination]                                     =                  /* Available operation destinations */
        []
    var move:              ((KanbanCard, UUID?, CardMoveDestination) -> CardMoveResult?)?       =       /* Move callback                    */
        nil
    var moveToDate:        ((KanbanCard, UUID?, Date) -> CardMoveResult?)?                      =       /* Move to date callback            */
        nil
    var moveSection:       ((KanbanCard, UUID?, CardMoveDestination, Bool) -> Bool)? =                  /* Move section callback            */
        nil
    var moveSectionToDate: ((KanbanCard, UUID?, Date, Bool) -> Bool)?                =                  /* Move section to date callback    */
        nil
}


///
/// Defines default movement access in the environment
///
/// @section    Purpose
///     Uses an empty adapter so detached menus have no writable destinations or implicit mutation
///     callbacks
///
struct CardMovementAccessKey: EnvironmentKey
{
    static let defaultValue = CardMovementAccess()      /* Fallback environment value */
}


///
/// Defines the current movement-source owner identity
///
/// @section    Purpose
///     Defaults to nil for contexts whose ownership must be resolved by the enclosing workspace
///     route
///
struct CardMovementSourceKey: EnvironmentKey
{
    static let defaultValue: UUID? = nil        /* Fallback environment value */
}


///
/// Exposes movement callbacks and source provenance
///
/// @section    Purpose
///     Keeps destination capabilities separate from the current owner's identity for Card and
///     section actions
///
extension EnvironmentValues
{
    ///
    /// @fcn        EnvironmentValues.cardMovementAccess
    /// @brief      Resolve card movement access for EnvironmentValues
    /// @details    Uses `CardMovementAccessKey` as the environment key for reading and writing this
    ///             value
    ///
    /// @return     (CardMovementAccess) card movement access
    ///
    var cardMovementAccess: CardMovementAccess          /* Card movement access */
    {
        get
        {
            self[CardMovementAccessKey.self]
        }

        set
        {
            self[CardMovementAccessKey.self] = newValue
        }
    }

    ///
    /// @fcn        EnvironmentValues.cardMovementSource
    /// @brief      Resolve card movement source for EnvironmentValues
    /// @details    Uses `CardMovementSourceKey` as the environment key for reading and writing this
    ///             value
    ///
    /// @return     (UUID?) card movement source when available
    ///
    var cardMovementSource: UUID?       /* Card movement source */
    {
        get
        {
            self[CardMovementSourceKey.self]
        }

        set
        {
            self[CardMovementSourceKey.self] = newValue
        }
    }
}


///
/// Selects a destination for an entire named section
///
/// @section    Purpose
///     Supports List and dated destinations with optional date shifting and reports completion only
///     after the injected move succeeds
///
struct SectionMoveSheet: View
{
    let heading: KanbanCard             /* Section heading text */
    var onMoved: () -> Void =           /* Moved callback       */
    {
    }

    @Environment(\.cardMovementAccess) private var movement             /* Owner-qualified transfer context */
    @Environment(\.cardMovementSource) private var source               /* Source value for this operation  */
    @Environment(\.planningCalendarAccess) private var planning         /* Planning store projection        */
    @Environment(\.dismiss) private var dismiss                         /* Close the current presentation   */
    @State private var chooseDate = false                               /* Choose date                      */
    @State private var date       = Date()                              /* Date used by this operation      */
    @State private var shiftDates = false                               /* Shift dates                      */
    @State private var failed     = false                               /* Rejected operation result        */

    @State private var destination: CardMoveDestination?        /* Destination for the operation */

    ///
    /// @fcn        SectionMoveSheet.destinations
    /// @brief      Resolve destinations for SectionMoveSheet
    /// @details    Requires `ownerID == sourceID` before continuing
    ///
    /// @return     ([CardMoveDestination]) destinations
    ///
    private var destinations: [CardMoveDestination]     /* Available operation destinations */
    {
        movement.destinations.filter
        {
            item in

            let current = planning?.document.weeks.first        /* Current operation snapshot */
            {
                $0.startKey == planning?.document.currentWeekKey
            }?.id
            let ownerID  = item.collectionID ?? current         /* Record owner identifier */
            let sourceID = source ?? current                    /* Source ID               */

            guard ownerID == sourceID else
            {
                return true
            }

            let owner =                         /* Owning collection or Week */
            planning?.document.weeks.first
            {
                $0.id == sourceID
            }?.collection
            ?? planning?.library.first
            {
                $0.id == sourceID
            }

            return owner?.lists.first(where:
                {
                    $0.id == item.listID
                })?.cards.contains(where:
                {
                    $0.id == heading.id && $0.createdAt == heading.createdAt
                }) != true
        }
    }

    ///
    /// @fcn        SectionMoveSheet.destinationDay
    /// @brief      Resolve destination day for SectionMoveSheet
    /// @details    Uses `document.weeks.first` and `PlanningDate.date`
    ///
    /// @return     (Date?) destination day when available
    ///
    private var destinationDay: Date?           /* Destination day */
    {
        guard let destination, let document = planning?.document else
        {
            return nil
        }

        let owner = destination.collectionID ?? document.weeks.first    /* Owning collection or Week */
        {
            $0.startKey == document.currentWeekKey
        }?.id

        return document.weeks.first
        {
            $0.id == owner
        }?.dayListIDs.first
        {
            $0.value == destination.listID
        }
        .flatMap
        {
            PlanningDate.date($0.key, calendar: document.calendar)
        }
    }

    ///
    /// @fcn        SectionMoveSheet.body
    /// @brief      Build the section move sheet interface
    /// @details    Includes “Destination”, “Choose another day” and “List” in the rendered content
    ///
    /// @return     (some View) section move sheet content
    ///
    var body: some View         /* Section Move layout */
    {
        NavigationStack
        {
            Form
            {
                Section
                {
                    Text(
                        "Move “" + (heading.visibleSectionHeading ?? "Section")
                        + "” and everything beneath it up to the next section header")
                }

                Section("Destination")
                {
                    Toggle("Choose another day", isOn: $chooseDate)
                    if chooseDate
                    {
                        PlenactCalendarDateField(title: "Destination day", selection: $date)
                    }
                    else
                    {
                        Picker("List", selection: $destination)
                        {
                            Text("Choose a list").tag(CardMoveDestination?.none)
                            ForEach(["Week", "Calendar", "Plans"], id: \.self)
                            {
                                group in
                                Section(group)
                                {
                                    ForEach(destinations.filter
                                        {
                                            $0.group == group
                                        })
                                    {
                                        item in
                                        Text(item.title).tag(Optional(item))
                                    }
                                }
                            }
                        }
                    }
                }

                if chooseDate || destinationDay != nil
                {
                    Section("Dates")
                    {
                        Toggle("Shift dates to destination day", isOn: $shiftDates)
                        Text(
                            shiftDates
                            ?
                                """
                                Dated items move by the same number of days. Time-only schedules \
                                keep their clock times. From a general list, the earliest dated \
                                item anchors the shift
                                """
                            : "Keep all existing dates and times"
                        )
                        .font(.footnote).foregroundStyle(.secondary)
                    }
                }

                Section
                {
                    Text(
                        """
                        An Undo action remains available after moving, including when you navigate \
                        to another view
                        """
                    )
                    .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Move section")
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
                    Button("Move")
                    {
                        let succeeded: Bool     /* Successful operation result */

                        if chooseDate
                        {
                            succeeded = movement.moveSectionToDate?(heading, source, date, shiftDates) == true
                        }
                        else if let destination
                        {
                            succeeded =
                            movement.moveSection?(heading, source, destination, shiftDates && destinationDay != nil)
                            == true
                        }
                        else
                        {
                            return
                        }

                        if succeeded
                        {
                            dismiss();
                            onMoved()
                        }
                        else
                        {
                            failed = true
                        }
                    } .disabled(!chooseDate && destination == nil)
                }
            }
            .alert("Section couldn't be moved", isPresented: $failed)
            {
                Button("OK", role: .cancel)
                {
                }
            }
            message:
            {
                Text("Your content has been retained. Check the destination and try again")
            }
        }
    }
}


///
/// Presents owner-qualified movement destinations for a Card
///
/// @section    Purpose
///     Offers List, dated, and section routes through injected access and delegates successful
///     navigation cleanup to the caller
///
struct CardDestinationMenu: View
{
    let card:    KanbanCard             /* Card under consideration */
    var onMoved: () -> Void =           /* Moved callback           */
    {
    }

    var onCardMoved: ((CardMoveResult) -> Void)? = nil          /* Follow the saved move in an open editor    */
    var sourceOverride: UUID? = nil                             /* Owner after an earlier move in this editor */
    var sourceListID: Int? = nil                                /* Exact current List after an earlier move   */

    var beforeMove: (() -> Bool)? = nil
    var menuTitle: String? = nil
    var locationTitle: String?          = nil           /* Location title          */
    var usesPrimaryLocationColor = false                /* High-contrast Note navigation label */
    @State private var showsSectionMove = false         /* Section Move visibility */
    @State private var showsDatePicker  = false         /* Date Picker visibility  */
    @State private var selectedMoveDate = Date()        /* Selected move date      */

    @Environment(\.planningCalendarAccess) private var calendarAccess           /* Current Week owner              */
    @Environment(\.cardMovementAccess) private var access                       /* Scoped workspace operations     */
    @Environment(\.cardMovementSource) private var source                       /* Source value for this operation */

    ///
    /// @fcn        CardDestinationMenu.destinations
    /// @brief      Resolve destinations for CardDestinationMenu
    /// @details    Returns `access.destinations`
    ///
    /// @return     ([CardMoveDestination]) destinations
    ///
    private var destinations: [CardMoveDestination]     /* Available operation destinations */
    {
        access.destinations
    }

    ///
    /// @fcn        CardDestinationMenu.currentSource
    /// @brief      Resolve current source for CardDestinationMenu
    /// @details    Returns `sourceOverride ?? source`
    ///
    /// @return     (UUID?) current source when available
    ///
    private var currentSource: UUID?
    {
        sourceOverride ?? source
    }

    ///
    /// @fcn        CardDestinationMenu.isCurrentDestination(_:)
    /// @brief      Check whether a movement destination already owns the open Card
    /// @details    Compares the requested destination against the Card’s current owner and List
    ///
    /// @param[in]  destination  Destination supplied to this operation
    ///
    /// @return     (Bool) whether the operation or eligibility check succeeds
    ///
    private func isCurrentDestination(_ destination: CardMoveDestination) -> Bool
    {
        let currentWeek = calendarAccess?.document.weeks.first
        {
            $0.startKey == calendarAccess?.document.currentWeekKey
        }?.id

        guard (destination.collectionID ?? currentWeek) == (currentSource ?? currentWeek) else
        {
            return false
        }

        if let sourceListID
        {
            return destination.listID == sourceListID
        }

        return (destination.columnTitle ?? destination.title) == card.listTitle
    }


    ///
    /// @fcn        CardDestinationMenu.completeMove(_:)
    /// @brief      Report a completed Card move or dismiss the original presentation
    /// @details    Passes the destination result to the follow callback or closes the source
    ///             presentation
    ///
    /// @param[in]  result  Result supplied to this operation
    ///
    /// @return     (Void) no return value
    ///
    private func completeMove(_ result: CardMoveResult)
    {
        if let onCardMoved
        {
            onCardMoved(result)
        }
        else
        {
            onMoved()
        }
    }


    ///
    /// @fcn        CardDestinationMenu.body
    /// @brief      Build the card destination menu interface
    /// @details    Includes “Move section to…”, “Choose a date…” and “Move to a day” in the
    ///             rendered content
    ///
    /// @return     (some View) card destination menu content
    ///
    var body: some View         /* Card Destination Menu layout */
    {
        if card.isSectionHeader, access.moveSection != nil
        {
            Button
            {
                showsSectionMove = true
            }
            label:
            {
                if let locationTitle
                {
                    SlideableHeaderText(text: locationTitle).font(.caption)
                        .foregroundStyle(usesPrimaryLocationColor
                            ? Color.primary.opacity(0.8) : Color.secondary).italic()
                }
                else
                {
                    Label("Move section to…", systemImage: "arrowshape.turn.up.right")
                }
            }
            .sheet(isPresented: $showsSectionMove)
            {
                SectionMoveSheet(heading: card, onMoved: onMoved)
            }
        }
        else if access.move != nil
        {
            Menu
            {
                ForEach(["Week", "Calendar", "Plans"], id: \.self)
                {
                    group in
                    Menu(group)
                    {
                        ForEach(destinations.filter
                            {
                                $0.group == group
                            })
                        {
                            destination in
                            Button
                            {
                                guard beforeMove?() != false else { return }
                                if let result = access.move?(card, currentSource, destination)
                                { completeMove(result) }
                            } label: {
                                if group == "Plans"
                                {
                                    let icon = KanbanList.defaultHeaderIcon(for: destination.title)
                                    Label(destination.title, systemImage: icon?.rawValue ?? "list.bullet")
                                }
                                else
                                {
                                    Text(destination.title)
                                }
                            }
                            .disabled(isCurrentDestination(destination))
                        }
                    }
                    .disabled(!destinations.contains
                        {
                            $0.group == group
                        })
                }

                if access.moveToDate != nil
                {
                    Button("Choose a date…", systemImage: "calendar")
                    {
                        showsDatePicker = true
                    }
                }
            }
            label:
            {
                if let locationTitle
                {
                    SlideableHeaderText(text: locationTitle).font(.caption)
                        .foregroundStyle(usesPrimaryLocationColor
                            ? Color.primary.opacity(0.8) : Color.secondary).italic()
                }
                else
                {
                    Label(menuTitle ?? "Move \(card.displayFormat.title.lowercased())", systemImage:
                        "arrowshape.turn.up.right"
                    )
                }
            }
            .sheet(isPresented: $showsDatePicker)
            {
                NavigationStack
                {
                    PlenactCalendarSelectionPanel(title: "Move to a day", selection: $selectedMoveDate)
                    .navigationTitle("Move to a day")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar
                    {
                        ToolbarItem(placement: .cancellationAction)
                        {
                            Button("Cancel")
                            {
                                showsDatePicker = false
                            }
                        }

                        ToolbarItem(placement: .confirmationAction)
                        {
                            Button("Move")
                            {
                                guard beforeMove?() != false else { return }
                                if let result = access.moveToDate?(card, currentSource, selectedMoveDate)
                                {
                                    showsDatePicker = false;

                                    completeMove(result)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
