// --------------------------------------------------------------------------------------------------
// @file       SectionViews.swift
// @brief      Divider headings and section presentation
// @details    Renders collapse controls and colored membership rails without changing canonical
//             List order
//
// --------------------------------------------------------------------------------------------------
import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import UniformTypeIdentifiers


extension ItemAppearance
{
    var resolvedSectionColor: Color? { sectionColor?.color ?? accent?.color }

    mutating func setSectionColor(_ custom: ProfileColor?, preset: ItemAccent? = nil)
    {
        sectionColor = custom
        accent = custom == nil ? preset : nil
    }
}


///
/// Renders an optional section title and divider line
///
/// @section    Purpose
///     Uses the divider's retained heading and accent while keeping section membership in the
///     canonical List order
///
struct NamedSectionDivider: View
{
    let card: KanbanCard        /* Card under consideration */

    var body: some View         /* Named Section Divider layout */
    {
        HStack(spacing: 10)
        {
            if let heading = card.visibleSectionHeading
            {
                Text(heading).font(.subheadline.weight(.semibold))
                .foregroundStyle(card.appearance?.resolvedSectionColor ?? .secondary).fixedSize(
                    horizontal: false, vertical: true)
            }

            Rectangle().fill((card.appearance?.resolvedSectionColor ?? Color.secondary).opacity(0.35)).frame(height: 1)
            .frame(maxWidth: .infinity).accessibilityHidden(true)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
        .contentShape(Rectangle())
    }
}


///
/// Presents a Day section heading with separate actions
///
/// @section    Purpose
///     Keeps collapse and section operations out of the heading's navigation tap target
///
struct DaySectionRow: View
{
    let card:     KanbanCard                                    /* Card under consideration         */
    let cards:    [KanbanCard]                                  /* Card records under consideration */
    let onUpdate: (KanbanCard) -> Void                          /* Publish item edits               */
    var onOpen:   (()          -> Void)? = nil                  /* Open the selected destination    */

    var minimumHeadingHeight: CGFloat = 36

    private var heading: some View
    {
        HStack(spacing: 0)
        {
            NamedSectionDivider(card: card)
            if card.isSectionHeader, card.appearance?.sectionCollapsed == true
            {
                let progress = DaySections.progress(for: card.id, in: cards)
                if progress.total > 0
                {
                    Text("\(progress.completed)/\(progress.total)")
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        .fixedSize()
                        .accessibilityLabel("\(progress.completed) of \(progress.total) Cards complete")
                }
            }
        }
        .padding(.trailing, card.isSectionHeader ? 44 : 0)
        .frame(minHeight: card.isSectionHeader ? 44 : minimumHeadingHeight)
        .contentShape(Rectangle())
    }

    var body: some View
    {
        // Give the native List one full-row destination. Keep the collapse button
        // outside its label so it can consume its own tap independently.
        Group
        {
            if let onOpen
            {
                Button(action: onOpen) { heading }
            }
            else
            {
                NavigationLink(value: card) { heading }
                    .modifier(HideNavigationLinkIndicator())
            }
        }
        .buttonStyle(.plain)
        .overlay(alignment: .trailing)
        {
            if card.isSectionHeader
            {
                Button
                {
                    var updated    = card                       /* Edited value to publish     */
                    var appearance =                            /* Resolved appearance choices */
                        updated.appearance ?? ItemAppearance()

                    appearance.sectionCollapsed = appearance.sectionCollapsed != true
                    updated.appearance = appearance

                    onUpdate(updated)
                }
                label:
                {
                    Image(systemName: card.appearance?.sectionCollapsed == true ? "chevron.right" :
                        "chevron.down"
                    )
                    .frame(width: 44, height: 44)
                } .buttonStyle(.borderless)
                .accessibilityLabel(
                    card.appearance?.sectionCollapsed == true ? "Expand section" :
                        "Collapse section"
                    )
            }
        }
    }
}


///
/// Adds a section-colored rail beside a member Card
///
/// @section    Purpose
///     Derives the owning heading from canonical order and excludes the decorative overlay from
///     touch and accessibility handling
///
struct DaySectionRail: ViewModifier
{
    let cardID: Int             /* Owner-local Card identifier      */
    let cards:  [KanbanCard]    /* Card records under consideration */


    ///
    /// @fcn        DaySectionRail.body
    /// @brief      Show a section-colored rail beside a member card
    /// @details    Uses the owning heading's accent and keeps the decorative overlay outside hit testing and
    ///             accessibility
    ///
    /// @param[in]  content  View content to decorate with this modifier
    ///
    /// @return     (some View) show a section-colored rail beside a member card
    ///
    func body(content: Content) -> some View
    {
        content.overlay(alignment: .leading)
        {
            if let color = DaySections.owner(of: cardID, in: cards)?.appearance?.resolvedSectionColor
            {
                RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 3)
                .padding(.vertical, 6).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
}
