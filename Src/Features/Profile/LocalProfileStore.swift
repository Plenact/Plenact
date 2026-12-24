// -------------------------------------------------------------------------------------------------
// @file       LocalProfileStore.swift
// @brief      Device-local profile, avatar files, and planning preference storage
// @details    Loads and saves optional local identity, retains avatar photo files separately from
//             Codable profile data, and exposes planning preferences before a profile exists.
//             Profile removal does not delete workspace collections, labels, or Card attachments
//
// -------------------------------------------------------------------------------------------------
import Foundation


// -------------------------------------- MARK: - Profile Store -------------------------------- //


///
/// Loads, saves, and removes the local profile on the current installation
///
/// @section    Purpose
///     Isolate local profile persistence from authentication, credentials, network access, and the
///     app's Board data
///
/// @note       Removing the profile never removes Board, label, or attachment data
///
enum LocalProfileStore
{
    static let storageKey = "Plenact.LocalProfile.v1"           /* Versioned profile key */


    ///
    /// @fcn        LocalProfileStore.load(from:)
    /// @brief      Load the locally saved profile
    /// @details    Returns no profile when the key is absent or stored data cannot be decoded
    ///
    /// @param[in]  defaults  Preference store containing local profile data
    ///
    /// @return     (LocalProfile?) decoded local profile when available
    ///
    /// @pre        defaults is available to the current process
    /// @post       Stored data remains unchanged
    ///
    static func load(from defaults: UserDefaults = .standard) -> LocalProfile?
    {
        guard let data = defaults.data(forKey: storageKey) else
        {                                                       /* Saved profile bytes */
            return nil
        }


        return try? JSONDecoder().decode(LocalProfile.self, from: data)
    }


    ///
    /// @fcn        LocalProfileStore.save(_:to:)
    /// @brief      Verify related preferences before the checked calendar operation. If either
    ///             fails, restore the original property-list values before returning to the editor
    /// @details    Evaluates `commit(profile, preferences: profile.preferences, to: defaults)`
    ///
    /// @param[in]  profile   Profile (LocalProfile)
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    @discardableResult
    static func save(_ profile: LocalProfile, to defaults: UserDefaults = .standard) -> Bool {
        commit(profile, preferences: profile.preferences, to: defaults)
    }


    ///
    /// @fcn        LocalProfileStore.commit(_:preferences:flags:readingChoice:strike:to:finish:)
    /// @brief      Persist the local profile update
    /// @details    Requires `profile.preferences == preferences` before continuing
    ///
    /// @param[in]  profile      Profile (LocalProfile?)
    /// @param[in]  preferences  Preferences (LocalProfilePreferences)
    /// @param[in]  flags        Flags ([String: Bool])
    /// @param[in]  readingChoice  Optional draft text size to commit with the settings
    /// @param[in]  strike         Optional whiteboard settings in the same rollback group
    /// @param[in]  defaults     Preference store to read or update
    /// @param[in]  finish       Callback for finish
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    static func commit(_ profile: LocalProfile?, preferences: LocalProfilePreferences,
                       flags: [String: Bool] = [:], readingChoice: Int? = nil, strike: StrikeSettings? = nil,
                       to defaults: UserDefaults = .standard,
                       finish: () -> Bool = { true }) -> Bool {
        var writes: [String: Data] = [:]
        do {
            if let strike { writes[StrikeSettings.key] = try JSONEncoder().encode(strike) }
            writes[PlanPreferencesStore.key] = try JSONEncoder().encode(preferences)
            if let profile {
                guard profile.preferences == preferences else { return false }
                writes[storageKey] = try JSONEncoder().encode(profile)
            }
        } catch { return false }

        let keys = Array(writes.keys) + flags.keys + (readingChoice == nil ? [] : [ComfortMode.sizeKey])
        let originals = keys.map { ($0, defaults.object(forKey: $0)) }
        var accepted = false
        defer {
            if !accepted {
                for (key, value) in originals {
                    if let value { defaults.set(value, forKey: key) }
                    else { defaults.removeObject(forKey: key) }
                }
                defaults.synchronize()
            }
        }
        for (key, value) in writes { defaults.set(value, forKey: key) }
        for (key, value) in flags { defaults.set(value, forKey: key) }
        if let readingChoice { defaults.set(readingChoice, forKey: ComfortMode.sizeKey) }
        guard defaults.synchronize(),
              readingChoice == nil || (defaults.object(forKey: ComfortMode.sizeKey) as? Int) == readingChoice,
              writes.allSatisfy({ defaults.data(forKey: $0.key) == $0.value }),
              flags.allSatisfy({ defaults.object(forKey: $0.key) as? Bool == $0.value })
        else { return false }
        accepted = finish()
        return accepted
    }


    ///
    /// @fcn        LocalProfileStore.remove(from:)
    /// @brief      Remove only the local profile snapshot
    /// @details    Clears local identity and personalization without deleting user Board content
    ///
    /// @param[in]  defaults  Preference store containing local profile data
    ///
    /// @return     (Void) removes the versioned local profile value
    ///
    /// @post       Board, labels, attachments, and Today selections remain available
    ///
    static func remove(from defaults: UserDefaults = .standard)
    {
        defaults.removeObject(forKey: storageKey)
        defaults.removeObject(forKey: ComfortMode.key)
        defaults.removeObject(forKey: ComfortMode.sizeKey)
        defaults.removeObject(forKey: StrikeSettings.key)
    }
}


///
/// Stores avatar photo bytes separately from the Codable local profile
///
/// @section    Purpose
///     Keep image data in the app container while the profile stores only its filename
///
enum ProfileAvatarPhotoStore
{
    ///
    /// @fcn        ProfileAvatarPhotoStore.directory
    /// @brief      Resolve and create the local avatar-photo directory
    /// @details    Uses the app's Documents directory and creates the ProfileAvatars subdirectory
    ///
    /// @return     (URL) app-local avatar photo directory
    ///
    /// @throws     File-system error when the Documents directory cannot be resolved or created
    ///
    private static func directory() throws -> URL
    {
        let documents = try FileManager.default.url(                                            /* App Documents directory lookup */
            for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        let directory = documents.appendingPathComponent(       /* Working directory location */
            "ProfileAvatars", isDirectory: true)                /* Local avatar-photo subdirectory */

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        return directory
    }


    ///
    /// @fcn        ProfileAvatarPhotoStore.save(_:)
    /// @brief      Save avatar photo data in the app's local photo directory
    /// @details    Writes the data atomically to a unique JPEG-named file
    ///
    /// @param[in]  data  Avatar photo bytes to persist
    ///
    /// @return     (String) unique filename for the saved photo
    ///
    /// @throws     File-system error when directory creation or file writing fails
    ///
    static func save(_ data: Data) throws -> String
    {
        let fileName = "\(UUID().uuidString).jpg"       /* Unique JPEG filename for the saved avatar */

        let url = try directory().appendingPathComponent(fileName)
        try data.write(to: url, options: .atomic)
        guard load(fileName) == data else {
            try? FileManager.default.removeItem(at: url)
            throw CocoaError(.fileWriteUnknown)
        }

        return fileName
    }


    ///
    /// @fcn        ProfileAvatarPhotoStore.load(_:)
    /// @brief      Load a locally stored avatar photo
    /// @details    Accepts only a single filename component before reading from the avatar
    ///             directory
    ///
    /// @param[in]  fileName  Stored avatar filename, when available
    ///
    /// @return     (Data?) photo bytes when the file can be read, otherwise nil
    ///
    /// @pre        fileName is a filename previously returned by save(_:)
    /// @post       The stored photo is unchanged
    ///
    static func load(_ fileName: String?) -> Data?
    {
        guard let fileName,                                             /* Stored avatar filename */
        fileName == URL(fileURLWithPath: fileName).lastPathComponent,
        let directory = try? directory()                                /* Avatar-photo directory, when available */
        else
        {
            return nil
        }

        return try? Data(
            contentsOf: directory.appendingPathComponent(fileName))     /* Stored avatar bytes, when readable */
    }


    ///
    /// @fcn        ProfileAvatarPhotoStore.remove(_:)
    /// @brief      Remove a locally stored avatar photo
    /// @details    Resolves only a single filename component within the avatar directory
    ///
    /// @param[in]  fileName  Stored avatar filename, when available
    ///
    /// @return     (Void) removes the matching file when it can be resolved
    ///
    /// @pre        fileName identifies a photo stored by this store
    /// @post       Other local profile, Board, label, and attachment data is unchanged
    ///
    static func remove(_ fileName: String?)
    {
        guard let fileName,                                             /* Stored avatar filename */
        fileName == URL(fileURLWithPath: fileName).lastPathComponent,
        let directory = try? directory()                                /* Avatar-photo directory, when available */
        else
        {
            return
        }

        try? FileManager.default.removeItem(at: directory.appendingPathComponent(fileName))
    }
}


///
/// Persists planning preferences without requiring a profile
///
/// @section    Purpose
///     Keeps plan controls available before local profile creation and resolves compatible stored
///     defaults
///
enum PlanPreferencesStore
{
    static let key = "Plenact.PlanPreferences.v1"       /* Persistence lookup key */


    ///
    /// @fcn        PlanPreferencesStore.load(from:)
    /// @brief      Load display preferences without creating new storage
    /// @details    Prefers standalone planning preferences, falls back to saved profile preferences
    ///             for legacy installations, and uses established defaults only when neither record
    ///             is readable
    ///
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (LocalProfilePreferences) decoded display preferences, or the established
    ///             defaults when unavailable
    ///
    static func load(from defaults: UserDefaults = .standard) -> LocalProfilePreferences
    {
        resolved(
            preferencesData: defaults.data(forKey: key),
            profileData: defaults.data(forKey: LocalProfileStore.storageKey))
    }


    ///
    /// @fcn        PlanPreferencesStore.resolved(preferencesData:profileData:)
    /// @brief      Resolve display preferences consistently from observed or stored records
    /// @details    A readable standalone record takes precedence, including an explicitly disabled
    ///             shortcut. Otherwise reads the legacy profile's preferences; missing or
    ///             unreadable records use defaults. Resolution never writes or migrates either
    ///             record
    ///
    /// @param[in]  preferencesData  Optional encoded standalone planning preferences
    /// @param[in]  profileData      Optional encoded local profile containing legacy preferences
    ///
    /// @return     (LocalProfilePreferences) standalone, profile, or default preferences in that
    ///             order
    ///
    static func resolved(preferencesData: Data?, profileData: Data?) -> LocalProfilePreferences
    {
        if let preferencesData,
        let value = try? JSONDecoder().decode(LocalProfilePreferences.self, from: preferencesData)
        {
            return value
        }

        if let profileData, let profile = try? JSONDecoder().decode(LocalProfile.self, from: profileData)
        {
            return profile.preferences
        }

        return LocalProfilePreferences()
    }


    ///
    /// @fcn        PlanPreferencesStore.save(_:to:)
    /// @brief      Persist the supplied display preferences
    /// @details    Encodes the complete preference value before writing it to the configured
    ///             preferences key
    ///
    /// @param[in]  value     Value to normalize, encode, or save as described above
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (Void) no return value
    ///
    static func save(_ value: LocalProfilePreferences, to defaults: UserDefaults = .standard)
    {
        guard let data = try? JSONEncoder().encode(value) else
        {
            return
        }

        defaults.set(data, forKey: key)
    }
}


///
/// New card layout store
///
/// @section    Purpose
///     Stores the layout copied into new Cards on this device
///
enum NewCardLayoutStore
{
    private static let key = "Plenact.NewCardLayout.v1"         /* Device preference key */

    ///
    /// @fcn        NewCardLayoutStore.load(from:)
    /// @brief      Load and validate the saved default Card layout
    /// @details    Load and validate the saved default Card layout
    ///
    /// @param[in]  defaults  Preferences domain supplying the saved values
    ///
    /// @return     (CardSectionLayout?) result produced from the current inputs and state
    ///
    static func load(from defaults: UserDefaults = .standard) -> CardSectionLayout?
    {
        guard let data = defaults.data(forKey: key) else
        {
            return nil
        }

        return try? JSONDecoder().decode(CardSectionLayout.self, from: data)
    }


    ///
    /// @fcn        NewCardLayoutStore.save(_:to:)
    /// @brief      Save the default Card layout for future items
    /// @details    Save the default Card layout for future items
    ///
    /// @param[in]  layout    Layout supplied to this operation
    /// @param[in]  defaults  Preferences domain supplying the saved values
    ///
    /// @return     (Bool) whether the operation or eligibility check succeeds
    ///
    static func save(_ layout: CardSectionLayout, to defaults: UserDefaults = .standard) -> Bool
    {
        if layout == CardSectionLayout()
        {
            defaults.removeObject(forKey: key)
            return true
        }

        guard let data = try? JSONEncoder().encode(layout) else
        {
            return false
        }

        defaults.set(data, forKey: key)
        return true
    }
}

/// Only the separately confirmed device reset uses this path. The marker is outside
/// the workspace so interrupted deletion resumes before normal startup recovery.
extension FullMonthExampleStore {
    ///
    /// @fcn        FullMonthExampleStore.removalMarker
    /// @brief      Resolve removal marker for FullMonthExampleStore
    /// @details    Uses `root.deletingLastPathComponent`
    ///
    /// @return     (URL) removal marker
    ///
    private var removalMarker: URL {
        root.deletingLastPathComponent().appendingPathComponent("PlenactRemovalPending")
    }

    ///
    /// @fcn        FullMonthExampleStore.removalPending
    /// @brief      Check the removal pending condition for FullMonthExampleStore
    /// @details    Evaluates `FileManager.default.fileExists(atPath: removalMarker.path)`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var removalPending: Bool { FileManager.default.fileExists(atPath: removalMarker.path) }

    ///
    /// @fcn        FullMonthExampleStore.beginRemoval
    /// @brief      Begin removal for FullMonthExampleStore
    /// @details    Requires `!hasUserData, !needsRecovery` before continuing
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Reports `CocoaError`
    ///
    func beginRemoval() throws {
        guard !hasUserData, !needsRecovery else {
            throw CocoaError(.fileWriteNoPermission)
        }
        try Data("confirmed".utf8).write(to: removalMarker, options: .atomic)
    }


    ///
    /// @fcn        FullMonthExampleStore.finishRemoval(defaults:inbox:)
    /// @brief      Finish removal for FullMonthExampleStore
    /// @details    Requires `removalPending, !hasUserData, !needsRecovery` before continuing
    ///
    /// @param[in]  defaults  Preference store to read or update
    /// @param[in]  inbox     Inbox (URL?)
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Reports `CocoaError`
    ///
    @MainActor
    func finishRemoval(defaults: UserDefaults, inbox: URL?) throws {
        guard removalPending, !hasUserData, !needsRecovery else {
            throw CocoaError(.fileWriteNoPermission)
        }
        let folders = ["CardAttachments", "ProfileAvatars"].map { documents.appendingPathComponent($0) }
        let files = ["PlenactPayloads-v1", "PlenactCollectionBackgrounds", "PlenactStudioArtwork",
                     "Inspirations.json", "InspirationMedia", "ReminderHistory", "PlenactPortableTest", "PlenactMigration"]
            .map { support.appendingPathComponent($0) }
        for url in folders + files + [root] + [inbox].compactMap({ $0 }) {
            do { try FileManager.default.removeItem(at: url) }
            catch let error as CocoaError where error.code == .fileNoSuchFile { continue }
        }
        // Preserve platform preferences just as the example workspace switch does.

        ///
        /// @fcn        FullMonthExampleStore.finishRemoval.appOwned(_:)
        /// @brief      Check the app owned condition for finishRemoval
        /// @details    Uses `key.hasPrefix` and `LegacyStoreValidation.includes`
        ///
        /// @param[in]  key  Lookup key
        ///
        /// @return     (Bool) Whether the condition holds
        ///
        func appOwned(_ key: String) -> Bool {
            key.hasPrefix("Plenact.") || LegacyStoreValidation.includes(key)
        }


        let retained = (defaults.persistentDomain(forName: domainName) ?? [:]).filter { !appOwned($0.key) }
        defaults.setPersistentDomain(retained, forName: domainName)
        guard defaults.synchronize(),
              defaults.persistentDomain(forName: domainName)?.keys.contains(where: appOwned) != true
        else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.removeItem(at: removalMarker)
    }
}
