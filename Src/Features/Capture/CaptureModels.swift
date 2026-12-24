// -------------------------------------------------------------------------------------------------
// @file       CaptureModels.swift
// @brief      Full capture submissions and creation policy values
// @details    Keeps destination, writing, presentation, scheduling, template choices, and multiline
//             parsing together before explicit item creation
//
// -------------------------------------------------------------------------------------------------
import AVFoundation
import Foundation
import PhotosUI
import Speech
import SwiftUI


///
/// Presents local quick-capture starting points
///
/// @section    Purpose
///     Returns a selected template to the capture flow without creating or replacing stored content
///
struct QuickCaptureTemplatesView: View
{
    let onSelect: (QuickCaptureTemplate) -> Void        /* Handle the selected value      */
    @Environment(\.dismiss) private var dismiss         /* Close the current presentation */
    @State private var filter: ItemPresentation?        /* Active inclusion filter        */

    ///
    /// @fcn        QuickCaptureTemplatesView.body
    /// @brief      Build the quick capture templates view interface
    /// @details    Includes “Choose a starting point. Make it your own”, “Template type” and “All”
    ///             in the rendered content
    ///
    /// @return     (some View) quick capture templates view content
    ///
    var body: some View         /* Quick Capture Templates layout */
    {
        NavigationStack
        {
            ScrollView
            {
                VStack(alignment: .leading, spacing: 16)
                {
                    Text("Choose a starting point. Make it your own")
                    .foregroundStyle(.secondary)
                    Picker("Template type", selection: $filter)
                    {
                        Text("All").tag(nil as ItemPresentation?)
                        Text("Cards").tag(Optional(ItemPresentation.card))
                        Text("Notes").tag(Optional(ItemPresentation.note))
                    }
                    .pickerStyle(.segmented)

                    ForEach(
                        QuickCaptureTemplate.allCases.filter
                        {
                            $0 != .blankCard && $0 != .blankNote && (filter == nil || $0.presentation == filter)
                        }
                    )
                    {
                        template in
                        templateButton(template)
                    }


                    Text("Or start with a blank page")
                    .font(.headline)
                    ForEach(
                        [QuickCaptureTemplate.blankCard, .blankNote].filter
                        {
                            filter == nil || $0.presentation == filter
                        }
                    )
                    {
                        template in
                        templateButton(template)
                    }

                    Text(
                        """
                        Templates stay on this device. Nothing is added until you review the draft \
                        and tap Add
                        """
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .padding(20)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background
            {
                TodayPaperBackground()
            }
            .navigationTitle("Start from a template")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button("Cancel")
                    {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.large])
    }


    ///
    /// @fcn        QuickCaptureTemplatesView.templateButton(_:)
    /// @brief      Build a quick-capture template selection button
    /// @details    Uses the template's presentation and invokes the selection action for that
    ///             particular template
    ///
    /// @param[in]  template  Authored routine or capture template to preview, apply, or edit
    ///
    /// @return     (some View) a quick-capture template selection button
    ///
    private func templateButton(_ template: QuickCaptureTemplate) -> some View
    {
        Button
        {
            onSelect(template)
        }
        label:
        {
            VStack(alignment: .leading, spacing: 8)
            {
                Label(template.title, systemImage: template.presentation == .note ? "note.text" :
                    "rectangle"
                )
                .font(.headline)
                Text(template.presentation.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                Text(template.summary)
                .font(.subheadline)
                if !template.body.isEmpty
                {
                    Text(([template.body] + template.actions).joined(separator: "\n"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(16)
            .modifier(TodayPanelSurface())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens an editable draft. Does not add an item yet")
    }
}


///
/// Selects Card or Note creation presentation
///
/// @section    Purpose
///     Binds the requested item kind in a segmented control without creating records or changing
///     destination defaults
///
struct ContentCreationKindPicker: View
{
    @Binding var presentation: ItemPresentation         /* Current presentation style */

    ///
    /// @fcn        ContentCreationKindPicker.body
    /// @brief      Build the content creation kind picker interface
    /// @details    Includes “Create as”, “Card” and “Note” in the rendered content
    ///
    /// @return     (some View) content creation kind picker content
    ///
    var body:                  some View        /* Content Creation Kind Picker layout */
    {
        Picker("Create as", selection: $presentation)
        {
            Label("Card", systemImage: "rectangle").tag(ItemPresentation.card)
            Label("Note", systemImage: "note.text").tag(ItemPresentation.note)
        } .pickerStyle(.segmented).accessibilityLabel("Create as Card or Note")
    }
}


///
/// Defines the quick-capture entry modes
///
/// @section    Purpose
///     Supplies each mode's label, symbol, and initial Card or Note presentation without creating a
///     record
///
enum TodayCaptureAction: String, CaseIterable, Identifiable
{
    case note, checklist, photo, voice, drawing

    ///
    /// @fcn        TodayCaptureAction.id
    /// @brief      Identify TodayCaptureAction values
    /// @details    Returns `self`
    ///
    /// @return     (Self) id
    ///
    var id: Self                                /* Record or view identity */
    {
        self
    }

    ///
    /// @fcn        TodayCaptureAction.title
    /// @brief      Resolve title for TodayCaptureAction
    /// @details    Maps each case to its title, including `note`, `checklist` and `photo`
    ///
    /// @return     (String) title
    ///
    var title: String           /* User-facing title */
    {
        switch self
        {
        case .note:
                    "Note";

        case .checklist:
                    "Checklist";

        case .photo:
                    "Photo";

        case .voice:
                    "Voice";

        case .drawing:
                    "Drawing"
        }
    }

    ///
    /// @fcn        TodayCaptureAction.symbol
    /// @brief      Resolve symbol for TodayCaptureAction
    /// @details    Maps each case to its symbol, including `note`, `checklist` and `photo`
    ///
    /// @return     (String) symbol
    ///
    var symbol: String          /* Selected symbol name */
    {
        switch self
        {
        case .note:
                    "square.and.pencil";

        case .checklist:
                    "checklist";

        case .photo:
                    "camera";

        case .voice:
                    "mic";

        case .drawing:
                    "pencil.tip.crop.circle.badge.plus"
        }
    }

    ///
    /// @fcn        TodayCaptureAction.presentation
    /// @brief      Resolve presentation for TodayCaptureAction
    /// @details    Returns `self == .note ? .note : .card`
    ///
    /// @return     (ItemPresentation) presentation
    ///
    var presentation: ItemPresentation          /* Current presentation style */
    {
        self == .note ? .note : .card
    }
}


///
/// Presents the quick-capture mode buttons
///
/// @section    Purpose
///     Delegates selection to the caller so capture presentation and storage remain under the
///     owning view's control
///
struct TodayCaptureActions: View
{
    let onSelect: (TodayCaptureAction) -> Void          /* Handle the selected value */

    ///
    /// @fcn        TodayCaptureActions.body
    /// @brief      Build the today capture actions interface
    /// @details    Includes “Capture ” in the rendered content
    ///
    /// @return     (some View) today capture actions content
    ///
    var body:     some View     /* Today Capture Actions layout */
    {
        HStack(spacing: 8)
        {
            ForEach(TodayCaptureAction.allCases)
            {
                action in
                Button
                {
                    onSelect(action)
                }
                label:
                {
                    Image(systemName: action.symbol)
                    .font(.system(size: 19))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .accessibilityLabel("Capture " + action.title.lowercased())
            }
        }
    }
}


///
/// Carries optional scheduling values for a capture draft
///
/// @section    Purpose
///     Validates start and stop values with the supplied calendar before a new item is committed
///
struct QuickCaptureSchedule: Equatable
{
    var start: Date?            /* Range start    */
    var stop:  Date?            /* Range endpoint */
    var includesTime = false    /* Includes time  */
    var planReminder: PlanItemReminder? = nil
    var startIntent = PlenactSchedule.Intent()
    var stopIntent = PlenactSchedule.Intent()


    ///
    /// @fcn        QuickCaptureSchedule.isValid(calendar:)
    /// @brief      Validate the optional capture schedule
    /// @details    Checks the schedule endpoints using their date kinds and the supplied calendar
    ///             before new items are created
    ///
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    ///
    /// @return     (Bool) true when the schedule satisfies its endpoint and calendar rules; false
    ///             otherwise
    ///
    func isValid(calendar: Calendar = .current) -> Bool
    {
        if startIntent.expected == true && (!includesTime || startIntent.isFlexible || stopIntent.isFlexible
            || ExpectedWindow(start: start, finish: stop) == nil) { return false }
        if startIntent.isFlexible && !StartReminderRules.isValid(planReminder, kind: .date, owningDay: nil, flexible: true) { return false }
        if start != nil && !StartReminderRules.isValid(planReminder, kind: includesTime ? .dateAndTime : .date, owningDay: nil)
        { return false }
        guard let start, let stop else
        {
            return true
        }

        return includesTime ? stop > start : calendar.startOfDay(for: stop) >= calendar.startOfDay(for: start)
    }


    ///
    /// @fcn        QuickCaptureSchedule.apply(to:calendar:)
    /// @brief      Copy the capture schedule onto a newly created card
    /// @details    Normalizes the start and due values according to their date kinds and supplied
    ///             calendar
    ///
    /// @param[in,out] card      Card or note being inspected or changed
    /// @param[in]     calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    ///
    /// @return     (Void) no return value
    ///
    func apply(to card: inout KanbanCard, calendar: Calendar = .current)
    {
        let kind: CardDateKind =                /* Content kind discriminator */
            includesTime ? .dateAndTime : .date

        card.startDate = start.map
        {
            kind.normalized($0, calendar: calendar)
        }

        card.dueDate = stop.map
        {
            kind.normalized($0, calendar: calendar)
        }

        card.startDateKind = startIntent.isFlexible ? .date : kind
        card.dueDateKind = stopIntent.isFlexible ? .date : kind
        card.startSchedule.intent = startIntent
        card.finishSchedule.intent = stopIntent
        if card.startDateKind.includesTime { card.startSchedule.intent.period = nil }
        if card.dueDateKind.includesTime { card.finishSchedule.intent.period = nil }
        card.planReminder = planReminder
    }
}


///
/// Carries a complete new-item submission
///
/// @section    Purpose
///     Keeps destination, writing, presentation, checklist actions, attachments, and optional
///     scheduling together for a checked owner-level save
///
struct QuickCaptureSubmission
{
    let listID:       Int                               /* Owner-local List identifier */
    let title:        String                            /* User-facing title           */
    let body:         String                            /* Note or description text    */
    let subtitle:     String                            /* Supporting item text        */
    let presentation: ItemPresentation                  /* Current presentation style  */
    let actions:      [String]?                         /* Available item operations   */
    let attachments:  [KanbanAttachment]                /* Owned attachment records    */
    let schedule:     QuickCaptureSchedule?             /* Item date and time settings */
    var origin: CardHistoryOrigin = .createdHere        /* Source of the captured item */
    var location: String? = nil
    var locationOptions: [String] = []
    var iconAppearance: ItemAppearance? = nil
    var metadata: CardMetadata? = nil
}


///
/// Selects which parts of voice capture to retain
///
/// @section    Purpose
///     Controls whether the saved item contains recorded audio, transcribed writing, or both
///
enum VoiceCaptureSaveOption: String, CaseIterable, Identifiable
{
    case audio = "Audio", text = "Text", both = "Both"

    ///
    /// @fcn        VoiceCaptureSaveOption.id
    /// @brief      Identify VoiceCaptureSaveOption values
    /// @details    Returns `self`
    ///
    /// @return     (Self) id
    ///
    var id: Self                                        /* Record or view identity */
    {
        self
    }

    ///
    /// @fcn        VoiceCaptureSaveOption.savesAudio
    /// @brief      Check whether VoiceCaptureSaveOption saves audio
    /// @details    Evaluates `self != .text`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var savesAudio: Bool        /* Saves audio */
    {
        self != .text
    }

    ///
    /// @fcn        VoiceCaptureSaveOption.savesText
    /// @brief      Check whether VoiceCaptureSaveOption saves text
    /// @details    Evaluates `self != .audio`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var savesText: Bool         /* Saves text */
    {
        self != .audio
    }


    ///
    /// @fcn        VoiceCaptureSaveOption.body(existing:transcript:)
    /// @brief      Combine existing writing with a voice transcript
    /// @details    Uses the selected save option to keep, replace, or combine content without
    ///             changing the underlying recording
    ///
    /// @param[in]  existing    Existing body text that may be retained or combined
    /// @param[in]  transcript  Recognized voice transcript proposed for the capture body
    ///
    /// @return     (String) body text selected or combined according to this save option
    ///
    func body(existing: String, transcript: String) -> String
    {
        let text =                                                      /* Text being processed */
            transcript.trimmingCharacters(in: .whitespacesAndNewlines)

        guard savesText, !text.isEmpty else
        {
            return existing
        }

        let result =                                                                            /* Result being assembled */
            NSMutableAttributedString(attributedString: PlanRichText.attributed(existing))

        result.append(NSAttributedString(string: (result.length == 0 ? "" : "\n\n") + text))
        return PlanRichText.encode(result)
    }
}


///
/// Provides authored quick-capture starting points
///
/// @section    Purpose
///     Supplies local draft content without creating records until the user explicitly submits the
///     composer
///
enum QuickCaptureTemplate: String, CaseIterable, Identifiable
{
    case usefulStep, smallPlan, errands, idea, reference, reflection
    case blankCard, blankNote

    ///
    /// @fcn        QuickCaptureTemplate.id
    /// @brief      Identify QuickCaptureTemplate values
    /// @details    Returns `rawValue`
    ///
    /// @return     (String) id
    ///
    var id: String      /* Record or view identity */
    {
        rawValue
    }


    ///
    /// @fcn        QuickCaptureTemplate.presentation
    /// @brief      Resolve presentation for QuickCaptureTemplate
    /// @details    Maps each case to its presentation, including `idea`
    ///
    /// @return     (ItemPresentation) presentation
    ///
    var presentation: ItemPresentation          /* Current presentation style */
    {
        switch self
        {
        case .idea, .reference, .reflection, .blankNote:
            .note
        default:
            .card
        }
    }


    ///
    /// @fcn        QuickCaptureTemplate.title
    /// @brief      Resolve title for QuickCaptureTemplate
    /// @details    Maps each case to its title, including `usefulStep`, `smallPlan` and `errands`
    ///
    /// @return     (String) title
    ///
    var title: String           /* User-facing title */
    {
        switch self
        {
        case .usefulStep:
                    "One useful step"
        case .smallPlan:
                    "A small plan"
        case .errands:
                    "Out and about"
        case .idea:
                    "An idea to explore"
        case .reference:
                    "Something to remember"
        case .reflection:
                    "Looking back"
        case .blankCard:
                    "Blank Card"
        case .blankNote:
                    "Blank Note"
        }
    }


    ///
    /// @fcn        QuickCaptureTemplate.summary
    /// @brief      Resolve summary for QuickCaptureTemplate
    /// @details    Maps each case to its summary, including `usefulStep`, `smallPlan` and `errands`
    ///
    /// @return     (String) summary
    ///
    var summary: String         /* Aggregate operation results */
    {
        switch self
        {
        case .usefulStep:
                    "Name an activity and choose a manageable next step"
        case .smallPlan:
                    "Describe a goal, prepare, and take the next steps"
        case .errands:
                    "Keep a few errands together in an editable checklist"
        case .idea:
                    "Explore a thought without committing to a plan"
        case .reference:
                    "Keep useful information, context, and links"
        case .reflection:
                    "Notice what happened and what you want to take forward"
        case .blankCard, .blankNote:
                    "Start with space for your own words"
        }
    }


    ///
    /// @fcn        QuickCaptureTemplate.body
    /// @brief      Build the quick capture template interface
    /// @details    Maps each case to its body, including `usefulStep`, `smallPlan` and `errands`
    ///
    /// @return     (String) body
    ///
    var body: String    /* Note or description text */
    {
        switch self
        {
        case .usefulStep:
                    "What matters about this activity?"
        case .smallPlan:
                    "The goal\n\nWhat would a useful result look like?"
        case .errands:
                    "Places to visit and anything to bring"
        case .idea:
                    "The idea\n\nWhy it interests me\n\nSomething to try"
        case .reference:
                    "Useful information\n\nContext\n\nLinks"
        case .reflection:
                    "What happened\n\nWhat I noticed\n\nWhat comes next"
        case .blankCard, .blankNote:
                    ""
        }
    }


    ///
    /// @fcn        QuickCaptureTemplate.actions
    /// @brief      Resolve actions for QuickCaptureTemplate
    /// @details    Maps each case to its actions, including `usefulStep`, `smallPlan` and `errands`
    ///
    /// @return     ([String]) actions
    ///
    var actions: [String]       /* Available item operations */
    {
        switch self
        {
        case .usefulStep:
            ["Choose one next step"]
        case .smallPlan:
            ["Prepare what I need", "Take the first step"]
        case .errands:
            ["An errand to do", "Something to bring"]
        default:
            []
        }
    }


    ///
    /// @fcn        QuickCaptureTemplate.draftTitle(capturedTitle:)
    /// @brief      Choose a captured title or the template default
    /// @details    Preserves a nonblank captured title exactly; blank Card and Note templates
    ///             remain untitled while other templates use their authored title
    ///
    /// @param[in]  capturedTitle  Existing title text to preserve when it is not blank
    ///
    /// @return     (String) unchanged nonblank captured title, authored template title, or blank
    ///             for empty generic templates
    ///
    func draftTitle(capturedTitle: String) -> String
    {
        if !capturedTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        {
            return capturedTitle
        }

        return self == .blankCard || self == .blankNote ? "" : title
    }
}


///
/// Split new Note writing into a first-line title and the remaining body Existing rich body text
/// and blank paragraph spacing are retained
///
/// @section    Purpose
///     Split multiline input into a Note title and body
///
struct NoteCreationText
{
    let title: String
    let body: String

    ///
    /// @fcn        NoteCreationText.split(_:existingBody:)
    /// @brief      Separate the Note title from its body
    /// @details    Requires `source.rangeOfCharacter(from: .newlines).location != NSNotFound`
    ///             before continuing
    ///
    /// @param[in]  text          Text to process
    /// @param[in]  existingBody  Existing body (String)
    ///
    /// @return     (NoteCreationText?) split when available
    ///
    static func split(_ text: String, existingBody: String = "") -> NoteCreationText?
    {
        let attributed = PlanRichText.attributed(text)
        let source = attributed.string as NSString
        guard source.rangeOfCharacter(from: .newlines).location != NSNotFound else { return nil }
        var cursor = 0
        while cursor < source.length
        {
            let line = source.lineRange(for: NSRange(location: cursor, length: 0))
            let title = source.substring(with: line).trimmingCharacters(in: .whitespacesAndNewlines)
            cursor = NSMaxRange(line)
            guard !title.isEmpty else { continue }
            let remainder = attributed.attributedSubstring(from:
                NSRange(location: cursor, length: source.length - cursor))
            let body = NSMutableAttributedString(attributedString: remainder)
            if !existingBody.isEmpty
            {
                if body.length > 0 { body.append(NSAttributedString(string: "\n\n")) }
                body.append(PlanRichText.attributed(existingBody))
            }
            return NoteCreationText(title: title, body: PlanRichText.encode(body))
        }
        return nil
    }
}


///
/// Recognize runs of consecutive numbered actions, preserving standalone numbers and prose.
///
/// @section    Purpose
///     Recognize numbered actions and separate them from surrounding prose
///
enum OrderedActionText
{
    ///
    /// @fcn        OrderedActionText.numbered(_:)
    /// @brief      Resolve numbered for OrderedActionText
    /// @details    Uses `lines.enumerated`, `line.isEmpty` and `line.prefix`
    ///
    /// @param[in]  lines  Lines ([String])
    ///
    /// @return     ([Int: String]) numbered
    ///
    static func numbered(_ lines: [String]) -> [Int: String]
    {
        var previous: (index: Int, number: Int, title: String)?
        var result: [Int: String] = [:]
        for (index, line) in lines.enumerated()
        {
            if line.isEmpty { continue }
            let digits = line.prefix { $0.isASCII && $0.isNumber }
            let suffix = line.dropFirst(digits.count)
            let title = suffix.dropFirst().trimmingCharacters(in: .whitespaces)
            guard let number = Int(digits), number > 0, number < Int.max,
                  suffix.first == "." || suffix.first == ")",
                  suffix.dropFirst().first?.isWhitespace == true, !title.isEmpty
            else { previous = nil; continue }
            if let last = previous, last.number + 1 == number
            {
                result[last.index] = last.title
                result[index] = title
            }
            previous = (index, number, title)
        }
        return result
    }
}

///
/// One structured Card from first-line title, prose, and checklist items Plain multiline batches
/// remain distinguishable because this requires at least one list line
///
/// @section    Purpose
///     Preserve descriptive text while extracting numbered checklist items
///
struct CardCreationText
{
    let title: String
    let body: String
    let actions: [String]
    let style: KanbanChecklist.Style
    let checklistTitle: String?
    static let defaultTitle = "Checklist"

    ///
    /// @fcn        CardCreationText.heading(in:numbered:)
    /// @brief      A heading belongs to the first numbered run only. Never consume another action
    ///             as a heading
    /// @details    Uses `numbered.keys.min`, `line.hasSuffix` and `line.dropLast`
    ///
    /// @param[in]  lines     Lines ([String])
    /// @param[in]  numbered  Numbered ([Int: String])
    ///
    /// @return     ((index: Int, name: String)?) heading when available
    ///
    private static func heading(in lines: [String], numbered: [Int: String]) -> (index: Int, name: String)?
    {
        guard let first = numbered.keys.min(), first > 0 else { return nil }
        let line = lines[first - 1]
        guard line.hasSuffix(":"), actionTitle(line) == nil else { return nil }
        let name = line.dropLast().trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !KanbanCard.isDividerTitle(name) else { return nil }
        return (first - 1, name)
    }


    ///
    /// @fcn        CardCreationText.submissionTitle(_:description:presentation:)
    /// @brief      Resolve the Add button and submitted title identically without modifying the
    ///             draft
    /// @details    Requires `trimmed.isEmpty, presentation == .card, !description.isEmpty` before
    ///             continuing
    ///
    /// @param[in]  title         Text to display as the title
    /// @param[in]  description   Description (String)
    /// @param[in]  presentation  Presentation (ItemPresentation)
    ///
    /// @return     (String) submission title
    ///
    static func submissionTitle(_ title: String, description: String, presentation: ItemPresentation) -> String
    {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty, presentation == .card, !description.isEmpty else { return trimmed }
        let lines = MultilineEntry.titles(PlanRichText.plain(description))
        let numbered = OrderedActionText.numbered(lines)
        guard !numbered.isEmpty else { return "" }
        return heading(in: lines, numbered: numbered)?.name ?? defaultTitle
    }


    ///
    /// @fcn        CardCreationText.fromDescription(_:)
    /// @brief      Extract body checklist lines without treating the first body line as a Card
    ///             title
    /// @details    Uses `source.append`, `PlanRichText.attributed` and `PlanRichText.encode`
    ///
    /// @param[in]  text  Text to process
    ///
    /// @return     (Self?) from description when available
    ///
    static func fromDescription(_ text: String) -> Self?
    {
        let source = NSMutableAttributedString(string: "Description\n")
        source.append(PlanRichText.attributed(text))
        return split(PlanRichText.encode(source))
    }


    ///
    /// @fcn        CardCreationText.actionTitle(_:)
    /// @brief      Resolve action title for CardCreationText
    /// @details    Uses `line.hasPrefix` and `line.dropFirst`
    ///
    /// @param[in]  line  Line (String)
    ///
    /// @return     (String?) action title when available
    ///
    private static func actionTitle(_ line: String) -> String?
    {
        guard line.hasPrefix("-"), !line.hasPrefix("--") else { return nil }
        let value = String(line.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }


    ///
    /// @fcn        CardCreationText.split(_:existingBody:)
    /// @brief      Separate Card text into a title, description and checklist content
    /// @details    Requires a value from `NoteCreationText.split(text)` before continuing
    ///
    /// @param[in]  text          Text to process
    /// @param[in]  existingBody  Existing body (String)
    ///
    /// @return     (Self?) split when available
    ///
    static func split(_ text: String, existingBody: String = "") -> Self?
    {
        let lines = MultilineEntry.titles(PlanRichText.plain(text))
        let numbered = OrderedActionText.numbered(lines)
        let style: KanbanChecklist.Style = numbered.isEmpty ? .standard : .numbered
        let listedItems = lines.indices.compactMap { numbered[$0] ?? actionTitle(lines[$0]) }
        if !lines.isEmpty && listedItems.count == lines.count
        {
            return Self(title: defaultTitle, body: existingBody, actions: listedItems, style: style, checklistTitle: nil)
        }
        let heading = heading(in: lines, numbered: numbered)
        let attributed: NSAttributedString
        let title: String
        var position: Int
        if numbered[0] != nil
        {
            title = defaultTitle
            attributed = PlanRichText.attributed(text)
            position = 0
        }
        else
        {
            guard let writing = NoteCreationText.split(text) else { return nil }
            if let heading, heading.index == 0 { title = heading.name }
            else { title = writing.title }
            attributed = PlanRichText.attributed(writing.body)
            position = 1
        }
        let source = attributed.string as NSString
        let body = NSMutableAttributedString(string: "")
        var actions: [String] = []
        var cursor = 0
        while cursor < source.length
        {
            let range = source.lineRange(for: NSRange(location: cursor, length: 0))
            let line = source.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
            cursor = NSMaxRange(range)
            defer { if !line.isEmpty { position += 1 } }
            if !line.isEmpty, position == heading?.index { continue }
            if line.isEmpty && body.length == 0 && !numbered.isEmpty { continue }
            if !line.isEmpty, let action = numbered[position] ?? actionTitle(line) { actions.append(action) }
            else { body.append(attributed.attributedSubstring(from: range)) }
        }
        guard !actions.isEmpty else { return nil }
        while body.length > 0,
              [10, 13, 0x85, 0x2028, 0x2029].contains(Int((body.string as NSString).character(at: body.length - 1)))
        {
            body.deleteCharacters(in: NSRange(location: body.length - 1, length: 1))
        }
        if !existingBody.isEmpty
        {
            if body.length > 0 { body.append(NSAttributedString(string: "\n\n")) }
            body.append(PlanRichText.attributed(existingBody))
        }
        return Self(title: title, body: PlanRichText.encode(body), actions: actions, style: style, checklistTitle: heading?.name)
    }
}


///
/// Normalizes multiline item-title submissions
///
/// @section    Purpose
///     Preserves nonempty line order and duplicates while omitting whitespace-only entries
///
enum MultilineEntry
{
    ///
    /// @fcn        MultilineEntry.titles(_:)
    /// @brief      Split a multiline entry into usable item titles
    /// @details    Trims each line and discards empty lines while preserving the order of the
    ///             remaining entries
    ///
    /// @param[in]  text  Attributed or plain text to restore or display
    ///
    /// @return     ([String]) trimmed nonempty input lines in their original order
    ///
    static func titles(_ text: String) -> [String]
    {
        text.components(separatedBy: .newlines)
        .map
        {
            $0.trimmingCharacters(in: .whitespaces)
        }
        .filter
        {
            !$0.isEmpty
        }
    }
}


///
/// Week toolbar capture creation
///
/// @section    Purpose
///     Prepares creation without publishing a new Week or changing the source before checked saving
///
enum WeekToolbarCaptureCreation
{
    ///
    /// Result for WeekToolbarCaptureCreation
    ///
    /// @section    Purpose
    ///     Return the modified Week and the List that received the toolbar capture
    ///
    struct Result
    {
        let week: DatedPlanningWeek
        let listID: Int
        let createdCards: [KanbanCard]
    }

    ///
    /// @fcn        WeekToolbarCaptureCreation.make(_:source:selectedDay:document:)
    /// @brief      Build the selected Week's creation snapshot while preserving the entered
    ///             schedule and attachments
    /// @details    Uses `capture.schedule?.isValid`, `document.week` and
    ///             `PlanningRoutineStore.newWeek`
    ///
    /// @param[in]  capture      Complete unsaved Card or Note submission
    /// @param[in]  source       Week supplying the initial owner-local List context
    /// @param[in]  selectedDay  Explicit destination day chosen by the user, if any
    /// @param[in]  document     Planning calendar containing the saved Weeks
    ///
    /// @return     (Result) Modified Week and the List that received the new items
    ///
    /// @throws     Destination, title, identity allocation, or schedule validation fails
    ///
    static func make(_ capture: QuickCaptureSubmission, source: DatedPlanningWeek,
                     selectedDay: Date?, document: PlanningCalendarDocument) throws -> Result
    {
        guard capture.schedule?.isValid(calendar: document.calendar) != false else
        { throw CocoaError(.validationMissingMandatoryProperty) }
        var week = source
        var listID = capture.listID
        if let selectedDay
        {
            week = try document.week(for: selectedDay)
                ?? PlanningRoutineStore.newWeek(for: selectedDay, calendar: document.calendar)
            listID = week.prepareDay(selectedDay)
        }
        guard let index = week.collection.lists.firstIndex(where:
            { $0.id == listID && !$0.isArchived }) else
        { throw CocoaError(.validationMissingMandatoryProperty) }
        let maximum = KanbanList.reservedCardMaximum(week.collection.lists)
        guard maximum < Int.max else { throw CocoaError(.validationMissingMandatoryProperty) }
        var created = week.collection.lists[index].makeItems(startingAt: maximum + 1,
            titles: capture.title, description: capture.body.isEmpty ? nil : capture.body,
            subtitle: capture.subtitle, presentation: capture.presentation, actions: capture.actions,
            origin: capture.origin)
        guard !created.isEmpty else { throw CocoaError(.validationMissingMandatoryProperty) }
        for position in created.indices
        {
            capture.schedule?.apply(to: &created[position], calendar: document.calendar)
            CardLocationChoices.apply(active: capture.location,
                alternatives: capture.locationOptions, to: &created[position])
            CreationIconSelection.apply(capture.iconAppearance, to: &created[position])
            created[position].metadata = capture.metadata?.forCapture()
        }
        if !capture.attachments.isEmpty
        {
            created[0].attachments = capture.attachments
            created[0].coverAttachmentID = capture.attachments.first(where: { $0.kind == .photo })?.id
        }
        week.collection.lists[index].cards.append(contentsOf: created)
        DaySections.reveal(created[0].id, in: &week.collection.lists[index].cards)
        return Result(week: week, listID: listID, createdCards: created)
    }
}


///
/// Week toolbar date context
///
/// @section    Purpose
///     Day context for Week-toolbar drafts; never changes the entered schedule to match a List
///
enum WeekToolbarDateContext
{
    ///
    /// @fcn        WeekToolbarDateContext.seed(on:now:calendar:)
    /// @brief      Seed the focused day with the current clock rounded down to a five-minute
    ///             boundary
    /// @details    Uses `calendar.dateComponents` and `calendar.date`
    ///
    /// @param[in]  day       Represented local day
    /// @param[in]  now       Clock used for retention or local-day calculations
    /// @param[in]  calendar  Calendar and timezone used for date interpretation
    ///
    /// @return     (Date) Focused-day date with a five-minute clock seed
    ///
    static func seed(on day: Date, now: Date = .now, calendar: Calendar = .current) -> Date
    {
        let clock = calendar.dateComponents([.hour, .minute], from: now)
        return calendar.date(bySettingHour: clock.hour ?? 9, minute: (clock.minute ?? 0) / 5 * 5,
                             second: 0, of: day) ?? day
    }


    ///
    /// @fcn        WeekToolbarDateContext.proposedDay(schedule:sourceDay:calendar:)
    /// @brief      Offer only the Start day when it differs from the source day
    /// @details    Uses `schedule.startIntent.when?.placementDay`, `StartDatePlacement.proposed`
    ///             and `PlanningDate.date`
    ///
    /// @param[in]  schedule   Entered optional Start and Finish values
    /// @param[in]  sourceDay  Day represented by the initially selected List
    /// @param[in]  calendar   Calendar and timezone used for date interpretation
    ///
    /// @return     (Date?) Different scheduled day, or nil when no destination choice is needed
    ///
    static func proposedDay(schedule: QuickCaptureSchedule, sourceDay: Date?,
                            calendar: Calendar = .current) -> Date?
    {
        let day = schedule.startIntent.isFlexible
            ? schedule.startIntent.when?.placementDay(calendar: calendar) : schedule.start
        return StartDatePlacement.proposed(value: day, kind: .date, previous: nil, previousKind: .date,
            sourceDay: sourceDay, calendar: calendar).flatMap {
                PlanningDate.date(PlanningDate.key($0, calendar: calendar), calendar: calendar)
            }
    }
}


///
/// Scheduling capture destination
///
/// @section    Purpose
///     Keeps personal collection identities separate from owner-local day List IDs
///
enum SchedulingCaptureDestination
{
    ///
    /// Selection for SchedulingCaptureDestination
    ///
    /// @section    Purpose
    ///     Keep owner-local List IDs distinct from stable personal-collection destination UUIDs
    ///
    enum Selection: Hashable
    {
        case list(Int)
        case personal(UUID)
        case day(Date)
    }

    static let titles = ["On the Table", "In the Queue", BrewSpace.title, "Scheduled"]

    ///
    /// Shortcut for SchedulingCaptureDestination
    ///
    /// @section    Purpose
    ///     Associate a creation shortcut with its list destination
    ///
    struct Shortcut: Identifiable
    {
        let title: String
        let selection: Selection

        ///
        /// @fcn        SchedulingCaptureDestination.Shortcut.id
        /// @brief      Identify Shortcut values
        /// @details    Returns `selection`
        ///
        /// @return     (Selection) id
        ///
        var id: Selection { selection }
    }

    ///
    /// @fcn        SchedulingCaptureDestination.shortcuts(personal:lists:personalOwners:)
    /// @brief      Library drafts use frozen numeric picker indices. Week drafts use personal owner
    ///             UUIDs. A repeated name needs the full picker rather than an ambiguous shortcut
    /// @details    Requires `owners.count + local.count == 1` before continuing
    ///
    /// @param[in]  personal        Personal ([PersonalCollection])
    /// @param[in]  lists           Lists ([KanbanList])
    /// @param[in]  personalOwners  Personal owners ([Int: UUID])
    ///
    /// @return     ([Shortcut]) shortcuts
    ///
    static func shortcuts(personal: [PersonalCollection], lists: [KanbanList],
                          personalOwners: [Int: UUID]) -> [Shortcut]
    {
        titles.compactMap { title in
            let owners = personal.filter { $0.title == title }
            let local = lists.filter { !$0.isArchived && personalOwners[$0.id] != nil && $0.title == title }
            guard owners.count + local.count == 1 else { return nil }
            if let owner = owners.first { return Shortcut(title: title, selection: .personal(owner.id)) }
            return local.first.map { Shortcut(title: title, selection: .list($0.id)) }
        }
    }


    ///
    /// @fcn        SchedulingCaptureDestination.choices(in:)
    /// @brief      Return eligible personal Lists in the same order as the shortcut row.
    /// @details    Uses `PersonalListNoteDraft.destinations`, `titles.flatMap` and
    ///             `available.filter`
    ///
    /// @param[in]  library  Current personal collections
    ///
    /// @return     ([PersonalCollection]) Active scheduling-List owners in the requested menu order
    ///
    static func choices(in library: [PersonalCollection]) -> [PersonalCollection]
    {
        let available = PersonalListNoteDraft.destinations(in: library)
        return titles.flatMap { title in available.filter { $0.title == title } }
    }


    ///
    /// @fcn        SchedulingCaptureDestination.add(_:to:library:calendar:)
    /// @brief      Build a creation snapshot for the selected personal collection using its stable
    ///             owner identity
    /// @details    Uses `owner.addNote`
    ///
    /// @param[in]  capture   Complete unsaved Card or Note submission
    /// @param[in]  ownerID   Stable collection or Week owner identifier
    /// @param[in]  library   Current personal collections
    /// @param[in]  calendar  Calendar and timezone used for date interpretation
    ///
    /// @return     (PersonalCollection) Updated personal collection; the caller remains responsible
    ///             for saving it
    ///
    /// @throws     Destination, title, identity allocation, or schedule validation fails
    ///
    static func add(_ capture: QuickCaptureSubmission, to ownerID: UUID,
        library: [PersonalCollection], calendar: Calendar) throws -> PersonalCollection
    {
        guard var owner = choices(in: library).first(where: { $0.id == ownerID }) else
        { throw CocoaError(.validationMissingMandatoryProperty) }
        try owner.addNote(title: capture.title, body: capture.body,
            presentation: capture.presentation, subtitle: capture.subtitle,
            attachments: capture.attachments, actions: capture.actions, schedule: capture.schedule,
            calendar: calendar, origin: capture.origin,
            location: capture.location, locationOptions: capture.locationOptions,
            iconAppearance: capture.iconAppearance, metadata: capture.metadata)
        return owner
    }
}


///
/// Toolbar composer request
///
/// @section    Purpose
///     Present toolbar creation with one immutable snapshot instead of separate sheet-state values
///
struct ToolbarComposerRequest: Identifiable
{
    var sharedCapture: SharedCapture? = nil
    let id = UUID()
    let lists: [KanbanList]
    let initialListID: Int?
    let presentation: ItemPresentation
    let scheduleDate: Date?
    let calendar: Calendar

    ///
    /// @fcn        ToolbarComposerRequest.init(lists:selectedListID:presentation:scheduleDate:calendar:now:)
    /// @brief      Freeze the destination choices and validate the selected identity against those
    ///             choices
    /// @details    Sets `lists`, `initialListID`, `presentation` and `scheduleDate` during
    ///             construction
    ///
    /// @param[in]  lists           Lists actually shown by the composer
    /// @param[in]  selectedListID  Resolved owner-local destination, if available
    /// @param[in]  presentation    Requested Card or Note format
    /// @param[in]  scheduleDate    Selected weekday's optional scheduling anchor
    /// @param[in]  calendar        Planning calendar used for today's fallback
    /// @param[in]  now             Current instant; injectable for weekday regression checks
    ///
    /// @return     (ToolbarComposerRequest) Initialized instance
    ///
    init(lists: [KanbanList], selectedListID: Int?, presentation: ItemPresentation,
         scheduleDate: Date?, calendar: Calendar, now: Date = .now)
    {
        self.lists = lists.filter { !$0.isArchived }
        self.initialListID = self.lists.first { $0.id == selectedListID }?.id
            ?? TodayListSelection.currentDayList(in: self.lists, date: now, calendar: calendar)?.id
        self.presentation = presentation
        self.scheduleDate = scheduleDate
        self.calendar = calendar
    }
}

///
/// New note session
///
/// @section    Purpose
///     Scope automatic cleanup to the single Note created by this editing session
///
@MainActor
final class NewNoteSession: ObservableObject
{
    let ownerID: UUID
    let initialCard: KanbanCard
    let initialDay: Date?
    let savedIDs: Binding<Set<Int>>
    let persist: (KanbanCard, UUID, Bool) -> Bool
    private(set) var latest: KanbanCard
    private(set) var closed = false

    ///
    /// @fcn        NewNoteSession.init(ownerID:card:savedIDs:initialDay:persist:)
    /// @brief      Retain the confirmed new identity and checked owner operations
    /// @details    Sets `ownerID`, `initialDay`, `savedIDs` and `persist` during construction
    ///
    /// @param[in]  ownerID     Owner ID (UUID)
    /// @param[in]  card        Card to process
    /// @param[in]  savedIDs    Saved I ds (Binding<Set<Int>>)
    /// @param[in]  initialDay  Initial day (Date?)
    /// @param[in]  persist     Callback for persist
    ///
    /// @return     (NewNoteSession) Initialized instance
    ///
    init(ownerID: UUID, card: KanbanCard, savedIDs: Binding<Set<Int>>, initialDay: Date? = nil,
         persist: @escaping (KanbanCard, UUID, Bool) -> Bool)
    {
        self.ownerID = ownerID
        initialCard = card
        self.initialDay = initialDay
        latest = card
        self.savedIDs = savedIDs
        self.persist = persist
    }


    ///
    /// @fcn        NewNoteSession.hasContent(_:baselineAppearance:)
    /// @brief      Treat metadata and media as intentional content, including photo-only Notes
    /// @details    Uses `text.contains` and `PlanRichText.plain`
    ///
    /// @param[in]  card                Card to process
    /// @param[in]  baselineAppearance  Baseline appearance (ItemAppearance?)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    static func hasContent(_ card: KanbanCard,
                           baselineAppearance: ItemAppearance? = nil) -> Bool
    {
        let text = [card.word, card.subtitleOverride ?? "", card.descriptionOverride ?? ""]
        return text.contains { !PlanRichText.plain($0)
            .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            || !(card.attachments ?? []).isEmpty || !card.checklists.isEmpty
            || !card.comments.isEmpty || !card.members.isEmpty || !card.labelIDs.isEmpty
            || !(card.reactions ?? []).isEmpty || card.startSchedule.isSet || card.finishSchedule.isSet
            || !(card.metadata?.keywords ?? []).isEmpty || !(card.metadata?.fields ?? []).isEmpty
            || card.location != nil || !(card.locationOptions ?? []).isEmpty
            || card.appearance != baselineAppearance || card.isTitleChecked || card.isEditingLocked
            || card.presentation != .note || card.displayFormat != .note
            || !(card.todayFocusTitle ?? "").isEmpty
    }


    ///
    /// @fcn        NewNoteSession.save(_:)
    /// @brief      Accept only this session's identity and publish only a successful save
    /// @details    Requires `!closed, card.id == initialCard.id, persist(card, ownerID, false)`
    ///             before continuing
    ///
    /// @param[in]  card  Card to process
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func save(_ card: KanbanCard) -> Bool
    {
        guard !closed, card.id == initialCard.id, persist(card, ownerID, false) else { return false }
        latest = card
        return true
    }


    ///
    /// @fcn        NewNoteSession.finish(_:movedOwnerID:isSaved:)
    /// @brief      Delete only a still-empty new Note; failure keeps the session and editor open
    /// @details    Requires `persist(card, movedOwnerID ?? ownerID, removing)` before continuing
    ///
    /// @param[in]  card          Card to process
    /// @param[in]  movedOwnerID  Moved owner ID (UUID?)
    /// @param[in]  isSaved       Is saved (Bool)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func finish(_ card: KanbanCard, movedOwnerID: UUID? = nil, isSaved: Bool = false) -> Bool
    {
        guard !closed, card.createdAt == initialCard.createdAt,
              card.id == initialCard.id || movedOwnerID != nil else { return false }
        let removing = !Self.hasContent(card, baselineAppearance: initialCard.appearance)
            && !isSaved && (movedOwnerID != nil || !savedIDs.wrappedValue.contains(card.id))
        // Confirm the complete final snapshot, including any previously rejected media edit
        guard persist(card, movedOwnerID ?? ownerID, removing) else { return false }
        latest = card
        closed = true
        return true
    }


    ///
    /// @fcn        NewNoteSession.delete
    /// @brief      Remove this new Note only after its owner confirms the save
    /// @details    Requires `!closed, persist(latest, ownerID, true)` before continuing
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func delete() -> Bool
    {
        guard !closed, persist(latest, ownerID, true) else { return false }
        closed = true
        return true
    }
}


///
/// New note creation access
///
/// @section    Purpose
///     Let creation surfaces request a persisted Note without guessing owner-local identities
///
struct NewNoteCreationAccess
{
    var create: (@MainActor (UUID?, Int?, String, String, String) -> NewNoteSession?)? = nil
}

///
/// New note creation access key
///
/// @section    Purpose
///     Leave previews and non-workspace drafts on their existing explicit creation path
///
private struct NewNoteCreationAccessKey: EnvironmentKey
{
    static let defaultValue = NewNoteCreationAccess()
}

extension EnvironmentValues
{
    ///
    /// @fcn        EnvironmentValues.newNoteCreation
    /// @brief      Supply the workspace's checked automatic-Note creation boundary
    /// @details    Uses `NewNoteCreationAccessKey` as the environment key for reading and writing
    ///             this value
    ///
    /// @return     (NewNoteCreationAccess) new note creation
    ///
    var newNoteCreation: NewNoteCreationAccess
    {
        get { self[NewNoteCreationAccessKey.self] }
        set { self[NewNoteCreationAccessKey.self] = newValue }
    }
}

///
/// Suggest placement only for a changed date-bearing Start value, never a due date or time-only
/// edit.
///
/// @section    Purpose
///     Decide when a new item's start day can supply its destination
///
enum StartDatePlacement
{
    ///
    /// A picker choice overrides the current date. A later, different day needs consent.
    ///
    /// @section    Purpose
    ///     Identify the list proposed for the selected start day
    ///
    enum Destination: Equatable
    {
        case followStart
        case manual(keeping: Date?)

        ///
        /// @fcn        StartDatePlacement.Destination.needsConfirmation(for:calendar:)
        /// @brief      Check whether Destination needs confirmation
        /// @details    Maps each case to its needs confirmation, including `followStart` and
        ///             `manual`
        ///
        /// @param[in]  day       Planning day to use
        /// @param[in]  calendar  Calendar used for local date calculations
        ///
        /// @return     (Bool) Whether the condition holds
        ///
        func needsConfirmation(for day: Date, calendar: Calendar) -> Bool
        {
            switch self
            {
            case .followStart: return false
            case .manual(let kept): return kept.map { !calendar.isDate($0, inSameDayAs: day) } ?? true
            }
        }
    }

    ///
    /// @fcn        StartDatePlacement.proposed(value:kind:previous:previousKind:sourceDay:calendar:)
    /// @brief      Resolve proposed for StartDatePlacement
    /// @details    Uses `calendar.isDate`
    ///
    /// @param[in]  value         Input value
    /// @param[in]  kind          Kind (CardDateKind)
    /// @param[in]  previous      Previous (Date?)
    /// @param[in]  previousKind  Previous kind (CardDateKind)
    /// @param[in]  sourceDay     Source day (Date?)
    /// @param[in]  calendar      Calendar used for local date calculations
    ///
    /// @return     (Date?) proposed when available
    ///
    static func proposed(value: Date?, kind: CardDateKind, previous: Date?, previousKind: CardDateKind,
                         sourceDay: Date?, calendar: Calendar) -> Date?
    {
        guard kind.includesDate, let value else { return nil }
        if previousKind.includesDate, let previous, calendar.isDate(value, inSameDayAs: previous) { return nil }
        if let sourceDay, calendar.isDate(value, inSameDayAs: sourceDay) { return nil }
        return value
    }
}
