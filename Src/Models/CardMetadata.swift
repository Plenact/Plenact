// -------------------------------------------------------------------------------------------------
// @file       CardMetadata.swift
// @brief      Supplemental information for Cards and Notes
// @details    Represents searchable fields and the queries used to match stored metadata
//
// -------------------------------------------------------------------------------------------------

import Foundation

///
/// Supplemental search context. The creation place is independent of the planned destination.
///
/// @section    Purpose
///     Preserve searchable context separately from an item's visible description
///
struct CardMetadata: Codable, Hashable, Sendable {
    ///
    /// Field for CardMetadata
    ///
    /// @section    Purpose
    ///     Associate a named metadata value with a stable field identifier
    ///
    struct Field: Codable, Hashable, Sendable, Identifiable {
        var id = UUID()
        var name = ""
        var value = ""
    }

    var id = UUID()
    var keywords: [String] = []
    var fields: [Field] = []
    var creationPlace: String?

    ///
    /// @fcn        CardMetadata.key(_:)
    /// @brief      Resolve key for CardMetadata
    /// @details    Uses `text.trimmingCharacters`
    ///
    /// @param[in]  text  Text to process
    ///
    /// @return     (String) key
    ///
    static func key(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }


    ///
    /// @fcn        CardMetadata.unique(_:)
    /// @brief      Resolve unique for CardMetadata
    /// @details    Uses `words.map` and `seen.insert`
    ///
    /// @param[in]  words  Words ([String])
    ///
    /// @return     ([String]) unique
    ///
    static func unique(_ words: [String]) -> [String] {
        var seen = Set<String>()
        return words.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert(key($0)).inserted }
    }


    ///
    /// @fcn        CardMetadata.nonempty
    /// @brief      Resolve nonempty for CardMetadata
    /// @details    Returns `keywords.isEmpty && fields.isEmpty && creationPlace == nil ? nil :
    ///             self`
    ///
    /// @return     (Self?) nonempty when available
    ///
    var nonempty: Self? { keywords.isEmpty && fields.isEmpty && creationPlace == nil ? nil : self }

    ///
    /// @fcn        CardMetadata.forCapture
    /// @brief      Resolve for capture for CardMetadata
    /// @details    Sets `copy` and `copy.id` before returning
    ///
    /// @return     (Self?) for capture when available
    ///
    func forCapture() -> Self? {
        var copy = self
        copy.id = UUID()
        return copy.nonempty
    }


    ///
    /// @fcn        CardMetadata.copied
    /// @brief      Resolve copied for CardMetadata
    /// @details    Sets `copy`, `copy.id` and `copy.creationPlace` before returning
    ///
    /// @return     (Self?) copied when available
    ///
    var copied: Self? {
        var copy = self
        copy.id = UUID()
        copy.creationPlace = nil
        return copy.nonempty
    }

    ///
    /// @fcn        CardMetadata.valid
    /// @brief      Check the valid condition for CardMetadata
    /// @details    Uses `Self.unique`, `fields.map` and `fields.allSatisfy`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var valid: Bool {
        nonempty != nil && Self.unique(keywords) == keywords &&
        Set(fields.map(\.id)).count == fields.count &&
        fields.allSatisfy { !Self.key($0.name).isEmpty && !Self.key($0.value).isEmpty }
    }

    // Same opaque native/portable history transport as completion events. Never a user revision.
    static let marker = "plenact.searchMetadata.v1"

    ///
    /// Payload for CardMetadata
    ///
    /// @section    Purpose
    ///     Encode supplemental values and distinguish absent history from recorded history
    ///
    struct Payload: Codable {
        let value: CardMetadata
        let hadHistory: Bool
    }

    ///
    /// @fcn        CardMetadata.extract(from:)
    /// @brief      Resolve extract for CardMetadata
    /// @details    Requires a value from `history` before continuing
    ///
    /// @param[in,out] history  History (inout [CardEditRecord]?)
    ///
    /// @return     (CardMetadata?) extract when available
    ///
    /// @throws     Reports `CocoaError`
    ///
    static func extract(from history: inout [CardEditRecord]?) throws -> CardMetadata? {
        guard let records = history else { return nil }
        let matches = records.indices.filter { records[$0].changes.contains { $0.field == marker } }
        guard let index = matches.first else { return nil }
        let record = records[index]
        guard matches.count == 1, record.changes.count == 1, let data = record.changes.first?.newValue
        else { throw CocoaError(.coderReadCorrupt) }
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        guard payload.value.valid else { throw CocoaError(.coderReadCorrupt) }
        history?.remove(at: index)
        if !payload.hadHistory && history?.isEmpty == true { history = nil }
        return payload.value
    }


    ///
    /// @fcn        CardMetadata.carrier(hadHistory:)
    /// @brief      Resolve carrier for CardMetadata
    /// @details    Requires `valid` before continuing
    ///
    /// @param[in]  hadHistory  Had history (Bool)
    ///
    /// @return     (CardEditRecord) carrier
    ///
    /// @throws     Reports `CocoaError`
    ///
    func carrier(hadHistory: Bool) throws -> CardEditRecord {
        guard valid else { throw CocoaError(.coderInvalidValue) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let bytes = try encoder.encode(Payload(value: self, hadHistory: hadHistory))
        return CardEditRecord(id: id, timestamp: Date(timeIntervalSince1970: 0),
            changes: [.init(field: Self.marker, previousValue: nil, newValue: bytes)])
    }
}

extension KanbanCard {
    ///
    /// @fcn        KanbanCard.searchContext
    /// @brief      Search context for KanbanCard
    /// @details    Uses `metadata.fields.flatMap`
    ///
    /// @return     ([String]) search context
    ///
    var searchContext: [String] {
        var text = [location, metadata?.creationPlace, creationHistory?.context?.author?.label,
                    creationHistory?.context?.origin?.label, lastEditHistory?.context?.author?.label].compactMap { $0 }
        if let metadata {
            text += metadata.keywords
            text += metadata.fields.flatMap { [$0.name, $0.value, "\($0.name) \($0.value)"] }
        }
        return text
    }
}

///
/// Parse once per search, keeping ordinary punctuation and unknown prefixes literal.
///
/// @section    Purpose
///     Match search terms against supplemental fields
///
struct MetadataQuery {
    static let pattern = try! NSRegularExpression(
        pattern: #"(?i)(?<!\S)(has(?=:no-keywords(?:\s|$))|keyword|created|updated|author|editor|location|captured|origin|field):(?:"([^"]+)"|([^\s"]+))(?=\s|$)"#)
    let text: String
    private var filters: [(String, String)] = []
    let now: Date
    let calendar: Calendar

    ///
    /// @fcn        MetadataQuery.init(_:now:calendar:)
    /// @brief      Initialize MetadataQuery
    /// @details    Sets `now` and `calendar` during construction
    ///
    /// @param[in]  query     Search text to match
    /// @param[in]  now       Reference time for comparisons
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     (MetadataQuery) Initialized instance
    ///
    init(_ query: String, now: Date = .now, calendar: Calendar = .current) {
        self.now = now
        self.calendar = calendar
        let input = query as NSString
        let range = NSRange(location: 0, length: input.length)
        for match in Self.pattern.matches(in: query, range: range) {
            let value = match.range(at: 2).location == NSNotFound ? 3 : 2
            filters.append((input.substring(with: match.range(at: 1)).lowercased(),
                            input.substring(with: match.range(at: value))))
        }
        text = filters.isEmpty ? query : Self.pattern.stringByReplacingMatches(in: query, range: range, withTemplate: "")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }


    ///
    /// @fcn        MetadataQuery.matches(_:_:)
    /// @brief      Check whether MetadataQuery matches
    /// @details    Uses `period.lowercased`, `PlanningDate.key` and `token.hasPrefix`
    ///
    /// @param[in]  stamp   Stamp (Date?)
    /// @param[in]  period  Period (String)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private func matches(_ stamp: Date?, _ period: String) -> Bool {
        guard let stamp else { return false }
        let token = period.lowercased()
        let unit: Calendar.Component
        switch token {
        case "today", "yesterday": unit = .day
        case "this-week", "last-week": unit = .weekOfYear
        case "this-month", "last-month": unit = .month
        default: return PlanningDate.key(stamp, calendar: calendar) == token
        }
        let offset = token == "yesterday" || token.hasPrefix("last-") ? -1 : 0
        guard let reference = calendar.date(byAdding: unit, value: offset, to: now),
              let interval = calendar.dateInterval(of: unit, for: reference) else { return false }
        return stamp >= interval.start && stamp < interval.end
    }


    ///
    /// @fcn        MetadataQuery.accepts(_:)
    /// @brief      Check the accepts condition for MetadataQuery
    /// @details    Uses `filters.allSatisfy`, `text?.localizedStandardContains` and
    ///             `value.lowercased`
    ///
    /// @param[in]  card  Card to process
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func accepts(_ card: KanbanCard) -> Bool {
        filters.allSatisfy { key, value in

            ///
            /// @fcn        MetadataQuery.accepts.has(_:)
            /// @brief      Check the has condition for accepts
            /// @details    Evaluates `text?.localizedStandardContains(value) == true`
            ///
            /// @param[in]  text  Text to process
            ///
            /// @return     (Bool) Whether the condition holds
            ///
            func has(_ text: String?) -> Bool { text?.localizedStandardContains(value) == true }


            switch key {
            case "has": return value.lowercased() == "no-keywords" && card.metadata?.keywords.isEmpty != false
            case "keyword": return card.metadata?.keywords.contains { CardMetadata.key($0) == CardMetadata.key(value) } == true
            case "created": return matches(card.createdAt, value)
            case "updated": return matches(card.lastEditHistory?.timestamp, value)
            case "author": return has(card.creationHistory?.context?.author?.label)
            case "editor": return has(card.lastEditHistory?.context?.author?.label)
            case "origin": return has(card.creationHistory?.context?.origin?.label)
            case "location": return has(card.location)
            case "captured": return has(card.metadata?.creationPlace)
            case "field": return card.metadata?.fields.contains { has($0.name) || has($0.value) } == true
            default: return false
            }
        }
    }
}
