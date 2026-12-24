// -------------------------------------------------------------------------------------------------
// @file       BoardGallery.swift
// @brief      Section-aware Board gallery presentation
// @details    Groups canonical items for visual browsing and delegates opening, updates, and
//             section movement through owner callbacks
//
// -------------------------------------------------------------------------------------------------
import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import UniformTypeIdentifiers


///
/// Groups gallery Cards beneath an optional named divider
///
/// @section    Purpose
///     Preserves the ungrouped prefix and section boundaries after collapsed-section filtering
///
struct BoardGalleryGroup: Identifiable
{
    let id:      Int                    /* Owner-local numeric ID           */
    let divider: KanbanCard?            /* Structural section divider       */
    var cards:   [KanbanCard]           /* Card records under consideration */


    ///
    /// @fcn        BoardGalleryGroup.groups(in:hidingCompleted:)
    /// @brief      Partition visible gallery cards by named section
    /// @details    Begins with an ungrouped prefix and starts a new group for each named divider
    ///             after collapse filtering
    ///
    /// @param[in]  list             List supplying the current content and metadata
    /// @param[in]  hidingCompleted  Hiding completed (Bool)
    ///
    /// @return     ([BoardGalleryGroup]) ordered visible card groups, beginning with the possibly
    ///             empty ungrouped prefix
    ///
    static func groups(in list: KanbanList, hidingCompleted: Bool = false) -> [BoardGalleryGroup]
    {
        var groups = [BoardGalleryGroup(id: 0, divider: nil, cards: [])]        /* Groups lookup entries */

        for card in DaySections.visible(list.cards, hidingCompleted: hidingCompleted)
        {
            if card.isSectionDivider
            {
                groups.append(BoardGalleryGroup(id: groups.count, divider: card, cards: []))
            }
            else
            {
                groups[groups.count - 1].cards.append(card)
            }
        }

        return groups
    }
}


///
/// Presents Board content as section-aware gallery tiles
///
/// @section    Purpose
///     Uses canonical List data, appearance, and viewport memory while delegating opening, updates,
///     and section movement to the owner
///
struct BoardGalleryView: View
{
    @Environment(\.workspaceCompletionFilter) private var completionFilter
    @Environment(\.boardViewportMemory) private var viewportMemory      /* Viewport memory */

    let lists:     [KanbanList]                         /* Ordered List records          */
    let listTitle: (KanbanList)      -> String          /* List title callback           */
    let onOpen:    (KanbanCard, Int) -> Void            /* Open the selected destination */
    var onUpdate:  (KanbanCard)      -> Void =          /* Publish item edits            */
    {
        _ in
    }

    var showsListHeadings = true                                /* List Headings visibility */
    var showsListCounts = true
    var boardAppearance   = BoardAppearance()                   /* Board appearance         */
    @Environment(\.dynamicTypeSize) private var typeSize        /* Type size                */

    ///
    /// @fcn        BoardGalleryView.columns
    /// @brief      Resolve columns for BoardGalleryView
    /// @details    Uses `GridItem` and `adaptive`
    ///
    /// @return     ([GridItem]) columns
    ///
    private var columns: [GridItem]     /* Visible Board List columns */
    {
        [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 260 : 156), spacing: 12, alignment: .top)]
    }

    ///
    /// @fcn        BoardGalleryView.body
    /// @brief      Build the board gallery view interface
    /// @details    Includes “Room for your next idea” and “Add a list to start your gallery” in the
    ///             rendered content
    ///
    /// @return     (some View) board gallery view content
    ///
    var body: some View         /* Board Gallery layout */
    {
        ScrollView
        {
            LazyVStack(alignment: .leading, spacing: 24)
            {
                ForEach(lists)
                {
                    list in
                    VStack(alignment: .leading, spacing: 12)
                    {
                        if showsListHeadings
                        {
                            HStack
                            {
                                Text(listTitle(list)).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                                Spacer()
                                if showsListCounts
                                {
                                    Text("\(list.cards.filter { !$0.isSectionDivider } .count) items").font(.caption)
                                    .foregroundStyle(.secondary)
                                }
                            }
                        }

                        let hidden = completionFilter?.hidden ?? false
                        if hidden && CompletedCardDisplay.allComplete(list.cards)
                        {
                            CompletedListMessage().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                        }
                        ForEach(BoardGalleryGroup.groups(in: list, hidingCompleted: hidden))
                        {
                            group in
                            if let divider = group.divider
                            {
                                DaySectionRow(
                                    card: divider, cards: list.cards, onUpdate: onUpdate,
                                    onOpen:
                                    {
                                        onOpen(divider, list.id)
                                    }
                                )
                                .accessibilityLabel(divider.visibleSectionHeading ?? (divider.isSectionHeader ? "Section header" : "Section divider"))
                                .id(divider.id)
                            }

                            LazyVGrid(columns: columns, alignment: .leading, spacing: 12)
                            {
                                ForEach(group.cards)
                                {
                                    card in
                                    Button
                                    {
                                        onOpen(card, list.id)
                                    }
                                    label:
                                    {
                                        BoardGalleryTile(
                                            card: card, appearance: list.appearance, boardAppearance: boardAppearance
                                        )
                                        .modifier(DaySectionRail(cardID: card.id, cards: list.cards))
                                    }
                                    .buttonStyle(.plain).accessibilityHint("Opens this item in " + listTitle(list))
                                    .id(card.id)
                                }
                            }
                        }

                        if list.cards.isEmpty
                        {
                            Text("Room for your next idea").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .padding(16)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
                }

                if lists.isEmpty
                {
                    Text("Add a list to start your gallery").foregroundStyle(.white.opacity(0.8))
                }
            } .padding(16).padding(.bottom, 16)
            .background(BoardViewportScrollProbe(memory: viewportMemory, key: "gallery"))
            .modifier(RevealCreatedContent(lists: lists))
        }
    }
}


///
/// Renders a Card or Note in the Board gallery
///
/// @section    Purpose
///     Combines available cover imagery, plain-text excerpt, and resolved appearance without
///     modifying the source record
///
struct BoardGalleryTile: View
{
    let card:       KanbanCard                                  /* Card under consideration    */
    var appearance: ItemAppearance? = nil                       /* Resolved appearance choices */
    var boardAppearance             = BoardAppearance()         /* Board appearance            */

    ///
    /// @fcn        BoardGalleryTile.excerpt
    /// @brief      Resolve excerpt for BoardGalleryTile
    /// @details    Uses `PlanRichText.plain`
    ///
    /// @return     (String) excerpt
    ///
    private var excerpt: String         /* Short content preview */
    {
        PlanRichText.plain(card.descriptionOverride ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    ///
    /// @fcn        BoardGalleryTile.body
    /// @brief      Build the board gallery tile interface
    /// @details    Includes “Has checklist” in the rendered content
    ///
    /// @return     (some View) board gallery tile content
    ///
    var body: some View         /* Board Gallery layout */
    {
        VStack(alignment: .leading, spacing: 10)
        {
            if let cover = card.coverAttachment
            {
                CardCoverPreview(attachment: cover, height: card.displayFormat == .picture ? 150 : 112)
                .frame(height: card.displayFormat == .picture ? 150 : 112)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            else if card.displayFormat == .picture
            {
                Image(systemName: "photo").font(.largeTitle).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 112)
            }

            HStack(alignment: .top, spacing: 6)
            {
                Text(card.word).completedItemTitle(card.isTitleChecked, font: card.displayFormat == .title ? .title3.weight(.semibold) : .headline, color: card.appearance?.bannerTitleColor ?? boardAppearance.resolvedTitleColor(card: card.appearance, list: appearance)?.color ?? .primary).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                ImportantItemIndicator(cardID: card.id)
            }
            .itemTitleBanner(card.appearance)
            if card.presentation == .note && !excerpt.isEmpty && card.displayFormat != .picture
            {
                Text(excerpt).font(.subheadline).foregroundStyle(
                    boardAppearance.resolvedTextColor(card: card.appearance, list: appearance)?.color ?? .secondary
                ).lineLimit(3).lineSpacing(3)
            }

            ItemReactionPreview(card: card)
            HStack(spacing: 8)
            {
                Label(card.displayFormat.title, systemImage: card.displayFormat.symbol)
                if card.closedWithoutCompletion { Text(card.outcome.title) }
                if card.isTitleChecked
                {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel(
                        "Completed"
                    )
                }

                if !card.checklists.isEmpty
                {
                    Image(systemName: "checklist").accessibilityLabel("Has checklist")
                }
            } .font(.caption).foregroundStyle(.secondary)
            ForEach(Array(card.scheduleBadges(on: nil).enumerated()), id: \.offset)
            {
                _, badge in
                Label(badge.label, systemImage: badge.systemImage)
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12).frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading)
        .background
        {
            RoundedRectangle(cornerRadius: 14).fill(Color(.systemBackground))
            if let tint = card.appearance?.cardBackground ?? boardAppearance.cardBackground, tint != .neutral
            {
                RoundedRectangle(cornerRadius: 14).fill(tint.color)
            }
        }
        .overlay
        {
            RoundedRectangle(cornerRadius: 14).strokeBorder(Color.secondary.opacity(0.15))
        }
    }
}
