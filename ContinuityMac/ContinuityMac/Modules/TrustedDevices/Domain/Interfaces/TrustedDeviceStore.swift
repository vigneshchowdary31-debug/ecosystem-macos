import Foundation

/// Protocol managing CRUD operations for trusted peer devices.
@MainActor
public protocol TrustedDeviceStore {
    /// Persists a trusted device. If the device exists (matching deviceId), it updates its fields.
    func saveDevice(_ device: TrustedDevice) throws
    
    /// Retrieves a single trusted device by device ID.
    func getDevice(id: String) throws -> TrustedDevice?
    
    /// Retrieves all registered trusted devices.
    func getAllDevices() throws -> [TrustedDevice]
    
    /// Deletes a trusted device by device ID.
    func deleteDevice(id: String) throws
}
