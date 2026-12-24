// -------------------------------------------------------------------------------------------------
// @file       CardPreview.swift
// @brief      Shared Card, Note, and picture List previews
// @details    Resolves display metadata, completion badges, importance, and preview content without
//             converting canonical records
//
// -------------------------------------------------------------------------------------------------
import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import UniformTypeIdentifiers


///
/// Adds completion status to picture and icon Card previews
///
/// @section    Purpose
///     Retains the visual preview, overlays a completion badge, and disables mutations when the
///     Card is locked
///
struct CardVisualCompletion: ViewModifier
{
    let card:     KanbanCard    /* Card under consideration */
    let onToggle: () -> Void    /* Toggle item completion   */


    ///
    /// @fcn        CardVisualCompletion.body(content:)
    /// @brief      Add completion interaction and a contrasting badge to a checkable visual
    /// @details    Preserves Notes as ordinary previews. Completed Cards retain their image with a
    ///             lower-right checkmark; editing locks disable the completion action
    ///
    /// @param[in]  content  Existing picture or icon preview
    ///
    /// @return     (some View) original visual with accessible completion when applicable
    ///
    @ViewBuilder
    func body(content: Content) -> some View
    {
        if card.presentation == .card && !card.isSectionDivider
        {
            CompletedItemMutationButton(card: card, action: onToggle)
            {
                content
                .overlay(alignment: .bottomTrailing)
                {
                    if card.isTitleChecked
                    {
                        Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, CompletionMark.sage)
                        .padding(2)
                        .background(Circle().fill(Color(.systemBackground)))
                        .padding(2)
                        .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(card.isEditingLocked)
            .accessibilityLabel(card.isTitleChecked ? "Mark \(card.word) unfinished" :
                "Mark \(card.word) complete"
            )
            .accessibilityValue(card.isTitleChecked ? "Completed" : "Not completed")
            .accessibilityIdentifier("card.visualCompletion")
        }
        else
        {
            content
        }
    }
}


///
/// Keep large preview branches out of the stack frame that builds the Week row. SwiftUI evaluates
/// the closure when it renders this child, after the parent returns.
///
/// @section    Purpose
///     Group preview content under a shared heading
///
private struct CardPreviewSection<Content: View>: View
{
    let content: () -> Content

    ///
    /// @fcn        CardPreviewSection.body
    /// @brief      Build the card preview section interface
    /// @details    Returns `content()`
    ///
    /// @return     (some View) card preview section content
    ///
    var body: some View { content() }
}


///
/// Displays a compact summary of a kanban card
///
/// @section    Purpose
///     Present the title, supporting copy, and compact metadata used to scan cards on the board
///
struct KanbanCardView: View
{
    @Environment(\.inheritedSubtitleItalic) private var inheritedSubtitleItalic         /* Inherited subtitle styling */


    @AppStorage("Plenact.CardCovers.enabled") private var showsCardCovers =     /* Card Covers visibility                                        */
    true                                                                        /* Shared display-only preference                                */
    let card:                KanbanCard                                         /* The kanban card being displayed                               */
    let height:              CGFloat                                            /* Minimum card height; content may grow                         */
    let displaySettings:     BoardDisplaySettings                               /* Settings controlling which elements of the card are displayed */
    var cardBackground:      KanbanListTint?       = nil                        /* Board-scoped tint, independent of item banner metadata        */
    var compactCards:        Bool                  = false                      /* Compact cards                                                 */
    var titleColor:          ListPreviewTextColor? = nil                        /* Title color                                                   */
    var supportingTextColor: ListPreviewTextColor? = nil                        /* Supporting text color                                         */
    var labelsInFooter = false
    var listedOnDate:        Date?                 = nil                        // Assigned day from the list, independent of its editable title
    /// Layout preset used to select compact card dimensions
    var presentation: BoardPresentation = .standard     /* Board layout controlling the card row's density     */
    let labelLibrary: LabelLibrary                      /* Shared label catalog used to resolve card label IDs */
    let onUpdateCard: (KanbanCard) -> Void              /* The action invoked when card details are updated    */
    let onDeleteCard: ()           -> Void              /* The action invoked when this card is deleted        */
    /// Requests archival of the displayed card
    let onArchiveCard: () -> Void       /* Archives this card through its containing list             */
    let onToggle:      () -> Void       /* Callback invoked when the card's title checkbox is toggled */

    private var completion = CompletionAppearance()
    @Environment(\.inactiveCardSelection) private var selection
    @Environment(\.quietPaperFold) private var fold
    @Environment(\.colorScheme) private var inactiveColorScheme
    @Environment(\.accessibilityReduceMotion) private var inactiveReduceMotion
    @State private var expandsInactivePreview = false

    ///
    /// @fcn        KanbanCardView.inactiveStyle
    /// @brief      Resolve inactive style for KanbanCardView
    /// @details    Returns `completion.style.layout(for: card, inactiveDefault:
    ///             selection.wrappedValue)`
    ///
    /// @return     (InactiveCardStyle) inactive style
    ///
    private var inactiveStyle: InactiveCardStyle { completion.style.layout(for: card, inactiveDefault: selection.wrappedValue) }

    ///
    /// @fcn        KanbanCardView.collapsesAtFold
    /// @brief      Check the collapses at fold condition for KanbanCardView
    /// @details    Evaluates `inactiveStyle == .quietPaper && expandsInactivePreview`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var collapsesAtFold: Bool { inactiveStyle == .quietPaper && expandsInactivePreview }

    ///
    /// @fcn        KanbanCardView.foldClearance
    /// @brief      Resolve fold clearance for KanbanCardView
    /// @details    Returns `collapsesAtFold ? 44 : 0`
    ///
    /// @return     (CGFloat) fold clearance
    ///
    private var foldClearance: CGFloat { collapsesAtFold ? 44 : 0 }

    ///
    /// @fcn        KanbanCardView.restingCompact
    /// @brief      Check the resting compact condition for KanbanCardView
    /// @details    Evaluates `inactiveStyle.compact && !expandsInactivePreview`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var restingCompact: Bool { inactiveStyle.compact && !expandsInactivePreview }

    ///
    /// @fcn        KanbanCardView.effectiveCompact
    /// @brief      Check the effective compact condition for KanbanCardView
    /// @details    Evaluates `compactCards || restingCompact`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var effectiveCompact: Bool { compactCards || restingCompact }

    ///
    /// @fcn        KanbanCardView.quietInactive
    /// @brief      Check the quiet inactive condition for KanbanCardView
    /// @details    Evaluates `inactiveStyle.paper || inactiveStyle.italic`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var quietInactive: Bool { inactiveStyle.paper || inactiveStyle.italic }

    ///
    /// @fcn        KanbanCardView.inactiveText
    /// @brief      Resolve inactive text for KanbanCardView
    /// @details    Returns `Color(.label).opacity(0.78)`
    ///
    /// @return     (Color) inactive text
    ///
    private var inactiveText: Color { Color(.label).opacity(0.78) }

    ///
    /// @fcn        KanbanCardView.inactivePaper
    /// @brief      Resolve inactive paper for KanbanCardView
    /// @details    Uses `Color`
    ///
    /// @return     (Color) inactive paper
    ///
    private var inactivePaper: Color {
        inactiveColorScheme == .dark ? Color(red: 0.19, green: 0.18, blue: 0.16)
            : Color(red: 0.98, green: 0.96, blue: 0.92)
    }

    ///
    /// @fcn        KanbanCardView.noteExcerpt
    /// @brief      Plain writing keeps previews readable without changing the stored rich note
    /// @details    Uses `PlanRichText.plain`
    ///
    /// @return     (String) note excerpt
    ///
    private var noteExcerpt: String     /* Note excerpt */
    {
        PlanRichText.plain(card.descriptionOverride ?? "")
        .replacingOccurrences(of: "\r\n", with: "\n")
        .replacingOccurrences(of: "\r", with: "\n")
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }


    @State private var renameDraft        = ""          /* Draft text for the rename operation                        */
    @State private var isRenaming         = false       /* Flag indicating if the rename operation is active          */
    @State private var isEditingInfo      = false       /* Flag indicating if the card info editing mode is active    */
    @State private var isConfirmingDelete = false       /* Flag indicating if the delete confirmation dialog is shown */
    /// Current Dynamic Type size used to adapt the compact card layout
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize         /* Text-size category used for adaptive card content */


    ///
    /// @fcn        KanbanCardView.trimmedRenameDraft
    /// @brief      Normalize the proposed card name
    /// @details    Trims outer whitespace/newlines for validation and submission without editing
    ///             the draft
    ///
    /// @return     (String) normalized rename text
    ///
    /// @post       Card content and draft state remain unchanged
    ///
    private var trimmedRenameDraft: String                              /* Trimmed rename draft    */
    {                                                                   /* Normalized rename input */
        renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    }


    ///
    /// @fcn        KanbanCardView.cardLabels
    /// @brief      Resolve assigned label identities into display definitions
    /// @details    Preserves card label-ID order and omits IDs absent from the supplied library
    ///
    /// @return     ([KanbanLabel]) resolved labels for card badges
    ///
    /// @post       Unresolved IDs are not removed from the card
    ///
    private var cardLabels: [KanbanLabel]       /* Card labels                        */
    {                                           /* Resolved labels shown on this card */
        card.labelIDs.compactMap
        {
            labelID in
            labelLibrary.labels.first(where:
                {
                    $0.id == labelID
                })
        }
    }


    ///
    /// @fcn        KanbanCardView.cardUpdated(title:subtitle:description:)
    /// @brief      Create a card snapshot containing edited display information
    /// @details    Replaces the title, subtitle, and description while preserving the card's
    ///             identity and other state
    ///
    /// @param[in]  title        Updated card title
    /// @param[in]  subtitle     Optional board subtitle override
    /// @param[in]  description  Updated detail description
    ///
    /// @return     (KanbanCard) updated card retaining its dates, checklist, comments, completion,
    ///             and activity state
    ///
    /// @pre        Values come from the current card edit operation
    /// @post       The original card remains unchanged; the returned snapshot contains the
    ///             requested display values
    ///
    private func cardUpdated(title: String, subtitle: String?, description: String?) -> KanbanCard
    {
        var updated = card
        updated.word = title
        updated.subtitleOverride = subtitle
        updated.descriptionOverride = description
        return updated
    }


    ///
    /// @fcn        KanbanCardView.renameCard
    /// @brief      Submit the renamed card title
    /// @details    Trims the title draft, ignores an empty result, and sends the updated card to
    ///             the board callback
    ///
    /// @return     (Void) requests a card update when the trimmed title is not empty
    ///
    /// @pre        renameDraft contains the title entered in the Rename Card alert
    /// @post       A valid title is synchronized to board state; an empty title causes no change
    ///
    private func renameCard()
    {
        guard !trimmedRenameDraft.isEmpty else
        {
            return
        }


        onUpdateCard(
            cardUpdated(
                title: trimmedRenameDraft,
                subtitle: card.subtitleOverride,
                description: card.descriptionOverride
            ))
    }


    ///
    /// @fcn        KanbanCardView.showsHeaderTimes
    /// @brief      Decide whether to show times in the Card heading
    /// @details    Checks the inactive style, badge preferences and the Card's time-only schedule
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var showsHeaderTimes: Bool          /* Header Times visibility */
    {
        inactiveStyle != .quietPaper && displaySettings.showDueDateBadges && card.showsDueDateInList && card.usesTimeOnlySchedule(on: listedOnDate)
    }


    ///
    /// @fcn        KanbanCardView.headerTimes
    /// @brief      Present header times in KanbanCardView
    /// @details    Composes `VStack`, `ForEach` and `Array` for KanbanCardView
    ///
    /// @return     (some View) header times view
    ///
    private var headerTimes: some View          /* Header times */
    {
        VStack(alignment: .trailing, spacing: 2)
        {
            ForEach(Array(card.scheduleBadges(on: listedOnDate).enumerated()), id: \.offset)
            {
                _, badge in
                Text(badge.value)
                .font(inactiveStyle.italic ? .caption.italic() : .caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .accessibilityLabel(badge.title + ", " + badge.value)
                .modifier(CardPreviewDateEditor(card: card, isStart: badge.title.hasPrefix("Start"), onUpdate: onUpdateCard))
            }
        }
        .fixedSize()
    }


    @State private var completedPreviewEditingApproved = false
    @State private var confirmsCompletedPreviewEdit = false

    ///
    /// @fcn        KanbanCardView.body
    /// @brief      Render a content-fitting card summary and card action menu
    /// @details    Shows completion, supporting text, up to three label chips plus overflow, and
    ///             preference-controlled metadata badges. Provides archive, confirmed delete,
    ///             validated rename, and full display-text editing
    ///
    /// @return     (some View) card summary with alerts and information-editor presentation
    ///
    /// @post       All card mutations delegate to parent callbacks; local state controls
    ///             presentations only
    ///
    /// @note       Due-date badges require a stored date and this card's saved visibility setting
    ///
    var body: some View                                                 /* Kanban Card layout                    */
    {                                                                   /* Compact card summary and card actions */
        VStack(alignment: .leading, spacing: effectiveCompact ? 2 : (labelsInFooter ? 5 : 9))
        {
            if card.closedWithoutCompletion
            {
                Text(card.outcome.title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
            else if card.isInactive && !card.isTitleChecked && inactiveStyle != .quietPaper
            {
                Label("Inactive", systemImage: "pause.circle")
                    .font(inactiveStyle.italic ? .caption2.italic() : .caption2).foregroundStyle(.secondary)
            }
            if (card.displayFormat == .title || card.displayFormat == .text) && !effectiveCompact
            {
                HStack(alignment: .top, spacing: 8)
                {
                    Text(card.word).completedItemTitle(card.isTitleChecked, font: card.displayFormat == .title ? .title2.weight(.bold) : .body, color: card.appearance?.bannerTitleColor ?? (card.appearance?.cardTitleColor ?? titleColor)?.color ?? .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .itemTitleBanner(card.appearance)
                    .accessibilityAddTraits(card.displayFormat == .title ? .isHeader : [])
                    HStack(alignment: .top, spacing: 4)
                    {
                        cardActions
                        ImportantItemIndicator(cardID: card.id)
                    }
                    .padding(.trailing, foldClearance)
                }
            }
            else if card.displayFormat == .picture && !effectiveCompact
            {
                ItemPicturePreview(attachment: card.coverAttachment, title: card.word)
                .modifier(OptionalPictureReview(attachment: card.coverAttachment))
                .modifier(CardVisualCompletion(card: card, onToggle: onToggle))
                .overlay(alignment: .topTrailing)
                {
                    ImportantItemIndicator(cardID: card.id).padding(10).padding(.trailing, foldClearance)
                }
            }
            else
            {
                if !restingCompact, showsCardCovers, card.displayFormat != .picture, let cover = card.coverAttachment
                {                                                                       /* Featured attachment allowed by the current display settings */
                    CardCoverPreview(attachment: cover,
                                     height: effectiveCompact || presentation == .overview ? 72 : 128)
                        .modifier(CardPhotoReviewTarget(attachment: cover))
                }


                HStack(alignment: .top, spacing: 8)
                {
                    VStack(alignment: .leading, spacing: 8)
                    {
                        HStack(alignment: labelsInFooter || (restingCompact && (card.isTitleChecked || inactiveStyle == .quietPaper)) ? .center : .top, spacing: 8)
                        {
                            if card.displayFormat == .picture
                            {
                                Group
                                {
                                    if let attachment = card.coverAttachment
                                    {
                                        CardCoverPreview(attachment: attachment, height: 44)
                                            .modifier(CardPhotoReviewTarget(attachment: attachment))
                                    }
                                    else
                                    {
                                        Image(systemName: "photo").foregroundStyle(.secondary)
                                    }
                                }
                                .frame(width: 44, height: 44)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .modifier(CardVisualCompletion(card: card, onToggle: onToggle))
                            }
                            else if card.presentation == .note
                            {
                                Image(systemName: "note.text")
                                .font(.headline)
                                .foregroundStyle(.secondary)
                                .frame(width: 44, height: 44)
                                .accessibilityLabel("Note")
                            }
                            else
                            {
                                CompletedItemMutationButton(card: card, action: onToggle, onOutcome: { value, note in
                                    var updated = card
                                    updated.setOutcome(value, note: note)
                                    onUpdateCard(updated.recordingEdits(from: card))
                                })
                                {
                                    CompletionMark(checked: card.isTitleChecked)
                                    .frame(width: 44, height: 44)
                                }

                                .buttonStyle(.plain)
                                .accessibilityLabel(card.isTitleChecked ? "Uncheck card title" :
                                    "Check card title"
                                )
                                .disabled(card.isEditingLocked)
                            }


                            ItemAppearanceMark(appearance: card.appearance, isCompleted: card.isTitleChecked)
                                .saturation(inactiveStyle == .quietPaper ? 0.55 : 1)
                            Text(card.word).completedItemTitle(card.isTitleChecked, font: inactiveStyle.italic ? .headline.italic() : .headline, color: quietInactive ? inactiveText : (card.appearance?.bannerTitleColor ?? (card.appearance?.cardTitleColor ?? titleColor)?.color ?? .primary))
                            .lineLimit(
                                dynamicTypeSize.isAccessibilitySize
                                ? nil : (effectiveCompact ? 1 : (presentation == .overview ? 2 : 3))
                            )
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .itemTitleBanner(card.appearance)
                            .accessibilityLabel(inactiveStyle == .quietPaper && !card.isTitleChecked && !card.closedWithoutCompletion ? "Inactive, \(card.word)" : card.word)
                            .layoutPriority(1)
                        }

                        if !effectiveCompact && presentation == .standard && card.presentation == .note
                        {
                            if !noteExcerpt.isEmpty
                            {
                                Text(noteExcerpt)
                                .font(.subheadline)
                                .foregroundStyle(
                                    (card.appearance?.cardTextColor ?? supportingTextColor)?.color ?? .secondary
                                )
                                .lineSpacing(3)
                                .lineLimit(3)
                                .truncationMode(.tail)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        else if !effectiveCompact && presentation == .standard && !card.subtitle.isEmpty
                        {
                            Text(card.subtitle)
                            .font((inactiveStyle.italic || (card.appearance?.subtitleItalic ?? inheritedSubtitleItalic)) ? .subheadline.italic() : .subheadline)
                            .foregroundStyle(quietInactive ? inactiveText : ((card.appearance?.cardTextColor ?? supportingTextColor)?.color ?? .secondary))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        }


                        if !labelsInFooter && !effectiveCompact && presentation == .standard && !cardLabels.isEmpty
                        {
                            ViewThatFits(in: .horizontal)
                            {
                                HStack(spacing: 5)
                                {
                                    ForEach(cardLabels.prefix(3))
                                    {
                                        label in
                                        KanbanLabelChip(label: label)
                                    }


                                    if cardLabels.count > 3
                                    {
                                        Text("+\(cardLabels.count - 3)")
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(.secondary)
                                    }
                                }

                                .fixedSize(horizontal: true, vertical: false)
                                Text("\(cardLabels.count) labels")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(1)

                    VStack(alignment: .trailing, spacing: labelsInFooter ? 8 : 4)
                    {
                        HStack(alignment: .top, spacing: 4)
                        {
                            if effectiveCompact
                            {
                                if restingCompact { inactiveExpansionControl }
                                else { cardActions }
                            }

                            ImportantItemIndicator(cardID: card.id)
                        }

                        if showsHeaderTimes
                        {
                            headerTimes
                        }
                    }
                    .padding(.trailing, foldClearance)
                }

                if !restingCompact
                {
                    CardPreviewSection { previewFooter }
                }
            }
            if inactiveStyle == .quietPaper { QuietCompletionTime(card: card) }
            if !restingCompact { ItemReactionPreview(card: card) }
            if inactiveStyle.compact && expandsInactivePreview && !collapsesAtFold { inactiveExpansionControl }

        }

        .fixedSize(horizontal: false, vertical: true)
        .padding(
            .horizontal,
            card.displayFormat == .picture && !effectiveCompact ? 0 : (effectiveCompact || presentation == .overview ? 8 : 12)
        )
        .padding(
            .top,
            card.displayFormat == .picture && !effectiveCompact
            ? 0 : (effectiveCompact ? 4 : (presentation == .overview ? 8 : 12))
        )
        .padding(
            .bottom,
            card.displayFormat == .picture && !effectiveCompact
            ? 0 : (effectiveCompact ? 4 : (presentation == .overview ? 8 : (labelsInFooter ? 8 : 12)))
        )
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(
            minHeight: (restingCompact || [.title, .text].contains(card.displayFormat)
                || (card.displayFormat == .picture && !effectiveCompact)
                || (!effectiveCompact && card.presentation == .note && noteExcerpt.isEmpty)) ? 0 : height, alignment: .top
        )
        .background
        {
            ZStack
            {
                if card.displayFormat != .title && card.displayFormat != .text
                {
                    Color(.systemBackground)
                }

                if ![.title, .text].contains(card.displayFormat) && (effectiveCompact || card.displayFormat != .picture),
                let tint = card.appearance?.cardBackground ?? cardBackground, tint != .neutral
                {
                    tint.color
                }
                StudioItemBackground(appearance: card.appearance, isNote: card.presentation == .note, preview: true)
                if inactiveStyle.paper { inactivePaper }
                completion.wash(for: card)
            }
        }
        .overlay(alignment: .leading)
        {
            completion.rail(for: card)
            if inactiveStyle == .sideRail
            {
                Capsule().fill(Color.gray.opacity(0.4)).frame(width: 3)
                    .padding(.vertical, 10).padding(.leading, 3).allowsHitTesting(false)
            }
        }
        .overlay
        {
            if card.isTitleChecked
            {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.secondary.opacity(0.18), lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .modifier(PaperCorner(fold: inactiveStyle == .quietPaper ? fold.wrappedValue : nil))
        .overlay(alignment: .topTrailing)
        {
            if collapsesAtFold
            {
                // Keep the full touch target outside the clipped paper shape.
                Button(action: toggleInactivePreview) {
                    Color.clear.frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Collapse Card preview")
                .accessibilityIdentifier("card.collapseAtFold")
            }
        }
        .shadow(
            color: .black.opacity(card.displayFormat == .title || card.displayFormat == .text ? 0 : (inactiveStyle.paper ? 0.05 : 0.10)), radius: 3,
            y: 2
        )
        .padding(.horizontal, 4)
        .modifier(CompletionMotion(checked: card.isTitleChecked))
        .onChange(of: card.isTitleChecked) { expandsInactivePreview = false }
        .alert("Edit completed item?", isPresented: $confirmsCompletedPreviewEdit)
        {
            Button("Edit item") { completedPreviewEditingApproved = true }
            Button("Cancel", role: .cancel) { }
        }
        message: { Text("This item is marked complete. Are you sure you want to make changes?") }
        .onDisappear { completedPreviewEditingApproved = false }
        .alert("Rename \(card.displayFormat.title)", isPresented: $isRenaming)
        {
            TextField("\(card.displayFormat.title) title", text: $renameDraft).textInputAutocapitalization(.sentences)

            Button("Cancel", role: .cancel)
            {
            }


            Button("Rename", action: renameCard)
            .disabled(trimmedRenameDraft.isEmpty)
        }
        message:
        {
            Text("Enter a new title for this \(card.displayFormat.title.lowercased())")
        }

        .confirmationDialog("Delete \(card.word)?", isPresented: $isConfirmingDelete, titleVisibility: .visible)
        {
            Button("Delete \(card.displayFormat.title)", role: .destructive, action: onDeleteCard)
            Button("Cancel", role: .cancel)
            {
            }
        }

        .sheet(isPresented: $isEditingInfo)
        {
            CardInfoEditorSheet(card: card)
            {
                title, subtitle, description in
                onUpdateCard(cardUpdated(title: title, subtitle: subtitle, description: description))
            }

            .databaseActivityOverlay()
        }
    }


    ///
    /// @fcn        KanbanCardView.previewFooter
    /// @brief      Present preview footer in KanbanCardView
    /// @details    Composes `HStack`, `ForEach` and `KanbanLabelChip` for KanbanCardView
    ///
    /// @return     (some View) preview footer view
    ///
    private var previewFooter: some View
    {
        HStack(alignment: .center, spacing: 4)
        {
            if labelsInFooter && !effectiveCompact && presentation == .standard
            {
                HStack(spacing: 5)
                {
                    ForEach(cardLabels)
                    {
                        label in
                        KanbanLabelChip(label: label)
                    }
                }
                .padding(.trailing, cardLabels.isEmpty ? 0 : 2)
            }

            ViewThatFits(in: .horizontal)
            {
                if !dynamicTypeSize.isAccessibilitySize
                {
                    HStack(spacing: 10)
                    {
                        cardBadges
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }


                VStack(alignment: .leading, spacing: 4)
                {
                    cardBadges
                }
            }

            .labelStyle(.titleAndIcon)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !effectiveCompact
            {
                cardActions
            }
        }
    }

    ///
    /// @fcn        KanbanCardView.toggleInactivePreview
    /// @brief      Toggle inactive preview
    /// @details    Uses `expandsInactivePreview.toggle`
    ///
    /// @return     (Void) No return value
    ///
    private func toggleInactivePreview()
    {
        withAnimation(inactiveReduceMotion ? nil : .easeInOut(duration: 0.2))
        { expandsInactivePreview.toggle() }
    }


    ///
    /// @fcn        KanbanCardView.inactiveExpansionControl
    /// @brief      Present inactive expansion control in KanbanCardView
    /// @details    Composes `Button` and `Image` for KanbanCardView
    ///
    /// @return     (some View) inactive expansion control view
    ///
    private var inactiveExpansionControl: some View
    {
        Button(action: toggleInactivePreview)
        {
            Image(systemName: expandsInactivePreview ? "chevron.up" : "chevron.down")
                .font(.caption).foregroundStyle(.secondary).frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(expandsInactivePreview ? "Collapse Card preview" : "Expand Card preview")
    }

    #if DEBUG
    @MainActor static var actionMenuProbe: (@MainActor (Int) -> Void)?
    #endif

    ///
    /// @fcn        KanbanCardView.cardActions
    /// @brief      Present card actions in KanbanCardView
    /// @details    Composes `CardPreviewSection` for KanbanCardView
    ///
    /// @return     (some View) card actions view
    ///
    private var cardActions: some View
    {
        CardPreviewSection { actionMenu }
    }

    ///
    /// @fcn        KanbanCardView.actionMenu
    /// @brief      Provide the card's archive, delete, rename, and edit actions
    /// @details    Builds the ellipsis menu and delegates each operation to the card callbacks
    ///
    /// @return     (some View) accessible card-action menu
    ///
    /// @post       Card state changes only after a selected action is invoked
    ///
    private var actionMenu: some View
    {
        Menu
        {
            #if DEBUG
            let _ = PerformanceStack.sample("week")
            let _ = Self.actionMenuProbe?(card.id)
            #endif
            if card.isTitleChecked && !completedPreviewEditingApproved
            {
                Button("Edit completed item", systemImage: "pencil") { confirmsCompletedPreviewEdit = true }
            }
            else
            {
            ItemDisplayFormatMenu(card: card, onUpdate: onUpdateCard)
            CardDestinationMenu(card: card)
            if !card.isSectionDivider
            {
                Toggle(
                    "Show reactions in previews",
                    isOn: Binding(
                        get:
                        {
                            card.showsReactionsInPreviews != false
                        },
                        set:
                        {
                            visible in

                            var updated =       /* Edited value to publish */
                                card

                            updated.showsReactionsInPreviews = visible

                            onUpdateCard(updated)
                        }))
                Toggle(
                    "Show due date in lists",
                    isOn: Binding(
                        get:
                        {
                            card.showsDueDateInList
                        },
                        set:
                        {
                            visible in

                            var updated =       /* Edited value to publish */
                                card

                            updated.showsDueDateInList = visible

                            onUpdateCard(updated)
                        }))
            }


            if card.coverAttachmentID != nil
            {
                Button("Remove Cover", systemImage: "photo.badge.minus")
                {
                    var updated = card          /* Card snapshot clearing the featured cover without removing attachments */

                    updated.coverAttachmentID = nil

                    onUpdateCard(updated)
                }
            }


            Button(action: onArchiveCard)
            {
                Label("Archive \(card.displayFormat.title)", systemImage: "archivebox")
            }


            Button(role: .destructive)
            {
                isConfirmingDelete = true
            }
            label:
            {
                Label("Delete \(card.displayFormat.title)", systemImage: "trash")
            }

            Button
            {
                renameDraft = card.word
                isRenaming = true
            }
            label:
            {
                Label("Rename \(card.displayFormat.title)", systemImage: "pencil")
            }

            Button
            {
                isEditingInfo = true
            }
            label:
            {
                Label("Update \(card.displayFormat.title) Info", systemImage: "slider.horizontal.3")
            }
            }
        }
        label:
        {
            Image(systemName: "ellipsis")
            .foregroundStyle(.secondary)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }

        .buttonStyle(.plain)
        .accessibilityLabel("\(card.displayFormat.title) actions")
        .disabled(card.isEditingLocked)
    }


    ///
    /// @fcn        KanbanCardView.cardBadges
    /// @brief      Build the card metadata badges selected in Board settings
    /// @details    Conditionally presents comment count, checklist progress, and due-date
    ///             indicators
    ///
    /// @return     (some View) zero or more enabled card badges
    ///
    /// @post       Card data and display settings remain unchanged
    ///
    @ViewBuilder
    private var cardBadges: some View           /* Card badges                                                     */
    {                                           /* Enabled discussion, checklist-progress, and due-date indicators */
        if card.isTitleChecked
        {
            let hasReflection = card.currentCompletion?.rating != nil
                || card.currentCompletion?.reflection != nil
            if hasReflection {
                Image(systemName: "text.bubble.fill").accessibilityLabel("Completed with reflection")
            }
        }

        if card.isEditingLocked
        {
            Label("Read-only", systemImage: "lock.fill")
        }

        if displaySettings.showCommentCounts && (!effectiveCompact || card.commentCount > 0)
        {
            Label("\(card.commentCount)", systemImage: "text.bubble")
        }


        if displaySettings.showChecklistProgress && (!effectiveCompact || !card.checklists.isEmpty)
        {
            if card.checklists.first?.style == .steps
            {
                LinkedStepsBadge(card: card)
            }
            else
            {
                Label("\(card.completedChecklistItems)/\(card.checklistItems.count)", systemImage: "checklist")
            }
        }


        if inactiveStyle != .quietPaper && displaySettings.showDueDateBadges && !showsHeaderTimes
        {
            ForEach(Array(card.scheduleBadges(on: listedOnDate).enumerated()), id: \.offset)
            {
                _, badge in
                if badge.title == "Expected" {
                    Label(badge.label, systemImage: badge.systemImage)
                        .foregroundStyle(Color.orange)
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .overlay(RoundedRectangle(cornerRadius: 6)
                            .stroke(.orange.opacity(0.65), style: StrokeStyle(lineWidth: 1, dash: [2, 3])))
                        .modifier(CardPreviewDateEditor(card: card, isStart: true, onUpdate: onUpdateCard))
                } else {
                    Label(badge.label, systemImage: badge.systemImage)
                    .foregroundStyle(
                        badge.systemImage == "calendar" ? Color.secondary : Color(red: 0.25, green: 0.60, blue: 0.90)
                    )
                    .padding(.horizontal, badge.systemImage == "calendar" ? 0 : 6)
                    .padding(.vertical, badge.systemImage == "calendar" ? 0 : 3)
                    .background(
                        badge.systemImage == "calendar" ? Color.clear : Color(red: 0.90, green: 0.96, blue: 1.0),
                        in: RoundedRectangle(cornerRadius: 5))
                    .modifier(CardPreviewDateEditor(card: card, isStart: badge.title.hasPrefix("Start"), onUpdate: onUpdateCard))
                }
            }
        }
    }
}


///
/// Presents a Card or Note in a denser focused List row
///
/// @section    Purpose
///     Changes visual density without converting the canonical record or replacing its metadata
///
struct SingleListNoteRow: View
{
    @Environment(\.inheritedSubtitleItalic) private var inheritedSubtitleItalic         /* Inherited subtitle styling */


    let card:      KanbanCard                           /* Card under consideration  */
    let onToggle:  ()              -> Void              /* Toggle item completion    */
    var onArchive: (()             -> Void)? = nil      /* Archive the selected item */
    var onDelete:  (()             -> Void)? = nil      /* Delete the selected item  */
    let onUpdateCard: (KanbanCard) -> Void              /* Update card callback      */
    @State private var confirmsCompletedArchive = false
    @State private var confirmsDelete = false           /* Confirms delete           */

    private var completion = CompletionAppearance()
    @Environment(\.inactiveCardSelection) private var selection
    @Environment(\.quietPaperFold) private var fold
    @Environment(\.colorScheme) private var inactiveScheme
    @State private var expandsInactive = false

    ///
    /// @fcn        SingleListNoteRow.inactiveStyle
    /// @brief      Resolve inactive style for SingleListNoteRow
    /// @details    Returns `completion.style.layout(for: card, inactiveDefault:
    ///             selection.wrappedValue)`
    ///
    /// @return     (InactiveCardStyle) inactive style
    ///
    private var inactiveStyle: InactiveCardStyle { completion.style.layout(for: card, inactiveDefault: selection.wrappedValue) }

    ///
    /// @fcn        SingleListNoteRow.compactInactive
    /// @brief      Check the compact inactive condition for SingleListNoteRow
    /// @details    Evaluates `inactiveStyle.compact && !expandsInactive`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var compactInactive: Bool { inactiveStyle.compact && !expandsInactive }

    ///
    /// @fcn        SingleListNoteRow.preview
    /// @brief      Resolve preview for SingleListNoteRow
    /// @details    Uses `card.subtitleOverride?.trimmingCharacters`, `subtitle.isEmpty` and
    ///             `PlanRichText.plain`
    ///
    /// @return     (String) preview
    ///
    private var preview: String         /* Prepared content preview */
    {
        let subtitle =                                                                          /* Supporting item text */
            card.subtitleOverride?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if !subtitle.isEmpty
        {
            return subtitle
        }

        return PlanRichText.plain(card.descriptionOverride ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }


    ///
    /// @fcn        SingleListNoteRow.dateText(_:kind:)
    /// @brief      Format a note date according to its date kind
    /// @details    Shows a calendar date, a time, or both without adding components absent from the
    ///             stored kind
    ///
    /// @param[in]  date  Represented date for the operation
    /// @param[in]  kind  Date, review, or collection kind selecting this operation's behavior
    ///
    /// @return     (String) date-only, time-only, or combined label matching the stored date kind
    ///
    private func dateText(_ date: Date, kind: CardDateKind) -> String
    {
        switch kind
        {
        case .date:
            date.formatted(date: .abbreviated, time: .omitted)
        case .time:
            date.formatted(date: .omitted, time: .shortened)
        case .dateAndTime:
            date.formatted(date: .abbreviated, time: .shortened)
        }
    }


    ///
    /// @fcn        SingleListNoteRow.body
    /// @brief      Build the single list note row interface
    /// @details    Includes “Inactive”, “Archive” and “Delete” in the rendered content
    ///
    /// @return     (some View) single list note row content
    ///
    var body: some View         /* Single List Note layout */
    {
        VStack(spacing: 0)
        {
            HStack(alignment: .top, spacing: 10)
            {
                if card.displayFormat == .note
                {
                    Image(systemName: "note.text").foregroundStyle(.secondary)
                    .frame(width: 36, height: 44).accessibilityHidden(true)
                }
                else
                {
                    CompletedItemMutationButton(card: card, action: onToggle, onOutcome: { value, note in
                        var updated = card
                        updated.setOutcome(value, note: note)
                        onUpdateCard(updated.recordingEdits(from: card))
                    })
                    {
                        CompletionMark(checked: card.isTitleChecked)
                        .frame(width: 36, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        card.isTitleChecked ? "Mark \(card.word) unfinished" :
                            "Mark \(card.word) complete"
                        )
                }

                VStack(alignment: .leading, spacing: 5)
                {
                    if card.closedWithoutCompletion
                    {
                        Text(card.outcome.title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    }
                    else if card.isInactive && !card.isTitleChecked && inactiveStyle != .quietPaper
                    {
                        Label("Inactive", systemImage: "pause.circle")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    Text(card.word).completedItemTitle(card.isTitleChecked, font: inactiveStyle.italic ? .body.weight(.medium).italic() : .body.weight(.medium), color: inactiveStyle.paper ? Color(.label).opacity(0.78) : (card.appearance?.bannerTitleColor ?? .primary))
                    .lineLimit(2)
                    .itemTitleBanner(card.appearance)
                    .accessibilityLabel(inactiveStyle == .quietPaper && !card.isTitleChecked && !card.closedWithoutCompletion ? "Inactive, \(card.word)" : card.word)
                    if !compactInactive && !preview.isEmpty
                    {
                        Text(preview)
                            .font(!(card.subtitleOverride ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                  && (inactiveStyle.italic || (card.appearance?.subtitleItalic ?? inheritedSubtitleItalic))
                                  ? .subheadline.italic() : .subheadline)
                            .foregroundStyle(.secondary).lineLimit(2)
                    }

                    if inactiveStyle == .quietPaper { QuietCompletionTime(card: card) }
                    if !compactInactive { ItemReactionPreview(card: card) }
                    if inactiveStyle != .quietPaper && card.showsDueDateInList
                    {
                        if card.startSchedule.isSet
                        {
                            Text((!card.finishSchedule.isSet ? "" : "Start · ")
                                 + (card.hasScheduleDetails ? card.startDateLabel : card.startDate.map { dateText($0, kind: card.startDateKind) } ?? ""))
                            .font(.caption).foregroundStyle(
                                .secondary)
                            .modifier(CardPreviewDateEditor(card: card, isStart: true, onUpdate: onUpdateCard))
                        }

                        if card.finishSchedule.isSet
                        {
                            Text((!card.startSchedule.isSet ? "" : "Due · ")
                                 + (card.hasScheduleDetails ? card.dueDateLabel : card.dueDate.map { dateText($0, kind: card.dueDateKind) } ?? ""))
                            .font(.caption).foregroundStyle(
                                .secondary)
                            .modifier(CardPreviewDateEditor(card: card, isStart: false, onUpdate: onUpdateCard))
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                if !compactInactive, let cover = card.coverAttachment,
                let url = CardAttachmentStore.imageURL(for: cover),
                let image = UIImage(contentsOfFile: url.path)
                {
                    Image(uiImage: image).resizable().scaledToFill().frame(width: 64, height: 64)
                    .clipped().clipShape(RoundedRectangle(cornerRadius: 6))
                    .modifier(CardPhotoReviewTarget(attachment: cover))
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            if inactiveStyle.compact
            {
                Button(expandsInactive ? "Show less" : "Show details", systemImage: expandsInactive ? "chevron.up" : "chevron.down")
                { expandsInactive.toggle() }
                .buttonStyle(.borderless).font(.caption).padding(.horizontal, 12)
            }
            Divider().padding(.leading, 58)
        }
        .background {
            if inactiveStyle.paper
            {
                inactiveScheme == .dark ? Color(red: 0.19, green: 0.18, blue: 0.16)
                    : Color(red: 0.98, green: 0.96, blue: 0.92)
            }
            else { StudioItemBackground(appearance: card.appearance, isNote: true, preview: true) }
            completion.wash(for: card)
        }
        .overlay(alignment: .leading) {
            completion.rail(for: card)
            if inactiveStyle == .sideRail { Capsule().fill(.gray.opacity(0.4)).frame(width: 3).padding(.vertical, 8) }
        }
        .modifier(PaperCorner(fold: inactiveStyle == .quietPaper ? fold.wrappedValue : nil))
        .modifier(CompletionMotion(checked: card.isTitleChecked))
        .onChange(of: card.isTitleChecked) { expandsInactive = false }
        .contentShape(Rectangle())
        .contextMenu
        {
            if let onArchive
            {
                Button("Archive", systemImage: "archivebox")
                {
                    if card.isTitleChecked { confirmsCompletedArchive = true }
                    else { onArchive() }
                }
            }

            if onDelete != nil
            {
                Button("Delete", systemImage: "trash", role: .destructive)
                {
                    confirmsDelete = true
                }
            }
        }
        .alert("Change completed item?", isPresented: $confirmsCompletedArchive)
        {
            Button("Archive") { if !card.isEditingLocked { onArchive?() } }
            Button("Cancel", role: .cancel) { }
        }
        message: { Text("This item is marked complete. Are you sure you want to archive it?") }
        .confirmationDialog("Delete \(card.word)?", isPresented: $confirmsDelete, titleVisibility: .visible)
        {
            Button("Delete", role: .destructive)
            {
                onDelete?()
            }

            Button("Cancel", role: .cancel)
            {
            }
        }
        message:
        {
            Text("Permanently deletes this item and its details. This cannot be undone")
        }
    }
}


///
/// Keep workspace changes local to the badge, outside the row's interaction state.
///
/// @section    Purpose
///     Show linked-step information without opening the checklist
///
private struct LinkedStepsBadge: View
{
    let card: KanbanCard
    @Environment(\.planningCalendarAccess) private var access

    @Environment(\.cardMovementSource) private var source
    @Environment(\.planningDisplayedWeekKey) private var weekKey

    ///
    /// @fcn        LinkedStepsBadge.body
    /// @brief      Build the linked steps badge interface
    /// @details    Composes `Label` for LinkedStepsBadge
    ///
    /// @return     (some View) linked steps badge content
    ///
    var body: some View
    {
        let owner = source ?? access?.document.weeks.first {
            $0.startKey == (weekKey ?? access?.document.currentWeekKey)
        }?.id
        Label("\(card.stepCompletionCount(using: access, owner: owner))/\(card.checklistItems.count)", systemImage: "checklist")
    }
}

///
/// Completion appearance
///
/// @section    Purpose
///     Choose how a completion state is drawn
///
struct CompletionAppearance: DynamicProperty
{
    @AppStorage(CompletedCardDisplay.styleKey) private var legacyEnabled = true
    @AppStorage(CompletedCardStyle.key) private var stored = ""

    ///
    /// @fcn        CompletionAppearance.style
    /// @brief      Resolve style for CompletionAppearance
    /// @details    Returns `.preference(stored, legacyEnabled: legacyEnabled)`
    ///
    /// @return     (CompletedCardStyle) style
    ///
    var style: CompletedCardStyle { .preference(stored, legacyEnabled: legacyEnabled) }

    ///
    /// @fcn        CompletionAppearance.wash(for:)
    /// @brief      Present wash in CompletionAppearance
    /// @details    Composes `Color` and `EmptyView` for CompletionAppearance
    ///
    /// @param[in]  card  Card to process
    ///
    /// @return     (some View) wash view
    ///
    @ViewBuilder func wash(for card: KanbanCard) -> some View {
        if CompletedCardDisplay.hides(card, enabled: true) {
            switch style {
            case .sageCompact, .sage: CompletionMark.sage.opacity(0.14)
            case .paper: Color(red: 0.79, green: 0.65, blue: 0.43).opacity(0.14)
            default: EmptyView()
            }
        }
    }


    ///
    /// @fcn        CompletionAppearance.rail(for:)
    /// @brief      Present rail in CompletionAppearance
    /// @details    Composes `Capsule` for CompletionAppearance
    ///
    /// @param[in]  card  Card to process
    ///
    /// @return     (some View) rail view
    ///
    @ViewBuilder func rail(for card: KanbanCard) -> some View {
        if style == .rail && CompletedCardDisplay.hides(card, enabled: true) {
            Capsule().fill(CompletionMark.sage).frame(width: 3)
                .padding(.vertical, 10).padding(.leading, 3).allowsHitTesting(false)
        }
    }
}

///
/// Completion mark
///
/// @section    Purpose
///     Display the current outcome at the checkbox
///
struct CompletionMark: View
{
    static let sage = Color(red: 0.23, green: 0.49, blue: 0.38)
    let checked: Bool
    var openColor: Color = .secondary
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .headline) private var size: CGFloat = 17

    ///
    /// @fcn        CompletionMark.body
    /// @brief      Build the completion mark interface
    /// @details    Composes `RoundedRectangle`, `Path` and `CGPoint` for CompletionMark
    ///
    /// @return     (some View) completion mark content
    ///
    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(checked ? Self.sage : Color.clear)
            .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(checked ? Self.sage : openColor, lineWidth: 1.6) }
            .overlay {
                Path { path in
                    path.move(to: CGPoint(x: size * 0.22, y: size * 0.52))
                    path.addLine(to: CGPoint(x: size * 0.43, y: size * 0.73))
                    path.addLine(to: CGPoint(x: size * 0.79, y: size * 0.28))
                }
                .trim(from: 0, to: checked ? 1 : 0)
                .stroke(.white, style: StrokeStyle(lineWidth: size * 0.12, lineCap: .round, lineJoin: .round))
            }
            .frame(width: size, height: size)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: checked)
    }
}

///
/// Completion motion
///
/// @section    Purpose
///     Coordinate the visual response to a change in completion
///
struct CompletionMotion: ViewModifier
{
    let checked: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    ///
    /// @fcn        CompletionMotion.body(content:)
    /// @brief      Apply the completion motion modifier
    /// @details    Uses `animation`, `easeInOut` and `delay`
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) completion motion content
    ///
    func body(content: Content) -> some View {
        content
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.34).delay(0.12), value: checked)
            .sensoryFeedback(.impact(weight: .light), trigger: checked) { old, new in !old && new }
    }
}

///
/// @fcn        holdCompletionRow(_:in:reduceMotion:)
/// @brief      Keep the existing row in the projection just long enough to acknowledge a tap. The
///             caller still performs the normal mutation immediately
/// @details    Requires `!reduceMotion, pending.wrappedValue.insert(id).inserted` before continuing
///
/// @param[in]  id            Identifier of the target
/// @param[in]  pending       Pending (Binding<Set<ID>>)
/// @param[in]  reduceMotion  Reduce motion (Bool)
///
/// @return     (Void) No return value
///
@MainActor
func holdCompletionRow<ID: Hashable & Sendable>(_ id: ID, in pending: Binding<Set<ID>>, reduceMotion: Bool) {
    guard !reduceMotion, pending.wrappedValue.insert(id).inserted else { return }
    Task { @MainActor in
        try? await Task.sleep(for: .milliseconds(230))
        withAnimation(.easeInOut(duration: 0.26)) { _ = pending.wrappedValue.remove(id) }
    }
}


extension EnvironmentValues {
    @Entry var inactiveCardSelection: Binding<String> = .constant(InactiveCardStyle.quietPaper.rawValue)
    @Entry var quietPaperFold: Binding<PaperFold> = .constant(.natural)
}

///
/// Read preferences once for the workspace instead of loading a profile in every row.
///
/// @section    Purpose
///     Select which items receive the inactive treatment
///
struct InactiveAppearanceScope: ViewModifier {
    @AppStorage private var selected: String
    @AppStorage private var fold: PaperFold

    ///
    /// @fcn        InactiveAppearanceScope.init(profile:defaults:)
    /// @brief      Initialize InactiveAppearanceScope
    /// @details    Uses `defaults.string` and `PaperFold.key`
    ///
    /// @param[in]  profile   Profile (UUID?)
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (InactiveAppearanceScope) Initialized instance
    ///
    init(profile: UUID?, defaults: UserDefaults = .standard) {
        let key = InactiveCardStyle.preferenceKey
        let fallback = defaults.string(forKey: key) ?? InactiveCardStyle.quietPaper.rawValue
        _selected = AppStorage(wrappedValue: fallback, key + "." + (profile?.uuidString ?? "guest"))
        _fold = AppStorage(wrappedValue: .natural, PaperFold.key(for: profile))
    }


    ///
    /// @fcn        InactiveAppearanceScope.body(content:)
    /// @brief      Apply the inactive appearance scope modifier
    /// @details    Returns `content.environment(\.inactiveCardSelection, $selected)
    ///             .environment(\.quietPaperFold, $fold)`
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) inactive appearance scope content
    ///
    func body(content: Content) -> some View {
        content.environment(\.inactiveCardSelection, $selected)
            .environment(\.quietPaperFold, $fold)
    }
}

///
/// Paper cut
///
/// @section    Purpose
///     Shape the cutout beneath a folded corner
///
private struct PaperCut: Shape {
    var size: CGFloat

    ///
    /// @fcn        PaperCut.animatableData
    /// @brief      Resolve animatable data for PaperCut
    /// @details    Sets `size` before returning
    ///
    /// @return     (CGFloat) animatable data
    ///
    var animatableData: CGFloat {
        get { size }
        set { size = newValue }
    }

    ///
    /// @fcn        PaperCut.path(in:)
    /// @brief      Resolve path for PaperCut
    /// @details    Uses `path.move`, `path.addLine` and `path.closeSubpath`
    ///
    /// @param[in]  rect  Drawing bounds
    ///
    /// @return     (Path) path
    ///
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: rect.origin)
            path.addLine(to: CGPoint(x: rect.maxX - size, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + size))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

///
/// Paper flap
///
/// @section    Purpose
///     Draw the folded portion of the Card
///
private struct PaperFlap: Shape {
    ///
    /// @fcn        PaperFlap.path(in:)
    /// @brief      Resolve path for PaperFlap
    /// @details    Uses `path.move`, `path.addLine` and `path.addQuadCurve`
    ///
    /// @param[in]  rect  Drawing bounds
    ///
    /// @return     (Path) path
    ///
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: rect.origin)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX + 3, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - 3),
                              control: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

///
/// Paper corner
///
/// @section    Purpose
///     Show the corner affordance on a folded Card
///
struct PaperCorner: ViewModifier {
    let fold: PaperFold?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    ///
    /// @fcn        PaperCorner.body(content:)
    /// @brief      Apply the paper corner modifier
    /// @details    Composes `Color`, `PaperFlap` and `LinearGradient` for PaperCorner
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) paper corner content
    ///
    func body(content: Content) -> some View {
        if let fold {
            let size = fold.size
            let dark = scheme == .dark
            let base = dark ? Color(red: 0.31, green: 0.29, blue: 0.25) : Color(red: 0.90, green: 0.86, blue: 0.79)
            let gold = dark ? Color(red: 0.52, green: 0.40, blue: 0.24) : Color(red: 0.91, green: 0.77, blue: 0.54)
            let tint = fold == .warm ? gold : base
            let highlight = fold == .whisper ? tint : (dark ? Color(white: 0.44) : Color(red: 1, green: 0.98, blue: 0.92))
            content.overlay(alignment: .topTrailing) {
                PaperFlap()
                    .fill(LinearGradient(colors: [highlight, tint], startPoint: .bottomLeading, endPoint: .topTrailing))
                    .frame(width: size, height: size)
                    .shadow(color: .black.opacity(fold == .whisper ? 0 : 0.15), radius: 1.3, x: -0.7, y: 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .clipShape(PaperCut(size: size))
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: fold)
        } else {
            content
        }
    }
}

///
/// Quiet completion time
///
/// @section    Purpose
///     Present completion timing in the compact Card treatment
///
private struct QuietCompletionTime: View {
    let card: KanbanCard

    ///
    /// @fcn        QuietCompletionTime.body
    /// @brief      Build the quiet completion time interface
    /// @details    Composes `Text` for QuietCompletionTime
    ///
    /// @return     (some View) quiet completion time content
    ///
    var body: some View {
        if let date = card.currentCompletion?.completedAt {
            Text("Completed \(date.formatted(date: .abbreviated, time: .shortened))")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
