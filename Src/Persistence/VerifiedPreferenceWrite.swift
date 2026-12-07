// -------------------------------------------------------------------------------------------------
// @file       VerifiedPreferenceWrite.swift
// @brief      Shared single-key preference write verification and rollback
// @details    Preserves the planning stores' existing synchronization and readback checks.
//             This is not a multi-store transaction or a concurrent compare-and-swap operation.
// -------------------------------------------------------------------------------------------------
import Foundation


/// @section Purpose
///     Keep byte-write verification consistent while callers retain validation and error ownership.
enum VerifiedPreferenceWrite
{
    /// @fcn        VerifiedPreferenceWrite.save
    /// @brief      Write encoded bytes and restore the prior value on verification failure.
    /// @details    Retains the original property-list value, including non-Data values. A rejected
    ///             synchronization or mismatched readback restores that value or removes a new key.
    /// @param[in]  data      Already encoded candidate bytes.
    /// @param[in]  key       Single preference key owned by the caller.
    /// @param[in]  defaults  Preference store used for this operation.
    /// @return     (Bool) True when synchronization and byte readback both accept the candidate.
    /// @note       Rollback retains the existing in-process preference behavior; no stronger disk
    ///             durability guarantee or transaction across keys is implied.
    static func save(_ data: Data, forKey key: String, to defaults: UserDefaults) -> Bool
    {
        let previous = defaults.object(forKey: key)
        defaults.set(data, forKey: key)
        guard defaults.synchronize(), defaults.data(forKey: key) == data else
        {
            if let previous
            {
                defaults.set(previous, forKey: key)
            }
            else
            {
                defaults.removeObject(forKey: key)
            }
            return false
        }
        return true
    }
}
