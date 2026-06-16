import Foundation

/// Implementation of TrustedDevicesRepository isolated to the @MainActor, delegating to TrustedDeviceStore.
@MainActor
public final class TrustedDevicesRepositoryImpl: TrustedDevicesRepository {
    @Inject private var deviceStore: TrustedDeviceStore
    
    public init() {}
    
    public func fetchAllDevices() async throws -> [TrustedDevice] {
        try deviceStore.getAllDevices()
    }
    
    public func saveDevice(_ device: TrustedDevice) async throws {
        try deviceStore.saveDevice(device)
    }
    
    public func removeDevice(by id: String) async throws {
        try deviceStore.deleteDevice(id: id)
    }
}
