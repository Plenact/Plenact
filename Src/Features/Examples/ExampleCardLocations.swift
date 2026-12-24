// -------------------------------------------------------------------------------------------------
// @file       ExampleCardLocations.swift
// @brief      Oshkosh locations for bundled Gym and Work Cards
// @details    Adds verified example destinations to new routines and performs a one-time, backed-up
//             fill of empty locations in existing editable Cards. Custom and archived content is
//             retained
//
// -------------------------------------------------------------------------------------------------
import Foundation


///
/// Shares example destinations and a guarded one-time location update
///
/// @section    Purpose
///     Demonstrates Card locations using the requested Oshkosh places, without changing future
///     manually created Cards. A migration marker prevents removed locations from being restored
///
enum ExampleCardLocations
{
    static let starbucks = "Starbucks, 240 W Murdock Ave, Oshkosh, WI 54901"
    static let morningLocationOptions = [starbucks,
        "Dunkin Donuts, 1650 Oshkosh Ave, Oshkosh, WI 54902",
        "Home, 754 Mt Vernon St, Oshkosh, WI 54901"]
    static let morningFocusTitle = "Pow-wow"

    static let gym                    =                                                 /* Workout Card fixture */
        "Planet Fitness, 1971 S Koeller St, Oshkosh, WI 54902"
    static let work                   =                                                 /* Work display text    */
        "Mercury Marine Plant 33, 505 Marion Road, Oshkosh, WI 54901"
    static let migrationKey           =                                                 /* Migration key        */
        "Plenact.ExampleCardLocations.Applied.v4"
    static let backupKey              = "Plenact.ExampleCardLocations.Backup.v4"        /* Backup key           */
    private static let boardKey       = "Plenact.Board.v1"                              /* Board key            */
    private static let collectionsKey = "Plenact.PersonalCollections.v1"                /* Collections key      */

    ///
    /// Retains the complete workspace values published after a successful location update
    ///
    /// @section    Purpose
    ///     Separates preparing and saving a migration from replacing the live workspace state
    ///
    struct Snapshot
    {
        let lists:       [KanbanList]                   /* Ordered List records          */
        let calendar:    PlanningCalendarDocument       /* Date calculation calendar     */
        let collections: [PersonalCollection]           /* Retained personal collections */
    }



    ///
    /// @fcn        ExampleCardLocations.location(for:)
    /// @brief      Resolve the verified destination for an exact Gym or Work title
    /// @details    Ignores case and accidental outer whitespace without matching unrelated titles
    ///             such as Work on a home project or Gym research
    ///
    /// @param[in]  title  Existing or bundled Card title
    ///
    /// @return     (String?) requested example location, or nil for other titles
    ///
    static func location(for title: String) -> String?
    {
        switch title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        {
        case "morning starbucks pow-wow":
            return starbucks
        case "gym":
            return gym
        case "work":
            return work
        default:
            return nil
        }
    }



    ///
    /// @fcn        ExampleCardLocations.updating(_:)
    /// @brief      Fill empty locations in matching editable Cards of active Lists
    /// @details    Preserves existing locations, Notes, dividers, locked Cards, archived Lists, and
    ///             archived Cards. Normal List assignment retains ordinary edit history
    ///
    /// @param[in]  lists  Existing active and archived Lists to inspect
    ///
    /// @return     ([KanbanList]) unchanged records plus eligible location additions
    ///
    static func updating(_ lists: [KanbanList]) -> [KanbanList]
    {
        lists.map
        {
        list in
            guard !list.isArchived else
            {
                return list
            }

            let cards = list.cards.map          /* Card records under consideration */
            {
            original in
                var card = original
                if card.presentation == .card, !card.isSectionDivider, !card.isEditingLocked,
                   CardLocation.normalized(card.location) == nil, card.locationOptions?.isEmpty != false,
                   card.appearance?.icon == nil,
                   card.appearance?.customIcon == nil,
                   let icon = PlanningRoutineLibrary.routineAppearance(for: card.word)?.customIcon
                {
                    var appearance = card.appearance ?? ItemAppearance()
                    appearance.customIcon = icon
                    appearance.icon = nil
                    card.appearance = appearance
                }
                if card.word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ==
                    "morning starbucks pow-wow",
                   card.presentation == .card, !card.isSectionDivider, !card.isEditingLocked,
                   CardLocation.normalized(card.location) == nil, card.locationOptions?.isEmpty != false
                {
                    var updated = card
                    if updated.todayFocusTitle == nil { updated.todayFocusTitle = morningFocusTitle }
                    updated.location = starbucks
                    updated.locationOptions = morningLocationOptions
                    return updated
                }

                guard card.presentation == .card, !card.isSectionDivider, !card.isEditingLocked,
                CardLocation.normalized(card.location) == nil, card.locationOptions?.isEmpty != false,
                let location = location(for: card.word) else
                {
                    return card
                }

                var updated = card      /* Edited value to publish */

                updated.location = location

                return updated
            }

            guard cards != list.cards else
            {
                return list
            }

            var updated = list          /* Edited value to publish */

            updated.cards = cards

            return updated
        }
    }



    ///
    /// @fcn        ExampleCardLocations.updating(_:)
    /// @brief      Fill eligible Cards inside active personal collections
    /// @details    Whole archived collections retain their original Cards and location values
    ///
    /// @param[in]  collections  Saved personal Boards and Lists
    ///
    /// @return     ([PersonalCollection]) updated active collections with archived content retained
    ///
    static func updating(_ collections: [PersonalCollection]) -> [PersonalCollection]
    {
        collections.map
        {
        collection in
            guard collection.isActive else
            {
                return collection
            }

            var updated = collection    /* Edited value to publish */

            updated.lists = updating(collection.lists)

            return updated
        }
    }



    ///
    /// @fcn        ExampleCardLocations.applyOnce(lists:calendar:collections:to:)
    /// @brief      Save a one-time fill of existing Gym and Work location fields
    /// @details    Prepares all records before writing, keeps a copy of prior persisted documents,
    ///             verifies each write, and restores the original documents on failure. The marker
    ///             is written only after success, so later manual removals remain removed
    ///
    /// @param[in]  lists        Live current-week Lists
    /// @param[in]  calendar     Retained dated weeks and their canonical ownership
    /// @param[in]  collections  Live personal collections
    /// @param[in]  defaults     Workspace preferences domain receiving the saved update
    ///
    /// @return     (Snapshot?) saved workspace, or nil when this update has already been applied
    ///
    /// @throws     Propagates routine validation, encoding, and verified-storage failures
    ///
    static func applyOnce(
        lists:       [KanbanList],
        calendar:    PlanningCalendarDocument,
        collections: [PersonalCollection],
        to defaults: UserDefaults = .standard
    ) throws -> Snapshot?
    {
        try recoverPending(in: defaults)
        guard !defaults.bool(forKey: migrationKey) else
        {
            return nil
        }

        let updatedLists       = updating(lists)                /* Updated lists       */
        let updatedCollections = updating(collections)          /* Updated collections */
        var updatedCalendar    = calendar                       /* Updated calendar    */

        for index in updatedCalendar.weeks.indices
        {
            let week = updatedCalendar.weeks[index]     /* Dated Week under consideration */

            if week.startKey == updatedCalendar.currentWeekKey
            {
                updatedCalendar.weeks[index].collection.lists = updatedLists
            }

            else if week.collection.isActive
            {
                updatedCalendar.weeks[index].collection.lists = updating(week.collection.lists)
            }
        }

        var library = try PlanningRoutineStore.load(from: defaults)     /* Retained library contents */

        for index in library.templates.indices where library.templates[index].collection.isActive
        {
            library.templates[index].collection.lists = updating(library.templates[index].collection.lists)
        }

        try PlanningRoutineStore.validate(library)

        let encoder      = JSONEncoder()                /* JSON encoding configuration */
        let replacements = [                            /* Replacements lookup entries */
            boardKey: try encoder.encode(updatedLists),
            PlanningCalendarStore.key: try encoder.encode(updatedCalendar),
            collectionsKey: try encoder.encode(updatedCollections),
            PlanningRoutineStore.key: try encoder.encode(library)
        ]
        var previous: [String: Data] = [:]
        for key in replacements.keys {
            previous[key] = try WorkspacePayload.read(key, in: defaults)
        }
        let backup = try encoder.encode(previous)
        try WorkspacePayload.write(backup, key: backupKey, in: defaults)
        guard try WorkspacePayload.read(backupKey, in: defaults) == backup else {
            throw CocoaError(.fileWriteUnknown)
        }
        let staged = try WorkspacePayload.encodeDomain(replacements, in: defaults)
        defaults.set(true, forKey: pendingKey)
        guard defaults.synchronize(), defaults.bool(forKey: pendingKey) else {
            throw CocoaError(.fileWriteUnknown)
        }
        do {
            for (key, value) in staged { defaults.set(value, forKey: key) }
            guard defaults.synchronize(), try replacements.allSatisfy({
                try WorkspacePayload.read($0.key, in: defaults) == $0.value
            }) else { throw CocoaError(.fileWriteUnknown) }
            defaults.set(true, forKey: migrationKey)
            guard defaults.synchronize(), defaults.bool(forKey: migrationKey) else {
                throw CocoaError(.fileWriteUnknown)
            }
        } catch {
            defaults.removeObject(forKey: migrationKey)
            try recoverPending(in: defaults)
            throw error
        }
        defaults.removeObject(forKey: pendingKey)
        return Snapshot(lists: updatedLists, calendar: updatedCalendar, collections: updatedCollections)
    }
    private static let pendingKey = "Plenact.ExampleCardLocations.Pending.v4"

    ///
    /// @fcn        ExampleCardLocations.recoverPending(in:)
    /// @brief      A completed marker wins if the app stopped between commit and cleanup
    /// @details    Requires `defaults.bool(forKey: pendingKey)` before continuing
    ///
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Reports `CocoaError`
    ///
    static func recoverPending(in defaults: UserDefaults) throws {
        guard defaults.bool(forKey: pendingKey) else { return }
        if !defaults.bool(forKey: migrationKey) {
            let keys = [boardKey, collectionsKey, PlanningCalendarStore.key, PlanningRoutineStore.key]
            guard let backup = try WorkspacePayload.read(backupKey, in: defaults) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let previous = try JSONDecoder().decode([String: Data].self, from: backup)
            guard Set(previous.keys).isSubset(of: keys) else { throw CocoaError(.fileReadCorruptFile) }
            let restored = try WorkspacePayload.encodeDomain(previous, in: defaults)
            for key in keys {
                if try WorkspacePayload.read(key, in: defaults) == previous[key] { continue }
                if let value = restored[key] { defaults.set(value, forKey: key) }
                else { defaults.removeObject(forKey: key) }
            }
            guard defaults.synchronize(), try keys.allSatisfy({
                try WorkspacePayload.read($0, in: defaults) == previous[$0]
            }) else { throw CocoaError(.fileWriteUnknown) }
        }
        defaults.removeObject(forKey: pendingKey)
        guard defaults.synchronize(), defaults.object(forKey: pendingKey) == nil else {
            throw CocoaError(.fileWriteUnknown)
        }
    }

}

