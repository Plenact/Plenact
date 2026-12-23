// Personal writing is local to this workspace, like the journal in A little perspective.
// Only explicit selections create history. Viewing an invitation never creates a plan or a task.
import Foundation
import UserNotifications

enum InspirationEntry: String, Identifiable, Codable, CaseIterable {
    case pre = "Your inspiration", post = "Your inspirations"
    var id: String { rawValue }
}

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

    var valid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (link.isEmpty || CardAttachmentStore.webURL(from: link) != nil) &&
        (media == nil || media.flatMap(InspirationFiles.url) != nil)
    }
}

struct InspirationRhythm: Codable, Equatable {
    enum Frequency: String, Codable, CaseIterable {
        case off = "Off", daily = "Every day", weekly = "Every week"
    }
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

struct InspirationLibrary: Codable, Equatable {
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

    var valid: Bool {
        let ids = Set(items.map(\.id))
        let files = items.compactMap(\.media)
        return version == 1 && ids.count == items.count && items.allSatisfy(\.valid)
            && Set(files).count == files.count && Set(moments.map(\.id)).count == moments.count
            && moments.allSatisfy { ids.contains($0.item) }
            && (1...7).contains(rhythm.weekday) && (0..<1440).contains(rhythm.minutes)
    }

    func item(_ id: UUID?) -> Inspiration? { items.first { $0.id == id } }
    func carried(on day: String) -> Inspiration? { item(moments.last { $0.day == day }?.item) }

    mutating func put(_ item: Inspiration) {
        if let index = items.firstIndex(where: { $0.id == item.id }) { items[index] = item }
        else { items.insert(item, at: 0) }
    }

    mutating func carry(_ id: UUID, on day: String) {
        guard let value = item(id), carried(on: day)?.id != id else { return }
        moments.append(Moment(item: id, day: day, title: value.title, words: value.words))
    }

    mutating func remove(_ id: UUID) {
        items.removeAll { $0.id == id }
        moments.removeAll { $0.item == id }
    }

    var candidates: [Inspiration] { items.filter { !rhythm.favoritesOnly || $0.favorite } }
    var request: UNNotificationRequest? { candidates.isEmpty ? nil : rhythm.request }

    /// Rotate on local calendar days, without recording visits or changing the morning choice.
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

    func display(in place: InspirationRhythm.Place, at date: Date, calendar: Calendar) -> Inspiration? {
        if place != .pre, let choice = carried(on: PlanningDate.key(date, calendar: calendar)) { return choice }
        guard rhythm.place == place else { return nil }
        return invitation(at: date, calendar: calendar)
    }
}

/// Separate, immutable media copies survive Card attachment housekeeping.
enum InspirationFiles {
    static let directory = URL.applicationSupportDirectory.appending(path: "InspirationMedia", directoryHint: .isDirectory)
    static func url(_ name: String) -> URL? {
        let parts = name.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2, UUID(uuidString: String(parts[0])) != nil,
              (1...12).contains(parts[1].count), parts[1].allSatisfy({ $0.isLetter || $0.isNumber })
        else { return nil }
        return directory.appending(path: name)
    }

    static func copy(_ source: URL) throws -> String {
        let name = UUID().uuidString + "." + source.pathExtension.lowercased()
        guard let target = url(name), try source.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
        else { throw CocoaError(.fileReadUnsupportedScheme) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        do { try FileManager.default.copyItem(at: source, to: target) }
        catch { discard(name); throw error }
        return name
    }

    static func discard(_ name: String?) {
        if let name, let file = url(name) { try? FileManager.default.removeItem(at: file) }
    }
}

@MainActor @Observable
final class InspirationStore {
    static let shared = InspirationStore(file: URL.applicationSupportDirectory.appending(path: "Inspirations.json"))
    private let file: URL
    private(set) var library = InspirationLibrary()
    private(set) var loaded = false
    private(set) var loadError: String?
    private(set) var reminderError: String?
    @ObservationIgnored private var reminderTask: Task<Void, Never>?

    init(file: URL) { self.file = file }

    enum Failure: LocalizedError {
        case invalid, conflict
        var errorDescription: String? {
            switch self {
            case .invalid: "Unable to read this collection safely. Your saved file was left in place."
            case .conflict: "The collection changed. Reopen it before saving again."
            }
        }
    }

    private func read() throws -> InspirationLibrary {
        let data: Data
        do { data = try Data(contentsOf: file) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return .init() }
        guard let saved = try? JSONDecoder().decode(InspirationLibrary.self, from: data), saved.valid
        else { throw Failure.invalid }
        return saved
    }

    func load() {
        guard !loaded else { return }
        do {
            library = try read()
            loaded = true
            loadError = nil
            if self === Self.shared && library.rhythm.notify { reconcile() }
        } catch { loadError = error.localizedDescription }
    }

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

    func prepareForRemoval() async {
        await reminderTask?.value
        library = InspirationLibrary()
        loaded = false
        loadError = nil
        reminderError = nil
    }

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
