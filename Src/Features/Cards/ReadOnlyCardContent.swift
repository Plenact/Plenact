// --------------------------------------------------------------------------------------------------
// @file       ReadOnlyCardContent.swift
// @brief      Locked Card and Note reading surfaces
// @details    Displays retained writing, media, and nested checklist context without installing
//             content editing controls
//
// --------------------------------------------------------------------------------------------------
import Observation
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers


///
/// Presents locked Card and Note content for reading
///
/// @section    Purpose
///     Displays retained sections and attachments without editing controls and optionally explains
///     how an editable lock can be removed
///
struct ReadOnlyCardContent: View
{
    @Environment(\.inheritedSubtitleItalic) private var inheritedSubtitleItalic         /* Inherited subtitle styling */


    let card:             KanbanCard                    /* Card under consideration    */
    let labels:           LabelLibrary                  /* Available label definitions */
    let onOpenAttachment: (KanbanAttachment) -> Void    /* Open attachment callback    */
    var showsUnlockHint = true                          /* Unlock Hint visibility      */
    var showsReadOnlyBadge = true                        /* Read-only status visibility */
    var onRequestEdit: (() -> Void)? = nil

    var body: some View         /* Read Only Card Content layout */
    {
        ScrollView
        {
            VStack(alignment: .leading, spacing: 18)
            {
                if let onRequestEdit
                {
                    HStack
                    {
                        Label("Completed", systemImage: "checkmark.circle")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Edit item", action: onRequestEdit)
                            .accessibilityIdentifier("card.completed.edit")
                    }
                    Text("Confirm before making changes to this completed item")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if showsReadOnlyBadge
                {
                    Label("Read-only", systemImage: "lock.fill")
                    .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    .accessibilityIdentifier("card.editingLocked")
                }
                if showsUnlockHint
                {
                    Text("Use Unlock editing in the actions menu to make changes")
                    .font(.caption).foregroundStyle(.secondary)
                }

                SlideableHeaderText(text: card.word).completedItemTitle(card.isTitleChecked, font: .title2.bold(), color: card.appearance?.bannerTitleColor ?? .primary)
                    .itemTitleBanner(card.appearance)
                    .onTapGesture { onRequestEdit?() }
                if !card.subtitle.isEmpty
                {
                    Text(card.subtitle)
                        .font((card.appearance?.subtitleItalic ?? inheritedSubtitleItalic) ? .body.italic() : .body)
                        .foregroundStyle(.secondary)
                }

                if let created = card.createdAt
                {
                    NoteCreationDateLabel(createdAt: created)
                }

                if card.sectionLayout?.hidesCover != true, let cover = card.coverAttachment
                {
                    DetailSection(title: "Cover image", collapsible: true)
                    {
                        Button
                        {
                            onOpenAttachment(cover)
                        }
                        label:
                        {
                            CardCoverPreview(attachment: cover)
                        }
                        .buttonStyle(.plain).accessibilityLabel("View cover")
                    }
                }

                let body =                                                                              /* Note or description text */
                    card.descriptionText

                if !PlanRichText.plain(body).isEmpty
                {
                    Text(PlanRichText.display(body)).textSelection(.enabled)
                        .onTapGesture { onRequestEdit?() }
                }

                CardLocationRow(location: card.location,
                    optionCount: CardLocationChoices.values(active: card.location,
                        alternatives: card.locationOptions ?? []).count)

                if card.startSchedule.isSet
                {
                    Label("Start: " + card.startDateLabel, systemImage: "calendar")
                }

                if card.finishSchedule.isSet
                {
                    Label("Due: " + card.dueDateLabel, systemImage:
                        "calendar.badge.clock"
                    )
                }

                if !card.checklists.isEmpty
                {
                    Divider()
                    ReadOnlyChecklistContent(checklists: card.checklists)
                }

                if !card.labelIDs.isEmpty
                {
                    Text("Labels").font(.headline)
                    ForEach(labels.labels.filter
                        {
                            card.labelIDs.contains($0.id)
                        })
                    {
                        KanbanLabelChip(label: $0)
                    }
                }

                if !card.members.isEmpty
                {
                    Text("Members").font(.headline)
                    ForEach(card.members)
                    {
                        Text($0.displayName)
                    }
                }

                if !(card.attachmentsExcludingCover).isEmpty
                {
                    Text("Attachments").font(.headline)
                    ScrollView(.horizontal)
                    {
                        HStack
                        {
                            ForEach(card.attachmentsExcludingCover)
                            {
                                attachment in
                                if let url = attachment.url
                                {
                                    Link(destination: url)
                                    {
                                        CardAttachmentThumbnail(attachment: attachment)
                                    }
                                }
                                else
                                {
                                    Button
                                    {
                                        onOpenAttachment(attachment)
                                    }
                                    label:
                                    {
                                        CardAttachmentThumbnail(attachment: attachment)
                                    }
                                    .buttonStyle(.plain).accessibilityLabel("View attachment")
                                }
                            }
                        }
                    }
                }

                ItemReactionPreview(card: card)
                if !card.comments.isEmpty
                {
                    Divider()
                    Text("Comments").font(.headline)
                    ForEach(card.comments)
                    {
                        comment in
                        VStack(alignment: .leading, spacing: 4)
                        {
                            Text(comment.author).font(.subheadline.bold())
                            Text(PlanRichText.display(comment.body)).textSelection(.enabled)
                        }
                    }
                }
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("card.readOnlyContent")
    }
}


///
/// Renders nested checklist content without mutation controls
///
/// @section    Purpose
///     Keeps completion marks and expanded action details readable while respecting the Card's
///     editing lock
///
struct ReadOnlyChecklistContent: View
{
    let checklists: [KanbanChecklist]           /* Owned checklist groups */

    var body: some View         /* Read Only Checklist Content layout */
    {
        ForEach(checklists)
        {
            checklist in
            VStack(alignment: .leading, spacing: 10)
            {
                VStack(alignment: .leading, spacing: 3)
                {
                    Text(checklist.title).font(.headline)
                    if let subtitle = checklist.subtitle
                    {
                        Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                }
                ForEach(Array(checklist.items.enumerated()), id: \.element.id)
                {
                    index, item in
                    VStack(alignment: .leading, spacing: 6)
                    {
                        HStack(alignment: .top)
                        {
                            Image(
                                systemName: checklist.completedItemIndices.contains(index)
                                ? "checkmark.square.fill" : "square"
                            )
                            .foregroundStyle(.secondary)
                            Text(item.title)
                        }

                        if case .webLink(let url) = item.content
                        {
                            Link(url.absoluteString, destination: url)
                        }

                        if case .actionDetail(let detail) = item.content
                        {
                            Text(PlanRichText.display(detail.description)).textSelection(.enabled)
                            AnyView(ReadOnlyChecklistContent(checklists: detail.checklists)).padding(.leading, 16)
                            ForEach(detail.comments)
                            {
                                comment in
                                Text(comment.author + ": " + PlanRichText.plain(comment.body))
                            }
                        }
                    }
                }
            }
        }
    }
}


/// Inline completion changes have no open editor session, so ask before reopening a completed item.
struct CompletedItemMutationButton<Label: View>: View
{
    let card: KanbanCard
    let action: () -> Void
    var onOutcome: ((CardOutcome, String?) -> Void)? = nil
    @ViewBuilder let label: () -> Label
    @State private var confirmsEdit = false
    @State private var pending: CardOutcome?
    @State private var asksReason = false
    @State private var reason = ""

    // A tap keeps the original completion path, including past-day confirmation.
    private func request(_ choice: CardOutcome?)
    {
        guard !card.isEditingLocked else { return }
        if choice == .missed {
            reason = ""
            asksReason = true
        } else if card.isTitleChecked {
            pending = choice
            confirmsEdit = true
        } else { apply(choice) }
    }

    private func apply(_ choice: CardOutcome?)
    {
        guard !card.isEditingLocked else { return }
        guard let choice, let onOutcome, choice != .completed else { action(); return }
        onOutcome(choice, nil)
    }

    var body: some View
    {
        Group {
            if onOutcome != nil && card.presentation == .card {
                Menu {
                    ForEach(CardOutcome.allCases, id: \.self) { choice in
                        Button(choice.title, systemImage: choice.symbol) { request(choice) }
                            .disabled(choice == card.outcome && !(choice == .open && card.isInactive))
                    }
                } label: { label() }
                primaryAction: { request(nil) }
                .menuIndicator(.hidden)
                .menuStyle(.borderlessButton)
                .accessibilityValue(card.outcome.title)
                .accessibilityHint("Touch and hold to choose an outcome")
                .background(ImportanceInteractionRegion(isOutcomeControl: true))
            } else {
                Button { request(nil) } label: { label() }
            }
        }
        .disabled(card.isEditingLocked)
        .onChange(of: card) { _, _ in
            pending = nil
            confirmsEdit = false
            asksReason = false
        }
        .alert("Change completed item?", isPresented: $confirmsEdit)
        {
            Button("Continue") {
                guard card.isTitleChecked else { return }
                apply(pending)
            }
            Button("Cancel", role: .cancel) { pending = nil }
        }
        message: { Text("This item is marked complete. Are you sure you want to change it?") }
        .alert(card.isTitleChecked ? "Change completed item to missed?" : "Mark missed?", isPresented: $asksReason)
        {
            TextField("What came up? (optional)", text: $reason)
            Button("Mark missed") {
                guard !card.isEditingLocked else { return }
                onOutcome?(.missed, reason)
            }
            Button("Cancel", role: .cancel) {}
        }
        message: {
            Text(card.isTitleChecked
                ? "This will undo completion and keep the item in your plan as missed."
                : "Keep this item in your plan without counting it as complete.")
        }
    }
}


/// Completion protection is temporary editing permission, never a persisted editing lock.
enum CompletedItemEditingPolicy
{
    static func requiresConfirmation(completed: Bool, approved: Bool, locked: Bool, divider: Bool = false) -> Bool
    { completed && !approved && !locked && !divider }
}


/// Observable visit permission allows explicit approval and reset without persisting a lock.
@Observable
final class CompletedItemEditingSession
{
    var approved: Bool
    init(approved: Bool = false) { self.approved = approved }
    func approve() { approved = true }
    func reset() { approved = false }
}
