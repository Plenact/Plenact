// -------------------------------------------------------------------------------------------------
// @file       PlanSettingsPages.swift
// @brief      Focused Plan Settings destinations sharing one parent-owned preference draft
// @details    Keeps ordinary preference pages short without constraining accessibility scrolling.
//             Studio, reminders, templates and shortcuts retain independent editing transactions
//
// -------------------------------------------------------------------------------------------------
import SwiftUI


///
/// Display and accessibility values edited together in Settings
///
/// @section    Purpose
///     Restore just the saved display choices while retaining other profile and planning edits
///
struct DisplaySettingsSnapshot: Equatable
{
    let comfort: Bool
    let readingChoice: Int
    let reducedContent: Bool
    let largeControls: Bool
    let scrollingTitles: Bool
    let starStyle: ImportanceStarStyle

    ///
    /// @fcn        DisplaySettingsSnapshot.init(defaults:)
    /// @brief      Read the six display choices from the committed settings
    /// @details    Exclude identity, routine and other settings from the comparison
    ///
    /// @param[in]  defaults  Local preference store
    ///
    /// @return     (DisplaySettingsSnapshot) Display values at the time of capture
    ///
    init(defaults: UserDefaults = .standard)
    {
        let preferences = PlanPreferencesStore.load(from: defaults)
        comfort = defaults.bool(forKey: ComfortMode.key)
        readingChoice = defaults.integer(forKey: ComfortMode.sizeKey)
        reducedContent = preferences.usesReducedContent
        largeControls = preferences.usesLargeControls
        scrollingTitles = preferences.scrollsOverflowingTitles
        starStyle = preferences.importanceStarStyle
    }


    ///
    /// @fcn        DisplaySettingsSnapshot.restore(replacing:profileID:defaults:)
    /// @brief      Restore the preceding display choices through the checked profile save
    /// @details    Reject a changed profile or newer display edits and merge into current preferences
    ///
    /// @param[in]  saved      Expected display values following the original save
    /// @param[in]  profileID  Owner of the saved change, if any
    /// @param[in]  defaults   Local preference store
    ///
    /// @return     (Bool) Whether the previous display settings were restored
    ///
    func restore(replacing saved: Self, profileID: UUID?, defaults: UserDefaults = .standard) -> Bool
    {
        var profile = LocalProfileStore.load(from: defaults)
        guard profile?.id == profileID, saved != self, Self(defaults: defaults) == saved else { return false }
        var preferences = PlanPreferencesStore.load(from: defaults)
        preferences.usesReducedContent = reducedContent
        preferences.usesLargeControls = largeControls
        preferences.scrollsOverflowingTitles = scrollingTitles
        preferences.importanceStarStyle = starStyle
        profile?.preferences = preferences
        return LocalProfileStore.commit(profile, preferences: preferences, flags: [ComfortMode.key: comfort],
                                        readingChoice: readingChoice, to: defaults)
    }


    ///
    /// @fcn        DisplaySettingsSnapshot.announceChanges(device:)
    /// @brief      Offer a single Undo for a successful display edit
    /// @details    Explain the New menu shortcut and refresh the active profile after Undo
    ///
    /// @param[in]  device  System text size before Plenact scaling
    ///
    /// @return     (Void) No notification for an unchanged display
    ///
    @MainActor
    func announceChanges(device: DynamicTypeSize)
    {
        let saved = Self()
        guard saved != self else { return }
        let owner = LocalProfileStore.load()?.id
        let enlarged = ComfortMode.readingSize(device, enabled: saved.comfort, choice: saved.readingChoice) > device
        let hint = enlarged ? "Hold New and choose “Use Device Text Size”." :
            "If you enlarge text, hold New to reset it."
        TransferConfirmationPresenter.shared.show(message: hint, displaySettings: true) {
            guard self.restore(replacing: saved, profileID: owner) else { return false }
            NotificationCenter.default.post(name: .displaySettingsRestored, object: nil)
            return true
        }
    }
}


extension Notification.Name
{
    static let displaySettingsRestored = Notification.Name("Plenact.DisplaySettingsRestored")
}


///
/// Comfort Mode defaults and reading size
///
/// @section    Purpose
///     Keep the local display choice independent of routine and identity data
///
enum ComfortMode
{
    static let key = "Plenact.ComfortMode.v1"
    static let sizeKey = "Plenact.ReadingSize.v1"
    // Zero follows the mode default. One follows the device even in Comfort Mode.
    static let sizes: [DynamicTypeSize] = [.xSmall, .small, .medium, .large, .xLarge, .xxLarge,
                                         .xxxLarge, .accessibility1, .accessibility2,
                                         .accessibility3, .accessibility4, .accessibility5]
    static let names = ["Extra Small", "Small", "Medium", "Large", "X Large", "XX Large",
                        "XXX Large", "Accessibility 1", "Accessibility 2", "Accessibility 3",
                        "Accessibility 4", "Accessibility 5"]

    ///
    /// @fcn        ComfortMode.selection(name:isNew:draft:defaults:)
    /// @brief      Resolve the current display choice for an Account draft
    /// @details    Explicit changes take priority over the first-save development shortcut
    ///
    /// @param[in]  name      Profile display name
    /// @param[in]  isNew     Whether this is a new profile
    /// @param[in]  draft     Unsaved switch value, if edited
    /// @param[in]  defaults  Local settings store
    ///
    /// @return     (Bool) Whether Comfort Mode should be enabled
    ///
    static func selection(name: String, isNew: Bool, draft: Bool?, defaults: UserDefaults = .standard) -> Bool
    {
        if let draft { return draft }
        #if DEBUG
        if isNew {
            let normalized = name.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
            if normalized == "alan" || normalized == "alan kowaleski" { return true }
        }
        #endif
        return defaults.bool(forKey: key)
    }


    ///
    /// @fcn        ComfortMode.readingSize(_:enabled:choice:)
    /// @brief      Set a minimum reading size while preserving larger accessibility sizes
    /// @details    Use the mode default until a manual size is selected
    ///
    /// @param[in]  size     Incoming Dynamic Type size
    /// @param[in]  enabled  Saved Comfort Mode choice
    /// @param[in]  choice   Stored reading size selection
    ///
    /// @return     (DynamicTypeSize) Preferred text size for scalable content
    ///
    static func readingSize(_ size: DynamicTypeSize, enabled: Bool, choice: Int = 0) -> DynamicTypeSize
    {
        if choice == 1 { return size }
        if (2..<(sizes.count + 2)).contains(choice) { return max(size, sizes[choice - 2]) }
        return enabled ? max(size, .xxLarge) : size
    }
}


/// @section Purpose
///     Preserve the device text size for live previews before applying Plenact preferences
extension EnvironmentValues
{
    @Entry var deviceReadingSize: DynamicTypeSize = .large
}


///
/// Stepped reading size with a live sample
///
/// @section    Purpose
///     Preview changes without resizing the slider during an edit
///
private struct ReadingSizeSlider: View
{
    @Environment(\.deviceReadingSize) private var device
    let enabled: Bool
    @Binding var choice: Int

    ///
    /// @fcn        ReadingSizeSlider.body
    /// @brief      Offer the device size and every larger Dynamic Type step
    /// @details    Announce the selected text size and show the pending size in a sample
    ///
    /// @return     (some View) Labeled slider and preview
    ///
    var body: some View
    {
        let size = ComfortMode.readingSize(device, enabled: enabled, choice: choice)
        let start = ComfortMode.sizes.firstIndex(of: device) ?? 3
        let end = ComfortMode.sizes.count - 1
        let index = ComfortMode.sizes.firstIndex(of: size) ?? start
        let name = index == start ? "Device default" : ComfortMode.names[index]
        VStack(alignment: .leading, spacing: 12) {
            Text(name).font(.subheadline).foregroundStyle(.secondary)
            if start < end {
                Slider(value: Binding(
                    get: { Double(index) },
                    set: { value in choice = Int(value) == start ? 1 : Int(value) + 2 }
                ), in: Double(start)...Double(end), step: 1) {
                    Text("Text size")
                } minimumValueLabel: {
                    Text("A").font(.system(size: 14)).accessibilityHidden(true)
                } maximumValueLabel: {
                    Text("A").font(.system(size: 26)).accessibilityHidden(true)
                }
                .accessibilityValue(Text(name))
                .accessibilityIdentifier("settings.textSize")
            } else {
                Text("Your device is already at its largest text size.").font(.footnote)
            }
            Text("Walk the dog when I get home")
                .font(.body)
                .dynamicTypeSize(size)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("Text preview, Walk the dog when I get home")
        }
    }
}


///
/// Identifies the compact directory and its focused preference pages
///
/// @section    Purpose
///     Keep visible navigation names, order and accessibility identifiers consistent
///
enum PlanSettingsPage: String, CaseIterable, Identifiable
{
    case appearance, focus, planning, review, navigation, display, maps, data, focusFilters

    ///
    /// @fcn        PlanSettingsPage.menuPages
    /// @brief      Resolve menu pages for PlanSettingsPage
    /// @details    Returns `PlanSettingsGroup.allCases.flatMap(\.pages)`
    ///
    /// @return     ([Self]) menu pages
    ///
    static var menuPages: [Self] { PlanSettingsGroup.allCases.flatMap(\.pages) }

    ///
    /// @fcn        PlanSettingsPage.id
    /// @brief      Identify PlanSettingsPage values
    /// @details    Returns `rawValue`
    ///
    /// @return     (String) id
    ///
    var id: String      /* Record or view identity */
    {
        rawValue
    }

    ///
    /// @fcn        PlanSettingsPage.title
    /// @brief      Resolve title for PlanSettingsPage
    /// @details    Maps each case to its title, including `appearance`, `focus` and `planning`
    ///
    /// @return     (String) title
    ///
    var title: String           /* User-facing title */
    {
        switch self
        {
        case .appearance: "Appearance & Studio"
        case .focus: "Today’s Focus"
        case .planning: "Planning"
        case .review: "Reminders & Alarms"
        case .navigation: "Navigation & Shortcuts"
        case .display: "Display & Accessibility"
        case .maps: "Maps"
        case .data: "Your Data"
        case .focusFilters: "Included Items"
        }
    }

    ///
    /// @fcn        PlanSettingsPage.symbol
    /// @brief      Resolve symbol for PlanSettingsPage
    /// @details    Maps each case to its symbol, including `appearance`, `focus` and `planning`
    ///
    /// @return     (String) symbol
    ///
    var symbol: String          /* Selected symbol name */
    {
        switch self
        {
        case .appearance: "paintpalette"
        case .focus, .focusFilters: "line.3.horizontal.decrease.circle"
        case .planning: "calendar"
        case .review: "bell"
        case .navigation: "square.grid.3x2"
        case .display: "textformat.size"
        case .maps: "map"
        case .data: "externaldrive"
        }
    }
}


///
/// One grouping policy keeps every settings directory consistent and complete.
///
/// @section    Purpose
///     Organize related planning preferences
///
enum PlanSettingsGroup: String, CaseIterable, Identifiable
{
    case planning, appearance, navigation, information

    ///
    /// @fcn        PlanSettingsGroup.id
    /// @brief      Identify PlanSettingsGroup values
    /// @details    Returns `rawValue`
    ///
    /// @return     (String) id
    ///
    var id: String { rawValue }

    ///
    /// @fcn        PlanSettingsGroup.title
    /// @brief      Resolve title for PlanSettingsGroup
    /// @details    Maps each case to its title, including `planning`, `appearance` and `navigation`
    ///
    /// @return     (String) title
    ///
    var title: String
    {
        switch self
        {
        case .planning: "Planning & rhythm"
        case .appearance: "Appearance & accessibility"
        case .navigation: "Navigation & tools"
        case .information: "Data & account"
        }
    }

    ///
    /// @fcn        PlanSettingsGroup.pages
    /// @brief      Resolve pages for PlanSettingsGroup
    /// @details    Maps each case to its pages, including `planning`, `appearance` and `navigation`
    ///
    /// @return     ([PlanSettingsPage]) pages
    ///
    var pages: [PlanSettingsPage]
    {
        switch self
        {
        case .planning: [.focus, .planning, .review]
        case .appearance: [.appearance, .display]
        case .navigation: [.navigation, .maps]
        case .information: [.data]
        }
    }
}


///
/// Matches a sheet-backed settings editor to the directory's disclosure rows
///
/// @section    Purpose
///     Preserve the reminder editor's existing independent Save and Cancel controls
///
struct PlanSettingsMenuRow: View
{
    let page: PlanSettingsPage          /* Current settings destination */

    ///
    /// @fcn        PlanSettingsMenuRow.body
    /// @brief      Build the plan settings menu row interface
    /// @details    Composes `HStack`, `Label` and `Text` for PlanSettingsMenuRow
    ///
    /// @return     (some View) plan settings menu row content
    ///
    var body: some View         /* Plan Settings Menu layout */
    {
        HStack
        {
            Label
            {
                Text(page.title)
            }
            icon:
            {
                Image(systemName: page.symbol).foregroundStyle(.tint)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("settings.page." + page.rawValue)
    }
}


///
/// Renders a single preference module without owning or saving another draft
///
/// @section    Purpose
///     Back retains the parent draft; Save publishes it once and closes the settings flow
///
struct PlanSettingsModulePage: View
{
    let page: PlanSettingsPage                                  /* Current settings destination */
    @Binding var preferences: LocalProfilePreferences           /* Planning and display choices */
    @Binding var firstWeekday: Int                              /* Calendar week boundary       */
    var completedSectionPreference: Binding<Bool> = .constant(true)
    var moveConfirmation: Binding<Bool> = .constant(true)
    var readingChoice: Binding<Int> = .constant(0)
    var comfortMode: Binding<Bool> = .constant(false)
    var expandSectionsPreference: Binding<Bool> = .constant(true)
    let lists: [KanbanList]                                     /* Ordered List records         */
    let onSave: ()      -> Void                                 /* Persist the edited value     */
    let onStudio: ()    -> Void                                 /* Studio callback              */
    let onTemplates: () -> Void                                 /* Templates callback           */
    let onShortcuts: () -> Void                                 /* Shortcuts callback           */
    var showsSaveButton = true
    @State private var showsDefaultCardLayout = false           /* Layout editor visibility     */

    ///
    /// @fcn        PlanSettingsModulePage.body
    /// @brief      Build the plan settings module page interface
    /// @details    Includes “Save” in the rendered content
    ///
    /// @return     (some View) plan settings module page content
    ///
    var body: some View         /* Focused preference controls */
    {
        Form
        {
            content
        }
        .modifier(StudioFormWallpaper(destination: .settings))
        .navigationTitle(page.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showsDefaultCardLayout)
        {
            CardLayoutEditor(layout: NewCardLayoutStore.load() ?? CardSectionLayout(), title:
                "Default Card Layout"
            )
            {
                NewCardLayoutStore.save($0)
            }
        }
        .toolbar
        {
            if showsSaveButton && page != .data
            {
                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Save", action: onSave)
                        .accessibilityIdentifier("settings.saveDraft")
                }
            }
        }
    }


    ///
    /// @fcn        PlanSettingsModulePage.content
    /// @brief      Bind each existing preference to its focused destination
    /// @details    Includes “Plenact Studio”, “Default Card Layout” and “Expand sections when
    ///             adding content” in the rendered content
    ///
    /// @return     (some View) Controls editing only the parent-owned draft, or opening an
    ///             independent editor
    ///
    @ViewBuilder
    private var content: some View      /* Content being processed */
    {
        switch page
        {
        case .appearance:
            Section
            {
                Button("Plenact Studio", systemImage: "paintpalette", action: onStudio)
            }
            footer:
            {
                Text(
                    """
                    Wallpapers, item surfaces, coordinated colors, and saved looks. Studio has its \
                    own Save and Cancel
                    """
                )
            }
            TodayReturnSettings()
            ActivityPreviewSettings()
            NewCardColorDefaultsSection(headers: $preferences.randomizesNewCardHeaders,
                backgrounds: $preferences.randomizesNewCardBackgrounds)
            Section
            {
                NavigationLink("Inactive & Completed Cards") { InactiveCardStyleSettings() }
                NavigationLink("Day Add Button") { DayAddButtonSettings() }
                Button("Default Card Layout", systemImage: "rectangle.3.group")
                {
                    showsDefaultCardLayout = true
                }
            }
            footer:
            {
                Text(
                    """
                    Choose which sections new Cards show and in what order. Save applies this \
                    default on this device
                    """
                )
            }

            Section
            {
                Toggle("Expand sections when adding content", isOn: expandSectionsPreference)
                    .accessibilityIdentifier("settings.cards.expandSectionsOnAdd")
            }
            header: { Text("Cards & Notes") }
            footer:
            {
                Text("Show newly added content in collapsed sections. Sections hidden in Layout keep their setting")
            }

            Section
            {
                Toggle("Hide empty sections on completed cards", isOn: completedSectionPreference)
                    .accessibilityIdentifier("settings.completedCards.hideEmptySections")
            }
            header:
            {
                Text("Completed Cards")
            }
            footer:
            {
                Text(
                    "Empty sections return when you uncheck a card. Your content and layout are kept"
                )
            }

        case .focus:
            focusLayout
            Section
            {
                NavigationLink(value: PlanSettingsPage.focusFilters)
                {
                    Label("Included items", systemImage: "line.3.horizontal.decrease")
                }
            }
            Section
            {
                Picker("Default Today list", selection: $preferences.defaultListID)
                {
                    Text("Choose each day").tag(nil as Int?)
                    ForEach(lists)
                    {
                        Text($0.title).tag(Optional($0.id))
                    }
                }
            }
            footer:
            {
                Text("The fallback List for Today when no date-specific choice exists")
            }

        case .focusFilters:
            Section
            {
                Toggle("Up Next", isOn: $preferences.todayFocusIncludesUpNext)
                Toggle("Cards marked important", isOn: $preferences.todayFocusIncludesImportant)
                Toggle("Cards bookmarked", isOn: $preferences.todayFocusIncludesBookmarked)
            }
            header:
            {
                Text("Include matching items")
            }
            footer:
            {
                Text(
                    """
                    An item can match any enabled filter. Up Next includes current or upcoming \
                    schedules and skips ended time slots. Important and bookmarked items can be \
                    unscheduled. With no filters enabled, all today’s items are eligible
                    """
                )
            }
            Section
            {
                Toggle("Hide completed items", isOn: $preferences.todayFocusHidesCompleted)
            }
            footer:
            {
                Text("Progress always counts the whole day, even when completed items are hidden")
            }

        case .planning:
            Section { PersonalReflectionSettingsLink() }
            Section
            {
                Picker("Week starts on", selection: $firstWeekday)
                {
                    Text("Sunday").tag(1)
                    Text("Monday").tag(2)
                }
                Toggle("Show due dates on new cards", isOn: $preferences.showsDueDatesOnNewCards)
            }
            footer:
            {
                Text(
                    """
                    Existing plans keep their dates. Due date visibility is a default for new \
                    Cards and can be changed on each Card
                    """
                )
            }
            Section("Checklists")
            {
                Toggle("Show checklist completed count", isOn: Binding(
                    get: { preferences.showsChecklistCompletedCount ?? true },
                    set: { preferences.showsChecklistCompletedCount = $0 }))
                    .accessibilityIdentifier("settings.checklistCompletedCount")
                Text(
                    """
                    Initial setting for new Lists. Each List supplies the initial setting for new \
                    Cards and Notes, which supply it for new checklists. Existing items keep their \
                    saved choices
                    """
                )
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section
            {
                Button("Planning Templates", systemImage: "doc.on.doc", action: onTemplates)
            }
            footer:
            {
                Text(
                    """
                    Choose the default for new weeks or save a layout as a template. Templates \
                    have their own save controls
                    """
                )
            }

        case .navigation:
            Section
            {
                Button("My shortcuts", systemImage: "square.grid.3x2", action: onShortcuts)
            }
            footer:
            {
                Text(
                    """
                    Choose and reorder pinned shortcuts. Done in that editor saves them \
                    independently
                    """
                )
            }
            Section {
                Toggle("Confirm moves between Lists", isOn: moveConfirmation)
            } footer: {
                Text("Ask before dragging a Card or Note to another Day or Board List. Reordering within a List and using Move stay the same.")
            }
            Section("Navigation")
            {
                Toggle("Show navigation labels", isOn: $preferences.showsNavigationLabels)
                Toggle("Lower-left corner Back shortcut", isOn: $preferences.enablesLowerCornerBack)
                    .accessibilityHint(
                        """
                        Enable an invisible Back target above the bottom toolbar in supported views
                        """
                    )
            }

        case .display:
            Section {
                Toggle("Comfort Mode", isOn: Binding(get: { comfortMode.wrappedValue }, set: { enabled in
                    comfortMode.wrappedValue = enabled
                    readingChoice.wrappedValue = 0
                }))
                    .accessibilityIdentifier("settings.comfortMode")
            } footer: {
                Text("Enlarge controls and show navigation labels. Turning Comfort Mode on resets text to at least XX Large. Turning it off restores your device’s text size.")
            }
            Section("Text size") {
                ReadingSizeSlider(enabled: comfortMode.wrappedValue, choice: readingChoice)
            }
            Section("Reading & controls")
            {
                Toggle("Reduce supporting content", isOn: $preferences.usesReducedContent)
                Toggle("Use larger primary controls", isOn: $preferences.usesLargeControls)
                Toggle("Scroll overflowing titles and subtitles", isOn: $preferences.scrollsOverflowingTitles)
                    .accessibilityHint(
                        "Allow manual horizontal reading in detail and title-bar headers"
                    )
            }
            Section("Importance")
            {
                ImportanceStarStylePicker(selection: $preferences.importanceStarStyle)
            }

        case .maps:
            MapsAppSettingsSection(selection: $preferences.preferredMapsApp)

        case .data:
            Section
            {
                NavigationLink
                {
                    LocalDataExportView()
                }
                label:
                {
                    Label("Local backup", systemImage: "externaldrive")
                }
            }
            footer:
            {
                Text("Prepare backups, review portable packages, and access local recovery tools")
            }

        case .review:
            EmptyView()
        }
    }


    ///
    /// @fcn        PlanSettingsModulePage.focusLayout
    /// @brief      Keep layout and ordering controls separate from inclusion filters
    /// @details    Includes “Visible rows in Today’s Focus”, “Expand all rows” and “Keep Day Lists
    ///             in time order” in the rendered content
    ///
    /// @return     (some View) Existing count, ordering and grouping preferences with focused
    ///             guidance
    ///
    private var focusLayout: some View          /* Focus layout */
    {
        Section
        {
            Picker("Visible rows in Today’s Focus", selection: $preferences.todayFocusItemCount)
            {
                ForEach(1 ... 12, id: \.self)
                {
                    Text("\($0)").tag($0)
                }
                Text("Expand all rows").tag(0)
            }
            Toggle("Keep Day Lists in time order", isOn: $preferences.keepsDayListsInTimeOrder)
            Picker("Focus order", selection: Binding(get:
                {
                    preferences.keepsDayListsInTimeOrder ? .chronological : preferences.todayFocusOrder
                }, set:
                {
                    preferences.todayFocusOrder = $0
                }))
            {
                ForEach(TodayFocusOrder.allCases, id: \.self)
                {
                    Text($0.title).tag($0)
                }
            }
            .disabled(preferences.keepsDayListsInTimeOrder)
            Toggle("Group by Day list sections", isOn: $preferences.todayFocusGroupsBySection)
        }
        footer:
        {
            Text(
                """
                Rows set preview height; every match remains scrollable. Time ordering uses start, \
                then due times; untimed items keep their manually chosen positions. Day List \
                sections stay intact. Turn time ordering off to manually arrange timed Cards and \
                choose a separate Focus order. Section headings do not count as rows
                """
            )
        }
    }
}


///
/// Activity preview settings
///
/// @section    Purpose
///     Configure how many results appear before expanding Activity
///
private struct ActivityPreviewSettings: View
{
    @AppStorage(ActivityPreview.key) private var preview = ActivityPreview.five

    ///
    /// @fcn        ActivityPreviewSettings.body
    /// @brief      Build the activity preview settings interface
    /// @details    Includes “Activity” and “Items to preview” in the rendered content
    ///
    /// @return     (some View) activity preview settings content
    ///
    var body: some View
    {
        Section("Activity")
        {
            Picker("Items to preview", selection: $preview)
            {
                ForEach(ActivityPreview.allCases, id: \.self) { option in
                    Text(option.title).tag(option)
                }
            }
        }
    }
}

///
/// Today return settings
///
/// @section    Purpose
///     Configure the idle delay for returning from Pre or Post
///
private struct TodayReturnSettings: View
{
    @AppStorage(TodayReturnDelay.key) private var delay = TodayReturnDelay.initial

    ///
    /// @fcn        TodayReturnSettings.body
    /// @brief      Build the today return settings interface
    /// @details    Includes “Gently return to Today” in the rendered content
    ///
    /// @return     (some View) today return settings content
    ///
    var body: some View
    {
        Section
        {
            Picker("Gently return to Today", selection: $delay)
            {
                ForEach(TodayReturnDelay.allCases, id: \.self)
                { option in
                    Text(option == .off ? "Off" : "After \(option.rawValue) seconds").tag(option)
                }
            }
        }
        footer:
        {
            Text("When you open Pre or Post from Today, touch anywhere to stay. Automatic return pauses with VoiceOver or Reduce Motion.")
        }
    }
}

///
/// Independent display preference, saved immediately like other appearance editors
///
/// @section    Purpose
///     Choose the treatment of inactive Cards
///
struct InactiveCardStyleSettings: View
{
    @Environment(\.colorScheme) private var scheme
    @Environment(\.inactiveCardSelection) private var selection
    @Environment(\.quietPaperFold) private var fold
    @AppStorage(CompletedCardStyle.key) private var completionAppearance = ""
    @AppStorage(CompletedCardDisplay.styleKey) private var stylesCompleted = true
    @AppStorage(CompletedCardDisplay.hideCardsKey) private var hidesCompleted = false
    @AppStorage(CompletedCardDisplay.hideDaysKey) private var hidesCompletedDays = false

    ///
    /// @fcn        InactiveCardStyleSettings.body
    /// @brief      Build the inactive card style settings interface
    /// @details    Includes “Paper fold”, “Completed style” and “Hide Completed Cards?” in the
    ///             rendered content
    ///
    /// @return     (some View) inactive card style settings content
    ///
    var body: some View
    {
        Form
        {
            Section
            {
                ForEach(InactiveCardStyle.allCases) { style in
                    Button { selection.wrappedValue = style.rawValue }
                    label:
                    {
                        HStack
                        {
                            Text(style.title).foregroundStyle(.primary)
                            Spacer()
                            if selection.wrappedValue == style.rawValue { Image(systemName: "checkmark").foregroundStyle(.tint) }
                        }
                    }
                    .accessibilityValue(selection.wrappedValue == style.rawValue ? "Selected" : "")
                }
            }
            footer:
            {
                Text("Saved immediately for this profile on this device. Quiet paper also applies to My Week. Other styles respect template preferences.")
            }
            if selection.wrappedValue == InactiveCardStyle.quietPaper.rawValue {
                Section {
                    ForEach(PaperFold.allCases) { option in
                        Button {
                            fold.wrappedValue = option
                        } label: {
                            HStack(spacing: 14) {
                                RoundedRectangle(cornerRadius: 7)
                                    .fill(scheme == .dark ? Color(red: 0.19, green: 0.18, blue: 0.16)
                                                          : Color(red: 0.98, green: 0.96, blue: 0.92))
                                    .frame(width: 67, height: 44)
                                    .modifier(PaperCorner(fold: option))
                                    .shadow(color: .black.opacity(0.09), radius: 2, y: 1)
                                    .accessibilityHidden(true)
                                Text(option.title).foregroundStyle(.primary)
                                Spacer()
                                if fold.wrappedValue == option {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .accessibilityAddTraits(fold.wrappedValue == option ? .isSelected : [])
                    }
                } header: { Text("Paper fold") }
                footer: {
                    Text("Quiet paper hides the pause marker and planned dates in previews. Open the Card to see its schedule.")
                }
            }
            Section
            {
                Picker("Completed style", selection: Binding(
                    get: { CompletedCardStyle.preference(completionAppearance, legacyEnabled: stylesCompleted) },
                    set: { completionAppearance = $0.rawValue }
                )) {
                    ForEach(CompletedCardStyle.allCases) { style in Text(style.title).tag(style) }
                }
                Toggle("Hide Completed Cards?", isOn: $hidesCompleted)
            }
            header: { Text("Completed Cards") }
            footer: { Text("Compact styles tuck details behind a chevron. Hide Completed sets the default for new views. Use the eye in a Week, Board or List to show or hide completed Cards and Notes there. Your items and history are kept") }
            Section
            {
                Toggle("Hide completed day lists from their Week boards?", isOn: $hidesCompletedDays)
            }
            header: { Text("Week boards") }
            footer: { Text("Hide Day lists dated before today, regardless of their Cards’ completion status. Today and future Days stay visible; no lists or Cards are deleted") }
        }
        .navigationTitle("Inactive & Completed Cards")
        .navigationBarTitleDisplayMode(.inline)
        .modifier(StudioFormWallpaper(destination: .settings))
    }
}


///
/// Day add button settings
///
/// @section    Purpose
///     Configure how the Day creation control appears
///
struct DayAddButtonSettings: View
{
    @AppStorage(DayAddButtonStyle.key) private var selected = DayAddButtonStyle.raised.rawValue

    ///
    /// @fcn        DayAddButtonSettings.body
    /// @brief      Build the day add button settings interface
    /// @details    Includes “Day Add Button” in the rendered content
    ///
    /// @return     (some View) day add button settings content
    ///
    var body: some View
    {
        Form
        {
            Section
            {
                ForEach(DayAddButtonStyle.allCases) { style in
                    Button { selected = style.rawValue }
                    label:
                    {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(style.title).foregroundStyle(.primary)
                                Spacer()
                                if DayAddButtonStyle.resolved(selected) == style {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                            HStack(spacing: 20) {
                                DayAddButtonArtwork(style: style, isFloating: false)
                                DayAddButtonArtwork(style: style, isFloating: true)
                            }
                        }.padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(DayAddButtonStyle.resolved(selected) == style ? "Selected" : "")
                    .accessibilityHint("Use this style for the inline and floating Add button")
                }
            }
            footer: { Text("Saved immediately on this device. Raised teal is the default. Each preview shows the inline and floating appearance; all styles open the same new-item editor") }
        }
        .navigationTitle("Day Add Button")
        .navigationBarTitleDisplayMode(.inline)
        .modifier(StudioFormWallpaper(destination: .settings))
    }
}
