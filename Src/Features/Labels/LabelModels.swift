// -------------------------------------------------------------------------------------------------
// @file       LabelModels.swift
// @brief      Reusable label identities, catalog storage, and chip presentation
// @details    Defines categorized labels, stable Card assignment IDs, a serializable color palette,
//             and device-local catalog persistence. Provides compact SwiftUI chips while keeping
//             label names and category ownership in the catalog rather than each Card
//
// -------------------------------------------------------------------------------------------------
import Foundation
import SwiftUI


// -------------------------------------- MARK: - Label Color ---------------------------------- //


///
/// Keep existing names on disk and store custom sRGB values as canonical #RRGGBB strings.
///
/// @section    Purpose
///     Represent the colors available for labeling Cards
///
struct KanbanLabelColor: RawRepresentable, Hashable, CaseIterable, Identifiable, Codable
{
    let rawValue: String
    let rgb: ProfileColor

    ///
    /// @fcn        KanbanLabelColor.id
    /// @brief      Identify KanbanLabelColor values
    /// @details    Returns `rawValue`
    ///
    /// @return     (String) id
    ///
    var id: String { rawValue }

    ///
    /// @fcn        KanbanLabelColor.isCustom
    /// @brief      Check whether KanbanLabelColor is custom
    /// @details    Uses `rawValue.hasPrefix`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var isCustom: Bool { rawValue.hasPrefix("#") }

    ///
    /// @fcn        KanbanLabelColor.title
    /// @brief      Resolve title for KanbanLabelColor
    /// @details    Returns `isCustom ? rawValue : rawValue.capitalized`
    ///
    /// @return     (String) title
    ///
    var title: String { isCustom ? rawValue : rawValue.capitalized }

    ///
    /// @fcn        KanbanLabelColor.color
    /// @brief      Resolve color for KanbanLabelColor
    /// @details    Returns `rgb.color`
    ///
    /// @return     (Color) color
    ///
    var color: Color { rgb.color }

    static let mint = Self("mint", 0.17, 0.72, 0.55)
    static let yellow = Self("yellow", 0.91, 0.79, 0.13)
    static let orange = Self("orange", 0.96, 0.55, 0.10)
    static let coral = Self("coral", 0.91, 0.37, 0.32)
    static let pink = Self("pink", 0.88, 0.38, 0.66)
    static let purple = Self("purple", 0.57, 0.32, 0.76)
    static let blue = Self("blue", 0.20, 0.48, 0.88)
    static let green = Self("green", 0.20, 0.60, 0.37)
    static let red = Self("red", 0.78, 0.22, 0.21)
    static let gray = Self("gray", 0.43, 0.46, 0.50)
    static let allCases: [Self] = [.mint, .yellow, .orange, .coral, .pink, .purple, .blue, .green, .red, .gray]

    ///
    /// @fcn        KanbanLabelColor.init(_:_:_:_:)
    /// @brief      Initialize KanbanLabelColor
    /// @details    Sets `rawValue` and `rgb` before returning
    ///
    /// @param[in]  name   Name to use
    /// @param[in]  red    Red (Double)
    /// @param[in]  green  Green (Double)
    /// @param[in]  blue   Blue (Double)
    ///
    /// @return     (KanbanLabelColor) Initialized instance
    ///
    private init(_ name: String, _ red: Double, _ green: Double, _ blue: Double)
    {
        rawValue = name
        rgb = ProfileColor(red: red, green: green, blue: blue)
    }


    ///
    /// @fcn        KanbanLabelColor.init(custom:)
    /// @brief      Initialize KanbanLabelColor
    /// @details    Sets `rawValue` and `rgb` before returning
    ///
    /// @param[in]  custom  Custom (ProfileColor)
    ///
    /// @return     (KanbanLabelColor) Initialized instance
    ///
    init(custom: ProfileColor)
    {
        rawValue = custom.hexString
        rgb = ProfileColor(rgbHex: rawValue) ?? custom
    }


    ///
    /// @fcn        KanbanLabelColor.init(rawValue:)
    /// @brief      Initialize KanbanLabelColor
    /// @details    Uses `Self.allCases.first`
    ///
    /// @param[in]  rawValue  Raw value (String)
    ///
    /// @return     (KanbanLabelColor?) Initialized instance or nil if initialization fails
    ///
    init?(rawValue: String)
    {
        if let preset = Self.allCases.first(where: { $0.rawValue == rawValue }) {
            self = preset
        } else if rawValue.first == "#", rawValue.count == 7, let value = ProfileColor(rgbHex: rawValue) {
            self.init(custom: value)
        } else { return nil }
    }


    ///
    /// @fcn        KanbanLabelColor.previewPreset
    /// @brief      The v1 preview accepts only palette names. Keep the native catalog pending for
    ///             exact recovery
    /// @details    Requires `isCustom` before continuing
    ///
    /// @return     (Self) preview preset
    ///
    var previewPreset: Self
    {
        guard isCustom else { return self }

        ///
        /// @fcn        KanbanLabelColor.previewPreset.distance(_:)
        /// @brief      Resolve distance for previewPreset
        /// @details    Sets `r`, `g` and `b` before returning
        ///
        /// @param[in]  preset  Preset (Self)
        ///
        /// @return     (Double) distance
        ///
        func distance(_ preset: Self) -> Double {
            let r = preset.rgb.red - rgb.red
            let g = preset.rgb.green - rgb.green
            let b = preset.rgb.blue - rgb.blue
            return r * r + g * g + b * b
        }


        return Self.allCases.min { distance($0) < distance($1) } ?? .gray
    }
}


// -------------------------------------- MARK: - Label Category ------------------------------- //


///
/// Represents a named group in the reusable label library
///
/// @section    Purpose
///     Organize labels into browseable categories such as Work, Home, or Finance
///
/// @note       Labels refer to categories using the stable category ID
///
struct KanbanLabelCategory: Identifiable, Hashable, Codable
{
    let id:   String    /* Stable category identity  */
    var name: String    /* User-facing category name */
}


// -------------------------------------- MARK: - Label Model ---------------------------------- //


///
/// Represents one reusable label in the shared catalog
///
/// @section    Purpose
///     Keep a label's stable identity, display name, category, and palette color in one definition
///
/// @note       Cards store the label ID rather than copying these presentation values
///
struct KanbanLabel: Identifiable, Hashable, Codable
{
    let id:         String              /* Stable label identity           */
    var name:       String              /* User-facing label name          */
    var categoryID: String              /* Stable owning-category identity */
    var color:      KanbanLabelColor    /* Persisted palette selection     */
    /// A nil parent preserves existing labels, including names with literal periods.
    var parentID: String? = nil

}


// -------------------------------------- MARK: - Label Library -------------------------------- //


///
/// Owns the reusable label definitions and their categories
///
/// @section    Purpose
///     Supply a shared catalog that cards can reference by stable label ID
///
struct LabelLibrary: Hashable, Codable
{
    static let brewLabels: [KanbanLabel] = [
        KanbanLabel(id: "brew-possibility", name: "Possibilities", categoryID: "plenact-brew", color: .yellow),
        KanbanLabel(id: "brew-idea", name: "Incubating ideas", categoryID: "plenact-brew", color: .mint),
        KanbanLabel(id: "brew-interrupted", name: "Interrupted ambitions", categoryID: "plenact-brew", color: .purple),
        KanbanLabel(id: "brew-complex", name: "Complicated pursuits", categoryID: "plenact-brew", color: .blue),
        KanbanLabel(id: "brew-desire", name: "Personal desires", categoryID: "plenact-brew", color: .coral),
        KanbanLabel(id: "brew-rediscovery", name: "Rediscoveries", categoryID: "plenact-brew", color: .orange)
    ]

    ///
    /// @fcn        LabelLibrary.includingBrew
    /// @brief      Resolve including brew for LabelLibrary
    /// @details    Uses `categories.contains`, `copy.categories.insert` and
    ///             `Self.brewLabels.filter`
    ///
    /// @return     (LabelLibrary) including brew
    ///
    var includingBrew: LabelLibrary
    {
        var copy = self
        if !categories.contains(where: { $0.id == "plenact-brew" })
        {
            copy.categories.insert(KanbanLabelCategory(id: "plenact-brew", name: BrewSpace.title), at: 0)
        }
        copy.labels += Self.brewLabels.filter { candidate in !labels.contains { $0.id == candidate.id } }
        return copy
    }

    static let dayAreaLabels: [KanbanLabel] = [                                         /* Day area labels */
        KanbanLabel(id: "day-work", name: "Work", categoryID: "work", color: .blue),
        KanbanLabel(id: "day-health", name: "Health", categoryID: "health", color: .green),
        KanbanLabel(id: "day-personal", name: "Personal", categoryID: "casual", color: .purple),
        KanbanLabel(id: "day-home", name: "Home", categoryID: "home", color: .coral),
        KanbanLabel(id: "day-spirit", name: "Spirit", categoryID: "home", color: .orange)
    ]

    ///
    /// @fcn        LabelLibrary.includingDayAreas
    /// @brief      Resolve including day areas for LabelLibrary
    /// @details    Uses `copy.labels.contains`, `copy.categories.contains` and
    ///             `Self.starterCategories.first`
    ///
    /// @return     (LabelLibrary) including day areas
    ///
    var includingDayAreas: LabelLibrary         /* Including day areas */
    {
        var copy = self         /* Independent working copy */

        for label in Self.dayAreaLabels where !copy.labels.contains(where:
            {
                $0.id == label.id
            })
        {
            if !copy.categories.contains(where:
                {
                    $0.id == label.categoryID
                }),
            let category = Self.starterCategories.first(where:
                {
                    $0.id == label.categoryID
                })
            {
                copy.categories.append(category)
            }

            copy.labels.append(label)
        }

        return copy
    }

    private static let starterCategories = [            /* Starter categories */
        KanbanLabelCategory(id: "work", name: "Work"),
        KanbanLabelCategory(id: "health", name: "Health & Fitness"), KanbanLabelCategory(id:
            "casual", name:
            "Casual"
        ),
        KanbanLabelCategory(id: "home", name: "Home")
    ]
    static let referenceCategory =                                                                      /* Reference category */
        KanbanLabelCategory(id: "plenact-reference", name: "Reference")
    static let referenceLabel    = KanbanLabel(                                                         /* Reference label    */
        id: "plenact-reference", name: "Reference", categoryID: "plenact-reference", color: .purple)

    ///
    /// @fcn        LabelLibrary.includingReference
    /// @brief      Keep the built-in tutorial label available without changing existing user labels
    /// @details    Uses `labels.contains`, `updated.categories.contains` and
    ///             `updated.categories.append`
    ///
    /// @return     (LabelLibrary) including reference
    ///
    var includingReference: LabelLibrary        /* Including reference */
    {
        guard
        !labels.contains(where:
            {
                $0.id == Self.referenceLabel.id || $0.name.caseInsensitiveCompare("Reference") == .orderedSame
            })
        else
        {
            return self
        }

        var updated = self      /* Edited value to publish */

        if !updated.categories.contains(where:
            {
                $0.id == Self.referenceCategory.id
            })
        {
            updated.categories.append(Self.referenceCategory)
        }

        updated.labels.append(Self.referenceLabel)
        return updated
    }

    ///
    /// @fcn        LabelLibrary.referenceLabelID
    /// @brief      Resolve reference label ID for LabelLibrary
    /// @details    Uses `labels.first`
    ///
    /// @return     (String) reference label ID
    ///
    var referenceLabelID: String        /* Reference label ID */
    {
        labels.first
        {
            $0.name.caseInsensitiveCompare("Reference") == .orderedSame
        }?.id ?? Self.referenceLabel.id
    }


    var categories: [KanbanLabelCategory]       /* Reusable label categories  */
    var labels:     [KanbanLabel]               /* Reusable label definitions */

    /// Stable IDs used to assign representative starter labels to sample cards
    static let starterLabelIDs = [                                      /* Label IDs used by deterministic SampleData */
            "work-scheduled", "work-deliverable", "work-onsite",
            "home-dinner", "home-relatives", "home-church",
            "finance-budget", "finance-bills",
            "health-fitness", "health-wellness",
            "leisure-hobby", "leisure-travel",
            "casual-social"
    ]

    /// Initial categories and reusable labels available on a fresh installation
    static let starter = LabelLibrary(          /* Initial categorized label catalog */
        categories: [
            KanbanLabelCategory(id: "work", name: "Work"),
            KanbanLabelCategory(id: "home", name: "Home"),
            KanbanLabelCategory(id: "finance", name: "Finance"),
            KanbanLabelCategory(id: "health", name: "Health & Fitness"),
            KanbanLabelCategory(id: "leisure", name: "Leisure"),
            KanbanLabelCategory(id: "casual", name: "Casual"),
            referenceCategory
        ],
        labels: [
            KanbanLabel(id: "work-scheduled", name: "Scheduled", categoryID: "work", color: .blue),
            KanbanLabel(id: "work-deliverable", name: "Deliverable", categoryID: "work", color: .orange),
            KanbanLabel(id: "work-onsite", name: "Onsite", categoryID: "work", color: .purple),
            KanbanLabel(id: "home-dinner", name: "Dinner", categoryID: "home", color: .coral),
            KanbanLabel(id: "home-relatives", name: "Relatives", categoryID: "home", color: .pink),
            KanbanLabel(id: "home-church", name: "Church", categoryID: "home", color: .green),
            KanbanLabel(id: "finance-budget", name: "Budget", categoryID: "finance", color: .mint),
            KanbanLabel(id: "finance-bills", name: "Bills", categoryID: "finance", color: .red),
            KanbanLabel(id: "health-fitness", name: "Fitness", categoryID: "health", color: .green),
            KanbanLabel(id: "health-wellness", name: "Wellness", categoryID: "health", color: .mint),
            KanbanLabel(id: "leisure-hobby", name: "Hobby", categoryID: "leisure", color: .purple),
            KanbanLabel(id: "leisure-travel", name: "Travel", categoryID: "leisure", color: .blue),
            KanbanLabel(id: "casual-social", name: "Social", categoryID: "casual", color: .yellow),
            referenceLabel
        ]
    )
}


// -------------------------------------- MARK: - Label Persistence ---------------------------- //


///
/// Loads and saves the shared label library on the current installation
///
/// @section    Purpose
///     Preserve reusable category and label definitions between app launches
///
/// @note       This local store does not synchronize the catalog across devices or users
///
enum LabelLibraryStore
{
    private static let storageKey = "Plenact.LabelLibrary.v1"           /* Versioned local catalog key */


    ///
    /// @fcn        LabelLibraryStore.load
    /// @brief      Load the saved label catalog
    /// @details    Decodes the local JSON snapshot and returns the starter catalog when no valid
    ///             saved catalog exists
    ///
    /// @return     (LabelLibrary) restored catalog or starter catalog
    ///
    /// @pre        UserDefaults may contain data encoded by this library format
    /// @post       Stored data is unchanged; callers receive a usable label library
    ///
    static func load() -> LabelLibrary
    {
        guard let data = UserDefaults.standard.data(forKey: storageKey),        /* Saved JSON catalog */
        let library = try? JSONDecoder().decode(LabelLibrary.self, from: data)
        else
        {                                                       /* Decoded catalog    */
            return LabelLibrary.starter.includingDayAreas
        }


        return library.includingReference.includingDayAreas
    }


    ///
    /// @fcn        LabelLibraryStore.save(_:)
    /// @brief      Save the current label catalog
    /// @details    Encodes the catalog as JSON and stores it under the versioned local key
    ///
    /// @param[in]  library  Categories and labels to persist
    ///
    /// @return     (Void) saves the encoded catalog when encoding succeeds
    ///
    /// @pre        library contains the current in-memory label definitions
    /// @post       A valid encoded snapshot is stored locally; encoding failure leaves prior data
    ///             unchanged
    ///
    static func save(_ library: LabelLibrary)
    {
        guard let data = try? JSONEncoder().encode(library) else
        {                                                               /* Encoded label catalog snapshot */
            return
        }


        UserDefaults.standard.set(data, forKey: storageKey)
    }
}


// -------------------------------------- MARK: - Label Chip ----------------------------------- //


///
/// Displays one compact colored label chip
///
/// @section    Purpose
///     Present a label name with its palette color in card summaries and details
///
struct KanbanLabelChip: View
{
    let label: KanbanLabel      /* Label displayed by the chip */

    ///
    /// @fcn        KanbanLabelChip.body
    /// @brief      Build the label chip presentation
    /// @details    Styles the label name with its color and a lightly tinted background
    ///
    /// @return     (some View) compact visual representation of the supplied label
    ///
    var body: some View         /* Kanban Label Chip layout    */
    {                           /* Colored reusable-label chip */
        HStack(spacing: 4) {
            if label.color.isCustom {
                Circle().fill(label.color.color).frame(width: 8, height: 8)
                    .overlay(Circle().strokeBorder(.secondary.opacity(0.45)))
            }
            Text(label.name)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .foregroundStyle(label.color.isCustom ? Color.primary : label.color.color)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(label.color.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}

///
/// A one-level index for browsing and filtering. Membership never changes the stored chip IDs.
///
/// @section    Purpose
///     Resolve direct and inherited label matches when filtering items
///
struct LabelMembership
{
    let ids: Set<String>
    let parents: [String: String]

    ///
    /// @fcn        LabelMembership.init(_:)
    /// @brief      Initialize LabelMembership
    /// @details    Uses `catalog.labels.map`, `catalog.labels.filter` and `catalog.labels`
    ///
    /// @param[in]  catalog  Catalog (LabelLibrary)
    ///
    /// @return     (LabelMembership) Initialized instance
    ///
    init(_ catalog: LabelLibrary)
    {
        ids = Set(catalog.labels.map(\.id))
        let roots = Set(catalog.labels.filter { $0.parentID == nil }.map(\.id))
        var map: [String: String] = [:]
        for label in catalog.labels
        {
            if let parent = label.parentID, roots.contains(parent) { map[label.id] = parent }
        }
        parents = map
    }


    ///
    /// @fcn        LabelMembership.matches(_:labelID:)
    /// @brief      Check whether LabelMembership matches
    /// @details    Uses `assigned.contains`
    ///
    /// @param[in]  assigned  Assigned ([String])
    /// @param[in]  labelID   Label ID (String)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func matches(_ assigned: [String], labelID: String) -> Bool
    {
        assigned.contains { $0 == labelID || parents[$0] == labelID }
    }
}

extension LabelLibrary
{
    ///
    /// @fcn        LabelLibrary.sublabel(named:under:color:)
    /// @brief      Keep full names on the labels so chips, search, and older readers show the same
    ///             path. Relationships always use IDs. A period in an existing label does not
    ///             create a relationship
    /// @details    Uses `input.trimmingCharacters`, `leaf.contains` and `labels.first`
    ///
    /// @param[in]  input     Input (String)
    /// @param[in]  parentID  Parent ID (String)
    /// @param[in]  color     Color to apply
    ///
    /// @return     (KanbanLabel) sublabel
    ///
    /// @throws     Reports `SublabelError.invalidName`, `SublabelError.missingParent` and
    ///             `SublabelError.conflict`
    ///
    mutating func sublabel(named input: String, under parentID: String, color: KanbanLabelColor) throws -> KanbanLabel
    {
        let leaf = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !leaf.isEmpty, !leaf.contains(".") else { throw SublabelError.invalidName }
        guard let parent = labels.first(where: { $0.id == parentID && $0.parentID == nil })
        else { throw SublabelError.missingParent }
        let name = parent.name + "." + leaf
        if let existing = labels.first(where: { $0.parentID == parentID && $0.name.caseInsensitiveCompare(name) == .orderedSame })
        { return existing }
        guard !labels.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame })
        else { throw SublabelError.conflict }
        let label = KanbanLabel(id: UUID().uuidString, name: name, categoryID: parent.categoryID,
                                color: color, parentID: parent.id)
        labels.append(label)
        return label
    }


    ///
    /// Sublabel error for LabelLibrary
    ///
    /// @section    Purpose
    ///     Explain why a proposed sublabel cannot be added
    ///
    enum SublabelError: LocalizedError
    {
        case invalidName, missingParent, conflict

        ///
        /// @fcn        LabelLibrary.SublabelError.errorDescription
        /// @brief      Describe the failure to the user
        /// @details    Maps each case to its error description, including `invalidName`,
        ///             `missingParent` and `conflict`
        ///
        /// @return     (String?) error description when available
        ///
        var errorDescription: String?
        {
            switch self
            {
            case .invalidName: "Enter a sublabel name without periods."
            case .missingParent: "Choose an available top-level label."
            case .conflict: "Another label already uses that full name. Choose a different name."
            }
        }
    }

    ///
    /// @fcn        LabelLibrary.groupedLabels
    /// @brief      Resolve grouped labels for LabelLibrary
    /// @details    Uses `labels.filter`, `roots.map` and `roots.flatMap`
    ///
    /// @return     ([KanbanLabel]) grouped labels
    ///
    var groupedLabels: [KanbanLabel]
    {
        let children = Dictionary(grouping: labels.filter { $0.parentID != nil }, by: \.parentID)
        let roots = labels.filter { $0.parentID == nil }
        let known = Set(roots.map(\.id))
        return roots.flatMap { [$0] + (children[$0.id] ?? []) }
            + labels.filter { label in label.parentID.map { !known.contains($0) } ?? false }
    }
}
