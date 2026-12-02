// --------------------------------------------------------------------------------------------------
// @file       LocalProfileStore.swift
// @brief      Device-local profile, avatar files, and planning preference storage
// @details    Loads and saves optional local identity, retains avatar photo files separately from
//             Codable profile data, and exposes planning preferences before a profile exists.
//             Profile removal does not delete workspace collections, labels, or Card attachments
//
// --------------------------------------------------------------------------------------------------
import Foundation


// -------------------------------------- MARK: - Profile Store -------------------------------- //


///
/// Loads, saves, and removes the local profile on the current installation
///
/// @section    Purpose
///     Isolate local profile persistence from authentication, credentials, network access, and
///     the app's Board data
///
/// @note   Removing the profile never removes Board, label, or attachment data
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
    /// @brief      Save the complete local profile snapshot
    /// @details    Replaces only the profile preference value after successful encoding
    ///
    /// @param[in]  profile   Local identity and personalization to store
    /// @param[in]  defaults  Preference store receiving encoded profile data
    ///
    /// @return     (Void) persists the profile when encoding succeeds
    ///
    /// @pre        profile contains valid local-only values
    /// @post       Existing Board and feature persistence remains unchanged
    ///
    static func save(_ profile: LocalProfile, to defaults: UserDefaults = .standard)
    {
        guard let data = try? JSONEncoder().encode(profile) else
        {                                                               /* Encoded profile snapshot */
            return
        }


        defaults.set(data, forKey: storageKey)
        PlanPreferencesStore.save(profile.preferences, to: defaults)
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
    /// @fcn        ProfileAvatarPhotoStore.directory()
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

        try data.write(to: directory().appendingPathComponent(fileName), options: .atomic)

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
    /// @fcn        PlanPreferencesStore.load
    /// @brief      Load display preferences without creating new storage
    /// @details    Prefers standalone planning preferences, falls back to saved profile preferences for legacy
    ///             installations, and uses established defaults only when neither record is readable
    ///
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (LocalProfilePreferences) decoded display preferences, or the established defaults when
    ///             unavailable
    ///
    static func load(from defaults: UserDefaults = .standard) -> LocalProfilePreferences
    {
        resolved(
            preferencesData: defaults.data(forKey: key),
            profileData: defaults.data(forKey: LocalProfileStore.storageKey))
    }


    ///
    /// @fcn        PlanPreferencesStore.resolved
    /// @brief      Resolve display preferences consistently from observed or stored records
    /// @details    A readable standalone record takes precedence, including an explicitly disabled shortcut.
    ///             Otherwise reads the legacy profile's preferences; missing or unreadable records use defaults.
    ///             Resolution never writes or migrates either record
    ///
    /// @param[in]  preferencesData  Optional encoded standalone planning preferences
    /// @param[in]  profileData      Optional encoded local profile containing legacy preferences
    ///
    /// @return     (LocalProfilePreferences) standalone, profile, or default preferences in that order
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
    /// @fcn        PlanPreferencesStore.save
    /// @brief      Persist the supplied display preferences
    /// @details    Encodes the complete preference value before writing it to the configured preferences key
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


/// @section Purpose
///     Stores the layout copied into new Cards on this device
enum NewCardLayoutStore
{
    private static let key = "Plenact.NewCardLayout.v1"         /* Device preference key */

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

    /// @fcn        NewCardLayoutStore.save(_:to:)
    /// @brief      Save the default Card layout for future items
    /// @details    Save the default Card layout for future items
    ///
    /// @param[in]  layout  Layout supplied to this operation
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
