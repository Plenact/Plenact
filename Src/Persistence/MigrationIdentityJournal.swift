// -------------------------------------------------------------------------------------------------
// @file       MigrationIdentityJournal.swift
// @brief      Durable source-qualified identities for repeatable local migration
// @details    Supported User Data Model versions: 1.0 base and 1.1 appearance metadata. Private
//             journal formats 1/2/3; targetModelVersion retains its legacy meaning of base Model
//             1.0. The journal is neither a server record, an account credential nor a sync
//             operation
//
// -------------------------------------------------------------------------------------------------
import Foundation


///
/// Identifies legacy content without confusing another owner's matching numeric identifier
///
/// @section    Purpose
///     Preserve source provenance independently from titles, list positions and account display
///     names
///
struct MigrationSourceIdentity: Codable, Hashable
{
    let recordType:    String           /* Canonical target record type                       */
    let owner:         String           /* Stable source-owner namespace, never display text  */
    let legacyID:      String           /* Original identifier represented without coercion   */
    let discriminator: String?          /* Source creation discriminator where actually known */
}


///
/// Associates one qualified source identity with a stable portable UUID
///
/// @section    Purpose
///     Retain the same mapping across retries, restarts and explicit export copies
///
struct MigrationIdentityEntry: Codable, Equatable
{
    let source: MigrationSourceIdentity         /* Exact source provenance  */
    let target: UUID                            /* Stable portable identity */
}


///
/// Persistent local migration journal, explicitly unlinked to a verified cloud owner
///
/// @section    Purpose
///     Allocate stable identities before conversion without pretending a local profile is an
///     account
///
struct MigrationIdentityJournal: Codable
{
    private(set) var formatVersion:        Int                          /* Local journal format, independent of Model 1.0   */
    let targetModelVersion:   String                                    /* Explicit portable definition target              */
    let sourceInstallationID: UUID                                      /* Durable source-installation namespace            */
    let previewWorkspaceID:   UUID                                      /* Local preview only; not server-owned workspace   */
    private(set) var entries: [MigrationIdentityEntry]                  /* Retained mappings; removed source entries remain */
    private var targets: [MigrationSourceIdentity: UUID] = [:]          /* Rebuilt local lookup; never serialized           */


    ///
    /// Exact on-disk journal fields; the lookup cache is derived only
    ///
    /// @section    Purpose
    ///     Keep durable provenance independent of transient migration performance state
    ///
    private enum CodingKeys: String, CodingKey
    {
        case formatVersion, targetModelVersion, sourceInstallationID, previewWorkspaceID, entries
    }


    ///
    /// Stable migration failures never authorize replacing a corrupt or incompatible journal
    ///
    /// @section    Purpose
    ///     Fail closed when retry identities cannot be trusted
    ///
    enum Failure: Error
    {
        case unsupported, corrupt, invalidSource, conflictingWrite, unsafePath
    }


    ///
    /// @fcn        MigrationIdentityJournal.init
    /// @brief      Create an unpersisted source namespace for a genuinely new migration
    /// @details    Sets `formatVersion`, `targetModelVersion` and `sourceInstallationID` before
    ///             returning
    ///
    /// @return     (MigrationIdentityJournal) An empty journal with fresh local-only UUIDs
    ///
    init()
    {
        formatVersion = 2
        targetModelVersion = "1.0"
        sourceInstallationID = UUID()
        previewWorkspaceID = UUID()
        entries = []
    }


    ///
    /// @fcn        MigrationIdentityJournal.resolve(_:)
    /// @brief      Reuse an exact qualified identity or allocate it once
    /// @details    Owner/creation changes remain distinct. Callers retain a stable owner through
    ///             moves
    ///
    /// @param[in]  source  Original qualified identity
    ///
    /// @return     (UUID) Stable target UUID
    ///
    /// @throws     Invalid or unsupported identity kinds
    ///
    mutating func resolve(_ source: MigrationSourceIdentity) throws -> UUID
    {
        try Self.validate(source)
        if source.recordType.hasPrefix("nested_")
        {
            formatVersion = max(formatVersion, 2)
        }
        if ["workspace_appearance", "artwork_library"].contains(source.recordType)
        {
            formatVersion = max(formatVersion, 3)
        }
        if targets.count != entries.count
        {
            guard Set(entries.map(\.source)).count == entries.count else
            {
                throw Failure.corrupt
            }

            targets = Dictionary(uniqueKeysWithValues: entries.map { ($0.source, $0.target) })
        }
        if let existing = targets[source]
        {
            return existing
        }

        let target = UUID()     /* Target under consideration */

        entries.append(MigrationIdentityEntry(source: source, target: target))

        targets[source] = target

        return target
    }


    ///
    /// @fcn        MigrationIdentityJournal.validate(_:)
    /// @brief      Check a qualified identity without allocating or searching mappings
    /// @details    Uses `types.contains`
    ///
    /// @param[in]  source  Original provenance key
    ///
    /// @return     (Void) Void for a supported bounded identity
    ///
    /// @throws     Invalid source errors
    ///
    private static func validate(_ source: MigrationSourceIdentity) throws
    {
        let types: Set<String> =                                                /* Supported record types */
            ["account", "workspace", "collection", "list", "card", "label",
            "label_category", "calendar_week", "calendar_index", "daily_plan", "weekly_review",
            "periodic_review", "planning_template", "template_library", "review_rhythm", "asset",
            "content_selection", "user_profile", "user_preferences", "studio_settings",
                "studio_artwork",
            "today_shortcuts", "workspace_display_preferences", "unavailable_reference",
                "workspace_appearance",
                "artwork_library",
            "nested_checklist", "nested_checklist_item", "nested_action_detail", "nested_comment",
            "nested_reaction", "nested_attachment", "nested_history", "nested_assignee"]

        guard types.contains(source.recordType), !source.owner.isEmpty,
              source.owner.utf8.count <= 4096, source.legacyID.utf8.count <= 4096,
              (source.discriminator?.utf8.count ?? 0) <= 4096 else
        {
            throw Failure.invalidSource
        }
    }


    ///
    /// @fcn        MigrationIdentityJournal.encoded
    /// @brief      Preserve the entire journal in a deterministic JSON representation
    /// @details    Uses `encoder.encode`
    ///
    /// @return     (Data) UTF-8 journal bytes with stable key order
    ///
    /// @throws     Encoding failures
    ///
    func encoded() throws -> Data
    {
        let encoder = JSONEncoder()     /* JSON encoding configuration */

        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]

        return try encoder.encode(self)
    }


    ///
    /// @fcn        MigrationIdentityJournal.decode(_:)
    /// @brief      Validate retained journal structure, version and one-to-one mapping before use
    /// @details    Unknown fields/versions and colliding mappings are not silently dropped or reset
    ///
    /// @param[in]  data  Original journal bytes
    ///
    /// @return     (MigrationIdentityJournal) Validated journal
    ///
    /// @throws     Corrupt or unsupported journal errors
    ///
    static func decode(_ data: Data) throws -> MigrationIdentityJournal
    {
        guard data.count <= 32 * 1024 * 1024,
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(object.keys) == ["formatVersion", "targetModelVersion", "sourceInstallationID",
                  "previewWorkspaceID",
                  "entries"] else
        {
            throw Failure.corrupt
        }
        guard [1, 2, 3].contains(object["formatVersion"] as? Int ?? 0), object["targetModelVersion"] as? String ==
            "1.0"
         else
        {
            throw Failure.unsupported
        }
        guard let rawEntries = object["entries"] as? [[String: Any]], rawEntries.count <= 100_000 else
        {
            throw Failure.corrupt
        }
        for entry in rawEntries
        {
            guard Set(entry.keys) == ["source", "target"], let source = entry["source"] as? [String: Any],
                  Set(source.keys).isSubset(of: ["recordType", "owner", "legacyID", "discriminator"]),
                  ["recordType", "owner", "legacyID"].allSatisfy({ source[$0] is String }) else
            {
                throw Failure.corrupt
            }
        }

        let journal =                                                           /* Migration identity journal */
            try JSONDecoder().decode(MigrationIdentityJournal.self, from: data)

        guard Set(journal.entries.map(\.source)).count == journal.entries.count,
              Set(journal.entries.map(\.target)).count == journal.entries.count,
              !journal.entries.contains(where: { $0.target == journal.sourceInstallationID || $0.target == journal.previewWorkspaceID }),
              journal.sourceInstallationID != journal.previewWorkspaceID else
        {
            throw Failure.corrupt
        }

        let uuidPattern =                                                               /* UUID pattern */
            "^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$"

        for identifier in [journal.sourceInstallationID, journal.previewWorkspaceID] + journal.entries.map(\.target)
        {
            guard identifier.uuidString.lowercased().range(of: uuidPattern, options: .regularExpression) != nil else
            {
                throw Failure.corrupt
            }
        }
        for entry in journal.entries
        {
            guard journal.formatVersion >= 2 || !entry.source.recordType.hasPrefix("nested_") else
            {
                throw Failure.unsupported
            }
            guard journal.formatVersion >= 3 || !["workspace_appearance", "artwork_library"].contains(entry.source.recordType) else
            {
                throw Failure.unsupported
            }
            try validate(entry.source)
        }
        return journal
    }
}


///
/// Coordinates a private journal with exact-baseline compare before atomic replacement
///
/// @section    Purpose
///     Avoid resetting identities after corruption or overwriting another migration's newer mapping
///
@MainActor
enum MigrationIdentityStore
{
    ///
    /// @fcn        MigrationIdentityStore.read(at:)
    /// @brief      Read a private journal without supplying defaults for an existing corrupt file
    /// @details    Requires `attributes[.type] as? FileAttributeType != .typeSymbolicLink` before
    ///             continuing
    ///
    /// @param[in]  url  Journal location under the app's migration-support directory
    ///
    /// @return     (Data?) Exact original bytes, or nil only when genuinely absent
    ///
    /// @throws     Unsafe path or filesystem errors
    ///
    static func read(at url: URL) throws -> Data?
    {
        var current = url       /* Current operation snapshot */

        while current.path != "/"
        {
            if FileManager.default.fileExists(atPath: current.path)
            {
                let attributes =                                                        /* Attributed-text settings */
                    try FileManager.default.attributesOfItem(atPath: current.path)

                guard attributes[.type] as? FileAttributeType != .typeSymbolicLink else
                {
                    throw MigrationIdentityJournal.Failure.unsafePath
                }
            }
            else if (try? FileManager.default.destinationOfSymbolicLink(atPath: current.path)) != nil
            {
                throw MigrationIdentityJournal.Failure.unsafePath
            }
            current.deleteLastPathComponent()
        }
        guard FileManager.default.fileExists(atPath: url.path) else
        {
            return nil
        }

        let attributes =                                                /* Attributed-text settings */
            try FileManager.default.attributesOfItem(atPath: url.path)

        guard attributes[.type] as? FileAttributeType == .typeRegular,
              (attributes[.size] as? NSNumber)?.intValue ?? Int.max <= 32 * 1024 * 1024 else
        {
            throw MigrationIdentityJournal.Failure.corrupt
        }
        return try Data(contentsOf: url)
    }


    ///
    /// @fcn        MigrationIdentityStore.save(_:at:expected:)
    /// @brief      Persist mappings before exposing an export, retaining their expected baseline
    /// @details    This main-actor API is the app's only journal writer. Atomic replacement
    ///             protects interrupted writes; baseline comparison rejects stale writers within
    ///             that boundary
    ///
    /// @param[in]  journal   Fully prepared mapping journal
    /// @param[in]  url       Private destination
    /// @param[in]  expected  Original bytes or nil for first creation
    ///
    /// @return     (Void) Void once the complete new journal is persisted
    ///
    /// @throws     Conflict, structural validation or filesystem errors
    ///
    static func save(_ journal: MigrationIdentityJournal, at url: URL, expected: Data?) throws
    {
        guard try read(at: url) == expected else
        {
            throw MigrationIdentityJournal.Failure.conflictingWrite
        }

        let data = try journal.encoded()        /* Encoded or loaded bytes */

        _ = try MigrationIdentityJournal.decode(data)

        if let expected
        {
            let original =                                                                              /* Baseline before changes     */
                try MigrationIdentityJournal.decode(expected)
            let retained =                                                                              /* State retained for recovery */
                Dictionary(uniqueKeysWithValues: journal.entries.map { ($0.source, $0.target) })

            guard original.formatVersion <= journal.formatVersion,
                  original.sourceInstallationID == journal.sourceInstallationID,
                  original.previewWorkspaceID == journal.previewWorkspaceID,
                  original.entries.allSatisfy({ retained[$0.source] == $0.target }) else
            {
                throw MigrationIdentityJournal.Failure.conflictingWrite
            }
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        try data.write(to: url, options: [.atomic, .completeFileProtection])
    }
}


///
/// Bind native Cards to portable identities in one private workspace
///
/// @section    Purpose
///     Keep active assignments separate from the append-only migration journal. Only explicit
///     moves change a binding. Callers must supply a verified workspace before any live use.
///
struct ContinuityCardIndex: Codable
{
    let workspace: UUID
    private(set) var entries: [MigrationIdentityEntry] = []

    ///
    /// @fcn        ContinuityCardIndex.init(workspace:)
    /// @brief      Start an empty workspace-specific index
    /// @details    No local profile name participates in the namespace
    ///
    /// @param[in]  workspace  Expected private workspace
    ///
    /// @return     (ContinuityCardIndex) Empty bindings
    ///
    init(workspace: UUID) {
        self.workspace = workspace
    }


    ///
    /// @fcn        ContinuityCardIndex.source(owner:id:created:)
    /// @brief      Qualify a numeric Card using the existing migration convention
    /// @details    Reject unknown creation times until a legacy identity is verified
    ///
    /// @param[in]  owner    Native collection identity
    /// @param[in]  id       Native Card number
    /// @param[in]  created  Original creation instant
    ///
    /// @return     (MigrationSourceIdentity) Stable local source
    ///
    /// @throws     Missing or invalid creation time
    ///
    static func source(owner: UUID, id: Int, created: Date?) throws -> MigrationSourceIdentity {
        guard let time = created?.timeIntervalSinceReferenceDate, time.isFinite else {
            throw MigrationIdentityJournal.Failure.invalidSource
        }
        return MigrationSourceIdentity(recordType: "card", owner: owner.uuidString.lowercased(),
                                       legacyID: String(id), discriminator: String(time))
    }


    ///
    /// @fcn        ContinuityCardIndex.bind(_:portable:)
    /// @brief      Reuse the exact saved binding or reserve a new UUID
    /// @details    Accept an existing verified portable identity only when unambiguous
    ///
    /// @param[in]  source    Owner-qualified Card
    /// @param[in]  portable  Optional existing identity for this workspace
    ///
    /// @return     (UUID) Portable Card identity
    ///
    /// @throws     Conflicting or invalid binding
    ///
    mutating func bind(_ source: MigrationSourceIdentity, portable: UUID? = nil) throws -> UUID {
        try Self.validate(source)
        if let entry = entries.first(where: { $0.source == source }) {
            guard portable == nil || portable == entry.target else { throw MigrationIdentityJournal.Failure.conflictingWrite }
            return entry.target
        }
        let target = portable ?? UUID()
        guard target != workspace, target.uuidString != "00000000-0000-0000-0000-000000000000", !entries.contains(where: { $0.target == target }) else {
            throw MigrationIdentityJournal.Failure.conflictingWrite
        }
        entries.append(MigrationIdentityEntry(source: source, target: target))
        return target
    }


    ///
    /// @fcn        ContinuityCardIndex.move(_:from:to:)
    /// @brief      Preserve one Card identity across an explicit collection transfer
    /// @details    Reject a stale original or occupied destination before changing the index
    ///
    /// @param[in]  target  Expected portable identity
    /// @param[in]  from    Current qualified source
    /// @param[in]  to      Destination using its new local number
    ///
    /// @return     (Void) Replace one binding
    ///
    /// @throws     Stale or conflicting move
    ///
    mutating func move(_ target: UUID, from: MigrationSourceIdentity, to: MigrationSourceIdentity) throws {
        try Self.validate(to)
        guard let i = entries.firstIndex(where: { $0.target == target && $0.source == from }),
              from.discriminator == to.discriminator,
              !entries.contains(where: { $0.source == to && $0.target != target }) else {
            throw MigrationIdentityJournal.Failure.conflictingWrite
        }
        entries[i] = MigrationIdentityEntry(source: to, target: target)
    }


    ///
    /// @fcn        ContinuityCardIndex.validate(_:)
    /// @brief      Verify the owner, local number and creation key
    /// @details    Accept only canonical migration source representations
    ///
    /// @param[in]  source  Candidate local identity
    ///
    /// @return     (Void) Validated Card identity
    ///
    /// @throws     Noncanonical source
    ///
    private static func validate(_ source: MigrationSourceIdentity) throws {
        guard let owner = UUID(uuidString: source.owner), let number = Int(source.legacyID),
              let time = Double(source.discriminator ?? ""), time.isFinite,
              try Self.source(owner: owner, id: number, created: Date(timeIntervalSinceReferenceDate: time)) == source else {
            throw MigrationIdentityJournal.Failure.invalidSource
        }
    }


    ///
    /// @fcn        ContinuityCardIndex.restore(_:workspace:)
    /// @brief      Verify a persisted index before accepting any of its identities
    /// @details    Reject wrong workspaces, duplicate sources and duplicate targets
    ///
    /// @param[in]  data       Encoded index
    /// @param[in]  workspace  Expected private workspace
    ///
    /// @return     (Self) Validated bindings
    ///
    /// @throws     Corrupt or mismatched index
    ///
    static func restore(_ data: Data, workspace: UUID) throws -> Self {
        let index = try JSONDecoder().decode(Self.self, from: data)
        guard index.workspace == workspace, Set(index.entries.map(\.source)).count == index.entries.count,
              Set(index.entries.map(\.target)).count == index.entries.count,
              !index.entries.contains(where: { $0.target == workspace || $0.target.uuidString == "00000000-0000-0000-0000-000000000000" }) else {
            throw MigrationIdentityJournal.Failure.corrupt
        }
        for entry in index.entries { try validate(entry.source) }
        return index
    }


    ///
    /// @fcn        ContinuityCardIndex.card(for:)
    /// @brief      Read an already bound Strike Plan link without allocating an identity
    /// @details    Unknown or stale links return nil so callers can block the export
    ///
    /// @param[in]  link  Native priority reference
    ///
    /// @return     (UUID?) Existing portable Card identity
    ///
    func card(for link: DailyPlanPriority) -> UUID? {
        guard let source = try? Self.source(owner: link.ownerID, id: link.cardID, created: link.sourceCreatedAt) else {
            return nil
        }
        return entries.first { $0.source == source }?.target
    }


    ///
    /// @fcn        ContinuityCardIndex.save(at:expected:)
    /// @brief      Write one private index only against its original disk snapshot
    /// @details    Serialize local callers on the main actor and reject lost identities
    ///
    /// @param[in]  url       Private file reserved for this workspace
    /// @param[in]  expected  Previously read bytes or nil for a new file
    ///
    /// @return     (Void) Replace the index atomically
    ///
    /// @throws     Stale, malformed or unreadable state
    ///
    @MainActor
    func save(at url: URL, expected: Data?) throws {
        guard try MigrationIdentityStore.read(at: url) == expected else {
            throw MigrationIdentityJournal.Failure.conflictingWrite
        }
        let bytes = try JSONEncoder().encode(self)
        guard bytes.count <= 32 * 1024 * 1024 else { throw MigrationIdentityJournal.Failure.corrupt }
        _ = try Self.restore(bytes, workspace: workspace)
        if let expected {
            let original = try Self.restore(expected, workspace: workspace)
            guard Set(original.entries.map(\.target)).isSubset(of: Set(entries.map(\.target))) else {
                throw MigrationIdentityJournal.Failure.conflictingWrite
            }
        }
        try bytes.write(to: url, options: [.atomic, .completeFileProtection])
    }


    ///
    /// @fcn        ContinuityCardIndex.checkLocalIdentity
    /// @brief      Exercise a synthetic Card without reading personal plans
    /// @details    Reopen encoded state and transfer the Card to a second collection
    ///
    /// @return     (Bool) Whether the original UUID survived
    ///
    /// @throws     Invalid synthetic identity or data
    ///
    static func checkLocalIdentity() throws -> Bool {
        let stamp = Date(timeIntervalSince1970: 1792843200)
        let first = try source(owner: UUID(), id: 1, created: stamp)
        let second = try source(owner: UUID(), id: 2, created: stamp)
        var index = Self(workspace: UUID())
        let id = try index.bind(first)
        try index.move(id, from: first, to: second)
        var saved = try restore(JSONEncoder().encode(index), workspace: index.workspace)
        return try saved.bind(second) == id
    }
}
