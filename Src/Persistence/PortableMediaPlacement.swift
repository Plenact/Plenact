// -------------------------------------------------------------------------------------------------
// @file       PortableMediaPlacement.swift
// @brief      Verified, collision-free native placement plan for portable original files
// @details    Supported User Data Model versions: 1.0 Assets and working 1.1 appearance references.
//             Stages only into a new caller-owned directory. Never replaces active app media areas
//
// -------------------------------------------------------------------------------------------------
import Foundation


///
/// Retains exact original bytes and native filenames independently of the active application
/// container
///
/// @section    Purpose
///     Prepare and verify every original before the complete-workspace coordinator is allowed to
///     activate it
///
@MainActor
struct PortableMediaPlacement
{
    let filenames: [String: String]     /* Original file basenames      */
    let files:     [String: Data]       /* Files used by this operation */


    ///
    /// @fcn        PortableMediaPlacement.prepare(_:filenames:)
    /// @brief      Resolve all originals and native usage areas from a frozen reviewed portable
    ///             snapshot
    /// @details    Requires a value from `FileWrapper(serializedRepresentation: package.snapshot)`
    ///             before continuing
    ///
    /// @param[in]  package    Reviewed snapshot; never reads the source backup or live container
    /// @param[in]  overrides  Export-only safe source filenames; normal imports use canonical UUID
    ///                        filenames
    ///
    /// @return     (PortableMediaPlacement) Verified filename map and exact bytes for each
    ///             destination-relative path
    ///
    /// @throws     Package integrity, missing original or unsupported path errors
    ///
    static func prepare(_ package: ReviewedPortablePackage, filenames overrides: [String: String] = [:]) throws -> PortableMediaPlacement
    {
        guard let snapshot = FileWrapper(serializedRepresentation: package.snapshot) else
        {
            throw PortablePackageReview.Failure.invalid
        }

        _ = try PortablePackageReview.review(files: snapshot)

        guard let assembly = try JSONSerialization.jsonObject(with: MigrationBackupReader.file(
            "Assembly.json", in: snapshot)) as? [String: Any],
              let export = assembly["workspace_export"] as? [String: Any], let base = export[
                  "base_workspace"] as? [String: Any],
              let planning = base["planning"] as? [String: Any], let assets = planning["assets"] as? [[String: Any]],
              let manifest = try JSONSerialization.jsonObject(with: MigrationBackupReader.file(
                  "Manifest.json", in: snapshot)) as? [String: Any],
              let mappings = manifest["originals"] as? [[String: Any]] else
        {
            throw PortablePackageReview.Failure.invalid
        }

        var areas: [String: Set<String>] = [:]          /* Native media storage areas */

        for mapping in mappings
        {
            guard let id = mapping["asset_id"] as? String, let source = mapping["source_path"] as? String,
                  let area = LegacyWorkspaceExport.mediaRoots.first(where: { source.hasPrefix($0 +
                      "/"
                  ) }) else
            {
                throw PortablePackageReview.Failure.invalid
            }
            // Also retain originals with no active content reference, in their declared owned media area
            areas[id, default: []].insert(area)
        }

        ///
        /// @fcn        PortableMediaPlacement.prepare.usage(_:path:)
        /// @brief      Collect actual canonical file references without interpreting opaque history
        ///             data
        /// @details    Uses `path.contains` and `array.enumerated`
        ///
        /// @param[in]  value  Canonical workspace object or array
        /// @param[in]  path   Canonical field path used to distinguish background media areas
        ///
        /// @return     (Void) Void after collecting required native areas per Asset
        ///
        func usage(_ value: Any, path: String)
        {
            if let object = value as? [String: Any]
            {
                for (key, child) in object
                {
                    if let id = child as? String
                    {
                        let area: String?       /* Native media storage area */

                        switch key
                        {
                        case "asset_id", "drawing_asset_id":

                            area = "Documents/CardAttachments"

                        case "avatar_asset_id":

                            area = "Documents/ProfileAvatars"

                        case "photo_asset_id":

                            area = path.contains("/collection_background")
                                ? "Library/Application Support/PlenactCollectionBackgrounds"
                                : "Library/Application Support/PlenactStudioArtwork"

                        default:

                            area = nil
                        }
                        if let area
                        {
                            areas[id, default: []].insert(area)
                        }
                    }
                    usage(child, path: path + "/" + key)
                }
            }
            else if let array = value as? [Any]
            {
                for (index, child) in array.enumerated()
                {
                    usage(child, path: path + "/" + String(index))
                }
            }
        }


        usage(export, path: "")

        var filenames: [String: String] = [:]                   /* Original file basenames    */
        var output: [String: Data]      = [:]                   /* Operation output           */
        var total                       = 0                     /* Total matching entries     */
        let available                   =                       /* Available operation inputs */
            Set(assets.compactMap { $0["id"] as? String })

        guard Set(areas.keys).isSubset(of: available), Set(overrides.keys).isSubset(of: available),
              overrides.values.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && !$0.contains(
                  "/"
              ) && !$0.contains(
                  "\\"
              ) }) else
        {
            throw PortablePackageReview.Failure.relationships
        }
        for asset in assets
        {
            guard let id = asset["id"] as? String, UUID(uuidString: id) != nil,
                  let payload = asset["payload"] as? [String: Any],
                  let source = mappings.first(where: { $0["asset_id"] as? String == id }),
                  let blob = source["blob"] as? String, let destinations = areas[id], !destinations.isEmpty else
            {
                throw PortablePackageReview.Failure.invalid
            }

            let bytes =                                                 /* Serialized or original bytes */
                try MigrationBackupReader.file(blob, in: snapshot)

            guard payload["sha256"] as? String == MigrationBackupReader.digest(bytes),
                  payload["byte_length"] as? String == String(bytes.count) else
            {
                throw PortablePackageReview.Failure.integrity
            }

            let original   = payload["original_name"] as? String ?? ""                          /* Baseline before changes            */
            let suffix     =                                                                    /* Trailing display or path component */
                (original as NSString).pathExtension.lowercased()
            let safeSuffix =                                                                    /* Safe suffix                        */
                !suffix.isEmpty && suffix.count <= 12 && suffix.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
            let name       =                                                                    /* Display or lookup name             */
                overrides[id] ?? (id.lowercased() + "." + (safeSuffix ? suffix : "bin"))

            filenames[id] = name

            for area in destinations
            {
                let path = area + "/" + name    /* Filesystem or navigation path */

                guard output[path] == nil, bytes.count <= LegacyWorkspaceExport.maximumBytes - total else
                {
                    throw PortablePackageReview.Failure.invalid
                }

                output[path] = bytes
                total += bytes.count
            }
        }
        return PortableMediaPlacement(filenames: filenames, files: output)
    }


    ///
    /// @fcn        PortableMediaPlacement.stage(at:)
    /// @brief      Write a fully verified candidate to a new isolated directory, refusing any
    ///             existing destination
    /// @details    Uses `manager.fileExists`, `files.keys.allSatisfy` and
    ///             `LegacyWorkspaceExport.mediaRoots.first`
    ///
    /// @param[in]  root  Fresh staging directory; parent must exist
    ///
    /// @return     (Void) Void after exact disk verification
    ///
    /// @throws     Existing destination, unsafe plan, disk failure or corruption; partial candidate
    ///             is removed
    ///
    func stage(at root: URL) throws
    {
        let manager = FileManager.default       /* Filesystem or media manager */

        guard !manager.fileExists(atPath: root.path), files.keys.allSatisfy({ path in
            guard let area = LegacyWorkspaceExport.mediaRoots.first(where: { path.hasPrefix($0 + "/") }) else
            {
                return false
            }

            let name = String(path.dropFirst(area.count + 1))           /* Display or lookup name */

            return !name.isEmpty && !name.contains("/") && !name.contains("\\") && name != "." && name !=
                ".."
        }) else
        {
            throw PortablePackageReview.Failure.invalid
        }

        var total = 0           /* Total matching entries */

        guard files.count <= 10000 else
        {
            throw PortablePackageReview.Failure.invalid
        }
        for bytes in files.values
        {
            guard bytes.count <= LegacyWorkspaceExport.maximumBytes - total else
            {
                throw PortablePackageReview.Failure.invalid
            }

            total += bytes.count
        }
        try manager.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])

        var finished = false    /* Operation completion state */

        defer
        {
            if !finished
            {
                try? manager.removeItem(at: root)
            }
        }
        for (path, bytes) in files.sorted(by: { $0.key < $1.key })
        {
            let destination = root.appendingPathComponent(path)         /* Destination for the operation */

            try manager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try bytes.write(to: destination, options: [.atomic, .completeFileProtection])
        }
        try verify(at: root)

        finished = true
    }


    ///
    /// @fcn        PortableMediaPlacement.verify(at:)
    /// @brief      Verify exact candidate bytes and complete owned-area file inventory without
    ///             changing files
    /// @details    Requires a value from `manager.enumerator(atPath: base.path)` before continuing
    ///
    /// @param[in]  root  Candidate staging directory
    ///
    /// @return     (Void) Void after exact byte and inventory checks
    ///
    /// @throws     Missing, undeclared, nonregular or corrupted files
    ///
    func verify(at root: URL) throws
    {
        let manager = FileManager.default       /* Filesystem or media manager */
        var actual  = Set<String>()             /* Observed operation result   */

        for area in LegacyWorkspaceExport.mediaRoots
        {
            let base = root.appendingPathComponent(area)        /* Base value before overrides */

            if !manager.fileExists(atPath: base.path)
            {
                continue
            }

            var component = root        /* Parsed value component */

            for part in area.split(separator: "/")
            {
                component.appendPathComponent(String(part))
                guard try manager.attributesOfItem(atPath: component.path)[.type] as? FileAttributeType == .typeDirectory else
                {
                    throw PortablePackageReview.Failure.invalid
                }
            }
            guard let iterator = manager.enumerator(atPath: base.path) else
            {
                throw PortablePackageReview.Failure.invalid
            }
            for case let child as String in iterator
            {
                let url  = base.appendingPathComponent(child)                                   /* Resolved file location     */
                let kind =                                                                      /* Content kind discriminator */
                    try manager.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType

                if kind == .typeDirectory
                {
                    continue
                }
                guard kind == .typeRegular else
                {
                    throw PortablePackageReview.Failure.invalid
                }

                let path = area + "/" + child           /* Filesystem or navigation path */

                guard let expected = files[path], try Data(contentsOf: url) == expected else
                {
                    throw PortablePackageReview.Failure.integrity
                }
                actual.insert(path)
            }
        }
        guard actual == Set(files.keys) else
        {
            throw PortablePackageReview.Failure.integrity
        }
    }
}
