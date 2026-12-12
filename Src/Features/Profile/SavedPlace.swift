// Named, user-entered addresses belong to the local profile, not live Card references.
import Foundation

struct SavedPlace: Identifiable, Hashable, Codable
{
    var id = UUID()
    var name: String
    var address: String

    var normalized: Self
    {
        var result = self
        result.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        result.address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        return result
    }
    var isValid: Bool { !normalized.name.isEmpty && !normalized.address.isEmpty }
}
