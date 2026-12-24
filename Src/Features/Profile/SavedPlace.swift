// -------------------------------------------------------------------------------------------------
// @file       SavedPlace.swift
// @brief      Named addresses on the local profile
// @details    Represents the user-entered place information available for reuse in plans
//
// -------------------------------------------------------------------------------------------------

// Named, user-entered addresses belong to the local profile, not live Card references.
import Foundation

///
/// Saved place
///
/// @section    Purpose
///     Keep a reusable address and name under a stable identity
///
struct SavedPlace: Identifiable, Hashable, Codable
{
    var id = UUID()
    var name: String
    var address: String

    ///
    /// @fcn        SavedPlace.normalized
    /// @brief      Resolve normalized for SavedPlace
    /// @details    Uses `name.trimmingCharacters` and `address.trimmingCharacters`
    ///
    /// @return     (Self) normalized
    ///
    var normalized: Self
    {
        var result = self
        result.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        result.address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        return result
    }

    ///
    /// @fcn        SavedPlace.isValid
    /// @brief      Check whether SavedPlace is valid
    /// @details    Evaluates `!normalized.name.isEmpty && !normalized.address.isEmpty`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var isValid: Bool { !normalized.name.isEmpty && !normalized.address.isEmpty }
}
