import Foundation

/// Repository contract for managing retrieval and persistence of the local macOS device identity.
public protocol IdentityRepository {
    /// Retrieves the existing device identity from persistent storage.
    /// - Returns: The existing `DeviceIdentity` if configured, or nil.
    func fetchLocalIdentity() async throws -> DeviceIdentity?
    
    /// Persists a newly generated device identity to secure storage.
    /// - Parameter identity: The identity details to persist.
    func saveLocalIdentity(_ identity: DeviceIdentity) async throws
    
    /// Generates a new stable device identity (keys, advertising identifier, deviceId).
    /// - Returns: Newly constructed `DeviceIdentity`.
    func generateNewIdentity() async throws -> DeviceIdentity
}
