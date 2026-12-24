// -------------------------------------------------------------------------------------------------
// @file       DevelopmentSavedPlaces.swift
// @brief      Development defaults for saved places
// @details    Reads optional local place definitions for development builds
//
// -------------------------------------------------------------------------------------------------

// Optional local development defaults never participate in Release profile creation.
import Foundation

///
/// Development saved places
///
/// @section    Purpose
///     Supply optional saved addresses during local development
///
enum DevelopmentSavedPlaces
{
    ///
    /// @fcn        DevelopmentSavedPlaces.applying(to:isNew:bundle:)
    /// @brief      Resolve applying for DevelopmentSavedPlaces
    /// @details    Uses `bundle.url`, `configuration.matches` and `photo.isEmpty`
    ///
    /// @param[in]  profile  Profile (LocalProfile)
    /// @param[in]  isNew    Is new (Bool)
    /// @param[in]  bundle   Bundle (Bundle)
    ///
    /// @return     (LocalProfile) applying
    ///
    static func applying(to profile: LocalProfile, isNew: Bool, bundle: Bundle = .main) -> LocalProfile
    {
        #if DEBUG
        guard let url = bundle.url(forResource: "PlenactDevelopmentPlaces", withExtension: "json"),
              let bytes = try? Data(contentsOf: url),
              let configuration = try? JSONDecoder().decode(Configuration.self, from: bytes)
        else { return profile }
        var updated = applying(configuration, to: profile, isNew: isNew)
        if isNew, configuration.version == 1, configuration.matches(profile.displayName),
           profile.avatarPhotoFileName == nil,
           let encoded = configuration.avatarPhotoBase64,
           let photo = Data(base64Encoded: encoded), !photo.isEmpty
        {
            updated.avatarPhotoFileName = try? ProfileAvatarPhotoStore.save(photo)
        }
        return updated
        #else
        return profile
        #endif
    }


    ///
    /// @fcn        DevelopmentSavedPlaces.applyingLocations(to:profile:bundle:)
    /// @brief      Resolve applying locations for DevelopmentSavedPlaces
    /// @details    Uses `bundle.url`
    ///
    /// @param[in]  template  Template (PlanningRoutineTemplate)
    /// @param[in]  profile   Profile (LocalProfile?)
    /// @param[in]  bundle    Bundle (Bundle)
    ///
    /// @return     (PlanningRoutineTemplate) applying locations
    ///
    static func applyingLocations(to template: PlanningRoutineTemplate, profile: LocalProfile?,
                                  bundle: Bundle = .main) -> PlanningRoutineTemplate
    {
        #if DEBUG
        guard let url = bundle.url(forResource: "PlenactDevelopmentPlaces", withExtension: "json"),
              let bytes = try? Data(contentsOf: url),
              let configuration = try? JSONDecoder().decode(Configuration.self, from: bytes)
        else { return template }
        return applyingLocations(configuration, to: template, profile: profile)
        #else
        return template
        #endif
    }


    #if DEBUG
    ///
    /// Configuration for DevelopmentSavedPlaces
    ///
    /// @section    Purpose
    ///     Decode versioned development defaults and their named places
    ///
    struct Configuration: Decodable
    {
        var version: Int
        var profileName: String
        var places: [Place]
        var avatarPhotoBase64: String? = nil
        var profileAliases: [String]? = nil
        var templatePlaces: [String: String]? = nil
        var templateAddresses: [String: String]? = nil

        ///
        /// @fcn        DevelopmentSavedPlaces.Configuration.matches(_:)
        /// @brief      Check whether Configuration matches
        /// @details    Uses `nameKey`
        ///
        /// @param[in]  name  Name to use
        ///
        /// @return     (Bool) Whether the condition holds
        ///
        func matches(_ name: String) -> Bool
        {
            ([profileName] + (profileAliases ?? [])).contains { !nameKey($0).isEmpty && nameKey($0) == nameKey(name) }
        }
    }

    ///
    /// Place for DevelopmentSavedPlaces
    ///
    /// @section    Purpose
    ///     Pair a development place name with its address
    ///
    struct Place: Decodable
    {
        var name: String
        var address: String
    }

    ///
    /// @fcn        DevelopmentSavedPlaces.applying(_:to:isNew:)
    /// @brief      Seed only the first saved profile, never edits or an intentionally emptied
    ///             collection
    /// @details    Requires `places.allSatisfy(\.isValid)` before continuing
    ///
    /// @param[in]  configuration  Configuration (Configuration)
    /// @param[in]  profile        Profile (LocalProfile)
    /// @param[in]  isNew          Is new (Bool)
    ///
    /// @return     (LocalProfile) applying
    ///
    static func applying(_ configuration: Configuration, to profile: LocalProfile, isNew: Bool) -> LocalProfile
    {
        guard isNew, profile.savedPlaces?.isEmpty != false, configuration.version == 1,
              configuration.matches(profile.displayName),
              !configuration.places.isEmpty else { return profile }
        let places = configuration.places.map { SavedPlace(name: $0.name, address: $0.address).normalized }
        guard places.allSatisfy(\.isValid) else { return profile }
        var updated = profile
        updated.savedPlaces = places
        return updated
    }


    ///
    /// @fcn        DevelopmentSavedPlaces.nameKey(_:)
    /// @brief      Resolve name key for DevelopmentSavedPlaces
    /// @details    Uses `value.split`
    ///
    /// @param[in]  value  Input value
    ///
    /// @return     (String) name key
    ///
    private static func nameKey(_ value: String) -> String
    {
        value.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }


    ///
    /// @fcn        DevelopmentSavedPlaces.applyingLocations(_:to:profile:)
    /// @brief      Personalize the Jmr source copy before identity/date remapping, never a retained
    ///             week
    /// @details    Uses `configuration.matches`,
    ///             `PlanningRoutineLibrary.jmr.collection.lists.flatMap` and
    ///             `result.collection.lists.indices`
    ///
    /// @param[in]  configuration  Configuration (Configuration)
    /// @param[in]  template       Template (PlanningRoutineTemplate)
    /// @param[in]  profile        Profile (LocalProfile?)
    ///
    /// @return     (PlanningRoutineTemplate) applying locations
    ///
    static func applyingLocations(_ configuration: Configuration, to template: PlanningRoutineTemplate,
                                  profile: LocalProfile?) -> PlanningRoutineTemplate
    {
        guard configuration.version == 1, template.id == PlanningRoutineLibrary.jmrID,
              template.kind == .week, let profile, configuration.matches(profile.displayName)
        else { return template }
        let bundled = Dictionary(uniqueKeysWithValues:
            PlanningRoutineLibrary.jmr.collection.lists.flatMap(\.cards).map { ($0.id, $0) })
        let places = profile.savedPlaces ?? []
        var result = template
        for list in result.collection.lists.indices
        {
            for index in result.collection.lists[list].cards.indices
            {
                var card = result.collection.lists[list].cards[index]
                guard !card.isSectionDivider, !card.isEditingLocked else { continue }
                let title = nameKey(card.word)
                let placeName = configuration.templatePlaces?.first { nameKey($0.key) == title }?.value
                let place = placeName.flatMap { label in places.first { nameKey($0.name) == nameKey(label) && $0.isValid } }
                let direct = configuration.templateAddresses?.first { nameKey($0.key) == title }?.value
                guard let address = CardLocation.normalized(place?.address ?? direct) else { continue }
                let original = bundled[card.id]
                let defaults = CardLocationChoices.values(active: original?.location,
                    alternatives: original?.locationOptions ?? [])
                let current = CardLocationChoices.values(active: card.location,
                    alternatives: card.locationOptions ?? [])
                // Empty and bundled-example locations are defaults; custom addresses stay authored.
                guard current.allSatisfy({ value in defaults.contains {
                    $0.caseInsensitiveCompare(value) == .orderedSame
                } }) else { continue }
                CardLocationChoices.apply(active: address, alternatives: [], to: &card)
                result.collection.lists[list].cards[index] = card
            }
        }
        return result
    }
    #endif
}
