// -------------------------------------------------------------------------------------------------
// @file       VerifiedPreferenceWrite.swift
// @brief      Shared single-key preference write verification and rollback
// @details    Preserves the planning stores' existing synchronization and readback checks. This is
//             not a multi-store transaction or a concurrent compare-and-swap operation
//
// -------------------------------------------------------------------------------------------------
import Foundation
import CryptoKit


///
/// Verified preference write
///
/// @section    Purpose
///     Keep byte-write verification consistent while callers retain validation and error ownership
///
enum VerifiedPreferenceWrite
{
    ///
    /// @fcn        VerifiedPreferenceWrite.save(_:forKey:to:)
    /// @brief      Write encoded bytes and restore the prior value on verification failure
    /// @details    Retains the original property-list value, including non-Data values. A rejected
    ///             synchronization or mismatched readback restores that value or removes a new key
    ///
    /// @param[in]  data      Already encoded candidate bytes
    /// @param[in]  key       Single preference key owned by the caller
    /// @param[in]  defaults  Preference store used for this operation
    ///
    /// @return     (Bool) True when synchronization and byte readback both accept the candidate
    ///
    /// @note       Rollback retains the existing in-process preference behavior; no stronger disk
    ///             durability guarantee or transaction across keys is implied
    ///
    static func save(_ data: Data, forKey key: String, to defaults: UserDefaults) -> Bool
    {
        let previous = defaults.object(forKey: key)
        defaults.set(data, forKey: key)
        guard defaults.synchronize(), defaults.data(forKey: key) == data else
        {
            if let previous
            {
                defaults.set(previous, forKey: key)
            }
            else
            {
                defaults.removeObject(forKey: key)
            }
            return false
        }
        return true
    }
}


///
/// Small records keep their original representation. Large records are immutable so a retained
/// preference snapshot still identifies the exact previous bytes.
///
/// @section    Purpose
///     Read and write the stored representation of a workspace
///
enum WorkspacePayload {
    static let limit = 512 * 1024
    private static let prefix = Data("Plenact-payload-v1:".utf8)
    static let keys: Set<String> = [
        "Plenact.PlanningTemplates.v1", "Plenact.CalendarWeeks.v1", "Plenact.Board.v1",
        "Plenact.PersonalCollections.v1", "Plenact.DayListHistory.v1", "Plenact.StrikePlans.v1",
        "Plenact.ExampleLoadUndo.v1", "Plenact.DailyReviewTransaction.v1",
        "Plenact.ExampleCardLocations.Backup.v4"
    ]

    ///
    /// @fcn        WorkspacePayload.directory(_:)
    /// @brief      Resolve directory for WorkspacePayload
    /// @details    Uses `FileManager.default.url` and `support.appendingPathComponent`
    ///
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (URL) directory
    ///
    /// @throws     Propagates errors from the throwing calls in directory
    ///
    private static func directory(_ defaults: UserDefaults) throws -> URL {
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                appropriateFor: nil, create: true)
        return support.appendingPathComponent(defaults === UserDefaults.standard
            ? "PlenactPayloads-v1" : "PlenactSuitePayloads-v1", isDirectory: true)
    }


    ///
    /// @fcn        WorkspacePayload.digest(_:key:)
    /// @brief      Resolve digest for WorkspacePayload
    /// @details    Uses `hash.update` and `hash.finalize`
    ///
    /// @param[in]  bytes  Bytes (Data)
    /// @param[in]  key    Lookup key
    ///
    /// @return     (Data) digest
    ///
    private static func digest(_ bytes: Data, key: String) -> Data {
        var hash = SHA256()
        hash.update(data: Data(key.utf8))
        hash.update(data: bytes)
        return Data(hash.finalize())
    }


    ///
    /// @fcn        WorkspacePayload.filename(_:)
    /// @brief      Resolve filename for WorkspacePayload
    /// @details    Requires `token.count == prefix.count + 32` before continuing
    ///
    /// @param[in]  token  Token (Data)
    ///
    /// @return     (String) filename
    ///
    /// @throws     Reports `CocoaError`
    ///
    private static func filename(_ token: Data) throws -> String {
        guard token.count == prefix.count + 32 else { throw CocoaError(.fileReadCorruptFile) }
        return token.suffix(32).map { String(format: "%02x", $0) }.joined() + ".blob"
    }


    ///
    /// @fcn        WorkspacePayload.resolve(_:key:in:)
    /// @brief      Resolve the workspace payload
    /// @details    Requires `stored.starts(with: prefix)` before continuing
    ///
    /// @param[in]  stored    Stored (Data)
    /// @param[in]  key       Lookup key
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (Data) resolve
    ///
    /// @throws     Reports `CocoaError`
    ///
    static func resolve(_ stored: Data, key: String, in defaults: UserDefaults) throws -> Data {
        guard stored.starts(with: prefix) else { return stored }
        let file = try directory(defaults).appendingPathComponent(filename(stored))
        let bytes = try Data(contentsOf: file)
        guard prefix + digest(bytes, key: key) == stored else { throw CocoaError(.fileReadCorruptFile) }
        return bytes
    }


    ///
    /// @fcn        WorkspacePayload.read(_:in:)
    /// @brief      Read the persisted workspace payload
    /// @details    Requires a value from `defaults.object(forKey: key)` before continuing
    ///
    /// @param[in]  key       Lookup key
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (Data?) read when available
    ///
    /// @throws     Reports `CocoaError`
    ///
    static func read(_ key: String, in defaults: UserDefaults = .standard) throws -> Data? {
        guard let value = defaults.object(forKey: key) else { return nil }
        guard let data = value as? Data else { throw CocoaError(.fileReadCorruptFile) }
        return try resolve(data, key: key, in: defaults)
    }


    ///
    /// @fcn        WorkspacePayload.prepare(_:key:in:)
    /// @brief      Verify the complete file before publishing its reference. Imported data may
    ///             never supply a reference to a file already on this device
    /// @details    Requires `keys.contains(key), !bytes.starts(with: prefix)` before continuing
    ///
    /// @param[in]  bytes     Bytes (Data)
    /// @param[in]  key       Lookup key
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (Data) prepare
    ///
    /// @throws     Reports `CocoaError`
    ///
    static func prepare(_ bytes: Data, key: String, in defaults: UserDefaults) throws -> Data {
        guard keys.contains(key), !bytes.starts(with: prefix) else { throw CocoaError(.fileReadCorruptFile) }
        guard bytes.count >= limit else { return bytes }
        let token = prefix + digest(bytes, key: key)
        let folder = try directory(defaults)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = try folder.appendingPathComponent(filename(token))
        if (try? Data(contentsOf: file)) == bytes { return token }
        try bytes.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        guard try Data(contentsOf: file) == bytes else { throw CocoaError(.fileWriteUnknown) }
        return token
    }


    ///
    /// @fcn        WorkspacePayload.write(_:key:in:)
    /// @brief      Write the workspace payload
    /// @details    Requires `VerifiedPreferenceWrite.save(stored, forKey: key, to: defaults)`
    ///             before continuing
    ///
    /// @param[in]  bytes     Bytes (Data)
    /// @param[in]  key       Lookup key
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Reports `CocoaError`
    ///
    static func write(_ bytes: Data, key: String, in defaults: UserDefaults) throws {
        let stored = try prepare(bytes, key: key, in: defaults)
        guard VerifiedPreferenceWrite.save(stored, forKey: key, to: defaults) else {
            throw CocoaError(.fileWriteUnknown)
        }
    }


    ///
    /// @fcn        WorkspacePayload.write(_:key:history:in:)
    /// @brief      Write the workspace payload
    /// @details    Uses `defaults.object`, `defaults.set` and `defaults.data`
    ///
    /// @param[in]  bytes     Bytes (Data)
    /// @param[in]  key       Lookup key
    /// @param[in]  history   History (Data)
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Reports `CocoaError`
    ///
    static func write(_ bytes: Data, key: String, history: Data, in defaults: UserDefaults) throws {
        let stored = try prepare(bytes, key: key, in: defaults)
        let historyKey = "Plenact.DayListHistory.v1"
        let storedHistory = try prepare(history, key: historyKey, in: defaults)
        let oldHistory = defaults.object(forKey: historyKey)
        defaults.set(storedHistory, forKey: historyKey)
        guard defaults.data(forKey: historyKey) == storedHistory,
              VerifiedPreferenceWrite.save(stored, forKey: key, to: defaults) else {
            defaults.set(oldHistory, forKey: historyKey)
            throw CocoaError(.fileWriteUnknown)
        }
    }


    ///
    /// @fcn        WorkspacePayload.encodeDomain(_:in:)
    /// @brief      Encode domain for WorkspacePayload
    /// @details    Sets `result` and `bytes` before returning
    ///
    /// @param[in]  domain    Domain ([String: Any])
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     ([String: Any]) encode domain
    ///
    /// @throws     Propagates errors from the throwing calls in encodeDomain
    ///
    static func encodeDomain(_ domain: [String: Any], in defaults: UserDefaults) throws -> [String: Any] {
        var result = domain
        for key in keys {
            if let bytes = domain[key] as? Data {
                result[key] = try prepare(bytes, key: key, in: defaults)
            }
        }
        return result
    }


    ///
    /// @fcn        WorkspacePayload.decodeDomain(_:in:)
    /// @brief      Decode domain for WorkspacePayload
    /// @details    Sets `result` and `stored` before returning
    ///
    /// @param[in]  domain    Domain ([String: Any])
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     ([String: Any]) decode domain
    ///
    /// @throws     Propagates errors from the throwing calls in decodeDomain
    ///
    static func decodeDomain(_ domain: [String: Any], in defaults: UserDefaults) throws -> [String: Any] {
        var result = domain
        for key in keys {
            if let stored = domain[key] as? Data {
                result[key] = try resolve(stored, key: key, in: defaults)
            }
        }
        return result
    }


    // Only at cold launch, after interrupted operations have recovered. Workspace
    // switch snapshots keep their own Application Support directory.

    ///
    /// @fcn        WorkspacePayload.migrateLegacy(in:)
    /// @brief      Handle migrate legacy for WorkspacePayload
    /// @details    Uses `defaults.data` and `data.starts`
    ///
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Propagates errors from the throwing calls in migrateLegacy
    ///
    static func migrateLegacy(in defaults: UserDefaults = .standard) throws {
        for key in keys {
            guard let data = defaults.data(forKey: key) else { continue }
            if data.starts(with: prefix) {
                // Stop before any store can mistake an unreadable file for a fresh install.
                _ = try resolve(data, key: key, in: defaults)
            } else if data.count >= limit {
                try write(data, key: key, in: defaults)
            }
        }
    }


    ///
    /// @fcn        WorkspacePayload.pruneAtLaunch
    /// @brief      Handle prune at launch for WorkspacePayload
    /// @details    Requires a value from `try? filename(data)` before continuing
    ///
    /// @return     (Void) No return value
    ///
    static func pruneAtLaunch() {
        let defaults = UserDefaults.standard
        guard let domain = Bundle.main.bundleIdentifier,
              let values = defaults.persistentDomain(forName: domain),
              let folder = try? directory(defaults),
              let files = try? FileManager.default.contentsOfDirectory(at: folder,
                includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        var keep = Set<String>()
        for key in keys {
            guard let data = values[key] as? Data, data.starts(with: prefix) else { continue }
            guard let name = try? filename(data) else { return }
            keep.insert(name)
        }
        let cutoff = Date().addingTimeInterval(-86400)
        for file in files where file.pathExtension == "blob" && !keep.contains(file.lastPathComponent) {
            if let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
               modified < cutoff { try? FileManager.default.removeItem(at: file) }
        }
    }
}
