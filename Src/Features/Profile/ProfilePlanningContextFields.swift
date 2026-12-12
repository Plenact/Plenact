// --------------------------------------------------------------------------------------------------
// @file ProfilePlanningContextFields.swift
// @brief A quiet profile context editor and shared doorway to Personal reflections
// --------------------------------------------------------------------------------------------------
import SwiftUI

struct ProfilePlanningContextFields: View
{
    @Binding var context: String
    @State private var expanded: Bool
    @State private var showsReflections = false

    init(context: Binding<String>, initiallyExpanded: Bool = false)
    {
        _context = context
        _expanded = State(initialValue: initiallyExpanded)
    }

    var body: some View
    {
        DisclosureGroup(isExpanded: $expanded)
        {
            VStack(alignment: .leading, spacing: 16)
            {
                Text("What is shaping your days right now?")
                    .font(.subheadline.weight(.semibold))
                Text("Work, family, a new season, or something you are making room for. Share as much or as little as you like")
                    .font(.subheadline).foregroundStyle(.secondary)
                TextField("For example, balancing work, family, and time to study", text: $context, axis: .vertical)
                    .lineLimit(3 ... 7)
                    .textInputAutocapitalization(.sentences)
                    .accessibilityLabel("Planning context")
                    .accessibilityIdentifier("profile.context.text")
                Text("Save keeps this context in your profile")
                    .font(.footnote).foregroundStyle(.secondary)
                Divider()
                Button { showsReflections = true } label:
                {
                    HStack(alignment: .top, spacing: 12)
                    {
                        Image(systemName: "leaf").foregroundStyle(.teal).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 5)
                        {
                            Text("Personal reflections").font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                            Text("Explore questions and revisit your saved words")
                                .font(.caption).foregroundStyle(Color.secondary)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(Color.secondary)
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("profile.context.reflections")
                Text("Reflections save separately from your profile")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.top, 12)
        }
        label:
        {
            HStack(alignment: .top, spacing: 10)
            {
                Image(systemName: "calendar").foregroundStyle(.teal).frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5)
                {
                    Text("Planning context").font(.headline).foregroundStyle(Color.primary)
                    Text(context.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? "What is shaping your days right now?" : context.trimmingCharacters(in: .whitespacesAndNewlines))
                        .font(.caption).foregroundStyle(Color.secondary).lineLimit(2)
                }
                .multilineTextAlignment(.leading)
            }
            .padding(.vertical, 4)
        }
        .padding(.vertical, 10)
        .accessibilityIdentifier("profile.context.section")
        .sheet(isPresented: $showsReflections) { PersonalReflectionHistory() }
    }
}
