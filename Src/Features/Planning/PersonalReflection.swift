// --------------------------------------------------------------------------------------------------
// @file PersonalReflection.swift
// @brief Optional weekly questions and checked, device-local reflection history
// --------------------------------------------------------------------------------------------------
import Foundation

struct PersonalReflectionQuestion: Identifiable, Equatable
{
    let id: String
    let topic: String
    let text: String
    static let all: [Self] = [
        .init(id: "show-up", topic: "Becoming", text: "How would you like to show up for the people you care about?"),
        .init(id: "younger-self", topic: "Becoming", text: "What kind of person would a younger you look up to?"),
        .init(id: "destination", topic: "Direction", text: "If you get what you want, where might that take you?"),
        .init(id: "still-yours", topic: "Direction", text: "Is something you are pursuing still something you want?"),
        .init(id: "felt-like-you", topic: "Meaning", text: "Which part of your week felt most like the life you want?"),
        .init(id: "small-expression", topic: "Becoming", text: "What is one small way you could live your intentions today?"),
        .init(id: "partner", topic: "Relationships", text: "What kind of partner do you want to be, and what could you ask to understand what matters to them?"),
        .init(id: "friend", topic: "Relationships", text: "What does being an attentive friend look like in your life right now?"),
        .init(id: "room", topic: "Meaning", text: "What would you like to make more room for, even if it produces nothing?"),
        .init(id: "let-go", topic: "Direction", text: "What expectation could you set down to make room for what matters?"),
        .init(id: "noticed", topic: "Meaning", text: "What small moment would you like to notice more often?"),
        .init(id: "kindness", topic: "Becoming", text: "What would treating yourself with kindness look like today?")
    ]
}

struct PersonalReflectionEntry: Codable, Equatable, Identifiable
{
    enum Feedback: String, Codable, CaseIterable, Identifiable
    {
        case helpful = "Helpful", notForMe = "Not for me", anotherTime = "Another time"
        var id: String { rawValue }
    }
    let id: UUID
    let questionID: String
    let question: String // Retain exactly the wording that was answered
    let topic: String
    let createdAt: Date
    var updatedAt: Date
    var response: String
    var feedback: Feedback?
}

struct PersonalReflectionDocument: Codable, Equatable
{
    var version = 1
    var invitationsEnabled = true
    var choiceWeek: String?
    var questionID: String?
    var dismissedDay: String?
    var lastAnsweredWeek: String?
    var entries: [PersonalReflectionEntry] = []
}

enum PersonalReflectionStore
{
    static let key = "Plenact.PersonalReflections.v1"
    enum Failure: LocalizedError
    {
        case invalid, conflict, write
        var errorDescription: String?
        {
            switch self
            {
            case .invalid: "Saved reflections could not be read safely. Your stored data has been retained"
            case .conflict: "This reflection changed in another view. Reopen it before saving your edits"
            case .write: "Your reflection could not be saved. Please try again"
            }
        }
    }
    static func load(from defaults: UserDefaults = .standard) throws -> PersonalReflectionDocument
    {
        guard let value = defaults.object(forKey: key) else { return .init() }
        guard let data = value as? Data,
              let result = try? JSONDecoder().decode(PersonalReflectionDocument.self, from: data),
              result.version == 1, Set(result.entries.map(\.id)).count == result.entries.count,
              result.entries.allSatisfy({ !$0.response.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        else { throw Failure.invalid }
        return result
    }
    static func save(_ value: PersonalReflectionDocument, replacing previous: PersonalReflectionDocument,
                     to defaults: UserDefaults = .standard) throws
    {
        guard try load(from: defaults) == previous else { throw Failure.conflict }
        let data = try JSONEncoder().encode(value)
        guard value.version == 1, Set(value.entries.map(\.id)).count == value.entries.count,
              value.entries.allSatisfy({ !$0.response.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        else { throw Failure.invalid }
        guard value != previous else { return }
        guard VerifiedPreferenceWrite.save(data, forKey: key, to: defaults) else { throw Failure.write }
    }
    static func saveEntry(_ proposed: PersonalReflectionEntry, replacing expected: PersonalReflectionEntry?,
                          at date: Date = .now, to defaults: UserDefaults = .standard) throws -> PersonalReflectionEntry
    {
        let previous = try load(from: defaults)
        guard previous.entries.first(where: { $0.id == proposed.id }) == expected else { throw Failure.conflict }
        var next = previous
        var value = proposed
        value.response = value.response.trimmingCharacters(in: .whitespacesAndNewlines)
        value.updatedAt = date
        if let index = next.entries.firstIndex(where: { $0.id == value.id }) { next.entries[index] = value }
        else { next.entries.append(value); next.lastAnsweredWeek = weekKey(date) }
        try save(next, replacing: previous, to: defaults)
        return value
    }
    static func deleteEntry(_ entry: PersonalReflectionEntry, from defaults: UserDefaults = .standard) throws
    {
        let previous = try load(from: defaults)
        guard previous.entries.first(where: { $0.id == entry.id }) == entry else { throw Failure.conflict }
        var next = previous; next.entries.removeAll { $0.id == entry.id }
        try save(next, replacing: previous, to: defaults)
    }
    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String
    {
        let p = calendar.dateComponents([.era, .year, .month, .day], from: date)
        return "\(p.era ?? 0)-\(p.year ?? 0)-\(p.month ?? 0)-\(p.day ?? 0)"
    }
    static func weekKey(_ date: Date, calendar: Calendar = .current) -> String
    {
        dayKey(calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date), calendar: calendar)
    }
    static func question(in value: PersonalReflectionDocument, at date: Date, calendar: Calendar = .current) -> PersonalReflectionQuestion
    {
        if value.choiceWeek == weekKey(date, calendar: calendar),
           let chosen = PersonalReflectionQuestion.all.first(where: { $0.id == value.questionID }) { return chosen }
        // Civil-day arithmetic keeps selection steady through daylight saving changes
        let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date
        let anchor = calendar.date(from: DateComponents(year: 2020, month: 1, day: 1)) ?? .distantPast
        let weeks = (calendar.dateComponents([.day], from: anchor, to: start).day ?? 0) / 7
        let count = PersonalReflectionQuestion.all.count
        return PersonalReflectionQuestion.all[((weeks % count) + count) % count]
    }
    static func shouldInvite(_ value: PersonalReflectionDocument, at date: Date, calendar: Calendar = .current) -> Bool
    {
        value.invitationsEnabled && value.lastAnsweredWeek != weekKey(date, calendar: calendar)
            && value.dismissedDay != dayKey(date, calendar: calendar)
    }
    static func chooseAnother(_ value: inout PersonalReflectionDocument, at date: Date, calendar: Calendar = .current)
    {
        let current = question(in: value, at: date, calendar: calendar)
        let index = PersonalReflectionQuestion.all.firstIndex(where: { $0.id == current.id }) ?? 0
        value.choiceWeek = weekKey(date, calendar: calendar)
        value.questionID = PersonalReflectionQuestion.all[(index + 1) % PersonalReflectionQuestion.all.count].id
    }
}
