// -------------------------------------------------------------------------------------------------
// @file       FirstRunSetupView.swift
// @brief      Welcoming, skippable setup for a local profile, preferences, and optional templates
// @details    Reuses profile editing and checked template previews. Examples stay read-only
//             unless the user explicitly chooses and applies a template
// -------------------------------------------------------------------------------------------------
import SwiftUI


/// @section Purpose
///     Help a new user personalize Plenact without requiring an online account or a demo routine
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
    @State private var showsRoutineCreator = false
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
    @State private var showsTemplates = false
    @State private var showsExamples = false
    @State private var showsStartingPointOptions = false

    /// @brief Distinguish the ready handoff from choosing an initial starting point
    private var startingPointIsReady: Bool
    {
        progress.step == .startingPoint
            && (progress.appliedTemplateName != nil || progress.savedTemplateName != nil)
    }

    /// @fcn FirstRunSetupView.advance
    /// @brief Persist the requested setup step before changing the visible page
    /// @param[in] step Next setup stage selected by an explicit user action
    private func advance(_ step: FirstRunSetup.Step)
    {
        var next = progress
        next.step = step
        if !onProgress(next) { message = "Setup progress could not be saved. Please try again" }
    }

    /// @fcn FirstRunSetupView.finish
    /// @brief Leave setup only after its completion marker and optional default choice save
    private func finish()
    {
        if !onFinish()
        { message = "Setup could not finish saving. Your plans are retained. Retry" }
    }

    /// @fcn FirstRunSetupView.skip
    /// @brief Leave setup through its separate owner action without applying pending choices
    private func skip()
    {
        if !(onSkip?() ?? false)
        { message = "Setup could not finish saving. Your plans are retained. Retry" }
    }

    /// @fcn FirstRunSetupView.reloadTemplates
    /// @brief Read the existing library without applying content or choosing a default routine
    private func reloadTemplates()
    {
        do { templates = try PlanningRoutineStore.load(from: defaults).templates }
        catch { message = "Templates could not be read. Your saved templates are retained" }
    }

    var body: some View
    {
        NavigationStack
        {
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

                }
                .padding(24)
                .frame(maxWidth: 620, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.systemGroupedBackground))
            .safeAreaInset(edge: .bottom, spacing: 0)
            {
                if startingPointIsReady { beginDayAction }
                else
                {
                    skipSetupAction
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
                    next.useAsDefault = false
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
        .sheet(isPresented: $showsRoutineCreator, onDismiss: {
            if let pendingCreatedTemplate
            {
                selectedTemplate = pendingCreatedTemplate
                self.pendingCreatedTemplate = nil
            }
        })
        {
            GuidedRoutineCreationView(initial: progress.routineDraft ?? GuidedRoutineDraft(),
                calendar: access?.document.calendar ?? .current, examples: templates,
                onDraft: { draft in onRoutineDraft?(draft) ?? false },
                onSaved: { draft in
                    let accepted = onRoutineSaved?(draft) ?? false
                    if accepted { reloadTemplates() }
                    return accepted
                }, onApply: { template in
                    pendingCreatedTemplate = template
                    showsRoutineCreator = false
                }, onDiscard: { onRoutineDraft?(nil) ?? false }, defaults: defaults)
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

    private var profileStep: some View
    {
        VStack(alignment: .leading, spacing: 20)
        {
            Text("Your profile").font(.largeTitle.bold())
            Text("What should Plenact call you?")
            Text(
                """
                Your name and optional avatar are stored on this device. This does not create \
                an online account or enable cloud synchronization
                """
            ).foregroundStyle(.secondary)
            if let profile
            {
                HStack
                {
                    ProfileAvatarView(profile: profile, size: 48,
                        photoData: ProfileAvatarPhotoStore.load(profile.avatarPhotoFileName))
                    Text(profile.displayName).font(.headline)
                }
            }
            Button(profile == nil ? "Create your profile" : "Edit your profile")
            { showsProfile = true }
                .buttonStyle(.borderedProminent).tint(.teal)
                .accessibilityIdentifier("setup.profile")
            Button(profile == nil ? "Skip for now" : "Continue") { advance(.preferences) }
        }
    }

    private var preferencesStep: some View
    {
        VStack(alignment: .leading, spacing: 20)
        {
            Text("Your planning preferences").font(.largeTitle.bold())
            Text("Start with the basics. More options are available in Account")
                .foregroundStyle(.secondary)
            Picker("Week starts on", selection: $firstWeekday)
            {
                Text("Sunday").tag(1)
                Text("Monday").tag(2)
            }.pickerStyle(.segmented)
            Toggle("Keep Day Lists in time order", isOn: $keepsTimeOrder)
            Text("Timed items stay in chronological order within their sections")
                .font(.footnote).foregroundStyle(.secondary)
            Button("Save and continue")
            {
                if onPreferences(firstWeekday, keepsTimeOrder) { advance(.startingPoint) }
                else { message = "These preferences could not be saved. Please retry" }
            }
            .buttonStyle(.borderedProminent).tint(.teal)
            .accessibilityIdentifier("setup.preferences.save")
            Button("Use current settings") { advance(.startingPoint) }
        }
    }

    private var startingPoint: some View
    {
        VStack(alignment: .leading, spacing: 20)
        {
            if startingPointIsReady { startingPointWelcome }
            else { Text("Your starting point").font(.largeTitle.bold()) }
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
                            if !onProgress(next)
                            {
                                message = """
                                The default-routine choice could not be saved. Please retry
                                """
                            }
                        }))
                }
            }
            else
            {
                Text(
                    """
                    Make a small routine of your own, choose a template, or begin with an empty \
                    Week. There is no one right way to start
                    """
                ).foregroundStyle(.secondary)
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

    /// @brief Keep optional routine and example choices secondary once setup is ready
    private var startingPointOptions: some View
    {
        VStack(alignment: .leading, spacing: 20)
        {
            Button(progress.routineDraft == nil ? "Create my own routine"
                : (progress.routineDraft?.stage == .saved
                    ? "View my saved routine" : "Continue my routine"),
                systemImage: "square.and.pencil")
            { showsRoutineCreator = true }
                .buttonStyle(.borderedProminent).tint(.teal)
                .accessibilityIdentifier("setup.routine.create")
            DisclosureGroup("Choose a template", isExpanded: $showsTemplates)
            {
                ForEach(templates)
                { template in
                    Button { selectedTemplate = template } label: {
                        HStack
                        {
                            VStack(alignment: .leading)
                            {
                                Text(template.name)
                                if template.id == PlanningRoutineLibrary.jmrID
                                {
                                    Text("Justin's optional example routine")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Text("\(template.itemCount) items · \(template.kind.rawValue)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption)
                        }.padding(.vertical, 8)
                    }
                }
                if templates.isEmpty { Button("Retry loading templates", action: reloadTemplates) }
            }
            if progress.appliedTemplateName == nil && progress.savedTemplateName == nil
            {
                Button(progress.freshWorkspace && !(access?.document.weeks.contains {
                    $0.hasContent
                } ?? false) ? "Start fresh" : "Keep my current plans", action: finish)
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("setup.fresh")
            }
            DisclosureGroup("Explore examples without applying", isExpanded: $showsExamples)
            {
                ForEach(templates)
                { template in
                    Button(template.name)
                    {
                        example = LibraryExamplePreview(title: template.name,
                            summary: "Read-only example. Browsing does not change your plans",
                            lists: template.collection.lists)
                    }.padding(.vertical, 6)
                }
            }
        }
    }

    /// @brief Celebrate readiness without implying a saved-only template has been applied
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

    /// Keep the secondary skip action centered above the bottom safe area
    private var skipSetupAction: some View
    {
        Button(action: skip)
        {
            Text("Skip setup")
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .center)
                .contentShape(Rectangle())
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .buttonStyle(.plain)
        .accessibilityIdentifier("setup.skip")
        .accessibilityHint("Finish setup now and return to these choices later")
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color(.systemGroupedBackground))
    }

    /// Keep the explicit, checked finish action visible above the bottom safe area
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


/// @section Purpose
///     Bring every welcome entry gently upward once launch artwork has finished revealing the app
struct FirstRunWelcomeEntrance: ViewModifier
{
    let isReady: Bool
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var revealed = false

    /// @fcn FirstRunWelcomeEntrance.body
    /// @brief Animate the setup surface once, retaining its position during subsequent setup steps
    /// @param[in] content Setup navigation and its presented editors
    /// @return Full-height setup surface with a reduced-motion fade alternative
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
