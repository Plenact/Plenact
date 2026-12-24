// -------------------------------------------------------------------------------------------------
// @file       SharedCapture.swift
// @brief      Shared capture payloads
// @details    Transfers content between the iOS action extensions and the main application
//
// -------------------------------------------------------------------------------------------------

import Foundation
import UniformTypeIdentifiers

///
/// A single, immutable file handed off by either action. No profile data is shared.
///
/// @section    Purpose
///     Transfer selected content between the extension and the main app
///
struct SharedCapture: Equatable, Sendable
{
    ///
    /// Destination for SharedCapture
    ///
    /// @section    Purpose
    ///     Distinguish a new Card from a new Note
    ///
    enum Destination: String, Sendable { case card, note }
    let destination: Destination
    let file: URL

    ///
    /// @fcn        SharedCapture.inbox
    /// @brief      Resolve inbox for SharedCapture
    /// @details    Uses `FileManager.default.containerURL`
    ///
    /// @return     (URL?) inbox when available
    ///
    static var inbox: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.plenact.app.capture")?
            .appendingPathComponent("Inbox", isDirectory: true)
    }

    ///
    /// @fcn        SharedCapture.supported(_:)
    /// @brief      Check the supported condition for SharedCapture
    /// @details    Uses `type.conforms`
    ///
    /// @param[in]  type  Type (UTType)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    static func supported(_ type: UTType) -> Bool {
        type.conforms(to: .image) || type.conforms(to: .movie) || type.conforms(to: .audio)
            || type.conforms(to: .pdf) || ["docx", "doc"].contains(type.preferredFilenameExtension ?? "")
    }


    ///
    /// @fcn        SharedCapture.receive(_:destination:in:completion:)
    /// @brief      Some Files providers only vend a file URL. Resolve it while access is still
    ///             valid
    /// @details    Uses `provider.registeredTypeIdentifiers.compactMap`,
    ///             `provider.loadFileRepresentation` and `url.flatMap`
    ///
    /// @param[in]  provider     Provider (NSItemProvider)
    /// @param[in]  destination  Destination (Destination)
    /// @param[in]  root         Root (URL)
    /// @param[in]  completion   Callback for completion
    ///
    /// @return     (Void) No return value
    ///
    static func receive(_ provider: NSItemProvider, destination: Destination, in root: URL,
                        completion: @escaping @Sendable (Bool) -> Void) {
        let name = provider.suggestedName
        if let type = provider.registeredTypeIdentifiers.compactMap({ UTType($0) }).first(where: supported) {
            provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, _ in
                // The provider URL expires when this callback returns.
                let saved = url.flatMap { try? stage($0, name: name, type: type, destination: destination, in: root) }
                completion(saved != nil)
            }
        } else if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let resolved = item as? URL ?? (item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
                guard let url = resolved, url.isFileURL, let type = UTType(filenameExtension: url.pathExtension),
                      supported(type) else { completion(false); return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                completion((try? stage(url, name: name, type: type, destination: destination, in: root)) != nil)
            }
        } else { completion(false) }
    }


    ///
    /// @fcn        SharedCapture.stage(_:name:type:destination:in:)
    /// @brief      Resolve stage for SharedCapture
    /// @details    Uses `source.resourceValues`, `suffix.allSatisfy` and `name.flatMap`
    ///
    /// @param[in]  source       Source (URL)
    /// @param[in]  name         Name to use
    /// @param[in]  type         Type (UTType)
    /// @param[in]  destination  Destination (Destination)
    /// @param[in]  root         Root (URL)
    ///
    /// @return     (SharedCapture) stage
    ///
    /// @throws     Reports `CocoaError`
    ///
    static func stage(_ source: URL, name: String?, type: UTType, destination: Destination,
                      in root: URL) throws -> SharedCapture {
        let fm = FileManager.default
        let info = try source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true, (info.fileSize ?? 0) > 0,
              supported(type) else { throw CocoaError(.fileReadUnsupportedScheme) }
        let ext = source.pathExtension
        let suffix = UTType(filenameExtension: ext)?.conforms(to: type) == true ? ext : type.preferredFilenameExtension
        guard let suffix, !suffix.isEmpty, suffix.count <= 12, suffix.allSatisfy({ $0.isLetter || $0.isNumber })
        else { throw CocoaError(.fileReadUnknown) }
        let candidate = name.flatMap { $0.isEmpty ? nil : ($0 as NSString).lastPathComponent } ?? source.lastPathComponent
        let stem = (candidate as NSString).pathExtension.caseInsensitiveCompare(suffix) == .orderedSame
            ? (candidate as NSString).deletingPathExtension : candidate
        let base = stem
            .components(separatedBy: .controlCharacters).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ". ").union(.whitespacesAndNewlines))
        let filename = String((base.isEmpty ? "Attachment" : base).unicodeScalars.prefix(56)) + "." + suffix
        let id = UUID().uuidString
        let tmp = root.appendingPathComponent("." + id, isDirectory: true)
        let final = root.appendingPathComponent(destination.rawValue + "-" + id, isDirectory: true)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmp) }
        let copy = tmp.appendingPathComponent(filename)
        try fm.copyItem(at: source, to: copy)
        try fm.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: copy.path)
        try fm.moveItem(at: tmp, to: final)
        return SharedCapture(destination: destination, file: final.appendingPathComponent(filename))
    }


    ///
    /// @fcn        SharedCapture.pending(in:)
    /// @brief      Resolve pending for SharedCapture
    /// @details    Requires `fm.fileExists(atPath: root.path)` before continuing
    ///
    /// @param[in]  root  Root (URL)
    ///
    /// @return     ([SharedCapture]) pending
    ///
    /// @throws     Propagates errors from the throwing calls in pending
    ///
    static func pending(in root: URL) throws -> [SharedCapture] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: root.path) else { return [] }
        let folders = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.creationDateKey],
                                                options: .skipsHiddenFiles)
        return folders.sorted {
            ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast)
        }.compactMap { folder in
            let parts = folder.lastPathComponent.split(separator: "-", maxSplits: 1)
            guard parts.count == 2, let target = Destination(rawValue: String(parts[0])),
                  UUID(uuidString: String(parts[1])) != nil,
                  let files = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil),
                  files.count == 1, let file = files.first,
                  let type = UTType(filenameExtension: file.pathExtension), supported(type)
            else { return nil }
            return SharedCapture(destination: target, file: file)
        }
    }


    ///
    /// @fcn        SharedCapture.remove
    /// @brief      Remove for SharedCapture
    /// @details    Uses `file.deletingLastPathComponent`, `folder.lastPathComponent.hasPrefix` and
    ///             `folder.lastPathComponent.dropFirst`
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Reports `CocoaError`
    ///
    func remove() throws {
        let folder = file.deletingLastPathComponent()
        guard folder.lastPathComponent.hasPrefix(destination.rawValue + "-"),
              UUID(uuidString: String(folder.lastPathComponent.dropFirst(destination.rawValue.count + 1))) != nil
        else { throw CocoaError(.fileWriteInvalidFileName) }
        try FileManager.default.removeItem(at: folder)
    }
}

private extension URL {
    ///
    /// @fcn        URL.creationDate
    /// @brief      Resolve creation date for URL
    /// @details    Returns `try? resourceValues(forKeys: [.creationDateKey]).creationDate`
    ///
    /// @return     (Date?) creation date when available
    ///
    var creationDate: Date? { try? resourceValues(forKeys: [.creationDateKey]).creationDate }
}
