// -------------------------------------------------------------------------------------------------
// @file       PlanSettingsView.swift
// @brief      Compact Plan Settings directory and shared preference-draft lifecycle
// @details    Focused pages edit one draft. Save commits it once; Back retains it; Cancel discards
//             it. Independent editors retain their existing checked save controls
//
// -------------------------------------------------------------------------------------------------
import SwiftUI


///
/// Presents planning settings independently of profile editing
///
/// @section    Purpose
///     Edits a local preference draft and publishes display and planning choices through the
///     established save flow
///
struct PlanSettingsView: View
{
    @Environment(\.dismiss) private var dismiss                         /* Close the current presentation  */
    @Environment(\.planningCalendarAccess) private var access           /* Checked calendar operations     */
    @State private var preferences                     =                /* Planning and display choices    */
        PlanPreferencesStore.load()
    @State private var hidesEmptyCompletedSections = CompletedCardSectionPolicy.isEnabled()
    @State private var confirmsListMoves = ListMoveConfirmation.isEnabled()
    @State private var strikeOptions = StrikeSettings.load()
    @State private var comfortMode = UserDefaults.standard.bool(forKey: ComfortMode.key)
    @Environment(\.deviceReadingSize) private var deviceReadingSize
    @State private var readingChoice = UserDefaults.standard.integer(forKey: ComfortMode.sizeKey)
    @State private var expandsSectionsOnAdd = CardContentExpansionPolicy.isEnabled()
    @State private var firstWeekday                    = 1              /* Calendar week boundary          */
    @State private var loaded                          = false          /* Initial load completed          */
    @State private var showsTemplates                  = false          /* Templates visibility            */
    @State private var opensLibraryAfterTemplates      = false          /* Deferred Template Library route */
    @State private var confirmsTemplateNavigation      = false          /* Unsaved-settings prompt flag    */
    @State private var showsShortcuts                  = false          /* Shortcuts visibility            */
    @State private var showsReviewRhythmSettings       =                /* Reminder editor visibility      */
        false
    @State private var showsStudio                     = false          /* Studio visibility               */
    @State private var path: [PlanSettingsPage]        = []             /* Settings navigation stack       */
    @AppStorage(TodayListPins.key) private var pinData = Data()         /* Saved shortcut selections       */
    let lists:         [KanbanList]                                     /* Ordered List records            */
    let onSaveProfile: (LocalProfile) -> Void                           /* Persist local profile edits     */
    var onOpenTemplateLibrary: (()    -> Void)? = nil                   /* Open template library callback  */


    ///
    /// @fcn        PlanSettingsView.savePreferences
    /// @brief      Publish the settings draft through the existing checked calendar/profile save
    ///             path
    /// @details    Uses `LocalProfileStore.load`, `LocalProfileStore.commit` and
    ///             `access?.setFirstWeekday`
    ///
    /// @return     (Bool) True after preferences can be saved; false when the calendar rejects its
    ///             boundary change
    ///
    private func savePreferences() -> Bool
    {
        var updated = LocalProfileStore.load()
        updated?.preferences = preferences
        let previousDisplay = DisplaySettingsSnapshot()
        let flags = [CompletedCardSectionPolicy.key: hidesEmptyCompletedSections,
                     ListMoveConfirmation.key: confirmsListMoves,
                     ComfortMode.key: comfortMode,
                     CardContentExpansionPolicy.key: expandsSectionsOnAdd]
        guard LocalProfileStore.commit(updated, preferences: preferences, flags: flags, readingChoice: readingChoice,
            strike: strikeOptions, finish: {
            access?.setFirstWeekday(firstWeekday) != false
        }) else { return false }
        if let updated { onSaveProfile(updated) }
        previousDisplay.announceChanges(device: deviceReadingSize)
        return true
    }


    ///
    /// @fcn        PlanSettingsView.commitAndDismiss
    /// @brief      Save the shared draft once from any preference page, then close Plan Settings
    /// @details    Uses `savePreferences` and `dismiss`
    ///
    /// @return     (Void) Void; a rejected calendar change keeps the draft and its current page
    ///             open
    ///
    private func commitAndDismiss()
    {
        if savePreferences()
        {
            dismiss()
        }
    }


    ///
    /// @fcn        PlanSettingsView.body
    /// @brief      Build the plan settings view interface
    /// @details    Includes “Plan Settings”, “Cancel” and “Save” in the rendered content
    ///
    /// @return     (some View) plan settings view content
    ///
    var body: some View         /* Settings directory and sheets */
    {
        NavigationStack(path: $path)
        {
            Form
            {
                ForEach(PlanSettingsGroup.allCases)
                {
                    group in
                    Section
                    {
                        if group == .planning { StrikeSettingsLink(settings: $strikeOptions) }
                        ForEach(group.pages)
                        {
                            page in
                            if page == .review
                            {
                                Button { showsReviewRhythmSettings = true } label: { PlanSettingsMenuRow(page: page) }
                                    .foregroundStyle(.primary)
                            }
                            else
                            {
                                NavigationLink(value: page) { Label(page.title, systemImage: page.symbol) }
                                    .accessibilityIdentifier("settings.page." + page.rawValue)
                            }
                        }
                    }
                    header: { Text(group.title) }
                    footer:
                    {
                        if group == .information
                        {
                            Text("Save applies your Plan Settings changes. Studio, reminders, shortcuts, and templates save in their own editors")
                        }
                    }
                }
            }
            .navigationDestination(for: PlanSettingsPage.self)
            {
                page in
                PlanSettingsModulePage(page: page, preferences: $preferences, firstWeekday: $firstWeekday,
                    completedSectionPreference: $hidesEmptyCompletedSections,
                    moveConfirmation: $confirmsListMoves, readingChoice: $readingChoice,
                    comfortMode: $comfortMode, expandSectionsPreference: $expandsSectionsOnAdd,
                    lists: lists, onSave: commitAndDismiss,
                    onStudio: {
                        showsStudio = true
                    }, onTemplates: {
                        showsTemplates = true
                    },
                    onShortcuts: {
                        showsShortcuts = true
                    })
            }
            .modifier(StudioFormWallpaper(destination: .settings))
            .navigationTitle("Plan Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    if path.isEmpty
                    {
                        Button("Cancel")
                        {
                            dismiss()
                        }
                    }
                }

                ToolbarItem(placement: .confirmationAction)
                {
                    if path.isEmpty
                    {
                        Button("Save", action: commitAndDismiss)
                    }
                }
            }
            .onAppear
            {
                guard !loaded else
                {
                    return
                }

                firstWeekday = access?.document.firstWeekday ?? Calendar.current.firstWeekday
                loaded = true
            }
        }
        .sheet(isPresented: $showsStudio)
        {
            NavigationStack
            {
                StudioSettingsView()
            }
        }
        .sheet(isPresented: $showsReviewRhythmSettings)
        {
            PlanReminderSettingsHub()
        }
        .sheet(isPresented: $showsTemplates, onDismiss:
        {
            guard opensLibraryAfterTemplates else
            {
                return
            }

            opensLibraryAfterTemplates = false

            let savedFirstWeekday =                                             /* Saved first weekday */
                access?.document.firstWeekday ?? Calendar.current.firstWeekday

            if preferences != PlanPreferencesStore.load() || firstWeekday != savedFirstWeekday
                || hidesEmptyCompletedSections != CompletedCardSectionPolicy.isEnabled()
                || confirmsListMoves != ListMoveConfirmation.isEnabled()
                || strikeOptions != StrikeSettings.load()
                || readingChoice != UserDefaults.standard.integer(forKey: ComfortMode.sizeKey)
                || comfortMode != UserDefaults.standard.bool(forKey: ComfortMode.key)
                || expandsSectionsOnAdd != CardContentExpansionPolicy.isEnabled()
            {
                confirmsTemplateNavigation = true
            }
            else
            {
                onOpenTemplateLibrary?()
            }
        })
        {
            PlanningTemplatesView(onOpenLibrary: onOpenTemplateLibrary == nil ? nil :
            {
                opensLibraryAfterTemplates = true
                showsTemplates = false
            })
        }
        .confirmationDialog("Save settings before opening Templates?", isPresented: $confirmsTemplateNavigation,
            titleVisibility: .visible)
        {
            Button("Save and Open Templates")
            {
                if savePreferences()
                {
                    onOpenTemplateLibrary?()
                }
            }
            Button("Discard Settings Changes and Open Templates", role: .destructive)
            {
                onOpenTemplateLibrary?()
            }
            Button("Keep Editing Settings", role: .cancel)
            {
            }
        }
        .sheet(isPresented: $showsShortcuts)
        {
            TodayShortcutEditor(
                pins: TodayListPins.decode(pinData),
                owners: WorkspaceBrowseIndex.owners(document: access?.document, library: access?.library ?? [])
            )
            {
                pinData = TodayListPins.encode($0)
            }
        }
        .databaseActivityOverlay()
        .presentationDetents([.large])
    }
}


