// -------------------------------------------------------------------------------------------------
// @file       Inspiration.swift
// @brief      Personal inspiration entries and presentation rhythm
// @details    Stores writing and media references and determines which entries can be offered
//
// -------------------------------------------------------------------------------------------------

// Personal writing is local to this workspace, like the journal in A little perspective.
// Only explicit selections create history. Viewing an invitation never creates a plan or a task.
import Foundation
import UserNotifications

///
/// Inspiration entry
///
/// @section    Purpose
///     Distinguish the morning creation flow from the evening review of previous inspirations
///
enum InspirationEntry: String, Identifiable, Codable, CaseIterable {
    case pre = "Your inspiration", post = "Your inspirations"

    ///
    /// @fcn        InspirationEntry.id
    /// @brief      Identify InspirationEntry values
    /// @details    Returns `rawValue`
    ///
    /// @return     (String) id
    ///
    var id: String { rawValue }
}

///
/// Inspiration
///
/// @section    Purpose
///     Keep writing, source links, media and revisit history together for one inspiration
///
struct Inspiration: Identifiable, Equatable, Codable {
    var id = UUID()
    var created = Date()
    var title = ""
    var words = ""
    var reason = ""
    var category = ""
    var link = ""
    var media: String?
    var favorite = false
    var revisited: Date?

    ///
    /// @fcn        Inspiration.valid
    /// @brief      Check the inspiration for valid content
    /// @details    Uses `title.trimmingCharacters`, `CardAttachmentStore.webURL` and
    ///             `media.flatMap`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var valid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (link.isEmpty || CardAttachmentStore.webURL(from: link) != nil) &&
        (media == nil || media.flatMap(InspirationFiles.url) != nil)
    }
}

///
/// Inspiration rhythm
///
/// @section    Purpose
///     Decide when and where to offer an inspiration
///
struct InspirationRhythm: Codable, Equatable {
    ///
    /// Frequency for InspirationRhythm
    ///
    /// @section    Purpose
    ///     Select how often an invitation appears
    ///
    enum Frequency: String, Codable, CaseIterable {
        case off = "Off", daily = "Every day", weekly = "Every week"
    }

    ///
    /// Place for InspirationRhythm
    ///
    /// @section    Purpose
    ///     Select the daily surface for the invitation
    ///
    enum Place: String, Codable, CaseIterable {
        case pre = "Pre", today = "Today", post = "Post"
    }
    var frequency = Frequency.off
    var place = Place.pre
    var weekday = 1
    var favoritesOnly = false
    var notify = false
    var minutes = 480

    static let identifier = "Plenact.Inspiration.invitation"

    ///
    /// @fcn        InspirationRhythm.request
    /// @brief      Resolve request for InspirationRhythm
    /// @details    Requires `notify, frequency != .off` before continuing
    ///
    /// @return     (UNNotificationRequest?) request when available
    ///
    var request: UNNotificationRequest? {
        guard notify, frequency != .off else { return nil }
        var clock = DateComponents()
        clock.hour = minutes / 60
        clock.minute = minutes % 60
        if frequency == .weekly { clock.weekday = weekday }
        let content = UNMutableNotificationContent()
        content.title = "A little inspiration"
        content.body = "Take a moment with something you saved."
        return UNNotificationRequest(identifier: Self.identifier, content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: clock, repeats: true))
    }
}

///
/// Inspiration library
///
/// @section    Purpose
///     Choose entries for display and preserve selections and history
///
struct InspirationLibrary: Codable, Equatable {
    ///
    /// Moment for InspirationLibrary
    ///
    /// @section    Purpose
    ///     Associate a selection with its place in the daily routine
    ///
    struct Moment: Codable, Equatable, Identifiable {
        var id = UUID()
        let item: UUID
        let day: String
        let title: String
        let words: String
        var reflection = ""
    }
    var version = 1
    var items: [Inspiration] = []
    var moments: [Moment] = []
    var rhythm = InspirationRhythm()

    ///
    /// @fcn        InspirationLibrary.valid
    /// @brief      Check the consistency of the inspiration library
    /// @details    Uses `items.map`, `items.compactMap` and `items.allSatisfy`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var valid: Bool {
        let ids = Set(items.map(\.id))
        let files = items.compactMap(\.media)
        return version == 1 && ids.count == items.count && items.allSatisfy(\.valid)
            && Set(files).count == files.count && Set(moments.map(\.id)).count == moments.count
            && moments.allSatisfy { ids.contains($0.item) }
            && (1...7).contains(rhythm.weekday) && (0..<1440).contains(rhythm.minutes)
    }

    ///
    /// @fcn        InspirationLibrary.item(_:)
    /// @brief      Resolve item for InspirationLibrary
    /// @details    Uses `items.first`
    ///
    /// @param[in]  id  Identifier of the target
    ///
    /// @return     (Inspiration?) item when available
    ///
    func item(_ id: UUID?) -> Inspiration? { items.first { $0.id == id } }


    ///
    /// @fcn        InspirationLibrary.carried(on:)
    /// @brief      Resolve carried for InspirationLibrary
    /// @details    Uses `moments.last`
    ///
    /// @param[in]  day  Planning day to use
    ///
    /// @return     (Inspiration?) carried when available
    ///
    func carried(on day: String) -> Inspiration? { item(moments.last { $0.day == day }?.item) }


    ///
    /// @fcn        InspirationLibrary.put(_:)
    /// @brief      Store an inspiration in the collection
    /// @details    Uses `items.firstIndex` and `items.insert`
    ///
    /// @param[in]  item  Item (Inspiration)
    ///
    /// @return     (Void) No return value
    ///
    mutating func put(_ item: Inspiration) {
        if let index = items.firstIndex(where: { $0.id == item.id }) { items[index] = item }
        else { items.insert(item, at: 0) }
    }


    ///
    /// @fcn        InspirationLibrary.carry(_:on:)
    /// @brief      Carry an inspiration forward
    /// @details    Uses `moments.append`
    ///
    /// @param[in]  id   Identifier of the target
    /// @param[in]  day  Planning day to use
    ///
    /// @return     (Void) No return value
    ///
    mutating func carry(_ id: UUID, on day: String) {
        guard let value = item(id), carried(on: day)?.id != id else { return }
        moments.append(Moment(item: id, day: day, title: value.title, words: value.words))
    }


    ///
    /// @fcn        InspirationLibrary.remove(_:)
    /// @brief      Remove the selected inspiration
    /// @details    Uses `items.removeAll` and `moments.removeAll`
    ///
    /// @param[in]  id  Identifier of the target
    ///
    /// @return     (Void) No return value
    ///
    mutating func remove(_ id: UUID) {
        items.removeAll { $0.id == id }
        moments.removeAll { $0.item == id }
    }


    ///
    /// @fcn        InspirationLibrary.candidates
    /// @brief      Resolve candidates for InspirationLibrary
    /// @details    Uses `items.filter`
    ///
    /// @return     ([Inspiration]) candidates
    ///
    var candidates: [Inspiration] { items.filter { !rhythm.favoritesOnly || $0.favorite } }

    ///
    /// @fcn        InspirationLibrary.request
    /// @brief      Resolve request for InspirationLibrary
    /// @details    Returns `candidates.isEmpty ? nil : rhythm.request`
    ///
    /// @return     (UNNotificationRequest?) request when available
    ///
    var request: UNNotificationRequest? { candidates.isEmpty ? nil : rhythm.request }

    ///
    /// @fcn        InspirationLibrary.invitation(at:calendar:)
    /// @brief      Rotate on local calendar days, without recording visits or changing the morning
    ///             choice
    /// @details    Requires `rhythm.frequency != .off` before continuing
    ///
    /// @param[in]  date      Date used for the operation
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     (Inspiration?) invitation when available
    ///
    func invitation(at date: Date, calendar: Calendar) -> Inspiration? {
        guard rhythm.frequency != .off else { return nil }
        let weekly = rhythm.frequency == .weekly
        if weekly && calendar.component(.weekday, from: date) != rhythm.weekday { return nil }
        let choices = candidates
        guard !choices.isEmpty else { return nil }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: .init(timeIntervalSince1970: 0)),
            to: calendar.startOfDay(for: date)).day ?? 0
        return choices[abs(weekly ? days / 7 : days) % choices.count]
    }


    ///
    /// @fcn        InspirationLibrary.display(in:at:calendar:)
    /// @brief      Resolve display for InspirationLibrary
    /// @details    Requires `rhythm.place == place` before continuing
    ///
    /// @param[in]  place     Place (InspirationRhythm.Place)
    /// @param[in]  date      Date used for the operation
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     (Inspiration?) display when available
    ///
    func display(in place: InspirationRhythm.Place, at date: Date, calendar: Calendar) -> Inspiration? {
        if place != .pre, let choice = carried(on: PlanningDate.key(date, calendar: calendar)) { return choice }
        guard rhythm.place == place else { return nil }
        return invitation(at: date, calendar: calendar)
    }
}

///
/// Separate, immutable media copies survive Card attachment housekeeping.
///
/// @section    Purpose
///     Manage the local media files referenced by inspirations
///
enum InspirationFiles {
    static let directory = URL.applicationSupportDirectory.appending(path: "InspirationMedia", directoryHint: .isDirectory)

    ///
    /// @fcn        InspirationFiles.url(_:)
    /// @brief      Resolve url for InspirationFiles
    /// @details    Uses `name.split` and `directory.appending`
    ///
    /// @param[in]  name  Name to use
    ///
    /// @return     (URL?) url when available
    ///
    static func url(_ name: String) -> URL? {
        let parts = name.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2, UUID(uuidString: String(parts[0])) != nil,
              (1...12).contains(parts[1].count), parts[1].allSatisfy({ $0.isLetter || $0.isNumber })
        else { return nil }
        return directory.appending(path: name)
    }


    ///
    /// @fcn        InspirationFiles.copy(_:)
    /// @brief      Copy the selected media into local inspiration storage
    /// @details    Uses `source.pathExtension.lowercased`, `source.resourceValues` and
    ///             `FileManager.default.createDirectory`
    ///
    /// @param[in]  source  Source (URL)
    ///
    /// @return     (String) copy
    ///
    /// @throws     Reports `CocoaError` and `error`
    ///
    static func copy(_ source: URL) throws -> String {
        let name = UUID().uuidString + "." + source.pathExtension.lowercased()
        guard let target = url(name), try source.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
        else { throw CocoaError(.fileReadUnsupportedScheme) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        do { try FileManager.default.copyItem(at: source, to: target) }
        catch { discard(name); throw error }
        return name
    }


    ///
    /// @fcn        InspirationFiles.discard(_:)
    /// @brief      Discard the selected inspiration media
    /// @details    Uses `FileManager.default.removeItem`
    ///
    /// @param[in]  name  Name to use
    ///
    /// @return     (Void) No return value
    ///
    static func discard(_ name: String?) {
        if let name, let file = url(name) { try? FileManager.default.removeItem(at: file) }
    }
}

///
/// Inspiration store
///
/// @section    Purpose
///     Coordinate changes to the saved inspiration library and its media
///
@MainActor @Observable
final class InspirationStore {
    static let shared = InspirationStore(file: URL.applicationSupportDirectory.appending(path: "Inspirations.json"))
    private let file: URL
    private(set) var library = InspirationLibrary()
    private(set) var loaded = false
    private(set) var loadError: String?
    private(set) var reminderError: String?
    @ObservationIgnored private var reminderTask: Task<Void, Never>?

    ///
    /// @fcn        InspirationStore.init(file:)
    /// @brief      Initialize InspirationStore
    /// @details    Sets `file` during construction
    ///
    /// @param[in]  file  File (URL)
    ///
    /// @return     (InspirationStore) Initialized instance
    ///
    init(file: URL) { self.file = file }


    ///
    /// Failure for InspirationStore
    ///
    /// @section    Purpose
    ///     Report errors while loading or saving personal inspirations
    ///
    enum Failure: LocalizedError {
        case invalid, conflict

        ///
        /// @fcn        InspirationStore.Failure.errorDescription
        /// @brief      Describe the failure to the user
        /// @details    Maps each case to its error description, including `invalid` and `conflict`
        ///
        /// @return     (String?) error description when available
        ///
        var errorDescription: String? {
            switch self {
            case .invalid: "Unable to read this collection safely. Your saved file was left in place."
            case .conflict: "The collection changed. Reopen it before saving again."
            }
        }
    }

    ///
    /// @fcn        InspirationStore.read
    /// @brief      Read the stored inspiration library
    /// @details    Sets `data` and `saved` before returning
    ///
    /// @return     (InspirationLibrary) read
    ///
    /// @throws     Reports `Failure.invalid`
    ///
    private func read() throws -> InspirationLibrary {
        let data: Data
        do { data = try Data(contentsOf: file) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return .init() }
        guard let saved = try? JSONDecoder().decode(InspirationLibrary.self, from: data), saved.valid
        else { throw Failure.invalid }
        return saved
    }


    ///
    /// @fcn        InspirationStore.load
    /// @brief      Load the current inspiration library
    /// @details    Requires `!loaded` before continuing
    ///
    /// @return     (Void) No return value
    ///
    func load() {
        guard !loaded else { return }
        do {
            library = try read()
            loaded = true
            loadError = nil
            if self === Self.shared && library.rhythm.notify { reconcile() }
        } catch { loadError = error.localizedDescription }
    }


    ///
    /// @fcn        InspirationStore.change(_:)
    /// @brief      Apply an edit to the inspiration library
    /// @details    Requires `loaded, try read() == library` before continuing
    ///
    /// @param[in]  update  Edit the inspiration library before saving
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Reports `Failure.conflict` and `Failure.invalid`
    ///
    func change(_ update: (inout InspirationLibrary) -> Void) throws {
        guard loaded, try read() == library else { throw Failure.conflict }
        var next = library
        update(&next)
        guard next.valid else { throw Failure.invalid }
        guard next != library else { return }
        let bytes = try JSONEncoder().encode(next)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try bytes.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        let old = library
        library = next
        if self === Self.shared {
            let kept = Set(next.items.compactMap(\.media))
            for name in old.items.compactMap(\.media) where !kept.contains(name) { InspirationFiles.discard(name) }
            if old.rhythm != next.rhythm || old.candidates.isEmpty != next.candidates.isEmpty { reconcile() }
        }
    }


    ///
    /// @fcn        InspirationStore.prepareForRemoval
    /// @brief      Prepare for removal
    /// @details    Sets `library`, `loaded` and `loadError` before returning
    ///
    /// @return     (Void) No return value
    ///
    func prepareForRemoval() async {
        await reminderTask?.value
        library = InspirationLibrary()
        loaded = false
        loadError = nil
        reminderError = nil
    }


    ///
    /// @fcn        InspirationStore.reconcile
    /// @brief      Handle reconcile for InspirationStore
    /// @details    Requires `self === Self.shared` before continuing
    ///
    /// @return     (Void) No return value
    ///
    func reconcile() {
        guard self === Self.shared else { return }
        let prior = reminderTask
        reminderTask = Task {
            await prior?.value
            let center = UNUserNotificationCenter.current()
            reminderError = nil
            guard let request = library.request else {
                center.removePendingNotificationRequests(withIdentifiers: [InspirationRhythm.identifier])
                return
            }
            do {
                let settings = await center.notificationSettings()
                guard [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
                else { reminderError = "Notifications are off. You can still read your inspirations here."; return }
                try await center.add(request)
            } catch { reminderError = error.localizedDescription }
        }
    }
}
