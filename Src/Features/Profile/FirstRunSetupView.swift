// -------------------------------------------------------------------------------------------------
// @file       FirstRunSetupView.swift
// @brief      Welcoming, skippable setup for a local profile, preferences, and optional templates
// @details    Reuses profile editing and checked template previews. Examples stay read-only unless
//             the user explicitly chooses and applies a template
//
// -------------------------------------------------------------------------------------------------
import SwiftUI


///
/// First run setup view
///
/// @section    Purpose
///     Help a new user personalize Plenact without requiring an online account or a demo routine
///
struct FirstRunSetupView: View
{
    let progress: FirstRunSetup.Progress
    let profile: LocalProfile?
    let lists: [KanbanList]
    let onProgress: (FirstRunSetup.Progress) -> Bool
    let onSaveProfile: (LocalProfile) -> Void
    let onPreferences: (Int, Bool) -> Bool
    let onFinish: () -> Bool
    var onSkip: (() -> Bool)? = nil
    var defaults: UserDefaults = .standard
    var presentationReady = true
    var onRoutineDraft: ((GuidedRoutineDraft?) -> Bool)? = nil
    var onRoutineSaved: ((GuidedRoutineDraft) -> Bool)? = nil

    ///
    /// Routine launch for FirstRunSetupView
    ///
    /// @section    Purpose
    ///     Carry the routine selection into initial setup
    ///
    private enum RoutineLaunch: String, Identifiable
    {
        case questions, manual

        ///
        /// @fcn        FirstRunSetupView.RoutineLaunch.id
        /// @brief      Identify RoutineLaunch values
        /// @details    Returns `rawValue`
        ///
        /// @return     (String) id
        ///
        var id: String { rawValue }
    }
    @State private var routineLaunch: RoutineLaunch?
    @State private var pendingCreatedTemplate: PlanningRoutineTemplate?
    @Environment(\.planningCalendarAccess) private var access
    @State private var showsProfile = false
    @State private var selectedTemplate: PlanningRoutineTemplate?
    @State private var example: LibraryExamplePreview?
    @State private var templates: [PlanningRoutineTemplate] = []
    @State private var firstWeekday = 2
    @State private var keepsTimeOrder = true
    @State private var loadedPreferences = false
    @State private var message: String?
    @State private var showsRoutines = false
    @State private var showsTemplates = false
    @State private var showsExamples = false
    @State private var showsStartingPointOptions = false
    @State private var confirmsSkipSetup = false
    @State private var showsBlankWeekNotice = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase
    @State private var interactedOnEntry = false
    @State private var didRevealStartingPoint = false

    ///
    /// @fcn        FirstRunSetupView.canRevealStartingPoint
    /// @brief      Check whether FirstRunSetupView can reveal starting point
    /// @details    Requires the starting-point step and waits for the presentation to be ready
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var canRevealStartingPoint: Bool
    {
        progress.step == .startingPoint && !startingPointIsReady && presentationReady
            && !interactedOnEntry && !didRevealStartingPoint && !reduceMotion && !voiceOverEnabled
            && scenePhase == .active
    }


    ///
    /// @fcn        FirstRunSetupView.startingPointIsReady
    /// @brief      Distinguish the ready handoff from choosing an initial starting point
    /// @details    Checks whether setup has recorded a choice for the starting-point step
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var startingPointIsReady: Bool
    {
        progress.step == .startingPoint
            && (progress.appliedTemplateName != nil || progress.savedTemplateName != nil)
    }

    ///
    /// @fcn        FirstRunSetupView.advance(_:)
    /// @brief      Persist the requested setup step before changing the visible page
    /// @details    Sets `next`, `next.step` and `message` before returning
    ///
    /// @param[in]  step  Next setup stage selected by an explicit user action
    ///
    /// @return     (Void) No return value
    ///
    private func advance(_ step: FirstRunSetup.Step)
    {
        var next = progress
        next.step = step
        if !onProgress(next) { message = "Setup progress could not be saved. Please try again" }
    }


    ///
    /// @fcn        FirstRunSetupView.finish
    /// @brief      Leave setup only after its completion marker and optional default choice save
    /// @details    Sets `message` before returning
    ///
    /// @return     (Void) No return value
    ///
    private func finish()
    {
        if !onFinish()
        { message = "Setup could not finish saving. Your plans are retained. Retry" }
    }


    ///
    /// @fcn        FirstRunSetupView.skip
    /// @brief      Leave setup through its separate owner action without applying pending choices
    /// @details    Sets `message` before returning
    ///
    /// @return     (Void) No return value
    ///
    private func skip()
    {
        if !(onSkip?() ?? false)
        { message = "Setup could not finish saving. Your plans are retained. Retry" }
    }


    ///
    /// @fcn        FirstRunSetupView.reloadTemplates
    /// @brief      Read the existing library without applying content or choosing a default routine
    /// @details    Uses `PlanningRoutineStore.load`
    ///
    /// @return     (Void) No return value
    ///
    private func reloadTemplates()
    {
        do { templates = try PlanningRoutineStore.load(from: defaults).templates }
        catch { message = "Templates could not be read. Your saved templates are retained" }
    }


    ///
    /// @fcn        FirstRunSetupView.body
    /// @brief      Build the first run setup view interface
    /// @details    Includes “Back”, “Keep setting up” and “Skip setup” in the rendered content
    ///
    /// @return     (some View) first run setup view content
    ///
    var body: some View
    {
        NavigationStack
        {
            ScrollViewReader
            { scroll in
                ScrollView
                {
                    VStack(alignment: .leading, spacing: 24)
                    {
                        Text("\(min(progress.step.rawValue + 1, 4)) of 4")
                            .font(.caption).foregroundStyle(.secondary)
                        ProgressView(value: Double(min(progress.step.rawValue + 1, 4)), total: 4)
                            .tint(.teal)
                        switch progress.step
                        {
                        case .welcome: welcome
                        case .profile: profileStep
                        case .preferences: preferencesStep
                        case .startingPoint: startingPoint
                        case .finished: EmptyView()
                        }
                        if let message
                        {
                            Text(message).font(.footnote).foregroundStyle(.red)
                        }
                        Color.clear.frame(height: 1).id("setup.startingPointBottom")

                    }
                    .padding(24)
                    .frame(maxWidth: 620, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
                .simultaneousGesture(DragGesture(minimumDistance: 3)
                    .onChanged { _ in interactedOnEntry = true })
                .task(id: canRevealStartingPoint)
                {
                    guard canRevealStartingPoint else { return }
                    do { try await Task.sleep(for: .milliseconds(2500)) }
                    catch { return }
                    guard !Task.isCancelled, canRevealStartingPoint else { return }
                    didRevealStartingPoint = true
                    withAnimation(.easeInOut(duration: 0.75))
                    { scroll.scrollTo("setup.startingPointBottom", anchor: .bottom) }
                }
                .task(id: showsRoutines)
                {
                    guard showsRoutines else { return }
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeInOut(duration: 0.35))
                    { scroll.scrollTo("setup.routineChoices", anchor: .top) }
                }
                .task(id: showsTemplates)
                {
                    guard showsTemplates else { return }
                    // Let the expanded content finish its layout before revealing the choices.
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeInOut(duration: 0.35))
                    {
                        scroll.scrollTo("setup.templateChoices", anchor: .top)
                    }
                }
            }
            .background(Color(.systemGroupedBackground))
            .safeAreaInset(edge: .bottom, spacing: 0)
            {
                if startingPointIsReady { beginDayAction }
                else
                {
                    VStack(spacing: 0)
                    {
                        if progress.step == .profile
                        {
                            setupPrimaryAction(profile == nil ? "Create your profile" : "Continue",
                                symbol: profile == nil ? "person.crop.circle.badge.plus" : "arrow.right")
                            {
                                if profile == nil { showsProfile = true }
                                else { advance(.preferences) }
                            }
                            .accessibilityIdentifier(profile == nil ? "setup.profile" : "setup.profile.continue")
                            .padding(.horizontal, 24).padding(.top, 12)
                        }
                        else if progress.step == .preferences
                        {
                            setupPrimaryAction("Save and continue", symbol: "arrow.right")
                            {
                                if onPreferences(firstWeekday, keepsTimeOrder) { advance(.startingPoint) }
                                else { message = "These preferences could not be saved. Please retry" }
                            }
                            .accessibilityIdentifier("setup.preferences.save")
                            .padding(.horizontal, 24).padding(.top, 12)
                        }
                        skipSetupAction
                    }
                    .frame(maxWidth: 620).frame(maxWidth: .infinity)
                    .background(Color(.systemGroupedBackground))
                }
            }
            .navigationTitle(progress.step == .welcome ? "Welcome to Plenact" : "Your setup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                if progress.step != .welcome
                {
                    ToolbarItem(placement: .topBarLeading)
                    {
                        Button("Back")
                        {
                            let previous = FirstRunSetup.Step(rawValue: progress.step.rawValue - 1)
                            advance(previous ?? .welcome)
                        }
                    }
                }
            }
        }
        .simultaneousGesture(TapGesture().onEnded { interactedOnEntry = true })
        .onChange(of: progress.step)
        { _, _ in interactedOnEntry = false; didRevealStartingPoint = false }
        .onChange(of: scenePhase)
        { _, phase in if phase != .active { interactedOnEntry = true } }
        .modifier(FirstRunWelcomeEntrance(isReady: presentationReady))
        .accessibilityIdentifier("setup.screen")
        .sheet(isPresented: $showsProfile)
        {
            AccountSettingsView(profile: profile, lists: lists, isFirstRunProfile: true,
                onSave: { saved in
                    onSaveProfile(saved)
                    advance(.preferences)
                }, onRemove: {})
                .environment(\.planningCalendarAccess, access)
        }
        .sheet(item: $selectedTemplate)
        { template in
            PlanningTemplateApplyView(template: template,
                onApplied: { _ in
                    var next = progress
                    next.appliedTemplateID = template.id
                    next.appliedTemplateName = template.name
                    next.appliedWeekTemplate = template.kind == .week
                    next.useAsDefault = template.kind == .week
                    next.defaultTemplateID = template.id
                    if !onProgress(next)
                    {
                        message = """
                        Template applied. Setup progress could not be saved; please retry
                        """
                    }
                })
                .environment(\.planningCalendarAccess, access)
        }
        .sheet(item: $routineLaunch, onDismiss: {
            if let pendingCreatedTemplate
            {
                selectedTemplate = pendingCreatedTemplate
                self.pendingCreatedTemplate = nil
            }
        })
        { launch in
            let calendar = access?.document.calendar ?? .current
            let initial = progress.routineDraft ?? (launch == .questions
                ? GuidedRoutineDraft.shapedWeek(calendar: calendar) : GuidedRoutineDraft())
            GuidedRoutineCreationView(initial: initial,
                calendar: calendar, examples: templates,
                onDraft: { draft in onRoutineDraft?(draft) ?? false },
                onSaved: { draft in
                    let accepted = onRoutineSaved?(draft) ?? false
                    if accepted { reloadTemplates() }
                    return accepted
                }, onApply: { template in
                    pendingCreatedTemplate = template
                    routineLaunch = nil
                }, onDiscard: { onRoutineDraft?(nil) ?? false }, defaults: defaults, profile: profile)
        }
        .alert("Skip Getting Started?", isPresented: $confirmsSkipSetup)
        {
            Button("Keep setting up", role: .cancel) {}
            Button("Skip setup", action: skip)
        }
        message:
        {
            Text("Getting Started helps you make Plenact your own with a profile, planning preferences, and an optional starting routine. You can keep it simple and adjust these choices later")
        }
        .alert("New Weeks will start blank", isPresented: $showsBlankWeekNotice)
        {
            Button("Got it", role: .cancel) {}
        }
        message:
        {
            Text("Plenact won’t automatically add a routine to new Weeks. You can shape each Week yourself or turn this option back on. Your current plans stay as they are")
        }
        .sheet(item: $example)
        { preview in
            LibraryExamplePreviewView(preview: preview)
        }
        .task
        {
            if !loadedPreferences
            {
                firstWeekday = access?.document.firstWeekday ?? 2
                keepsTimeOrder = PlanPreferencesStore.load(from: defaults).keepsDayListsInTimeOrder
                loadedPreferences = true
            }
            reloadTemplates()
        }
    }

    ///
    /// @fcn        FirstRunSetupView.welcome
    /// @brief      Present welcome in FirstRunSetupView
    /// @details    Includes “Make room for your life” and “Let's begin” in the rendered content
    ///
    /// @return     (some View) welcome view
    ///
    private var welcome: some View
    {
        VStack(alignment: .leading, spacing: 20)
        {
            Image(systemName: "square.stack.3d.up.fill")
                .font(.system(size: 60)).foregroundStyle(.teal).accessibilityHidden(true)
            Text("Make room for your life").font(.largeTitle.bold())
            Text("Your plans, your pace. A few quick choices will help you make Plenact your own")
            Text(
                """
                Create a local profile, choose your preferences, then start fresh or choose a \
                template. You can skip any step and change these choices later
                """
            ).foregroundStyle(.secondary)
            Button("Let's begin") { advance(.profile) }
                .buttonStyle(.borderedProminent).tint(.teal)
                .accessibilityIdentifier("setup.begin")
        }
    }

    ///
    /// @fcn        FirstRunSetupView.profileStep
    /// @brief      Present profile step in FirstRunSetupView
    /// @details    Includes “Make your profile your own” and “A little more you” in the rendered
    ///             content
    ///
    /// @return     (some View) profile step view
    ///
    private var profileStep: some View
    {
        VStack(alignment: .leading, spacing: 20)
        {
            setupHeading("Your profile", subtitle: "A beginning that feels like you",
                symbol: "person.crop.circle", detail: "What should Plenact call you?")
            if let profile
            {
                Button { showsProfile = true } label:
                {
                    HStack(spacing: 14)
                    {
                        ProfileAvatarView(profile: profile, size: 52,
                            photoData: ProfileAvatarPhotoStore.load(profile.avatarPhotoFileName))
                        VStack(alignment: .leading, spacing: 4)
                        {
                            Text(profile.displayName).font(.headline)
                            Text("Make your profile your own").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(20).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
                }
                .buttonStyle(.plain).accessibilityIdentifier("setup.profile")
            }
            else
            {
                Button { showsProfile = true } label:
                {
                    VStack(alignment: .leading, spacing: 12)
                    {
                        Label("A little more you", systemImage: "sparkles").font(.headline)
                        Text("Add your name, choose a picture, and make a little room for what matters to you")
                            .foregroundStyle(.secondary)
                    }
                    .padding(20).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("setup.profile.introduction")
                setupSecondaryAction("Continue without a profile") { advance(.preferences) }
            }
            Text("Your name and optional picture stay on this device. No online account is created")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    ///
    /// @fcn        FirstRunSetupView.preferencesStep
    /// @brief      Present preferences step in FirstRunSetupView
    /// @details    Includes “Your week begins”, “Keep Day Lists in time order” and “Use current
    ///             settings” in the rendered content
    ///
    /// @return     (some View) preferences step view
    ///
    private var preferencesStep: some View
    {
        VStack(alignment: .leading, spacing: 20)
        {
            setupHeading("Your planning preferences", subtitle: "Find a rhythm that works for you",
                symbol: "calendar", detail: "A couple of small choices to help your days feel familiar")
            VStack(alignment: .leading, spacing: 16)
            {
                Label("Your week begins", systemImage: "calendar.badge.clock")
                    .font(.headline)
                ViewThatFits(in: .horizontal)
                {
                    HStack(spacing: 12)
                    {
                        weekStartChoice("Sunday", weekday: 1)
                        weekStartChoice("Monday", weekday: 2)
                    }
                    VStack(spacing: 12)
                    {
                        weekStartChoice("Sunday", weekday: 1)
                        weekStartChoice("Monday", weekday: 2)
                    }
                }
            }
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
            Toggle(isOn: $keepsTimeOrder)
            {
                VStack(alignment: .leading, spacing: 8)
                {
                    Label("Keep Day Lists in time order", systemImage: "clock")
                        .font(.headline)
                    Text("Timed items stay in chronological order within their sections")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .tint(.teal).padding(20)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
            Button { advance(.startingPoint) } label:
            {
                HStack(spacing: 12)
                {
                    Text("Use current settings")
                    Spacer(minLength: 8)
                    Image(systemName: "arrow.right").accessibilityHidden(true)
                }
                .font(.subheadline).foregroundStyle(Color.secondary)
                .padding(18).frame(maxWidth: .infinity, minHeight: 52)
                .background(Color(.secondarySystemGroupedBackground).opacity(0.5),
                    in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.primary.opacity(0.08), lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 20))
            }.buttonStyle(.plain)
            Text("You can adjust these choices anytime in Account → Settings")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    ///
    /// @fcn        FirstRunSetupView.weekStartChoice(_:weekday:)
    /// @brief      Selectable tiles keep the week boundary explicit without saving until Continue
    /// @details    Includes “Week starts on ” in the rendered content
    ///
    /// @param[in]  title    Text to display as the title
    /// @param[in]  weekday  Weekday (Int)
    ///
    /// @return     (some View) week start choice view
    ///
    private func weekStartChoice(_ title: String, weekday: Int) -> some View
    {
        let selected = firstWeekday == weekday
        return Button { firstWeekday = weekday } label:
        {
            HStack(spacing: 12)
            {
                Text(title).font(.headline).fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 4)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Color.teal : Color.secondary.opacity(0.5))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Color.primary)
            .padding(16).frame(maxWidth: .infinity, minHeight: 64)
            .background(selected ? Color.teal.opacity(0.10) : Color(.tertiarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18)
                .stroke(selected ? Color.teal.opacity(0.6) : Color.primary.opacity(0.08), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Week starts on " + title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("setup.weekStart." + String(weekday))
    }


    ///
    /// @fcn        FirstRunSetupView.startingPoint
    /// @brief      Present starting point in FirstRunSetupView
    /// @details    Composes `VStack`, `Label` and `Toggle` for FirstRunSetupView
    ///
    /// @return     (some View) starting point view
    ///
    private var startingPoint: some View
    {
        VStack(alignment: .leading, spacing: 20)
        {
            if startingPointIsReady { startingPointWelcome }
            else
            {
                setupHeading("Your starting point", subtitle: "One small beginning is enough",
                    symbol: "sun.horizon", detail:
                    "Make a small routine, choose a template, or leave your Week open. There is no one right way to start")
            }
            if let name = progress.appliedTemplateName
            {
                Label("Applied \(name)", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.teal)
            }
            if let name = progress.savedTemplateName
            {
                Label("Saved \(name) in Library", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.teal)
            }
            if progress.appliedTemplateName != nil || progress.savedTemplateName != nil
            {
                if let routine = templates.first(where: {
                    $0.id == (progress.defaultTemplateID
                        ?? progress.appliedTemplateID ?? progress.savedTemplateID)
                }), routine.kind == .week
                {
                    Toggle("Use \(routine.name) for future Weeks", isOn: Binding(
                        get: { progress.useAsDefault },
                        set: { value in
                            var next = progress
                            next.useAsDefault = value
                            if onProgress(next)
                            {
                                if !value { showsBlankWeekNotice = true }
                            }
                            else
                            {
                                message = """
                                The default-routine choice could not be saved. Please retry
                                """
                            }
                        }))
                }
            }
            if startingPointIsReady
            {
                DisclosureGroup("Adjust my starting point", isExpanded: $showsStartingPointOptions)
                {
                    startingPointOptions.padding(.top, 12)
                }
                .font(.subheadline)
            }
            else { startingPointOptions }
            Text(
                """
                Your profile and preferences are always available from the profile icon on Today. \
                Templates and examples are available in Library
                """
            ).font(.footnote).foregroundStyle(.secondary)
        }
    }

    ///
    /// @fcn        FirstRunSetupView.templateChoices(kind:title:subtitle:symbol:expanded:anchor:)
    /// @brief      Present template choices in FirstRunSetupView
    /// @details    Includes “Retry loading templates” in the rendered content
    ///
    /// @param[in]  kind      Kind (PlanningRoutineTemplate.Kind)
    /// @param[in]  title     Text to display as the title
    /// @param[in]  subtitle  Subtitle (String)
    /// @param[in]  symbol    Symbol (String)
    /// @param[in]  expanded  Expanded (Binding<Bool>)
    /// @param[in]  anchor    Anchor (String)
    ///
    /// @return     (some View) template choices view
    ///
    private func templateChoices(kind: PlanningRoutineTemplate.Kind, title: String, subtitle: String,
                                 symbol: String, expanded: Binding<Bool>, anchor: String) -> some View
    {
        let choices = templates.filter { $0.kind == kind }
        return DisclosureGroup(isExpanded: expanded)
            {
                VStack(spacing: 0)
                {
                    ForEach(choices)
                    {
                        template in
                        Divider().padding(.vertical, 8)
                        Button { selectedTemplate = template } label:
                        {
                            HStack(spacing: 12)
                            {
                                VStack(alignment: .leading, spacing: 4)
                                {
                                    Text(template.name).font(.subheadline.weight(.semibold))
                                    if let subtitle = template.exampleSubtitle
                                    {
                                        Text(subtitle).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Text("\(template.itemCount) items · \(template.kind.rawValue)")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                    if choices.isEmpty { Button("Retry loading templates", action: reloadTemplates) }
                }
            }
            label:
            {
                setupChoiceLabel(title, subtitle: subtitle, symbol: symbol)
            }
            .tint(.teal).padding(20)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
            .id(anchor)
    }


    ///
    /// @fcn        FirstRunSetupView.startingPointOptions
    /// @brief      Keep optional routine and example choices secondary once setup is ready
    /// @details    Includes “Shape my routine” and “Explore examples” in the rendered content
    ///
    /// @return     (some View) starting point options view
    ///
    private var startingPointOptions: some View
    {
        VStack(alignment: .leading, spacing: 14)
        {
            if progress.routineDraft == nil
            {
                Button { routineLaunch = .questions } label:
                {
                    setupChoiceLabel("Shape my routine",
                        subtitle: "Answer a few questions and preview a week built around you", symbol: "sunrise.fill")
                        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
                        .background(.teal.opacity(0.08), in: RoundedRectangle(cornerRadius: 22))
                }
                .buttonStyle(.plain).accessibilityIdentifier("setup.routine.shape")
            }
            Button { routineLaunch = .manual } label:
            {
                setupChoiceLabel(progress.routineDraft == nil ? "Create my own routine"
                    : (progress.routineDraft?.stage == .saved ? "View my saved routine" : "Continue my routine"),
                    subtitle: progress.routineDraft == nil ? "Build a day or week from scratch" : "Pick up where you left off", symbol: "square.and.pencil")
                    .padding(20).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.teal.opacity(0.08), in: RoundedRectangle(cornerRadius: 22))
                    .overlay(RoundedRectangle(cornerRadius: 22).stroke(.teal.opacity(0.18), lineWidth: 1))
            }
            .buttonStyle(.plain).accessibilityIdentifier("setup.routine.create")
            templateChoices(kind: .week, title: "Choose a routine",
                subtitle: "A weekly rhythm to make your own", symbol: "calendar",
                expanded: $showsRoutines, anchor: "setup.routineChoices")
            Divider().padding(.horizontal, 12)
            templateChoices(kind: .day, title: "Choose a template",
                subtitle: "A little structure for a single day", symbol: "rectangle.stack",
                expanded: $showsTemplates, anchor: "setup.templateChoices")
            if progress.appliedTemplateName == nil && progress.savedTemplateName == nil
            {
                Divider().padding(.horizontal, 12)
                Button(action: finish)
                {
                    setupChoiceLabel(progress.freshWorkspace && !(access?.document.weeks.contains { $0.hasContent } ?? false)
                        ? "Start fresh" : "Keep my current plans",
                        subtitle: "Room to shape your day at your own pace", symbol: "leaf")
                        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
                }
                .buttonStyle(.plain).accessibilityIdentifier("setup.fresh")
            }
            DisclosureGroup(isExpanded: $showsExamples)
            {
                ForEach(templates)
                {
                    template in
                    Button(template.name)
                    {
                        example = LibraryExamplePreview(title: template.name,
                            summary: "Read-only example. Browsing does not change your plans",
                            lists: template.collection.lists)
                    }
                    .frame(minHeight: 44).padding(.top, 6)
                }
            }
            label:
            {
                setupChoiceLabel("Explore examples", subtitle: "Look around without changing your plans", symbol: "book")
            }
            .tint(.teal).padding(20)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
        }
    }

    ///
    /// @fcn        FirstRunSetupView.setupHeading(_:subtitle:symbol:detail:)
    /// @brief      Shared visual language for the middle steps and the ready-to-begin celebration
    /// @details    Composes `VStack`, `Image` and `Circle` for FirstRunSetupView
    ///
    /// @param[in]  title     Text to display as the title
    /// @param[in]  subtitle  Subtitle (String)
    /// @param[in]  symbol    Symbol (String)
    /// @param[in]  detail    Detail (String)
    ///
    /// @return     (some View) setup heading view
    ///
    private func setupHeading(_ title: String, subtitle: String, symbol: String, detail: String) -> some View
    {
        VStack(alignment: .leading, spacing: 14)
        {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .light)).foregroundStyle(.teal)
                .frame(width: 64, height: 64).background(.teal.opacity(0.10), in: Circle())
                .accessibilityHidden(true)
            Text(title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            Text(subtitle).font(.title3).foregroundStyle(.secondary)
            Text(detail).font(.subheadline)
        }
        .padding(22).frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [.teal.opacity(0.09), .orange.opacity(0.06)],
            startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 24))
    }


    ///
    /// @fcn        FirstRunSetupView.setupChoiceLabel(_:subtitle:symbol:)
    /// @brief      Present setup choice label in FirstRunSetupView
    /// @details    Composes `HStack`, `Image` and `VStack` for FirstRunSetupView
    ///
    /// @param[in]  title     Text to display as the title
    /// @param[in]  subtitle  Subtitle (String)
    /// @param[in]  symbol    Symbol (String)
    ///
    /// @return     (some View) setup choice label view
    ///
    private func setupChoiceLabel(_ title: String, subtitle: String, symbol: String) -> some View
    {
        HStack(alignment: .top, spacing: 14)
        {
            Image(systemName: symbol).font(.title3).foregroundStyle(.teal)
                .frame(width: 30, height: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5)
            {
                Text(title).font(.headline).foregroundStyle(Color.primary)
                Text(subtitle).font(.subheadline).foregroundStyle(Color.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .multilineTextAlignment(.leading)
    }


    ///
    /// @fcn        FirstRunSetupView.setupPrimaryAction(_:symbol:action:)
    /// @brief      Present setup primary action in FirstRunSetupView
    /// @details    Composes `Button`, `HStack` and `Text` for FirstRunSetupView
    ///
    /// @param[in]  title   Text to display as the title
    /// @param[in]  symbol  Symbol (String)
    /// @param[in]  action  Callback for action
    ///
    /// @return     (some View) setup primary action view
    ///
    private func setupPrimaryAction(_ title: String, symbol: String, action: @escaping () -> Void) -> some View
    {
        Button(action: action)
        {
            HStack(spacing: 12)
            {
                Text(title).fontWeight(.semibold)
                Spacer(minLength: 8)
                Image(systemName: symbol).accessibilityHidden(true)
            }
            .font(.headline).padding(.vertical, 14).padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(.teal, in: RoundedRectangle(cornerRadius: 26))
            .foregroundStyle(.white).contentShape(RoundedRectangle(cornerRadius: 26))
        }.buttonStyle(.plain)
    }


    ///
    /// @fcn        FirstRunSetupView.setupSecondaryAction(_:action:)
    /// @brief      Present setup secondary action in FirstRunSetupView
    /// @details    Composes `Button`, `Text` and `Rectangle` for FirstRunSetupView
    ///
    /// @param[in]  title   Text to display as the title
    /// @param[in]  action  Callback for action
    ///
    /// @return     (some View) setup secondary action view
    ///
    private func setupSecondaryAction(_ title: String, action: @escaping () -> Void) -> some View
    {
        Button(action: action)
        {
            Text(title).font(.subheadline)
                .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).foregroundStyle(.secondary)
    }


    ///
    /// @fcn        FirstRunSetupView.startingPointWelcome
    /// @brief      Celebrate readiness without implying a saved-only template has been applied
    /// @details    Includes “You're ready to begin” in the rendered content
    ///
    /// @return     (some View) starting point welcome view
    ///
    private var startingPointWelcome: some View
    {
        VStack(alignment: .leading, spacing: 18)
        {
            ZStack
            {
                Circle().fill(.teal.opacity(0.12)).frame(width: 100, height: 100)
                Image(systemName: "sun.max.fill")
                    .font(.system(size: 48, weight: .light))
                    .foregroundStyle(.orange)
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2).foregroundStyle(.teal)
                    .background(Circle().fill(Color(.systemBackground)))
                    .offset(x: 34, y: 30)
            }
            .accessibilityHidden(true)
            Text("You're ready to begin")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Text("A little room for what matters. A beginning that's yours")
                .font(.title3).foregroundStyle(.secondary)
            Text(progress.appliedTemplateName != nil
                ? "Your starting point is in place. Open Today and take a small step at your pace"
                : "Your template is saved in Library for whenever you need it. Let's open Today")
                .font(.body)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(24)
        .background(
            LinearGradient(colors: [.teal.opacity(0.09), .orange.opacity(0.06)],
                startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 24))
        .accessibilityIdentifier("setup.ready")
    }

    ///
    /// @fcn        FirstRunSetupView.skipSetupAction
    /// @brief      Keep the secondary skip action centered above the bottom safe area
    /// @details    Includes “Skip setup” in the rendered content
    ///
    /// @return     (some View) skip setup action view
    ///
    private var skipSetupAction: some View
    {
        Button { confirmsSkipSetup = true } label:
        {
            Text("Skip setup")
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .center)
                .contentShape(Rectangle())
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .buttonStyle(.plain)
        .accessibilityIdentifier("setup.skip")
        .accessibilityHint("Review the benefits of Getting Started and confirm before skipping")
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color(.systemGroupedBackground))
    }

    ///
    /// @fcn        FirstRunSetupView.beginDayAction
    /// @brief      Keep the explicit, checked finish action visible above the bottom safe area
    /// @details    Includes “Next: your Today view” and “Begin my day” in the rendered content
    ///
    /// @return     (some View) begin day action view
    ///
    private var beginDayAction: some View
    {
        VStack(spacing: 10)
        {
            Text("Next: your Today view")
                .font(.subheadline).foregroundStyle(.secondary)
            Button(action: finish)
            {
                HStack(spacing: 12)
                {
                    Image(systemName: "sun.max")
                    Text("Begin my day").fontWeight(.semibold)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.right")
                }
                .font(.headline)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).tint(.teal)
            .accessibilityIdentifier("setup.finish")
            .accessibilityHint("Finishes setup and opens Today. Your plans are retained")
        }
        .frame(maxWidth: 620)
        .padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 12)
        .frame(maxWidth: .infinity)
        .background(Color(.systemGroupedBackground))
        .overlay(alignment: .top) { Divider() }
    }

}


///
/// First run welcome entrance
///
/// @section    Purpose
///     Bring every welcome entry gently upward once launch artwork has finished revealing the app
///
struct FirstRunWelcomeEntrance: ViewModifier
{
    let isReady: Bool
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var revealed = false

    ///
    /// @fcn        FirstRunWelcomeEntrance.body(content:)
    /// @brief      Animate the setup surface once, retaining its position during subsequent setup
    ///             steps
    /// @details    Composes `GeometryReader` and `Color` for FirstRunWelcomeEntrance
    ///
    /// @param[in]  content  Setup navigation and its presented editors
    ///
    /// @return     (some View) Full-height setup surface with a reduced-motion fade alternative
    ///
    func body(content: Content) -> some View
    {
        GeometryReader
        { geometry in
            content
                .offset(y: revealed || reducesMotion ? 0
                    : geometry.size.height + geometry.safeAreaInsets.bottom)
                .opacity(revealed ? 1 : 0)
                .allowsHitTesting(revealed)
                .accessibilityHidden(!revealed)
                .task(id: isReady)
                {
                    guard isReady, !revealed else { return }
                    // Allow the offscreen starting position to render before animating entry
                    try? await Task.sleep(for: .milliseconds(50))
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeOut(duration: reducesMotion ? 0.25 : 0.6))
                    { revealed = true }
                }
        }
        .clipped()
        .background(Color(.systemGroupedBackground))
    }
}
