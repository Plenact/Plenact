// -------------------------------------------------------------------------------------------------
// @file       CardDetailSections.swift
// @brief      Reusable Card detail sections and controls
// @details    Keeps shared metadata rows, action tiles, date labels, and collapse controls
//             consistent between reading and editing surfaces
//
// -------------------------------------------------------------------------------------------------
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers


///
/// Displays a Note's creation date and time in a width-adaptive layout
///
/// @section    Purpose
///     Keep creation metadata visible beneath the Note title without truncating date or time
///
struct NoteCreationDateLabel: View
{
    let createdAt: Date         /* Original Note creation time shown in the metadata row */

    ///
    /// @fcn        NoteCreationDateLabel.body
    /// @brief      Build the note creation date label interface
    /// @details    Includes “Created” in the rendered content
    ///
    /// @return     (some View) note creation date label content
    ///
    var body: some View                 /* Note Creation Date Label layout  */
    {                                   /* Formatted Note creation metadata */
        ViewThatFits(in: .horizontal)
        {
            Text(createdAt, format: .dateTime.month(.abbreviated).day().year().hour().minute())
            .fixedSize()
            VStack(alignment: .leading, spacing: 4)
            {
                Text(createdAt, format: .dateTime.month(.abbreviated).day().year())
                Text(createdAt, format: .dateTime.hour().minute())
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Created")
        .accessibilityValue(createdAt.formatted(date: .complete, time: .shortened))
    }
}


///
/// Applies the Note toolbar's minimum hit area and pressed-state feedback
///
/// @section    Purpose
///     Keep toolbar controls comfortably tappable and visibly responsive
///
struct NoteToolbarButtonStyle: ButtonStyle
{
    ///
    /// @fcn        NoteToolbarButtonStyle.makeBody(configuration:)
    /// @brief      Apply accessible sizing and pressed-state styling to a toolbar button
    /// @details    Preserves the label's shape as its content target and reduces opacity while the
    ///             button is pressed
    ///
    /// @param[in]  configuration  Current button label and interaction state
    ///
    /// @return     (some View) button label with minimum touch dimensions and feedback
    ///
    func makeBody(configuration: Configuration) -> some View
    {
        configuration.label
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
        .foregroundStyle(Color.primary.opacity(0.8))
        .opacity(configuration.isPressed ? 0.5 : 1)
    }
}


// --------------------------------------- MARK: - Detail Section ------------------------------- //


///
/// Groups a detail subsection with an optional trailing symbol
///
/// @section    Purpose
///     Provide a consistent heading, content area, spacing, and divider for card detail sections
///
/// @note       The generic content keeps this component reusable for text, controls, metadata, and
///             activity
///
struct DetailSection<Content: View>: View
{
    @State private var isCollapsed = false      /* Collapsed state                                    */
    let collapsible:    Bool                    /* Collapsible state flag                             */
    let title:          String                  /* The title of the detail section                    */
    var trailing:       String?                 /* The optional trailing symbol of the detail section */
    var trailingAction: (() -> Void)?           /* The optional action for the trailing symbol        */
    let showsBackground: Bool
    let expansionRequest: Int

    @ViewBuilder let content: () -> Content     /* Content rendered beneath the section heading */


    ///
    /// @fcn        DetailSection.init(title:collapsible:showsBackground:expansionRequest:trailing:trailingAction:content:)
    /// @brief      Initialize a detail section
    /// @details    Stores the section title, optional trailing symbol/action, and view-builder
    ///             content
    ///
    /// @param[in]  title             Display title for the section
    /// @param[in]  collapsible       Whether the section heading exposes its local collapse control
    /// @param[in]  showsBackground   Whether to draw a solid surface behind the section
    /// @param[in]  expansionRequest  Expansion request (Int)
    /// @param[in]  trailing          Optional SF Symbol name shown at the trailing edge
    /// @param[in]  trailingAction    Optional action invoked by the trailing symbol
    /// @param[in]  content           Content rendered below the section heading
    ///
    /// @return     (DetailSection) configured detail section
    ///
    /// @post       Content and trailing action are retained without being invoked
    ///
    init(
        title:                String,
        collapsible:          Bool    = false,
        showsBackground:      Bool    = true,
        expansionRequest:     Int = 0,
        trailing:             String? = nil,
        trailingAction:       (()          -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    )
    {
        self.expansionRequest = expansionRequest
        self.collapsible = collapsible
        self.showsBackground = showsBackground
        self.title = title                      /* The title of the detail section                    */
        self.trailing = trailing                /* The optional trailing symbol of the detail section */
        self.trailingAction = trailingAction    /* The optional action for the trailing symbol        */
        self.content = content                  /* The content of the detail section                  */
    }


    ///
    /// @fcn        DetailSection.body
    /// @brief      Build the detail section presentation
    /// @details    Renders the heading, optional trailing symbol/action, supplied content, and
    ///             divider
    ///
    /// @return     (some View) rendered detail section
    ///
    /// @post       Tapping an actionable trailing symbol invokes trailingAction; a symbol without
    ///             an action remains decorative
    ///
    var body: some View         /* Detail layout                         */
    {                           /* Detail subsection heading and content */
        // Build the detail section container with heading, optional trailing symbol/action, content, and divider
        VStack(alignment: .leading, spacing: isCollapsed ? 0 : 10)
        {
            // Build the heading row with title and optional trailing symbol/action
            HStack
            {
                // Render the section title
                Text(title)
                .font(.headline)
                Spacer()

                // Render the trailing symbol and optional action if provided
                if let trailing
                {               /* Optional trailing symbol */
                    // Check if a trailing action is provided
                    if let trailingAction
                    {                                   /* Optional symbol action */
                        Button(action: trailingAction)
                        {
                            Image(systemName: trailing)
                            .foregroundStyle(.secondary)
                        }

                        .buttonStyle(.plain)
                        .accessibilityLabel("Add \(title.lowercased())")
                    }
                    else
                    {
                        // Render the trailing symbol without an action
                        Image(systemName: trailing)
                        .foregroundStyle(.secondary)
                    }
                }

                if collapsible
                {
                    SectionCollapseButton(title: title, isCollapsed: $isCollapsed)
                }
            }


            VStack(alignment: .leading, spacing: 10)
            {
                content()
            }
            .frame(height: isCollapsed ? 0 : nil, alignment: .top)
            .clipped()
            .contentShape(Rectangle())
            .opacity(isCollapsed ? 0 : 1)
            .allowsHitTesting(!isCollapsed)
            .accessibilityHidden(isCollapsed)
        }

        .onChange(of: expansionRequest) { _, _ in isCollapsed = false }
        .padding(16)
        .background
        {
            if showsBackground
            {
                Rectangle().fill(.background)
            }
        }
        .overlay(alignment: .bottom)
        {
            Divider()
        }
    }
}


// --------------------------------------- MARK: - Action Tile ---------------------------------- //


///
/// Displays a labeled action tile in a card detail section
///
/// @section    Purpose
///     Present a labeled action with a symbol and accent color in the quick-actions grid
///
struct ActionTile: View
{
    let title:  String          /* The title of the action tile                  */
    let icon:   String          /* The icon representing the action tile         */
    let color:  Color           /* The color of the action tile                  */
    var showsBackground = true
    let action: () -> Void      /* The action to perform when the tile is tapped */

    ///
    /// @fcn        ActionTile.body
    /// @brief      Build the compact action tile
    /// @details    Renders the action label and symbol as a plain, consistently sized button
    ///
    /// @return     (some View) rendered action tile
    ///
    /// @post       Tapping delegates to action; rendering itself performs no mutation
    ///
    var body: some View         /* Action layout                 */
    {                           /* Compact labeled action button */
        Button(action: action)
        {
            Label(title, systemImage: icon)
            .font(.caption)
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(showsBackground ? Color(.secondarySystemGroupedBackground) : .clear)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .tint(color)
        }

        .buttonStyle(.plain)
    }
}


// --------------------------------------- MARK: - Detail Row ----------------------------------- //


///
/// Displays one icon, label, and value row in the card metadata
///
/// @section    Purpose
///     Keep related card metadata visually aligned and easy to scan
///
struct DetailRow: View
{
    let icon:  String           /* The icon representing the detail row     */
    let title: String           /* The title or label of the detail row     */
    let value: String           /* The value associated with the detail row */

    ///
    /// @fcn        DetailRow.body
    /// @brief      Build one metadata row
    /// @details    Aligns the supplied icon, title, and trailing value within the detail section
    ///
    /// @return     (some View) rendered metadata row
    ///
    /// @post       The row has no mutation or navigation behavior
    ///
    var body: some View         /* Detail layout                            */
    {                           /* Icon, title, and trailing metadata value */
        HStack(spacing: 12)
        {
            Image(systemName: icon)
            .frame(width: 22)
            .foregroundStyle(.secondary)

            Text(title)

            Spacer()

            Text(value)
            .foregroundStyle(.secondary)
        }

        .font(.subheadline)
        .padding(.vertical, 5)
    }
}


///
/// Presents a shared expandable-section control
///
/// @section    Purpose
///     Matches checklist chevron behavior while leaving the retained collapse state with the owning
///     editor
///
struct SectionCollapseButton: View
{
    let title:                String    /* User-facing title */
    @Binding var isCollapsed: Bool      /* Collapsed state   */

    ///
    /// @fcn        SectionCollapseButton.body
    /// @brief      Build the section collapse button interface
    /// @details    Composes `Button`, `Image` and `Rectangle` for SectionCollapseButton
    ///
    /// @return     (some View) section collapse button content
    ///
    var body:                 some View         /* Section Collapse Button layout */
    {
        Button
        {
            isCollapsed.toggle()
        }
        label:
        {
            Image(systemName: isCollapsed ? "chevron.down" : "chevron.up")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(width: 24, height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isCollapsed ? "Expand \(title)" : "Collapse \(title)")
    }
}


///
/// Always-visible label access shared by Card and Note headings
///
/// @section    Purpose
///     Display assigned labels alongside the Card heading
///
struct CardHeaderLabels: View
{
    let labels: [KanbanLabel]
    let canEdit: Bool
    let onEdit: () -> Void

    ///
    /// @fcn        CardHeaderLabels.body
    /// @brief      Build the card header labels interface
    /// @details    Includes “Label: ” in the rendered content
    ///
    /// @return     (some View) card header labels content
    ///
    var body: some View
    {
        HeaderLabelFlowLayout(spacing: 6)
        {
            ForEach(labels)
            {
                label in
                Button(action: onEdit)
                {
                    Text(label.name)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(label.color.color.opacity(0.28), in: RoundedRectangle(cornerRadius: 7))
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 7))
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canEdit)
                .accessibilityLabel("Label: " + label.name)
                .accessibilityHint(canEdit ? "Edit labels" : "")
                .accessibilityIdentifier("card.headerLabel." + label.id)
            }
        }
        .accessibilityIdentifier("card.headerLabels")
    }
}

///
/// Wrap labels within the available width, including long names and larger text sizes
///
/// @section    Purpose
///     Wrap header labels to fit the available width
///
struct HeaderLabelFlowLayout: Layout
{
    var spacing: CGFloat = 6

    ///
    /// @fcn        HeaderLabelFlowLayout.arrangement(width:subviews:)
    /// @brief      Resolve arrangement for HeaderLabelFlowLayout
    /// @details    Uses `view.sizeThatFits` and `frames.append`
    ///
    /// @param[in]  width     Width (CGFloat)
    /// @param[in]  subviews  Subviews (Subviews)
    ///
    /// @return     ((CGSize, [CGRect])) arrangement
    ///
    private func arrangement(width: CGFloat, subviews: Subviews) -> (CGSize, [CGRect])
    {
        let width = max(1, width)
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for view in subviews
        {
            let ideal = view.sizeThatFits(.unspecified)
            let size = view.sizeThatFits(ProposedViewSize(width: min(ideal.width, width), height: nil))
            if x > 0 && x + size.width > width
            {
                y += rowHeight + spacing
                x = 0
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return (CGSize(width: width, height: y + rowHeight), frames)
    }


    ///
    /// @fcn        HeaderLabelFlowLayout.sizeThatFits(proposal:subviews:cache:)
    /// @brief      Resolve size that fits for HeaderLabelFlowLayout
    /// @details    Uses `subviews.reduce`
    ///
    /// @param[in]     proposal  Proposal (ProposedViewSize)
    /// @param[in]     subviews  Subviews (Subviews)
    /// @param[in,out] cache     Cache (inout ())
    ///
    /// @return     (CGSize) size that fits
    ///
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize
    {
        let width = proposal.width ?? subviews.reduce(CGFloat.zero) {
            $0 + $1.sizeThatFits(.unspecified).width + spacing
        }
        return arrangement(width: width, subviews: subviews).0
    }


    ///
    /// @fcn        HeaderLabelFlowLayout.placeSubviews(in:proposal:subviews:cache:)
    /// @brief      Handle place subviews for HeaderLabelFlowLayout
    /// @details    Uses `frames.enumerated`
    ///
    /// @param[in]     bounds    Bounds (CGRect)
    /// @param[in]     proposal  Proposal (ProposedViewSize)
    /// @param[in]     subviews  Subviews (Subviews)
    /// @param[in,out] cache     Cache (inout ())
    ///
    /// @return     (Void) No return value
    ///
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ())
    {
        let frames = arrangement(width: bounds.width, subviews: subviews).1
        for (index, frame) in frames.enumerated()
        {
            subviews[index].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }
}
