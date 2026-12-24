// -------------------------------------------------------------------------------------------------
// @file       MigrationContentValues.swift
// @brief      Explicit nested value conversion, references and source-precision evidence
// @details    Supported User Data Model versions: 1.0. Partial, local-only migration preview.
//             Original source bytes remain preserved; no cloud ownership or synchronization is
//             implied
//
// -------------------------------------------------------------------------------------------------
import Foundation


///
/// Carries resolved source ownership and preserves unresolved links explicitly
///
/// @section    Purpose
///     Keep nested conversion from guessing identity, missing media or historical authorship
///
@MainActor
final class MigrationContentValues
{
    var journal: MigrationIdentityJournal                       /* Candidate identities; saved only after the slice succeeds                   */
    var known: Set<String>                          = []        /* Canonical record IDs supplied by converted source records                   */
    var unavailable: [String: [String: Any]]        = [:]       /* Typed explicit unavailable-reference documents                              */
    var precisionEvidence: [[String: Any]]          = []        /* Original epoch values not exactly representable in ms                       */
    var usedNested: Set<String>                     = []        /* Used nested                                                                 */
    var attachmentTargets: [String: String]         = [:]       /* Attachment targets                                                          */
    var originalCards: [String: [String: Any]]      = [:]       /* Original cards                                                              */
    var cardTargets: [String: String]               = [:]       /* Original owner + numeric Card identity                                      */
    var assetTargets: [String: String]              = [:]       /* Export-only verified source-path aliases; normal migration uses its journal */
    var originalCollectionIDs: [String: String]     = [:]       /* Original collection i ds                                                    */
    var ownerScopesByCollection: [String: [String]] = [:]       /* Owner scopes by collection                                                  */
    var collectionTargets: [String: String]         = [:]       /* Original Collection UUID -> canonical UUID                                  */
    var calendarOwnerScopes: Set<String>            = []        /* Calendar owner scopes                                                       */
    var checklistWeekOverrides: [String: String]    = [:]       /* Checklist week overrides                                                    */
    var timeZoneID: String                                      /* Explicit caller-confirmed original timezone                                 */
    let mediaDigests: [String: String]                          /* Exact preserved-file identities                                             */


    ///
    /// Structured conversion failures remain visible in the partial preview report
    ///
    /// @section    Purpose
    ///     Refuse incompatible source instead of dropping fields or manufacturing values
    ///
    enum Failure: Error
    {
        case invalid(String), timezoneRequired, projectionConflict, duplicateIdentity, unsupportedField(String)
    }


    ///
    /// @fcn        MigrationContentValues.init(journal:timeZoneID:mediaDigests:)
    /// @brief      Initialize a conversion candidate with explicit source context
    /// @details    Sets `journal`, `timeZoneID` and `mediaDigests` during construction
    ///
    /// @param[in]  journal       Original durable identity mappings
    /// @param[in]  timeZoneID    Confirmed original timezone
    /// @param[in]  mediaDigests  Preserved media path/digest pairs
    ///
    /// @return     (MigrationContentValues) New uncommitted conversion context
    ///
    init(journal: MigrationIdentityJournal, timeZoneID: String, mediaDigests: [String: String])
    {
        self.journal = journal
        self.timeZoneID = timeZoneID
        self.mediaDigests = mediaDigests
    }


    ///
    /// @fcn        MigrationContentValues.object(_:)
    /// @brief      Encode a compatible native source value for explicit keyed mapping
    /// @details    Uses `JSONSerialization.jsonObject`, `encoder.encode` and `Failure.invalid`
    ///
    /// @param[in]  value  Actual natively decoded source
    ///
    /// @return     ([String: Any]) JSON object with epoch seconds for Date fields
    ///
    /// @throws     Native encoding/JSON errors
    ///
    static func object<T: Encodable>(_ value: T) throws -> [String: Any]
    {
        let encoder = JSONEncoder()     /* JSON encoding configuration */

        encoder.dateEncodingStrategy = .secondsSince1970

        guard let object = try JSONSerialization.jsonObject(with: encoder.encode(value)) as? [String: Any] else
        {
            throw Failure.invalid("native_object")
        }
        return object
    }


    ///
    /// @fcn        MigrationContentValues.id(_:owner:legacy:discriminator:)
    /// @brief      Resolve an original owner-qualified identity without title/index matching
    /// @details    Uses `journal.resolve`
    ///
    /// @param[in]  type           Canonical type
    /// @param[in]  owner          Stable original source owner
    /// @param[in]  legacy         Original identifier
    /// @param[in]  discriminator  Optional original creation discriminator
    ///
    /// @return     (String) Lowercase stable portable UUID
    ///
    /// @throws     Identity journal validation errors
    ///
    func id(_ type: String, owner: String, legacy: String, discriminator: String? = nil) throws -> String
    {
        try journal.resolve(MigrationSourceIdentity(recordType: type, owner: owner,
            legacyID: legacy, discriminator: discriminator)).uuidString.lowercased()
    }


    ///
    /// @fcn        MigrationContentValues.document(_:id:payload:)
    /// @brief      Produce a complete portable envelope without editable server metadata
    /// @details    Uses `journal.previewWorkspaceID.uuidString.lowercased`
    ///
    /// @param[in]  type     Canonical type
    /// @param[in]  id       Stable canonical identity
    /// @param[in]  payload  Explicit mapped values
    ///
    /// @return     ([String: Any]) Canonical record object
    ///
    func document(_ type: String, id: String, payload: [String: Any]) -> [String: Any]
    {
        ["user_data_model_version": "1.0", "payload_schema_version": 1, "record_type": type,
            "id": id, "workspace_id": journal.previewWorkspaceID.uuidString.lowercased(), "payload": payload]
    }


    ///
    /// @fcn        MigrationContentValues.reference(_:_:)
    /// @brief      Preserve a typed target while recording missing/pending source resolution
    /// @details    Uses `known.contains`
    ///
    /// @param[in]  type    Referenced canonical type
    /// @param[in]  target  Referenced stable UUID
    ///
    /// @return     (String) Target UUID
    ///
    /// @throws     Identity resolution errors
    ///
    func reference(_ type: String, _ target: String) throws -> String
    {
        if !known.contains(target), unavailable[target] == nil
        {
            let record =                                                                                /* Record being processed */
                try id("unavailable_reference", owner: "unavailable", legacy: type + ":" + target)

            unavailable[target] = document("unavailable_reference", id: record,
                payload: ["target_type": type, "target_id": target, "reason": "legacy_unresolved",
                    "display_text": NSNull()])
        }
        return target
    }


    ///
    /// @fcn        MigrationContentValues.cardReference(_:owner:)
    /// @brief      Resolve a numeric Card link only in its original owner scope
    /// @details    Sets `target` before returning
    ///
    /// @param[in]  value  Original numeric identifier
    /// @param[in]  owner  Original Collection namespace
    ///
    /// @return     (String) Known or explicitly unavailable target UUID
    ///
    /// @throws     Identity errors
    ///
    func cardReference(_ value: Int, owner: String) throws -> String
    {
        if let target = cardTargets[owner + ":" + String(value)]
        {
            return target
        }
        return try reference("card", id("card", owner: owner, legacy: String(value)))
    }


    ///
    /// @fcn        MigrationContentValues.asset(_:area:)
    /// @brief      Retain a file-qualified asset reference pending the owned-Asset adapter/account
    ///             binding
    /// @details    Uses `name.contains` and `Failure.invalid`
    ///
    /// @param[in]  filename  Optional original basename
    /// @param[in]  area      Explicit original media root
    ///
    /// @return     (Any) Mapped target UUID or explicit null
    ///
    /// @throws     Unsafe filenames or identity errors
    ///
    func asset(_ filename: Any?, area: String) throws -> Any
    {
        guard let filename, !(filename is NSNull) else
        {
            return NSNull()
        }
        guard let name = filename as? String, !name.isEmpty, name != ".", name != "..",
              !name.contains("/"), !name.contains("\\") else
        {
            throw Failure.invalid("media_filename")
        }

        let path = area + "/" + name    /* Filesystem or navigation path */

        if let target = assetTargets[path]
        {
            return try reference("asset", target)
        }

        let target =                                                                                    /* Target under consideration */
            try id("asset", owner: "owned_media", legacy: path, discriminator: mediaDigests[path])

        return try reference("asset", target)
    }


    ///
    /// @fcn        MigrationContentValues.utc(_:path:)
    /// @brief      Render a millisecond UTC timestamp while retaining original finer precision
    ///             separately
    /// @details    Uses `Failure.invalid`, `precisionEvidence.append` and `formatter.string`
    ///
    /// @param[in]  value  Original numeric epoch seconds
    /// @param[in]  path   Qualified source evidence path
    ///
    /// @return     (String) Fixed-width UTC timestamp
    ///
    /// @throws     Invalid source timestamp
    ///
    func utc(_ value: Any, path: String) throws -> String
    {
        guard let number = value as? NSNumber, number.doubleValue.isFinite else
        {
            throw Failure.invalid("timestamp")
        }

        let epoch = number.doubleValue          /* Reference timestamp origin */

        guard epoch >= -62_135_596_800, epoch < 253_402_300_800 else
        {
            throw Failure.invalid("timestamp_range")
        }

        let milliseconds = floor(epoch * 1000)          /* Timestamp in milliseconds */

        if abs(epoch - milliseconds / 1000) > 0.000_000_1
        {
            precisionEvidence.append(["path": path, "source_epoch_seconds": epoch,
                "wire_epoch_milliseconds": milliseconds, "source_format":
                    "native_date_seconds_since_1970"])
        }

        let formatter = DateFormatter()         /* Date or value formatter */

        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"

        return formatter.string(from: Date(timeIntervalSince1970: milliseconds / 1000))
    }


    ///
    /// @fcn        MigrationContentValues.lowerUUID(_:)
    /// @brief      Normalize actual source UUID spelling without inventing nested identities
    /// @details    Uses `Failure.invalid` and `id.uuidString.lowercased`
    ///
    /// @param[in]  value  Original UUID token
    ///
    /// @return     (String) Lowercase UUID
    ///
    /// @throws     Invalid source identity
    ///
    static func lowerUUID(_ value: Any?) throws -> String
    {
        guard let text = value as? String, let id = UUID(uuidString: text) else
        {
            throw Failure.invalid("nested_uuid")
        }
        return id.uuidString.lowercased()
    }
}
