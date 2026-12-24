// -------------------------------------------------------------------------------------------------
// @file       AppRootView.swift
// @brief      Workspace composition and view-owned presentation state
// @details    Composes retained owners, navigation destinations, and child callbacks while related
//             operations remain in focused extensions
//
// -------------------------------------------------------------------------------------------------
import AVFoundation
import PhotosUI
import Speech
import SwiftUI


///
/// Owns the application's workspace and navigation composition
///
/// @section    Purpose
///     Coordinates calendar and Library persistence, recovery, capture, search, and tab
///     destinations while passing checked mutation callbacks to child views
///
struct AppRootView: View
{
    @State var swipeNavigation = ListSwipeNavigation()
    // Determine setup eligibility before startup creates any workspace stores
    @State private var firstRunProgress = FirstRunSetup.pending()
    @Environment(\.dynamicTypeSize) private var deviceReadingSize
    @AppStorage(ComfortMode.sizeKey) private var readingChoice = 0
    @AppStorage(ComfortMode.key) var comfortMode = false
    @AppStorage(PlanPreferencesStore.key) var planPreferencesData =     /* Plan preferences data */
        Data()
    @StateObject var welcomeCue                                   =     /* Welcome cue           */
        TodayWelcomeCue()
    @Environment(\.accessibilityReduceMotion) var reduceLaunchMotion    /* Reduce launch motion  */

    @State var returnToTodayFadeID: UUID?
    @State var isSwitchingWorkspace = false                                                     /* Switching Workspace state                    */
    @State var isRestoringWorkspace = false                                                     /* Restoring Workspace state                    */
    @State var pendingPortableImport: ReviewedPortablePackage?                                  /* Pending portable import                      */
    @State var undoingPortableImport = false                                                    /* Undoing portable import                      */
    @State var pendingNativeRestore: ReviewedLocalBackup?                                       /* Pending native restore                       */
    @State var undoingNativeRestore = false                                                     /* Undoing native restore                       */
    @State var workspaceRecoveryError: String?                                                  /* Workspace recovery error                     */
    @State var workspaceGeneration     = UUID()                                                 /* Workspace view identity                      */
    @State var confirmsExampleMonth    = false                                                  /* Confirms example month                       */
    @State var confirmsRestoreUserData = false                                                  /* Confirms restore user data                   */
    @State var workspaceNotice: String?                                                         /* Workspace notice                             */
    @State var manualWeekNotice: String?                                                        /* Week completion confirmation                 */
    @State var lists:           [KanbanList] = []                                               /* Complete in-memory Week snapshot             */
    @State var collections: [PersonalCollection] = []  /* Device-local personal collections */
    @State var calendarDocument:        PlanningCalendarDocument?                               /* Calendar document                            */
    @State var displayedPlanningWeek:   DatedPlanningWeek?                                      /* Displayed planning week                      */
    @State var displayedPlanningListID: Int?                                                    /* Displayed planning list ID                   */

    ///
    /// @fcn        AppRootView.planItemReminders
    /// @brief      Resolve plan item reminders for AppRootView
    /// @details    Returns `.shared`
    ///
    /// @return     (PlanReminderNotifications) plan item reminders
    ///
    var planItemReminders: PlanReminderNotifications { .shared }
    @State var reminderOpenedItem: PlanningSearchResult?
    @ObservedObject var reviewNotifications                            =                        /* Review notifications                         */
        ReviewRhythmNotifications.shared
    @AppStorage(ReviewRhythmStore.key) var reviewRhythmPreferencesData =                        /* Review rhythm preferences data               */
        Data()
    @Environment(\.scenePhase) var scenePhase                                                   /* Scene phase                                  */
    @State private var launchOverlayVisible = true
    @State private var launchMaintenanceFinished = false
    @State var launchShadowFading                        = false                                /* Launch shadow fading                         */
    @State var launchProgress                            =                                      /* Launch progress                              */
        PlenactLaunchProgress()
    @State var hasLoadedBoard                            = false                                /* Whether the initial Week snapshot has loaded */
    @State var profile                                   = LocalProfileStore.load()             /* Optional local identity and settings         */
    @State private var templateLibraryRequest            = 0                                    /* Transient Library routing request            */
    @State var selectedDestination:       AppDestination = .today                               /* Currently selected primary destination       */
    @State var bottomNavigationSafeInset: CGFloat        = 34                                   /* Bottom navigation safe inset                 */

    ///
    /// @fcn        AppRootView.bottomToolbarLayout
    /// @brief      Resolve bottom toolbar layout for AppRootView
    /// @details    Uses `configuration`
    ///
    /// @return     (BottomToolbarLayout) bottom toolbar layout
    ///
    var bottomToolbarLayout:              BottomToolbarLayout           /* Bottom toolbar layout */
    {
        .configuration(isTablet: UIDevice.current.userInterfaceIdiom == .pad, compact: verticalSizeClass == .compact)
    }

    ///
    /// @fcn        AppRootView.bottomNavigationHeight
    /// @brief      Resolve bottom navigation height for AppRootView
    /// @details    Returns `bottomToolbarLayout.reservedHeight(bottomInset:
    ///             bottomNavigationSafeInset)`
    ///
    /// @return     (CGFloat) bottom navigation height
    ///
    var bottomNavigationHeight: CGFloat         /* Bottom navigation height */
    {
        bottomToolbarLayout.reservedHeight(bottomInset: bottomNavigationSafeInset)
    }

    @State var itemToolbars = WorkspaceItemToolbars()

    ///
    /// @fcn        AppRootView.showsWorkspaceToolbar
    /// @brief      Check whether AppRootView shows workspace toolbar
    /// @details    Requires a value from `itemToolbars.active` before continuing
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var showsWorkspaceToolbar: Bool
    {
        guard let active = itemToolbars.active else
        {
            return true
        }

        return active.presentation == .card && !active.toolbar.isHidden
    }

    @State var dailyWeekVisible                  = false                        /* Daily week visible                                  */
    @State var dailyOverview                     =                              /* Daily opening countdown state                       */
        DailyWeekOverview()
    @State var dailyOverviewFade                 =                              /* Daily opening fade controller                       */
        DailyOverviewFade()
    @State var appReturnSession                  = AppReturnSession()           /* App return session                                  */
    @State var appReturnWindow                   = AppReturnWindow()            /* App return window                                   */
    @State var appReturnProtectionIDs: Set<UUID> = []                           /* App return protection i ds                          */
    @State var weekReturnTargetListID: Int?                                     /* Week return target list ID                          */
    @State var todayToolbarRequest = 0
    @State var weekToolbarRequest = 0
    @State var weekReturnResetRequest     = 0                                   /* Week return reset request                           */
    @State var libraryReturnResetRequest  = 0                                   /* Library return reset request                        */
    @State var activityReturnResetRequest = 0                                   /* Activity return reset request                       */
    @State var weekRootRequest            = 0                                   /* Explicit Week toolbar taps return to the Board root */
    @State var savedCardIDs               = SavedCardPersistence.load()         /* Device-local saved cards                            */
    @State var savedPersonalCardTarget:                                         /* Saved personal card target                          */
    PersonalSavedCardTarget?                                                    /* Personal bookmark requested from Saved              */
    @State var newLibraryListRequest                      = 0                   /* New library list request                            */
    @State var quickCreateRequest                         = 0                   /* Center-bar quick-create request                     */
    @State var centerNewComposerRequest: ToolbarComposerRequest?
    @State private var newNoteUndo = ListSwipeUndo()
    @State private var noticeDock = WorkspaceNoticeDock()
    @State var centerNewNoteRequest: ToolbarComposerRequest?
    @State var weekToolbarViewedOwnerID: UUID?
    @State var weekToolbarViewedListID: Int?
    @State var centerNewWeekID: UUID?
    @State var centerNewListID:          Int?                                   /* Center new list ID                                  */
    @State var toolbarCollectionRequest: PersonalCollectionKind?                /* Toolbar collection request                          */
    @State var todayPreparationRequest = 0  /* Toolbar preparation navigation request */
    @State var showsToolbarCalendar  = false                                    /* Toolbar Calendar visibility                         */
    @State var showsToolbarSearch    = false                                    /* Toolbar Search visibility                           */
    @State var showsToolbarRevisit   = false                                    /* Toolbar Revisit visibility                          */
    @State var activityRevisitDestination: ToolbarRevisitDestination?           /* Activity revisit destination                        */

    @State var boardTargetListID:         Int?                  /* List requested by a Today-to-Board navigation     */
    @State var boardTargetCardID:         Int?                  /* Card requested by a Today-to-Board navigation     */
    @State var activePersonalListNewNote: (() -> Void)?         /* Callback to create a new note in active pers list */

    @Environment(\.verticalSizeClass) var verticalSizeClass     /* Layout size class used to compact the landscape bar */


    ///
    /// @fcn        AppRootView.canOpenPlanReminder
    /// @brief      Check whether a reminder can open in the workspace
    /// @details    Waits for board loading, setup and workspace transitions to finish and respects
    ///             protected app-return state
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var canOpenPlanReminder: Bool
    {
        hasLoadedBoard && firstRunProgress == nil && !launchOverlayVisible
            && !isSwitchingWorkspace && !hasProtectedAppReturnContext
    }

    ///
    /// @fcn        AppRootView.beginTodayReturnFade
    /// @brief      Begin today return fade
    /// @details    Sets `returnToTodayFadeID` before returning
    ///
    /// @return     (Void) No return value
    ///
    func beginTodayReturnFade()
    {
        if !launchOverlayVisible { returnToTodayFadeID = UUID() }
    }


    ///
    /// @fcn        AppRootView.body
    /// @brief      Load the Week snapshot before exposing the navigation shell
    /// @details    Presents a background surface until asynchronous local loading completes, then
    ///             installs navigation content; database activity feedback covers both states
    ///
    /// @return     (some View) loading surface or configured app navigation
    ///
    /// @post       The task assigns the loaded snapshot and marks initial loading complete
    ///
    /// @note       Cold launches use the existing launch reveal to avoid a second fade
    ///
    var body: some View         /* Primary app navigation                   */
    {                           /* Primary Today and Board navigation shell */
        ZStack
        {
            if let workspaceRecoveryError
            {
                VStack(spacing: 20)
                {
                    Text("Your saved data needs recovery").font(.headline)
                    Text(workspaceRecoveryError).foregroundStyle(.secondary)
                    Button("Retry recovery")
                    {
                        recoverWorkspace()
                    } .disabled(isSwitchingWorkspace)
                } .padding()
            }
            else if isSwitchingWorkspace
            {
                ProgressView("Preparing your workspace…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .task
                {
                    if pendingPortableImport != nil || undoingPortableImport
                    {
                        performPortableWorkspaceImport()
                    }
                    else if pendingNativeRestore != nil || undoingNativeRestore
                    {
                        performNativeSourceRestore()
                    }
                    else
                    {
                        await performMonthExampleSwitch(restoring: isRestoringWorkspace)
                    }
                }
            }
            else if hasLoadedBoard, let progress = firstRunProgress
            {
                AppNavigationSurface
                {
                    FirstRunSetupView(progress: progress, profile: profile, lists: lists,
                        onProgress: saveFirstRunProgress,
                        onSaveProfile: { updated in
                            profile = updated
                        }, onPreferences: saveFirstRunPreferences, onFinish: finishFirstRunSetup,
                        onSkip: skipFirstRunSetup, presentationReady: !launchOverlayVisible,
                        onRoutineDraft: saveFirstRunRoutineDraft, onRoutineSaved: saveFirstRunRoutine)
                }
                    .environment(\.planningCalendarAccess, planningCalendarAccess)
                    .allowsHitTesting(!launchOverlayVisible)
                    .accessibilityHidden(launchOverlayVisible)
                    .transition(.opacity)
                    .zIndex(0.5)
            }
            else if hasLoadedBoard
            {
                AppNavigationSurface
                {
                    navigationContent
                }
                .id(workspaceGeneration)
                .transition(.opacity)
                .allowsHitTesting(!launchOverlayVisible)
                .accessibilityHidden(launchOverlayVisible)
            }

            if let fadeID = returnToTodayFadeID, !launchOverlayVisible
            {
                AppReturnTodayFade(reducesMotion: reduceLaunchMotion)
                {
                    if returnToTodayFadeID == fadeID { returnToTodayFadeID = nil }
                }
                .id(fadeID)
                .zIndex(0.75)
            }

            if launchOverlayVisible, workspaceRecoveryError == nil, !isSwitchingWorkspace
            {
                PlenactLaunchFadeOverlay(
                    fadesShadow: launchShadowFading, progress: launchProgress,
                    isReady: hasLoadedBoard, reducesMotion: reduceLaunchMotion,
                    onFinished: { launchOverlayVisible = false })
                    .ignoresSafeArea()
                    .zIndex(1)
            }
        }

        .modifier(InactiveAppearanceScope(profile: profile?.id))
        .background(AppReturnWindowProbe(reference: appReturnWindow))
        .task(id: canReceiveSharedCapture) {
            guard canReceiveSharedCapture, let inbox = SharedCapture.inbox else { return }
            do {
                guard let next = try await Task.detached(priority: .userInitiated, operation: {
                    try SharedCapture.pending(in: inbox).first
                }).value else { return }
                // Leave any active editor alone, including presentations owned by a child view.
                repeat {
                    try await Task.sleep(for: .milliseconds(400))
                    guard canReceiveSharedCapture else { return }
                } while appReturnWindow.hasPresentation
                try Task.checkCancellation()
                guard FileManager.default.fileExists(atPath: next.file.path) else { return }
                centerNewWeekID = nil
                centerNewListID = nil
                var request = ToolbarComposerRequest(lists: lists, selectedListID: nil,
                    presentation: next.destination == .card ? .card : .note,
                    scheduleDate: nil, calendar: calendarDocument?.calendar ?? .current)
                request.sharedCapture = next
                if next.destination == .card { centerNewComposerRequest = request }
                else { centerNewNoteRequest = request }
            } catch is CancellationError { }
            catch { DatabaseActivity.shared.report("Couldn’t read the shared file. Reopen Plenact to retry.") }
        }
        .modifier(PlanReminderRootPresentation(openedItem: $reminderOpenedItem,
            generation: workspaceGeneration, access: { planningCalendarAccess },
            onPending: processPendingPlanReminder))
        .task(id: launchOverlayVisible || scenePhase != .active || isSwitchingWorkspace)
        {
            guard !launchOverlayVisible, scenePhase == .active,
                  hasLoadedBoard, !isSwitchingWorkspace, !launchMaintenanceFinished else { return }
            do { try await Task.sleep(for: .milliseconds(150)) }
            catch { return }
            applyDayListOrderingPreference()
            applyExampleCardLocations()
            launchMaintenanceFinished = true
        }
        .onChange(of: showsToolbarCalendar || centerNewComposerRequest != nil || centerNewNoteRequest != nil)
        { _, presented in
            if presented { NotificationCenter.default.post(name: .listSwipeActionsShouldReset, object: nil) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .displaySettingsRestored))
        { _ in profile = LocalProfileStore.load() }
        .onReceive(NotificationCenter.default.publisher(for: .localProfilePlacesChanged))
        { _ in profile = LocalProfileStore.load() }
        .onChange(of: selectedDestination)
        {
            _, destination in
            NotificationCenter.default.post(name: .listSwipeActionsShouldReset, object: nil)
            _ = TextEditSaveScheduler.flushAll()
            if destination != .board
            {
                dailyOverview.cancel()
            }
        }
        .onDisappear
        {
            swipeNavigation.cancel()
            _ = TextEditSaveScheduler.flushAll()
            dailyOverview.cancel()
            dailyOverviewFade.cancel()
        }
        .environment(\.appReturnProtection,
            {
                id, protected in

                if protected
                {
                    appReturnProtectionIDs.insert(id)
                    dailyOverview.cancel()
                }
                else
                {
                    appReturnProtectionIDs.remove(id)
                }
            })
        .environmentObject(welcomeCue)
        .environment(\.deviceReadingSize, deviceReadingSize)
        .environment(\.dynamicTypeSize, ComfortMode.readingSize(
            deviceReadingSize, enabled: comfortMode, choice: readingChoice))
        .transformEnvironment(\.controlSize) { size in
            if comfortMode && size == .regular { size = .large }
        }
        .environment(\.localBackupRestore, LocalBackupRestoreAccess(restore: { backup in

            guard TextEditSaveScheduler.flushAll() else { return }
            pendingNativeRestore = backup
            undoingNativeRestore = false
            isSwitchingWorkspace = true
        }, undo: {
            guard TextEditSaveScheduler.flushAll() else { return }
            pendingNativeRestore = nil
            undoingNativeRestore = true
            isSwitchingWorkspace = true
        }))
        .environment(\.portableWorkspaceImport, PortableWorkspaceImportAccess(install: { package in

            guard TextEditSaveScheduler.flushAll() else { return }
            pendingPortableImport = package
            undoingPortableImport = false
            isSwitchingWorkspace = true
        }, undo: {
            guard TextEditSaveScheduler.flushAll() else { return }
            pendingPortableImport = nil
            undoingPortableImport = true
            isSwitchingWorkspace = true
        }))
        .databaseActivityOverlay()
        .confirmationDialog("Load an example month?", isPresented: $confirmsExampleMonth, titleVisibility: .visible)
        {
            Button("Back Up and Load Example Month")
            {
                switchMonthExample(restoring: false)
            }

            Button("Cancel", role: .cancel)
            {
            }
        }
        message:
        {
            Text(
                """
                Your current Plenact data and local files will first be copied to an offline \
                backup. The example month will replace your active plans. To return, choose \
                Library + → Examples → Restore User Data. An existing original backup will be kept
                """
            )
        }
        .confirmationDialog(
            "Restore your saved data?", isPresented: $confirmsRestoreUserData, titleVisibility: .visible
        )
        {
            Button("Restore User Data")
            {
                switchMonthExample(restoring: true)
            }

            Button("Cancel", role: .cancel)
            {
            }
        }
        message:
        {
            Text(
                """
                Restores the complete offline copy saved before the example month. Changes made in \
                the example workspace will be replaced
                """
            )
        }
        .alert(
            "Plenact workspace",
            isPresented: Binding(get:
                {
                    workspaceNotice != nil
                }, set:
                {
                    if !$0
                    {
                        workspaceNotice = nil
                    }
                })
        )
        {
            Button("OK")
            {
                workspaceNotice = nil
            }
        }
        message:
        {
            Text(workspaceNotice ?? "")
        }
        .alert(manualWeekNotice ?? "Week ready", isPresented: Binding(get:
            {
                manualWeekNotice != nil
            }, set:
            {
                if !$0
                {
                    manualWeekNotice = nil
                }
            }))
        {
            Button("OK", role: .cancel)
            {
                manualWeekNotice = nil
            }
        }
        message:
        {
            Text("Your Week is ready, opened at its first List")
        }
        .onChange(of: scenePhase)
        {
            _, phase in
            if phase == .active
            {
                welcomeCue.becameActive();
                // A foreground return may interrupt the native reveal; restored data remains ready.
                if hasLoadedBoard { launchOverlayVisible = false }
                handleAppReturn()
                planItemReminders.requestRefresh()
                Task
                {
                    try? await ReviewRhythmNotifications.shared.synchronize()
                }
            }
            else
            {
                _ = TextEditSaveScheduler.flushAll()
                if hasLoadedBoard
                {
                    persistCurrentPlanningWeek()
                    do
                    {
                        try PersonalCollectionStore.saveChecked(collections)
                        try KanbanBoardPersistence.saveListsChecked(lists)
                    }
                    catch
                    {
                        DatabaseActivity.shared.report(
                            "Could not finish saving: \(error.localizedDescription)")
                    }
                }
                dailyOverview.cancel()
                dailyOverviewFade.cancel()
                welcomeCue.leftForeground()
                if phase == .background, hasLoadedBoard
                {
                    returnToTodayFadeID = nil
                    if let defaults = UserDefaults(suiteName: AppDailyOpening.domain)           /* Local navigation store */
                    {
                        AppDailyOpening.recordDeparture(at: .now, defaults: defaults)
                    }
                    appReturnSession.leftForBackground(at: .now, protected: hasProtectedAppReturnContext)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification))
        {
            _ in
            advancePlanningWeekIfNeeded()
            planItemReminders.requestRefresh()
        }
        .onChange(of: reviewRhythmPreferencesData)
        {
            _, _ in
            Task
            {
                try? await ReviewRhythmNotifications.shared.synchronize()
            }
        }
        .sheet(isPresented: $reviewNotifications.opensInspiration) {
            InspirationHome(entry: .pre, date: .now, calendar: .current, fromReminder: true)
        }
        .onReceive(reviewNotifications.$pending)
        {
            route in
            if route != nil
            {
                selectedDestination = .today
            }
        }
        .task
        {
            PlenactKeyboard.shared.install()
            Task
            {
                try? await ReviewRhythmNotifications.shared.synchronize()
            }

            if scenePhase == .active
            {
                welcomeCue.becameActive()
            }

            guard !hasLoadedBoard else
            {
                return
            }


            if let firstRunProgress
            {
                do { try FirstRunSetup.save(firstRunProgress) }
                catch
                {
                    workspaceRecoveryError = "Setup progress could not be saved. Please retry"
                    return
                }
            }

            collections = BrewSpace.includingDestination(TodayListPins.loadInitialCollections())

            launchProgress = PlenactLaunchProgress()
            launchShadowFading = false

            let legacy =                                                /* Earlier-format input */
                await KanbanBoardPersistence.loadListsInBackground()

            launchProgress.stage = .plans

            await Task.yield()

            var seedsFreshDemoImportance = false                /* Seeds fresh demo importance */
            var snapshot: PlenactLaunchPreparation.CalendarSnapshot?

            do
            {
                let saved = savedCardIDs
                let prepared = try await Task.detached(priority: .userInitiated)
                {
                    try PlenactLaunchPreparation.calendar(legacy: legacy, saved: saved)
                }.value
                snapshot = prepared
                seedsFreshDemoImportance = prepared.seedsFreshDemoImportance
            }
            catch
            {
                lists = legacy

                DatabaseActivity.shared.report(
                    """
                    Could not open your calendar weeks: \(error.localizedDescription) Your saved \
                    data has been retained
                    """
                )
            }

            launchProgress.stage = .ready

            await Task.yield()
            if let snapshot
            {
                let document = snapshot.document
                let current = snapshot.week
                do
                {
                    if snapshot.requiresSave || UserDefaults.standard.object(forKey: DailyReviewTransaction.key) != nil
                    {
                        try DailyReviewTransaction.perform
                        {
                            try PlanningCalendarStore.save(document)
                            try KanbanBoardPersistence.saveListsChecked(current.collection.lists)
                        }
                    }

                    lists = current.collection.lists
                    savedCardIDs = current.collection.savedCardIDs
                    calendarDocument = document

                    if seedsFreshDemoImportance
                    {
                        let defaults = UserDefaults.standard    /* Preference storage domain */

                        defaults.set(
                            LibraryImportanceSelection.demoData(
                                in: [current.collection],
                                preserving: defaults.data(forKey: LibraryImportanceSelection.key) ?? Data()),
                            forKey: LibraryImportanceSelection.key)
                    }
                }
                catch
                {
                    lists = legacy

                    DatabaseActivity.shared.report(
                        """
                        Could not open your calendar weeks: \(error.localizedDescription) Your \
                        saved data has been retained
                        """
                    )
                }
            }

            SavedCardPersistence.save(savedCardIDs)

            do { try await captureChecklistCountCreationDefaults() }
            catch
            {
                workspaceRecoveryError =
                    """
                    Could not preserve checklist count settings. Your saved data has been retained
                    """
                return
            }

            launchProgress.stage = .welcome

            await Task.yield()

            // Data readiness must never depend on a cancellable decorative pause.
            launchProgress.finished = true
            launchShadowFading = true
            hasLoadedBoard = true
            planItemReminders.requestRefresh()

            if firstRunProgress == nil { openFirstDailyWeek() }
        }
    }


    ///
    /// @fcn        AppRootView.navigationContent
    /// @brief      Compose the four primary destinations and persistence observers
    /// @details    Supplies active/archive list partitions, shared collections, profile callbacks,
    ///             bookmarks, and navigation targets; saves complete snapshots when state changes
    ///
    /// @return     (some View) tab shell, custom navigation bar, and new-card sheet
    ///
    /// @pre        Initial Week loading has completed
    /// @post       User edits flow through shared bindings; collection-save errors reach the
    ///             activity banner
    ///
    var navigationContent: some View                    /* Navigation content                       */
    {                                                   /* Active tab with shared navigation chrome */
        TabView(selection: $selectedDestination)
        {
            AppNavigationSurface
            {
                TodayHomeView(
                    lists: $lists.activeLists,
                    archivedLists: $lists.archivedLists,
                    savedCardIDs: $savedCardIDs,
                    profile: profile,
                    onSaveProfile:
                    {
                        updatedProfile in

                        profile = updatedProfile
                    },
                    onRemoveProfile:
                    {
                        profile = nil

                        LocalProfileStore.remove()
                    },
                    onAddCard:
                    {
                        listID, title, description, subtitle, presentation, actions in
                        addCard(
                            to: listID, title: title, description: description, subtitle: subtitle,
                            presentation: presentation, actions: actions)
                    },
                    onAddQuickCard:
                    {
                        listID, title in
                        if addCard(to: listID, title: title, description: "", subtitle: "")
                        {
                            dailyOverview.arm(delay: .milliseconds(1500), waitsForCreatedContent: true)
                            beginDailyOverview()
                        }
                    },
                    onAddCapture:
                    {
                        capture in
                        addCard(
                            to: capture.listID, title: capture.title, description: capture.body, subtitle: capture.subtitle,
                            presentation: capture.presentation, actions: capture.actions, attachments: capture.attachments,
                            schedule: capture.schedule, checkedSave: true, origin: capture.origin,
                            location: capture.location, locationOptions: capture.locationOptions,
                            iconAppearance: capture.iconAppearance, metadata: capture.metadata)
                    },
                    onToggleCardCompletion: toggleCardCompletion,
                    onOpenBoardList: openBoardList,
                    onOpenBoardCard: openBoardCard,
                    onArchiveCard: archiveWeekCard,
                    onDeleteCard: deleteWeekCard,
                    onRestoreDeletedCard: restoreWeekCardDeletion,
                    onArchiveList: archiveWeekList,
                    onDeleteList: deleteWeekList,
                    quickCreateRequest: quickCreateRequest
                )
            }
            .tabItem
            {
                Label("Today", systemImage: "sun.max")
            }

            .environment(
                \.cardMovementSource,
                calendarDocument?.weeks.first
                {
                    $0.startKey == calendarDocument?.currentWeekKey
                }?.id
            )
            .environment(\.todayToolbarRequest, todayToolbarRequest)
            .environment(\.todayPreparationRequest, todayPreparationRequest)
            .environment(\.todayWorkspaceIsActive, selectedDestination == .today)
            .tag(AppDestination.today)
            .toolbar(.hidden, for: .tabBar)

            AppNavigationSurface
            {
                Group
                {
                    if let displayedPlanningWeek
                    {
                        PlanningCalendarWeekView(
                            week: displayedPlanningWeek, initialDayID: nil, initialCardID: nil,
                            onLeaveForHome:
                            {
                                self.displayedPlanningWeek = nil
                            }, isWeekTab: true,
                            initialBoardListID: displayedPlanningListID
                        )
                        .id(displayedPlanningWeek.startKey)
                    }
                    else
                    {
                        ContentView(
                            lists: $lists.activeLists,
                            archivedLists: $lists.archivedLists,
                            boardTargetListID: $boardTargetListID,
                            boardTargetCardID: $boardTargetCardID,
                            boardRootRequest: weekRootRequest,
                            savedCardIDs: $savedCardIDs,
                            onListViewed:
                            {
                                id in
                                rememberLastViewedList(id)
                                weekToolbarViewedOwnerID = calendarDocument?.weeks.first(
                                    where: { $0.startKey == calendarDocument?.currentWeekKey })?.id
                                weekToolbarViewedListID = id
                            },
                            boardSubtitle: "This Week • "
                            + (calendarDocument?.weeks.first
                                {
                                    $0.startKey == calendarDocument?.currentWeekKey
                                }?
                                .compactRangeTitle ?? ""),
                            onArchiveBoard: archiveWeekBoard,
                            onDeleteBoard: deleteWeekContents,
                            deleteBoardTitle: "Delete Week contents",
                            onCommitDeletion: commitWeekDeletion,
                            onListsChanged:
                            {
                                _ in
                            },
                            viewportOwnerID: calendarDocument?.weeks.first
                            {
                                $0.startKey == calendarDocument?.currentWeekKey
                            }?.id
                        )
                        .id(calendarDocument?.currentWeekKey ?? "week.current")
                    }
                }
            }
            .environment(\.weekToolbarListViewed,
                { weekToolbarViewedOwnerID = $0; weekToolbarViewedListID = $1 })
            .environment(\.weekToolbarRequest, weekToolbarRequest)
            .environment(\.appReturnResetRequest, weekReturnResetRequest)
            .environment(\.appReturnTargetListID, weekReturnTargetListID)
            .background(DailyOverviewProbe(armed: dailyOverview.id != nil,
                onVisible:
                {
                    visible in

                    dailyWeekVisible = visible

                    if visible
                    {
                        beginDailyOverview()
                    }
                }, onInteraction: { dailyOverview.cancel() }))
            .onReceive(CreatedContentReveal.shared.$target)
            {
                target in
                if target == nil
                {
                    Task { @MainActor in beginDailyOverview() }
                }
            }
            .onChange(of: boardTargetListID)
            {
                _, target in
                if target == nil
                {
                    beginDailyOverview()
                }
            }
            .tabItem
            {
                Label("Board", systemImage: "rectangle.3.group")
            }

            .tag(AppDestination.board)
            .toolbar(.hidden, for: .tabBar)

            libraryTab

            AppNavigationSurface
            {
                SavedCardsView(
                    planningDocument: calendarDocument,
                    revisitDestination: $activityRevisitDestination,
                    lists: lists.filter
                    {
                        !$0.isArchived
                    },
                    savedCardIDs: savedCardIDs,
                    collections: $collections,
                    onOpenBoardCard: openBoardCard,
                    onOpenPersonalCard:
                    {
                        target in

                        savedPersonalCardTarget = target
                        selectedDestination = .lists
                    },
                    onRestoreBoard: restoreBoard,
                    onDeleteBoard: deletePersonalBoard,
                    onArchiveCard: archiveWeekCard,
                    onDeleteCard: deleteActivityItem, onRestoreCard: restoreActivityItem
                )
            }
            .environment(\.appReturnResetRequest, activityReturnResetRequest)
            .tabItem
            {
                Label("Activity", systemImage: "clock.arrow.circlepath")
            }

            .tag(AppDestination.saved)
            .toolbar(.hidden, for: .tabBar)
        }

        .modifier(ListSwipeUndoBanner(history: $newNoteUndo, accessibilityID: "new.note.delete.undo",
                                      clearsWorkspaceToolbar: true, restore: restoreActivityItem))
        .safeAreaInset(edge: .bottom, spacing: 0)
        {
            Color.clear
            .frame(height: showsWorkspaceToolbar ? bottomNavigationHeight : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .overlay
        {
            GeometryReader
            {
                geometry in
                VStack(spacing: 0)
                {
                    Spacer(minLength: 0)
                    if showsWorkspaceToolbar
                    {
                        let layout = bottomToolbarLayout
                        bottomNavigationBar
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        .onGeometryChange(for: ToolbarNoticeEdge.self) {
                            ToolbarNoticeEdge(frame: $0.frame(in: .global), layout: layout)
                        } action: { noticeDock.edge = $0 }
                        .onDisappear { noticeDock.edge = nil }
                        .keepItemToolbarVisibleOnTouch(itemToolbars.active?.toolbar)
                        .transition(.move(edge: .bottom))
                    }
                    else if let active = itemToolbars.active, active.presentation == .card
                    {
                        ItemToolbarRevealButton(toolbar: active.toolbar)
                        .transition(.opacity)
                    }
                }
                .onAppear
                {
                    bottomNavigationSafeInset = geometry.safeAreaInsets.bottom
                }
                .onChange(of: geometry.safeAreaInsets.bottom)
                {
                    _, inset in

                    bottomNavigationSafeInset = inset
                }
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
        }

        .environment(\.workspaceItemToolbarVisibility)
        {
            toolbar, presentation in
            itemToolbars.update(toolbar, presentation: presentation)
        }
        .environment(\.workspaceBottomBarHeight, showsWorkspaceToolbar ? bottomNavigationHeight : 0)
        .environment(\.workspaceBottomBarTopInset, bottomToolbarLayout.backgroundTopInset)
        .background(MovedItemListPresenter().allowsHitTesting(false))
        .environment(\.workspaceNoticeDock, noticeDock)
        .environment(\.cardMovementAccess, cardMovementAccess)
        .environment(\.planningCalendarAccess, planningCalendarAccess)
        .environment(\.openFirstRunSetup, {
            _ = saveFirstRunProgress(FirstRunSetup.Progress(freshWorkspace: false))
        })
        .environment(\.openTemplateLibrary,
            {
                templateLibraryRequest += 1
                selectedDestination = .lists
            })
        .environment(\.calendar, calendarDocument?.calendar ?? .current)
        .modifier(
            OwnerImportanceControls(
                ownerID: calendarDocument?.weeks.first
                {
                    $0.startKey == calendarDocument?.currentWeekKey
                }?.id)
        )

        .onChange(of: planPreferencesData)
        {
            _, _ in
            applyDayListOrderingPreference()
        }
        .onChange(of: savedCardIDs)
        {
            previousIDs, updatedIDs in
            if calendarDocument == nil
            { ActivitySavedOrderStore.recordLegacyBookmarks(previous: previousIDs, current: updatedIDs) }
            SavedCardPersistence.save(updatedIDs)
            persistCurrentPlanningWeek()
        }

        .onChange(of: lists)
        {
            old, updated in
            guard hasLoadedBoard else
            {
                return
            }


            let candidates =                                            /* Eligible operation targets */
                CardAttachmentStore.fileNames(in: old).subtracting(
                    CardAttachmentStore.fileNames(in: updated))         /* Media removed by the collection update */

            persistCurrentPlanningWeek()
            KanbanBoardPersistence.enqueueSave(lists, onSuccess:
                {
                    if !candidates.isEmpty { cleanDeletedMedia(candidates) }
                })
        }

        .onChange(of: collections)
        {
            old, updated in
            do
            {
                try PersonalCollectionStore.saveChecked(updated)
                let removed = CardAttachmentStore.fileNames(in: old.flatMap(\.lists))
                    .subtracting(CardAttachmentStore.fileNames(in: updated.flatMap(\.lists)))
                if !removed.isEmpty { cleanDeletedMedia(removed) }
            }
            catch
            {
                DatabaseActivity.shared.report(
                    "Could not save your boards: \(error.localizedDescription)"
                )
            }
        }

        .modifier(PlanningSharedSearchPresentation(isPresented: $showsToolbarSearch))
        .sheet(isPresented: $showsToolbarCalendar)
        {
            PlanningCalendarView(onLeaveForHome:
                {
                    showsToolbarCalendar = false
                })
        }
        .sheet(item: $centerNewComposerRequest)
        { request in
            toolbarComposer(for: request)
        }
        .fullScreenCover(item: $centerNewNoteRequest)
        { request in
            toolbarComposer(for: request)
        }
        .environment(\.detailUndoContext, DetailUndoContext(history: $newNoteUndo, lists: nil))
        .onDisappear { newNoteUndo.expire() }
        // Apply outside the sheet modifiers so toolbar presentations receive this capability too
        .environment(\.newNoteCreation, NewNoteCreationAccess(create: makeNewNoteSession))
    }


    ///
    /// @fcn        AppRootView.canReceiveSharedCapture
    /// @brief      Check whether the workspace is ready to accept shared content
    /// @details    Waits for an active scene and a loaded board while setup and the launch overlay
    ///             are out of the way
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var canReceiveSharedCapture: Bool {
        scenePhase == .active && hasLoadedBoard && !launchOverlayVisible && firstRunProgress == nil
            && workspaceRecoveryError == nil && !isSwitchingWorkspace && appReturnProtectionIDs.isEmpty
            && centerNewComposerRequest == nil && centerNewNoteRequest == nil && !showsToolbarCalendar
    }

    ///
    /// @fcn        AppRootView.toolbarComposer(for:)
    /// @brief      Share creation context between the Card sheet and full-screen Note editor
    /// @details    Composes `QuickNoteComposer` for AppRootView
    ///
    /// @param[in]  request  Request (ToolbarComposerRequest)
    ///
    /// @return     (some View) toolbar composer view
    ///
    private func toolbarComposer(for request: ToolbarComposerRequest) -> some View
    {
        QuickNoteComposer(
            lists: .constant(request.lists),
            initialListID: request.initialListID,
            automaticNoteOwnerID: centerNewWeekID,
            sharedCapture: request.sharedCapture,
            initialTitle: request.sharedCapture?.file.deletingPathExtension().lastPathComponent ?? "",
            initialPresentation: request.presentation,
            initialScheduleDate: request.scheduleDate,
            creationCalendar: request.calendar,
            scheduleDayForList: centerNewWeekID == nil ? nil : centerNewDay,
            onSaveDayCapture: { saveToolbarCapture($0, destinationDay: $1) },
            onSaveCapture: { saveToolbarCapture($0, destinationDay: nil) }
        )
        {
            listID, title, description, subtitle, presentation, actions in
            addCard(
                to: listID, title: title, description: description, subtitle: subtitle, presentation: presentation,
                actions: actions)
        }

        .environment(\.cardMovementAccess, cardMovementAccess)
        .environment(\.planningCalendarAccess, planningCalendarAccess)
        .databaseActivityOverlay()
    }


    ///
    /// @fcn        AppRootView.deleteActivityItem(_:)
    /// @brief      Recheck the live owner after confirmation, including any unsaved current Week
    ///             edits
    /// @details    Requires a value from `planningCalendarAccess` before continuing
    ///
    /// @param[in]  target  Target (ActivityItemDeletion)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func deleteActivityItem(_ target: ActivityItemDeletion) -> Bool {
        guard let access = planningCalendarAccess else { return false }
        if target.isWeek {
            guard var week = access.document.weeks.first(where: { $0.id == target.ownerID }) else { return false }
            if week.startKey == access.document.currentWeekKey {
                week.collection.lists = lists
                week.collection.savedCardIDs = savedCardIDs
                guard target.matches(week.collection) else { return false }
                return deleteWeekCard(target.card.id)
            }
            guard let updated = target.updatedOwner(week.collection) else { return false }
            let removed = CardAttachmentStore.fileNames(in: week.collection.lists)
                .subtracting(CardAttachmentStore.fileNames(in: updated.lists))
            week.collection = updated
            guard access.saveWeek(week) else { return false }
            if !removed.isEmpty { cleanDeletedMedia(removed) }
            return true
        }
        guard let owner = collections.first(where: { $0.id == target.ownerID }),
              let updated = target.updatedOwner(owner) else { return false }
        return access.saveLibrary(updated)
    }


    ///
    /// @fcn        AppRootView.restoreActivityItem(_:)
    /// @brief      Merge into the live owner. Never overwrite unrelated edits with a pre-delete
    ///             snapshot
    /// @details    Uses `access.document.weeks.first`, `collections.contains` and
    ///             `access.document.currentWeekKey`
    ///
    /// @param[in]  deletion  Deletion (ListSwipeUndo.Deletion)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func restoreActivityItem(_ deletion: ListSwipeUndo.Deletion) -> Bool {
        guard let id = deletion.ownerID, let access = planningCalendarAccess else { return false }
        if var week = access.document.weeks.first(where: { $0.id == id }) {
            guard !collections.contains(where: { $0.id == id }) else { return false }
            if week.startKey == access.document.currentWeekKey {
                week.collection.lists = lists
                week.collection.savedCardIDs = savedCardIDs
            }
            guard let restored = deletion.restoredActivityOwner(week.collection) else { return false }
            week.collection = restored
            return access.saveWeek(week)
        }
        guard let owner = collections.first(where: { $0.id == id }),
              let restored = deletion.restoredActivityOwner(owner) else { return false }
        return access.saveLibrary(restored)
    }


    ///
    /// @fcn        AppRootView.planningCalendarAccess
    /// @brief      Resolve planning calendar access for AppRootView
    /// @details    Requires a value from `calendarDocument` before continuing
    ///
    /// @return     (PlanningCalendarAccess?) planning calendar access when available
    ///
    var planningCalendarAccess: PlanningCalendarAccess?         /* Planning calendar access */
    {
        guard let document = calendarDocument else
        {
            return nil
        }

        return PlanningCalendarAccess(
            document: document, library: collections, saveWeek: savePlanningWeek,
            openCurrentWeek:
            {
                displayedPlanningListID = nil
                displayedPlanningWeek = nil
                selectedDestination = .board
                weekRootRequest += 1
                boardTargetListID = nil;
                boardTargetCardID = nil
            }, openToday:
            {
                selectedDestination = .today
            },
            openLibraryCard:
            {
                target in

                savedPersonalCardTarget = target;
                selectedDestination = .lists
            },
            saveLibrary:
            {
                collection in
                guard let index = collections.firstIndex(where:
                    {
                        $0.id == collection.id
                    }) else
                {
                    return false
                }

                var snapshot = collections;     /* Working state snapshot */

                snapshot[index] = collection

                do
                {
                    try PersonalCollectionStore.saveChecked(snapshot);

                    collections = snapshot;

                    return true
                }
                catch
                {
                    DatabaseActivity.shared.report(
                        "Could not save this Plans collection: \(error.localizedDescription)");

                    return false
                }
            }, resolveStepLibrary: { id in collections.first { $0.id == id && $0.isActive } }, resolveWeek: { id in
                calendarDocument?.weeks.first { $0.id == id }
            }, applyWeeklyReview: applyWeeklyReview, applyDailyReview: applyDailyReview,
            changeKeyword: changeKeyword, prepareMoveUndo: prepareMoveUndo, moveForDailyPlan: movePriorityForVision, setFirstWeekday: setPlanningFirstWeekday,
            openWeek:
            {
                requestedWeek in
                guard let week = preparePlanningWeek(requestedWeek) else
                {
                    return
                }

                displayedPlanningListID = nil
                weekRootRequest += 1
                displayedPlanningWeek = week.startKey == calendarDocument?.currentWeekKey ? nil : week
                boardTargetListID = nil;
                boardTargetCardID = nil
                selectedDestination = .board
            }, moveList: movePlanningList,
            openWeekOnDay:
            {
                requestedWeek, date in
                guard var week = preparePlanningWeek(requestedWeek) else
                {
                    return
                }

                let before = week
                let listID = week.prepareDay(date)
                if week != before, !savePlanningWeek(week) { return }

                weekRootRequest += 1
                displayedPlanningListID = listID
                displayedPlanningWeek = week.startKey == calendarDocument?.currentWeekKey ? nil : week
                boardTargetCardID = nil
                boardTargetListID = week.startKey == calendarDocument?.currentWeekKey ? listID : nil
                selectedDestination = .board
            },
            saveExampleWeek:
            {
                week, importantIDs in
                savePlanningWeek(week, exampleImportantIDs: importantIDs)
            }, cleanDeletedMedia: cleanDeletedMedia, restoreRemoval: restoreActivityItem,
            completeManualWeek: completeManualWeek)
    }


    ///
    /// @fcn        AppRootView.cardMovementAccess
    /// @brief      Resolve card movement access for AppRootView
    /// @details    Requires a value from `calendarDocument` before continuing
    ///
    /// @return     (CardMovementAccess) card movement access
    ///
    var cardMovementAccess: CardMovementAccess          /* Card movement access */
    {
        let currentID = calendarDocument?.weeks.first           /* Current ID */
        {
            $0.startKey == calendarDocument?.currentWeekKey
        }?.id
        let weekDestinations = lists.filter     /* Week destinations */
        {
            !$0.isArchived
        } .map
        {
            CardMoveDestination(collectionID: nil, listID: $0.id, title: $0.title, group: "Week")
        }

        let calendarDestinations =                      /* Calendar destinations */
            (calendarDocument?.weeks ?? []).filter
        {
            $0.id != currentID
        } .flatMap
        {
            week in
            week.collection.lists.filter
            {
                !$0.isArchived
            } .map
            {
                CardMoveDestination(
                    collectionID: week.id, listID: $0.id, title: "\(week.rangeTitle) / \($0.title)", group:
                        "Calendar",
                    columnTitle: $0.title)
            }
        }

        let libraryDestinations = collections.filter(\.isActive).flatMap        /* Library destinations */
        {
            collection in
            collection.lists.filter
            {
                !$0.isArchived
            } .map
            {
                CardMoveDestination(
                    collectionID: collection.id, listID: $0.id,
                    title: collection.kind == .list ? collection.title :
                        "\(collection.title) / \($0.title)",
                    group: "Plans", columnTitle: $0.title)
            }
        }

        return CardMovementAccess(
            destinations: weekDestinations + calendarDestinations + libraryDestinations,
            move:
            {
                card, source, destination in
                movePlanningCardWithResult(card, source: source, destination: destination)
            },
            moveToDate:
            {
                card, source, date in
                guard var document = calendarDocument else
                {
                    return nil
                }

                var week   =                            /* Dated Week under consideration */
                    document.week(for: date) ?? DatedPlanningWeek.make(for: date, calendar: document.calendar)
                let listID = week.prepareDay(date)      /* Owner-local List identifier    */

                guard let list = week.collection.lists.first(where:
                    {
                        $0.id == listID
                    }) else
                {
                    return nil
                }

                document.upsert(week)
                return movePlanningCardWithResult(
                    card, source: source,
                    destination: CardMoveDestination(
                        collectionID: week.id, listID: list.id, title:
                            "\(week.rangeTitle) / \(list.title)",
                        group: "Calendar"),
                    documentOverride: document)
            },
            moveSection:
            {
                heading, source, destination, shift in
                movePlanningSection(heading, source: source, destination: destination, shiftDates: shift)
            },
            moveSectionToDate:
            {
                heading, source, date, shift in
                guard var document = calendarDocument else
                {
                    return false
                }

                var week   =                            /* Dated Week under consideration */
                    document.week(for: date) ?? DatedPlanningWeek.make(for: date, calendar: document.calendar)
                let listID = week.prepareDay(date)      /* Owner-local List identifier    */

                document.upsert(week)
                return movePlanningSection(
                    heading, source: source,
                    destination: CardMoveDestination(
                        collectionID: week.id, listID: listID,
                        title: date.formatted(date: .abbreviated, time: .omitted), group: "Calendar"),
                    shiftDates: shift, documentOverride: document)
            })
    }


    ///
    /// @fcn        AppRootView.libraryTab
    /// @brief      Present library tab in AppRootView
    /// @details    Includes “Plans” in the rendered content
    ///
    /// @return     (some View) library tab view
    ///
    var libraryTab: some View           /* Library tab                                        */
    {                                   /* Personal collection directory and creation actions */
        AppNavigationSurface
        {
            BoardListsView(
                retainedWeekLists: lists + (calendarDocument?.weeks.flatMap
                    {
                        $0.collection.lists
                    }
                    ?? []),
                collections: $collections,
                newListRequest: newLibraryListRequest,
                templateLibraryRequest: templateLibraryRequest,
                toolbarCollectionRequest: $toolbarCollectionRequest,
                registerListNewNote: registerPersonalListNewNote,
                onOpenSaved: openSavedDestination,
                onLoadExampleWeek: loadExampleWeek,
                onUndoExampleWeek: undoExampleWeek,
                onLoadExampleMonth:
                {
                    confirmsExampleMonth = true
                },
                onRestoreUserData:
                {
                    confirmsRestoreUserData = true
                },
                hasUserDataBackup: (try? FullMonthExampleStore.live().hasUserData) ?? false,
                savedPersonalCardTarget: savedPersonalCardTarget,
                onClearSavedPersonalCardTarget:
                {
                    savedPersonalCardTarget = nil
                }
            )
        }
        .environment(\.appReturnResetRequest, libraryReturnResetRequest)
        .tabItem
        {
            Label("Plans", systemImage: "books.vertical")
        }
        .tag(AppDestination.lists)
        .toolbar(.hidden, for: .tabBar)
    }


    ///
    /// @fcn        AppRootView.bottomNavigationBar
    /// @brief      Build the custom destination bar and central New control
    /// @details    Honors navigation-label preferences and remains anchored at the screen bottom
    ///             while the keyboard overlays it. The decorative background extends through the
    ///             bottom safe area using an explicit device allowance, even if a sheet transition
    ///             temporarily reports zero inherited inset. The preset top gap lets New overlap
    ///             the surface without moving the controls. New creates Cards from Today, Week and
    ///             Activity, or a List from Plans; a long press offers explicit Note, Card, List,
    ///             and Board creation and a device text size reset when enlarged
    ///
    /// @return     (some View) paper-backed navigation controls
    ///
    /// @post       Button and gesture callbacks update navigation and creation-request state
    ///
    var bottomNavigationBar: some View          /* Bottom navigation bar                  */
    {                                           /* Shared tab and quick-creation controls */
        let layout    = bottomToolbarLayout             /* Resolved layout configuration      */
        let isCompact = layout.horizontalLabels         /* Landscape-height navigation layout */

        return ZStack(alignment: isCompact ? .center : .top)
        {
            HStack(spacing: layout.rowSpacing)
            {
                tabButton(.today, title: "Today", systemImage: "sun.max.fill")
                tabButton(.board, title: "Week", systemImage: "rectangle.3.group.fill")

                Color.clear
                .frame(maxWidth: .infinity, minHeight: layout.tabMinimumHeight)
                .accessibilityHidden(true)

                tabButton(.lists, title: "Plans", systemImage: "books.vertical.fill")
                tabButton(.saved, title: "Activity", systemImage: "clock.arrow.circlepath")
            }

            .padding(.horizontal, layout.horizontalPadding)
            .padding(.top, layout.topPadding)
            .padding(.bottom, layout.bottomPadding)
            .frame(maxWidth: .infinity)
            .offset(y: layout.tabsOffset)

            let newLayout =                                             /* New layout                               */
            isCompact                                                   /* Adaptive arrangement of creation actions */
            ? AnyLayout(HStackLayout(spacing: layout.newLabelSpacing))
            : AnyLayout(VStackLayout(spacing: layout.newLabelSpacing))

            newLayout
            {
                Button
                {
                    if selectedDestination == .today
                    {
                        quickCreateRequest += 1
                    }
                    else if selectedDestination == .lists
                    {
                        newLibraryListRequest += 1
                    }
                    else
                    {
                        openToolbarItem(.card)
                    }
                }
                label:
                {
                    Image(systemName: "rectangle.stack.badge.plus")
                    .font(.system(size: layout.newIconSize, weight: .medium))
                    .foregroundStyle(.white)
                    .rotationEffect(.degrees(-7))
                    .frame(width: layout.newButtonSize, height: layout.newButtonSize)
                    .background(Color.accentColor, in: Circle())
                    .shadow(color: Color.black.opacity(0.22), radius: 8, x: 2, y: 4)
                    .contentShape(Circle())
                }

                .buttonStyle(.plain)
                .contextMenu
                {
                    if ComfortMode.readingSize(deviceReadingSize, enabled: comfortMode,
                                               choice: readingChoice) > deviceReadingSize {
                        Button("Use Device Text Size", systemImage: "textformat.size") {
                            let previousDisplay = DisplaySettingsSnapshot()
                            readingChoice = 1
                            previousDisplay.announceChanges(device: deviceReadingSize)
                        }
                        Divider()
                    }
                    Button("New Note", systemImage: "note.text")
                    {
                        openToolbarItem(.note)
                    }

                    Button("New Card", systemImage: "rectangle.stack")
                    {
                        openToolbarItem(.card)
                    }

                    Divider()
                    Button("New List", systemImage: "list.bullet.rectangle")
                    {
                        openToolbarCollection(.list)
                    }

                    Button("New Board", systemImage: "rectangle.split.3x1")
                    {
                        openToolbarCollection(.board)
                    }
                }
                .accessibilityLabel(selectedDestination == .lists ? "Create a new List" :
                    "Create a new Card"
                )
                .accessibilityHint(
                    """
                    Tap for contextual creation. Touch and hold for New Note, Card, List, or Board
                    """
                )
                .accessibilityIdentifier("toolbar.new")

                if comfortMode || PlanPreferencesStore.load().showsNavigationLabels
                {
                    Text("New")
                    .font(.system(layout.labelStyle))
                    .foregroundStyle(.white.opacity(0.92))
                }
            }

            .offset(y: layout.newOffset)
            .zIndex(2)
        }

        .frame(maxWidth: .infinity)
        .frame(height: bottomNavigationHeight, alignment: isCompact ? .center : .top)
        .background(alignment: .bottom)
        {
            BottomToolbarBackground(
                topInset: layout.backgroundTopInset,
                bottomInset: max(bottomNavigationSafeInset, layout.safeAreaAllowance)
            )
        }

        .shadow(color: Color.black.opacity(0.16), radius: 8, x: 0, y: -4)
    }
}


///
/// Defers construction of a large navigation surface to its own SwiftUI body evaluation
///
/// @section    Purpose
///     Store a small closure in the parent instead of copying every tab's full view value through
///     the root builder. This limits simultaneous debug-build stack allocations on physical devices
///
struct AppNavigationSurface<Content: View>: View
{
    private let content: () -> Content          /* Content being processed */


    ///
    /// @fcn        AppNavigationSurface.init(content:)
    /// @brief      Retain the surface builder without evaluating it in the parent navigation stack
    /// @details    Sets `content` during construction
    ///
    /// @param[in]  content  Builder evaluated by this surface's body
    ///
    /// @return     (AppNavigationSurface) Small, stable view boundary with no navigation or
    ///             persistence state of its own
    ///
    init(@ViewBuilder content: @escaping () -> Content)
    {
        self.content = content
    }


    ///
    /// @fcn        AppNavigationSurface.body
    /// @brief      Build the destination after SwiftUI crosses the parent view boundary
    /// @details    Returns `content()`
    ///
    /// @return     (some View) Original content, preserving its bindings, environment and view
    ///             identity
    ///
    var body: some View         /* App Navigation Surface layout */
    {
        content()
    }
}


/// @section Purpose
///     Capture legacy checklist-count defaults once across workspace content and templates
extension AppRootView
{
    ///
    /// @fcn        AppRootView.captureChecklistCountCreationDefaults
    /// @brief      Persist initial count choices across workspace content and templates within one
    ///             recovery transaction
    /// @details    Requires `lists == sourceLists, calendarDocument == sourceCalendar, collections
    ///             == sourceCollections` before continuing
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Template loading or transactional persistence fails
    ///
    @MainActor
    private func captureChecklistCountCreationDefaults() async throws
    {
        let sourceLists = lists
        let sourceCalendar = calendarDocument
        let sourceCollections = collections
        let prepared = try await Task.detached(priority: .userInitiated)
        {
            let app = PlanPreferencesStore.load().showsChecklistCompletedCount ?? true
            let capturedLists = ChecklistCountCreationDefaults.lists(sourceLists, parent: app)
            var capturedCalendar = sourceCalendar
            if var document = capturedCalendar
            {
                for index in document.weeks.indices
                {
                    document.weeks[index].collection.lists = ChecklistCountCreationDefaults.lists(
                        document.weeks[index].collection.lists, parent: app)
                }
                capturedCalendar = document
            }
            let capturedCollections = sourceCollections.map { original -> PersonalCollection in
                var owner = original
                owner.lists = ChecklistCountCreationDefaults.lists(owner.lists, parent: app)
                return owner
            }
            let templateBaseline = try PlanningRoutineStore.load()
            var templates = templateBaseline
            for index in templates.templates.indices
            {
                templates.templates[index].collection.lists = ChecklistCountCreationDefaults.lists(
                    templates.templates[index].collection.lists, parent: app)
            }
            return (capturedLists, capturedCalendar, capturedCollections, templateBaseline, templates)
        }.value
        let (capturedLists, capturedCalendar, capturedCollections, templateBaseline, templates) = prepared
        guard lists == sourceLists, calendarDocument == sourceCalendar, collections == sourceCollections else
        { throw CocoaError(.userCancelled) }
        guard capturedLists != lists || capturedCalendar != calendarDocument
            || capturedCollections != collections || templates != templateBaseline else { return }
        try DailyReviewTransaction.perform(additionalKeys: [PlanningRoutineStore.key])
        {
            if let document = capturedCalendar, document != calendarDocument { try PlanningCalendarStore.save(document) }
            if capturedLists != lists { try KanbanBoardPersistence.saveListsChecked(capturedLists) }
            if capturedCollections != collections { try PersonalCollectionStore.saveChecked(capturedCollections) }
            if templates != templateBaseline { try PlanningRoutineStore.save(templates, baseline: templateBaseline) }
        }
        lists = capturedLists
        calendarDocument = capturedCalendar
        collections = capturedCollections
    }
}


/// @section Purpose
///     Coordinate setup progress with checked preferences and an optional template default
private extension AppRootView
{
    ///
    /// @fcn        AppRootView.saveFirstRunProgress(_:)
    /// @brief      Persist setup navigation before publishing the next visible step
    /// @details    Uses `FirstRunSetup.save`
    ///
    /// @param[in]  progress  Progress (FirstRunSetup.Progress)
    ///
    /// @return     (Bool) True after the setup record encodes and saves; false retains the current
    ///             step
    ///
    func saveFirstRunProgress(_ progress: FirstRunSetup.Progress) -> Bool
    {
        do
        {
            try FirstRunSetup.save(progress)
            firstRunProgress = progress
            return true
        }
        catch { return false }
    }


    ///
    /// @fcn        AppRootView.saveFirstRunPreferences(_:_:)
    /// @brief      Save Week boundaries and chronological preferences without requiring a profile
    /// @details    Uses `PlanPreferencesStore.load` and `LocalProfileStore.commit`
    ///
    /// @param[in]  weekday         Weekday (Int)
    /// @param[in]  keepsTimeOrder  Keeps time order (Bool)
    ///
    /// @return     (Bool) True after the existing checked Week-boundary operation accepts the
    ///             change
    ///
    func saveFirstRunPreferences(_ weekday: Int, _ keepsTimeOrder: Bool) -> Bool
    {
        var preferences = PlanPreferencesStore.load()
        preferences.keepsDayListsInTimeOrder = keepsTimeOrder
        var updated = profile
        updated?.preferences = preferences
        guard LocalProfileStore.commit(updated, preferences: preferences, finish: {
            setPlanningFirstWeekday(weekday)
        }) else { return false }
        profile = updated
        return true
    }


    ///
    /// @fcn        AppRootView.saveFirstRunRoutineDraft(_:)
    /// @brief      Retain or discard the routine draft while preserving other setup choices
    /// @details    Requires a value from `firstRunProgress` before continuing
    ///
    /// @param[in]  draft  Draft (GuidedRoutineDraft?)
    ///
    /// @return     (Bool) True after the latest setup state accepts the requested draft change
    ///
    func saveFirstRunRoutineDraft(_ draft: GuidedRoutineDraft?) -> Bool
    {
        guard var progress = firstRunProgress else { return false }
        progress.routineDraft = draft
        return saveFirstRunProgress(progress)
    }


    ///
    /// @fcn        AppRootView.saveFirstRunRoutine(_:)
    /// @brief      Record a saved personal template and propose a future-Week default until setup
    ///             completes
    /// @details    Sets `progress`, `template` and `progress.routineDraft` before returning
    ///
    /// @param[in]  draft  Draft (GuidedRoutineDraft)
    ///
    /// @return     (Bool) True after the saved-routine outcome is retained in current setup state
    ///
    func saveFirstRunRoutine(_ draft: GuidedRoutineDraft) -> Bool
    {
        guard var progress = firstRunProgress, let template = draft.publishedTemplate
        else { return false }
        progress.routineDraft = draft
        progress.savedTemplateID = template.id
        progress.savedTemplateName = template.name
        progress.defaultTemplateID = template.id
        progress.useAsDefault = template.kind == .week
        return saveFirstRunProgress(progress)
    }


    ///
    /// @fcn        AppRootView.skipFirstRunSetup
    /// @brief      Open the Week without creating a profile, applying a template, or clearing plans
    /// @details    Requires a value from `firstRunProgress` before continuing
    ///
    /// @return     (Bool) True after setup completion saves; false keeps setup open for retry
    ///
    func skipFirstRunSetup() -> Bool
    {
        guard let progress = firstRunProgress else { return true }
        do
        {
            try FirstRunSetup.skip(progress)
            selectedDestination = .board
            firstRunProgress = nil
            return true
        }
        catch { return false }
    }


    ///
    /// @fcn        AppRootView.finishFirstRunSetup
    /// @brief      Finish personalization and open Today without replacing or deleting any user
    ///             content
    /// @details    Requires a value from `firstRunProgress` before continuing
    ///
    /// @return     (Bool) True after the completion marker and optional explicit default routine
    ///             are saved
    ///
    func finishFirstRunSetup() -> Bool
    {
        guard let progress = firstRunProgress else { return true }
        do
        {
            try FirstRunSetup.finish(progress)
            withAnimation(.easeInOut(duration: reduceLaunchMotion ? 0.2 : 0.65))
            {
                selectedDestination = .today
                firstRunProgress = nil
            }
            return true
        }
        catch { return false }
    }
}
