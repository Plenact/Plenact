// --------------------------------------------------------------------------------------------------
// @file       NewItemComposer.swift
// @brief      Card capture drafts and automatic Note editing
// @details    Retains Card capture drafts and opens new workspace Notes in the regular editor.
//             Creation, editing and empty-note cleanup use checked owner callbacks
//
// --------------------------------------------------------------------------------------------------
import AVFoundation
import PhotosUI
import Speech
import SwiftUI


///
/// Edits a full Card or Note creation draft
///
/// @section    Purpose
///     Combines writing, templates, scheduling and media with checked owner callbacks.
///     Workspace New Notes open immediately; other capture drafts retain explicit submission
///
struct QuickNoteComposer: View
{
    @Environment(\.planningCalendarAccess) private var planningAccess
    @Environment(\.newNoteCreation) private var automaticNoteCreation
    @Environment(\.cardMovementSource) private var automaticNoteSource
    let automaticNoteOwnerID: UUID?
    let automaticNotePersonalOwners: [Int: UUID]
    @State private var selectedPersonalID: UUID?
    var includesSchedulingLists = true

    private var personalDestinations: [PersonalCollection]
    {
        includesSchedulingLists
            ? SchedulingCaptureDestination.choices(in: planningAccess?.library ?? []) : []
    }

    private var destinationIsAvailable: Bool
    {
        if chosenStartDestination != nil { return true }
        if let selectedPersonalID
        {
            return personalDestinations.contains { $0.id == selectedPersonalID }
        }
        return lists.contains { $0.id == selectedListID && !$0.isArchived }
    }

    private var destinationSelection: Binding<SchedulingCaptureDestination.Selection?>
    {
        Binding(get: {
            if let day = chosenStartDestination { return .day(day) }
            return selectedPersonalID.map { .personal($0) } ?? selectedListID.map { .list($0) }
        }, set: { selection in
            switch selection
            {
            case .day: destinationMode = .followStart; return
            case .personal(let id): selectedPersonalID = id; selectedListID = nil
            case .list(let id): selectedListID = id; selectedPersonalID = nil
            case nil: selectedListID = nil; selectedPersonalID = nil
            }
            destinationMode = .manual(keeping: startDay)
        })
    }

    /// @fcn        QuickNoteComposer.saveCapture
    /// @brief      Route creation to the selected personal owner or the existing checked List
    ///             callback
    ///
    /// @param[in] capture Complete unsaved Card or Note submission
    ///
    /// @return     (Bool) True only when the selected destination accepts the full submission
    private func saveCapture(_ capture: QuickCaptureSubmission, destinationDay: Date?) -> Bool
    {
        if let day = destinationDay
        {
            if let onSaveDayCapture { return onSaveDayCapture(capture, day) }
            guard let access = planningAccess else { return false }
            do
            {
                guard let source = access.document.week(for: day) ?? access.document.weeks.first else { return false }
                let result = try WeekToolbarCaptureCreation.make(capture, source: source, selectedDay: day, document: access.document)
                guard access.saveWeek(result.week) else { return false }
                ActivityRecentStore.rememberCreated(result.createdCards, ownerID: result.week.id)
                return true
            }
            catch { return false }
        }
        guard let selectedPersonalID else { return onSaveCapture?(capture) == true }
        guard let access = planningAccess else { return false }
        do
        {
            let owner = try SchedulingCaptureDestination.add(capture, to: selectedPersonalID,
                library: access.library, calendar: creationCalendar)
            guard access.saveLibrary(owner) else { return false }
            ActivityRecentStore.rememberCreated(in: owner,
                replacing: access.library.first { $0.id == selectedPersonalID })
            return true
        }
        catch { return false }
    }

    @State private var contextFocused = false
    @State private var bodyFocused = false
    @FocusState private var titleFocused: Bool
    @State private var cardTitleFocused = false
    @State private var isFullscreen = false
    @State private var keyboardContextID     = UUID()                                           /* Keyboard context ID        */
    @State private var confirmDiscardShare = false
    let sharedCapture: SharedCapture?
    @StateObject private var attachmentDraft: CreationAttachmentDraft                        /* Attachment draft           */
    @Binding var lists: [KanbanList]                                                            /* Current destination lists  */
    let onSave:         (Int, String, String, String, ItemPresentation?, [String]?) -> Void     /* Persist the edited value   */
    let template:       QuickCaptureTemplate?                                                   /* Reusable planning template */
    let captureAction:  TodayCaptureAction?                                                     /* Capture action             */
    let scheduleDayForList: ((Int) -> Date?)?
    let onSaveDayCapture: ((QuickCaptureSubmission, Date) -> Bool)?
    @State private var showsScheduleDestinationChoice = false
    @State private var destinationMode = StartDatePlacement.Destination.followStart
    @State private var placementCompletesCreation = false
    @State private var proposedScheduleDay: Date?
    let creationCalendar: Calendar
    let draftKey:       String?                                                                 /* Draft key                  */
    @StateObject private var draftSaves = TextEditSaveScheduler()
    @State private var acceptsDraftEdits = true                                                 /* Accepts draft edits        */
    let onCreated: () -> Void
    #if DEBUG
    // Let hosted tests invoke the mounted Add action without relying on private toolbar views.
    var registerAddForTesting: ((@escaping () -> Void) -> Void)?
    #endif
    let onSaveCapture:                ((QuickCaptureSubmission) -> Bool)?                       /* Save capture callback      */
    @State private var drawings:      [DrawingCaptureDraft] = []                                /* Editable drawing originals */
    @State private var offeredDrawing                       = false                             /* Offered drawing            */

    @State private var drawingToEdit: DrawingCaptureDraft?                      /* Drawing to edit                     */
    @State private var photos:         [QuickCapturePhoto] =                    /* Photo selections or gallery entries */
        []
    @State private var photoSelection: [PhotosPickerItem]  = []                 /* Photo selection                     */
    @State private var showsPhotoSources                   = false              /* Photo Sources visibility            */
    @State private var showsPhotoLibrary                   = false              /* Photo Library visibility            */
    @State private var showsCamera                         = false              /* Camera visibility                   */
    @State private var offeredPhotoSources                 = false              /* Offered photo sources               */
    @State private var importingPhotos                     = false              /* Importing photos                    */
    @State private var mediaError: String?                                      /* Media error                         */
    @StateObject private var voice                             =                /* Speech capture state                */
        QuickCaptureVoice()
    @State private var voiceSaveOption: VoiceCaptureSaveOption = .both          /* Voice save option                   */
    @State private var replaceRecording                        = false          /* Replace recording                   */
    @State private var startIntent = PlenactSchedule.Intent()
    @State private var stopIntent = PlenactSchedule.Intent()
    @State private var draftPlanReminder: PlanItemReminder?
    @State private var hasStartDate                            = false          /* Start Date availability             */
    @State private var hasStopDate                             = false          /* Stop Date availability              */
    @State private var startDate                               = Date.now       /* Start date                          */
    @State private var stopDate                                = Date.now       /* Stop date                           */
    @State private var includesDateTime                        = false          /* Includes date time                  */
    @Environment(\.scenePhase) private var scenePhase                           /* Scene phase                         */

    private var schedule: QuickCaptureSchedule          /* Item date and time settings */
    {
        QuickCaptureSchedule(
            start: hasStartDate && !startIntent.isFlexible ? startDate : nil,
            stop: hasStopDate && !stopIntent.isFlexible ? stopDate : nil,
            includesTime: includesDateTime, planReminder: hasStartDate ? draftPlanReminder : nil,
            startIntent: hasStartDate ? startIntent : .init(), stopIntent: hasStopDate ? stopIntent : .init())
    }

    private var voiceReady: Bool        /* Voice ready */
    {
        guard captureAction == .voice else
        {
            return true
        }

        return !voice.isStarting && !voice.isRecording && !voice.isTranscribing
        && (!voiceSaveOption.savesAudio || voice.recordingURL != nil)
        && (!voiceSaveOption.savesText || !voice.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }


    // System appearance keeps the Card creation colors adaptive
    @Environment(\.colorScheme) private var composerColorScheme

    @Environment(\.dismiss) private var dismiss         /* Close the full-size editor */

    private let presentation: ItemPresentation           /* Current presentation style */
    @State private var createdAt   = Date.now                   /* Created at                 */
    @State private var subtitle    = ""                         /* Supporting item text       */
    @State private var title       = ""                         /* New card title             */
    @State private var description = ""                         /* Optional card detail       */
    @State private var actions:        [KanbanChecklistItem]    /* Available item operations  */

    @State private var captureMetadata: CardMetadata?
    @State private var iconAppearance: ItemAppearance?
    @State private var location: String?
    @State private var locationOptions: [String] = []
    @State private var showsLocations = false
    @State private var showsQuickDates = false
    @State private var selectedListID: Int?     /* Destination selected in the form */


    ///
    /// @fcn        QuickNoteComposer.init(lists:initialListID:initialTitle:template:onSave:)
    /// @brief      Configure the card composer with destinations and a submission callback
    /// @details    Seeds the optional destination without mutating lists; the form validates
    ///             that the selected identity still exists before permitting Add
    ///
    /// @param[in]  lists                Binding to available destination lists
    /// @param[in]  initialListID        Optional initially selected destination identity
    /// @param[in]  initialTitle         Existing inline title transferred into the composer
    /// @param[in]  template             Optional local starting point with explicit Card/Note presentation
    /// @param[in]  onSave               Callback receiving destination, text, and optional template presentation/actions
    /// @param[in]  draftKey             Optional preference key for retaining unsaved composer writing
    /// @param[in]  captureAction        Optional capture mode used to configure initial creation controls
    /// @param[in]  initialPresentation  Optional explicit Card or Note presentation before applying
    ///             destination defaults
    /// @param[in]  onSaveCapture        Optional checked full-submission callback; rejected saves keep
    ///             the draft available
    ///
    /// @return     (QuickNoteComposer) initialized unsaved composer
    ///
    init(
        lists:               Binding<[KanbanList]>,
        initialListID:       Int?,
        automaticNoteOwnerID: UUID? = nil,
        automaticNotePersonalOwners: [Int: UUID] = [:],
        includesSchedulingLists: Bool = true,
        sharedCapture: SharedCapture? = nil,
        initialTitle:        String                = "",
        draftKey:            String?               = nil,
        template:            QuickCaptureTemplate? = nil,
        captureAction:       TodayCaptureAction?   = nil,
        initialPresentation: ItemPresentation?     = nil,
        initialScheduleDate: Date? = nil,
        creationCalendar: Calendar = .current,
        scheduleDayForList: ((Int) -> Date?)? = nil,
        onSaveDayCapture: ((QuickCaptureSubmission, Date) -> Bool)? = nil,
        onCreated: @escaping () -> Void = {},
        onSaveCapture:       ((QuickCaptureSubmission)                                             -> Bool)? = nil,
        onSave:              @escaping (Int, String, String, String, ItemPresentation?, [String]?) -> Void
    )
    {
        self.sharedCapture = sharedCapture
        _attachmentDraft = StateObject(wrappedValue: CreationAttachmentDraft(sharedFile: sharedCapture?.file))
        self.automaticNoteOwnerID = automaticNoteOwnerID
        self.automaticNotePersonalOwners = automaticNotePersonalOwners
        self.includesSchedulingLists = includesSchedulingLists
        _lists = lists
        self.draftKey = draftKey
        self.creationCalendar = creationCalendar
        self.scheduleDayForList = scheduleDayForList
        self.onSaveDayCapture = onSaveDayCapture
        if let day = initialScheduleDate
        {
            let seed = WeekToolbarDateContext.seed(on: day, calendar: creationCalendar)
            _startDate = State(initialValue: seed)
            _stopDate = State(initialValue: seed)
        }

        let savedDraft = draftKey.map           /* Saved draft */
        {
            ListCreationDraft.load(key: $0)
        }

        _subtitle = State(initialValue: savedDraft?.subtitle ?? "")
        presentation = captureAction?.presentation ?? template?.presentation ?? initialPresentation ?? lists
            .wrappedValue.first(where:
                {
                    $0.id == initialListID
                })?.newItemPresentation ?? .card

        // Explicit inline writing takes priority over a previously retained composer title
        let suppliedTitle =     /* Supplied title */
            initialTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : initialTitle

        _title = State(
            initialValue: template?.draftTitle(capturedTitle: initialTitle) ?? suppliedTitle ?? savedDraft?.title
            ?? initialTitle)
        _description = State(initialValue: template?.body ?? savedDraft?.description ?? "")
        _actions = State(
            initialValue: captureAction == .checklist
            ? [KanbanChecklistItem(title: "")] : (template?.actions ?? []).map
            {
                KanbanChecklistItem(title: $0)
            })
        _selectedListID = State(initialValue: initialListID)
        self.template = template
        self.captureAction = captureAction
        self.onCreated = onCreated
        self.onSaveCapture = onSaveCapture
        self.onSave = onSave
    }


    ///
    /// @fcn        QuickNoteComposer.trimmedTitle
    /// @brief      Normalize the card title for validation and submission
    /// @details    Removes leading and trailing whitespace/newlines without altering internal text
    ///
    /// @return     (String) normalized title
    /// @post       The editable title draft remains unchanged
    ///
    private var trimmedTitle: String                            /* Trimmed title                             */
    {                                                           /* Card title without surrounding whitespace */
        CardCreationText.submissionTitle(title, description: description, presentation: presentation)
    }


    /// @fcn        QuickNoteComposer.requestCreation
    /// @brief      Ask about a different scheduled day before committing a Week-context draft
    ///
    /// @return     (Void) No return value
    private func requestCreation()
    {
        if offerStartPlacement(completesCreation: true) { return }
        commitCreation(destinationDay: chosenStartDestination)
    }

    private var startDay: Date?
    {
        guard hasStartDate else { return nil }
        return WeekToolbarDateContext.proposedDay(schedule: schedule, sourceDay: nil, calendar: creationCalendar)
    }

    private var alternateDay: Date?
    {
        guard hasStartDate, planningAccess != nil, onSaveCapture != nil || selectedPersonalID != nil
        else { return nil }
        var source = selectedListID.flatMap { scheduleDayForList?($0) }
        if source == nil, selectedPersonalID == nil, let listID = selectedListID,
           automaticNotePersonalOwners[listID] == nil, let document = planningAccess?.document
        {
            let ownerID = automaticNoteOwnerID ?? automaticNoteSource
            let week = ownerID.flatMap { id in document.weeks.first { $0.id == id } }
                ?? (ownerID == nil ? document.weeks.first { $0.startKey == document.currentWeekKey } : nil)
            if let key = week?.dayListIDs.first(where: { $0.value == listID })?.key
            { source = PlanningDate.date(key, calendar: creationCalendar) }
        }
        return WeekToolbarDateContext.proposedDay(schedule: schedule, sourceDay: source, calendar: creationCalendar)
    }

    private var chosenStartDestination: Date?
    {
        destinationMode == .followStart ? alternateDay : nil
    }

    @discardableResult
    private func offerStartPlacement(completesCreation: Bool = false) -> Bool
    {
        if let proposed = alternateDay, schedule.isValid(calendar: creationCalendar),
           destinationMode.needsConfirmation(for: proposed, calendar: creationCalendar)
        {
            proposedScheduleDay = proposed
            placementCompletesCreation = completesCreation
            showsScheduleDestinationChoice = true
            return true
        }
        return false
    }


    /// @fcn        QuickNoteComposer.commitCreation
    /// @brief      Commit draft content and media together, leaving the editor open when
    ///             persistence is rejected
    ///
    /// @return     (Void) No return value
    private func commitCreation(destinationDay: Date?)
    {
        #if DEBUG
        PerformanceStack.sample("capture")
        #endif
        guard destinationIsAvailable
        else
        {
            return
        }

        let editedActions = actions.map         /* Edited actions */
        {
            $0.title.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        .filter
        {
            !$0.isEmpty
        }

        let originalBody =      /* Original body */
        presentation == .note
        ? description : description.trimmingCharacters(in: .whitespacesAndNewlines)
        let body =                                                                      /* Note or description text */
        captureAction == .voice
        ? voiceSaveOption.body(existing: originalBody, transcript: voice.transcript) : originalBody
        let actionTitles: [String]? =                                                   /* Action titles */
        template != nil || captureAction == .checklist || !editedActions.isEmpty
        ? editedActions : nil

        if onSaveCapture != nil || selectedPersonalID != nil
        {
            guard voiceReady, schedule.isValid(calendar: creationCalendar) else
            {
                return
            }

            do
            {
                let audio =     /* Audio attachment content */
                captureAction == .voice && voiceSaveOption.savesAudio ? try voice.audioData() : nil

                guard
                try attachmentDraft.save(commit:
                    {
                        additional in
                        try QuickCaptureMediaCommit.save(
                            photos, audio: audio, drawings: drawings,
                            commit:
                            {
                                attachments in
                                saveCapture(
                                    QuickCaptureSubmission(
                                        listID: selectedListID ?? 0, title: presentation == .note ? title : trimmedTitle, body: body,
                                        subtitle: subtitle.trimmingCharacters(
                                            in: .whitespacesAndNewlines), presentation: presentation,
                                        actions: actionTitles, attachments: attachments + additional,
                                        schedule: hasStartDate || hasStopDate ? schedule : nil,
                                        origin: template.map { .template($0.title) } ?? .createdHere,
                                        location: location, locationOptions: locationOptions,
                                        iconAppearance: iconAppearance, metadata: captureMetadata), destinationDay: destinationDay)
                            })
                    })
                else
                {
                    mediaError =

                            """
                            This capture could not be saved. Your draft is still \
                            open; check its List and try again
                            """
                        ;

                    return
                }
            }
            catch
            {
                mediaError =

                        """
                        Your capture couldn't be saved. Your draft is still open; \
                        please try again
                        """
                    ;

                return
            }
        }
        else
        {
            guard attachmentDraft.entries.isEmpty else
            {
                mediaError =
                    """
                    This destination couldn't save attachments. Your draft is \
                    still open
                    """
                ;

                return
            }

            onSave(
                selectedListID ?? 0, presentation == .note ? title : trimmedTitle, body,
                subtitle.trimmingCharacters(in: .whitespacesAndNewlines), presentation, actionTitles)
        }

        finishDraft()
        do { try sharedCapture?.remove() }
        catch { DatabaseActivity.shared.report("Saved, but the shared copy could not be removed") }
        onCreated()
        dismiss()
    }


    ///
    /// @fcn        QuickNoteComposer.body
    /// @brief      Present card text entry and destination selection
    /// @details    Accepts an explicit title or a numbered list and requires a valid List;
    ///             Add trims the title/Card description but preserves Note body whitespace
    ///             before submitting to the callback and dismissing the composer
    ///
    /// @return     (some View) large-sheet navigation form with Cancel and Add actions
    /// @post       Cancel discards the draft; creating/persisting a submitted card belongs to onSave
    ///
    @ViewBuilder
    private var destinationShortcuts: some View
    {
        let shortcuts = SchedulingCaptureDestination.shortcuts(
            personal: personalDestinations, lists: lists, personalOwners: automaticNotePersonalOwners)
        if !shortcuts.isEmpty
        {
            CaptureListShortcuts(choices: shortcuts,
                selected: destinationSelection.wrappedValue)
            { selection in
                destinationSelection.wrappedValue = selection
            }
            .listRowInsets(EdgeInsets(top: 3, leading: 12, bottom: 3, trailing: 12))
        }
        brewReminderHint
    }

    @ViewBuilder
    private var brewReminderHint: some View
    {
        if chosenStartDestination == nil,
           personalDestinations.contains(where: { $0.id == selectedPersonalID && $0.isBrew })
            || lists.contains(where: { $0.id == selectedListID && $0.title == BrewSpace.title })
        {
            Label {
                Text("Dates are kept. Reminders and alarms pause while this is brewing.")
            } icon: {
                PlenactTeapot(steaming: false).frame(width: 20, height: 20)
            }
            .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func destinationTitle(_ day: Date) -> String
    {
        var format: Date.FormatStyle = .dateTime.weekday(.wide).month(.abbreviated).day().year()
        format.timeZone = creationCalendar.timeZone
        format.calendar = creationCalendar
        return day.formatted(format)
    }

    private var destinationPicker: some View
    {
        Picker("List", selection: destinationSelection)
        {
            if let day = alternateDay
            {
                Text(destinationTitle(day)).tag(Optional(SchedulingCaptureDestination.Selection.day(day)))
                Divider()
            }
            Text("Choose a list").tag(nil as SchedulingCaptureDestination.Selection?)
            if !personalDestinations.isEmpty
            {
                ForEach(personalDestinations)
                { owner in
                    Text(owner.title).tag(Optional(
                        SchedulingCaptureDestination.Selection.personal(owner.id)))
                }
                Divider()
            }
            ForEach(lists.filter { !$0.isArchived })
            { list in
                Text(list.title).tag(Optional(SchedulingCaptureDestination.Selection.list(list.id)))
            }
        }
        .pickerStyle(.menu)
    }


    private var drawingControls: some View      /* Drawing controls */
    {
        VStack(alignment: .leading, spacing: 12)
        {
            ForEach(drawings)
            {
                drawing in
                HStack
                {
                    Button
                    {
                        drawingToEdit = drawing
                    }
                    label:
                    {
                        Image(uiImage: drawing.preview).resizable().scaledToFit().frame(maxHeight: 150)
                    } .buttonStyle(.plain).accessibilityLabel("Edit drawing")
                    Button("Remove drawing", systemImage: "trash", role: .destructive)
                    {
                        drawings.removeAll
                        {
                            $0.id == drawing.id
                        }
                    }
                    .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
                }
            }

            Button("Add drawing", systemImage: "pencil.tip")
            {
                drawingToEdit = DrawingCaptureDraft()
            }
            .frame(minHeight: 44).disabled(drawings.count >= 6)
            Text(
                """
                Drawings stay editable. Tap a preview to edit or export it. They are attached when \
                you tap Add
                """
            )
            .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var dateControls: some View         /* Date controls */
    {
        VStack(alignment: .leading, spacing: 12)
        {
            if !(hasStartDate && startIntent.isFlexible || hasStopDate && stopIntent.isFlexible) {
                ExpectedWindowButton(start: startDate, finish: hasStopDate ? stopDate : nil,
                    expected: startIntent.expected == true,
                    onSaved: { if !showsQuickDates { offerStartPlacement() } }) { window, enabled in
                        startDate = window.start
                        stopDate = window.finish
                        includesDateTime = true
                        hasStartDate = true
                        hasStopDate = true
                        startIntent.when = nil
                        stopIntent.when = nil
                        startIntent.period = nil
                        stopIntent.period = nil
                        startIntent.expected = enabled ? true : nil
                        return true
                    }
                    .environment(\.calendar, creationCalendar)
            }
            Toggle("Start date", isOn: $hasStartDate)
            if hasStartDate
            {
                PlenactCreationScheduleField(title: "Start", selection: $startDate,
                    includesTime: includesDateTime, intent: $startIntent, reminder: $draftPlanReminder, onSaved: {
                        if !showsQuickDates { offerStartPlacement() }
                    })
                    .environment(\.calendar, creationCalendar)
            }

            Toggle("Stop date", isOn: $hasStopDate)
            if hasStopDate
            {
                PlenactCreationScheduleField(title: "Stop", selection: $stopDate,
                    includesTime: includesDateTime, intent: $stopIntent)
                    .environment(\.calendar, creationCalendar)
            }

            if (hasStartDate && !startIntent.isFlexible) || (hasStopDate && !stopIntent.isFlexible) {
                Toggle("Include times", isOn: $includesDateTime)
            }
            Text(
                """
                Choose Flexible for a general time. A flexible stop is a preference, not a deadline.
                """
            )
            .font(.caption).foregroundStyle(.secondary)
            if hasStartDate && !StartReminderRules.isValid(draftPlanReminder, kind: includesDateTime && !startIntent.isFlexible ? .dateAndTime : .date, owningDay: nil, flexible: startIntent.isFlexible)
            { Text("Open Start to choose a reminder day or time").foregroundStyle(.red) }
            else if !schedule.isValid(calendar: creationCalendar)
            {
                Text(includesDateTime ? "Stop must be after Start" : "Stop must be on or after Start").foregroundStyle(.red)
            }
        }
        .onChange(of: hasStartDate && hasStopDate && includesDateTime && !startIntent.isFlexible && !stopIntent.isFlexible) {
            _, compatible in
            if !compatible { startIntent.expected = nil }
        }
    }

    private var voiceControls: some View        /* Voice controls */
    {
        VStack(alignment: .leading, spacing: 12)
        {
            Picker("Save as", selection: $voiceSaveOption)
            {
                ForEach(VoiceCaptureSaveOption.allCases)
                {
                    option in
                    Text(option.rawValue).tag(option)
                }
            } .pickerStyle(.segmented)
            if voice.isRecording
            {
                Label("Recording · up to 60 seconds", systemImage: "record.circle").foregroundStyle(.red)
                Button("Stop recording", systemImage: "stop.circle")
                {
                    voice.stop()
                } .frame(minHeight: 44)
            }
            else
            {
                Button(voice.recordingURL == nil ? "Record a thought" : "Record again", systemImage:
                    "mic"
                )
                {
                    if voice.recordingURL != nil
                    {
                        replaceRecording = true
                    }
                    else
                    {
                        Task
                        {
                            await voice.start()
                        }
                    }
                } .frame(minHeight: 44).disabled(voice.isStarting || voice.isTranscribing)
                if voice.isStarting
                {
                    ProgressView("Preparing microphone…")
                }

                if let url = voice.recordingURL
                {
                    AudioAttachmentPlayer(url: url)
                }
            }

            if voiceSaveOption.savesText
            {
                if voice.isTranscribing
                {
                    ProgressView("Transcribing…")
                    Button("Cancel transcription")
                    {
                        voice.cancelTranscription()
                    }
                }
                else if voice.recordingURL != nil
                {
                    Button(
                        voice.transcript.isEmpty ? "Transcribe recording" : "Transcribe again",
                        systemImage: "text.bubble"
                    )
                    {
                        Task
                        {
                            await voice.transcribe()
                        }
                    }
                    .disabled(voice.isRecording)
                }

                TextField("Transcript · review or edit before saving", text: $voice.transcript, axis: .vertical)
                .textInputAutocapitalization(.sentences)
                .lineLimit(3 ... 10).disabled(voice.isRecording || voice.isTranscribing)
            }

            if let error = voice.errorMessage
            {
                Text(error).font(.callout).foregroundStyle(.secondary)
            }

            Text(
                """
                Audio keeps the recording; Text adds your reviewed transcript to the item's \
                writing; Both keeps each. Transcription uses Apple’s speech recognition and may \
                need an internet connection. Nothing is added to your List until you tap Add
                """
            )
            .font(.caption).foregroundStyle(.secondary)
        }
    }


    private var photoControls: some View        /* Photo controls */
    {
        VStack(alignment: .leading, spacing: 12)
        {
            if importingPhotos
            {
                ProgressView("Preparing photos…")
            }

            ForEach(photos)
            {
                photo in
                HStack
                {
                    if let image = photo.image
                    {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 140)
                        .accessibilityLabel("Photo to attach")
                    }

                    Button("Remove photo", systemImage: "trash", role: .destructive)
                    {
                        photos.removeAll
                        {
                            $0.id == photo.id
                        }
                    }
                    .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
                }
            }

            Button("Add photo", systemImage: "camera")
            {
                showsPhotoSources = true
            }
            .frame(minHeight: 44).disabled(importingPhotos)
            Text(
                """
                Photos are attached when you tap Add. Cancelling leaves your original Quick \
                capture title in place
                """
            )
            .font(.caption).foregroundStyle(.secondary)
        }
    }


    ///
    /// @fcn        QuickNoteComposer.openCamera
    /// @brief      Open camera capture when the device supports it
    /// @details    Checks capture availability and authorization before presenting, retaining user-facing feedback
    ///             when the camera cannot be used
    ///
    /// @return     (Void) no return value
    ///
    @MainActor private func openCamera() async
    {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else
        {
            mediaError = "A camera isn't available on this device. Choose Photo library instead"

            return
        }

        let status  =                                           /* Current operation status */
            AVCaptureDevice.authorizationStatus(for: .video)
        var allowed = status == .authorized                     /* Permitted input values   */

        if status == .notDetermined
        {
            allowed = await AVCaptureDevice.requestAccess(for: .video)
        }

        if allowed
        {
            showsCamera = true
        }
        else
        {
            mediaError =
                                    """
                                    Camera access is unavailable. You can allow it in Settings → \
                                    Plenact, or choose Photo library
                                    """
        }
    }


    ///
    /// @fcn        QuickNoteComposer.importPhotos
    /// @brief      Import selected photo data into the capture draft
    /// @details    Loads the current selections asynchronously and updates the in-memory photo draft without creating
    ///             owner records yet
    ///
    /// @return     (Void) no return value
    ///
    @MainActor private func importPhotos() async
    {
        guard !photoSelection.isEmpty else
        {
            return
        }

        importingPhotos = true

        defer
        {
            importingPhotos = false;
            photoSelection = []
        }

        do
        {
            for item in photoSelection
            {
                guard let data = try await item.loadTransferable(type: Data.self), UIImage(data: data) != nil else
                {
                    throw CocoaError(.fileReadCorruptFile)
                }

                try Task.checkCancellation()
                photos.append(
                    QuickCapturePhoto(
                        data: data, fileExtension: item.supportedContentTypes.first?.preferredFilenameExtension ??
                            "jpg"
                    ))
            }
        }
        catch is CancellationError
        {
            return
        }
        catch
        {
            mediaError =
                """
                Some photos couldn't be prepared. Your draft and any photos already added are \
                still here
                """
        }
    }


    ///
    /// @fcn        QuickNoteComposer.finishDraft
    /// @brief      Clear a finished draft and reject late editor updates
    /// @details    Disables draft edits before clearing retained draft content so keyboard dismissal cannot recreate
    ///             it
    ///
    /// @return     (Void) no return value
    ///
    private func finishDraft()
    {
        draftSaves.cancel()
        acceptsDraftEdits = false
        PlenactKeyboard.shared.removeContext(keyboardContextID)
        voice.cleanup()

        if let draftKey
        {
            ListCreationDraft.clear(key: draftKey)
        }
    }


    ///
    /// @fcn        QuickNoteComposer.registerKeyboardDraft
    /// @brief      Register creation actions for the active keyboard context
    /// @details    Provides the current composer actions to the shared keyboard context without committing a new
    ///             item
    ///
    /// @return     (Void) no return value
    ///
    private func registerKeyboardDraft()
    {
        PlenactKeyboard.shared.setContext(
            keyboardContextID,
            actions: KeyboardCardActions(
                exit:
                {
                    if sharedCapture != nil { confirmDiscardShare = true; return }
                    finishDraft()
                    dismiss()
                },
                attachment: attachmentDraft.openSources,
                checklist: presentation == .card
                ?
                {
                    UIApplication.shared.sendAction(
                        #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    actions.append(KanbanChecklistItem(title: ""))
                } : nil,
                showsUpperBorder: true
            ))
    }


    ///
    /// @fcn        QuickNoteComposer.newNoteContent
    /// @brief      Present the dedicated writing-first New Note content
    /// @details    Includes the destination, title, body, attachments, and optional dates
    ///
    /// @return     (some View) New Note editor content
    ///
    private var newNoteContent: some View
    {
        ScrollView
        {
            VStack(alignment: .leading, spacing: 18)
            {
                HStack(alignment: .firstTextBaseline, spacing: 12)
                {
                    TextField("Note title", text: $title, axis: .vertical)
                        .focused($titleFocused)
                        .textInputAutocapitalization(.sentences)
                        .font(.largeTitle.weight(.bold))
                        .frame(maxWidth: .infinity, alignment: .leading)

                    destinationPicker
                        .fixedSize(horizontal: true, vertical: false)
                }
                brewReminderHint
                NoteCreationDateLabel(createdAt: createdAt)
                RichTextEditor(placeholder: "Start writing...", text: $description, minimumHeight: 96)

                CreationAttachmentList(draft: attachmentDraft)
                if captureAction == .photo || !photos.isEmpty
                {
                    photoControls
                }

                if captureAction == .voice
                {
                    voiceControls
                }

                if captureAction == .drawing || !drawings.isEmpty
                {
                    drawingControls
                }

                if onSaveCapture != nil || selectedPersonalID != nil
                {
                    CaptureMetadataControl(value: captureMetadata) { captureMetadata = $0; return true }
                    DisclosureGroup("Start and stop dates")
                    {
                        dateControls
                    }
                }

            } .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        } .background(Color(.systemGroupedBackground))
    }


    /// @fcn        QuickNoteComposer.cardCanvas
    /// @brief      Give Card creation a warm surface while respecting the system dark appearance
    /// @return     (Color) adaptive background for the planning form
    private var cardCanvas: Color
    {
        PlanningFormPalette.canvas(for: composerColorScheme)
    }

    /// @fcn        QuickNoteComposer.cardAccent
    /// @brief      Keep optional planning controls calm and legible in either appearance
    /// @return     (Color) adaptive teal used by the Card creation interface
    private var cardAccent: Color
    {
        PlanningFormPalette.accent(for: composerColorScheme)
    }

    /// @fcn        QuickNoteComposer.cardWelcome
    /// @brief      Introduce a small planning intention without requiring more information
    /// @return     (some View) compact, accessible introduction above the editable draft
    private var cardWelcome: some View
    {
        HStack(alignment: .top, spacing: 14)
        {
            Image(systemName: "sun.horizon.fill")
                .font(.title2)
                .foregroundStyle(cardAccent)
                .frame(width: 48, height: 48)
                .background(cardAccent.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6)
            {
                Text("A little room to begin")
                    .font(.system(.title2, design: .serif).weight(.semibold))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("One small step is a good place to start")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    ///
    /// @fcn        QuickNoteComposer.newCardContent
    /// @brief      Help the user name a next step, choose its home, and add useful context
    /// @details    Keeps the existing draft, creation checks, and optional capture tools together.
    ///             Warm surfaces and a writing-first hierarchy make a title sufficient to begin
    /// @return     (some View) adaptive, scrollable New Card planning interface
    ///
    private var newCardContent: some View
    {
        Form
        {
            Section
            {
                cardWelcome
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 0, trailing: 0))
                    .listRowBackground(Color.clear)
            }

            Section
            {
                AdvancingTextField(text: $title,
                    focused: $cardTitleFocused,
                    placeholder: "Name your plan", isTitle: true, identifier: "capture.card.title")
                {
                    cardTitleFocused = false
                    contextFocused = true
                }
                AdvancingTextField(text: $subtitle, focused: $contextFocused,
                    placeholder: "A little context (optional)", isTitle: false, identifier: "capture.card.subtitle")
                {
                    contextFocused = false
                    bodyFocused = true
                }
                RichTextEditor(placeholder: "Notes or a first step (optional)", text: $description, focus: $bodyFocused)
                    .accessibilityIdentifier("capture.card.body")
            }
            header:
            {
                Text("Your next step")
            }
            footer:
            {
                Text("A name is enough to begin. The rest can come later")
            }

            Section("Make room in")
            {
                if lists.isEmpty && personalDestinations.isEmpty
                {
                    Text("Create a list in Week before adding a card")
                        .foregroundStyle(.secondary)
                }
                else
                {
                    destinationPicker
                        .accessibilityIdentifier("capture.destination")
                    destinationShortcuts
                }
            }

            Section
            {
                ForEach($actions)
                {
                    $action in
                    TextField("One small step", text: $action.title)
                        .textInputAutocapitalization(.sentences)
                }
                .onDelete
                {
                    actions.remove(atOffsets: $0)
                }
                Button(actions.isEmpty ? "Add a first step" : "Add another step",
                    systemImage: "plus")
                {
                    actions.append(KanbanChecklistItem(title: ""))
                }
                .accessibilityIdentifier("capture.addStep")
            }
            header:
            {
                Text("Small steps, if they help")
            }

            ItemIconPicker(selection: Binding(
                get: { iconAppearance ?? ItemAppearance() },
                set: { iconAppearance = $0 }), title: "Make it yours")

            Section
            {
                CreationAttachmentList(draft: attachmentDraft)
                Button { showsLocations = true } label: {
                    Label(location.map(CardLocation.display) ?? "Add a place", systemImage: "mappin.and.ellipse")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityLabel(location.map { "Location: " + $0 } ?? "Add location")
                .accessibilityIdentifier("creation.location")

                if onSaveCapture != nil || selectedPersonalID != nil
                {
                    CaptureMetadataControl(value: captureMetadata) { captureMetadata = $0; return true }
                    DisclosureGroup("Start and stop dates")
                    {
                        dateControls
                    }
                }
            }
            header:
            {
                Text("Only what helps")
            }
            footer:
            {
                Text(
                    """
                    Bring a photo, choose a place, or make time for it. These details are optional
                    """
                )
            }

            if captureAction == .photo || !photos.isEmpty
            {
                Section("Photos")
                {
                    photoControls
                }
            }
            if captureAction == .voice
            {
                Section("Voice capture")
                {
                    voiceControls
                }
            }
            if captureAction == .drawing || !drawings.isEmpty
            {
                Section("Drawings")
                {
                    drawingControls
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(cardCanvas)
        .tint(cardAccent)
    }


    private var usesAutomaticNote: Bool {
        presentation == .note && template == nil && captureAction == nil &&
            sharedCapture == nil && automaticNoteCreation.create != nil
    }

    /// @fcn        QuickNoteComposer.body
    /// @brief      Present the composer as a sheet or a fullscreen editor
    /// @details    Both presentations edit the same draft state; changing size never submits it
    /// @return     (some View) resizable capture presentation
    ///
    var body: some View
    {
        Group
        {
            if usesAutomaticNote
            {
                AutomaticNewNoteEditor(create: {
                    let personalOwner = selectedListID.flatMap { automaticNotePersonalOwners[$0] }
                    let owner = selectedPersonalID ?? personalOwner
                        ?? automaticNoteOwnerID ?? automaticNoteSource
                    let list = (selectedPersonalID != nil || personalOwner != nil) ? nil : selectedListID
                    return automaticNoteCreation.create?(owner, list, title, description, subtitle)
                }, onCreated: {
                    finishDraft()
                    onCreated()
                })
            }
            else if !isFullscreen
            {
                composerContent
            }
            else
            {
                Color(.systemGroupedBackground)
            }
        }
        .background {
            if !usesAutomaticNote, onSaveCapture != nil || selectedPersonalID != nil {
                CapturePlaceReader { place in
                    var value = captureMetadata ?? CardMetadata()
                    value.creationPlace = place
                    captureMetadata = value
                }
            }
        }
        .interactiveDismissDisabled(sharedCapture != nil)
        .presentationDetents([.large])
        .fullScreenCover(isPresented: $isFullscreen)
        {
            composerContent
        }
        .onDisappear
        {
            if !isFullscreen
            {
                if acceptsDraftEdits { _ = draftSaves.flush() }
                draftSaves.cancel()
                PlenactKeyboard.shared.removeContext(keyboardContextID)
                voice.cleanup()
            }
        }
    }

    ///
    /// @fcn        QuickNoteComposer.composerContent
    /// @brief      Build the shared card or note editor and its capture controls
    /// @return     (some View) navigation editor retaining the owner's draft state
    ///
    private var composerContent: some View
    {                           /* New-card form and destination controls */
        NavigationStack
        {
            VStack(spacing: 0)
            {
                if presentation == .note
                {
                    newNoteContent
                        .accessibilityIdentifier("capture.newNote")
                }
                else
                {
                    newCardContent
                        .accessibilityIdentifier("capture.newCard")
                }
            }

            .background(presentation == .card ? cardCanvas : Color(.systemGroupedBackground))
            .tint(presentation == .card ? cardAccent : .accentColor)
            .navigationTitle("New \(presentation.title.lowercased())")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .principal)
                {
                    ComposerTitleSwipeArea(title: "New \(presentation.title.lowercased())")
                    {
                        expands in
                        isFullscreen = expands
                    }
                    .frame(width: 170, height: 44)
                        .accessibilityHint(isFullscreen ? "Swipe down to return to the sheet" :
                            "Swipe up for fullscreen"
                        )
                        .accessibilityAction(named: isFullscreen ? "Return to sheet" :
                            "Expand fullscreen"
                        )
                        {
                            isFullscreen.toggle()
                        }
                }
                ToolbarItem(placement: .cancellationAction)
                {
                    Button(sharedCapture == nil ? "Cancel" : "Discard")
                    {
                        if sharedCapture != nil { confirmDiscardShare = true; return }
                        finishDraft()
                        dismiss()
                    }
                }


                ToolbarItemGroup(placement: .confirmationAction)
                {
                    if presentation == .card && (onSaveCapture != nil || selectedPersonalID != nil)
                    {
                        Button
                        {
                            cardTitleFocused = false
                            showsQuickDates = true
                        }
                        label:
                        {
                            Image(systemName: "calendar")
                                .overlay(alignment: .topTrailing)
                                {
                                    if hasStartDate || hasStopDate
                                    { Circle().fill(cardAccent).frame(width: 6, height: 6).offset(x: 3, y: -2) }
                                }
                        }
                        .accessibilityLabel("Start and stop dates")
                        .accessibilityValue(hasStartDate || hasStopDate ? "Dates set" : "No dates set")
                        .accessibilityHint("Add or edit dates for this new card")
                        .accessibilityIdentifier("capture.quickDates")
                    }
                    Button("Add")
                    {
                        requestCreation()
                    }

                    .disabled(
                        importingPhotos || attachmentDraft.isImporting || !voiceReady || !schedule.isValid(calendar: creationCalendar)
                        || trimmedTitle.isEmpty || !destinationIsAvailable)
                }
            }
        }

        .confirmationDialog("Discard this shared draft?", isPresented: $confirmDiscardShare, titleVisibility: .visible) {
            Button("Discard copy", role: .destructive) {
                do { try sharedCapture?.remove() }
                catch { mediaError = "Couldn’t discard the shared copy"; return }
                finishDraft()
                dismiss()
            }
            Button("Keep editing", role: .cancel) {}
        }
        .confirmationDialog("Use the start day instead of your chosen list?",
            isPresented: $showsScheduleDestinationChoice, titleVisibility: .visible)
        {
            Button("Keep in current list")
            {
                destinationMode = .manual(keeping: proposedScheduleDay)
                if placementCompletesCreation { commitCreation(destinationDay: nil) }
            }
            if let proposed = proposedScheduleDay
            {
                Button("Use " + destinationTitle(proposed))
                {
                    destinationMode = .followStart
                    if placementCompletesCreation { commitCreation(destinationDay: proposed) }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .modifier(CreationAttachmentPresentation(draft: attachmentDraft))
        .modifier(CreationTitleAutofocus(
            focused: $titleFocused,
            enabled: presentation == .note && (captureAction != .drawing || offeredDrawing)
                && (captureAction != .photo || offeredPhotoSources)
                && drawingToEdit == nil && !showsPhotoSources && !showsPhotoLibrary && !showsCamera
                && !importingPhotos))
        .onAppear
        {
            #if DEBUG
            registerAddForTesting?(requestCreation)
            #endif
            registerKeyboardDraft()
        }
        .onChange(of: [title, subtitle, description])
        {
            _, _ in
            guard acceptsDraftEdits, let draftKey else
            {
                return
            }

            draftSaves.schedule
            {
                guard acceptsDraftEdits else { return true }
                ListCreationDraft(title: title, subtitle: subtitle, description: description)
                    .save(key: draftKey)
                return true
            }
        }
        .task
        {
            if captureAction == .drawing && !offeredDrawing
            {
                offeredDrawing = true;
                drawingToEdit = DrawingCaptureDraft()
            }

            if captureAction == .photo && !offeredPhotoSources
            {
                offeredPhotoSources = true;
                showsPhotoSources = true
            }
        }
        .task(id: presentation) {
            guard presentation == .card, captureAction == nil else { return }
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            if !contextFocused && !bodyFocused { cardTitleFocused = true }
        }
        .onChange(of: cardTitleFocused) { _, value in if value { contextFocused = false; bodyFocused = false } }
        .onChange(of: contextFocused) { _, value in if value { titleFocused = false; cardTitleFocused = false; bodyFocused = false } }
        .onChange(of: bodyFocused) { _, value in if value { titleFocused = false; cardTitleFocused = false; contextFocused = false } }
        .onChange(of: startDay) { _, day in
            if case .manual = destinationMode, day == nil { destinationMode = .manual(keeping: nil) }
        }
        .sheet(isPresented: $showsQuickDates, onDismiss: { offerStartPlacement() })
        {
            NavigationStack
            {
                Form
                {
                    Section("Start and stop dates") { dateControls }
                        .listRowBackground(PlanningFormPalette.panel(for: composerColorScheme))
                }
                .scrollContentBackground(.hidden)
                .background(cardCanvas)
                .tint(cardAccent)
                .navigationTitle("Dates")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar
                {
                    ToolbarItem(placement: .confirmationAction)
                    { Button("Done") { showsQuickDates = false } }
                }
            }
            .presentationDetents([.large])
        }
        .sheet(isPresented: $showsLocations)
        {
            CardLocationOptionsSheet(location: location, options: locationOptions)
            { active, options in
                location = active
                locationOptions = options
                return true
            }
        }
        .sheet(item: $drawingToEdit)
        {
            draft in
            DrawingCaptureEditor(initial: draft)
            {
                updated in
                if let index = drawings.firstIndex(where:
                    {
                        $0.id == updated.id
                    })
                {
                    drawings[index] = updated
                }
                else
                {
                    drawings.append(updated)
                }

                return true
            }
        }
        .confirmationDialog("Add an attachment", isPresented: $showsPhotoSources, titleVisibility: .visible)
        {
            Button("Take photo")
            {
                Task
                {
                    await openCamera()
                }
            }

            Button("Photo library")
            {
                showsPhotoLibrary = true
            }

            if onSaveCapture != nil
            {
                Button("Drawing")
                {
                    drawingToEdit = DrawingCaptureDraft()
                }
            }

            Button("Cancel", role: .cancel)
            {
            }
        }
        .photosPicker(
            isPresented: $showsPhotoLibrary, selection: $photoSelection, maxSelectionCount: 12, matching: .images
        )
        .task(id: photoSelection)
        {
            await importPhotos()
        }
        .sheet(isPresented: $showsCamera)
        {
            QuickCaptureCamera
            {
                image in
                if let data = image.jpegData(compressionQuality: 0.9)
                {
                    photos.append(QuickCapturePhoto(data: data, fileExtension: "jpg"))
                }
                else
                {
                    mediaError = "This photo couldn't be prepared. Please try again"
                }
            } .ignoresSafeArea()
        }
        .onChange(of: voice.isRecording)
        {
            wasRecording, recording in
            if wasRecording && !recording && voice.recordingURL != nil && voiceSaveOption.savesText
            && scenePhase == .active
            {
                Task
                {
                    await voice.transcribe()
                }
            }
        }
        .onChange(of: scenePhase)
        {
            _, phase in
            if phase != .active
            {
                if acceptsDraftEdits { _ = draftSaves.flush() }
                voice.stop()
            }
        }
        .onChange(of: voiceSaveOption)
        {
            _, option in
            if !option.savesText
            {
                voice.cancelTranscription()
            }
        }
        .interactiveDismissDisabled(voice.isRecording || voice.isStarting || voice.isTranscribing)
        .confirmationDialog(
            "Replace this recording and transcript?", isPresented: $replaceRecording, titleVisibility: .visible
        )
        {
            Button("Record again", role: .destructive)
            {
                Task
                {
                    await voice.start()
                }
            }

            Button("Keep recording", role: .cancel)
            {
            }
        }
        .alert(
            "Capture not saved", isPresented: Binding(get:
                            {
                                mediaError != nil
                            }, set:
                            {
                                if !$0
                                {
                                    mediaError = nil
                                }
                            })
        )
        {
            Button("OK", role: .cancel)
            {
                mediaError = nil
            }
        }
        message:
        {
            Text(mediaError ?? "")
        }
    }
}


///
/// Creates a Note draft with a selectable personal List destination
///
/// @section    Purpose
///     Offer a roomy, writing-first draft that is committed only after explicit Save
///
struct NewPersonalNoteComposer: View
{
    let presentation: ItemPresentation
    let availablePersonalLists:        [PersonalCollection]                                     /* Available personal lists */
    let onSave:                        (UUID, QuickCaptureSubmission, Date) throws -> Void      /* Persist the edited value */
    @State private var destinationIDs: [UUID]                                                   /* Destination i ds         */
    @State private var createdAt = Date.now                                                     /* Created at               */
    private let initialCollectionID: UUID                                                       /* Initial collection ID    */


    ///
    /// @fcn        NewPersonalNoteComposer.init
    /// @brief      Freeze available personal-list destinations for creation
    /// @details    Retains the checked save callback and captures stable destination UUIDs so numeric selection
    ///             values cannot drift as collections change
    ///
    /// @param[in]  initialCollectionID     Initially selected personal-list owner UUID
    /// @param[in]  availablePersonalLists  Snapshot of personal-list owners available when creation starts
    /// @param[in]  onSave                  Owner-save callback that throws if the full capture cannot be retained
    ///
    /// @return     (NewPersonalNoteComposer) initialized instance
    ///
    init(
        initialCollectionID:    UUID,
        availablePersonalLists: [PersonalCollection],
        presentation: ItemPresentation = .note,
        onSave:                 @escaping (UUID, QuickCaptureSubmission, Date) throws -> Void
    )
    {
        self.presentation = presentation
        self.initialCollectionID = initialCollectionID
        self.availablePersonalLists = availablePersonalLists
        self.onSave = onSave
        _destinationIDs = State(initialValue: PersonalListNoteDraft.destinations(in: availablePersonalLists).map(\.id))
    }

    private var destinations: [KanbanList]      /* Available operation destinations */
    {
        destinationIDs.enumerated().compactMap
        {
            index, id in
            guard let owner = availablePersonalLists.first(where:
                {
                    $0.id == id && $0.kind == .list && $0.isActive
                })
            else
            {
                return nil
            }

            return KanbanList(id: index, title: owner.title, cards: [])
        }
    }


    ///
    /// @fcn        NewPersonalNoteComposer.save
    /// @brief      Save a full capture to its selected personal-list owner
    /// @details    Resolves the captured destination identity, calls the throwing owner-save callback, and returns
    ///             false with feedback when creation is rejected
    ///
    /// @param[in]  capture  Full capture submission including presentation, text, schedule, and attachments
    ///
    /// @return     (Bool) true after the selected owner's save succeeds; false when selection or saving fails
    ///
    private func save(_ capture: QuickCaptureSubmission) -> Bool
    {
        guard destinationIDs.indices.contains(capture.listID) else
        {
            return false
        }

        let ownerID = destinationIDs[capture.listID]    /* Record owner identifier */

        guard availablePersonalLists.contains(where:
            {
                $0.id == ownerID && $0.kind == .list && $0.isActive
            }) else
        {
            return false
        }

        do
        {
            try onSave(ownerID, capture, createdAt);
            return true
        }
        catch
        {
            DatabaseActivity.shared.report(
                "Could not save this item. Your draft remains open: \(error.localizedDescription)")
            return false
        }
    }

    var body: some View         /* New Personal Note Composer layout */
    {
        QuickNoteComposer(
            lists: .constant(destinations), initialListID: destinationIDs.firstIndex(of: initialCollectionID),
            automaticNotePersonalOwners: Dictionary(uniqueKeysWithValues:
                destinationIDs.enumerated().map { ($0.offset, $0.element) }),
            includesSchedulingLists: false,
            initialPresentation: presentation, onSaveCapture: save
        )
        {
            id, title, body, subtitle, presentation, actions in

            _ = save(
                QuickCaptureSubmission(
                    listID: id, title: title, body: body, subtitle: subtitle,
                    presentation: presentation ?? .note, actions: actions, attachments: [], schedule: nil))
        }
    }
}


/// @section Purpose
///     Native title-bar swipe handling that cooperates with the sheet's own pan recognizer
private struct ComposerTitleSwipeArea: UIViewRepresentable
{
    let title: String
    let onSwipe: (Bool) -> Void

    /// @fcn        ComposerTitleSwipeArea.makeUIView(context:)
    /// @brief      Create an accessible title with native swipe handling
    /// @return     (TitleView) title-bar gesture surface
    func makeUIView(context: Context) -> TitleView
    {
        TitleView()
    }

    /// @fcn        ComposerTitleSwipeArea.updateUIView(_:context:)
    /// @brief      Refresh the displayed title and expansion callback
    func updateUIView(_ view: TitleView, context: Context)
    {
        view.text = title
        view.onSwipe = onSwipe
    }

    /// @section Purpose
    ///     Recognize composer title-bar swipes while cooperating with the sheet's pan gestures
    final class TitleView: UILabel, UIGestureRecognizerDelegate
    {
        var onSwipe: ((Bool) -> Void)?
        private weak var gestureWindow: UIWindow?
        private var handledSwipe = false
        private lazy var pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))

        /// @fcn        TitleView.init(frame:)
        /// @brief      Style the composer navigation title
        override init(frame: CGRect)
        {
            super.init(frame: frame)
            font = .preferredFont(forTextStyle: .headline)
            textAlignment = .center
            adjustsFontForContentSizeCategory = true
            isAccessibilityElement = true
            accessibilityTraits = .header
            pan.delegate = self
            pan.cancelsTouchesInView = false
        }

        /// @fcn        TitleView.init(coder:)
        /// @brief      Disable storyboard construction for this programmatic title
        required init?(coder: NSCoder)
        {
            fatalError("Use init(frame:)")
        }

        /// @fcn        TitleView.didMoveToWindow
        /// @brief      Observe title-bar swipes above SwiftUI and sheet gesture handling
        override func didMoveToWindow()
        {
            super.didMoveToWindow()
            gestureWindow?.removeGestureRecognizer(pan)
            gestureWindow = window
            window?.addGestureRecognizer(pan)
        }

        /// @fcn        TitleView.gestureRecognizerShouldBegin(_:)
        /// @brief      Accept vertical gestures beginning in the central title bar
        /// @return     (Bool) whether this gesture belongs to the composer title
        override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool
        {
            guard let window, let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let location = pan.location(in: window)
            let titleFrame = convert(bounds, to: window)
            let velocity = pan.velocity(in: window)
            handledSwipe = false
            return location.y >= titleFrame.minY - 8 && location.y <= titleFrame.maxY + 8
                && location.x > 80 && location.x < window.bounds.width - 80
                && abs(velocity.y) > abs(velocity.x)
        }

        /// @fcn        TitleView.gestureRecognizer(_:shouldRecognizeSimultaneouslyWith:)
        /// @brief      Allow the system sheet recognizer to track the same swipe
        /// @return     (Bool) simultaneous recognition enabled
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool
        {
            true
        }

        /// @fcn        TitleView.handlePan(_:)
        /// @brief      Expand or restore once a deliberate vertical swipe crosses the threshold
        @objc private func handlePan(_ recognizer: UIPanGestureRecognizer)
        {
            guard !handledSwipe, recognizer.state == .changed || recognizer.state == .ended else { return }
            let translation = recognizer.translation(in: gestureWindow)
            guard abs(translation.y) >= 28, abs(translation.y) > abs(translation.x) else { return }
            handledSwipe = true
            onSwipe?(translation.y < 0)
        }
    }
}

/// @section Purpose
///     Open a persisted Note directly in the regular writing editor without Add or Cancel steps
private struct AutomaticNewNoteEditor: View
{
    let create: @MainActor () -> NewNoteSession?
    let onCreated: () -> Void
    @State private var session: NewNoteSession?
    @State private var attempted = false
    @State private var labels = LabelLibraryStore.load()
    @Environment(\.dismiss) private var dismiss

    /// @fcn AutomaticNewNoteEditor.begin
    /// @brief Create once per presentation; rejected saves leave an explicit retry path
    private func begin()
    {
        guard session == nil else { return }
        attempted = true
        if let created = create()
        {
            session = created
            onCreated()
        }
    }

    /// @fcn AutomaticNewNoteEditor.body
    /// @brief Reuse the completed Note's controls, checked saves, and keyboard dismissal behavior
    var body: some View
    {
        NavigationStack
        {
            if let session
            {
                CardDetailView(card: session.initialCard, labelLibrary: $labels,
                    currentUserName: LocalProfileStore.load()?.displayName ?? "",
                    savedCardIDs: session.savedIDs, onTitleToggle: { _ in },
                    onDelete: session.delete,
                    listedOnDate: session.initialDay, onSaveChecked: session.save, onReturnChecked: { card, movedOwner, isSaved in
                        session.finish(card, movedOwnerID: movedOwner, isSaved: isSaved)
                    },
                    focusesNewNoteTitle: true)
                .environment(\.cardMovementSource, session.ownerID)
                .environment(\.cardKeyboardNavigation,
                             CardKeyboardNavigation(back: { dismiss() }))
                .environment(\.workspaceBottomBarHeight, 0)
            }
            else if attempted
            {
                VStack(spacing: 20)
                {
                    ContentUnavailableView("Could not create your Note", systemImage: "note.text",
                        description: Text("Your list was not changed. Try again when it is available"))
                    Button("Try again", action: begin)
                    Button("Back") { dismiss() }
                }
            }
            else { ProgressView("Opening Note…") }
        }
        .interactiveDismissDisabled(session != nil)
        .task { begin() }
        .onChange(of: labels) { _, value in LabelLibraryStore.save(value) }
        .databaseActivityOverlay()
    }
}


/// Schedule selection edits only the creation draft; Add remains the sole item creation action.
struct PlenactCreationScheduleField: View
{
    let title: String
    @Binding var selection: Date
    let includesTime: Bool
    var intent: Binding<PlenactSchedule.Intent>? = nil
    var reminder: Binding<PlanItemReminder?>? = nil
    var onSaved: (() -> Void)? = nil
    @State private var didSaveDate = false
    @Environment(\.calendar) private var calendar
    @State private var showsCalendar = false

    private var formattedSelection: String
    {
        var style = Date.FormatStyle(date: .abbreviated, time: includesTime ? .shortened : .omitted)
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        style.locale = calendar.locale ?? .current
        return intent?.wrappedValue.label(selection.formatted(style), calendar: calendar) ?? selection.formatted(style)
    }

    var body: some View
    {
        Button { didSaveDate = false; showsCalendar = true } label:
        {
            HStack
            {
                Text(title).foregroundStyle(.primary)
                Spacer(minLength: 12)
                Text(formattedSelection).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                Image(systemName: "calendar").foregroundStyle(.tint)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Choose a date for this draft; Add creates the item")
        .sheet(isPresented: $showsCalendar, onDismiss: { if didSaveDate { onSaved?() } })
        {
            CardDateEditorSheet(title: title + " date", date: selection,
                kind: includesTime ? .dateAndTime : .date,
                isStart: reminder != nil, allowsPrecisionSelection: false, allowsRemoval: false,
                reminder: reminder?.wrappedValue,
                intent: intent?.wrappedValue ?? .init(),
                onSchedule: { schedule, value in
                    if let date = schedule.date {
                        selection = includesTime ? date : CardScheduleDaySelection.replacingDay(of: selection, with: date, calendar: calendar)
                    }
                    intent?.wrappedValue = schedule.intent
                    reminder?.wrappedValue = value
                    didSaveDate = true
                    return true
                })
            .environment(\.calendar, calendar)
            .presentationDetents([.large])
        }
    }
}

/// Plain-text draft fields distinguish a keyboard Return from a multiline paste.
struct AdvancingTextField: UIViewRepresentable
{
    @Binding var text: String
    @Binding var focused: Bool
    let placeholder: String
    let isTitle: Bool
    let identifier: String
    var fieldLabel: String? = nil
    var returnKey: UIReturnKeyType = .next
    var lines: ClosedRange<Int>? = nil
    let onSubmit: () -> Void

    final class TextView: UITextView
    {
        let placeholderLabel = UILabel()
        // Direct text input can bypass the delegate's replacement check.
        override func insertText(_ text: String)
        {
            if let coordinator = delegate as? Coordinator, coordinator.submitIfReturn(text, in: self) { return }
            super.insertText(text)
        }

        override func layoutSubviews()
        {
            super.layoutSubviews()
            placeholderLabel.frame = CGRect(x: 0, y: textContainerInset.top,
                width: bounds.width, height: placeholderLabel.sizeThatFits(
                    CGSize(width: bounds.width, height: .greatestFiniteMagnitude)).height)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> TextView
    {
        let view = TextView()
        view.delegate = context.coordinator
        let font = UIFont.preferredFont(forTextStyle: isTitle ? .title3 : .body)
        view.font = isTitle ? UIFont(descriptor: font.fontDescriptor.addingAttributes(
            [.traits: [UIFontDescriptor.TraitKey.weight: UIFont.Weight.semibold.rawValue]]), size: 0) : font
        view.adjustsFontForContentSizeCategory = true
        view.backgroundColor = .clear
        view.textColor = .label
        view.textContainerInset = UIEdgeInsets(top: 6, left: 0, bottom: 6, right: 0)
        view.textContainer.lineFragmentPadding = 0
        view.isScrollEnabled = false
        view.returnKeyType = returnKey
        view.autocapitalizationType = .sentences
        view.accessibilityLabel = fieldLabel ?? (isTitle ? "Card title" : "Card subtitle")
        view.accessibilityIdentifier = identifier
        view.placeholderLabel.text = placeholder
        view.placeholderLabel.font = view.font
        view.placeholderLabel.numberOfLines = lines?.upperBound ?? 1
        view.placeholderLabel.adjustsFontForContentSizeCategory = true
        view.placeholderLabel.textColor = .placeholderText
        view.placeholderLabel.isAccessibilityElement = false
        view.placeholderLabel.isUserInteractionEnabled = false
        view.addSubview(view.placeholderLabel)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }
    func updateUIView(_ view: TextView, context: Context)
    {
        context.coordinator.parent = self
        if view.text != text { view.text = text }
        view.placeholderLabel.isHidden = !text.isEmpty
        let coordinator = context.coordinator
        DispatchQueue.main.async
        { [weak view, weak coordinator] in
            guard let view, let coordinator, view.window != nil else { return }
            if coordinator.parent.focused && !view.isFirstResponder { view.becomeFirstResponder() }
            else if !coordinator.parent.focused && view.isFirstResponder { view.resignFirstResponder() }
        }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: TextView, context: Context) -> CGSize?
    {
        let width = proposal.width ?? 320
        let line = uiView.font?.lineHeight ?? 22
        let insets = uiView.textContainerInset.top + uiView.textContainerInset.bottom
        let size = CGSize(width: width, height: .greatestFiniteMagnitude)
        let minimum = line * CGFloat(lines?.lowerBound ?? 1) + insets
        let maximum = lines.map { ceil(line * CGFloat($0.upperBound) + insets) } ?? .greatestFiniteMagnitude
        let height = uiView.sizeThatFits(size).height
        let hint = text.isEmpty ? uiView.placeholderLabel.sizeThatFits(size).height + insets : 0
        if uiView.isScrollEnabled != (height > maximum) { uiView.isScrollEnabled = height > maximum }
        return CGSize(width: width, height: min(max(minimum, height, hint), maximum))
    }
    final class Coordinator: NSObject, UITextViewDelegate
    {
        var parent: AdvancingTextField
        init(_ parent: AdvancingTextField) { self.parent = parent }
        func textViewDidChange(_ view: UITextView)
        {
            parent.text = view.text
            (view as? TextView)?.placeholderLabel.isHidden = !view.text.isEmpty
            view.invalidateIntrinsicContentSize()
        }
        func textViewDidBeginEditing(_ view: UITextView) { parent.focused = true }
        func textViewDidEndEditing(_ view: UITextView) { parent.focused = false }
        func textView(_ view: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool
        {
            !submitIfReturn(text, in: view)
        }
        func submitIfReturn(_ text: String, in view: UITextView) -> Bool
        {
            guard text == "\n", view.markedTextRange == nil else { return false }
            parent.onSubmit()
            return true
        }
    }
}
