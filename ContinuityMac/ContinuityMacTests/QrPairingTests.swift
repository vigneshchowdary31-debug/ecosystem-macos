import Testing
import Foundation
import SwiftUI
import Combine
import CryptoKit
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

// MARK: - Stub Crypto Service
/// In-memory CryptoKit implementation: no Keychain access.
private final class StubCryptoService: CryptoService, @unchecked Sendable {
    private let signingKey = Curve25519.Signing.PrivateKey()

    func getOrCreateLongTermPublicKey() throws -> String {
        signingKey.publicKey.rawRepresentation.base64EncodedString()
    }

    func getOrCreateLongTermPublicKeyRaw() throws -> Data {
        signingKey.publicKey.rawRepresentation
    }

    func generateEphemeralKeyPair() throws -> (privateKey: Curve25519.KeyAgreement.PrivateKey, publicKey: Data) {
        let privateKey = Curve25519.KeyAgreement.PrivateKey()
        return (privateKey, privateKey.publicKey.rawRepresentation)
    }

    func generateNonce() -> Data {
        SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
    }

    func agreeSessionKey(
        privateKey: Curve25519.KeyAgreement.PrivateKey,
        peerPublicKey: Data,
        hkdfInfo: Data
    ) throws -> SymmetricKey {
        let peer = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: peerPublicKey)
        let secret = try privateKey.sharedSecretFromKeyAgreement(with: peer)
        return secret.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(), sharedInfo: hkdfInfo, outputByteCount: 32)
    }

    func sign(data: Data) throws -> Data {
        try signingKey.signature(for: data)
    }

    func verify(signature: Data, for data: Data, publicKey: Data) -> Bool {
        guard let key = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKey) else { return false }
        return key.isValidSignature(signature, for: data)
    }

    func hmacSha256(key: SymmetricKey, data: Data) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: data, using: key))
    }

    func constantTimeEquals(_ a: Data, _ b: Data) -> Bool {
        a.count == b.count && zip(a, b).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }

    func signChallenge(_ challenge: Data) throws -> String {
        try sign(data: challenge).base64EncodedString()
    }

    func verifyEd25519Signature(on challenge: Data, signatureBase64: String, publicKeyEd25519Base64: String) -> Bool {
        guard let signature = Data(base64Encoded: signatureBase64),
              let publicKey = Data(base64Encoded: publicKeyEd25519Base64) else { return false }
        return verify(signature: signature, for: challenge, publicKey: publicKey)
    }
}

// MARK: - Stub Pairing Service
/// Records pairing mode only: no BLE advertising.
@MainActor
private final class StubPairingService: PairingService {
    private let stateSubject = CurrentValueSubject<PairingState, Never>(.idle)

    var pairingStatePublisher: AnyPublisher<PairingState, Never> {
        stateSubject.eraseToAnyPublisher()
    }

    var isPairingModeActive = false

    func initiatePairing() { isPairingModeActive = true }
    func cancelPairing() { isPairingModeActive = false }
    func processIncomingFrame(centralId: UUID, frame: ProtocolFrame) {}
    func handleCentralDisconnected(centralId: UUID) {}
}

// MARK: - Test Suite
@Suite("QrPairingViewModel Tests")
@MainActor
struct QrPairingTests {
    private let mockIdentityManager: MockIdentityManager

    init() {
        let mock = MockIdentityManager()
        let cryptoService = StubCryptoService()
        let pairingService = StubPairingService()
        self.mockIdentityManager = mock
        // The test host skips AppDIContainer, so register every dependency QrPairingViewModel injects.
        DependencyContainer.shared.register(IdentityManager.self) {
            mock
        }
        DependencyContainer.shared.register(CryptoService.self) {
            cryptoService
        }
        DependencyContainer.shared.register(PairingService.self) {
            pairingService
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
