// --------------------------------------------------------------------------------------------------
// @file       BookmarkStore.swift
// @brief      Device-local bookmark persistence
// @details    Retains personal saved identities independently of shared Board snapshot content
//
// --------------------------------------------------------------------------------------------------
import AVFoundation
import PhotosUI
import Speech
import SwiftUI


/// Persists device-local bookmarks without changing the shared Board document
///
/// @section    Purpose
///     Isolate bookmark preference reads and writes from the shared Board snapshot
///
enum SavedCardPersistence
{
    private static let storageKey = "Plenact.SavedCardIDs.v1"           /* Versioned local bookmark key */


    ///
    /// @fcn        SavedCardPersistence.load()
    /// @brief      Restore device-local card bookmarks
    /// @details    Reads integer IDs from the versioned standard-preferences key and removes
    ///             duplicate values through Set construction; missing or incompatible data yields
    ///             no bookmarks
    ///
    /// @return     (Set<Int>) stored card identities
    ///
    /// @post       Stored preferences and Board content are unchanged
    ///
    static func load() -> Set<Int>
    {
        Set(UserDefaults.standard.array(forKey: storageKey) as? [Int] ?? [])
    }


    ///
    /// @fcn        SavedCardPersistence.save(_:)
    /// @brief      Store the current device-local bookmark set
    /// @details    Writes IDs as a sorted integer array for deterministic preference representation
    ///
    /// @param[in]  cardIDs  Complete set of bookmarked card IDs
    ///
    /// @return     (Void) replaces the stored bookmark array
    ///
    /// @post       The shared Board document is not modified
    ///
    static func save(_ cardIDs: Set<Int>)
    {
        UserDefaults.standard.set(cardIDs.sorted(), forKey: storageKey)
    }
}

/// Device-local ordering hints; canonical edit/creation timestamps remain useful without this cache.
enum ActivitySavedOrderStore
{
    static let key = "Plenact.ActivitySavedOrder.v1"
    static func identity(ownerID: UUID?, cardID: Int) -> String
    { (ownerID?.uuidString ?? "legacy-week") + "." + String(cardID) }

    static func decode(_ data: Data?) -> [String: Date]
    { data.flatMap { try? JSONDecoder().decode([String: Date].self, from: $0) } ?? [:] }

    static func record(previous: [PersonalCollection], current: [PersonalCollection],
                       at now: Date = .now, defaults: UserDefaults = .standard)
    {
        let data = defaults.data(forKey: key)
        // Retain malformed bytes; sorting falls back to canonical timestamps.
        guard data == nil || (try? JSONDecoder().decode([String: Date].self, from: data!)) != nil else { return }
        var values = decode(data)
        let before = values
        for old in previous
        {
            let retained = current.first { $0.id == old.id }?.savedCardIDs ?? []
            for id in old.savedCardIDs.subtracting(retained)
            { values.removeValue(forKey: identity(ownerID: old.id, cardID: id)) }
        }
        for owner in current
        {
            let old = previous.first { $0.id == owner.id }
            let oldCards = old?.lists.flatMap(\.cards) ?? []
            for card in owner.lists.flatMap(\.cards) where owner.savedCardIDs.contains(card.id)
            {
                if old?.savedCardIDs.contains(card.id) != true || oldCards.first(where: { $0.id == card.id }) != card
                { values[identity(ownerID: owner.id, cardID: card.id)] = now }
            }
        }
        if values != before, let encoded = try? JSONEncoder().encode(values) { defaults.set(encoded, forKey: key) }
    }

    static func recordLegacyBookmarks(previous: Set<Int>, current: Set<Int>, at now: Date = .now,
                                      defaults: UserDefaults = .standard)
    {
        let data = defaults.data(forKey: key)
        guard data == nil || (try? JSONDecoder().decode([String: Date].self, from: data!)) != nil else { return }
        var values = decode(data)
        for id in previous.subtracting(current) { values.removeValue(forKey: identity(ownerID: nil, cardID: id)) }
        for id in current.subtracting(previous) { values[identity(ownerID: nil, cardID: id)] = now }
        if let encoded = try? JSONEncoder().encode(values) { defaults.set(encoded, forKey: key) }
    }

    static func latestActivity(card: KanbanCard, ownerID: UUID?, hints: [String: Date]) -> Date?
    {
        var dates = [card.createdAt, hints[identity(ownerID: ownerID, cardID: card.id)]].compactMap { $0 }
        dates += (card.editHistory ?? []).map(\.timestamp)
        dates += card.comments.map(\.createdAt)
        dates += (card.completionEvents ?? []).flatMap { [$0.completedAt, $0.reopenedAt].compactMap { $0 } }
        return dates.max()
    }

    static func newestFirst<Item>(_ items: [Item], card: (Item) -> KanbanCard,
                                  ownerID: (Item) -> UUID?, hints: [String: Date]) -> [Item]
    {
        items.enumerated().map { (offset: $0.offset, item: $0.element,
            date: latestActivity(card: card($0.element), ownerID: ownerID($0.element), hints: hints)) }
        .sorted
        {
            if $0.date == $1.date { return $0.offset < $1.offset }
            return ($0.date ?? .distantPast) > ($1.date ?? .distantPast)
        }.map(\.item)
    }
}
