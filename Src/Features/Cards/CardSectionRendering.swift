// -------------------------------------------------------------------------------------------------
// @file       CardSectionRendering.swift
// @brief      Card detail toolbar and section rendering
// @details    Selects retained section content and contextual controls, using the existing scroll
//             and synchronization context
//
// -------------------------------------------------------------------------------------------------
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
                let visibleAttachments = visibleGalleryAttachments

                if !visibleAttachments.isEmpty || workingCardSnapshot.headerAttachment != nil
                {
                    attachmentGallery(visibleAttachments)
                }
            }


        //****************************************************************************//
        // SECTION: Description                                                       //
        //                                                                            //
        //          Presents the description of the selected card. Text expands     //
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
                        onPasteImages: isEditingLocked ? nil : insertInlineImages,
                        onCommitEdit: { _ = flushTextEdits() }, onLink: presentDescriptionLink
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
                    if !startIntent.isFlexible && !finishIntent.isFlexible {
                        ExpectedWindowButton(start: startDate ?? listedOnDate ?? .now, finish: dueDate,
                                             expected: startIntent.expected == true, save: saveExpectedWindow)
                        Divider()
                    }
                    Button { activeSheet = .planReminder }
                    label: { Label("Reminder & Alarm", systemImage: "bell.badge") }
                    .frame(minHeight: 44)
                    if let rule = planReminder?.recurrence, rule.frequency != .once, rule.track, !titleChecked {
                        RecurringReminderProgress(rule: rule) { updated in
                            let previous = planReminder
                            planReminder?.recurrence = updated
                            guard syncCardState() else { planReminder = previous; return false }
                            return true
                        }
                    }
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


///
/// Presentation-only completion policy; never rewrites saved section visibility or item content
///
/// @section    Purpose
///     Decide how completed Cards participate in list sections
///
@MainActor
enum CompletedCardSectionPolicy
{
    static let key = "Plenact.CompletedCards.hideEmptySections"

    ///
    /// @fcn        CompletedCardSectionPolicy.isEnabled(in:)
    /// @brief      Enable the calmer completed layout by default, without writing a preference on
    ///             read
    /// @details    Evaluates `defaults.object(forKey: key) as? Bool ?? true`
    ///
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool
    {
        defaults.object(forKey: key) as? Bool ?? true
    }


    ///
    /// @fcn        CompletedCardSectionPolicy.sections(for:layout:enabled:hasAdditionalActivity:)
    /// @brief      Keep configured order while suppressing only empty sections of a completed Card
    /// @details    Retained Activity keeps its options and hidden-row restoration reachable
    ///
    /// @param[in]  card                   Card to process
    /// @param[in]  layout                 Layout (CardSectionLayout)
    /// @param[in]  enabled                Enabled (Bool)
    /// @param[in]  hasAdditionalActivity  Has additional activity (Bool)
    ///
    /// @return     ([CardSection]) sections
    ///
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
                return !PlanRichText.plain(card.descriptionText)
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


///
/// Reveal newly added content without changing the user's saved Layout choices
///
/// @section    Purpose
///     Select between compact and expanded Card content
///
@MainActor
enum CardContentExpansionPolicy
{
    static let key = "Plenact.Cards.expandSectionsOnAdd"

    ///
    /// @fcn        CardContentExpansionPolicy.isEnabled(in:)
    /// @brief      Check whether CardContentExpansionPolicy is enabled
    /// @details    Evaluates `defaults.object(forKey: key) as? Bool ?? true`
    ///
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool
    {
        defaults.object(forKey: key) as? Bool ?? true
    }


    ///
    /// @fcn        CardContentExpansionPolicy.sections(before:after:enabled:)
    /// @brief      Resolve sections for CardContentExpansionPolicy
    /// @details    Requires `enabled, before.id == after.id` before continuing
    ///
    /// @param[in]  before   Before (KanbanCard)
    /// @param[in]  after    After (KanbanCard)
    /// @param[in]  enabled  Enabled (Bool)
    ///
    /// @return     (Set<CardSection>) sections
    ///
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


///
/// Description link choice
///
/// @section    Purpose
///     Distinguish the available linking actions for selected text
///
enum DescriptionLinkChoice {
    case set(String?)
    case create(String)
}

///
/// Keep the full Card snapshot out of every CardDetailView value until a link opens.
///
/// @section    Purpose
///     Identify the item to open from a description
///
final class DescriptionLinkDestination: Identifiable {
    let result: PlanningSearchResult

    ///
    /// @fcn        DescriptionLinkDestination.id
    /// @brief      Identify DescriptionLinkDestination values
    /// @details    Returns `result.id`
    ///
    /// @return     (String) id
    ///
    var id: String { result.id }

    ///
    /// @fcn        DescriptionLinkDestination.init(_:)
    /// @brief      Initialize DescriptionLinkDestination
    /// @details    Sets `result` during construction
    ///
    /// @param[in]  result  Result (PlanningSearchResult)
    ///
    /// @return     (DescriptionLinkDestination) Initialized instance
    ///
    init(_ result: PlanningSearchResult) { self.result = result }
}


///
/// Description link presentation
///
/// @section    Purpose
///     Carry a link selection into the appropriate editor
///
struct DescriptionLinkPresentation: ViewModifier {
    @Binding var editing: DescriptionLink?
    @Binding var destination: DescriptionLinkDestination?
    @Binding var missing: Bool
    let workspace: () -> StepWorkspace?
    let apply: (DescriptionLink, DescriptionLinkChoice) -> Bool
    let open: (String) -> Void
    @State private var pendingOpen: String?

    ///
    /// @fcn        DescriptionLinkPresentation.body(content:)
    /// @brief      Apply the description link presentation modifier
    /// @details    Includes “OK” in the rendered content
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) description link presentation content
    ///
    func body(content: Content) -> some View {
        content
            .sheet(item: $editing, onDismiss: {
                if let value = pendingOpen { pendingOpen = nil; open(value) }
            }) { selection in
                DescriptionLinkEditor(selection: selection, workspace: workspace(),
                    save: { apply(selection, $0) }, openItem: { pendingOpen = $0 })
            }
            .fullScreenCover(item: $destination) { StepDestination(result: $0.result) }
            .alert("Linked item unavailable", isPresented: $missing) {
                Button("OK", role: .cancel) {}
            } message: { Text("The Card or Note may have moved or been archived. Your text is still here.") }
    }
}

///
/// Description link editor
///
/// @section    Purpose
///     Edit the link associated with a description
///
private struct DescriptionLinkEditor: View {
    let selection: DescriptionLink
    let workspace: StepWorkspace?
    let save: (DescriptionLinkChoice) -> Bool
    let openItem: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var address = ""
    @State private var title = ""
    @State private var search = ""
    @State private var failed = false

    ///
    /// @fcn        DescriptionLinkEditor.commit(_:)
    /// @brief      Apply the edited description link
    /// @details    Sets `failed` before returning
    ///
    /// @param[in]  choice  Choice (DescriptionLinkChoice)
    ///
    /// @return     (Void) No return value
    ///
    private func commit(_ choice: DescriptionLinkChoice) {
        if save(choice) { dismiss() } else { failed = true }
    }


    ///
    /// @fcn        DescriptionLinkEditor.body
    /// @brief      Build the description link editor interface
    /// @details    Includes “Selected text”, “Current link” and “Item unavailable” in the rendered
    ///             content
    ///
    /// @return     (some View) description link editor content
    ///
    var body: some View {
        NavigationStack {
            Form {
                Section("Selected text") { Text(selection.label).lineLimit(4) }
                if let value = selection.destination {
                    Section("Current link") {
                        if let id = DescriptionLink.itemID(value) {
                            if let target = workspace?.targets[id] {
                                Button { openItem(value); dismiss() } label: {
                                    Label("Open \(target.card.word)", systemImage: "arrow.up.right")
                                }
                            } else { Text("Item unavailable").foregroundStyle(.secondary) }
                        } else if let url = CardAttachmentStore.webURL(from: value) {
                            Text(url.absoluteString).font(.footnote).textSelection(.enabled)
                            Button("Open website", systemImage: "safari") { openURL(url) }
                        }
                        Button("Remove link", systemImage: "link.badge.minus", role: .destructive) { commit(.set(nil)) }
                    }
                }
                Section(selection.destination == nil ? "Link to" : "Change link") {
                    NavigationLink {
                        Form {
                            TextField("https://example.com", text: $address)
                                .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                            Button("Save link") {
                                if let url = CardAttachmentStore.webURL(from: address) { commit(.set(url.absoluteString)) }
                            }.disabled(CardAttachmentStore.webURL(from: address) == nil)
                        }.navigationTitle("Website")
                    } label: { Label("Website", systemImage: "globe") }
                    if let workspace {
                        NavigationLink {
                            let matches = workspace.sources.filter {
                                $0.id != workspace.parentID && !$0.card.isSectionDivider &&
                                (search.isEmpty || ($0.card.word + " " + $0.listTitle + " " + $0.collectionTitle)
                                    .localizedCaseInsensitiveContains(search))
                            }
                            List(matches) { item in
                                Button { commit(.set(DescriptionLink.item(item.collectionID, item.card.id))) } label: {
                                    VStack(alignment: .leading) {
                                        Label(item.card.word, systemImage: item.card.presentation == .note ? "note.text" : "rectangle")
                                        Text("\(item.collectionTitle) · \(item.listTitle)").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .overlay { if matches.isEmpty { ContentUnavailableView("No matching Cards or Notes", systemImage: "link") } }
                            .searchable(text: $search, prompt: "Find a Card or Note")
                            .navigationTitle("Card or Note")
                        } label: { Label("Existing Card or Note", systemImage: "link") }
                        NavigationLink {
                            Form {
                                Section {
                                    TextField("Card title", text: $title)
                                    Button("Create and link") { commit(.create(title)) }
                                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || KanbanCard.isDividerTitle(title))
                                } footer: { Text("Creates a new Card in this list. The selected words stay as written.") }
                            }.navigationTitle("New Card")
                        } label: { Label("Create Card from text", systemImage: "plus.rectangle") }
                    }
                }
            }
            .onAppear {
                if title.isEmpty { title = selection.label.split(whereSeparator: \.isNewline).joined(separator: " ") }
                if address.isEmpty { address = CardAttachmentStore.webURL(from: selection.destination ?? selection.label)?.absoluteString ?? "" }
            }
            .navigationTitle("Link").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .alert("Couldn’t save the link", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: { Text("Check the destination and select the text again if it has changed.") }
    }
}
