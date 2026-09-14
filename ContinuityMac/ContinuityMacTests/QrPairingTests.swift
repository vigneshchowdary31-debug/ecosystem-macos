import Testing
import Foundation
import SwiftUI
@testable import ContinuityMac

// MARK: - Mock Identity Manager
@MainActor
private final class MockIdentityManager: IdentityManager {
    var deviceIdentity: DeviceIdentity?
    var shouldThrowError = false
    
    // 32-byte valid Ed25519 public key base64url encoded
    static let validBase64Key = Data(repeating: 0x42, count: 32).base64EncodedString()
    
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
            publicKeyEd25519: Self.validBase64Key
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
        DependencyContainer.shared.clearCache()
    }
    
    @Test("Loads identity and formats Protocol V2 QR payload correctly")
    func testLoadPairingPayloadSuccess() async throws {
        let viewModel = QrPairingViewModel()
        
        #expect(viewModel.qrPayload.isEmpty)
        #expect(viewModel.qrImage == nil)
        #expect(!viewModel.isLoading)
        
        await viewModel.loadPairingPayload()
        
        #expect(viewModel.qrPayload.hasPrefix("connectflow://pair?v=2"))
        #expect(viewModel.qrPayload.contains("id=11111111-2222-3333-4444-555555555555"))
        #expect(viewModel.qrPayload.contains("name=Mock%20MacBook%20Pro"))
        #expect(viewModel.qrPayload.contains("adv=99999999-8888-7777-6666-555555555555"))
        #expect(viewModel.qrPayload.contains("pk="))
        #expect(viewModel.qrImage != nil)
        #expect(!viewModel.isLoading)
        #expect(viewModel.errorMessage == nil)
        
        // Parse the generated QR payload
        let parsed = try QrPairingPayload.parse(viewModel.qrPayload)
        #expect(parsed.version == 2)
        #expect(parsed.deviceId == "11111111-2222-3333-4444-555555555555")
        #expect(parsed.name == "Mock MacBook Pro")
        #expect(parsed.advertisingIdentifier == "99999999-8888-7777-6666-555555555555")
        #expect(parsed.rawPublicKey.count == 32)
    }
    
    @Test("Strictly rejects legacy identity_continuity: format")
    func testRejectLegacyQrFormat() {
        let legacy = "identity_continuity:11111111-2222-3333-4444-555555555555,Mock MacBook Pro,99999999-8888-7777-6666-555555555555,MOCK_KEY"
        #expect(throws: Error.self) {
            try QrPairingPayload.parse(legacy)
        }
    }
    
    @Test("Rejects invalid URI schemes and parameters")
    func testRejectInvalidUri() {
        // Wrong scheme
        #expect(throws: Error.self) {
            try QrPairingPayload.parse("http://pair?v=2&id=11111111-2222-3333-4444-555555555555&name=Mac&adv=99999999-8888-7777-6666-555555555555&pk=AAAA")
        }
        
        // Version != 2
        #expect(throws: Error.self) {
            try QrPairingPayload.parse("connectflow://pair?v=1&id=11111111-2222-3333-4444-555555555555&name=Mac&adv=99999999-8888-7777-6666-555555555555&pk=AAAA")
        }
        
        // Invalid UUID
        #expect(throws: Error.self) {
            try QrPairingPayload.parse("connectflow://pair?v=2&id=not-a-uuid&name=Mac&adv=99999999-8888-7777-6666-555555555555&pk=AAAA")
        }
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
