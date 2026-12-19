// --------------------------------------------------------------------------------------------------
// @file       CardSectionRendering.swift
// @brief      Card detail toolbar and section rendering
// @details    Selects retained section content and contextual controls, using the existing scroll
//             and synchronization context
//
// --------------------------------------------------------------------------------------------------
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers


///
/// CardDetailView behavior grouped separately from stored view state
///
/// @section    Purpose
///     Keep owner-scoped operations with the existing view while retaining its state and lifecycle
///
extension CardDetailView
{
    ///
    /// @fcn        CardDetailView.noteToolbar(using:)
    /// @brief      Build the Note editor's persistent lower toolbar
    /// @details    Provides Back, Details, Attachments, text sharing, and Add actions while
    ///             retaining accessible labels and minimum touch targets
    ///
    /// @param[in]  scrollProxy  Scroll proxy used to reveal editor and Details content
    ///
    /// @return     (some View) accessible bottom toolbar for Note editing
    ///
    func noteToolbar(using scrollProxy: ScrollViewProxy) -> some View
    {
        HStack(spacing: 0)
        {
            Button
            {
                dismissEditing()
                closeDetail()
            }
            label:
            {
                Image(systemName: "chevron.left")
            }
            .accessibilityLabel("Back to previous view")
            .accessibilityIdentifier("note.back")

            Spacer(minLength: 0)

            if !isEditingLocked && !requiresCompletedEditConfirmation
            {
                Button
                {
                    dismissEditing()
                    showsNoteDetails.toggle()

                    let target =        /* Target under consideration */
                    showsNoteDetails
                    ? "note.detailsStart"
                    : "plenact.noteEditor"      /* Scroll anchor selected by Note detail visibility */

                    DispatchQueue.main.async
                    {
                        withAnimation(.easeInOut)
                        {
                            scrollProxy.scrollTo(target, anchor: .top)
                        }
                    }
                }
                label:
                {
                    Image(systemName: showsNoteDetails ? "info.circle.fill" : "info.circle")
                }
                .accessibilityLabel(showsNoteDetails ? "Hide Note details" : "Show Note details")
                .accessibilityIdentifier("note.details")

                Spacer(minLength: 0)

                Button
                {
                    dismissEditing()

                    activeSheet = .noteAttachments
                }
                label:
                {
                    Image(systemName: "paperclip")
                }
                .accessibilityLabel("Note attachments")
                .accessibilityValue("\(attachments.count) attachments")
                .accessibilityIdentifier("note.attachments")

                Spacer(minLength: 0)
            }


            ShareLink(item: NoteTextSharing.text(for: workingCardSnapshot), subject: Text(titleText))
            {
                Image(systemName: "square.and.arrow.up")
            }
            .accessibilityLabel("Share Note text")
            .accessibilityHint(
                """
                Shares the title, body, and attached web links. Does not include photos, videos, \
                or Details
                """
            )
            .accessibilityIdentifier("note.share")

            Spacer(minLength: 0)

            if !isEditingLocked && !requiresCompletedEditConfirmation
            {
                addMenu(using: scrollProxy)
            }
        }
        .font(.title2)
        .buttonStyle(NoteToolbarButtonStyle())
        .tint(Color.primary.opacity(0.8))
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .accessibilityIdentifier("note.bottomToolbar")
    }


    ///
    /// @fcn        CardDetailView.cardSection(_:using:)
    /// @brief      Render one configured Card detail section
    /// @details    Selects the section-specific content and actions from the current working
    ///             snapshot, using the scroll proxy when additions need to be revealed
    ///
    /// @param[in]  section      Card section whose retained content and controls should be rendered
    /// @param[in]  scrollProxy  Detail scroll proxy used to reveal newly requested content
    ///
    /// @return     (some View) requested detail section
    ///
    @ViewBuilder
    func cardSection(_ section: CardSection, using scrollProxy: ScrollViewProxy) -> some View
    {
        switch section
        {
        case .quickActions:
            DetailSection(title: "Quick Actions", collapsible: true, showsBackground: !showsArtworkBehindSections)
            {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8)
                {
                    ActionTile(
                        title: "Add Checklist", icon: "checklist", color: .green,
                        showsBackground: !showsArtworkBehindSections,
                        action:
                        {
                            addChecklist(using: scrollProxy)
                        })
                    ActionTile(
                        title: "Add Attachment", icon: "paperclip", color: .cyan,
                        showsBackground: !showsArtworkBehindSections,
                        action:
                        {
                            activeSheet = .attachmentSources
                        }
                    )
                    ActionTile(title: "Members", icon: "person.2", color: .purple,
                        showsBackground: !showsArtworkBehindSections, action:
                        {
                            activeSheet = .members
                        })
                }
            }


        case .media:
            if presentation == .card, displayFormat != .picture,
               sectionLayout.hidesCover != true, let cover = workingCardSnapshot.coverAttachment
            {
                DetailSection(title: "Cover image", collapsible: true,
                              showsBackground: !showsArtworkBehindSections,
                              expansionRequest: sectionExpansionRequests[.media, default: 0])
                {
                    selectedCoverPreview(cover)
                    .accessibilityIdentifier("card.selectedCoverPreview")
                }
                .accessibilityIdentifier("card.coverSection")
            }


            if presentation == .card
            {
                let visibleAttachments = workingCardSnapshot    /* Visible attachments                          */
                .attachmentsExcludingCover                      /* Gallery records excluding the featured cover */

                if !visibleAttachments.isEmpty || workingCardSnapshot.headerAttachment != nil
                {
                    attachmentGallery(visibleAttachments)
                }
            }


        //****************************************************************************//
        // SECTION: Description                                                       //
        //                                                                            //
        //          Presents humorous context assoc with selected card. Text expands  //
        //          vertically so the complete description remains readable           //
        //****************************************************************************//

        case .description:
            if presentation == .card
            {
                DetailSection(title: "Description", collapsible: true, showsBackground: !showsArtworkBehindSections,
                              expansionRequest: sectionExpansionRequests[.description, default: 0])
                {
                    RichTextEditor(
                        placeholder: "Description", text: descriptionEditingBinding,
                        focus: richTextFocusBinding(for: .description),
                        onCommitEdit: { _ = flushTextEdits() }
                    )
                    .onChange(of: descriptionText)
                    {
                        scheduleTextSave()
                    }
                }
            }


        //****************************************************************************//
        // SECTION: Details                                                           //
        //                                                                            //
        //          Presents selected card's dates, labels & meta in aligned rows     //
        //****************************************************************************//

        case .details:
            DetailSection(title: "Details", collapsible: true, showsBackground: !showsArtworkBehindSections,
                              expansionRequest: sectionExpansionRequests[.details, default: 0])
            {
                CardLocationRow(location: location,
                    optionCount: CardLocationChoices.values(active: location, alternatives: locationOptions).count,
                    canEdit: !isEditingLocked)
                {
                    activeSheet = .location
                }
                if location != nil || !isEditingLocked
                {
                    Divider()
                }

                if !isEditingLocked && !requiresCompletedEditConfirmation
                {
                    Button { activeSheet = .planReminder }
                    label: { Label("Reminder & Alarm", systemImage: "bell.badge") }
                    .frame(minHeight: 44)
                    Divider()
                }
                if startDate != nil || startIntent.isFlexible
                {
                    dateRow(for: .start)
                    Divider()
                }


                if dueDate != nil || finishIntent.isFlexible
                {
                    dateRow(for: .due)
                    Divider()
                }


                if selectedLabels.isEmpty
                {
                    Button
                    {
                        activeSheet = .labels
                    }
                    label:
                    {
                        HStack(spacing: 10)
                        {
                            Image(systemName: "tag")
                                .frame(width: 22)
                                .foregroundStyle(.secondary)
                            Text("Labels")
                            Spacer()
                            Text("Add labels").foregroundStyle(.secondary)
                        }
                        .font(.subheadline)
                        .padding(.vertical, 5)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Edit card labels")
                    Divider()
                }

                Button
                {
                    activeSheet = .members
                }
                label:
                {
                    HStack(spacing: 12)
                    {
                        if members.isEmpty
                        {
                            Image(systemName: "person")
                            .frame(width: 22)
                            .foregroundStyle(.secondary)
                        }
                        else
                        {
                            HStack(spacing: -5)
                            {
                                ForEach(Array(members.enumerated()), id: \.offset)
                                {
                                    _, member in

                                    Image(systemName: "person.crop.circle.fill")
                                    .foregroundStyle(memberIconColor(for: member.displayName))
                                }
                            }

                            .frame(minWidth: 22, alignment: .leading)
                        }


                        Text("Members")

                        Spacer()

                        Text(members.isEmpty ? "Add members" : members.map(\.displayName).joined(separator:
                            ", "
                        ))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    }

                    .font(.subheadline)
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
                }

                .buttonStyle(.plain)
                .accessibilityLabel("Edit assigned members")
            }


        //****************************************************************************//
        // SECTION: Checklists                                                        //
        //                                                                            //
        //          Presents card's checklist groups & completion state. Checklist    //
        //          creation & deletion update the local collection rendered here     //
        //****************************************************************************//

        case .checklists:
            DetailSection(
                title: "Checklists", collapsible: true, showsBackground: !showsArtworkBehindSections,
                expansionRequest: sectionExpansionRequests[.checklists, default: 0], trailing:
                    "plus",
                trailingAction:
                {
                    addChecklist(using: scrollProxy)
                }
            )
            {
                let workspace = stepWorkspace
                StepParents(parents: workspace?.parents ?? [])
                ForEach(checklists)
                {
                    checklist in
                    checklistBlock(for: checklist, workspace: workspace)
                }
            }


        //****************************************************************************//
        // SECTION: Activity                                                          //
        //                                                                            //
        //          Presents the recent events associated with the selected card      //
        //****************************************************************************//

        case .activity:
            VStack(alignment: .leading, spacing: 10)
            {
                HStack
                {
                    Text("Activity")
                    .font(.headline)

                    Spacer()

                    Menu
                    {
                        if lastSavedHistoryCard.visibleCompletionActivity.count
                            < lastSavedHistoryCard.completionActivity.count
                        {
                            Button("Show hidden completion entries", systemImage: "eye")
                            {
                                restoreCompletionActivity()
                            }
                            .disabled(isEditingLocked)
                        }
                        Picker("Show", selection: $activityFilter)
                        {
                            ForEach(ActivityFilter.allCases)
                            {
                                filter in
                                Text(filter.title).tag(filter)
                            }
                        }
                    }
                    label:
                    {
                        Image(systemName: "gearshape")
                        .foregroundStyle(.secondary)
                    }

                    .accessibilityLabel("Activity options")
                    SectionCollapseButton(title: "Activity", isCollapsed: $isActivityCollapsed)
                }


                if !isActivityCollapsed
                {
                    if activityFilter != .comments
                    {
                        ForEach(lastSavedHistoryCard.visibleCompletionActivity)
                        { entry in
                            CompletionActivityRow(entry: entry)
                            {
                                _ = hideCompletionActivity(entry.id)
                            }
                        }
                    }
                    if activityFilter != .cardActivity
                    {
                        ForEach(comments)
                        {
                            comment in
                            CommentActivityRow(
                                comment: comment,
                                memberColor: memberIconColor(for: comment.author)
                            )
                            {
                                deleteComment(with: comment.id)
                            }
                        }
                    }


                    if activityFilter != .comments
                    {
                        ForEach(GeneratedActivity.allCases.filter
                            {
                                !dismissedActivityIDs.contains($0.id)
                            })
                        {
                        activity in
                            ActivityRow(
                                text: activity.text(for: card, actorName: currentUserName),
                                actorColor: memberIconColor(for: currentUserName)
                            )
                            {
                                dismissGeneratedActivity(activity)
                            }
                        }
                    }
                }
            }
            .padding(16)
            .overlay(alignment: .bottom)
            {
                Divider()
            }


            HStack(alignment: .bottom, spacing: 10)
            {
                Image(systemName: "person.crop.circle.fill")
                .font(.title2)
                .foregroundStyle(memberIconColor(for: currentUserName))

                RichTextEditor(
                    placeholder: "Comment...", text: $commentDraft,
                    focus: richTextFocusBinding(for: .comment), minimumHeight: 24, verticalInset: 2
                )
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
                .background(.background)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                Button(action: postComment)
                {
                    Image(systemName: "paperplane.fill")
                    .font(.body.weight(.semibold))
                }

                .disabled(PlanRichText.plain(commentDraft).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Post comment")
            }

            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(height: isActivityCollapsed ? 0 : nil)
            .clipped()
            .opacity(isActivityCollapsed ? 0 : 1)
            .allowsHitTesting(!isActivityCollapsed)
            .accessibilityHidden(isActivityCollapsed)
        }
    }
}


/// Presentation-only completion policy; never rewrites saved section visibility or item content
@MainActor
enum CompletedCardSectionPolicy
{
    static let key = "Plenact.CompletedCards.hideEmptySections"

    /// @brief Enable the calmer completed layout by default, without writing a preference on read
    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool
    {
        defaults.object(forKey: key) as? Bool ?? true
    }

    /// @brief Keep configured order while suppressing only empty sections of a completed Card
    /// @details Retained Activity keeps its options and hidden-row restoration reachable
    static func sections(for card: KanbanCard, layout: CardSectionLayout, enabled: Bool,
                         hasAdditionalActivity: Bool = false) -> [CardSection]
    {
        guard enabled, card.isTitleChecked, card.presentation == .card, !card.isSectionDivider
        else { return layout.sections }
        return layout.sections.filter { section in
            switch section
            {
            case .quickActions:
                return false // Creation controls have no retained section content
            case .description:
                return !PlanRichText.plain(card.funParagraph)
                    .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            case .checklists:
                return !card.checklists.isEmpty
            case .media:
                return card.headerAttachment != nil || !card.attachmentsExcludingCover.isEmpty
                    || (layout.hidesCover != true && card.coverAttachment != nil)
            case .details:
                return card.startSchedule.isSet || card.finishSchedule.isSet
                    || CardLocation.normalized(card.location) != nil
                    || card.locationOptions?.isEmpty == false
                    || !card.labelIDs.isEmpty || !card.members.isEmpty
            case .activity:
                return hasAdditionalActivity || !card.comments.isEmpty
                    || !card.completionActivity.isEmpty
            }
        }
    }
}


/// Reveal newly added content without changing the user's saved Layout choices
@MainActor
enum CardContentExpansionPolicy
{
    static let key = "Plenact.Cards.expandSectionsOnAdd"

    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool
    {
        defaults.object(forKey: key) as? Bool ?? true
    }

    static func sections(before: KanbanCard, after: KanbanCard, enabled: Bool) -> Set<CardSection>
    {
        guard enabled, before.id == after.id else { return [] }
        var result: Set<CardSection> = []
        if after.checklists.contains(where: { checklist in
            guard let previous = before.checklists.first(where: { $0.id == checklist.id }) else { return true }
            let oldIDs = Set(previous.items.map(\.id))
            return checklist.items.contains { !oldIDs.contains($0.id) }
        }) { result.insert(.checklists) }

        let oldAttachments = Set((before.attachments ?? []).map(\.id))
        if (after.attachments ?? []).contains(where: { !oldAttachments.contains($0.id) })
            || (after.coverAttachmentID != nil && after.coverAttachmentID != before.coverAttachmentID)
        { result.insert(.media) }

        let oldDescription = PlanRichText.plain(before.descriptionOverride ?? "")
        let newDescription = PlanRichText.plain(after.descriptionOverride ?? "")
        if oldDescription != newDescription,
           !newDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        { result.insert(.description) }

        if after.labelIDs.contains(where: { !before.labelIDs.contains($0) })
            || after.members.contains(where: { !before.members.contains($0) })
            || (after.startSchedule.isSet && after.startSchedule != before.startSchedule)
            || (after.finishSchedule.isSet && after.finishSchedule != before.finishSchedule)
            || (after.location?.isEmpty == false && after.location != before.location)
            || (after.locationOptions ?? []).contains(where: { !(before.locationOptions ?? []).contains($0) })
        { result.insert(.details) }

        let oldComments = Set(before.comments.map(\.id))
        if after.comments.contains(where: { !oldComments.contains($0.id) })
            || (after.completionEvents ?? []).contains(where: { event in
                guard let previous = before.completionEvents?.first(where: { $0.id == event.id }) else { return true }
                return (event.rating != nil && event.rating != previous.rating)
                    || (event.reflection?.isEmpty == false && event.reflection != previous.reflection)
            })
        { result.insert(.activity) }
        return result
    }
}
