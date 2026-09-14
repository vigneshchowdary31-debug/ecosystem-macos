import Foundation
import Combine

/// Protocol managing CRUD operations for trusted peer devices, isolated to @MainActor.
@MainActor
public protocol TrustedDeviceStore: AnyObject {
    /// Reactive publisher emitting the latest list of trusted devices.
    var devicesPublisher: AnyPublisher<[TrustedDevice], Never> { get }
    
    /// Persists a trusted device. If the device exists (matching deviceId), it updates its fields.
    func saveDevice(_ device: TrustedDevice) throws
    
    /// Retrieves a single trusted device by device ID.
    func getDevice(id: String) throws -> TrustedDevice?
    
    /// Retrieves all registered trusted devices.
    func getAllDevices() throws -> [TrustedDevice]
    
    /// Deletes a trusted device by device ID.
    func deleteDevice(id: String) throws
}
