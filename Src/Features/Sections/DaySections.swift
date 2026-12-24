// -------------------------------------------------------------------------------------------------
// @file       DaySections.swift
// @brief      Section membership and ordering policy
// @details    Derives boundaries, collapsed visibility, and whole-section movement while preserving
//             original item identities
//
// -------------------------------------------------------------------------------------------------
import Foundation


///
/// Resolves section membership and operations
///
/// @section    Purpose
///     Treats a section header as owner of subsequent items until the next section header while
///     retaining identities through collapse and reordering
///
enum DaySections
{
    ///
    /// @fcn        DaySections.owner(of:in:)
    /// @brief      Find the section header that owns a card
    /// @details    Scans canonical order until the next section header; cards before the first
    ///             heading have no section owner
    ///
    /// @param[in]  id     Starting numeric card ID or owner-local content identity
    /// @param[in]  cards  Canonical card values in their current order
    ///
    /// @return     (KanbanCard?) preceding section header owning the target card, or nil for
    ///             ungrouped or missing content
    ///
    static func owner(of id: Int, in cards: [KanbanCard]) -> KanbanCard?
    {
        var heading: KanbanCard?        /* Section heading text */

        for card in cards
        {
            if card.isSectionHeader
            {
                heading = card
            }

            if card.id == id
            {
                return heading
            }
        }

        return nil
    }


    ///
    /// @fcn        DaySections.progress(for:in:)
    /// @brief      Count checkable Cards in the complete section, even when completed rows are
    ///             hidden
    /// @details    Uses `cards.firstIndex`, `card.isSectionHeader` and `card.isTitleChecked`
    ///
    /// @param[in]  id     Identifier of the target
    /// @param[in]  cards  Cards ([KanbanCard])
    ///
    /// @return     ((completed: Int, total: Int)) progress
    ///
    static func progress(for id: Int, in cards: [KanbanCard]) -> (completed: Int, total: Int)
    {
        guard let start = cards.firstIndex(where: { $0.id == id && $0.isSectionHeader }) else { return (0, 0) }
        var completed = 0
        var total = 0
        for card in cards[(start + 1)...]
        {
            if card.isSectionHeader { break }
            guard !card.isSectionDivider, card.presentation == .card else { continue }
            total += 1
            if card.isTitleChecked { completed += 1 }
        }
        return (completed, total)
    }


    ///
    /// @fcn        DaySections.visible(_:hidingCompleted:retaining:)
    /// @brief      Project canonical cards into the expanded section rows
    /// @details    Retains headings and ungrouped content while omitting members of collapsed
    ///             sections; stored cards remain untouched
    ///
    /// @param[in]  cards            Canonical card values in their current order
    /// @param[in]  hidingCompleted  Hiding completed (Bool)
    /// @param[in]  retaining        Retaining (Set<Int>)
    ///
    /// @return     ([KanbanCard]) canonical-order headings and members of expanded sections
    ///
    static func visible(_ cards: [KanbanCard], hidingCompleted: Bool = false, retaining: Set<Int> = []) -> [KanbanCard]
    {
        if hidingCompleted && CompletedCardDisplay.allComplete(cards) && !cards.contains(where: { retaining.contains($0.id) }) { return [] }
        var collapsed = false           /* Collapsed-section state */

        return cards.filter
        {
            card in
            if card.isSectionHeader
            {
                collapsed = card.appearance?.sectionCollapsed == true

                return true
            }

            return !collapsed && !(hidingCompleted && !retaining.contains(card.id) && CompletedCardDisplay.isCompletedItem(card))
        }
    }


    ///
    /// @fcn        DaySections.reveal(_:in:)
    /// @brief      Expand the section containing a particular card
    /// @details    Finds its section header and clears the collapsed appearance flag without
    ///             changing card order
    ///
    /// @param[in]     id     Starting numeric card ID or owner-local content identity
    /// @param[in,out] cards  Canonical card values in their current order
    ///
    /// @return     (Void) no return value
    ///
    static func reveal(_ id: Int, in cards: inout [KanbanCard])
    {
        guard let heading = owner(of: id, in: cards),
        let index = cards.firstIndex(where:
            {
                $0.id == heading.id
            }),
        cards[index].appearance?.sectionCollapsed == true
        else
        {
            return
        }

        cards[index].appearance?.sectionCollapsed = false
    }


    ///
    /// @fcn        DaySections.visibleMove(_:sourceOffsets:destinationOffset:hidingCompleted:visibleRows:)
    /// @brief      Translate a visible native-list move into canonical indices
    /// @details    Maps visible source and destination positions back to full card order so
    ///             collapsed members are not lost or misindexed
    ///
    /// @param[in]  cards              Canonical card values in their current order
    /// @param[in]  sourceOffsets      Indices in the visible native-list projection being moved
    /// @param[in]  destinationOffset  Insertion offset in the visible native-list projection
    /// @param[in]  hidingCompleted    Hiding completed (Bool)
    /// @param[in]  visibleRows        Visible rows ([KanbanCard]?)
    ///
    /// @return     (( id: Int, index: Int )?) canonical source identity and insertion index, or nil
    ///             for an invalid visible move
    ///
    /// @note       Translate native List offsets through the visible projection, keeping hidden
    ///             members in storage
    ///
    static func visibleMove(_ cards: [KanbanCard], sourceOffsets: IndexSet, destinationOffset: Int, hidingCompleted: Bool = false, visibleRows: [KanbanCard]? = nil) -> (
        id: Int, index: Int
    )?
    {
        let rows = visibleRows ?? visible(cards, hidingCompleted: hidingCompleted)       /* Rows used by this layout */

        guard let source = sourceOffsets.first, rows.indices.contains(source),
        (0 ... rows.count).contains(destinationOffset),
        let canonicalSource = cards.firstIndex(where:
            {
                $0.id == rows[source].id
            })
        else
        {
            return nil
        }

        let boundary: Int       /* Section or date boundary */

        if destinationOffset == rows.count
        {
            boundary = cards.count
        }
        else
        {
            boundary = cards.firstIndex(where:
                {
                    $0.id == rows[destinationOffset].id
                }) ?? cards.count
        }

        return (rows[source].id, canonicalSource < boundary ? boundary - 1 : boundary)
    }


    ///
    /// @fcn        DaySections.reordered(_:itemID:to:)
    /// @brief      Reorder a card or section in canonical card order
    /// @details    Moves a heading with its complete section block and delegates ordinary-card
    ///             movement while preserving the ungrouped prefix
    ///
    /// @param[in]  cards        Canonical card values in their current order
    /// @param[in]  itemID       Canonical card or divider identity to reorder
    /// @param[in]  destination  Canonical insertion index or direction-resolved destination index
    ///
    /// @return     ([KanbanCard]) canonical cards after a valid card or whole-section move, or the
    ///             unchanged input
    ///
    static func reordered(_ cards: [KanbanCard], itemID: Int, to destination: Int) -> [KanbanCard]
    {
        guard let source = cards.firstIndex(where:
            {
                $0.id == itemID
            }) else
        {
            return cards
        }

        guard cards[source].isSectionHeader else
        {
            var result = cards          /* Accumulated output value */

            BoardCardReordering.move(itemID, to: destination, in: &result)
            return result
        }

        let starts = cards.indices.filter       /* Section boundary indices */
        {
            cards[$0].isSectionHeader
        }

        guard let position = starts.firstIndex(of: source) else
        {
            return cards
        }

        let target = starts.lastIndex(where:    /* Target under consideration */
            {
                $0 <= min(max(0, destination), cards.count - 1)
            }) ?? 0
        var result = cards                      /* Accumulated output value   */

        for _ in 0 ..< abs(target - position)
        {
            result = moved(result, sectionID: itemID, offset: target > position ? 1 : -1)
        }

        return result
    }


    ///
    /// @fcn        DaySections.position(of:in:)
    /// @brief      Resolve live neighbors by identity, even when the section or its neighbors are
    ///             collapsed
    /// @details    Requires `header.isSectionHeader` before continuing
    ///
    /// @param[in]  header  Header (KanbanCard)
    /// @param[in]  lists   Lists ([KanbanList])
    ///
    /// @return     ((listIndex: Int, earlier: Bool, later: Bool)?) position when available
    ///
    static func position(of header: KanbanCard, in lists: [KanbanList])
        -> (listIndex: Int, earlier: Bool, later: Bool)?
    {
        guard header.isSectionHeader else { return nil }
        for (index, list) in lists.enumerated() where !list.isArchived
        {
            let headers = list.cards.filter(\.isSectionHeader)
            if let position = headers.firstIndex(where: { $0.id == header.id && $0.createdAt == header.createdAt })
            {
                return (index, position > 0, position + 1 < headers.count)
            }
        }
        return nil
    }


    ///
    /// @fcn        DaySections.moved(_:sectionID:offset:)
    /// @brief      Move a section relative to neighboring sections
    /// @details    Treats the heading and all following members up to the next section header as
    ///             one block and leaves invalid requests unchanged
    ///
    /// @param[in]  cards      Canonical card values in their current order
    /// @param[in]  sectionID  Section header identity whose complete section should move
    /// @param[in]  offset     Relative section or photo movement, or normalized scroll displacement
    ///
    /// @return     ([KanbanCard]) canonical cards with the requested neighboring-section move, or
    ///             the unchanged input
    ///
    static func moved(_ cards: [KanbanCard], sectionID: Int, offset: Int) -> [KanbanCard]
    {
        let starts = cards.indices.filter       /* Section boundary indices */
        {
            cards[$0].isSectionHeader
        }

        guard offset == -1 || offset == 1,
        let position = starts.firstIndex(where:
            {
                cards[$0].id == sectionID
            }),
        starts.indices.contains(position + offset)
        else
        {
            return cards
        }

        let start  = starts[position]                                           /* Range start                */
        let end    =                                                            /* Range end                  */
            position + 1 < starts.count ? starts[position + 1] : cards.count
        let target =                                                            /* Target under consideration */
        offset < 0 ? starts[position - 1] : (position + 2 < starts.count ? starts[position + 2] : cards.count)
        var result = cards                              /* Accumulated output value */
        let block  = Array(cards[start ..< end])        /* Current grouped content  */

        result.removeSubrange(start ..< end)
        result.insert(contentsOf: block, at: target > start ? target - block.count : target)
        return result
    }
}
