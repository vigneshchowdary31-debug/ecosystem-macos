import Foundation

/// Repository contract for managing storage and retrieval of trusted companion devices.
public protocol TrustedDevicesRepository {
    /// Retrieves all registered trusted devices.
    func fetchAllDevices() async throws -> [TrustedDevice]
    
    /// Persists a newly paired companion device.
    func saveDevice(_ device: TrustedDevice) async throws
    
    /// Removes a device from the trusted list.
    func removeDevice(by id: String) async throws
}
