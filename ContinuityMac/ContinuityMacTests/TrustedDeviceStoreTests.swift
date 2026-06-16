import Testing
import Foundation
@testable import ContinuityMac

// MARK: - Test Suite
@Suite("TrustedDeviceStore Tests")
@MainActor
struct TrustedDeviceStoreTests {
    private let testFileURL: URL
    private let store: FileTrustedDeviceStore
    
    init() {
        // Create a temporary test file URL to ensure isolation
        let tempDirectory = FileManager.default.temporaryDirectory
        let uniqueFilename = "test_trusted_devices_\(UUID().uuidString).json"
        self.testFileURL = tempDirectory.appendingPathComponent(uniqueFilename)
        
        self.store = FileTrustedDeviceStore(fileURL: testFileURL)
    }
    
    // Cleanup helper called at the end of each test case
    private func cleanup() {
        try? FileManager.default.removeItem(at: testFileURL)
    }
    
    @Test("Saves and retrieves a trusted device")
    func testSaveAndGetDevice() throws {
        defer { cleanup() }
        
        let device = TrustedDevice(
            deviceId: "device-123",
            name: "Android-Test-Device",
            publicKeyEd25519: "Ed25519PublicKeyString",
            advertisingIdentifier: "AdvertisingIdentifierUUID",
            ipAddress: "192.168.1.10",
            pairingDate: Date()
        )
        
        try store.saveDevice(device)
        
        let retrieved = try store.getDevice(id: "device-123")
        #expect(retrieved != nil)
        #expect(retrieved?.deviceId == device.deviceId)
        #expect(retrieved?.name == device.name)
        #expect(retrieved?.publicKeyEd25519 == device.publicKeyEd25519)
        #expect(retrieved?.advertisingIdentifier == device.advertisingIdentifier)
        #expect(retrieved?.ipAddress == device.ipAddress)
        #expect(retrieved?.pairingDate != nil)
    }
    
    @Test("Updates existing device when ID matches")
    func testUpdateDevice() throws {
        defer { cleanup() }
        
        let initialDevice = TrustedDevice(
            deviceId: "device-123",
            name: "Android-Initial",
            publicKeyEd25519: "KeyA",
            advertisingIdentifier: "AdIdA",
            ipAddress: "192.168.1.10",
            pairingDate: Date()
        )
        try store.saveDevice(initialDevice)
        
        let updatedDevice = TrustedDevice(
            deviceId: "device-123",
            name: "Android-Updated",
            publicKeyEd25519: "KeyA",
            advertisingIdentifier: "AdIdA",
            ipAddress: "192.168.1.99",
            pairingDate: initialDevice.pairingDate
        )
        try store.saveDevice(updatedDevice)
        
        let retrieved = try store.getDevice(id: "device-123")
        #expect(retrieved?.name == "Android-Updated")
        #expect(retrieved?.ipAddress == "192.168.1.99")
        
        let all = try store.getAllDevices()
        #expect(all.count == 1) // Verify it does not create a new duplicate item
    }
    
    @Test("Retrieves all registered devices")
    func testGetAllDevices() throws {
        defer { cleanup() }
        
        let d1 = TrustedDevice(deviceId: "id-1", name: "D1", publicKeyEd25519: "K1", advertisingIdentifier: "A1", ipAddress: "IP1", pairingDate: Date())
        let d2 = TrustedDevice(deviceId: "id-2", name: "D2", publicKeyEd25519: "K2", advertisingIdentifier: "A2", ipAddress: "IP2", pairingDate: Date())
        
        try store.saveDevice(d1)
        try store.saveDevice(d2)
        
        let all = try store.getAllDevices()
        #expect(all.count == 2)
        #expect(all.contains(where: { $0.deviceId == "id-1" }))
        #expect(all.contains(where: { $0.deviceId == "id-2" }))
    }
    
    @Test("Deletes a device by ID")
    func testDeleteDevice() throws {
        defer { cleanup() }
        
        let device = TrustedDevice(deviceId: "device-ToDelete", name: "D", publicKeyEd25519: "K", advertisingIdentifier: "A", ipAddress: "IP", pairingDate: Date())
        try store.saveDevice(device)
        
        try store.deleteDevice(id: "device-ToDelete")
        
        let retrieved = try store.getDevice(id: "device-ToDelete")
        #expect(retrieved == nil)
        
        let all = try store.getAllDevices()
        #expect(all.isEmpty)
    }
    
    @Test("Persists and loads values correctly from disk across separate store initializations")
    func testDiskPersistence() throws {
        defer { cleanup() }
        
        let device = TrustedDevice(deviceId: "id-persist", name: "Android-Persist", publicKeyEd25519: "Key", advertisingIdentifier: "Ad", ipAddress: "10.0.0.5", pairingDate: Date())
        try store.saveDevice(device)
        
        // Re-initialize a second store instance pointing to the same file path
        let secondStore = FileTrustedDeviceStore(fileURL: testFileURL)
        
        let retrieved = try secondStore.getDevice(id: "id-persist")
        #expect(retrieved != nil)
        #expect(retrieved?.name == "Android-Persist")
    }
}
