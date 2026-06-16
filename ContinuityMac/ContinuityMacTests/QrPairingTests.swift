import Testing
import Foundation
import SwiftUI
@testable import ContinuityMac

// MARK: - Mock Identity Manager
@MainActor
private final class MockIdentityManager: IdentityManager {
    var deviceIdentity: DeviceIdentity?
    var shouldThrowError = false
    
    func getIdentity() async throws -> DeviceIdentity {
        if shouldThrowError {
            throw NSError(domain: "MockIdentityError", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to load identity"])
        }
        if let deviceIdentity = deviceIdentity {
            return deviceIdentity
        }
        let identity = DeviceIdentity(
            deviceId: "11111111-2222-3333-4444-555555555555",
            name: "Mock MacBook Pro",
            advertisingIdentifier: "99999999-8888-7777-6666-555555555555",
            publicKeyEd25519: "MOCK_PUBLIC_KEY_ED25519"
        )
        self.deviceIdentity = identity
        return identity
    }
    
    func updateDeviceName(_ name: String) async throws -> DeviceIdentity {
        let current = try await getIdentity()
        let updated = DeviceIdentity(
            deviceId: current.deviceId,
            name: name,
            advertisingIdentifier: current.advertisingIdentifier,
            publicKeyEd25519: current.publicKeyEd25519
        )
        self.deviceIdentity = updated
        return updated
    }
}

// MARK: - Test Suite
@Suite("QrPairingViewModel Tests")
@MainActor
struct QrPairingTests {
    private let mockIdentityManager: MockIdentityManager
    
    init() {
        let mock = MockIdentityManager()
        self.mockIdentityManager = mock
        DependencyContainer.shared.register(IdentityManager.self) {
            mock
        }
        // Clear cached instances to ensure the freshly registered mock is resolved.
        DependencyContainer.shared.clearCache()
    }
    
    @Test("Loads identity and formats QR payload correctly")
    func testLoadPairingPayloadSuccess() async throws {
        let viewModel = QrPairingViewModel()
        
        #expect(viewModel.qrPayload.isEmpty)
        #expect(viewModel.qrImage == nil)
        #expect(!viewModel.isLoading)
        
        await viewModel.loadPairingPayload()
        
        #expect(viewModel.qrPayload == "identity_continuity:11111111-2222-3333-4444-555555555555,Mock MacBook Pro,99999999-8888-7777-6666-555555555555,MOCK_PUBLIC_KEY_ED25519")
        #expect(viewModel.qrImage != nil)
        #expect(!viewModel.isLoading)
        #expect(viewModel.errorMessage == nil)
    }
    
    @Test("Handles error when identity manager fails")
    func testLoadPairingPayloadError() async throws {
        let viewModel = QrPairingViewModel()
        mockIdentityManager.shouldThrowError = true
        
        await viewModel.loadPairingPayload()
        
        #expect(viewModel.qrPayload.isEmpty)
        #expect(viewModel.qrImage == nil)
        #expect(!viewModel.isLoading)
        #expect(viewModel.errorMessage == "Failed to load identity")
    }
}
