// --------------------------------------------------------------------------------------------------
// @file ProfilePersonalDirection.swift
// @brief Optional user-authored values and direction, retained as part of the local profile
// --------------------------------------------------------------------------------------------------
import Foundation
import SwiftUI

struct ProfilePersonalDirection: Codable, Hashable
{
    var values: [String] = []
    var becoming = ""
    var reminder = ""
    static let suggestions = ["Connection", "Creativity", "Health", "Learning", "Family", "Faith", "Kindness", "Community", "Freedom", "Rest"]
    var isEmpty: Bool { values.isEmpty && becoming.isEmpty && reminder.isEmpty }
    func normalized(adding customValues: String = "") -> Self
    {
        var result = self; var seen = Set<String>()
        result.values = (values + customValues.split(separator: ",").map(String.init)).compactMap
        { value in
            let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty, seen.insert(value.lowercased()).inserted else { return nil }
            return value
        }
        result.becoming = becoming.trimmingCharacters(in: .whitespacesAndNewlines)
        result.reminder = reminder.trimmingCharacters(in: .whitespacesAndNewlines)
        return result
    }
    init(values: [String] = [], becoming: String = "", reminder: String = "")
    { self.values = values; self.becoming = becoming; self.reminder = reminder }
    private enum CodingKeys: String, CodingKey { case values, becoming, reminder }
    init(from decoder: Decoder) throws
    {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        values = try c.decodeIfPresent([String].self, forKey: .values) ?? []
        becoming = try c.decodeIfPresent(String.self, forKey: .becoming) ?? ""
        reminder = try c.decodeIfPresent(String.self, forKey: .reminder) ?? ""
    }
}

struct ProfilePersonalDirectionFields: View
{
    @Binding var direction: ProfilePersonalDirection
    @Binding var customValues: String
    @State private var showsDirection: Bool
    @State private var showsValues: Bool
    @State private var showsBecoming: Bool
    @State private var showsReminder: Bool
    init(direction: Binding<ProfilePersonalDirection>, customValues: Binding<String>, initiallyExpanded: Bool = false)
    {
        _direction = direction; _customValues = customValues
        _showsDirection = State(initialValue: initiallyExpanded)
        _showsValues = State(initialValue: initiallyExpanded)
        _showsBecoming = State(initialValue: initiallyExpanded)
        _showsReminder = State(initialValue: initiallyExpanded)
    }
    var body: some View
    {
        DisclosureGroup(isExpanded: $showsDirection)
        {
            VStack(alignment: .leading, spacing: 18)
            {
                Text("A place for what matters and who you are becoming. Everything here is optional")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                DisclosureGroup(isExpanded: $showsValues)
                {
                    VStack(alignment: .leading, spacing: 12)
                    {
                        Text("Choose what feels meaningful, or use your own words")
                            .font(.subheadline).foregroundStyle(.secondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 115), spacing: 8)], alignment: .leading, spacing: 8)
                        {
                            ForEach(ProfilePersonalDirection.suggestions, id: \.self)
                            { value in
                                let selected = direction.values.contains { $0.caseInsensitiveCompare(value) == .orderedSame }
                                Button {
                                    direction.values.removeAll { $0.caseInsensitiveCompare(value) == .orderedSame }
                                    if !selected { direction.values.append(value) }
                                } label: {
                                    Label(value, systemImage: selected ? "checkmark" : "plus")
                                        .font(.subheadline).foregroundStyle(.primary)
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .background(selected ? Color.teal.opacity(0.16) : Color.secondary.opacity(0.07), in: Capsule())
                                }.buttonStyle(.plain).accessibilityAddTraits(selected ? [.isSelected] : [])
                            }
                        }
                        ForEach(direction.values.filter { value in !ProfilePersonalDirection.suggestions.contains(where: { $0.caseInsensitiveCompare(value) == .orderedSame }) }, id: \.self)
                        { value in
                            Button { direction.values.removeAll { $0 == value } } label: {
                                HStack { Text(value); Spacer(); Image(systemName: "xmark.circle") }
                            }.buttonStyle(.plain).frame(minHeight: 44).accessibilityLabel("Remove value: " + value)
                        }
                        TextField("Other values, separated by commas", text: $customValues, axis: .vertical)
                            .textInputAutocapitalization(.sentences)
                            .accessibilityIdentifier("profile.direction.customValues")
                    }.padding(.top, 12)
                }
                label: { fieldTitle("What matters to me", summary: direction.values.isEmpty ? "Values that feel like yours" : direction.values.joined(separator: " · "), symbol: "heart") }
                Divider()
                DisclosureGroup(isExpanded: $showsBecoming)
                {
                    VStack(alignment: .leading, spacing: 8)
                    {
                        Text("What qualities would you like to practice?").font(.subheadline).foregroundStyle(.secondary)
                        TextField("Someone who listens carefully and follows through", text: $direction.becoming, axis: .vertical)
                            .lineLimit(3 ... 7).accessibilityIdentifier("profile.direction.becoming")
                        Text("This can change as you do").font(.caption).foregroundStyle(.secondary)
                    }.padding(.top, 12)
                }
                label: { fieldTitle("Who I’m becoming", summary: direction.becoming.isEmpty ? "A direction, at your own pace" : direction.becoming, symbol: "sunrise") }
                Divider()
                DisclosureGroup(isExpanded: $showsReminder)
                {
                    VStack(alignment: .leading, spacing: 8)
                    {
                        Text("A few words you would like to come back to").font(.subheadline).foregroundStyle(.secondary)
                        TextField("One useful step is enough", text: $direction.reminder, axis: .vertical)
                            .lineLimit(2 ... 5).accessibilityIdentifier("profile.direction.reminder")
                    }.padding(.top, 12)
                }
                label: { fieldTitle("A reminder to myself", summary: direction.reminder.isEmpty ? "Your own words of encouragement" : direction.reminder, symbol: "quote.bubble") }
                Text("Save keeps these words in your profile. Return whenever your direction changes")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.top, 12)
        }
        label:
        {
            HStack(alignment: .top, spacing: 10)
            {
                Image(systemName: "leaf").foregroundStyle(.teal).frame(width: 24).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5)
                {
                    Text("A little more you").font(.headline).foregroundStyle(Color.primary)
                    Text(directionSummary).font(.caption).foregroundStyle(Color.secondary).lineLimit(2)
                }
                .multilineTextAlignment(.leading)
            }
            .padding(.vertical, 4)
        }
        .padding(.vertical, 10)
        .accessibilityIdentifier("profile.direction.section")
    }

    private var directionSummary: String
    {
        let words = direction.normalized(adding: customValues)
        let parts = [words.values.joined(separator: " · "), words.becoming, words.reminder].filter { !$0.isEmpty }
        return parts.isEmpty ? "What matters and who you are becoming" : parts.joined(separator: " · ")
    }

    private func fieldTitle(_ title: String, summary: String, symbol: String) -> some View
    {
        HStack(alignment: .top, spacing: 10)
        {
            Image(systemName: symbol).foregroundStyle(.teal).frame(width: 24)
            VStack(alignment: .leading, spacing: 4)
            {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                Text(summary).font(.caption).foregroundStyle(Color.secondary).lineLimit(2)
            }
        }.padding(.vertical, 4)
    }
}
