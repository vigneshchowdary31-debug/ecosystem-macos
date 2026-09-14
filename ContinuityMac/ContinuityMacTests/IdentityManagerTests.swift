import Testing
import Foundation
@testable import ContinuityMac

// MARK: - Mock Secure Storage
private final class MockSecureStorage: SecureStorage, @unchecked Sendable {
    private var storage = [String: Any]()
    private let lock = NSLock()
    
    func saveString(_ value: String, forKey key: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage[key] = value
    }
    
    func getString(forKey key: String) throws -> String? {
        lock.lock()
        defer { lock.unlock() }
        return storage[key] as? String
    }
    
    func saveData(_ data: Data, forKey key: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage[key] = data
    }
    
    func getData(forKey key: String) throws -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return storage[key] as? Data
    }
    
    func delete(forKey key: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage.removeValue(forKey: key)
    }
}

// MARK: - Test Suite
@Suite("IdentityManager Tests")
@MainActor
struct IdentityManagerTests {
    private let mockStorage: MockSecureStorage
    
    init() {
        let storage = MockSecureStorage()
        self.mockStorage = storage
        
        // Register mock storage in dependency injector to isolate test execution
        DependencyContainer.shared.register(SecureStorage.self) {
            storage
        }
        DependencyContainer.shared.register(IdentityManager.self) {
            IdentityManagerImpl()
        }
        DependencyContainer.shared.clearCache()
    }
    
    @Test("Generates new identity on first fetch")
    func testGeneratesNewIdentityOnFirstFetch() async throws {
        let manager = DependencyContainer.shared.resolve(IdentityManager.self)
        
        let identity = try await manager.getIdentity()
        
        // Verify UUIDs are generated and structurally valid
        #expect(!identity.deviceId.isEmpty)
        #expect(!identity.advertisingIdentifier.isEmpty)
        #expect(UUID(uuidString: identity.deviceId) != nil)
        #expect(UUID(uuidString: identity.advertisingIdentifier) != nil)
        
        // Verify they were persisted to our storage
        let savedDeviceId = try mockStorage.getString(forKey: "com.ecosystem.ContinuityMac.deviceId")
        let savedAdId = try mockStorage.getString(forKey: "com.ecosystem.ContinuityMac.advertisingIdentifier")
        
        #expect(savedDeviceId == identity.deviceId)
        #expect(savedAdId == identity.advertisingIdentifier)
    }
    
    @Test("Returns same identity values on subsequent calls (persistence check)")
    func testReturnsSameIdentityOnSubsequentCalls() async throws {
        let manager = DependencyContainer.shared.resolve(IdentityManager.self)
        
        let firstIdentity = try await manager.getIdentity()
        let secondIdentity = try await manager.getIdentity()
        
        #expect(firstIdentity.deviceId == secondIdentity.deviceId)
        #expect(firstIdentity.advertisingIdentifier == secondIdentity.advertisingIdentifier)
        #expect(firstIdentity.name == secondIdentity.name)
    }
    
    @Test("Updates and persists custom device name")
    func testUpdatesAndPersistsCustomDeviceName() async throws {
        let manager = DependencyContainer.shared.resolve(IdentityManager.self)
        
        _ = try await manager.getIdentity()
        let updatedName = "Vignesh's Custom Mac"
        let updatedIdentity = try await manager.updateDeviceName(updatedName)
        
        #expect(updatedIdentity.name == updatedName)
        
        // Check storage directly
        let savedName = try mockStorage.getString(forKey: "com.ecosystem.ContinuityMac.deviceName")
        #expect(savedName == updatedName)
    }
    
    @Test("Thread-safe concurrent identity generation")
    func testConcurrentIdentityGeneration() async throws {
        let manager = DependencyContainer.shared.resolve(IdentityManager.self)
        
        // Fire multiple concurrent fetches on empty storage
        try await withThrowingTaskGroup(of: DeviceIdentity.self) { group in
            for _ in 0..<10 {
                group.addTask {
                    try await manager.getIdentity()
                }
            }
            
            var results = [DeviceIdentity]()
            for try await identity in group {
                results.append(identity)
            }
            
            // All concurrent tasks must return exactly the same generated identity
            let first = try #require(results.first)
            for item in results {
                #expect(item.deviceId == first.deviceId)
                #expect(item.advertisingIdentifier == first.advertisingIdentifier)
            }
        }
    }
}


