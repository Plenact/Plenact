// -------------------------------------------------------------------------------------------------
// @file       PersonalReflection.swift
// @brief      Optional weekly questions and checked, device-local reflection history
// @details    Pairs questions with dated responses and controls when to invite another reflection
//
// -------------------------------------------------------------------------------------------------
import Foundation

///
/// Personal reflection question
///
/// @section    Purpose
///     Describe one prompt available for personal reflection
///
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

///
/// Personal reflection entry
///
/// @section    Purpose
///     Associate a written response with its question and date
///
struct PersonalReflectionEntry: Codable, Equatable, Identifiable
{
    ///
    /// Feedback for PersonalReflectionEntry
    ///
    /// @section    Purpose
    ///     Record the response to a reflection prompt
    ///
    enum Feedback: String, Codable, CaseIterable, Identifiable
    {
        case helpful = "Helpful", notForMe = "Not for me", anotherTime = "Another time"

        ///
        /// @fcn        PersonalReflectionEntry.Feedback.id
        /// @brief      Identify Feedback values
        /// @details    Returns `rawValue`
        ///
        /// @return     (String) id
        ///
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

///
/// Personal reflection document
///
/// @section    Purpose
///     Keep reflection preferences and response history in one saved record
///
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

///
/// Personal reflection store
///
/// @section    Purpose
///     Persist answers and decide when to offer the next prompt
///
enum PersonalReflectionStore
{
    static let key = "Plenact.PersonalReflections.v1"

    ///
    /// Failure for PersonalReflectionStore
    ///
    /// @section    Purpose
    ///     Explain why a reflection could not be read or saved
    ///
    enum Failure: LocalizedError
    {
        case invalid, conflict, write

        ///
        /// @fcn        PersonalReflectionStore.Failure.errorDescription
        /// @brief      Describe the failure to the user
        /// @details    Maps each case to its error description, including `invalid`, `conflict` and
        ///             `write`
        ///
        /// @return     (String?) error description when available
        ///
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

    ///
    /// @fcn        PersonalReflectionStore.load(from:)
    /// @brief      Read the reflection document
    /// @details    Requires a value from `defaults.object(forKey: key)` before continuing
    ///
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (PersonalReflectionDocument) load
    ///
    /// @throws     Reports `Failure.invalid`
    ///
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


    ///
    /// @fcn        PersonalReflectionStore.save(_:replacing:to:)
    /// @brief      Store the updated reflection document
    /// @details    Requires `try load(from: defaults) == previous` before continuing
    ///
    /// @param[in]  value     Input value
    /// @param[in]  previous  Previous (PersonalReflectionDocument)
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Reports `Failure.conflict`, `Failure.invalid` and `Failure.write`
    ///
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


    ///
    /// @fcn        PersonalReflectionStore.saveEntry(_:replacing:at:to:)
    /// @brief      Save entry for PersonalReflectionStore
    /// @details    Uses `previous.entries.first`, `value.response.trimmingCharacters` and
    ///             `next.entries.firstIndex`
    ///
    /// @param[in]  proposed  Proposed (PersonalReflectionEntry)
    /// @param[in]  expected  Expected (PersonalReflectionEntry?)
    /// @param[in]  date      Date used for the operation
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (PersonalReflectionEntry) save entry
    ///
    /// @throws     Reports `Failure.conflict`
    ///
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


    ///
    /// @fcn        PersonalReflectionStore.deleteEntry(_:from:)
    /// @brief      Delete entry for PersonalReflectionStore
    /// @details    Uses `previous.entries.first` and `next.entries.removeAll`
    ///
    /// @param[in]  entry     Entry (PersonalReflectionEntry)
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Reports `Failure.conflict`
    ///
    static func deleteEntry(_ entry: PersonalReflectionEntry, from defaults: UserDefaults = .standard) throws
    {
        let previous = try load(from: defaults)
        guard previous.entries.first(where: { $0.id == entry.id }) == entry else { throw Failure.conflict }
        var next = previous; next.entries.removeAll { $0.id == entry.id }
        try save(next, replacing: previous, to: defaults)
    }


    ///
    /// @fcn        PersonalReflectionStore.dayKey(_:calendar:)
    /// @brief      Resolve day key for PersonalReflectionStore
    /// @details    Uses `calendar.dateComponents`
    ///
    /// @param[in]  date      Date used for the operation
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     (String) day key
    ///
    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String
    {
        let p = calendar.dateComponents([.era, .year, .month, .day], from: date)
        return "\(p.era ?? 0)-\(p.year ?? 0)-\(p.month ?? 0)-\(p.day ?? 0)"
    }


    ///
    /// @fcn        PersonalReflectionStore.weekKey(_:calendar:)
    /// @brief      Resolve week key for PersonalReflectionStore
    /// @details    Uses `calendar.dateInterval` and `calendar.startOfDay`
    ///
    /// @param[in]  date      Date used for the operation
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     (String) week key
    ///
    static func weekKey(_ date: Date, calendar: Calendar = .current) -> String
    {
        dayKey(calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date), calendar: calendar)
    }


    ///
    /// @fcn        PersonalReflectionStore.question(in:at:calendar:)
    /// @brief      Resolve question for PersonalReflectionStore
    /// @details    Uses `PersonalReflectionQuestion.all.first`, `calendar.dateInterval` and
    ///             `calendar.date`
    ///
    /// @param[in]  value     Input value
    /// @param[in]  date      Date used for the operation
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     (PersonalReflectionQuestion) question
    ///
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


    ///
    /// @fcn        PersonalReflectionStore.shouldInvite(_:at:calendar:)
    /// @brief      Check whether PersonalReflectionStore should invite
    /// @details    Uses `weekKey` and `dayKey`
    ///
    /// @param[in]  value     Input value
    /// @param[in]  date      Date used for the operation
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    static func shouldInvite(_ value: PersonalReflectionDocument, at date: Date, calendar: Calendar = .current) -> Bool
    {
        value.invitationsEnabled && value.lastAnsweredWeek != weekKey(date, calendar: calendar)
            && value.dismissedDay != dayKey(date, calendar: calendar)
    }


    ///
    /// @fcn        PersonalReflectionStore.chooseAnother(_:at:calendar:)
    /// @brief      Choose another for PersonalReflectionStore
    /// @details    Uses `PersonalReflectionQuestion.all.firstIndex`
    ///
    /// @param[in,out] value     Input value
    /// @param[in]     date      Date used for the operation
    /// @param[in]     calendar  Calendar used for local date calculations
    ///
    /// @return     (Void) No return value
    ///
    static func chooseAnother(_ value: inout PersonalReflectionDocument, at date: Date, calendar: Calendar = .current)
    {
        let current = question(in: value, at: date, calendar: calendar)
        let index = PersonalReflectionQuestion.all.firstIndex(where: { $0.id == current.id }) ?? 0
        value.choiceWeek = weekKey(date, calendar: calendar)
        value.questionID = PersonalReflectionQuestion.all[(index + 1) % PersonalReflectionQuestion.all.count].id
    }
}
