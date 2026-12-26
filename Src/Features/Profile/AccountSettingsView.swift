// -------------------------------------------------------------------------------------------------
// @file       AccountSettingsView.swift
// @brief      Local identity editing and standalone planning settings
// @details    Provides profile creation and removal, avatar selection and cropping, and accessible
//             color controls. Edits planning and display preferences including Today Focus,
//             new-Card colors, title reading, corner Back navigation, and importance-star
//             presentation through explicit settings drafts
//
// -------------------------------------------------------------------------------------------------
import ImageIO
import PhotosUI
import SwiftUI
import UIKit


// -------------------------------------- MARK: - Profile Avatar ------------------------------- //


///
/// Displays a discreet local profile identity or signed-out-style placeholder
///
/// @section    Purpose
///     Provide an obvious Account entry without exposing profile details on Today
///
struct ProfileAvatarView: View
{
    let profile:   LocalProfile?        /* Current local profile                                      */
    let size:      CGFloat              /* Stable avatar size                                         */
    var photoData: Data? = nil          /* In-memory photo override for the profile's stored filename */

    ///
    /// @fcn        ProfileAvatarView.body
    /// @brief      Build the local profile avatar
    /// @details    Shows an available local photo over the selected symbol or initials for an
    ///             existing profile
    ///
    /// @return     (some View) circular profile identity
    ///
    /// @pre        The optional profile and avatar size are configured
    /// @post       Rendering does not modify profile or photo data
    ///
    var body: some View         /* Profile Avatar layout         */
    {                           /* Circular local-profile avatar */
        ZStack
        {
            Circle()
            .fill(profile?.avatarColor.color ?? Color.secondary.opacity(0.16))

            if let profile
            {                                                           /* Available local profile */
                if let symbolName = profile.avatarIcon.symbolName
                {                                                       /* Chosen icon's SF Symbol */
                    Image(systemName: symbolName)
                    .font(.system(size: size * 0.4, weight: .semibold))
                    .foregroundStyle(profile.avatarForegroundColor.color)
                }
                else
                {
                    Text(profile.initials)
                    .font(.system(size: size * 0.36, weight: .semibold))
                    .foregroundStyle(profile.avatarForegroundColor.color)
                }
            }
            else
            {
                Image(systemName: "person.crop.circle")
                .font(.system(size: size * 0.58))
                .foregroundStyle(.secondary)
            }
        }

        .frame(width: size, height: size)
        .overlay
        {
            if let data = photoData
            ?? ProfileAvatarPhotoStore.load(profile?.avatarPhotoFileName),      /* Selected or saved avatar bytes */
            let image = UIImage(data: data)
            {                                   /* Decoded avatar photo           */
                Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(Circle())
            }
        }

        .accessibilityHidden(true)
    }
}


// -------------------------------------- MARK: - Account Settings ----------------------------- //


///
/// Presents local identity, planning, accessibility, privacy, and profile controls
///
/// @section    Purpose
///     Let the user create or personalize a local Plenact profile without online authentication
///
/// @note       Profile-only removal keeps the workspace. Erasing local data requires separate
///             confirmation.
///
struct AccountSettingsView: View
{
    ///
    /// Destination for AccountSettingsView
    ///
    /// @section    Purpose
    ///     Select the Account settings panel to present
    ///
    private enum Destination: Hashable { case settings, account }

    @Environment(\.verticalSizeClass) private var verticalSize
    @Environment(\.dynamicTypeSize) private var accountTextSize

    ///
    /// @fcn        AccountSettingsView.scrollDataWithProfile
    /// @brief      Check the scroll data with profile condition for AccountSettingsView
    /// @details    Evaluates `verticalSize == .compact || accountTextSize.isAccessibilitySize`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var scrollDataWithProfile: Bool {
        verticalSize == .compact || accountTextSize.isAccessibilitySize
    }
    @State private var dataDestination: AccountDataGrid.Destination?
    let isFirstRunProfile: Bool
    @FocusState private var profileNameFocused: Bool
    let profile:  LocalProfile?                 /* Existing local profile */
    let nativeLists: Binding<[KanbanList]>?
    let previewArchive: [KanbanList]
    let lists:    [KanbanList]                  /* Default-list choices   */
    let onSave:   (LocalProfile) -> Void        /* Profile save callback  */
    let onRemove: ()             -> Void        /* Profile removal        */

    @Environment(\.planningCalendarAccess) private var planningAccess           /* Planning access                 */
    @AppStorage(TodayListPins.key) private var listPinData = Data()             /* List pin data                   */
    @State private var showsShortcutEditor                 = false              /* Shortcut Editor visibility      */
    @State private var firstWeekday                        = 1                  /* Calendar week boundary          */
    @State private var didLoadWeekStart                    =                    /* Load Week Start completion flag */
        false
    @Environment(\.dismiss) private var dismiss                                 /* Sheet dismissal                 */

    @State private var profileID:                    UUID                               /* Draft profile ID                  */
    @State private var createdAt:                    Date                               /* Draft creation date               */
    @State private var displayName:                  String                             /* Draft display name                */
    @State private var email:                        String                             /* Draft local email                 */
    @State private var personalDirection: ProfilePersonalDirection
    @State private var customValues = ""
    @State private var savedPlaces: [SavedPlace]
    @State private var context:                      String                             /* Draft planning context            */
    @State private var avatarColor:                  ProfileAvatarColor                 /* Draft avatar color                */
    @State private var avatarIcon:                   ProfileAvatarIcon                  /* Draft avatar icon                 */
    @State private var avatarForegroundColor:        ProfileAvatarForegroundColor       /* Draft icon color                  */
    @State private var preferences: LocalProfilePreferences
    @State private var comfortDraft: Bool?

    ///
    /// @fcn        AccountSettingsView.comfortMode
    /// @brief      Share the pending Comfort Mode choice between settings and profile save
    /// @details    Follow the draft name until the user explicitly chooses a setting
    ///
    /// @return     (Binding<Bool>) the editable Comfort Mode value
    ///
    private var comfortMode: Binding<Bool>
    {
        Binding(get: {
            ComfortMode.selection(name: trimmedDisplayName, isNew: profile == nil, draft: comfortDraft)
        }, set: { comfortDraft = $0 })
    }

    @State private var hidesEmptyCompletedSections = CompletedCardSectionPolicy.isEnabled()
    @State private var confirmsListMoves = ListMoveConfirmation.isEnabled()
    @State private var strikeDraft: StrikeSettings?

    ///
    /// @fcn        AccountSettingsView.strikeOptions
    /// @brief      Follow the first-run profile name until the user changes Strike Plan
    /// @details    Keep the whiteboard draft pending until Account saves
    ///
    /// @return     (Binding<StrikeSettings>) Editable settings
    ///
    private var strikeOptions: Binding<StrikeSettings> {
        Binding(get: { StrikeSettings.selection(name: trimmedDisplayName, isNew: profile == nil, draft: strikeDraft) },
                set: { strikeDraft = $0 })
    }
    @Environment(\.deviceReadingSize) private var deviceReadingSize
    @State private var readingChoice = UserDefaults.standard.integer(forKey: ComfortMode.sizeKey)
    @State private var expandsSectionsOnAdd = CardContentExpansionPolicy.isEnabled()
    @State private var showsStudio = false
    @State private var showsTemplates = false
    @State private var showsReviewRhythmSettings              =                 /* Reminder editor visibility                  */
        false
    @State private var isChoosingAvatarIcon                   = false           /* Whether the nested avatar picker is visible */
    @State private var profileSheetDetent: PresentationDetent =                 /* Profile sheet detent                        */
    .large                                                                      /* Current profile-sheet height                */
    @State private var avatarPhotoData: Data?                                   /* Draft avatar photo bytes                    */
    @State private var profileSaveError:  String?                                 /* Profile persistence error text         */


    ///
    /// @fcn        AccountSettingsView.trimmedDisplayName
    /// @brief      Return the display-name draft without surrounding whitespace
    /// @details    Supplies profile validation and normalized saving
    ///
    /// @return     (String) normalized display name
    ///
    /// @pre        displayName contains the current draft
    /// @post       The draft remains unchanged
    ///
    private var trimmedDisplayName: String                              /* Trimmed display name */
    {                                                                   /* Normalized name      */
        displayName.trimmingCharacters(in: .whitespacesAndNewlines)
    }


    ///
    /// @fcn        AccountSettingsView.init(profile:lists:nativeLists:previewArchive:isFirstRunProfile:onSave:onRemove:)
    /// @brief      Initialize local profile drafts and callbacks
    /// @details    Seeds existing values or calm defaults for first profile creation
    ///
    /// @param[in]  profile            Existing local profile when editing, or nil when creating
    /// @param[in]  lists              Current Board lists available as a default
    /// @param[in]  nativeLists        Optional Week editing access for development
    /// @param[in]  previewArchive     Lists with reserved identifiers
    /// @param[in]  isFirstRunProfile  Is first run profile (Bool)
    /// @param[in]  onSave             Publish the profile only after storage verification
    /// @param[in]  onRemove           Callback removing only local profile data
    ///
    /// @return     (AccountSettingsView) configured local profile form
    ///
    /// @post       Draft state begins with the existing profile or local defaults
    ///
    init(
        profile:  LocalProfile?,
        lists:    [KanbanList],
        nativeLists: Binding<[KanbanList]>? = nil,
        previewArchive: [KanbanList] = [],
        isFirstRunProfile: Bool = false,
        onSave:   @escaping (LocalProfile) -> Void,
        onRemove: @escaping ()             -> Void
    )
    {
        let preferences = PlanPreferencesStore.load()           /* Initial settings */

        self.isFirstRunProfile = isFirstRunProfile
        self.profile = profile
        self.lists = lists
        self.nativeLists = nativeLists
        self.previewArchive = previewArchive
        self.onSave = onSave
        self.onRemove = onRemove

        _profileID = State(initialValue: profile?.id ?? UUID())
        _createdAt = State(initialValue: profile?.createdAt ?? .now)
        _displayName = State(initialValue: profile?.displayName ?? "")
        _email = State(initialValue: profile?.email ?? "")
        _context = State(initialValue: profile?.context ?? "")
        _personalDirection = State(initialValue: profile?.personalDirection ?? .init())
        _savedPlaces = State(initialValue: profile?.savedPlaces ?? [])
        _avatarColor = State(initialValue: profile?.avatarColor ?? .teal)
        _avatarIcon = State(initialValue: profile?.avatarIcon ?? .initials)
        _avatarForegroundColor = State(initialValue: profile?.avatarForegroundColor ?? .white)
        _avatarPhotoData = State(initialValue: ProfileAvatarPhotoStore.load(profile?.avatarPhotoFileName))

        var draft = preferences
        if !lists.contains(where: { $0.id == draft.defaultListID }) { draft.defaultListID = nil }
        _preferences = State(initialValue: draft)
    }


    ///
    /// @fcn        AccountSettingsView.saveProfile
    /// @brief      Save normalized local identity and personalization
    /// @details    Preserves profile identity and creation date across edits
    ///
    /// @return     (Void) invokes the save callback and dismisses the sheet
    ///
    /// @pre        The caller enables Save only when the normalized display name is non-empty
    /// @post       On successful photo persistence, the normalized profile is saved and the sheet
    ///             is dismissed; a photo write failure leaves the sheet open
    ///
    private func saveProfile()
    {
        let photoFileName: String?      /* Stored filename for the new avatar photo */

        do
        {
            if let avatarPhotoData
            {                                                                           /* Newly selected avatar-photo bytes */
                photoFileName = try ProfileAvatarPhotoStore.save(avatarPhotoData)
            }
            else
            {
                photoFileName = nil
            }
        }
        catch
        {
            profileSaveError = error.localizedDescription

            return
        }


        let draftedProfile = LocalProfile(      /* Completed profile */
            id: profileID,
            createdAt: createdAt,
            displayName: trimmedDisplayName,
            email: email.trimmingCharacters(in: .whitespacesAndNewlines),
            context: context.trimmingCharacters(in: .whitespacesAndNewlines),
            avatarColor: avatarColor,
            avatarIcon: avatarIcon,
            avatarForegroundColor: avatarForegroundColor,
            avatarPhotoFileName: photoFileName,
            preferences: preferences,
            personalDirection: personalDirection.normalized(adding: customValues),
            savedPlaces: savedPlaces
        )

        let updatedProfile = DevelopmentSavedPlaces.applying(to: draftedProfile, isNew: profile == nil)

        let previousDisplay = DisplaySettingsSnapshot()
        let flags = [CompletedCardSectionPolicy.key: hidesEmptyCompletedSections,
                     ListMoveConfirmation.key: confirmsListMoves,
                     ComfortMode.key: comfortMode.wrappedValue,
                     CardContentExpansionPolicy.key: expandsSectionsOnAdd]
        guard LocalProfileStore.commit(updatedProfile, preferences: updatedProfile.preferences, flags: flags, readingChoice: readingChoice,
            strike: strikeOptions.wrappedValue, finish: {
            !didLoadWeekStart || planningAccess?.setFirstWeekday(firstWeekday) != false
        }) else {
            if LocalProfileStore.load()?.avatarPhotoFileName != updatedProfile.avatarPhotoFileName {
                ProfileAvatarPhotoStore.remove(updatedProfile.avatarPhotoFileName)
            }
            profileSaveError = "Your changes couldn’t be saved. Please try again."
            return
        }
        onSave(updatedProfile)
        if !isFirstRunProfile { previousDisplay.announceChanges(device: deviceReadingSize) }
        if profile?.avatarPhotoFileName != updatedProfile.avatarPhotoFileName {
            ProfileAvatarPhotoStore.remove(profile?.avatarPhotoFileName)
        }
        dismiss()
    }


    ///
    /// @fcn        AccountSettingsView.contextFields
    /// @brief      Optional local-only fields shared by initial setup and later Account editing
    /// @details    Composes `Group`, `ProfilePlanningContextFields` and
    ///             `ProfilePersonalDirectionFields` for AccountSettingsView
    ///
    /// @return     (some View) context fields view
    ///
    private var contextFields: some View
    {
        Group
        {
            ProfilePlanningContextFields(context: $context)
            ProfilePersonalDirectionFields(direction: $personalDirection, customValues: $customValues)
        }
    }


    ///
    /// @fcn        AccountSettingsView.settingsDirectory
    /// @brief      A compact directory reuses the shared preference modules
    /// @details    Includes “Your Account”, “Settings” and “Save” in the rendered content
    ///
    /// @return     (some View) settings directory view
    ///
    private var settingsDirectory: some View
    {
        Form
        {
            ForEach(PlanSettingsGroup.allCases)
            {
                group in
                Section
                {
                    if group == .planning { StrikeSettingsLink(settings: strikeOptions) }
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
                    if group == .information, profile != nil, !isFirstRunProfile
                    {
                        NavigationLink(value: Destination.account)
                        {
                            Label("Your Account", systemImage: "person.crop.circle")
                        }
                        .accessibilityIdentifier("settings.page.account")
                    }
                }
                header: { Text(group.title) }
                footer:
                {
                    if group == .information
                    {
                        Text("Save applies your profile and settings changes. Studio, reminders, shortcuts, and templates save in their own editors")
                    }
                }
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar
        {
            ToolbarItem(placement: .confirmationAction)
            {
                Button("Save", action: saveProfile).disabled(trimmedDisplayName.isEmpty)
            }
        }
        .onAppear
        {
            guard !didLoadWeekStart else { return }
            firstWeekday = planningAccess?.document.firstWeekday ?? Calendar.current.firstWeekday
            didLoadWeekStart = true
        }
    }

    ///
    /// @fcn        AccountSettingsView.accountManagement
    /// @brief      Keep reference details and profile removal behind the Account settings directory
    /// @details    Includes “Email (optional)”, “Email” and “Saved places” in the rendered content
    ///
    /// @return     (some View) account management view
    ///
    private var accountManagement: some View
    {
        Form
        {
            Section
            {
                TextField("Email (optional)", text: $email)
                    .textContentType(.emailAddress).keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityLabel("Email")
                    .accessibilityIdentifier("account.email")
            }
            header: { Text("Email") }
            footer: { Text("Optional contact information, stored with your local profile") }
            Section
            {
                NavigationLink
                {
                    SavedPlacesView(places: $savedPlaces, maps: preferences.preferredMapsApp,
                        canSave: !trimmedDisplayName.isEmpty, onSave: saveProfile)
                }
                label:
                {
                    Label("Saved places", systemImage: "mappin.and.ellipse")
                }
                .accessibilityIdentifier("account.savedPlaces")
            }
            footer: { Text("Home, Work, and other addresses you want close at hand") }
            if let profile
            {
                Section
                {
                    LabeledContent("Created", value: profile.createdAt.formatted(date: .abbreviated, time: .omitted))
                    LocalProfileRemovalButton(onRemove: removeLocalProfile)
                        .accessibilityIdentifier("account.removeLocalProfile")
                }
                header: { Text("Local Profile") }
                footer: { Text("Choose whether to keep your Cards, Notes and other local data.") }
            }
        }
        .navigationTitle("Your Account")
        .navigationBarTitleDisplayMode(.inline)
        .modifier(StudioFormWallpaper(destination: .settings))
        .toolbar
        {
            ToolbarItem(placement: .confirmationAction)
            {
                Button("Save", action: saveProfile).disabled(trimmedDisplayName.isEmpty)
            }
        }
    }

    ///
    /// @fcn        AccountSettingsView.removeLocalProfile
    /// @brief      Remove local profile
    /// @details    Uses `onRemove() ProfileAvatarPhotoStore.remove(profile?.avatarPhotoFileName)
    ///             dismiss()`
    ///
    /// @return     (Void) No return value
    ///
    private func removeLocalProfile()
    {
        onRemove()
        ProfileAvatarPhotoStore.remove(profile?.avatarPhotoFileName)
        dismiss()
    }


    ///
    /// @fcn        AccountSettingsView.settingsPage(_:)
    /// @brief      Present settings page in AccountSettingsView
    /// @details    Includes “Backups & Export” and “Local Profile” in the rendered content
    ///
    /// @param[in]  page  Page (PlanSettingsPage)
    ///
    /// @return     (some View) settings page view
    ///
    @ViewBuilder
    private func settingsPage(_ page: PlanSettingsPage) -> some View
    {
        if page == .data
        {
            Form
            {
                Section("Backups & Export")
                {
                    NavigationLink("Local backup") { LocalDataExportView() }
                    NavigationLink("Export User Data") { UserDataExportView() }
                }
                Section("Local Profile")
                {
                    LabeledContent("Profile storage", value: "This device")
                    Text("Profile settings are separate from your Board, labels, and attachments")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle(page.title)
            .modifier(StudioFormWallpaper(destination: .settings))
        }
        else
        {
            PlanSettingsModulePage(page: page, preferences: $preferences, firstWeekday: $firstWeekday,
                completedSectionPreference: $hidesEmptyCompletedSections,
                moveConfirmation: $confirmsListMoves, readingChoice: $readingChoice,
                comfortMode: comfortMode, expandSectionsPreference: $expandsSectionsOnAdd, lists: lists,
                onSave: saveProfile, onStudio: { showsStudio = true },
                onTemplates: { showsTemplates = true }, onShortcuts: { showsShortcutEditor = true },
                showsSaveButton: false)
        }
    }


    ///
    /// @fcn        AccountSettingsView.body
    /// @brief      Build the account settings view interface
    /// @details    Includes “Profile”, “Stored on this device” and “Choose profile icon” in the
    ///             rendered content
    ///
    /// @return     (some View) account settings view content
    ///
    var body: some View         /* Profile and preference editor                       */
    {                           /* Local profile form and local example-board controls */
        NavigationStack
        {
            VStack(spacing: 0)
            {
                Form
                {
                    Section("Profile")
                    {
                        if isFirstRunProfile
                        {
                            Text(
                                """
                                Your profile is stored on this device; no online account is \
                                created
                                """
                            )
                                .font(.footnote).foregroundStyle(.secondary)
                        }

                        NavigationLink
                        {
                            ProfileAvatarIconPicker(
                                selection: $avatarIcon,
                                avatarColor: $avatarColor,
                                foregroundColor: $avatarForegroundColor,
                                photoData: $avatarPhotoData,
                                displayName: trimmedDisplayName,
                                onRemoveProfile: profile == nil ? nil : removeLocalProfile
                            )
                            .onAppear
                            {
                                isChoosingAvatarIcon = true
                                profileSheetDetent = .height(620)
                            }
                            .onDisappear
                            {
                                isChoosingAvatarIcon = false
                                profileSheetDetent = .large
                            }
                        }
                        label:
                        {
                            HStack(spacing: 14)
                            {
                                ProfileAvatarView(
                                    profile: LocalProfile(
                                        id: profileID,
                                        createdAt: createdAt,
                                        displayName: trimmedDisplayName,
                                        avatarColor: avatarColor,
                                        avatarIcon: avatarIcon,
                                        avatarForegroundColor: avatarForegroundColor
                                    ),
                                    size: 52,
                                    photoData: avatarPhotoData
                                )

                                VStack(alignment: .leading, spacing: 2)
                                {
                                    Text(trimmedDisplayName.isEmpty ? "Local profile" : trimmedDisplayName)
                                    .font(.headline)

                                    Text("Stored on this device")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                }


                                Spacer()
                            }
                        }

                        .accessibilityLabel("Choose profile icon")
                        .accessibilityHint("Choose an icon or use your initials")

                        HStack(spacing: 12)
                        {
                            VStack(alignment: .leading, spacing: 6)
                            {
                                Text("Display name").font(.caption).foregroundStyle(.secondary)
                                TextField("Your name", text: $displayName)
                                    .textInputAutocapitalization(.sentences)
                                    .textContentType(.name)
                                    .focused($profileNameFocused)
                                    .submitLabel(.done)
                                    .onSubmit { profileNameFocused = false }
                                    .accessibilityLabel("Display name")
                                    .accessibilityHint("Edit your name, then choose Save")
                                    .accessibilityIdentifier("account.displayName")
                            }
                            Button
                            {
                                profileNameFocused = true
                            }
                            label:
                            {
                                Image(systemName: "pencil")
                                    .frame(width: 44, height: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).foregroundStyle(.teal)
                            .accessibilityLabel("Edit display name")
                            .accessibilityIdentifier("account.editDisplayName")
                        }

                        if isFirstRunProfile
                        {
                            DisclosureGroup("More profile options") { contextFields }
                        }
                    }
                    if !isFirstRunProfile
                    {
                        Section("Routine") { YourRoutineButton() }
                        #if DEBUG
                        Section {
                            NavigationLink { ContinuitySettingsView(nativeLists: nativeLists, archived: previewArchive) } label: {
                                Label("Plenact Cloud", systemImage: "icloud")
                            }
                        }
                        #endif
                        Section("Context") { contextFields }
                    }
                    if !isFirstRunProfile && scrollDataWithProfile
                    {
                        Section("Your Data")
                        {
                            AccountDataGrid(destination: $dataDestination)
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                        }
                    }
                }
                .listSectionSpacing(12)
                if !isFirstRunProfile && !scrollDataWithProfile
                {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Your Data")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.leading, 16)
                        AccountDataGrid(destination: $dataDestination)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .background(Color(.systemGroupedBackground))

            .navigationDestination(item: $dataDestination) { destination in
                switch destination
                {
                case .meta: MetadataSettings()
                case .export: UserDataExportView()
                case .keywords: KeywordSettings()
                }
            }
            .navigationDestination(for: Destination.self)
            {
                destination in
                switch destination
                {
                case .settings: settingsDirectory
                case .account: accountManagement
                }
            }
            .navigationDestination(for: PlanSettingsPage.self) { page in settingsPage(page) }
            .sheet(isPresented: $showsStudio) { NavigationStack { StudioSettingsView() } }
            .sheet(isPresented: $showsTemplates) { PlanningTemplatesView() }
            .sheet(isPresented: $showsReviewRhythmSettings)
            {
                PlanReminderSettingsHub()
            }
            .modifier(StudioFormWallpaper(destination: .settings))
            .navigationTitle(isFirstRunProfile ? "Your profile"
                : "Account")
            .modifier(CreationTitleAutofocus(focused: $profileNameFocused,
                enabled: isFirstRunProfile && !isChoosingAvatarIcon))
            .sheet(isPresented: $showsShortcutEditor)
            {
                TodayShortcutEditor(
                    pins: TodayListPins.decode(listPinData),
                    owners: WorkspaceBrowseIndex.owners(
                        document: planningAccess?.document, library: planningAccess?.library ?? [])
                )
                {
                    pins in

                    listPinData = TodayListPins.encode(pins)
                }
            }
            .interactiveDismissDisabled(personalDirection.normalized(adding: customValues)
                != (profile?.personalDirection ?? ProfilePersonalDirection()).normalized()
                || savedPlaces != (profile?.savedPlaces ?? []))
            .databaseActivityOverlay()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                if !isChoosingAvatarIcon
                {
                    ToolbarItem(placement: .cancellationAction)
                    {
                        Button("Cancel")
                        {
                            dismiss()
                        }
                    }


                    if !isFirstRunProfile
                    {
                        ToolbarItem(placement: .topBarTrailing)
                        {
                            NavigationLink(value: Destination.settings)
                            {
                                Image(systemName: "gearshape")
                            }
                            .accessibilityLabel("Settings")
                            .accessibilityIdentifier("account.openSettings")
                        }
                    }

                    ToolbarItem(placement: .confirmationAction)
                    {
                        Button("Save", action: saveProfile)
                        .disabled(trimmedDisplayName.isEmpty)
                    }
                }
            }


        }

        .presentationDetents([.height(620), .large], selection: $profileSheetDetent)
        .presentationDragIndicator(.visible)
        .alert(
            "Could not save profile",
            isPresented: Binding(
                get:
                {
                    profileSaveError != nil
                },
                set:
                {
                    if !$0
                    {
                        profileSaveError = nil
                    }
                }
            )
        )
        {
            Button("OK", role: .cancel)
            {
                profileSaveError = nil
            }
        }
        message:
        {
            Text(profileSaveError ?? "")
        }
    }
}


///
/// Account data grid
///
/// @section    Purpose
///     Provide shortcuts to metadata, personalization, export and keywords
///
struct AccountDataGrid: View
{
    ///
    /// Destination for AccountDataGrid
    ///
    /// @section    Purpose
    ///     Identify the action selected in Your Data
    ///
    enum Destination: Hashable { case meta, export, keywords }

    ///
    /// @fcn        AccountDataGrid.single
    /// @brief      Check the single condition for AccountDataGrid
    /// @details    Evaluates `textSize <= .large`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var single: Bool { textSize <= .large }
    @Binding var destination: Destination?
    @Environment(\.openFirstRunSetup) private var openFirstRunSetup
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize

    ///
    /// @fcn        AccountDataGrid.shortcut(_:_:_:action:)
    /// @brief      Present shortcut in AccountDataGrid
    /// @details    Composes `Button`, `VStack` and `Image` for AccountDataGrid
    ///
    /// @param[in]  title   Text to display as the title
    /// @param[in]  symbol  Symbol (String)
    /// @param[in]  color   Color to apply
    /// @param[in]  action  Callback for action
    ///
    /// @return     (some View) shortcut view
    ///
    private func shortcut(_ title: String, _ symbol: String, _ color: Color, action: @escaping () -> Void) -> some View
    {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 24, weight: .medium)).foregroundStyle(color).frame(height: 30)
                Text(title)
                    .font(single ? .caption.weight(.semibold) : .subheadline.weight(.medium))
                    .lineLimit(single ? 1 : nil)
                    .minimumScaleFactor(0.85)
                    .multilineTextAlignment(.center)
            }
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }


    ///
    /// @fcn        AccountDataGrid.body
    /// @brief      Build the account data grid interface
    /// @details    Includes “Metadata” and “Export user data” in the rendered content
    ///
    /// @return     (some View) account data grid content
    ///
    var body: some View
    {
        let stacked = textSize >= .accessibility3
        let row = stacked ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        let layout = single ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        layout {
            row {
                shortcut("Meta", "list.bullet.rectangle", Color(red: 0.05, green: 0.52, blue: 0.5)) { destination = .meta }
                    .accessibilityLabel("Metadata")
                if let openFirstRunSetup {
                    shortcut("Personalize", "sparkles", Color(red: 0.83, green: 0.47, blue: 0.07)) {
                        dismiss()
                        openFirstRunSetup()
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            row {
                shortcut("Export", "square.and.arrow.up", Color(red: 0.13, green: 0.46, blue: 0.82)) { destination = .export }
                    .accessibilityLabel("Export user data")
                    .accessibilityIdentifier("account.exportUserData")
                shortcut("Keywords", "number", Color(red: 0.53, green: 0.33, blue: 0.74)) { destination = .keywords }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}


///
/// Edits creation-only Card color preferences
///
/// @section    Purpose
///     Binds independent random-header and random-background switches while explaining that
///     existing content and Notes retain their colors
///
struct NewCardColorDefaultsSection: View
{
    @Binding var headers:     Bool      /* List or Card header settings */
    @Binding var backgrounds: Bool      /* Resolved surface choices     */

    ///
    /// @fcn        NewCardColorDefaultsSection.body
    /// @brief      Build the new card color defaults section interface
    /// @details    Includes “Random header color”, “Random background color” and “New Cards” in the
    ///             rendered content
    ///
    /// @return     (some View) new card color defaults section content
    ///
    var body:                 some View         /* New Card Color Defaults layout */
    {
        Section
        {
            Toggle("Random header color", isOn: $headers)
            .accessibilityIdentifier("settings.newCards.randomHeader")
            Toggle("Random background color", isOn: $backgrounds)
            .accessibilityIdentifier("settings.newCards.randomBackground")
        }
        header:
        {
            Text("New Cards")
        }
        footer:
        {
            Text(
                """
                Give each new Card a saved color from a soft palette. The switches work \
                independently. Existing items, Notes, and section dividers keep their colors. \
                Change or reset an individual Card's colors in Appearance
                """
            )
        }
    }
}


///
/// Edits the user's Today Focus presentation and filters
///
/// @section    Purpose
///     Binds item count, ordering, section grouping, completion visibility, and selection sources
///     within the surrounding settings draft
///
struct TodayFocusSettingsSection: View
{
    @Binding var count:          Int                    /* Number of entries          */
    @Binding var order:          TodayFocusOrder        /* Display ordering policy    */
    @Binding var groups:         Bool                   /* Groups state flag          */
    @Binding var hidesCompleted: Bool                   /* Hides completed            */
    @Binding var important:      Bool                   /* Importance selection state */
    @Binding var bookmarked:     Bool                   /* Saved Card selection state */
    @Binding var upNext:         Bool                   /* Up next                    */
    @Binding var keepsTimeOrder: Bool                   /* Keeps time order           */

    ///
    /// @fcn        TodayFocusSettingsSection.body
    /// @brief      Build the today focus settings section interface
    /// @details    Includes “Visible rows in Today's Focus”, “Expand all rows” and “Keep Day Lists
    ///             in time order” in the rendered content
    ///
    /// @return     (some View) today focus settings section content
    ///
    var body: some View         /* Today Focus Settings layout */
    {
        Section
        {
            Picker("Visible rows in Today's Focus", selection: $count)
            {
                ForEach(1 ... 12, id: \.self)
                {
                    Text("\($0)").tag($0)
                }

                Text("Expand all rows").tag(0)
            }

            Toggle("Keep Day Lists in time order", isOn: $keepsTimeOrder)

            Picker("Focus order", selection: Binding(
                get:
                {
                    keepsTimeOrder ? .chronological : order
                },
                set:
                {
                    order = $0
                }))
            {
                ForEach(TodayFocusOrder.allCases, id: \.self)
                {
                    Text($0.title).tag($0)
                }
            }
            .disabled(keepsTimeOrder)

            Toggle("Group by Day list sections", isOn: $groups)
            Toggle("Up Next", isOn: $upNext)
            Toggle("Cards marked important", isOn: $important)
            Toggle("Cards bookmarked", isOn: $bookmarked)
            Toggle("Hide completed items", isOn: $hidesCompleted)
        }
        header:
        {
            Text("Today's Focus")
        }
        footer:
        {
            Text(
                """
                Focus includes items matching any selected filter. Up Next shows current or \
                upcoming schedules today and skips ended time slots. Important and Bookmarked can \
                also include unscheduled items. With no filters enabled, all today’s items are \
                eligible. Keep Day Lists in time order is on by default and sorts both Day Lists \
                and Focus by a timed start, or a timed due date when no timed start is set. \
                Untimed and date-only items keep their manually chosen positions. Day List section \
                boundaries stay intact. Turn it off to manually arrange timed Cards and choose a \
                separate Focus order. Grouping uses your section headings; separate chronological \
                Focus order uses start dates, then due dates when no start is set. The row count \
                controls how many items fit in the preview at once, not how many match. Scroll \
                inside Focus to reach every additional match. Section headings do not count as \
                items; progress always counts the whole day
                """
            )
        }
    }
}


#if DEBUG
///
/// Portable planning fields for explicit development transfers
///
/// @section    Purpose
///     Keep date-only values local to each device and match existing label names
///
struct PreviewPlan: Codable {
    ///
    /// Standard checklist action
    ///
    /// @section    Purpose
    ///     Preserve identity and completion
    ///
    struct Action: Codable {
        let id: String
        let title: String
        let completed: Bool
        var url: String?
    }


    ///
    /// Ordered checklist
    ///
    /// @section    Purpose
    ///     Group actions by portable identity
    ///
    struct Group: Codable {
        let id: String
        let title: String
        let items: [Action]
    }


    let start: String
    let due: String
    let outcome: CardOutcome
    let labels: [String]
    let checklists: [Group]
    ///
    /// Extended schedule and outcome information
    ///
    /// @section    Purpose
    ///     Preserve flexible anchors, arrival semantics and optional Missed context
    ///
    struct Extra: Codable {
        var zone: String?
        var expected: Bool?
        var startIntent: PlenactSchedule.Intent?
        var finishIntent: PlenactSchedule.Intent?
        var missed: String?
    }


    var extra: Extra?

    ///
    /// @fcn        PreviewPlan.text(_:)
    /// @brief      Encode the original endpoint precision
    /// @details    Include a numeric offset for unambiguous instants
    ///
    /// @param[in]  schedule  Local endpoint
    ///
    /// @return     (String) Wire value or empty for an absent date
    ///
    static func text(_ schedule: PlenactSchedule) -> String {
        guard let date = schedule.date else { return "" }
        let format = formatter()
        if schedule.kind == .dateAndTime { format.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSxxx" }
        if schedule.kind == .time { format.dateFormat = "HH:mm:ss.SSS" }
        return format.string(from: date)
    }


    ///
    /// @fcn        PreviewPlan.endpoint(_:intent:)
    /// @brief      Decode a date, wall clock time or zoned instant
    /// @details    Check the zone against the supplied offset before accepting a timed value
    ///
    /// @param[in]  value   Wire endpoint
    /// @param[in]  intent  Optional anchored timing and context
    ///
    /// @return     (PlenactSchedule?) Validated endpoint
    ///
    func endpoint(_ value: String, intent: PlenactSchedule.Intent?) -> PlenactSchedule? {
        var result = PlenactSchedule()
        if !value.isEmpty {
            let format = Self.formatter()
            if value.contains("T") {
                guard let name = extra?.zone, let zone = TimeZone(identifier: name) else { return nil }
                format.timeZone = zone
                format.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSxxx"
                result.kind = .dateAndTime
            } else if value.contains(":") {
                format.dateFormat = "HH:mm:ss.SSS"
                result.kind = .time
            }
            guard let date = format.date(from: value), format.string(from: date) == value else { return nil }
            result.date = date
        }
        result.intent = intent ?? .init()
        guard result.intent.valid(date: result.date, kind: result.kind) else { return nil }
        return result
    }


    ///
    /// @fcn        PreviewPlan.formatter
    /// @brief      Use the local Gregorian calendar
    /// @details    Transfer only the calendar date
    ///
    /// @return     (DateFormatter) Local day codec
    ///
    static func formatter() -> DateFormatter {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.calendar = Calendar(identifier: .gregorian)
        format.timeZone = .current
        format.dateFormat = "yyyy-MM-dd"
        return format
    }


    ///
    /// @fcn        PreviewPlan.capture(_:library:)
    /// @brief      Project supported native fields
    /// @details    Reject lossy conversion of rich schedules or actions
    ///
    /// @param[in]  card     Local item
    /// @param[in]  library  Current label definitions
    ///
    /// @return     (PreviewPlan?) Nil for unsupported fields
    ///
    static func capture(_ card: KanbanCard, library: LabelLibrary) -> PreviewPlan? {
        guard !card.isInactive, card.planReminder == nil,
              card.startSchedule.intent.expected != true || card.expectedWindow != nil,
              card.finishSchedule.intent.expected != true else { return nil }
        var names: [String] = []
        for id in card.labelIDs {
            guard let label = library.labels.first(where: { $0.id == id }), label.parentID == nil,
                  library.labels.filter({ $0.name == label.name }).count == 1 else { return nil }
            names.append(label.name)
        }
        var groups: [Group] = []
        for group in card.checklists {
            guard group.style == .standard, (group.subtitle ?? "").isEmpty else { return nil }
            var actions: [Action] = []
            for item in group.items {
                guard item.retainedDetail == nil, item.linkedCollectionID == nil, item.retainedCardID == nil else { return nil }
                var link: String?
                switch item.content {
                case .standard where item.retainedURL == nil: break
                case .webLink(let url) where url.scheme?.lowercased() == "https" && url.host != nil && url.user == nil:
                    link = url.absoluteString
                default: return nil
                }
                actions.append(Action(id: item.id.uuidString.lowercased(), title: item.title, completed: item.isCompleted, url: link))
            }
            groups.append(Group(id: group.id.uuidString.lowercased(), title: group.title, items: actions))
        }
        var intent = card.startSchedule.intent
        intent.expected = nil
        var fields = Extra()
        fields.startIntent = intent.stored
        fields.finishIntent = card.finishSchedule.intent.stored
        fields.expected = card.expectedWindow == nil ? nil : true
        fields.missed = card.missedNote?.isEmpty == false ? card.missedNote : nil
        if (card.startDate != nil && card.startDateKind == .dateAndTime) ||
           (card.dueDate != nil && card.dueDateKind == .dateAndTime) {
            fields.zone = TimeZone.current.identifier
        }
        return PreviewPlan(start: text(card.startSchedule), due: text(card.finishSchedule),
                           outcome: card.outcome, labels: names, checklists: groups, extra: fields)
    }


    ///
    /// @fcn        PreviewPlan.merge(_:library:)
    /// @brief      Validate the complete replacement before applying it
    /// @details    Require unique existing labels and preserve local display preferences
    ///
    /// @param[in,out]  card     Draft Card
    /// @param[in]      library  Local definitions
    ///
    /// @return     (Bool) Whether all fields were accepted
    ///
    func merge(_ card: inout KanbanCard, library: LabelLibrary) -> Bool {
        guard Self.capture(card, library: library) != nil else { return false }
        var ids: [String] = []
        for name in labels {
            let matches = library.labels.filter { $0.name == name }
            guard matches.count == 1, matches[0].parentID == nil else { return false }
            ids.append(matches[0].id)
        }
        guard var first = endpoint(start, intent: extra?.startIntent),
              let last = endpoint(due, intent: extra?.finishIntent) else { return false }
        if extra?.expected == true {
            guard first.kind == .dateAndTime, last.kind == .dateAndTime,
                  ExpectedWindow(start: first.date, finish: last.date) != nil else { return false }
            first.intent.expected = true
        }
        if first.kind == last.kind, let a = first.date, let b = last.date, a > b { return false }
        var groups: [KanbanChecklist] = []
        var seen = Set<UUID>()
        for group in checklists {
            guard let id = UUID(uuidString: group.id), seen.insert(id).inserted else { return false }
            var actions: [KanbanChecklistItem] = []
            for item in group.items {
                guard let key = UUID(uuidString: item.id), seen.insert(key).inserted else { return false }
                var content: KanbanChecklistActionContent = .standard
                if let link = item.url {
                    guard let url = URL(string: link), url.scheme?.lowercased() == "https",
                          url.host != nil, url.user == nil else { return false }
                    content = .webLink(url)
                }
                actions.append(KanbanChecklistItem(id: key, title: item.title, isCompleted: item.completed, content: content))
            }
            let old = card.checklists.first { $0.id == id }
            groups.append(KanbanChecklist(id: id, title: group.title, showsCompletedCount: old?.showsCompletedCount, items: actions))
        }
        card.startSchedule = first
        card.finishSchedule = last
        card.labelIDs = ids
        card.checklists = groups
        if outcome == .missed && card.outcome == .missed && card.missedNote != extra?.missed {
            card.setOutcome(.open)
        }
        card.setOutcome(outcome, note: extra?.missed)
        return true
    }
}


///
/// Local staging import rules
///
/// @section    Purpose
///     Match portable identity before allocating a local numeric identifier
///
enum NativePreview {
    ///
    /// @fcn        NativePreview.apply(_:title:details:kind:destination:lists:archived:plan:)
    /// @brief      Apply a single record without replacing the local workspace
    /// @details    Reject ambiguous, locked and archived matches
    ///
    /// @param[in]  id           Shared identity
    /// @param[in]  title        Saved title
    /// @param[in]  details      Saved description
    /// @param[in]  kind         Card or Note
    /// @param[in]  destination  Local list for new records
    /// @param[in,out]  lists    Active lists
    /// @param[in]  archived     Reserved lists
    /// @param[in]  plan         Explicit planning replacement
    ///
    /// @return     (Bool) Whether the item was applied
    ///
    static func apply(_ id: UUID, title: String, details: String?, kind: ItemPresentation,
                      destination: Int?, lists: inout [KanbanList], archived: [KanbanList], plan: PreviewPlan? = nil) -> Bool {
        let all = lists + archived
        guard !KanbanCard.isDividerTitle(title), !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        let count = all.flatMap(\.allCards).filter { $0.previewID == id }.count
        if count == 1 {
            for i in lists.indices where !lists[i].isArchived {
                guard let j = lists[i].cards.firstIndex(where: { $0.previewID == id }) else { continue }
                var card = lists[i].cards[j]
                guard !card.isEditingLocked, !card.isSectionDivider else { return false }
                if let plan, !plan.merge(&card, library: LabelLibraryStore.load()) { return false }
                card.word = title
                card.descriptionOverride = details
                card.presentation = kind
                lists[i].cards[j] = card
                return true
            }
        }
        guard count == 0, let i = lists.firstIndex(where: { $0.id == destination && !$0.isArchived }) else { return false }
        let maximum = KanbanList.reservedCardMaximum(all)
        guard maximum < Int.max else { return false }
        var card = KanbanCard(id: maximum + 1, word: title, listTitle: lists[i].title,
                              descriptionOverride: details, presentation: kind, createdAt: Date())
        if let plan, !plan.merge(&card, library: LabelLibraryStore.load()) { return false }
        card.previewID = id
        lists[i].cards.append(card)
        return true
    }
}


///
/// Local development tools for private workspace continuity
///
/// @section    Purpose
///     Separate personal synchronization from the isolated staging workspace
///
private struct ContinuitySettingsView: View
{
    let nativeLists: Binding<[KanbanList]>?
    let archived: [KanbanList]
    @State private var history: [String] = []

    ///
    /// @fcn        ContinuitySettingsView.body
    /// @brief      Offer explicit staging access alongside offline readiness
    /// @details    Keep diagnostic results for the lifetime of the page
    ///
    /// @return     (some View) Development controls
    ///
    var body: some View {
        Form {
            Section("Development") {
                NavigationLink("Shared test Cards") { SharedPreviewCards(nativeLists: nativeLists, archived: archived) }
                Text("Test titles only. Your personal plans stay on this device.").font(.footnote)
            }
            Section("Personal synchronization") {
                LabeledContent("Status", value: "Not connected")
                LabeledContent("Last sync", value: "Never")
                Toggle("Synchronization", isOn: .constant(false)).disabled(true)
                Button("Sync now") {}.disabled(true)
                DisclosureGroup("Connection details") {
                    Text("Development preview • Model 1.2. Personal account sync is unavailable.")
                }
            }
            Section("Local checks") {
                Button("Check Card identity") {
                    let passed = (try? ContinuityCardIndex.checkLocalIdentity()) == true
                    history.insert(Date.now.formatted(date: .omitted, time: .standard) +
                                   (passed ? " • Card identity preserved" : " • Identity check failed"), at: 0)
                    history = Array(history.prefix(10))
                }
                Text("Uses a sample Card. Your plans stay unchanged.").font(.footnote)
                ForEach(history.indices, id: \.self) { Text(history[$0]) }
            }
            Section("Synchronization history") { Text("No cloud activity yet.") }
        }
        .navigationTitle("Plenact Cloud")
    }
}


///
/// Display the isolated staging workspace without accessing local plans
///
/// @section    Purpose
///     Load a revision explicitly and preserve the draft when another device saves first
///
private struct SharedPreviewCards: View
{
    ///
    /// Editable fields for a staging Card
    ///
    /// @section    Purpose
    ///     Preserve the server identity independently of list ordering
    ///
    struct Row: Decodable, Identifiable {
        let description: String?
        let presentation: ItemPresentation
        let plan: PreviewPlan?
        let id: String
        let title: String
    }

    ///
    /// Snapshot of the shared staging list
    ///
    /// @section    Purpose
    ///     Bind every edit to the loaded epoch and revision
    ///
    struct Snapshot: Decodable {
        let epoch: String
        let revision: Int
        let cards: [Row]
    }

    let nativeLists: Binding<[KanbanList]>?
    let archived: [KanbanList]
    @State private var source: Int?
    @State private var destination: Int?
    @State private var details = ""
    @State private var note = false
    @State private var confirmImport = false
    @State private var plan: PreviewPlan?
    @State private var includePlan = false

    ///
    /// @fcn        SharedPreviewCards.choose(_:)
    /// @brief      Load all editable fields together
    /// @details    Clear any previous local selection
    ///
    /// @param[in]  row  Optional staging record
    ///
    /// @return     (Void) Replaces the review draft
    ///
    private func choose(_ row: Row?) {
        source = nil
        selected = row?.id
        plan = row?.plan
        includePlan = false
        draft = row?.title ?? ""
        details = row?.description ?? ""
        note = row?.presentation == .note
    }


    ///
    /// @fcn        SharedPreviewCards.transfer(_:)
    /// @brief      Review one local item or receive the selected server revision
    /// @details    Updating a linked record keeps it in its own list
    ///
    /// @param[in]  state  Loaded test workspace
    ///
    /// @return     (some View) Explicit local actions
    ///
    @ViewBuilder
    private func transfer(_ state: Snapshot) -> some View {
        if let nativeLists {
            Section("Local test items") {
                Menu("Load a local Card or Note into draft") {
                    ForEach(nativeLists.wrappedValue.filter { !$0.isArchived }) { list in
                        Menu(list.title) {
                            ForEach(list.cards.filter { !$0.isSectionDivider && !$0.isEditingLocked }) { card in
                                Button(card.word) {
                                    let link = card.previewID?.uuidString.lowercased()
                                    guard link == nil || state.cards.contains(where: { $0.id == link }) else {
                                        status = "Linked item unavailable. Refresh first."
                                        return
                                    }
                                    plan = PreviewPlan.capture(card, library: LabelLibraryStore.load())
                                    includePlan = false
                                    source = card.id
                                    selected = link
                                    draft = card.word
                                    details = card.descriptionOverride ?? ""
                                    note = card.presentation == .note
                                    status = "Review before sharing. Only use synthetic test content."
                                }
                            }
                        }
                    }
                }
                if let plan {
                    Toggle("Include dates, outcome, labels and checklists", isOn: $includePlan)
                    Text("\(plan.start) – \(plan.due) · \(plan.outcome.rawValue) · \(plan.labels.joined(separator: ", ")) · \(plan.checklists.count) checklists").font(.footnote)
                    if plan.extra?.expected == true { Text("Expected Window") }
                    if let when = plan.extra?.startIntent?.when { Text(when.expression.title) }
                    if let when = plan.extra?.finishIntent?.when { Text(when.expression.title) }
                    if let reason = plan.extra?.missed { Text(reason) }
                    Text("Includes timing context, Missed reasons and HTTPS checklist links.").font(.footnote)
                    Text("Including these fields replaces all four, including empty values. Labels must already exist on iPhone.").font(.footnote)
                } else {
                    Text("Text and type only. Planning requires a supported local item or a saved plan.").font(.footnote)
                }
                if let row = state.cards.first(where: { $0.id == selected }), source == nil {
                    Picker("List for new items", selection: $destination) {
                        Text("Choose").tag(nil as Int?)
                        ForEach(nativeLists.wrappedValue.filter { !$0.isArchived }) { list in
                            Text(list.title).tag(Optional(list.id))
                        }
                    }
                    Button("Receive saved version on iPhone") { confirmImport = true }
                        .confirmationDialog(includePlan ? "Replace text, type, dates, outcome, labels and checklists with the saved version?" : "Apply saved text and type only?", isPresented: $confirmImport, titleVisibility: .visible) {
                            Button("Apply saved version") {
                                var lists = nativeLists.wrappedValue
                                guard let id = UUID(uuidString: row.id),
                                      NativePreview.apply(id, title: row.title, details: row.description,
                                        kind: row.presentation, destination: destination, lists: &lists, archived: archived, plan: includePlan ? row.plan : nil) else {
                                    status = "Check destination, locks, duplicate items, label names and supported planning fields."
                                    return
                                }
                                nativeLists.wrappedValue = lists
                                status = "Applied to the local list."
                            }
                        }
                }
            }.disabled(pending != nil)
        }
    }


    @State private var access = ""
    @State private var snapshot: Snapshot?
    @State private var selected: String?
    @State private var draft = ""
    @State private var busy = false
    @State private var status = "Use a temporary iPhone key. Only share synthetic test items."
    @State private var pending: Data?

    ///
    /// @fcn        SharedPreviewCards.body
    /// @brief      Choose a remote Card or start a new title
    /// @details    Keep credentials in memory only
    ///
    /// @return     (some View) Staging editor
    ///
    var body: some View {
        Form {
            Section("Development workspace") {
                SecureField("iPhone key", text: $access)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .onChange(of: access) { _, _ in
                        snapshot = nil
                        choose(nil)
                        pending = nil
                        status = "Load the shared list to begin."
                    }
                Button(snapshot == nil ? "Load test Cards" : "Refresh") {
                    Task { await exchange(nil) }
                }.disabled(access.count != 64 || pending != nil)
                if pending != nil && !busy {
                    Button("Discard retry and reload") {
                        pending = nil
                        choose(nil)
                        Task { await exchange(nil) }
                    }
                }
                Text(status).font(.footnote)
            }
            if let snapshot {
                Section("Revision \(snapshot.revision)") {
                    ForEach(snapshot.cards) { row in
                        Button {
                            choose(row)
                        } label: {
                            HStack {
                                Text(row.title)
                                if selected == row.id { Image(systemName: "checkmark") }
                            }
                        }
                    }
                    Button("New test Card or Note") { choose(nil) }
                }.disabled(pending != nil)
                transfer(snapshot)
                Section(selected == nil ? "Create" : "Update") {
                    Toggle("Note", isOn: $note).disabled(pending != nil)
                    TextField("Test description", text: $details, axis: .vertical).disabled(pending != nil)
                    TextField("Test title", text: $draft).disabled(pending != nil)
                    Button(pending == nil ? "Save to staging" : "Retry same save") {
                        var change: [String: Any] = [
                            "epoch": snapshot.epoch, "revision": snapshot.revision,
                            "id": selected ?? UUID().uuidString.lowercased(), "create": selected == nil,
                            "description": details, "presentation": note ? "note" : "card",
                            "title": draft, "operation": UUID().uuidString.lowercased()
                        ]
                        if includePlan, let plan {
                            guard let encoded = try? JSONEncoder().encode(plan),
                                  let value = try? JSONSerialization.jsonObject(with: encoded) else { return }
                            change["plan"] = value
                        }
                        guard let data = pending ?? (try? JSONSerialization.data(withJSONObject: change)) else { return }
                        pending = data
                        Task { await exchange(data) }
                    }.disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draft.utf8.count > 240 || details.utf8.count > 16384)
                }
            }
        }
        .disabled(busy)
        .navigationTitle("Shared test Cards")
    }


    ///
    /// @fcn        SharedPreviewCards.exchange(_:)
    /// @brief      Read or save through the staging endpoint
    /// @details    Preserve exact retry bytes for ambiguous failures and reject redirects
    ///
    /// @param[in]  body  Optional encoded change
    ///
    /// @return     (Void) Updates the displayed snapshot or status
    ///
    private func exchange(_ body: Data?) async {
        busy = true
        defer { busy = false }
        let session = URLSession(configuration: .ephemeral, delegate: PreviewRedirectGuard(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: URL(string: "https://plenact.com/staging/api/user-data/preview12/preview12.php?view=rich")!)
        request.timeoutInterval = 40
        request.httpShouldHandleCookies = false
        request.setValue("Bearer " + access, forHTTPHeaderField: "Authorization")
        request.setValue("PlenactDev/1.2", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpMethod = "POST"
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        do {
            let (data, response) = try await session.data(for: request)
            switch (response as? HTTPURLResponse)?.statusCode {
            case 200:
                snapshot = try JSONDecoder().decode(Snapshot.self, from: data)
                status = body == nil ? "Loaded. Review any draft before saving." : "Saved to staging."
                if let request = body,
                   let fields = try JSONSerialization.jsonObject(with: request) as? [String: Any],
                   let key = fields["id"] as? String,
                   let row = snapshot?.cards.first(where: { $0.id == key }) {
                    if let source, let nativeLists, let uuid = UUID(uuidString: key) {
                        var lists = nativeLists.wrappedValue
                        let matches = lists.indices.filter { i in lists[i].cards.contains { $0.id == source } }
                        if matches.count == 1, let i = matches.first,
                           let j = lists[i].cards.firstIndex(where: { $0.id == source }),
                           !lists[i].cards[j].isEditingLocked, !lists[i].cards[j].isSectionDivider,
                           lists[i].cards[j].previewID == nil || lists[i].cards[j].previewID == uuid {
                            lists[i].cards[j].previewID = uuid
                            nativeLists.wrappedValue = lists
                        } else { status = "Saved remotely. Local link unavailable." }
                    }
                    choose(row)
                }
                if body != nil { pending = nil }
            case 401, 403:
                status = "Check your temporary key or its expiration."
            case 409:
                pending = nil
                status = "Another edit or a limit blocked this save. Refresh and compare your draft."
            case 422:
                pending = nil
                status = "Check title, dates and planning fields. Refresh the list."
            default:
                status = "Request unconfirmed. Refresh to check the shared list."
            }
        } catch {
            status = "Connection interrupted. Refresh to check the shared list."
        }
    }
}


///
/// Prevent temporary credentials from following redirects
///
/// @section    Purpose
///     Accept responses from the configured endpoint only
///
private final class PreviewRedirectGuard: NSObject, URLSessionTaskDelegate
{
    ///
    /// @fcn        PreviewRedirectGuard.urlSession(_:task:willPerformHTTPRedirection:newRequest:completionHandler:)
    /// @brief      Decline HTTP redirects
    /// @details    Return the original response to the caller
    ///
    /// @param[in]  session            Active session
    /// @param[in]  task               Request task
    /// @param[in]  response           Redirect response
    /// @param[in]  request            Proposed destination
    /// @param[in]  completionHandler  Redirect decision
    ///
    /// @return     (Void) Refuses redirection
    ///
    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
#endif
