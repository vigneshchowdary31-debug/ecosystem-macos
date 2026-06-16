import Foundation

/// Protocol managing the retrieval, generation, and updates of the macOS device identity.
@MainActor
public protocol IdentityManager {
    /// Retrieves the current `DeviceIdentity`. If none exists, it generates and persists one.
    /// - Returns: Stable `DeviceIdentity` with persisted UUIDs and name.
    func getIdentity() async throws -> DeviceIdentity
    
    /// Updates the local device display name.
    /// - Parameter name: New display name.
    /// - Returns: The updated `DeviceIdentity` object.
    func updateDeviceName(_ name: String) async throws -> DeviceIdentity
}
